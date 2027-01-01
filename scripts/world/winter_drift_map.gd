extends Node3D

# Placeholder for the Winter Drift map. It is a flat, drivable plane with the
# same ground interface as the other stages. Replace the contents of this scene
# with the imported map once the archive is added to assets/maps/winter_drift/.

const SIZE := 1600.0


func _ready() -> void:
	var body := StaticBody3D.new()
	body.name = "PlaceholderGround"
	body.collision_layer = 1
	body.set_meta(&"surface_id", 0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(SIZE, 1.0, SIZE)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(shape)
	add_child(body)

	var mesh := MeshInstance3D.new()
	mesh.name = "PlaceholderMesh"
	var plane := PlaneMesh.new()
	plane.size = Vector2(SIZE, SIZE)
	mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.82, 0.86, 0.92)
	mat.roughness = 0.9
	mesh.material_override = mat
	add_child(mesh)


func set_surface(_index: int) -> void:
	pass


func set_markings(_enabled: bool) -> void:
	pass


func set_vehicle_pose(_pose: Transform3D) -> void:
	pass


func set_bumps(_enabled: bool) -> void:
	pass
