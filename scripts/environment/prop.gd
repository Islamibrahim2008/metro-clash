class_name Prop
extends RigidBody3D
## Grabbable/throwable prop. Player calls grab(anchor, facing, yaw_deg) then throw(dir) / drop().
## While held, the prop hangs from its grip point (grip_offset) at the hand anchor and swings
## like a pendulum from the hand's acceleration. Enemy contract: take_damage(amount:int, from:Vector3).

@export var throw_damage: int = 10
@export var throw_speed: float = 14.0
@export var throw_lift: float = 3.0
@export var min_hit_speed: float = 4.0
@export var breaks_on_hit: bool = false

@export_group("Carry")
@export var grip_offset: Vector3 = Vector3(0.0, 0.25, -0.04)  ## local point held by the hand (backpack handle)
@export var swing_stiffness: float = 26.0
@export var swing_damping: float = 5.0
@export var swing_gain: float = 0.5
@export var max_swing_deg: float = 40.0
@export var attach_blend_time: float = 0.15

const LAYER_PICKUP := 8
const MASK_NORMAL := 13 # world + enemy + pickup

var anchor: Node3D = null
var facing: Node3D = null
var thrown: bool = false
var _grip_yaw: float = 0.0
var _hit_ids: Dictionary = {}
var _swing := Vector2.ZERO
var _swing_vel := Vector2.ZERO
var _last_pos := Vector3.ZERO
var _last_vel := Vector3.ZERO
var _acc := Vector3.ZERO
var _blend: float = 1.0
var _blend_from := Transform3D.IDENTITY


func _ready() -> void:
	add_to_group("props")
	contact_monitor = true
	max_contacts_reported = 6
	body_entered.connect(_on_body_entered)


func is_held() -> bool:
	return anchor != null


func grab(by: Node3D, face: Node3D = null, yaw_deg: float = 0.0) -> void:
	anchor = by
	facing = face if face else by
	_grip_yaw = deg_to_rad(yaw_deg)
	thrown = false
	_hit_ids.clear()
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	collision_layer = 0
	collision_mask = 0
	_swing = Vector2.ZERO
	_swing_vel = Vector2.ZERO
	_last_pos = by.global_position
	_last_vel = Vector3.ZERO
	_acc = Vector3.ZERO
	_blend_from = global_transform
	_blend = 0.0


func throw(dir: Vector3) -> void:
	var xf := global_transform
	anchor = null
	facing = null
	freeze = false
	collision_layer = LAYER_PICKUP
	collision_mask = MASK_NORMAL
	global_transform = xf
	linear_velocity = dir.normalized() * throw_speed + Vector3.UP * throw_lift
	angular_velocity = Vector3(randf_range(-6.0, 6.0), randf_range(-3.0, 3.0), randf_range(-6.0, 6.0))
	thrown = true


func drop() -> void:
	throw(Vector3.ZERO)
	linear_velocity = Vector3.ZERO
	thrown = false


func _physics_process(delta: float) -> void:
	if anchor:
		_follow_hand(delta)
	elif thrown and linear_velocity.length() < min_hit_speed * 0.6:
		thrown = false


func _follow_hand(delta: float) -> void:
	var dt := maxf(delta, 0.0001)
	var ap := anchor.global_position
	var vel := (ap - _last_pos) / dt
	var acc := ((vel - _last_vel) / dt).limit_length(40.0)
	_last_pos = ap
	_last_vel = vel
	_acc = _acc.lerp(acc, clampf(delta * 15.0, 0.0, 1.0))

	# pendulum: bag bottom lags behind hand acceleration
	var a := Vector2(_acc.x, _acc.z)
	_swing_vel += (-swing_stiffness * _swing - swing_damping * _swing_vel - a * swing_gain * 2.5) * delta
	_swing += _swing_vel * delta
	var max_r := deg_to_rad(max_swing_deg)
	if _swing.length() > max_r:
		_swing = _swing.limit_length(max_r)
		_swing_vel *= 0.5

	var f := facing.global_transform.basis.z
	var b := Basis(Vector3.UP, atan2(f.x, f.z) + _grip_yaw)
	var ang := _swing.length()
	if ang > 0.001:
		b = Basis(Vector3(-_swing.y, 0.0, _swing.x).normalized(), ang) * b

	var target := Transform3D(b, ap - b * grip_offset)
	if _blend < 1.0:
		_blend = minf(_blend + delta / maxf(attach_blend_time, 0.01), 1.0)
		target = _blend_from.interpolate_with(target, smoothstep(0.0, 1.0, _blend))
	global_transform = target


func _on_body_entered(body: Node) -> void:
	if not thrown or anchor or linear_velocity.length() < min_hit_speed:
		return
	if body.is_in_group("enemies") and body.has_method("take_damage") and not _hit_ids.has(body.get_instance_id()):
		_hit_ids[body.get_instance_id()] = true
		body.take_damage(throw_damage, global_position)
		if breaks_on_hit:
			queue_free()
