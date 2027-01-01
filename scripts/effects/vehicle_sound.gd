extends Node

const Vehicle = preload("res://scripts/vehicle/vehicle_controller.gd")
const SAMPLE_RATE := 24000
var car: Vehicle
var motor: AudioStreamPlayer
var idle: AudioStreamPlayer
var intake: AudioStreamPlayer
var turbo: AudioStreamPlayer
var _rev := 0.0
var _load := 0.0
var _boost := 0.0
var _release := 0.0
var _was_open := false
var rubber: AudioStreamPlayer
var road: AudioStreamPlayer
var muted := false
var playing := false

func setup(target: Vehicle) -> void:
	car = target
	if DisplayServer.get_name() == "headless":
		return
	_prepare_players()

func _prepare_players() -> void:
	motor = _file_loop(car.spec.engine_sound)
	if not motor:
		motor = _loop(0)
	idle = _file_loop(car.spec.engine_idle_sound)
	intake = _file_loop(car.spec.engine_load_sound)
	turbo = _file_loop(car.spec.turbo_sound)
	rubber = _loop(1)
	road = _loop(2)
	car.recovered.connect(_reset_motor)
	_reset_motor()

func _reset_motor() -> void:
	_rev = car.spec.idle_rpm
	_load = 0.0
	_boost = 0.0
	_release = 0.0
	_was_open = false
	for player in get_children():
		player.volume_db = -80.0
	_set_pitch()

func _set_pitch() -> void:
	motor.pitch_scale = clampf(_rev/maxf(car.spec.engine_sound_rpm,500.0),0.15,3.8)
	if idle:
		idle.pitch_scale = minf(_rev/1500.0,2.0)
	if intake:
		intake.pitch_scale = maxf(_rev/4500.0,0.28)

# A fixed number of firing cycles yields a seamless loop at 3000 RPM.
func _loop(kind: int) -> AudioStreamPlayer:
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
	return _player(sample)

func _player(sample: AudioStreamWAV) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = sample
	player.volume_db = -80.0
	add_child(player)
	return player

# Copy the stream to keep loop metadata local to this vehicle. Godot counts
# sample frames, not bytes, so stereo and mono clips have different strides.
func _file_loop(path: String) -> AudioStreamPlayer:
	if path.is_empty():
		return null
	var source: AudioStreamWAV
	if ResourceLoader.exists(path):
		source = load(path) as AudioStreamWAV
	if not source or source.format not in [AudioStreamWAV.FORMAT_8_BITS, AudioStreamWAV.FORMAT_16_BITS] or source.data.is_empty():
		push_warning("Пропущена запись двигателя. Нужен WAV PCM 8/16 бит — " + path)
		return null
	var sample := source.duplicate() as AudioStreamWAV
	sample.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sample.loop_begin = 0
	var bytes_per_sample := 2 if sample.format == AudioStreamWAV.FORMAT_16_BITS else 1
	sample.loop_end = sample.data.size() / (bytes_per_sample * (2 if sample.stereo else 1))
	return _player(sample)

func _mix_engine(dt: float) -> void:
	var trans := car.drivetrain
	var cut := trans.shift_left > 0.0 or trans.limiter
	var demand := 0.0 if cut else clampf(trans.gas,0.0,1.0)
	_rev = lerpf(_rev,trans.rpm,1.0-exp(-dt*30.0))
	_load = lerpf(_load,demand,1.0-exp(-dt*(49.0 if cut else 21.0)))
	_set_pitch()
	var revs := smoothstep(car.spec.idle_rpm,car.spec.limiter_rpm,_rev)
	var low := 1.0-smoothstep(car.spec.idle_rpm+120.0,2560.0,_rev) if idle else 0.0
	var high := smoothstep(1220.0,3900.0,_rev)
	var flow := high*(0.19+0.81*_load) if intake else 0.0
	var body := (0.17+0.11*revs+0.16*_load)*(1.0-0.71*low)*(1.0-0.32*flow)
	if cut:
		body *= 0.63
		flow *= 0.36
	_gain(motor,body*car.spec.engine_sound_gain,dt,38.0)
	if idle:
		_gain(idle,low*(0.19+0.065*_load),dt,29.0)
	if intake:
		_gain(intake,flow*(0.23+0.14*revs),dt,41.0)
	if turbo:
		# Hitting the rev limiter cuts fuel without closing the throttle.
		_mix_turbo(dt,0.0 if trans.shift_left>0.0 else trans.gas)

func _mix_turbo(dt: float, demand: float) -> void:
	# A lift or an upshift vents only pressure actually built under load.
	var target := smoothstep(2050.0,4650.0,_rev)*demand
	var open := demand>0.38
	if _was_open and not open and _boost>0.26:
		_release = _boost
		_boost *= 0.20
	_was_open = open
	_boost = lerpf(_boost,target,1.0-exp(-dt*(4.4 if open else 9.0)))
	_release *= exp(-dt*5.7)
	turbo.pitch_scale = 0.67+_boost*0.75+_release*0.87
	_gain(turbo,0.043*_boost+0.21*_release,dt,55.0)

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
	_mix_engine(dt)
	rubber.pitch_scale = 0.74 + 0.28 * slip
	road.pitch_scale = 0.52 + car.speed * 0.018
	var squeal := 0.12 if car.surfaces.index < 2 else 0.018
	_gain(rubber, squeal * slip, dt)
	_gain(road, smoothstep(0, 48, car.speed) * 0.13 + (0.09 * slip if car.surfaces.index >= 2 else 0.0), dt)

func _gain(player: AudioStreamPlayer, amount: float, dt: float, rate := 14.0) -> void:
	var gain := lerpf(db_to_linear(player.volume_db), amount, 1.0 - exp(-dt * rate))
	player.volume_db = -80.0 if muted else linear_to_db(maxf(gain, 0.0001))

func shutdown() -> void:
	set_process(false)
	for player in get_children():
		player.stop()
		player.stream = null
