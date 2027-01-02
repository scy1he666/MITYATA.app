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
const TEXTURE_DIR := "res://assets/menu/garage/"

var _concrete: StandardMaterial3D
var _wall: StandardMaterial3D
var _skirting: StandardMaterial3D
var _steel: StandardMaterial3D
var _paint_red: StandardMaterial3D
var _paint_yellow: StandardMaterial3D
var _cardboard: StandardMaterial3D
var _wood: StandardMaterial3D
var _rubber: StandardMaterial3D
var _rim: StandardMaterial3D
var _oil: StandardMaterial3D
var _lamp: StandardMaterial3D
var _neon: StandardMaterial3D


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Dark, moody shell so the pink neon reads like the garage reference.
	_concrete = _pbr("concrete", Color(0.52, 0.55, 0.6), 0.92, 0.0, 4.0)
	_wall = _pbr("plaster", Color(0.4, 0.42, 0.48), 0.85, 0.0, 4.0)
	_skirting = _pbr("steel", Color(0.55, 0.66, 0.9), 0.6, 0.3, 2.0)
	_steel = _pbr("steel", Color.WHITE, 0.55, 0.5, 2.0)
	_paint_red = _material(Color("b3262e"), 0.45, 0.2)
	_paint_yellow = _material(Color("f2b705"), 0.5)
	_cardboard = _material(Color("9a7a4f"), 0.95)
	_wood = _material(Color("8a6d3b"), 0.85)
	_rubber = _material(Color("17181a"), 0.9)
	_rim = _material(Color("8c939e"), 0.4, 0.6)
	_oil = _material(Color(0.02, 0.02, 0.025, 0.55), 0.3)
	_oil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lamp = _material(Color.WHITE, 0.4)
	_lamp.emission_enabled = true
	_lamp.emission = Color("fff4e0")
	_lamp.emission_energy_multiplier = 1.6
	_neon = _material(Color("20030c"), 0.4)
	_neon.emission_enabled = true
	_neon.emission = Color("ff2e63")
	_neon.emission_energy_multiplier = 3.2

	_build_shell()
	_build_contact_shadow()
	_build_floor_lines()
	_build_props()
	_build_neon()
	_build_lights()


func _material(color: Color, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


# Textured material. Triplanar mapping in world space keeps the tiling even
# on boxes of any size, so no per-face UVs are needed.
func _pbr(texture_name: String, tint: Color, roughness: float, metallic: float, tile: float) -> StandardMaterial3D:
	var mat := _material(tint, roughness, metallic)
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE / tile
	var albedo := _texture(texture_name + "_albedo.png")
	if albedo:
		mat.albedo_texture = albedo
	var normal := _texture(texture_name + "_normal.png")
	if normal:
		mat.normal_enabled = true
		mat.normal_texture = normal
		mat.normal_scale = 0.67
	return mat


func _texture(file: String) -> Texture2D:
	# Use the imported resource in both the project and exported PCK.
	return load(TEXTURE_DIR+file) as Texture2D


func _box(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	add_child(node)
	return node


# Vertical cylinder, or horizontal along X or Z when `axis` is given.
func _cylinder(radius: float, height: float, at: Vector3, mat: Material, axis := "y", top := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius if top < 0.0 else top
	mesh.bottom_radius = radius
	mesh.height = height
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	if axis == "x":
		node.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	elif axis == "z":
		node.rotation_degrees = Vector3(90.0, 0.0, 0.0)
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

	# Corner columns at the open front, and two pipes running under the beams.
	for x in [LEFT + 0.3, RIGHT - 0.3]:
		_box(Vector3(0.5, CEILING, 0.5), Vector3(x, CEILING * 0.5, FRONT + 0.3), _steel)
	for z in [40.5, 47.0]:
		_cylinder(0.12, width, Vector3(mid_x, 5.1, z), _rim, "x")


func _build_floor_lines() -> void:
	# Yellow bay guide lines, kept clear of the wheel tracks.
	var depth := BACK - FRONT
	var mid_z := (BACK + FRONT) * 0.5
	for x in [-3.6, 3.6]:
		_box(Vector3(0.12, 0.012, depth), Vector3(x, 0.026, mid_z), _paint_yellow)
	# Oil stains that break up the concrete.
	_box(Vector3(1.4, 0.01, 0.9), Vector3(3.0, 0.027, 39.0), _oil)
	_box(Vector3(1.0, 0.01, 0.7), Vector3(-5.0, 0.027, 42.0), _oil)


func _build_props() -> void:
	# Red rolling tool chest against the left back corner.
	_box(Vector3(1.3, 1.0, 0.65), Vector3(-7.2, 0.5, 50.1), _paint_red)
	_box(Vector3(1.3, 0.5, 0.65), Vector3(-7.2, 1.25, 50.1), _paint_red)

	# Workbench along the left wall, with a red cabinet and a steel top.
	_box(Vector3(0.7, 0.85, 2.2), Vector3(-6.9, 0.43, 44.0), _paint_red)
	_box(Vector3(0.8, 0.06, 2.4), Vector3(-6.9, 0.9, 44.0), _steel)
	_box(Vector3(0.35, 0.12, 0.25), Vector3(-6.9, 1.02, 43.4), _paint_yellow)
	_box(Vector3(0.22, 0.08, 0.45), Vector3(-6.9, 0.99, 44.7), _cardboard)

	# Pegboard on the left wall, with hanging tools.
	_box(Vector3(0.05, 1.6, 2.4), Vector3(LEFT + 0.2, 2.2, 44.0), _wood)
	for z in [43.0, 44.0, 45.0]:
		_box(Vector3(0.08, 0.35, 0.06), Vector3(LEFT + 0.2, 2.0, z), _steel)

	# Fire extinguisher on the wall near the front.
	_cylinder(0.14, 0.6, Vector3(-7.6, 0.3, 39.5), _paint_red)
	_cylinder(0.05, 0.1, Vector3(-7.6, 0.65, 39.5), _steel)

	# Tyre stacks at the back right, each tyre with a steel rim.
	for i in 4:
		var y := 0.13 + i * 0.26
		_cylinder(0.36, 0.24, Vector3(6.6, y, 46.5), _rubber)
		_cylinder(0.18, 0.26, Vector3(6.6, y, 46.5), _rim)

	# Sign board on the right wall, with a red stripe.
	_box(Vector3(0.05, 1.4, 3.0), Vector3(RIGHT - 0.2, 2.6, 42.5), _paint_yellow)
	_box(Vector3(0.06, 0.16, 2.6), Vector3(RIGHT - 0.2, 2.6, 42.5), _paint_red)

	# Shelving with cardboard boxes along the back wall, right side.
	var shelf_x := 5.5
	var shelf_z := 50.1
	_box(Vector3(2.2, 2.4, 0.5), Vector3(shelf_x, 1.2, shelf_z), _steel)
	for y in [0.5, 1.2, 1.9]:
		_box(Vector3(2.2, 0.05, 0.5), Vector3(shelf_x, y, shelf_z), _paint_yellow)
	_box(Vector3(0.5, 0.4, 0.4), Vector3(shelf_x - 0.5, 0.72, shelf_z), _cardboard)
	_box(Vector3(0.4, 0.4, 0.4), Vector3(shelf_x + 0.4, 0.72, shelf_z), _cardboard)
	_box(Vector3(0.6, 0.4, 0.4), Vector3(shelf_x, 1.42, shelf_z), _cardboard)

	# Boxes on the floor by the tool chest.
	_box(Vector3(0.5, 0.45, 0.5), Vector3(-5.9, 0.225, 49.4), _cardboard)
	_box(Vector3(0.4, 0.35, 0.4), Vector3(-5.9, 0.67, 49.4), _cardboard)

	# Yellow jack stands behind the car.
	for x in [-2.6, 2.6]:
		_box(Vector3(0.5, 0.06, 0.4), Vector3(x, 0.03, 49.2), _paint_yellow)
		_box(Vector3(0.14, 0.45, 0.14), Vector3(x, 0.28, 49.2), _paint_yellow)
		_box(Vector3(0.3, 0.08, 0.3), Vector3(x, 0.52, 49.2), _steel)

	# Red oil drum near the front-left corner.
	_cylinder(0.3, 0.9, Vector3(-6.2, 0.45, 40.5), _paint_red)

	# Pink neon sign board above the back wall, like the reference banners.
	_box(Vector3(3.2, 0.5, 0.05), Vector3(0.0, 4.6, BACK - 0.2), _neon)


## Pink neon strips along the walls, matching the garage reference lighting.
func _build_neon() -> void:
	var depth := BACK - FRONT
	var mid_z := (BACK + FRONT) * 0.5
	var mid_x := (LEFT + RIGHT) * 0.5
	# Side wall strips.
	_box(Vector3(0.06, 0.14, depth * 0.82), Vector3(LEFT + 0.32, 3.4, mid_z), _neon)
	_box(Vector3(0.06, 0.14, depth * 0.82), Vector3(RIGHT - 0.32, 3.4, mid_z), _neon)
	# Back wall strip under the sign.
	_box(Vector3((RIGHT - LEFT) * 0.7, 0.14, 0.06), Vector3(mid_x, 3.7, BACK - 0.32), _neon)
	# Real pink light so the glow lands on the concrete.
	for light_at in [Vector3(LEFT + 1.2, 3.2, 42.0), Vector3(RIGHT - 1.2, 3.2, 42.0), Vector3(mid_x, 3.4, BACK - 1.2)]:
		var light := OmniLight3D.new()
		light.position = light_at
		light.light_color = Color("ff2e63")
		light.light_energy = 0.45
		light.omni_range = 9.0
		light.shadow_enabled = false
		add_child(light)


func _build_lights() -> void:
	# Ceiling fixtures: emissive panels plus real lights for the car and floor.
	var spots := [Vector3(-3.0, 0.0, 40.0), Vector3(3.0, 0.0, 40.0),
			Vector3(-3.0, 0.0, 46.0), Vector3(3.0, 0.0, 46.0)]
	for spot in spots:
		_box(Vector3(2.0, 0.05, 0.6), Vector3(spot.x, 5.86, spot.z), _lamp)
		var light := OmniLight3D.new()
		light.position = Vector3(spot.x, 5.2, spot.z)
		light.light_color = Color("fff1dd")
		light.light_energy = 0.55
		light.omni_range = 12.0
		light.shadow_enabled = false
		add_child(light)

	var over_car := OmniLight3D.new()
	over_car.position = Vector3(0.0, 4.2, CENTER.z)
	over_car.light_color = Color("fff8ee")
	over_car.light_energy = 0.45
	over_car.omni_range = 10.0
	over_car.shadow_enabled = false
	add_child(over_car)


# Soft tyre and chassis contact. The ceiling lamps themselves do not need
# four separate dynamic shadow maps for a stationary car.
func _build_contact_shadow() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(4.35,7.0)
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/materials/world/garage_contact.gdshader")
	plane.material = material
	var shadow := MeshInstance3D.new()
	shadow.mesh = plane
	shadow.position = CENTER + Vector3.UP*0.027
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
