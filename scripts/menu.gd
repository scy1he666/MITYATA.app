extends Node3D

const GAME_SCENE := "res://scenes/main.tscn"
const Settings = preload("res://scripts/game_settings.gd")
const Tuning = preload("res://scripts/vehicle/tuning.gd")
const Paint = preload("res://scripts/vehicle/paint.gd")
const TuningPanel = preload("res://scripts/ui/tuning_panel.gd")
const MapCatalog = preload("res://scripts/world/map_catalog.gd")

@onready var ui = $UI/MainMenu
@onready var main_menu: MainMenu = $UI/NewMainMenu
@onready var camera: Camera3D = $Camera
@onready var car: Node3D = $Car
@onready var ground = $TestGround
var tuning: TuningPanel

var settings_path := Settings.PATH
var settings: Settings
var model: Node3D
var _time := 0.0
var _mouse := Vector2.ZERO
var _leaving := false
var _garage := 0.0
var _orbit := 0.0
var _dragging := false
var _angle := PI+0.6
var _preview_cache := {}
var _roster: Array = []
## Extra orbit while switching cars, so the turntable swings into the next model.
var _turn := 0.0
var _car_base_y := 0.0
## 1 while the tuning panel covers the left side; the car moves into the free middle strip.
var _tuning_mix := 0.0


func _ready() -> void:
	get_tree().auto_accept_quit = true
	settings = Settings.new(settings_path)
	if settings.ids.is_empty():
		get_tree().quit(1)
		return
	var art: Array = []
	for id in settings.ids:
		_roster.append(settings.cars[id].title)
		var path: String = settings.cars[id].card_image
		art.append(load(path) if ResourceLoader.exists(path) else null)
	ui.roster_art = art
	ui.action_requested.connect(_on_action)
	ui.external_main = true
	main_menu.on_start_track.connect(func() -> void: _on_action("play"))
	main_menu.on_open_garage.connect(func() -> void: ui.open_tab("garage"))
	main_menu.on_open_settings.connect(func() -> void: ui.open_tab("settings"))
	main_menu.on_open_map.connect(_cycle_map)
	main_menu.on_quit.connect(func() -> void: _on_action("exit"))
	_car_base_y = car.position.y
	tuning = TuningPanel.new()
	tuning.in_garage = true
	tuning.available = true
	tuning.hide()
	tuning.expansion_changed.connect(_tuning_visibility)
	$UI.add_child(tuning)
	_preview()
	ground.set_vehicle_pose(car.global_transform)
	_update_camera()

func _preview() -> void:
	if model:
		car.remove_child(model)
		model.free()
	var setup := Tuning.new(settings)
	# Hold the packed scene only for this menu visit. Repeated carousel input
	# reuses its imported meshes but each car keeps its own material overrides.
	var path := setup.spec.visual_path
	if not _preview_cache.has(path):
		_preview_cache[path] = load(path)
	model = setup.spec.mount_visual(car)
	_apply_paint()
	tuning.bind(setup)
	setup.changed.connect(_show_stats)
	setup.changed.connect(_refresh_pose)
	_show_stats()
	_refresh_pose()

## Wheel offset and body height from the tuning panel, applied to the garage model at once.
func _refresh_pose() -> void:
	if model == null or tuning.setup == null:
		return
	var spec = tuning.setup.spec
	car.position.y = _car_base_y + spec.ride_height
	spec.place_wheels(model)
	ground.set_vehicle_pose(car.global_transform)

func _show_stats() -> void:
	ui.show_car(tuning.setup.spec, settings.ids.find(settings.selected), settings.ids.size(), _roster)

func _tuning_visibility(open: bool) -> void:
	tuning.visible = open
	ui.keyboard_locked = open
	ui.queue_redraw()
	_dragging = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_dragging = false

func _unhandled_input(event: InputEvent) -> void:
	if not ui.in_garage() or _leaving:
		_dragging = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed and event.position.x > get_viewport().get_visible_rect().size.x * 0.4
	elif event is InputEventMouseMotion and _dragging:
		_dragging = bool(event.button_mask & MOUSE_BUTTON_MASK_LEFT)
		if _dragging:
			_orbit = wrapf(_orbit - event.relative.x * 0.008,-PI,PI)

func _process(delta: float) -> void:
	_time += delta
	var view := get_viewport().get_visible_rect().size
	var mouse := get_viewport().get_mouse_position()
	if view.x > 0.0 and view.y > 0.0:
		var target := (mouse / view - Vector2(0.5, 0.5)) * 2.0
		_mouse = _mouse.lerp(target.clamp(-Vector2.ONE,Vector2.ONE),1.0-exp(-delta*11.0))
	_garage = lerpf(_garage, float(ui.in_garage()), 1.0 - exp(-delta * 10.0))
	_tuning_mix = lerpf(_tuning_mix, float(tuning.expanded), 1.0 - exp(-delta * 8.0))
	main_menu.visible = ui.is_main_tab() and not tuning.expanded
	ui.left_inset = _tuning_mix * (64.0 + tuning.SIZE.x + 16.0)
	if not ui.in_garage():
		_dragging = false
		_orbit = 0.0
	var goal := -2.19 + _orbit + _turn if ui.in_garage() else PI + 0.6 + sin(_time*0.13)*0.16
	if ui.parallax_enabled() and not ui.in_garage():
		goal += _mouse.x*0.08
	_turn = lerpf(_turn, 0.0, 1.0 - exp(-delta * 4.0))
	_angle = lerp_angle(_angle,goal,1.0-exp(-delta*(28.0 if _dragging else 9.0)))
	_update_camera()

func _update_camera() -> void:
	var p := car.global_position
	var lift := 2.42 - (_mouse.y * 0.31 if ui.parallax_enabled() else 0.0)
	lift = lerpf(lift,1.69,_garage)
	# Keep the lens inside the garage, including when it passes the back wall.
	var back := Vector3(sin(_angle),0.0,cos(_angle))
	var radius := 6.46-1.42*smoothstep(0.43,0.98,back.z)
	var view := get_viewport().get_visible_rect().size
	var aspect := maxf(0.5,view.x/maxf(1,view.y))
	camera.fov = rad_to_deg(2.0*atan(5.55/(radius*aspect)))
	camera.position = p + back*radius + Vector3.UP*lift
	var right := Vector3(back.z,0,-back.x)
	# In the garage the car faces the lens and sits left of centre, clear of the right-hand panel.
	var aim := lerpf(-1.72, lerpf(1.2, -0.5, _tuning_mix), _garage)
	camera.look_at(p + right*aim + Vector3.UP*lerpf(0.69,0.78,_garage))

func _apply_paint() -> void:
	var index: int = settings.paint_for(settings.selected)
	if model and model.has_method("set_body_color"):
		model.set_body_color(Paint.color(index))
	ui.show_paint(Paint.label(index), Paint.swatch(index))


func _cycle_map() -> void:
	MapCatalog.select(MapCatalog.selected() + 1)
	ui.queue_redraw()


func _on_action(action: String) -> void:
	if _leaving or tuning.expanded:
		return
	if action.begins_with("pick:"):
		var current := settings.ids.find(settings.selected)
		var target := int(action.trim_prefix("pick:"))
		if target >= 0 and target < settings.ids.size() and target != current:
			if settings.select(settings.ids[target]):
				_turn = 0.6 if target > current else -0.6
				_preview()
			else:
				ui.selection_error = true
		return
	match action:
		"tune":
			if ui.in_garage():
				tuning.toggle()
		"previous", "next":
			var index := settings.ids.find(settings.selected) + (-1 if action == "previous" else 1)
			if settings.select(settings.ids[posmod(index, settings.ids.size())]):
				_turn = 0.6 if action == "next" else -0.6
				_preview()
			else:
				ui.selection_error = true
		"paint":
			if settings.cycle_paint(settings.selected):
				_apply_paint()
			else:
				ui.selection_error = true
		"play":
			# The garage applies tuning live, so unsaved edits must be written before the track loads them.
			if tuning.setup.dirty() and not tuning.setup.save():
				ui.selection_error = true
				return
			_leaving = true
			get_tree().change_scene_to_file(GAME_SCENE)
		"exit":
			_leaving = true
			get_tree().quit()
