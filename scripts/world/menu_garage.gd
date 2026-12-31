extends Node3D
## Race-shop bay for the main menu. The menu car stands at (0, 0, 45) with its
## nose toward -Z. The bay is open on the -Z side, where the menu camera sits,
## so the car is seen from inside the garage with the road visible outside.

const CENTER := Vector3(0.0, 0.0, 45.0)
const LEFT := -8.0
const RIGHT := 8.0
const FRONT := 36.0
const BACK := 50.6
const CEILING := 6.0
const WALL_THICKNESS := 0.3

var _concrete: StandardMaterial3D
var _wall: StandardMaterial3D
var _skirting: StandardMaterial3D
var _steel: StandardMaterial3D
var _paint_red: StandardMaterial3D
var _paint_yellow: StandardMaterial3D
var _cardboard: StandardMaterial3D
var _lamp: StandardMaterial3D


func _ready() -> void:
	_concrete = _material(Color("5d6168"), 0.92)
	_wall = _material(Color("c9d3e0"), 0.85)
	_skirting = _material(Color("222c42"), 0.7)
	_steel = _material(Color("3a4352"), 0.6, 0.5)
	_paint_red = _material(Color("b3262e"), 0.45, 0.2)
	_paint_yellow = _material(Color("f2b705"), 0.5)
	_cardboard = _material(Color("9a7a4f"), 0.95)
	_lamp = _material(Color.WHITE, 0.4)
	_lamp.emission_enabled = true
	_lamp.emission = Color("fff4e0")
	_lamp.emission_energy_multiplier = 2.2

	_build_shell()
	_build_floor_lines()
	_build_props()
	_build_lights()


func _material(color: Color, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


func _box(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	add_child(node)
	return node


func _cylinder(radius: float, height: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	add_child(node)
	return node


func _build_shell() -> void:
	var depth := BACK - FRONT
	var mid_z := (BACK + FRONT) * 0.5
	var width := RIGHT - LEFT
	var mid_x := (LEFT + RIGHT) * 0.5

	# Concrete slab sits just above the pavement so the wheels stand on it.
	_box(Vector3(width, 0.02, depth), Vector3(mid_x, 0.01, mid_z), _concrete)

	# Back wall and side walls, with a dark skirting band along the base.
	_box(Vector3(width, CEILING, WALL_THICKNESS), Vector3(mid_x, CEILING * 0.5, BACK), _wall)
	_box(Vector3(WALL_THICKNESS, CEILING, depth), Vector3(LEFT, CEILING * 0.5, mid_z), _wall)
	_box(Vector3(WALL_THICKNESS, CEILING, depth), Vector3(RIGHT, CEILING * 0.5, mid_z), _wall)
	_box(Vector3(width, 1.2, WALL_THICKNESS + 0.04), Vector3(mid_x, 0.6, BACK), _skirting)
	_box(Vector3(WALL_THICKNESS + 0.04, 1.2, depth), Vector3(LEFT, 0.6, mid_z), _skirting)
	_box(Vector3(WALL_THICKNESS + 0.04, 1.2, depth), Vector3(RIGHT, 0.6, mid_z), _skirting)

	# Ceiling and steel beams across the bay.
	_box(Vector3(width, 0.2, depth), Vector3(mid_x, CEILING, mid_z), _steel)
	for z in [38.0, 43.3, 48.6]:
		_box(Vector3(width, 0.4, 0.3), Vector3(mid_x, 5.6, z), _steel)


func _build_floor_lines() -> void:
	# Yellow bay guide lines, kept clear of the wheel tracks.
	var depth := BACK - FRONT
	var mid_z := (BACK + FRONT) * 0.5
	for x in [-3.6, 3.6]:
		_box(Vector3(0.12, 0.012, depth), Vector3(x, 0.026, mid_z), _paint_yellow)


func _build_props() -> void:
	# Red rolling tool chest against the left back corner.
	_box(Vector3(1.3, 1.0, 0.65), Vector3(-7.2, 0.5, 50.1), _paint_red)
	_box(Vector3(1.3, 0.5, 0.65), Vector3(-7.2, 1.25, 50.1), _paint_red)

	# Shelving with cardboard boxes along the back wall, right side.
	var shelf_x := 5.5
	var shelf_z := 50.1
	_box(Vector3(2.2, 2.4, 0.5), Vector3(shelf_x, 1.2, shelf_z), _steel)
	for y in [0.5, 1.2, 1.9]:
		_box(Vector3(2.2, 0.05, 0.5), Vector3(shelf_x, y, shelf_z), _paint_yellow)
	_box(Vector3(0.5, 0.4, 0.4), Vector3(shelf_x - 0.5, 0.72, shelf_z), _cardboard)
	_box(Vector3(0.4, 0.4, 0.4), Vector3(shelf_x + 0.4, 0.72, shelf_z), _cardboard)
	_box(Vector3(0.6, 0.4, 0.4), Vector3(shelf_x, 1.42, shelf_z), _cardboard)

	# Pegboard on the left wall, with a few hanging tools.
	_box(Vector3(0.05, 1.6, 2.4), Vector3(LEFT + 0.2, 2.2, 44.0), _material(Color("8a6d3b"), 0.9))
	for z in [43.0, 44.0, 45.0]:
		_box(Vector3(0.08, 0.35, 0.06), Vector3(LEFT + 0.2, 2.0, z), _steel)

	# Yellow jack stands behind the car.
	for x in [-2.6, 2.6]:
		_box(Vector3(0.5, 0.06, 0.4), Vector3(x, 0.03, 49.2), _paint_yellow)
		_box(Vector3(0.14, 0.45, 0.14), Vector3(x, 0.28, 49.2), _paint_yellow)
		_box(Vector3(0.3, 0.08, 0.3), Vector3(x, 0.52, 49.2), _steel)

	# Red oil drum near the front-left corner.
	_cylinder(0.3, 0.9, Vector3(-6.2, 0.45, 40.5), _paint_red)

	# Orange sign board above the back wall.
	_box(Vector3(3.2, 0.5, 0.05), Vector3(0.0, 4.6, BACK - 0.2), _paint_yellow)


func _build_lights() -> void:
	# Ceiling fixtures: emissive panels plus real lights for the car and floor.
	var spots := [Vector3(-3.0, 0.0, 40.0), Vector3(3.0, 0.0, 40.0),
			Vector3(-3.0, 0.0, 46.0), Vector3(3.0, 0.0, 46.0)]
	for spot in spots:
		_box(Vector3(2.0, 0.05, 0.6), Vector3(spot.x, 5.86, spot.z), _lamp)
		var light := OmniLight3D.new()
		light.position = Vector3(spot.x, 5.2, spot.z)
		light.light_color = Color("fff1dd")
		light.light_energy = 0.9
		light.omni_range = 12.0
		light.shadow_enabled = false
		add_child(light)

	var over_car := OmniLight3D.new()
	over_car.position = Vector3(0.0, 4.2, CENTER.z)
	over_car.light_color = Color("fff8ee")
	over_car.light_energy = 0.7
	over_car.omni_range = 10.0
	over_car.shadow_enabled = false
	add_child(over_car)
