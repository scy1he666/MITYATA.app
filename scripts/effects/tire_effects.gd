extends Node3D

const Vehicle = preload("res://scripts/vehicle/vehicle_controller.gd")
const Wheel = preload("res://scripts/vehicle/wheel_state.gd")
const MARK_COUNT := 1800
const PUFF_COUNT := 72
const COLORS := [Color(0.08,0.07,0.08,0.66), Color(0.05,0.10,0.16,0.44),
	Color(0.19,0.29,0.49,0.35), Color(0.82,0.93,1.0,0.34)]

var marks: MultiMesh
var smoke: MultiMesh
var last := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var drawing := [false, false, false, false]
var emission := PackedFloat32Array([0, 0, 0, 0])
var age := PackedFloat32Array()
var puff_surfaces := PackedInt32Array()
var puffs := PackedVector3Array()
var velocities := PackedVector3Array()
var mark_cursor := 0
var puff_cursor := 0
var rng := RandomNumberGenerator.new()
var surface_id := 0
var car: Vehicle

func setup(target: Vehicle) -> void:
	car = target
	car.recovered.connect(break_trails)
	if DisplayServer.get_name() == "headless":
		return
	rng.seed = 8272
	puff_surfaces.resize(PUFF_COUNT)
	age.resize(PUFF_COUNT)
	age.fill(2.0)
	puffs.resize(PUFF_COUNT)
	velocities.resize(PUFF_COUNT)
	marks = _batch(PlaneMesh.new(), MARK_COUNT, false)
	smoke = _batch(QuadMesh.new(), PUFF_COUNT, true)

func _batch(mesh: PrimitiveMesh, count: int, particles: bool) -> MultiMesh:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if particles:
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.billboard_keep_scale = true
		var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var radius := Vector2(x - 31.5, y - 31.5).length() / 31.5
				image.set_pixel(x, y, Color(1, 1, 1, pow(maxf(0.0, 1 - radius * radius), 2) * rng.randf_range(0.89, 1.0)))
		image.generate_mipmaps()
		material.albedo_texture = ImageTexture.create_from_image(image)
	else:
		var texture := Image.create(64, 2, false, Image.FORMAT_RGBA8)
		for x in 64:
			var a := 0.53 if x % 14 < 2 else rng.randf_range(0.8, 1.0)
			texture.fill_rect(Rect2i(x, 0, 1, 2), Color(1, 1, 1, a * smoothstep(0.0, 4.0, minf(x, 63 - x))))
		texture.generate_mipmaps()
		material.albedo_texture = ImageTexture.create_from_image(texture)
		material.render_priority = -1
	mesh.material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.use_colors = true
	batch.instance_count = count
	batch.visible_instance_count = 0
	var visual := MultiMeshInstance3D.new()
	visual.multimesh = batch
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	return batch

func break_trails() -> void:
	drawing.fill(false)
	emission.fill(0.0)

func clear_surface() -> void:
	break_trails()
	mark_cursor = 0
	puff_cursor = 0
	marks.visible_instance_count = 0
	smoke.visible_instance_count = 0
	age.fill(2.0)

func _physics_process(dt: float) -> void:
	if marks == null:
		return
	if surface_id != car.surfaces.index:
		surface_id = car.surfaces.index
		clear_surface()
	for i in 4:
		var w := car.wheels[i]
		var contact := 2 if w.surface == car.surfaces.profiles[2] else surface_id
		var strength := w.skid
		if contact >= 2 and w.grounded:
			strength = maxf(strength, 0.5 * smoothstep(1.0, 6.0, car.speed))
		if strength < 0.08 or not w.grounded:
			drawing[i] = false
			continue
		var point := w.point + w.normal * 0.011
		if not drawing[i]:
			last[i] = point
			drawing[i] = true
		var d := point - last[i]
		var length := d.length()
		if length > 0.16:
			if length < 1.75:
				var basis := Basis(d.normalized().cross(w.normal) * 0.112, w.normal, -d.normalized() * (length + 0.025) * 0.5)
				var tint: Color = COLORS[contact]
				tint.a *= strength
				marks.set_instance_transform(mark_cursor, Transform3D(basis, point - d * 0.5))
				marks.set_instance_color(mark_cursor, tint)
				mark_cursor = (mark_cursor + 1) % MARK_COUNT
				marks.visible_instance_count = mini(MARK_COUNT, marks.visible_instance_count + 1)
			last[i] = point
		emission[i] += strength * dt * 19.0
		if emission[i] >= 1.0:
			emission[i] -= 1.0
			age[puff_cursor] = 0.0
			puff_surfaces[puff_cursor] = contact
			puffs[puff_cursor] = point + Vector3.UP * 0.09
			velocities[puff_cursor] = Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(0.55, 1.4), rng.randf_range(-0.9, 0.9)) + car.linear_velocity * 0.06
			puff_cursor = (puff_cursor + 1) % PUFF_COUNT
			smoke.visible_instance_count = mini(PUFF_COUNT, smoke.visible_instance_count + 1)

func _process(dt: float) -> void:
	if smoke == null:
		return
	for i in smoke.visible_instance_count:
		if age[i] >= 1.0:
			continue
		var contact := puff_surfaces[i]
		age[i] = minf(1.0, age[i] + dt * (0.94 if contact == 0 else 1.55))
		var t := age[i]
		var color := Color(0.87, 0.9, 0.95, 0.39 * (1.0 - t))
		if contact > 0:
			color = Color(0.84, 0.93, 1, (0.44 if contact == 2 else 0.19) * (1.0 - t))
		puffs[i] += velocities[i] * dt
		var scale_m := 0.53 + 2.45 * t
		smoke.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_m), puffs[i]))
		smoke.set_instance_color(i, color)
