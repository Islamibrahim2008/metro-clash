class_name Enemy1
extends EnemyBase
## Calisthenics fighter: kicks, spins, slide, handspring, backflip counter, cartwheel dodge.
var _last := ""

func _init() -> void:
	max_hp = 40
	walk_speed = 2.6
	run_speed = 4.4
	engage_range = 5.5
	hits_to_knockdown = 3
	flee_hp = 0.3

func _setup_attacks() -> void:
	attacks = {
		"kick": {"clip": "attack1", "hit_start": 0.24, "hit_end": 0.38, "total": 0.6, "dmg": 6, "range": 1.9, "arc": 110.0, "cd": 1.0, "next": "tornado", "next_chance": 0.5, "lunge": 2.0, "lunge_from": 0.1, "lunge_to": 0.26},
		"tornado": {"clip": "attack2", "hit_start": 0.36, "hit_end": 0.58, "total": 0.85, "dmg": 8, "range": 2.1, "arc": 360.0, "cd": 3.0, "next": "handspring", "next_chance": 0.3, "lunge": 2.5, "lunge_from": 0.2, "lunge_to": 0.5},
		"slide": {"clip": "slide_kick", "hit_start": 0.2, "hit_end": 0.5, "total": 0.8, "dmg": 7, "range": 1.7, "arc": 120.0, "cd": 5.0, "lunge": 8.0, "lunge_from": 0.14, "lunge_to": 0.5, "track_until": 0.12, "recover": 0.5},
		"handspring": {"clip": "handstand_kick", "hit_start": 0.58, "hit_end": 0.95, "total": 1.35, "dmg": 10, "range": 2.2, "arc": 200.0, "cd": 8.0, "kd": true, "lunge": 3.5, "lunge_from": 0.2, "lunge_to": 1.05, "track_until": 0.3, "recover": 0.5},
		"flip": {"clip": "flip_kick", "hit_start": 0.56, "hit_end": 0.72, "total": 1.0, "dmg": 6, "range": 2.2, "arc": 140.0, "cd": 6.0, "lunge": 4.0, "lunge_from": 0.22, "lunge_to": 0.8, "dir": Vector3(0, 0, -1), "token": false, "track_until": 0.3},
		"cartwheel": {"clip": "cartwheel", "total": 0.85, "dmg": 0, "cd": 4.5, "lunge": 3.6, "lunge_from": 0.12, "lunge_to": 0.72, "dir": Vector3(1, 0, 0), "token": false, "track_until": 0.1, "recover": 0.1},
		"taunt": {"clip": "taunt", "total": 1.8, "dmg": 0, "token": false, "track_until": 1.8},
	}

func _on_aggro() -> void:
	if randf() < 0.35: start_attack("taunt")
	else: _go(S.CHASE)

func _pick_attack(dist: float) -> String:
	if dist < 1.4 and _ready_for("flip") and _roll(3.0, get_physics_process_delta_time()):
		_last = "flip"
		return "flip"
	if dist <= 2.1:
		var n := "kick"
		if _last == "kick" and _ready_for("tornado") and randf() < 0.5: n = "tornado"
		elif not _ready_for("kick"): n = "tornado" if _ready_for("tornado") else ""
		_last = n
		return n
	return ""

func _try_special(dist: float, _dir: Vector3, delta: float) -> bool:
	if state == S.CIRCLE and dist > 2.2 and dist < 5.5 and _ready_for("cartwheel") and _roll(0.25, delta):
		attacks["cartwheel"]["dir"] = Vector3(circle_dir, 0, 0)
		start_attack("cartwheel")
		return true
	if dist > 3.5 and dist < 7.5 and _ready_for("slide") and _roll(0.8, delta) and _get_token():
		start_attack("slide")
		return true
	if dist > 2.4 and dist < 4.2 and _ready_for("handspring") and _roll(0.4, delta) and _get_token():
		start_attack("handspring")
		return true
	return false

func _reaction(_from: Vector3, away: Vector3) -> bool:
	if state == S.ATTACK or state == S.SPECIAL: return false
	var r := randf()
	if r < 0.3 and _ready_for("flip"):
		model.rotation.y = atan2(-away.x, -away.z)
		velocity = Vector3.ZERO
		start_attack("flip")
		return true
	if r < 0.5:
		_start_block(0.8)
		return true
	return false

## Block -> counter: after blocking, 55% to punish with the tornado kick.
func _after_block(dist: float) -> void:
	if dist < 2.3 and _ready_for("tornado") and randf() < 0.55 and _get_token():
		start_attack("tornado")
	else:
		_go(S.CHASE)

func _defend() -> bool:
	if _ready_for("cartwheel") and randf() < 0.5:
		attacks["cartwheel"]["dir"] = Vector3(1.0 if randf() > 0.5 else -1.0, 0, 0)
		start_attack("cartwheel")
	else:
		_start_block(0.7)
	return true
