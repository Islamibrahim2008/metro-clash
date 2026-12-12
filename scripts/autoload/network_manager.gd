extends Node
## Session layer: transport (ENet now, EOS later), roster, character picks, game start.
## Player identity = (peer_id, local_index). Roster key = peer_id * 10 + local_index.

signal roster_changed
signal session_ended(reason: String)
signal all_level_ready
signal status_changed(text: String)

enum Transport { ENET, EOS }

const MAX_PLAYERS := 4
const MENU_PATH := "res://scenes/ui/main_menu.tscn"
const PLAYER_PATH := "res://scenes/player/player.tscn"
const PORT := 7777
const CHARACTERS_DIR := "res://resources/characters/"
const LOBBY_PATH := "res://scenes/ui/lobby.tscn"
const LEVEL_PATH := "res://scenes/levels/maasra_level.tscn"
const DEBUG_MATCH := false  ## true: Start launches a test match of DEBUG_MATCH_SCENES instead of the level
const DEBUG_MATCH_SCENES: Array[String] = ["res://scenes/minigames/test_arena.tscn", "res://scenes/minigames/test_arena.tscn"]
const EOS_BACKEND_PATH := "res://scripts/systems/eos_backend.gd"

var transport: Transport = Transport.ENET
var solo_char := ""  ## single player: character picked in the main menu
var join_code := ""  ## EOS: host's ProductUserId, shown in the lobby for others to join
var _eos = null  ## EOS backend instance (created on first EOS use)
var characters: Array[CharacterData] = []
var roster: Dictionary = {}
var in_session := false
var started := false
var last_message := ""
var rounds: RoundManager  ## match flow (rounds, scores, results)
var match_scenes: Array[String] = []  ## set by the lobby later; empty = start the normal level

var _local_name := "Player"
var _level_ready: Dictionary = {}


func _ready() -> void:
	_load_characters()
	rounds = RoundManager.new()
	rounds.name = "Rounds"
	add_child(rounds)
	get_tree().node_added.connect(_apply_solo_model)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_conn_failed)
	multiplayer.server_disconnected.connect(_on_server_lost)


func _process(_delta: float) -> void:
	if _eos != null:
		_eos.tick()


# ---------- Single player ----------
## Swaps only the model of the level's pre-placed Player (before its _ready), so it survives reloads.
func _apply_solo_model(node: Node) -> void:
	if solo_char.is_empty() or started or node.scene_file_path != PLAYER_PATH:
		return
	var ch := get_character(solo_char)
	if ch == null or ch.player_scene.resource_path == PLAYER_PATH:
		return
	var visuals := node.get_node_or_null("Visuals")
	if visuals == null:
		return
	var source := ch.player_scene.instantiate()
	var model := source.get_node("Visuals/Model") as Node3D
	model.owner = null
	model.get_parent().remove_child(model)
	source.free()
	var old := visuals.get_node("Model") as Node3D
	model.transform = old.transform
	visuals.remove_child(old)
	old.free()
	model.name = "Model"
	visuals.add_child(model)
	visuals.move_child(model, 0)


# ---------- Transport ----------
func _make_host_peer() -> MultiplayerPeer:
	match transport:
		Transport.ENET:
			var p := ENetMultiplayerPeer.new()
			if p.create_server(PORT, MAX_PLAYERS - 1) != OK:
				return null
			return p
		Transport.EOS:
			if _eos != null:
				return _eos.make_host_peer()
	return null


func _make_client_peer(address: String) -> MultiplayerPeer:
	match transport:
		Transport.ENET:
			var p := ENetMultiplayerPeer.new()
			if p.create_client(address, PORT) != OK:
				return null
			return p
		Transport.EOS:
			if _eos != null:
				return _eos.make_client_peer(address)
	return null


# ---------- Public API ----------
func host_game(player_name: String) -> void:
	if transport == Transport.EOS and not await _prepare_eos(player_name):
		return
	var peer := _make_host_peer()
	if peer == null:
		session_ended.emit(_peer_error("Could not start host"))
		return
	multiplayer.multiplayer_peer = peer
	_local_name = player_name
	roster.clear()
	in_session = true
	join_code = String(_eos.local_id_string()) if transport == Transport.EOS else ""
	_add_entry(1, 0, player_name)
	roster_changed.emit()


func join_game(address: String, player_name: String) -> void:
	if transport == Transport.EOS and not await _prepare_eos(player_name):
		return
	var peer := _make_client_peer(address)
	if peer == null:
		session_ended.emit(_peer_error("Could not create client"))
		return
	multiplayer.multiplayer_peer = peer
	_local_name = player_name


func leave() -> void:
	# Never null: is_multiplayer_authority() needs a peer in single player too.
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	rounds.reset()
	join_code = ""
	roster.clear()
	in_session = false
	started = false


func request_character(char_id: String) -> void:
	_set_character.rpc_id(1, char_id)


func can_start() -> bool:
	return multiplayer.is_server() and in_session and not started and roster.size() >= 1


func start_game() -> void:
	if not can_start():
		return
	started = true
	multiplayer.multiplayer_peer.refuse_new_connections = true
	_level_ready.clear()
	if DEBUG_MATCH or not match_scenes.is_empty():
		rounds.start_match(match_scenes if not match_scenes.is_empty() else DEBUG_MATCH_SCENES)
		return
	_begin.rpc()


func key_of(peer_id: int, local_index: int) -> int:
	return peer_id * 10 + local_index


func my_key() -> int:
	return key_of(multiplayer.get_unique_id(), 0)


func get_character(char_id: String) -> CharacterData:
	for c in characters:
		if String(c.id) == char_id:
			return c
	return null


func holder_of(char_id: String) -> int:
	for key in roster:
		if roster[key]["character"] == char_id:
			return key
	return -1


func _prepare_eos(player_name: String) -> bool:
	if _eos == null:
		var script := load(EOS_BACKEND_PATH) as GDScript
		if script == null or not script.can_instantiate():
			session_ended.emit("EOS backend failed to load (check addons/gd-eos)")
			return false
		_eos = script.new()
	status_changed.emit("Signing in to EOS...")
	if not _eos.init_platform():
		session_ended.emit("EOS init failed: " + String(_eos.last_error))
		return false
	_eos.login(player_name)
	var ok: bool = await _eos.finished
	if not ok:
		session_ended.emit("EOS login failed: " + String(_eos.last_error))
		return false
	status_changed.emit("Signed in to EOS")
	return true


func _peer_error(msg: String) -> String:
	if transport == Transport.EOS and _eos != null and String(_eos.last_error) != "":
		return msg + ": " + String(_eos.last_error)
	return msg


# ---------- Host-side logic ----------
func _add_entry(peer_id: int, local_index: int, player_name: String) -> void:
	var n := player_name.strip_edges().left(16)
	if n.is_empty():
		n = "Player"
	roster[key_of(peer_id, local_index)] = {
		"peer_id": peer_id,
		"local_index": local_index,
		"name": n,
		"character": _first_free_character(),
	}


func _first_free_character() -> String:
	for c in characters:
		if holder_of(String(c.id)) == -1:
			return String(c.id)
	return ""


func _push_roster() -> void:
	_sync_roster.rpc(roster)
	roster_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _register(player_name: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if started or roster.size() >= MAX_PLAYERS:
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	_add_entry(id, 0, player_name)
	_push_roster()


@rpc("any_peer", "call_local", "reliable")
func _set_character(char_id: String) -> void:
	if not multiplayer.is_server() or started:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	var key := key_of(sender, 0)
	if not roster.has(key) or get_character(char_id) == null:
		return
	var holder := holder_of(char_id)
	if holder != -1 and holder != key:
		return
	roster[key]["character"] = char_id
	_push_roster()


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	for key in roster.keys():
		if roster[key]["peer_id"] == id:
			roster.erase(key)
	_push_roster()


# ---------- Level-loaded barrier (host spawns players only when everyone is in) ----------
func report_level_ready() -> void:
	if multiplayer.is_server():
		_mark_level_ready(1)
	else:
		_level_ready_rpc.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _level_ready_rpc() -> void:
	if multiplayer.is_server():
		_mark_level_ready(multiplayer.get_remote_sender_id())


func _mark_level_ready(peer_id: int) -> void:
	_level_ready[peer_id] = true
	for key in roster:
		if not _level_ready.has(roster[key]["peer_id"]):
			return
	all_level_ready.emit()


# ---------- Client-side ----------
@rpc("authority", "call_remote", "reliable")
func _sync_roster(data: Dictionary) -> void:
	roster = data
	roster_changed.emit()


@rpc("authority", "call_local", "reliable")
func _begin() -> void:
	started = true
	if get_tree().change_scene_to_file(LEVEL_PATH) != OK:
		push_error("Cannot load " + LEVEL_PATH)
		return
	while get_tree().current_scene == null or get_tree().current_scene.scene_file_path != LEVEL_PATH:
		await get_tree().process_frame
	var sp := PlayerSpawner.new()
	sp.name = "PlayerSpawner"
	get_tree().current_scene.add_child(sp)
	var es := EnemySpawner.new()
	es.name = "EnemySpawner"
	get_tree().current_scene.add_child(es)


## Host: load a round scene on every peer; all_level_ready fires when everyone is in (PlayerSpawner reports it).
func load_round_scene(path: String) -> void:
	if not multiplayer.is_server():
		return
	_level_ready.clear()
	_begin_scene.rpc(path)


@rpc("authority", "call_local", "reliable")
func _begin_scene(path: String) -> void:
	started = true
	var old := get_tree().current_scene
	if get_tree().change_scene_to_file(path) != OK:
		push_error("Cannot load " + path)
		return
	while get_tree().current_scene == null or get_tree().current_scene == old:  # also works when the same scene repeats
		await get_tree().process_frame
	var sp := PlayerSpawner.new()
	sp.name = "PlayerSpawner"
	get_tree().current_scene.add_child(sp)
	var es := EnemySpawner.new()
	es.name = "EnemySpawner"
	get_tree().current_scene.add_child(es)


func _on_connected() -> void:
	in_session = true
	_register.rpc_id(1, _local_name)
	roster_changed.emit()


func _on_conn_failed() -> void:
	leave()
	session_ended.emit("Connection failed")


func _on_server_lost() -> void:
	var was_started := started
	leave()
	last_message = "Host disconnected"
	if was_started:
		get_tree().change_scene_to_file(LOBBY_PATH)
	session_ended.emit(last_message)


func _load_characters() -> void:
	characters.clear()
	var files := DirAccess.get_files_at(CHARACTERS_DIR)
	files.sort()
	for f in files:
		var fname := f.trim_suffix(".remap")
		if not fname.ends_with(".tres"):
			continue
		var res := load(CHARACTERS_DIR + fname) as CharacterData
		if res:
			characters.append(res)
	if characters.is_empty():
		push_error("No CharacterData found in " + CHARACTERS_DIR)
