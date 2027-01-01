extends SceneTree
## Offline foliage mask. Red is snow coverage, green is needle luminance.
## Run with Godot --headless --script res://tools/winter_branch.gd and reimport.
const SIZE := 512
var mask := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
var rng := RandomNumberGenerator.new()

func stroke(a: Vector2, b: Vector2, radius: float, color: Color) -> void:
	var steps := ceili(a.distance_to(b)) + 1
	for i in steps:
		var p := Vector2i(a.lerp(b, float(i) / steps))
		var r := int(radius * (1.0 - 0.6 * i / steps))
		mask.fill_rect(Rect2i(p - Vector2i(r,r), Vector2i.ONE * (2*r+1)), color)

func _initialize() -> void:
	rng.seed = 306
	var bark := Color(0,0.12,0)
	stroke(Vector2(1,256),Vector2(490,256), 6, bark)
	var clumps := []
	for i in 43:
		var t := i / 43.0
		var side := 1.0 if i%2 else -1.0
		var base := Vector2(9 + t*458, rng.randf_range(250,262))
		var dim := (1.0-t)*0.84 + 0.13
		var tip := base + Vector2(122,side*rng.randf_range(122,216))*dim
		stroke(base,tip,3,bark)
		for j in 17:
			var root_pos := base.lerp(tip, j/17.0)
			var direction := (tip-base).normalized().rotated(rng.randf_range(-1,1))
			var length := (dim+0.32)*rng.randf_range(27,61)
			var end := root_pos + direction * length
			var light := rng.randf_range(0.25,1)
			stroke(root_pos,end, 2,Color(0,light*0.7,0))
			for n in 26:
				var p := root_pos.lerp(end,n/26.0)
				var q := p + direction.rotated(rng.randf_range(-1.3,1.3))*rng.randf_range(4,14)
				stroke(p,q,0,Color(0,light*rng.randf_range(0.4,1),0))
			if rng.randf() < 0.64:
				clumps.append([root_pos,root_pos.lerp(end,0.65),rng.randf_range(4,13)*dim+1])
	for c in clumps:
		var amount := rng.randf_range(0.57,1.0)
		stroke(c[0],c[1],c[2]+1,Color(amount*0.45,0.3,0))
		stroke(c[0],c[1],c[2],Color(amount,0.5,0))
		for dot in 10:
			var p: Vector2 = c[0].lerp(c[1],rng.randf()) + Vector2.from_angle(rng.randf()*TAU)*float(c[2])
			stroke(p,p,1,Color(amount,0.5,0))
	var path := OS.get_environment("BRANCH_OUTPUT")
	if path.is_empty():
		path = "res://WinterDriftMap/textures/spray.png"
	quit(mask.save_png(path))
