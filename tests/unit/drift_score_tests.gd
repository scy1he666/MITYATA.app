extends RefCounted

const DriftScore = preload("res://scripts/effects/drift_score.gd")
const Tuning = preload("res://scripts/vehicle/tuning.gd")
const Settings = preload("res://scripts/game_settings.gd")

const DT := 1.0 / 120.0
const TEST_PATH := "user://test_drift_score.cfg"

func run(check: Callable) -> void:
	DirAccess.remove_absolute(TEST_PATH)

	check.call(DriftScore.format(0) == "0", "score format zero")
	check.call(DriftScore.format(-5) == "-5", "score format negative")
	check.call(DriftScore.format(1234567) == "1 234 567", "score format thousands")

	# Below the angle or speed thresholds nothing is earned.
	var idle := DriftScore.new(TEST_PATH)
	idle.start_run(0)
	for i in 240:
		idle.update(DT, 4.0, 100.0)
		idle.update(DT, 20.0, 10.0)
	check.call(is_zero_approx(idle.chain) and idle.total == 0, "no points below thresholds")

	# Sideways at speed earns points and the chain grows, but nothing is banked yet.
	var score := DriftScore.new(TEST_PATH)
	score.start_run(0)
	for i in 120:
		score.update(DT, 20.0, 100.0)
	check.call(score.chain > 0.0, "drift adds to chain")
	check.call(score.total == 0, "chain not banked while drifting")
	check.call(score.combo > 1.0 and score.combo <= DriftScore.COMBO_MAX, "combo rises during chain")

	# Holding the drift long enough reaches the combo cap.
	for i in 120 * 5:
		score.update(DT, 20.0, 100.0)
	check.call(is_equal_approx(score.combo, DriftScore.COMBO_MAX), "combo capped")

	# A crash or reset burns the open chain and reports it.
	var lost := []
	score.chain_lost.connect(func(points: int): lost.append(points))
	var before := score.chain
	score.on_reset()
	check.call(lost.size() == 1 and lost[0] == roundi(before), "reset emits burnt chain")
	check.call(score.chain == 0.0 and score.combo == 1.0, "reset clears chain and combo")
	check.call(score.total == 0, "reset keeps run total")

	# A clean drift that ends is banked after the grace period.
	var records := []
	score.new_record.connect(func(points: int): records.append(points))
	for i in 120:
		score.update(DT, 25.0, 90.0)
	var earned := score.chain
	for i in 120 * 2:
		score.update(DT, 0.0, 90.0)
	check.call(score.chain == 0.0 and score.total == roundi(earned), "chain banked after grace")
	check.call(score.best == score.total and records.size() == 1, "new record emitted once")
	check.call(FileAccess.file_exists(TEST_PATH), "best score saved")

	# A new run on the same map loads the saved record and starts from zero.
	var reloaded := DriftScore.new(TEST_PATH)
	reloaded.start_run(0)
	check.call(reloaded.best == score.best and reloaded.total == 0, "best score reloads per map")
	reloaded.start_run(1)
	check.call(reloaded.best == 0, "records are per map")

	# Leaving the run banks the open chain.
	reloaded.start_run(0)
	for i in 240:
		reloaded.update(DT, 30.0, 80.0)
	reloaded.finish_run()
	check.call(reloaded.total == 0 and reloaded.chain == 0.0, "finish clears run")
	check.call(reloaded.best > score.best, "finish banks open chain into record")

	DirAccess.remove_absolute(TEST_PATH)

	# Balance set from the tuning panel changes the engine and survives a restart.
	var capped := DriftScore.new(TEST_PATH)
	capped.set_balance({"combo_max": 3.0})
	capped.start_run(0)
	for i in 120 * 10:
		capped.update(DT, 20.0, 100.0)
	check.call(is_equal_approx(capped.combo, 3.0), "balance caps combo")
	DirAccess.remove_absolute(TEST_PATH)

	var settings_path := "user://test_score_settings.cfg"
	DirAccess.remove_absolute(settings_path)
	var tuning := Tuning.new(Settings.new(settings_path))
	check.call(is_equal_approx(tuning.score_balance().combo_max, DriftScore.COMBO_MAX), "score balance defaults")
	check.call(is_equal_approx(tuning.score_balance().rate, 1.0), "score rate default is 1")
	tuning.edit(tuning.index_of("score_combo_max"), 3.0)
	tuning.edit(tuning.index_of("score_rate"), 150.0)
	check.call(tuning.dirty(), "score edit marks panel dirty")
	check.call(tuning.save(), "score save succeeds")
	var reopened := Tuning.new(Settings.new(settings_path))
	check.call(is_equal_approx(reopened.score_balance().combo_max, 3.0), "score combo persisted")
	check.call(is_equal_approx(reopened.score_balance().rate, 1.5), "score rate persisted as multiplier")
	check.call(Settings.new(settings_path).load_score().has("score_combo_max"), "score stored in its own section")
	DirAccess.remove_absolute(settings_path)
