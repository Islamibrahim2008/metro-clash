class_name EnemyBase
extends CharacterBody3D
## Base enemy: states, attack-dictionary driven attacks, tokens, knockback, knockdown, death.
## Needs: child "Model" (the .glb instance, faces +Z), player in group "player" with take_damage(int, Vector3).

const VFX := preload("res://scripts/enemies/enemy_vfx.gd")

enum S { IDLE, CHASE, CIRCLE, ATTACK, RECOVER, HURT, DOWN, GETUP, BLOCK, SPECIAL, DEAD, HELD, THROWN }

signal died(enemy: Node)
signal damaged(amount: int, from: Vector3, hp: int)  # VFX hook (flash, sparks)
signal knocked_down(enemy: Node)
signal telegraph(time: float)                        # VFX hook: windup started, time until impact
signal attack_landed(dmg: int)
signal dying(duration: float)                        # VFX hook: dissolve
signal attack_started(reach: float, arc: float, time: float, kind: String)  # VFX hook: ground telegraph
signal shockwave(pos: Vector3, radius: float, speed: float)                 # VFX hook: expanding ring
signal enraged                                                              # VFX hook: aura
signal grabbed                                                              # VFX hook
signal thrown                                                               # VFX hook

@export_group("Stats")
@export var max_hp := 30
@export var walk_speed := 2.4
@export var run_speed := 4.0
@export var accel := 20.0
@export var turn_speed := 10.0
@export var gravity := 20.0
@export_group("AI")
@export var aggro_range := 14.0
@export var engage_range := 5.0
@export var hits_to_knockdown := 3
@export var super_armor := false
@export_range(0.0, 1.0) var flinch_chance := 1.0
@export var down_time := 1.5
@export var loop_clips: PackedStringArray = ["idle", "walk", "run"]
@export var aggression := 1.0  ## higher = shorter hesitation before attacking
@export var defend_rate := 1.2  ## per-second chance to block/dodge when the player swings nearby (0 = never)
@export_range(0.0, 1.0) var retreat_chance := 0.4  ## hit-and-run: chance to back off after an attack
@export_group("Variant")
@export var elite := false  ## x1.8 HP, x1.25 damage, gold aura (Elite / mini-boss version of any enemy)
@export var tint := Color(1, 1, 1)  ## multiplies model colours (Police / Fast Thug variants from one scene)
@export var grabbable := true  ## false = the player cannot grab / throw it (Heavy, bosses)
@export_range(0.0, 1.0) var flee_hp := 0.0  ## below this HP fraction the enemy gets cautious: keeps distance, hit-and-run

var dmg_out := 1.0
var hp := 0
var state: S = S.IDLE
var t := 0.0
var target: Node3D
var model: Node3D
var anim: AnimationPlayer
var has_token := false
var circle_dir := 1.0
var dmg_taken_mult := 1.0
var attacks: Dictionary = {}
var _cur: Dictionary = {}
var _cd: Dictionary = {}
var _hit_done := false
var _hits_taken := 0
var _hit_decay := 0.0
var _invuln := false
var _clip := ""
var _recover_time := 0.3
var _block_time := 0.8
var _tok_t := 0.0
var _retry := 0.0
var _flip := 2.5
var _nav_t := 0.0
var _nav_blocked := false
var _nav_path := PackedVector3Array()
var _nav_i := 1
var _ring := 4.0
var _planned := ""
var _hes := 0.0
var _def_cd := 0.0
var _idle_t := 0.0
var _sep := Vector3.ZERO
var _sep_next := 0
var _p_checked := false
var _p_atk: Variant = null
var _tgt_t := 0.0
# ---- net (host simulates, clients are puppets) ----
var net_puppet := false
var _seq := 0
var _seq_seen := 0
var _synced := false
var _pack_in: Array = []
var net_pack: Array:
	get:
		if model == null: return []
		return [global_position, global_basis, model.rotation.y, _clip, _seq, hp, int(state)]
	set(v): _pack_in = v

# ---------- virtuals ----------
func _setup_attacks() -> void: pass
func _on_aggro() -> void: _go(S.CHASE)
func _pick_attack(dist: float) -> String:
	var c: Array[String] = []
	for n in attacks.keys():
		var a: Dictionary = attacks[n]
		if int(a.get("dmg", 0)) > 0 and bool(a.get("token", true)) and _ready_for(n) and dist <= float(a.get("range", 2.0)) + 0.3:
			c.append(n)
	return c.pick_random() if not c.is_empty() else ""
func _try_special(_dist: float, _dir: Vector3, _delta: float) -> bool: return false
func _special_process(_delta: float, _dir: Vector3, _dist: float) -> void: _go(S.CHASE)
func _reaction(_from: Vector3, _away: Vector3) -> bool: return false
func _post_move(_delta: float) -> void: pass
func _defend() -> bool:
	_start_block(0.7)
	return true
func _after_block(_dist: float) -> void: _go(S.CHASE)

# ---------- lifecycle ----------
func _ready() -> void:
	if elite:
		max_hp = int(max_hp * 1.8)
		aggression *= 1.2
		dmg_out = 1.25
	hp = max_hp
	add_to_group("enemies")
	model = get_node("Model") as Node3D
	var spawn_yaw := global_rotation.y
	global_rotation = Vector3.ZERO
	model.rotation.y = spawn_yaw
	anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_sanitize_collision()
	circle_dir = 1.0 if randf() > 0.5 else -1.0
	_ring = randf_range(3.2, 5.6)
	aggression *= randf_range(0.8, 1.25)
	_idle_t = randf() * 0.3
	_setup_attacks()
	if anim:
		for c in loop_clips:
			if anim.has_animation(c): anim.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	_play("idle")
	add_child(VFX.new())
	_setup_net()

func _physics_process(delta: float) -> void:
	if net_puppet:
		_puppet_tick(delta)
		return
	t += delta
	_hit_decay -= delta
	if _hit_decay <= 0.0: _hits_taken = 0
	for k in _cd: _cd[k] = maxf(float(_cd[k]) - delta, 0.0)
	if not is_on_floor(): velocity.y -= gravity * delta
	_tgt_t -= delta
	if _tgt_t <= 0.0 or target == null or not is_instance_valid(target):
		_tgt_t = 0.5
		target = _pick_target()
	var dir := Vector3.ZERO
	var dist := 99.0
	if target:
		var to := target.global_position - global_position
		to.y = 0.0
		dist = to.length()
		if dist > 0.01: dir = to / dist
	match state:
		S.IDLE:
			_friction(delta)
			_play("idle")
			_idle_t -= delta
			if _idle_t <= 0.0:
				_idle_t = randf_range(0.2, 0.35)
				if target and dist < aggro_range:
					_alert_nearby()
					_on_aggro()
		S.CHASE: _state_chase(delta, dir, dist)
		S.CIRCLE: _state_circle(delta, dir, dist)
		S.ATTACK: _state_attack(delta, dir)
		S.RECOVER:
			_friction(delta)
			_play("idle")
			if dir != Vector3.ZERO: _face(dir, delta, turn_speed * 0.5)
			if t >= _recover_time:
				if randf() < _retreat_p():
					_retry = randf_range(0.6, 1.4)
					_go(S.CIRCLE)
				else: _go(S.CHASE)
		S.HURT:
			_friction(delta, 14.0)
			if t >= 0.4: _go(S.CHASE)
		S.DOWN:
			_friction(delta, 8.0)
			if t >= down_time:
				_go(S.GETUP)
				_play("getup", 0.05, true)
		S.GETUP:
			_friction(delta)
			var gl := _clip_len("getup", 0.9)
			_invuln = t < gl * 0.6
			if t >= gl:
				_invuln = false
				_go(S.CHASE)
		S.BLOCK:
			_friction(delta, 20.0)
			_play("block")
			if dir != Vector3.ZERO: _face(dir, delta, turn_speed)
			if t >= _block_time: _after_block(dist)
		S.SPECIAL: _special_process(delta, dir, dist)
		S.HELD:
			if _hold_by != null: _follow_holder()
		S.THROWN:
			if _thr_active: _thrown_process(delta)
		S.DEAD:
			_friction(delta, 6.0)
			if t > 0.8 and is_on_floor(): set_physics_process(false)
	move_and_slide()
	_post_move(delta)

# ---------- states ----------
func _state_chase(delta: float, dir: Vector3, dist: float) -> void:
	var mv := _steer(dir, dist)
	_face(mv if _nav_blocked else dir, delta, turn_speed * (1.8 if dist < 4.0 else 1.0))
	if _think_defend(dist, delta): return
	if _try_special(dist, dir, delta): return
	if dist > engage_range and not has_token:
		_move(mv, run_speed, delta)
		_loco_anim()
		return
	if not _get_token():
		_retry = 0.5
		_go(S.CIRCLE)
		return
	_tok_t += delta
	var facing := _facing_ok(dir, 35.0)
	if _planned == "" and facing:
		_planned = _pick_attack(dist)
		if _planned != "": _hes = randf_range(0.08, 0.3) / aggression
	if _planned != "":
		_hes -= delta
		if _hes > 0.0 or not facing:
			_friction(delta)
			_loco_anim()
			return
		var p := _planned
		_planned = ""
		start_attack(p)
		return
	if dist < 1.1: _friction(delta)
	else: _move(mv, run_speed if dist > 3.0 else walk_speed, delta)
	_loco_anim()
	if _tok_t > 6.0:
		_release()
		_retry = 1.0
		_go(S.CIRCLE)

func _state_circle(delta: float, dir: Vector3, dist: float) -> void:
	_face(dir, delta, turn_speed)
	if _think_defend(dist, delta): return
	if _try_special(dist, dir, delta): return
	if dist > engage_range * 1.6:
		_go(S.CHASE)
		return
	_flip -= delta
	if _flip <= 0.0:
		_flip = randf_range(1.8, 3.5)
		circle_dir = -circle_dir
	var side := Vector3(-dir.z, 0.0, dir.x) * circle_dir
	var radial := clampf((dist - _ring * (1.35 if _low_hp() else 1.0)) * 0.6, -1.0, 1.0)
	var v := side * 0.8 + dir * radial * 0.7
	if v.length() > 0.01: v = v.normalized()
	_move(v, walk_speed * 0.8, delta)
	if is_on_wall():
		circle_dir = -circle_dir
		_flip = randf_range(1.5, 2.5)
	_loco_anim()
	_retry -= delta
	if _retry <= 0.0:
		_retry = 0.5
		if _get_token(): _go(S.CHASE)

func _state_attack(delta: float, dir_in: Vector3) -> void:
	var dir := _lead_dir(dir_in)
	var a := _cur
	var hs := float(a.get("hit_start", 99.0))
	var he := float(a.get("hit_end", 99.0))
	var tu := float(a.get("track_until", hs - 0.08))
	if t < tu and dir != Vector3.ZERO: _face(dir, delta, turn_speed * float(a.get("track", 1.0)))
	var sp := float(a.get("lunge", 0.0))
	if sp != 0.0 and t >= float(a.get("lunge_from", 0.0)) and t <= float(a.get("lunge_to", 0.0)):
		var w: Vector3 = model.global_basis * Vector3(a.get("dir", Vector3(0, 0, 1)))
		velocity.x = w.x * sp
		velocity.z = w.z * sp
	else:
		_friction(delta, 25.0)
	if a.has("proj"):
		if t >= hs and not _hit_done:
			_hit_done = true
			_fire(a)
	elif t >= hs and t <= he and (not _hit_done or bool(a.get("multi", false))): _check_hit(a)
	if t >= float(a.get("total", 0.6)): _end_attack()

func _end_attack() -> void:
	var whiff := int(_cur.get("dmg", 0)) > 0 and not _hit_done
	var nxt := String(_cur.get("next", ""))
	if nxt != "" and attacks.has(nxt) and target != null and not whiff and _ready_for(nxt) and randf() < float(_cur.get("next_chance", 0.5)):
		if target.global_position.distance_to(global_position) <= float(attacks[nxt].get("range", 2.0)) + 0.9:
			start_attack(nxt)  # combo: the token is kept for the whole chain
			return
	if bool(_cur.get("token", true)): _release()
	_recover_time = float(_cur.get("recover", 0.3)) + (0.35 if whiff else 0.0)
	_go(S.RECOVER)

# ---------- attacks ----------
func start_attack(n: String) -> void:
	if not attacks.has(n): return
	_cur = attacks[n]
	_hit_done = false
	_cd[n] = float(_cur.get("cd", 0.0))
	_go(S.ATTACK)
	_play(String(_cur.get("clip", n)), 0.08, true)
	if int(_cur.get("dmg", 0)) > 0 or _cur.has("wave"):
		telegraph.emit(float(_cur.get("hit_start", 0.3)))
		var w: Dictionary = _cur.get("wave", {})
		var reach := float(w.get("radius", _cur.get("range", 2.0)))
		var arc := 360.0 if _cur.has("wave") else float(_cur.get("arc", 120.0))
		attack_started.emit(reach, arc, float(_cur.get("hit_start", 0.3)), String(_cur.get("kind", "ranged" if _cur.has("proj") else "melee")))

func _check_hit(a: Dictionary) -> void:
	if target == null: return
	var to := target.global_position - global_position
	if absf(to.y) > 1.6: return
	to.y = 0.0
	if to.length() > float(a.get("range", 2.0)): return
	var arc := float(a.get("arc", 120.0))
	if arc < 359.0 and to.length() > 0.05 and rad_to_deg(forward().angle_to(to)) > arc * 0.5: return
	_hit_done = true
	var d := int(round(int(a.get("dmg", 5)) * dmg_out))
	if d > 0 and target.has_method("take_damage"):
		target.call("take_damage", d, global_position)
		if bool(a.get("kd", false)) and target.has_method("knock_down"): target.call("knock_down", global_position)
		attack_landed.emit(d)

func _ready_for(n: String) -> bool:
	return float(_cd.get(n, 0.0)) <= 0.0

# ---------- damage contract ----------
func take_damage(amount: int, from: Vector3, kb: float = 4.0) -> void:
	if net_puppet:
		_net_hit.rpc_id(1, amount, from, kb)
		return
	if state == S.DEAD or _invuln: return
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else -forward()
	var dmg := maxi(1, int(round(amount * dmg_taken_mult)))
	if state == S.BLOCK and forward().dot(-away) > 0.2:
		dmg = maxi(1, int(dmg * 0.3))
		hp -= dmg
		velocity = away * kb * 0.3
		damaged.emit(dmg, from, hp)
		if hp <= 0: _die(away, kb)
		return
	hp -= dmg
	damaged.emit(dmg, from, hp)
	if hp <= 0:
		_die(away, kb)
		return
	if state == S.DOWN: return
	_release()
	_hits_taken += 1
	_hit_decay = 1.6
	var heavy := amount >= 14 or _hits_taken >= hits_to_knockdown
	if super_armor and (state == S.ATTACK or state == S.SPECIAL) and not heavy:
		velocity += away * kb * 0.2
		return
	if heavy:
		_hits_taken = 0
		_knockdown(away, kb)
		return
	if _reaction(from, away): return
	if randf() <= flinch_chance:
		velocity = away * kb
		_go(S.HURT)
		_play("hit", 0.04, true)
	else:
		velocity += away * kb * 0.3

func _knockdown(away: Vector3, kb: float) -> void:
	velocity = away * kb * 1.3
	velocity.y = 3.0
	_go(S.DOWN)
	_play("knockdown", 0.05, true)
	knocked_down.emit(self)
	_hitstop(0.07)

func _die(away: Vector3, kb: float) -> void:
	state = S.DEAD
	t = 0.0
	remove_from_group("enemies")
	_release()
	collision_layer = 0
	velocity = away * kb * 0.8
	velocity.y = 2.0
	_play("death", 0.05, true)
	var dur := _clip_len("death", 1.4)
	dying.emit(dur)
	died.emit(self)
	_hitstop(0.1)
	await get_tree().create_timer(dur + 1.5).timeout
	queue_free()

func _start_block(time: float) -> void:
	_block_time = time
	_go(S.BLOCK)
	_play("block", 0.06, true)

# ---------- helpers ----------
func _go(s: S) -> void:
	state = s
	t = 0.0
	if s == S.CIRCLE: circle_dir = _pick_side()
	_planned = ""

func forward() -> Vector3:
	var f := model.global_basis.z
	f.y = 0.0
	return f.normalized()

func _face(dir: Vector3, delta: float, spd: float) -> void:
	if dir == Vector3.ZERO: return
	model.rotation.y = lerp_angle(model.rotation.y, atan2(dir.x, dir.z), clampf(spd * delta, 0.0, 1.0))

func _move(dir: Vector3, spd: float, delta: float) -> void:
	var tv := dir * spd + _separation()
	velocity.x = move_toward(velocity.x, tv.x, accel * delta)
	velocity.z = move_toward(velocity.z, tv.z, accel * delta)

func _friction(delta: float, rate: float = 18.0) -> void:
	velocity.x = move_toward(velocity.x, 0.0, rate * delta)
	velocity.z = move_toward(velocity.z, 0.0, rate * delta)

func _separation() -> Vector3:
	var now := Time.get_ticks_msec()
	if now < _sep_next: return _sep
	_sep_next = now + 120 + randi() % 60
	var push := Vector3.ZERO
	for e in get_tree().get_nodes_in_group("enemies"):
		if e == self: continue
		var d := global_position - (e as Node3D).global_position
		d.y = 0.0
		var l := d.length()
		if l < 1.3 and l > 0.01: push += d / l * (1.3 - l) * 3.0
	_sep = push
	return push

func _alert_nearby() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		var o := e as EnemyBase
		if o and o != self and o.state == S.IDLE and o.global_position.distance_squared_to(global_position) < 100.0:
			o._on_aggro()

func _player_attacking() -> bool:
	return target != null and target.has_method("is_attacking") and bool(target.call("is_attacking"))

func _think_defend(dist: float, delta: float) -> bool:
	_def_cd -= delta
	if _def_cd > 0.0 or defend_rate <= 0.0 or dist > 2.8 or not _player_attacking(): return false
	if not _roll(defend_rate, delta): return false
	_def_cd = randf_range(2.0, 3.5)
	return _defend()

func _loco_anim() -> void:
	var sp := Vector2(velocity.x, velocity.z).length()
	_play("idle" if sp < 0.3 else ("run" if sp > walk_speed + 0.8 else "walk"))

func _get_token() -> bool:
	if has_token: return true
	has_token = AttackTokens.request(self)
	if has_token: _tok_t = 0.0
	return has_token

func _release() -> void:
	if has_token: AttackTokens.release(self)
	has_token = false

func _roll(rate: float, delta: float) -> bool:
	return randf() < rate * delta

func _play(clip: String, blend: float = 0.12, restart: bool = false) -> void:
	if anim == null or not anim.has_animation(clip): return
	if restart or _clip != clip:
		anim.play(clip, blend)
		_clip = clip
		_seq += 1

func _clip_len(clip: String, fallback: float) -> float:
	return anim.get_animation(clip).length if anim and anim.has_animation(clip) else fallback

func _hitstop(d: float) -> void:
	var gs := get_node_or_null("/root/GameState")
	if gs and gs.has_method("hit_stop"): gs.call("hit_stop", d)

func _sanitize_collision() -> void:
	for n in model.find_children("*", "CollisionObject3D", true, false): n.queue_free()
	for n in get_children():
		var cs := n as CollisionShape3D
		if cs and cs.shape and not (cs.shape is CapsuleShape3D or cs.shape is BoxShape3D or cs.shape is SphereShape3D or cs.shape is CylinderShape3D):
			var cap := CapsuleShape3D.new()
			cap.radius = 0.4
			cap.height = 1.8
			cs.shape = cap
			cs.position.y = 0.9
	max_slides = 4
	floor_snap_length = 0.3

# ---------- navmesh steering (path only when the straight line to the player is blocked) ----------
func _los_clear() -> bool:
	if target == null: return true
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.0, 0), target.global_position + Vector3(0, 1.0, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _steer(dir: Vector3, dist: float) -> Vector3:
	if target == null or dist < 2.5:
		_nav_blocked = false
		return dir
	_nav_t -= get_physics_process_delta_time()
	if _nav_t <= 0.0:
		_nav_t = randf_range(0.25, 0.4)
		_nav_blocked = not _los_clear()
		_nav_path = PackedVector3Array()
		if _nav_blocked:
			var m := get_world_3d().navigation_map
			if NavigationServer3D.map_get_iteration_id(m) > 0:
				_nav_path = NavigationServer3D.map_get_path(m, global_position, target.global_position, true)
				_nav_i = 1
	if not _nav_blocked or _nav_path.size() < 2: return dir
	while _nav_i < _nav_path.size() - 1:
		var d := _nav_path[_nav_i] - global_position
		d.y = 0.0
		if d.length() > 0.6: break
		_nav_i += 1
	var to := _nav_path[_nav_i] - global_position
	to.y = 0.0
	return to.normalized() if to.length() > 0.05 else dir

func _facing_ok(dir: Vector3, max_deg: float) -> bool:
	if dir == Vector3.ZERO: return true
	return rad_to_deg(forward().angle_to(dir)) <= max_deg

func _lead_dir(dir: Vector3) -> Vector3:
	if target == null: return dir
	var v: Variant = target.get("velocity")
	if not (v is Vector3): return dir
	var p: Vector3 = target.global_position + (v as Vector3) * 0.18 - global_position
	p.y = 0.0
	return p.normalized() if p.length() > 0.05 else dir

# ---------- player contract: finishers, grab, throw ----------
func is_dead() -> bool: return state == S.DEAD

## Called by the player after take_damage() for finishers / slides / parries / throws.
func knock_down(from: Vector3) -> void:
	if net_puppet:
		_net_knock.rpc_id(1, from)
		return
	if state == S.DEAD or state == S.DOWN or state == S.HELD or state == S.THROWN: return
	var away := global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else -forward()
	_release()
	_knockdown(away, 4.0)

func on_grabbed(_holder: Node) -> void:
	if net_puppet:  # client player grabbed a puppet: the host takes over the real enemy
		_net_grab.rpc_id(1, _holder.get_path())
		_play("grabbed" if anim and anim.has_animation("grabbed") else "hit", 0.08, true)
		return
	_release()
	_invuln = false
	velocity = Vector3.ZERO
	model.rotation.y = 0.0  # the player drives the root yaw while held
	_go(S.HELD)
	_play("grabbed" if anim and anim.has_animation("grabbed") else "hit", 0.08, true)
	grabbed.emit()

func on_thrown() -> void:
	_go(S.THROWN)
	_play("thrown" if anim and anim.has_animation("thrown") else "knockdown", 0.05, true)
	thrown.emit()

func on_released() -> void:
	if net_puppet:
		_net_release.rpc_id(1, global_position)
		return
	var yaw := global_rotation.y
	global_rotation = Vector3.ZERO
	model.rotation.y = yaw
	velocity = Vector3.ZERO
	_invuln = false
	_go(S.CHASE)

# ---------- smarter AI helpers ----------
func _low_hp() -> bool: return flee_hp > 0.0 and hp <= max_hp * flee_hp

func _retreat_p() -> float: return 0.9 if _low_hp() else retreat_chance

## Pincer: pick the circling side that the other enemies are NOT using.
func _pick_side() -> float:
	var sum := 0.0
	for e in get_tree().get_nodes_in_group("enemies"):
		var o := e as EnemyBase
		if o and o != self and o.state == S.CIRCLE: sum += o.circle_dir
	return -signf(sum) if sum != 0.0 else (1.0 if randf() > 0.5 else -1.0)

func _target_vel() -> Vector3:
	var v: Variant = target.get("velocity") if target else null
	return v as Vector3 if v is Vector3 else Vector3.ZERO

## Ranged attack: attack dict has "proj" (+ speed, color, count, fan).
func _fire(a: Dictionary) -> void:
	if target == null: return
	var P := preload("res://scripts/enemies/enemy_projectile.gd")
	var origin := global_position + Vector3(0, 1.3, 0) + forward() * 0.5
	var aim := (target.global_position + Vector3(0, 1.0, 0) + _target_vel() * 0.25) - origin
	aim = aim.normalized()
	var cnt := int(a.get("count", 1))
	for i in cnt:
		var off := (float(i) - (cnt - 1) * 0.5) * deg_to_rad(float(a.get("fan", 14.0)))
		var p: Node3D = P.new()
		p.call("setup", origin, aim.rotated(Vector3.UP, off), float(a.get("speed", 14.0)), int(round(int(a.get("dmg", 5)) * dmg_out)), a.get("color", Color(1.0, 0.7, 0.2)))
		if _has_clients(): _fx_proj.rpc(origin, aim.rotated(Vector3.UP, off), float(a.get("speed", 14.0)), a.get("color", Color(1.0, 0.7, 0.2)))
		get_tree().current_scene.add_child(p)

# ---------- NET: host-authoritative (level-placed enemies share node paths on every peer) ----------
func _setup_net() -> void:
	if not Net.in_session: return
	net_puppet = not multiplayer.is_server()
	if net_puppet:
		_make_sync()
		return
	damaged.connect(func(d, f, h): if _has_clients(): _fx_damaged.rpc(d, f, h))
	attack_started.connect(func(r, a, tm, k): if _has_clients(): _fx_attack.rpc(tm, r, a, k))
	dying.connect(func(dur): if _has_clients(): _fx_dying.rpc(dur))
	knocked_down.connect(func(_e): if _has_clients(): _fx_event.rpc("knocked"))
	grabbed.connect(func(): if _has_clients(): _fx_event.rpc("grabbed"))
	thrown.connect(func(): if _has_clients(): _fx_event.rpc("thrown"))
	enraged.connect(func(): if _has_clients(): _fx_event.rpc("enraged"))
	shockwave.connect(func(p, r, sp): if _has_clients(): _fx_shock.rpc(p, r, sp))
	if has_meta("net_spawned"): return  # EnemySpawner already made the synchronizer; the spawner despawns on clients
	if Net.all_level_ready.is_connected(_make_sync): return
	Net.all_level_ready.connect(_make_sync, CONNECT_ONE_SHOT)  # host starts sending only when every peer loaded the level

func _make_sync() -> void:
	if get_node_or_null("NetSync") != null: return
	var cfg := SceneReplicationConfig.new()
	var path := NodePath(".:net_pack")
	cfg.add_property(path)
	cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var sy := MultiplayerSynchronizer.new()
	sy.name = "NetSync"
	sy.replication_config = cfg
	sy.replication_interval = 0.05
	sy.root_path = NodePath("..")
	add_child(sy)

func _has_clients() -> bool:
	return Net.in_session and multiplayer.get_peers().size() > 0

## Nearest living-or-not player of ANY peer (local "player" + puppets "remote_players").
func _pick_target() -> Node3D:
	var best: Node3D = null
	var bd := INF
	for g in ["player", "remote_players"]:
		for n in get_tree().get_nodes_in_group(g):
			var p := n as Node3D
			if p == null: continue
			var d := p.global_position.distance_squared_to(global_position)
			if d < bd:
				bd = d
				best = p
	return best

func _puppet_tick(delta: float) -> void:
	if _pack_in.size() < 7: return
	var k := 1.0 - exp(-18.0 * delta)
	var np: Vector3 = _pack_in[0]
	if not _synced or global_position.distance_to(np) > 5.0:
		global_position = np
		_synced = true
	else:
		global_position = global_position.lerp(np, k)
	global_basis = _pack_in[1]
	model.rotation.y = lerp_angle(model.rotation.y, float(_pack_in[2]), k)
	hp = int(_pack_in[5])
	if state != S.DEAD: state = int(_pack_in[6]) as S
	if int(_pack_in[4]) != _seq_seen:
		_seq_seen = int(_pack_in[4])
		var c := String(_pack_in[3])
		if anim and anim.has_animation(c): anim.play(c, 0.08)

func _puppet_die(dur: float) -> void:
	state = S.DEAD
	remove_from_group("enemies")
	collision_layer = 0
	dying.emit(dur)
	if has_meta("net_spawned"): return  # host's queue_free despawns it here
	await get_tree().create_timer(dur + 1.5).timeout
	queue_free()

@rpc("any_peer", "call_remote", "reliable")
func _net_hit(amount: int, from: Vector3, kb: float) -> void:
	if multiplayer.is_server() and not net_puppet: take_damage(amount, from, kb)

@rpc("any_peer", "call_remote", "reliable")
func _net_knock(from: Vector3) -> void:
	if multiplayer.is_server() and not net_puppet: knock_down(from)

@rpc("authority", "call_remote", "reliable")
func _fx_damaged(dmg: int, from: Vector3, h: int) -> void:
	damaged.emit(dmg, from, h)

@rpc("authority", "call_remote", "reliable")
func _fx_attack(tm: float, reach: float, arc: float, kind: String) -> void:
	telegraph.emit(tm)
	attack_started.emit(reach, arc, tm, kind)

@rpc("authority", "call_remote", "reliable")
func _fx_dying(dur: float) -> void:
	_puppet_die(dur)

@rpc("authority", "call_remote", "reliable")
func _fx_event(ev: String) -> void:
	match ev:
		"knocked": knocked_down.emit(self)
		"grabbed": grabbed.emit()
		"thrown": thrown.emit()
		"enraged": enraged.emit()

@rpc("authority", "call_remote", "reliable")
func _fx_shock(pos: Vector3, radius: float, speed: float) -> void:
	shockwave.emit(pos, radius, speed)

## Clients get a visual-only projectile (damage is decided on the host).
@rpc("authority", "call_remote", "reliable")
func _fx_proj(origin: Vector3, dir: Vector3, speed: float, col: Color) -> void:
	var p: Node3D = preload("res://scripts/enemies/enemy_projectile.gd").new()
	p.call("setup", origin, dir, speed, 0, col)
	p.set("visual", true)
	get_tree().current_scene.add_child(p)

func _all_players() -> Array:
	return get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("remote_players")

# ---------- NET: grab / throw by a CLIENT player (host drives the real enemy) ----------
var _hold_by: Node3D
var _hold_layer := 0
var _hold_mask := 0
var _thr_active := false
var _thr_t := 0.0
var _thr_dmg := 0
var _thr_splash := 0
var _thr_radius := 1.7
var _thr_from := Vector3.ZERO

## Called by the client player instead of on_thrown() for puppet enemies.
func net_throw(vel: Vector3, dmg: int, splash: int, radius: float) -> void:
	_net_throw.rpc_id(1, vel, global_position, dmg, splash, radius)

func _holder_ok() -> bool:
	return multiplayer.is_server() and not net_puppet and _hold_by != null and is_instance_valid(_hold_by) \
		and _hold_by.get_multiplayer_authority() == multiplayer.get_remote_sender_id()

@rpc("any_peer", "call_remote", "reliable")
func _net_grab(path: NodePath) -> void:
	if not multiplayer.is_server() or net_puppet or state == S.DEAD or not grabbable or _hold_by != null: return
	var h := get_node_or_null(path) as Node3D
	if h == null or h.get_multiplayer_authority() != multiplayer.get_remote_sender_id(): return
	_hold_by = h
	_hold_layer = collision_layer
	_hold_mask = collision_mask
	on_grabbed(h)
	collision_layer = 0
	collision_mask = 0
	_invuln = true

@rpc("any_peer", "call_remote", "reliable")
func _net_release(pos: Vector3) -> void:
	if not _holder_ok(): return
	_hold_by = null
	global_position = pos
	collision_layer = _hold_layer
	collision_mask = _hold_mask
	on_released()

@rpc("any_peer", "call_remote", "reliable")
func _net_throw(vel: Vector3, pos: Vector3, dmg: int, splash: int, radius: float) -> void:
	if not _holder_ok(): return
	_hold_by = null
	global_position = pos
	collision_layer = 0
	collision_mask = 1  # world only while flying
	_thr_from = pos
	_thr_dmg = dmg
	_thr_splash = splash
	_thr_radius = radius
	_thr_t = 0.0
	velocity = vel
	_invuln = false
	on_thrown()
	_thr_active = true

func _follow_holder() -> void:
	if not is_instance_valid(_hold_by):
		_hold_by = null
		collision_layer = _hold_layer
		collision_mask = _hold_mask
		on_released()
		return
	var vis := _hold_by.get_node_or_null("Visuals") as Node3D
	if vis == null: return
	var off: Variant = _hold_by.get("enemy_hold_offset")
	global_transform = Transform3D(Basis(Vector3.UP, vis.global_rotation.y + PI), vis.global_transform * off)

func _thrown_process(delta: float) -> void:
	_thr_t += delta
	rotation.x += 9.0 * delta
	if (_thr_t > 0.15 and is_on_floor()) or _thr_t > 3.0: _land_thrown()

func _land_thrown() -> void:
	_thr_active = false
	rotation.x = 0.0
	rotation.z = 0.0
	collision_layer = _hold_layer
	collision_mask = _hold_mask
	var p := global_position
	on_released()
	take_damage(_thr_dmg, _thr_from)
	if state != S.DEAD: knock_down(_thr_from)
	for e in get_tree().get_nodes_in_group("enemies"):
		var o := e as EnemyBase
		if o == null or o == self: continue
		var dd := o.global_position - p
		if absf(dd.y) < 1.6 and Vector2(dd.x, dd.z).length() < _thr_radius:
			o.take_damage(_thr_splash, p)
			o.knock_down(p)
	_hitstop(0.1)
