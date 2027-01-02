extends "res://scripts/ui/hud_canvas.gd"

signal action_requested(action: String)

const MENU_SIZE := Vector2(1020, 690)
const MENU_KEYS := ["car", "surface_id", "surface", "profile", "manual", "camera", "markings", "bumps", "winter"]
const DANGER := UiTokens.DANGER
const ROW_TOP := 104.0
const ROW_PITCH := 44.0
const HEADER_H := 30.0
const ROW_H := 38.0
const OPEN_TIME := 0.22
const GROUP_TITLES := {"actions": "Действия", "drive": "Настройки заезда", "system": "Система"}
# [action, label, group]. Headers are drawn where the group changes; they are not rows.
const ROWS := [
	["resume", "Продолжить", "actions"],
	["reset", "На старт", "actions"],
	["surface", "Покрытие", "drive"],
	["profile", "Профиль управления", "drive"],
	["transmission", "Коробка передач", "drive"],
	["camera", "Камера", "drive"],
	["markings", "Разметка", "drive"],
	["bumps", "Неровности", "drive"],
	["menu", "В главное меню", "system"],
	["quit", "Выйти из игры", "system"],
]
# Rows that cycle a value with Left/Right.
const TOGGLES := ["surface", "profile", "transmission", "camera", "markings", "bumps"]
# Rows that need confirmation before the action is sent.
const DIALOGS := {
	"menu": {"title": "Выйти в главное меню?", "body": "Текущий заезд будет прерван.", "confirm": "В меню"},
	"quit": {"title": "Выйти из игры?", "body": "Текущий заезд будет прерван.", "confirm": "Выйти"},
}
const DIALOG_RECT := Rect2(190, 226, 640, 236)
const CANCEL_RECT := Rect2(250, 376, 230, 52)
const CONFIRM_RECT := Rect2(540, 376, 230, 52)
const SHORTCUTS := [
	["W / S", "Газ / тормоз и задний ход"],
	["A / D", "Руль"],
	["ПРОБЕЛ", "Ручной тормоз"],
	["SHIFT", "Сцепление"],
	["Q / E", "Передача вниз / вверх"],
	["M", "Автомат / механика"],
	["R", "На старт"],
	["C", "Сменить камеру"],
	["1 – 4", "Сменить покрытие"],
	["F1", "Профиль управления"],
	["F3", "Телеметрия"],
	["G / B", "Разметка / неровности"],
	["V / T", "Звук / антипробуксовка (Arcade)"],
	["ESC", "Пауза / продолжить"],
]

var _selected := 0
var _panel_pos: Vector2
var _open_t := 1.0
var _dialog := ""
var _dialog_sel := 0


func _ready() -> void:
	super._ready()
	# The menu has to keep animating and taking input while the game tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Softer weight than the base heavy face, closer to a system UI look.
	heavy.variation_embolden = 0.35


func refresh(snapshot: Dictionary) -> void:
	for key in MENU_KEYS:
		if data.get(key) != snapshot[key]:
			data[key] = snapshot[key]
			if visible:
				queue_redraw()


func open() -> void:
	_selected = 0
	_dialog = ""
	_open_t = 0.0
	show()
	queue_redraw()


func cancel_dialog() -> bool:
	if _dialog.is_empty():
		return false
	_dialog = ""
	queue_redraw()
	return true


func _process(delta: float) -> void:
	if _open_t < 1.0:
		_open_t = minf(1.0, _open_t + delta / OPEN_TIME)
		queue_redraw()


func _group_start(index: int) -> bool:
	return index == 0 or ROWS[index][2] != ROWS[index - 1][2]


func _row_rect(index: int) -> Rect2:
	var headers := 0
	for k in range(index + 1):
		if _group_start(k):
			headers += 1
	return Rect2(38, ROW_TOP + index * ROW_PITCH + headers * HEADER_H, 444, ROW_H)


func _hit(point: Vector2) -> int:
	for i in ROWS.size():
		if _row_rect(i).has_point(point):
			return i
	return -1


func _dialog_hit(point: Vector2) -> int:
	if CANCEL_RECT.has_point(point):
		return 0
	if CONFIRM_RECT.has_point(point):
		return 1
	return -1


func _activate(direction: int = 1) -> void:
	var action: String = ROWS[_selected][0]
	if action == "bumps" and data.winter:
		return
	if action == "menu" or action == "quit":
		_dialog = action
		_dialog_sel = 0
		queue_redraw()
		return
	if action == "surface":
		action = "surface_%d" % posmod(int(data.surface_id) + direction, 4)
	elif direction < 0 and (action == "profile" or action == "camera"):
		action = "prev_" + action
	action_requested.emit(action)
	queue_redraw()


func _dialog_choose(index: int) -> void:
	var action := _dialog
	_dialog = ""
	queue_redraw()
	if index == 1:
		action_requested.emit(action)


func _input(event: InputEvent) -> void:
	if not visible or data.is_empty():
		return
	if _dialog != "":
		_dialog_input(event)
		return
	if event is InputEventMouse:
		var point: Vector2 = event.position / _scale_factor - _panel_pos
		var row := _hit(point)
		if row < 0 or (data.winter and ROWS[row][0]=="bumps"):
			return
		if row != _selected:
			_selected = row
			queue_redraw()
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_activate()
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up"):
		var step := 1 if event.is_action_pressed("ui_down") else -1
		_selected = posmod(_selected + step, ROWS.size())
		if data.winter and ROWS[_selected][0]=="bumps":
			_selected = posmod(_selected + step, ROWS.size())
		queue_redraw()
	elif event.is_action_pressed("ui_accept"):
		_activate()
	elif TOGGLES.has(ROWS[_selected][0]) and (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
		_activate(-1 if event.is_action_pressed("ui_left") else 1)
	else:
		return
	get_viewport().set_input_as_handled()


func _dialog_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		var point: Vector2 = event.position / _scale_factor - _panel_pos
		var hit := _dialog_hit(point)
		if hit >= 0 and hit != _dialog_sel:
			_dialog_sel = hit
			queue_redraw()
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and hit >= 0:
			_dialog_choose(hit)
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right") or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down"):
		_dialog_sel = 1 - _dialog_sel
		queue_redraw()
	elif event.is_action_pressed("ui_accept"):
		_dialog_choose(_dialog_sel)
	else:
		return
	get_viewport().set_input_as_handled()


func _value(action: String) -> String:
	match action:
		"surface": return data.surface
		"profile": return data.profile
		"transmission": return "Механика" if data.manual else "Автомат"
		"camera": return data.camera
		"markings": return "Вкл." if data.markings else "Выкл."
		"bumps": return "Вкл." if data.bumps else "Выкл."
	return ""


func _draw() -> void:
	if data.is_empty():
		return
	begin()
	var e := 1.0 - pow(1.0 - _open_t, 3.0)
	_panel_pos = ((area - MENU_SIZE) * 0.5).round() + Vector2(0, 24.0 * (1.0 - e))
	draw_rect(Rect2(Vector2.ZERO, area), Color(UiTokens.SCRIM, UiTokens.SCRIM.a * e * 0.9))
	origin(_panel_pos)
	rounded(Rect2(Vector2.ZERO, MENU_SIZE), 22.0, Color(INK, 0.98))
	draw_rect(Rect2(517, 33, 1, MENU_SIZE.y - 66), HAIRLINE)
	text("Пауза", 37, 70, 40, WHITE, heavy)
	text(data.car, 480, 66, 14, AMBER, heavy, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in ROWS.size():
		var rect := _row_rect(i)
		if _group_start(i):
			text(GROUP_TITLES[ROWS[i][2]], 38, rect.position.y - 12.0, 13, MUTED, heavy)
		var focus := i == _selected
		var tint := INK if focus else WHITE
		rounded(rect, 12.0, AMBER if focus else Color(UiTokens.GLASS_SECONDARY, UiTokens.SURFACE_ALPHA_MID))
		var y := rect.position.y + 25.0
		var value := _value(ROWS[i][0])
		if data.winter and ROWS[i][0]=="bumps":
			text("Неровности",rect.position.x+17,y,18,Color(MUTED,0.65),heavy)
			text("Только на полигоне",rect.end.x-17,y,16,Color(MUTED,0.65),normal,HORIZONTAL_ALIGNMENT_RIGHT)
			continue
		var title: String = "Указатели и схема" if data.winter and ROWS[i][0]=="markings" else ROWS[i][1]
		text(title, rect.position.x + 17, y, 18, tint, heavy)
		if value != "":
			text(value, rect.end.x - 42, y, 17, INK if focus else MUTED, normal, HORIZONTAL_ALIGNMENT_RIGHT)
		if value != "" or focus:
			var c := rect.end - Vector2(20, 19)
			draw_polyline(PackedVector2Array([c + Vector2(-4, -6), c + Vector2(2, 0), c + Vector2(-4, 6)]), tint, 2.0, true)
	text("Управление", 554, 66, 21, WHITE, heavy)
	for i in SHORTCUTS.size():
		var y := 113.0 + i * 32.0
		rounded_outline(Rect2(554, y - 16, 82, 25), 8.0, HAIRLINE)
		var winter_help: bool = data.winter and SHORTCUTS[i][0]=="G / B"
		text("G" if winter_help else SHORTCUTS[i][0], 595, y + 2, 14, WHITE, heavy, HORIZONTAL_ALIGNMENT_CENTER)
		text("Указатели и схема трассы" if winter_help else SHORTCUTS[i][1], 652, y + 2, 17, MUTED)
	text("Enter — выбрать   ·   Esc — продолжить", 37, 654, 14, MUTED)
	if _dialog != "":
		_draw_dialog()


func _draw_dialog() -> void:
	draw_rect(Rect2(Vector2.ZERO, MENU_SIZE), UiTokens.SCRIM)
	rounded(DIALOG_RECT, 20.0, Color(UiTokens.GLASS_PRIMARY, 1.0))
	var d: Dictionary = DIALOGS[_dialog]
	text(d.title, 220, 282, 24, WHITE, heavy)
	text(d.body, 220, 318, 16, MUTED)
	_dialog_button(CANCEL_RECT, "Отмена", _dialog_sel == 0, false)
	_dialog_button(CONFIRM_RECT, d.confirm, _dialog_sel == 1, true)


func _dialog_button(rect: Rect2, label: String, focus: bool, danger: bool) -> void:
	var fill := Color(UiTokens.GLASS_SECONDARY, UiTokens.SURFACE_ALPHA_MID)
	if focus:
		fill = DANGER if danger else AMBER
	rounded(rect, rect.size.y * 0.5, fill)
	var tint := INK if focus else WHITE
	text(label, rect.get_center().x, rect.position.y + 32, 18, tint, heavy, HORIZONTAL_ALIGNMENT_CENTER)
