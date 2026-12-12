class_name ArenaDirector
extends Node3D
## Wave spawner. Add as a Node3D at world origin. Optional child Area3D "Trigger" (mask = player layer) starts it.
## Optional Marker3D children under a "Spawns" node are used first; otherwise points are found around the player
## (on floor, off-screen when possible, snapped to the navmesh).

signal wave_started(n: int, total: int)
signal wave_cleared(n: int)
signal arena_cleared

@export var auto_start := false
@export var max_alive := 4
@export var wave_delay := 2.5
@export var spawn_min := 9.0
@export var spawn_max := 14.0
@export var enemy1_scene: PackedScene
@export var enemy2_scene: PackedScene
## Each wave: {"thug": n, "runner": n, "bruiser": n, "brute": n}. Empty = default 4 waves.
@export var waves: Array = []

const DEFAULT_WAVES := [
	{"thug": 2},
	{"thug": 3, "runner": 1},
	{"thug": 2, "runner": 2, "bruiser": 1},
	{"runner": 2, "bruiser": 2, "brute": 1},
]
const COINS := {"thug": 5, "runner": 4, "bruiser": 10, "brute": 25}

var _queue: Array[String] = []
var _alive: Array[EnemyBase] = []
var _wave := 0
var _running := false
var _done := false
var _between := false
var _gap := 0.0
var _spawn_t := 0.0
var _fails := 0
var player: Node3D

func _ready() -> void:
	add_to_group("arena_director")
	if enemy1_scene == null: enemy1_scene = load("res://scenes/enemies/enemy1.tscn")
	if enemy2_scene == null: enemy2_scene = load("res://scenes/enemies/enemy2.tscn")
	if waves.is_empty(): waves = DEFAULT_WAVES.duplicate(true)
	var tr := get_node_or_null("Trigger") as Area3D
	if tr: tr.body_entered.connect(func(b: Node3D) -> void: if b.is_in_group("player"): start())
	if auto_start: start.call_deferred()

func start() -> void:
	if _running or _done: return
	_running = true
	_next_wave()

func remaining() -> int:
	return _queue.size() + _alive_count()

func is_running() -> bool: return _running

func _alive_count() -> int:
	_alive = _alive.filter(func(e: EnemyBase) -> bool: return is_instance_valid(e) and e.state != EnemyBase.S.DEAD)
	return _alive.size()

func _next_wave() -> void:
	_between = false
	_wave += 1
	var w: Dictionary = waves[_wave - 1]
	_queue.clear()
	for k in ["thug", "runner", "bruiser"]:
		for i in int(w.get(k, 0)): _queue.append(k)
	_queue.shuffle()
	for i in int(w.get("brute", 0)): _queue.append("brute")
	wave_started.emit(_wave, waves.size())

func _physics_process(delta: float) -> void:
	if not _running: return
	if _between:
		_gap -= delta
		if _gap <= 0.0: _next_wave()
		return
	_spawn_t -= delta
	var alive := _alive_count()
	if not _queue.is_empty():
		if alive < max_alive and _spawn_t <= 0.0:
			if _spawn(_queue[0]):
				_queue.pop_front()
				_spawn_t = 0.7
			else:
				_spawn_t = 0.25
		return
	if alive == 0:
		wave_cleared.emit(_wave)
		if _wave >= waves.size():
			_running = false
			_done = true
			arena_cleared.emit()
		else:
			_between = true
			_gap = wave_delay

func _spawn(kind: String) -> bool:
	if player == null or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node3D
	if player == null: return false
	var pos: Variant = _find_point()
	if pos == null:
		_fails += 1
		if _fails < 12: return false
		pos = player.global_position + Vector3(0, 0.1, 8.0)
	_fails = 0
	var en := (enemy2_scene if kind == "brute" else enemy1_scene).instantiate() as EnemyBase
	match kind:
		"runner":
			en.max_hp = 24
			en.walk_speed *= 1.2
			en.run_speed *= 1.3
			en.hits_to_knockdown = 2
			en.aggression = 1.4
			en.defend_rate = 0.6
		"bruiser":
			en.max_hp = 75
			en.walk_speed *= 0.85
			en.run_speed *= 0.85
			en.hits_to_knockdown = 5
			en.defend_rate = 2.0
			en.retreat_chance = 0.2
			en.flinch_chance = 0.6
	en.aggro_range = 200.0
	en.set_meta("kind", kind)
	add_child(en)
	en.global_position = pos
	var d: Vector3 = player.global_position - en.global_position
	en.model.rotation.y = atan2(d.x, d.z)
	en.died.connect(_on_died.bind(kind))
	_alive.append(en)
	return true

func _on_died(_en: Node, kind: String) -> void:
	GameState.add_coins(int(COINS.get(kind, 5)))

func _find_point() -> Variant:
	var markers: Array[Node] = []
	var sp := get_node_or_null("Spawns")
	if sp: markers = sp.get_children()
	var cam := get_viewport().get_camera_3d()
	var space := get_world_3d().direct_space_state
	var nav := get_world_3d().navigation_map
	var use_nav := NavigationServer3D.map_get_iteration_id(nav) > 0
	for i in 16:
		var p: Vector3
		if not markers.is_empty():
			p = (markers.pick_random() as Node3D).global_position
		else:
			var a := randf() * TAU
			var r := randf_range(spawn_min, spawn_max)
			p = player.global_position + Vector3(cos(a) * r, 0.0, sin(a) * r)
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 3, 0), p + Vector3(0, -4, 0), 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty(): continue
		var g: Vector3 = hit["position"]
		if absf(g.y - player.global_position.y) > 1.2: continue
		if use_nav:
			var s := NavigationServer3D.map_get_closest_point(nav, g)
			if s.distance_to(g) > 1.2: continue
			g = s
		if i < 9 and cam and cam.is_position_in_frustum(g + Vector3(0, 1, 0)): continue
		var ok := true
		for e in _alive:
			if is_instance_valid(e) and e.global_position.distance_to(g) < 1.6:
				ok = false
				break
		if ok: return g + Vector3(0, 0.05, 0)
	return null
