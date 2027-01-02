class_name TransitionController
extends Node
## "На трассу" transition: a fast push-in on the car's rear wheel (0.35 s, EXPO EASE_IN), with the UI
## chromatic aberration (transition_abber.gdshader) over the last 0.2 s. Emits `finished` when the
## push ends; the parent then changes the scene.

signal finished

const PUSH_TIME := 0.35
const ABBER_TIME := 0.2
const ABBER_DELAY := PUSH_TIME - ABBER_TIME

## Camera to move. Usually the CameraRig's Camera3D.
@export var camera: Camera3D
## Rig to lock while the transition runs (so parallax does not fight the push).
@export var rig: CameraRig
## The car's rear wheel: the push-in target.
@export var rear_wheel: Node3D
## World-space offset from the rear wheel to the end camera position.
@export var push_offset: Vector3 = Vector3(0.9, 0.6, 0.0)
## Full-screen ColorRect with transition_abber.gdshader, in a top CanvasLayer. Hidden when idle.
@export var aberration: ColorRect

var _running: bool = false


func _exit_tree() -> void:
	UiTween.kill_all(self)


func is_running() -> bool:
	return _running


func start() -> void:
	if _running or camera == null or rear_wheel == null:
		return
	_running = true
	if rig != null:
		rig.locked = true

	var from_pos := camera.global_position
	var from_look := from_pos - camera.global_transform.basis.z * 5.0
	var to_pos := rear_wheel.global_position + push_offset
	var to_look := rear_wheel.global_position

	UiTween.replace(self, &"push", func(tw: Tween) -> void:
		tw.tween_method(_push_step.bind(from_pos, from_look, to_pos, to_look), 0.0, 1.0, PUSH_TIME) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		tw.tween_callback(_on_push_done))

	if aberration != null:
		var mat := aberration.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("amount", 0.0)
			aberration.visible = true
			UiTween.replace(self, &"aberration", func(tw: Tween) -> void:
				tw.tween_interval(ABBER_DELAY)
				tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("amount", v),
					0.0, 1.0, ABBER_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT))


## Returns the camera and the UI to the idle state (e.g. when coming back to the garage).
func reset() -> void:
	UiTween.kill_all(self)
	_running = false
	if rig != null:
		rig.locked = false
	if aberration != null:
		var mat := aberration.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("amount", 0.0)
		aberration.visible = false


func _push_step(t: float, from_pos: Vector3, from_look: Vector3, to_pos: Vector3, to_look: Vector3) -> void:
	camera.global_position = from_pos.lerp(to_pos, t)
	camera.look_at(from_look.lerp(to_look, t), Vector3.UP)


func _on_push_done() -> void:
	_running = false
	finished.emit()
