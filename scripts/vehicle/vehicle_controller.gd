extends RigidBody3D

signal recovered

const Spec = preload("res://scripts/vehicle/vehicle_spec.gd")
const Wheel = preload("res://scripts/vehicle/wheel_state.gd")
const Suspension = preload("res://scripts/vehicle/suspension.gd")
const Tire = preload("res://scripts/vehicle/tire_model.gd")
const Drivetrain = preload("res://scripts/vehicle/drivetrain.gd")
const Steering = preload("res://scripts/vehicle/steering.gd")
const Controls = preload("res://scripts/input/player_input.gd")
const Assists = preload("res://scripts/input/driving_assists.gd")
const Surfaces = preload("res://scripts/world/surface_manager.gd")

const Settings = preload("res://scripts/game_settings.gd")
const Tuning = preload("res://scripts/vehicle/tuning.gd")
const Paint = preload("res://scripts/vehicle/paint.gd")
const DriverCockpit = preload("res://scripts/visuals/driver_cockpit.gd")

@export var use_garage := false
var settings_path := Settings.PATH
var tuning: Tuning
var car_id := "lada"
@export var spec: Spec = load("res://resources/vehicles/lada.tres")
var wheels: Array[Wheel] = []
var drivetrain: Drivetrain
var steering := Steering.new()
var controls := Controls.new()
var assists := Assists.new()
var surfaces := Surfaces.new()
var speed := 0.0
var longitudinal := 0.0
var drift := 0.0
var g_force := 0.0
var reset_pending := false
var start: Transform3D
var last_step_us := 0
var initialized := false
var model: Node3D
var cockpit: DriverCockpit

func _ready() -> void:
	if use_garage:
		var settings := Settings.new(settings_path)
		if settings.ids.is_empty():
			freeze = true
			return
		car_id = settings.selected
		tuning = Tuning.new(settings)
		spec = tuning.spec
		tuning.changed.connect(_on_tuning_changed)
		model = spec.mount_visual(self)
		if model and model.has_method("set_body_color"):
			model.set_body_color(Paint.color(settings.paint_for(car_id)))
		cockpit = DriverCockpit.new()
		add_child(cockpit)
	var error := spec.validation_error() if spec else "Отсутствует конфигурация автомобиля"
	if not error.is_empty() or not surfaces.select(0):
		push_error(car_id + ": " + error + " Проверьте конфигурацию.")
		freeze = true
		return
	start = global_transform
	mass = spec.mass_kg
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Suspension.spec_center(spec)
	inertia = Vector3(1.62, 1.74, 0.395) * mass
	can_sleep = false
	drivetrain = Drivetrain.new(spec)
	for i in 4:
		var axle := i >> 1
		var mount := Vector3((i % 2 - 0.5) * spec.axle_track(axle), 0.68, (axle - 0.5) * spec.wheelbase)
		wheels.append(Wheel.new(mount, spec.rest_sag(axle), axle))
	initialized = true

func _on_tuning_changed() -> void:
	for w in wheels:
		w.sag = spec.rest_sag(w.axis)
		var mount: Vector3 = w.mount
		mount.x = signf(mount.x) * spec.axle_track(w.axis) * 0.5
		w.mount = mount

func request_reset() -> void:
	reset_pending = true

func _restore(state: PhysicsDirectBodyState3D) -> void:
	state.transform = start
	state.linear_velocity = Vector3.ZERO
	state.angular_velocity = Vector3.ZERO
	drivetrain.reset()
	assists.reset()
	controls.clear()
	steering.angle = 0
	speed = 0
	longitudinal = 0
	drift = 0
	g_force = 0
	for w in wheels:
		w.reset()
	reset_pending = false
	recovered.emit()

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if not initialized:
		return
	var time := Time.get_ticks_usec()
	var pos := state.transform.origin
	if not state.transform.is_finite() or not state.linear_velocity.is_finite() or not state.angular_velocity.is_finite():
		push_error(car_id + ": состояние физики восстановлено после нечислового значения")
		reset_pending = true
	if reset_pending or absf(pos.x) > 995.0 or absf(pos.z) > 995.0 or pos.y < -5.0:
		_restore(state)
		return
	var pose := state.transform
	var dt := state.step
	var velocity := state.linear_velocity
	var local := pose.basis.transposed() * velocity
	longitudinal = -local.z
	speed = Vector2(local.x, local.z).length()
	drift = atan2(local.x, maxf(1.0, absf(longitudinal))) * smoothstep(0.8, 3.0, speed)
	var yaw := state.angular_velocity.dot(pose.basis.y)
	var assist := assists.countersteer(drift, yaw, longitudinal)
	for w in wheels:
		w.remember_pose()
	var front := steering.update(controls.steer, speed, drift, assist, spec, dt)
	wheels[0].steer = front.x
	wheels[1].steer = front.y
	for w in wheels:
		Suspension.contact(w, state, spec, surfaces)
	Suspension.stabilize(wheels[0], wheels[1], spec.anti_roll.x)
	Suspension.stabilize(wheels[2], wheels[3], spec.anti_roll.y)

	var slip := 0.5 * absf(wheels[2].slip_ratio + wheels[3].slip_ratio)
	assists.filter_pedals(controls.throttle, controls.brake, slip, dt)
	drivetrain.pedals(assists.throttle, assists.brake, longitudinal, drift, dt, speed)
	var drive := drivetrain.step(wheels[2].omega, wheels[3].omega, controls.clutch, controls.handbrake, dt)
	var total := Vector3.ZERO
	for i in 4:
		var w := wheels[i]
		var rear_lock := controls.handbrake and w.axis == 1
		var brake := spec.handbrake_nm if rear_lock else drivetrain.brake * spec.brake_torque[w.axis]
		var torque := drive[i - 2] if w.axis == 1 else 0.0
		Tire.solve(w, spec, torque, brake, assists.profile != 2 and not rear_lock, dt)
		w.spin = wrapf(w.spin - w.omega * dt, -PI, PI)
		if w.load_n <= 0.0:
			continue
		var force := w.normal * w.load_n + w.forward * w.long_force + w.side * w.side_force
		if not force.is_finite() or not is_finite(w.omega):
			push_error(car_id + ": некорректная сила на колесе %d" % i)
			request_reset()
			return
		state.apply_force(force, w.point - pos)
		total += force
	if assists.profile == 0 and wheels[0].grounded and wheels[1].grounded:
		state.apply_torque(pose.basis.y * clampf(-yaw * absf(drift) * 2150.0, -1800.0, 1800.0))
	state.apply_central_force(-0.6125 * spec.drag_area * velocity.length() * velocity)
	g_force = lerpf(g_force, total.dot(pose.basis.x) / (mass * 9.81), minf(dt * 9, 1.0))
	last_step_us = Time.get_ticks_usec() - time

func wheel_center(w: Wheel) -> Vector3:
	return Vector3(w.mount.x, spec.wheel_radius - w.sag + minf(w.compression, spec.travel[w.axis]), w.mount.z)

func _process(_delta: float) -> void:
	if model == null or not initialized:
		return
	# Keep render interpolation separate from the 120 Hz tyre solver.
	var alpha := clampf(Engine.get_physics_interpolation_fraction(),0.0,1.0)
	for i in 4:
		var w := wheels[i]
		var center := wheel_center(w)
		var travel := lerpf(w.previous_compression,w.compression,alpha)
		center.y = spec.wheel_radius-w.sag+minf(travel,spec.travel[w.axis])
		var steer := lerpf(w.previous_steer,w.steer,alpha)
		model.set_wheel(i,center,steer,lerp_angle(w.previous_spin,w.spin,alpha))
	model.set_brakes(controls.handbrake or drivetrain.brake > 0.05)
	if cockpit:
		cockpit.set_wheel_angle(lerpf(wheels[0].previous_steer, wheels[0].steer, alpha))
