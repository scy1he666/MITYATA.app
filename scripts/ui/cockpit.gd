extends "res://scripts/ui/hud_canvas.gd"

const MAP_SCALE := 0.315
var _course := PackedVector2Array()
var _car_pos := Vector2.ZERO
var _heading := Vector2.UP
var _show_course := false
var _length_label := ""
var _instrument_shade := GradientTexture2D.new()


func _ready() -> void:
	super()
	var shade := Gradient.new()
	shade.colors = PackedColorArray([Color(INK, 0.77), Color(INK, 0.0)])
	shade.add_point(0.58, Color(INK, 0.72))
	shade.add_point(0.80, Color(INK, 0.28))
	_instrument_shade.fill = GradientTexture2D.FILL_RADIAL
	_instrument_shade.fill_from = Vector2(0.5, 0.5)
	_instrument_shade.fill_to = Vector2(1.0, 0.5)
	_instrument_shade.width = 256
	_instrument_shade.height = 192
	_instrument_shade.gradient = shade


func set_route(points: Array[Vector3]) -> void:
	_course.clear()
	var length := 0.0
	for i in range(1,points.size()):
		length += points[i-1].distance_to(points[i])
	_length_label = ("%.1f км" % (length/1000.0)).replace(".",",")
	for i in range(0,points.size(),4):
		_course.append(Vector2(points[i].x,points[i].z)*MAP_SCALE)


func refresh(snapshot: Dictionary) -> void:
	if not _course.is_empty():
		var p := Vector2(snapshot.position.x,snapshot.position.z)*MAP_SCALE
		var heading := Vector2(snapshot.forward.x,snapshot.forward.z).normalized()
		var shown: bool = snapshot.markings and not snapshot.debug
		if shown != _show_course or p.distance_squared_to(_car_pos)>0.04 or heading.distance_squared_to(_heading)>0.0001:
			_show_course = shown
			_car_pos = p
			_heading = heading
			queue_redraw()
	if data.is_empty():
		queue_redraw()
	data = snapshot


func _draw() -> void:
	if data.is_empty():
		return
	begin()
	# Soft vignette keeps the readouts legible on snow or in the free camera.
	var dark := Color(0.018, 0.041, 0.085, 0.82)  # kept: matches the instrument cluster
	var clear := Color(dark, 0.0)
	draw_polygon(PackedVector2Array([
		Vector2(0, area.y - 215), Vector2(area.x, area.y - 215), area, Vector2(0, area.y)
	]), PackedColorArray([clear, clear, dark, dark]))
	draw_texture_rect(_instrument_shade, Rect2(area - Vector2(430, 240), Vector2(560, 320)), false)

	if _show_course:
		_draw_course()


func _draw_course() -> void:
	origin(Vector2(148,area.y-134))
	card(Rect2(-112,-91,224,184),Color(INK,0.78),20)
	text("Winter Drift",-90,-60,17,WHITE,heavy)
	text(_length_label,90,-60,15,MUTED,normal,HORIZONTAL_ALIGNMENT_RIGHT)
	origin(Vector2(148,area.y-122))
	draw_polyline(_course,Color(INK,0.92),9.0,true)
	draw_polyline(_course,Color(WHITE,0.90),3.7,true)
	draw_circle(_course[-1],5.0,AMBER)
	var p := _car_pos.clamp(Vector2(-99,-63),Vector2(99,68))
	var right := _heading.orthogonal()
	draw_circle(p,12.0,INK)
	draw_colored_polygon(PackedVector2Array([p+_heading*10.0,p+right*7.0-_heading*7.0,p-_heading*4.0,p-right*7.0-_heading*7.0]),AMBER)
