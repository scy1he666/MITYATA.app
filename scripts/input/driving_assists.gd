extends RefCounted

const NAMES := ["ARCADE", "DRIFT", "PRO"]
const COUNTER := [0.98, 0.72, 0.0]
const GAS_RATE := [2.4, 3.6, 8.0]

var profile := 1
var throttle := 0.0
var brake := 0.0
var traction_control := true

func reset() -> void:
	throttle = 0.0
	brake = 0.0

func filter_pedals(gas: float, stop: float, rear_slip: float, dt: float) -> void:
	if profile == 0 and traction_control and rear_slip > 0.18:
		gas *= clampf(0.18 / rear_slip, 0.25, 1.0)
	throttle = move_toward(throttle, gas, dt * (GAS_RATE[profile] if gas > throttle else 6.0))
	brake = move_toward(brake, stop, dt * 7.5)

func countersteer(angle: float, yaw: float, speed: float) -> float:
	var gain := float(COUNTER[profile]) * smoothstep(2.5, 7.0, speed)
	return -gain * clampf(angle + yaw * 0.155, -0.96, 0.96)
