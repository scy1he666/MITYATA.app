extends MeshInstance3D

const Vehicle = preload("res://scripts/vehicle/vehicle_controller.gd")
var lines := ImmediateMesh.new()
var car: Vehicle

func setup(target: Vehicle) -> void:
	car = target
	mesh = lines
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.no_depth_test = true
	material.render_priority = 10
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material_override = material
	visible = false

func _process(_dt: float) -> void:
	if not visible or car == null:
		return
	var center := car.global_transform * car.center_of_mass
	lines.clear_surfaces()
	lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for axis in [Vector3.UP, Vector3.FORWARD, Vector3.RIGHT]:
		_line(center - 0.12 * axis, center + 0.12 * axis, Color.GOLD)
	_arrow(center, car.linear_velocity * 0.15, Color.WHITE)
	for w in car.wheels:
		if not w.grounded:
			continue
		_arrow(w.point, w.normal * w.load_n * 0.00033, Color.AQUAMARINE)
		_arrow(w.point, w.forward * w.long_force * 0.00046, Color.ORANGE)
		_arrow(w.point, w.side * w.side_force * 0.00046, Color.DEEP_SKY_BLUE)
	lines.surface_end()

func _line(a: Vector3, b: Vector3, color: Color) -> void:
	lines.surface_set_color(color)
	lines.surface_add_vertex(a)
	lines.surface_add_vertex(b)

func _arrow(point: Vector3, vector: Vector3, color: Color) -> void:
	if vector.length_squared() < 0.001:
		return
	var end := point + vector
	var back := vector.normalized() * minf(vector.length() * 0.5, 0.13)
	var wing := back.cross(Vector3.UP if absf(back.y) < 0.08 else Vector3.FORWARD) * 0.5
	_line(point, end, color)
	_line(end, end - back + wing, color)
	_line(end, end - back - wing, color)
