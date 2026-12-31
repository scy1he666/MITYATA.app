extends RefCounted

var steer := 0.0
var throttle := 0.0
var brake := 0.0
var clutch := false
var handbrake := false
var controller := -1

func poll() -> void:
	steer = float(Input.is_physical_key_pressed(KEY_A)) - float(Input.is_physical_key_pressed(KEY_D))
	throttle = float(Input.is_physical_key_pressed(KEY_W))
	brake = float(Input.is_physical_key_pressed(KEY_S))
	clutch = Input.is_physical_key_pressed(KEY_SHIFT)
	handbrake = Input.is_physical_key_pressed(KEY_SPACE)
	if controller < 0:
		return
	var stick := Input.get_joy_axis(controller, JOY_AXIS_LEFT_X)
	if absf(stick) > 0.12:
		steer = -signf(stick) * pow((absf(stick) - 0.12) / 0.88, 1.35)
	throttle = maxf(throttle, Input.get_joy_axis(controller, JOY_AXIS_TRIGGER_RIGHT))
	brake = maxf(brake, Input.get_joy_axis(controller, JOY_AXIS_TRIGGER_LEFT))
	clutch = clutch or Input.is_joy_button_pressed(controller, JOY_BUTTON_X)
	handbrake = handbrake or Input.is_joy_button_pressed(controller, JOY_BUTTON_A)

func find_controller() -> void:
	var devices := Input.get_connected_joypads()
	controller = devices[0] if not devices.is_empty() else -1

func clear() -> void:
	steer = 0.0
	throttle = 0.0
	brake = 0.0
	clutch = false
	handbrake = false
