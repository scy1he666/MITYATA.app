extends "res://scripts/ui/hud_canvas.gd"

signal action_requested(action: String)

const RED := UiTokens.DANGER
const RIGHT_W := 400.0
const CARD_FILL := UiTokens.GLASS_PRIMARY
const ROWS := [
	["play", "На трассу", ""],
	["garage", "Гараж", "Выбор машины и тюнинг"],
	["map", "Карта", ""],
	["settings", "Настройки", "Звук и движение камеры"],
	["exit", "Выход", "Закрыть игру"],
]
const SETTINGS := [
	["sound", "Звук меню"],
	["parallax", "Параллакс фона"],
]
const Spec = preload("res://scripts/vehicle/vehicle_spec.gd")
const GARAGE_SIZE := Vector2(452, 524)
const LEFT := 64.0
const SIDE_X := LEFT
const SIDE_W := 443.0
# Icon drawn for each row action (see _icon).
const ROW_ICONS := {"play": 0, "garage": 1, "map": 4, "settings": 2, "exit": 3}
const MapCatalog = preload("res://scripts/world/map_catalog.gd")
const ROW_CENTERS := [262.0, 354.0, 446.0, 538.0, 630.0]
const ROW_HALF := 40.0
const SIDE_BAND := AMBER

var _selected := 0
var keyboard_locked := false
var _hover: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _intro := 0.0
var _tab := "main"
var _tab_anim := 1.0
var _setting_sel := 0
var _hot := ""
var _spec: Spec
var _roster: Array = []
var _bars := {}
var _bar_goal := {}
var _swap := 1.0
var _index := 0
var _count := 0
var selection_error := false
var _sound_on := true
var _parallax := true
var _panel_origin := Vector2.ZERO
var _panel_size := Vector2.ZERO
var _click_player: AudioStreamPlayer
var _hover_stream: AudioStreamWAV
var _move_stream: AudioStreamWAV
var _confirm_stream: AudioStreamWAV


func _ready() -> void:
	super()
	_sound_on = get_tree().root.get_meta("menu_audio",true)
	_parallax = get_tree().root.get_meta("menu_parallax",true)
	_setup_sound()


var roster_art: Array = []

func show_car(spec: Spec, index: int, count: int, roster: Array = []) -> void:
	# A new car fades in its text; the bars glide to the new values.
	if not _spec or spec.title != _spec.title:
		_swap = 0.0
	_spec = spec
	_roster = roster
	_bar_goal = {
		"torque": clampf(float(spec.peak_torque()) / 450.0, 0.0, 1.0),
		"mass": clampf(spec.mass_kg / 2000.0, 0.0, 1.0),
	}
	if spec.horsepower > 0:
		_bar_goal["power"] = clampf(float(spec.horsepower) / 300.0, 0.0, 1.0)
	_index = index
	_count = count
	selection_error = false
	queue_redraw()


func in_garage() -> bool:
	return _tab == "garage"


func parallax_enabled() -> bool:
	return _parallax


func _setup_sound() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_hover_stream = _tone(1320.0, 0.035, 60.0)
	_move_stream = _tone(880.0, 0.05, 42.0)
	_confirm_stream = _tone(620.0, 0.09, 26.0)
	_click_player = AudioStreamPlayer.new()
	_click_player.volume_db = -12.0
	add_child(_click_player)


func _tone(freq: float, duration: float, decay: float) -> AudioStreamWAV:
	const RATE := 22050
	var count := int(RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / RATE
		var env := exp(-t * decay) * minf(1.0, t * 400.0)
		var value := sin(TAU * freq * t) * env * 0.5
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream


func _play(kind: String) -> void:
	if not _sound_on or _click_player == null:
		return
	match kind:
		"hover": _click_player.stream = _hover_stream
		"move": _click_player.stream = _move_stream
		_: _click_player.stream = _confirm_stream
	_click_player.play()


func _process(delta: float) -> void:
	var animate := _intro < 1.0 or _tab_anim < 1.0
	_swap = minf(1.0, _swap + delta / 0.3)
	if _swap < 1.0:
		animate = true
	for key in _bar_goal:
		var current: float = _bars.get(key, 0.0)
		var goal: float = _bar_goal[key]
		var next := lerpf(current, goal, 1.0 - exp(-delta * 9.0))
		if absf(next - goal) < 0.002:
			next = goal
		if next != current:
			animate = true
		_bars[key] = next
	_intro = minf(1.0, _intro + delta / 0.8)
	_tab_anim = minf(1.0, _tab_anim + delta / 0.28)
	for i in ROWS.size():
		var target := 1.0 if (_tab == "main" and i == _selected) else 0.0
		if _hover[i] != target:
			_hover[i] = lerpf(_hover[i], target, 1.0 - exp(-delta * 21.0))
			if absf(_hover[i]-target)<0.002:
				_hover[i] = target
			animate = true
	if animate:
		queue_redraw()


func _appear(delay: float) -> float:
	return clampf((_intro - delay) / 0.38, 0.0, 1.0)


func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# While the tuning panel is open it owns the keyboard (arrows, Enter, Esc).
	if keyboard_locked:
		return
	if not event is InputEventMouseMotion or _tab != "main":
		queue_redraw()
	if event is InputEventMouseMotion:
		_hover_mouse(event.position / _scale_factor)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_click(event.position / _scale_factor)
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_UP: _move(-1)
			JOY_BUTTON_DPAD_DOWN: _move(1)
			JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_LEFT_SHOULDER: _adjust(-1)
			JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_RIGHT_SHOULDER: _adjust(1)
			JOY_BUTTON_A: _activate()
			JOY_BUTTON_B: _back()
			_: return
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_W, KEY_UP: _move(-1)
			KEY_S, KEY_DOWN: _move(1)
			KEY_A, KEY_LEFT: _adjust(-1)
			KEY_D, KEY_RIGHT: _adjust(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: _activate()
			KEY_ESCAPE: _back()
			KEY_T:
				if _tab == "garage":
					_play("confirm")
					action_requested.emit("tune")
			_: return
		get_viewport().set_input_as_handled()


func _row_rect(i: int) -> Rect2:
	return Rect2(SIDE_X, ROW_CENTERS[i] - ROW_HALF, SIDE_W, ROW_HALF * 2.0)


func _hit_button(point: Vector2) -> int:
	for i in ROWS.size():
		if _row_rect(i).has_point(point):
			return i
	return -1


func _carousel_y() -> float:
	return area.y - 190.0


func _garage_buttons() -> Dictionary:
	var cy := _carousel_y()
	var x0 := area.x - RIGHT_W
	var buttons := {
		"previous": Rect2(64, cy - 64, 40, 40),
		"next": Rect2(112, cy - 64, 40, 40),
		"back": Rect2(x0 + 32, area.y - 86, 100, 50),
		"tune": Rect2(x0 + 140, area.y - 86, 100, 50),
		"play": Rect2(x0 + 248, area.y - 86, 120, 50),
	}
	for i in _roster.size():
		buttons["pick:%d" % i] = Rect2(64 + i * 196, cy, 180, 112)
	return buttons


func _garage_hit(point: Vector2) -> String:
	var buttons := _garage_buttons()
	for action in buttons:
		if buttons[action].has_point(point):
			return action
	return ""


func _setting_rect(index: int) -> Rect2:
	return Rect2(_panel_origin.x + 36.0, _panel_origin.y + 116.0 + index * 64.0, _panel_size.x - 72.0, 52.0)


func _hit_setting(point: Vector2) -> int:
	if _panel_size == Vector2.ZERO:
		return -1
	for i in SETTINGS.size() + 1:
		if _setting_rect(i).has_point(point):
			return i
	return -1


func _hover_mouse(point: Vector2) -> void:
	if _tab == "main":
		var row := _hit_button(point)
		if row >= 0 and row != _selected:
			_selected = row
			_play("hover")
	elif _tab == "garage":
		var action := _garage_hit(point)
		if _hot != action:
			_hot = action
			if not action.is_empty():
				_play("hover")
	elif _tab == "settings":
		var row := _hit_setting(point)
		if row >= 0 and row != _setting_sel:
			_setting_sel = row
			_play("hover")


func _click(point: Vector2) -> void:
	if keyboard_locked:
		return
	match _tab:
		"main":
			var row := _hit_button(point)
			if row >= 0:
				_selected = row
				if ROWS[row][0]=="map" and point.x > SIDE_X+SIDE_W-90:
					_adjust(-1 if point.x<SIDE_X+SIDE_W-52 else 1)
				else:
					_activate()
		"garage":
			var action := _garage_hit(point)
			if action.begins_with("pick:"):
				_play("move")
				action_requested.emit(action)
			else:
				match action:
					"previous": _adjust(-1)
					"next": _adjust(1)
					"back": _back()
					"tune":
						_play("confirm")
						action_requested.emit("tune")
					"play": _activate()
		"settings":
			var row := _hit_setting(point)
			if row >= 0:
				_setting_sel = row
				if row < SETTINGS.size():
					_toggle_setting()
				else:
					_back()


func _move(direction: int) -> void:
	if _tab == "main":
		_selected = posmod(_selected + direction, ROWS.size())
		_play("move")
	elif _tab == "settings":
		_setting_sel = posmod(_setting_sel + direction, SETTINGS.size() + 1)
		_play("move")


func _adjust(direction: int) -> void:
	if _tab == "main":
		MapCatalog.select(MapCatalog.selected()+direction)
		_play("move")
		queue_redraw()
	elif in_garage() and _count > 1:
		_play("move")
		action_requested.emit("previous" if direction < 0 else "next")
	elif _tab == "settings" and _setting_sel < SETTINGS.size():
		_toggle_setting()


func _toggle_setting() -> void:
	if _setting_sel == 0:
		_sound_on = not _sound_on
		get_tree().root.set_meta("menu_audio",_sound_on)
		if not _sound_on and _click_player:
			_click_player.stop()
	else:
		_parallax = not _parallax
		get_tree().root.set_meta("menu_parallax",_parallax)
	_play("move")


func _activate() -> void:
	if _tab != "main" or ROWS[_selected][0] != "map":
		_play("confirm")
	match _tab:
		"main":
			var action: String = ROWS[_selected][0]
			if action == "garage":
				_set_tab("garage")
			elif action == "settings":
				_set_tab("settings")
			elif action == "map":
				MapCatalog.select(MapCatalog.selected() + 1)
				_play("move")
			else:
				action_requested.emit(action)
		"garage":
			action_requested.emit("play")
		"settings":
			if _setting_sel < SETTINGS.size():
				_toggle_setting()
			else:
				_back()


func _back() -> void:
	if _tab != "main":
		_play("move")
		_set_tab("main")


func _set_tab(name: String) -> void:
	_tab = name
	_tab_anim = 0.0
	_setting_sel = 0
	_hot = ""


func _draw() -> void:
	if not _spec:
		return
	begin()
	_header()
	if _tab == "main":
		_main()
	elif in_garage():
		if not keyboard_locked:
			_garage_panel(_tab_anim)
	else:
		_tab_overlay()
	_footer()


func _header() -> void:
	logo(Vector2(56.0, 44.0), 1.85)
	var label: String = MapCatalog.MAPS[MapCatalog.selected()]["title"]
	if not keyboard_locked or area.y>840:
		text("ДРИФТ     /     " + label.to_upper(), 60.0, 105.0, 15, AMBER, heavy)


func _main() -> void:
	_buttons()
	_car_card()


func _buttons() -> void:
	for i in ROWS.size():
		var t := _appear(0.12 + i * 0.055)
		if t <= 0.0:
			continue
		var e := _ease(t)
		var hov: float = _hover[i]
		var cy: float = ROW_CENTERS[i]
		var x := SIDE_X - (1.0 - e) * 40.0
		var top := cy - ROW_HALF
		var h := ROW_HALF * 2.0
		var focus := _ease(hov)
		_glass_row(Rect2(x,top,SIDE_W,h), focus, e)
		var tint := WHITE.lerp(INK,focus)
		var detail := MUTED.lerp(INK,focus)
		# Icon sits on a soft square chip, like the badges in the garage reference.
		rounded(Rect2(x+26.0,cy-18.0,40.0,36.0),10.0,Color(INK,0.25*e).lerp(Color(INK,0.08*e),focus))
		_icon(ROW_ICONS[ROWS[i][0]],Vector2(x+46,cy),Color(tint,e),1.38+focus*0.15)
		var tx := x+100+focus*5.0
		var subtitle: String = ROWS[i][2]
		var chosen: String = MapCatalog.MAPS[MapCatalog.selected()]["title"]
		if ROWS[i][0]=="map":
			subtitle = chosen
			for side in [-1,1]:
				var c := Vector2(x+SIDE_W-52.0+side*17.0,cy)
				draw_polyline(PackedVector2Array([c+Vector2(-side*4,-7),c+Vector2(side*3,0),c+Vector2(-side*4,7)]),Color(tint,e),2.5,true)
		elif ROWS[i][0]=="play":
			subtitle = chosen+"   ·   "+("Снег" if MapCatalog.selected()==1 else "Асфальт")
		text(ROWS[i][1],tx,cy-2,26,Color(tint,e),heavy)
		text(subtitle,tx,cy+21,16,Color(detail,e),normal)
		if focus>0.1 and ROWS[i][0]!="map":
			text("Enter",x+SIDE_W-24,cy+6,15,Color(tint,focus*e),heavy,HORIZONTAL_ALIGNMENT_RIGHT)

## Main menu row: dark glass with a soft shadow and a light top edge; the focused row turns to the accent.
func _glass_row(rect: Rect2, focus: float, a: float) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UiTokens.GLASS_PRIMARY, 0.88 * a).lerp(Color(SIDE_BAND, a), focus)
	box.set_corner_radius_all(16)
	box.set_border_width_all(1)
	box.border_color = Color(1.0, 1.0, 1.0, 0.14 * a).lerp(Color(1.0, 1.0, 1.0, 0.0), focus)
	box.shadow_color = Color(0.0, 0.0, 0.0, 0.35 * a)
	box.shadow_size = 10
	box.shadow_offset = Vector2(0.0, 4.0)
	box.anti_aliasing = true
	draw_style_box(box, rect)
	# Soft highlight along the top edge, gone once the row takes the accent.
	rounded(Rect2(rect.position.x + 16.0, rect.position.y + 1.0, rect.size.x - 32.0, 2.0), 1.0, Color(1.0, 1.0, 1.0, 0.10 * a * (1.0 - focus)))


func _icon(index: int, c: Vector2, color: Color, k: float) -> void:
	match index:
		0:
			draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -8) * k, c + Vector2(9, 0) * k, c + Vector2(-6, 8) * k]), color)
		1:
			draw_colored_polygon(PackedVector2Array([c + Vector2(-11, -1) * k, c + Vector2(0, -11) * k, c + Vector2(11, -1) * k]), color)
			draw_rect(Rect2(c.x - 7.0 * k, c.y, 14.0 * k, 10.0 * k), color, false, 2.0 * k)
		2:
			draw_arc(c, 5.0 * k, 0.0, TAU, 20, color, 2.2 * k, true)
			for i in 6:
				var dir := Vector2.from_angle(i * PI / 3.0)
				draw_line(c + dir * 7.5 * k, c + dir * 11.5 * k, color, 2.2 * k, true)
		4:
			draw_polyline(PackedVector2Array([c + Vector2(-11, -7) * k, c + Vector2(-4, -10) * k, c + Vector2(4, -7) * k, c + Vector2(11, -10) * k]), color, 2.0 * k, true)
			draw_line(c + Vector2(-11, -7) * k, c + Vector2(-11, 8) * k, color, 2.0 * k, true)
			draw_line(c + Vector2(11, -10) * k, c + Vector2(11, 5) * k, color, 2.0 * k, true)
			draw_circle(c + Vector2(0, 2) * k, 2.6 * k, color)
		3:
			draw_line(c + Vector2(-10, -9) * k, c + Vector2(-10, 9) * k, color, 2.2 * k, true)
			draw_line(c + Vector2(-10, 0) * k, c + Vector2(9, 0) * k, color, 2.2 * k, true)
			draw_polyline(PackedVector2Array([c + Vector2(2, -7) * k, c + Vector2(9, 0) * k, c + Vector2(2, 7) * k]), color, 2.2 * k, true)


func _car_card() -> void:
	var a := _appear(0.26)
	if a <= 0.0:
		return
	var e := _ease(a)
	var w := 370.0
	var h := 120.0
	var x := area.x - LEFT - w
	var y := area.y - 64.0 - h + (1.0 - e) * 16.0
	card(Rect2(x, y, w, h), Color(INK, 0.92 * a), 20.0)
	card(Rect2(x + 20, y, w - 40, 3), Color(AMBER, a), 1.5)
	text(_spec.body_style.to_upper() + "   /   RWD", x + 20, y + 32, 13, Color(AMBER, a), heavy)
	text(_spec.title, x + 20, y + 68, 28, Color(WHITE, a), racing)
	var stats := "%d кг    /    %d Н·м    /    %d° выворот" % [_spec.mass_kg, _spec.peak_torque(), _spec.max_lock_deg]
	text(stats, x + 20, y + 97, 16, Color(MUTED, a), heavy)


func _footer() -> void:
	if _tab=="main":
		text("↑   ↓    Выбор      ·      ←   →    Сменить карту",LEFT,area.y-64,16,MUTED,heavy)
	if in_garage():
		text("ЛКМ   /   Вращать машину", (area.x - RIGHT_W) * 0.5, area.y - 40.0, 16, WHITE, heavy, HORIZONTAL_ALIGNMENT_CENTER)
	text("MITYATA  ·  v0.2", area.x - LEFT, area.y - 34.0, 12, Color(MUTED, 0.85), heavy, HORIZONTAL_ALIGNMENT_RIGHT)


func _tab_overlay() -> void:
	var a := _tab_anim
	var e := _ease(a)
	draw_rect(Rect2(0, 0, area.x, area.y), Color(UiTokens.SCRIM, UiTokens.SCRIM.a * e))
	_panel_size = Vector2(640, 400)
	_panel_origin = ((area - _panel_size) * 0.5).round()
	_panel_origin.x += (1.0 - e) * 24.0
	card(Rect2(_panel_origin, _panel_size), Color(INK, 0.97 * e), 20.0)
	card(Rect2(_panel_origin.x + 20, _panel_origin.y, _panel_size.x - 40, 4), Color(AMBER, e), 2.0)
	_settings_panel(a)


func _garage_panel(a: float) -> void:
	var buttons := _garage_buttons()
	_garage_info(a)
	_garage_carousel(_ease(a), buttons)
	_garage_actions(a, buttons)


func _garage_info(a: float) -> void:
	var k := a * _swap
	var x0 := area.x - RIGHT_W
	var lx := x0 + 32.0
	var w := RIGHT_W - 64.0
	draw_rect(Rect2(x0, 0.0, RIGHT_W, area.y), Color(INK, 0.9 * a))
	draw_rect(Rect2(x0, 0.0, 1.0, area.y), Color(HAIRLINE, HAIRLINE.a * a))
	logo(Vector2(lx, 38.0), 1.0)
	text(_spec.brand.to_upper(), lx, 112.0, 14, Color(MUTED, k), heavy)
	text(_spec.title, lx, 164.0, 34, Color(WHITE, k), racing)
	text(_spec.body_style.to_upper(), lx, 194.0, 14, Color(AMBER, k), heavy)
	card(Rect2(lx, 212.0, w, 38.0), Color(AMBER, k), 10.0)
	text("ВЫБРАННАЯ МАШИНА", lx + w * 0.5, 237.0, 15, Color(INK, k), heavy, HORIZONTAL_ALIGNMENT_CENTER)
	var fields: Array = []
	if _spec.horsepower > 0:
		fields.append(["power", "МОЩНОСТЬ", "%d Л.С." % _spec.horsepower])
	fields.append(["torque", "ПИКОВЫЙ МОМЕНТ", "%d Н·М" % _spec.peak_torque()])
	fields.append(["mass", "МАССА", "%d КГ" % _spec.mass_kg])
	var y := 276.0
	for field in fields:
		text(field[1], lx, y + 14.0, 13, Color(MUTED, k), heavy)
		text(field[2], lx + w, y + 16.0, 18, Color(WHITE, k), heavy, HORIZONTAL_ALIGNMENT_RIGHT)
		draw_rect(Rect2(lx, y + 28.0, w, 4.0), Color(HAIRLINE, HAIRLINE.a * k))
		var fill: float = _bars.get(field[0], 0.0)
		if fill > 0.01:
			card(Rect2(lx, y + 28.0, w * fill, 4.0), Color(AMBER, k), 2.0)
		y += 54.0
	y += 10.0
	var tiles: Array = []
	if _spec.top_speed_kmh > 0:
		tiles.append(["СКОРОСТЬ", "%d КМ/Ч" % _spec.top_speed_kmh])
	if _spec.model_year != "":
		tiles.append(["ВЫПУСК", _spec.model_year])
	if _spec.drivetrain != "":
		tiles.append(["ПРИВОД", _spec.drivetrain.to_upper()])
	if not tiles.is_empty():
		var tw: float = (w - 8.0 * (tiles.size() - 1)) / float(tiles.size())
		for i in tiles.size():
			var tx := lx + i * (tw + 8.0)
			card(Rect2(tx, y, tw, 62.0), Color(CARD_FILL, 0.9 * k), 10.0)
			text(tiles[i][0], tx + 12.0, y + 22.0, 11, Color(MUTED, k), heavy)
			text(tiles[i][1], tx + 12.0, y + 48.0, 17, Color(WHITE, k), heavy)
		y += 78.0
	if _spec.description != "":
		for line in _wrap(_spec.description, w, 15).slice(0, 5):
			text(line, lx, y + 16.0, 15, Color(MUTED, k), normal)
			y += 22.0


func _wrap(value: String, width: float, px: int) -> Array:
	var lines: Array = []
	var line := ""
	for word in value.split(" "):
		var trial := word if line.is_empty() else line + " " + word
		if normal.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width and not line.is_empty():
			lines.append(line)
			line = word
		else:
			line = trial
	if not line.is_empty():
		lines.append(line)
	return lines


func _garage_carousel(a: float, buttons: Dictionary) -> void:
	var cy := _carousel_y()
	for key in ["previous", "next"]:
		var rect: Rect2 = buttons[key]
		var hot: bool = _hot == key
		card(rect, Color(CARD_FILL, a).lightened(0.18 if hot else 0.0), 10.0)
		var c := rect.get_center()
		var dx := 5.0 if key == "previous" else -5.0
		draw_polyline(PackedVector2Array([c + Vector2(dx, -8), c - Vector2(dx, 0), c + Vector2(dx, 8)]), Color(WHITE, a), 2.5, true)
	text("%02d / %02d" % [_index + 1, _count], 170.0, cy - 38.0, 20, Color(AMBER, a), heavy)
	for i in _roster.size():
		var rect: Rect2 = buttons["pick:%d" % i]
		var selected: bool = i == _index
		var hot: bool = _hot == "pick:%d" % i
		var fill := Color(CARD_FILL, 0.92 * a)
		if hot:
			fill = fill.lightened(0.1)
		card(rect, fill, 14.0)
		if i < roster_art.size() and roster_art[i] is Texture2D:
			_card_art(rect.grow(-1.0), roster_art[i], a)
		if selected:
			rounded_outline(rect, 14.0, Color(AMBER, a))
		text("%02d" % (i + 1), rect.position.x + 14.0, rect.position.y + 24.0, 13, Color(AMBER if selected else MUTED, a), heavy)
		text(_roster[i], rect.position.x + 14.0, rect.end.y - 22.0, 16, Color(WHITE, a), heavy)


## Fills the card with the car picture, cropped to cover, with a dark band under the name.
func _card_art(rect: Rect2, tex: Texture2D, a: float) -> void:
	var size := tex.get_size()
	var scale_factor := maxf(rect.size.x / size.x, rect.size.y / size.y)
	var src_size := rect.size / scale_factor
	draw_texture_rect_region(tex, rect, Rect2((size - src_size) * 0.5, src_size), Color(1, 1, 1, a))
	var clear := Color(CARD_FILL, 0.0)
	var dark := Color(CARD_FILL, 0.95 * a)
	var top := rect.end.y - 50.0
	draw_polygon(PackedVector2Array([Vector2(rect.position.x, top), Vector2(rect.end.x, top), rect.end, Vector2(rect.position.x, rect.end.y)]),
		PackedColorArray([clear, clear, dark, dark]))


func _garage_actions(a: float, buttons: Dictionary) -> void:
	for key in ["back", "tune", "play"]:
		var rect: Rect2 = buttons[key]
		var primary: bool = key == "play"
		var fill := Color(AMBER, a) if primary else Color(CARD_FILL, a)
		if _hot == key:
			fill = fill.lightened(0.18)
		card(rect, fill, 12.0)
		var tint := Color(INK, a) if primary else Color(WHITE, a)
		var label := "ВЫБРАТЬ" if primary else ("ТЮНИНГ" if key == "tune" else "НАЗАД")
		text(label, rect.get_center().x, rect.get_center().y + 6.0, 17, tint, heavy, HORIZONTAL_ALIGNMENT_CENTER)


func _settings_panel(a: float) -> void:
	var p := _panel_origin
	var s := _panel_size
	text("НАСТРОЙКИ", p.x + 36.0, p.y + 64.0, 40, Color(WHITE, a), racing)
	draw_rect(Rect2(p.x + 36.0, p.y + 86.0, s.x - 72.0, 1.0), Color(HAIRLINE, HAIRLINE.a * a))
	for i in SETTINGS.size() + 1:
		var rect := _setting_rect(i)
		var focus := i == _setting_sel
		var bg := Color(UiTokens.GLASS_SECONDARY, UiTokens.SURFACE_ALPHA_MID * a).lerp(Color(AMBER, 0.94 * a), 1.0 if focus else 0.0)
		wedge(rect.position.x, rect.position.y, rect.size.x, rect.size.y, 12.0, bg)
		var tint := Color(WHITE, a).lerp(Color(INK, a), 1.0 if focus else 0.0)
		if i < SETTINGS.size():
			text(SETTINGS[i][1], rect.position.x + 22.0, rect.position.y + 32.0, 20, tint, heavy)
			var on: bool = _sound_on if i == 0 else _parallax
			text("ВКЛ." if on else "ВЫКЛ.", rect.end.x - 24.0, rect.position.y + 32.0, 18, tint, heavy, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			text("НАЗАД", rect.position.x + 22.0, rect.position.y + 32.0, 20, tint, heavy)
