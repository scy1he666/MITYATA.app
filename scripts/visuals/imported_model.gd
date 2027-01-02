extends Node3D
## GLB adapter. Wheel order is front left, front right, rear left, rear right.
## A wheel may be made of several nodes: list them joined with "+". With
## pivot_from_bounds the spin axis goes through the centre of the wheel geometry,
## which is needed when the GLB keeps the origin at the model centre.
@export var source: PackedScene
@export var offset := Vector3.ZERO
@export var yaw_degrees := 0.0
@export var model_scale := 1.0
@export var wheel_names := PackedStringArray(["FL", "FR", "RL", "RR"])
@export var brake_material := ""
@export var pivot_from_bounds := false

var _wheels: Array[Node3D] = []
var _rest: Array[Basis] = []
var _brake_mats: Array[BaseMaterial3D] = []
var _braking := false
var _body_mats: Array[BaseMaterial3D] = []
var _body_original := Color(0.0, 0.0, 0.0, 0.0)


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
		var parts: Array[Node3D] = []
		for part_name in wheel_names[i].split("+"):
			var part := inst.find_child(part_name, true, false) as Node3D
			if part:
				part.reparent(self, true)
				parts.append(part)
		if parts.is_empty():
			push_warning(str(name) + ": missing wheel " + wheel_names[i])
			_wheels.append(null)
			_rest.append(Basis.IDENTITY)
			continue
		var wheel: Node3D = parts[0]
		if pivot_from_bounds or parts.size() > 1:
			wheel = _group_wheel(parts)
		_wheels.append(wheel)
		_rest.append(wheel.transform.basis)
	_collect_brakes(inst)
	_collect_body(inst)
	for i in 4:
		if _wheels[i] != null:
			set_wheel(i, _wheels[i].position, 0.0, 0.0)


# Moves the parts under a new pivot at the centre of their combined geometry.
func _group_wheel(parts: Array[Node3D]) -> Node3D:
	var box := AABB()
	var found := false
	for part in parts:
		for bounds in _mesh_bounds(part):
			box = bounds if not found else box.merge(bounds)
			found = true
	var pivot := Node3D.new()
	pivot.name = "WheelPivot"
	pivot.transform = Transform3D(parts[0].transform.basis, box.get_center())
	add_child(pivot)
	for part in parts:
		part.reparent(pivot, true)
	return pivot


# Bounds of every mesh under `root`, expressed in this node's space.
func _mesh_bounds(root: Node3D) -> Array[AABB]:
	var boxes: Array[AABB] = []
	var stack: Array = [[root, root.transform]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node3D = item[0]
		var to_self: Transform3D = item[1]
		var mesh := node as MeshInstance3D
		if mesh:
			boxes.append(to_self * mesh.get_aabb())
		for child in node.get_children():
			if child is Node3D:
				stack.append([child, to_self * child.transform])
	return boxes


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


# Copies the body material of this instance so other cars and the cached GLB keep their paint.
func _collect_body(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat is BaseMaterial3D and mat.resource_name == "BaseColorCuzov":
				var paint := mat.duplicate() as BaseMaterial3D
				var base := mat as BaseMaterial3D
				if _body_mats.is_empty():
					_body_original = base.albedo_color
				mi.set_surface_override_material(s, paint)
				_body_mats.append(paint)
	for c in node.get_children():
		_collect_body(c)


## Transparent colour restores the original paint.
func set_body_color(color: Color) -> void:
	var c := color if color.a > 0.0 else _body_original
	for mat in _body_mats:
		mat.albedo_color = c


func set_brakes(active: bool) -> void:
	if _braking == active or _brake_mats.is_empty():
		return
	_braking = active
	for mat in _brake_mats:
		mat.emission_enabled = true
		mat.emission = Color("ff2418") if active else Color(0.0, 0.0, 0.0)
		mat.emission_energy_multiplier = 2.6 if active else 0.0
