class_name Enemy2
extends EnemyBase
## Bull brute: super armor, haymaker, ground slam, charge (wall slam = stun, double damage).
signal wall_slam(pos: Vector3, normal: Vector3)  # VFX hook: camera shake + dust

@export var charge_speed := 11.0
@export var charge_dmg := 18
var _ph := 0
var _cdir := Vector3.FORWARD
var _end_t := 99.0
var _stun_dur := 1.0
var _rage := false
var _wave := false
var _wave_t := 0.0
var _wave_pos := Vector3.ZERO
var _wave_hits: Array = []

func _init() -> void:
	max_hp = 90
	walk_speed = 2.0
	run_speed = 3.2
	accel = 12.0
	turn_speed = 6.0
	engage_range = 4.5
	hits_to_knockdown = 5
	super_armor = true
	grabbable = false
	defend_rate = 0.0
	retreat_chance = 0.2
	flinch_chance = 0.5
	loop_clips = PackedStringArray(["idle", "walk", "run", "charge", "charge_stun"])

func _setup_attacks() -> void:
	attacks = {
		"haymaker": {"clip": "attack1", "hit_start": 0.44, "hit_end": 0.58, "total": 0.85, "dmg": 12, "range": 2.3, "arc": 130.0, "cd": 1.6, "next": "slam", "next_chance": 0.35, "lunge": 2.2, "lunge_from": 0.3, "lunge_to": 0.46, "recover": 0.4},
		"slam": {"clip": "attack2", "hit_start": 0.48, "hit_end": 0.62, "total": 1.0, "dmg": 16, "range": 2.7, "arc": 360.0, "cd": 3.5, "kd": true, "recover": 0.5},
		"quake": {"clip": "attack2", "hit_start": 0.48, "hit_end": 0.62, "total": 1.15, "dmg": 0, "range": 6.0, "cd": 6.5, "recover": 0.8, "wave": {"speed": 9.0, "radius": 6.5, "dmg": 12}},
		"roar": {"clip": "taunt", "total": 2.0, "dmg": 0, "token": false, "track_until": 2.0},
	}

func _on_aggro() -> void:
	start_attack("roar")

func _pick_attack(dist: float) -> String:
	if dist > 2.2 and dist < 5.0 and _ready_for("quake") and randf() < 0.3: return "quake"
	if dist > 2.5: return ""
	if _ready_for("slam") and randf() < 0.4: return "slam"
	return "haymaker" if _ready_for("haymaker") else ""

func _try_special(dist: float, _dir: Vector3, delta: float) -> bool:
	if state != S.CHASE and state != S.CIRCLE: return false
	if dist < 5.5 or dist > 13.0 or not _ready_for("charge") or not _roll(0.5, delta): return false
	if not _clear_line(): return false
	_cd["charge"] = 7.0
	_release()
	_go(S.SPECIAL)
	_ph = 0
	_play("charge_windup", 0.1, true)
	telegraph.emit(1.0)
	attack_started.emit(10.0, 30.0, 1.0, "charge")
	return true

func _special_process(delta: float, dir: Vector3, dist: float) -> void:
	match _ph:
		0:
			_friction(delta, 20.0)
			if t < 0.8: _face(dir, delta, 6.0)
			if t >= 1.0:
				_cdir = forward()
				_ph = 1
				t = 0.0
				_hit_done = false
				_end_t = 99.0
				_play("charge", 0.1, true)
		1:
			var spd := charge_speed * minf(t / 0.35, 1.0)
			if dir != Vector3.ZERO: _cdir = _cdir.lerp(dir, minf(delta * 0.9, 1.0)).normalized()
			velocity.x = _cdir.x * spd
			velocity.z = _cdir.z * spd
			model.rotation.y = lerp_angle(model.rotation.y, atan2(_cdir.x, _cdir.z), minf(12.0 * delta, 1.0))
			if not _hit_done and dist < 1.5 and absf(target.global_position.y - global_position.y) < 1.6:
				_hit_done = true
				_end_t = t + 0.35
				if target.has_method("take_damage"):
					target.call("take_damage", charge_dmg, global_position)
					if target.has_method("knock_down"): target.call("knock_down", global_position)
					attack_landed.emit(charge_dmg)
			if t > _end_t or t > 1.3: _end_charge(false, Vector3.ZERO)
		2:
			_friction(delta, 10.0)
			if t >= _stun_dur:
				dmg_taken_mult = 1.0
				_go(S.CHASE)

func _end_charge(slammed: bool, normal: Vector3) -> void:
	_ph = 2
	t = 0.0
	_stun_dur = 1.6 if slammed else 0.7
	dmg_taken_mult = 2.0 if slammed else 1.0
	velocity = -_cdir * (3.0 if slammed else 1.0)
	_play("charge_stun", 0.08, true)
	if slammed:
		wall_slam.emit(global_position, normal)
		_hitstop(0.08)

func _post_move(delta: float) -> void:
	_wave_process(delta)
	if state != S.SPECIAL or _ph != 1 or t < 0.2: return
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_collider() == target: continue
		if absf(c.get_normal().y) < 0.5:
			_end_charge(true, c.get_normal())
			return

## Ground quake: an expanding ring. JUMP over it (it only hurts a player standing on the floor).
func _wave_process(delta: float) -> void:
	if state == S.ATTACK and _cur.has("wave") and not _wave and t >= float(_cur["hit_start"]) and t < float(_cur["hit_start"]) + 0.2:
		_wave = true
		_wave_t = 0.0
		_wave_hits.clear()
		_wave_pos = global_position
		var w: Dictionary = _cur["wave"]
		shockwave.emit(_wave_pos, float(w["radius"]), float(w["speed"]))
		_hitstop(0.05)
	if not _wave: return
	var wd: Dictionary = attacks["quake"]["wave"]
	_wave_t += delta
	var r := _wave_t * float(wd["speed"])
	if r > float(wd["radius"]):
		_wave = false
	else:
		for p in _all_players():
			if p in _wave_hits: continue
			var d: Vector3 = p.global_position - _wave_pos
			d.y = 0.0
			var grounded: bool = bool(p.call("is_on_floor")) if p.is_in_group("player") else d.y < 0.35 and p.global_position.y < _wave_pos.y + 0.35
			if absf(d.length() - r) < 0.7 and grounded:
				_wave_hits.append(p)
				var dm := int(round(int(wd["dmg"]) * dmg_out))
				p.call("take_damage", dm, _wave_pos)
				if p.has_method("knock_down"): p.call("knock_down", _wave_pos)
				attack_landed.emit(dm)

func _ready() -> void:
	super()
	damaged.connect(_check_rage)
	if not net_puppet: wall_slam.connect(func(p, n): if _has_clients(): _fx_wall.rpc(p, n))

## Below 40% HP: enrage (faster, tougher, shorter cooldowns, red aura).
func _check_rage(_a: int, _f: Vector3, h: int) -> void:
	if net_puppet: return  # host decides; puppet gets the "enraged" fx by RPC
	if _rage or h <= 0 or h > max_hp * 0.4: return
	_rage = true
	run_speed *= 1.25
	walk_speed *= 1.2
	charge_speed *= 1.1
	accel *= 1.3
	hits_to_knockdown += 3
	dmg_out *= 1.25
	for k in attacks.keys():
		var at: Dictionary = attacks[k]
		if at.has("cd"): at["cd"] = float(at["cd"]) * 0.7
	_cd["charge"] = 0.0
	enraged.emit()
	_hitstop(0.08)

func _clear_line() -> bool:
	if target == null: return false
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.0, 0), target.global_position + Vector3(0, 1.0, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

@rpc("authority", "call_remote", "reliable")
func _fx_wall(pos: Vector3, normal: Vector3) -> void:
	wall_slam.emit(pos, normal)
