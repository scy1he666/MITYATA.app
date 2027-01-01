extends Node

const BaseCar = preload("res://scenes/vehicles/base_vehicle.tscn")
const Track = preload("res://scenes/world/test_ground.tscn")
const Vehicle = preload("res://scripts/vehicle/vehicle_controller.gd")

var car: Vehicle
var ground: Node3D
var verify: Callable

func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _spawn(at := Vector3.ZERO) -> void:
	if car:
		car.queue_free()
		await _ticks(2)
	car = BaseCar.instantiate()
	car.position = at
	add_child(car)
	await _ticks(2)

func run(check: Callable) -> void:
	verify = check
	ground = Track.instantiate()
	add_child(ground)
	await _spawn()
	await _rest()
	await _braking()
	await _handling()
	await _recovery()
	await _keyboard_and_ui()

func _rest() -> void:
	await _ticks(7200)
	var front := car.wheels[0].load_n + car.wheels[1].load_n
	var total := front + car.wheels[2].load_n + car.wheels[3].load_n
	print("Rest 60s: load %.1f N, front %.2f%%, displacement %.5f m" % [total, 100.0 * front / total, car.position.length()])
	verify.call(car.position.length() < 0.02 and car.linear_velocity.length() < 0.02, "Stable at rest 60s")
	verify.call(absf(total - 14224.5) < 70.0, "Curb weight")
	verify.call(absf(front / total - 0.52) < 0.004, "Front weight")
	verify.call(car.wheels[0].compression > 0.08 and car.wheels[0].compression < 0.11, "Ride height")

func _braking() -> void:
	var previous := 0.0
	for id in 4:
		await _spawn()
		car.controls.throttle = 1.0
		var watchdog := 0
		while car.speed < 50.0 / 3.6 and watchdog < 900:
			await _ticks(1)
			watchdog += 1
		verify.call(watchdog < 900 and absf(car.position.x) < 0.08, "Straight acceleration %d" % id)
		var before := car.linear_velocity
		car.surfaces.select(id)
		verify.call(before.is_equal_approx(car.linear_velocity), "Surface switch preserves momentum")
		car.controls.throttle = 0.0
		car.controls.brake = 1.0
		var start := car.position
		await _ticks(48)
		verify.call(car.wheels[0].load_n > 3700.0, "Weight transfer under braking %d" % id)
		watchdog = 0
		while car.speed > 0.25 and watchdog < 2200:
			await _ticks(1)
			watchdog += 1
		var distance := car.position.distance_to(start)
		print("Stop from 50 km/h on %s: %.2f m" % [car.surfaces.current.title, distance])
		verify.call(watchdog < 2200 and distance > previous, "Braking distance %d" % id)
		previous = distance
	car.controls.brake = 1.0
	await _ticks(190)
	verify.call(car.drivetrain.gear == -1 and car.longitudinal < -0.3, "Automatic reverse")

func _handling() -> void:
	await _spawn()
	car.controls.throttle = 1.0
	await _ticks(410)
	verify.call(car.drivetrain.gear == 2 and car.longitudinal > 13.0, "Automatic upshift")
	verify.call(car.wheels[2].load_n > car.wheels[0].load_n, "Rear squat")
	car.controls.steer = 1.0
	await _ticks(42)
	verify.call(car.wheels[1].load_n > car.wheels[0].load_n and absf(car.rotation.z) > 0.01, "Roll to outside")
	await _ticks(14)
	car.controls.steer = 0.0
	await _ticks(125)
	print("Drift: %.3f km/h, angle %.3f deg, x %.3f m, z %.3f m" % [car.speed * 3.6, rad_to_deg(car.drift), car.position.x, car.position.z])
	verify.call(car.drift > 0.38 and car.drift < 0.88, "Power oversteer")
	verify.call(car.wheels[0].steer < -0.15, "Drift countersteer")
	car.controls.steer = -1.0
	car.controls.throttle = 0.22
	await _ticks(33)
	car.controls.steer = 0
	await _ticks(200)
	print("Correction: %.1f km/h, slip %.1f deg, longitudinal %.2f m/s" % [car.speed * 3.6, rad_to_deg(car.drift), car.longitudinal])
	verify.call(absf(car.drift) < 0.23 and car.longitudinal > 5.0, "Recover from drift")
	car.controls.handbrake = true
	await _ticks(30)
	verify.call(absf(car.wheels[2].omega) < 1 and absf(car.wheels[3].omega) < 1, "Rear wheel lock")
	car.request_reset()
	await _ticks(15)
	verify.call(car.speed < 0.1 and car.position.length() < 0.03 and absf(car.drivetrain.rpm - 900) < 1, "Reset clears dynamics")

func _recovery() -> void:
	await _spawn(Vector3(0, 0.75, 0))
	await _ticks(8)
	verify.call(not car.wheels[0].grounded and car.wheels[2].load_n == 0, "Airborne")
	await _ticks(380)
	verify.call(absf(car.position.y) < 0.02 and car.linear_velocity.length() < 0.08, "Landing settles")
	car.start = Transform3D.IDENTITY
	car.global_position = Vector3(998.0, 0.1, 0)
	await _ticks(15)
	verify.call(car.position.length() < 0.05, "Out-of-bounds recovery")
	ground.set_bumps(true)
	await _spawn(Vector3(6, 0, 32))
	car.controls.throttle = 0.55
	var maximum := 0.0
	var ticks := 0
	while car.position.z > 3.0 and ticks < 850:
		await _ticks(1)
		maximum = maxf(maximum, car.wheels[0].compression)
		ticks += 1
	print("Bumps: peak %.1f mm, time %.2f s" % [maximum * 1000, ticks / 120.0])
	verify.call(ticks < 850 and maximum > 0.128 and car.global_transform.is_finite(), "Bump travel")
	car.queue_free()
	ground.queue_free()
	await _ticks(2)

func _key(node: Node, keycode: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	node._input(event)

func _keyboard_and_ui() -> void:
	var game := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(game)
	await _ticks(5)
	_key(game, KEY_4)
	_key(game, KEY_F1)
	_key(game, KEY_C)
	_key(game, KEY_F3)
	verify.call(game.car.surfaces.index == 3 and game.snapshot.surface == "Лёд", "Surface shortcut")
	verify.call(game.car.assists.profile == 2 and game.camera.mode == 1, "Profile and camera")
	verify.call(game.car.drivetrain.manual and game.snapshot.debug, "Manual transmission and telemetry")
	_key(game, KEY_ESCAPE)
	verify.call(get_tree().paused and game.hud._menu.visible, "Pause")
	game.act("surface_2")
	game.act("prev_camera")
	game.act("prev_profile")
	verify.call(game.snapshot.surface_id == 2 and game.snapshot.camera == "Дрифт" and game.snapshot.profile == "DRIFT", "Menu changes")
	_key(game, KEY_M)
	verify.call(not game.car.drivetrain.manual, "No driving commands from pause")
	game.act("resume")
	_key(game, KEY_M)
	verify.call(game.car.drivetrain.manual, "Manual override via M")
	verify.call(not get_tree().paused and not game.hud._menu.visible, "Resume")
	game.queue_free()
	await _ticks(2)
