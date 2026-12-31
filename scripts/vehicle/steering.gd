extends RefCounted

const Spec = preload("res://scripts/vehicle/vehicle_spec.gd")
var angle := 0.0

func update(control: float, speed: float, drift: float, correction: float, spec: Spec, dt: float) -> Vector2:
	var lock := deg_to_rad(spec.max_lock_deg)
	var road_limit := lock / (1.0 + 0.0075 * speed * speed)
	var available := minf(lock, maxf(0.12, road_limit) + absf(drift) * 0.32)
	if control * drift < 0.0:
		available = minf(lock, available + absf(drift) * 0.78)
	var target := clampf(control * available + correction, -lock, lock)
	var rate := 3.85 if angle * (target - angle) < 0.0 else 2.45
	angle = move_toward(angle, target, rate * dt)
	if absf(angle) < 0.0001:
		return Vector2.ZERO
	var radius := spec.wheelbase / tan(absf(angle))
	var inner := minf(lock, atan2(spec.wheelbase, radius - spec.track * 0.35))
	var outer := atan2(spec.wheelbase, radius + spec.track * 0.35)
	return Vector2(inner, outer) if angle > 0.0 else Vector2(-outer, -inner)
