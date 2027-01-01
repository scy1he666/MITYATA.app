extends RefCounted

const Props = preload("roadside.gd")
const CELL := 54.0
const SPECIES := 4
var rng := RandomNumberGenerator.new()
var foliage := ShaderMaterial.new()

func build(map: Node3D, ground, seed_value: int, snow: Material) -> void:
	rng.seed = seed_value
	foliage.shader = preload("../materials/trees.gdshader")
	foliage.set_shader_parameter("spray",preload("../textures/spray.png"))
	foliage.set_shader_parameter("detail",preload("../textures/asphalt_snow_rough_1k.jpg"))
	var close := []
	var distant := []
	for kind in SPECIES:
		close.append(_tree(kind,false))
		distant.append(_tree(kind,true))
	var cluster := FastNoiseLite.new()
	cluster.seed = seed_value
	cluster.frequency = 0.029
	var tiles := {}
	var root_snow := []
	var shrubs := []
	var stones := []
	var logs := []
	var occupied := {}
	var trunks := StaticBody3D.new()
	trunks.name = "Trunks"
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.19
	trunk.height = 3.8
	map.add_child(trunks)
	# Keep occasional glades. Thin the inside of bends for sight distance.
	for n in 9300:
		var p := Vector3(rng.randf_range(-306,306),0,rng.randf_range(-306,306))
		var d: float = ground.clearance(p)
		var density := cluster.get_noise_2d(p.x,p.z)
		if d<13.7 or density < -0.51 or rng.randf()>0.80+density*0.52:
			continue
		var cell := Vector2i(floori(p.x/3.6),floori(p.z/3.6))
		if occupied.has(cell):
			continue
		occupied[cell] = true
		p.y = ground.elevation(p)-0.1
		var kind := rng.randi_range(0,SPECIES-1)
		var h := rng.randf_range(0.7,1.42)
		if d < 19.0:
			h *= 0.83
			var shape := CollisionShape3D.new()
			shape.shape = trunk
			shape.position = p+Vector3.UP*1.9
			trunks.add_child(shape)
		var w := h*rng.randf_range(0.76,1.27)
		var rot := Basis(Vector3.UP,rng.randf_range(0,TAU)).rotated(Vector3.RIGHT,rng.randf_range(-0.049,0.049))
		var id := Vector3i(floori(p.x/CELL),kind,floori(p.z/CELL))
		if not tiles.has(id):
			tiles[id] = []
		tiles[id].append(Transform3D(rot*Basis.from_scale(Vector3(w,h,w)),p))
		if d < 27.0:
			root_snow.append(Transform3D(Basis.from_scale(Vector3(w*1.54,h*0.59,w*1.27)),p))
			if rng.randf()<0.45:
				logs.append(Transform3D(rot,p))
	for key in tiles:
		var poses: Array = tiles[key]
		var near := Props.batch(map,close[key.y],poses,true)
		var far := Props.batch(map,distant[key.y],poses)
		near.visibility_range_end = 99
		far.visibility_range_begin = 99
		far.visibility_range_end = 282
		# Identical bounds keep both LOD decisions on the same frame.
		var bounds := AABB(Vector3(key.x*CELL-6,-3,key.z*CELL-6),Vector3(CELL+12,39,CELL+12))
		near.custom_aabb = bounds
		far.custom_aabb = bounds
	for n in 1100:
		var i := rng.randi_range(0,map.centerline.size()-1)
		var offset := rng.randf_range(9.8,24.0)*(-1 if n%2 else 1)
		var p: Vector3 = map.centerline[i] + map.sides[i]*offset
		p.y = ground.elevation(p)
		var s := rng.randf_range(0.38,1.3)
		var basis := Basis(Vector3.UP,rng.randf_range(0,TAU))
		if n%5==1:
			stones.append(Transform3D(basis * Basis.from_scale(Vector3(s,s*0.8,s*0.86)),p))
		elif n%3==0:
			root_snow.append(Transform3D(basis * Basis.from_scale(Vector3(2.4*s,0.91*s,1.71*s)),p))
		else:
			if n%17==0:
				s *= 2.45
			shrubs.append(Transform3D(basis.scaled(Vector3.ONE*s),p))
	Props.batch(map,_boulder(true,snow),root_snow)
	Props.batch(map,_boulder(false,snow),stones,true)
	Props.batch(map,_brush(false),shrubs,true)
	Props.batch(map,_brush(true),logs)

func _tree(kind: int, low: bool) -> ArrayMesh:
	# Open pine, young fir, tall spruce and dense mature fir.
	var height: float = [15.8,5.9,14.4,10.3][kind]
	var width: float = [2.65,1.46,2.38,2.84][kind]
	var crown: float = [0.37,0.075,0.105,0.17][kind]
	var layers: int = [11,8,15,12][kind]
	var local := RandomNumberGenerator.new()
	local.seed = 187+kind*38
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(foliage)
	_twig(st,Vector3.ZERO,Vector3.UP*height,height*0.014,Color.BLUE,6)
	for i in layers:
		var t := float(i)/layers
		var base := (crown+(1-crown)*t)*height
		var radius := width*pow(1.0-t,0.68 if kind!=0 else 0.45)
		var count := 8 if kind!=1 else 6
		for j in count:
			var angle := TAU*j/count+i*2.39+local.randf_range(-0.22,0.22)
			var direction := Vector3(cos(angle),0,sin(angle))
			var lateral := Vector3.UP.cross(direction)
			var r := radius*local.randf_range(0.7,1.21)
			var start := Vector3.UP*(base+local.randf_range(-0.20,0.20))
			var drop := local.randf_range(0.14,0.62)-t*0.48
			if kind==0:
				drop -= 0.18
			var end := start + (direction-Vector3.UP*drop)*r
			var shade := local.randf_range(0.57,0.94)
			var coverage := local.randf_range(0.58,1.25)
			if low and j%2:
				continue
			# Fold a textured spray along the branch spine so the snow ridge
			# has a real underside even when seen from the driver's seat.
			var span := r*(0.88 if low else 0.61)
			var tip := end+Vector3.UP*0.18
			var bend := local.randf_range(-0.19,0.19)
			for side in [-1,1]:
				var wing: Vector3 = lateral*side*span - Vector3.UP*span*(0.59+side*bend)
				var normal: Vector3 = (Vector3.UP+side*lateral*0.56+direction*(0.24+drop)).normalized()
				var tint := Color(coverage,shade,0)
				var dark := Color(coverage*0.76,shade*0.67,0)
				var v := 0.0 if side==-1 else 1.0
				_vertex(st,start,normal,Vector2(0,0.5),dark)
				_vertex(st,tip,normal,Vector2(1,0.5),tint)
				_vertex(st,start+wing,normal,Vector2(0,v),dark)
				_vertex(st,start+wing,normal,Vector2(0,v),dark)
				_vertex(st,tip,normal,Vector2(1,0.5),tint)
				_vertex(st,tip+wing*0.67+Vector3.DOWN*span*0.22,normal,Vector2(1,v),tint)
	return st.commit()

func _vertex(st: SurfaceTool,p: Vector3,n: Vector3,uv: Vector2,c: Color) -> void:
	st.set_normal(n)
	st.set_color(c)
	st.set_uv(uv)
	st.add_vertex(p)

func _twig(st: SurfaceTool,a: Vector3,b: Vector3,r: float,c: Color,segments:=3) -> void:
	var axis := (b-a).normalized()
	var x := axis.cross(Vector3.BACK if absf(axis.z)<0.98 else Vector3.RIGHT).normalized()
	for i in segments:
		var u := x.rotated(axis,TAU*i/segments)
		var v := x.rotated(axis,TAU*(i+1)/segments)
		_vertex(st,a+u*r,u,Vector2.ZERO,c)
		_vertex(st,b+u*r*0.06,u,Vector2.ONE,c)
		_vertex(st,a+v*r,v,Vector2.ZERO,c)
		_vertex(st,a+v*r,v,Vector2.ZERO,c)
		_vertex(st,b+u*r*0.06,u,Vector2.ONE,c)
		_vertex(st,b+v*r*0.06,v,Vector2.ONE,c)

func _brush(fallen: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	for i in (4 if fallen else 11):
		var dir := Vector3.RIGHT.rotated(Vector3.UP,rng.randf_range(0,TAU))
		var tip := dir*rng.randf_range(0.25,0.85)+Vector3.UP*rng.randf_range(0.5,1.51)
		if fallen:
			tip = dir*rng.randf_range(0.8,2.4)+Vector3.UP*0.18
		var bark := Color("584941")
		_twig(st,Vector3.DOWN*0.06,tip,0.105 if fallen else 0.033,bark)
		for j in 3:
			var base := tip*(0.35+0.19*j)
			var end := base + dir.rotated(Vector3.UP,j*2.0)*0.27+Vector3.UP*(0.02 if fallen else 0.28)
			_twig(st,base,end,0.017,bark)
			_twig(st,base+Vector3.UP*0.012,end,0.011,Color("d4e5f2"))
	return st.commit()

func _boulder(drift: bool, snow: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var rings := []
	for i in 6:
		var row := []
		var t := float(i)/5.0
		for j in 10:
			var a := TAU*j/10.0
			var r := cos(t*PI*0.5)*rng.randf_range(0.83,1.15)
			var y := (1-t)*(1-t) if drift else 1.0-sin(t*PI*0.5)
			row.append(Vector3(r*cos(a)+t*0.09,0.93-y+0.08*sin(a*3)*(1-t),r*sin(a)))
		rings.append(row)
	for i in 5:
		for j in 10:
			for corner in [0,2,1,1,2,3]:
				var row: int = i+corner/2
				var p: Vector3 = rings[row][(j+corner%2)%10]
				var n := Vector3(p.x,0.38+p.y,p.z).normalized()
				var c := Color("dce9fa") if drift or row>2 else Color("4a4b50")
				_vertex(st,p,n,p.x * Vector2.RIGHT + p.z * Vector2.DOWN,c)
	st.index()
	st.generate_tangents()
	var mesh := st.commit()
	if drift:
		mesh.surface_set_material(0,snow)
	return mesh
