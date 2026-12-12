class_name MaasraArenas
extends Node3D
## Builds A1-A3 from the plan: ArenaDirector + Trigger + Spawns + invisible lock walls + checkpoints.
## Plan (px,pz) -> world via MaasraDressing.P. enemy1=thug, enemy2=bruiser, boss_mini=brute.

const LOCK_H := 8.0  ## taller than the ledges/pipe so nobody hops over a locked arena
const Z_MIN := -17.9
const Z_MAX := -1.9
## id, plan x range, trigger plan x range, waves
const ARENAS := [
	{"id": "A1", "x": [7.0, 25.0], "trig": [7.0, 17.0],
	 "spawns": [[8, -8], [8, -4.5], [14, -3.2]],
	 "waves": [{"thug": 2}, {"thug": 2, "bruiser": 1}]},
	{"id": "A2", "x": [27.6, 41.6], "trig": [27.6, 30.0],
	 "spawns": [[35, -3.2], [44, -3.5], [40.6, -8.5]],
	 "waves": [{"thug": 3}, {"thug": 2, "bruiser": 2}, {"bruiser": 2, "thug": 3}]},
	{"id": "A3", "x": [48.0, 63.5], "trig": [48.0, 50.5],
	 "spawns": [[63.2, -7.3], [60, -9]],
	 "waves": [{"thug": 2, "bruiser": 1}, {"brute": 1}]},
]
const CHECKPOINTS := [[26.3, -6.9], [40.3, -6.9], [47.4, -6.9]]

var _locks: Dictionary = {}


func _ready() -> void:
	for a in ARENAS:
		_build(a)
	var cp_script := load("res://scripts/environment/checkpoint.gd")
	for c in CHECKPOINTS:
		var cp := Area3D.new()
		cp.set_script(cp_script)
		cp.set("size", Vector3(4, 3, 6))
		cp.position = MaasraDressing.P(c[0], c[1]) + Vector3(0, 0.1, 0)
		add_child(cp)


func _build(a: Dictionary) -> void:
	var id: String = a["id"]
	var d := ArenaDirector.new()
	d.name = "Arena_" + id
	d.waves = a["waves"]
	add_child(d)
	var sp := Node3D.new()
	sp.name = "Spawns"
	d.add_child(sp)
	for s in a["spawns"]:
		var m := Marker3D.new()
		m.position = MaasraDressing.P(s[0], s[1])
		sp.add_child(m)
	# trigger
	var x0: float = a["trig"][0]
	var x1: float = a["trig"][1]
	var tr := Area3D.new()
	tr.name = "Trigger"
	tr.collision_layer = 0
	tr.collision_mask = 2
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(absf(x1 - x0), 3.0, Z_MAX - Z_MIN)
	cs.shape = bs
	tr.add_child(cs)
	tr.position = MaasraDressing.P((x0 + x1) * 0.5, (Z_MIN + Z_MAX) * 0.5 - MaasraDressing.ZOFF) + Vector3(0, 1.5, 0)
	d.add_child(tr)
	# lock walls at both arena ends
	var lock := StaticBody3D.new()
	lock.name = "Lock_" + id
	lock.collision_layer = 1
	lock.collision_mask = 0
	add_child(lock)
	for px in a["x"]:
		var w := CollisionShape3D.new()
		var ws := BoxShape3D.new()
		ws.size = Vector3(0.3, LOCK_H, Z_MAX - Z_MIN + 1.0)
		w.shape = ws
		w.position = MaasraDressing.P(px, 0.0) * Vector3(1, 0, 0) + Vector3(0, LOCK_H * 0.5, (Z_MIN + Z_MAX) * 0.5)
		w.disabled = true
		lock.add_child(w)
	_locks[id] = lock
	d.wave_started.connect(func(n: int, _t: int) -> void:
		if n == 1:
			_set_lock(lock, false)
			if id == "A1":
				_free_late_chairs())
	d.arena_cleared.connect(func() -> void: _set_lock(lock, true))


func _set_lock(lock: Node, off: bool) -> void:
	for c in lock.get_children():
		(c as CollisionShape3D).set_deferred("disabled", off)


## chat chairs become throwable once the first fight starts
func _free_late_chairs() -> void:
	for c in get_tree().get_nodes_in_group("throwable_late"):
		if c is RigidBody3D:
			(c as RigidBody3D).freeze = false
			(c as RigidBody3D).collision_layer = 8
			(c as RigidBody3D).collision_mask = 13
