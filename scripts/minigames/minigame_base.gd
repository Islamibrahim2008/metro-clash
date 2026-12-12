class_name MinigameBase
extends Node3D
## Root script of every minigame scene. Subclass it and override the hooks.
## Needs in the scene: Marker3D nodes in group "spawn_point" (one per player, up to 4).
## Host runs the rules; every peer runs the timer for the HUD.
##
## Hooks (host only): _on_start(), _on_tick(delta), _on_timeout()
## Ending the round (host only): end_ffa(order) / end_teams(winner_keys) / end_one_v_three(solo_key, solo_won) / end_round(points)
## Eliminating a player (host only): eliminate(key) -> he becomes a spectator; FFA ends by itself when <= 1 is left.

enum Mode { FFA, TEAMS, COOP, DUEL, ONE_V_THREE }

const FFA_POINTS := [3, 2, 1, 0]

@export var title := "Minigame"
@export_multiline var goal := ""  ## one line, explained for 5 seconds before the round
@export var duration := 60.0
@export var mode: Mode = Mode.FFA
@export var uses_hp := false  ## true only in: حلبة الرصيف, صد الموجة, امسك حرامي, الحارس الكبير
@export var friendly_fire := true  ## off in Co-op and teams

var active := false
var finished := false
var time_left := 0.0
var eliminated: Dictionary = {}  ## key -> true (host)
var _elim_order: Array = []
var _start_count := 0
var _chk := 0.5
var _timeout_fired := false


func _enter_tree() -> void:
	add_to_group("minigame")


func _ready() -> void:
	if Net.in_session:
		Net.rounds.register_minigame(self)


## Called on every peer when the round starts (after the intro).
func begin(secs: float) -> void:
	time_left = secs
	active = true
	finished = false
	_timeout_fired = false
	eliminated.clear()
	_elim_order.clear()
	_start_count = Net.roster.size()
	if multiplayer.is_server():
		_on_start()


func _physics_process(delta: float) -> void:
	if not active:
		return
	time_left = maxf(0.0, time_left - delta)
	if not multiplayer.is_server() or finished:
		return
	_on_tick(delta)
	if finished:
		return
	_chk -= delta
	if _chk <= 0.0:
		_chk = 0.5
		if (mode == Mode.FFA or mode == Mode.DUEL) and _start_count > 1 and alive_keys().size() <= 1:
			end_ffa(_default_order())
			return
	if time_left <= 0.0 and not _timeout_fired:
		_timeout_fired = true
		_on_timeout()


# ---------- hooks ----------
func _on_start() -> void:
	pass


func _on_tick(_delta: float) -> void:
	pass


func _on_timeout() -> void:
	end_ffa(_default_order())


# ---------- helpers ----------
func alive_keys() -> Array:
	var out: Array = []
	for k in Net.roster:
		if not eliminated.has(k):
			out.append(k)
	out.sort()
	return out


func player_node(key: int) -> Node3D:
	var cs := get_tree().current_scene
	if cs == null:
		return null
	return cs.get_node_or_null("PlayerSpawner/Players/P%d" % key) as Node3D


func key_of_node(n: Node) -> int:
	return String(n.name).substr(1).to_int()


## Survivors tied on top, then the eliminated, last one out first.
func _default_order() -> Array:
	var order: Array = []
	var alive := alive_keys()
	if alive.size() == 1:
		order.append(alive[0])
	elif alive.size() > 1:
		order.append(alive)
	var out := _elim_order.duplicate()
	out.reverse()
	order.append_array(out)
	return order


# ---------- elimination (host) ----------
func eliminate(key: int) -> void:
	if not multiplayer.is_server() or finished or eliminated.has(key):
		return
	eliminated[key] = true
	_elim_order.append(key)
	_player_out.rpc(key)
	if (mode == Mode.FFA or mode == Mode.DUEL) and alive_keys().size() <= 1:
		end_ffa(_default_order())


@rpc("authority", "call_local", "reliable")
func _player_out(key: int) -> void:
	var node := player_node(key)
	if node == null:
		return
	node.remove_from_group("player")
	node.remove_from_group("remote_players")
	node.visible = false
	if node is CollisionObject3D:
		(node as CollisionObject3D).collision_layer = 0
		(node as CollisionObject3D).collision_mask = 0
	if node.is_multiplayer_authority():
		node.set_physics_process(false)
		node.set_process(false)
		node.set_process_input(false)
		node.set_process_unhandled_input(false)
		var cam := SpectatorCam.new()
		get_tree().current_scene.add_child(cam)
		cam.global_position = node.global_position + Vector3(0, 6, 8)
		cam.look_at(node.global_position)
		Net.rounds.notice("خرجت من الجولة، بتتفرج", 4.0)


# ---------- ending the round (host) ----------
func end_round(points: Dictionary) -> void:
	if finished or not multiplayer.is_server():
		return
	finished = true
	active = false
	Net.rounds.finish_round(points)


## order: first to last; an entry is a key, or an Array of keys that tied (they share the better points).
func end_ffa(order: Array) -> void:
	var pts := {}
	var slot := 0
	for e in order:
		var group: Array = e if e is Array else [e]
		var p: int = FFA_POINTS[mini(slot, FFA_POINTS.size() - 1)]
		for k in group:
			pts[k] = p
		slot += group.size()
	for k in Net.roster:
		if not pts.has(k):
			pts[k] = 0
	end_round(pts)


func end_teams(winner_keys: Array) -> void:
	var pts := {}
	for k in Net.roster:
		pts[k] = 3 if k in winner_keys else 0
	end_round(pts)


func end_one_v_three(solo_key: int, solo_won: bool) -> void:
	var pts := {}
	for k in Net.roster:
		if k == solo_key:
			pts[k] = 4 if solo_won else 0
		else:
			pts[k] = 0 if solo_won else 2
	end_round(pts)
