extends SceneTree
## Verify the baked physics space, not just generated vertex coordinates.
const Game = preload("res://scenes/main.tscn")
const Catalog = preload("res://scripts/world/map_catalog.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_start")
	create_timer(290.0,true).timeout.connect(func(): quit(2))

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures<=10:
			printerr("FAIL ",label)

func _start() -> void:
	Catalog.select(1)
	var game = Game.instantiate()
	game.get_node("MityataS1").settings_path = "user://winter_check_%d.cfg" % OS.get_process_id()
	root.add_child(game)
	var map = game.ground
	var car = game.car
	await physics_frame
	await physics_frame
	var space := root.world_3d.direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	var road = map.get_node("Road")
	var sides := [map.get_node("Bank0"),map.get_node("Bank1")]
	for i in map.ROAD_POINTS.size():
		check(map.centerline[i*map.SUBDIVISIONS].is_equal_approx(map.ROAD_POINTS[i]),"Original spline knot %d" % i)
	for i in range(1,map.centerline.size()):
		# True mid-edge points, including samples 2 cm either side of the seam.
		var p: Vector3 = (map.centerline[i-1]+map.centerline[i])*0.5
		var right: Vector3 = (map.sides[i-1]+map.sides[i])*0.5
		for x in [-8.0,-6.14,-6.02,-6.0,-5.98,-3.0,0.0,3.0,5.98,6.0,6.02,6.14,8.0]:
			var at: Vector3 = p+right*x
			ray.from = at+Vector3.UP*3.0
			ray.to = at+Vector3.DOWN
			var hit := space.intersect_ray(ray)
			var label := "segment %d offset %.2f" % [i,x]
			check(not hit.is_empty(), "Missing hit "+label)
			if hit.is_empty():
				continue
			if absf(x)<6.0:
				check(hit.collider==road and absf(hit.position.y-map.ROAD_Y)<0.001 and hit.normal.y>0.999,"Road "+label)
			elif absf(x)==6.0:
				check(absf(hit.position.y-map.ROAD_Y)<0.002,"Seam "+label)
			else:
				check(hit.collider==sides[int(x>0)] and hit.position.y>=map.ROAD_Y-0.002,"Snowbank "+label)
	for i in 45:
		await physics_frame
	check(car.surfaces.index==2,"Snow from start")
	check(car.global_position.distance_to(map.start_pose().origin)<0.02,"Level start")
	for wheel in car.wheels:
		check(wheel.grounded and wheel.surface==car.surfaces.current,"Tyre starts on snow")
	game.set_physics_process(false)
	car.controls.throttle = 1.0
	for i in 230:
		await physics_frame
	var progress: Vector3 = car.global_position-map.start_pose().origin
	print("Snow launch: %.2f km/h after 230 ticks, %.2f m" % [car.speed*3.6,progress.length()])
	check(car.speed>2 and progress.dot(-map.start_pose().basis.z)>2,"Snow launch follows the track")
	car.controls.clear()
	game.set_physics_process(true)
	game.act("reset")
	for i in 10:
		await physics_frame
	check(car.speed<0.6 and car.global_position.distance_to(map.start_pose().origin)<0.04,"Reset while accelerating")
	if DisplayServer.get_name()=="headless":
		await _drive_route(game)
	game.act("surface_0")
	check(car.surfaces.at(road)==car.surfaces.profiles[0] and car.surfaces.at(sides[0])==car.surfaces.profiles[2],"Independent snow verge grip")
	game.act("bumps")
	check(not game.bumps,"Winter road stays flat")
	car.global_position = Vector3(312,5,0)
	for i in 7:
		await physics_frame
	check(car.global_position.distance_to(map.start_pose().origin)<0.04,"Map edge recovery")
	check(car.global_transform.basis.z.dot(map.start_pose().basis.z)>0.999,"Restored heading")
	print("Winter checks: %d, failures: %d, length: %.1f m" % [checks,failures,map.metres[-1]])
	game.audio.shutdown()
	# As in the pause menu, let the audio mixer release the retired streams.
	if DisplayServer.get_name()!="headless":
		await create_timer(0.35,true).timeout
	game.free()
	quit(0 if failures==0 else 1)

# Feed the regular steering and pedals. No teleports or overrides of the
# rigid body's pose, speed, tyre force, or suspension along the route.
func _drive_route(game: Node3D) -> void:
	var car = game.car
	var map = game.ground
	var path: Array[Vector3] = map.centerline
	var last := path.size()-1
	var nearest := 8
	var worst := 0.0
	var lost_contact := 0
	var ticks := 0
	game.set_physics_process(false)
	for tick in 30000:
		var pose: Transform3D = car.global_transform
		var p := pose.origin
		while nearest<last and p.distance_squared_to(path[nearest+1])<p.distance_squared_to(path[nearest]):
			nearest += 1
		var error := absf((p-path[nearest]).dot(map.sides[nearest]))
		worst = maxf(worst,error)
		for wheel in car.wheels:
			if not wheel.grounded:
				lost_contact += 1
		if nearest==last or error>5.0 or p.distance_to(path[nearest])>6.0:
			break
		var target := nearest+1
		while target<last and map.metres[target]-map.metres[nearest]<8.0:
			target += 1
		var local := pose.inverse()*path[target]
		var steering := atan2(-2.0*car.spec.wheelbase*local.x,maxf(4.0,local.length_squared()))
		var available: float = deg_to_rad(car.spec.max_lock_deg)/(1.0+0.0075*car.speed*car.speed)
		car.controls.steer = clampf(steering/available,-1.0,1.0)
		car.controls.throttle = clampf(0.20*(7.2-car.speed),0.0,0.28)
		ticks += 1
		await physics_frame
	print("Winter drive: %d/%d, %.1f s, max offset %.2f m, lost contacts %d" % [nearest,last,ticks/120.0,worst,lost_contact])
	check(nearest==last and worst<3.0,"Drive the entire route on snow")
	check(lost_contact==0,"All four tyres remain on the flat surface")
	car.controls.clear()
	game.set_physics_process(true)
	game.act("reset")
	for tick in 12:
		await physics_frame
