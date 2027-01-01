extends RefCounted

# Maps that can be picked in the main menu. The chosen scene is stored with
# Engine.set_meta("selected_map", scene) when a run starts and loaded by main.gd.
# Every map scene must provide the ground interface used by main.gd:
# set_surface, set_markings, set_vehicle_pose and set_bumps.
const MAPS := [
	{"id": "touge", "title": "Горный серпантин", "short": "Серпантин",
		"scene": "res://scenes/world/touge_track.tscn"},
	{"id": "forest_drift", "title": "Лесной дрифт", "short": "Лесной дрифт",
		"scene": "res://scenes/world/forest_drift_track.tscn"},
	{"id": "winter_drift", "title": "Winter Drift (заготовка)", "short": "Winter (заготовка)",
		"scene": "res://scenes/world/winter_drift_map.tscn"},
]
const META_KEY := "selected_map"
const DEFAULT_SCENE := "res://scenes/world/touge_track.tscn"
