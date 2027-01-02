extends Camera3D

const Vehicle = preload("res://scripts/vehicle/vehicle_controller.gd")
const DriverCockpit = preload("res://scripts/visuals/driver_cockpit.gd")
const NAMES := ["Дрифт", "Погоня", "Капот", "Свободная", "Салон"]
var mode := 0
var car: Vehicle
var yaw := 0.0
var height := 0.0
var intro := 0.45
var orbit_pitch := 0.24
var orbit_distance := 6.3
var orbit_yaw := 0.0
var pan := Vector3.ZERO
var _transition := 1.0
var _from_pose := Transform3D.IDENTITY
var _from_fov := 54.0
var _look_ray := PhysicsRayQueryParameters3D.new()
var _clear_length := 100.0
var avoid_banks := false

func follow(target: Vehicle) -> void:
	car = target
	_look_ray.collision_mask = 1
	current = true
	reset()
	_update(0.0)

func reset() -> void:
	# recovered fires during integration, before the Node3D pose is updated.
	# Use the reset transform, never the heading from the crash.
	_transition = 1.0
	_clear_length = 100.0
	var heading := atan2(car.start.basis.z.x,car.start.basis.z.z)
	intro = 0.45
	yaw = heading + intro
	height = car.start.origin.y
	orbit_yaw = heading
	orbit_distance = 6.3
	orbit_pitch = 0.24
	pan = Vector3.ZERO

func cycle(direction := 1) -> String:
	var previous := mode
	mode = posmod(mode + direction, NAMES.size())
	# Cut directly to the bonnet. A world-space blend would fly through the
	# cabin. Exterior cameras interpolate in an arc about the moving car.
	_transition = 1.0 if previous==2 or mode==2 or previous==4 or mode==4 else 0.0
	_from_pose = global_transform
	_from_pose.origin -= car.global_position
	_from_fov = fov
	if mode == 3:
		orbit_yaw = yaw
		pan = Vector3.ZERO
	else:
		if previous == 2 or previous == 3 or previous == 4:
			yaw = atan2(car.global_transform.basis.z.x,car.global_transform.basis.z.z)
			height = car.global_position.y
		intro = 0.0
	return NAMES[mode]

func _unhandled_input(event: InputEvent) -> void:
	if mode != 3:
		return
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			orbit_yaw -= event.relative.x * 0.006
			orbit_pitch = clampf(orbit_pitch + event.relative.y * 0.006, -0.07, 1.54)
		elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			pan += (-basis.x * event.relative.x + basis.y * event.relative.y) * 0.001 * orbit_distance
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			orbit_distance = maxf(0.8, orbit_distance / 1.12)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			orbit_distance = minf(38.0, orbit_distance * 1.12)

func _process(delta: float) -> void:
	if car:
		_update(delta)

func _update(dt: float) -> void:
	_target(dt)
	if mode==2 or mode==4:
		return
	var anchor := car.global_position+Vector3.UP*0.68
	if _transition<1.0:
		_transition = minf(_transition+dt/0.24,1.0)
		var weight := smoothstep(0.0,1.0,_transition)
		var start := _from_pose.origin-Vector3.UP*0.68
		var finish := global_position-anchor
		var origin := anchor + start.slerp(finish,weight)
		global_transform = Transform3D(_from_pose.basis.slerp(global_transform.basis,weight),origin)
		fov = lerpf(_from_fov,fov,weight)
	if avoid_banks:
		_avoid_obstacles(anchor,dt)

func _avoid_obstacles(anchor: Vector3,dt: float) -> void:
	# The road and the real roadside shapes are layer 1. Never query the car.
	if global_position.distance_squared_to(anchor)<0.001:
		return
	_look_ray.from = anchor
	_look_ray.to = global_position
	var hit := get_world_3d().direct_space_state.intersect_ray(_look_ray)
	var target := anchor.distance_to(global_position)
	if hit:
		target = minf(target,maxf(0.24,anchor.distance_to(hit.position)-0.25))
	# Snap in immediately to avoid clipping, then ease back out.
	_clear_length = minf(target,lerpf(_clear_length,target,1.0-exp(-dt*12.0)))
	global_position = anchor + (global_position-anchor).normalized()*_clear_length

func _target(dt: float) -> void:
	var pose := car.global_transform
	# The driver's own head and torso are not drawn from the driver's eye.
	cull_mask = 0xFFFFF & ~DriverCockpit.HEAD_LAYER if mode == 4 else 0xFFFFF
	if mode == 2:
		fov = 70.0
		global_transform = pose * Transform3D(Basis(Vector3.RIGHT, -0.055), Vector3(0, 1.05, -0.91))
		return
	if mode == 4:
		# Driver's eye. The outer shell is single-sided, so from inside only the cabin is drawn.
		fov = 70.0
		global_transform = pose * Transform3D(Basis.IDENTITY, car.spec.eye_offset)
		return
	if mode == 3:
		fov = 54.0
		var point := pose.origin + Vector3.UP * 0.68 + pan
		var offset := Vector3.BACK.rotated(Vector3.RIGHT, -orbit_pitch).rotated(Vector3.UP, orbit_yaw)
		global_position = point + offset * orbit_distance
		global_position.y = maxf(global_position.y, 0.13)
		look_at(point)
		return

	var chase := mode == 1
	var pace := smoothstep(0.0, 46.0, car.speed)
	fov = (60.0 if chase else 54.0) + pace * 11.0
	if car.speed > 0.8 or car.controls.throttle > 0.1 or car.controls.brake > 0.1:
		intro = move_toward(intro, 0.0, dt * 0.82)
	var heading := atan2(pose.basis.z.x, pose.basis.z.z)
	var slip := clampf(car.drift, -1.08, 1.08) * smoothstep(0, 4, car.longitudinal)
	var target := heading + intro - slip * (0.18 if chase else 0.62)
	var change := wrapf(target - yaw, -PI, PI)
	yaw += clampf(change * (1.0 - exp(-dt * (10.0 if chase else 7.8))), -dt * 3.2, dt * 3.2)
	height = lerpf(height, pose.origin.y, 1.0 - exp(-dt * 10.0))
	var anchor := Vector3(pose.origin.x, height, pose.origin.z)
	var back := Vector3.BACK.rotated(Vector3.UP, yaw)
	var distance := (4.85 if chase else 6.02) + pace * 0.6
	var lift := (1.52 if chase else 2.24) + 0.23 * pace - intro * 0.85
	global_position = anchor + back * distance + Vector3.UP * lift
	var pitch := (0.068 if chase else 0.131) + 0.025 * pace - intro * 0.14
	look_at(global_position - back * 10.0 - Vector3.UP * (10.0 * pitch))
