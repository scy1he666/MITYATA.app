extends Node3D

# First stage: a mountain pass with hairpins, modelled after a touge road.
# The centreline is built from straights and constant-radius arcs. Each sample
# carries its heading and turn, so the road, shoulders, retaining walls and
# guardrails are all laid out from the same points.
const ALPINE_RIDGES := preload("res://scripts/world/alpine_ridges.gd")

const ROAD_HALF := 3.6
const SHOULDER := 6.0
const SHOULDER_DROP := 7.0
const WALL_OFFSET := 0.6
const WALL_TOP := 1.1
const GROUND_Y := -7.5
const STEP := 1.0
const START := Vector3(0.0, 0.0, 12.0)

# Straights are ["line", length, grade]; arcs are ["arc", radius, degrees, grade].
# Positive degrees turn toward the right-hand side of travel.
const PIECES := [
	["line", 70.0, 0.05],
	["arc", 18.0, 180.0, 0.07],
	["line", 45.0, 0.06],
	["arc", 16.0, -170.0, 0.06],
	["line", 60.0, 0.045],
	["arc", 24.0, 130.0, 0.04],
	["line", 90.0, 0.03],
]

const ASPHALT := Color("2f3237")
const LINE := Color("e9e9e4")
const GRASS := Color("7d7b4c")
const GRASS_DARK := Color("5d6139")
const STONE := Color("6f6a60")
const STEEL := Color("9aa3ab")
const GROUND := Color("6c6a45")
const SPRUCE := Color("1d3a2a")
const MAPLE := Color("b3361f")
const TORII := Color("c8302a")
const LANTERN := Color("8e8c86")
const ROCK := Color("67645e")
const WOOD := Color("4a3a2c")
const SIGN := Color("2c3e50")
const AO_DARK := Color("17191c")

var _points: Array[Vector3] = []
var _headings := PackedFloat32Array()
var _turns := PackedFloat32Array()
var _distance := PackedFloat32Array()
var _marks: MeshInstance3D
var _surface := 0
var _bumps := false
var _grain: NoiseTexture2D
var _bump: NoiseTexture2D


func _ready() -> void:
	_sample_route()
	if DisplayServer.get_name() != "headless":
		_grain = _noise_texture(31, 0.06, false)
		_bump = _noise_texture(47, 0.09, true)
	_build_road()
	_build_ground()
	if DisplayServer.get_name() == "headless":
		return
	add_child(ALPINE_RIDGES.build())
	_build_environment()
	_build_scenery()
	_build_landmarks()
	_build_haze()


# Shared ground interface used by main.gd.
func set_surface(index: int) -> void:
	_surface = clampi(index, 0, 3)


func set_markings(enabled: bool) -> void:
	if _marks:
		_marks.visible = enabled


func set_vehicle_pose(_pose: Transform3D) -> void:
	pass


func set_bumps(enabled: bool) -> void:
	_bumps = enabled


func _sample_route() -> void:
	var pos := START
	var heading := 0.0
	_add_sample(pos, heading, 0.0)
	for piece in PIECES:
		var kind: String = piece[0]
		if kind == "line":
			var length: float = piece[1]
			var grade: float = piece[2]
			var steps := maxi(1, roundi(length / STEP))
			var step_len := length / steps
			for s in steps:
				pos += Vector3(sin(heading), 0.0, -cos(heading)) * step_len
				pos.y += grade * step_len
				_add_sample(pos, heading, 0.0)
		else:
			var radius: float = piece[1]
			var angle := deg_to_rad(piece[2])
			var grade: float = piece[3]
			var arc_len := absf(angle) * radius
			var steps := maxi(2, roundi(arc_len / STEP))
			var step_len := arc_len / steps
			var turn := angle / steps
			for s in steps:
				var mid := heading + turn * 0.5
				pos += Vector3(sin(mid), 0.0, -cos(mid)) * step_len
				pos.y += grade * step_len
				heading += turn
				_add_sample(pos, heading, turn)
	_distance.resize(_points.size())
	for i in range(1, _points.size()):
		_distance[i] = _distance[i - 1] + _points[i].distance_to(_points[i - 1])


func _add_sample(pos: Vector3, heading: float, turn: float) -> void:
	_points.append(pos)
	_headings.append(heading)
	_turns.append(turn)
	_distance.append(0.0)


# Point across the road at `offset` metres to the right of sample i, lifted by `dy`.
func _corner(i: int, offset: float, dy: float) -> Vector3:
	var h := _headings[i]
	var right := Vector3(cos(h), 0.0, sin(h))
	return _points[i] + right * offset + Vector3(0.0, dy, 0.0)


func _emit(st: SurfaceTool, faces: PackedVector3Array, collide: bool, color: Color,
		a: Vector3, b: Vector3, c: Vector3) -> void:
	for v in [a, b, c]:
		st.set_color(color)
		st.add_vertex(v)
	if collide:
		faces.append_array(PackedVector3Array([a, b, c]))


func _quad(st: SurfaceTool, faces: PackedVector3Array, collide: bool, color: Color,
		c0: Vector3, c1: Vector3, c2: Vector3, c3: Vector3) -> void:
	_emit(st, faces, collide, color, c0, c1, c2)
	_emit(st, faces, collide, color, c0, c2, c3)


# A horizontal band between two offsets, spanning samples i and i+1.
func _strip(st: SurfaceTool, faces: PackedVector3Array, collide: bool, color: Color,
		i: int, o0: float, d0: float, o1: float, d1: float) -> void:
	_quad(st, faces, collide, color,
		_corner(i, o0, d0), _corner(i, o1, d1), _corner(i + 1, o1, d1), _corner(i + 1, o0, d0))


# A vertical face at `offset`, from height `d0` to `d1` relative to the road.
func _wall(st: SurfaceTool, faces: PackedVector3Array, collide: bool, color: Color,
		i: int, offset: float, d0: float, d1: float) -> void:
	_quad(st, faces, collide, color,
		_corner(i, offset, d0), _corner(i, offset, d1), _corner(i + 1, offset, d1), _corner(i + 1, offset, d0))


func _build_road() -> void:
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var marks := SurfaceTool.new()
	marks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := _points.size() - 1
	for i in last:
		var turn := _turns[i]
		# Hairpins get a stone retaining wall on the outside; the guardrail stays on the inside.
		var outer := 0
		if turn > 0.0:
			outer = -1
		elif turn < 0.0:
			outer = 1

		_strip(road, faces, true, ASPHALT, i, -ROAD_HALF, 0.0, ROAD_HALF, 0.0)
		_strip(road, faces, true, GRASS, i, -ROAD_HALF - 0.6, -0.35, -ROAD_HALF, 0.0)
		_strip(road, faces, true, GRASS, i, ROAD_HALF, 0.0, ROAD_HALF + 0.6, -0.35)
		_strip(road, faces, true, GRASS_DARK, i, -ROAD_HALF - SHOULDER, -SHOULDER_DROP, -ROAD_HALF - 0.6, -0.35)
		_strip(road, faces, true, GRASS_DARK, i, ROAD_HALF + 0.6, -0.35, ROAD_HALF + SHOULDER, -SHOULDER_DROP)

		if outer != 0:
			var wall_offset := outer * (ROAD_HALF + WALL_OFFSET)
			_wall(road, faces, true, STONE, i, wall_offset, -0.35, WALL_TOP)

		# Guardrails on both edges, except where the stone wall already stands.
		for side in [-1, 1]:
			if side == outer and turn != 0.0:
				continue
			_wall(road, faces, false, STEEL, i, side * (ROAD_HALF + 0.5), -0.3, 0.6)

		# Edge lines and centre dashes sit just above the asphalt.
		# Contact darkening where the road meets the edges, walls and rails (baked AO stand-in).
		_strip(marks, faces, false, AO_DARK, i, -ROAD_HALF, 0.008, -ROAD_HALF + 0.5, 0.008)
		_strip(marks, faces, false, AO_DARK, i, ROAD_HALF - 0.5, 0.008, ROAD_HALF, 0.008)
		if outer != 0:
			var foot := outer * (ROAD_HALF + WALL_OFFSET)
			_strip(marks, faces, false, AO_DARK, i, foot - 0.5 * outer, -0.34, foot + 0.5 * outer, -0.34)
		_strip(marks, faces, false, LINE, i, -ROAD_HALF + 0.2, 0.012, -ROAD_HALF + 0.45, 0.012)
		_strip(marks, faces, false, LINE, i, ROAD_HALF - 0.45, 0.012, ROAD_HALF - 0.2, 0.012)
		if fmod(_distance[i], 9.0) < 4.5:
			_strip(marks, faces, false, LINE, i, -0.12, 0.012, 0.12, 0.012)

	# Start and finish bands across the road.
	for i in [0, 1, last - 1]:
		_strip(marks, faces, false, LINE, i, -ROAD_HALF, 0.013, ROAD_HALF, 0.013)

	var road_mesh := MeshInstance3D.new()
	road_mesh.name = "Road"
	road.generate_normals()
	road.set_material(_material(0.85))
	road_mesh.mesh = road.commit()
	add_child(road_mesh)

	_marks = MeshInstance3D.new()
	_marks.name = "Markings"
	marks.generate_normals()
	marks.set_material(_material(0.7))
	_marks.mesh = marks.commit()
	add_child(_marks)

	var body := StaticBody3D.new()
	body.name = "RoadCollision"
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


# A broad valley floor under the shoulders. The vehicle resets below y = -5.
func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000.0, 4000.0)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "ValleyFloor"
	floor_mesh.mesh = plane
	floor_mesh.position = Vector3(0.0, GROUND_Y, 0.0)
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = GROUND
	floor_material.roughness = 1.0
	_apply_grain(floor_material)
	floor_mesh.material_override = floor_material
	add_child(floor_mesh)

	var body := StaticBody3D.new()
	body.name = "ValleyCollision"
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000.0, 1.0, 4000.0)
	collision.shape = box
	collision.position = Vector3(0.0, GROUND_Y - 0.5, 0.0)
	body.add_child(collision)
	add_child(body)


func _build_environment() -> void:
	var sky := PanoramaSkyMaterial.new()
	sky.panorama = _panorama()
	var env := Environment.new()
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.76, 0.84, 1.0)
	env.ambient_light_energy = 0.56
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.78, 0.84)
	env.fog_density = 0.0035
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.758, -1.025, 0.0)
	sun.light_color = Color(1.0, 0.951, 0.868)
	sun.light_energy = 1.31
	sun.shadow_enabled = true
	sun.shadow_bias = 0.035
	sun.shadow_normal_bias = 0.7
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 42.0
	sun.shadow_blur = 2.5
	add_child(sun)


func _material(roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = roughness
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_apply_grain(material)
	return material


# Procedural noise for colour and a normal map for surface relief, projected triplanar.
func _apply_grain(material: StandardMaterial3D) -> void:
	if _grain == null:
		return
	material.albedo_texture = _grain
	material.uv1_triplanar = true
	material.uv1_scale = Vector3(0.12, 0.12, 0.12)
	material.normal_enabled = true
	material.normal_texture = _bump
	material.normal_scale = 0.6


func _noise_texture(seed: int, frequency: float, as_normal: bool) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = frequency
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 4
	var texture := NoiseTexture2D.new()
	texture.width = 512
	texture.height = 512
	texture.seamless = true
	texture.noise = noise
	texture.as_normal_map = as_normal
	texture.bump_strength = 4.0
	return texture


# Distance-based height of the shoulder: the road edge is at -0.35 and the slope bottom at -SHOULDER_DROP.
func _slope_dy(distance: float) -> float:
	var t := clampf((distance - (ROAD_HALF + 0.6)) / SHOULDER, 0.0, 1.0)
	return -0.35 - t * (SHOULDER_DROP - 0.35)


# Keeps a tree or rock away from any other part of the route.
func _clear(point: Vector3, index: int) -> bool:
	for j in _points.size():
		if absi(j - index) > 25 and point.distance_to(_points[j]) < ROAD_HALF + SHOULDER + 6.0:
			return false
	return true


func _build_scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4211
	var spruce: Array[Transform3D] = []
	var maple: Array[Transform3D] = []
	var rock: Array[Transform3D] = []
	var last := _points.size() - 1
	for i in range(0, last, 4):
		for side in [-1, 1]:
			if rng.randf() < 0.45:
				continue
			var offset: float = side * (ROAD_HALF + 9.5 + rng.randf() * 24.0)
			var base := _corner(i, offset, 0.0)
			base.y = GROUND_Y
			if not _clear(base, i):
				continue
			var s := rng.randf_range(0.8, 1.6)
			if rng.randf() < 0.14:
				maple.append(Transform3D(Basis().scaled(Vector3.ONE * s * 0.9), base + Vector3(0.0, 2.6 * s, 0.0)))
			else:
				spruce.append(Transform3D(Basis().scaled(Vector3.ONE * s), base + Vector3(0.0, 3.5 * s, 0.0)))
		if rng.randf() < 0.08:
			var side: int = 1 if rng.randf() < 0.5 else -1
			var offset: float = side * (ROAD_HALF + 7.0 + rng.randf() * 7.0)
			var point := _corner(i, offset, _slope_dy(absf(offset)))
			if _clear(point, i):
				var sx := rng.randf_range(1.5, 3.5)
				var sy := rng.randf_range(1.0, 2.0)
				rock.append(Transform3D(Basis().scaled(Vector3(sx, sy, sx * 0.8)), point + Vector3(0.0, sy * 0.2, 0.0)))

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.05
	trunk.bottom_radius = 1.8
	trunk.height = 7.0
	trunk.radial_segments = 7
	_multimesh("Spruce", trunk, _foliage(SPRUCE), spruce)

	var crown := SphereMesh.new()
	crown.radius = 1.6
	crown.height = 3.2
	_multimesh("MapleTrees", crown, _foliage(MAPLE), maple)

	var boulder := SphereMesh.new()
	boulder.radius = 1.0
	boulder.height = 2.0
	_multimesh("Boulders", boulder, _solid(ROCK), rock)


func _multimesh(node_name: String, mesh: Mesh, material: Material, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for k in transforms.size():
		mm.set_instance_transform(k, transforms[k])
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.material_override = material
	add_child(node)


# Torii gate, stone lanterns and a roadside marker at the first hairpin.
func _build_landmarks() -> void:
	var apex := 99
	var outer := -1.0 if _turns[apex] > 0.0 else 1.0
	var torii := _anchor(apex, outer * (ROAD_HALF + 4.0))
	torii.transform.basis = Basis(Vector3.UP, -_headings[apex])
	_part(torii, _cylinder(0.25, 9.0), TORII, Vector3(-2.2, 1.5, 0.0))
	_part(torii, _cylinder(0.25, 9.0), TORII, Vector3(2.2, 1.5, 0.0))
	_part(torii, _box(5.8, 0.42, 0.6), TORII, Vector3(0.0, 5.3, 0.0))
	_part(torii, _box(4.4, 0.32, 0.5), TORII, Vector3(0.0, 4.6, 0.0))

	for distance in [ROAD_HALF + 2.6, ROAD_HALF + 5.0]:
		var lantern := _anchor(apex, outer * distance)
		_part(lantern, _box(0.6, 0.5, 0.6), LANTERN, Vector3(0.0, 0.25, 0.0))
		_part(lantern, _box(0.3, 1.0, 0.3), LANTERN, Vector3(0.0, 1.0, 0.0))
		_part(lantern, _box(0.8, 0.25, 0.8), LANTERN, Vector3(0.0, 1.6, 0.0))

	var marker_index := 40
	var marker := _anchor(marker_index, ROAD_HALF + 1.3)
	marker.transform.basis = Basis(Vector3.UP, -_headings[marker_index])
	_part(marker, _cylinder(0.08, 1.6), WOOD, Vector3(0.0, 0.8, 0.0))
	_part(marker, _box(0.5, 0.6, 0.05), SIGN, Vector3(0.0, 1.45, 0.0))


# A node placed on the shoulder at `offset` metres from sample `index`, on the slope.
func _anchor(index: int, offset: float) -> Node3D:
	var node := Node3D.new()
	node.transform.origin = _corner(index, offset, _slope_dy(absf(offset)))
	add_child(node)
	return node


func _part(parent: Node3D, mesh: Mesh, color: Color, at: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _solid(color)
	node.position = at
	parent.add_child(node)


func _solid(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.8
	return material


# Leaves and needles glow a little when the sun shines through them.
func _foliage(color: Color) -> StandardMaterial3D:
	var material := _solid(color)
	material.backlight_enabled = true
	material.backlight = Color(0.55, 0.62, 0.2)
	material.subsurf_scatter_enabled = true
	material.subsurf_scatter_strength = 0.4
	return material


func _box(x: float, y: float, z: float) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(x, y, z)
	return mesh


func _cylinder(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	return mesh


# Overcast panorama built from noise: cold sky, drifting cloud layer and a grey valley floor.
# It stands in for an HDRI, since no licensed HDRI can be downloaded in this project.
func _panorama() -> ImageTexture:
	var width := 512
	var height := 256
	var clouds := FastNoiseLite.new()
	clouds.seed = 77
	clouds.frequency = 0.9
	clouds.fractal_octaves = 5
	var top := Color(0.36, 0.46, 0.62)
	var horizon := Color(0.78, 0.82, 0.86)
	var ground := Color(0.42, 0.44, 0.40)
	var image := Image.create(width, height, false, Image.FORMAT_RGB8)
	for y in height:
		var v := float(y) / height
		for x in width:
			var lon := TAU * float(x) / width
			var lat := (0.5 - v) * PI
			var sky: Color
			if v < 0.5:
				sky = top.lerp(horizon, clampf(v / 0.5, 0.0, 1.0))
				var direction := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
				var cloud := clouds.get_noise_3dv(direction * 2.0)
				sky = sky.lerp(Color(0.95, 0.96, 0.98), clampf(cloud * 0.5, 0.0, 0.5))
			else:
				sky = horizon.lerp(ground, clampf((v - 0.5) / 0.5, 0.0, 1.0))
			image.set_pixel(x, y, sky)
	return ImageTexture.create_from_image(image)


# Cold haze lying in the valley and light scattering near the horizon: a stand-in for volumetric light,
# which the Compatibility renderer does not provide.
func _build_haze() -> void:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.0)])
	var fill := GradientTexture2D.new()
	fill.gradient = gradient
	fill.fill = GradientTexture2D.FILL_RADIAL
	fill.fill_from = Vector2(0.5, 0.5)
	fill.fill_to = Vector2(0.5, 0.0)
	var material := StandardMaterial3D.new()
	material.albedo_texture = fill
	material.albedo_color = Color(1.0, 0.95, 0.85, 1.0)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = false
	for k in 4:
		var plane := PlaneMesh.new()
		plane.size = Vector2(260.0, 120.0)
		var haze := MeshInstance3D.new()
		haze.name = "LightHaze" + str(k)
		haze.mesh = plane
		haze.material_override = material
		haze.position = Vector3(-60.0 + 45.0 * k, 16.0 + 3.0 * k, -80.0 + 20.0 * k)
		haze.rotation = Vector3(-PI * 0.5, 0.0, 0.0) if k % 2 == 0 else Vector3(-PI * 0.42, 0.3, 0.0)
		haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(haze)
