extends "res://scripts/ui/hud_canvas.gd"

signal action_requested(action: String)

const MENU_SIZE := Vector2(1020, 624)
const MENU_KEYS := ["car", "surface_id", "surface", "profile", "manual", "camera", "markings", "bumps"]
const ROWS := [
	["resume", "Продолжить"],
	["reset", "На старт"],
	["surface", "Покрытие"],
	["profile", "Профиль"],
	["transmission", "Коробка передач"],
	["camera", "Камера"],
	["markings", "Разметка"],
	["bumps", "Неровности"],
	["menu", "В главное меню"],
	["quit", "Выйти из игры"],
]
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
	["F2", "Тюнинг машины"],
	["F3", "Телеметрия"],
	["G / B", "Разметка / неровности"],
	["V / T", "Звук / антипробуксовка (Arcade)"],
	["ESC", "Пауза / продолжить"]
]

var _selected := 0
var _panel_pos: Vector2


func refresh(snapshot: Dictionary) -> void:
	for key in MENU_KEYS:
		if data.get(key) != snapshot[key]:
			data[key] = snapshot[key]
			if visible:
				queue_redraw()


func open() -> void:
	_selected = 0
	show()
	queue_redraw()


func _row_rect(index: int) -> Rect2:
	return Rect2(38, 103 + index * 50, 444, 44)


func _hit(point: Vector2) -> int:
	for i in ROWS.size():
		if _row_rect(i).has_point(point):
			return i
	return -1


func _activate(direction: int = 1) -> void:
	var action: String = ROWS[_selected][0]
	if action == "surface":
		action = "surface_%d" % posmod(int(data.surface_id) + direction, 4)
	elif direction < 0 and (action == "profile" or action == "camera"):
		action = "prev_" + action
	action_requested.emit(action)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible or data.is_empty():
		return
	if event is InputEventMouse:
		var point: Vector2 = event.position / _scale_factor - _panel_pos
		var row := _hit(point)
		if row < 0:
			return
		if row != _selected:
			_selected = row
			queue_redraw()
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_activate()
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up"):
		_selected = posmod(_selected + (1 if event.is_action_pressed("ui_down") else -1), ROWS.size())
		queue_redraw()
	elif event.is_action_pressed("ui_accept"):
		_activate()
	elif _selected >= 2 and _selected <= 7 and (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
		_activate(-1 if event.is_action_pressed("ui_left") else 1)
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
	_panel_pos = ((area - MENU_SIZE) * 0.5).round()
	draw_rect(Rect2(Vector2.ZERO, area), Color(0.01, 0.03, 0.06, 0.49))
	origin(_panel_pos)
	draw_rect(Rect2(Vector2.ZERO, MENU_SIZE), Color(INK, 0.98))
	draw_rect(Rect2(0, 0, MENU_SIZE.x, 4), AMBER)
	draw_rect(Rect2(517, 33, 1, 551), HAIRLINE)
	text("ПАУЗА", 37, 70, 42, WHITE, racing)
	text(data.car, 480, 66, 14, AMBER, heavy, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in ROWS.size():
		var rect := _row_rect(i)
		var focus := i == _selected
		var tint := INK if focus else WHITE
		draw_rect(rect, AMBER if focus else Color(0.1, 0.16, 0.23, 0.85))
		var y := rect.position.y + 29
		var value := _value(ROWS[i][0])
		text(ROWS[i][1], rect.position.x + 17, y, 18, tint, heavy)
		if value != "":
			text(value, rect.end.x - 42, y, 17, INK if focus else MUTED, normal, HORIZONTAL_ALIGNMENT_RIGHT)
		if value != "" or focus:
			var c := rect.end - Vector2(20, 24)
			draw_polyline(PackedVector2Array([c + Vector2(-4, -6), c + Vector2(2, 0), c + Vector2(-4, 6)]), tint, 2.0, true)
	text("УПРАВЛЕНИЕ", 554, 66, 21, WHITE, heavy)
	for i in SHORTCUTS.size():
		var y := 113.0 + i * 32.0
		draw_rect(Rect2(554, y - 16, 82, 25), HAIRLINE)
		text(SHORTCUTS[i][0], 595, y + 2, 14, WHITE, heavy, HORIZONTAL_ALIGNMENT_CENTER)
		text(SHORTCUTS[i][1], 652, y + 2, 17, MUTED)
