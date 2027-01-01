extends Node3D

# Drift stage inside a dense forest: clean tarmac with only a light dusting of
# snow on the road, tall snowbanks on both shoulders and pine forest around it. The centreline is built from
# straights and constant-radius arcs; the road, snowbanks, forest and collision
# are all laid out from the same samples. Trees are instanced with MultiMesh and
# split into near/far groups, and the distant forest ring gets a cheap impostor
# material through LOD visibility.

const ROAD_HALF := 4.2
const SHOULDER := 2.2
const BANK_INNER := ROAD_HALF + 0.55
const BANK_OUTER := ROAD_HALF + 3.4
const BANK_HEIGHT := 1.9
const STEP := 1.0
const START := Vector3(0.0, 0.0, 12.0)
const GROUND_Y := -1.6

# Straights are ["line", length, grade]; arcs are ["arc", radius, degrees, grade].
# The whole stage is flat: every grade is 0.0. Only horizontal curvature is used.
# Positive degrees turn toward the right-hand side of travel.
const PIECES := [
	["line", 60.0, 0.0],
	["arc", 40.0, 90.0, 0.0],            # open right sweeper
	["line", 60.0, 0.0],
	["arc", 35.0, -110.0, 0.0],         # left drift corner
	["line", 70.0, 0.0],
	["arc", 40.0, 90.0, 0.0],          # right sweeper
	["line", 80.0, 0.0],
	["arc", 30.0, -160.0, 0.0],          # left hairpin
	["line", 70.0, 0.0],
	["arc", 35.0, 70.0, 0.0],            # right corner
	["line", 90.0, 0.0],
	["arc", 40.0, 110.0, 0.0],          # final right sweeper
	["line", 60.0, 0.0],
]

const NEAR_TREE_DIST := 130.0            # trees inside this radius keep full detail
const FOREST_RADIUS := 210.0             # dense forest band around the track
const TREE_COUNT := 900                  # total trees in the forest
const LOD_TREE_COUNT := 500              # additional far impostor trees

var _points: Array[Vector3] = []
var _headings := PackedFloat32Array()
var _turns := PackedFloat32Array()
var _distance := PackedFloat32Array()
var _surface := 0
var _grain: NoiseTexture2D
var _bump: NoiseTexture2D
var _snow_mat: ShaderMaterial
var _road_mat: ShaderMaterial
var _foliage_mat: ShaderMaterial
var _bark_mat: ShaderMaterial
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 20270101
	_sample_route()
	if DisplayServer.get_name() == "headless":
		return
	_grain = _noise_texture(31, 0.06, false)
	_bump = _noise_texture(47, 0.09, true)
	_build_materials()
	_build_road()
	_build_banks()
	_build_ground()
	_build_forest()
	_build_rocks_and_bushes()
	_build_snowfall()


# Shared ground interface used by main.gd.
func set_surface(index: int) -> void:
	_surface = clampi(index, 0, 3)


func set_markings(_enabled: bool) -> void:
	pass


func set_vehicle_pose(_pose: Transform3D) -> void:
	pass


func set_bumps(_enabled: bool) -> void:
	pass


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
		st.set_uv(Vector2(v.x, v.z) * 0.1)
		st.add_vertex(v)
	if collide:
		faces.append_array(PackedVector3Array([a, b, c]))


func _quad(st: SurfaceTool, faces: PackedVector3Array, collide: bool, color: Color,
		c0: Vector3, c1: Vector3, c2: Vector3, c3: Vector3) -> void:
	_emit(st, faces, collide, color, c0, c1, c2)
	_emit(st, faces, collide, color, c0, c2, c3)


# Road quad whose UV is (across, along) in metres, so the shader can tell the
# centre of the road from its edges on any curve.
func _road_quad(st: SurfaceTool, faces: PackedVector3Array, i: int,
		o0: float, d0: float, o1: float, d1: float) -> void:
	var c := [_corner(i, o0, d0), _corner(i, o1, d1), _corner(i + 1, o1, d1), _corner(i + 1, o0, d0)]
	var u := [Vector2(o0, _distance[i]), Vector2(o1, _distance[i]), Vector2(o1, _distance[i + 1]), Vector2(o0, _distance[i + 1])]
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_uv(u[k])
		st.add_vertex(c[k])
		faces.append(c[k])


func _strip(st: SurfaceTool, faces: PackedVector3Array, collide: bool, color: Color,
		i: int, o0: float, d0: float, o1: float, d1: float) -> void:
	_quad(st, faces, collide, color,
		_corner(i, o0, d0), _corner(i, o1, d1), _corner(i + 1, o1, d1), _corner(i + 1, o0, d0))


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


func _build_materials() -> void:
	var snow_shader := load("res://assets/materials/world/snow.gdshader") as Shader
	_snow_mat = ShaderMaterial.new()
	_snow_mat.shader = snow_shader
	_snow_mat.set_shader_parameter("grain", _grain)

	var road_shader := load("res://assets/materials/world/winter_road.gdshader") as Shader
	_road_mat = ShaderMaterial.new()
	_road_mat.shader = road_shader
	_road_mat.set_shader_parameter("grain", _grain)
	# Light dusting only: the tarmac stays mostly visible.
	_road_mat.set_shader_parameter("edge_snow", 0.2)
	_road_mat.set_shader_parameter("ice_amount", 0.1)

	var foliage_shader := load("res://assets/materials/world/foliage_snow.gdshader") as Shader
	_foliage_mat = ShaderMaterial.new()
	_foliage_mat.shader = foliage_shader
	_foliage_mat.set_shader_parameter("grain", _grain)

	var bark_shader := load("res://assets/materials/world/bark.gdshader") as Shader
	_bark_mat = ShaderMaterial.new()
	_bark_mat.shader = bark_shader
	_bark_mat.set_shader_parameter("grain", _grain)


# The asphalt ribbon. Vertex colour is unused by the road shader but kept for
# compatibility with the vertex pipeline; the collision uses the same faces.
func _build_road() -> void:
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var snow_col := Color(1, 1, 1)
	var last := _points.size() - 1
	for i in last:
		_road_quad(road, faces, i, -ROAD_HALF, 0.0, ROAD_HALF, 0.0)
		# Soft snow lip blending the asphalt into the banks.
		_road_quad(road, faces, i, -ROAD_HALF - 0.6, -0.06, -ROAD_HALF, 0.0)
		_road_quad(road, faces, i, ROAD_HALF, 0.0, ROAD_HALF + 0.6, -0.06)

	road.generate_normals()
	var mesh := road.commit()
	# UV: x = metres across the road, y = metres along the centreline (see winter_road.gdshader).
	var node := MeshInstance3D.new()
	node.name = "Road"
	node.mesh = mesh
	node.material_override = _road_mat
	add_child(node)

	var body := StaticBody3D.new()
	body.name = "RoadCollision"
	body.collision_layer = 1
	body.set_meta(&"surface_id", 0)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


# Big irregular snowbanks on both sides of the track: a rounded ridge with
# noise-driven lumps and soft edges.
func _build_banks() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var last := _points.size() - 1
	var col := Color(1, 1, 1)
	for i in last:
		for side in [-1, 1]:
			_bank_side(st, faces, col, i, side)
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.name = "SnowBanks"
	node.mesh = st.commit()
	node.material_override = _snow_mat
	add_child(node)

	# Simplified collision: a low wall along the bank crest stops the car from
	# leaving the corridor without costing a full concave mesh.
	var body := StaticBody3D.new()
	body.name = "BankCollision"
	body.collision_layer = 1
	body.set_meta(&"surface_id", 2)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)


func _bank_side(st: SurfaceTool, faces: PackedVector3Array, col: Color, i: int, side: int) -> void:
	# Cross-section of the bank: inner toe at road level, rounded crest, outer
	# slope falling into the forest floor. Lumps come from low-frequency noise.
	var lump := func(offset: float, h: float) -> float:
		return sin(_distance[i] * 0.21 + side * 2.0) * 0.16 \
			+ sin(_distance[i] * 0.083 + offset * 0.7) * 0.22
	var crest_h := BANK_HEIGHT + _rng.randf_range(-0.1, 0.1)
	var crest_offset := lerpf(BANK_INNER, BANK_OUTER, 0.45)
	var p0 := _corner(i, side * BANK_INNER, -0.02)
	var p1 := _corner(i, side * crest_offset, crest_h + lump.call(crest_offset, 1.0))
	var p2 := _corner(i, side * BANK_OUTER, 0.35 + lump.call(BANK_OUTER, 2.0) * 0.4)
	var p3 := _corner(i + 1, side * BANK_INNER, -0.02)
	var p4 := _corner(i + 1, side * crest_offset, crest_h + lump.call(crest_offset, 1.0))
	var p5 := _corner(i + 1, side * BANK_OUTER, 0.35 + lump.call(BANK_OUTER, 2.0) * 0.4)
	# Inner soft slope from the road edge up to the crest.
	_quad(st, faces, true, col, p0, p1, p4, p3)
	# Outer slope down to the ground.
	_quad(st, faces, true, col, p1, p2, p5, p4)


func _build_ground() -> void:
	# The terrain is built with SurfaceTool because PlaneMesh exposes no way to
	# rewrite its vertices after creation.
	var plane := PlaneMesh.new()
	plane.size = Vector2(2400.0, 2400.0)
	plane.subdivide_width = 96
	plane.subdivide_depth = 96
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var src := plane.get_mesh_arrays()
	var src_verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	# PlaneMesh stores triangles as an index list; rebuild them as vertices.
	var src_index: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	var lifted := PackedVector3Array()
	lifted.resize(src_verts.size())
	for k in src_verts.size():
		var v := src_verts[k]
		# Flat terrain: no elevation changes anywhere in this version.
		lifted[k] = v
	for k in range(0, src_index.size(), 3):
		for corner in 3:
			st.set_color(Color(1, 1, 1))
			st.set_uv(Vector2(lifted[src_index[k + corner]].x, lifted[src_index[k + corner]].z) * 0.1)
			st.add_vertex(lifted[src_index[k + corner]])
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.name = "SnowGround"
	node.mesh = st.commit()
	node.position = Vector3(0.0, GROUND_Y, 0.0)
	node.material_override = _snow_mat
	add_child(node)

	var body := StaticBody3D.new()
	body.name = "GroundCollision"
	body.collision_layer = 1
	body.set_meta(&"surface_id", 2)
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2400.0, 1.0, 2400.0)
	collision.shape = box
	collision.position = Vector3(0.0, GROUND_Y - 1.6, 0.0)
	body.add_child(collision)
	add_child(body)


# Distance from a world XZ point to the closest track sample.
func _distance_to_track(p: Vector2) -> float:
	var best := 1e9
	for i in range(0, _points.size(), 3):
		var d := Vector2(_points[i].x - p.x, _points[i].z - p.y).length()
		if d < best:
			best = d
	return best


# One conifer mesh: trunk cylinder plus stacked cone tiers. Vertex colour red
# channel carries the snow weight for the foliage shader.
func _conifer_mesh(tiers: int, snow_load: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk_h := 2.2
	var needle_col := Color(0.3, 0.0, 0.0)
	for tier in tiers:
		var t := float(tier) / float(tiers)
		var base_y := trunk_h + t * 7.4
		var radius := lerpf(2.3, 0.55, t)
		var cone_h := lerpf(2.6, 1.5, t)
		var segments := 8
		for s in segments:
			var a0 := TAU * s / segments
			var a1 := TAU * (s + 1) / segments
			var apex := Vector3(0.0, base_y + cone_h, 0.0)
			var b0 := Vector3(cos(a0) * radius, base_y, sin(a0) * radius)
			var b1 := Vector3(cos(a1) * radius, base_y, sin(a1) * radius)
			# Snow weight grows toward the top of each tier.
			var snow := clampf(snow_load * (0.55 + 0.45 * (1.0 - t)), 0.0, 1.0)
			needle_col.r = snow
			_tri(needle_col, st, b0, b1, apex)
	# Trunk cylinder.
	var segments := 7
	for s in segments:
		var a0 := TAU * s / segments
		var a1 := TAU * (s + 1) / segments
		var t0 := Vector3(cos(a0) * 0.22, 0.0, sin(a0) * 0.22)
		var t1 := Vector3(cos(a1) * 0.22, 0.0, sin(a1) * 0.22)
		var t2 := Vector3(t1.x, trunk_h + 0.6, t1.z)
		var t3 := Vector3(t0.x, trunk_h + 0.6, t0.z)
		_tri(Color(0.3, 0.3, 0.3), st, t0, t1, t2)
		_tri(Color(0.3, 0.3, 0.3), st, t0, t2, t3)
	st.generate_normals()
	return st.commit()


func _tri(color: Color, st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for v in [a, b, c]:
		st.set_color(color)
		st.set_uv(Vector2(v.x, v.z) * 0.1)
		st.add_vertex(v)


# Dense forest with MultiMesh, split into a near group (full detail) and a far
# group (cheap LOD). Trees never spawn on the track corridor.
func _build_forest() -> void:
	var near := _conifer_mesh(5, 0.9)
	var far := _conifer_mesh(3, 0.7)
	var near_transforms: Array[Transform3D] = []
	var far_transforms: Array[Transform3D] = []
	var attempts := 0
	var placed := 0
	while placed < TREE_COUNT + LOD_TREE_COUNT and attempts < TREE_COUNT * 30:
		attempts += 1
		var angle := _rng.randf() * TAU
		var radius := lerpf(16.0, FOREST_RADIUS, sqrt(_rng.randf()))
		var pos := Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		if _distance_to_track(Vector2(pos.x, pos.z)) < ROAD_HALF + 7.0:
			continue
		var d := _distance_to_track(Vector2(pos.x, pos.z))
		var ground_h := GROUND_Y + _ground_height_at(Vector2(pos.x, pos.z))
		pos.y = ground_h
		var scale := _rng.randf_range(0.75, 1.7)
		var transform := Transform3D(
			Basis().scaled(Vector3.ONE * scale).rotated(Vector3.UP, _rng.randf() * TAU),
			pos)
		if d < NEAR_TREE_DIST:
			near_transforms.append(transform)
		else:
			far_transforms.append(transform)
		placed += 1

	_multimesh("ForestNear", near, _foliage_mat, near_transforms)
	var far_node := _multimesh("ForestFar", far, _foliage_mat, far_transforms)
	if far_node:
		# Far trees render with a coarser mesh and a bias toward lower LODs.
		far_node.lod_bias = 0.6


func _ground_height_at(p: Vector2) -> float:
	# Terrain is flat in this version, so every point has the same height.
	return 0.0


func _multimesh(node_name: String, mesh: Mesh, material: Material,
		transforms: Array[Transform3D]) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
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
	return node


# Snow-covered rocks and bushes scattered near the track for foreground detail.
func _build_rocks_and_bushes() -> void:
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 1.0
	rock_mesh.height = 1.6
	rock_mesh.radial_segments = 7
	rock_mesh.rings = 4
	var bush_mesh := SphereMesh.new()
	bush_mesh.radius = 0.6
	bush_mesh.height = 0.9
	bush_mesh.radial_segments = 6
	bush_mesh.rings = 3

	var rocks: Array[Transform3D] = []
	var bushes: Array[Transform3D] = []
	var last := _points.size() - 1
	for i in range(0, last, 3):
		if _rng.randf() < 0.55:
			continue
		for side in [-1, 1]:
			if _rng.randf() < 0.5:
				continue
			var offset: float = side * (ROAD_HALF + 4.5 + _rng.randf() * 10.0)
			var pos := _corner(i, offset, GROUND_Y - _points[i].y + 0.1)
			if _rng.randf() < 0.4:
				var s := _rng.randf_range(0.5, 1.6)
				rocks.append(Transform3D(
					Basis().scaled(Vector3(s, s * 0.7, s * 0.8)).rotated(Vector3.UP, _rng.randf() * TAU),
					pos))
			else:
				var s := _rng.randf_range(0.6, 1.4)
				bushes.append(Transform3D(
					Basis().scaled(Vector3(s, s * 0.8, s)).rotated(Vector3.UP, _rng.randf() * TAU),
					pos + Vector3(0.0, 0.25 * s, 0.0)))
	_multimesh("Rocks", rock_mesh, _snow_mat, rocks)
	_multimesh("Bushes", bush_mesh, _foliage_mat, bushes)


# Falling snow that follows the camera so flakes are always around the player.
func _build_snowfall() -> void:
	var follow := Node3D.new()
	follow.name = "SnowfallFollower"
	follow.set_script(load("res://scripts/world/snowfall_follower.gd"))
	add_child(follow)

	var particles := GPUParticles3D.new()
	particles.name = "Snowfall"
	particles.amount = 2200
	particles.lifetime = 7.0
	particles.preprocess = 4.0
	particles.local_coords = false
	# Motion and emission live on the process material in Godot 4.0, not on GPUParticles3D.
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(45.0, 15.0, 45.0)
	pm.direction = Vector3(0.15, -1.0, 0.05)
	pm.spread = 12.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3(0.0, -0.35, 0.0)
	pm.damping_min = 0.2
	pm.damping_max = 0.5
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	particles.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.97, 1.0, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad.material = mat
	particles.draw_pass_1 = quad

	follow.add_child(particles)
