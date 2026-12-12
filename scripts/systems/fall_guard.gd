class_name FallGuard
extends Node
## شبكة أمان: بيحفظ آخر مكان آمن للاعب، ولو وقع تحت fall_y بيرجّعه هناك بدل ما يقع للأبد.
@export var fall_y := -30.0
@export var save_interval := 0.25

var _player: CharacterBody3D
var _safe := Vector3.ZERO
var _has := false
var _t := 0.0


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
		if _player == null:
			return
	var p := _player.global_position
	if p.y < fall_y:
		if _has:
			_player.global_position = _safe + Vector3(0.0, 0.3, 0.0)
			_player.velocity = Vector3.ZERO
		return
	_t += delta
	if _t >= save_interval:
		_t = 0.0
		if _player.is_on_floor():
			_safe = p
			_has = true
