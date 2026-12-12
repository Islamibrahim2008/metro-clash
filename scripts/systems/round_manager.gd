class_name RoundManager
extends Node
## Match flow, host-authoritative. Created by Net (Net.rounds).
## start_match([scene paths]) -> per round: load scene on every peer -> intro -> play -> results -> next -> final -> lobby.
## Minigame scenes have a MinigameBase root; it calls finish_round() through end_round()/end_ffa()/...

signal match_changed
signal round_results(round_points: Dictionary, totals: Dictionary)

const INTRO_TIME := 5.0
const RESULT_TIME := 6.0
const FINAL_TIME := 9.0

var in_match := false
var scores: Dictionary = {}  ## roster key -> match points
var round_index := 0
var round_total := 0
var current_mg: MinigameBase
var overlay: RoundOverlay
var _queue: Array = []


func _ready() -> void:
	overlay = RoundOverlay.new()
	overlay.name = "Overlay"
	add_child(overlay)


func name_of(key: int) -> String:
	var e: Dictionary = Net.roster.get(key, {})
	return str(e.get("name", "?"))


func register_minigame(mg: MinigameBase) -> void:
	current_mg = mg


func notice(text: String, secs: float = 3.0) -> void:
	overlay.notice(text, secs)


func reset() -> void:
	in_match = false
	scores.clear()
	current_mg = null
	_queue.clear()
	overlay.hide_all()


# ---------- host ----------
func start_match(scenes: Array) -> void:
	if not multiplayer.is_server() or scenes.is_empty():
		return
	_queue = scenes.duplicate()
	scores.clear()
	for k in Net.roster:
		scores[k] = 0
	_sync_state.rpc(true, scores, 0, _queue.size())
	_next_round()


func _next_round() -> void:
	if round_index >= _queue.size():
		_end_match()
		return
	var path: String = _queue[round_index]
	_sync_state.rpc(true, scores, round_index + 1, _queue.size())
	current_mg = null
	if not Net.all_level_ready.is_connected(_on_scene_ready):
		Net.all_level_ready.connect(_on_scene_ready, CONNECT_ONE_SHOT)
	Net.load_round_scene(path)


func _on_scene_ready() -> void:
	await get_tree().create_timer(0.8).timeout  # let the host spawn the players first
	if not in_match:
		return
	if not is_instance_valid(current_mg):
		push_error("RoundManager: the round scene has no MinigameBase root, skipping")
		_next_round()
		return
	_intro.rpc(current_mg.title, current_mg.goal, INTRO_TIME)
	await get_tree().create_timer(INTRO_TIME).timeout
	if in_match and is_instance_valid(current_mg):
		_go.rpc(current_mg.duration)


## points: roster key -> points won this round (MinigameBase builds it).
func finish_round(points: Dictionary) -> void:
	if not multiplayer.is_server() or not in_match:
		return
	for k in points:
		scores[k] = int(scores.get(k, 0)) + int(points[k])
	_results.rpc(points, scores)
	await get_tree().create_timer(RESULT_TIME).timeout
	if in_match:
		_next_round()


func _end_match() -> void:
	_final.rpc(scores)
	await get_tree().create_timer(FINAL_TIME).timeout
	if in_match:
		_return_lobby.rpc()


# ---------- every peer ----------
@rpc("authority", "call_local", "reliable")
func _sync_state(on: bool, s: Dictionary, idx: int, total: int) -> void:
	in_match = on
	scores = s
	round_index = idx
	round_total = total
	match_changed.emit()


@rpc("authority", "call_local", "reliable")
func _intro(title: String, goal: String, secs: float) -> void:
	overlay.show_intro(title, goal, secs)


@rpc("authority", "call_local", "reliable")
func _go(secs: float) -> void:
	if is_instance_valid(current_mg):
		current_mg.begin(secs)
	overlay.show_go()


@rpc("authority", "call_local", "reliable")
func _results(points: Dictionary, totals: Dictionary) -> void:
	scores = totals
	if is_instance_valid(current_mg):
		current_mg.active = false
	overlay.show_results(points, totals, RESULT_TIME)
	round_index = round_index  # (round counter already synced)
	round_results.emit(points, totals)


@rpc("authority", "call_local", "reliable")
func _final(totals: Dictionary) -> void:
	scores = totals
	overlay.show_final(totals, FINAL_TIME)


@rpc("authority", "call_local", "reliable")
func _return_lobby() -> void:
	in_match = false
	round_index = 0
	overlay.hide_all()
	Net.started = false
	Net._level_ready.clear()
	if multiplayer.is_server() and Net.in_session and multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.refuse_new_connections = false
	get_tree().change_scene_to_file(Net.LOBBY_PATH)
