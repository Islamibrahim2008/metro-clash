class_name PhoneSystem
extends Node
## Phone: take-out / hold / put-away animation (upper-body layer), 2D phone UI, input lock.
## Added to Player automatically (Player._ready). Key: O / D-pad up (action "phone", created at runtime).

signal opened
signal closed

enum Phase { CLOSED, OPENING, OPEN, CLOSING }

const PHONE_SCENE := "res://scenes/player/phone.tscn"
const SMILE_TEXTURE := "res://assets/textures/islam_smile.png"

@export var open_time: float = 0.55
@export var close_time: float = 0.4
@export var air_grace: float = 0.3  ## seconds off the floor (steps, slopes) before the phone is stowed
@export var phone_scale: float = 1.0  ## multiplier on PhoneModel.height_m

var phase: Phase = Phase.CLOSED
var ui: PhoneUI

var _player: Player
var _mod: PhoneArmModifier
var _p: float = 0.0
var _fast: bool = false
var _ear: float = 0.0
var _ear_t: float = 0.0
var _air_t: float = 0.0
var _selfie_on: bool = false
var _face_mesh: MeshInstance3D
var _normal_mat: Material
var _smile_mat: BaseMaterial3D


func _ready() -> void:
	_player = get_parent() as Player
	_ensure_action()
	var sk := _player.model.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null:
		push_warning("PhoneSystem: no Skeleton3D in player model")
		set_process(false)
		return
	_mod = PhoneArmModifier.new()
	_mod.name = "PhoneArmModifier"
	sk.add_child(_mod)
	_mod.active = false
	var res := load(PHONE_SCENE)
	if res is PackedScene:
		var ba := BoneAttachment3D.new()
		ba.name = "PhoneHandAttachment"
		sk.add_child(ba)
		ba.bone_name = "Hand_R"
		var ph := (res as PackedScene).instantiate() as PhoneModel
		ph.visible = false
		ba.add_child(ph)
		ph.mount(_mod.grip_basis(), phone_scale)
		_mod.phone = ph
	else:
		push_warning("PhoneSystem: missing " + PHONE_SCENE)
	ui = PhoneUI.new()
	add_child(ui)
	if _mod.phone:
		ui.apply_screen_material(_mod.phone)
		for vi in _mod.phone.find_children("*", "VisualInstance3D", true, false):
			(vi as VisualInstance3D).layers = 1 << 19  # hidden from the phone camera only
	ui.close_requested.connect(func() -> void: close_phone())
	ui.call_started.connect(func() -> void: _ear_t = 1.0)
	ui.call_ended.connect(func() -> void: _ear_t = 0.0)
	_player.died.connect(func() -> void: close_phone(true))
	ui.selfie_taken.connect(_on_selfie_taken)


## Swaps the face texture while taking selfies (the model has no face bones / blend shapes).
func _set_smile(on: bool) -> void:
	if on and _smile_mat == null:
		var meshes := _player.model.find_children("*", "MeshInstance3D", true, false)
		if meshes.is_empty() or not ResourceLoader.exists(SMILE_TEXTURE):
			push_warning("PhoneSystem: no player mesh or missing " + SMILE_TEXTURE)
			return
		_face_mesh = meshes[0] as MeshInstance3D
		_normal_mat = _face_mesh.get_surface_override_material(0)
		var base := _face_mesh.get_active_material(0) as BaseMaterial3D
		if base == null:
			return
		_smile_mat = base.duplicate() as BaseMaterial3D
		_smile_mat.albedo_texture = load(SMILE_TEXTURE) as Texture2D
	if _smile_mat != null:
		_face_mesh.set_surface_override_material(0, _smile_mat if on else _normal_mat)


func _set_selfie(on: bool) -> void:
	if on == _selfie_on:
		return
	_selfie_on = on
	if on:
		_mod.next_gesture()
	_set_smile(on)


## Hold the pose for a moment after the shot, then try a new one.
func _on_selfie_taken() -> void:
	await get_tree().create_timer(0.7).timeout
	if _selfie_on:
		_mod.next_gesture()


func _ensure_action() -> void:
	if InputMap.has_action("phone"):
		return
	InputMap.add_action("phone")
	var k := InputEventKey.new()
	k.physical_keycode = KEY_O
	InputMap.action_add_event("phone", k)
	var j := InputEventJoypadButton.new()
	j.button_index = JOY_BUTTON_DPAD_UP
	InputMap.action_add_event("phone", j)


## True while a text field in the phone has focus (player movement keys must not fire).
func is_typing() -> bool:
	return phase != Phase.CLOSED and ui != null and ui.is_typing()


## Call this from a touch HUD button too.
func toggle() -> void:
	if phase == Phase.CLOSED or phase == Phase.CLOSING:
		open_phone()
	else:
		close_phone()


func open_phone() -> void:
	if phase == Phase.OPENING or phase == Phase.OPEN:
		return
	if phase == Phase.CLOSED and (_player._state != Player.State.MOVE or not _player.is_on_floor()):
		return
	phase = Phase.OPENING
	_fast = false
	_player.phone_open = true
	_mod.active = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	ui.begin_open()


func close_phone(fast: bool = false) -> void:
	if phase == Phase.CLOSED or phase == Phase.CLOSING:
		return
	phase = Phase.CLOSING
	_fast = fast
	ui.begin_close()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("phone"):
		toggle()
	if phase == Phase.CLOSED:
		return
	_air_t = 0.0 if _player.is_on_floor() else _air_t + delta
	if phase != Phase.CLOSING and (_player._state != Player.State.MOVE or _air_t > air_grace):
		close_phone(true)
	var spd := Vector2(_player.velocity.x, _player.velocity.z).length() / maxf(_player.walk_speed, 0.1)
	_mod.bob = lerpf(_mod.bob, clampf(spd, 0.0, 1.0), clampf(8.0 * delta, 0.0, 1.0))
	match phase:
		Phase.OPENING:
			_p = minf(_p + delta / open_time, 1.0)
			if _p >= 1.0:
				phase = Phase.OPEN
				opened.emit()
		Phase.CLOSING:
			_p = maxf(_p - delta / (close_time * (0.4 if _fast else 1.0)), 0.0)
			if _p <= 0.0:
				_finish_close()
				return
	_ear = move_toward(_ear, _ear_t, delta / 0.5)
	_mod.ear = smoothstep(0.0, 1.0, _ear)
	_set_selfie(phase != Phase.CLOSING and ui.is_selfie())
	_mod.selfie = move_toward(_mod.selfie, 1.0 if _selfie_on else 0.0, delta / 0.35)
	_mod.weight = smoothstep(0.0, 0.35, _p)
	_mod.reach = smoothstep(0.0, 1.0, _p)
	ui.set_slide(smoothstep(0.45, 1.0, _p))


func _finish_close() -> void:
	phase = Phase.CLOSED
	_air_t = 0.0
	_mod.bob = 0.0
	_mod.weight = 0.0
	_mod.reach = 0.0
	_ear = 0.0
	_ear_t = 0.0
	_mod.ear = 0.0
	_set_selfie(false)
	_mod.selfie = 0.0
	_mod.active = false
	if _mod.phone:
		_mod.phone.visible = false
	ui.set_slide(0.0)
	_player.phone_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()
