extends SceneTree

const EngineSounds = preload("res://tests/unit/engine_sounds.gd")
const Units = preload("res://tests/unit/vehicle_tests.gd")
const DriftTests = preload("res://tests/unit/drift_score_tests.gd")
const Track = preload("res://tests/integration/track_tests.gd")

const Garage = preload("res://tests/integration/garage_tests.gd")

var checked := 0
var failures := 0

func _initialize() -> void:
	create_timer(600.0, true).timeout.connect(func(): quit(1))
	call_deferred("_start")

func check(condition: bool, label: String) -> void:
	checked += 1
	if not condition:
		failures += 1
		printerr("FAIL  ", label)

func _start() -> void:
	Units.new().run(check)
	EngineSounds.new().run(check)
	DriftTests.new().run(check)
	print("Unit checks: ", checked)
	var track := Track.new()
	root.add_child(track)
	await track.run(check)
	track.free()
	var garage := Garage.new()
	root.add_child(garage)
	await garage.run(check)
	garage.free()
	print("Total checks: %d, failures: %d" % [checked, failures])
	quit(1 if failures or checked < 150 else 0)
