extends RefCounted
## Maps that can be picked on the main menu. Index 0 is the default ground.

const MAPS := [
	{"title": "Полигон", "scene": "res://scenes/world/test_ground.tscn"},
	{"title": "Winter Drift", "scene": "res://WinterDriftMap/WinterDriftMap.tscn"},
]
## Key under which the selected index is kept on the root window (survives scene changes).
const META_KEY := "map_index"

static func selected() -> int:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return 0
	return clampi(int(tree.root.get_meta(META_KEY, 0)), 0, MAPS.size() - 1)

static func select(index: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.root.set_meta(META_KEY, posmod(index, MAPS.size()))
