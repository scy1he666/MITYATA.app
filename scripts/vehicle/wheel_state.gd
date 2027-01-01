extends RefCounted

const Surface = preload("res://scripts/world/surface_profile.gd")

var mount: Vector3
var sag: float
var axis: int
var probe := PhysicsRayQueryParameters3D.new()
var surface: Surface
var grounded := false
var point := Vector3.ZERO
var normal := Vector3.UP
var forward := Vector3.FORWARD
var side := Vector3.RIGHT
var compression := 0.0
var load_n := 0.0
var steer := 0.0
var omega := 0.0
var spin := 0.0
var previous_spin := 0.0
var previous_steer := 0.0
var previous_compression := 0.0
var forward_speed := 0.0
var side_speed := 0.0
var slip_angle := 0.0
var slip_ratio := 0.0
var skid := 0.0
var long_force := 0.0
var side_force := 0.0

func _init(offset: Vector3, sag_m: float, axle: int) -> void:
	mount = offset
	axis = axle
	sag = sag_m
	probe.collision_mask = 1

func remember_pose() -> void:
	previous_spin = spin
	previous_steer = steer
	previous_compression = compression

func reset() -> void:
	forward_speed = 0.0
	side_speed = 0.0
	long_force = 0.0
	side_force = 0.0
	surface = null
	omega = 0.0
	spin = 0.0
	steer = 0.0
	grounded = false
	compression = sag
	load_n = 0.0
	slip_angle = 0.0
	slip_ratio = 0.0
	skid = 0.0
	remember_pose()
