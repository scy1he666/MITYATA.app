class_name GarageUI
extends Control
## Garage screen: car carousel bottom-left, car data on the right over an edge fade (no boxed cards),
## three SegmentedBar gauges with the delta from stock, and a keyboard hint line at the bottom.
## Emits signals only; the parent swaps the 3D car and opens tuning, paint, or the menu.

signal on_car_changed(index: int)
signal on_choose(index: int)
signal on_tune
signal on_paint
signal on_back
signal on_tab_changed(tab: StringName)

const FONT_TITLE_PATH := "res://ui/fonts/Unbounded[wght].ttf"
const FONT_MONO_PATH := "res://ui/fonts/MartianMono[wdth,wght].ttf"
const FONT_SANS_PATH := "res://ui/fonts/Onest[wght].ttf"
const EDGE_FADE_SHADER := "res://ui/shaders/edge_fade.gdshader"

const BG := Color("#0B0F14")
const ACCENT := Color("#FF1F5A")
const TEXT_PRIMARY := Color("#F2F5F8")
const TEXT_SECONDARY := Color("#8A96A3")
const TEXT_MUTED := Color("#5E6A77")

const MARGIN := 48.0
const PANEL_W := 560.0
const PANEL_PAD := 40.0
const FADE_W := 640.0
const COL_W := 146.0
const CARD_SIZE := Vector2(200.0, 120.0)
const CARD_SPACING := 150.0
const CAROUSEL_H := 200.0
const CARD_TWEEN := 0.45
const INFO_OUT := 0.12
const INFO_IN := 0.28

const CARS := [
	{
		"name": "LADA 2107",
		"body": "СЕДАН",
		"card": "res://assets/menu/cars/lada_2107.png",
		"power": 71.0, "power_max": 300.0, "stock_power": 71.0,
		"torque": 156.0, "torque_max": 450.0, "stock_torque": 156.0,
		"mass": 1050.0, "mass_max": 2000.0, "stock_mass": 1050.0,
		"speed": "150 км/ч", "year": "с 1982", "drive": "Задний",
		"description": "Классический советский седан на заднем приводе. Простая механика, лёгкий кузов "
			+ "и большой запас для тюнинга: подвеска, мотор и трансмиссия меняются в мастерской.",
	},
]

var _font_title: Font
var _font_mono: Font
var _font_sans: Font

var _fade: ColorRect
var _right: Control
var _badge: StatusBadge
var _badge_label: Label
var _car_name: Label
var _car_body: Label
var _arcs: Array[SegmentedBar] = []
var _arc_values: Array[Label] = []
var _arc_deltas: Array[Label] = []
var _arc_captions: Array[Label] = []
var _bottom_values: Array[Label] = []
var _description: Label

var _tabs: Array[Button] = []
var _tab_index: int = 0
var _underline: ColorRect

var _carousel: Control
var _cards: Array[Control] = []
var _counter: Label
var _hint: RichTextLabel

var _index: int = 0
var _card_tweens: Dictionary = {}
var _info_tween: Tween
var _underline_tween: Tween


## Pulsing micro-badge: translucent fill, 1 px border, glowing dot that breathes.
class StatusBadge extends Control:
	const BADGE_ACCENT := Color("#FF1F5A")

	var pulse: float = 0.0:
		set(value):
			pulse = value
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(BADGE_ACCENT, 0.10 + 0.06 * pulse))
		draw_rect(r, Color(BADGE_ACCENT, 0.55), false, 1.0)
		var c := Vector2(12.0, size.y * 0.5)
		draw_circle(c, 6.0 + 5.0 * pulse, Color(BADGE_ACCENT, 0.25 * (1.0 - pulse)))
		draw_circle(c, 3.0, BADGE_ACCENT)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_font_title = _load_font(FONT_TITLE_PATH)
	_font_mono = _load_font(FONT_MONO_PATH)
	_font_sans = _load_font(FONT_SANS_PATH)

	_build_tabs()
	_build_right_panel()
	_build_carousel()
	_build_hint()

	resized.connect(_layout)
	_layout()
	_apply_car(false)
	_layout_cards(false)
	_start_badge_pulse()


func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	return null


func _label(parent: Control, txt: String, font: Font, px: int, col: Color, pos: Vector2, width: float = 0.0) -> Label:
	var l := Label.new()
	l.text = txt
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0.0:
		l.size = Vector2(width, 0.0)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if font != null:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


func _divider(parent: Control, pos: Vector2, height: float) -> void:
	var line := ColorRect.new()
	line.position = pos
	line.size = Vector2(1.0, height)
	line.color = Color(1.0, 1.0, 1.0, 0.12)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)


# ---------- Build ----------

func _build_tabs() -> void:
	var names := ["МАШИНЫ", "ЗАПЧАСТИ [RB]"]
	var x := MARGIN
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(x, 28.0)
		if _font_sans != null:
			b.add_theme_font_override("font", _font_sans)
		b.add_theme_font_size_override("font_size", 15)
		b.add_theme_color_override("font_color", TEXT_SECONDARY)
		b.add_theme_color_override("font_hover_color", TEXT_PRIMARY)
		add_child(b)
		b.pressed.connect(_set_tab.bind(i))
		_tabs.append(b)
		x += b.get_minimum_size().x + 32.0 if b.get_minimum_size().x > 0.0 else 140.0
	_underline = ColorRect.new()
	_underline.color = ACCENT
	_underline.size = Vector2(60.0, 2.0)
	_underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_underline)
	_set_tab(0, false)


func _set_tab(i: int, animated: bool = true) -> void:
	_tab_index = i
	for k in _tabs.size():
		var col := TEXT_PRIMARY if k == i else TEXT_SECONDARY
		_tabs[k].add_theme_color_override("font_color", col)
	var target := Vector2(_tabs[i].position.x, _tabs[i].position.y + _tabs[i].size.y + 2.0)
	var width := maxf(_tabs[i].size.x, 40.0)
	if _underline_tween != null and _underline_tween.is_valid():
		_underline_tween.kill()
	if animated and is_inside_tree():
		_underline_tween = create_tween().set_parallel(true)
		_underline_tween.tween_property(_underline, "position", target, 0.3) \
			.set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		_underline_tween.tween_property(_underline, "size:x", width, 0.3) \
			.set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	else:
		_underline.position = target
		_underline.size.x = width
	on_tab_changed.emit(&"cars" if i == 0 else &"parts")


func _build_right_panel() -> void:
	_fade = ColorRect.new()
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade_mat := ShaderMaterial.new()
	if ResourceLoader.exists(EDGE_FADE_SHADER):
		fade_mat.shader = load(EDGE_FADE_SHADER) as Shader
	fade_mat.set_shader_parameter("fade_color", BG)
	fade_mat.set_shader_parameter("strength", 0.92)
	_fade.material = fade_mat
	add_child(_fade)

	_right = Control.new()
	_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_right)

	_badge = StatusBadge.new()
	_badge.size = Vector2(176.0, 26.0)
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right.add_child(_badge)
	_badge_label = _label(_badge, "УСТАНОВЛЕНА", _font_sans, 12, ACCENT, Vector2(24.0, 4.0))

	_car_name = _label(_right, "", _font_title, 34, TEXT_PRIMARY, Vector2(0.0, 40.0))
	_car_body = _label(_right, "", _font_sans, 14, TEXT_SECONDARY, Vector2(0.0, 92.0))

	# Three gauges in open columns, separated by 1 px dividers.
	var captions := ["МОЩНОСТЬ", "ПИКОВЫЙ МОМЕНТ", "МАССА"]
	for i in 3:
		var x := float(i) * COL_W
		var arc := SegmentedBar.new()
		arc.segments = 22
		_right.add_child(arc)
		arc.custom_minimum_size = Vector2(COL_W, 100.0)
		arc.size = Vector2(COL_W, 100.0)
		arc.position = Vector2(x, 124.0)
		_arcs.append(arc)
		_arc_captions.append(_label(_right, captions[i], _font_sans, 11, TEXT_MUTED, Vector2(x, 232.0)))
		_arc_values.append(_label(_right, "", _font_mono, 18, TEXT_PRIMARY, Vector2(x, 252.0)))
		_arc_deltas.append(_label(_right, "", _font_sans, 11, TEXT_SECONDARY, Vector2(x, 280.0)))
		if i > 0:
			_divider(_right, Vector2(x - 12.0, 124.0), 170.0)

	# Bottom block: three columns, no boxes.
	var bottom_captions := ["СКОРОСТЬ", "ВЫПУСК", "ПРИВОД"]
	for i in 3:
		var x := float(i) * COL_W
		_label(_right, bottom_captions[i], _font_sans, 11, TEXT_MUTED, Vector2(x, 340.0))
		_bottom_values.append(_label(_right, "", _font_title, 18, TEXT_PRIMARY, Vector2(x, 362.0)))
		if i > 0:
			_divider(_right, Vector2(x - 12.0, 340.0), 44.0)

	_description = _label(_right, "", _font_sans, 14, TEXT_SECONDARY, Vector2(0.0, 430.0), PANEL_W - PANEL_PAD * 2.0)


func _build_carousel() -> void:
	_carousel = Control.new()
	_carousel.clip_contents = true
	_carousel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_carousel)

	for i in CARS.size():
		var card := Control.new()
		card.size = CARD_SIZE
		card.pivot_offset = CARD_SIZE * 0.5
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.gui_input.connect(_on_card_input.bind(i))
		_carousel.add_child(card)

		var tex := TextureRect.new()
		tex.texture = load(CARS[i]["card"]) as Texture2D if ResourceLoader.exists(CARS[i]["card"]) else null
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex.size = CARD_SIZE
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(tex)

		var edge := ColorRect.new()
		edge.name = "Edge"
		edge.color = ACCENT
		edge.position = Vector2(0.0, CARD_SIZE.y - 2.0)
		edge.size = Vector2(CARD_SIZE.x, 2.0)
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(edge)

		_cards.append(card)

	_counter = _label(self, "", _font_mono, 13, TEXT_SECONDARY, Vector2.ZERO)


func _build_hint() -> void:
	_hint = RichTextLabel.new()
	_hint.bbcode_enabled = true
	_hint.fit_content = true
	_hint.scroll_active = false
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.text = "[color=#FF1F5A]ЛКМ[/color] Вращать     [color=#FF1F5A]←→[/color] Машины     " \
		+ "[color=#FF1F5A]ENTER[/color] Выбрать     [color=#FF1F5A]T[/color] Тюнинг     " \
		+ "[color=#FF1F5A]P[/color] Цвет     [color=#FF1F5A]ESC[/color] Назад"
	_hint.add_theme_font_override("normal_font", _font_sans)
	_hint.add_theme_font_size_override("normal_font_size", 13)
	_hint.add_theme_color_override("default_color", TEXT_SECONDARY)
	add_child(_hint)


# ---------- Layout ----------

func _layout() -> void:
	if _fade == null:
		return
	_fade.position = Vector2(size.x - FADE_W, 0.0)
	_fade.size = Vector2(FADE_W, size.y)
	_right.position = Vector2(size.x - PANEL_W + PANEL_PAD, 150.0)
	_right.size = Vector2(PANEL_W - PANEL_PAD * 2.0, size.y - 260.0)
	_carousel.position = Vector2(MARGIN, size.y - CAROUSEL_H - 96.0)
	_carousel.size = Vector2(FADE_W * 0.55, CAROUSEL_H)
	_counter.position = Vector2(MARGIN, _carousel.position.y + CAROUSEL_H + 4.0)
	_hint.position = Vector2(MARGIN, size.y - 40.0)
	_hint.size = Vector2(size.x - MARGIN * 2.0, 24.0)
	_layout_cards(false)


# ---------- Car data ----------

func _apply_car(animated: bool) -> void:
	var data: Dictionary = CARS[_index]
	_car_name.text = data["name"]
	_car_body.text = data["body"]
	_badge_label.text = "УСТАНОВЛЕНА"
	_description.text = data["description"]
	_bottom_values[0].text = data["speed"]
	_bottom_values[1].text = data["year"]
	_bottom_values[2].text = data["drive"]
	_counter.text = "%02d/%02d" % [_index + 1, CARS.size()]

	_set_gauge(0, float(data["power"]), float(data["power_max"]), float(data["stock_power"]), "л.с.", animated)
	_set_gauge(1, float(data["torque"]), float(data["torque_max"]), float(data["stock_torque"]), "Н·м", animated)
	_set_gauge(2, float(data["mass"]), float(data["mass_max"]), float(data["stock_mass"]), "кг", animated)


func _set_gauge(i: int, cur: float, max_value: float, stock: float, unit: String, animated: bool) -> void:
	_arcs[i].ratio = clampf(cur / max_value, 0.0, 1.0)
	var delta := cur - stock
	var sign_txt := "±" if absf(delta) < 0.5 else ("+" if delta > 0.0 else "")
	var delta_txt := "%s0 от стока" % sign_txt if absf(delta) < 0.5 else "%s%d от стока" % [sign_txt, roundi(delta)]
	_arc_deltas[i].text = delta_txt
	var label := _arc_values[i]
	var fmt := "%d/%d " + unit
	if animated:
		var start := float(label.get_meta("shown", cur))
		UiTween.replace(self, StringName("gauge_%d" % i), func(tw: Tween) -> void:
			tw.tween_method(func(v: float) -> void: label.text = fmt % [roundi(v), roundi(max_value)],
				start, cur, 0.6).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT))
		label.set_meta("shown", cur)
	else:
		label.text = fmt % [roundi(cur), roundi(max_value)]
		label.set_meta("shown", cur)


# ---------- Carousel ----------

func _layout_cards(animated: bool) -> void:
	var cx := _carousel.size.x * 0.5
	var cy := _carousel.size.y * 0.5 + 10.0
	for i in _cards.size():
		var card := _cards[i]
		var off := i - _index
		var active := off == 0
		var near := absi(off) <= 2
		var pos := Vector2(cx - CARD_SIZE.x * 0.5 + float(off) * CARD_SPACING,
			cy - CARD_SIZE.y * 0.5 - (12.0 if active else 0.0))
		var scl := Vector2.ONE if active else Vector2(0.8, 0.8)
		var rot := deg_to_rad(-2.5) if active else deg_to_rad(-6.0 * float(off))
		var alpha := (1.0 if active else 0.45) if near else 0.0
		var edge_alpha := 1.0 if active else 0.0
		card.z_index = 2 if active else 0
		card.mouse_filter = Control.MOUSE_FILTER_STOP if near else Control.MOUSE_FILTER_IGNORE
		if animated and is_inside_tree():
			_tween_card(i, card, pos, scl, rot, alpha, edge_alpha)
		else:
			card.position = pos
			card.scale = scl
			card.rotation = rot
			card.modulate.a = alpha
			card.get_node("Edge").modulate.a = edge_alpha


func _tween_card(i: int, card: Control, pos: Vector2, scl: Vector2, rot: float, alpha: float, edge_alpha: float) -> void:
	var old: Tween = _card_tweens.get(i, null)
	if old != null and old.is_valid():
		old.kill()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(card, "position", pos, CARD_TWEEN).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "scale", scl, CARD_TWEEN).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "rotation", rot, CARD_TWEEN).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate:a", alpha, CARD_TWEEN).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	tw.tween_property(card.get_node("Edge"), "modulate:a", edge_alpha, CARD_TWEEN) \
		.set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	_card_tweens[i] = tw


func _select(new_index: int, animated: bool = true) -> void:
	var n := CARS.size()
	var target := wrapi(new_index, 0, n)
	if target == _index and animated:
		return
	_index = target
	_layout_cards(animated)
	_swap_info(animated)
	on_car_changed.emit(_index)


func _go(direction: int) -> void:
	_select(_index + direction)


func _on_card_input(event: InputEvent, i: int) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
		_select(i)
		accept_event()


## Fades the text block out, swaps the data, fades back in.
func _swap_info(animated: bool) -> void:
	if not animated or not is_inside_tree():
		_apply_car(false)
		return
	if _info_tween != null and _info_tween.is_valid():
		_info_tween.kill()
	_info_tween = create_tween()
	_info_tween.tween_property(_right, "modulate:a", 0.0, INFO_OUT).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_IN)
	_info_tween.tween_callback(_apply_car.bind(true))
	_info_tween.tween_property(_right, "modulate:a", 1.0, INFO_IN).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)


# ---------- Motion ----------

func _start_badge_pulse() -> void:
	var tw := create_tween().set_loops()
	tw.tween_property(_badge, "pulse", 1.0, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_badge, "pulse", 0.0, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# ---------- Input ----------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left"):
		_go(-1)
	elif event.is_action_pressed("ui_right"):
		_go(1)
	elif event.is_action_pressed("ui_accept"):
		on_choose.emit(_index)
	else:
		var key := event as InputEventKey
		if key == null or not key.pressed or key.echo:
			return
		match key.keycode:
			KEY_T:
				on_tune.emit()
			KEY_P:
				on_paint.emit()
			KEY_ESCAPE:
				on_back.emit()
			_:
				return
	get_viewport().set_input_as_handled()
