extends RefCounted
## CarX-style drift scoring.
##
## Points accumulate while the car is sideways above the speed threshold. The
## combo multiplier grows with an uninterrupted chain and the unbanked points
## are lost when the car is reset or crashes. Points are banked into the run
## total shortly after the drift ends, so a chain has to be finished cleanly.
##
## The best run total is stored per map in `user://drift_score.cfg`.

signal new_record(points: int)
signal chain_lost(points: int)

const PATH := "user://drift_score.cfg"
const SECTION := "best"
## Seconds a chain survives without drifting before it is banked.
const GRACE := 1.4
const MIN_ANGLE := 8.0
const MIN_SPEED := 25.0
## Angles above this still pay, but stop increasing the rate.
const MAX_ANGLE := 45.0
## Seconds of chain needed to raise the multiplier by one.
const COMBO_TIME := 2.5
const COMBO_MAX := 5.0
## Points per second = speed * angle / RATE_DIVISOR * combo.
const RATE_DIVISOR := 10.0

## Live balance, defaults come from the constants above. The tuning panel
## writes it through set_balance().
var balance := {
	"grace": GRACE, "min_angle": MIN_ANGLE, "min_speed": MIN_SPEED, "max_angle": MAX_ANGLE,
	"combo_time": COMBO_TIME, "combo_max": COMBO_MAX, "rate": 1.0,
}
var map_index := 0
var total := 0
var chain := 0.0
var combo := 1.0
var chain_time := 0.0
var grace := 0.0
var drifting := false
var best := 0
var _recorded := false
var _path: String
var _config := ConfigFile.new()
var _read_error := OK


func _init(path := PATH) -> void:
	_path = path
	_read_error = _config.load(_path)
	best = 0


## Starts a fresh run on a map. The previous run total is discarded, the best
## score for this map is loaded from disk.
func set_balance(values: Dictionary) -> void:
	balance.merge(values, true)


func start_run(index: int) -> void:
	map_index = index
	total = 0
	chain = 0.0
	combo = 1.0
	chain_time = 0.0
	grace = 0.0
	drifting = false
	_recorded = false
	best = _load_best()


## Feeds one physics step. `angle_deg` is the signed drift angle and
## `speed_kmh` the speed shown on the dashboard.
func update(dt: float, angle_deg: float, speed_kmh: float) -> void:
	if dt <= 0.0:
		return
	if absf(angle_deg) >= balance.min_angle and speed_kmh >= balance.min_speed:
		grace = balance.grace
		if not drifting:
			drifting = true
			if chain_time <= 0.0:
				combo = 1.0
		chain_time += dt
		combo = clampf(1.0 + chain_time / balance.combo_time, 1.0, balance.combo_max)
		var angle_factor := clampf(absf(angle_deg), 0.0, balance.max_angle)
		chain += speed_kmh * angle_factor / RATE_DIVISOR * combo * dt * balance.rate
		return
	if drifting or grace > 0.0:
		grace -= dt
		if grace <= 0.0:
			_bank()


## A reset or a crash burns the unbanked chain. The run total is kept.
func on_reset() -> void:
	if chain >= 1.0:
		chain_lost.emit(roundi(chain))
	chain = 0.0
	combo = 1.0
	chain_time = 0.0
	grace = 0.0
	drifting = false


## Leaves the run: bank whatever is still open, then clear the run total.
func finish_run() -> void:
	if drifting or grace > 0.0:
		_bank()
	total = 0
	chain = 0.0
	combo = 1.0
	chain_time = 0.0
	grace = 0.0
	drifting = false
	_recorded = false


func _bank() -> void:
	var points := roundi(chain)
	total += points
	chain = 0.0
	combo = 1.0
	chain_time = 0.0
	grace = 0.0
	drifting = false
	if total > best:
		best = total
		_save_best()
		if not _recorded:
			_recorded = true
			new_record.emit(best)


func _load_best() -> int:
	if _read_error != OK:
		return 0
	return int(_config.get_value(SECTION, str(map_index), 0))


func _save_best() -> void:
	_config.set_value(SECTION, str(map_index), best)
	if _config.save(_path) != OK:
		push_warning("Не удалось сохранить рекорд дрифта")


## Points with a thin thousands separator, for the HUD and toasts.
static func format(points: int) -> String:
	var text := str(absi(points))
	var out := ""
	while text.length() > 3:
		out = " " + text.substr(text.length() - 3) + out
		text = text.substr(0, text.length() - 3)
	return ("-" if points < 0 else "") + text + out
