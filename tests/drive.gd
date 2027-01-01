extends SceneTree
## Windowed keyboard and render check. Run with the application or the editor executable.

var game
var tick := 0
var samples: Array[int] = []
var last := 0
var frames: Array[int] = []
var captured := false
var failed := false

func _initialize() -> void:
	call_deferred("_start")

func _start() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.get_node("MityataS1").settings_path = "user://drive_test_%d.cfg" % OS.get_process_id()
	root.add_child(game)
	game.audio.muted = true
	print("MITYATA release=", OS.has_feature("release"), " window=", root.size, " mass=", game.car.mass)

func _key(code: int, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)

func _tap(code: int) -> void:
	_key(code, true)
	_key(code, false)

func _check(condition: bool, label: String) -> void:
	if not condition:
		failed = true
		printerr("FAIL  ", label)

func _physics_process(_dt: float) -> bool:
	if not game:
		return false
	tick += 1
	var car = game.car
	if tick > 120 and tick <= 920:
		samples.append(car.last_step_us)
	match tick:
		24:
			_key(KEY_W, true)
		434:
			_check(car.speed > 13 and car.drivetrain.gear == 2, "W acceleration")
			_key(KEY_A, true)
		490:
			_key(KEY_A, false)
		610:
			print("Drift: %.1f km/h, %.1f deg" % [car.speed * 3.6, rad_to_deg(car.drift)])
			_check(car.drift > 0.35 and car.drift < 0.88, "A initiated drift")
			_key(KEY_W, false)
			_key(KEY_D, true)
		643:
			_key(KEY_D, false)
		815:
			print("Recovered: %.1f km/h, %.1f deg" % [car.speed * 3.6, rad_to_deg(car.drift)])
			_check(absf(car.drift) < 0.15 and car.longitudinal > 10, "D countersteer")
			_tap(KEY_3)
			_tap(KEY_F3)
			_key(KEY_SPACE, true)
		870:
			_check(car.surfaces.index == 2 and game.debug, "Snow and telemetry")
			_check(absf(car.wheels[2].omega) < 1, "Handbrake")
			_key(KEY_SPACE, false)
			_tap(KEY_R)
		920:
			_check(car.speed < 0.1 and car.position.distance_to(car.start.origin) < 0.03, "R recovery")
			_report()
			_tap(KEY_ESCAPE)
		950:
			_check(paused, "Escape to pause")
			print("Drive test ", "FAILED" if failed else "OK")
			game.act("quit")
	return false

func _report() -> void:
	samples.sort()
	frames.sort()
	var elapsed := 0
	for interval in frames:
		elapsed += interval
	print("Car step (us) median %d, p95 %d" % [samples[samples.size() / 2], samples[roundi(samples.size() * 0.95)]])
	print("Frames %d, average %.1f FPS, p95 %.2f ms" % [frames.size(), 1e6 * frames.size() / elapsed, frames[roundi(frames.size() * 0.95)] * 0.001])

func _process(_dt: float) -> bool:
	if tick >= 120 and tick < 920:
		var t := Time.get_ticks_usec()
		if last > 0:
			frames.append(t - last)
		last = t
	if tick >= 601 and not captured and OS.has_environment("MITYATA_SCREEN"):
		captured = true
		root.get_texture().get_image().save_png(OS.get_environment("MITYATA_SCREEN"))
	return false
