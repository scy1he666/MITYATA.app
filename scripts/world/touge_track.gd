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

const ASPHALT := Color("3b3e44")
const LINE := Color("e9e9e4")
const GRASS := Color("7d7b4c")
const GRASS_DARK := Color("5d6139")
const STONE := Color("6f6a60")
const STEEL := Color("9aa3ab")
const GROUND := Color("6c6a45")

var _points: Array[Vector3] = []
var _headings := PackedFloat32Array()
var _turns := PackedFloat32Array()
var _distance := PackedFloat32Array()
var _marks: MeshInstance3D
var _surface := 0
var _bumps := false


func _ready() -> void:
	_sample_route()
	_build_road()
	_build_ground()
	if DisplayServer.get_name() == "headless":
		return
	add_child(ALPINE_RIDGES.build())
	_build_environment()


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
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.36, 0.46, 0.62)
	sky.sky_horizon_color = Color(0.78, 0.82, 0.86)
	sky.ground_horizon_color = Color(0.55, 0.58, 0.52)
	sky.ground_bottom_color = Color(0.3, 0.32, 0.27)
	var env := Environment.new()
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.76, 0.84, 1.0)
	env.ambient_light_energy = 0.56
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
	add_child(sun)


func _material(roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = roughness
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
