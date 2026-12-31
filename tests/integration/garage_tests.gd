extends Node3D

const Settings = preload("res://scripts/game_settings.gd")
const Tuning = preload("res://scripts/vehicle/tuning.gd")
const Menu = preload("res://scenes/menu.tscn")
const Game = preload("res://scenes/main.tscn")
const Track = preload("res://scenes/world/test_ground.tscn")
const Car = preload("res://scenes/vehicles/mityata_s1.tscn")

var path := "user://garage_test_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
var verify: Callable

func run(check: Callable) -> void:
	verify = check
	var settings := Settings.new(path)
	verify.call(settings.ids.has("s1") and settings.ids.has("lada") and settings.ids.has("lada_2106"), "All bundled cars")
	verify.call(settings.selected == "s1" and not settings.select("unknown"), "Default and unknown car")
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
		verify.call(t.rows.size() == Tuning.TABS.size() * Tuning.PER_TAB, id + " slider count")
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
	settings.select("s1")
	var t := Tuning.new(settings)
	t.edit(0, 115)
	t.edit(0, 110)
	t.edit(5, 65)
	verify.call(t.spec.peak_torque() == 462 and t.save(), "Non-compounding torque and save S1")
	settings.select("lada")
	var l := Tuning.new(settings)
	verify.call(l.spec.peak_torque() == 120 and l.spec.max_lock_deg == 52, "Independent Lada defaults")
	l.edit(1, 4.52)
	l.edit(11, 80)
	verify.call(l.save(), "Save Lada")
	var reloaded := Settings.new(path)
	var restored := Tuning.new(reloaded)
	verify.call(reloaded.selected == "lada" and is_equal_approx(restored.spec.final_drive, 4.52)
		and is_equal_approx(restored.spec.tire_grip.y, 0.8), "Reload Lada settings")
	verify.call(restored.reset_factory() and Settings.new(path).load_tuning().is_empty(), "Persistent factory reset")
	reloaded.select("s1")
	var s1 := Tuning.new(Settings.new(path))
	verify.call(s1.spec.peak_torque() == 462 and s1.spec.max_lock_deg == 65, "Reset kept S1 saved values")
	reloaded.save_tuning("lada", {"steering": -7, "torque": "bad", "mass_kg": 4000, "grip_r": 96})
	reloaded.select("lada")
	var safe := Tuning.new(Settings.new(path))
	verify.call(safe.spec.mass_kg == 1050 and safe.spec.peak_torque() == 120 and safe.spec.max_lock_deg == 52
		and is_equal_approx(safe.spec.tire_grip.y, 0.96), "Reject invalid settings and unknown keys")
	safe.reset_factory()
	reloaded = Settings.new(path)
	reloaded.select("s1")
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
	verify.call(menu.ui._spec.peak_torque() == 462, "Menu shows saved torque")
	_key(KEY_DOWN)
	_key(KEY_ENTER)
	verify.call(menu.ui.in_garage(), "Enter garage")
	_key(KEY_LEFT)
	verify.call(menu.settings.selected == menu.settings.ids.back(), "Previous wraps")
	_key(KEY_RIGHT)
	verify.call(menu.settings.selected == "s1", "Next wraps")
	for i in menu.settings.ids.find("lada"):
		_key(KEY_D)
	verify.call(menu.model.name == "Lada" and menu.ui._spec.title == "LADA 2107"
		and Settings.new(path).selected == "lada", "Garage preview and persisted selection")
	menu.free()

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
	panel._press(Vector2(400, 229))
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
	car.tuning.edit(10, 125)
	car.tuning.edit(11, 75)
	verify.call(car.linear_velocity == before and car.spec.tire_grip == Vector2(1.25, 0.75), "Tune while driving")
	car.free()
	ground.free()
