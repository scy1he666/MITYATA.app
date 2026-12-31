extends Camera3D

const Vehicle = preload("res://scripts/vehicle/vehicle_controller.gd")
const NAMES := ["Дрифт", "Погоня", "Капот", "Свободная"]
var mode := 0
var car: Vehicle
var yaw := 0.0
var height := 0.0
var intro := 0.45
var orbit_pitch := 0.24
var orbit_distance := 6.3
var orbit_yaw := 0.0
var pan := Vector3.ZERO

func follow(target: Vehicle) -> void:
	car = target
	current = true
	reset()
	_update(0.0)

func reset() -> void:
	intro = 0.45
	yaw = car.rotation.y + intro
	height = car.position.y
	orbit_yaw = car.rotation.y
	pan = Vector3.ZERO

func cycle(direction := 1) -> String:
	mode = posmod(mode + direction, NAMES.size())
	if mode == 3:
		orbit_yaw = yaw
		pan = Vector3.ZERO
	else:
		yaw = car.rotation.y
		intro = 0.0
	return NAMES[mode]

func _unhandled_input(event: InputEvent) -> void:
	if mode != 3:
		return
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			orbit_yaw -= event.relative.x * 0.006
			orbit_pitch = clampf(orbit_pitch + event.relative.y * 0.006, -0.07, 1.54)
		elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			pan += (-basis.x * event.relative.x + basis.y * event.relative.y) * 0.001 * orbit_distance
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			orbit_distance = maxf(0.8, orbit_distance / 1.12)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			orbit_distance = minf(38.0, orbit_distance * 1.12)

func _process(delta: float) -> void:
	if car:
		_update(delta)

func _update(dt: float) -> void:
	var pose := car.global_transform
	if mode == 2:
		fov = 70.0
		global_transform = pose * Transform3D(Basis(Vector3.RIGHT, -0.055), Vector3(0, 1.05, -0.91))
		return
	if mode == 3:
		fov = 54.0
		var point := pose.origin + Vector3.UP * 0.68 + pan
		var offset := Vector3.BACK.rotated(Vector3.RIGHT, -orbit_pitch).rotated(Vector3.UP, orbit_yaw)
		global_position = point + offset * orbit_distance
		global_position.y = maxf(global_position.y, 0.13)
		look_at(point)
		return

	var chase := mode == 1
	var pace := smoothstep(0.0, 46.0, car.speed)
	fov = (60.0 if chase else 54.0) + pace * 11.0
	if car.speed > 0.8 or car.controls.throttle > 0.1 or car.controls.brake > 0.1:
		intro = move_toward(intro, 0.0, dt * 0.82)
	var heading := atan2(pose.basis.z.x, pose.basis.z.z)
	var slip := clampf(car.drift, -1.08, 1.08) * smoothstep(0, 4, car.longitudinal)
	var target := heading + intro - slip * (0.18 if chase else 0.62)
	var change := wrapf(target - yaw, -PI, PI)
	yaw += clampf(change * (1.0 - exp(-dt * (10.0 if chase else 7.8))), -dt * 3.2, dt * 3.2)
	height = lerpf(height, pose.origin.y, 1.0 - exp(-dt * 10.0))
	var anchor := Vector3(pose.origin.x, height, pose.origin.z)
	var back := Vector3.BACK.rotated(Vector3.UP, yaw)
	var distance := (4.85 if chase else 6.02) + pace * 0.6
	var lift := (1.52 if chase else 2.24) + 0.23 * pace - intro * 0.85
	global_position = anchor + back * distance + Vector3.UP * lift
	var pitch := (0.068 if chase else 0.131) + 0.025 * pace - intro * 0.14
	look_at(global_position - back * 10.0 - Vector3.UP * (10.0 * pitch))
