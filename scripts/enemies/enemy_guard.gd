class_name EnemyGuard
extends EnemyBase
## Ranged pressure type (Guard / Police with a baton): kites at 5-8 m, throws bottles on a cooldown,
## closes in to shove when it gets the attack token. Reuses attack1 as the throw clip, attack2 as the shove.
## Make Police / Elite variants in the scene with `tint` / `elite` (elite throws a 3-bottle fan).
@export var throw_clip := "attack1"
@export var shove_clip := "attack2"
@export var volley := 1

func _init() -> void:
	max_hp = 35
	walk_speed = 2.3
	run_speed = 4.0
	engage_range = 7.0
	flee_hp = 0.35
	retreat_chance = 0.6
	defend_rate = 0.8

func _ready() -> void:
	super()
	_ring = randf_range(5.5, 7.5)

func _setup_attacks() -> void:
	attacks = {
		"throw": {"clip": throw_clip, "hit_start": 0.35, "total": 0.85, "dmg": 6, "range": 11.0, "arc": 8.0, "cd": 2.4, "token": false,
				"proj": true, "speed": 15.0, "count": 3 if elite else volley, "fan": 14.0, "track_until": 0.3, "recover": 0.35, "color": Color(1.0, 0.75, 0.2)},
		"shove": {"clip": shove_clip, "hit_start": 0.3, "hit_end": 0.45, "total": 0.7, "dmg": 5, "range": 1.8, "arc": 110.0, "cd": 1.4, "kd": true, "recover": 0.4},
	}

func _try_special(dist: float, _dir: Vector3, delta: float) -> bool:
	if (state != S.CHASE and state != S.CIRCLE) or dist < 3.0 or dist > 11.0: return false
	if not _ready_for("throw") or not _roll(1.4, delta) or not _los_clear(): return false
	start_attack("throw")
	return true
