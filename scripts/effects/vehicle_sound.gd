extends Node

const Vehicle = preload("res://scripts/vehicle/vehicle_controller.gd")
const SAMPLE_RATE := 24000
var car: Vehicle
var motor: AudioStreamPlayer
var rubber: AudioStreamPlayer
var road: AudioStreamPlayer
var muted := false
var playing := false

func setup(target: Vehicle) -> void:
	car = target
	if DisplayServer.get_name() == "headless":
		return
	motor = _loop(0)
	rubber = _loop(1)
	road = _loop(2)

# A fixed number of firing cycles yields a seamless loop at 3000 RPM.
func _loop(kind: int) -> AudioStreamPlayer:
	if kind == 0 and car.spec.engine_sound != "" and ResourceLoader.exists(car.spec.engine_sound):
		return _file_loop(car.spec.engine_sound)
	var sample := AudioStreamWAV.new()
	sample.mix_rate = SAMPLE_RATE
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sample.loop_end = SAMPLE_RATE
	var pcm := PackedByteArray()
	pcm.resize(2 * SAMPLE_RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 289 + kind
	var filtered := 0.0
	for i in SAMPLE_RATE:
		var t := TAU * float(i) / SAMPLE_RATE
		var noise := rng.randf_range(-1.0, 1.0)
		filtered = lerpf(filtered, noise, 0.23)
		var value := filtered
		if kind == 0:
			var cycle := 100.0 * t + 0.115 * sin(t * 25.0) + 0.12 * sin(t * 7.0)
			var pulse := maxf(0.0, cos(cycle))
			value = 0.19 * sin(50.0 * t) + 0.39 * sin(cycle) + 0.24 * sin(2 * cycle + 0.65)
			value += 0.095 * sin(3 * cycle + 1.03) + 0.073 * sin(6 * cycle) + (0.17 + pulse * 0.35) * filtered
		elif kind == 1:
			var phase := 1015.0 * t + 2.3 * sin(19.0 * t) + 5.0 * sin(t * 5.0)
			value = filtered * 0.72 + (0.24 + 0.21 * filtered) * sin(phase) + 0.13 * sin(phase + 223 * t)
		pcm.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 30000))
	sample.data = pcm
	var player := AudioStreamPlayer.new()
	player.stream = sample
	player.volume_db = -70
	add_child(player)
	return player

# Loads a prepared loop. The file is imported without loop points, so they are set here.
func _file_loop(path: String) -> AudioStreamPlayer:
	var sample := (load(path) as AudioStreamWAV).duplicate() as AudioStreamWAV
	sample.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sample.loop_begin = 0
	sample.loop_end = sample.data.size() / 2
	var player := AudioStreamPlayer.new()
	player.stream = sample
	player.volume_db = -70
	add_child(player)
	return player


func _process(dt: float) -> void:
	if motor == null:
		return
	if not playing:
		if Engine.get_process_frames() == 0:
			return
		for player in get_children():
			player.play()
		playing = true
	var slip := 0.0
	for w in car.wheels:
		slip = maxf(slip, w.skid)
	var trans := car.drivetrain
	var rpm := trans.rpm / car.spec.limiter_rpm
	motor.pitch_scale = lerpf(motor.pitch_scale, trans.rpm / 3000.0, 1.0 - exp(-dt * 23.0))
	rubber.pitch_scale = 0.74 + 0.28 * slip
	road.pitch_scale = 0.52 + car.speed * 0.018
	var squeal := 0.12 if car.surfaces.index < 2 else 0.018
	_gain(motor, 0.11 + 0.12 * rpm + 0.14 * trans.gas, dt)
	_gain(rubber, squeal * slip, dt)
	_gain(road, smoothstep(0, 48, car.speed) * 0.13 + (0.09 * slip if car.surfaces.index >= 2 else 0.0), dt)

func _gain(player: AudioStreamPlayer, amount: float, dt: float) -> void:
	var gain := lerpf(db_to_linear(player.volume_db), amount, 1.0 - exp(-dt * 14.0))
	player.volume_db = -80.0 if muted else linear_to_db(maxf(gain, 0.0001))

func shutdown() -> void:
	set_process(false)
	for player in get_children():
		player.stop()
		player.stream = null
