extends RefCounted

const SEGMENTS := 292
const STEPS := 6
const SUN := Vector3(-0.74, 0.82, 0.45)

# A single mesh with baked facet lighting keeps all three horizons independent
# of the short-range shadow maps used for the vehicle.
static func build() -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11072
	_ridge(surface, rng, 0.0, 2260.0, 3070.0, 850.0, Color("768dc8"), Color("c4d2ec"))
	_ridge(surface, rng, 2.3, 1740.0, 2310.0, 340.0, Color("4a5e95"), Color("8ba3c5"))
	_ridge(surface, rng, 4.1, 1440.0, 1770.0, 105.0, Color("344974"), Color("627da0"))

	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(material)
	var ridges := MeshInstance3D.new()
	ridges.name = "AlpineRidges"
	ridges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ridges.mesh = surface.commit()
	return ridges


static func _ridge(surface: SurfaceTool, rng: RandomNumberGenerator, phase: float,
		base_radius: float, peak_radius: float, elevation: float,
		shade: Color, sunlit: Color) -> void:
	var vertices := PackedVector3Array()
	var step := TAU / SEGMENTS
	for i in range(SEGMENTS):
		var angle := step * i
		var skyline := 0.62 - 0.19 * cos(angle * 9.0 - phase)
		skyline += 0.105 * sin(angle * 16.0 + phase) + 0.068 * cos(angle * 39.0)
		skyline += 0.048 * sin(angle * 83.0 + phase) + rng.randf_range(-0.048, 0.048)
		var winding := rng.randf_range(-0.9, 0.9)
		var crest := peak_radius + rng.randf_range(-0.035, 0.035) * peak_radius
		for row in range(STEPS + 1):
			var t := float(row) / STEPS
			var azimuth := angle + step * ((1.0 - t) * winding + rng.randf_range(-0.23, 0.23))
			var radius := lerpf(base_radius, crest, t)
			var profile := t * skyline + t * (1.0 - t) * rng.randf_range(-0.35, 0.24)
			var position := Vector3(sin(azimuth) * radius, profile * elevation - 2.0, -cos(azimuth) * radius)
			vertices.append(position)

	for i in range(SEGMENTS):
		var current := i * (STEPS + 1)
		var next := ((i + 1) % SEGMENTS) * (STEPS + 1)
		for j in range(STEPS):
			var a := vertices[current + j]
			var b := vertices[next + j]
			var c := vertices[current + j + 1]
			var d := vertices[next + j + 1]
			_facet(surface, a, b, c, shade, sunlit, elevation)
			_facet(surface, c, b, d, shade, sunlit, elevation)


static func _facet(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		shade: Color, sunlit: Color, elevation: float) -> void:
	var normal := (b - a).cross(c - a).normalized()
	var altitude := (a.y + b.y + c.y) / 3.0
	var lighting := clampf(normal.dot(SUN), 0.0, 1.0)
	var tone := shade.lerp(sunlit, lighting * 0.82)
	if altitude + normal.y * 102.0 > 485.0:
		tone = Color("acbfe3").lerp(Color("fff7e7"), lighting)
	var haze := 1.0 - smoothstep(0.0, elevation * 0.43, altitude)
	surface.set_color(tone.lerp(Color("b4cbe0"), haze * 0.43))
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)
