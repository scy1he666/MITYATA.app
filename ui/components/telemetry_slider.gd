@tool
class_name TelemetrySlider
extends Control
## Custom slider: notches, an #FF1F5A -> #FF7A00 gradient fill, a skewed rhombus thumb.
## Mouse drag, click, and ui_left / ui_right keys. Emits value_changed only on user input.

signal value_changed(value: float)

const ACCENT := Color("#FF1F5A")
const ORANGE := Color("#FF7A00")
const TEXT_SECONDARY := Color("#8A96A3")
const TEXT_PRIMARY := Color("#F2F5F8")
const NOTCHES := 20
const FILL_STEPS := 48
const TRACK_PAD := 14.0
## Width reserved on the right for the numeric readout.
@export var readout_width: float = 72.0
const THUMB_SKEW := 3.0

@export var label: String = "":
	set(v):
		label = v
		queue_redraw()
@export var min_value: float = 0.0:
	set(v):
		min_value = v
		value = value
		queue_redraw()
@export var max_value: float = 1.0:
	set(v):
		max_value = maxf(v, min_value + 0.0001)
		value = value
		queue_redraw()
## Step for snapping and keyboard nudges. 0 means max_value - min_value divided by NOTCHES.
@export var step: float = 0.01:
	set(v):
		step = maxf(v, 0.0)
@export var value: float = 0.5:
	set(v):
		value = clampf(v, min_value, max_value)
		queue_redraw()
@export var font_label: Font
@export var font_value: Font
## Optional text formatter for the readout: Callable(value: float) -> String.
var format_value: Callable

var glow_t: float = 0.0:
	set(v):
		glow_t = v
		queue_redraw()

var _dragging: bool = false
var _tweens: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(240.0, 56.0)
	resized.connect(queue_redraw)
	mouse_entered.connect(_animate.bind("glow_t", 1.0, 0.3))
	mouse_exited.connect(_animate.bind("glow_t", 0.0, 0.3))
	focus_entered.connect(_animate.bind("glow_t", 1.0, 0.3))
	focus_exited.connect(_animate.bind("glow_t", 0.0, 0.3))


func _animate(prop: String, target: float, duration: float) -> void:
	if not is_inside_tree():
		set(prop, target)
		return
	var old: Tween = _tweens.get(prop, null)
	if old != null and old.is_valid():
		old.kill()
	var tw := create_tween()
	tw.tween_property(self, prop, target, duration).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	_tweens[prop] = tw


func _font(f: Font) -> Font:
	return f if f != null else ThemeDB.fallback_font


func _ratio() -> float:
	return (value - min_value) / (max_value - min_value)


func _grad(s: float) -> Color:
	return ACCENT.lerp(ORANGE, clampf(s, 0.0, 1.0))


func _track_x0() -> float:
	return TRACK_PAD


func _track_x1() -> float:
	return maxf(size.x - readout_width, _track_x0() + 1.0)


func _set_user_value(v: float) -> void:
	var nv := v
	if step > 0.0:
		nv = min_value + roundf((v - min_value) / step) * step
	nv = clampf(nv, min_value, max_value)
	if is_equal_approx(nv, value):
		return
	value = nv
	value_changed.emit(value)


func _set_from_x(px: float) -> void:
	var t := clampf((px - _track_x0()) / (_track_x1() - _track_x0()), 0.0, 1.0)
	_set_user_value(min_value + t * (max_value - min_value))


func _nudge(direction: float) -> void:
	var s := step if step > 0.0 else (max_value - min_value) / float(NOTCHES)
	_set_user_value(value + direction * s)


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_dragging = mb.pressed
		if mb.pressed:
			grab_focus()
			_set_from_x(mb.position.x)
		accept_event()
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _dragging:
		_set_from_x(mm.position.x)
		accept_event()
		return
	if event.is_action_pressed("ui_left"):
		_nudge(-1.0)
		accept_event()
	elif event.is_action_pressed("ui_right"):
		_nudge(1.0)
		accept_event()


func _draw() -> void:
	var x0 := _track_x0()
	var x1 := _track_x1()
	var y := size.y * 0.62
	var t := _ratio()
	var tx := lerpf(x0, x1, t)

	if label != "":
		draw_string(_font(font_label), Vector2(x0, 16.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14,
			TEXT_SECONDARY)

	# Hairline track and the glow under the filled part.
	draw_line(Vector2(x0, y), Vector2(x1, y), Color(1.0, 1.0, 1.0, 0.08), 1.0, true)
	if glow_t > 0.001 and tx > x0:
		draw_rect(Rect2(x0, y - 5.0, tx - x0, 10.0), Color(ACCENT, 0.12 * glow_t))

	# Notches: major every 5th, lit when at or below the value.
	for i in range(NOTCHES + 1):
		var s := float(i) / float(NOTCHES)
		var nx := lerpf(x0, x1, s)
		var half_h := 8.0 if i % 5 == 0 else 4.0
		var col := _grad(s) if s <= t + 0.0001 else Color(1.0, 1.0, 1.0, 0.18)
		draw_line(Vector2(nx, y - half_h), Vector2(nx, y + half_h), col, 1.0, true)

	# Gradient fill as thin bars.
	for i in range(FILL_STEPS):
		var s0 := float(i) / float(FILL_STEPS)
		var s1 := float(i + 1) / float(FILL_STEPS)
		if s0 >= t:
			break
		var xa := lerpf(x0, x1, s0)
		var xb := lerpf(x0, x1, minf(s1, t))
		draw_rect(Rect2(xa, y - 1.5, xb - xa, 3.0), _grad(s0))

	# Skewed rhombus thumb.
	var thumb := PackedVector2Array([
		Vector2(tx + THUMB_SKEW, y - 11.0),
		Vector2(tx + 8.0, y),
		Vector2(tx - THUMB_SKEW, y + 11.0),
		Vector2(tx - 8.0, y),
	])
	draw_colored_polygon(thumb, ACCENT)
	if has_focus():
		draw_rect(Rect2(Vector2.ZERO, size), Color(ACCENT, 0.5), false, 1.0)

	var readout := str(format_value.call(value)) if format_value.is_valid() else "%.2f" % value
	draw_string(_font(font_value), Vector2(x1 + 12.0, y + 6.0), readout, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 18,
		TEXT_PRIMARY)
