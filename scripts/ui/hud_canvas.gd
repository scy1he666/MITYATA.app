extends Control

const UiTokens := preload("res://scripts/ui/glass/ui_tokens.gd")
# Names below are kept for the screens; their values come from the shared tokens.
const AMBER := UiTokens.ACCENT      # accent (was amber)
const WHITE := UiTokens.TEXT_PRIMARY
const MUTED := UiTokens.TEXT_SECONDARY
const INK := UiTokens.BACKGROUND
const PANEL := Color(UiTokens.GLASS_PRIMARY, UiTokens.SURFACE_ALPHA_HIGH)
const HAIRLINE := UiTokens.HAIRLINE

var data: Dictionary
var area: Vector2
var _scale_factor := 1.0
var zoom := 1.0
var _origin: Vector2
var normal := ThemeDB.fallback_font
var heavy := FontVariation.new()
var racing := FontVariation.new()


func _ready() -> void:
	heavy.base_font = normal
	heavy.variation_embolden = 0.67
	racing.base_font = normal
	racing.variation_embolden = 1.05
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)


func begin() -> void:
	_scale_factor = maxf(0.01, minf(size.x / 1440.0, size.y / 810.0))
	area = size / _scale_factor
	zoom = 1.0
	origin(Vector2.ZERO)


func origin(point: Vector2) -> void:
	_origin = point
	draw_set_transform(point * _scale_factor, 0.0, Vector2.ONE * _scale_factor * zoom)


func text(value: String, x: float, y: float, px: int, color: Color = WHITE, face: Font = null, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := face if face != null else normal
	if align != HORIZONTAL_ALIGNMENT_LEFT:
		var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		x -= width if align == HORIZONTAL_ALIGNMENT_RIGHT else width * 0.5
	draw_string(font, Vector2(roundf(x), roundf(y)), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


# Rounded rectangle with continuous-looking corners, used across the interface.
func rounded(rect: Rect2, radius: float, color: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(roundi(radius))
	box.anti_aliasing = true
	draw_style_box(box, rect)


# Card: rounded rectangle whose radius never exceeds half of its shorter side.
func card(rect: Rect2, color: Color, radius: float = 12.0) -> void:
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	rounded(rect, r, color)
	# Thin light edge makes the surface read as glass rather than a flat block.
	# The edge fades with the fill, so a card that is fading in or out never shows a bare outline.
	rounded_outline(rect, r, Color(HAIRLINE, HAIRLINE.a * color.a))


func wedge(x: float, y: float, w: float, h: float, _rake: float, color: Color) -> void:
	# Slanted shapes were replaced by rounded cards; rake is kept only for call compatibility.
	card(Rect2(x, y, w, h), color, 12.0)


func keycap(value: String, x: float, y: float, w: float) -> void:
	rounded(Rect2(x, y, w, 24), 7.0, Color(0.07, 0.11, 0.16, 0.55))
	rounded_outline(Rect2(x, y, w, 24), 7.0, Color(1, 1, 1, 0.68))
	text(value, x + w * 0.5, y + 17, 13, WHITE, heavy, HORIZONTAL_ALIGNMENT_CENTER)


func rounded_outline(rect: Rect2, radius: float, color: Color) -> void:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = color
	box.set_border_width_all(2)
	box.set_corner_radius_all(roundi(radius))
	box.anti_aliasing = true
	draw_style_box(box, rect)


func logo(offset: Vector2, size_scale: float = 1.0) -> void:
	# Hand-drawn wordmark, using the same slant as the instrument cluster.
	draw_set_transform_matrix(Transform2D(
		_scale_factor * size_scale * Vector2(1.13, 0.0),
		_scale_factor * size_scale * Vector2(-0.32, 1.0), offset * _scale_factor
	))
	for i in 3:
		draw_rect(Rect2(i * 9, 0, 6 if i < 2 else 9, 20), AMBER)
	# M I T Y A T A
	draw_colored_polygon(PackedVector2Array([
		Vector2(33, 20), Vector2(33, 0), Vector2(40, 0), Vector2(45, 10),
		Vector2(50, 0), Vector2(57, 0), Vector2(57, 20), Vector2(51, 20),
		Vector2(51, 9), Vector2(46, 18), Vector2(44, 18), Vector2(39, 9), Vector2(39, 20)
	]), WHITE)
	draw_rect(Rect2(61, 0, 6, 20), WHITE)
	for x in [70, 131]:
		draw_rect(Rect2(x, 0, 19, 5), WHITE)
		draw_rect(Rect2(x + 6.5, 5, 6, 15), WHITE)
	draw_colored_polygon(PackedVector2Array([
		Vector2(90, 0), Vector2(97, 0), Vector2(102, 8), Vector2(107, 0), Vector2(114, 0),
		Vector2(105, 13), Vector2(105, 20), Vector2(99, 20), Vector2(99, 13)
	]), WHITE)
	for x in [110, 147]:
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, 20), Vector2(x + 8, 0), Vector2(x + 16, 0), Vector2(x + 24, 20),
			Vector2(x + 17.5, 20), Vector2(x + 12, 5), Vector2(x + 6.5, 20)
		]), WHITE)
		draw_rect(Rect2(x + 6, 12, 12, 4), WHITE)
	origin(Vector2.ZERO)
