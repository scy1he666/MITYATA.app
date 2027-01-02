@tool
class_name SegmentedBar
extends Control
## Tachometer-style segmented gauge: an arc of 20–24 notches, lit up to ratio (0..1).
## Lit notches glow; the fill eases with a Tween when ratio changes.

const COLOR_LOW := Color("#FF7A00")
const COLOR_HIGH := Color("#FF1F5A")
const OFF_COLOR := Color(1.0, 1.0, 1.0, 0.12)
const START_DEG := 150.0
const SWEEP_DEG := 240.0

@export_range(8, 40, 1) var segments: int = 22:
	set(value):
		segments = clampi(value, 8, 40)
		queue_redraw()
@export_range(0.0, 1.0) var ratio: float = 0.0:
	set(value):
		ratio = clampf(value, 0.0, 1.0)
		if is_inside_tree():
			_tween_display(ratio)
		else:
			display_ratio = ratio

## Ratio currently drawn. Animated toward `ratio`.
var display_ratio: float = 0.0:
	set(value):
		display_ratio = value
		queue_redraw()

var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(200.0, 130.0)
	display_ratio = ratio
	resized.connect(queue_redraw)


func _tween_display(target: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "display_ratio", target, 0.45).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	var r := minf(size.x * 0.5 / 0.87, size.y / 1.5)
	if r <= 1.0:
		return
	var center := Vector2(size.x * 0.5, r)
	var r_in := r * 0.72
	var lit_count := display_ratio * float(segments)

	for i in segments:
		var t := float(i) / float(segments - 1)
		var ang := deg_to_rad(START_DEG + SWEEP_DEG * t)
		var dir := Vector2(cos(ang), sin(ang))
		var a := center + dir * r_in
		var b := center + dir * r
		if float(i) < lit_count:
			var col := COLOR_LOW.lerp(COLOR_HIGH, t)
			draw_line(a, b, Color(col, 0.25), 6.0, true)
			draw_line(a, b, col, 3.0, true)
		else:
			draw_line(a, b, OFF_COLOR, 2.0, true)
