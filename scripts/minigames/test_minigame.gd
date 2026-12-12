extends MinigameBase
## Test round to check the whole flow: fall off the platform = eliminated, last one standing wins.

func _on_tick(_delta: float) -> void:
	var cs := get_tree().current_scene
	var players := cs.get_node_or_null("PlayerSpawner/Players")
	if players == null:
		return
	for p in players.get_children():
		var n := p as Node3D
		if n != null and n.global_position.y < -6.0:
			eliminate(key_of_node(n))
