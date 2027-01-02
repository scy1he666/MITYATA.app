extends "res://scripts/ui/hud_canvas.gd"
## Uses the HUD's logical coordinates for both drawing and input.
signal expansion_changed(open: bool)

const Tuning = preload("res://scripts/vehicle/tuning.gd")
const SIZE := Vector2(432, 700)
const ROW_Y := 124.0
const ROW_H := 50.0
const RAIL := 376.0
const TOGGLE := Rect2(216, 0, 216, 52)
const CLOSE := Rect2(370, 10, 52, 50)
const SAVE := Rect2(22, 596, 218, 48)
const UNDO := Rect2(250, 596, 160, 48)
const RESET := Rect2(22, 650, 388, 40)
const RED := UiTokens.DANGER_SOFT
const DARK := UiTokens.GLASS_SECONDARY
const GREEN := UiTokens.SUCCESS

var in_garage := false
## The garage turns this on. On the track the panel stays hidden and ignores input.
var available := false
var _closing_dirty := false
var _open := 1.0
var setup: Tuning
var expanded := false
var tab := 0
var _focus := -1
var _drag := -1
var _hover := Vector2(-1, -1)
var _confirm := false
var _message := ""
var _failed := false
# Global row index whose description card is open, -1 when closed.
var _help := -1

func bind(tuning: Tuning) -> void:
	setup = tuning
	_focus = -1
	_drag = -1
	_confirm = false
	_closing_dirty = false
	_failed = false
	_message = ""
	queue_redraw()

func toggle() -> void:
	if not available:
		return
	if expanded and in_garage and setup.dirty():
		_closing_dirty = true
		_confirm = false
		_drag = -1
		queue_redraw()
		return
	_closing_dirty = false
	expanded = not expanded
	_open = 0.0 if expanded else 1.0
	expansion_changed.emit(expanded)
	_drag = -1
	_focus = -1
	_confirm = false
	_hover = Vector2(-1, -1)
	queue_redraw()

func _process(dt: float) -> void:
	if expanded and _open < 1.0:
		_open = minf(1.0,_open+dt/0.16)
		queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_drag = -1

func _corner() -> Vector2:
	if in_garage:
		return Vector2(64.0-18.0*pow(1.0-_open,3.0),roundf((area.y-SIZE.y)*0.5)+30.0)
	return Vector2(area.x - SIZE.x - 32.0 + 14.0*pow(1.0-_open,3.0),28.0)

func _leave(save: bool) -> void:
	if save:
		_commit(false)
		if _failed:
			_closing_dirty = false
			return
	else:
		setup.undo()
	toggle()

# Tab edges, from 22 to 410: each tab takes space in proportion to its label.
func _tab_rect(i: int) -> Rect2:
	var edges: Array[float] = [22.0]
	var widths: Array[float] = []
	var total := 0.0
	for caption in Tuning.TABS:
		var w := heavy.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 28.0
		widths.append(w)
		total += w
	for w in widths:
		edges.append(edges[-1] + w * 388.0 / total)
	return Rect2(edges[i], 70, edges[i + 1] - edges[i], 42)

func _count() -> int:
	return setup.tab_rows(tab).size()


# Index in setup.rows for a row shown on the current tab.
func _global(local: int) -> int:
	return setup.tab_rows(tab)[local]


func _row_at(point: Vector2) -> int:
	if not Rect2(18, ROW_Y, 396, ROW_H * _count()).has_point(point):
		return -1
	return floori((point.y - ROW_Y) / ROW_H)

func _choose_tab(index: int) -> void:
	tab = posmod(index, Tuning.TABS.size())
	_confirm = false
	_focus = -1
	_drag = -1
	queue_redraw()

func _edit(row: int, value: float) -> void:
	_confirm = false
	_failed = false
	_message = ""
	_focus = row
	setup.edit(_global(row), value)
	queue_redraw()

func _slide(x: float) -> void:
	var row := setup.rows[_global(_drag)]
	_edit(_drag, lerpf(row.lo, row.hi, clampf((x - 28.0) / RAIL, 0.0, 1.0)))

func _step(row: int, direction: int) -> void:
	var item := setup.rows[_global(row)]
	_edit(row, setup.values[item.key] + item.step * direction)

func _commit(reset: bool) -> void:
	_failed = not (setup.reset_factory() if reset else setup.save())
	_confirm = false
	_message = "Заводские настройки восстановлены" if reset else "Настройки сохранены"
	if _failed:
		_message = "Ошибка записи. Повторите попытку"
	queue_redraw()

func _cancel() -> void:
	if not _confirm:
		setup.undo()
		_message = "Изменения отменены"
		_failed = false
	_confirm = false
	queue_redraw()

func _press(point: Vector2) -> void:
	if _closing_dirty:
		if SAVE.has_point(point):
			_leave(true)
		elif UNDO.has_point(point):
			_leave(false)
		elif CLOSE.has_point(point) or RESET.has_point(point):
			_closing_dirty = false
			queue_redraw()
		return
	if not expanded or CLOSE.has_point(point):
		toggle()
		return
	if SAVE.has_point(point):
		_commit(_confirm)
	elif UNDO.has_point(point):
		_cancel()
	elif RESET.has_point(point):
		_confirm = not _confirm
	else:
		var icon := _help_hit(point)
		if icon >= 0:
			_help = -1 if _help == icon else icon
			queue_redraw()
			return
		_help = -1
		for i in Tuning.TABS.size():
			if _tab_rect(i).has_point(point):
				_choose_tab(i)
				return
		var row := _row_at(point)
		if row >= 0:
			_focus = row
			if point.y - ROW_Y - row * ROW_H >= 25:
				_drag = row
				_slide(point.x)
	queue_redraw()

func _keyboard(event: InputEventKey) -> bool:
	if _closing_dirty:
		match event.physical_keycode:
			KEY_ENTER, KEY_KP_ENTER: _leave(true)
			KEY_BACKSPACE: _leave(false)
			KEY_ESCAPE:
				_closing_dirty = false
				queue_redraw()
		return true
	if in_garage and event.physical_keycode == KEY_T:
		toggle()
		return true
	match event.physical_keycode:
		KEY_ESCAPE:
			if _confirm: _cancel()
			else: toggle()
		KEY_TAB: _choose_tab(tab + (-1 if event.shift_pressed else 1))
		KEY_DOWN, KEY_UP:
			if _focus < 0:
				_focus = 0 if event.physical_keycode == KEY_DOWN else _count() - 1
			else:
				_focus = posmod(_focus + (1 if event.physical_keycode == KEY_DOWN else -1), _count())
			queue_redraw()
		KEY_LEFT, KEY_RIGHT:
			_step(maxi(_focus, 0), 1 if event.physical_keycode == KEY_RIGHT else -1)
		KEY_ENTER, KEY_KP_ENTER: _commit(_confirm)
		KEY_BACKSPACE: _cancel()
		_: return false
	return true

func _input(event: InputEvent) -> void:
	if not available or not is_visible_in_tree() or not setup:
		return
	if event is InputEventKey and expanded and event.pressed:
		if (not event.echo or event.physical_keycode in [KEY_LEFT, KEY_RIGHT]) and _keyboard(event):
			get_viewport().set_input_as_handled()
		return
	if in_garage and event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_B:
			if _closing_dirty:
				_closing_dirty = false
				queue_redraw()
			else:
				toggle()
		elif event.button_index == JOY_BUTTON_A and _closing_dirty:
			_leave(true)
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventMouse:
		return
	var point: Vector2 = event.position / _scale_factor - _corner()
	var inside := (Rect2(Vector2.ZERO, SIZE) if expanded else TOGGLE).has_point(point)
	if event is InputEventMouseMotion:
		var hover := point if inside else Vector2(-1, -1)
		if _hover != hover:
			_hover = hover
			queue_redraw()
		if _drag >= 0:
			if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
				_slide(point.x)
			else:
				_drag = -1
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _drag >= 0:
			_drag = -1
			queue_redraw()
			get_viewport().set_input_as_handled()
			return
		if event.pressed and inside:
			if event.button_index == MOUSE_BUTTON_LEFT:
				_press(point)
			elif expanded and not _closing_dirty and _row_at(point) >= 0 and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				_step(_row_at(point), 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
	if inside or _drag >= 0:
		get_viewport().set_input_as_handled()

func _draw() -> void:
	if not setup or not available:
		return
	begin()
	origin(_corner())
	if not expanded:
		_draw_toggle()
		return
	if not in_garage:
		draw_rect(Rect2(-_corner(),area),Color(0,0,0,0.08*_open))
	card(Rect2(Vector2.ZERO, SIZE), Color(INK, 0.98), 20.0)
	card(Rect2(20, 0, SIZE.x - 40, 3), AMBER, 1.5)
	text("ТЮНИНГ", 22, 45, 25, WHITE, racing)
	text(setup.spec.title, 358, 43, 16, AMBER, heavy, HORIZONTAL_ALIGNMENT_RIGHT)
	var c := CLOSE.get_center()
	var cross := AMBER if CLOSE.has_point(_hover) else WHITE
	for dx in [-7, 7]:
		draw_line(c - Vector2(dx, 7), c + Vector2(dx, 7), cross, 2.2, true)
	for i in Tuning.TABS.size():
		var rect := _tab_rect(i)
		var active := tab == i
		card(rect, DARK if active or rect.has_point(_hover) else UiTokens.GLASS_PRIMARY, 12.0)
		if active:
			card(Rect2(rect.position.x + 14, rect.end.y - 3, rect.size.x - 28, 3), AMBER, 1.5)
		# Long captions shrink until they fit inside their tab.
		var px := 13
		while px > 10 and heavy.get_string_size(Tuning.TABS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > rect.size.x - 10.0:
			px -= 1
		text(Tuning.TABS[i], rect.get_center().x, 97, px, WHITE if active else MUTED, heavy, HORIZONTAL_ALIGNMENT_CENTER)
	for i in _count():
		_draw_slider(i)
	if _help >= 0 and setup.rows[_help].tab == tab:
		_draw_help(_help)
	_draw_actions()


# Info icon right after the row label.
func _help_icon(local_row: int) -> Rect2:
	var label: String = setup.rows[_global(local_row)].label
	var x := 22.0 + normal.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 18.0
	return Rect2(x - 10.0, ROW_Y + local_row * ROW_H + 9.0, 20.0, 20.0)


func _help_hit(point: Vector2) -> int:
	for i in _count():
		if _help_icon(i).has_point(point):
			return _global(i)
	return -1


func _draw_help(index: int) -> void:
	var row := setup.rows[index]
	var rect := Rect2(22, 484, 388, 104)
	card(rect, Color(INK, 0.98), 12.0)
	text(row.label, 36, 508, 15, AMBER, heavy)
	draw_multiline_string(normal, Vector2(36, 530), Tuning.HELP.get(row.key, ""), HORIZONTAL_ALIGNMENT_LEFT, 360, 14, -1, Color(WHITE, 0.92))

func _draw_toggle() -> void:
	card(TOGGLE, DARK if TOGGLE.has_point(_hover) else PANEL, 14.0)
	card(Rect2(216, 8, 4, 36), AMBER, 2.0)
	for i in 3:
		var y := 18 + i * 8
		draw_line(Vector2(240, y), Vector2(262, y), WHITE, 2.0, true)
		draw_circle(Vector2(246 if i == 1 else 256, y), 3.2, AMBER)
	text("ТЮНИНГ", 277, 33, 18, WHITE, heavy)
	keycap("F2", 378, 14, 38)
	if setup.dirty():
		draw_circle(Vector2(426, 5), 5, AMBER)

func _draw_slider(local_row: int) -> void:
	var index := _global(local_row)
	var row := setup.rows[index]
	var value: float = setup.values[row.key]
	var y := ROW_Y + local_row * ROW_H
	var hot := _drag == local_row or _row_at(_hover) == local_row or _focus == local_row
	var x := 28 + RAIL * inverse_lerp(row.lo, row.hi, value)
	var base := 28 + RAIL * inverse_lerp(row.lo, row.hi, row.base)
	text(row.label, 22, y + 22, 17, WHITE if hot else MUTED)
	var icon := _help_icon(local_row)
	var open := _help == index
	var lit := open or icon.has_point(_hover)
	draw_arc(icon.get_center(), 9.0, 0.0, TAU, 24, AMBER if lit else MUTED, 1.5, true)
	text("i", icon.get_center().x, icon.get_center().y + 5.0, 13, AMBER if lit else MUTED, heavy, HORIZONTAL_ALIGNMENT_CENTER)
	text(setup.formatted(index), 410, y + 22, 17, AMBER if not is_equal_approx(value, row.base) else WHITE, heavy, HORIZONTAL_ALIGNMENT_RIGHT)
	card(Rect2(28, y + 40, RAIL, 5), Color("#44566c"), 2.5)
	card(Rect2(28, y + 40, x - 28, 5), AMBER, 2.5)
	draw_rect(Rect2(base - 1, y + 34, 2, 17), Color(WHITE, 0.8))
	var c := Vector2(x, y + 42.5)
	draw_circle(c, 10 if hot else 8, WHITE)
	draw_circle(c, 5 if hot else 4, AMBER if hot else INK)

func _draw_actions() -> void:
	if _closing_dirty:
		card(Rect2(10,66,412,410),Color(INK,0.95),14.0)
		text("Сохранить изменения?",216,245,24,WHITE,heavy,HORIZONTAL_ALIGNMENT_CENTER)
		text("Enter   Сохранить      ·      Backspace   Сбросить",216,287,15,MUTED,normal,HORIZONTAL_ALIGNMENT_CENTER)
		_button(SAVE,"Сохранить и выйти",AMBER,INK)
		_button(UNDO,"Не сохранять",DARK,WHITE)
		text("Esc    Продолжить настройку",216,602,16,MUTED,heavy,HORIZONTAL_ALIGNMENT_CENTER)
		return
	draw_rect(Rect2(22, 486, 388, 1), HAIRLINE)
	if _confirm:
		text("Сбросить настройки " + setup.spec.title + " и очков?", 216, 511, 16, WHITE, heavy, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var status := _message
		var tint := RED if _failed else GREEN
		if status.is_empty():
			status = "Enter   Сохранить     ·     Backspace   Отменить" if setup.dirty() else "Tab   Сменить раздел     ·     ←   →   Настроить"
			tint = AMBER if setup.dirty() else MUTED
		text(status, 216, 511, 15, tint, heavy, HORIZONTAL_ALIGNMENT_CENTER)
	_button(SAVE, "СБРОСИТЬ" if _confirm else "СОХРАНИТЬ", RED if _confirm else AMBER, INK)
	_button(UNDO, "НАЗАД" if _confirm else "ОТМЕНИТЬ", DARK, WHITE)
	if not _confirm:
		text("Вернуть заводские настройки", 216, 675, 16, WHITE if RESET.has_point(_hover) else MUTED, heavy, HORIZONTAL_ALIGNMENT_CENTER)

func _button(rect: Rect2, label: String, fill: Color, tint: Color) -> void:
	card(rect, fill.lightened(0.18) if rect.has_point(_hover) else fill, 14.0)
	text(label, rect.get_center().x, rect.get_center().y + 6, 17, tint, heavy, HORIZONTAL_ALIGNMENT_CENTER)
