extends Node3D
# Traffic AI: keeps lanes, follows with a safe gap (IDM), brakes for the player and red
# lights, overtakes by changing lanes with indicators, and has working brake lights.

const U := preload("res://scripts/vehicle/car_util.gd")
const R := preload("res://scripts/vehicle/road_path.gd")
var count := 8        # cars on the road (the level root raises this on strong GPUs)
const A_MAX := 2.4
const B_COMF := 3.5
const STOP_LINE := 56.0

var target: Node3D
var world: Node3D
var cars: Array = []
var enabled := true
var cheap := false     ## set by road_world from the graphics preset (no real headlight spots)
var rng := RandomNumberGenerator.new()

func setup(t: Node3D, w: Node3D) -> void:
	target = t
	world = w
	rng.randomize()
	cheap = world != null and bool(world.get("cheap_lights"))
	for k in range(count):
		var body := AnimatableBody3D.new()
		body.sync_to_physics = false
		# one model, three silhouettes and a Cairo colour palette
		var style := 0 if rng.randf() < 0.66 else (1 if rng.randf() < 0.55 else 2)
		var holder := U.make_car_model(4.6, 0.0, U.random_paint(rng), style)
		body.add_child(holder)
		var sz := U.car_size(holder)
		var cs := CollisionShape3D.new()
		var shp := BoxShape3D.new()
		shp.size = Vector3(sz.x * 0.96, sz.y * 0.92, sz.z * 0.96)
		cs.shape = shp
		cs.position.y = sz.y * 0.5
		body.add_child(cs)
		var lights := U.build_lights(body, holder, not cheap)
		add_child(body)
		var c := {"body": body, "holder": holder, "lights": lights, "brake": lights["brake"], "head": lights["head"], "tl": lights["tl"], "tr": lights["tr"], "spot": lights["spot"],
			"dir": 1.0 if k % 2 == 0 else -1.0, "lane": 0, "off": R.LANES[0], "s": 0.0, "v": 15.0,
			"v0": 18.0, "cd": 0.0, "acc": 0.0}
		cars.append(c)
	reset()

func reset() -> void:
	for c in cars:
		c["s"] = -1.0e9
	for c in cars:
		_respawn(c, true)
		_place(c, 0.0)

func flip() -> void:
	for c in cars:
		(c["holder"] as Node3D).rotation.y += PI
		var rig := (c["lights"] as Dictionary)["root"] as Node3D
		if rig != null:
			rig.rotation.y += PI

func set_enabled(on: bool) -> void:
	enabled = on
	for c in cars:
		var body := c["body"] as AnimatableBody3D
		body.visible = on
		body.collision_layer = 1 if on else 0
		body.collision_mask = 1 if on else 0

func _player_s() -> float:
	return -target.global_position.z

func _respawn(c: Dictionary, initial: bool) -> void:
	var ps := _player_s()
	for attempt in range(12):
		var rel := rng.randf_range(35.0, 480.0) if initial else rng.randf_range(260.0, 480.0)
		if c["dir"] > 0.0 and not initial and target.speed_ms < 12.0:
			rel = -rng.randf_range(90.0, 140.0)     # faster cars come from behind
		c["s"] = ps + rel
		c["lane"] = rng.randi() % 2
		var free := absf(R.plaza_ds(c["s"])) > 60.0
		for o in cars:
			if o != c and o["dir"] == c["dir"] and o["lane"] == c["lane"] and absf(o["s"] - c["s"]) < 18.0:
				free = false
		if free:
			break
	c["off"] = R.LANES[c["lane"]]
	c["v0"] = rng.randf_range(13.0, 20.0) + float(c["lane"] == 0) * 6.0
	c["v"] = c["v0"]
	c["cd"] = rng.randf_range(1.0, 4.0)

# IDM acceleration toward an obstacle `gap` metres ahead moving at `lead_v`
func _idm(v: float, v0: float, gap: float, lead_v: float) -> float:
	var want := 2.5 + maxf(0.0, v * 1.3 + v * (v - lead_v) / (2.0 * sqrt(A_MAX * B_COMF)))
	return A_MAX * (1.0 - pow(v / v0, 4.0) - pow(want / maxf(gap, 0.5), 2.0))

# best acceleration this car could use in a given lane
func _lane_acc(c: Dictionary, lane_off: float) -> float:
	var dir: float = c["dir"]
	var acc := _idm(c["v"], c["v0"], 1000.0, c["v"])
	for o in cars:
		if o == c or o["dir"] != dir or absf(o["off"] - lane_off) > 2.2:
			continue
		var gap: float = (o["s"] - c["s"]) * dir
		if gap > 0.0:
			acc = minf(acc, _idm(c["v"], c["v0"], gap - 4.6, o["v"]))
	var pu: float = target.global_position.x - R.road_x(target.global_position.z)
	var mine: float = dir * (lane_off + R.plaza_push(c["s"]))
	var pgap: float = (_player_s() - c["s"]) * dir
	if pgap > 0.0 and absf(pu - mine) < 2.4:
		var pv: float = target.linear_velocity.dot(Vector3(0, 0, -1)) * dir
		acc = minf(acc, _idm(c["v"], c["v0"], pgap - 4.6, pv))
	return acc

func _light_acc(c: Dictionary) -> float:
	var dir: float = c["dir"]
	var ds := R.plaza_ds(c["s"])
	if absf(ds) > 79.0:
		return 100.0
	var to_line := -ds * dir - STOP_LINE
	if to_line < -1.0:
		return 100.0
	var centre: float = c["s"] - ds
	var state := R.light_state(centre, world.clock)
	if state == 0 or (state == 1 and to_line < c["v"] * c["v"] / 9.0):
		return 100.0
	return _idm(c["v"], c["v0"], to_line + 2.0, 0.0)

func _safe_lane(c: Dictionary, lane_off: float) -> bool:
	var dir: float = c["dir"]
	for o in cars:
		if o == c or o["dir"] != dir or absf(o["off"] - lane_off) > 2.2:
			continue
		var gap: float = (o["s"] - c["s"]) * dir
		if gap > -10.0 - maxf(0.0, o["v"] - c["v"]) * 2.0 and gap < 9.0:
			return false
	var pu: float = target.global_position.x - R.road_x(target.global_position.z)
	var pgap: float = (_player_s() - c["s"]) * dir
	if absf(pu - dir * lane_off) < 2.4 and pgap < 9.0 and pgap > -10.0 - maxf(0.0, absf(target.speed_ms) - c["v"]) * 2.0:
		return false
	return true

func _process(delta: float) -> void:
	if target == null:
		return
	var d := minf(delta, 0.05)
	var ps := _player_s()
	var night: float = world.lamp_mat.emission_energy_multiplier / 7.0
	var blink := 4.0 if fmod(world.clock, 0.7) < 0.35 else 0.0
	for c in cars:
		var rel: float = c["s"] - ps
		if rel < -170.0 or rel > 540.0:
			_respawn(c, false)
		var acc := _lane_acc(c, R.LANES[c["lane"]])
		c["cd"] -= d
		if c["cd"] <= 0.0 and (acc < -0.6 or c["v"] < c["v0"] - 3.0) and absf(R.plaza_ds(c["s"])) > 65.0:
			var other: int = 1 - int(c["lane"])
			if _lane_acc(c, R.LANES[other]) > acc + 0.8 and _safe_lane(c, R.LANES[other]):
				c["lane"] = other
				c["cd"] = 5.0
				acc = _lane_acc(c, R.LANES[other])
		acc = clampf(minf(acc, _light_acc(c)), -9.0, A_MAX)
		c["acc"] = acc
		c["v"] = maxf(0.0, c["v"] + acc * d)
		c["s"] += c["dir"] * c["v"] * d
		var goal: float = R.LANES[c["lane"]]
		var before: float = c["off"]
		c["off"] = move_toward(before, goal, d * minf(1.8, 0.2 + c["v"] * 0.1))
		_place(c, (c["off"] - before) / maxf(d, 0.001))
		(c["brake"] as StandardMaterial3D).emission_energy_multiplier = 5.0 if (acc < -1.0 or c["v"] < 0.3) else night * 1.2
		(c["head"] as StandardMaterial3D).emission_energy_multiplier = night * 6.0
		var sp: SpotLight3D = c["spot"]
		if sp != null:
			sp.visible = night > 0.45
		# offset growing = moving toward the outer lane, which is the driver's right
		var moving: float = goal - c["off"]
		(c["tr"] as StandardMaterial3D).emission_energy_multiplier = blink if moving > 0.15 else 0.0
		(c["tl"] as StandardMaterial3D).emission_energy_multiplier = blink if moving < -0.15 else 0.0

func _place(c: Dictionary, lateral_speed: float) -> void:
	var s: float = c["s"]
	var dir: float = c["dir"]
	var z := -s
	var u: float = dir * (c["off"] + R.plaza_push(s))
	var push_slope := (R.plaza_push(s + 1.0) - R.plaza_push(s - 1.0)) * 0.5
	var slip := atan(push_slope * dir + lateral_speed / maxf(c["v"], 4.0))
	var slope := atan((R.road_y(z - 1.0) - R.road_y(z + 1.0)) * 0.5) * dir
	var yaw := R.road_yaw(z) + (0.0 if dir > 0.0 else PI) - slip
	var body := c["body"] as AnimatableBody3D
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, slope), R.point(s, u, 0.0))
