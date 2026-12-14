extends Node
## SmartCull (autoload name: SmartCull). Visual only, local on every peer, no netcode.
## Pro-game style render budget director. Godot already frustum-culls; this adds what it does NOT do:
##  1. Size-based distance culling : every GeometryInstance3D gets visibility_range_end by its size
##     (small props vanish early, big buildings stay) - skips anything that already set its own range.
##  2. Auto occluders              : big building meshes get a BoxOccluder3D (inset), turned off while the
##     camera is inside / next to it, so rooms and station halls never break.
##  3. Light culling               : Omni/Spot lights fade + drop shadows with distance.
##  4. Off-screen particles        : local emitters stop when far away or behind the camera.
##  5. Mesh LOD bias               : viewport mesh_lod_threshold by GPU class.
##  6. Dynamic resolution (FSR)    : only when frame time is over budget; returns to 100% when there is headroom.
## Opt out on any node: node.set_meta("cull_skip", true)   (a parent is enough for lights/particles)
## Tuning: SmartCull.quality_override = "low" | "high" | "" (auto: integrated GPU = low)

var enabled: bool = true
var quality_override: String = ""
var dynamic_res: bool = true
var target_fps: float = 60.0

const PROFILE := {
	"low": {"mult": 45.0, "min": 25.0, "cap": 320.0, "shadow_min": 1.2, "light_begin": 26.0, "light_shadow": 12.0,
		"part_far": 45.0, "lod": 2.0, "res_min": 0.6, "fade": false},
	"high": {"mult": 85.0, "min": 40.0, "cap": 520.0, "shadow_min": 0.6, "light_begin": 45.0, "light_shadow": 22.0,
		"part_far": 80.0, "lod": 1.0, "res_min": 0.75, "fade": true},
}
const BIG_SIZE := 25.0            # at or above this a mesh is never distance-culled
const OCC_MIN_Y := 5.0
const OCC_MIN_LONG := 7.0
const OCC_MIN_SHORT := 3.0
const OCC_MAX := 90.0             # bigger = skyline megamesh, not an occluder
const OCC_INSET := Vector3(0.75, 0.85, 0.75)
const OCC_WORDS := ["building", "facade", "masara", "shop_row", "block", "house", "wall", "hall"]
const OCC_LIMIT := 140
const SCAN_BUDGET := 250          # nodes processed per frame (load never hitches)

var _p: Dictionary
var _queue: Array[Node] = []
var _head: int = 0
var _occluders: Array[OccluderInstance3D] = []
var _occ_half: Dictionary = {}    # OccluderInstance3D -> Vector3 half extents (local)
var _particles: Array[GPUParticles3D] = []
var _parts_off: Dictionary = {}   # GPUParticles3D -> true while we hold it off
var _slow_t: float = 0.0
var _part_i: int = 0
var _res_scale: float = 1.0
var _ft_acc: float = 0.0
var _ft_n: int = 0
var _good_windows: int = 0
var _win_t: float = 0.0
var _count_vis: int = 0
var _count_occ: int = 0
var _count_light: int = 0


func _ready() -> void:
	process_priority = 90
	var q := quality_override
	if q == "":
		q = "low" if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU else "high"
	_p = PROFILE[q]
	var vp := get_viewport()
	vp.use_occlusion_culling = true
	vp.mesh_lod_threshold = _p["lod"]
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	vp.fsr_sharpness = 0.4
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	get_tree().node_added.connect(_on_node_added)
	_enqueue_tree(get_tree().root)


func _enqueue_tree(n: Node) -> void:
	for c in n.find_children("*", "", true, false):
		_on_node_added(c)


func _on_node_added(n: Node) -> void:
	if n is GeometryInstance3D or n is Light3D or n is GPUParticles3D:
		_queue.append(n)


func _process(delta: float) -> void:
	if not enabled:
		return
	_scan()
	_slow_t += delta
	if _slow_t >= 0.2:
		_slow_t = 0.0
		_slow_tick()
	if dynamic_res:
		_dynamic_res(delta)


# ============================================================ scan (time-sliced)

func _scan() -> void:
	var n := 0
	while _head < _queue.size() and n < SCAN_BUDGET:
		var node := _queue[_head]
		_head += 1
		n += 1
		if not is_instance_valid(node) or not node.is_inside_tree() or node.has_meta("cull_skip"):
			continue
		if node is Light3D:
			_do_light(node as Light3D)
		elif node is GPUParticles3D:
			_do_particles(node as GPUParticles3D)
		elif node is MeshInstance3D:
			_do_mesh(node as MeshInstance3D)
		elif node is MultiMeshInstance3D:
			pass   # builders (world_gen) already set a range for these
	if _head >= _queue.size() and _head > 0:
		_queue.clear()
		_head = 0
		print("[SmartCull] meshes=%d occluders=%d lights=%d res=%.2f" % [_count_vis, _count_occ, _count_light, _res_scale])


func _is_actor(n: Node) -> bool:
	var p := n.get_parent()
	var d := 0
	while p != null and d < 8:
		if p is CharacterBody3D or p is RigidBody3D or p is VehicleBody3D or p.has_meta("cull_skip"):
			return true
		p = p.get_parent()
		d += 1
	return false


func _do_mesh(mi: MeshInstance3D) -> void:
	if mi.mesh == null or mi.skin != null or mi.visibility_range_end > 0.0 or _is_actor(mi):
		return
	var box := mi.get_aabb()
	var sc := mi.global_transform.basis.get_scale().abs()
	var sz := Vector3(box.size.x * sc.x, box.size.y * sc.y, box.size.z * sc.z)
	var longest := maxf(sz.x, maxf(sz.y, sz.z))
	# occluder first (big buildings); they are never distance-culled
	if _occluders.size() < OCC_LIMIT and _is_occluder(mi, sz):
		_add_occluder(mi, box, sz)
	if longest >= BIG_SIZE:
		return
	var end := clampf(longest * float(_p["mult"]), float(_p["min"]), float(_p["cap"]))
	mi.visibility_range_end = end
	mi.visibility_range_end_margin = end * 0.08
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if _p["fade"] \
		else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	if longest < float(_p["shadow_min"]) and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_count_vis += 1


func _is_occluder(mi: MeshInstance3D, sz: Vector3) -> bool:
	var lng := maxf(sz.x, sz.z)
	var sht := minf(sz.x, sz.z)
	if sz.y < OCC_MIN_Y or lng < OCC_MIN_LONG or sht < OCC_MIN_SHORT or maxf(lng, sz.y) > OCC_MAX:
		return false
	var nm := String(mi.name).to_lower() + "/" + String(mi.get_parent().name).to_lower()
	for w in OCC_WORDS:
		if nm.contains(w):
			return true
	return false


func _add_occluder(mi: MeshInstance3D, box: AABB, _sz: Vector3) -> void:
	for c in mi.get_children():
		if c is OccluderInstance3D:
			return
	var bo := BoxOccluder3D.new()
	bo.size = box.size * OCC_INSET
	var oi := OccluderInstance3D.new()
	oi.name = "AutoOccluder"
	oi.occluder = bo
	mi.add_child(oi)
	oi.position = box.get_center()
	_occluders.append(oi)
	_occ_half[oi] = box.size * 0.5
	_count_occ += 1


func _do_light(l: Light3D) -> void:
	if l is DirectionalLight3D or l.distance_fade_enabled:
		return
	l.distance_fade_enabled = true
	l.distance_fade_begin = float(_p["light_begin"])
	l.distance_fade_shadow = float(_p["light_shadow"])
	l.distance_fade_length = 12.0
	_count_light += 1


func _do_particles(g: GPUParticles3D) -> void:
	if g.one_shot or g.top_level:
		return
	_particles.append(g)


# ============================================================ slow tick (0.2s)

func _slow_tick() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	# occluders off while the camera is inside / hugging the building
	var i := _occluders.size() - 1
	while i >= 0:
		var oi := _occluders[i]
		if not is_instance_valid(oi):
			_occluders.remove_at(i)
		elif oi.is_inside_tree():
			var half: Vector3 = _occ_half[oi]
			var lp := oi.get_parent_node_3d().to_local(cp)
			var c := oi.position
			var inside := absf(lp.x - c.x) < half.x * 1.25 and absf(lp.y - c.y) < half.y * 1.25 \
				and absf(lp.z - c.z) < half.z * 1.25
			oi.visible = not inside
		i -= 1
	# particles: round-robin, 24 per tick
	var fwd := -cam.global_transform.basis.z
	var far_d: float = _p["part_far"]
	var total := _particles.size()
	var n := mini(24, total)
	for k in range(n):
		_part_i = (_part_i + 1) % total
		var g := _particles[_part_i]
		if not is_instance_valid(g):
			_particles.remove_at(_part_i)
			_part_i = 0
			break
		if g.has_meta("cull_skip") or not g.is_inside_tree():
			continue
		var off := g.global_position - cp
		var d := off.length()
		var hide := d > far_d or (d > 18.0 and fwd.dot(off / d) < -0.35)
		if hide and not _parts_off.has(g) and g.emitting:
			g.emitting = false
			_parts_off[g] = true
		elif not hide and _parts_off.has(g):
			g.emitting = true
			_parts_off.erase(g)


# ============================================================ dynamic resolution

func _dynamic_res(delta: float) -> void:
	if delta > 0.25:
		return   # level-load hitch, not a real frame time
	var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	# vsync pins delta to the refresh rate, so GPU render time is the real load signal (delta = fallback)
	_ft_acc += gpu_ms / 1000.0 if gpu_ms > 0.0 else delta
	_ft_n += 1
	_win_t += delta
	if _win_t < 0.6:
		return
	var avg := _ft_acc / float(_ft_n)
	_ft_acc = 0.0
	_ft_n = 0
	_win_t = 0.0
	var budget := 1.0 / target_fps
	var vp := get_viewport()
	if avg > budget * 1.18 and _res_scale > float(_p["res_min"]):
		_res_scale = maxf(float(_p["res_min"]), _res_scale - 0.06)
		_good_windows = 0
	elif avg < budget * 0.82 and _res_scale < 1.0:
		_good_windows += 1
		if _good_windows >= 4:   # 2.4s of headroom before going back up
			_res_scale = minf(1.0, _res_scale + 0.04)
			_good_windows = 0
	else:
		_good_windows = 0
	if not is_equal_approx(vp.scaling_3d_scale, _res_scale):
		vp.scaling_3d_scale = _res_scale
