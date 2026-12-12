class_name PvP
extends RefCounted
## Player-vs-player rules, read from the current minigame scene (duck-typed, root = MinigameBase).
## Optional overrides on the minigame: can_hit(a_key, b_key) -> bool (teams), on_player_dead(key).

const STUN := 0.8
const MAX_DIST := 4.5  ## host-side sanity limit between attacker and victim


static func scene() -> Node:
	return (Engine.get_main_loop() as SceneTree).current_scene


static func key_of(n: Node) -> int:
	var s := String(n.name)
	return int(s.substr(1)) if s.begins_with("P") else -1


static func is_minigame(mg: Node) -> bool:
	return mg != null and mg.has_method("eliminate")


static func uses_hp() -> bool:
	var mg := scene()
	return is_minigame(mg) and mg.get("uses_hp") == true


static func can_hit(a: int, b: int) -> bool:
	var mg := scene()
	if not is_minigame(mg) or a == b or a < 0 or b < 0:
		return false
	if mg.has_method("can_hit"):
		return bool(mg.call("can_hit", a, b))
	return mg.get("friendly_fire") == true


static func on_dead(key: int) -> void:
	var mg := scene()
	if not is_minigame(mg):
		return
	if mg.has_method("on_player_dead"):
		mg.call("on_player_dead", key)
	else:
		mg.call("eliminate", key)
