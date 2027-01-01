extends "res://scripts/ui/hud_canvas.gd"
## Drift score readout: the open chain and combo under the top centre, the run
## total and the map record in the top-right corner, and a short "+N" flash
## when a chain is banked.

const DriftScore = preload("res://scripts/effects/drift_score.gd")

const TOTALS_SIZE := Vector2(196, 64)
const CHAIN_HEIGHT := 78.0
const FLASH_TIME := 1.4

var _chain := -1
var _combo := -1.0
var _total := -1
var _best := -1
var _active := false
var _flash := 0.0
var _flash_text := ""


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
	if chain == _chain and is_equal_approx(combo, _combo) and total == _total and best == _best and active == _active and _flash <= 0.0:
		return
	_chain = chain
	_combo = combo
	_total = total
	_best = best
	_active = active
	queue_redraw()


func _process(dt: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt)
		queue_redraw()


func _draw() -> void:
	if _total < 0:
		return
	begin()
	if _total > 0 or _best > 0:
		_draw_totals()
	if _active and _chain >= 1:
		_draw_chain()
	elif _flash > 0.0:
		origin(Vector2(area.x * 0.5, 16.0))
		text(_flash_text, 0.0, 34.0, 28, Color(AMBER, _flash / FLASH_TIME), heavy, HORIZONTAL_ALIGNMENT_CENTER)
	origin(Vector2.ZERO)


func _draw_totals() -> void:
	origin(Vector2(area.x - TOTALS_SIZE.x - 24.0, 16.0))
	card(Rect2(Vector2.ZERO, TOTALS_SIZE), PANEL, 12.0)
	text("ОЧКИ", 16.0, 22.0, 12, MUTED, heavy)
	text(DriftScore.format(_total), 16.0, 48.0, 22, WHITE, heavy)
	text("РЕКОРД", 110.0, 22.0, 12, MUTED, heavy)
	text(DriftScore.format(_best), 110.0, 48.0, 18, AMBER, heavy)


func _draw_chain() -> void:
	origin(Vector2(area.x * 0.5, 16.0))
	var label := "ДРИФТ   ·   x%.1f" % _combo
	var width := heavy.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 44.0
	card(Rect2(-width * 0.5, 0.0, width, CHAIN_HEIGHT), PANEL, 12.0)
	text(label, 0.0, 22.0, 16, AMBER, heavy, HORIZONTAL_ALIGNMENT_CENTER)
	text("+" + DriftScore.format(_chain), 0.0, 60.0, 34, WHITE, racing, HORIZONTAL_ALIGNMENT_CENTER)
