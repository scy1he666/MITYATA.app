extends Node3D

const GAME_SCENE := "res://scenes/main.tscn"
const Settings = preload("res://scripts/game_settings.gd")
const Tuning = preload("res://scripts/vehicle/tuning.gd")
const TuningPanel = preload("res://scripts/ui/tuning_panel.gd")

@onready var ui = $UI/MainMenu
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

func _ready() -> void:
	get_tree().auto_accept_quit = true
	settings = Settings.new(settings_path)
	if settings.ids.is_empty():
		get_tree().quit(1)
		return
	ui.action_requested.connect(_on_action)
	tuning = TuningPanel.new()
	$UI.add_child(tuning)
	_preview()
	ground.set_vehicle_pose(car.global_transform)
	_update_camera()

func _preview() -> void:
	if model:
		model.free()
	var setup := Tuning.new(settings)
	model = setup.spec.mount_visual(car)
	ui.show_car(setup.spec, settings.ids.find(settings.selected), settings.ids.size())
	# Garage stats follow the tuned spec, including right after saving in the tuning panel.
	setup.changed.connect(func(): ui.show_car(setup.spec, settings.ids.find(settings.selected), settings.ids.size()))
	tuning.bind(setup)

func _input(event: InputEvent) -> void:
	if not ui.in_garage():
		_dragging = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed and event.position.x > get_viewport().get_visible_rect().size.x * 0.4
	elif event is InputEventMouseMotion and _dragging and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_orbit -= event.relative.x * 0.008

func _process(delta: float) -> void:
	_time += delta
	# The tuning panel only exists in the garage; close it when the player leaves.
	if not ui.in_garage() and tuning.expanded:
		tuning.toggle()
	tuning.visible = ui.in_garage() and tuning.expanded
	ui.keyboard_locked = tuning.visible
	var view := get_viewport().get_visible_rect().size
	var mouse := get_viewport().get_mouse_position()
	if view.x > 0.0 and view.y > 0.0:
		_mouse = (mouse / view - Vector2(0.5, 0.5)) * 2.0
	_garage = lerpf(_garage, 1.0 if ui.in_garage() else 0.0, 1.0 - exp(-delta * 9.0))
	if _garage < 0.001:
		_orbit = 0.0
	_update_camera()

func _update_camera() -> void:
	var p := car.global_position
	# The car's nose points along -Z, so the camera sits on the -Z side to face it.
	var angle := 0.6 + PI + sin(_time * 0.13) * 0.16
	var lift := 2.2
	if ui.parallax_enabled():
		angle += _mouse.x * 0.08
		lift -= _mouse.y * 0.35
	angle = lerpf(angle, 2.19 + _orbit, _garage)
	lift = lerpf(lift, 1.78, _garage)
	var radius := lerpf(6.0, 5.4, _garage)
	camera.position = p + Vector3(sin(angle) * radius, lift, cos(angle) * radius)
	var right := Vector3(cos(angle), 0.0, -sin(angle))
	camera.look_at(p - right * lerpf(1.7, 1.48, _garage) + Vector3(0.0, 0.72, 0.0), Vector3.UP)

func _on_action(action: String) -> void:
	if _leaving:
		return
	match action:
		"tune":
			tuning.toggle()
		"previous", "next":
			var index := settings.ids.find(settings.selected) + (-1 if action == "previous" else 1)
			if settings.select(settings.ids[posmod(index, settings.ids.size())]):
				_preview()
			else:
				ui.selection_error = true
		"play":
			_leaving = true
			get_tree().change_scene_to_file(GAME_SCENE)
		"exit":
			_leaving = true
			get_tree().quit()
