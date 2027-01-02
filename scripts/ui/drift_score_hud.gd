extends "res://scripts/ui/hud_canvas.gd"
## Drift score readout. The run total and the map record sit in the top-right
## corner, the open chain and its combo under the top centre. Both are drawn
## without a backdrop. Numbers count up toward the real values, and the total
## pulses when a chain is banked.

const DriftScore = preload("res://scripts/effects/drift_score.gd")

## Totals block moved 30% of the logical screen height down from the top edge.
const TOTALS_TOP := 16.0 + 0.3 * 810.0
const CHAIN_TOP := 16.0
const FLASH_TIME := 1.4
const PULSE_TIME := 0.5
## Higher is faster. Numbers close 95% of the gap in about 0.4 s.
const EASE_RATE := 7.0
const SHADOW := Color(0.0, 0.0, 0.0, 0.55)
## Every thousand points the number swells and settles back.
const MILESTONE := 1000
const MILESTONE_TIME := 0.6
const MILESTONE_GROW := 0.4

var _chain := -1
var _combo := -1.0
var _total := -1
var _best := -1
var _active := false
var _flash := 0.0
var _flash_text := ""
var _pulse := 0.0
var _shown_total := 0.0
var _shown_chain := 0.0
var _total_milestone := 0
var _chain_milestone := 0
var _total_pop := 0.0
var _chain_pop := 0.0


func refresh(snapshot: Dictionary) -> void:
	var chain := int(snapshot.get("score_chain", 0))
	var combo := float(snapshot.get("score_combo", 1.0))
	var total := int(snapshot.get("score_total", 0))
	var best := int(snapshot.get("score_best", 0))
	var active := bool(snapshot.get("score_active", false))
	# A larger total means a chain was just banked (the first sample only sets the baseline).
	if _total >= 0 and total > _total:
		_flash = FLASH_TIME
		_flash_text = "+" + DriftScore.format(total - _total)
		_pulse = PULSE_TIME
	if _total < 0:
		_shown_total = total
		_shown_chain = chain
		_total_milestone = total / MILESTONE
		_chain_milestone = chain / MILESTONE
	_chain = chain
	_combo = combo
	_total = total
	_best = best
	_active = active
	queue_redraw()


func _process(dt: float) -> void:
	if _total < 0:
		return
	_shown_total = _ease(_shown_total, _total, dt)
	_shown_chain = _ease(_shown_chain, _chain, dt)
	_flash = maxf(0.0, _flash - dt)
	_pulse = maxf(0.0, _pulse - dt)
	# A counter that passes a new thousand swells. A drop (new run, chain burnt) resets the mark.
	var total_k := floori(_shown_total / MILESTONE)
	if total_k > _total_milestone:
		_total_pop = MILESTONE_TIME
	_total_milestone = total_k
	var chain_k := floori(_shown_chain / MILESTONE)
	if chain_k > _chain_milestone:
		_chain_pop = MILESTONE_TIME
	_chain_milestone = chain_k
	_total_pop = maxf(0.0, _total_pop - dt)
	_chain_pop = maxf(0.0, _chain_pop - dt)
	if not is_equal_approx(_shown_total, _total) or not is_equal_approx(_shown_chain, _chain) or _flash > 0.0 or _pulse > 0.0 or _total_pop > 0.0 or _chain_pop > 0.0:
		queue_redraw()


## 0 at rest, rising to 1 at mid-swell and back to 0 when the pop ends.
static func _swell(remaining: float) -> float:
	if remaining <= 0.0:
		return 0.0
	return sin(PI * (1.0 - remaining / MILESTONE_TIME))


## Moves `current` toward `target` and snaps once the gap is under half a point.
static func _ease(current: float, target: float, dt: float) -> float:
	if absf(target - current) < 0.5:
		return target
	return lerpf(current, target, 1.0 - exp(-EASE_RATE * dt))


func _draw() -> void:
	if _total < 0:
		return
	begin()
	if _total > 0 or _best > 0:
		_draw_totals()
	if _active and _chain >= 1:
		_draw_chain()
	elif _flash > 0.0:
		origin(Vector2(area.x * 0.5, CHAIN_TOP))
		_label(_flash_text, 0.0, 34.0, 28, Color(AMBER, _flash / FLASH_TIME), heavy, HORIZONTAL_ALIGNMENT_CENTER)
	origin(Vector2.ZERO)


func _draw_totals() -> void:
	origin(Vector2(area.x - 24.0, TOTALS_TOP))
	# The total grows by up to 6 px right after a bank and settles back.
	var size := roundi((22 + 6.0 * _pulse / PULSE_TIME) * (1.0 + MILESTONE_GROW * _swell(_total_pop)))
	_label("ОЧКИ", 0.0, 14.0, 12, MUTED, heavy, HORIZONTAL_ALIGNMENT_RIGHT)
	_label(DriftScore.format(roundi(_shown_total)), 0.0, 40.0, size, WHITE, heavy, HORIZONTAL_ALIGNMENT_RIGHT)
	_label("РЕКОРД  " + DriftScore.format(_best), 0.0, 64.0, 14, AMBER, heavy, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_chain() -> void:
	origin(Vector2(area.x * 0.5, CHAIN_TOP))
	_label("ДРИФТ   ·   x%.1f" % _combo, 0.0, 22.0, 16, AMBER, heavy, HORIZONTAL_ALIGNMENT_CENTER)
	var size := roundi(34.0 * (1.0 + MILESTONE_GROW * _swell(_chain_pop)))
	_label("+" + DriftScore.format(roundi(_shown_chain)), 0.0, 60.0, size, WHITE, racing, HORIZONTAL_ALIGNMENT_CENTER)


## Text with a soft dark shadow instead of a backdrop, so it stays readable on snow.
func _label(value: String, x: float, y: float, px: int, color: Color, face: Font, align: HorizontalAlignment) -> void:
	text(value, x + 1.5, y + 1.5, px, SHADOW, face, align)
	text(value, x, y, px, color, face, align)
