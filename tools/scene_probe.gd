extends Node
## TEMP debug tool (Last Stop) v2. Autoload "Probe", run the level, stand on the platform, press F3.
## Focus = Marker3D named "ProbeFocus" (if you add one) > player > CharacterBody3D > PlayerSpawn_1.
## Output: res://probe_out/ : summary.txt, scene_dump.json, shots/<folder>/NN_name.jpg, shots/index.txt

const OUT_DIR := "res://probe_out/"
const MAX_W := 1600
const JPG_Q := 0.92
const EYE_H := 1.65

var _busy := false
var _bb := AABB()
var _has_bb := false
var _log := PackedStringArray()


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.keycode == KEY_F3:
		run()


func run() -> void:
	var scene := get_tree().current_scene
	if _busy or scene == null:
		return
	_busy = true
	_bb = AABB()
	_has_bb = false
	_log = PackedStringArray()
	var dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(dir + "shots")
	var nodes: Array = []
	var anims: Array = []
	_walk(scene, scene, nodes, anims)
	var focus := _find_focus(scene, nodes)
	var sbox := _local_bounds(nodes, focus["pos"])
	var dump := {
		"scene": scene.scene_file_path,
		"focus": _v(focus["pos"]),
		"focus_why": focus["why"],
		"station_bounds": _bb_dict(sbox, true),
		"bounds": _bb_dict(_bb, _has_bb),
		"nodes": nodes,
		"anims": anims,
	}
	_write(dir + "scene_dump.json", JSON.stringify(dump))
	_write(dir + "summary.txt", _summary(scene, nodes, anims, focus, sbox))
	await _shots(scene, nodes, focus, sbox, dir + "shots/")
	_write(dir + "shots/index.txt", "\n".join(_log))
	print("[Probe] done -> ", dir)
	_busy = false


# ---------- dump ----------
func _walk(root: Node, n: Node, nodes: Array, anims: Array) -> void:
	var n3 := n as Node3D
	if n3:
		nodes.append(_entry(root, n3))
	var ap := n as AnimationPlayer
	if ap:
		var clips: Array = []
		for a in ap.get_animation_list():
			clips.append(str(a))
		anims.append({"path": str(root.get_path_to(ap)), "clips": clips})
	for c in n.get_children():
		_walk(root, c, nodes, anims)


func _entry(root: Node, n: Node3D) -> Dictionary:
	var e := {
		"path": str(root.get_path_to(n)),
		"class": n.get_class(),
		"pos": _v(n.global_position),
		"rot": _v(n.global_rotation_degrees),
	}
	if not n.is_visible_in_tree():
		e["hidden"] = true
	var groups: Array = []
	for g in n.get_groups():
		if not str(g).begins_with("_"):
			groups.append(str(g))
	if not groups.is_empty():
		e["groups"] = groups
	var meta := {}
	for k in n.get_meta_list():
		if not str(k).begins_with("_"):
			meta[str(k)] = str(n.get_meta(k))
	if not meta.is_empty():
		e["meta"] = meta
	var g3 := n as GeometryInstance3D
	if g3 and n.is_visible_in_tree():
		var bb := _gbb(g3)
		if bb.size.length() > 0.0 and bb.size.length() < 800.0:
			e["bounds"] = _bb_dict(bb, true)
			_bb = bb if not _has_bb else _bb.merge(bb)
			_has_bb = true
	var l := n as Light3D
	if l:
		e["energy"] = l.light_energy
	var cam := n as Camera3D
	if cam:
		e["fov"] = cam.fov
	var cs := n as CollisionShape3D
	if cs and cs.shape:
		e["shape"] = cs.shape.get_class()
		if cs.shape is BoxShape3D:
			e["size"] = _v((cs.shape as BoxShape3D).size)
	return e


func _gbb(g: GeometryInstance3D) -> AABB:
	return g.global_transform * g.get_aabb()


func _find_focus(scene: Node, nodes: Array) -> Dictionary:
	var players: Array = []
	for g in ["player", "players", "Player"]:
		for n in get_tree().get_nodes_in_group(g):
			if n is Node3D and not players.has(n):
				players.append(n)
	var pf := scene.find_child("ProbeFocus", true, false) as Node3D
	if pf:
		return {"pos": pf.global_position, "why": "ProbeFocus marker", "players": players}
	if not players.is_empty():
		return {"pos": (players[0] as Node3D).global_position, "why": "player group", "players": players}
	for e in nodes:
		if e["class"] == "CharacterBody3D":
			var cb := scene.get_node_or_null(NodePath(e["path"])) as Node3D
			if cb:
				return {"pos": cb.global_position, "why": "CharacterBody3D " + str(e["path"]), "players": [cb]}
	var sp := scene.find_child("PlayerSpawn_1", true, false) as Node3D
	if sp:
		return {"pos": sp.global_position, "why": "PlayerSpawn_1", "players": players}
	var c := _bb.get_center() if _has_bb else Vector3.ZERO
	var y := _bb.position.y if _has_bb else 0.0
	return {"pos": Vector3(c.x, y, c.z), "why": "scene center (no player found)", "players": players}


# geometry within 50 m of the focus = the station area
func _local_bounds(nodes: Array, fp: Vector3) -> AABB:
	var acc := AABB()
	var has := false
	for e in nodes:
		if not e.has("bounds"):
			continue
		var mn := _va(e["bounds"]["min"])
		var sz := _va(e["bounds"]["size"])
		var c := mn + sz * 0.5
		if Vector2(c.x - fp.x, c.z - fp.z).length() > 50.0 or sz.length() > 150.0:
			continue
		var bb := AABB(mn, sz)
		acc = bb if not has else acc.merge(bb)
		has = true
	if has:
		return acc
	return AABB(fp - Vector3(20, 0, 20), Vector3(40, 6, 40))


func _merge_bounds(n: Node, acc: Dictionary) -> void:
	var g := n as GeometryInstance3D
	if g and g.is_visible_in_tree():
		var bb := _gbb(g)
		if bb.size.length() > 0.0 and bb.size.length() < 800.0:
			acc["bb"] = bb if not acc.has("bb") else (acc["bb"] as AABB).merge(bb)
	for c in n.get_children():
		_merge_bounds(c, acc)


# ---------- summary.txt ----------
func _summary(scene: Node, nodes: Array, anims: Array, focus: Dictionary, sbox: AABB) -> String:
	var L := PackedStringArray()
	var fp: Vector3 = focus["pos"]
	L.append("SCENE %s | nodes3d=%d" % [scene.scene_file_path, nodes.size()])
	L.append("FOCUS %s (%s)" % [_f(fp), focus["why"]])
	L.append("STATION AREA center=%s size=%s" % [_f(sbox.get_center()), _f(sbox.size)])
	if _has_bb:
		L.append("WORLD BOUNDS min=%s size=%s" % [_f(_bb.position), _f(_bb.size)])

	L.append("\n## NEAR FOCUS (<=45m, nearest first): dist | path | class | pos | size")
	var near: Array = []
	for e in nodes:
		var p := _va(e["pos"])
		var d := Vector2(p.x - fp.x, p.z - fp.z).length()
		if d < 45.0:
			var sz := ""
			if e.has("bounds"):
				sz = " | size " + _fa(e["bounds"]["size"])
			near.append([d, "%.1f | %s | %s | %s%s" % [d, e["path"], e["class"], _fa(e["pos"]), sz]])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for i in mini(near.size(), 170):
		L.append(near[i][1])

	L.append("\n## OBJECTS (depth<=2): name | class | pos | bounds")
	for c in scene.get_children():
		_top_lines(c, 0, L)

	var markers := PackedStringArray()
	var areas := PackedStringArray()
	var cams := PackedStringArray()
	var lights := PackedStringArray()
	var bodies := PackedStringArray()
	for e in nodes:
		var cls: String = e["class"]
		var line := "%s | %s | yaw %.0f" % [e["path"], _fa(e["pos"]), e["rot"][1]]
		if e.has("meta"):
			line += " | meta " + str(e["meta"])
		if e.has("groups"):
			line += " | groups " + str(e["groups"])
		if cls == "Marker3D":
			markers.append(line)
		elif cls == "Area3D":
			var sz2 := ""
			for o in nodes:
				if o.has("size") and str(o["path"]).begins_with(str(e["path"]) + "/"):
					sz2 = " | box " + _fa(o["size"])
					break
			areas.append(line + sz2)
		elif cls == "Camera3D":
			cams.append(line + " | fov %s" % e.get("fov", 0))
		elif cls.ends_with("Light3D"):
			lights.append("%s | %s | %s | energy %s" % [e["path"], cls, _fa(e["pos"]), e.get("energy", 0)])
		elif cls == "CharacterBody3D" or cls == "RigidBody3D":
			bodies.append("%s | %s | %s" % [e["path"], cls, _fa(e["pos"])])
	L.append("\n## MARKERS (pos | yaw)")
	L.append_array(markers)
	L.append("\n## TRIGGERS (Area3D)")
	L.append_array(areas)
	L.append("\n## CAMERAS")
	L.append_array(cams)
	L.append("\n## LIGHTS")
	L.append_array(lights)
	L.append("\n## BODIES / ACTORS")
	L.append_array(bodies)
	L.append("\n## ANIMATION PLAYERS")
	for a in anims:
		L.append("%s : %s" % [a["path"], ", ".join(PackedStringArray(a["clips"]))])
	return "\n".join(L)


func _top_lines(n: Node, depth: int, L: PackedStringArray) -> void:
	var n3 := n as Node3D
	if n3 == null or L.size() > 420:
		return
	var acc := {}
	_merge_bounds(n3, acc)
	var b := "-"
	if acc.has("bb"):
		var bb: AABB = acc["bb"]
		b = "min %s size %s" % [_f(bb.position), _f(bb.size)]
	L.append("%s%s | %s | %s | %s" % ["  ".repeat(depth), n.name, n.get_class(), _f(n3.global_position), b])
	if depth < 2:
		for c in n.get_children():
			_top_lines(c, depth + 1, L)


# ---------- screenshots ----------
func _s(nm: String, pos: Vector3, tgt: Vector3, fov: float, boost: bool, up := Vector3.UP, ortho := 0.0, near := 0.05, far := 1500.0) -> Dictionary:
	return {"name": nm, "pos": pos, "tgt": tgt, "fov": fov, "boost": boost, "up": up, "ortho": ortho, "near": near, "far": far}


func _shots(scene: Node, nodes: Array, focus: Dictionary, sbox: AABB, dir: String) -> void:
	var fp: Vector3 = focus["pos"]
	var players: Array = focus["players"]
	var sc := sbox.get_center()
	sc.y = fp.y
	var ct := Vector3(sc.x, fp.y, sc.z)
	var ext := clampf(maxf(sbox.size.x, sbox.size.z), 24.0, 140.0)

	var prev := get_viewport().get_camera_3d()
	var layers: Array[CanvasLayer] = []
	_layers(get_tree().root, layers)
	for cl in layers:
		cl.visible = false
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.1
	sun.shadow_enabled = false
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.visible = false
	add_child(sun)

	# 01 player eye level (player hidden), real lighting
	var eye: Array = []
	for k in 8:
		var a := deg_to_rad(45.0 * k)
		var d := Vector3(sin(a), 0.0, cos(a))
		var p := fp + Vector3(0, EYE_H, 0)
		eye.append(_s("eye_%03d" % (45 * k), p, p + d * 10.0, 72.0, false))
	for pl in players:
		(pl as Node3D).visible = false
	await _run_set(cam, sun, "01_player_eye", eye, dir)
	for pl in players:
		(pl as Node3D).visible = true

	# 02 third person behind the player, real lighting
	var third: Array = []
	for k in 4:
		var a2 := deg_to_rad(90.0 * k)
		var d2 := Vector3(sin(a2), 0.0, cos(a2))
		third.append(_s("third_%03d" % (90 * k), fp - d2 * 4.5 + Vector3(0, 2.6, 0), fp + Vector3(0, 1.0, 0), 55.0, false))
	await _run_set(cam, sun, "02_player_third", third, dir)

	# 03 station wide
	var r1 := clampf(ext * 0.8, 22.0, 80.0)
	var wide: Array = []
	for k in 6:
		var a3 := deg_to_rad(60.0 * k + 30.0)
		wide.append(_s("wide_%03d" % (60 * k + 30), sc + Vector3(sin(a3) * r1, r1 * 0.32, cos(a3) * r1), sc + Vector3(0, 1.5, 0), 60.0, true))
	await _run_set(cam, sun, "03_station_wide", wide, dir)

	# 04 station mid
	var mid: Array = []
	for k in 6:
		var a4 := deg_to_rad(60.0 * k)
		mid.append(_s("mid_%03d" % (60 * k), fp + Vector3(sin(a4) * 11.0, 3.2, cos(a4) * 11.0), fp + Vector3(0, 1.2, 0), 62.0, true))
	await _run_set(cam, sun, "04_station_mid", mid, dir)

	# 05 close-ups around the focus + each CS_ actor marker (seats etc.)
	var close: Array = []
	for k in 4:
		var a5 := deg_to_rad(90.0 * k + 45.0)
		close.append(_s("close_%03d" % (90 * k + 45), fp + Vector3(sin(a5) * 4.5, 1.7, cos(a5) * 4.5), fp + Vector3(0, 1.1, 0), 50.0, true))
	var cs_count := 0
	for e in nodes:
		if cs_count >= 6:
			break
		var nm := str(e["path"]).get_file()
		if e["class"] == "Marker3D" and nm.begins_with("CS_") and not ("_Cam_" in nm):
			var m := scene.get_node_or_null(NodePath(e["path"])) as Node3D
			if m == null:
				continue
			var f := -m.global_transform.basis.z
			f.y = 0.0
			f = f.normalized() if f.length() > 0.01 else Vector3.BACK
			close.append(_s(nm, m.global_position + f * 3.2 + Vector3(0, 1.7, 0), m.global_position + Vector3(0, 1.0, 0), 50.0, true))
			cs_count += 1
	await _run_set(cam, sun, "05_closeup", close, dir)

	# 06 top-down orthographic (full, then roof cut away at +5 m, then zoomed)
	var top: Array = []
	var tp := ct + Vector3(0, 200, 0)
	top.append(_s("top_full", tp, ct, 0.0, true, Vector3.FORWARD, ext * 1.1, 0.05, 400.0))
	top.append(_s("top_roofless", tp, ct, 0.0, true, Vector3.FORWARD, ext * 1.1, 195.0, 400.0))
	top.append(_s("top_roofless_zoom30", tp, ct, 0.0, true, Vector3.FORWARD, 30.0, 195.0, 400.0))
	top.append(_s("top_roofless_zoom14", tp, ct, 0.0, true, Vector3.FORWARD, 14.0, 195.0, 400.0))
	await _run_set(cam, sun, "06_top_ortho", top, dir)

	# 07 side cross-sections (orthographic, everything nearer than 6 m to the center is cut)
	var side: Array = []
	var dirs := {"east": Vector3.RIGHT, "west": Vector3.LEFT, "south": Vector3.BACK, "north": Vector3.FORWARD}
	var ss := clampf(ext * 0.6, 16.0, 70.0)
	var tg := ct + Vector3(0, 3.0, 0)
	for nm2 in dirs:
		var dd: Vector3 = dirs[nm2]
		side.append(_s("side_%s_cut" % nm2, tg + dd * 150.0, tg, 0.0, true, Vector3.UP, ss, 144.0, 400.0))
	await _run_set(cam, sun, "07_side_section", side, dir)

	# 08 high angles
	var high: Array = []
	for k in 3:
		var a6 := deg_to_rad(120.0 * k + 20.0)
		high.append(_s("high_%d" % k, ct + Vector3(sin(a6) * ext * 0.7, ext * 0.55, cos(a6) * ext * 0.7), ct, 50.0, true))
	await _run_set(cam, sun, "08_high_angle", high, dir)

	if prev and is_instance_valid(prev):
		prev.make_current()
	cam.queue_free()
	sun.queue_free()
	for cl in layers:
		if is_instance_valid(cl):
			cl.visible = true


func _run_set(cam: Camera3D, sun: DirectionalLight3D, folder: String, specs: Array, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir + folder)
	var i := 0
	for s in specs:
		i += 1
		var info := ""
		if s["ortho"] > 0.0:
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = s["ortho"]
			info = "ortho %.0f" % s["ortho"]
		else:
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			cam.fov = s["fov"]
			info = "fov %.0f" % s["fov"]
		cam.near = s["near"]
		cam.far = s["far"]
		cam.look_at_from_position(s["pos"], s["tgt"], s["up"])
		sun.visible = s["boost"]
		var rel := "%s/%02d_%s.jpg" % [folder, i, s["name"]]
		await _snap(dir + rel)
		_log.append("%s | pos %s | target %s | %s" % [rel, _f(s["pos"]), _f(s["tgt"]), info])


func _snap(path: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	if img.get_width() > MAX_W:
		img.resize(MAX_W, int(img.get_height() * float(MAX_W) / img.get_width()))
	img.save_jpg(path, JPG_Q)


func _layers(n: Node, out: Array[CanvasLayer]) -> void:
	var cl := n as CanvasLayer
	if cl and cl.visible:
		out.append(cl)
	for c in n.get_children():
		_layers(c, out)


# ---------- helpers ----------
func _write(path: String, txt: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(txt)
		f.close()


func _v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


func _va(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _f(v: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [v.x, v.y, v.z]


func _fa(a: Array) -> String:
	return "(%.1f, %.1f, %.1f)" % [a[0], a[1], a[2]]


func _bb_dict(bb: AABB, has: bool) -> Dictionary:
	if not has:
		return {}
	return {"min": _v(bb.position), "size": _v(bb.size)}
