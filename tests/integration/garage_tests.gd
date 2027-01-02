extends Node3D

const Maps = preload("res://scripts/world/map_catalog.gd")
const Settings = preload("res://scripts/game_settings.gd")
const Tuning = preload("res://scripts/vehicle/tuning.gd")
const Menu = preload("res://scenes/menu.tscn")
const Game = preload("res://scenes/main.tscn")
const Track = preload("res://scenes/world/test_ground.tscn")
const Car = preload("res://scenes/vehicles/player_car.tscn")

var path := "user://garage_test_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
var verify: Callable

func run(check: Callable) -> void:
	verify = check
	var settings := Settings.new(path)
	verify.call(settings.ids == ["lada", "vaz2107_tmv"], "LADA 2107 and VAZ 2107 TMV are bundled")
	verify.call(settings.selected == "lada" and not settings.select("unknown"), "Default and unknown car")
	_test_specs(settings)
	_test_storage(settings)
	_test_menu()
	await _test_panel()
	await _test_lada_drive()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _test_specs(settings: Settings) -> void:
	for id in settings.ids:
		verify.call(settings.select(id), "Select " + id)
		var t := Tuning.new(settings)
		var model = t.spec.mount_visual(self)
		verify.call(model != null, id + " visual contract")
		if not model:
			continue
		if "wheel_names" in model:
			verify.call(model._wheels.size() == 4 and not model._wheels.has(null), id + " wheel bindings")
			if not model.brake_material.is_empty():
				model.set_brakes(true)
				verify.call(not model._brake_mats.is_empty() and model._brake_mats[0].emission_enabled, id + " brake lights")
				model.set_brakes(false)
		model.free()
		var original := t.factory.torque_nm.duplicate()
		var expected := [5,t.factory.gears.size()+1,9,6,7]
		for tab in Tuning.TABS.size():
			verify.call(t.tab_rows(tab).size()==expected[tab], id + " slider count " + Tuning.TABS[tab])
		var wf := t.index_of("wheel_f")
		t.edit(wf, 20)
		verify.call(is_equal_approx(t.spec.axle_track(0), t.factory.track + 0.04), id + " front wheel offset")
		t.edit(wf, 0)
		var ride := t.index_of("ride")
		t.edit(ride, 30)
		verify.call(is_equal_approx(t.spec.rest_sag(0), t.factory.static_sag(0) + 0.03), id + " ride height raises body")
		t.edit(ride, -1.0e6)
		verify.call(t.spec.rest_sag(0) >= 0.02 and t.spec.rest_sag(1) >= 0.02, id + " lowest ride keeps sag positive")
		t.edit(ride, 0)
		verify.call(t.spec.validation_error().is_empty() and is_equal_approx(t.spec.rest_sag(1), t.factory.static_sag(1)), id + " chassis restored")
		for i in t.rows.size():
			t.edit(i, -1.0e6)
			verify.call(is_equal_approx(t.values[t.rows[i].key], t.rows[i].lo), "Lower clamp " + t.rows[i].key)
		verify.call(t.spec.validation_error().is_empty(), id + " minimum configuration")
		for i in t.rows.size():
			t.edit(i, 1.0e6)
			verify.call(is_equal_approx(t.values[t.rows[i].key], t.rows[i].hi), "Upper clamp " + t.rows[i].key)
		verify.call(t.spec.validation_error().is_empty(), id + " maximum configuration")
		verify.call(t.spec != t.factory and t.factory.torque_nm == original and t.spec.torque_nm != original, "Factory data remains immutable")
		t.undo()
		verify.call(not t.dirty() and t.spec.torque_nm == original, "Undo restores torque")

func _test_storage(settings: Settings) -> void:
	settings.select("lada")
	var t := Tuning.new(settings)
	t.edit(0, 115)
	t.edit(0, 110)
	t.edit(t.index_of("steering"), 65)
	verify.call(is_equal_approx(t.spec.peak_torque(), 132.0) and t.save(), "Non-compounding torque and save Lada")
	var l := Tuning.new(settings)
	verify.call(is_equal_approx(l.spec.peak_torque(), 132.0) and l.spec.max_lock_deg == 65, "Saved Lada values reload")
	l.edit(1, 4.52)
	l.edit(l.index_of("grip_r"), 80)
	verify.call(l.save(), "Save Lada")
	var reloaded := Settings.new(path)
	var restored := Tuning.new(reloaded)
	verify.call(reloaded.selected == "lada" and is_equal_approx(restored.spec.final_drive, 4.52)
		and is_equal_approx(restored.spec.tire_grip.y, 0.8), "Reload Lada settings")
	# Limits that are not round numbers (ride height, gear bounds) must survive a reload at the limit.
	var edge := Tuning.new(reloaded)
	edge.edit(edge.index_of("ride"), -1.0e6)
	edge.edit(edge.index_of("gear_0"), 0.0)
	verify.call(edge.save(), "Save Lada limits")
	var limits := Tuning.new(Settings.new(path))
	verify.call(is_equal_approx(limits.values["ride"], limits.rows[limits.index_of("ride")].lo)
		and is_equal_approx(limits.values["gear_0"], limits.rows[limits.index_of("gear_0")].lo), "Limit values survive reload")
	verify.call(restored.reset_factory() and Settings.new(path).load_tuning().is_empty(), "Persistent factory reset")
	var factory_again := Tuning.new(Settings.new(path))
	verify.call(is_equal_approx(factory_again.spec.peak_torque(), 120.0) and factory_again.spec.max_lock_deg == 52, "Reset returns Lada to factory")
	reloaded.save_tuning("lada", {"steering": -7, "torque": "bad", "mass_kg": 4000, "grip_r": 96})
	reloaded.select("lada")
	var safe := Tuning.new(Settings.new(path))
	verify.call(safe.spec.mass_kg == 1050 and safe.spec.peak_torque() == 120 and safe.spec.max_lock_deg == 52
		and is_equal_approx(safe.spec.tire_grip.y, 0.96), "Reject invalid settings and unknown keys")
	safe.reset_factory()
	reloaded = Settings.new(path)
	reloaded.select("lada")
	var unavailable := Settings.new("user://missing_%d/garage.cfg" % Time.get_ticks_usec())
	var unsaved := Tuning.new(unavailable)
	unsaved.edit(0, 107)
	verify.call(not unsaved.save() and unsaved.dirty() and not unsaved.reset_factory()
		and unsaved.values.torque == 107, "I/O failure keeps unsaved changes")

func _key(code: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	get_viewport().push_input(event, true)
	event.pressed = false
	get_viewport().push_input(event, true)

func _test_menu() -> void:
	var menu = Menu.instantiate()
	menu.settings_path = path
	add_child(menu)
	verify.call(is_equal_approx(menu.ui._spec.peak_torque(), 132.0), "Menu shows saved torque")
	_key(KEY_RIGHT)
	verify.call(Maps.selected()==1,"Select Winter Drift without a mouse")
	_key(KEY_LEFT)
	verify.call(Maps.selected()==0,"Return to test ground")
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	verify.call(menu.ui.in_garage(), "Enter garage")
	var previous: WeakRef = weakref(menu.tuning.setup)
	_key(KEY_T)
	_key(KEY_RIGHT)
	_key(KEY_D)
	verify.call(menu.tuning.setup.dirty() and menu.settings.selected=="lada","Tuning captures input")
	_key(KEY_ESCAPE)
	verify.call(menu.tuning._closing_dirty and menu.ui.keyboard_locked,"Prompt on dirty close")
	_key(KEY_ESCAPE)
	verify.call(menu.tuning.expanded and not menu.tuning._closing_dirty and menu.tuning.setup.dirty(),"Cancel keeps edits")
	_key(KEY_ESCAPE)
	_key(KEY_BACKSPACE)
	verify.call(not menu.tuning.expanded and not menu.ui.keyboard_locked and not menu.tuning.setup.dirty(),"Discard releases menu")
	_key(KEY_T)
	_key(KEY_RIGHT)
	_key(KEY_T)
	_key(KEY_ENTER)
	verify.call(not menu.tuning.expanded and Tuning.new(Settings.new(path)).values.torque>110,"Prompt writes to correct car")
	_key(KEY_LEFT)
	verify.call(previous.get_ref()==null,"Switching releases preview settings")
	verify.call(menu.settings.selected == menu.settings.ids.back(), "Previous wraps")
	_key(KEY_RIGHT)
	verify.call(menu.settings.selected == "lada", "Next wraps")
	for i in menu.settings.ids.find("lada"):
		_key(KEY_D)
	verify.call(menu.model.name == "Lada" and menu.ui._spec.title == "LADA 2107"
		and Settings.new(path).selected == "lada", "Garage preview and persisted selection")
	_key(KEY_ESCAPE)
	_key(KEY_DOWN)
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	_key(KEY_RIGHT)
	_key(KEY_DOWN)
	_key(KEY_RIGHT)
	menu.free()
	menu = Menu.instantiate()
	menu.settings_path = path
	add_child(menu)
	verify.call(not menu.ui._sound_on and not menu.ui.parallax_enabled(),"Preserve menu preferences after a race")
	menu.free()
	get_tree().root.remove_meta("menu_audio")
	get_tree().root.remove_meta("menu_parallax")

func _test_panel() -> void:
	var game = Game.instantiate()
	game.get_node("MityataS1").settings_path = path
	add_child(game)
	await get_tree().physics_frame
	var panel = game.hud.tuning
	var car = game.car
	verify.call(car.model.name == "Lada" and car.mass == 1050 and car.drivetrain.spec == car.spec, "Driving selected model")
	_key(KEY_F2)
	verify.call(panel.expanded and not get_tree().paused, "F2 opens during drive")
	_key(KEY_RIGHT)
	verify.call(car.tuning.dirty() and car.drivetrain.engine_torque(3000) > 120, "Slider changes live torque")
	_key(KEY_TAB)
	_key(KEY_TAB)
	panel._press(Vector2(400, panel.ROW_Y + 41))
	panel._slide(22)
	panel._drag = -1
	verify.call(car.spec.spring.x == 18200 and is_equal_approx(car.wheels[0].sag, car.spec.static_sag(0)), "Spring slider updates wheel sag")
	_key(KEY_ENTER)
	verify.call(not car.tuning.dirty() and Tuning.new(Settings.new(path)).values.spring_f == 70, "Save from panel")
	_key(KEY_RIGHT)
	_key(KEY_BACKSPACE)
	verify.call(car.tuning.values.spring_f == 70 and not car.tuning.dirty(), "Undo from panel")
	panel._press(panel.RESET.get_center())
	_key(KEY_ESCAPE)
	verify.call(panel.expanded and not panel._confirm and car.tuning.values.spring_f == 70, "Cancel reset")
	panel._press(panel.RESET.get_center())
	panel._press(panel.SAVE.get_center())
	verify.call(car.spec.spring.x == 26000 and car.spec.peak_torque() == 120
		and Settings.new(path).load_tuning().is_empty(), "Reset from panel persisted")
	_key(KEY_ESCAPE)
	verify.call(not panel.expanded and not get_tree().paused, "Close panel before pause")
	_key(KEY_ESCAPE)
	verify.call(get_tree().paused and not panel.visible, "Pause hides tuning button")
	game.act("resume")
	game.act("transmission")
	var box = car.drivetrain
	game.act("up")
	box.shift_left = 0.04
	game.act("up")
	game.act("up")
	for i in 12:
		await get_tree().physics_frame
	verify.call(box.gear==3 and game._pending_shift==0,"One buffered upshift")
	box.shift_left = 0.04
	game.act("down")
	car.controls.throttle = 1.0
	game.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	verify.call(get_tree().paused and game._pending_shift==0 and car.controls.throttle==0,"Focus loss cancels buffered inputs")
	game.act("resume")
	for i in 11:
		game.act("camera")
		game.camera._update(0.01)
		verify.call(game.camera.global_position.is_finite() and game.camera.global_transform.basis.determinant()>0.99,"Interrupted camera change")
	game.camera.pan = Vector3(3,1,1)
	game.act("reset")
	for i in 6:
		await get_tree().physics_frame
	verify.call(box.gear==1 and game.camera.pan==Vector3.ZERO and game.camera._transition==1.0,"Recovery clears camera and shifts")
	game.free()

func _test_lada_drive() -> void:
	var ground = Track.instantiate()
	add_child(ground)
	var car = Car.instantiate()
	car.settings_path = path
	add_child(car)
	car.controls.throttle = 1.0
	for tick in 1400:
		await get_tree().physics_frame
	print("LADA: %.1f km/h, gear %d" % [car.speed * 3.6, car.drivetrain.gear])
	verify.call(car.car_id == "lada" and car.drivetrain.gear > 1 and car.speed > 13, "Lada automatic upshift")
	var before: Vector3 = car.linear_velocity
	car.tuning.edit(car.tuning.index_of("grip_f"), 125)
	car.tuning.edit(car.tuning.index_of("grip_r"), 75)
	verify.call(car.linear_velocity == before and car.spec.tire_grip == Vector2(1.25, 0.75), "Tune while driving")
	car.free()
	ground.free()
