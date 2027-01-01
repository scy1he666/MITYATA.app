extends Node3D

const Vehicle = preload("res://scripts/vehicle/vehicle_controller.gd")
const MapCatalog = preload("res://scripts/world/map_catalog.gd")
const DriftScore = preload("res://scripts/effects/drift_score.gd")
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
var ground
var winter := false
var drift_score := DriftScore.new()
@onready var hud = $Dashboard
@onready var forces = $Forces
@onready var audio = $VehicleSound
var markings := true
var bumps := false
var debug := false
var closing := false
var _pending_shift := 0
var snapshot := {}
var loads := PackedFloat32Array([0, 0, 0, 0])
var slips := PackedFloat32Array([0, 0, 0, 0])
var travel := PackedFloat32Array([0, 0, 0, 0])

func _enter_tree() -> void:
	# Initialise the spawn before the rigid body captures its reset transform.
	drift_score.start_run(MapCatalog.selected())
	var path: String = MapCatalog.MAPS[MapCatalog.selected()]["scene"]
	ground = load(path).instantiate()
	ground.name = "TestGround"
	ground.process_mode = Node.PROCESS_MODE_PAUSABLE
	winter = ground.has_method("start_pose")
	if winter:
		$MityataS1.transform = ground.start_pose()
		$PostFX.visible = false
	add_child(ground)

func _ready() -> void:
	if not car.initialized:
		push_error("Машина не инициализирована")
		get_tree().quit(1)
		return
	get_tree().auto_accept_quit = false
	if winter:
		car.surfaces.select(2)
		ground.set_surface(2)
		camera.avoid_banks = true
		hud.set_route(ground.centerline)
	hud.action_requested.connect(act)
	hud.tuning.bind(car.tuning)
	if car.tuning:
		car.tuning.changed.connect(_sync_score_balance)
		_sync_score_balance()
	camera.follow(car)
	$TireEffects.setup(car)
	forces.setup(car)
	audio.setup(car)
	ground.set_vehicle_pose(car.global_transform)
	car.recovered.connect(_recovered)
	drift_score.new_record.connect(_score_record)
	drift_score.chain_lost.connect(_score_lost)
	car.controls.find_controller()
	Input.joy_connection_changed.connect(_controller_changed)
	_refresh()

func _recovered() -> void:
	_pending_shift = 0
	camera.reset()
	hud.reset_instruments()
	drift_score.on_reset()

func _controller_changed(_device: int, _active: bool) -> void:
	car.controls.find_controller()

func _sync_score_balance() -> void:
	drift_score.set_balance(car.tuning.score_balance())

func _score_record(points: int) -> void:
	hud.toast("Новый рекорд дрифта: " + DriftScore.format(points))

func _score_lost(points: int) -> void:
	hud.toast("Комбо сгорело: +" + DriftScore.format(points))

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
	if closing:
		return
	var trans := car.drivetrain
	# Esc closes an open confirmation first instead of leaving the pause.
	if action == "pause" and hud.cancel_dialog():
		return
	match action:
		"pause", "resume":
			get_tree().paused = not get_tree().paused if action == "pause" else false
			_pending_shift = 0
			car.controls.clear()
			hud.set_paused(get_tree().paused)
		"quit":
			_close()
		"menu":
			_leave_to_menu()
		"reset":
			_pending_shift = 0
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
			_pending_shift = 0
			trans.manual = car.assists.profile == 2
			hud.toast("Управление  /  " + car.assists.NAMES[car.assists.profile])
		"transmission":
			_pending_shift = 0
			trans.manual = not trans.manual
			hud.toast("Механика   ·   Q / E" if trans.manual else "Автомат")
		"up", "down":
			if trans.manual:
				var step := 1 if action == "up" else -1
				# Keep at most one deliberate tap during the last 90 ms of
				# clutch travel. The existing RPM/reverse guards still apply.
				if trans.shift_left > 0.0 and trans.shift_left <= 0.09:
					_pending_shift = step
				else:
					trans.shift(trans.gear+step,car.longitudinal)
			else:
				hud.toast("M  /  Перейти на механику")
		"markings":
			markings = not markings
			ground.set_markings(markings)
			var label := "Указатели" if winter else "Разметка"
			hud.toast(label + ("   ·   Вкл." if markings else "   ·   Выкл."))
		"bumps":
			if winter:
				hud.toast("Неровности доступны на полигоне")
				return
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

func _physics_process(delta: float) -> void:
	if not get_tree().paused and not closing:
		drift_score.update(delta, rad_to_deg(car.drift), car.speed * 3.6)
		if _pending_shift!=0 and car.drivetrain.shift_left<=0.0:
			if car.drivetrain.manual and not car.reset_pending:
				car.drivetrain.shift(car.drivetrain.gear+_pending_shift,car.longitudinal)
			_pending_shift = 0
		if winter and ground.outside(car.global_position):
			car.request_reset()
		car.controls.poll()

func _process(_dt: float) -> void:
	if not get_tree().paused:
		ground.set_vehicle_pose(car.global_transform)
		_refresh()

func _refresh() -> void:
	var trans := car.drivetrain
	snapshot.car = car.spec.title
	snapshot.winter = winter
	if winter:
		snapshot.position = car.global_position
		snapshot.forward = -car.global_transform.basis.z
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
	snapshot.score_total = drift_score.total
	snapshot.score_chain = roundi(drift_score.chain)
	snapshot.score_combo = drift_score.combo
	snapshot.score_best = drift_score.best
	snapshot.score_active = drift_score.drifting or drift_score.grace > 0.0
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
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(car) and is_inside_tree() and not get_tree().paused and not closing:
		act("pause")
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(audio):
		_close()

func _leave_to_menu() -> void:
	if closing:
		return
	closing = true
	car.controls.clear()
	_pending_shift = 0
	drift_score.finish_run()
	get_tree().paused = false
	audio.shutdown()
	var buffer_time := AudioServer.get_time_since_last_mix() + AudioServer.get_time_to_next_mix()
	await get_tree().create_timer(clampf(buffer_time * 4.0, 0.13, 0.4), true).timeout
	get_tree().change_scene_to_file("res://scenes/menu.tscn")

func _close() -> void:
	if closing:
		return
	closing = true
	car.controls.clear()
	_pending_shift = 0
	drift_score.finish_run()
	audio.shutdown()
	# Let the audio mixer release the retired streams before engine shutdown.
	var buffer_time := AudioServer.get_time_since_last_mix() + AudioServer.get_time_to_next_mix()
	await get_tree().create_timer(clampf(buffer_time * 4.0, 0.13, 0.4), true).timeout
	get_tree().quit()
