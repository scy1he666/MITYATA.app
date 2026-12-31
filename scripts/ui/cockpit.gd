extends "res://scripts/ui/hud_canvas.gd"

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


func refresh(snapshot: Dictionary) -> void:
	if data.is_empty():
		queue_redraw()
	data = snapshot


func _draw() -> void:
	if data.is_empty():
		return
	begin()
	# Soft vignette keeps the readouts legible on snow or in the free camera.
	var dark := Color(0.018, 0.041, 0.085, 0.82)
	var clear := Color(dark, 0.0)
	draw_polygon(PackedVector2Array([
		Vector2(0, area.y - 215), Vector2(area.x, area.y - 215), area, Vector2(0, area.y)
	]), PackedColorArray([clear, clear, dark, dark]))
	draw_texture_rect(_instrument_shade, Rect2(area - Vector2(430, 240), Vector2(560, 320)), false)
