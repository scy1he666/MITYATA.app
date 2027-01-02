extends SceneTree
## Exercise the same scene transitions and input routing as the player in a release pack.
var _path := "user://garage_drive_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
var _failed := false
var _tick := 0

func _initialize() -> void:
	node_added.connect(_use_test_settings)
	call_deferred("_start")

func _use_test_settings(node: Node) -> void:
	if node.name == "Menu" or node.name == "MityataS1":
		node.settings_path = _path

func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed = true
		printerr("FAIL  ", label)

func _key(code: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func _mouse(pt: Vector2, pushed: bool, motion := false) -> void:
	var event: InputEventMouse = InputEventMouseMotion.new() if motion else InputEventMouseButton.new()
	event.position = pt
	event.global_position = pt
	event.button_mask = 1 if pushed else 0
	if not motion:
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pushed
	root.push_input(event, true)

func _click(pt: Vector2) -> void:
	_mouse(pt, true)
	_mouse(pt, false)

func _wait(count: int) -> void:
	for i in count:
		await process_frame

func _shot(label: String) -> void:
	if OS.has_environment("MITYATA_PREVIEWS"):
		await RenderingServer.frame_post_draw
		var file := OS.get_environment("MITYATA_PREVIEWS").path_join(label + ".png")
		_check(root.get_texture().get_image().save_png(file) == OK, "Save " + label)

func _start() -> void:
	var main := str(ProjectSettings.get_setting("application/run/main_scene"))
	print("Window ", root.size, ", release=", OS.has_feature("release"), ", main=", main)
	change_scene_to_file(main)
	await _wait(52)
	print("main scene ",current_scene, " ",current_scene.get_script(), " ",current_scene.get("ui"))
	var ui = current_scene.ui
	_check(current_scene.settings.selected == "lada", "Initial garage")
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	await _wait(42)
	_check(ui.in_garage(), "Open garage")
	_click(ui._garage_buttons()["next"].get_center() * ui._scale_factor)
	await _wait(8)
	_check(current_scene.settings.selected == "lada", "Single car stays selected")
	await _shot("garage")
	_click(ui._garage_buttons()["play"].get_center() * ui._scale_factor)
	await _wait(14)
	current_scene.audio.muted = true
	_check(current_scene.car.car_id == "lada" and current_scene.car.mass == 1050, "Start selected car")
	var panel = current_scene.hud.tuning
	var anchor: Vector2 = panel._corner()
	var scale: float = panel._scale_factor
	_click((anchor + Vector2(321, 27)) * scale)
	_check(panel.expanded and not paused, "Open tuning with click")
	for i in 3:
		_key(KEY_C)
	var orbit: float = current_scene.camera.orbit_yaw
	anchor = panel._corner()
	_mouse((anchor + Vector2(228, 165)) * scale, true)
	_mouse((anchor + Vector2(367, 165)) * scale, true, true)
	_mouse((anchor + Vector2(367, 165)) * scale, false)
	_check(panel.setup.values.torque == 124 and current_scene.camera.orbit_yaw == orbit, "Drag slider without orbit")
	_key(KEY_C)
	await _wait(5)
	await _shot("tuning")
	anchor = panel._corner()
	_click((anchor + panel.SAVE.get_center()) * scale)
	_check(not panel.setup.dirty(), "Click save")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	await _wait(2)
	_check(paused, "Close panel and pause")
	_key(KEY_UP)
	_key(KEY_UP)
	_key(KEY_ENTER)
	_check(current_scene.hud._menu._dialog=="menu","Confirm before leaving")
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	await _wait(36)
	_check(current_scene.ui._spec.peak_torque() == 149, "Saved torque in main menu")
	_key(KEY_ENTER)
	await _wait(12)
	current_scene.audio.muted = true
	_key(KEY_F2)
	panel = current_scene.hud.tuning
	anchor = panel._corner()
	_check(panel.expanded and panel.setup.values.torque == 124, "Tune after reopening race")
	_click((anchor + panel.RESET.get_center()) * scale)
	_check(panel._confirm and panel.setup.values.torque == 124, "Reset confirmation")
	_click((anchor + panel.SAVE.get_center()) * scale)
	_check(panel.setup.values.torque == 100 and not panel.setup.dirty(), "Click factory reset")
	print("Garage drive ", "FAILED" if _failed else "OK")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	current_scene.act("quit")

func _process(_dt: float) -> bool:
	_tick += 1
	if _tick > 450:
		printerr("FAIL  Garage drive timeout")
		quit(1)
	return false
