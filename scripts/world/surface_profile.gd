extends Resource

@export var title := "Асфальт"
@export var peak := 1.10
@export var sliding := 0.85
@export var rolling := 0.015
@export var slip_scale := 1.0

func valid() -> bool:
	return peak >= sliding and sliding > 0.0 and rolling >= 0.0 and slip_scale > 0.0 \
		and is_finite(peak + sliding + rolling + slip_scale)
