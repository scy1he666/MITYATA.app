@tool
class_name KineticMenuItem
extends Control
## Menu row without a box: text, a skewed laser bar when active, chevrons and a hover shift.

signal activated(id: StringName)

const ACCENT := Color("#FF1F5A")
const TEXT_PRIMARY := Color("#F2F5F8")
const TEXT_SECONDARY := Color("#8A96A3")
const HOVER_SHIFT := 14.0
const BAR_HALF := 20.0
const SKEW := 8.0
const TEXT_X := 52.0

@export var id: StringName = &""
@export var title: String = "":
	set(value):
		title = value
		queue_redraw()
@export var subtitle: String = "":
	set(value):
		subtitle = value
		queue_redraw()
@export var font_title: Font
@export var font_sub: Font
@export var active: bool = false:
	set(value):
		active = value
		_animate("_active_t", 1.0 if value else 0.0, 0.45)

var _hover_t: float = 0.0:
	set(value):
		_hover_t = value
		queue_redraw()
var _active_t: float = 0.0:
	set(value):
		_active_t = value
		queue_redraw()
var _tweens: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(320.0, 64.0)
	_active_t = 1.0 if active else 0.0
	mouse_entered.connect(_animate.bind("_hover_t", 1.0, 0.35))
	mouse_exited.connect(_animate.bind("_hover_t", 0.0, 0.35))
	focus_entered.connect(_animate.bind("_hover_t", 1.0, 0.35))
	focus_exited.connect(_animate.bind("_hover_t", 0.0, 0.35))
	resized.connect(queue_redraw)


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
		_activate()
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		_activate()
		accept_event()


func _activate() -> void:
	grab_focus()
	activated.emit(id)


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


func _draw() -> void:
	var w := size.x
	var h := size.y
	var mid := h * 0.5
	var engage := maxf(_hover_t, _active_t)
	var text_x := TEXT_X + HOVER_SHIFT * _hover_t
	var text_w := maxf(w - text_x - 48.0, 1.0)
	var font_t := _font(font_title)
	var font_s := _font(font_sub)

	# Laser: a skewed bar on the left edge and a thin line along the bottom; both grow with _active_t.
	if _active_t > 0.001:
		var half := BAR_HALF * _active_t
		var bar := PackedVector2Array([
			Vector2(SKEW, mid - half),
			Vector2(SKEW + 4.0, mid - half),
			Vector2(4.0, mid + half),
			Vector2(0.0, mid + half),
		])
		draw_colored_polygon(bar, Color(ACCENT, 0.3 * _active_t))
		draw_line(Vector2(0.0, h - 1.0), Vector2(w * _active_t, h - 1.0), Color(ACCENT, 0.6 * _active_t), 1.5, true)

	# Chevrons: "<" before the text, ">" at the right edge.
	if engage > 0.001:
		var lx := text_x - 26.0
		draw_polyline(PackedVector2Array([Vector2(lx + 6.0, mid - 7.0), Vector2(lx, mid), Vector2(lx + 6.0, mid + 7.0)]),
			Color(TEXT_PRIMARY, 0.9 * engage), 2.0, true)
		var rx := w - 24.0
		var right_col := ACCENT if active else TEXT_PRIMARY
		draw_polyline(PackedVector2Array([Vector2(rx, mid - 7.0), Vector2(rx + 6.0, mid), Vector2(rx, mid + 7.0)]),
			Color(right_col, 0.9 * engage), 2.0, true)

	var title_col := TEXT_SECONDARY.lerp(TEXT_PRIMARY, engage)
	draw_string(font_t, Vector2(text_x, mid - 2.0), title, HORIZONTAL_ALIGNMENT_LEFT, text_w, 24, title_col)
	draw_string(font_s, Vector2(text_x, mid + 18.0), subtitle, HORIZONTAL_ALIGNMENT_LEFT, text_w, 13,
		Color(TEXT_SECONDARY, 0.9))

	if has_focus():
		draw_rect(Rect2(Vector2.ZERO, size), Color(ACCENT, 0.5), false, 1.0)
