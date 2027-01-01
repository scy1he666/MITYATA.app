extends RefCounted

var _posts: Array[Transform3D] = []
var _caps: Array[Transform3D] = []
var _bands: Array[Transform3D] = []
var _rails: Array[Transform3D] = []
var _rail_snow: Array[Transform3D] = []
var _arrows: Array[Transform3D] = []
var _backing: Array[Transform3D] = []

static func batch(parent: Node3D, mesh: Mesh, poses: Array, shadows := false) -> MultiMeshInstance3D:
	var data := MultiMesh.new()
	data.transform_format = MultiMesh.TRANSFORM_3D
	data.mesh = mesh
	data.instance_count = poses.size()
	for i in poses.size():
		data.set_instance_transform(i,poses[i])
	var visual := MultiMeshInstance3D.new()
	visual.multimesh = data
	if not shadows:
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(visual)
	return visual

func _boxes(parent: Node3D, transforms: Array, tint: String, metal := false) -> void:
	if transforms.is_empty():
		return
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint)
	mat.metallic = 0.54 if metal else 0.0
	mat.roughness = 0.47 if metal else 0.82
	box.material = mat
	batch(parent,box,transforms,true)

func _piece(pos: Vector3, basis: Basis, size: Vector3) -> Transform3D:
	return Transform3D(basis * Basis.from_scale(size),pos)

func build(map: Node3D, draw: bool) -> Node3D:
	var markers := Node3D.new()
	markers.name = "Delineators"
	map.add_child(markers)
	var barrier := StaticBody3D.new()
	barrier.name = "Guardrails"
	map.add_child(barrier)
	var last := -20.0
	var last_arrow := -20.0
	for i in range(1,map.centerline.size()-1):
		var s: float = map.metres[i]
		var side: Vector3 = map.sides[i]
		var center: Vector3 = map.centerline[i]
		var forward := Vector3.UP.cross(side)
		var orientation := Basis(side,Vector3.UP,-forward)
		if s-last > 17.0:
			last = s
			for sign_x in [-1,1]:
				var foot: Vector3 = center+sign_x*side*6.86
				_posts.append(_piece(foot+Vector3.UP*0.71,orientation,Vector3(0.085,1.32,0.085)))
				_bands.append(_piece(foot+Vector3.UP*1.10,orientation,Vector3(0.09,0.19,0.09)))
				_caps.append(_piece(foot+Vector3.UP*1.31,orientation,Vector3(0.092,0.15,0.092)))
		# Protect the outside of tight bends only. The guardrail is the
		# collider, transparent barriers never extend above the steel beam.
		var a := maxi(i-5,0)
		var b := mini(i+5,map.centerline.size()-1)
		var curvature: float = (map.sides[b]-map.sides[a]).dot(forward)/(map.metres[b]-map.metres[a])
		if absf(curvature)<0.020:
			continue
		var outward := signf(curvature)
		var start := center+side*7.18*outward
		var stop: Vector3 = map.centerline[i+1]+map.sides[i+1]*7.18*outward
		var mid := (start+stop)*0.5
		var axis := Basis.looking_at(stop-start)
		var length := start.distance_to(stop)+0.035
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.15,0.44,length)
		col.shape = shape
		col.transform = Transform3D(axis,mid+Vector3.UP*0.60)
		barrier.add_child(col)
		_rails.append(_piece(col.position,axis,shape.size))
		_rails.append(_piece(col.position-side*0.076*outward,axis,Vector3(0.084,0.10,length)))
		_rail_snow.append(_piece(mid+Vector3.UP*0.835,axis,Vector3(0.195,0.065,length)))
		if i%2==0:
			_rails.append(_piece(start+Vector3.UP*0.41,axis,Vector3(0.13,0.82,0.13)))
		if s-last_arrow>15.0:
			last_arrow = s
			var base := center+side*7.75*outward
			var face := orientation.rotated(Vector3.UP,-outward*0.49)
			_rails.append(_piece(base+Vector3.UP*1.10,face,Vector3(0.095,2.1,0.095)))
			var plate := base+Vector3.UP*1.96
			_backing.append(_piece(plate,face,Vector3(1.15,0.91,0.07)))
			_rail_snow.append(_piece(plate+Vector3.UP*0.46,face,Vector3(1.19,0.055,0.12)))
			for direction in [-1,1]:
				for y in [-1,1]:
					var angle: float = y*outward*direction*0.685
					var p: Vector3 = plate + Vector3.UP*y*0.153 + face.z*0.04*direction
					_arrows.append(_piece(p,face*Basis(Vector3.BACK,angle),Vector3(0.617,0.18,0.026)))
	if draw:
		_boxes(markers,_posts,"edf2fc")
		_boxes(markers,_bands,"202638")
		_boxes(markers,_caps,"ff3313")
		_boxes(barrier,_rails,"777f8a",true)
		_boxes(barrier,_rail_snow,"ebf4ff")
		_boxes(barrier,_backing,"ffab12")
		_boxes(barrier,_arrows,"141d27")
	return markers
