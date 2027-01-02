extends "res://scripts/ui/hud_canvas.gd"

const REDLINE := Color("#ff5848")  # kept: redline is a warning colour
const SCALE_MAX := 8000.0
var _red_zone := 7000.0
const START_DEG := 140.0
const SWEEP_DEG := 260.0
const DIAL_RADIUS := 86.0

var _speed := -1
var _rpm := -1
var _gear := ""
var _manual := false
var _angle := 0
var _needle := 0.0
var _last_angle := 0
var _drift_alpha := 0.0


func reset() -> void:
	_angle = 0
	_needle = 0.0
	_drift_alpha = 0.0
	queue_redraw()


func _process(dt: float) -> void:
	if _speed < 0 or not visible:
		return
	var previous := _needle
	var old_alpha := _drift_alpha
	_needle = lerpf(_needle,_rpm,1.0-exp(-dt*24.0))
	_drift_alpha = move_toward(_drift_alpha,1.0 if _angle!=0 else 0.0,dt*9.0)
	if absf(_needle-previous)>0.15 or _drift_alpha!=old_alpha:
		queue_redraw()


func refresh(snapshot: Dictionary) -> void:
	_red_zone = snapshot.limiter - 500.0
	var speed := clampi(roundi(snapshot.speed), 0, 999)
	var rpm := clampi(roundi(snapshot.rpm / 10.0) * 10, 0, 9000)
	var angle := roundi(snapshot.angle) if speed > (6 if _angle else 8) and absf(snapshot.angle) >= (3 if _angle else 5) else 0
	if _speed != speed or _rpm != rpm or _angle != angle or _gear != snapshot.gear or _manual != snapshot.manual:
		_speed = speed
		_rpm = rpm
		_gear = snapshot.gear
		_manual = snapshot.manual
		_angle = angle
		if angle:
			_last_angle = angle
		queue_redraw()


func _draw() -> void:
	if _speed < 0:
		return
	begin()
	# Speedometer block sits in the bottom-right corner at 60% scale.
	zoom = 0.6
	origin(area - Vector2(48, 44))
	_tachometer()
	_speedometer()
	zoom = 1.0
	if _drift_alpha>0.0:
		# Semi-transparent drift gauge centered at the bottom.
		zoom = 0.8
		origin(Vector2(area.x * 0.5, area.y - 46 + 68.0*pow(1.0-_drift_alpha,2.0)))
		_drift_meter()
		zoom = 1.0


func _dial_dir(value: float) -> Vector2:
	var t := deg_to_rad(START_DEG + SWEEP_DEG * clampf(value / SCALE_MAX, 0.0, 1.0))
	return Vector2(cos(t), sin(t))


func _tachometer() -> void:
	var center := Vector2(-372.0, -98.0)
	var start := deg_to_rad(START_DEG)
	var finish := deg_to_rad(START_DEG + SWEEP_DEG)
	draw_circle(center, DIAL_RADIUS, Color(INK, 0.45))
	draw_arc(center, DIAL_RADIUS, start, finish, 64, Color(WHITE, 0.7), 2.2, true)
	draw_arc(center, DIAL_RADIUS - 8.0, start, finish, 64, Color(WHITE, 0.22), 1.4, true)
	draw_arc(center, DIAL_RADIUS - 8.0, deg_to_rad(START_DEG + SWEEP_DEG * _red_zone / SCALE_MAX), finish, 20, REDLINE, 4.0, true)
	for i in 17:
		var value := i * 500.0
		var dir := _dial_dir(value)
		var major := i % 2 == 0
		var tint := REDLINE if value >= _red_zone else Color(WHITE, 0.92)
		draw_line(center + dir * (DIAL_RADIUS - (18.0 if major else 13.0)), center + dir * (DIAL_RADIUS - 3.0), tint, 2.0 if major else 1.2, true)
		if major:
			var p := center + dir * (DIAL_RADIUS - 34.0)
			text(str(int(value / 1000.0)), p.x, p.y + 6.0, 17, tint, heavy, HORIZONTAL_ALIGNMENT_CENTER)
	var needle := _dial_dir(_needle)
	draw_line(center - needle * 12.0, center + needle * (DIAL_RADIUS - 24.0), AMBER, 3.2, true)
	draw_circle(center, 6.5, AMBER)
	draw_circle(center, 2.6, INK)
	text("RPM", center.x, center.y + 20.0, 12, MUTED, heavy, HORIZONTAL_ALIGNMENT_CENTER)
	text("GEAR", center.x, center.y + 40.0, 10, MUTED, heavy, HORIZONTAL_ALIGNMENT_CENTER)
	text(_gear, center.x, center.y + 72.0, 28 if _gear.length() < 2 else 19, WHITE, heavy, HORIZONTAL_ALIGNMENT_CENTER)
	text("MT" if _manual else "AT", center.x + 22.0, center.y + 68.0, 11, MUTED, heavy)


func _speedometer() -> void:
	wedge(-252.0, -180.0, 252.0, 16.0, -22.0, Color(WHITE, 0.2))
	var fill := clampf(_needle/maxf(_red_zone+500,1),0.0,1.0)
	if fill>0.01:
		card(Rect2(-252,-180,252*fill,16),REDLINE if _needle>_red_zone else AMBER,8)
	text("%03d" % _speed, 0.0, -52.0, 126, WHITE, racing, HORIZONTAL_ALIGNMENT_RIGHT)
	text("км/ч", 0.0, -16.0, 26, Color(WHITE, 0.88), racing, HORIZONTAL_ALIGNMENT_RIGHT)


func _drift_meter() -> void:
	const HALF := 210.0
	const RADIUS := 520.0
	const BAND := 30.0
	const MAX_ANGLE := 60.0
	var sweep := asin(HALF / RADIUS)
	var center := Vector2(0.0, -RADIUS)
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 41:
		var t := lerpf(-sweep, sweep, i / 40.0)
		var dir := Vector2(sin(t), cos(t))
		outer.append(center + dir * (RADIUS + BAND * 0.5))
		inner.append(center + dir * (RADIUS - BAND * 0.5))
	inner.reverse()
	outer.append_array(inner)
	draw_colored_polygon(outer, Color(INK, 0.55))
	for tick in [[-0.93, REDLINE], [-0.82, WHITE], [-0.72, WHITE],
			[0.93, REDLINE], [0.82, WHITE], [0.72, WHITE]]:
		var t: float = tick[0] * sweep
		var dir := Vector2(sin(t), cos(t))
		draw_line(center + dir * (RADIUS - BAND * 0.36), center + dir * (RADIUS + BAND * 0.36),
			Color(tick[1], 0.9), 3.0, true)
	var t := clampf(float(_last_angle) / MAX_ANGLE, -1.0, 1.0) * sweep
	var dir := Vector2(sin(t), cos(t))
	var tangent := Vector2(cos(t), -sin(t))
	var tip := center + dir * (RADIUS - BAND * 0.5) + dir * 10.0
	var wing := tangent * 8.0
	draw_line(tip, tip - dir * 6.0 + wing, WHITE, 3.0, true)
	draw_line(tip, tip - dir * 6.0 - wing, WHITE, 3.0, true)
	text("%d°" % absi(_last_angle), 0.0, 9.0, 24, WHITE, heavy, HORIZONTAL_ALIGNMENT_CENTER)
