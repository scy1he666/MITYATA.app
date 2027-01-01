extends RefCounted

const EngineAudio = preload("res://scripts/effects/vehicle_sound.gd")
const Vehicle = preload("res://scripts/vehicle/vehicle_controller.gd")
const Gearbox = preload("res://scripts/vehicle/drivetrain.gd")

func run(check: Callable) -> void:
	var recordings := []
	for id in ["s1","toyota_mark2","lada_2106","lada"]:
		var car := Vehicle.new()
		car.spec = load("res://resources/vehicles/"+id+".tres")
		car.drivetrain = Gearbox.new(car.spec)
		var sound := EngineAudio.new()
		sound.car = car
		sound._prepare_players()
		var layers := [sound.motor,sound.idle,sound.intake]
		check.call((sound.turbo!=null)==(id=="toyota_mark2"), id+" turbo assignment")
		if sound.turbo:
			layers.append(sound.turbo)
		for player in layers:
			check.call(player!=null,id+" loaded layer")
			if not player:
				continue
			var sample: AudioStreamWAV = player.stream
			check.call(sample.loop_end>0 and sample.loop_end==sample.data.size()/2 and sample.loop_mode==AudioStreamWAV.LOOP_FORWARD,id+" complete PCM loop")
			check.call(not recordings.has(sample.data),id+" unique recording")
			recordings.append(sample.data)
		if sound.idle and sound.intake:
			var box := car.drivetrain
			sound._mix_engine(0.5)
			check.call(sound.idle.volume_db>sound.motor.volume_db and sound.intake.volume_db<-65, id+" idle blend")
			box.gas = 1.0
			box.rpm = 5100
			sound._mix_engine(1.0)
			check.call(sound.idle.volume_db<-65 and sound.intake.volume_db>-20, id+" under load")
			check.call(is_equal_approx(sound.motor.pitch_scale,box.rpm/car.spec.engine_sound_rpm),id+" calibrated pitch")
			box.limiter = true
			sound._mix_engine(0.06)
			check.call(sound._load<0.08 and sound._release==0,id+" limiter cuts fuel without venting boost")
			box.limiter = false
			sound._mix_engine(0.25)
			box.shift_left = 0.1
			sound._mix_engine(0.05)
			check.call(sound._load<0.1 and sound.intake.volume_db<-18,id+" shift cut")
			check.call((sound._release>0.4)==(id=="toyota_mark2"),id+" pressure release")
			sound.muted = true
			sound._mix_engine(0.05)
			for player in layers:
				check.call(player.volume_db<=-79,id+" muted layer")
			sound.muted = false
			car.recovered.emit()
			check.call(sound._boost==0 and sound._release==0 and sound._rev==car.spec.idle_rpm,id+" clean recovery")
		sound.shutdown()
		sound.free()
		car.free()
