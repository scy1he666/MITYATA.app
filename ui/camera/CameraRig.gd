class_name CameraRig
extends Node3D
## Garage camera with a subtle mouse parallax. The rig holds the base pose; the Camera3D child moves
## a few centimetres and turns toward the pointer. Smoothed with lerp(target, delta * follow_speed).
## Set `locked = true` to hand the camera to another controller (e.g. TransitionController).

@export var camera: Camera3D
## Base camera position in rig space (garage framing).
@export var base_position: Vector3 = Vector3(0.0, 1.2, 4.0)
## Point the camera looks at in rig space (the car).
@export var look_target: Vector3 = Vector3(0.0, 0.6, 0.0)
## Maximum shift in metres along x (left/right) and y (up/down).
@export var offset_m: Vector2 = Vector2(0.25, 0.12)
@export var follow_speed: float = 5.0
@export var enabled: bool = true
@export var locked: bool = false

var _target := Vector2.ZERO
var _current := Vector2.ZERO


func _ready() -> void:
	if camera == null:
		camera = get_node_or_null("Camera3D") as Camera3D
	if camera != null:
		camera.current = true
		_apply(Vector2.ZERO)


func _process(delta: float) -> void:
	if camera == null or locked:
		return
	_target = _pointer_normalized() if enabled else Vector2.ZERO
	_current = _current.lerp(_target, clampf(delta * follow_speed, 0.0, 1.0))
	_apply(_current)


## Pointer position in -1..1 on both axes, relative to the viewport centre.
func _pointer_normalized() -> Vector2:
	var vp := get_viewport()
	var rect := vp.get_visible_rect()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return Vector2.ZERO
	var m := vp.get_mouse_position()
	var n := (m / rect.size) * 2.0 - Vector2.ONE
	return Vector2(clampf(n.x, -1.0, 1.0), clampf(n.y, -1.0, 1.0))


func _apply(n: Vector2) -> void:
	camera.position = base_position + Vector3(n.x * offset_m.x, -n.y * offset_m.y, 0.0)
	camera.look_at(to_global(look_target), Vector3.UP)
