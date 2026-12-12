class_name SpectatorCam
extends Camera3D
## Free camera for eliminated players. WASD move, Q/E down/up, mouse or cam_* look.

@export var speed := 9.0
var _yaw := 0.0
var _pitch := -0.4


func _ready() -> void:
	_yaw = rotation.y
	_pitch = rotation.x
	make_current()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= e.relative.x * 0.0025
		_pitch = clampf(_pitch - e.relative.y * 0.0025, -1.4, 1.4)


func _process(delta: float) -> void:
	if InputMap.has_action("cam_left") and InputMap.has_action("cam_right"):
		_yaw -= Input.get_axis("cam_left", "cam_right") * 2.2 * delta
	if InputMap.has_action("cam_up") and InputMap.has_action("cam_down"):
		_pitch = clampf(_pitch - Input.get_axis("cam_up", "cam_down") * 1.6 * delta, -1.4, 1.4)
	rotation = Vector3(_pitch, _yaw, 0.0)
	var m := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): m.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S): m.z += 1.0
	if Input.is_physical_key_pressed(KEY_A): m.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): m.x += 1.0
	if Input.is_physical_key_pressed(KEY_E): m.y += 1.0
	if Input.is_physical_key_pressed(KEY_Q): m.y -= 1.0
	if m != Vector3.ZERO:
		global_position += global_transform.basis * m.normalized() * speed * delta
