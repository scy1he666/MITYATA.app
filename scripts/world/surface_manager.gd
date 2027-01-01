extends RefCounted

const Surface = preload("res://scripts/world/surface_profile.gd")
var profiles := [
	load("res://resources/surfaces/dry.tres"), load("res://resources/surfaces/wet.tres"),
	load("res://resources/surfaces/snow.tres"), load("res://resources/surfaces/ice.tres")
]

var index := 0
var current: Surface = profiles[0]

func select(id: int) -> bool:
	if id < 0 or id >= profiles.size() or not profiles[id] or not profiles[id].valid():
		return false
	index = id
	current = profiles[id]
	return true

func at(collider: Object) -> Surface:
	if collider and collider.has_meta(&"surface_id"):
		var id := int(collider.get_meta(&"surface_id"))
		if id >= 0 and id < profiles.size() and profiles[id] and profiles[id].valid():
			return profiles[id]
	return current
