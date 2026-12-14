extends Node3D
# Endless procedural world: road, landscape, bridges, tunnels, squares, biomes and props.

const U := preload("res://scripts/vehicle/util.gd")
const R := preload("res://scripts/vehicle/road.gd")
const Geo := preload("res://scripts/vehicle/geo.gd")
const TrafficS := preload("res://scripts/vehicle/traffic.gd")
const L := 84.0          # chunk length (multiple of 12 so dashes line up)
const STEP := 4.0
const AHEAD := 7
const BEHIND := 2
const LANE := 1.75
const COLS := [-600.0, -450.0, -340.0, -260.0, -205.0, -165.0, -135.0, -112.0, -93.0, -77.0, -64.0,
	-53.0, -44.0, -36.0, -30.0, -25.0, -20.5, -17.0, -14.0, -11.0, -8.5, -6.0, 0.0,
	6.0, 8.5, 11.0, 14.0, 17.0, 20.5, 25.0, 30.0, 36.0, 44.0, 53.0, 64.0, 77.0, 93.0, 112.0,
	135.0, 165.0, 205.0, 260.0, 340.0, 450.0, 600.0]
const SHOPS := ["قهوة", "صيدلية", "كشري", "مطعم", "فندق", "سينما", "بنك", "عصائر", "مخبز"]

var target: Node3D
var chunks := {}
var pending: Array = []
var rng := RandomNumberGenerator.new()
var traffic: TrafficS
var bmodels: Array = []
var signals: Array = []          # traffic lights
var lamps_on := false
var clock := 0.0

var road_mat: ShaderMaterial
var terrain_mat: ShaderMaterial
var facade_mat: ShaderMaterial
var window_mat: ShaderMaterial
var tunnel_mat: ShaderMaterial
var water: MeshInstance3D
var lamp_mat: StandardMaterial3D
var pole_mat: StandardMaterial3D
var concrete_mat: StandardMaterial3D
var rail_mat: StandardMaterial3D
var trunk_mat: StandardMaterial3D
var rock_mat: StandardMaterial3D
var walk_mat: StandardMaterial3D
var sign_mat: StandardMaterial3D
var red_mat: StandardMaterial3D
var steel_red: StandardMaterial3D
var leaf_mats: Array[ShaderMaterial] = []
var pine_mat: ShaderMaterial
var palm_mat: ShaderMaterial
var cactus_mat: ShaderMaterial
var grass_mats := {}
var meshes := {}
var heights := PackedFloat32Array()   # terrain grid of the chunk being decorated
var ring: Node3D
var ring_mats: Array[ShaderMaterial] = []
var rotors: Array = []
var flower_mat: StandardMaterial3D
var nature := {}

const GROUND_SETS := [
	"grass_ground/grass_ground",
	"forest_ground_04/forest_ground_04",
	"dirt_floor/dirt_floor",
	"coast_sand_01/coast_sand_01",
	"dry_ground_01/dry_ground_01",
	"gravel_ground_01/gravel_ground_01",
]

const NATURE_SPECS := {
	"grass": ["res://assets/models/nature/plants/grass_bermuda_01/grass_bermuda_01.glb", 0.36, 0.05, 4],
	"fern": ["res://assets/models/nature/plants/fern_02/fern_02.glb", 0.65, 0.05, 4],
	"shrub_sm": ["res://assets/models/nature/plants/shrub_03/shrub_03.glb", 0.85, 0.05, 4],
	"shrub_md": ["res://assets/models/nature/plants/shrub_02/shrub_02.glb", 1.5, 0.05, 4],
	"shrub_lg": ["res://assets/models/nature/plants/shrub_01/shrub_01.glb", 1.1, 0.05, 1],
	"roots": ["res://assets/models/nature/plants/root_cluster_01/root_cluster_01.glb", 1.4, 0.10, 1],
	"stump": ["res://assets/models/nature/props/tree_stump_01/tree_stump_01.glb", 0.85, 0.15, 1],
	"dead_log": ["res://assets/models/nature/props/dead_tree_trunk/dead_tree_trunk.glb", 0.55, 0.10, 1],
	"branches": ["res://assets/models/nature/props/dry_branches_medium_01/dry_branches_medium_01.glb", 0.28, 0.05, 3],
	"boulder": ["res://assets/models/nature/rocks/boulder_01/boulder_01.glb", 1.3, 0.15, 1],
	"rock_sm": ["res://assets/models/nature/rocks/rock_07/rock_07.glb", 0.55, 0.12, 1],
	"rock_face": ["res://assets/models/nature/rocks/rock_face_01/rock_face_01.glb", 4.2, 0.18, 1],
	"rock_moss": ["res://assets/models/nature/rocks/rock_moss_set_01/rock_moss_set_01.glb", 1.1, 0.15, 4],
	"stone": ["res://assets/models/nature/rocks/stone_01/stone_01.glb", 0.35, 0.12, 1],
	"quiver_1": ["res://assets/models/nature/trees/quiver_tree_01/quiver_tree_01.glb", 4.8, 0.05, 1],
	"quiver_2": ["res://assets/models/nature/trees/quiver_tree_02/quiver_tree_02.glb", 3.8, 0.05, 1],
}

func _shader(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m

func _leaf(color: Color, sway: float) -> ShaderMaterial:
	var m := _shader("res://shaders/vehicle/foliage.gdshader")
	m.set_shader_parameter("base_color", color)
	m.set_shader_parameter("sway", sway)
	return m

func _ready() -> void:
	road_mat = _shader("res://shaders/vehicle/road.gdshader")
	terrain_mat = _shader("res://shaders/vehicle/terrain.gdshader")
	facade_mat = _shader("res://shaders/vehicle/facade.gdshader")
	window_mat = _shader("res://shaders/vehicle/windows_overlay.gdshader")
	tunnel_mat = _shader("res://shaders/vehicle/tunnel.gdshader")
	lamp_mat = Geo.glow(Color(1.0, 0.82, 0.5), 0.0)
	pole_mat = Geo.mat(Color(0.25, 0.26, 0.28), 0.45, 0.6)
	concrete_mat = Geo.mat(Color(0.32, 0.31, 0.29), 0.85)
	concrete_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rail_mat = Geo.mat(Color(0.62, 0.64, 0.68), 0.3, 0.85)
	trunk_mat = Geo.mat(Color(0.2, 0.13, 0.07), 1.0)
	rock_mat = Geo.mat(Color(0.34, 0.28, 0.22), 0.92)
	rock_mat.albedo_texture = _noise_tex(0.02, false, FastNoiseLite.TYPE_CELLULAR, 0.45)
	rock_mat.normal_enabled = true
	rock_mat.normal_texture = _noise_tex(0.02, true, FastNoiseLite.TYPE_CELLULAR)
	rock_mat.uv1_triplanar = true
	rock_mat.uv1_scale = Vector3.ONE * 0.35
	flower_mat = Geo.mat(Color.WHITE, 0.7)
	flower_mat.vertex_color_use_as_albedo = true
	flower_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	terrain_mat.set_shader_parameter("tex_fine", _noise_tex(0.012, false, FastNoiseLite.TYPE_SIMPLEX_SMOOTH))
	terrain_mat.set_shader_parameter("tex_cell", _noise_tex(0.035, false, FastNoiseLite.TYPE_CELLULAR))
	terrain_mat.set_shader_parameter("nrm_fine", _noise_tex(0.025, true, FastNoiseLite.TYPE_SIMPLEX_SMOOTH))
	terrain_mat.set_shader_parameter("nrm_cell", _noise_tex(0.03, true, FastNoiseLite.TYPE_CELLULAR))
	_setup_ground_textures()
	_load_nature()
	walk_mat = Geo.mat(Color(0.3, 0.29, 0.27), 0.75)
	sign_mat = Geo.mat(Color(0.02, 0.12, 0.4), 0.4)
	red_mat = Geo.glow(Color(1.0, 0.05, 0.02), 2.5)
	steel_red = Geo.mat(Color(0.55, 0.06, 0.03), 0.4, 0.5)
	for c in [Color(0.09, 0.22, 0.05), Color(0.16, 0.3, 0.06), Color(0.28, 0.32, 0.06)]:
		leaf_mats.append(_leaf(c, 0.07))
	pine_mat = _leaf(Color(0.035, 0.12, 0.06), 0.03)
	palm_mat = _leaf(Color(0.11, 0.3, 0.07), 0.04)
	cactus_mat = _leaf(Color(0.12, 0.25, 0.1), 0.0)
	grass_mats[R.CITY] = _leaf(Color(0.14, 0.28, 0.05), 0.35)
	grass_mats[R.MOUNTAIN] = _leaf(Color(0.13, 0.25, 0.05), 0.35)
	grass_mats[R.COAST] = _leaf(Color(0.3, 0.33, 0.08), 0.35)
	grass_mats[R.DESERT] = _leaf(Color(0.42, 0.3, 0.1), 0.35)
	meshes = {"pine": Geo.pine(), "crown": Geo.crown(), "trunk": Geo.trunk(), "palm_trunk": Geo.trunk(6.0),
		"fronds": Geo.fronds(), "cactus": Geo.cactus(), "rock": Geo.rock(), "grass": Geo.grass(),
		"bush": Geo.bush(), "dead": Geo.dead_tree(), "flower": Geo.flower()}
	for p in U.BUILDING_PATHS:
		if not ResourceLoader.exists(p):
			continue
		var sc := load(p) as PackedScene
		var inst := sc.instantiate() as Node3D
		var bb := U.calc_aabb(inst)
		inst.free()
		bmodels.append({"scene": sc, "aabb": bb})
	# sea / river
	water = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3000, 3000)
	water.mesh = pm
	water.material_override = _shader("res://shaders/vehicle/water.gdshader")
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	_make_horizon()

func _setup_ground_textures() -> void:
	var diff_imgs: Array[Image] = []
	var nrm_imgs: Array[Image] = []
	var arm_imgs: Array[Image] = []
	for s in GROUND_SETS:
		var dp := "res://assets/textures/nature/ground/%s_diff_2k.jpg" % s
		var np := "res://assets/textures/nature/ground/%s_nor_gl_2k.jpg" % s
		var ap := "res://assets/textures/nature/ground/%s_arm_2k.jpg" % s
		if not ResourceLoader.exists(dp) or not ResourceLoader.exists(np) or not ResourceLoader.exists(ap):
			return
		var di := _prep_ground_img(load(dp) as Texture2D)
		var ni := _prep_ground_img(load(np) as Texture2D)
		var ai := _prep_ground_img(load(ap) as Texture2D)
		if di == null or ni == null or ai == null:
			return
		diff_imgs.append(di)
		nrm_imgs.append(ni)
		arm_imgs.append(ai)
	var td := Texture2DArray.new()
	td.create_from_images(diff_imgs)
	var tn := Texture2DArray.new()
	tn.create_from_images(nrm_imgs)
	var ta := Texture2DArray.new()
	ta.create_from_images(arm_imgs)
	terrain_mat.set_shader_parameter("ground_diff", td)
	terrain_mat.set_shader_parameter("ground_nrm", tn)
	terrain_mat.set_shader_parameter("ground_arm", ta)
	terrain_mat.set_shader_parameter("use_ground_tex", 1.0)

func _prep_ground_img(tex: Texture2D) -> Image:
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null:
		return null
	if img.is_compressed():
		img.decompress()
	img.resize(512, 512, Image.INTERPOLATE_BILINEAR)
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	return img

func _load_nature() -> void:
	for k in NATURE_SPECS.keys():
		var spec: Array = NATURE_SPECS[k]
		nature[k] = _extract_variants(spec[0], float(spec[1]), float(spec[2]), int(spec[3]))

func _extract_variants(path: String, target_h: float, sink: float, max_v: int) -> Array:
	if not ResourceLoader.exists(path):
		return []
	var sc := load(path) as PackedScene
	if sc == null:
		return []
	var inst := sc.instantiate()
	var list: Array = []
	_collect_meshes(inst, list)
	inst.free()
	if list.is_empty():
		return []
	var out: Array = []
	var step := maxi(1, list.size() / maxi(1, max_v))
	for i in range(0, list.size(), step):
		if out.size() >= max_v:
			break
		var m: Mesh = list[i]
		var bb := m.get_aabb()
		var h := maxf(bb.size.y, 0.01)
		var sc_f := target_h / h
		var y_off := -bb.position.y * sc_f - sink * target_h
		out.append({"mesh": m, "scale": sc_f, "y_off": y_off})
	return out

func _collect_meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			out.append(mi.mesh)
	for c in n.get_children():
		_collect_meshes(c, out)

func _noise_tex(freq: float, normal: bool, type: FastNoiseLite.NoiseType, floor_value := 0.0) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = type
	n.frequency = freq
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.generate_mipmaps = true
	t.as_normal_map = normal
	t.bump_strength = 6.0
	if floor_value > 0.0:
		var g := Gradient.new()
		g.set_color(0, Color(floor_value, floor_value, floor_value))
		g.set_color(1, Color.WHITE)
		t.color_ramp = g
	t.noise = n
	return t

# two rings of far mountains that travel with the car
func _make_horizon() -> void:
	ring = Node3D.new()
	add_child(ring)
	var n := FastNoiseLite.new()
	n.seed = 99
	n.frequency = 0.9
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	for layer in range(2):
		var radius := 1350.0 + layer * 450.0
		var tall := 170.0 + layer * 150.0
		var st := Geo.begin()
		var seg := 180
		for k in range(seg):
			var pts: Array[Vector3] = []
			var hs: Array[float] = []
			for j in [k, k + 1]:
				var a: float = TAU * (int(j) % seg) / seg
				var h := tall * clampf(n.get_noise_3d(cos(a) * 3.0, sin(a) * 3.0, layer * 7.0) * 0.6 + 0.5, 0.08, 1.0)
				pts.append(Vector3(cos(a) * radius, 0, sin(a) * radius))
				hs.append(h)
			var down := Vector3(0, -90.0, 0)
			var up0 := Vector3(0, hs[0], 0)
			var up1 := Vector3(0, hs[1], 0)
			Geo.quad(st, pts[0] + down, pts[1] + down, pts[1] + up1, pts[0] + up0, -pts[0].normalized(),
				Vector2(k, 0), Vector2(k + 1, 0), Vector2(k + 1, 1), Vector2(k, 1))
		var m := _shader("res://shaders/vehicle/backdrop.gdshader")
		m.set_shader_parameter("depth_mix", 0.45 + layer * 0.3)
		ring_mats.append(m)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.add_child(mi)

func set_horizon(haze: Color, fog: float, night: float) -> void:
	var w := R.biome_weights(-target.position.z)
	var rock := Color(0.13, 0.17, 0.2) * w[R.CITY] + Color(0.1, 0.16, 0.2) * w[R.MOUNTAIN] \
		+ Color(0.09, 0.2, 0.26) * w[R.COAST] + Color(0.38, 0.17, 0.1) * w[R.DESERT]
	rock = rock * lerpf(1.0, 0.12, night)
	rock.a = 1.0
	for m in ring_mats:
		m.set_shader_parameter("haze", haze)
		m.set_shader_parameter("rock", rock)
		m.set_shader_parameter("fog_amount", clampf(fog * 70.0, 0.0, 1.0))
		m.set_shader_parameter("snow", w[R.MOUNTAIN] * lerpf(1.0, 0.25, night))
	ring.scale.y = 0.45 * w[R.CITY] + 1.25 * w[R.MOUNTAIN] + 0.4 * w[R.COAST] + 0.6 * w[R.DESERT]
func setup(t: Node3D) -> void:
	target = t
	traffic = TrafficS.new()
	add_child(traffic)
	rebuild()
	traffic.setup(t, self)

func rebuild() -> void:
	for k in chunks.keys():
		(chunks[k] as Node3D).queue_free()
	chunks.clear()
	pending.clear()
	signals.clear()
	rotors.clear()
	_update_chunks(100)
	while pending.size() > 0:
		_run_stage()
	if traffic != null and traffic.target != null:
		traffic.reset()

func _process(d: float) -> void:
	if target == null:
		return
	clock += d
	_update_chunks(1)
	if pending.size() > 0:
		_run_stage()
	water.position = Vector3(target.position.x, R.SEA_Y, target.position.z)
	var ps := -target.position.z
	var w := R.biome_weights(ps)
	water.visible = w[R.COAST] > 0.01 or w[R.MOUNTAIN] > 0.01 or R.on_bridge(ps + 400.0) or R.on_bridge(ps)
	ring.position = Vector3(target.position.x, R.road_y(target.position.z) - 12.0, target.position.z)
	for i in range(rotors.size() - 1, -1, -1):
		var rt: Dictionary = rotors[i]
		if not is_instance_valid(rt["node"]):
			rotors.remove_at(i)
			continue
		(rt["node"] as Node3D).rotate_object_local(rt["axis"], d * float(rt["speed"]))
	_update_signals()

func set_night(night: float) -> void:
	lamp_mat.emission_energy_multiplier = night * 7.0
	var on := night > 0.15
	if on != lamps_on:
		lamps_on = on
		get_tree().set_group("lamp_lights", "visible", on)

func flip_traffic() -> void:
	traffic.flip()

func set_traffic(on: bool) -> void:
	traffic.set_enabled(on)

func _update_signals() -> void:
	for i in range(signals.size() - 1, -1, -1):
		var sg: Dictionary = signals[i]
		if not is_instance_valid(sg["node"]):
			signals.remove_at(i)
			continue
		var state: int = R.light_state(sg["s"], clock)
		for k in range(3):
			var on := (k == 0 and state == 2) or (k == 1 and state == 1) or (k == 2 and state == 0)
			(sg["mats"][k] as StandardMaterial3D).emission_energy_multiplier = 5.0 if on else 0.05

# ---------------------------------------------------------------- chunks
func _update_chunks(max_build: int) -> void:
	var cur := floori(-target.position.z / L)
	if R.linked:
		cur = maxi(cur, 0)
	var built := 0
	for d in range(0, AHEAD + 1):
		for i in ([cur] if d == 0 else ([cur + d, cur - d] if d <= BEHIND else [cur + d])):
			if R.linked and i < 0:
				continue   # nothing behind the junction: that is the station
			if not chunks.has(i) and built < max_build:
				chunks[i] = _build_chunk(i)
				built += 1
	for k in chunks.keys():
		if k - cur > AHEAD + 1 or cur - k > BEHIND + 1:
			(chunks[k] as Node3D).queue_free()
			chunks.erase(k)

func _build_chunk(i: int) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	_build_road(root, i * L)
	_build_terrain(root, i * L)
	for stage in range(3):
		pending.append([i, stage])
	return root

func _run_stage() -> void:
	var p: Array = pending.pop_front()
	var i: int = p[0]
	if not chunks.has(i):
		return
	var root: Node3D = chunks[i]
	var s0 := i * L
	rng.seed = hash(i) * 7 + int(p[1]) + 1337
	match p[1]:
		0:
			_vegetation(root, s0)
		1:
			if R.biome_at(s0 + L * 0.5) == R.CITY:
				_city(root, s0)
			else:
				_countryside(root, s0)
		2:
			_structures(root, s0)

func _mesh(root: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi

func _box(root: Node3D, size: Vector3, mat: Material, xf: Transform3D, shadow := true) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := _mesh(root, bm, mat, Vector3.ZERO, shadow)
	mi.transform = xf
	return mi

# a transform sitting on the road at s, following its curve and slope
func _frame(s: float, u: float, y: float) -> Transform3D:
	var z := -s
	var slope := (R.road_y(z - 1.0) - R.road_y(z + 1.0)) * 0.5
	var b := Basis(Vector3.UP, R.road_yaw(z)) * Basis(Vector3.RIGHT, atan(slope))
	return Transform3D(b, R.point(s, u, y))

func _build_road(root: Node3D, s0: float) -> void:
	var st := Geo.begin()
	var n := int(L / STEP)
	for k in range(n):
		var sa := s0 + k * STEP
		var sb := sa + STEP
		var cols := 6
		for c in range(cols):
			var fa := float(c) / cols * 2.0 - 1.0
			var fb := float(c + 1) / cols * 2.0 - 1.0
			var pts := [[sa, fa], [sb, fa], [sb, fb], [sa, fb]]
			for idx in [0, 1, 3, 3, 1, 2]:
				var s: float = pts[idx][0]
				var u: float = pts[idx][1] * R.half_w(s)
				st.set_normal(Vector3.UP)
				st.set_tangent(Plane(1, 0, 0, 1))
				st.set_uv(Vector2(u, s))
				st.set_uv2(Vector2(R.plaza_push(s), clampf(R.plaza_ds(s), -999.0, 999.0)))
				st.add_vertex(R.point(s, u, 0.01))
	_mesh(root, st.commit(), road_mat, Vector3.ZERO, false)

func _build_terrain(root: Node3D, s0: float) -> void:
	var rows := int(L / STEP) + 1
	var cols := COLS.size()
	var grid: Array = []       # rows -1 .. rows, for seamless normals
	for k in range(-1, rows + 1):
		var s := s0 + k * STEP
		var rx := R.road_x(-s)
		var line := PackedVector3Array()
		for u in COLS:
			line.append(Vector3(rx + u, R.terrain_y(s, u), -s))
		grid.append(line)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var hs := PackedFloat32Array()
	var tall := false
	for k in range(rows):
		var line: PackedVector3Array = grid[k + 1]
		var prev: PackedVector3Array = grid[k]
		var next: PackedVector3Array = grid[k + 2]
		var w := R.biome_weights(s0 + k * STEP)
		var col := Color(w[0], w[1], w[2], w[3])
		for c in range(cols):
			var p := line[c]
			var dx := line[mini(c + 1, cols - 1)] - line[maxi(c - 1, 0)]
			var dz := next[c] - prev[c]
			verts.append(p)
			normals.append(dx.cross(dz).normalized())
			colors.append(col)
			hs.append(p.y)
			if p.y - R.road_y(p.z) > 6.0:
				tall = true
	var indices := PackedInt32Array()
	for k in range(rows - 1):
		var sa := s0 + k * STEP
		var mouth := R.in_tunnel(sa) != R.in_tunnel(sa + STEP)
		for c in range(cols - 1):
			# leave the tunnel mouths open (the portal wall covers the gap)
			if mouth and COLS[c] >= -11.0 and COLS[c + 1] <= 11.0:
				continue
			var a := k * cols + c
			var b := a + cols
			indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	root.set_meta("heights", hs)
	var mi := _mesh(root, mesh, terrain_mat, Vector3.ZERO, tall)
	if tall:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED

# height of the built terrain mesh, so props sit exactly on it
func _surface(s0: float, s: float, u: float) -> float:
	var cols := COLS.size()
	var rows := heights.size() / cols
	var fk := clampf((s - s0) / STEP, 0.0, rows - 1.001)
	var k := int(fk)
	var tk := fk - k
	var c := 0
	while c < cols - 2 and u >= COLS[c + 1]:
		c += 1
	var tc := clampf((u - float(COLS[c])) / (float(COLS[c + 1]) - float(COLS[c])), 0.0, 1.0)
	var i := k * cols + c
	return lerpf(lerpf(heights[i], heights[i + 1], tc), lerpf(heights[i + cols], heights[i + cols + 1], tc), tk)

# ---------------------------------------------------------------- vegetation
func _multi(root: Node3D, mesh: Mesh, mat: Material, xforms: Array, range_end := 0.0, shadow := true) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	if mat != null:
		mi.material_override = mat
	if range_end > 0.0:
		mi.visibility_range_end = range_end
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

func _has_nature(key: String) -> bool:
	return nature.has(key) and not (nature[key] as Array).is_empty()

func _scatter_nature(root: Node3D, key: String, spots: Array, smin: float, smax: float,
		range_end := 0.0, shadow := true, squash := 1.0, tilt := 0.0) -> void:
	var variants: Array = nature.get(key, [])
	if variants.is_empty() or spots.is_empty():
		return
	var buckets: Array = []
	for _i in range(variants.size()):
		buckets.append([])
	for pos in spots:
		var vi := rng.randi() % variants.size()
		var v: Dictionary = variants[vi]
		var mult := rng.randf_range(smin, smax)
		var sc := float(v["scale"]) * mult
		var p: Vector3 = (pos as Vector3) + Vector3(0, float(v["y_off"]) * mult, 0)
		var b := Basis(Vector3.UP, rng.randf() * TAU)
		if tilt > 0.0:
			b = b * Basis(Vector3.RIGHT, rng.randf_range(-tilt, tilt)) * Basis(Vector3.FORWARD, rng.randf_range(-tilt, tilt))
		b = b.scaled(Vector3(sc, sc * squash, sc))
		buckets[vi].append(Transform3D(b, p))
	for vi in range(variants.size()):
		var v: Dictionary = variants[vi]
		_multi(root, v["mesh"] as Mesh, null, buckets[vi], range_end, shadow)

func _spot(s0: float, dmin: float, dmax: float, side := 0.0, max_slope := 0.8) -> Dictionary:
	var s := s0 + rng.randf() * L
	if side == 0.0:
		side = -1.0 if rng.randf() < 0.5 else 1.0
	var u := side * (R.half_w(s) + dmin + pow(rng.randf(), 1.4) * (dmax - dmin))
	var y := _surface(s0, s, u)
	var slope := absf(_surface(s0, s, u + 2.0) - _surface(s0, s, u - 2.0)) / 4.0
	return {"s": s, "u": u, "pos": Vector3(R.road_x(-s) + u, y, -s),
		"ok": not R.on_bridge(s) and not R.in_tunnel(s) and y > R.SEA_Y + 1.2 and slope < max_slope}

func _xf(pos: Vector3, scale: float, squash := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(scale, scale * squash, scale)), pos)

func _collider(root: Node3D, pos: Vector3, radius: float, h := 4.0) -> void:
	var body := StaticBody3D.new()
	body.position = pos + Vector3(0, h * 0.5, 0)
	var cs := CollisionShape3D.new()
	var shp := CylinderShape3D.new()
	shp.radius = radius
	shp.height = h
	cs.shape = shp
	body.add_child(cs)
	root.add_child(body)

func _vegetation(root: Node3D, s0: float) -> void:
	var biome := R.biome_at(s0 + L * 0.5)
	heights = root.get_meta("heights")
	_scatter(root, s0, biome)
	if _has_nature("grass"):
		var g_spots: Array = []
		var g_count: int = [110, 560, 320, 80][biome]
		for k in range(g_count):
			var sp := _spot(s0, 0.6 if biome != R.CITY else 2.8, 22.0 if biome != R.CITY else 6.0)
			if sp["ok"]:
				g_spots.append(sp["pos"])
		_scatter_nature(root, "grass", g_spots, 0.75, 1.45, 95.0, false)
	else:
		var grass: Array = []
		var count: int = [160, 1300, 700, 160][biome]
		for k in range(count):
			var sp := _spot(s0, 0.6 if biome != R.CITY else 2.8, 20.0 if biome != R.CITY else 6.0)
			if sp["ok"]:
				grass.append(_xf(sp["pos"], rng.randf_range(0.7, 1.5)))
		_multi(root, meshes["grass"], grass_mats[biome], grass, 110.0, false)

	if biome == R.MOUNTAIN or biome == R.COAST:
		if _has_nature("fern"):
			var f_spots: Array = []
			for k in range(70 if biome == R.MOUNTAIN else 40):
				var sp := _spot(s0, 1.4, 28.0)
				if sp["ok"]:
					f_spots.append(sp["pos"])
			_scatter_nature(root, "fern", f_spots, 0.75, 1.4, 115.0, false)

	if _has_nature("rock_sm") and _has_nature("rock_moss"):
		var sm_spots: Array = []
		var moss_spots: Array = []
		for k in range([0, 32, 26, 36][biome]):
			var sp := _spot(s0, 2.2, 65.0, 0.0, 2.5)
			if sp["ok"]:
				if biome == R.DESERT or rng.randf() < 0.45:
					sm_spots.append(sp["pos"])
				else:
					moss_spots.append(sp["pos"])
		_scatter_nature(root, "rock_sm" if biome == R.DESERT or not _has_nature("stone") else "stone", sm_spots, 0.7, 1.6, 140.0, false, 1.0, 0.25)
		_scatter_nature(root, "rock_moss" if biome != R.DESERT else "rock_sm", moss_spots, 0.65, 1.5, 175.0, true, 1.0, 0.2)
	else:
		var rocks: Array = []
		for k in range([0, 45, 40, 55][biome]):
			var sp := _spot(s0, 3.0, 90.0, 0.0, 2.5)
			if sp["ok"]:
				var sc := rng.randf_range(0.2, 1.1) * (2.2 if rng.randf() < 0.1 else 1.0)
				rocks.append(_xf(sp["pos"], sc))
				if sc > 0.8 and absf(sp["u"]) < 45.0:
					_collider(root, sp["pos"], sc * 0.8, 2.0)
		_multi(root, meshes["rock"], rock_mat, rocks)

	var trunks: Array = []
	match biome:
		R.CITY:
			var crowns := [[], [], []]
			for k in range(int(L / 12.0)):
				for side in [-1.0, 1.0]:
					var s := s0 + k * 12.0 + 6.0
					if absf(R.plaza_ds(s)) < 56.0 or R.on_bridge(s):
						continue
					var u: float = side * (R.half_w(s) + 2.0)
					var pos := R.point(s, u, 0.1)
					var xf := _xf(pos, rng.randf_range(0.7, 0.9))
					trunks.append(xf)
					crowns[rng.randi() % 3].append(xf)
					_collider(root, pos, 0.25)
			for k in range(3):
				_multi(root, meshes["crown"], leaf_mats[k], crowns[k])
		R.MOUNTAIN:
			var pines: Array = []
			var far_pines: Array = []
			for k in range(520):
				var sp := _spot(s0, 2.5, 190.0, 0.0, 1.1)
				if sp["ok"] and sp["pos"].y < R.road_y(sp["pos"].z) + 45.0:
					var xf := _xf(sp["pos"] - Vector3(0, 0.3, 0), rng.randf_range(0.7, 1.8))
					if absf(sp["u"]) < 45.0:
						pines.append(xf)
						trunks.append(xf.scaled_local(Vector3(1, 0.6, 1)))
					else:
						far_pines.append(xf)
			_multi(root, meshes["pine"], pine_mat, pines)
			_multi(root, meshes["pine"], pine_mat, far_pines, 0.0, false)
		R.COAST:
			var palms: Array = []
			var fronds: Array = []
			for k in range(16):
				var sp := _spot(s0, 2.0, 14.0)
				if sp["ok"]:
					var xf := _xf(sp["pos"], rng.randf_range(0.8, 1.2))
					palms.append(xf)
					fronds.append(xf)
					if sp["u"] < 0.0:
						_collider(root, sp["pos"], 0.3)
			_multi(root, meshes["palm_trunk"], trunk_mat, palms)
			_multi(root, meshes["fronds"], palm_mat, fronds)
			var pines: Array = []
			for k in range(60):
				var sp := _spot(s0, 16.0, 110.0, -1.0)
				if sp["ok"]:
					pines.append(_xf(sp["pos"], rng.randf_range(0.6, 1.3)))
			_multi(root, meshes["pine"], pine_mat, pines)
		R.DESERT:
			var cacti: Array = []
			var q1_spots: Array = []
			var q2_spots: Array = []
			for k in range(14):
				var sp := _spot(s0, 3.0, 70.0)
				if sp["ok"]:
					if _has_nature("quiver_1") and rng.randf() < 0.45:
						q1_spots.append(sp["pos"])
					elif _has_nature("quiver_2") and rng.randf() < 0.7:
						q2_spots.append(sp["pos"])
					else:
						cacti.append(_xf(sp["pos"], rng.randf_range(0.7, 1.4)))
					_collider(root, sp["pos"], 0.4)
			_multi(root, meshes["cactus"], cactus_mat, cacti)
			_scatter_nature(root, "quiver_1", q1_spots, 0.8, 1.35, 320.0, true, 1.0, 0.06)
			_scatter_nature(root, "quiver_2", q2_spots, 0.8, 1.35, 300.0, true, 1.0, 0.06)
	_multi(root, meshes["trunk"], trunk_mat, trunks)

# bushes, flowers, boulders, dead trees and big landmarks
func _scatter(root: Node3D, s0: float, biome: int) -> void:
	if _has_nature("shrub_sm") or _has_nature("shrub_md"):
		var sm_b: Array = []
		var md_b: Array = []
		var lg_b: Array = []
		for k in range([10, 65, 45, 24][biome]):
			var sp := _spot(s0, 1.6 if biome != R.CITY else 3.5, 55.0 if biome != R.CITY else 7.0)
			if sp["ok"]:
				var r := rng.randf()
				if r < 0.65 and _has_nature("shrub_sm"):
					sm_b.append(sp["pos"])
				elif r < 0.94 and _has_nature("shrub_md"):
					md_b.append(sp["pos"])
				elif _has_nature("shrub_lg"):
					lg_b.append(sp["pos"])
		_scatter_nature(root, "shrub_sm", sm_b, 0.75, 1.4, 150.0, false)
		_scatter_nature(root, "shrub_md", md_b, 0.7, 1.25, 185.0, true)
		_scatter_nature(root, "shrub_lg", lg_b.slice(0, 3), 0.75, 1.2, 145.0, false)
	else:
		var bushes: Array = []
		for k in range([14, 130, 90, 45][biome]):
			var sp := _spot(s0, 1.6 if biome != R.CITY else 3.5, 55.0 if biome != R.CITY else 7.0)
			if sp["ok"]:
				bushes.append(_xf(sp["pos"], rng.randf_range(0.5, 1.5), rng.randf_range(0.7, 1.1)))
		var bush_mat: Material = [leaf_mats[0], leaf_mats[1], leaf_mats[2], grass_mats[R.DESERT]][biome]
		_multi(root, meshes["bush"], bush_mat, bushes, 180.0, false)

	if biome == R.MOUNTAIN or biome == R.COAST:
		var xforms: Array = []
		var cols: Array = []
		var palette := [Color(1.0, 0.85, 0.1), Color(0.9, 0.15, 0.1), Color(0.6, 0.3, 0.9), Color(0.95, 0.95, 0.9)]
		for patch in range(7):
			var centre := _spot(s0, 1.5, 22.0)
			var tint: Color = palette[rng.randi() % palette.size()]
			for k in range(35):
				var s: float = centre["s"] + rng.randf_range(-3.0, 3.0)
				var u: float = centre["u"] + rng.randf_range(-3.0, 3.0)
				var y := _surface(s0, s, u)
				if centre["ok"] and absf(u) > R.half_w(s) + 1.0 and y > R.SEA_Y + 2.0:
					xforms.append(_xf(Vector3(R.road_x(-s) + u, y, -s), rng.randf_range(0.6, 1.2)))
					cols.append(tint)
		_colored(root, meshes["flower"], flower_mat, xforms, cols, 90.0)

	# boulders and outcrops on the slopes
	if _has_nature("boulder") and _has_nature("rock_face"):
		var b_spots: Array = []
		var rf_spots: Array = []
		for k in range([0, 12, 7, 10][biome]):
			var sp := _spot(s0, 14.0, 160.0, 0.0, 4.0)
			if sp["ok"]:
				if rng.randf() < 0.38:
					rf_spots.append(sp["pos"])
				else:
					b_spots.append(sp["pos"])
		_scatter_nature(root, "boulder", b_spots, 0.9, 2.4, 300.0, true, 0.95, 0.2)
		_scatter_nature(root, "rock_face", rf_spots, 0.8, 1.6, 360.0, true, 1.0, 0.12)
	else:
		var boulders: Array = []
		for k in range([0, 14, 8, 10][biome]):
			var sp := _spot(s0, 14.0, 160.0, 0.0, 4.0)
			if sp["ok"]:
				boulders.append(_xf(sp["pos"] - Vector3(0, 1.0, 0), rng.randf_range(2.0, 6.5), rng.randf_range(0.6, 1.6)))
		_multi(root, meshes["rock"], rock_mat, boulders)

	if biome == R.MOUNTAIN:
		var st_spots: Array = []
		for k in range(4):
			var sp := _spot(s0, 3.0, 45.0)
			if sp["ok"]:
				st_spots.append(sp["pos"])
		_scatter_nature(root, "stump", st_spots, 0.8, 1.4, 180.0, true)
		var rt_spots: Array = []
		for k in range(2):
			var sp := _spot(s0, 5.0, 35.0)
			if sp["ok"]:
				rt_spots.append(sp["pos"])
		_scatter_nature(root, "roots", rt_spots, 0.8, 1.2, 135.0, false)
	if biome == R.MOUNTAIN or biome == R.DESERT:
		var log_spots: Array = []
		for k in range(3):
			var sp := _spot(s0, 4.0, 50.0)
			if sp["ok"]:
				log_spots.append(sp["pos"])
		_scatter_nature(root, "dead_log", log_spots, 0.8, 1.3, 180.0, true, 1.0, 0.08)
		var br_spots: Array = []
		for k in range(14):
			var sp := _spot(s0, 2.0, 36.0)
			if sp["ok"]:
				br_spots.append(sp["pos"])
		_scatter_nature(root, "branches", br_spots, 0.8, 1.5, 110.0, false)

	if biome == R.DESERT:
		var dead: Array = []
		for k in range(5):
			var sp := _spot(s0, 3.0, 55.0)
			if sp["ok"]:
				dead.append(_xf(sp["pos"], rng.randf_range(0.6, 1.2)))
				_collider(root, sp["pos"], 0.25)
		_multi(root, meshes["dead"], trunk_mat, dead)

	var index := int(floorf(s0 / L))
	if biome == R.DESERT and posmod(index, 2) == 0:
		for k in range(2):
			var s := s0 + 20.0 + k * 30.0
			var u := -(150.0 + k * 70.0)
			_turbine(root, Vector3(R.road_x(-s) + u, _surface(s0, s, u) - 1.0, -s))
	if biome == R.COAST:
		# sea stacks
		if _has_nature("rock_face"):
			var rf_sea: Array = []
			for k in range(3):
				var s := s0 + rng.randf() * L
				var u := rng.randf_range(65.0, 240.0)
				rf_sea.append(Vector3(R.road_x(-s) + u, R.SEA_Y - 1.5, -s))
			_scatter_nature(root, "rock_face", rf_sea, 1.6, 3.2, 420.0, true)
		else:
			var stacks: Array = []
			for k in range(3):
				var s := s0 + rng.randf() * L
				var u := rng.randf_range(65.0, 240.0)
				stacks.append(_xf(Vector3(R.road_x(-s) + u, R.SEA_Y - 1.0, -s), rng.randf_range(3.0, 9.0), rng.randf_range(1.0, 2.6)))
			_multi(root, meshes["rock"], rock_mat, stacks)
		if posmod(index, 6) == 3:
			var s := s0 + 40.0
			_lighthouse(root, Vector3(R.road_x(-s) + 75.0, R.SEA_Y, -s))

func _colored(root: Node3D, mesh: Mesh, mat: Material, xforms: Array, cols: Array, range_end: float) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, cols[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.visibility_range_end = range_end
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

func _turbine(root: Node3D, base: Vector3) -> void:
	var white := Geo.mat(Color(0.82, 0.83, 0.85), 0.4, 0.2)
	var mast := CylinderMesh.new()
	mast.top_radius = 0.8
	mast.bottom_radius = 1.6
	mast.height = 48.0
	_mesh(root, mast, white, base + Vector3(0, 24.0, 0))
	_box(root, Vector3(2.0, 2.0, 4.0), white, Transform3D(Basis(), base + Vector3(0, 48.5, 0)))
	var rotor := Node3D.new()
	rotor.position = base + Vector3(0, 48.5, 2.4)
	rotor.rotation.z = rng.randf() * TAU
	root.add_child(rotor)
	for k in range(3):
		var b := Basis(Vector3(0, 0, 1), TAU * k / 3.0)
		_box(rotor, Vector3(1.1, 21.0, 0.2), white, Transform3D(b, b * Vector3(0, 10.5, 0)))
	rotors.append({"node": rotor, "axis": Vector3(0, 0, 1), "speed": 0.9})

func _lighthouse(root: Node3D, base: Vector3) -> void:
	_multi(root, meshes["rock"], rock_mat, [Transform3D(Basis().scaled(Vector3(11.0, 8.0, 11.0)), base)])
	var white := Geo.mat(Color(0.85, 0.83, 0.78), 0.6)
	var red := Geo.mat(Color(0.6, 0.05, 0.03), 0.5)
	for k in range(5):
		var part := CylinderMesh.new()
		part.bottom_radius = 3.0 - k * 0.3
		part.top_radius = 2.7 - k * 0.3
		part.height = 5.0
		_mesh(root, part, red if k % 2 == 1 else white, base + Vector3(0, 7.0 + k * 5.0, 0))
	var bulb := SphereMesh.new()
	bulb.radius = 1.3
	bulb.height = 2.6
	_mesh(root, bulb, lamp_mat, base + Vector3(0, 30.5, 0), false)
	var beam := Node3D.new()
	beam.position = base + Vector3(0, 30.5, 0)
	root.add_child(beam)
	for k in range(2):
		var light := SpotLight3D.new()
		light.rotation.y = PI * k
		light.spot_range = 220.0
		light.spot_angle = 7.0
		light.light_energy = 14.0
		light.light_color = Color(1.0, 0.92, 0.7)
		light.light_volumetric_fog_energy = 6.0
		light.visible = lamps_on
		light.add_to_group("lamp_lights")
		beam.add_child(light)
	rotors.append({"node": beam, "axis": Vector3.UP, "speed": 0.7})

# ---------------------------------------------------------------- city
func _city(root: Node3D, s0: float) -> void:
	for side in [-1.0, 1.0]:
		# sidewalk + curb
		var st := Geo.begin()
		for k in range(int(L / STEP)):
			var sa := s0 + k * STEP
			var sb := sa + STEP
			if R.on_bridge(sa) or R.on_bridge(sb):
				continue
			var ua: float = side * R.half_w(sa)
			var ub: float = side * R.half_w(sb)
			var o: float = side * 3.0
			var i0 := R.point(sa, ua, 0.16)
			var i1 := R.point(sb, ub, 0.16)
			var o0 := R.point(sa, ua + o, 0.16)
			var o1 := R.point(sb, ub + o, 0.16)
			Geo.quad(st, i0, i1, o1, o0, Vector3.UP)
			Geo.quad(st, i0, i1, i1 - Vector3(0, 0.17, 0), i0 - Vector3(0, 0.17, 0), Vector3(-side, 0, 0))
		_mesh(root, st.commit(), walk_mat, Vector3.ZERO, false)
		# front row
		for j in range(4):
			var s := s0 + (j + 0.5) * L / 4.0 + rng.randf_range(-1.5, 1.5)
			if rng.randf() < 0.9 and not R.on_bridge(s):
				if not bmodels.is_empty() and rng.randf() < 0.45:
					_model_building(root, s, side)
				else:
					_tower(root, s, side, false)
		# skyline
		for j in range(3):
			_tower(root, s0 + (j + 0.5) * L / 3.0 + rng.randf_range(-5.0, 5.0), side, true)

func _tower(root: Node3D, s: float, side: float, far: bool) -> void:
	var w := rng.randf_range(14.0, 24.0) if far else rng.randf_range(10.0, 15.0)
	var depth := rng.randf_range(11.0, 18.0)
	var h := rng.randf_range(28.0, 80.0) if far else floorf(rng.randf_range(3.0, 9.0)) * 3.2 + 0.6
	var d := R.half_w(s) + (rng.randf_range(42.0, 60.0) if far else rng.randf_range(8.0, 10.0)) + depth * 0.5
	var u := side * d
	var base := R.terrain_y(s, u) - 1.0
	var yaw := R.road_yaw(-s)
	var pos := Vector3(R.road_x(-s) + u, base + h * 0.5, -s)
	var bm := BoxMesh.new()
	bm.size = Vector3(depth, h, w)
	var mi := _mesh(root, bm, facade_mat, pos)
	mi.rotation.y = yaw
	var hue: Color = [Color(0.55, 0.45, 0.33), Color(0.42, 0.22, 0.15), Color(0.6, 0.57, 0.5),
		Color(0.2, 0.28, 0.34), Color(0.36, 0.38, 0.36), Color(0.62, 0.42, 0.22)][rng.randi() % 6]
	mi.set_instance_shader_parameter("size", bm.size)
	mi.set_instance_shader_parameter("wall", hue)
	mi.set_instance_shader_parameter("seed", rng.randf())
	var top := pos + Vector3(0, h * 0.5, 0)
	for k in range(rng.randi_range(1, 3)):
		var o := Vector3(rng.randf_range(-0.3, 0.3) * depth, 0.6, rng.randf_range(-0.3, 0.3) * w)
		_box(root, Vector3(2.0, 1.2, 1.8), concrete_mat, Transform3D(Basis(Vector3.UP, yaw), top + o), false)
	if h > 45.0:
		_box(root, Vector3(0.15, 6.0, 0.15), pole_mat, Transform3D(Basis(), top + Vector3(0, 3.0, 0)), false)
		_box(root, Vector3(0.4, 0.4, 0.4), red_mat, Transform3D(Basis(), top + Vector3(0, 6.1, 0)), false)
	if far:
		return
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	var cs := CollisionShape3D.new()
	var shp := BoxShape3D.new()
	shp.size = bm.size
	cs.shape = shp
	body.add_child(cs)
	root.add_child(body)
	if rng.randf() < 0.45:
		var lb := Label3D.new()
		lb.text = SHOPS[rng.randi() % SHOPS.size()]
		lb.font_size = 160
		lb.pixel_size = 0.009
		lb.outline_size = 0
		var c := Color.from_hsv(rng.randf(), 0.85, 1.0)
		lb.modulate = Color(c.r * 2.2, c.g * 2.2, c.b * 2.2)
		lb.position = pos + Basis(Vector3.UP, yaw) * Vector3(-side * (depth * 0.5 + 0.15), -h * 0.5 + 5.2, 0)
		lb.rotation.y = yaw - side * PI * 0.5
		root.add_child(lb)

func _model_building(root: Node3D, s: float, side: float) -> void:
	var bm: Dictionary = bmodels[rng.randi() % bmodels.size()]
	var raw: AABB = bm["aabb"]
	var foot := maxf(raw.size.x, raw.size.z)
	var sc := rng.randf_range(13.0, 17.0) / foot
	var hs := rng.randf_range(1.0, 1.5)
	var u := side * (R.half_w(s) + 8.0 + foot * sc * 0.5)
	var b := Node3D.new()
	b.position = Vector3(R.road_x(-s) + u, R.terrain_y(s, u), -s)
	b.rotation.y = R.road_yaw(-s) - side * PI * 0.5
	var m := (bm["scene"] as PackedScene).instantiate() as Node3D
	m.scale = Vector3(sc, sc * hs, sc)
	m.position.y = -raw.position.y * sc * hs
	_overlay(m)
	b.add_child(m)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shp := BoxShape3D.new()
	var sc3 := Vector3(sc, sc * hs, sc)
	shp.size = raw.size * sc3
	cs.shape = shp
	cs.position = raw.get_center() * sc3 + Vector3(0, m.position.y, 0)
	body.add_child(cs)
	b.add_child(body)
	root.add_child(b)

func _overlay(n: Node) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_overlay = window_mat
	for c in n.get_children():
		_overlay(c)

# ---------------------------------------------------------------- countryside props
func _countryside(root: Node3D, s0: float) -> void:
	var biome := R.biome_at(s0 + L * 0.5)
	if biome == R.DESERT:
		var prev := []
		for k in range(3):
			var s := s0 + k * 42.0
			var u := -(R.HALF_W + 6.0)
			var p := R.point(s, u, 0.0)
			p.y = R.terrain_y(s, u)
			if k < 2:
				_box(root, Vector3(0.22, 9.0, 0.22), trunk_mat, Transform3D(Basis(), p + Vector3(0, 4.5, 0)))
				_box(root, Vector3(2.2, 0.14, 0.14), trunk_mat, Transform3D(Basis(Vector3.UP, R.road_yaw(-s)), p + Vector3(0, 8.6, 0)), false)
				_collider(root, p, 0.25)
			var tops := [p + Vector3(-0.95, 8.75, 0), p + Vector3(0.95, 8.75, 0)]
			if not prev.is_empty():
				for w in range(2):
					var a: Vector3 = prev[w]
					var b: Vector3 = tops[w]
					var xf := Transform3D(Basis(), (a + b) * 0.5).looking_at(b, Vector3.UP)
					_box(root, Vector3(0.03, 0.03, a.distance_to(b)), pole_mat, xf, false)
			prev = tops
	elif biome == R.MOUNTAIN:
		# chevrons on sharp bends
		for k in range(8):
			var s := s0 + k * 10.5
			var turn := R.road_dx(-s - 20.0) - R.road_dx(-s)
			if absf(turn) > 0.09 and not R.on_bridge(s) and not R.in_tunnel(s):
				var side := -1.0 if turn > 0.0 else 1.0
				var xf := _frame(s, side * (R.HALF_W + 1.4), 1.6)
				_box(root, Vector3(1.0, 1.0, 0.06), Geo.glow(Color(1.0, 0.75, 0.05), 0.35), xf, false)
				var lb := Label3D.new()
				lb.text = ">>" if turn < 0.0 else "<<"
				lb.font_size = 120
				lb.pixel_size = 0.006
				lb.modulate = Color(0.02, 0.02, 0.02)
				lb.outline_size = 0
				lb.transform = xf.translated_local(Vector3(0, 0, 0.05))
				root.add_child(lb)

# ---------------------------------------------------------------- road structures
func _structures(root: Node3D, s0: float) -> void:
	_guardrails(root, s0)
	_lamps(root, s0)
	_signs(root, s0)
	var n := int(L / STEP)
	for k in range(n):
		var s := s0 + k * STEP + STEP * 0.5
		if R.on_bridge(s):
			_bridge_piece(root, s)
	_tunnel(root, s0)
	var period := floorf(s0 / R.PERIOD)
	for pl in R.PLAZAS:
		var c: float = period * R.PERIOD + pl
		if c >= s0 and c < s0 + L:
			_plaza(root, c)

func _guardrails(root: Node3D, s0: float) -> void:
	var posts: Array = []
	var rails: Array = []
	for k in range(int(L / STEP)):
		var s := s0 + k * STEP + 2.0
		var biome := R.biome_at(s)
		if R.in_tunnel(s):
			continue
		for side in [-1.0, 1.0]:
			var need: bool = R.on_bridge(s) or biome == R.MOUNTAIN or (biome == R.COAST and side > 0.0)
			if not need:
				continue
			var u: float = side * (R.half_w(s) + 0.9)
			posts.append(_frame(s, u, 0.45))
			rails.append(_frame(s, u - side * 0.08, 0.75))
	var pm := BoxMesh.new()
	pm.size = Vector3(0.12, 0.9, 0.12)
	_multi(root, pm, pole_mat, posts, 200.0, false)
	var rm := BoxMesh.new()
	rm.size = Vector3(0.07, 0.3, STEP + 0.12)
	_multi(root, rm, rail_mat, rails, 320.0)

func _lamps(root: Node3D, s0: float) -> void:
	for j in range(2):
		var s := s0 + 21.0 + j * 42.0
		var biome := R.biome_at(s)
		if R.in_tunnel(s) or absf(R.plaza_ds(s)) < 30.0:
			continue
		if biome != R.CITY and biome != R.COAST and not R.on_bridge(s):
			continue
		var sides := [-1.0, 1.0] if biome == R.CITY else [-1.0 if int(s / 42.0) % 2 == 0 else 1.0]
		for side in sides:
			var u: float = side * (R.half_w(s) + 1.2)
			var xf := _frame(s, u, 0.0)
			xf.basis = Basis(Vector3.UP, R.road_yaw(-s))
			_box(root, Vector3(0.16, 7.5, 0.16), pole_mat, xf.translated_local(Vector3(0, 3.75, 0)))
			_box(root, Vector3(2.0, 0.1, 0.1), pole_mat, xf.translated_local(Vector3(-side * 1.0, 7.5, 0)), false)
			_box(root, Vector3(0.8, 0.14, 0.34), lamp_mat, xf.translated_local(Vector3(-side * 2.0, 7.45, 0)), false)
			var light := OmniLight3D.new()
			light.position = xf * Vector3(-side * 2.2, 7.0, 0)
			light.light_color = Color(1.0, 0.72, 0.4)
			light.light_energy = 5.0
			light.omni_range = 19.0
			light.omni_attenuation = 1.2
			light.light_volumetric_fog_energy = 1.6
			light.distance_fade_enabled = true
			light.distance_fade_begin = 170.0
			light.distance_fade_length = 60.0
			light.visible = lamps_on
			light.add_to_group("lamp_lights")
			root.add_child(light)
			_collider(root, xf.origin, 0.15)

func _board(root: Node3D, s: float, text: String) -> void:
	var xf := _frame(s, R.half_w(s) + 2.6, 0.0)
	xf.basis = Basis(Vector3.UP, R.road_yaw(-s))
	for x in [-1.6, 1.6]:
		_box(root, Vector3(0.14, 3.4, 0.14), pole_mat, xf.translated_local(Vector3(x, 1.7, 0)))
	_box(root, Vector3(4.2, 1.5, 0.08), sign_mat, xf.translated_local(Vector3(0, 3.9, 0)))
	var lb := Label3D.new()
	lb.text = text
	lb.font_size = 110
	lb.pixel_size = 0.0075
	lb.outline_size = 0
	lb.transform = xf.translated_local(Vector3(0, 3.9, 0.06))
	root.add_child(lb)

func _signs(root: Node3D, s0: float) -> void:
	var k := ceilf((s0 - 30.0) / R.BIOME_LEN)
	var s := k * R.BIOME_LEN + 30.0
	if s >= s0 and s < s0 + L:
		_board(root, s, R.NAMES_AR[R.biome_at(s + 200.0)])
	var p := fposmod(s0, R.PERIOD)
	for mark in [[R.TUNNEL[0] - 90.0, "نفق"], [R.BRIDGES[0][0] - 70.0, "كوبري"], [R.BRIDGES[1][0] - 70.0, "كوبري"],
			[R.PLAZAS[0] - 120.0, "ميدان"], [R.PLAZAS[1] - 120.0, "ميدان"]]:
		var at: float = mark[0]
		if at >= p and at < p + L:
			_board(root, s0 - p + at, mark[1])

func _bridge_piece(root: Node3D, s: float) -> void:
	var w := R.HALF_W
	_box(root, Vector3(w * 2.0 + 2.6, 0.9, STEP + 0.15), concrete_mat, _frame(s, 0.0, -0.5))
	for side in [-1.0, 1.0]:
		_box(root, Vector3(0.5, 0.55, STEP + 0.15), concrete_mat, _frame(s, side * (w + 1.2), 0.2))
	var p := fposmod(s, R.PERIOD)
	for b in R.BRIDGES:
		if p <= b[0] or p >= b[1]:
			continue
		var t := p - float(b[0])
		if fmod(t, 40.0) < STEP:   # pillars
			var ground := R.terrain_y(s, 0.0)
			var h := R.road_y(-s) - ground
			if h > 4.0:
				for side in [-5.0, 5.0]:
					var pos := R.point(s, side, -0.9 - h * 0.5)
					_box(root, Vector3(1.6, h, 2.0), concrete_mat, Transform3D(Basis(Vector3.UP, R.road_yaw(-s)), pos))
		# arches with hangers
		var span := (float(b[1]) - float(b[0])) / 2.0
		var f0 := fmod(t - STEP * 0.5, span) / span
		var f1 := f0 + STEP / span
		if f0 >= 0.0 and f1 <= 1.001:
			for side in [-1.0, 1.0]:
				var a := _frame(s - STEP * 0.5, side * (w + 1.2), 0.4 + 56.0 * f0 * (1.0 - f0)).origin
				var c := _frame(s + STEP * 0.5, side * (w + 1.2), 0.4 + 56.0 * f1 * (1.0 - f1)).origin
				var xf := Transform3D(Basis(), (a + c) * 0.5).looking_at(c, Vector3.UP)
				_box(root, Vector3(0.45, 0.6, a.distance_to(c) + 0.2), steel_red, xf)
				var hh := 56.0 * f1 * (1.0 - f1)
				if int(t / STEP) % 2 == 0 and hh > 1.0:
					_box(root, Vector3(0.09, hh, 0.09), rail_mat, Transform3D(Basis(), c - Vector3(0, hh * 0.5, 0)), false)

func _profile() -> PackedVector2Array:
	var p := PackedVector2Array([Vector2(-8.7, -0.3), Vector2(-8.7, 3.0)])
	for k in range(1, 12):
		var a := PI - PI * k / 12.0
		p.append(Vector2(cos(a) * 8.7, 3.0 + sin(a) * 3.8))
	p.append(Vector2(8.7, 3.0))
	p.append(Vector2(8.7, -0.3))
	return p

func _tunnel(root: Node3D, s0: float) -> void:
	var prof := _profile()
	var lens := PackedFloat32Array([0.0])
	for i in range(1, prof.size()):
		lens.append(lens[i - 1] + prof[i].distance_to(prof[i - 1]))
	tunnel_mat.set_shader_parameter("arch_len", lens[lens.size() - 1])
	var st := Geo.begin()
	var used := false
	for k in range(int(L / STEP)):
		var sa := s0 + k * STEP
		var sb := sa + STEP
		var a_in := R.in_tunnel(sa)
		var b_in := R.in_tunnel(sb)
		if a_in and b_in:
			used = true
			for i in range(prof.size() - 1):
				var a0 := R.point(sa, prof[i].x, prof[i].y)
				var a1 := R.point(sa, prof[i + 1].x, prof[i + 1].y)
				var b0 := R.point(sb, prof[i].x, prof[i].y)
				var b1 := R.point(sb, prof[i + 1].x, prof[i + 1].y)
				Geo.quad(st, a0, a1, b1, b0, Vector3.DOWN, Vector2(lens[i], sa), Vector2(lens[i + 1], sa),
					Vector2(lens[i + 1], sb), Vector2(lens[i], sb))
		elif a_in != b_in:
			_portal(root, sa if a_in else sb, Vector3(0, 0, 1) if b_in else Vector3(0, 0, -1), prof)
	if used:
		var mi := _mesh(root, st.commit(), tunnel_mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED

func _portal(root: Node3D, s: float, n: Vector3, prof: PackedVector2Array) -> void:
	var st := Geo.begin()
	var top := 15.0
	for i in range(1, prof.size() - 2):
		var a := prof[i]
		var b := prof[i + 1]
		Geo.quad(st, R.point(s, a.x, a.y), R.point(s, b.x, b.y), R.point(s, b.x, top), R.point(s, a.x, top), n)
	for side in [-1.0, 1.0]:
		Geo.quad(st, R.point(s, side * 8.7, -1.0), R.point(s, side * 14.0, -1.0),
			R.point(s, side * 14.0, top), R.point(s, side * 8.7, top), n)
	_mesh(root, st.commit(), concrete_mat)

func _plaza(root: Node3D, c: float) -> void:
	var center := R.point(c, 0.0, 0.0)
	var curb := CylinderMesh.new()
	curb.top_radius = R.ISLAND_R
	curb.bottom_radius = R.ISLAND_R + 0.15
	curb.height = 0.6
	curb.radial_segments = 40
	_mesh(root, curb, walk_mat, center + Vector3(0, 0.3, 0))
	var pool := CylinderMesh.new()
	pool.top_radius = R.ISLAND_R - 1.0
	pool.bottom_radius = R.ISLAND_R - 1.0
	pool.height = 0.08
	pool.radial_segments = 40
	_mesh(root, pool, water.material_override, center + Vector3(0, 0.62, 0), false)
	var obelisk := CylinderMesh.new()
	obelisk.top_radius = 0.45
	obelisk.bottom_radius = 1.0
	obelisk.height = 13.0
	obelisk.radial_segments = 4
	var stone := Geo.mat(Color(0.62, 0.38, 0.25), 0.55)
	_mesh(root, obelisk, stone, center + Vector3(0, 7.0, 0)).rotation.y = PI * 0.25
	var tip := CylinderMesh.new()
	tip.top_radius = 0.0
	tip.bottom_radius = 0.45
	tip.height = 1.0
	tip.radial_segments = 4
	_mesh(root, tip, Geo.mat(Color(1.0, 0.72, 0.2), 0.2, 1.0), center + Vector3(0, 14.0, 0)).rotation.y = PI * 0.25
	for k in range(4):
		var a := TAU * k / 4.0 + PI * 0.25
		var light := OmniLight3D.new()
		light.position = center + Vector3(cos(a) * 3.5, 1.2, sin(a) * 3.5)
		light.light_color = Color(1.0, 0.65, 0.3)
		light.light_energy = 4.0
		light.omni_range = 12.0
		light.visible = lamps_on
		light.add_to_group("lamp_lights")
		root.add_child(light)
	_collider(root, center, R.ISLAND_R, 3.0)
	# traffic lights, one pair before each stop line
	var mats := [Geo.glow(Color(1, 0.05, 0.02), 0.05), Geo.glow(Color(1, 0.65, 0.0), 0.05), Geo.glow(Color(0.05, 1, 0.3), 0.05)]
	var holder := Node3D.new()
	root.add_child(holder)
	for dir in [1.0, -1.0]:
		var s: float = c - dir * 54.0
		var side: float = dir
		var xf := _frame(s, side * (R.half_w(s) + 0.7), 0.0)
		xf.basis = Basis(Vector3.UP, R.road_yaw(-s) + (0.0 if dir > 0.0 else PI))
		_box(holder, Vector3(0.16, 5.6, 0.16), pole_mat, xf.translated_local(Vector3(0, 2.8, 0)))
		_box(holder, Vector3(4.2, 0.12, 0.12), pole_mat, xf.translated_local(Vector3(-2.1, 5.6, 0)), false)
		for x in [0.0, -4.0]:
			_box(holder, Vector3(0.42, 1.2, 0.3), pole_mat, xf.translated_local(Vector3(x, 4.95, 0)))
			for k in range(3):
				var ball := SphereMesh.new()
				ball.radius = 0.13
				ball.height = 0.26
				var mi := _mesh(holder, ball, mats[k], Vector3.ZERO, false)
				mi.transform = xf.translated_local(Vector3(x, 5.33 - k * 0.37, 0.15))
	signals.append({"s": c, "mats": mats, "node": holder})
