class_name EnemySpawner
extends Node
## Runtime enemy spawning, host-authoritative. In a session Net adds it (same path on every peer);
## in solo play EnemySpawner.get_or_create() adds it. Level-placed enemies don't need it.
## Usage (host / solo only):
##   EnemySpawner.when_ready(get_tree(), func():
##       EnemySpawner.get_or_create(get_tree()).spawn_enemy("res://scenes/enemies/enemy1.tscn", pos, yaw, {"elite": true}))

var _spawner: MultiplayerSpawner
var _root: Node3D
var _n := 0


static func get_or_create(tree: SceneTree) -> EnemySpawner:
	var cs := tree.current_scene
	var ex := cs.get_node_or_null("EnemySpawner") as EnemySpawner
	if ex != null:
		return ex
	var s := EnemySpawner.new()
	s.name = "EnemySpawner"
	cs.add_child(s)
	return s


## Runs `fn` when it is safe to spawn: after every peer loaded the level (session) or next frame (solo).
static func when_ready(tree: SceneTree, fn: Callable) -> void:
	if Net.in_session:
		Net.all_level_ready.connect(fn, CONNECT_ONE_SHOT)
	else:
		fn.call_deferred()


func _ready() -> void:
	_root = Node3D.new()
	_root.name = "Enemies"
	add_child(_root)
	_spawner = MultiplayerSpawner.new()
	_spawner.name = "Spawner"
	add_child(_spawner)
	_spawner.spawn_path = _spawner.get_path_to(_root)
	_spawner.spawn_function = _make_enemy


## props = exports to set before _ready (elite, tint, grabbable, max_hp...). Returns the enemy (null on clients).
func spawn_enemy(scene_path: String, pos: Vector3, yaw: float = 0.0, props: Dictionary = {}) -> Node:
	if not multiplayer.is_server():
		return null
	_n += 1
	var data := {"name": "E%d" % _n, "scene": scene_path, "pos": pos, "yaw": yaw, "props": props}
	if Net.in_session:
		return _spawner.spawn(data)
	var e := _make_enemy(data)
	if e != null:
		_root.add_child(e)
	return e


func _make_enemy(data: Dictionary) -> Node:
	var ps := load(String(data["scene"])) as PackedScene
	if ps == null:
		push_error("EnemySpawner: cannot load " + String(data["scene"]))
		return null
	var e := ps.instantiate() as Node3D
	e.name = String(data["name"])
	e.position = data["pos"]
	e.rotation.y = float(data["yaw"])
	var props: Dictionary = data["props"]
	for k in props:
		e.set(k, props[k])
	e.set_meta("net_spawned", true)
	if Net.in_session:
		e.call("_make_sync")  # synchronizer must exist before the spawner replicates the node
	return e
