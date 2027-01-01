extends Node3D

const Vehicle = preload("res://scripts/vehicle/vehicle_controller.gd")
const KEY_ACTIONS := {
	KEY_ESCAPE: "pause", KEY_R: "reset", KEY_C: "camera", KEY_M: "transmission",
	KEY_F1: "profile", KEY_F2: "tuning", KEY_F3: "debug", KEY_G: "markings", KEY_B: "bumps",
	KEY_1: "surface_0", KEY_2: "surface_1", KEY_3: "surface_2", KEY_4: "surface_3",
	KEY_Q: "down", KEY_E: "up", KEY_V: "sound", KEY_T: "traction"
}
const JOY_ACTIONS := {
	JOY_BUTTON_START: "pause", JOY_BUTTON_Y: "reset", JOY_BUTTON_B: "camera",
	JOY_BUTTON_LEFT_SHOULDER: "down", JOY_BUTTON_RIGHT_SHOULDER: "up",
	JOY_BUTTON_DPAD_RIGHT: "next_surface", JOY_BUTTON_DPAD_LEFT: "profile",
	JOY_BUTTON_DPAD_UP: "transmission", JOY_BUTTON_DPAD_DOWN: "debug"
}

@onready var car: Vehicle = $MityataS1
@onready var camera = $Camera
@onready var ground = $Track
@onready var hud = $Dashboard
@onready var forces = $Forces
@onready var audio = $VehicleSound
var markings := true
var bumps := false
var debug := false
var closing := false
var snapshot := {}
var loads := PackedFloat32Array([0, 0, 0, 0])
var slips := PackedFloat32Array([0, 0, 0, 0])
var travel := PackedFloat32Array([0, 0, 0, 0])

func _ready() -> void:
	if not car.initialized:
		push_error("Машина не инициализирована")
		get_tree().quit(1)
		return
	_load_selected_map()
	get_tree().auto_accept_quit = false
	hud.action_requested.connect(act)
	hud.tuning.bind(car.tuning)
	camera.follow(car)
	$TireEffects.setup(car)
	forces.setup(car)
	audio.setup(car)
	ground.set_vehicle_pose(car.global_transform)
	car.recovered.connect(camera.reset)
	car.controls.find_controller()
	Input.joy_connection_changed.connect(_controller_changed)
	_refresh()

func _controller_changed(_device: int, _active: bool) -> void:
	car.controls.find_controller()

func _input(event: InputEvent) -> void:
	var action := ""
	if event is InputEventKey and event.pressed and not event.echo:
		action = KEY_ACTIONS.get(event.physical_keycode, "")
	elif event is InputEventJoypadButton and event.pressed:
		action = JOY_ACTIONS.get(event.button_index, "")
	if action.is_empty() or (get_tree().paused and action != "pause"):
		return
	act(action)
	get_viewport().set_input_as_handled()

func act(action: String) -> void:
	var trans := car.drivetrain
	match action:
		"pause", "resume":
			get_tree().paused = not get_tree().paused if action == "pause" else false
			hud.set_paused(get_tree().paused)
		"quit":
			_close()
		"menu":
			_leave_to_menu()
		"reset":
			car.request_reset()
			if get_tree().paused:
				act("resume")
			hud.toast("На старт")
		"camera", "prev_camera":
			hud.toast("Камера  /  " + camera.cycle(-1 if action == "prev_camera" else 1))
			if camera.mode == 3:
				hud.toast("ЛКМ  Обзор     ПКМ  Сдвиг     Колесо  Зум")
		"tuning":
			hud.tuning.toggle()
		"debug":
			debug = not debug
			forces.visible = debug
		"sound":
			audio.muted = not audio.muted
			hud.toast("Звук выключен" if audio.muted else "Звук включён")
		"traction":
			if car.assists.profile == 0:
				car.assists.traction_control = not car.assists.traction_control
				hud.toast("Антипробуксовка включена" if car.assists.traction_control else "Антипробуксовка выключена")
			else:
				hud.toast("Антипробуксовка доступна в Arcade")
		"profile", "prev_profile":
			car.assists.profile = posmod(car.assists.profile + (-1 if action == "prev_profile" else 1), 3)
			trans.manual = car.assists.profile == 2
			hud.toast("Управление  /  " + car.assists.NAMES[car.assists.profile])
		"transmission":
			trans.manual = not trans.manual
			hud.toast("Механика   ·   Q / E" if trans.manual else "Автомат")
		"up", "down":
			if trans.manual:
				trans.shift(trans.gear + (1 if action == "up" else -1), car.longitudinal)
			else:
				hud.toast("M  /  Перейти на механику")
		"markings":
			markings = not markings
			ground.set_markings(markings)
			hud.toast("Разметка включена" if markings else "Разметка выключена")
		"bumps":
			bumps = not bumps
			ground.set_bumps(bumps)
			hud.toast("Неровности   ·   6 м правее старта" if bumps else "Неровности выключены")
		"next_surface":
			act("surface_%d" % ((car.surfaces.index + 1) % 4))
		"surface_0", "surface_1", "surface_2", "surface_3":
			var id := int(action.right(1))
			if car.surfaces.select(id):
				ground.set_surface(id)
				hud.toast(car.surfaces.current.title)
	_refresh()

func _physics_process(_dt: float) -> void:
	if not get_tree().paused:
		car.controls.poll()

func _process(_dt: float) -> void:
	if not get_tree().paused:
		ground.set_vehicle_pose(car.global_transform)
		_refresh()

func _refresh() -> void:
	var trans := car.drivetrain
	snapshot.car = car.spec.title
	snapshot.limiter = car.spec.limiter_rpm
	snapshot.speed = car.speed * 3.6
	snapshot.rpm = trans.rpm
	snapshot.gear = "R" if trans.gear < 0 else ("N" if trans.gear == 0 else str(trans.gear))
	snapshot.manual = trans.manual
	snapshot.angle = rad_to_deg(car.drift)
	snapshot.steering = rad_to_deg(car.steering.angle)
	snapshot.profile = car.assists.NAMES[car.assists.profile]
	snapshot.surface = car.surfaces.current.title
	snapshot.surface_id = car.surfaces.index
	snapshot.g_force = car.g_force
	snapshot.fps = Engine.get_frames_per_second()
	snapshot.debug = debug
	snapshot.step_us = car.last_step_us
	snapshot.markings = markings
	snapshot.bumps = bumps
	snapshot.camera = camera.NAMES[camera.mode]
	if debug:
		for i in 4:
			var wheel := car.wheels[i]
			loads[i] = wheel.load_n
			slips[i] = rad_to_deg(wheel.slip_angle)
			travel[i] = wheel.compression * 1000.0
	snapshot.loads = loads
	snapshot.slips = slips
	snapshot.travel = travel
	hud.update_hud(snapshot)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(audio):
		_close()

func _leave_to_menu() -> void:
	if closing:
		return
	closing = true
	get_tree().paused = false
	audio.shutdown()
	var buffer_time := AudioServer.get_time_since_last_mix() + AudioServer.get_time_to_next_mix()
	await get_tree().create_timer(clampf(buffer_time * 4.0, 0.13, 0.4), true).timeout
	get_tree().change_scene_to_file("res://scenes/menu.tscn")

func _close() -> void:
	if closing:
		return
	closing = true
	audio.shutdown()
	# Let the audio mixer release the retired streams before engine shutdown.
	var buffer_time := AudioServer.get_time_since_last_mix() + AudioServer.get_time_to_next_mix()
	await get_tree().create_timer(clampf(buffer_time * 4.0, 0.13, 0.4), true).timeout
	get_tree().quit()


# Swaps the stage for the map picked in the main menu; the default stage stays when nothing was picked.
func _load_selected_map() -> void:
	var scene_path := str(Engine.get_meta("selected_map", ""))
	if scene_path.is_empty() or scene_path == ground.scene_file_path:
		return
	var scene := load(scene_path) as PackedScene
	if scene == null:
		push_error("Не удалось загрузить карту: " + scene_path)
		return
	var index: int = ground.get_index()
	remove_child(ground)
	ground.queue_free()
	var stage := scene.instantiate()
	stage.name = "Track"
	add_child(stage)
	move_child(stage, index)
	ground = stage
