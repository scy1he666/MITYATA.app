extends Node3D

# Keeps the snowfall emission box centred above the player camera.

func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_position = cam.global_position + Vector3(0.0, 10.0, 0.0)