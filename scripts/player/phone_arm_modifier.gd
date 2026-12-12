class_name PhoneArmModifier
extends SkeletonModifier3D
## Upper-body layer: right arm 2-bone IK (pocket -> hold) + head/neck nod, blended by `weight`.
## Legs/left arm keep playing the normal clips. Also positions the phone model in the hand.

## Palm normal of Hand_R in the REST pose (A-pose, arm hanging: palm faces the thigh = +X for the right hand).
## If the hand looks twisted, try Vector3.LEFT / FORWARD / BACK / UP / DOWN.
@export var palm_axis_rest: Vector3 = Vector3.RIGHT
@export var hold_forward: float = 0.55  ## x arm length, in front of chest
@export var hold_up: float = 0.10
@export var hold_side: float = 0.18  ## toward the right side
@export var head_nod_deg: float = 14.0
@export var neck_nod_deg: float = 6.0
@export var ear_up: float = 0.16  ## call pose: x arm length above the Head bone
@export var ear_side: float = 0.17  ## call pose: x arm length toward the right ear
@export var ear_fwd: float = 0.0
@export var ear_tilt_deg: float = 9.0  ## head tilts toward the phone during calls
@export var selfie_forward: float = 0.62  ## selfie pose: x arm length in front of the Head bone
@export var selfie_up: float = -0.6
@export var selfie_side: float = 0.85

var weight: float = 0.0  ## 0..1 pose blend (set by PhoneSystem)
var bob: float = 0.0  ## 0..1 walking intensity (set by PhoneSystem): hand bobs a little while walking
var reach: float = 0.0  ## 0 = pocket, 1 = hold position (set by PhoneSystem)
var ear: float = 0.0  ## 0 = texting pose, 1 = phone at ear (set by PhoneSystem)
var selfie: float = 0.0  ## 0..1 arm stretched out for a selfie (set by PhoneSystem)
var phone: Node3D = null  ## PhoneModel under a Hand_R BoneAttachment3D (only its visibility is driven here)

## Selfie gestures for the left arm. pos = hand target from the Head bone (x = his left, y = up, z = forward,
## in arm lengths), fingers = hand direction in the same axes, tilt = head roll (+ = toward his left),
## wave = side to side motion, pump = up and down motion.
const GESTURES: Array[Dictionary] = [
	{"name": "wave", "pos": Vector3(0.55, 0.05, 0.28), "fingers": Vector3(0.1, 1.0, 0.0), "tilt": 9.0, "wave": 0.14, "pump": 0.0},
	{"name": "salute", "pos": Vector3(0.38, 0.38, 0.2), "fingers": Vector3(-1.0, 0.45, 0.0), "tilt": -5.0, "wave": 0.0, "pump": 0.0},
	{"name": "yalla", "pos": Vector3(0.5, 0.3, 0.25), "fingers": Vector3(0.15, 1.0, 0.0), "tilt": 6.0, "wave": 0.0, "pump": 0.1},
	{"name": "chin", "pos": Vector3(0.12, -0.2, 0.36), "fingers": Vector3(-1.0, 0.25, 0.0), "tilt": 12.0, "wave": 0.0, "pump": 0.0},
	{"name": "heart", "pos": Vector3(0.05, -0.55, 0.36), "fingers": Vector3(-1.0, 0.35, 0.0), "tilt": -10.0, "wave": 0.0, "pump": 0.0},
	{"name": "you", "pos": Vector3(0.36, -0.32, 0.62), "fingers": Vector3(0.0, 0.15, 1.0), "tilt": -7.0, "wave": 0.0, "pump": 0.0},
]

var gesture: int = 0
var _g_pos: Vector3 = GESTURES[0]["pos"]
var _g_fingers: Vector3 = GESTURES[0]["fingers"]
var _g_tilt: float = 0.0
var _g_wave: float = 0.0
var _g_pump: float = 0.0
var _g_tm: int = 0
var _ids: Dictionary = {}


## Picks a different gesture; the pose glides to it.
func next_gesture() -> void:
	gesture = (gesture + randi_range(1, GESTURES.size() - 1)) % GESTURES.size()


func _glide_gesture() -> void:
	var now := Time.get_ticks_msec()
	var k := 1.0 - exp(-9.0 * minf(float(now - _g_tm) * 0.001, 0.1))
	_g_tm = now
	var g: Dictionary = GESTURES[gesture]
	_g_pos = _g_pos.lerp(g["pos"], k)
	_g_fingers = _g_fingers.lerp(g["fingers"], k)
	_g_tilt = lerpf(_g_tilt, g["tilt"], k)
	_g_wave = lerpf(_g_wave, g["wave"], k)
	_g_pump = lerpf(_g_pump, g["pump"], k)


## Left arm 2-bone IK + hand orientation toward the current gesture.
func _pose_left(sk: Skeleton3D, head_pos: Vector3, left: Vector3, fwd: Vector3, w: float) -> void:
	var i_u := _bone(sk, "UpperArm_L")
	var i_l := _bone(sk, "LowerArm_L")
	var i_h := _bone(sk, "Hand_L")
	if i_u < 0 or i_l < 0 or i_h < 0:
		return
	var r_u := sk.get_bone_global_rest(i_u)
	var r_l := sk.get_bone_global_rest(i_l)
	var r_h := sk.get_bone_global_rest(i_h)
	var a := (r_l.origin - r_u.origin).length()
	var b := (r_h.origin - r_l.origin).length()
	var axes := Basis(left, Vector3.UP, fwd)
	var t := Time.get_ticks_msec() * 0.001
	var p := _g_pos + Vector3(sin(t * 8.0) * _g_wave, absf(sin(t * 6.0)) * _g_pump, 0.0)
	var s := sk.get_bone_global_pose(i_u).origin
	var to_t := head_pos + axes * p * (a + b) - s
	var dist := clampf(to_t.length(), (a + b) * 0.62, a + b - 0.002)  # never fold the elbow past ~100 deg
	var dir := to_t.normalized()
	var x := (a * a - b * b + dist * dist) / (2.0 * dist)
	var pole := left * 0.8 + Vector3.DOWN * 0.7
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var elbow := s + dir * x + perp * sqrt(maxf(a * a - x * x, 0.0))
	var hand_p := s + dir * dist
	var g_u := _arc(r_l.origin - r_u.origin, elbow - s) * r_u.basis
	var g_l := _arc(r_h.origin - r_l.origin, hand_p - elbow) * r_l.basis

	# hand follows the forearm, with a small clamped bend toward the gesture (a big twist collapses the wrist)
	var follow := g_l * r_l.basis.inverse() * r_h.basis
	var along := (hand_p - elbow).normalized()
	var want := (axes * (_g_fingers + Vector3(sin(t * 8.0) * _g_wave * 2.0, 0.0, 0.0))).normalized()
	var bend := minf(along.angle_to(want), deg_to_rad(35.0))
	var bend_axis := along.cross(want)
	var g_h := follow if bend_axis.length() < 0.001 else Basis(bend_axis.normalized(), bend) * follow

	var pg := sk.get_bone_global_pose(sk.get_bone_parent(i_u)).basis
	_blend_local(sk, i_u, pg.inverse() * g_u, w)
	_blend_local(sk, i_l, g_u.inverse() * g_l, w)
	_blend_local(sk, i_h, g_l.inverse() * g_h, w)


func _process_modification() -> void:
	_apply()


func _process_modification_with_delta(_delta: float) -> void:
	_apply()


func _bone(sk: Skeleton3D, n: String) -> int:
	if not _ids.has(n):
		_ids[n] = sk.find_bone(n)
	return _ids[n]


func _arc(from: Vector3, to: Vector3) -> Basis:
	var f := from.normalized()
	var t := to.normalized()
	var d := f.dot(t)
	if d > 0.9999:
		return Basis()
	if d < -0.9999:
		return Basis(f.cross(Vector3.UP).normalized(), PI)
	return Basis(Quaternion(f, t))


## Blend bone toward a desired GLOBAL basis (skeleton space).
func _blend_global(sk: Skeleton3D, i: int, desired: Basis, w: float) -> void:
	var pg := sk.get_bone_global_pose(sk.get_bone_parent(i)).basis
	_blend_local(sk, i, pg.inverse() * desired, w)


func _blend_local(sk: Skeleton3D, i: int, local: Basis, w: float) -> void:
	var q := local.orthonormalized().get_rotation_quaternion()
	sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(q, w))


## Phone orientation in Hand_R bone space: +Y = fingers, +Z = palm normal (screen faces the eye), +X = Y x Z.
func grip_basis() -> Basis:
	var sk := get_skeleton()
	if sk == null:
		return Basis()
	var i_lr := _bone(sk, "LowerArm_R")
	var i_hr := _bone(sk, "Hand_R")
	if i_lr < 0 or i_hr < 0:
		return Basis()
	var r_l := sk.get_bone_global_rest(i_lr)
	var r_h := sk.get_bone_global_rest(i_hr)
	var inv := r_h.basis.inverse()
	var ax := (inv * (r_h.origin - r_l.origin).normalized()).normalized()
	var p0 := inv * palm_axis_rest
	var pl := (p0 - ax * p0.dot(ax)).normalized()
	return Basis(ax.cross(pl), ax, pl)


func _apply() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if weight <= 0.001:
		if phone:
			phone.visible = false
		return
	var i_neck := _bone(sk, "Neck")
	var i_head := _bone(sk, "Head")
	var i_ur := _bone(sk, "UpperArm_R")
	var i_lr := _bone(sk, "LowerArm_R")
	var i_hr := _bone(sk, "Hand_R")
	var i_ul := _bone(sk, "UpperArm_L")
	var i_leg := _bone(sk, "UpperLeg_R")
	if i_neck < 0 or i_head < 0 or i_ur < 0 or i_lr < 0 or i_hr < 0 or i_ul < 0 or i_leg < 0:
		return
	var w := weight
	var up := Vector3.UP
	var s_l := sk.get_bone_global_pose(i_ul).origin
	var s_r := sk.get_bone_global_pose(i_ur).origin
	var outward := (s_r - s_l).normalized()  # character's right
	var fwd := up.cross(outward).normalized()  # character's forward

	# --- head / neck nod (absolute vs rest, idempotent)
	var nod_axis := fwd.cross(Vector3.DOWN).normalized()
	var e := clampf(ear, 0.0, 1.0)
	var sf := smoothstep(0.0, 1.0, selfie)
	_glide_gesture()
	# + roll around fwd leans toward his right, so gesture tilt is negated
	var tilt := deg_to_rad(ear_tilt_deg) * e - deg_to_rad(_g_tilt) * sf
	var nod_k := (1.0 - e * 0.7) * (1.0 - sf)  # selfie: head up, looking at the lens
	_blend_global(sk, i_neck, Basis(fwd, tilt * 0.5) * Basis(nod_axis, deg_to_rad(neck_nod_deg) * nod_k) * sk.get_bone_global_rest(i_neck).basis, w)
	_blend_global(sk, i_head, Basis(fwd, tilt) * Basis(nod_axis, deg_to_rad(neck_nod_deg + head_nod_deg) * nod_k) * sk.get_bone_global_rest(i_head).basis, w)
	var head_pos := sk.get_bone_global_pose(i_head).origin

	# --- arm lengths from rest
	var r_u := sk.get_bone_global_rest(i_ur)
	var r_l := sk.get_bone_global_rest(i_lr)
	var r_h := sk.get_bone_global_rest(i_hr)
	var a := (r_l.origin - r_u.origin).length()
	var b := (r_h.origin - r_l.origin).length()
	var arm := a + b

	# --- target path: pocket -> hold
	var mid := (s_l + s_r) * 0.5
	var tm := Time.get_ticks_msec()
	var sway := sin(tm * 0.0021) * 0.006 * arm + sin(tm * 0.0105) * 0.011 * arm * bob
	var hold_txt := mid + fwd * (hold_forward * arm) + up * (hold_up * arm + sway) + outward * (hold_side * arm)
	var hold_ear := head_pos + up * (ear_up * arm) + outward * (ear_side * arm) + fwd * (ear_fwd * arm)
	var hold := hold_txt.lerp(hold_ear, e)
	var hold_self := head_pos + fwd * (selfie_forward * arm) + up * (selfie_up * arm + sway) + outward * (selfie_side * arm)
	hold = hold.lerp(hold_self, sf)
	var pocket := sk.get_bone_global_pose(i_leg).origin + outward * 0.05 + fwd * 0.03
	var ctrl := pocket.lerp(hold, 0.5) + fwd * (0.12 * arm) + outward * 0.03
	var rr := clampf(reach, 0.0, 1.0)
	var target := pocket.lerp(ctrl, rr).lerp(ctrl.lerp(hold, rr), rr)

	# --- two-bone IK
	var to_t := target - s_r
	var dist := clampf(to_t.length(), absf(a - b) + 0.01, a + b - 0.002)
	var dir := to_t.normalized()
	var x := (a * a - b * b + dist * dist) / (2.0 * dist)
	var hgt := sqrt(maxf(a * a - x * x, 0.0))
	var pole := outward * 0.5 + Vector3.DOWN * 0.9
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var elbow := s_r + dir * x + perp * hgt
	var hand_p := s_r + dir * dist
	var g_u := _arc(r_l.origin - r_u.origin, elbow - s_r) * r_u.basis
	var g_l := _arc(r_h.origin - r_l.origin, hand_p - elbow) * r_l.basis

	# --- hand: fingers up/forward, palm toward the face
	var eye := (head_pos + up * 0.06).lerp(head_pos + up * (ear_up * arm), e)
	var to_eye := (eye - hand_p).normalized()
	var dh := ((hand_p - elbow).normalized() + up * 0.9).normalized()
	var np := (to_eye - dh * to_eye.dot(dh)).normalized()
	var ax := r_h.basis.inverse() * (r_h.origin - r_l.origin).normalized()
	var p0 := r_h.basis.inverse() * palm_axis_rest
	var pl := (p0 - ax * p0.dot(ax)).normalized()
	var b_loc := Basis(ax, pl, ax.cross(pl))
	var b_des := Basis(dh, np, dh.cross(np))
	var g_h := b_des * b_loc.inverse()

	var pg_u := sk.get_bone_global_pose(sk.get_bone_parent(i_ur)).basis
	_blend_local(sk, i_ur, pg_u.inverse() * g_u, w)
	_blend_local(sk, i_lr, g_u.inverse() * g_l, w)
	_blend_local(sk, i_hr, g_l.inverse() * g_h, w)

	if sf > 0.001:
		_pose_left(sk, head_pos, -outward, fwd, w * sf)

	if phone:
		phone.visible = rr > 0.1
