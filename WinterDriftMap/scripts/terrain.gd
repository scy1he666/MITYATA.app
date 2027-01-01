extends RefCounted
## Low hills never displace the road. Precompute distance once for the grid
## and reuse it to place trees instead of scanning the spline per tree.
const STEP := 3.2
const N := 201
const HALF := 320.0
var heights := PackedFloat32Array()
var clearances := PackedFloat32Array()

func _init(path: Array[Vector3]) -> void:
	clearances.resize(N*N)
	clearances.fill(10000.0)
	heights.resize(N*N)
	for p in path:
		var cx := roundi((p.x+HALF)/STEP)
		var cz := roundi((p.z+HALF)/STEP)
		for i in range(cx-8,cx+9):
			for j in range(cz-8,cz+9):
				var dx := i*STEP-HALF-p.x
				var dz := j*STEP-HALF-p.z
				var k := i*N+j
				clearances[k] = minf(clearances[k],dx*dx+dz*dz)
	var noise := FastNoiseLite.new()
	noise.seed = 306
	noise.frequency = 0.023
	noise.fractal_octaves = 3
	for i in N:
		for j in N:
			var k := i*N+j
			var x := i*STEP-HALF
			var z := j*STEP-HALF
			var d := sqrt(clearances[k])
			clearances[k] = d
			var relief := noise.get_noise_2d(x,z)
			var rim := smoothstep(287,320,maxf(absf(x),absf(z)))
			heights[k] = -0.035 + smoothstep(11,24,d)*(0.86+relief*1.14) + rim*(8.0+relief*4.0)

func clearance(p: Vector3) -> float:
	var i := roundi((p.x+HALF)/STEP)
	var j := roundi((p.z+HALF)/STEP)
	return clearances[i*N+j]

func elevation(p: Vector3) -> float:
	var u := clampf((p.x+HALF)/STEP,0,N-1.001)
	var v := clampf((p.z+HALF)/STEP,0,N-1.001)
	var k := int(u)*N+int(v)
	u -= floor(u)
	v -= floor(v)
	# Same diagonal as the triangles used for collisions.
	if u+v <= 1:
		return heights[k]*(1-u-v) + heights[k+N]*u + heights[k+1]*v
	return heights[k+N+1]*(u+v-1) + heights[k+1]*(1-u) + heights[k+N]*(1-v)

static func grid(points: PackedVector3Array, cols: int, uv := PackedVector2Array()) -> ArrayMesh:
	var normals := PackedVector3Array()
	var tangent := PackedFloat32Array()
	var indices := PackedInt32Array()
	var rows := points.size()/cols
	normals.resize(points.size())
	tangent.resize(points.size()*4)
	indices.resize((rows-1)*(cols-1)*6)
	for i in rows:
		for j in cols:
			var k := i*cols+j
			var along := points[mini(i+1,rows-1)*cols+j]-points[maxi(i-1,0)*cols+j]
			var across := points[i*cols+mini(j+1,cols-1)]-points[i*cols+maxi(j-1,0)]
			normals[k] = across.cross(along).normalized()
			var t := across.normalized() if not uv.is_empty() else along.normalized()
			tangent[k*4] = t.x
			tangent[k*4+1] = t.y
			tangent[k*4+2] = t.z
			tangent[k*4+3] = 1.0 if not uv.is_empty() else -1.0
			if i==rows-1 or j==cols-1:
				continue
			var b := 6*(i*(cols-1)+j)
			indices[b] = k
			indices[b+1] = k+cols
			indices[b+2] = k+1
			indices[b+3] = k+1
			indices[b+4] = k+cols
			indices[b+5] = k+cols+1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangent
	if not uv.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func ground_mesh() -> ArrayMesh:
	var points := PackedVector3Array()
	points.resize(N*N)
	for i in N:
		for j in N:
			points[i*N+j] = Vector3(i*STEP-HALF,heights[i*N+j],j*STEP-HALF)
	return grid(points,N)

static func attach(parent: Node3D, label: String, mesh: ArrayMesh, mat: Material, snow: bool) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	if snow:
		body.set_meta("surface_id",2)
	var collider := CollisionShape3D.new()
	collider.shape = mesh.create_trimesh_shape()
	body.add_child(collider)
	if DisplayServer.get_name() != "headless":
		var visual := MeshInstance3D.new()
		visual.mesh = mesh
		visual.material_override = mat
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(visual)
	parent.add_child(body)
	return body
