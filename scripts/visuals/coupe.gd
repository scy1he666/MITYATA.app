extends Node3D
## MITYATA S1. Bodywork and a shared wheel mesh are baked once at spawn.
## Coordinates are in metres, with the origin on the road and the nose on -Z.

const AXLE := 1.325
const ARCH := 0.385
const ARCH_SEGMENTS := 14
const ROUND_SEGMENTS := 28
const SIDES := [-1.0, 1.0]
const TAIL := Vector3.BACK
const NOSE := Vector3.FORWARD
enum Finish {
	PAINT, IVORY, TRIM, BLACK, RUBBER, ALLOY, STEEL, WINDOW, REFLECTION,
	TAIL_LENS, BRAKE, AMBER, LIGHT
}
# Longitudinal stations: distance, half beam, deck height.
const STATIONS := [
	Vector3(-2.135, 0.769, 0.644), Vector3(-2.010, 0.857, 0.702),
	Vector3(-1.765, 0.888, 0.779), Vector3(-1.515, 0.895, 0.834),
	Vector3(-1.325, 0.895, 0.851), Vector3(-1.110, 0.890, 0.834),
	Vector3(-0.895, 0.878, 0.817), Vector3(-0.785, 0.870, 0.815),
	Vector3(0.000, 0.870, 0.823), Vector3(0.895, 0.889, 0.850),
	Vector3(1.325, 0.904, 0.876), Vector3(1.760, 0.905, 0.878),
	Vector3(1.960, 0.896, 0.878), Vector3(2.135, 0.820, 0.857)
]

var _finishes: Dictionary = {}
var _vertices: Dictionary = {}
var _normals: Dictionary = {}
var _wheels: Array[Node3D] = []
var _braking := false


func _ready() -> void:
	_palette()
	_shell()
	_cabin()
	_front()
	_rear()
	var body := MeshInstance3D.new()
	body.name = "S1"
	body.mesh = _bake()
	add_child(body)
	_wheel_geometry()
	var wheel_mesh := _bake()
	for i in range(4):
		var wheel := MeshInstance3D.new()
		wheel.name = ["FL", "FR", "RL", "RR"][i]
		wheel.mesh = wheel_mesh
		add_child(wheel)
		_wheels.append(wheel)
		set_wheel(i, Vector3(-0.775 if i % 2 == 0 else 0.775, 0.33, -AXLE if i < 2 else AXLE), 0.0, 0.0)


func set_wheel(index: int, local_center: Vector3, steer_angle: float, spin: float) -> void:
	if index < 0 or index >= _wheels.size():
		return
	var left := index % 2 == 0
	var steer := Basis(Vector3.UP, steer_angle + (PI if left else 0.0))
	var roll := Basis(Vector3.RIGHT, -spin if left else spin)
	_wheels[index].transform = Transform3D(steer * roll, local_center)


func set_brakes(active: bool) -> void:
	if _braking == active or _finishes.is_empty():
		return
	_braking = active
	var light: StandardMaterial3D = _finishes[Finish.BRAKE]
	light.emission_energy_multiplier = 3.8 if active else 0.68
	light.emission = Color("ff6552") if active else Color("fc1420")


func _palette() -> void:
	_finish(Finish.PAINT, "f43e1d", 0.30, 0.18)
	_finish(Finish.IVORY, "fff4d8", 0.37, 0.10)
	_finish(Finish.TRIM, "222633", 0.38, 0.22)
	_finish(Finish.BLACK, "090e19", 0.54)
	_finish(Finish.RUBBER, "20212a", 0.79)
	_finish(Finish.ALLOY, "e3e7ed", 0.23, 0.61)
	_finish(Finish.STEEL, "717785", 0.37, 0.48)
	_finish(Finish.WINDOW, "1b2c41", 0.17, 0.33)
	_finish(Finish.REFLECTION, "38516a", 0.20, 0.26)
	_finish(Finish.TAIL_LENS, "780d19", 0.24)
	_finish(Finish.BRAKE, "f82127", 0.23, 0.0, "fc1420", 0.68)
	_finish(Finish.AMBER, "ffac15", 0.31, 0.0, "ff8b00", 0.40)
	_finish(Finish.LIGHT, "f0fbff", 0.20, 0.0, "c1eaff", 1.3)


func _finish(id: int, color: String, rough: float, metal := 0.0, glow := "", power := 0.0) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = rough
	mat.metallic = metal
	if not glow.is_empty():
		mat.emission_enabled = true
		mat.emission = Color(glow)
		mat.emission_energy_multiplier = power
	_finishes[id] = mat
	_vertices[id] = []
	_normals[id] = []


func _bake() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for id in _finishes:
		if _vertices[id].is_empty():
			continue
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = PackedVector3Array(_vertices[id])
		data[Mesh.ARRAY_NORMAL] = PackedVector3Array(_normals[id])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _finishes[id])
		_vertices[id].clear()
		_normals[id].clear()
	return mesh


# Godot's front face is clockwise. An outward hint handles mirrored panels too.
func _tri(id: int, a: Vector3, b: Vector3, c: Vector3, out: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-16:
		return
	var flip := n.dot(out) > 0.0
	n = n.normalized() if flip else -n.normalized()
	var vertices: Array = _vertices[id]
	vertices.append(a)
	vertices.append(c if flip else b)
	vertices.append(b if flip else c)
	var normals: Array = _normals[id]
	normals.append(n)
	normals.append(n)
	normals.append(n)


func _quad(id: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	_tri(id, a, b, c, out)
	_tri(id, a, c, d, out)


func _block(id: int, center: Vector3, size: Vector3, tilt := 0.0) -> void:
	var orientation := Basis(Vector3.RIGHT, tilt)
	var u := orientation.x * size.x * 0.5
	var v := orientation.y * size.y * 0.5
	var w := orientation.z * size.z * 0.5
	for sign_x in SIDES:
		var x := u * float(sign_x)
		_quad(id, center + x - v - w, center + x + v - w, center + x + v + w, center + x - v + w, x)
		var y := v * float(sign_x)
		_quad(id, center + y - u - w, center + y + u - w, center + y + u + w, center + y - u + w, y)
		var z := w * float(sign_x)
		_quad(id, center + z - u - v, center + z + u - v, center + z + u + v, center + z - u + v, z)


func _station(z: float) -> Vector3:
	for i in range(1, STATIONS.size()):
		var end: Vector3 = STATIONS[i]
		if z <= end.x:
			var start: Vector3 = STATIONS[i - 1]
			return start.lerp(end, inverse_lerp(start.x, end.x, z))
	return STATIONS.back()


func _flank(side: float, z: float, y: float, relief := 0.0) -> Vector3:
	var x := _station(z).y
	x -= maxf(0.0, 0.42 - y) * 0.14
	x -= maxf(0.0, y - 0.55) * 0.10
	return Vector3(side * (x + relief), y, z)


func _deck(side: float, z: float, band: int) -> Vector3:
	var p := _station(z)
	match band:
		0: return Vector3(0.0, p.z, z)
		1: return Vector3(side * (p.y - 0.176), p.z, z)
		2: return Vector3(side * (p.y - 0.086), p.z - 0.008, z)
	return _flank(side, z, p.z - 0.046)


func _shell() -> void:
	_block(Finish.BLACK, Vector3(0.0, 0.174, 0.0), Vector3(1.12, 0.032, 4.20))
	var cuts: Array[float] = []
	for station in STATIONS:
		if absf(absf(station.x) - AXLE) > ARCH:
			cuts.append(station.x)
	for s in SIDES:
		for i in range(ARCH_SEGMENTS + 1):
			cuts.append(float(s) * AXLE - ARCH * cos(PI * i / ARCH_SEGMENTS))
	cuts.sort()
	for side in SIDES:
		for i in range(cuts.size() - 1):
			_body_section(side, cuts[i], cuts[i + 1])
		_wheel_arch(side, -AXLE)
		_wheel_arch(side, AXLE)
		_side_details(side)
	for end in [-2.135, 2.135]:
		for side in SIDES:
			for band in range(3):
				var a := _deck(side, end, band)
				var b := _deck(side, end, band + 1)
				_quad(Finish.PAINT, a, b, Vector3(b.x, 0.165, end),
					Vector3(a.x, 0.165, end), Vector3(0.0, 0.0, end))
			var bottom := _flank(side, end, 0.165)
			var corner := _deck(side, end, 3)
			_quad(Finish.PAINT, bottom, _flank(side, end, 0.42),
				_flank(side, end, 0.55), corner, Vector3(0.0, 0.0, end))


func _body_section(side: float, a: float, b: float) -> void:
	var out := Vector3.RIGHT * side
	var hood := b <= -0.785
	if hood:
		var left := _hood_section(side, a)
		var right := _hood_section(side, b)
		for i in range(left.size() - 1):
			_quad(Finish.PAINT, left[i], left[i + 1], right[i + 1], right[i], Vector3.UP)
	for band in range(1 if hood else 0, 3):
		_quad(Finish.PAINT, _deck(side, a, band), _deck(side, a, band + 1),
			_deck(side, b, band + 1), _deck(side, b, band), Vector3.UP)
	var inside := absf(absf((a + b) * 0.5) - AXLE) < ARCH
	var bottom_a := 0.165
	var bottom_b := 0.165
	if inside:
		bottom_a = 0.33 + sqrt(maxf(0.0, ARCH * ARCH - pow(absf(a) - AXLE, 2.0)))
		bottom_b = 0.33 + sqrt(maxf(0.0, ARCH * ARCH - pow(absf(b) - AXLE, 2.0)))
	else:
		_quad(Finish.BLACK, _flank(side, a, 0.165), _flank(side, b, 0.165),
			Vector3(side * 0.55, 0.165, b), Vector3(side * 0.55, 0.165, a), Vector3.DOWN)
	var start_a := _flank(side, a, bottom_a)
	var start_b := _flank(side, b, bottom_b)
	for level in [0.42, 0.55, 1.0]:
		var next_a := _flank(side, a, clampf(level, bottom_a, _station(a).z - 0.046))
		var next_b := _flank(side, b, clampf(level, bottom_b, _station(b).z - 0.046))
		_quad(Finish.PAINT, start_a, start_b, next_b, next_a, out)
		start_a = next_a
		start_b = next_b


func _hood_section(side: float, z: float) -> Array[Vector3]:
	var mid := _deck(side, z, 0)
	var rise := 0.019 * smoothstep(-2.135, -1.730, z) * (1.0 - smoothstep(-1.020, -0.785, z))
	var section: Array[Vector3] = [mid, mid + Vector3(side * 0.475, 0.0, 0.0),
			mid + Vector3(side * 0.542, rise, 0.0), _deck(side, z, 1)]
	return section


func _arch_section(side: float, z: float, i: int) -> Array[Vector3]:
	var angle := PI * clampi(i, 0, ARCH_SEGMENTS) / ARCH_SEGMENTS
	var extension := -0.165 if i < 0 or i > ARCH_SEGMENTS else 0.0
	var pts: Array[Vector3] = []
	for dim in [Vector2(0.447, 0.001), Vector2(0.409, 0.052),
			Vector2(0.386, 0.052), Vector2(0.382, 0.024)]:
		pts.append(_flank(side, z - dim.x * cos(angle), 0.33 + dim.x * sin(angle) + extension, dim.y))
	var well := pts[3]
	well.x = side * 0.55
	pts.append(well)
	return pts


func _wheel_arch(side: float, z: float) -> void:
	var prev := _arch_section(side, z, -1)
	for i in range(ARCH_SEGMENTS + 2):
		var cur := _arch_section(side, z, i)
		var inward := Vector3(0.0, 0.33, z) - (prev[4] + cur[4]) * 0.5
		inward.x = 0.0
		for j in range(4):
			var color := Finish.PAINT if j < 2 else Finish.BLACK
			var out := Vector3.RIGHT * side if j < 2 else inward
			_quad(color, prev[j], prev[j + 1], cur[j + 1], cur[j], out)
		_tri(Finish.BLACK, Vector3(0.55 * side, 0.165, z), prev[4], cur[4], Vector3.RIGHT * side)
		prev = cur


func _side_details(s: float) -> void:
	var out := Vector3.RIGHT * s
	_block(Finish.TRIM, Vector3(s * 0.842, 0.168, 0.0), Vector3(0.126, 0.055, 1.89))
	_block(Finish.PAINT, Vector3(s * 0.854, 0.214, 0.0), Vector3(0.081, 0.058, 1.84))
	_block(Finish.BLACK, Vector3(s * 0.875, 0.225, 0.0), Vector3(0.043, 0.011, 1.73))
	for z in [-0.824, 0.551]:
		var last := _flank(s, z, 0.235, 0.002)
		for y in [0.42, 0.55, 0.773]:
			var p := _flank(s, z, y, 0.002)
			_quad(Finish.TRIM, last, p, p + TAIL * 0.006, last + TAIL * 0.006, out)
			last = p
	for stripe in [Vector2(0.105, 0.152), Vector2(0.188, 0.377), Vector2(0.376, 0.463)]:
		var col := Finish.IVORY if stripe.x < 0.35 else Finish.TRIM
		var bottom := 0.245
		for top in [0.42, 0.55, 0.777]:
			var du := (bottom - 0.245) * 0.825
			var dv := (float(top) - 0.245) * 0.825
			_quad(col, _flank(s, stripe.x + du, bottom, 0.004), _flank(s, stripe.y + du, bottom, 0.004),
				_flank(s, stripe.y + dv, top, 0.004), _flank(s, stripe.x + dv, top, 0.004), out)
			bottom = top
	_block(Finish.TRIM, _flank(s, 0.397, 0.685, 0.005), Vector3(0.020, 0.039, 0.150))
	_block(Finish.PAINT, _flank(s, 0.397, 0.692, 0.016), Vector3(0.015, 0.019, 0.136))
	# Stencil number in slanted block lettering, readable on both doors.
	for rect in [Rect2(0, 0, 1.0, 0.22), Rect2(0, 0.78, 1.0, 0.22),
			Rect2(0, 0.22, 0.32, 0.56), Rect2(0.68, 0.22, 0.32, 0.56),
			Rect2(1.38, 0, 0.34, 1.0), Rect2(1.12, 0.74, 0.26, 0.18)]:
		var low: float = rect.position.y
		var high: float = rect.end.y
		var start: float = rect.position.x
		var stop: float = rect.end.x
		for edge in [0.4375, 0.84375, 1.0]:
			var y := minf(edge, high)
			if y > low:
				_quad(Finish.IVORY, _digit(s, start, low), _digit(s, stop, low),
					_digit(s, stop, y), _digit(s, start, y), out)
				low = y


func _digit(side: float, u: float, v: float) -> Vector3:
	return _flank(side, -0.281 - side * ((u - 0.86) * 0.226 + (v - 0.5) * 0.061),
		0.28 + 0.32 * v, 0.003)


func _pillar(s: float, z: float, y: float, d := 0.0) -> Vector3:
	return Vector3(s * (0.798 - (y - 0.82) * 0.318 + d), y, z)


func _cabin() -> void:
	var roof := [Vector2(-0.085, 1.292), Vector2(0.057, 1.318),
		Vector2(0.515, 1.316), Vector2(0.715, 1.281)]
	var windshield_base := Vector3(0.751, 0.824, -0.794)
	var windshield_top := Vector3(0.616, 1.291, -0.105)
	var backlight_base := Vector3(0.724, 0.882, 1.485)
	var backlight_top := Vector3(0.587, 1.283, 0.746)
	for s in SIDES:
		var out := Vector3.RIGHT * float(s)
		var lower_front := _pillar(s, -0.844, 0.778)
		var lower_rear := _pillar(s, 1.583, 0.813)
		var upper_front := _pillar(s, -0.085, 1.292)
		var upper_rear := _pillar(s, 0.715, 1.281)
		_quad(Finish.PAINT, lower_front, upper_front, upper_rear, lower_rear, out)
		for i in range(roof.size() - 1):
			var a: Vector2 = roof[i]
			var b: Vector2 = roof[i + 1]
			var p := _pillar(s, a.x, a.y)
			var q := _pillar(s, b.x, b.y)
			var p2 := p + Vector3(-0.087 * float(s), 0.022, 0.0)
			var q2 := q + Vector3(-0.087 * float(s), 0.022, 0.0)
			_quad(Finish.PAINT, p, q, q2, p2, Vector3.UP)
			_quad(Finish.PAINT, p2, q2, Vector3(0.0, q2.y, q2.z), Vector3(0.0, p2.y, p2.z), Vector3.UP)
			_tri(Finish.PAINT, p, q, _pillar(s, 0.34, 1.10), out)
		_quad(Finish.BLACK, _pillar(s, -0.746, 0.820, 0.002), _pillar(s, -0.070, 1.263, 0.002),
			_pillar(s, 0.685, 1.252, 0.002), _pillar(s, 1.317, 0.886, 0.002), out)
		_quad(Finish.WINDOW, _pillar(s, -0.615, 0.846, 0.005), _pillar(s, -0.059, 1.235, 0.005),
			_pillar(s, 0.502, 1.234, 0.005), _pillar(s, 0.454, 0.885, 0.005), out)
		_quad(Finish.WINDOW, _pillar(s, 0.536, 0.888, 0.005), _pillar(s, 0.572, 1.232, 0.005),
			_pillar(s, 0.661, 1.231, 0.005), _pillar(s, 1.219, 0.910, 0.005), out)
		_tri(Finish.REFLECTION, _pillar(s, -0.059, 1.233, 0.007), _pillar(s, 0.322, 1.232, 0.007),
			_pillar(s, -0.392, 1.000, 0.007), out)
		_block(Finish.TRIM, Vector3(0.815 * float(s), 0.878, -0.556), Vector3(0.168, 0.045, 0.089))
		_block(Finish.TRIM, Vector3(0.922 * float(s), 0.913, -0.556), Vector3(0.191, 0.098, 0.086))
		_block(Finish.PAINT, Vector3(0.924 * float(s), 0.941, -0.569), Vector3(0.186, 0.056, 0.100))
		_block(Finish.STEEL, Vector3(0.922 * float(s), 0.915, -0.511), Vector3(0.153, 0.062, 0.008))
		_frame(lower_front, upper_front, windshield_base, windshield_top, NOSE)
		_frame(lower_rear, upper_rear, backlight_base, backlight_top, TAIL)
	_glazing(windshield_base, windshield_top, NOSE)
	_glazing(backlight_base, backlight_top, TAIL)


func _frame(foot: Vector3, top: Vector3, low: Vector3, high: Vector3, dir: Vector3) -> void:
	var side := signf(top.x)
	low.x *= side
	high.x *= side
	var ridge := top + Vector3(-0.087 * side, 0.022, 0.0)
	var out := Vector3.UP + dir
	_quad(Finish.PAINT, foot, top, high, low, out)
	_tri(Finish.PAINT, top, ridge, high, out)
	_quad(Finish.PAINT, high, ridge, Vector3(0, ridge.y, ridge.z), Vector3(0, high.y, high.z), out)
	_quad(Finish.PAINT, foot, low, Vector3(0, low.y, low.z), Vector3(0, foot.y, foot.z), out)


func _glazing(low: Vector3, high: Vector3, dir: Vector3) -> void:
	var a := Vector3(-low.x, low.y, low.z)
	var b := Vector3(-high.x, high.y, high.z)
	var out := Vector3.UP + dir
	_quad(Finish.BLACK, a, b, high, low, out)
	var margin := Vector3.RIGHT * 0.023
	var d := dir * 0.005
	var p := a.lerp(b, 0.055) + margin + d
	var q := b.lerp(a, 0.080) + margin + d
	var r := high.lerp(low, 0.080) - margin + d
	var t := low.lerp(high, 0.055) - margin + d
	_quad(Finish.WINDOW, p, q, r, t, out)
	d *= 0.6
	_quad(Finish.REFLECTION, p.lerp(q, 0.61) + d, q + d, r + d, t.lerp(r, 0.88) + d, out)
	if dir == TAIL:
		var bottom_left := p.lerp(q, 0.064)
		var bottom_right := t.lerp(r, 0.064)
		var top_left := p.lerp(q, 0.120)
		var top_right := t.lerp(r, 0.120)
		_quad(Finish.BRAKE, bottom_left.lerp(bottom_right, 0.411) + d,
			bottom_left.lerp(bottom_right, 0.589) + d, top_left.lerp(top_right, 0.577) + d,
			top_left.lerp(top_right, 0.423) + d, out)


func _front() -> void:
	_quad(Finish.TRIM, Vector3(-0.749, 0.824, -0.794), Vector3(0.749, 0.824, -0.794),
		Vector3(0.665, 0.820, -0.858), Vector3(-0.665, 0.820, -0.858), Vector3.UP)
	_block(Finish.TRIM, Vector3(0, 0.160, -2.085), Vector3(1.634, 0.040, 0.225))
	_block(Finish.BLACK, Vector3(0, 0.536, -2.140), Vector3(1.494, 0.130, 0.015))
	_block(Finish.BLACK, Vector3(0, 0.324, -2.139), Vector3(0.898, 0.188, 0.019))
	for row in range(5):
		_block(Finish.STEEL, Vector3(0, 0.255 + 0.030 * row, -2.150), Vector3(0.818, 0.012, 0.005))
	for s in SIDES:
		var side := float(s)
		_lamp_wrap(side, NOSE, 0.747, 0.471, 0.597)
		_block(Finish.LIGHT, Vector3(0.545 * side, 0.562, -2.152), Vector3(0.327, 0.044, 0.012))
		_block(Finish.LIGHT, Vector3(0.656 * side, 0.516, -2.152), Vector3(0.110, 0.024, 0.012))
		_block(Finish.AMBER, Vector3(0.735 * side, 0.546, -2.152), Vector3(0.028, 0.087, 0.012))
		_block(Finish.TRIM, Vector3(0.267 * side, 0.542, -2.150), Vector3(0.021, 0.092, 0.011))
		_block(Finish.BLACK, Vector3(0.616 * side, 0.328, -2.146), Vector3(0.205, 0.147, 0.035))
		_block(Finish.TRIM, Vector3(0.616 * side, 0.331, -2.164), Vector3(0.183, 0.017, 0.011))
		for i in range(4):
			var z := -1.285 + 0.079 * i
			var p := Vector3((0.224 + 0.012 * i) * side, _station(z).z + 0.006, z)
			_block(Finish.TRIM, p, Vector3(0.289, 0.013, 0.054), 0.12)
	_mark(0.537, -2.153, NOSE)


func _lamp_wrap(s: float, dir: Vector3, panel_x: float, low: float, high: float) -> void:
	var edge := 2.135 * dir.z
	var top := _flank(s, edge, high, 0.003) + dir * 0.003
	var bottom := _flank(s, edge, low, 0.003) + dir * 0.003
	var outer := Vector3.RIGHT * s + dir
	var depth := 2.147 if dir == NOSE else 2.152
	_quad(Finish.BLACK, Vector3(panel_x * s, high, dir.z * depth),
		Vector3(panel_x * s, low, dir.z * depth), bottom, top, outer)
	var end := edge - 0.113 * dir.z
	_quad(Finish.BLACK, top, bottom, _flank(s, end, low + 0.028, 0.004),
		_flank(s, end, high - 0.014, 0.004), outer)
	var color := Finish.AMBER if dir == NOSE else Finish.TAIL_LENS
	_quad(color, _flank(s, edge, high - 0.026, 0.009), _flank(s, edge, low + 0.032, 0.009),
		_flank(s, end + dir.z * 0.019, low + 0.050, 0.009),
		_flank(s, end + dir.z * 0.019, high - 0.034, 0.009), outer)


func _rear() -> void:
	_block(Finish.BLACK, Vector3(0.0, 0.676, 2.139), Vector3(1.547, 0.250, 0.027))
	_block(Finish.TRIM, Vector3(0.0, 0.546, 2.148), Vector3(1.544, 0.022, 0.020))
	_block(Finish.TRIM, Vector3(0.0, 0.823, 2.139), Vector3(1.564, 0.012, 0.016))
	_block(Finish.PAINT, Vector3(0.0, 0.503, 2.145), Vector3(1.556, 0.036, 0.037))
	_block(Finish.TRIM, Vector3(0.0, 0.189, 2.139), Vector3(1.625, 0.082, 0.124))
	_quad(Finish.BLACK, Vector3(-0.74, 0.17, 2.205), Vector3(-0.475, 0.279, 2.163),
		Vector3(0.475, 0.279, 2.163), Vector3(0.74, 0.17, 2.205), TAIL)
	for x in [-0.431, -0.246, -0.086, 0.086, 0.246, 0.431]:
		_block(Finish.TRIM, Vector3(x, 0.183, 2.112), Vector3(0.016, 0.082, 0.244), -0.07)
	for s in SIDES:
		var side := float(s)
		_lamp_wrap(side, TAIL, 0.773, 0.551, 0.801)
		_block(Finish.AMBER, Vector3(0.754 * side, 0.675, 2.153), Vector3(0.017, 0.146, 0.008))
		_tail_light(Vector3(0.612 * side, 0.676, 2.153), 0.108)
		_tail_light(Vector3(0.395 * side, 0.676, 2.153), 0.090)
		_block(Finish.IVORY, Vector3(0.249 * side, 0.656, 2.154), Vector3(0.049, 0.047, 0.008))
		_block(Finish.TAIL_LENS, Vector3(0.660 * side, 0.330, 2.136), Vector3(0.143, 0.028, 0.014))
		_block(Finish.BLACK, Vector3(0.615 * side, 0.235, 2.133), Vector3(0.187, 0.141, 0.084))
		_lathe(Vector3(0.615 * side, 0.232, 2.196), TAIL, [
			Vector3(0.063, -0.060, 0), Vector3(0.063, 0.044, Finish.STEEL),
			Vector3(0.055, 0.044, Finish.ALLOY), Vector3(0.055, -0.018, Finish.BLACK),
			Vector3(0.0, -0.018, Finish.BLACK)])
	_mark(0.680, 2.157, TAIL)
	_plate()
	_wing()


func _wing() -> void:
	_block(Finish.TRIM, Vector3(0.0, 1.034, 1.991), Vector3(1.810, 0.035, 0.223), -0.138)
	_block(Finish.BLACK, Vector3(0.0, 1.060, 2.101), Vector3(1.827, 0.024, 0.015))
	for s in SIDES:
		var side := float(s)
		_block(Finish.TRIM, Vector3(0.555 * side, 0.889, 1.942), Vector3(0.104, 0.035, 0.188))
		_block(Finish.BLACK, Vector3(0.555 * side, 0.950, 1.977), Vector3(0.044, 0.152, 0.097), 0.412)
		_block(Finish.PAINT, Vector3(0.878 * side, 1.037, 1.992), Vector3(0.064, 0.038, 0.227), -0.138)
		_block(Finish.TRIM, Vector3(0.917 * side, 1.040, 1.999), Vector3(0.016, 0.125, 0.297), -0.118)
		_block(Finish.IVORY, Vector3(0.927 * side, 1.044, 2.053), Vector3(0.005, 0.090, 0.024), -0.342)


func _tail_light(center: Vector3, r: float) -> void:
	_lathe(center, TAIL, [
		Vector3(r, -0.004, 0), Vector3(r, 0.009, Finish.STEEL),
		Vector3(r * 0.94, 0.010, Finish.TRIM), Vector3(r * 0.86, 0.014, Finish.TAIL_LENS),
		Vector3(r * 0.62, 0.015, Finish.BRAKE), Vector3(r * 0.50, 0.017, Finish.TAIL_LENS),
		Vector3(r * 0.43, 0.018, Finish.BLACK), Vector3(0.0, 0.018, Finish.TAIL_LENS)])


func _mark(y: float, z: float, outward: Vector3) -> void:
	for i in range(3):
		var x := (i - 1) * 0.053
		var col := Finish.IVORY if i < 2 else Finish.PAINT
		_quad(col, Vector3(x - 0.037, y - 0.033, z), Vector3(x - 0.002, y - 0.033, z),
			Vector3(x + 0.037, y + 0.033, z), Vector3(x + 0.002, y + 0.033, z), outward)


func _plate() -> void:
	_quad(Finish.TRIM, Vector3(-0.294, 0.494, 2.159), Vector3(0.294, 0.494, 2.159),
		Vector3(0.257, 0.293, 2.159), Vector3(-0.257, 0.293, 2.159), TAIL)
	_block(Finish.BLACK, Vector3(0, 0.394, 2.160), Vector3(0.500, 0.150, 0.026))
	_block(Finish.IVORY, Vector3(0, 0.394, 2.174), Vector3(0.475, 0.124, 0.006))
	# Plate lettering as strokes so there is no viewport, texture or font dependency.
	var strokes := {
		"M": [Vector2(0, 0), Vector2(0, 1), Vector2(0.50, 0.39), Vector2(1, 1), Vector2(1, 0)],
		"I": [Vector2(0.50, 0), Vector2(0.50, 1)],
		"T": [Vector2(0, 1), Vector2(1, 1), Vector2(0.50, 1), Vector2(0.50, 0)],
		"Y": [Vector2(0, 1), Vector2(0.50, 0.50), Vector2(1, 1), Vector2(0.50, 0.50), Vector2(0.50, 0)],
		"A": [Vector2(0, 0), Vector2(0.50, 1), Vector2(1, 0), Vector2(0.83, 0.34), Vector2(0.17, 0.34)]
	}
	var text := "MITYATA"
	for i in range(text.length()):
		var path: Array = strokes[text[i]]
		for j in range(1, path.size()):
			var p: Vector2 = path[j - 1]
			var q: Vector2 = path[j]
			var x := (i - 3) * 0.059 - 0.021
			var a := Vector3(x + p.x * 0.042, 0.358 + p.y * 0.072, 2.180)
			var b := Vector3(x + q.x * 0.042, 0.358 + q.y * 0.072, 2.180)
			var axis := (b - a).normalized()
			var w := TAIL.cross(axis) * 0.006
			a -= axis * 0.004
			b += axis * 0.004
			_quad(Finish.BLACK, a + w, b + w, b - w, a - w, TAIL)


# Each point stores radius, axial offset and the finish of the preceding band.
func _lathe(center: Vector3, axis: Vector3, profile: Array) -> void:
	var tangent := axis.cross(Vector3.UP)
	for i in range(ROUND_SEGMENTS):
		var a := TAU * i / ROUND_SEGMENTS
		var b := TAU * (i + 1) / ROUND_SEGMENTS
		var u := Vector3.UP * cos(a) + tangent * sin(a)
		var v := Vector3.UP * cos(b) + tangent * sin(b)
		for j in range(1, profile.size()):
			var p: Vector3 = profile[j - 1]
			var q: Vector3 = profile[j]
			var out := (u + v) * 0.5 * (q.y - p.y) - axis * (q.x - p.x)
			var start := center + axis * p.y
			var end := center + axis * q.y
			_quad(int(q.z), start + u * p.x, end + u * q.x, end + v * q.x, start + v * p.x, out)


func _wheel_geometry() -> void:
	_lathe(Vector3.ZERO, Vector3.RIGHT, [
		Vector3(0, -0.109, 0), Vector3(0.237, -0.109, Finish.TRIM),
		Vector3(0.290, -0.120, Finish.RUBBER), Vector3(0.318, -0.110, Finish.RUBBER),
		Vector3(0.330, -0.095, Finish.RUBBER), Vector3(0.330, 0.095, Finish.RUBBER),
		Vector3(0.318, 0.110, Finish.RUBBER), Vector3(0.299, 0.121, Finish.RUBBER),
		Vector3(0.284, 0.124, Finish.RUBBER), Vector3(0.281, 0.124, Finish.TRIM),
		Vector3(0.248, 0.122, Finish.RUBBER), Vector3(0.239, 0.118, Finish.BLACK),
		Vector3(0.232, 0.119, Finish.ALLOY), Vector3(0.225, 0.119, Finish.ALLOY),
		Vector3(0.217, 0.092, Finish.ALLOY), Vector3(0.205, 0.086, Finish.STEEL),
		Vector3(0.202, 0.034, Finish.BLACK), Vector3(0.177, 0.034, Finish.BLACK),
		Vector3(0.168, 0.040, Finish.STEEL), Vector3(0.095, 0.040, Finish.STEEL),
		Vector3(0.083, 0.048, Finish.TRIM), Vector3(0.065, 0.076, Finish.TRIM),
		Vector3(0.058, 0.088, Finish.ALLOY), Vector3(0.026, 0.088, Finish.ALLOY),
		Vector3(0.021, 0.092, Finish.BLACK), Vector3(0.0, 0.092, Finish.TRIM)])
	for i in range(6):
		var a := TAU * i / 6.0
		var axis := Vector3(0.0, cos(a), sin(a))
		var tangent := Vector3.RIGHT.cross(axis)
		var root := Vector3.RIGHT * 0.086 + axis * 0.051
		var tip := Vector3.RIGHT * 0.102 + axis * 0.222
		var p := root + tangent * 0.029
		var q := root - tangent * 0.029
		var r := tip - tangent * 0.020
		var t := tip + tangent * 0.020
		var depth := Vector3.LEFT * 0.019
		_quad(Finish.ALLOY, p, q, r, t, Vector3.RIGHT)
		_quad(Finish.STEEL, p + depth, p, t, t + depth, tangent)
		_quad(Finish.STEEL, q + depth, q, r, r + depth, -tangent)
		_block(Finish.TRIM, Vector3.RIGHT * 0.090 + axis * 0.042, Vector3(0.010, 0.013, 0.013), a)
