extends RefCounted

static func split(total: float, left_speed: float, right_speed: float, preload_nm: float, lock: float) -> Vector2:
	var delta := left_speed - right_speed
	var limit := preload_nm + absf(total) * lock
	var transfer := clampf(delta * (16.0 + absf(total) * 0.012), -limit, limit)
	return Vector2(total * 0.5 - transfer, total * 0.5 + transfer)
