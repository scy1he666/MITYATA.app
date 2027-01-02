extends Node3D
## Driver's mannequin and seat for the cabin view. The steering wheel, column and
## dashboard come from the car model itself (baked into its interior mesh), so this
## script draws none of them. Hands grip the model's rim. Positions are in car space,
## the same space as VehicleSpec.eye_offset (car forward is -Z, left is -X).
## The head and torso sit on HEAD_LAYER, which the cabin camera does not draw.

const HEAD_LAYER := 1 << 19
# Rim of the steering wheel in lada_2107.glb, found by fitting a circle to its vertices.
const WHEEL_CENTER := Vector3(-0.32, 0.923, -0.413)
const RIM_RADIUS := 0.166
# Wheel axis, pointing from the wheel toward the driver.
const WHEEL_AXIS := Vector3(0.0, 0.476, 0.88)
# The model's wheel cannot turn on its own, so hands follow the rim at this ratio.
const STEER_RATIO := 4.0
const MAX_TURN := 3.9
const UPPER_ARM := 0.30
const FORE_ARM := 0.27

var _axis := WHEEL_AXIS.normalized()
var _base := Basis.IDENTITY
var _arms: Array = []


func _ready() -> void:
	var x := (Vector3.RIGHT - _axis * _axis.dot(Vector3.RIGHT)).normalized()
	_base = Basis(x, _axis, x.cross(_axis))
	_build_seat()
	_build_driver()
	set_wheel_angle(0.0)


## Front wheel angle in radians. Moves both hands around the rim.
func set_wheel_angle(front_angle: float) -> void:
	var turn := clampf(front_angle * STEER_RATIO, -MAX_TURN, MAX_TURN)
	var across := (Basis(_axis, turn) * _base).x
	for arm in _arms:
		var target: Vector3 = WHEEL_CENTER + across * RIM_RADIUS * arm.side
		var reach := _reach(arm.shoulder, target, arm.pole)
		_orient(arm.upper, arm.shoulder, reach[0])
		_orient(arm.fore, reach[0], reach[1])
		arm.hand.position = reach[1]


func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat


func _piece(parent: Node3D, mesh: Mesh, mat: Material, xform := Transform3D.IDENTITY, layer := 1) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.transform = xform
	node.layers = layer
	parent.add_child(node)
	return node


# Places a node whose mesh runs along +Y between two points.
func _orient(node: Node3D, p0: Vector3, p1: Vector3) -> void:
	var dir := p1 - p0
	var length := dir.length()
	if length < 0.0001:
		return
	var y := dir / length
	var x := y.cross(Vector3.UP)
	if x.length() < 0.001:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	node.transform = Transform3D(Basis(x, y, x.cross(y)), (p0 + p1) * 0.5)


func _limb(parent: Node3D, radius: float, length: float, mat: Material, layer := 1) -> MeshInstance3D:
	var cap := CapsuleMesh.new()
	cap.radius = radius
	cap.height = length + 2.0 * radius
	cap.radial_segments = 12
	return _piece(parent, cap, mat, Transform3D.IDENTITY, layer)


func _box(size: Vector3) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = size
	return box


func _build_seat() -> void:
	var mat := _material(Color(0.16, 0.18, 0.21), 0.9)
	_piece(self, _box(Vector3(0.46, 0.12, 0.46)), mat, Transform3D(Basis.IDENTITY, Vector3(-0.3, 0.6, 0.0)))
	_piece(self, _box(Vector3(0.46, 0.66, 0.12)), mat, Transform3D(Basis.IDENTITY, Vector3(-0.3, 0.95, 0.22)))


func _build_driver() -> void:
	var jacket := _material(Color(0.16, 0.2, 0.26), 0.85)
	var trousers := _material(Color(0.1, 0.12, 0.16), 0.9)
	var skin := _material(Color(0.78, 0.6, 0.48), 0.6)
	var glove := _material(Color(0.05, 0.05, 0.06), 0.7)
	# Head-layer parts: hidden from the cabin camera, visible from outside.
	var torso := _limb(self, 0.16, 0.28, jacket, HEAD_LAYER)
	_orient(torso, Vector3(-0.3, 0.68, 0.0), Vector3(-0.3, 0.96, 0.02))
	var neck := _limb(self, 0.05, 0.08, skin, HEAD_LAYER)
	_orient(neck, Vector3(-0.3, 1.0, 0.02), Vector3(-0.3, 1.08, 0.02))
	var head := SphereMesh.new()
	head.radius = 0.11
	head.height = 0.22
	_piece(self, head, skin, Transform3D(Basis.IDENTITY, Vector3(-0.3, 1.16, 0.02)), HEAD_LAYER)
	# Legs, down to the pedals.
	for side in [-1.0, 1.0]:
		var x: float = -0.3 + 0.1 * side
		var thigh := _limb(self, 0.08, 0.61, trousers)
		_orient(thigh, Vector3(x, 0.62, -0.1), Vector3(x, 0.52, -0.5))
		var shin := _limb(self, 0.065, 0.4, trousers)
		_orient(shin, Vector3(x, 0.52, -0.5), Vector3(x, 0.18, -0.66))
	# Arms: driver's left hand is at 9 o'clock (-X), right hand at 3 o'clock.
	for side in [-1.0, 1.0]:
		var shoulder := Vector3(-0.3 + 0.19 * side, 0.98, 0.02)
		var pole := Vector3(0.7 * side, -1.0, 0.35)
		var upper := _limb(self, 0.05, UPPER_ARM, jacket)
		var fore := _limb(self, 0.045, FORE_ARM, jacket)
		var hand := SphereMesh.new()
		hand.radius = 0.045
		hand.height = 0.09
		var hand_node := _piece(self, hand, glove)
		_arms.append({"side": side, "shoulder": shoulder, "pole": pole, "upper": upper, "fore": fore, "hand": hand_node})


# Two-bone IK: returns [elbow, hand] with the hand clamped to the arm's reach.
func _reach(shoulder: Vector3, target: Vector3, pole: Vector3) -> Array:
	var to := target - shoulder
	var length := clampf(to.length(), 0.05, UPPER_ARM + FORE_ARM - 0.001)
	var dir := to.normalized()
	var hand := shoulder + dir * length
	var along := (UPPER_ARM * UPPER_ARM - FORE_ARM * FORE_ARM + length * length) / (2.0 * length)
	var height := sqrt(maxf(UPPER_ARM * UPPER_ARM - along * along, 0.0))
	var bend := (pole - dir * pole.dot(dir)).normalized()
	return [shoulder + dir * along + bend * height, hand]
