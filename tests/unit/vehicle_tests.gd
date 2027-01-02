extends RefCounted

const Spec = preload("res://scripts/vehicle/vehicle_spec.gd")
const Suspension = preload("res://scripts/vehicle/suspension.gd")
const Tire = preload("res://scripts/vehicle/tire_model.gd")
const Wheel = preload("res://scripts/vehicle/wheel_state.gd")
const Differential = preload("res://scripts/vehicle/differential.gd")
const Drivetrain = preload("res://scripts/vehicle/drivetrain.gd")
const Steering = preload("res://scripts/vehicle/steering.gd")
const Surfaces = preload("res://scripts/world/surface_manager.gd")
const DT := 1.0 / 120.0

func run(check: Callable) -> void:
	var spec: Spec = load("res://resources/vehicles/lada.tres")
	check.call(spec.validation_error().is_empty(), "LADA config")
	var invalid := Spec.new()
	invalid.wheel_radius = 0.0
	check.call(not invalid.validation_error().is_empty(), "Reject zero radius")
	invalid.wheel_radius = 0.33
	invalid.spring = Vector2(200.0, 100.0)
	check.call(not invalid.validation_error().is_empty(), "Reject static bottom-out")
	for axle in 2:
		var compression := spec.static_sag(axle)
		var force := Suspension.spring_force(spec, axle, compression, 0)
		var target := (0.53 if axle == 0 else 0.47) * 1050 * 9.81 / 2
		check.call(absf(force - target) < 0.1, "Static spring load %d" % axle)
		check.call(Suspension.spring_force(spec, axle, compression, 0.2) > force, "Compression %d" % axle)
		check.call(Suspension.spring_force(spec, axle, compression, -0.2) < force, "Rebound %d" % axle)
		check.call(Suspension.spring_force(spec, axle, 0.01, -8.0) == 0.0, "No suction %d" % axle)
	var road := Surfaces.new()
	var previous := INF
	var patch := StaticBody3D.new()
	for i in 4:
		check.call(road.select(i) and road.current.peak < previous, "Surface ranking %d" % i)
		previous = road.current.peak
		check.call(absf(Tire.coefficient(1.0, road.current) - previous) < 0.001, "Peak tire force %d" % i)
		check.call(Tire.coefficient(7.0, road.current) < previous, "Post-peak slide %d" % i)
	patch.set_meta(&"surface_id", 1)
	check.call(road.at(patch) == road.profiles[1] and road.index == 3, "Per-wheel override")
	patch.free()
	check.call(not road.select(-1) and not road.select(4) and road.index == 3, "Surface bounds")
	road.select(0)
	var w := Wheel.new(Vector3.ZERO, 0.1, 0)
	w.surface = road.current
	w.load_n = 3700.0
	Tire.solve(w, spec, 0, 0, false, DT)
	check.call(w.long_force == 0 and w.side_force == 0 and is_finite(w.slip_ratio), "Rest singularity")
	w.forward_speed = 15.0
	w.side_speed = 2.0
	w.omega = w.forward_speed / spec.wheel_radius
	Tire.solve(w, spec, 0, 0, false, DT)
	var side := w.side_force
	w.side_speed *= -1.0
	w.omega = w.forward_speed / spec.wheel_radius
	Tire.solve(w, spec, 0, 0, false, DT)
	check.call(side < 0 and absf(w.side_force + side) < 0.1, "Mirrored lateral force")
	w.omega = 80.0
	Tire.solve(w, spec, 1400, 0, false, DT)
	check.call(Vector2(w.long_force, w.side_force).length() <= w.load_n * w.surface.peak + 0.1, "Combined grip limit")
	w.load_n = 0.0
	Tire.solve(w, spec, 1000, 0, false, DT)
	check.call(w.long_force == 0 and w.side_force == 0 and w.omega > 0, "Wheel off ground")
	var split := Differential.split(2400, 60, 35, 72, 0.32)
	check.call(split.x < split.y and absf(split.x + split.y - 2400.0) < 0.01, "LSD torque balance")
	var trans := Drivetrain.new(spec)
	check.call(trans.engine_torque(5000) == 420 and trans.engine_torque(6500) == 343, "Torque map")
	trans.shift(-1, 14.0)
	check.call(trans.gear == 1, "No reverse at speed")
	trans.shift(2, 20.0)
	check.call(trans.gear == 2 and trans.shift_left > 0, "Shift time")
	trans.gas = 1.0
	for tick in 300:
		split = trans.step(0, 0, true, false, DT)
	check.call(split == Vector2.ZERO and trans.rpm > 6800 and trans.rpm < 7900, "Free rev limiter and clutch")
	split = trans.step(0, 0, false, false, DT)
	check.call(split.x > 1000, "Clutch kick")
	var steering := Steering.new()
	var front := steering.update(1, 10, 0, 0, spec, DT)
	check.call(front.x > front.y and front.y > 0.0 and front.x < 0.1, "Progressive Ackermann steering")
