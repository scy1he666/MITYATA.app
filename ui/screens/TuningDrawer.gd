class_name TuningDrawer
extends Control
## Left-side tuning console. It slides in over the garage; it is not a modal box.
## Parameter keys match scripts/vehicle/tuning.gd (torque, final_drive, shift, lock, preload_nm),
## so the parent can pass the result through. The TorqueCurve shows wheel torque in the reference gear
## and redraws while the sliders move. Emits signals only; the game logic stays in the parent.

signal save_requested(params: Dictionary)
signal cancel_requested
signal reset_requested

const GLASS_SHADER := "res://ui/shaders/liquid_glass.gdshader"
const FONT_TITLE := "res://ui/fonts/Unbounded[wght].ttf"
const FONT_MONO := "res://ui/fonts/MartianMono[wdth,wght].ttf"
const FONT_SANS := "res://ui/fonts/Onest[wght].ttf"

const ACCENT := Color("#FF1F5A")
const ORANGE := Color("#FF7A00")
const SUCCESS := Color("#82E9BC")
const TEXT_PRIMARY := Color("#F2F5F8")
const TEXT_SECONDARY := Color("#8A96A3")
const TEXT_MUTED := Color("#5E6A77")

const DRAWER_W := 460.0
const PAD := 28.0
const INNER_W := 404.0
const PAGE_Y := 326.0
const SLIDE_TIME := 0.45
const PARAM_TWEEN := 0.45
const EPS := 0.001

const TAB_TITLES := ["Двигатель", "Передачи", "Подвеска", "Шины и тормоза", "Очки"]

# Factory data from resources/vehicles/lada.tres. Sampling matches drivetrain.gd (one sample per 1000 rpm).
const FACTORY_TORQUE := [70.0, 95.0, 115.0, 120.0, 118.0, 112.0, 105.0, 95.0, 80.0]
const PEAK_TORQUE := 120.0
const IDLE_RPM := 850.0
const LIMITER_RPM := 6000.0
const MARKER_RPM := 3000.0
const GEAR_REF := 2.10  # 2nd gear, lada.tres gears[1]

const FACTORY := {"torque": 100.0, "final_drive": 4.30, "shift": 200.0, "lock": 25.0, "preload_nm": 55.0}
const LIMITS := {
	"torque": [65.0, 130.0, 1.0],
	"final_drive": [2.5, 5.5, 0.01],
	"shift": [60.0, 400.0, 5.0],
	"lock": [0.0, 50.0, 1.0],
	"preload_nm": [0.0, 180.0, 1.0],
}
const PRESETS := [
	{"name": "STOCK", "values": {"torque": 100.0, "final_drive": 4.30, "shift": 200.0, "lock": 25.0, "preload_nm": 55.0}},
	{"name": "DRIFT SPEC", "values": {"torque": 115.0, "final_drive": 4.60, "shift": 120.0, "lock": 45.0, "preload_nm": 90.0}},
	{"name": "TOUGE", "values": {"torque": 105.0, "final_drive": 4.00, "shift": 250.0, "lock": 35.0, "preload_nm": 70.0}},
]

var _font_title: Font
var _font_mono: Font
var _font_sans: Font

var _drawer: Control
var _glass: ColorRect
var _title: Label
var _status: Label
var _tabs: Array[Button] = []
var _underline: ColorRect
var _pages: Array[Control] = []
var _sliders: Dictionary = {}
var _curve: TorqueCurve
var _chips: Array[Chip] = []
var _save_btn: SkewButton
var _cancel_btn: SkewButton
var _reset_btn: Button

var _params: Dictionary = {}
var _saved: Dictionary = {}
var _tab: int = 0
var _param_tween: Tween
var _underline_tween: Tween
var _slide_tween: Tween


## Preset chip: text with a 1 px outline, pink fill when it matches the current values.
class Chip extends Control:
	signal pressed

	var text: String = ""
	var font: Font
	var active: bool = false:
		set(value):
			active = value
			queue_redraw()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			pressed.emit()
			accept_event()

	func _draw() -> void:
		var accent := Color("#FF1F5A")
		var r := Rect2(Vector2.ZERO, size)
		if active:
			draw_rect(r, Color(accent, 0.10))
		draw_rect(r, Color(accent, 0.7) if active else Color(1.0, 1.0, 1.0, 0.18), false, 1.0)
		var f: Font = font if font != null else ThemeDB.fallback_font
		var col := Color("#F2F5F8") if active else Color("#8A96A3")
		draw_string(f, Vector2(0.0, size.y * 0.5 + 5.0), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, col)


## Skewed button. Primary: gradient outline #FF1F5A -> #FF7A00. Ghost: thin grey outline, no fill.
class SkewButton extends Control:
	signal pressed

	var label_text: String = ""
	var font: Font
	var primary: bool = true
	var hot: bool = false:
		set(value):
			hot = value
			queue_redraw()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func() -> void: hot = true)
		mouse_exited.connect(func() -> void: hot = false)

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			pressed.emit()
			accept_event()

	func _draw() -> void:
		var accent := Color("#FF1F5A")
		var orange := Color("#FF7A00")
		var w := size.x
		var h := size.y
		var sk := 12.0
		var poly := PackedVector2Array([Vector2(sk, 0.0), Vector2(w, 0.0), Vector2(w - sk, h), Vector2(0.0, h)])
		var outline := PackedVector2Array(poly)
		outline.append(poly[0])
		var f: Font = font if font != null else ThemeDB.fallback_font
		var col: Color
		if primary:
			draw_colored_polygon(poly, Color(accent, 0.12 if hot else 0.06))
			var cols := PackedColorArray()
			for p in outline:
				cols.append(accent.lerp(orange, clampf(p.x / w, 0.0, 1.0)))
			draw_polyline_colors(outline, cols, 1.5, true)
			col = Color("#F2F5F8")
		else:
			draw_polyline(outline, Color(1.0, 1.0, 1.0, 0.45 if hot else 0.25), 1.0, true)
			col = Color("#F2F5F8") if hot else Color("#8A96A3")
		draw_string(f, Vector2(0.0, h * 0.5 + 5.0), label_text, HORIZONTAL_ALIGNMENT_CENTER, w, 14, col)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_font_title = _load_font(FONT_TITLE)
	_font_mono = _load_font(FONT_MONO)
	_font_sans = _load_font(FONT_SANS)

	_params = _complete({})
	_saved = _params.duplicate()

	_build_drawer()
	resized.connect(_layout)
	_layout()
	_select_tab(0, false)
	_sync_controls()
	visible = false
	_drawer.position.x = -DRAWER_W


func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path) as Font
	return null


func _label(parent: Control, txt: String, font: Font, px: int, col: Color, pos: Vector2) -> Label:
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


# ---------- Public API ----------

## Slides the console in and loads the given values as the saved state.
func show_drawer(params: Dictionary) -> void:
	_saved = _complete(params)
	_params = _saved.duplicate()
	_sync_controls()
	visible = true
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	_drawer.position.x = -DRAWER_W
	_slide_tween = create_tween()
	_slide_tween.tween_property(_drawer, "position:x", 0.0, SLIDE_TIME) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


## Slides the console out. The parent calls this after save, cancel or reset.
func hide_drawer() -> void:
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	_slide_tween = create_tween()
	_slide_tween.tween_property(_drawer, "position:x", -DRAWER_W, SLIDE_TIME) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	_slide_tween.tween_callback(func() -> void: visible = false)


func current_params() -> Dictionary:
	return _params.duplicate()


# ---------- Build ----------

func _build_drawer() -> void:
	_drawer = Control.new()
	_drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_drawer)

	# Translucent console: liquid_glass with no corner chamfer, so the edges are straight.
	_glass = ColorRect.new()
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	if ResourceLoader.exists(GLASS_SHADER):
		mat.shader = load(GLASS_SHADER) as Shader
	mat.set_shader_parameter("chamfer", 0.0)
	mat.set_shader_parameter("blur_lod", 2.0)
	mat.set_shader_parameter("refraction", 6.0)
	mat.set_shader_parameter("chromatic", 1.5)
	mat.set_shader_parameter("tint", Color(0.06, 0.08, 0.11, 0.62))
	mat.set_shader_parameter("border_color", Color(1.0, 1.0, 1.0, 0.10))
	_glass.material = mat
	_glass.resized.connect(func() -> void: mat.set_shader_parameter("rect_size", _glass.size))
	_drawer.add_child(_glass)

	_title = _label(_drawer, "ТЮНИНГ", _font_title, 20, TEXT_PRIMARY, Vector2(PAD, 30.0))
	_status = _label(_drawer, "", _font_sans, 13, SUCCESS, Vector2(PAD, 0.0))

	# Tabs: text only. Active is white with a pink indicator; two rows so the longest name fits.
	var rows := [[0, 1, 2], [3, 4]]
	for row in rows.size():
		var x := PAD
		for i in rows[row]:
			var b := Button.new()
			b.text = TAB_TITLES[i]
			b.flat = true
			b.focus_mode = Control.FOCUS_NONE
			b.position = Vector2(x, 76.0 + 28.0 * float(row))
			b.add_theme_font_override("font", _font_sans)
			b.add_theme_font_size_override("font_size", 14)
			b.add_theme_color_override("font_color", TEXT_SECONDARY)
			b.add_theme_color_override("font_hover_color", TEXT_PRIMARY)
			_drawer.add_child(b)
			b.pressed.connect(_select_tab.bind(i))
			_tabs.append(b)
			x += b.get_minimum_size().x + 16.0
	_underline = ColorRect.new()
	_underline.color = ACCENT
	_underline.size = Vector2(60.0, 2.0)
	_underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawer.add_child(_underline)

	# Curve: wheel torque in the reference gear, from the live parameters.
	_curve = TorqueCurve.new()
	_curve.font_label = _font_sans
	_curve.font_value = _font_mono
	_curve.caption = "НА КОЛЕСЕ, Н·м · ПЕРЕДАЧА 2"
	_curve.idle_rpm = IDLE_RPM
	_curve.redline_rpm = LIMITER_RPM
	_curve.rpm = MARKER_RPM
	_curve.y_max_override = PEAK_TORQUE * float(LIMITS["torque"][1]) / 100.0 * GEAR_REF * float(LIMITS["final_drive"][1]) * 1.05
	_curve.set_curve_fn(Callable(self, "_wheel_torque"))
	_curve.position = Vector2(PAD, 150.0)
	_drawer.add_child(_curve)
	_curve.custom_minimum_size = Vector2(INNER_W, 160.0)
	_curve.size = Vector2(INNER_W, 160.0)

	_build_pages()

	# Preset chips.
	for i in PRESETS.size():
		var c := Chip.new()
		c.text = PRESETS[i]["name"]
		c.font = _font_sans
		_drawer.add_child(c)
		c.size = Vector2(128.0, 28.0)
		c.pressed.connect(_on_preset.bind(i))
		_chips.append(c)

	_save_btn = SkewButton.new()
	_save_btn.label_text = "СОХРАНИТЬ"
	_save_btn.font = _font_sans
	_save_btn.primary = true
	_drawer.add_child(_save_btn)
	_save_btn.size = Vector2(192.0, 44.0)
	_save_btn.pressed.connect(_on_save)

	_cancel_btn = SkewButton.new()
	_cancel_btn.label_text = "ОТМЕНИТЬ"
	_cancel_btn.font = _font_sans
	_cancel_btn.primary = false
	_drawer.add_child(_cancel_btn)
	_cancel_btn.size = Vector2(140.0, 44.0)
	_cancel_btn.pressed.connect(_on_cancel)

	_reset_btn = Button.new()
	_reset_btn.text = "Вернуть заводские настройки"
	_reset_btn.flat = true
	_reset_btn.focus_mode = Control.FOCUS_NONE
	_reset_btn.add_theme_font_override("font", _font_sans)
	_reset_btn.add_theme_font_size_override("font_size", 13)
	_reset_btn.add_theme_color_override("font_color", TEXT_SECONDARY)
	_reset_btn.add_theme_color_override("font_hover_color", TEXT_PRIMARY)
	_drawer.add_child(_reset_btn)
	_reset_btn.pressed.connect(_on_reset)


func _build_pages() -> void:
	# Engine
	var engine := _page()
	_make_slider("torque", "Момент двигателя", Callable(self, "_fmt_torque"), 124.0, engine, 0.0)

	# Gears
	var gears := _page()
	_make_slider("final_drive", "Главная пара", Callable(self, "_fmt_decimal"), 72.0, gears, 0.0)
	_make_slider("shift", "Время переключения", Callable(self, "_fmt_ms"), 72.0, gears, 64.0)
	_make_slider("lock", "Блокировка дифференциала", Callable(self, "_fmt_percent"), 72.0, gears, 128.0)
	_make_slider("preload_nm", "Преднатяг дифференциала", Callable(self, "_fmt_nm"), 72.0, gears, 192.0)

	# Not connected yet.
	var suspension := _page()
	var tyres := _page()
	var score := _page()
	for p in [suspension, tyres, score]:
		_label(p, "Параметры раздела пока не подключены", _font_sans, 14, TEXT_MUTED, Vector2.ZERO)

	_pages = [engine, gears, suspension, tyres, score]


func _page() -> Control:
	var p := Control.new()
	p.position = Vector2(PAD, PAGE_Y)
	p.size = Vector2(INNER_W, 256.0)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.visible = false
	_drawer.add_child(p)
	return p


func _make_slider(key: String, caption: String, fmt: Callable, readout_w: float, parent: Control, y: float) -> void:
	var lim: Array = LIMITS[key]
	var s := TelemetrySlider.new()
	s.label = caption
	s.font_label = _font_sans
	s.font_value = _font_mono
	s.readout_width = readout_w
	s.format_value = fmt
	s.min_value = float(lim[0])
	s.max_value = float(lim[1])
	s.step = float(lim[2])
	s.position = Vector2(0.0, y)
	parent.add_child(s)
	s.size = Vector2(INNER_W, 60.0)
	s.value_changed.connect(_on_slider_changed.bind(key))
	_sliders[key] = s


func _layout() -> void:
	if _glass == null:
		return
	_drawer.size = Vector2(DRAWER_W, size.y)
	_glass.position = Vector2.ZERO
	_glass.size = _drawer.size

	var h := size.y
	_status.position = Vector2(PAD, h - 196.0)
	var chip_x := PAD
	for c in _chips:
		c.position = Vector2(chip_x, h - 236.0)
		chip_x += c.size.x + 10.0
	_save_btn.position = Vector2(PAD, h - 150.0)
	_cancel_btn.position = Vector2(PAD + 204.0, h - 150.0)
	_reset_btn.position = Vector2(PAD, h - 80.0)


# ---------- Tabs ----------

func _select_tab(i: int, animated: bool = true) -> void:
	_tab = i
	for k in _tabs.size():
		_tabs[k].add_theme_color_override("font_color", TEXT_PRIMARY if k == i else TEXT_SECONDARY)
	for k in _pages.size():
		_pages[k].visible = k == i
	var b := _tabs[i]
	var target := Vector2(b.position.x, b.position.y + b.get_minimum_size().y + 2.0)
	var width := maxf(b.get_minimum_size().x, 24.0)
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


# ---------- Curve formulas ----------

## Wheel torque (N·m) at engine rpm in the reference gear:
##   T_wheel(rpm) = T_engine(rpm) * GEAR_REF * final_drive
func _wheel_torque(rpm: float) -> float:
	return _engine_torque(rpm, float(_params["torque"])) * GEAR_REF * float(_params["final_drive"])


## Engine torque (N·m): factory curve interpolated between 1000 rpm samples, scaled by the torque %:
##   s = clamp(rpm / 1000, 0, 8); i = min(floor(s), 7)
##   T_engine(rpm) = lerp(F[i], F[i+1], s - i) * torque_pct / 100
func _engine_torque(rpm: float, torque_pct: float) -> float:
	var s := clampf(rpm * 0.001, 0.0, float(FACTORY_TORQUE.size() - 1))
	var i := mini(int(s), FACTORY_TORQUE.size() - 2)
	return lerpf(float(FACTORY_TORQUE[i]), float(FACTORY_TORQUE[i + 1]), s - float(i)) * torque_pct / 100.0


# ---------- Formatters ----------

func _fmt_torque(v: float) -> String:
	return "%d Н·м / %d%%" % [roundi(PEAK_TORQUE * v / 100.0), roundi(v)]


func _fmt_decimal(v: float) -> String:
	return "%.2f" % v


func _fmt_ms(v: float) -> String:
	return "%d мс" % roundi(v)


func _fmt_percent(v: float) -> String:
	return "%d%%" % roundi(v)


func _fmt_nm(v: float) -> String:
	return "%d Н·м" % roundi(v)


# ---------- State ----------

func _complete(p: Dictionary) -> Dictionary:
	var out := FACTORY.duplicate()
	for key in out.keys():
		if p.has(key):
			var lim: Array = LIMITS[key]
			out[key] = clampf(float(p[key]), float(lim[0]), float(lim[1]))
	return out


func _matches(a: Dictionary, b: Dictionary) -> bool:
	for key in b.keys():
		if absf(float(a[key]) - float(b[key])) > EPS:
			return false
	return true


func _is_dirty() -> bool:
	return not _matches(_params, _saved)


func _sync_controls() -> void:
	for key in _sliders.keys():
		_sliders[key].value = float(_params[key])
	_curve.queue_redraw()
	_update_status()
	_update_chips()


func _update_status() -> void:
	if _is_dirty():
		_status.text = "Есть несохранённые изменения"
		_status.add_theme_color_override("font_color", TEXT_SECONDARY)
	else:
		_status.text = "Настройки сохранены"
		_status.add_theme_color_override("font_color", SUCCESS)


func _update_chips() -> void:
	for i in _chips.size():
		_chips[i].active = _matches(_params, PRESETS[i]["values"])


func _on_slider_changed(value: float, key: String) -> void:
	_params[key] = value
	_curve.queue_redraw()
	_update_status()
	_update_chips()


## Animates every parameter to the target values. The sliders and the curve follow each frame.
func _tween_params(target: Dictionary) -> void:
	if _param_tween != null and _param_tween.is_valid():
		_param_tween.kill()
	var start := _params.duplicate()
	var goal := _complete(target)
	_param_tween = create_tween()
	_param_tween.tween_method(_step_params.bind(start, goal), 0.0, 1.0, PARAM_TWEEN) \
		.set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)


func _step_params(t: float, start: Dictionary, goal: Dictionary) -> void:
	for key in goal.keys():
		_params[key] = lerpf(float(start[key]), float(goal[key]), t)
	_sync_controls()


# ---------- Actions ----------

func _on_preset(i: int) -> void:
	_tween_params(PRESETS[i]["values"])


func _on_save() -> void:
	_saved = _params.duplicate()
	_update_status()
	save_requested.emit(_params.duplicate())


func _on_cancel() -> void:
	_tween_params(_saved)
	cancel_requested.emit()


func _on_reset() -> void:
	_tween_params(FACTORY)
	reset_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		_on_cancel()
		get_viewport().set_input_as_handled()
