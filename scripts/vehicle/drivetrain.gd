extends RefCounted

const Spec = preload("res://scripts/vehicle/vehicle_spec.gd")
const Differential = preload("res://scripts/vehicle/differential.gd")
const RAD_TO_RPM := 60.0 / TAU
const ENGINE_INERTIA := 0.29

var spec: Spec
var manual := false
var gear := 1
var rpm := 900.0
var shift_left := 0.0
var shift_cooldown := 0.0
var limiter := false
var gas := 0.0
var brake := 0.0
var reverse_hold := 0.0

func _init(config: Spec) -> void:
	spec = config
	reset()

func reset() -> void:
	gear = 1
	rpm = spec.idle_rpm
	shift_left = 0.0
	shift_cooldown = 0.0
	limiter = false
	gas = 0.0
	brake = 0.0
	reverse_hold = 0.0

func engine_torque(at_rpm: float) -> float:
	var sample := clampf(at_rpm * 0.001, 0, spec.torque_nm.size() - 1)
	var i := mini(int(sample), spec.torque_nm.size() - 2)
	return lerpf(spec.torque_nm[i], spec.torque_nm[i + 1], sample - i)

func ratio() -> float:
	if gear == 0:
		return 0.0
	return (spec.gears[gear - 1] if gear > 0 else -spec.reverse_ratio) * spec.final_drive

func shift(next: int, speed: float) -> void:
	if next < -1 or next > spec.gears.size() or next == gear or shift_left > 0:
		return
	if (next == -1 and speed > 1.0) or (next > 0 and speed < -1.0):
		return
	if next > 0 and speed * spec.gears[next - 1] * spec.final_drive * RAD_TO_RPM / spec.wheel_radius > spec.limiter_rpm * 1.04:
		return
	gear = next
	shift_left = spec.shift_time
	shift_cooldown = 0.52

func pedals(throttle: float, stop: float, speed: float, angle: float, dt: float, ground_speed: float) -> void:
	gas = throttle
	brake = stop
	if manual:
		return
	if gear == 0:
		shift(-1 if speed < -1.0 else 1, speed)
	if gear >= 1:
		if stop > 0.5 and ground_speed < 0.45 and throttle < 0.05:
			reverse_hold += dt
			if reverse_hold > 0.44:
				shift(-1, speed)
		else:
			reverse_hold = 0.0
	if gear == -1:
		gas = stop
		brake = throttle
		if throttle > 0.1 and speed > -0.55:
			shift(1, speed)
		return
	if gear == 0 or shift_cooldown > 0.0:
		return
	var road_rpm := maxf(speed, 0) * ratio() * RAD_TO_RPM / spec.wheel_radius
	if gear > 1 and road_rpm < 2450 and (absf(angle) < 0.22 or road_rpm < 1400):
		shift(gear - 1, speed)
	elif absf(angle) < 0.23 and road_rpm > minf(4400, 0.75 * spec.limiter_rpm) \
			and rpm > spec.limiter_rpm * (6850.0 / 7500.0):
		shift(gear + 1, speed)

func step(left: float, right: float, clutch: bool, handbrake: bool, dt: float) -> Vector2:
	shift_left = maxf(0, shift_left - dt)
	shift_cooldown = maxf(0, shift_cooldown - dt)
	limiter = rpm > spec.limiter_rpm or (limiter and rpm > spec.limiter_rpm - 280)
	var demand := gas if not limiter and shift_left <= 0.0 else 0.0
	var engine := engine_torque(rpm) * demand - (1.0 - demand) * (12.0 + 0.009 * rpm)
	var shaft := ratio()
	var wheel_rpm := 0.5 * (left + right) * shaft * RAD_TO_RPM
	var connection := smoothstep(spec.idle_rpm, 2700.0, maxf(rpm, wheel_rpm))
	var transmitted := 0.0
	if not clutch and not handbrake and shift_left <= 0.0 and gear != 0:
		# Implicit clutch coupling avoids oscillation when a short first gear is engaged.
		var mismatch := (rpm - wheel_rpm) / RAD_TO_RPM + engine * dt / ENGINE_INERTIA
		var inverse_inertia := 1.0 / ENGINE_INERTIA + shaft * shaft / (2.0 * spec.wheel_inertia)
		transmitted = clampf(mismatch / (dt * inverse_inertia), -560.0 * connection, 560.0 * connection)
	rpm = clampf(rpm + (engine - transmitted) * dt * RAD_TO_RPM / ENGINE_INERTIA, spec.idle_rpm, spec.limiter_rpm + 380.0)
	return Differential.split(transmitted * shaft * 0.91, left, right, spec.differential_preload, spec.differential_power)
