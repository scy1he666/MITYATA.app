extends Node3D

const SKY_SHADER := preload("res://assets/materials/world/alpine_sky.gdshader")
const ROAD_SHADER := preload("res://assets/materials/world/pavement.gdshader")
const ALPINE_RIDGES := preload("res://scripts/world/alpine_ridges.gd")

var _road: ShaderMaterial
var _surface := 0
var _markings := true
var _bumps := false


func _ready() -> void:
	_build_bumps()
	set_bumps(_bumps)
	if DisplayServer.get_name() == "headless":
		return

	var grain := _grain_texture()
	_road = ShaderMaterial.new()
	_road.shader = ROAD_SHADER
	_road.set_shader_parameter("grain", grain)
	_road.set_shader_parameter("numerals", _braking_distances())
	$Pavement.material_override = _road
	set_surface(_surface)
	set_markings(_markings)
	$WorldEnvironment.environment = _environment(grain)
	add_child(ALPINE_RIDGES.build())


func set_surface(index: int) -> void:
	_surface = clampi(index, 0, 3)
	if _road:
		_road.set_shader_parameter("surface_id", _surface)


func set_markings(enabled: bool) -> void:
	_markings = enabled
	if _road:
		_road.set_shader_parameter("markings", enabled)


func set_vehicle_pose(pose: Transform3D) -> void:
	if not _road:
		return
	var center := pose * Vector3(0.0, 0.64, 0.0)
	center.y = maxf(center.y - 0.64, 0.0)
	var back := Vector2(pose.basis.z.x, pose.basis.z.z)
	if back.length_squared() < 0.001:
		back = Vector2(-pose.basis.x.z, pose.basis.x.x)
	_road.set_shader_parameter(&"car_center", center)
	_road.set_shader_parameter(&"car_back", back.normalized())


func set_bumps(enabled: bool) -> void:
	_bumps = enabled
	if has_node("Bumps"):
		$Bumps.visible = enabled
		$Bumps.collision_layer = 1 if enabled else 0
		$Bumps.collision_mask = 1 if enabled else 0


func _environment(grain: Texture2D) -> Environment:
	var material := ShaderMaterial.new()
	material.shader = SKY_SHADER
	material.set_shader_parameter("grain", grain)
	var env := Environment.new()
	env.sky = Sky.new()
	env.sky.sky_material = material
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.76, 0.84, 1.0)
	env.ambient_light_energy = 0.56
	return env


func _grain_texture() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19084
	var pixels := PackedByteArray()
	pixels.resize(256 * 256 * 4)
	for i in range(0, pixels.size(), 4):
		pixels.encode_u32(i, rng.randi())
	var noise := Image.create_from_data(256, 256, false, Image.FORMAT_RGBA8, pixels)
	noise.generate_mipmaps()
	return ImageTexture.create_from_image(noise)


# Compact stencil atlas. The marks measure distance from the spawn point at z = 45.
func _braking_distances() -> ImageTexture:
	const SEGMENTS := [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f]
	var strokes := [
		Rect2i(12, 14, 40, 10), Rect2i(44, 18, 10, 44),
		Rect2i(44, 66, 10, 44), Rect2i(12, 104, 40, 10),
		Rect2i(10, 66, 10, 44), Rect2i(10, 18, 10, 44), Rect2i(12, 59, 40, 10),
	]
	var atlas := Image.create(192, 8 * 128, false, Image.FORMAT_L8)
	atlas.fill(Color.BLACK)
	for row in range(8):
		var digits := str(50 * (row + 1))
		for digit in range(digits.length()):
			var mask: int = SEGMENTS[digits.unicode_at(digit) - 48]
			for i in range(strokes.size()):
				if (mask & (1 << i)) != 0:
					var stroke: Rect2i = strokes[i]
					stroke.position += Vector2i(64 * digit + 32 * (3 - digits.length()), 128 * row)
					atlas.fill_rect(stroke, Color.WHITE)
	atlas.generate_mipmaps()
	return ImageTexture.create_from_image(atlas)


func _build_bumps() -> void:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	for i in range(3):
		var center_z := 24.0 - 8.0 * i
		var height := 0.05 + i * 0.04
		for j in range(8):
			var a := PI * j / 8.0
			var b := PI * (j + 1) / 8.0
			var left := Vector3(4.0, height * sin(a), center_z - 1.0 + 0.25 * j)
			var next := Vector3(4.0, height * sin(b), left.z + 0.25)
			for k in range(8):
				var side := Vector3.RIGHT * 0.5
				var p := left + k * side
				var q := next + k * side
				var color := Color("ffaf24") if k % 2 == 0 else Color("222c42")
				vertices.append_array(PackedVector3Array([p, p + side, q + side, p, q + side, q]))
				for corner in range(6):
					colors.append(color)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(vertices)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	$Bumps.add_child(collision)

	if DisplayServer.get_name() == "headless":
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(vertices.size()):
		surface.set_color(colors[i])
		surface.add_vertex(vertices[i])
	surface.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	surface.set_material(material)
	var visual := MeshInstance3D.new()
	visual.mesh = surface.commit()
	$Bumps.add_child(visual)
