extends "res://scripts/ui/hud_canvas.gd"

const CORNERS := ["ЛП", "ПП", "ЛЗ", "ПЗ"]


func _draw() -> void:
	if data.is_empty():
		return
	begin()
	origin(Vector2(35, 136))
	card(Rect2(0, 0, 373, 340 if data.has("step_us") else 303), PANEL, 16.0)
	text("ТЕЛЕМЕТРИЯ", 18, 30, 17, WHITE, heavy)
	text("%d FPS   /   %d Гц" % [roundi(data.fps), Engine.physics_ticks_per_second], 355, 29, 14, AMBER, heavy, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(18, 45, 337, 1), HAIRLINE)
	text("Угол заноса", 18, 73, 15, MUTED)
	text("%+.1f°" % data.angle, 168, 73, 16, WHITE, heavy, HORIZONTAL_ALIGNMENT_RIGHT)
	text("Руль", 200, 73, 15, MUTED)
	text("%+.1f°" % data.steering, 355, 73, 16, WHITE, heavy, HORIZONTAL_ALIGNMENT_RIGHT)
	text("Боковая", 18, 101, 15, MUTED)
	text("%.2f g" % data.g_force, 168, 101, 16, WHITE, heavy, HORIZONTAL_ALIGNMENT_RIGHT)
	text("Об/мин", 200, 101, 15, MUTED)
	text(str(roundi(data.rpm)), 355, 101, 16, WHITE, heavy, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(18, 118, 337, 1), HAIRLINE)
	text("Колесо", 18, 143, 14, MUTED)
	text("Нагрузка", 165, 143, 14, MUTED, normal, HORIZONTAL_ALIGNMENT_RIGHT)
	text("Увод", 255, 143, 14, MUTED, normal, HORIZONTAL_ALIGNMENT_RIGHT)
	text("Сжатие", 355, 143, 14, MUTED, normal, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 4:
		var y := 175 + i * 33
		text(CORNERS[i], 18, y, 15, AMBER if data.loads[i] > 0 else MUTED, heavy)
		text("%d Н" % roundi(data.loads[i]), 165, y, 15, WHITE, normal, HORIZONTAL_ALIGNMENT_RIGHT)
		text("%+.1f°" % data.slips[i], 255, y, 15, WHITE, normal, HORIZONTAL_ALIGNMENT_RIGHT)
		text("%d мм" % roundi(data.travel[i]), 355, y, 15, WHITE, normal, HORIZONTAL_ALIGNMENT_RIGHT)
	if data.has("step_us"):
		draw_rect(Rect2(18, 293, 337, 1), HAIRLINE)
		text("Расчёт физики машины", 18, 321, 15, MUTED)
		text("%d мкс" % roundi(data.step_us), 355, 321, 16, AMBER, heavy, HORIZONTAL_ALIGNMENT_RIGHT)
