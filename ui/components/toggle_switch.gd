@tool
class_name ToggleSwitch
extends BaseButton
## Mechanical toggle. The ON/OFF state is shown by a neon knob and slot, not by text.
## Uses BaseButton.button_pressed and the toggled signal.

const ACCENT := Color("#FF1F5A")
const HOUSING := Color(0.07, 0.09, 0.12, 0.85)
const KNOB_OFF := Color(0.24, 0.28, 0.33)
const STEEL := Color(0.62, 0.68, 0.74)
const CHAMFER := 7.0
const KNOB_CHAMFER := 4.0
const INSET := 6.0

## 0 = OFF (knob left), 1 = ON (knob right). Animated with a Tween.
var knob_t: float = 0.0:
	set(v):
		knob_t = v
		queue_redraw()
## Neon intensity of the slot and knob.
var glow_t: float = 0.0:
	set(v):
		glow_t = v
		queue_redraw()

var _tweens: Dictionary = {}


func _ready() -> void:
	toggle_mode = true
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(64.0, 32.0)
	knob_t = 1.0 if button_pressed else 0.0
	glow_t = knob_t
	toggled.connect(_on_toggled)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	resized.connect(queue_redraw)


func _on_toggled(on: bool) -> void:
	var target := 1.0 if on else 0.0
	_animate("knob_t", target, 0.32)
	_animate("glow_t", target, 0.32)


func _animate(prop: String, target: float, duration: float) -> void:
	if not is_inside_tree():
		set(prop, target)
		return
	var old: Tween = _tweens.get(prop, null)
	if old != null and old.is_valid():
		old.kill()
	var tw := create_tween()
	tw.tween_property(self, prop, target, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_tweens[prop] = tw


func _chamfer(r: Rect2, c: float) -> PackedVector2Array:
	var e := r.end
	return PackedVector2Array([
		Vector2(r.position.x + c, r.position.y),
		Vector2(e.x - c, r.position.y),
		Vector2(e.x, r.position.y + c),
		Vector2(e.x, e.y - c),
		Vector2(e.x - c, e.y),
		Vector2(r.position.x + c, e.y),
		Vector2(r.position.x, e.y - c),
		Vector2(r.position.x, r.position.y + c),
	])


func _draw() -> void:
	var w := size.x
	var h := size.y
	var mode := get_draw_mode()
	var engaged := mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_PRESSED \
		or mode == BaseButton.DRAW_HOVER_PRESSED

	# Housing: chamfered body with a hairline border.
	var housing := Rect2(2.0, 4.0, w - 4.0, h - 8.0)
	var housing_poly := _chamfer(housing, CHAMFER)
	draw_colored_polygon(housing_poly, HOUSING)
	var outline := housing_poly.duplicate()
	outline.append(housing_poly[0])
	draw_polyline(outline, Color(1.0, 1.0, 1.0, 0.18 + (0.12 if engaged else 0.0)), 1.0, true)

	# Slot: dark groove that lights up in accent when ON.
	var slot := Rect2(INSET + 2.0, h * 0.5 - 3.0, w - (INSET + 2.0) * 2.0, 6.0)
	draw_rect(slot, Color(0.0, 0.0, 0.0, 0.6).lerp(Color(ACCENT, 0.45), glow_t))

	# Knob: a chamfered block that travels between the two ends.
	var kw := w * 0.5 - INSET
	var kx := lerpf(INSET, w - INSET - kw, knob_t)
	var knob := Rect2(kx, INSET, kw, h - INSET * 2.0)
	if glow_t > 0.001:
		draw_colored_polygon(_chamfer(knob.grow(3.0), KNOB_CHAMFER + 2.0), Color(ACCENT, 0.25 * glow_t))
	var knob_col := KNOB_OFF.lerp(ACCENT, glow_t)
	draw_colored_polygon(_chamfer(knob, KNOB_CHAMFER), knob_col)
	# Mechanical grooves and a top edge highlight.
	for i in range(1, 4):
		var gx := knob.position.x + knob.size.x * float(i) / 4.0
		draw_line(Vector2(gx, knob.position.y + 5.0), Vector2(gx, knob.end.y - 5.0), Color(0.0, 0.0, 0.0, 0.25), 1.0)
	draw_line(Vector2(knob.position.x + 3.0, knob.position.y + 1.0), Vector2(knob.end.x - 3.0, knob.position.y + 1.0),
		Color(STEEL, 0.5), 1.0, true)

	if has_focus():
		draw_rect(Rect2(Vector2.ZERO, size), Color(ACCENT, 0.6), false, 1.0)
