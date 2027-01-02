class_name MainMenu
extends Control
## Main menu: kinetic list on the left, logo top-left, floating glass telemetry bottom-right.
## Works with the mouse (hover, click) and the keyboard (ui_up / ui_down / ui_accept).
## Emits signals only; the parent decides what each action does.

signal on_start_track
signal on_open_garage
signal on_open_map
signal on_open_settings
signal on_quit

const FONT_TITLE_PATH := "res://ui/fonts/Unbounded[wght].ttf"
const FONT_MONO_PATH := "res://ui/fonts/MartianMono[wdth,wght].ttf"
const FONT_SANS_PATH := "res://ui/fonts/Onest[wght].ttf"
const GLASS_SHADER_PATH := "res://ui/shaders/liquid_glass.gdshader"

const ACCENT := Color("#FF1F5A")
const TEXT_PRIMARY := Color("#F2F5F8")
const TEXT_SECONDARY := Color("#8A96A3")

const MARGIN := 48.0
const MENU_ORIGIN := Vector2(MARGIN, 190.0)
const ITEM_STEP := 84.0
const ITEM_SIZE := Vector2(380.0, 64.0)
const PANEL_SIZE := Vector2(360.0, 168.0)
const FLOAT_AMPLITUDE := 6.0
const FLOAT_HALF_PERIOD := 2.6
const STAGGER := 0.07
const ENTRY_TIME := 0.5
const ENTRY_OFFSET := 40.0

const ITEMS := [
	{"id": &"track", "title": "На трассу", "subtitle": "Полигон · Асфальт"},
	{"id": &"garage", "title": "Гараж", "subtitle": "Выбор машины и тюнинг"},
	{"id": &"map", "title": "Карта", "subtitle": "Полигон < >"},
	{"id": &"settings", "title": "Настройки", "subtitle": "Звук и движение камеры"},
	{"id": &"quit", "title": "Выход", "subtitle": "Закрыть игру"},
]

var _font_title: Font
var _font_mono: Font
var _font_sans: Font

var _logo: RichTextLabel
var _menu: Control
var _items: Array[KineticMenuItem] = []
var _index: int = 0

var _panel: ColorRect
var _panel_base: Vector2 = Vector2.ZERO
var _float_tween: Tween
var _entry_tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_font_title = _load_font(FONT_TITLE_PATH)
	_font_mono = _load_font(FONT_MONO_PATH)
	_font_sans = _load_font(FONT_SANS_PATH)

	_build_logo()
	_build_menu()
	_build_telemetry()

	resized.connect(_layout)
	_layout()
	_set_index(0)
	_play_entry()


func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	return null


# ---------- Build ----------

func _build_logo() -> void:
	_logo = RichTextLabel.new()
	_logo.bbcode_enabled = true
	_logo.fit_content = true
	_logo.scroll_active = false
	_logo.autowrap_mode = TextServer.AUTOWRAP_OFF
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.text = "[color=#FF1F5A]///[/color] MITYATA"
	_logo.position = Vector2(MARGIN, 40.0)
	_logo.add_theme_font_override("normal_font", _font_title)
	_logo.add_theme_font_size_override("normal_font_size", 30)
	_logo.add_theme_color_override("default_color", TEXT_PRIMARY)
	add_child(_logo)


func _build_menu() -> void:
	_menu = Control.new()
	_menu.position = MENU_ORIGIN
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_menu)

	for i in ITEMS.size():
		var data: Dictionary = ITEMS[i]
		var item := KineticMenuItem.new()
		item.id = data["id"]
		item.title = data["title"]
		item.subtitle = data["subtitle"]
		item.font_title = _font_title
		item.font_sub = _font_sans
		item.position = _item_base(i)
		_menu.add_child(item)
		# Navigation is keyboard-driven from this screen, so items do not take focus.
		item.focus_mode = Control.FOCUS_NONE
		item.size = ITEM_SIZE
		item.modulate.a = 0.0
		item.mouse_entered.connect(_on_item_hover.bind(i))
		item.activated.connect(_on_item_clicked.bind(i))
		_items.append(item)


func _build_telemetry() -> void:
	_panel = ColorRect.new()
	_panel.size = PANEL_SIZE
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var mat := ShaderMaterial.new()
	if ResourceLoader.exists(GLASS_SHADER_PATH):
		mat.shader = load(GLASS_SHADER_PATH) as Shader
	mat.set_shader_parameter("rect_size", PANEL_SIZE)
	mat.set_shader_parameter("chamfer", 16.0)
	mat.set_shader_parameter("blur_lod", 2.5)
	mat.set_shader_parameter("refraction", 10.0)
	mat.set_shader_parameter("chromatic", 2.5)
	_panel.material = mat
	_panel.resized.connect(func() -> void: mat.set_shader_parameter("rect_size", _panel.size))
	add_child(_panel)

	_text(_panel, "LADA 2107", _font_title, 20, TEXT_PRIMARY, Vector2(20.0, 16.0))
	_text(_panel, "СЕДАН / RWD", _font_sans, 13, TEXT_SECONDARY, Vector2(20.0, 46.0))

	var rule := ColorRect.new()
	rule.position = Vector2(20.0, 76.0)
	rule.size = Vector2(PANEL_SIZE.x - 40.0, 1.0)
	rule.color = Color(1.0, 1.0, 1.0, 0.12)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(rule)

	var stats := [
		["1050", "КГ", 20.0],
		["156", "Н·М", 140.0],
		["52°", "ВЫВОРОТ", 260.0],
	]
	for s in stats:
		_text(_panel, s[0], _font_mono, 24, TEXT_PRIMARY, Vector2(s[2], 90.0))
		_text(_panel, s[1], _font_sans, 11, TEXT_SECONDARY, Vector2(s[2], 124.0))


func _text(parent: Control, txt: String, font: Font, px: int, col: Color, pos: Vector2) -> Label:
	var l := Label.new()
	l.text = txt
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font != null:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l


# ---------- Layout and motion ----------

func _item_base(i: int) -> Vector2:
	return Vector2(0.0, ITEM_STEP * float(i))


func _layout() -> void:
	if _panel == null:
		return
	_panel_base = Vector2(size.x - PANEL_SIZE.x - MARGIN, size.y - PANEL_SIZE.y - MARGIN)
	_start_float()


func _start_float() -> void:
	if _float_tween != null and _float_tween.is_valid():
		_float_tween.kill()
	_panel.position = _panel_base
	_float_tween = create_tween().set_loops()
	_float_tween.tween_property(_panel, "position:y", _panel_base.y - FLOAT_AMPLITUDE, FLOAT_HALF_PERIOD) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_float_tween.tween_property(_panel, "position:y", _panel_base.y, FLOAT_HALF_PERIOD) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _play_entry() -> void:
	if _entry_tween != null and _entry_tween.is_valid():
		_entry_tween.kill()
	_entry_tween = create_tween().set_parallel(true)
	for i in _items.size():
		var item := _items[i]
		var base := _item_base(i)
		item.position = base + Vector2(-ENTRY_OFFSET, 0.0)
		var delay := STAGGER * float(i)
		_entry_tween.tween_property(item, "modulate:a", 1.0, ENTRY_TIME) \
			.set_delay(delay).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		_entry_tween.tween_property(item, "position", base, ENTRY_TIME) \
			.set_delay(delay).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)


# ---------- Selection and actions ----------

func _set_index(i: int) -> void:
	_index = wrapi(i, 0, _items.size())
	for k in _items.size():
		_items[k].active = (k == _index)


func _on_item_hover(i: int) -> void:
	_set_index(i)


func _on_item_clicked(_id: StringName, i: int) -> void:
	_set_index(i)
	_activate(i)


func _activate(i: int) -> void:
	match _items[i].id:
		&"track":
			on_start_track.emit()
		&"garage":
			on_open_garage.emit()
		&"map":
			on_open_map.emit()
		&"settings":
			on_open_settings.emit()
		&"quit":
			on_quit.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_down"):
		_set_index(_index + 1)
	elif event.is_action_pressed("ui_up"):
		_set_index(_index - 1)
	elif event.is_action_pressed("ui_accept"):
		_activate(_index)
	else:
		return
	get_viewport().set_input_as_handled()
