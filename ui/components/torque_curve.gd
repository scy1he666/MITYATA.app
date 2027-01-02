@tool
class_name TorqueCurve
extends Control
## Live torque curve. Draws a gradient polyline with a translucent fill, a marker at the current rpm.
## The curve is rebuilt when torque_mult or rpm change.

const ACCENT := Color("#FF1F5A")
const ORANGE := Color("#FF7A00")
const TEXT_SECONDARY := Color("#8A96A3")
const TEXT_PRIMARY := Color("#F2F5F8")
const GRID := Color(1.0, 1.0, 1.0, 0.07)
const SAMPLES := 64
const PLOT_LEFT := 40.0
const PLOT_RIGHT := 12.0
const PLOT_TOP := 30.0
const PLOT_BOTTOM := 26.0
const CURVE_K := 1.4

@export var peak_torque: float = 95.0:
	set(v):
		peak_torque = maxf(v, 1.0)
		queue_redraw()
@export var peak_rpm: float = 4200.0:
	set(v):
		peak_rpm = v
		queue_redraw()
@export var idle_rpm: float = 900.0:
	set(v):
		idle_rpm = v
		queue_redraw()
@export var redline_rpm: float = 6500.0:
	set(v):
		redline_rpm = maxf(v, idle_rpm + 1.0)
		queue_redraw()
## Multiplier for the whole curve (tuning). Fixed scale is used so a higher multiplier visibly raises the curve.
@export var torque_mult: float = 1.0:
	set(v):
		torque_mult = maxf(v, 0.0)
		queue_redraw()
## Current engine speed, clamped to idle..redline. Drives the marker and the readout.
@export var rpm: float = 3000.0:
	set(v):
		rpm = clampf(v, idle_rpm, redline_rpm)
		queue_redraw()
@export var font_label: Font
@export var font_value: Font
## Caption above the plot.
@export var caption: String = "КРУТЯЩИЙ МОМЕНТ, Н·м"
## Fixed vertical ceiling in N·m. 0 = automatic from peak_torque.
@export var y_max_override: float = 0.0

## Optional curve source: Callable(rpm: float) -> float in N·m. When valid it replaces the built-in parabola.
var curve_fn: Callable


func set_curve_fn(fn: Callable) -> void:
	curve_fn = fn
	queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(320.0, 180.0)
	resized.connect(queue_redraw)


## Smoothly moves the marker to a new rpm. Use from code: torque.animate_rpm(6000.0).
func animate_rpm(target: float, duration: float = 0.3) -> void:
	var goal := clampf(target, idle_rpm, redline_rpm)
	UiTween.replace(self, &"rpm", func(tw: Tween) -> void:
		tw.tween_property(self, "rpm", goal, duration).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT))


## Smoothly changes torque_mult. Use from code: torque.animate_mult(1.2).
func animate_mult(target: float, duration: float = 0.4) -> void:
	var goal := maxf(target, 0.0)
	UiTween.replace(self, &"torque_mult", func(tw: Tween) -> void:
		tw.tween_property(self, "torque_mult", goal, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT))


func _font(f: Font) -> Font:
	return f if f != null else ThemeDB.fallback_font


## Torque in N·m at a given rpm, with torque_mult applied.
func torque_at(r: float) -> float:
	if curve_fn.is_valid():
		return float(curve_fn.call(r))
	var x := (r - peak_rpm) / (redline_rpm - idle_rpm)
	var shape := maxf(0.0, 1.0 - CURVE_K * x * x)
	return peak_torque * shape * torque_mult


func _draw() -> void:
	var px0 := PLOT_LEFT
	var px1 := size.x - PLOT_RIGHT
	var py0 := PLOT_TOP
	var py1 := size.y - PLOT_BOTTOM
	if px1 <= px0 or py1 <= py0:
		return
	var y_max := y_max_override if y_max_override > 0.0 else peak_torque * 1.25

	# Horizontal grid.
	for i in range(1, 4):
		var gy := lerpf(py1, py0, float(i) / 4.0)
		draw_line(Vector2(px0, gy), Vector2(px1, gy), GRID, 1.0, true)

	# Curve points.
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for i in range(SAMPLES + 1):
		var s := float(i) / float(SAMPLES)
		var r := lerpf(idle_rpm, redline_rpm, s)
		var tq := torque_at(r)
		var x := lerpf(px0, px1, s)
		var y := lerpf(py1, py0, clampf(tq / y_max, 0.0, 1.0))
		pts.append(Vector2(x, y))
		cols.append(ACCENT.lerp(ORANGE, s))

	# Translucent fill down to the baseline.
	var fill := pts.duplicate()
	fill.append(Vector2(px1, py1))
	fill.append(Vector2(px0, py1))
	draw_colored_polygon(fill, Color(ACCENT, 0.16))
	draw_polyline_colors(pts, cols, 2.0, true)

	# Marker at the current rpm.
	var rs := (rpm - idle_rpm) / (redline_rpm - idle_rpm)
	var mx := lerpf(px0, px1, rs)
	var my := lerpf(py1, py0, clampf(torque_at(rpm) / y_max, 0.0, 1.0))
	draw_line(Vector2(mx, py0), Vector2(mx, py1), Color(1.0, 1.0, 1.0, 0.25), 1.0, true)
	draw_circle(Vector2(mx, my), 8.0, Color(ACCENT, 0.3))
	draw_circle(Vector2(mx, my), 4.0, ACCENT)

	# Labels.
	draw_string(_font(font_label), Vector2(px0, 16.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		12, TEXT_SECONDARY)
	draw_string(_font(font_value), Vector2(px1 - 120.0, 18.0), "%d Н·м" % roundi(torque_at(rpm)),
		HORIZONTAL_ALIGNMENT_RIGHT, 120.0, 18, TEXT_PRIMARY)
	draw_string(_font(font_label), Vector2(px0, size.y - 8.0), str(roundi(idle_rpm)), HORIZONTAL_ALIGNMENT_LEFT,
		-1.0, 11, TEXT_SECONDARY)
	draw_string(_font(font_label), Vector2(px1 - 60.0, size.y - 8.0), str(roundi(redline_rpm)),
		HORIZONTAL_ALIGNMENT_RIGHT, 60.0, 11, TEXT_SECONDARY)
