extends RefCounted

const Wheel = preload("res://scripts/vehicle/wheel_state.gd")
const Spec = preload("res://scripts/vehicle/vehicle_spec.gd")
const Surface = preload("res://scripts/world/surface_profile.gd")
const SUBSTEPS := 4

static func coefficient(slip: float, road: Surface) -> float:
	if slip < 1.0:
		return road.peak * slip * (2.0 - slip)
	var excess := slip - 1.0
	return road.sliding + (road.peak - road.sliding) / (1.0 + 0.45 * excess * excess)

static func solve(w: Wheel, spec: Spec, torque: float, brake: float, use_abs: bool, dt: float) -> void:
	var radius := spec.wheel_radius
	w.long_force = 0.0
	w.side_force = 0.0
	w.slip_angle = 0.0
	w.slip_ratio = 0.0
	w.skid = 0.0
	if w.load_n <= 0.0:
		w.omega = move_toward(w.omega + dt * torque / spec.wheel_inertia, 0, dt * brake / spec.wheel_inertia)
		return

	var road := w.surface
	var step := dt / SUBSTEPS
	var angular_step := step / spec.wheel_inertia
	var grip := spec.tire_grip[w.axis]
	var slip_peak := spec.peak_slip * road.slip_scale
	# Bound the tire stiffness relative to wheel inertia near standstill.
	var min_speed := maxf(3.0, 1.65 * angular_step * w.load_n * grip * road.peak * radius * radius / slip_peak)
	var reference := maxf(absf(w.forward_speed), min_speed)
	w.slip_angle = atan2(w.side_speed, maxf(3.0, absf(w.forward_speed)))
	var lateral := w.slip_angle / (deg_to_rad(spec.peak_angle_deg[w.axis]) * road.slip_scale)
	var brake_torque := brake + road.rolling * w.load_n * radius
	for k in SUBSTEPS:
		w.slip_ratio = (w.omega * radius - w.forward_speed) / reference
		var longitudinal := w.slip_ratio / slip_peak
		var magnitude := sqrt(longitudinal * longitudinal + lateral * lateral)
		var scale := w.load_n * grip * coefficient(magnitude, road) / maxf(magnitude, 0.00001)
		var fx := longitudinal * scale
		w.long_force += fx
		w.side_force -= lateral * scale
		var braking := brake_torque
		if use_abs and absf(w.forward_speed) > 2.0 and longitudinal * signf(w.forward_speed) < -0.90:
			braking *= 0.12
		w.omega += (torque - fx * radius) * angular_step
		w.omega = move_toward(w.omega, 0.0, braking * angular_step)
	w.long_force /= SUBSTEPS
	w.side_force /= SUBSTEPS
	var slip_speed := Vector2(w.omega * radius - w.forward_speed, w.side_speed).length()
	w.skid = smoothstep(1.7, 7.5, slip_speed) * minf(w.load_n / 1600.0, 1.0)
