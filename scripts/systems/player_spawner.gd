class_name PlayerSpawner
extends Node
## Created by Net after the level loads (same node path on every peer).
## Frees the level's pre-placed Player, then the host spawns one Player per roster entry.
## Authority of each Player = the peer that owns it.

var _players: Node3D
var _spawner: MultiplayerSpawner
var _base := Vector3.ZERO


func _ready() -> void:
	GameState.reset()  # fresh HP / coins every round
	add_child(PlayerStrip.new())
	_players = Node3D.new()
	_players.name = "Players"
	add_child(_players)
	_spawner = MultiplayerSpawner.new()
	_spawner.name = "Spawner"
	add_child(_spawner)
	_spawner.spawn_path = _spawner.get_path_to(_players)
	_spawner.spawn_function = _spawn_player
	_clear_preplaced()
	if multiplayer.is_server():
		Net.all_level_ready.connect(_spawn_all)
		multiplayer.peer_disconnected.connect(_on_peer_left)
	Net.report_level_ready()


func _clear_preplaced() -> void:
	var found := false
	for n in get_tree().get_nodes_in_group("player"):
		var p := n as Node3D
		if p == null:
			continue
		if not found:
			_base = p.global_position
			found = true
		p.remove_from_group("player")
		p.queue_free()
	if not found and get_tree().get_nodes_in_group("spawn_point").is_empty():
		push_warning("PlayerSpawner: no pre-placed Player found, spawning at origin")


func _spawn_all() -> void:
	var keys := Net.roster.keys()
	keys.sort()
	var pts := get_tree().get_nodes_in_group("spawn_point")  # minigame scenes: Marker3D spawn points
	pts.sort_custom(func(a, b): return String(a.name) < String(b.name))
	for i in keys.size():
		var e: Dictionary = Net.roster[keys[i]]
		_spawner.spawn({
			"key": keys[i],
			"peer_id": e["peer_id"],
			"char_id": e["character"],
			"pos": (pts[i % pts.size()] as Node3D).global_position if not pts.is_empty() else _base + Vector3((float(i) - (keys.size() - 1) * 0.5) * 1.5, 0.0, 0.0),
		})


func _spawn_player(data: Dictionary) -> Node:
	var ch := Net.get_character(data["char_id"])
	if ch == null or ch.player_scene == null:
		push_error("PlayerSpawner: bad character " + str(data["char_id"]))
		return null
	var p := ch.player_scene.instantiate() as Node3D
	p.name = "P%d" % int(data["key"])
	p.position = data["pos"]
	p.set_multiplayer_authority(int(data["peer_id"]))
	return p


func _on_peer_left(id: int) -> void:
	for c in _players.get_children():
		if c.get_multiplayer_authority() == id:
			c.queue_free()
