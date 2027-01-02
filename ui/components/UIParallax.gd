class_name UIParallax
extends Control
## Mouse parallax for one UI layer. Amplitude by depth: Far 2 px, Mid 6 px, Near 12 px.
## Put it on a Control that is a direct child of a plain Control (not a container: containers
## set the position of their children, so the offset would be overwritten).

const AMPLITUDE_PX := [2.0, 6.0, 12.0]

@export_enum("Far", "Mid", "Near") var depth: int = 1
## When true the layer moves against the pointer, which reads as depth.
@export var invert: bool = true
@export var follow_speed: float = 5.0
@export var enabled: bool = true

var _base_position := Vector2.ZERO
var _applied := Vector2.ZERO
var _current := Vector2.ZERO


func _ready() -> void:
	_base_position = position
	item_rect_changed.connect(_on_rect_changed)


func _process(delta: float) -> void:
	var target := _pointer_normalized() if enabled else Vector2.ZERO
	_current = _current.lerp(target, clampf(delta * follow_speed, 0.0, 1.0))
	var amp: float = AMPLITUDE_PX[clampi(depth, 0, AMPLITUDE_PX.size() - 1)]
	var dir := -1.0 if invert else 1.0
	_applied = _current * amp * dir
	position = _base_position + _applied


## Keeps the base position correct when the layout moves the control (resize, anchors).
func _on_rect_changed() -> void:
	_base_position = position - _applied


func _pointer_normalized() -> Vector2:
	var vp := get_viewport()
	var rect := vp.get_visible_rect()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return Vector2.ZERO
	var m := vp.get_mouse_position()
	var n := (m / rect.size) * 2.0 - Vector2.ONE
	return Vector2(clampf(n.x, -1.0, 1.0), clampf(n.y, -1.0, 1.0))
