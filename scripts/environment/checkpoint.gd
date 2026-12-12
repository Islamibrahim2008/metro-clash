class_name Checkpoint
extends Area3D
## Place on the floor. First time the player enters: saves respawn point (GameState.set_checkpoint),
## heals a bit, beacon turns green. Respawn point = this node + respawn_offset (player origin is ~0.15 above floor).

signal activated

@export var size: Vector3 = Vector3(3.0, 3.0, 3.0)
@export var respawn_offset: Vector3 = Vector3(0.0, 0.15, 0.0)
@export var heal_amount: int = 25
@export var one_shot: bool = true
@export var show_beacon: bool = true

var _active: bool = false
var _mat: StandardMaterial3D
var _light: OmniLight3D


func _ready() -> void:
	add_to_group("checkpoints")
	collision_layer = 0
	collision_mask = 2  # layer 2 = player
	monitoring = true
	body_entered.connect(_on_body_entered)
	if find_children("*", "CollisionShape3D", false, false).is_empty():
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		cs.position.y = size.y * 0.5
		add_child(cs)
	if show_beacon:
		_build_beacon()


func _build_beacon() -> void:
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = Color(0.9, 0.15, 0.1)
	var post := CylinderMesh.new()
	post.top_radius = 0.06
	post.bottom_radius = 0.06
	post.height = 1.6
	post.radial_segments = 6
	post.material = _mat
	var mi := MeshInstance3D.new()
	mi.mesh = post
	mi.position = Vector3(size.x * 0.5 - 0.2, 0.8, 0.0)
	add_child(mi)
	_light = OmniLight3D.new()
	_light.position = mi.position + Vector3(0.0, 0.9, 0.0)
	_light.light_color = _mat.albedo_color
	_light.light_energy = 0.6
	_light.omni_range = 4.0
	_light.light_specular = 0.0
	add_child(_light)


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return
	if _active and one_shot:
		return
	_active = true
	GameState.set_checkpoint(global_position + respawn_offset)
	if heal_amount > 0:
		GameState.heal(heal_amount)
	if _mat:
		_mat.albedo_color = Color(0.2, 1.0, 0.35)
		_light.light_color = _mat.albedo_color
		_light.light_energy = 2.5
		create_tween().tween_property(_light, "light_energy", 0.8, 0.6)
	activated.emit()
