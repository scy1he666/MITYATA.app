class_name UiTween
extends RefCounted
## Keeps one live Tween per (owner, key). Starting a new tween on the same key kills the old one,
## so animations never fight each other. Call kill_all() in the owner's _exit_tree().
## Tweens come from owner.create_tween(), so Godot also stops them when the owner is freed.

const META_KEY := &"ui_tweens"


## Kills the tween stored under `key` on `owner`, creates a new one, and lets `build` add steps to it.
static func replace(owner: Node, key: StringName, build: Callable) -> Tween:
	var store: Dictionary = owner.get_meta(META_KEY, {})
	var old: Tween = store.get(key, null)
	if old != null and old.is_valid():
		old.kill()
	var tw := owner.create_tween()
	build.call(tw)
	store[key] = tw
	owner.set_meta(META_KEY, store)
	return tw


## Kills every tween that `owner` still tracks. Call from _exit_tree() or before a screen is hidden.
static func kill_all(owner: Node) -> void:
	if not owner.has_meta(META_KEY):
		return
	var store: Dictionary = owner.get_meta(META_KEY)
	for tw in store.values():
		var t := tw as Tween
		if t != null and t.is_valid():
			t.kill()
	store.clear()
