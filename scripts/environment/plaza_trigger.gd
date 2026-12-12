class_name PlazaTrigger
extends Area3D
## منطقة تفعيل: اشتبك (Encounter) أو هدف نهاية الساحة (is_goal). وصّل signal triggered بأي ArenaDirector.
signal triggered
@export var one_shot := true
@export var is_goal := false
@export_file("*.tscn") var next_level_path := ""

var _done := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	body_entered.connect(_on_body)


func _on_body(b: Node3D) -> void:
	if _done or not b.is_in_group("player"):
		return
	if one_shot:
		_done = true
	triggered.emit()
	if is_goal and next_level_path != "":
		get_tree().change_scene_to_file(next_level_path)
