extends RefCounted
## The drivetrain and wheels always use the same live spec. Recompute from the
## immutable resource on every edit so that multipliers never compound.
signal changed

const Spec = preload("res://scripts/vehicle/vehicle_spec.gd")
const Settings = preload("res://scripts/game_settings.gd")
const DriftScore = preload("res://scripts/effects/drift_score.gd")
const TABS := ["Двигатель", "Передачи", "Подвеска", "Шины и тормоза", "Очки"]
## Short explanation shown by the info icon next to each setting. Keys match _add() calls.
const HELP := {
	"torque": "Процент от заводской кривой момента двигателя. Больше — сильнее тяга на всех оборотах, но выше риск пробуксовки.",
	"final_drive": "Главная пара. Больше число — выше тяга и разгон, но ниже максимальная скорость.",
	"shift": "Время переключения передач в миллисекундах. Меньше — быстрее переключение, но резче рывок.",
	"lock": "Блокировка дифференциала в процентах. Больше — задние колёса сильнее работают вместе, машина стабильнее на выходе из поворота, но труднее управлять заносом.",
	"preload_nm": "Преднатяг дифференциала в Н·м: с каким усилием дифференциал удерживает колёса вместе до начала блокировки.",
	"gear_0": "Передаточное число передачи. Больше — выше тяга и разгон на этой передаче, но ниже скорость на пределе.",
	"gear_1": "Передаточное число передачи. Больше — выше тяга и разгон на этой передаче, но ниже скорость на пределе.",
	"gear_2": "Передаточное число передачи. Больше — выше тяга и разгон на этой передаче, но ниже скорость на пределе.",
	"gear_3": "Передаточное число передачи. Больше — выше тяга и разгон на этой передаче, но ниже скорость на пределе.",
	"gear_4": "Передаточное число передачи. Больше — выше тяга и разгон на этой передаче, но ниже скорость на пределе.",
	"reverse": "Передаточное число задней передачи. Больше — сильнее тяга назад.",
	"spring_f": "Жёсткость пружин передней оси в процентах от заводской. Жёстче — меньше просадка и крен, но хуже сцепление на неровностях.",
	"spring_r": "Жёсткость пружин задней оси в процентах от заводской. Жёстче — меньше просадка и крен, но хуже сцепление на неровностях.",
	"damp_f": "Жёсткость амортизаторов передней оси в процентах. Жёстче — кузов стабильнее, но колёса хуже следуют за дорогой.",
	"damp_r": "Жёсткость амортизаторов задней оси в процентах. Жёстче — кузов стабильнее, но колёса хуже следуют за дорогой.",
	"roll_f": "Жёсткость стабилизатора передней оси. Больше — меньше крен в поворотах, но меньше сцепление при перекосе кузова.",
	"roll_r": "Жёсткость стабилизатора задней оси. Больше — меньше крен в поворотах, но меньше сцепление при перекосе кузова.",
	"wheel_f": "Вылет передних колёс в мм: насколько колёса вынесены наружу относительно кузова. Больше — шире колея и устойчивее.",
	"wheel_r": "Вылет задних колёс в мм: насколько колёса вынесены наружу относительно кузова. Больше — шире колея и устойчивее.",
	"ride": "Высота кузова в мм. Отрицательное значение — ниже посадка и центр тяжести, но меньше клиренс; положительное — выше.",
	"grip_f": "Сцепление передних шин в процентах. Больше — шина держит сильнее, меньше — легче уйти в занос.",
	"grip_r": "Сцепление задних шин в процентах. Больше — шина держит сильнее, меньше — легче уйти в занос.",
	"brake_f": "Сила передних тормозов в процентах. Больше — короче торможение, но выше риск блокировки колёс.",
	"brake_r": "Сила задних тормозов в процентах. Больше — короче торможение, но выше риск блокировки колёс.",
	"handbrake": "Момент ручного тормоза в Н·м. Больше — сильнее блокирует задние колёса, легче вводить занос.",
	"steering": "Максимальный угол поворота передних колёс в градусах. Больше — меньше радиус разворота, но руль чувствительнее.",
	"score_grace": "Сколько секунд цепочка заноса держится после того, как занос закончился.",
	"score_min_angle": "Минимальный угол заноса в градусах, с которого занос начинает засчитываться.",
	"score_min_speed": "Минимальная скорость в км/ч, с которой занос засчитывается.",
	"score_max_angle": "Угол заноса в градусах, при котором начисляется максимум очков за угол.",
	"score_combo_time": "Сколько секунд занос должен держаться, чтобы множитель вырос на единицу.",
	"score_combo_max": "Максимальный множитель очков.",
	"score_rate": "Процент от базового начисления очков за занос.",
}
## Rows with this prefix belong to the shared drift score balance, not the car.
const SCORE_PREFIX := "score_"
## Allowed float error when a saved value is read back against its limits.
const ROUND_SLACK := 1e-6

var factory: Spec
var spec: Spec
var rows: Array[Dictionary] = []
var _by_tab: Array[Array] = []
var _by_key := {}
var values := {}
var saved := {}
var _settings: Settings
var _car_id: String
var _tab := 0

func _init(settings: Settings) -> void:
	_settings = settings
	_car_id = settings.selected
	factory = settings.cars[_car_id]
	spec = factory.duplicate(true)

	for i in TABS.size():
		_by_tab.append([])
	_tab = 0
	_add("torque", "Момент двигателя", 100, 65, 130)
	_add("final_drive", "Главная пара", factory.final_drive, 2.5, 5.5, 0.01, "")
	_add("shift", "Время переключения", factory.shift_time * 1000, 60, 400, 5, " мс")
	_add("lock", "Блокировка дифференциала", factory.differential_power * 100, 0, 50)
	_add("preload_nm", "Преднатяг дифференциала", factory.differential_preload, 0, 180, 1, " Н·м")

	_tab = 1
	for i in factory.gears.size():
		var base: float = factory.gears[i]
		_add("gear_%d" % i, "Передача %d" % (i + 1), base, base * 0.7, base * 1.3, 0.01, "")
	_add("reverse", "Задняя передача", factory.reverse_ratio, factory.reverse_ratio * 0.7, factory.reverse_ratio * 1.3, 0.01, "")

	_tab = 2
	_add("spring_f", "Передние пружины", 100, _spring_min(0), 150)
	_add("spring_r", "Задние пружины", 100, _spring_min(1), 150)
	_add("damp_f", "Амортизаторы передние", 100, 60, 150)
	_add("damp_r", "Амортизаторы задние", 100, 60, 150)
	_add("roll_f", "Стабилизатор передний", 100, 0, 180)
	_add("roll_r", "Стабилизатор задний", 100, 0, 180)
	# Wheel offset per axle, in mm outside the body centre line.
	_add("wheel_f", "Вылет передних колёс", 0, -30, 60, 1, " мм")
	_add("wheel_r", "Вылет задних колёс", 0, -30, 60, 1, " мм")
	# Body height in mm: negative lowers the car. Never lower than the spring allows.
	var drop := minf(factory.static_sag(0), factory.static_sag(1)) - 0.02
	_add("ride", "Высота кузова", 0, maxf(-drop * 1000.0, -120.0), 80, 1, " мм")

	_tab = 3
	_add("grip_f", "Сцепление спереди", 100, 70, 130)
	_add("grip_r", "Сцепление сзади", 100, 70, 130)
	_add("brake_f", "Передние тормоза", 100, 60, 150)
	_add("brake_r", "Задние тормоза", 100, 60, 150)
	_add("handbrake", "Ручной тормоз", factory.handbrake_nm, 1000, 5500, 50, " Н·м")
	_add("steering", "Угол выворота", factory.max_lock_deg, 25, 70, 1, "°")

	_tab = 4
	_add("score_grace", "Держать цепочку после заноса", DriftScore.GRACE, 0.5, 3.0, 0.1, " с")
	_add("score_min_angle", "Минимальный угол заноса", DriftScore.MIN_ANGLE, 0, 20, 1, "°")
	_add("score_min_speed", "Минимальная скорость", DriftScore.MIN_SPEED, 0, 80, 5, " км/ч")
	_add("score_max_angle", "Угол, дающий максимум", DriftScore.MAX_ANGLE, 20, 70, 1, "°")
	_add("score_combo_time", "Время на +1 к множителю", DriftScore.COMBO_TIME, 1, 6, 0.5, " с")
	_add("score_combo_max", "Максимальный множитель", DriftScore.COMBO_MAX, 2, 10, 0.5, "×")
	_add("score_rate", "Начисление очков", 100, 50, 200, 10, " %")

	var overrides := settings.load_tuning()
	var score_overrides := settings.load_score()
	for row in rows:
		var source: Dictionary = score_overrides if row.key.begins_with(SCORE_PREFIX) else overrides
		var value = source.get(row.key, row.base)
		# Bounds such as 0.7 × gear ratio are not round numbers. Saved text can lose their last digits,
		# so a value at the limit is pulled back inside instead of being thrown away.
		var slack := ROUND_SLACK * maxf(1.0, absf(row.hi))
		if (value is float or value is int) and is_finite(value) and value >= row.lo - slack and value <= row.hi + slack:
			values[row.key] = clampf(float(value), row.lo, row.hi)
		else:
			values[row.key] = row.base
	saved = values.duplicate()
	_apply()

func _spring_min(axis: int) -> float:
	# Leave room for suspension compression with heavier imported vehicles.
	return clampf(ceilf(100.0 * factory.static_sag(axis) / factory.travel[axis]) + 1.0, 70, 100)

func _add(key: String, label: String, base: float, lo: float, hi: float, step := 1.0, unit := " %") -> void:
	_by_key[key] = rows.size()
	_by_tab[_tab].append(rows.size())
	rows.append({"key": key, "label": label, "base": base, "lo": minf(lo, base), "hi": maxf(hi, base),
		"step": step, "unit": unit, "tab": _tab})

## Indices into `rows` for one tab, in display order.
func tab_rows(tab: int) -> Array:
	return _by_tab[tab]

func index_of(key: String) -> int:
	return _by_key[key]

func edit(index: int, value: float) -> void:
	if not is_finite(value):
		return
	var row := rows[index]
	var next := clampf(snappedf(value, row.step), row.lo, row.hi)
	if absf(value - row.base) < row.step * 0.5:
		next = row.base
	if is_equal_approx(values[row.key], next):
		return
	values[row.key] = next
	_apply()

func formatted(index: int) -> String:
	var row := rows[index]
	var value: float = values[row.key]
	if row.key == "torque":
		return "%d Н·м   /   %d %%" % [spec.peak_torque(), roundi(value)]
	if row.step < 1:
		return "%.2f%s" % [value, row.unit]
	return str(roundi(value)) + row.unit

func dirty() -> bool:
	return values != saved

func save() -> bool:
	var overrides := {}
	var score_overrides := {}
	for row in rows:
		if is_equal_approx(values[row.key], row.base):
			continue
		var target: Dictionary = score_overrides if row.key.begins_with(SCORE_PREFIX) else overrides
		target[row.key] = values[row.key]
	if not _settings.save_tuning(_car_id, overrides) or not _settings.save_score(score_overrides):
		return false
	saved = values.duplicate()
	return true

func undo() -> void:
	values = saved.duplicate()
	_apply()

func reset_factory() -> bool:
	if not _settings.save_tuning(_car_id, {}) or not _settings.save_score({}):
		return false
	for row in rows:
		values[row.key] = row.base
	saved = values.duplicate()
	_apply()
	return true

## Values for the drift score engine, in the units it reads.
func score_balance() -> Dictionary:
	return {
		"grace": values.score_grace, "min_angle": values.score_min_angle,
		"min_speed": values.score_min_speed, "max_angle": values.score_max_angle,
		"combo_time": values.score_combo_time, "combo_max": values.score_combo_max,
		"rate": values.score_rate / 100.0,
	}

func _apply() -> void:
	var curve := factory.torque_nm.duplicate()
	for i in curve.size():
		curve[i] = factory.torque_nm[i] * values.torque / 100.0
	spec.torque_nm = curve
	spec.final_drive = values.final_drive
	spec.shift_time = values.shift / 1000.0
	spec.differential_power = values.lock / 100.0
	spec.differential_preload = values.preload_nm
	var gears := factory.gears.duplicate()
	for i in gears.size():
		gears[i] = values["gear_%d" % i]
	spec.gears = gears
	spec.reverse_ratio = values.reverse
	spec.max_lock_deg = values.steering
	spec.spring = factory.spring * (Vector2(values.spring_f, values.spring_r) / 100.0)
	var damping := Vector2(values.damp_f, values.damp_r) / 100.0
	spec.compression = factory.compression * damping
	spec.rebound = factory.rebound * damping
	spec.anti_roll = factory.anti_roll * (Vector2(values.roll_f, values.roll_r) / 100.0)
	spec.tire_grip = factory.tire_grip * (Vector2(values.grip_f, values.grip_r) / 100.0)
	spec.brake_torque = factory.brake_torque * (Vector2(values.brake_f, values.brake_r) / 100.0)
	spec.handbrake_nm = values.handbrake
	spec.wheel_offset = Vector2(values.wheel_f, values.wheel_r) / 1000.0
	spec.ride_height = values.ride / 1000.0
	changed.emit()
