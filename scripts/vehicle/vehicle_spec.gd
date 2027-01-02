extends Resource

@export_group("Garage")
@export var title := ""
@export var body_style := ""
## Showroom data. Empty or zero means unknown, and the garage hides those fields.
@export var brand := "MITYATA"
@export var model_year := ""
@export var horsepower := 0
@export var top_speed_kmh := 0
@export var drivetrain := "Задний"
@export var description := ""
@export_file("*.tscn") var visual_path := ""
## Picture shown on the garage carousel card.
@export_file("*.png") var card_image := ""

@export_group("Chassis")
@export var mass_kg := 1450.0
@export var wheelbase := 2.65
@export var track := 1.55
@export var front_weight := 0.52
@export var cg_height := 0.48
@export var wheel_radius := 0.33
@export var wheel_inertia := 1.65
@export var drag_area := 0.74
## Driver's eye relative to the body origin (x: + right, y: up, z: - forward).
## Cars with the wheel on the right override it.
@export var eye_offset := Vector3(-0.3, 1.2, 0.2)

@export_group("Suspension (front, rear)")
@export var spring := Vector2(38000.0, 34000.0)
@export var compression := Vector2(2800.0, 2500.0)
@export var rebound := Vector2(4200.0, 3800.0)
@export var travel := Vector2(0.22, 0.23)
@export var anti_roll := Vector2(14000.0, 11000.0)

## Set from the tuning panel (not stored in the car file). Metres.
## wheel_offset: how far each wheel of an axle sits outside the body centre line.
## ride_height: body lift (+) or drop (-) at rest.
var wheel_offset := Vector2.ZERO
var ride_height := 0.0

@export_group("Engine and transmission")
@export var torque_nm := PackedFloat32Array([145, 205, 287, 366, 409, 420, 375, 311, 235])
@export var idle_rpm := 900.0
# Looped engine recording for the cabin sound. Empty uses the built-in synthesis.
@export_file("*.wav") var engine_sound := ""
@export_range(500, 10000) var engine_sound_rpm := 3000.0
@export_range(0.1, 2.0) var engine_sound_gain := 1.0
@export_file("*.wav") var engine_idle_sound := ""
@export_file("*.wav") var engine_load_sound := ""
@export_file("*.wav") var turbo_sound := ""
@export var limiter_rpm := 7500.0
@export var gears := PackedFloat32Array([3.25, 2.15, 1.55, 1.19, 0.96, 0.79])
@export var reverse_ratio := 3.2
@export var final_drive := 3.87
@export var shift_time := 0.16
@export var differential_preload := 72.0
@export var differential_power := 0.32

@export_group("Steering and tires")
@export var max_lock_deg := 55.0
@export var brake_torque := Vector2(2100.0, 1450.0)
@export var handbrake_nm := 3600.0
@export var tire_grip := Vector2.ONE
@export var peak_slip := 0.125
@export var peak_angle_deg := Vector2(8.0, 8.5)

func validation_error() -> String:
	for n in [mass_kg, wheelbase, track, cg_height, wheel_radius, wheel_inertia, drag_area,
			idle_rpm, limiter_rpm, reverse_ratio, final_drive, shift_time, max_lock_deg,
			peak_slip, handbrake_nm]:
		if not is_finite(n) or n <= 0.0:
			return "Неверные параметры кузова, двигателя или шин"
	for pair in [spring, compression, rebound, travel, brake_torque, tire_grip, peak_angle_deg]:
		if not pair.is_finite() or pair.x <= 0.0 or pair.y <= 0.0:
			return "Параметры осей должны быть положительными"
	if not anti_roll.is_finite() or anti_roll.x < 0 or anti_roll.y < 0:
		return "Неверные параметры стабилизаторов"
	if not is_finite(front_weight) or front_weight < 0.2 or front_weight > 0.8:
		return "Недопустимая развесовка"
	if max_lock_deg >= 85 or idle_rpm >= limiter_rpm or gears.is_empty() or torque_nm.size() < 2:
		return "Проверьте углы, обороты и передаточные числа"
	if not is_finite(differential_preload) or differential_preload < 0 or not is_finite(differential_power) or differential_power < 0 or differential_power > 0.5:
		return "Проверьте преднатяг и блокировку дифференциала"
	for value in gears:
		if not is_finite(value) or value <= 0:
			return "Передаточные числа должны быть положительными"
	for value in torque_nm:
		if not is_finite(value) or value < 0:
			return "Некорректная кривая момента"
	for axle in 2:
		if static_sag(axle) >= travel[axle]:
			return "Недостаточный ход подвески для массы автомобиля"
	return ""

func static_sag(axle: int) -> float:
	var fraction := front_weight if axle == 0 else 1.0 - front_weight
	return mass_kg * 9.81 * 0.5 * fraction / spring[axle]

func axle_track(axle: int) -> float:
	return track + 2.0 * wheel_offset[axle]

## Spring sag the suspension starts from. Raising the body increases it, so the
## body rises by the same amount while the static load compression stays the same.
func rest_sag(axle: int) -> float:
	return maxf(static_sag(axle) + ride_height, 0.02)

func place_wheels(model: Node3D) -> void:
	for i in 4:
		var axle := i >> 1
		# Wheel centres are relative to the car root, which sits at ride_height.
		var center := Vector3((i % 2 - 0.5) * axle_track(axle), wheel_radius - ride_height, ((i >> 1) - 0.5) * wheelbase)
		model.set_wheel(i, center, 0.0, 0.0)

func peak_torque() -> int:
	var peak := 0.0
	for torque in torque_nm:
		peak = maxf(peak, torque)
	return roundi(peak)

func mount_visual(parent: Node3D) -> Node3D:
	var scene := load(visual_path) as PackedScene
	if scene == null:
		push_error("Не удалось загрузить модель " + visual_path)
		return null
	var model = scene.instantiate()
	if not model is Node3D or not model.has_method("set_wheel") or not model.has_method("set_brakes"):
		push_error("Модель должна поддерживать set_wheel и set_brakes: " + visual_path)
		model.free()
		return null
	parent.add_child(model)
	place_wheels(model)
	return model
