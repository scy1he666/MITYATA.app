extends Node3D
## Winter Drift is self contained. The host can provide its own environment.
const Terrain = preload("terrain.gd")
const Forest = preload("forest.gd")
const Roadside = preload("roadside.gd")
const ROAD_Y := 0.08
const ROAD_WIDTH := 12.0
const SUBDIVISIONS := 28
const PROFILE := [6.0,6.32,6.68,7.02,7.32,7.68,8.05,8.48,9.1,10.1,11.4,12.8]
const RISE := [0.0,0.008,0.036,0.112,0.30,0.59,0.76,0.80,0.70,0.49,0.26,0.0]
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


@export var build_environment := true
@export var landscape_seed := 1286
var centerline: Array[Vector3] = []
var sides: Array[Vector3] = []
var metres := PackedFloat32Array()
var _road: ShaderMaterial
var _snow: ShaderMaterial
var _markers: Node3D

func _init() -> void:
	centerline = _sample_smooth_path(ROAD_POINTS,SUBDIVISIONS)
	var length := 0.0
	for i in centerline.size():
		var tangent := centerline[mini(i+1,centerline.size()-1)] - centerline[maxi(i-1,0)]
		sides.append(Vector3(-tangent.z,0,tangent.x).normalized())
		if i>0:
			length += centerline[i].distance_to(centerline[i-1])
		metres.append(length)

func _ready() -> void:
	var draw := DisplayServer.get_name() != "headless"
	if draw:
		if build_environment:
			_build_environment()
		_snow = ShaderMaterial.new()
		_snow.shader = preload("../materials/surface.gdshader")
		_snow.set_shader_parameter("powder",preload("../textures/snow_01_diff_1k.jpg"))
		_snow.set_shader_parameter("powder_n",preload("../textures/snow_01_nor_gl_1k.jpg"))
		_snow.set_shader_parameter("powder_r",preload("../textures/snow_01_rough_1k.jpg"))
		_snow.set_shader_parameter("gravel",preload("../textures/asphalt_snow_diff_1k.jpg"))
		_snow.set_shader_parameter("gravel_n",preload("../textures/asphalt_snow_nor_gl_1k.jpg"))
		_snow.set_shader_parameter("gravel_r",preload("../textures/asphalt_snow_rough_1k.jpg"))
		_road = _snow.duplicate()
		_road.set_shader_parameter("is_road",true)
		_road.set_shader_parameter("run_length",metres[-1])
	var terrain := Terrain.new(centerline)
	Terrain.attach(self,"Ground",terrain.ground_mesh(),_snow,true)
	_build_road(terrain)
	_markers = Roadside.new().build(self,draw)
	if draw:
		Forest.new().build(self,terrain,landscape_seed,_snow)

func start_pose() -> Transform3D:
	# Leave room for the chase camera and the rear axle before the first bend.
	var idx := 8
	return Transform3D(Basis.looking_at(centerline[idx+1]-centerline[idx-1]),centerline[idx]+Vector3.UP*ROAD_Y)

func outside(p: Vector3) -> bool:
	return maxf(absf(p.x),absf(p.z)) > Terrain.HALF-9.0

func _build_environment() -> void:
	var panorama := PanoramaSkyMaterial.new()
	panorama.panorama = preload("../textures/snow_field_2_2k.hdr")
	var env := Environment.new()
	env.sky = Sky.new()
	env.sky.sky_material = panorama
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 0.57
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.80,0.87,1.0)
	env.ambient_light_energy = 0.59
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.94
	env.fog_enabled = true
	env.fog_density = 0.0031
	env.fog_light_color = Color(0.63,0.72,0.84)
	env.fog_sky_affect = 0.1
	if ProjectSettings.get_setting("rendering/renderer/rendering_method") == "forward_plus":
		env.ssao_enabled = true
		env.ssao_radius = 1.55
		env.ssao_intensity = 1.5
		env.ssil_enabled = true
		env.ssil_intensity = 0.42
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0011
		env.volumetric_fog_albedo = Color(0.82,0.86,0.96)
		env.volumetric_fog_length = 135.0
		env.volumetric_fog_detail_spread = 2.0
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-26,-38,0)
	sun.light_color = Color(1.0,0.91,0.79)
	sun.light_energy = 1.10
	sun.light_angular_distance = 0.75
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.shadow_normal_bias = 0.7
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 68.0
	add_child(sun)
	# Continue the snow beyond the physical perimeter in elevated views.
	var horizon := PlaneMesh.new()
	horizon.size = Vector2(4600,4600)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("c4d2e0")
	horizon.material = mat
	var plain := MeshInstance3D.new()
	plain.mesh = horizon
	plain.position.y = -4.0
	plain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plain)

func _build_road(terrain: Terrain) -> void:
	var road := PackedVector3Array()
	var uv := PackedVector2Array()
	for i in centerline.size():
		for x in [-ROAD_WIDTH*0.5, ROAD_WIDTH*0.5]:
			var p: Vector3 = centerline[i]+sides[i]*x
			p.y = ROAD_Y
			road.append(p)
			uv.append(Vector2(x,metres[i]))
	Terrain.attach(self,"Road",Terrain.grid(road,2,uv),_road,false)
	var noise := FastNoiseLite.new()
	noise.seed = landscape_seed
	noise.frequency = 0.115
	noise.fractal_octaves = 3
	# Both ribbons follow the exact bit pattern of the edge vertex. Columns
	# run left to right on BOTH sides to preserve upward physics normals.
	for side in 2:
		var bank := PackedVector3Array()
		var sign_x := float(side*2-1)
		for i in centerline.size():
			var s := metres[i]
			var taper := smoothstep(0.0,7.0,minf(s,metres[-1]-s))
			var surge := noise.get_noise_2d(s,sign_x*71)
			var width := 1.0+0.29*noise.get_noise_2d(s,sign_x*26)
			for column in PROFILE.size():
				var j := column if side==1 else PROFILE.size()-1-column
				if j==0:
					bank.append(road[i*2+side])
					continue
				var offset: float = 6.0+(PROFILE[j]-6.0)*width
				var p := centerline[i]+sides[i]*sign_x*offset
				var ripple := noise.get_noise_2d(p.x*3.1,p.z*3.1)
				var h: float = RISE[j]*(1.1+surge*0.66+ripple*0.27)
				p.y = ROAD_Y + h*taper
				if j == PROFILE.size()-1:
					p.y = terrain.elevation(p)-0.075
				bank.append(p)
		Terrain.attach(self,"Bank%d"%side,Terrain.grid(bank,PROFILE.size()),_snow,true)
	# Snow aprons close the ends of the open route without a vertical step.
	for end in [0,centerline.size()-1]:
		var cap := PackedVector3Array()
		for row in range(5):
			var d := float(row-4 if end==0 else row)
			for x in [-6.0,6.0]:
				var p: Vector3 = centerline[end]+sides[end]*x+Vector3.UP.cross(sides[end])*d
				p.y = ROAD_Y-0.045*absf(d)
				cap.append(p)
		Terrain.attach(self,"Runout%d"%end,Terrain.grid(cap,2),_snow,true)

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


func set_vehicle_pose(pose: Transform3D) -> void:
	if not _road:
		return
	var back := Vector2(pose.basis.z.x,pose.basis.z.z).normalized()
	for mat in [_road,_snow]:
		mat.set_shader_parameter("car_center",pose.origin)
		mat.set_shader_parameter("car_back",back)

func set_surface(index: int) -> void:
	if _road:
		_road.set_shader_parameter("surface_id",index)

func set_markings(enabled: bool) -> void:
	if _markers:
		_markers.visible = enabled

func set_bumps(_enabled: bool) -> void:
	# Test pad only, the racing surface stays level on Winter Drift.
	pass
