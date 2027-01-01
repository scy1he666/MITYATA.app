extends Node3D
## Procedural flat winter drift level. Godot 4.x.
## All road vertices are explicitly locked to y = ROAD_Y.

const ROAD_Y := 0.08
## Set to false when the host scene already provides lighting and environment.
@export var build_environment := true
const ROAD_WIDTH := 12.0
const TREE_COUNT := 1500
const WORLD_SIZE := 620.0
const ROAD_POINTS := [
    Vector3(-245, 0, 170), Vector3(-205, 0, 130), Vector3(-160, 0, 105),
    Vector3(-115, 0, 120), Vector3(-75, 0, 165), Vector3(-35, 0, 185),
    Vector3(10, 0, 165), Vector3(45, 0, 120), Vector3(55, 0, 75),
    Vector3(35, 0, 35), Vector3(-5, 0, 5), Vector3(-45, 0, -25),
    Vector3(-55, 0, -70), Vector3(-35, 0, -110), Vector3(5, 0, -135),
    Vector3(55, 0, -125), Vector3(95, 0, -90), Vector3(125, 0, -45),
    Vector3(165, 0, -25), Vector3(205, 0, -45), Vector3(235, 0, -85),
    Vector3(250, 0, -130), Vector3(230, 0, -175)
]

var rng := RandomNumberGenerator.new()
var centerline: Array[Vector3] = []

func _ready() -> void:
    rng.randomize()
    if build_environment:
        _build_environment()
    centerline = _sample_smooth_path(ROAD_POINTS, 14)
    _build_ground()
    _build_road()
    _build_road_details()
    _build_forest()
    _build_rocks_and_bushes()

func _build_environment() -> void:
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sky_mat := ProceduralSkyMaterial.new()
    sky_mat.sky_top_color = Color(0.30, 0.39, 0.48)
    sky_mat.sky_horizon_color = Color(0.72, 0.78, 0.82)
    sky_mat.ground_bottom_color = Color(0.25, 0.30, 0.33)
    sky_mat.ground_horizon_color = Color(0.68, 0.73, 0.77)
    sky.sky_material = sky_mat
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    env.ambient_light_energy = 0.75
    env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.tonemap_exposure = 1.0
    env.ssao_enabled = true
    env.ssao_radius = 2.0
    env.ssao_intensity = 1.35
    env.ssil_enabled = true
    env.volumetric_fog_enabled = true
    env.volumetric_fog_density = 0.018
    env.volumetric_fog_albedo = Color(0.78, 0.84, 0.9)
    env.volumetric_fog_length = 220.0
    env.volumetric_fog_detail_spread = 2.0

    var world := WorldEnvironment.new()
    world.environment = env
    add_child(world)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -28, 0)
    sun.light_color = Color(0.78, 0.85, 0.94)
    sun.light_energy = 0.8
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 180.0
    sun.directional_shadow_fade_start = 0.8
    add_child(sun)

func _build_ground() -> void:
    var ground := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(WORLD_SIZE, WORLD_SIZE)
    ground.mesh = plane
    ground.position = Vector3(0, -0.18, 0)
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.78, 0.83, 0.87)
    mat.roughness = 1.0
    ground.material_override = mat
    ground.name = "Ground"
    add_child(ground)
    ground.create_trimesh_collision()

func _build_road() -> void:
    var verts := PackedVector3Array()
    var normals := PackedVector3Array()
    var uvs := PackedVector2Array()
    var indices := PackedInt32Array()
    for i in range(centerline.size()):
        var p := centerline[i]
        var tangent: Vector3
        if i == 0:
            tangent = (centerline[1] - p).normalized()
        elif i == centerline.size() - 1:
            tangent = (p - centerline[i - 1]).normalized()
        else:
            tangent = (centerline[i + 1] - centerline[i - 1]).normalized()
        var side := Vector3(-tangent.z, 0, tangent.x).normalized()
        var left := p - side * ROAD_WIDTH * 0.5
        var right := p + side * ROAD_WIDTH * 0.5
        left.y = ROAD_Y
        right.y = ROAD_Y
        verts.append(left)
        verts.append(right)
        normals.append(Vector3.UP)
        normals.append(Vector3.UP)
        uvs.append(Vector2(0, float(i) / 8.0))
        uvs.append(Vector2(1, float(i) / 8.0))
        if i < centerline.size() - 1:
            var a := i * 2
            indices.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = verts
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var road := MeshInstance3D.new()
    road.mesh = mesh
    var road_mat := StandardMaterial3D.new()
    road_mat.albedo_color = Color(0.19, 0.23, 0.26)
    road_mat.roughness = 0.88
    road_mat.metallic = 0.03
    road_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    road.material_override = road_mat
    road.name = "Road"
    add_child(road)
    road.create_trimesh_collision()

    # Thin packed-snow shoulders, kept at the exact same elevation.
    _make_edge_strip(-1.0, Color(0.72, 0.78, 0.82))
    _make_edge_strip(1.0, Color(0.72, 0.78, 0.82))

func _make_edge_strip(side_sign: float, color: Color) -> void:
    var verts := PackedVector3Array()
    var inds := PackedInt32Array()
    for i in range(centerline.size()):
        var p := centerline[i]
        var tangent: Vector3 = (centerline[mini(i + 1, centerline.size() - 1)] - centerline[maxi(i - 1, 0)]).normalized()
        var side := Vector3(-tangent.z, 0, tangent.x).normalized() * side_sign
        var edge := p + side * (ROAD_WIDTH * 0.5 + 0.1)
        edge.y = ROAD_Y + 0.012
        var outer := edge + side * 0.45
        outer.y = ROAD_Y + 0.012
        verts.append(edge)
        verts.append(outer)
        if i < centerline.size() - 1:
            var a := i * 2
            inds.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = verts
    arrays[Mesh.ARRAY_INDEX] = inds
    var m := ArrayMesh.new()
    m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var mi := MeshInstance3D.new()
    mi.mesh = m
    var sm := StandardMaterial3D.new()
    sm.albedo_color = color
    sm.roughness = 1.0
    sm.cull_mode = BaseMaterial3D.CULL_DISABLED
    mi.material_override = sm
    add_child(mi)

func _build_road_details() -> void:
    # Paired, subtle dark tire traces following the road curvature.
    for offset in [-1.65, 1.65]:
        var verts := PackedVector3Array()
        var inds := PackedInt32Array()
        for i in range(centerline.size()):
            var p := centerline[i]
            var tangent: Vector3 = (centerline[mini(i + 1, centerline.size() - 1)] - centerline[maxi(i - 1, 0)]).normalized()
            var side := Vector3(-tangent.z, 0, tangent.x).normalized()
            var c: Vector3 = p + side * float(offset)
            c.y = ROAD_Y + 0.018
            var across := side * 0.12
            verts.append(c - across)
            verts.append(c + across)
            if i < centerline.size() - 1:
                var a := i * 2
                inds.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
        var arrays := []
        arrays.resize(Mesh.ARRAY_MAX)
        arrays[Mesh.ARRAY_VERTEX] = verts
        arrays[Mesh.ARRAY_INDEX] = inds
        var mesh := ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
        var trace := MeshInstance3D.new()
        trace.mesh = mesh
        var tm := StandardMaterial3D.new()
        tm.albedo_color = Color(0.105, 0.13, 0.15, 0.62)
        tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        tm.roughness = 1.0
        tm.cull_mode = BaseMaterial3D.CULL_DISABLED
        trace.material_override = tm
        add_child(trace)

func _build_forest() -> void:
    var tree_mesh := _make_pine_mesh()
    var trunk_mesh := CylinderMesh.new()
    trunk_mesh.top_radius = 0.18
    trunk_mesh.bottom_radius = 0.28
    trunk_mesh.height = 3.2
    var bark := StandardMaterial3D.new()
    bark.albedo_color = Color(0.20, 0.16, 0.13)
    bark.roughness = 1.0
    var snow_pine := StandardMaterial3D.new()
    snow_pine.albedo_color = Color(0.72, 0.80, 0.84)
    snow_pine.roughness = 0.92
    snow_pine.metallic = 0.0

    var canopy_mm := MultiMesh.new()
    canopy_mm.transform_format = MultiMesh.TRANSFORM_3D
    canopy_mm.mesh = tree_mesh
    var trunk_mm := MultiMesh.new()
    trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
    trunk_mm.mesh = trunk_mesh
    var positions: Array[Vector3] = []
    var scales: Array[float] = []
    var attempts := 0
    while positions.size() < TREE_COUNT and attempts < TREE_COUNT * 20:
        attempts += 1
        var x := rng.randf_range(-WORLD_SIZE * 0.48, WORLD_SIZE * 0.48)
        var z := rng.randf_range(-WORLD_SIZE * 0.48, WORLD_SIZE * 0.48)
        var pos := Vector3(x, 0, z)
        if _distance_to_road(pos) < ROAD_WIDTH * 0.5 + rng.randf_range(5.5, 11.0):
            continue
        positions.append(pos)
        scales.append(rng.randf_range(0.78, 1.55))

    canopy_mm.instance_count = positions.size()
    trunk_mm.instance_count = positions.size()
    for i in range(positions.size()):
        var p := positions[i]
        var s := scales[i]
        var yaw := rng.randf_range(0.0, TAU)
        canopy_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), p + Vector3(0, 3.3 * s, 0)))
        trunk_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), p + Vector3(0, 1.6 * s, 0)))
    var canopy := MultiMeshInstance3D.new()
    canopy.multimesh = canopy_mm
    canopy.material_override = snow_pine
    add_child(canopy)
    var trunks := MultiMeshInstance3D.new()
    trunks.multimesh = trunk_mm
    trunks.material_override = bark
    add_child(trunks)

func _make_pine_mesh() -> Mesh:
    # Three overlapping conical bough tiers create a readable snow-laden spruce silhouette.
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.13, 0.25, 0.23)
    mat.roughness = 0.95
    for tier in range(3):
        var y0 := float(tier) * 1.65
        var h := 3.5 - float(tier) * 0.35
        var radius := 2.05 - float(tier) * 0.42
        var segments := 9
        for j in range(segments):
            var a0 := TAU * float(j) / segments
            var a1 := TAU * float(j + 1) / segments
            var p0 := Vector3(cos(a0) * radius, y0, sin(a0) * radius)
            var p1 := Vector3(cos(a1) * radius, y0, sin(a1) * radius)
            var tip := Vector3(0, y0 + h, 0)
            st.set_color(Color(0.78, 0.85, 0.88))
            st.add_vertex(p0)
            st.add_vertex(p1)
            st.add_vertex(tip)
    st.generate_normals()
    var mesh := st.commit()
    return mesh

func _build_rocks_and_bushes() -> void:
    var rock_mat := StandardMaterial3D.new()
    rock_mat.albedo_color = Color(0.38, 0.43, 0.46)
    rock_mat.roughness = 1.0
    var snow_mat := StandardMaterial3D.new()
    snow_mat.albedo_color = Color(0.86, 0.90, 0.93)
    snow_mat.roughness = 1.0
    for i in range(190):
        var p := Vector3(rng.randf_range(-WORLD_SIZE * 0.46, WORLD_SIZE * 0.46), 0, rng.randf_range(-WORLD_SIZE * 0.46, WORLD_SIZE * 0.46))
        if _distance_to_road(p) < ROAD_WIDTH * 0.5 + 5.0:
            continue
        var rock := MeshInstance3D.new()
        var sphere := SphereMesh.new()
        sphere.radius = rng.randf_range(0.35, 1.25)
        sphere.height = sphere.radius * rng.randf_range(1.0, 1.5)
        rock.mesh = sphere
        rock.position = p + Vector3(0, sphere.radius * 0.42, 0)
        rock.scale = Vector3(1.3, 0.65, 1.0)
        rock.material_override = rock_mat if i % 3 == 0 else snow_mat
        add_child(rock)

func _sample_smooth_path(points: Array, subdivisions: int) -> Array[Vector3]:
    var result: Array[Vector3] = []
    for i in range(points.size() - 1):
        var p0: Vector3 = points[maxi(i - 1, 0)]
        var p1: Vector3 = points[i]
        var p2: Vector3 = points[i + 1]
        var p3: Vector3 = points[mini(i + 2, points.size() - 1)]
        for j in range(subdivisions):
            var t := float(j) / float(subdivisions)
            var t2 := t * t
            var t3 := t2 * t
            var p := 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0*p0 - 5.0*p1 + 4.0*p2 - p3) * t2 + (-p0 + 3.0*p1 - 3.0*p2 + p3) * t3)
            p.y = 0.0
            result.append(p)
    result.append(points[points.size() - 1])
    return result

func _distance_to_road(pos: Vector3) -> float:
    var best := INF
    for i in range(centerline.size() - 1):
        var a := centerline[i]
        var b := centerline[i + 1]
        var ab := b - a
        var len_sq: float = maxf(ab.length_squared(), 0.001)
        var t: float = clampf((pos - a).dot(ab) / len_sq, 0.0, 1.0)
        best = minf(best, pos.distance_to(a + ab * t))
    return best


# --- Interface expected by the game (same calls as test_ground.tscn) ---
# The winter map has no surfaces, markings or bumps; these calls are accepted and ignored.
func set_vehicle_pose(_pose: Transform3D) -> void:
    pass


func set_surface(_index: int) -> void:
    pass


func set_markings(_enabled: bool) -> void:
    pass


func set_bumps(_enabled: bool) -> void:
    pass
