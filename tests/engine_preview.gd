extends SceneTree
## Exercise the same players as the game, including exported resources.
## Run with --audio-driver Dummy at normal wall clock speed, without --fixed-fps.
const EngineAudio = preload("res://scripts/effects/vehicle_sound.gd")
const Car = preload("res://scripts/vehicle/vehicle_controller.gd")
const Gearbox = preload("res://scripts/vehicle/drivetrain.gd")
const IDS := ["s1","toyota_mark2","lada_2106","lada"]
const SECONDS := 4.65
var capture := AudioEffectCapture.new()
var sample_rate := 44100
var mix := PackedByteArray()
var failed := false

func _initialize() -> void:
	call_deferred("_start")
	create_timer(50.0,true).timeout.connect(func(): quit(2))

func _start() -> void:
	sample_rate = int(AudioServer.get_mix_rate())
	capture.buffer_length = 1.0
	AudioServer.add_bus_effect(0,capture)
	for id in IDS:
		await _record(id)
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	if capture.get_discarded_frames()>0:
		printerr("FAIL  Audio buffer overrun")
		failed = true
	var out := OS.get_environment("MITYATA_ENGINE_DEMO")
	if not out.is_empty():
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = sample_rate
		wav.data = mix
		if wav.save_to_wav(out)!=OK:
			failed = true
	print("Engine mix ", "FAILED" if failed else "OK")
	quit(1 if failed else 0)

func _record(id: String) -> void:
	var car := Car.new()
	car.spec = load("res://resources/vehicles/"+id+".tres")
	car.drivetrain = Gearbox.new(car.spec)
	var sound := EngineAudio.new()
	root.add_child(sound)
	sound.setup(car)
	if not sound.motor:
		sound._prepare_players()
	if not sound.idle or not sound.intake or (id=="toyota_mark2")!=(sound.turbo!=null):
		printerr("FAIL  Missing layer for ", id)
		failed = true
	var frames := int(SECONDS*sample_rate)
	var offset := mix.size()
	mix.resize(offset+2*frames)
	var count := 0
	var peak := 0.0
	var square := 0.0
	capture.clear_buffer()
	while count<frames:
		var t := float(count)/sample_rate
		_sweep(car,t)
		await process_frame
		var n := mini(capture.get_frames_available(),frames-count)
		if n<=0:
			continue
		var audio := capture.get_buffer(n)
		for frame in audio:
			var sample := 0.5*(frame.x+frame.y)
			peak = maxf(peak,absf(sample))
			square += sample*sample
			var trim := smoothstep(0.0,0.035,float(count)/sample_rate)*smoothstep(0.12,0.35,float(frames-count)/sample_rate)
			mix.encode_s16(offset+count*2,roundi(clampf(sample*trim,-1,1)*32767.0))
			count += 1
	sound.shutdown()
	await create_timer(0.16,true).timeout
	sound.free()
	car.free()
	var rms := sqrt(square/count)
	print("Motor %s peak %.3f RMS %.3f" % [id,peak,rms])
	if rms<0.015 or peak>0.96:
		printerr("FAIL  Audio level ",id)
		failed = true

func _sweep(car: Car,t: float) -> void:
	var box := car.drivetrain
	var start := car.spec.idle_rpm
	var high := car.spec.limiter_rpm*0.9
	box.gas = float(t>=0.68 and t<3.36)
	box.shift_left = maxf(0,2.38-t) if t>=2.19 else 0.0
	if t<2.19:
		box.rpm = lerpf(start,high,smoothstep(0.68,2.28,t))
	elif t<2.38:
		box.rpm = lerpf(high,high*0.63,smoothstep(2.19,2.38,t))
	elif t<3.36:
		box.rpm = lerpf(high*0.63,high*0.96,smoothstep(2.38,3.54,t))
	else:
		box.rpm = lerpf(high*0.94,start,smoothstep(3.36,4.41,t))
