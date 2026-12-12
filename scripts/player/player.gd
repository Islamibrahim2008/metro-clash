class_name Player
extends CharacterBody3D
## Third-person player: move, jump, 3-hit combo, kick, block, dodge, hurt, respawn.
## Clips in islam_rigged.glb: idle, walk, run, punch1, punch2, kick, jump, fall, hit, death
## Optional clips (used if present): block, dodge, hang, vault, grab, throw, roll, slide, wall_jump, wall_cling

signal punched(step: int)
signal hit_landed(target: Node3D)
signal blocked
signal died
signal view_changed(first_person: bool)  ## local player switched third <-> first person

enum State { MOVE, ATTACK, BLOCK, DODGE, HURT, KNOCKDOWN, GETUP, DEAD, GRAB, CARRY, THROW, HANG, VAULT, ROLL, SLIDE, WALL, WALLRUN }

@export_group("Movement")
@export var walk_speed: float = 3.5  ## jog speed (m/s)
@export var run_speed: float = 6.8  ## hold Run
@export var walk_anim_ref: float = 4.6  ## ground speed the walk clip was authored for (stops foot sliding)
@export var run_anim_ref: float = 8.0  ## same for the run clip
@export var phone_walk_mult: float = 0.8  ## walk speed multiplier while the phone is in hand (no running)
@export var acceleration: float = 42.0
@export var deceleration: float = 46.0
@export var reverse_boost: float = 1.8  ## extra grip when pushing against the current velocity
@export var air_control: float = 0.78
@export var turn_speed: float = 16.0

@export_group("Jump")
@export var jump_height: float = 1.8  ## full jump (button held), metres
@export var rise_gravity: float = 21.0
@export var fall_gravity: float = 33.0  ## falling faster than rising = snappy, not floaty
@export var apex_gravity_mult: float = 0.6  ## short float at the top while jump is held
@export var jump_cut_mult: float = 0.5  ## releasing early cuts the jump (tap = small hop)
@export var max_fall_speed: float = 18.0
@export var coyote_time: float = 0.14
@export var jump_buffer: float = 0.18

@export_group("Feel")
@export var lean_forward_deg: float = 8.0  ## at full run speed
@export var lean_side_deg: float = 10.0  ## max bank while turning
@export var land_squash: float = 0.14
@export var hard_land_speed: float = 11.0  ## landing faster than this slows him for a moment
@export var hard_land_time: float = 0.18

@export_group("Camera")
@export var mouse_sensitivity: float = 0.0028
@export var stick_sensitivity: float = 2.5
@export var follow_speed: float = 18.0  ## camera catch-up, horizontal
@export var follow_speed_y: float = 12.0  ## softer vertically so jumps don't shake the view
@export var run_fov_add: float = 2.5
@export var pitch_min_deg: float = -45.0
@export var pitch_max_deg: float = 16.0
@export var cam_height: float = 1.6  ## pivot height above the feet (shoulder level)
@export var cam_distance: float = 3.6  ## normal distance behind the player
@export var cam_smooth_time: float = 0.09  ## follow smoothing (horizontal), seconds
@export var cam_smooth_time_y: float = 0.15  ## softer vertically so jumps don't shake the view
@export var cam_look_ahead: float = 0.15  ## metres the view leads the player at full run
@export var run_zoom_out: float = 0.2  ## extra distance at full run
@export var cam_pull_in: float = 24.0  ## how fast the camera moves in when a wall is behind you
@export var cam_pull_out: float = 5.0  ## how softly it returns
@export var cam_dead_zone: float = 0.0  ## depth dead zone (toward / away from camera), metres; camera is frozen inside half of it, ramps in smoothly
@export var cam_dead_side: float = 1.25  ## sideways dead zone = cam_dead_zone * this (screen-left/right is calmer than depth)
@export var cam_dead_zone_y: float = 0.3  ## vertical band while airborne: small hops don't move the camera
@export var cam_dead_combat_mult: float = 1.45  ## dead zone grows while fighting (calm view)
@export var cam_auto_follow: float = 2.0  ## 0 = off. Camera slowly swings behind the run direction when you don't touch it
@export var cam_auto_delay: float = 0.6  ## seconds of no camera input before auto-follow starts
@export var cam_combat_pitch_deg: float = 3.0  ## camera rises a bit while fighting to see the whole group

@export_group("First Person")
@export var fp_fov: float = 82.0
@export var fp_transition: float = 0.28  ## seconds for the third <-> first person blend
@export var fp_eye_up: float = 0.2  ## eye height above the Head bone (Head bone sits at the base of this big head)
@export var fp_eye_forward: float = 0.05  ## eye offset ahead of the body centre
@export var fp_eye_fallback_height: float = 1.67  ## used only if the Head bone isn't found
@export var fp_head_follow: float = 0.45  ## 0 = rock-steady eye, 1 = eye follows the animated head fully (stunts always follow)
@export var fp_pitch_min_deg: float = -80.0
@export var fp_pitch_max_deg: float = 80.0
@export var fp_bob_amount: float = 0.018  ## extra head-bob height (m) at full run, 0 = off
@export var fp_bob_speed: float = 1.35
@export var fp_strafe_roll_deg: float = 1.0  ## tiny camera tilt when strafing
@export var fp_show_arms: bool = true  ## first-person view-model: only the arms are drawn (head / torso never are)
@export var fp_face_turn_speed: float = 38.0  ## body snaps to the view direction in first person
@export var fp_assist_dot: float = 0.55  ## aim-assist cone in first person (tighter than third person)

@export_group("Combat")
@export var punch_damage: int = 10
@export var combo_window: float = 0.55
@export var lunge_speed: float = 4.0
@export var assist_range: float = 3.5
@export var air_lunge_speed: float = 6.5
@export var air_attack_lift: float = 2.0
@export var hit_stop_time: float = 0.06
@export var hurt_time: float = 0.35
@export var hurt_invuln: float = 0.7
@export var knockdown_time: float = 0.85
@export var knockdown_damage: int = 25  ## a single hit this strong knocks the player down (heavy / elite enemies)
@export var attack_buffer: float = 0.2  ## punch / kick pressed during dodge, roll, slide, vault or throw fires when it ends
@export var getup_time: float = 0.55
@export var block_damage_mult: float = 0.2
@export var block_speed_mult: float = 0.4
@export var dodge_speed: float = 7.5
@export var dodge_time: float = 0.35
@export var dodge_cooldown: float = 0.5
@export var hurt_shake: float = 0.1
## Seconds to let the death clip read before PauseMenu shows GAME OVER.
@export var respawn_delay: float = 1.2

@export_group("Stunts")
@export var roll_min_drop: float = 0.9  ## landing this far below where you left the floor (m) + pushing forward = roll
@export var roll_min_fall: float = 5.0  ## and at least this landing speed (m/s)
@export var roll_time: float = 0.55
@export var roll_speed: float = 6.5
@export var slide_min_speed: float = 5.2  ## must be running at least this fast: Dodge while running = slide
@export var slide_time: float = 0.7
@export var slide_speed: float = 8.5
@export var slide_height: float = 0.9  ## capsule height while sliding (passes under low barriers)
@export var slide_tilt_deg: float = 50.0  ## procedural lean-back when there is no slide clip
@export var wall_slide_speed: float = 2.0
@export var wall_cling_max: float = 1.1
@export var wall_kick_h: float = 6.5  ## push away from the wall
@export var wall_kick_v: float = 7.5
@export var wall_cooldown: float = 0.25
@export var wall_floor_gap: float = 0.5  ## no wall cling/jump this close to the floor

@export_group("Wall Run")
@export var wallrun_min_speed: float = 4.5  ## run into a wall (Run held) at this speed to run along / up it
@export var wallrun_speed: float = 6.5
@export var wallrun_time: float = 1.3
@export var wallrun_up: float = 5.0  ## climb speed, fades out (head-on = run up the wall)
@export var wallrun_tilt_deg: float = 32.0

@export_group("Collision")
@export var step_height: float = 0.4  ## auto step-up over small ledges / curbs
@export var push_force: float = 3.0  ## shove on RigidBody3D props
@export var cam_clip_radius: float = 0.15  ## camera never clips into walls

@export_group("Combat Feel")
@export var combo_cancel_at: float = 0.15  ## 0..1 between hit end and clip end: lower = snappier chaining
@export var approach_speed: float = 8.0  ## dash toward the assisted enemy before the hit lands
@export var attack_stop_dist: float = 1.0
@export var parry_window: float = 0.18  ## block right before the hit lands = parry
@export var counter_time: float = 0.7  ## after a parry the next attack is boosted
@export var counter_mult: float = 2.0

@export_group("Combat Camera")
@export var focus_range: float = 8.0
@export var focus_zoom: float = 3.3  ## spring length while fighting (base is the scene value)
@export var focus_fov: float = 0.0
@export var focus_shift: float = 0.08  ## how far the view slides toward the enemy
@export var focus_turn: float = 0.6  ## auto-yaw speed that keeps the enemy group inside the view cone (0 = off)
@export var focus_cone_deg: float = 38.0  ## enemies inside this angle from the view centre never trigger auto-yaw
@export var focus_max_targets: int = 4  ## how many nearest enemies are framed together
@export var focus_spread_zoom: float = 0.3  ## extra camera distance per metre of enemy spread
@export var focus_zoom_max: float = 4.5
@export var combat_focus_time: float = 2.2  ## seconds the focus stays after the last attack / hit

@export_group("Carry")
@export var grab_range: float = 1.8
@export var grab_time: float = 0.4  ## prop attaches at half of this
@export var throw_time: float = 0.5
@export var throw_release: float = 0.2  ## prop leaves hands at this time
@export var carry_speed_mult: float = 0.75
@export var hold_bone: String = ""  ## hand bone name; empty = auto-detect right hand
@export var hold_hand_offset: Vector3 = Vector3.ZERO  ## grip point in hand-bone space (tune if bag floats off palm)
@export var hold_yaw_deg: float = -90.0  ## bag yaw vs body: -90 = back panel toward body (right hand), 90 for left
@export var hold_offset: Vector3 = Vector3(0.0, 1.05, 0.6)  ## fallback if no hand bone found (relative to Visuals)

@export_group("Enemy Grab")
@export var enemy_grab_range: float = 1.7
@export var enemy_hold_offset: Vector3 = Vector3(0.0, 0.45, 0.85)  ## held enemy position in Visuals space (z = forward)
@export var enemy_hold_max: float = 3.0  ## seconds before the enemy breaks free and shoves you back
@export var enemy_throw_speed: float = 13.0
@export var enemy_throw_lift: float = 4.5
@export var enemy_throw_gravity: float = 24.0
@export var enemy_throw_damage: int = 30  ## damage to the thrown enemy on landing
@export var enemy_splash_radius: float = 1.7  ## landing + flight collision radius that hurts other enemies
@export var enemy_splash_damage: int = 15

@export_group("Hang & Vault")
@export var hang_reach: float = 1.9  ## only for grab detection / fallback; holding uses the real hand bones
@export var hang_grab_radius: float = 0.6
@export var hang_shimmy_speed: float = 1.8
@export var hang_grip_extend: float = 0.08  ## palm point beyond the wrist bone
@export var hang_swing_damping: float = 1.4
@export var vault_time: float = 0.6
@export var vault_height: float = 1.25  ## arc peak above the straight line

@export_group("Animation")
@export var default_blend: float = 0.12
@export var max_elbow_bend_deg: float = 75.0  ## clamps LowerArm bend (fixes elbow pinch); lower = safer

@export_group("Look")
@export var ps1_material: bool = true

## anim, hit window start/end (s), total length (s), damage multiplier
const COMBO := [
	{"anim": "punch1", "hit_start": 0.10, "hit_end": 0.225, "length": 0.42, "mult": 1, "reach": 0.8, "size": Vector3(1.1, 1.3, 1.0), "hit_stop": 0.04, "speed": 1.2},
	{"anim": "punch2", "hit_start": 0.10, "hit_end": 0.225, "length": 0.42, "mult": 1, "reach": 0.9, "size": Vector3(1.2, 1.4, 1.1), "hit_stop": 0.05, "speed": 1.2},
	{"anim": "punch1", "hit_start": 0.09, "hit_end": 0.20, "length": 0.37, "mult": 1, "reach": 0.9, "size": Vector3(1.2, 1.4, 1.1), "hit_stop": 0.05, "speed": 1.35},
	{"anim": "kick", "hit_start": 0.17, "hit_end": 0.34, "length": 0.6, "mult": 2, "reach": 1.1, "size": Vector3(1.4, 1.5, 1.4), "hit_stop": 0.11, "speed": 1.0, "finisher": true, "lunge": 6.0},
]
const RUN_PUNCH := {"anim": "punch2", "hit_start": 0.10, "hit_end": 0.26, "length": 0.5, "mult": 2, "reach": 1.2, "size": Vector3(1.3, 1.4, 1.4), "hit_stop": 0.09, "speed": 1.1, "finisher": true, "lunge": 8.5}
const AIR_KICK := {"anim": "air_kick", "hit_start": 0.06, "hit_end": 0.4, "length": 0.55, "mult": 2, "reach": 1.0, "size": Vector3(1.4, 1.8, 1.3), "hit_stop": 0.08}
const KICK := {"anim": "kick", "hit_start": 0.17, "hit_end": 0.34, "length": 0.6, "mult": 2, "reach": 1.05, "size": Vector3(1.3, 1.5, 1.3), "hit_stop": 0.09}

@onready var visuals: Node3D = $Visuals
@onready var model: Node3D = $Visuals/Model
@onready var hitbox: Area3D = $Visuals/HitBox
@onready var hit_shape: CollisionShape3D = $Visuals/HitBox/CollisionShape3D
@onready var cam_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var anim: AnimationPlayer = model.find_child("AnimationPlayer", true, false)
@onready var body_shape: CollisionShape3D = $CollisionShape3D

var jump_velocity: float = 0.0  ## derived from jump_height in _ready
var _jumping: bool = false  ## rising from a button jump (can be cut short)
var _was_on_floor: bool = true
var _fall_speed: float = 0.0
var _land_t: float = 0.0
var _squash: float = 0.0
var _lean: Vector2 = Vector2.ZERO  ## x = forward pitch, y = side roll
var _last_yaw: float = 0.0
var _model_basis: Basis
var _cam_offset: Vector3
var _base_fov: float = 75.0
var _yaw: float = 0.0
var _pitch: float = deg_to_rad(-12.0)
var _coyote: float = 0.0
var _jump_buf: float = 0.0
var _swallow_click: bool = false

var _state: State = State.MOVE
var _state_t: float = 0.0
var _invuln: float = 0.0
var _dodge_cd: float = 0.0
var _dodge_buf: float = 0.0
var _blockstun: float = 0.0
var _shake: float = 0.0
var _shake_phase: float = 0.0
var _dodge_dir: Vector3 = Vector3.ZERO

var _atk: Dictionary = {}
var _combo_step: int = 0
var _combo_timer: float = 0.0
var _punch_buffered: bool = false
var _target_enemy: Node3D = null
var _held_enemy: Node3D = null
var _hold_t: float = 0.0
var _flying: Array = []  ## thrown enemies in flight: {node, vel, t, hit}
var _punch_buf: float = 0.0
var _kick_buf: float = 0.0
var _hit_stamp: int = -1000
var _kick_buffered: bool = false
var _striking: bool = false
var _current_damage: int = 0
var _lunge_dir: Vector3 = Vector3.ZERO
var _lunge_active: bool = false
var _hit_targets: Array = []
var _air_atk: bool = false
var _air_used: bool = false

var _pipe: Pipe = null
var _hang_axis: Vector3 = Vector3.RIGHT
var _hang_face: Vector3 = Vector3.BACK
var _hang_cd: float = 0.0
var _hang_yaw: float = 0.0
var _swing: float = 0.0
var _swing_vel: float = 0.0
var _sk: Skeleton3D = null
var _bone_hr: int = -1
var _bone_hl: int = -1
var _bone_fr: int = -1
var _bone_fl: int = -1
var _vault_from: Vector3 = Vector3.ZERO
var _vault_to: Vector3 = Vector3.ZERO
var _held: Prop = null
var _target_prop: Prop = null
var _hold_anchor: Marker3D

var _model_pos: Vector3 = Vector3.ZERO
var _body_cap: CapsuleShape3D = null
var _cap_h: float = 1.8
var _cap_y: float = 0.0
var _roll_dir: Vector3 = Vector3.ZERO
var _slide_dir: Vector3 = Vector3.ZERO
var _wall_n: Vector3 = Vector3.ZERO
var _wall_cd: float = 0.0
var _kick_lock: float = 0.0
var _stunt_anim_t: float = 0.0
var _flip_t: float = 0.0
var _flip_dur: float = 0.5
var _flip_ang: float = 0.0
var _drop: float = 0.0
var _assist_target: Node3D = null
var _combat_t: float = 0.0
var _focus: float = 0.0
var _focus_scan: float = 0.0
var _focus_enemy: Node3D = null
var _focus_nodes: Array = []
var _pitch_bias: float = 0.0
var _base_arm: float = 4.0
var _fov_kick: float = 0.0
var _cam_idle: float = 0.0
var _cam_last: Vector2 = Vector2.ZERO
var _pre_vel: Vector3 = Vector3.ZERO
var _roll_buf: float = 0.0
var _speed_mem: float = 0.0
var _fx_t: float = 0.0
var _last_floor_y: float = 0.0
var _tuck: float = 0.0
var _wall_off: Vector3 = Vector3.ZERO
var _cam_vel: Vector3 = Vector3.ZERO
var _cam_shift: Vector3 = Vector3.ZERO
var _cam_ahead: Vector3 = Vector3.ZERO
var _arm_len: float = 4.0
var _arm_goal: float = 4.0
var _wallrun_dir: Vector3 = Vector3.ZERO
var _wallrun_side: float = 1.0
var _counter_t: float = 0.0
var _hit_base: Vector3 = Vector3.ZERO
var _fp: bool = false
var _fp_t: float = 0.0
var _fpk: float = 0.0
var _fp_snap: bool = true
var _fp_y: float = 1.67
var _fp_rest_y: float = 1.47
var _fp_bone: int = -1
var _fp_roll: float = 0.0
var _bob_phase: float = 0.0
var _bob_amp: float = 0.0
var _fp_hud: CanvasLayer
var _body_mi: MeshInstance3D
var _fp_arms: MeshInstance3D

var _loco: String = "idle"
var _h_smooth: float = 0.0
var _anim_speed: float = 1.0

## Runtime phone system. The phone UI is created automatically by PhoneSystem.
## phone_open is public so gameplay/UI systems can safely query the current state.
var phone_open: bool = false
var phone_system: PhoneSystem

## Online: replicated by MultiplayerSynchronizer (owner writes, puppets read).
var net_pos: Vector3 = Vector3.ZERO
var net_vis_basis: Basis = Basis.IDENTITY
var net_model_basis: Basis = Basis.IDENTITY
var net_model_pos: Vector3 = Vector3.ZERO
var net_visible: bool = true
var net_anim: String = "idle"
var net_anim_speed: float = 1.0
var net_anim_seq: int = 0
var _is_local: bool = true
var net_hp: int = 100
var net_hp_max: int = 100
var net_coins: int = 0
var _stun_dur: float = 0.0
var _net_seq_seen: int = 0


func _ready() -> void:
	_is_local = is_multiplayer_authority()
	add_to_group("player" if _is_local else "remote_players")
	if Net.started:
		_setup_net_sync()
	if not _is_local:
		_setup_puppet()
		return
	spring_arm.add_excluded_object(get_rid())
	jump_velocity = sqrt(2.0 * rise_gravity * jump_height)
	_model_basis = model.basis
	_last_yaw = visuals.rotation.y
	_cam_offset = cam_pivot.position
	_cam_offset.y = cam_height
	_base_fov = camera.fov
	var start := cam_pivot.global_position
	cam_pivot.top_level = true  # follows smoothly instead of being glued to the body
	cam_pivot.global_position = start
	hitbox.monitoring = false
	hitbox.collision_mask |= 2  # PvP: also detect other players (layer 2); filtered by PvP.can_hit
	if hit_shape.shape != null:
		hit_shape.shape = hit_shape.shape.duplicate()
	_model_pos = model.position
	_hit_base = hitbox.position
	floor_snap_length = step_height + 0.15
	floor_max_angle = deg_to_rad(50.0)
	floor_constant_speed = true
	safe_margin = 0.01
	var cs := SphereShape3D.new()
	cs.radius = cam_clip_radius
	spring_arm.shape = cs
	spring_arm.margin = 0.05
	_base_arm = cam_distance
	_arm_len = _base_arm
	_arm_goal = _base_arm
	# Camera is placed manually in _process (smooth pull-in, no physics-tick jitter);
	# SpringArm3D stays only as the collision sensor.
	cam_pivot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.reparent(cam_pivot, false)
	camera.top_level = true
	_body_cap = body_shape.shape.duplicate() as CapsuleShape3D
	if _body_cap != null:
		body_shape.shape = _body_cap
		_cap_h = _body_cap.height
		_cap_y = body_shape.position.y
	_setup_hold_anchor()
	_cache_hand_bones()
	_cache_fp()
	_build_fp_hud()
	_ensure_view_action()
	hitbox.body_entered.connect(_on_hitbox_body_entered)
	GameState.player_died.connect(_on_died)
	if ps1_material:
		_apply_ps1_look(model)
	PlayerFX.attach(self)
	_build_fp_arms()
	if anim:
		anim.playback_default_blend_time = default_blend
		for n in ["idle", "walk", "run", "fall", "block", "hang"]:
			if anim.has_animation(n):
				anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_soften_arms()
		anim.play("idle")
	else:
		push_warning("Player: no AnimationPlayer found inside the model")
	# Create the phone system as a child so it follows the player's lifetime.
	# PhoneSystem handles its own input action, UI, animation modifier and death cleanup.
	if phone_system == null:
		phone_system = PhoneSystem.new()
		phone_system.name = "PhoneSystem"
		add_child(phone_system)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------------ network
## Local player = simulated here (authority). Remote player = puppet driven by net_* vars.
func _setup_net_sync() -> void:
	var cfg := SceneReplicationConfig.new()
	for prop in ["net_pos", "net_vis_basis", "net_model_basis", "net_model_pos",
			"net_visible", "net_anim", "net_anim_speed", "net_anim_seq", "net_hp", "net_hp_max", "net_coins"]:
		var path := NodePath(".:" + prop)
		cfg.add_property(path)
		cfg.property_set_replication_mode(path, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var syncer := MultiplayerSynchronizer.new()
	syncer.name = "NetSync"
	syncer.replication_config = cfg
	syncer.replication_interval = 0.04
	syncer.root_path = NodePath("..")
	syncer.set_multiplayer_authority(get_multiplayer_authority())
	add_child(syncer)


func _setup_puppet() -> void:
	set_physics_process(false)
	set_process_unhandled_input(false)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam_pivot.queue_free()  # puppets have no camera; the owner's camera is local to them
	net_pos = global_position
	net_vis_basis = visuals.basis
	net_model_basis = model.basis
	net_model_pos = model.position
	if ps1_material:
		_apply_ps1_look(model)
	PlayerFX.attach(self)
	if anim:
		anim.playback_default_blend_time = default_blend
		for n in ["idle", "walk", "run", "fall", "block", "hang"]:
			if anim.has_animation(n):
				anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_soften_arms()
		anim.play("idle")


func _puppet_process(delta: float) -> void:
	var k := 1.0 - exp(-18.0 * delta)
	if global_position.distance_to(net_pos) > 4.0:
		global_position = net_pos
	else:
		global_position = global_position.lerp(net_pos, k)
	visuals.basis = visuals.basis.orthonormalized().slerp(net_vis_basis.orthonormalized(), k)
	model.basis = net_model_basis
	model.position = net_model_pos
	visuals.visible = net_visible
	if anim == null:
		return
	anim.speed_scale = net_anim_speed
	if net_anim_seq != _net_seq_seen:
		_net_seq_seen = net_anim_seq
		if anim.has_animation(net_anim):
			if anim.current_animation == net_anim:
				anim.seek(0.0, true)
			else:
				anim.play(net_anim, 0.08)


func _net_publish() -> void:
	net_pos = global_position
	net_vis_basis = visuals.basis
	net_model_basis = model.basis
	net_model_pos = model.position
	net_visible = visuals.visible
	net_hp = GameState.health
	net_hp_max = GameState.max_health
	net_coins = GameState.coins


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(VIEW_ACTION) and not event.is_echo():
		if not (phone_open and phone_system != null and phone_system.is_typing()):
			toggle_first_person()
		return
	# Phone in hand: the mouse stays free for the phone UI; hold RMB to look around.
	if phone_open:
		if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_yaw -= event.relative.x * mouse_sensitivity
			_pitch = _clamp_pitch(_pitch - event.relative.y * mouse_sensitivity)
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * mouse_sensitivity
		_pitch = _clamp_pitch(_pitch - event.relative.y * mouse_sensitivity)
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_swallow_click = true  # the recapture click must not punch


func _process(delta: float) -> void:
	if _is_local:
		_update_camera(delta)
	else:
		_puppet_process(delta)


func _physics_process(delta: float) -> void:
	_invuln = maxf(_invuln - delta, 0.0)
	_dodge_cd = maxf(_dodge_cd - delta, 0.0)
	_hang_cd = maxf(_hang_cd - delta, 0.0)
	_wall_cd = maxf(_wall_cd - delta, 0.0)
	_kick_lock = maxf(_kick_lock - delta, 0.0)
	_counter_t = maxf(_counter_t - delta, 0.0)
	_roll_buf = maxf(_roll_buf - delta, 0.0)
	_speed_mem = maxf(Vector2(_pre_vel.x, _pre_vel.z).length(), _speed_mem - 20.0 * delta)
	_jump_buf = maxf(_jump_buf - delta, 0.0)
	_state_t += delta
	_tick_flying(delta)

	_apply_gravity(delta)

	if _state == State.DEAD:
		velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
		move_and_slide()
		_net_publish()
		return

	# Phone in hand: walking is allowed. Actions that need both hands stow it (PhoneSystem closes it).

	var on_floor := is_on_floor()
	if on_floor:
		_coyote = coyote_time
		_air_used = false
		_jumping = false
	else:
		_coyote -= delta
	_land_t = maxf(_land_t - delta, 0.0)

	var swallow := _swallow_click
	_swallow_click = false
	var typing := phone_open and phone_system != null and phone_system.is_typing()
	var punch_p := Input.is_action_just_pressed("punch") and not swallow and not phone_open  # left click = phone UI
	var kick_p := Input.is_action_just_pressed("kick") and not typing
	var dodge_p := Input.is_action_just_pressed("dodge") and not typing
	var grab_p := Input.is_action_just_pressed("grab") and not typing
	if Input.is_action_just_pressed("jump") and not typing:
		_jump_buf = jump_buffer

	# attack input buffer: presses during recovery states are kept for a moment
	_punch_buf = maxf(_punch_buf - delta, 0.0)
	_kick_buf = maxf(_kick_buf - delta, 0.0)
	if _state in [State.DODGE, State.ROLL, State.SLIDE, State.THROW, State.VAULT, State.GRAB]:
		if punch_p:
			_punch_buf = attack_buffer
		if kick_p:
			_kick_buf = attack_buffer
	elif _state == State.MOVE or _state == State.BLOCK:
		if _punch_buf > 0.0:
			punch_p = true
			_punch_buf = 0.0
		if _kick_buf > 0.0:
			kick_p = true
			_kick_buf = 0.0

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if typing:
		input_dir = Vector2.ZERO
	var move_dir := Basis(Vector3.UP, _yaw) * Vector3(input_dir.x, 0.0, input_dir.y)
	var target := Vector3.ZERO
	var accel := acceleration

	match _state:
		State.MOVE:
			var speed := walk_speed * phone_walk_mult if phone_open else (run_speed if Input.is_action_pressed("run") else walk_speed)
			if _land_t > 0.0:
				speed *= 0.45
			target = move_dir * speed
			if _combo_timer > 0.0:
				_combo_timer -= delta
				if _combo_timer <= 0.0:
					_combo_step = 0
			if not on_floor and _try_hang():
				pass
			elif not on_floor and _try_wall(move_dir):
				pass
			elif _jump_buf > 0.0 and on_floor and _try_vault(move_dir):
				pass
			elif _jump_buf > 0.0 and on_floor and _try_wallrun(move_dir, true):
				pass
			elif _jump_buf > 0.0 and _coyote > 0.0:
				velocity.y = jump_velocity
				_jumping = true
				_coyote = 0.0
				_jump_buf = 0.0
				_land_t = 0.0
				_squash = -land_squash * 0.7  # stretch on take-off
			if _kick_lock > 0.0:
				target = Vector3(velocity.x, 0.0, velocity.z)
			if dodge_p and not on_floor:
				_roll_buf = 0.45  # Dodge in the air = roll on landing
			if _state != State.MOVE:
				pass
			elif dodge_p and on_floor and _dodge_cd <= 0.0:
				if Vector2(velocity.x, velocity.z).length() >= slide_min_speed:
					_start_slide(move_dir)
				else:
					_start_dodge(move_dir)
			elif grab_p and on_floor:
				_try_grab()
			elif (punch_p or kick_p) and not on_floor:
				_start_air_attack()
			elif punch_p:
				if Input.is_action_pressed("run") and Vector2(velocity.x, velocity.z).length() >= slide_min_speed:
					_start_attack(RUN_PUNCH)
				else:
					_start_attack(_next_combo())
			elif kick_p:
				_start_attack(KICK)
			elif Input.is_action_pressed("block") and on_floor and not typing:
				_state = State.BLOCK
				_state_t = 0.0
		State.BLOCK:
			target = move_dir * walk_speed * block_speed_mult
			if not Input.is_action_pressed("block") or not on_floor:
				_state = State.MOVE
			elif dodge_p and _dodge_cd <= 0.0:
				_start_dodge(move_dir)
			elif punch_p:
				_start_attack(_next_combo())
			elif kick_p:
				_start_attack(KICK)
		State.ATTACK:
			if dodge_p and not _air_atk and _dodge_cd <= 0.0 and _state_t >= float(_atk["hit_end"]):
				_start_dodge(move_dir)
			elif _air_atk and on_floor and _state_t > 0.08:
				_end_strike()  # landed: cancel the flying kick
				_state = State.MOVE
				_state_t = 0.0
			else:
				_tick_attack(punch_p, kick_p)
			if _air_atk:
				accel = 90.0
			var spd := air_lunge_speed if _air_atk else float(_atk.get("lunge", lunge_speed))
			target = _lunge_dir * spd if (_lunge_active or _air_atk) else Vector3.ZERO
			if is_instance_valid(_assist_target) and not _air_atk and _state == State.ATTACK:
				var to_t := _assist_target.global_position - global_position
				to_t.y = 0.0
				var dist := to_t.length()
				if dist > 0.05:
					_lunge_dir = to_t / dist
					visuals.rotation.y = lerp_angle(visuals.rotation.y, atan2(to_t.x, to_t.z), 1.0 - exp(-18.0 * delta))
				if dist <= attack_stop_dist:
					target = Vector3.ZERO
				elif _state_t < float(_atk["hit_end"]):
					target = _lunge_dir * approach_speed
					accel = 120.0
		State.DODGE:
			target = _dodge_dir * dodge_speed
			accel = 90.0
			if _state_t >= dodge_time:
				_state = State.MOVE
				_state_t = 0.0
		State.GRAB:
			accel = 30.0
			_tick_grab()
		State.CARRY:
			target = move_dir * walk_speed * carry_speed_mult
			_tick_carry(grab_p, punch_p or kick_p)
		State.THROW:
			accel = 30.0
			_tick_throw()
		State.HANG:
			_tick_hang(delta, move_dir)
		State.VAULT:
			_tick_vault()
		State.ROLL:
			target = _roll_dir * roll_speed
			accel = 90.0
			if _state_t >= roll_time or (is_on_wall() and _state_t > 0.12):
				_state = State.MOVE
				_state_t = 0.0
		State.SLIDE:
			target = _slide_dir * lerpf(slide_speed, slide_speed * 0.35, clampf(_state_t / slide_time, 0.0, 1.0))
			accel = 120.0
			if not on_floor and _state_t > 0.1:
				_end_slide()
			elif is_on_wall() and _state_t > 0.12 and not _blocked_above():
				_end_slide()
			elif _state_t >= slide_time and (not _blocked_above() or _state_t >= slide_time + 1.5):
				_end_slide()
		State.WALL:
			target = -_wall_n * 0.8
			_tick_wall(move_dir, on_floor)
		State.WALLRUN:
			target = _wallrun_dir * wallrun_speed - _wall_n
			accel = 120.0
			_tick_wallrun(on_floor)
		State.KNOCKDOWN:
			accel = 14.0
			if _state_t >= knockdown_time:
				_state = State.GETUP
				_state_t = 0.0
				_play("getup", 0.08, 1.0, true)  # optional clip
		State.GETUP:
			accel = 30.0
			if _state_t >= getup_time:
				_state = State.MOVE
				_state_t = 0.0
				_invuln = maxf(_invuln, 0.3)
		State.HURT:
			accel = 14.0
			if _state_t >= maxf(hurt_time, _stun_dur):
				_stun_dur = 0.0
				_state = State.MOVE
				_state_t = 0.0

	_apply_horizontal(target, accel, on_floor, delta)

	# face movement direction (model forward = +Z)
	if _state == State.MOVE or _state == State.BLOCK or _state == State.CARRY:
		if _fp:
			if _kick_lock <= 0.0:
				visuals.rotation.y = lerp_angle(visuals.rotation.y, _yaw + PI, 1.0 - exp(-fp_face_turn_speed * delta))
		elif move_dir.length() > 0.1 and _kick_lock <= 0.0:
			var target_yaw := atan2(move_dir.x, move_dir.z)
			visuals.rotation.y = lerp_angle(visuals.rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))

	if _state != State.VAULT and _state != State.HANG:
		_fall_speed = maxf(-velocity.y, 0.0)
		_pre_vel = velocity
		if on_floor and (_state == State.MOVE or _state == State.BLOCK or _state == State.CARRY or _state == State.ATTACK):
			_try_step(delta)
		move_and_slide()
		_push_bodies()
		_check_landing()
	else:
		_was_on_floor = true  # leaving a pipe / vault is not a hard landing
		_fall_speed = 0.0
	_update_held_enemy()
	_update_feel(delta)
	if _state == State.SLIDE or _state == State.WALLRUN:
		_fx_t -= delta
		if _fx_t <= 0.0:
			_fx_t = 0.07
			if _state == State.SLIDE:
				_dust(global_position + Vector3.UP * 0.1, Color(0.72, 0.7, 0.64))
			else:
				_dust(global_position + Vector3.UP * 0.2 - _wall_n * 0.3, Color(1.0, 0.85, 0.4))
	_blink()
	_update_animation(delta)
	_net_publish()


# ----------------------------------------------------------------- movement
func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		return
	var g := rise_gravity if velocity.y > 0.0 else fall_gravity
	if _jumping:
		var held := Input.is_action_pressed("jump")
		if not held and velocity.y > 0.0:
			velocity.y *= jump_cut_mult
			_jumping = false
		elif held and absf(velocity.y) < 1.5:
			g *= apex_gravity_mult
	velocity.y = maxf(velocity.y - g * delta, -max_fall_speed)


## Separate grip for speeding up, stopping and reversing. In the air, momentum is kept.
func _apply_horizontal(target: Vector3, accel: float, on_floor: bool, delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var rate := accel
	if _state == State.MOVE or _state == State.BLOCK or _state == State.CARRY:
		if target.length() < 0.1:
			rate = deceleration if on_floor else deceleration * 0.1
		elif flat.dot(target) < 0.0:
			rate = accel * reverse_boost
	if not on_floor and accel <= acceleration:
		rate *= air_control
	flat = flat.move_toward(target, rate * delta)
	velocity.x = flat.x
	velocity.z = flat.z


func _check_landing() -> void:
	var now := is_on_floor()
	if now and not _was_on_floor and _fall_speed > 3.0:
		if _fall_speed >= roll_min_fall and ((_last_floor_y - global_position.y) >= roll_min_drop or _roll_buf > 0.0) and _state == State.MOVE and _start_roll():
			pass
		else:
			_squash = land_squash * clampf(_fall_speed / hard_land_speed, 0.35, 1.0)
			if _fall_speed >= hard_land_speed:
				_land_t = hard_land_time
	if now:
		_last_floor_y = global_position.y
	_was_on_floor = now


## Procedural polish on top of the clips: lean into runs and turns, squash and stretch.
func _update_feel(delta: float) -> void:
	var yaw := visuals.rotation.y
	var turn_rate := wrapf(yaw - _last_yaw, -PI, PI) / maxf(delta, 0.001)
	_last_yaw = yaw
	var want := Vector2.ZERO
	if _state == State.MOVE and is_on_floor() and not _fp:
		var k := clampf(Vector2(velocity.x, velocity.z).length() / run_speed, 0.0, 1.0)
		want.x = deg_to_rad(lean_forward_deg) * k * k
		want.y = clampf(-turn_rate * 0.03, -1.0, 1.0) * deg_to_rad(lean_side_deg) * k
	elif _state == State.WALLRUN:
		want.y = deg_to_rad(wallrun_tilt_deg) * _wallrun_side
	_lean = _lean.lerp(want, 1.0 - exp(-10.0 * delta))
	_squash = lerpf(_squash, 0.0, 1.0 - exp(-12.0 * delta))
	var scl := Basis.from_scale(Vector3(1.0 + _squash * 0.6, 1.0 - _squash, 1.0 + _squash * 0.6))

	# procedural stunt pose (roll / wall flip / slide) when there is no dedicated clip
	var drop_want := 0.0
	if _flip_t > 0.0:
		_flip_t = maxf(_flip_t - delta, 0.0)
		var fk := 1.0 - _flip_t / _flip_dur
		_flip_ang = TAU * fk * fk * (3.0 - 2.0 * fk)
		if _flip_t <= 0.0:
			_flip_ang = 0.0
	elif _state == State.SLIDE:
		_flip_ang = lerpf(_flip_ang, -deg_to_rad(slide_tilt_deg), 1.0 - exp(-18.0 * delta))
		drop_want = 0.35
	elif _state == State.WALLRUN and _wallrun_dir == Vector3.ZERO:
		_flip_ang = lerpf(_flip_ang, -deg_to_rad(28.0), 1.0 - exp(-12.0 * delta))
	else:
		_flip_ang = lerpf(_flip_ang, 0.0, 1.0 - exp(-14.0 * delta))
	_drop = lerpf(_drop, drop_want, 1.0 - exp(-18.0 * delta))
	_tuck = lerpf(_tuck, 1.0 if _flip_t > 0.0 else 0.0, 1.0 - exp(-16.0 * delta))
	var fb := Basis(Vector3.RIGHT, _flip_ang)
	scl = Basis.from_scale(Vector3(1.0, 1.0 - 0.38 * _tuck, 1.0)) * scl
	var wo := Vector3.ZERO
	if _state == State.WALL or _state == State.WALLRUN:
		wo = visuals.global_transform.basis.inverse() * (_wall_n * 0.14)
	_wall_off = _wall_off.lerp(wo, 1.0 - exp(-14.0 * delta))
	model.basis = fb * Basis(Vector3.RIGHT, _lean.x) * Basis(Vector3.BACK, _lean.y) * scl * _model_basis
	model.position = _model_pos + Vector3.UP * 0.55 - fb * (Vector3.UP * 0.55) - Vector3.UP * _drop + _wall_off


func _update_camera(delta: float) -> void:
	delta = clampf(delta / maxf(Engine.time_scale, 0.05), 0.0, 0.05)
	_fp_t = move_toward(_fp_t, 1.0 if _fp else 0.0, delta / maxf(fp_transition, 0.01))
	var fpk := _fp_t * _fp_t * (3.0 - 2.0 * _fp_t)
	_fpk = fpk
	var plo := lerpf(deg_to_rad(pitch_min_deg), deg_to_rad(fp_pitch_min_deg), fpk)
	var phi := lerpf(deg_to_rad(pitch_max_deg), deg_to_rad(fp_pitch_max_deg), fpk)
	if _pitch < plo or _pitch > phi:
		_pitch = lerpf(_pitch, clampf(_pitch, plo, phi), 1.0 - exp(-12.0 * delta))
	if absf(wrapf(_yaw - _cam_last.x, -PI, PI)) > 0.0008 or absf(_pitch - _cam_last.y) > 0.0008:
		_cam_idle = 0.0
	else:
		_cam_idle += delta
	var stick := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	if stick.length() > 0.16:
		_cam_idle = 0.0
		_yaw -= stick.x * stick_sensitivity * delta
		_pitch = _clamp_pitch(_pitch - stick.y * stick_sensitivity * delta)

	# --- combat focus: frame the whole group (weighted centre), zoom by spread
	_combat_t = maxf(_combat_t - delta, 0.0)
	_focus_scan -= delta
	if _focus_scan <= 0.0:
		_focus_scan = 0.15
		_scan_focus()
	var cen := Vector3.ZERO
	var wsum := 0.0
	var spread := 0.0
	for e in _focus_nodes:
		if not is_instance_valid(e):
			continue
		var d: Vector3 = (e as Node3D).global_position - global_position
		d.y = 0.0
		var w := 1.0 / (1.0 + d.length() * 0.5)
		cen += d * w
		wsum += w
		spread = maxf(spread, d.length())
	if wsum > 0.0:
		cen /= wsum
	var fighting := _combat_t > 0.0 and wsum > 0.0 and _state != State.DEAD and not _fp
	_focus = move_toward(_focus, 1.0 if fighting else 0.0, delta * 1.2)
	var f := _focus * _focus * (3.0 - 2.0 * _focus)
	var shift_t := (cen * focus_shift).limit_length(1.1) * f
	# soft auto-yaw: only when the group leaves the view cone, only when the player isn't steering the camera
	if focus_turn > 0.0 and f > 0.3 and cen.length() > 1.0 and _cam_idle > 0.5 and not _fp:
		var ang := wrapf(atan2(-cen.x, -cen.z) - _yaw, -PI, PI)
		var excess := absf(ang) - deg_to_rad(focus_cone_deg)
		if excess > 0.0:
			_yaw += signf(ang) * excess * (1.0 - exp(-focus_turn * f * delta))
	_cam_shift = _cam_shift.lerp(shift_t, 1.0 - exp(-3.0 * delta))

	# --- follow target
	var tp := get_global_transform_interpolated().origin
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var sprint := clampf((flat.length() - walk_speed) / maxf(run_speed - walk_speed, 0.1), 0.0, 1.0)
	var speed_k := clampf(flat.length() / run_speed, 0.0, 1.0)
	var ahead_t := Vector3.ZERO
	if _state == State.MOVE and is_on_floor():
		ahead_t = flat.limit_length(run_speed) / run_speed * cam_look_ahead  # never during attacks / lunges
	_cam_ahead = _cam_ahead.lerp(ahead_t, 1.0 - exp(-2.5 * delta))

	# dynamic: swing behind the run direction when the camera is left alone (replaces a reset button)
	if cam_auto_follow > 0.0 and f < 0.05 and _cam_idle > cam_auto_delay and _state == State.MOVE and not _fp \
			and is_on_floor() and flat.length() > walk_speed * 0.7:
		var ang2 := wrapf(atan2(-flat.x, -flat.z) - _yaw, -PI, PI)
		var a2 := absf(ang2)
		if a2 > deg_to_rad(12.0) and a2 < deg_to_rad(80.0):
			_yaw += ang2 * (1.0 - exp(-cam_auto_follow * speed_k * delta))

	var anchor := tp + _cam_offset
	var goal := anchor + _cam_shift + _cam_ahead
	if (_cam_shift + _cam_ahead).length() > 0.05:
		# the shifted pivot must never end up inside a wall
		var q := PhysicsRayQueryParameters3D.create(anchor, goal, 1)
		q.exclude = [get_rid()]
		var h := get_world_3d().direct_space_state.intersect_ray(q)
		if not h.is_empty():
			goal = (h["position"] as Vector3) - (goal - anchor).normalized() * 0.3

	var pos := cam_pivot.global_position
	if pos.distance_to(goal) > 4.0:
		pos = goal  # respawn / teleport: snap
		_cam_vel = Vector3.ZERO
	else:
		# dead zone in camera space (wider sideways than in depth), soft edge, shrinks when running / doing stunts
		var zs := lerpf(1.0, cam_dead_combat_mult, f) * lerpf(1.0, 0.35, sprint)
		if _state in [State.WALLRUN, State.SLIDE, State.ROLL, State.HANG, State.VAULT, State.DODGE]:
			zs *= 0.4
		var yb := Basis(Vector3.UP, _yaw)
		var off := goal - pos
		var zz := maxf(cam_dead_zone * zs, 0.001)
		var zx := zz * cam_dead_side
		var k := Vector2(off.dot(yb.x) / zx, off.dot(yb.z) / zz).length()
		var wk := smoothstep(0.5, 1.5, k)
		var dy := goal.y - pos.y
		var band := cam_dead_zone_y if (_state == State.MOVE and not is_on_floor()) else 0.0
		pos.x = _damp(pos.x, pos.x + off.x * wk, 0, cam_smooth_time, delta)
		pos.y = _damp(pos.y, goal.y - clampf(dy, -band, band), 1, cam_smooth_time_y, delta)
		pos.z = _damp(pos.z, pos.z + off.z * wk, 2, cam_smooth_time, delta)
	cam_pivot.global_position = pos
	cam_pivot.rotation.y = _yaw

	# pitch bias: a bit higher in fights, looks down when falling fast
	var bias_t := -deg_to_rad(cam_combat_pitch_deg) * f
	if not is_on_floor() and velocity.y < -6.0:
		bias_t -= clampf((-velocity.y - 6.0) * 0.012, 0.0, 0.12)
	_pitch_bias = lerpf(_pitch_bias, bias_t, 1.0 - exp(-3.0 * delta))
	spring_arm.rotation.x = clampf(_pitch + _pitch_bias * (1.0 - fpk), plo - 0.15 * (1.0 - fpk), phi)

	# zoom: run + stunts pull out, combat pulls in (more for a wide group); walls pull in fast and release slowly
	var group_len := clampf(focus_zoom + maxf(spread - 2.0, 0.0) * focus_spread_zoom, focus_zoom, focus_zoom_max)
	var extra := 0.0
	if _state in [State.SLIDE, State.WALLRUN, State.ROLL, State.DODGE]:
		extra = 0.25
	var want_len := lerpf(_base_arm + run_zoom_out * sprint + extra, group_len, f)
	_arm_goal = lerpf(_arm_goal, want_len, 1.0 - exp(-3.5 * delta))
	spring_arm.spring_length = _arm_goal
	var hit := spring_arm.get_hit_length()
	var rate := cam_pull_in if hit < _arm_len else cam_pull_out
	_arm_len = maxf(lerpf(_arm_len, hit, 1.0 - exp(-rate * delta)), 0.9)

	# place the camera
	var b := spring_arm.global_transform.basis
	var cpos := spring_arm.global_position + b * Vector3(0.0, 0.0, _arm_len)
	# --- first person blend: eye at the head, same yaw / pitch
	var strafe := 0.0
	if _fp and is_on_floor() and _state == State.MOVE and not phone_open:
		strafe = Input.get_axis("move_left", "move_right")
	_fp_roll = lerpf(_fp_roll, -strafe * deg_to_rad(fp_strafe_roll_deg) * speed_k, 1.0 - exp(-8.0 * delta))
	if fpk > 0.001:
		cpos = cpos.lerp(_fp_eye(tp, b, delta), fpk)
		b = b * Basis(Vector3.BACK, _fp_roll * fpk)
	_shake_phase += delta * 38.0
	_shake = lerpf(_shake, 0.0, 1.0 - exp(-10.0 * delta))
	cpos += (b.x * sin(_shake_phase * 1.7) + b.y * cos(_shake_phase * 2.3)) * _shake * 0.3
	camera.global_transform = Transform3D(b, cpos)

	# --- view-model: in first person the full body only casts a shadow, the arms mesh is what you see
	var fp_view := fpk > 0.8
	if _body_mi != null and _fp_arms != null:
		var shadow: int = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if fp_view else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if int(_body_mi.cast_shadow) != shadow:
			_body_mi.cast_shadow = shadow as GeometryInstance3D.ShadowCastingSetting
		var arms_on := fp_view and fp_show_arms
		if _fp_arms.visible != arms_on:
			_fp_arms.visible = arms_on
	elif model.visible == fp_view:
		model.visible = not fp_view  # no arms mesh could be built: hide the body so the camera is never inside the head
	if _fp_hud != null:
		_fp_hud.visible = fpk > 0.7 and _state != State.DEAD

	_fov_kick = lerpf(_fov_kick, 0.0, 1.0 - exp(-10.0 * delta))
	var fov_goal := lerpf(_base_fov + run_fov_add * sprint - focus_fov * f, fp_fov + run_fov_add * 1.5 * sprint, fpk) + _fov_kick * 0.15
	if _state == State.SLIDE or _state == State.WALLRUN or _state == State.ROLL:
		fov_goal += 3.0
	camera.fov = lerpf(camera.fov, fov_goal, 1.0 - exp(-8.0 * delta))
	_cam_last = Vector2(_yaw, _pitch)


func _scan_focus() -> void:
	var cand: Array = []
	for e in get_tree().get_nodes_in_group("enemies"):
		var n := e as Node3D
		if n == null or not n.is_inside_tree():
			continue
		var d := n.global_position.distance_to(global_position)
		if d < focus_range:
			cand.append([d, n])
	cand.sort_custom(func(x, y): return x[0] < y[0])
	_focus_nodes.clear()
	for i in mini(cand.size(), focus_max_targets):
		_focus_nodes.append(cand[i][1])
	_focus_enemy = _focus_nodes[0] if not _focus_nodes.is_empty() else null


func _damp(cur: float, target: float, i: int, smooth: float, delta: float) -> float:
	var omega := 2.0 / maxf(smooth, 0.0001)
	var x := omega * delta
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := cur - target
	var temp := (_cam_vel[i] + omega * change) * delta
	_cam_vel[i] = (_cam_vel[i] - omega * temp) * e
	return target + (change + temp) * e


func _nearest_enemy(max_d: float) -> Node3D:
	var best: Node3D = null
	var best_d := max_d
	for e in get_tree().get_nodes_in_group("enemies"):
		var n := e as Node3D
		if n == null:
			continue
		var d := n.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


# ---------------------------------------------------------------- animation
## Returns false if the clip doesn't exist (so callers can fall back).
func _play(clip: String, blend: float = 0.12, speed: float = 1.0, restart: bool = false) -> bool:
	if anim == null or not anim.has_animation(clip):
		return false
	anim.speed_scale = speed
	if anim.current_animation != clip:
		anim.play(clip, blend)
		net_anim_seq += 1
	elif restart:
		anim.seek(0.0, true)
		net_anim_seq += 1
	net_anim = clip
	net_anim_speed = speed
	return true


func _update_animation(delta: float) -> void:
	if _stunt_anim_t > 0.0:
		_stunt_anim_t -= delta
		return
	if _state in [State.ATTACK, State.HURT, State.DODGE, State.GRAB, State.THROW, State.HANG, State.VAULT, State.ROLL, State.SLIDE, State.WALL, State.WALLRUN, State.KNOCKDOWN, State.GETUP]:
		return
	if _state == State.BLOCK and _play("block", 0.1):
		return
	if not is_on_floor():
		_play("jump" if velocity.y > 1.0 else "fall", 0.1)
		return

	var h := Vector2(velocity.x, velocity.z).length()
	_h_smooth = lerpf(_h_smooth, h, clampf(12.0 * delta, 0.0, 1.0))
	var run_hi := walk_speed + (run_speed - walk_speed) * 0.6
	var run_lo := walk_speed + (run_speed - walk_speed) * 0.3
	if _h_smooth < 0.45:
		_loco = "idle"
	elif _loco == "run":
		if _h_smooth < run_lo:
			_loco = "walk"
	elif _h_smooth > run_hi:
		_loco = "run"
	elif _loco == "idle":
		_loco = "walk"

	var sp := 1.0
	if _loco == "run":
		sp = clampf(_h_smooth / run_anim_ref, 0.6, 1.2)
	elif _loco == "walk":
		sp = clampf(_h_smooth / walk_anim_ref, 0.55, 1.3)
	_anim_speed = lerpf(_anim_speed, sp, clampf(8.0 * delta, 0.0, 1.0))
	_play(_loco, 0.15, _anim_speed)


## Clamp the elbow bend in every clip: the guard pose folds LowerArm ~104 deg and the
## simple skin weights collapse ("candy wrapper") there.
func _soften_arms() -> void:
	var max_a := deg_to_rad(max_elbow_bend_deg)
	for n in anim.get_animation_list():
		var a := anim.get_animation(n)
		for t in a.get_track_count():
			if a.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			var p := String(a.track_get_path(t))
			if not (p.ends_with("LowerArm_L") or p.ends_with("LowerArm_R")):
				continue
			for k in a.track_get_key_count(t):
				var q: Quaternion = a.track_get_key_value(t, k)
				if q.w < 0.0:
					q = -q
				var ang := 2.0 * acos(clampf(q.w, -1.0, 1.0))
				if ang > max_a:
					a.track_set_key_value(t, k, Quaternion(q.get_axis(), max_a))


func _blink() -> void:
	if _state == State.DODGE or _invuln <= 0.15:
		visuals.visible = true
	else:
		visuals.visible = int(_invuln * 16.0) % 2 == 0


# ------------------------------------------------------------------- combat
func _next_combo() -> Dictionary:
	var d: Dictionary = COMBO[_combo_step]
	_combo_step = (_combo_step + 1) % COMBO.size()
	return d


func _start_attack(data: Dictionary) -> void:
	_state = State.ATTACK
	_state_t = 0.0
	_atk = data
	_hit_targets.clear()
	_punch_buffered = false
	_kick_buffered = false
	_end_strike()
	_current_damage = punch_damage * int(data["mult"])
	_combat_t = combat_focus_time
	if _counter_t > 0.0:
		_current_damage = int(_current_damage * counter_mult)
		_counter_t = 0.0
	var bs := hit_shape.shape as BoxShape3D
	if bs != null and data.has("size"):
		bs.size = data["size"]
		hitbox.position = _hit_base + Vector3(0.0, 0.0, float(data["reach"]) - 0.8)

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var face := Basis(Vector3.UP, _yaw) * Vector3(input_dir.x, 0.0, input_dir.y)
	if _fp:
		face = Basis(Vector3.UP, _yaw) * Vector3.FORWARD  # first person: always hit where you look
	elif face.length() < 0.1:
		face = visuals.global_transform.basis.z
	face.y = 0.0
	face = _assist_face(face.normalized(), fp_assist_dot if _fp else 0.17)
	visuals.rotation.y = atan2(face.x, face.z)
	_lunge_dir = face

	_play(String(data["anim"]), 0.04, float(data.get("speed", 1.0)), true)
	punched.emit(_combo_step)


func _start_air_attack() -> void:
	if _air_used:
		return
	_air_used = true
	_start_attack(AIR_KICK)
	_air_atk = true
	velocity.y = maxf(velocity.y, air_attack_lift)
	_play("air_kick", 0.05, 1.0, true)  # optional clip, falls back to kick


func _assist_face(face: Vector3, min_dot: float = 0.17) -> Vector3:
	var best: Node3D = null
	var best_d := assist_range
	for e in get_tree().get_nodes_in_group("enemies"):
		var n := e as Node3D
		if n == null or n == _held_enemy:
			continue
		var to := n.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > 0.05 and d < best_d and face.dot(to / d) > min_dot:
			best_d = d
			best = n
	_assist_target = best
	if best == null:
		return face
	var dir := best.global_position - global_position
	dir.y = 0.0
	return dir.normalized()


func _tick_attack(punch_p: bool, kick_p: bool) -> void:
	if punch_p:
		_punch_buffered = true
	if kick_p:
		_kick_buffered = true
	var hs: float = _atk["hit_start"]
	var he: float = _atk["hit_end"]
	var ln: float = _atk["length"]

	var striking := _state_t >= hs and _state_t < he
	if striking != _striking:
		_striking = striking
		_lunge_active = striking
		hitbox.set_deferred("monitoring", striking)

	if _state_t >= lerpf(he, ln, combo_cancel_at) and (_punch_buffered or _kick_buffered) and not _air_atk:
		if _kick_buffered:
			_start_attack(KICK)
		else:
			_start_attack(_next_combo())
	elif _state_t >= ln:
		_end_strike()
		_state = State.MOVE
		_state_t = 0.0
		_combo_timer = combo_window


## Enemies read this to decide when to block / dodge.
func is_attacking() -> bool:
	return _state == State.ATTACK or _state == State.THROW


func _end_strike() -> void:
	_air_atk = false
	_striking = false
	_lunge_active = false
	hitbox.set_deferred("monitoring", false)


func _start_dodge(dir: Vector3) -> void:
	_end_strike()
	var d := dir
	if d.length() < 0.1:
		d = visuals.global_transform.basis.z
	d.y = 0.0
	_dodge_dir = d.normalized()
	visuals.rotation.y = atan2(_dodge_dir.x, _dodge_dir.z)
	_state = State.DODGE
	_state_t = 0.0
	_dodge_cd = dodge_cooldown + dodge_time
	_invuln = maxf(_invuln, dodge_time + 0.05)
	if not _play("dodge", 0.05, 1.0, true):
		_play("run", 0.05, 1.6, true)  # fallback dash look until a dodge clip exists


func _on_hitbox_body_entered(body: Node3D) -> void:
	if body == self or body in _hit_targets:
		return
	var pvp := body.is_in_group("remote_players")
	if pvp and not PvP.can_hit(PvP.key_of(self), PvP.key_of(body)):
		return
	if body.has_method("take_damage"):
		_hit_targets.append(body)
		if pvp:
			_pvp_send(body)
		else:
			body.take_damage(_current_damage, global_position)
			var fin := _state == State.ATTACK and bool(_atk.get("finisher", false))
			if (_state == State.SLIDE or fin) and body.has_method("knock_down"):
				body.knock_down(global_position)
		var heavy := _current_damage >= punch_damage * 2
		var hs := hit_stop_time
		if _state == State.ATTACK and not _atk.is_empty():
			hs = float(_atk.get("hit_stop", hit_stop_time))
		hit_landed.emit(body)
		GameState.hit_stop(hs)
		_hit_fx(body.global_position + Vector3.UP * 1.1, heavy)
		_shake = 0.09 if heavy else 0.04
		_fov_kick = -6.0 if heavy else -3.0
		_combat_t = combat_focus_time


## Called by enemies. `from` = attacker position (for knockback / block direction).
func take_damage(amount: int, from: Vector3) -> void:
	if not _is_local:
		if multiplayer.is_server():
			_net_take_damage.rpc_id(get_multiplayer_authority(), amount, from)
		return
	if _state == State.DEAD or _invuln > 0.0:
		return
	var away := global_position - from
	away.y = 0.0
	away = away.normalized()

	if _state == State.BLOCK and visuals.global_transform.basis.z.dot(-away) > 0.3:
		if _state_t <= parry_window:
			_invuln = 0.4
			_counter_t = counter_time
			_combat_t = combat_focus_time
			blocked.emit()
			GameState.hit_stop(0.12)
			_hit_fx(global_position + Vector3.UP * 1.2 + visuals.global_transform.basis.z * 0.6, true)
			_shake = 0.06
			_fov_kick = -4.0
			var atk := _nearest_enemy(3.5)
			if atk != null and atk.has_method("knock_down"):
				atk.knock_down(global_position)
			return
		GameState.damage(maxi(1, ceili(amount * block_damage_mult)))
		velocity += away * 2.5
		_invuln = 0.15
		blocked.emit()
		return

	GameState.damage(amount)
	if _state == State.DEAD:
		return
	_end_strike()
	if _pipe != null:
		_release_hang(Vector3.ZERO)
	_drop_held()
	_stand_up()
	_shake = hurt_shake
	_combat_t = combat_focus_time
	_hang_cd = 0.6
	_state = State.HURT
	_state_t = 0.0
	_invuln = hurt_invuln
	velocity += away * 5.0 + Vector3.UP * 2.0
	_play("hit", 0.03, 1.0, true)
	_hit_stamp = Time.get_ticks_msec()
	if amount >= knockdown_damage:
		_enter_knockdown(away)


# ------------------------------------------------------------------ PvP
## Attacker side: tell the host (or resolve directly when we are the host).
func _pvp_send(target: Node3D) -> void:
	var tkey := PvP.key_of(target)
	if multiplayer.is_server():
		_pvp_deliver(tkey, _current_damage, global_position)
	else:
		_net_pvp_hit.rpc_id(1, tkey, _current_damage, global_position)


@rpc("any_peer", "call_remote", "reliable")
func _net_pvp_hit(tkey: int, dmg: int, from: Vector3) -> void:
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id() != get_multiplayer_authority():
		return
	_pvp_deliver(tkey, dmg, from)


## Host: validate, then FFA = knockback + stun (no HP), HP minigames = normal damage.
func _pvp_deliver(tkey: int, dmg: int, from: Vector3) -> void:
	var target := get_parent().get_node_or_null("P%d" % tkey) as Node3D
	if target == null or not PvP.can_hit(PvP.key_of(self), tkey):
		return
	if target.global_position.distance_to(global_position) > PvP.MAX_DIST:
		return
	if PvP.uses_hp():
		target.call("take_damage", clampi(dmg, 1, 30), from)  # local = direct, puppet = RPC to owner
		return
	var owner_id := target.get_multiplayer_authority()
	if owner_id == multiplayer.get_unique_id():
		target.call("apply_stun", from, PvP.STUN)
	else:
		target.rpc_id(owner_id, "_net_pvp_stun", from)


@rpc("any_peer", "call_remote", "reliable")
func _net_pvp_stun(from: Vector3) -> void:
	if _is_local and multiplayer.get_remote_sender_id() == 1:
		apply_stun(from, PvP.STUN)


## Party FFA hit: knockback + stun, never HP loss. Block (facing the attacker) cancels the stun.
func apply_stun(from: Vector3, dur: float) -> void:
	if not _is_local or _state in [State.DEAD, State.KNOCKDOWN, State.GETUP] or _invuln > 0.0:
		return
	var away := global_position - from
	away.y = 0.0
	away = away.normalized()
	if _state == State.BLOCK and visuals.global_transform.basis.z.dot(-away) > 0.3:
		velocity += away * 2.5
		_invuln = 0.15
		blocked.emit()
		return
	_end_strike()
	if _pipe != null:
		_release_hang(Vector3.ZERO)
	_drop_held()
	_stand_up()
	_shake = hurt_shake
	_combat_t = combat_focus_time
	_hang_cd = 0.6
	_state = State.HURT
	_state_t = 0.0
	_stun_dur = dur
	_invuln = dur + 0.4  # no stun-lock
	velocity += away * 7.0 + Vector3.UP * 2.0
	_play("hit", 0.03, 1.0, true)
	_hit_stamp = Time.get_ticks_msec()


@rpc("any_peer", "call_remote", "reliable")
func _net_dead() -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == get_multiplayer_authority():
		PvP.on_dead(PvP.key_of(self))


## Enemies may call this right after take_damage() for knockdown attacks (same pattern the player uses on enemies).
func knock_down(from: Vector3) -> void:
	if not _is_local:
		if multiplayer.is_server():
			_net_knock_down.rpc_id(get_multiplayer_authority(), from)
		return
	if _state in [State.DEAD, State.KNOCKDOWN, State.GETUP] or Time.get_ticks_msec() - _hit_stamp > 120:
		return
	var away := global_position - from
	away.y = 0.0
	_enter_knockdown(away.normalized())


@rpc("any_peer", "call_remote", "reliable")
func _net_take_damage(amount: int, from: Vector3) -> void:
	if _is_local and multiplayer.get_remote_sender_id() == 1:
		take_damage(amount, from)


@rpc("any_peer", "call_remote", "reliable")
func _net_knock_down(from: Vector3) -> void:
	if _is_local and multiplayer.get_remote_sender_id() == 1:
		knock_down(from)


func _enter_knockdown(away: Vector3) -> void:
	_end_strike()
	_drop_held()
	_stand_up()
	_state = State.KNOCKDOWN
	_state_t = 0.0
	_invuln = knockdown_time + getup_time + 0.1
	_shake = hurt_shake * 1.5
	velocity = away * 6.5 + Vector3.UP * 3.0
	if away.length() > 0.1:
		visuals.rotation.y = atan2(-away.x, -away.z)  # lands facing the attacker
	if not _play("knockdown", 0.04, 1.0, true):
		_play("hit", 0.03, 1.0, true)


func _on_died() -> void:
	set_first_person(false)  # show the death in third person
	_end_strike()
	if _pipe != null:
		_release_hang(Vector3.ZERO)
	_drop_held()
	_stand_up()
	_state = State.DEAD
	visuals.visible = true
	died.emit()
	_play("death", 0.1, 1.0, true)
	if Net.started:  # HP minigames: host decides what a death means (eliminate / down)
		if multiplayer.is_server():
			PvP.on_dead(PvP.key_of(self))
		else:
			_net_dead.rpc_id(1)
	# PauseMenu owns the game-over flow: Restart reloads the scene and the
	# level spawns the player at GameState.checkpoint_pos.


# -------------------------------------------------------------------- carry
func _setup_hold_anchor() -> void:
	_hold_anchor = Marker3D.new()
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	var bone := _find_hand_bone(sk) if sk else ""
	if bone != "":
		var ba := BoneAttachment3D.new()
		ba.name = "HoldAttachment"
		sk.add_child(ba)
		ba.bone_name = bone
		ba.add_child(_hold_anchor)
		_hold_anchor.position = hold_hand_offset
	else:
		push_warning("Player: no hand bone found, carrying at hold_offset")
		_hold_anchor.position = hold_offset
		visuals.add_child(_hold_anchor)


func _find_hand_bone(sk: Skeleton3D) -> String:
	if hold_bone != "" and sk.find_bone(hold_bone) >= 0:
		return hold_bone
	var names: PackedStringArray = []
	for i in sk.get_bone_count():
		names.append(sk.get_bone_name(i))
	for key in ["hand", "wrist", "lowerarm", "forearm"]:
		for n in names:
			var l := n.to_lower()
			if l.contains(key) and (l.ends_with("_r") or l.ends_with(".r") or l.contains("right")):
				return n
	push_warning("Player bones: " + ", ".join(names))
	return ""


func _try_grab() -> void:
	var fwd := visuals.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var best: Prop = null
	var best_d := grab_range
	for n in get_tree().get_nodes_in_group("props"):
		var pr := n as Prop
		if pr == null or pr.is_held():
			continue
		var to := pr.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d < best_d and (d < 0.4 or fwd.dot(to / d) > -0.2):
			best_d = d
			best = pr
	var best_e: Node3D = null
	var best_ed := enemy_grab_range
	for n in get_tree().get_nodes_in_group("enemies"):
		var en := n as Node3D
		if en == null or not _can_grab_enemy(en):
			continue
		var toe := en.global_position - global_position
		toe.y = 0.0
		var de := toe.length()
		if de < best_ed and (de < 0.4 or fwd.dot(toe / de) > 0.35):
			best_ed = de
			best_e = en
	if best == null and best_e == null:
		return
	var tgt: Node3D
	if best_e != null and (best == null or best_ed <= best_d):
		_target_enemy = best_e
		_target_prop = null
		tgt = best_e
	else:
		_target_enemy = null
		_target_prop = best
		tgt = best
	var to2 := tgt.global_position - global_position
	to2.y = 0.0
	if to2.length() > 0.05:
		visuals.rotation.y = atan2(to2.x, to2.z)
	_end_strike()
	_state = State.GRAB
	_state_t = 0.0
	_play("grab", 0.06, 1.0, true)


func _tick_grab() -> void:
	if _target_enemy != null:
		_tick_grab_enemy()
		return
	if not is_instance_valid(_target_prop):
		_state = State.MOVE
		_state_t = 0.0
		return
	if _held == null and _state_t >= grab_time * 0.5:
		_held = _target_prop
		_held.grab(_hold_anchor, visuals, hold_yaw_deg)
	if _state_t >= grab_time:
		_state = State.CARRY if _held != null else State.MOVE
		_state_t = 0.0


func _tick_grab_enemy() -> void:
	if _held_enemy == null and (not is_instance_valid(_target_enemy) or not _can_grab_enemy(_target_enemy)):
		_target_enemy = null
		_state = State.MOVE
		_state_t = 0.0
		return
	if _held_enemy == null and _state_t >= grab_time * 0.5:
		_grab_enemy(_target_enemy)
	if _state_t >= grab_time:
		_state = State.CARRY if _held_enemy != null else State.MOVE
		_state_t = 0.0
		_target_enemy = null


func _tick_carry(grab_p: bool, throw_p: bool) -> void:
	var has_enemy := is_instance_valid(_held_enemy)
	if not has_enemy:
		_held_enemy = null
	if not is_instance_valid(_held) and not has_enemy:
		_held = null
		_state = State.MOVE
		_state_t = 0.0
		return
	if has_enemy:
		_hold_t += get_physics_process_delta_time()
		if _hold_t >= enemy_hold_max:
			var back := visuals.global_transform.basis.z
			back.y = 0.0
			_release_enemy()
			velocity -= back.normalized() * 3.5  # he breaks free and shoves you
			_shake = 0.05
			_state = State.MOVE
			_state_t = 0.0
			return
	if grab_p:
		_drop_held()
		_state = State.MOVE
		_state_t = 0.0
	elif throw_p:
		var face := visuals.global_transform.basis.z
		face.y = 0.0
		face = _assist_face(face.normalized())
		visuals.rotation.y = atan2(face.x, face.z)
		_state = State.THROW
		_state_t = 0.0
		_play("throw", 0.05, 1.0, true)


func _tick_throw() -> void:
	if _held_enemy != null and _state_t >= throw_release:
		_launch_enemy()
	if _held != null and _state_t >= throw_release:
		var dir := visuals.global_transform.basis.z
		dir.y = 0.0
		var h := _held
		_held = null
		if is_instance_valid(h):
			h.throw(dir)
	if _state_t >= throw_time:
		_drop_held()
		_state = State.MOVE
		_state_t = 0.0


func _drop_held() -> void:
	if is_instance_valid(_held):
		_held.drop()
	_held = null
	if _held_enemy != null:
		_release_enemy()


# ------------------------------------------------------ grab / throw enemies
## Needs no enemy changes: the enemy's _process / _physics_process are paused while held or flying and the
## player drives its transform. Optional enemy hooks: on_grabbed(holder), on_released(), is_dead(), `grabbable` property
## (false = Heavy / boss can't be grabbed), take_damage(amount, from), knock_down(from).
## Optional enemy clips (its AnimationPlayer): "grabbed", "thrown".
func _can_grab_enemy(en: Node3D) -> bool:
	if not is_instance_valid(en) or en == _held_enemy:
		return false
	for fl in _flying:
		if fl["node"] == en:
			return false
	if en.has_method("is_dead") and bool(en.call("is_dead")):
		return false
	var g: Variant = en.get("grabbable")
	return g == null or bool(g)


func _grab_enemy(n: Node3D) -> void:
	_held_enemy = n
	_hold_t = 0.0
	_freeze_enemy(n, true)
	if n.has_method("on_grabbed"):
		n.call("on_grabbed", self)
	_enemy_clip(n, "grabbed")
	_combat_t = combat_focus_time


func _freeze_enemy(n: Node3D, on: bool) -> void:
	n.set_physics_process(not on)
	n.set_process(not on)
	if n is CollisionObject3D:
		var co := n as CollisionObject3D
		if on:
			n.set_meta("_gr_layer", co.collision_layer)
			n.set_meta("_gr_mask", co.collision_mask)
			co.collision_layer = 0
			co.collision_mask = 0
		elif n.has_meta("_gr_layer"):
			co.collision_layer = int(n.get_meta("_gr_layer"))
			co.collision_mask = int(n.get_meta("_gr_mask"))
	if n is CharacterBody3D:
		(n as CharacterBody3D).velocity = Vector3.ZERO


func _enemy_clip(n: Node3D, clip: String) -> void:
	var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null and ap.has_animation(clip):
		ap.play(clip, 0.1)


func _update_held_enemy() -> void:
	if _held_enemy == null:
		return
	if not is_instance_valid(_held_enemy):
		_held_enemy = null
		return
	var yaw := visuals.global_rotation.y
	_held_enemy.global_transform = Transform3D(Basis(Vector3.UP, yaw + PI), visuals.global_transform * enemy_hold_offset)


func _release_enemy() -> void:
	var n := _held_enemy
	_held_enemy = null
	if not is_instance_valid(n):
		return
	var fwd := visuals.global_transform.basis.z
	fwd.y = 0.0
	n.global_position = global_position + fwd.normalized() * 0.9
	n.rotation.x = 0.0
	n.rotation.z = 0.0
	_freeze_enemy(n, false)
	if n.has_method("on_released"):
		n.call("on_released")


func _launch_enemy() -> void:
	var n := _held_enemy
	_held_enemy = null
	if not is_instance_valid(n):
		return
	var dir := visuals.global_transform.basis.z
	dir.y = 0.0
	dir = dir.normalized()
	if bool(n.get("net_puppet")):
		_freeze_enemy(n, false)
		n.call("net_throw", dir * enemy_throw_speed + Vector3.UP * enemy_throw_lift, enemy_throw_damage, enemy_splash_damage, enemy_splash_radius)
		return
	if n.has_method("on_thrown"):
		n.call("on_thrown")
	_enemy_clip(n, "thrown")
	_flying.append({"node": n, "vel": dir * enemy_throw_speed + Vector3.UP * enemy_throw_lift, "t": 0.0, "hit": []})


func _tick_flying(delta: float) -> void:
	var i := _flying.size() - 1
	while i >= 0:
		var fl: Dictionary = _flying[i]
		if not is_instance_valid(fl["node"]):
			_flying.remove_at(i)
			i -= 1
			continue
		var n := fl["node"] as Node3D
		var vel: Vector3 = fl["vel"]
		vel.y -= enemy_throw_gravity * delta
		var step := vel * delta
		var pos := n.global_position
		var landed := false
		var blocked_step := false
		var space := get_world_3d().direct_space_state
		for h in [0.15, 1.0]:
			var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * h, pos + Vector3.UP * h + step, 1)
			q.exclude = [get_rid()]
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				continue
			var nrm: Vector3 = hit["normal"]
			var hp: Vector3 = hit["position"]
			blocked_step = true
			if nrm.y >= 0.5:
				pos = hp - Vector3.UP * h
				landed = true
			else:
				pos = hp - Vector3.UP * h + nrm * 0.35
				vel.x = 0.0
				vel.z = 0.0
				if nrm.y < -0.5:
					vel.y = minf(vel.y, 0.0)
			break
		if not blocked_step:
			pos += step
		n.global_position = pos
		n.rotation.x += 9.0 * delta  # tumble in the air
		var hit_list: Array = fl["hit"]
		for e in get_tree().get_nodes_in_group("enemies"):
			var en := e as Node3D
			if en == null or en == n or en in hit_list or _is_flying(en):
				continue
			var dd := en.global_position - pos
			if absf(dd.y) < 1.6 and Vector2(dd.x, dd.z).length() < 1.0:
				hit_list.append(en)
				_hurt_enemy(en, enemy_splash_damage, pos)
		fl["vel"] = vel
		fl["t"] = float(fl["t"]) + delta
		if landed or float(fl["t"]) > 3.0:
			_land_enemy(n, hit_list)
			_flying.remove_at(i)
		i -= 1


func _is_flying(en: Node3D) -> bool:
	for fl in _flying:
		if fl["node"] == en:
			return true
	return false


func _hurt_enemy(en: Node3D, dmg: int, from: Vector3) -> void:
	if not is_instance_valid(en):
		return
	if en.has_method("take_damage"):
		en.call("take_damage", dmg, from)
	if is_instance_valid(en) and en.has_method("knock_down"):
		en.call("knock_down", from)
	hit_landed.emit(en)


func _land_enemy(n: Node3D, already_hit: Array) -> void:
	n.rotation.x = 0.0
	n.rotation.z = 0.0
	_freeze_enemy(n, false)
	if n.has_method("on_released"):
		n.call("on_released")
	var p := n.global_position
	_hurt_enemy(n, enemy_throw_damage, global_position)
	for e in get_tree().get_nodes_in_group("enemies"):
		var en := e as Node3D
		if en == null or en == n or en in already_hit or _is_flying(en):
			continue
		var dd := en.global_position - p
		if absf(dd.y) < 1.6 and Vector2(dd.x, dd.z).length() < enemy_splash_radius:
			_hurt_enemy(en, enemy_splash_damage, p)
	GameState.hit_stop(0.1)
	_hit_fx(p + Vector3.UP * 0.5, true)
	_shake = 0.12
	_fov_kick = -5.0
	_combat_t = combat_focus_time


# ------------------------------------------------------------- hang & vault
func _cache_hand_bones() -> void:
	_sk = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if _sk == null:
		return
	_bone_hr = _find_side_bone(["hand", "wrist"], true)
	_bone_hl = _find_side_bone(["hand", "wrist"], false)
	_bone_fr = _find_side_bone(["lowerarm", "forearm"], true)
	_bone_fl = _find_side_bone(["lowerarm", "forearm"], false)


func _find_side_bone(keys: Array, right: bool) -> int:
	for key in keys:
		for i in _sk.get_bone_count():
			var l := _sk.get_bone_name(i).to_lower()
			if not l.contains(key):
				continue
			if right and (l.ends_with("_r") or l.ends_with(".r") or l.contains("right")):
				return i
			if not right and (l.ends_with("_l") or l.ends_with(".l") or l.contains("left")):
				return i
	return -1


func _bone_world(hand: int, fore: int) -> Vector3:
	var h := (_sk.global_transform * _sk.get_bone_global_pose(hand)).origin
	if fore >= 0:
		var d := h - (_sk.global_transform * _sk.get_bone_global_pose(fore)).origin
		if d.length() > 0.001:
			h += d.normalized() * hang_grip_extend
	return h


## World position between both palms, or null if the hand bones weren't found.
func _hands_mid() -> Variant:
	if _sk == null or _bone_hr < 0 or _bone_hl < 0:
		return null
	return (_bone_world(_bone_hr, _bone_fr) + _bone_world(_bone_hl, _bone_fl)) * 0.5


func _try_hang() -> bool:
	if _hang_cd > 0.0 or velocity.y > 5.5:
		return false
	var hand := global_position + Vector3.UP * hang_reach
	var best: Pipe = null
	var best_d := hang_grab_radius
	for n in get_tree().get_nodes_in_group("pipes"):
		var pp := n as Pipe
		if pp == null:
			continue
		var d := pp.closest_point(hand).distance_to(hand)
		if d < best_d:
			best_d = d
			best = pp
	if best == null:
		return false
	_pipe = best
	_air_used = false
	_hang_axis = best.axis()
	var face := _hang_axis.cross(Vector3.UP).normalized()
	if face.dot(visuals.global_transform.basis.z) < 0.0:
		face = -face
	_hang_face = face
	_hang_yaw = atan2(face.x, face.z)
	visuals.basis = Basis(Vector3.UP, _hang_yaw)
	_swing = 0.0
	_swing_vel = clampf(velocity.dot(face), -3.0, 3.0)  # entry momentum becomes a swing
	_end_strike()
	_jump_buf = 0.0
	velocity = Vector3.ZERO
	_state = State.HANG
	_state_t = 0.0
	_play("hang", 0.08, 1.0, true)
	return true


func _tick_hang(delta: float, move_dir: Vector3) -> void:
	velocity = Vector3.ZERO
	if not is_instance_valid(_pipe):
		_release_hang(Vector3.ZERO)
		return
	if Input.is_action_just_pressed("jump"):
		_release_hang(-_hang_face * 3.0 + _hang_face * _swing_vel * 1.2 + Vector3.UP * jump_velocity * 0.8)
		return
	if Input.is_action_just_pressed("grab") or Input.is_action_just_pressed("block") \
			or Input.is_action_just_pressed("dodge"):
		_release_hang(Vector3.ZERO)
		return

	# pendulum swing around the pipe axis (body hangs from the hands)
	_swing_vel += (-9.8 * sin(_swing) - hang_swing_damping * _swing_vel) * delta
	_swing = clampf(_swing + _swing_vel * delta, -0.9, 0.9)
	var ax := Vector3(-_hang_face.z, 0.0, _hang_face.x)
	visuals.basis = Basis(ax, _swing) * Basis(Vector3.UP, _hang_yaw)

	var sh := clampf(move_dir.dot(_hang_axis), -1.0, 1.0)
	if absf(sh) < 0.25:
		sh = 0.0
	var step := _hang_axis * sh * hang_shimmy_speed * delta
	var hands: Variant = _hands_mid()
	if hands == null:
		var hand := global_position + Vector3.UP * hang_reach + step
		var target := _pipe.closest_point(hand) - Vector3.UP * hang_reach
		global_position = global_position.lerp(target, clampf(18.0 * delta, 0.0, 1.0))
	else:
		# put both real palms exactly on the pipe line: along-axis = shimmy, rest = snap
		var h: Vector3 = hands
		var d := _pipe.closest_point(h + step) - h
		var along := _hang_axis * d.dot(_hang_axis)
		global_position += along + (d - along) * clampf(30.0 * delta, 0.0, 1.0)
	_play("hang", 0.1, 1.0 if sh != 0.0 else 0.4)


func _release_hang(vel: Vector3) -> void:
	_pipe = null
	_hang_cd = 0.4
	velocity = vel
	_coyote = 0.0
	visuals.basis = Basis(Vector3.UP, _hang_yaw)
	_state = State.MOVE
	_state_t = 0.0


func _try_vault(move_dir: Vector3) -> bool:
	var dir := move_dir
	if dir.length() < 0.1:
		dir = visuals.global_transform.basis.z
	dir.y = 0.0
	dir = dir.normalized()
	for n in get_tree().get_nodes_in_group("vault_zones"):
		var vz := n as VaultTrigger
		if vz == null or not vz.overlaps_body(self):
			continue
		var land: Variant = vz.landing_for(global_position, dir)
		if land == null:
			continue
		_vault_from = global_position
		_vault_to = land as Vector3
		var h := _vault_to - _vault_from
		h.y = 0.0
		if h.length() > 0.05:
			visuals.rotation.y = atan2(h.x, h.z)
		_end_strike()
		_jump_buf = 0.0
		velocity = Vector3.ZERO
		_state = State.VAULT
		_state_t = 0.0
		var sp := 1.0
		if anim and anim.has_animation("vault"):
			sp = anim.get_animation("vault").length / vault_time
		if not _play("vault", 0.05, sp, true):
			_play("jump", 0.05, 1.0, true)
		return true
	return false


func _tick_vault() -> void:
	var k := clampf(_state_t / vault_time, 0.0, 1.0)
	var p := _vault_from.lerp(_vault_to, k)
	p.y += sin(k * PI) * vault_height
	global_position = p
	velocity = Vector3.ZERO
	if k >= 1.0:
		var h := _vault_to - _vault_from
		h.y = 0.0
		velocity = h.normalized() * walk_speed
		_state = State.MOVE
		_state_t = 0.0


# ------------------------------------------------------------------ stunts
func _start_roll() -> bool:
	var inp := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var face := visuals.global_transform.basis.z
	face.y = 0.0
	face = face.normalized()
	var d := Basis(Vector3.UP, _yaw) * Vector3(inp.x, 0.0, inp.y)
	d.y = 0.0
	if inp.length() < 0.3 or d.normalized().dot(face) < 0.3:
		if _roll_buf <= 0.0:
			return false  # not pushing forward and no buffered Dodge
		d = face
	d = d.normalized()
	_roll_buf = 0.0
	_roll_dir = d
	visuals.rotation.y = atan2(d.x, d.z)
	_end_strike()
	_state = State.ROLL
	_state_t = 0.0
	_invuln = maxf(_invuln, 0.3)
	_land_t = 0.0
	velocity.x = d.x * roll_speed
	velocity.z = d.z * roll_speed
	_dust(global_position + Vector3.UP * 0.1, Color(0.75, 0.72, 0.65))
	var sp := 1.0
	if anim and anim.has_animation("roll"):
		sp = anim.get_animation("roll").length / roll_time
	if not _play("roll", 0.04, sp, true):
		if not _play("block", 0.05, 1.0, true):
			_play("idle", 0.05, 1.0, true)
		_flip_t = roll_time
		_flip_dur = roll_time
	return true


func _start_slide(dir: Vector3) -> void:
	var d := Vector3(velocity.x, 0.0, velocity.z)
	if d.length() < 0.5:
		d = dir
	if d.length() < 0.1:
		d = visuals.global_transform.basis.z
	d.y = 0.0
	_slide_dir = d.normalized()
	visuals.rotation.y = atan2(_slide_dir.x, _slide_dir.z)
	_end_strike()
	_set_slide_shape(true)
	_current_damage = punch_damage
	_hit_targets.clear()
	hitbox.set_deferred("monitoring", true)
	_state = State.SLIDE
	_state_t = 0.0
	_dodge_cd = dodge_cooldown + slide_time
	var sp := 1.0
	if anim and anim.has_animation("slide"):
		sp = anim.get_animation("slide").length / slide_time
	if not _play("slide", 0.05, sp, true):
		if _play("kick", 0.05, 0.0, true):  # no clip: freeze the kick pose, the tilt does the rest
			anim.seek(0.22, true)


func _end_slide() -> void:
	_set_slide_shape(false)
	hitbox.set_deferred("monitoring", false)
	_state = State.MOVE
	_state_t = 0.0


func _blocked_above() -> bool:
	return test_move(global_transform, Vector3.UP * (_cap_h - slide_height))


func _set_slide_shape(on: bool) -> void:
	if _body_cap == null:
		return
	var h := slide_height if on else _cap_h
	_body_cap.height = h
	body_shape.position.y = _cap_y - (_cap_h - h) * 0.5


func _stand_up() -> void:
	_set_slide_shape(false)
	_flip_t = 0.0
	_flip_ang = 0.0


func _try_wall(move_dir: Vector3) -> bool:
	if _wall_cd > 0.0 or _coyote > 0.0:
		return false
	var found: Variant = _find_wall(move_dir, 0.8)
	if found == null:
		return false
	var n: Vector3 = found
	if test_move(global_transform, Vector3.DOWN * wall_floor_gap):
		return false
	_wall_n = n
	if _jump_buf <= 0.0 and Input.is_action_pressed("run") and _try_wallrun(move_dir, false):
		return true
	if _jump_buf > 0.0:
		_wall_jump()
		return true
	if move_dir.dot(-n) < 0.3 or velocity.y > 3.0:
		return false
	_end_strike()
	_air_used = false
	_state = State.WALL
	_state_t = 0.0
	if not _play("wall_cling", 0.08, 1.0, true):
		_play("fall", 0.08, 1.0, true)
	return true


func _tick_wall(move_dir: Vector3, on_floor: bool) -> void:
	var touching := is_on_wall()
	if touching:
		var n := get_wall_normal()
		n.y = 0.0
		if n.length() > 0.1:
			_wall_n = n.normalized()
	if _jump_buf > 0.0:
		_wall_jump()
		return
	if on_floor or (not touching and _state_t > 0.12) or _state_t >= wall_cling_max or move_dir.dot(_wall_n) > 0.5:
		_wall_cd = 0.2
		_state = State.MOVE
		_state_t = 0.0
		return
	velocity.y = maxf(velocity.y, -wall_slide_speed)
	visuals.rotation.y = lerp_angle(visuals.rotation.y, atan2(-_wall_n.x, -_wall_n.z), 1.0 - exp(-20.0 * get_physics_process_delta_time()))


func _wall_jump() -> void:
	var n := _wall_n
	_jump_buf = 0.0
	_jumping = false
	_air_used = false
	_coyote = 0.0
	_wall_cd = wall_cooldown
	_kick_lock = 0.22
	velocity = n * wall_kick_h + Vector3.UP * wall_kick_v
	visuals.rotation.y = atan2(n.x, n.z)
	_state = State.MOVE
	_state_t = 0.0
	_squash = -land_squash * 0.7
	if _play("wall_jump", 0.04, 1.0, true):
		_stunt_anim_t = 0.5
	else:
		_play("jump", 0.04, 1.0, true)


func _hit_fx(pos: Vector3, heavy: bool) -> void:
	var fx := get_node_or_null("PlayerFX") as PlayerFX
	if fx:
		fx.impact(pos, heavy)


# --------------------------------------------------- wall run / collision
func _try_wallrun(move_dir: Vector3, from_ground: bool) -> bool:
	if _wall_cd > 0.0 or _speed_mem < wallrun_min_speed:
		return false
	var found: Variant = _find_wall(move_dir, 1.1 if from_ground else 0.8)
	if found == null:
		return false
	var n: Vector3 = found
	if not from_ground and test_move(global_transform, Vector3.DOWN * wall_floor_gap):
		return false
	var dir := move_dir
	if dir.length() < 0.1:
		dir = visuals.global_transform.basis.z
	dir.y = 0.0
	dir = dir.normalized()
	var t := dir - n * dir.dot(n)
	_wallrun_dir = Vector3.ZERO
	if t.length() > 0.55:
		_wallrun_dir = t.normalized()
	elif not from_ground:
		return false  # head-on in the air = cling, not a run
	_wall_n = n
	var fd := _wallrun_dir if _wallrun_dir != Vector3.ZERO else -n
	var right := fd.cross(Vector3.UP)
	_wallrun_side = -1.0 if (-n).dot(right) > 0.0 else 1.0
	_end_strike()
	_air_used = false
	_jump_buf = 0.0
	_coyote = 0.0
	_state = State.WALLRUN
	_state_t = 0.0
	if not _play("wall_run", 0.06, 1.0, true):
		_play("run", 0.06, 1.5, true)
	return true


func _tick_wallrun(on_floor: bool) -> void:
	var k := clampf(_state_t / wallrun_time, 0.0, 1.0)
	var touching := is_on_wall()
	if touching:
		var n := get_wall_normal()
		n.y = 0.0
		if n.length() > 0.1:
			_wall_n = n.normalized()
	if Input.is_action_just_pressed("jump") or _jump_buf > 0.0:
		_wall_jump()
		velocity += _wallrun_dir * wallrun_speed * 0.7
		return
	if not touching and _state_t > 0.15:
		_wall_cd = 0.3
		_state = State.MOVE
		_state_t = 0.0
		if _wallrun_dir == Vector3.ZERO:
			velocity = -_wall_n * 4.0 + Vector3.UP * 3.0  # pop over the top edge
			_kick_lock = 0.2
		return
	if k >= 1.0 or is_on_ceiling() or (on_floor and _state_t > 0.25):
		if _wallrun_dir == Vector3.ZERO:
			_wall_jump()  # end of a climb: kick off the wall
		else:
			_wall_cd = 0.3
			_state = State.MOVE
			_state_t = 0.0
		return
	var up := wallrun_up * (1.0 - k * 0.6)
	if _wallrun_dir != Vector3.ZERO:
		up *= 0.25
	velocity.y = up
	var face := _wallrun_dir if _wallrun_dir != Vector3.ZERO else -_wall_n
	visuals.rotation.y = lerp_angle(visuals.rotation.y, atan2(face.x, face.z), 0.35)


func _try_step(delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < 0.5 or velocity.y > 0.1:
		return
	var mv := flat * delta + flat.normalized() * 0.05
	var col := KinematicCollision3D.new()
	if not test_move(global_transform, mv, col):
		return
	if col.get_normal().y > 0.5 or col.get_collider() is CharacterBody3D:
		return
	if test_move(global_transform, Vector3.UP * step_height):
		return
	if test_move(global_transform.translated(Vector3.UP * step_height), mv):
		return
	global_position.y += step_height


func _push_bodies() -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var rb := c.get_collider() as RigidBody3D
		if rb != null:
			var sp := clampf(Vector2(velocity.x, velocity.z).length() / run_speed, 0.3, 1.2)
			rb.apply_central_impulse(-c.get_normal() * push_force * sp)


func _wall_ray(dir: Vector3, dist: float, h: float) -> Dictionary:
	var from := global_position + Vector3.UP * h
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * dist, 1)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


## Wall normal (flat) in the move / facing direction, or null.
func _find_wall(move_dir: Vector3, dist: float) -> Variant:
	var dir := move_dir
	if dir.length() < 0.1:
		dir = visuals.global_transform.basis.z
	dir.y = 0.0
	dir = dir.normalized()
	for h in [0.5, 1.2]:
		var hit := _wall_ray(dir, dist, h)
		if not hit.is_empty():
			var n: Vector3 = hit["normal"]
			if absf(n.y) < 0.3:
				n.y = 0.0
				return n.normalized()
	if is_on_wall():
		var n2 := get_wall_normal()
		if absf(n2.y) < 0.3:
			n2.y = 0.0
			return n2.normalized()
	return null


func _dust(pos: Vector3, col: Color) -> void:
	var fx := get_node_or_null("PlayerFX") as PlayerFX
	if fx:
		fx.puff(pos, col)


# ----------------------------------------------------------------- PS1 look
func _apply_ps1_look(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			if m is BaseMaterial3D:
				var d := m.duplicate() as BaseMaterial3D
				d.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				d.normal_enabled = false
				d.metallic = 0.0
				d.metallic_texture = null
				d.roughness = 1.0
				d.roughness_texture = null
				mi.set_surface_override_material(i, d)
	for c in node.get_children():
		_apply_ps1_look(c)


# ------------------------------------------------------------------ first person
const VIEW_ACTION := "toggle_view"  ## V / right-stick click, created at runtime if missing


func _clamp_pitch(v: float) -> float:
	return clampf(v, lerpf(deg_to_rad(pitch_min_deg), deg_to_rad(fp_pitch_min_deg), _fpk),
			lerpf(deg_to_rad(pitch_max_deg), deg_to_rad(fp_pitch_max_deg), _fpk))


func toggle_first_person() -> void:
	set_first_person(not _fp)


func set_first_person(on: bool) -> void:
	if not _is_local or on == _fp or _state == State.DEAD:
		return
	_fp = on
	_fp_snap = true
	_cam_idle = 0.0
	view_changed.emit(on)


func is_first_person() -> bool:
	return _fp


## Eye = rest head height (steady) + a share of the animated head motion (full share during stunts),
## a touch of bob and a landing dip. Horizontal position stays on the body, so lean / head swing never
## drags the camera around.
func _fp_eye(tp: Vector3, b: Basis, delta: float) -> Vector3:
	var bone_y := _fp_rest_y
	if _sk != null and _fp_bone >= 0:
		bone_y = (_sk.global_transform * _sk.get_bone_global_pose(_fp_bone)).origin.y - global_position.y
	var stunt := _state in [State.SLIDE, State.ROLL, State.KNOCKDOWN, State.GETUP, State.HANG, State.VAULT, State.WALL, State.WALLRUN, State.DEAD]
	var follow := 1.0 if stunt else fp_head_follow
	var y := clampf(_fp_rest_y + (bone_y - _fp_rest_y) * follow + fp_eye_up, 0.5, 2.1)
	if _fp_snap:
		_fp_y = y
		_fp_snap = false
	_fp_y = lerpf(_fp_y, y, 1.0 - exp(-14.0 * delta))
	var fwd := Basis(Vector3.UP, _yaw) * Vector3.FORWARD
	var spd := Vector2(velocity.x, velocity.z).length()
	var bob_goal := 0.0
	if is_on_floor() and _state == State.MOVE:
		bob_goal = clampf(spd / run_speed, 0.0, 1.0)
	_bob_amp = lerpf(_bob_amp, bob_goal, 1.0 - exp(-8.0 * delta))
	_bob_phase += spd * fp_bob_speed * delta
	var bob := b.y * (sin(_bob_phase * 2.0) * fp_bob_amount * _bob_amp) + b.x * (cos(_bob_phase) * fp_bob_amount * 0.6 * _bob_amp)
	return tp + Vector3.UP * (_fp_y - maxf(_squash, 0.0) * 1.2) + fwd * fp_eye_forward + bob


func _cache_fp() -> void:
	_fp_rest_y = fp_eye_fallback_height - fp_eye_up
	if _sk == null:
		return
	for i in _sk.get_bone_count():
		if _sk.get_bone_name(i).to_lower().ends_with("head"):
			_fp_bone = i
			break
	if _fp_bone >= 0:
		_fp_rest_y = (_sk.global_transform * _sk.get_bone_global_rest(_fp_bone)).origin.y - global_position.y


func _find_body_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh is ArrayMesh:
		return n as MeshInstance3D
	for c in n.get_children():
		var r := _find_body_mesh(c)
		if r != null:
			return r
	return null


## Builds a second skinned mesh that shares the skeleton but keeps ONLY triangles whose three vertices are
## dominated by arm / hand bones. First person shows this mesh: no head, no neck, no torso = the camera can
## never be inside a face, and you see your own arms punch.
func _build_fp_arms() -> void:
	_body_mi = _find_body_mesh(model)
	if _body_mi == null:
		return
	var src := _body_mi.mesh as ArrayMesh
	var skel := _body_mi.get_node_or_null(_body_mi.skeleton) as Skeleton3D
	if skel == null:
		skel = _sk
	if skel == null:
		_body_mi = null
		return
	var skin := _body_mi.skin
	var arm_bind: Dictionary = {}
	if skin != null:
		for i in skin.get_bind_count():
			var nm := String(skin.get_bind_name(i))
			if nm == "":
				nm = skel.get_bone_name(skin.get_bind_bone(i))
			var l := nm.to_lower()
			if l.contains("arm") or l.contains("hand"):
				arm_bind[i] = true
	else:
		for i in skel.get_bone_count():
			var l2 := skel.get_bone_name(i).to_lower()
			if l2.contains("arm") or l2.contains("hand"):
				arm_bind[i] = true
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var arrays := src.surface_get_arrays(si)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if verts.is_empty() or bones.is_empty() or idx.is_empty():
			continue
		var per: int = bones.size() / verts.size()
		var is_arm := PackedByteArray()
		is_arm.resize(verts.size())
		for v in verts.size():
			var best := 0.0
			var bi := -1
			for k in per:
				var w := weights[v * per + k]
				if w > best:
					best = w
					bi = bones[v * per + k]
			is_arm[v] = 1 if arm_bind.has(bi) else 0
		var new_idx := PackedInt32Array()
		for t in range(0, idx.size() - 2, 3):
			if is_arm[idx[t]] == 1 and is_arm[idx[t + 1]] == 1 and is_arm[idx[t + 2]] == 1:
				new_idx.append(idx[t])
				new_idx.append(idx[t + 1])
				new_idx.append(idx[t + 2])
		if new_idx.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = new_idx
		var fl := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0
		out.add_surface_from_arrays(src.surface_get_primitive_type(si), arrays, [], {}, fl)
		out.surface_set_material(out.get_surface_count() - 1, _body_mi.get_active_material(si))
	if out.get_surface_count() == 0:
		push_warning("Player: no arm triangles found, first person will hide the whole body")
		_body_mi = null
		return
	_fp_arms = MeshInstance3D.new()
	_fp_arms.name = "FPArms"
	_fp_arms.mesh = out
	_fp_arms.skin = skin
	_fp_arms.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fp_arms.visible = false
	_body_mi.get_parent().add_child(_fp_arms)
	_fp_arms.skeleton = _fp_arms.get_path_to(skel)
	_fp_arms.transform = _body_mi.transform


func _build_fp_hud() -> void:
	_fp_hud = CanvasLayer.new()
	_fp_hud.layer = 4
	_fp_hud.visible = false
	var dot := ColorRect.new()
	dot.color = Color(1.0, 1.0, 1.0, 0.7)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.offset_left = -2.0
	dot.offset_right = 2.0
	dot.offset_top = -2.0
	dot.offset_bottom = 2.0
	_fp_hud.add_child(dot)
	add_child(_fp_hud)


func _ensure_view_action() -> void:
	if InputMap.has_action(VIEW_ACTION):
		return
	InputMap.add_action(VIEW_ACTION)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_V
	InputMap.action_add_event(VIEW_ACTION, k)
	var j := InputEventJoypadButton.new()
	j.button_index = JOY_BUTTON_RIGHT_STICK
	InputMap.action_add_event(VIEW_ACTION, j)
