extends CanvasLayer

signal action_requested(action: String)

var tuning := preload("res://scripts/ui/tuning_panel.gd").new()
var _cockpit := preload("res://scripts/ui/cockpit.gd").new()
var _instruments := preload("res://scripts/ui/instruments.gd").new()
var _telemetry := preload("res://scripts/ui/telemetry.gd").new()
var _menu := preload("res://scripts/ui/pause_menu.gd").new()
var _notice := preload("res://scripts/ui/hud_canvas.gd").new()
var _score := preload("res://scripts/ui/drift_score_hud.gd").new()
var _next_sample := 0
var _message := ""
var _toast_animation: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	# Setup is only offered in the garage, not during a run.
	tuning.available = false
	for panel in [_cockpit, _instruments, _score, _telemetry, _notice, tuning, _menu]:
		add_child(panel)
	_menu.hide()
	_telemetry.hide()
	_notice.hide()
	_notice.draw.connect(_draw_notice)
	_menu.action_requested.connect(func(action: String): action_requested.emit(action))


func set_route(points: Array[Vector3]) -> void:
	_cockpit.set_route(points)


func reset_instruments() -> void:
	_instruments.reset()


func cancel_dialog() -> bool:
	return _menu.visible and _menu.cancel_dialog()


func set_paused(active: bool) -> void:
	if active and tuning.expanded:
		tuning.toggle()
	tuning.visible = not active
	_cockpit.visible = not active
	_instruments.visible = not active
	_score.visible = not active
	_telemetry.visible = not active and _telemetry.data.get("debug", false)
	if active:
		if _toast_animation:
			_toast_animation.kill()
		_notice.hide()
		_menu.open()
	else:
		_menu.hide()


func update_hud(data: Dictionary) -> void:
	_menu.refresh(data)
	if _menu.visible:
		return
	_cockpit.refresh(data)
	_instruments.refresh(data)
	_score.refresh(data)
	_telemetry.data = data
	if data.debug and (not _telemetry.visible or Time.get_ticks_msec() >= _next_sample):
		_telemetry.queue_redraw()
		_next_sample = Time.get_ticks_msec() + 100
	_telemetry.visible = data.debug


func toast(message: String) -> void:
	if _menu.visible:
		return
	_message = message
	_notice.modulate = Color.WHITE
	_notice.show()
	_notice.queue_redraw()
	if _toast_animation:
		_toast_animation.kill()
	_toast_animation = create_tween()
	_toast_animation.tween_interval(1.3)
	_toast_animation.tween_property(_notice, "modulate:a", 0.0, 0.38)
	_toast_animation.tween_callback(_notice.hide)


func _draw_notice() -> void:
	_notice.begin()
	_notice.origin(Vector2(_notice.area.x * 0.5, 116))
	var w := _notice.heavy.get_string_size(_message, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 48.0
	_notice.wedge(-w * 0.5 - 5, 0, w, 42, 10, _notice.PANEL)
	_notice.wedge(-w * 0.5 - 5, 0, 4, 42, 10, _notice.AMBER)
	_notice.text(_message, 0, 27, 17, Color.WHITE, _notice.heavy, HORIZONTAL_ALIGNMENT_CENTER)
