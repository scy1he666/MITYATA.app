extends Node3D
## GLB adapter. Wheel order is front left, front right, rear left, rear right.
@export var source: PackedScene
@export var offset := Vector3.ZERO
@export var yaw_degrees := 0.0
@export var model_scale := 1.0
@export var wheel_names := PackedStringArray(["FL", "FR", "RL", "RR"])
@export var brake_material := ""

var _wheels: Array[Node3D] = []
var _rest: Array[Basis] = []
var _brake_mats: Array[BaseMaterial3D] = []
var _braking := false


func _ready() -> void:
	if not source or wheel_names.size() != 4 or model_scale <= 0.0:
		push_error("Проверьте модель, масштаб и имена четырёх колёс: " + name)
		return
	var inst: Node3D = source.instantiate()
	inst.position = offset
	inst.rotate_y(deg_to_rad(yaw_degrees))
	inst.scale *= model_scale
	add_child(inst)
	for i in 4:
		var node := inst.find_child(wheel_names[i], true, false) as Node3D
		if node == null:
			push_warning(str(name) + ": missing wheel " + wheel_names[i])
			_wheels.append(null)
			_rest.append(Basis.IDENTITY)
			continue
		node.reparent(self, true)
		_wheels.append(node)
		_rest.append(node.transform.basis)
	_collect_brakes(inst)
	for i in 4:
		if _wheels[i] != null:
			set_wheel(i, _wheels[i].position, 0.0, 0.0)


func _collect_brakes(node: Node) -> void:
	if brake_material.is_empty():
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat is BaseMaterial3D and mat.resource_name == brake_material:
				# Never light up the cached GLB or another preview instance.
				var light := mat.duplicate() as BaseMaterial3D
				mi.set_surface_override_material(s, light)
				_brake_mats.append(light)
	for c in node.get_children():
		_collect_brakes(c)


func set_wheel(index: int, local_center: Vector3, steer_angle: float, spin: float) -> void:
	if index < 0 or index >= _wheels.size() or _wheels[index] == null:
		return
	var basis := Basis(Vector3.UP, steer_angle) * Basis(Vector3.RIGHT, spin) * _rest[index]
	_wheels[index].transform = Transform3D(basis, local_center)


func set_brakes(active: bool) -> void:
	if _braking == active or _brake_mats.is_empty():
		return
	_braking = active
	for mat in _brake_mats:
		mat.emission_enabled = true
		mat.emission = Color("ff2418") if active else Color(0.0, 0.0, 0.0)
		mat.emission_energy_multiplier = 2.6 if active else 0.0
