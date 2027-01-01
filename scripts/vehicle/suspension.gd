extends RefCounted

const Spec = preload("res://scripts/vehicle/vehicle_spec.gd")
const Wheel = preload("res://scripts/vehicle/wheel_state.gd")
const Surfaces = preload("res://scripts/world/surface_manager.gd")

static func spring_force(spec: Spec, axis: int, compression: float, rate: float) -> float:
	var damper := spec.compression[axis] if rate > 0 else spec.rebound[axis]
	var stop := maxf(compression - spec.travel[axis] * 0.88, 0.0)
	var force := spec.spring[axis] * compression + rate * damper + stop * stop * 2500000.0
	return clampf(force, 0.0, spec.mass_kg * 22.0)

static func contact(w: Wheel, state: PhysicsDirectBodyState3D, spec: Spec, surfaces: Surfaces) -> void:
	var pose := state.transform
	var up := pose.basis.y
	w.probe.from = pose * w.mount
	w.probe.to = w.probe.from - up * (w.mount.y + w.sag)
	var hit := state.get_space_state().intersect_ray(w.probe)
	w.grounded = not hit.is_empty() and up.dot(hit.normal) > 0.42
	w.load_n = 0.0
	w.compression = 0.0
	w.side_speed = 0.0
	w.forward_speed = 0.0
	if not w.grounded:
		return
	w.point = hit.position
	w.normal = hit.normal
	w.surface = surfaces.at(hit.collider)
	var velocity := state.linear_velocity + state.angular_velocity.cross(w.point - pose * spec_center(spec))
	var distance := (w.probe.from - w.point).dot(up)
	w.compression = maxf(0.0, w.mount.y + w.sag - distance)
	var rate := -velocity.dot(w.normal) / up.dot(w.normal)
	w.load_n = spring_force(spec, w.axis, w.compression, rate)
	w.forward = (-pose.basis.z).rotated(up, w.steer).slide(w.normal).normalized()
	w.side = w.forward.cross(w.normal)
	w.forward_speed = w.forward.dot(velocity)
	w.side_speed = w.side.dot(velocity)

static func spec_center(spec: Spec) -> Vector3:
	return Vector3(0, spec.cg_height, (0.5 - spec.front_weight) * spec.wheelbase)

static func stabilize(left: Wheel, right: Wheel, rate: float) -> void:
	if left.grounded and right.grounded:
		var transfer := clampf((left.compression - right.compression) * rate, -left.load_n, right.load_n)
		left.load_n += transfer
		right.load_n -= transfer
