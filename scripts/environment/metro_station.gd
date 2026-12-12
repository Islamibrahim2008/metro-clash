class_name MetroStation
extends Node3D
## مرحلة المترو — كل الهندسة جاية من موديلات Metro_PSX (assets/models/metro/*.glb)
## والتركيب كله جوه المشهد metro_station.tscn. السكريبت ده بس بيعمل: لوك PS1 للخامات،
## تصادم للموديلات، فتح أبواب القطار، وميض النيون، وتريجر الخروج.
##
## المحاور: Z = اتجاه القضبان (من نفق البداية z=0 لحد السلالم z≈60) | X = عرض المحطة | الرصيف y=1.4

signal exit_reached
signal train_doors_changed(opened: bool)

@export_group("Train")
@export var train_doors_open_on_start: bool = true
@export var train_door_delay: float = 1.5
@export var train_door_slide: float = 0.9
@export var train_arrival: bool = false  ## true = القطر يدخل من النفق أول المرحلة
@export var train_arrival_time: float = 9.0

@export_group("Look")
const LIT_SHADER := "res://shaders/ps1_lit.gdshader"
@export var ps1_post_process: bool = true
@export var nearest_filter: bool = true
@export_range(0.0, 6.0, 0.1) var fixture_glow: float = 2.2
@export var flicker_lights: bool = true
@export_range(0.5, 2.0, 0.05) var brightness: float = 1.0  # standalone station only
@export var toon_look: bool = true
@export var vertex_snap: Vector2 = Vector2(480.0, 270.0)  # x = 0 disables snapping
@export var ground_y: float = 1.4  # platform height, used by the dust fade

@export_group("Flow")
@export_file("*.tscn") var next_level_path: String = ""

const END_DOORS := ["Door_014", "Door_015"]
const PAIR_CENTERS := [4.7, 11.7, 18.7]
const NO_COLLISION_PREFIX := ["Poster", "metro_map", "Glass", "light", "Railing", "Stairs"]

var _lit: Shader
var _lit_2side: Shader
var _old_gloss: float = -1.0
var _doors: Array = []
var _flicker: Array = []
var _flicker_t: float = 0.5
var _doors_open: bool = false


func _ready() -> void:
	for req in ["Models", "Train", "Props", "Lights", "ExitTrigger", "PS1Post"]:
		if not has_node(req):
			push_error("MetroStation: missing node '%s' - scene is broken" % req)
			return
	# underground = matte old tiles: no polished-floor gloss (restored in _exit_tree)
	_old_gloss = Gfx.gloss_under
	Gfx.gloss_under = 0.08
	_prepare_materials(self)
	if get_tree().current_scene == self:
		_setup_standalone_look()
	_build_collisions($Models)
	_build_collisions($Train)
	_build_collisions($Props)
	_bake_navmesh()
	_collect_doors()
	for l in $Lights.get_children():
		if l is OmniLight3D and (l.name.begins_with("TrackLight") or l.name.begins_with("PlatformLight")):
			_flicker.append(l)
	$PS1Post.visible = ps1_post_process
	$ExitTrigger.body_entered.connect(_on_exit_body_entered)
	if train_arrival:
		_play_train_arrival()
	elif train_doors_open_on_start and not _doors.is_empty():
		get_tree().create_timer(train_door_delay).timeout.connect(open_train_doors)


func _exit_tree() -> void:
	if _old_gloss >= 0.0:
		Gfx.gloss_under = _old_gloss


func _process(delta: float) -> void:
	if not flicker_lights or _flicker.is_empty():
		return
	_flicker_t -= delta
	if _flicker_t > 0.0:
		return
	_flicker_t = randf_range(0.8, 3.5)
	var l: OmniLight3D = _flicker[randi() % _flicker.size()]
	var base: float = l.get_meta("base_energy", 1.5 if l.name.begins_with("Platform") else 1.0)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", base * 0.15, 0.04)
	tw.tween_property(l, "light_energy", base, 0.05)
	tw.tween_property(l, "light_energy", base * 0.35, 0.04)
	tw.tween_property(l, "light_energy", base, 0.08)


# ------------------------------------------------------------ materials
func _prepare_materials(root: Node) -> void:
	if toon_look and _lit == null:
		_lit = load(LIT_SHADER) as Shader
		_lit_2side = Shader.new()
		_lit_2side.code = _lit.code.replace("render_mode cull_back;", "render_mode cull_disabled;")
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if not _under_character(mi, root):
			mi.set_meta("gfx", true)   # stop Gfx adding clear-coat paint to the train
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if src == null:
				continue
			var m := src.duplicate() as BaseMaterial3D
			if nearest_filter:
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			m.metallic = 0.0
			m.roughness = 0.85
			m.metallic_specular = 0.2
			var mname := src.resource_name.to_lower()
			if mname.begins_with("light") and m.albedo_texture != null:
				m.emission_enabled = true
				m.emission = Color.WHITE
				m.emission_texture = m.albedo_texture
				m.emission_energy_multiplier = fixture_glow
			elif mname.begins_with("glass"):
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.albedo_color.a = minf(m.albedo_color.a, 0.35)
			elif _lit != null and m.albedo_texture != null \
					and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED \
					and m.cull_mode != BaseMaterial3D.CULL_FRONT:
				mi.set_surface_override_material(s, _toon_mat(m))
				continue
			mi.set_surface_override_material(s, m)


func _toon_mat(m: BaseMaterial3D) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = _lit_2side if m.cull_mode == BaseMaterial3D.CULL_DISABLED else _lit
	sm.set_shader_parameter("roughness", 0.82)
	sm.set_shader_parameter("specular_strength", 0.08)
	sm.set_shader_parameter("wet_amount", 0.0)    # no rain puddles underground
	sm.set_shader_parameter("sand_amount", 0.0)
	sm.set_shader_parameter("dust_amount", 0.05)
	sm.set_shader_parameter("rim_strength", 0.03)
	sm.set_shader_parameter("highlight_tint", Color(1.0, 0.98, 0.94))
	sm.set_shader_parameter("albedo_tex", m.albedo_texture)
	sm.set_shader_parameter("albedo_color", m.albedo_color)
	sm.set_shader_parameter("tile_size", Vector2(m.uv1_scale.x, m.uv1_scale.y))
	sm.set_shader_parameter("uv_offset", Vector2(m.uv1_offset.x, m.uv1_offset.y))
	sm.set_shader_parameter("snap_grid", vertex_snap)
	sm.set_shader_parameter("dust_base_y", ground_y)
	return sm


# ------------------------------------------------------------ look (standalone only, MaasraLevel has its own)
func _setup_standalone_look() -> void:
	for l in $Lights.get_children():
		if l is Light3D:
			(l as Light3D).light_specular = 0.0
			(l as Light3D).light_energy *= 1.9 * brightness
			l.set_meta("base_energy", (l as Light3D).light_energy)
		if l is OmniLight3D:
			(l as OmniLight3D).omni_range *= 1.2
			(l as OmniLight3D).omni_attenuation = 1.0
	var env: Environment = ($WorldEnvironment as WorldEnvironment).environment
	env.ambient_light_color = Color(0.55, 0.6, 0.68)
	env.ambient_light_energy = 1.6 * brightness
	var rect := get_node_or_null("PS1Post/Rect") as ColorRect
	if rect != null and rect.material is ShaderMaterial:
		for k in ["pixel_height", "color_levels", "dither_strength", "scanlines"]:
			(rect.material as ShaderMaterial).set_shader_parameter(k, 0.0)
	_add_reflection_probe()


func _add_reflection_probe() -> void:
	var box := AABB()
	for n in $Models.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	if box.size == Vector3.ZERO:
		return
	var probe := ReflectionProbe.new()
	probe.size = box.size
	probe.box_projection = true
	probe.interior = true
	probe.intensity = 0.25
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED   # keep the env ambient fill
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(probe)
	probe.global_position = box.get_center()


# ------------------------------------------------------------ collisions (من نفس الموديلات)
func _build_collisions(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null or _under_character(mi, root):
			continue
		var skip := false
		for p in NO_COLLISION_PREFIX:
			if String(mi.name).begins_with(p):
				skip = true
				break
		if skip:
			continue
		mi.create_trimesh_collision()
		for body in mi.get_children():
			if body is StaticBody3D:
				for c in body.get_children():
					if c is CollisionShape3D and c.shape is ConcavePolygonShape3D:
						(c.shape as ConcavePolygonShape3D).backface_collision = true


# ------------------------------------------------------------ train doors
func _collect_doors() -> void:
	for car in $Train.get_children():
		for n in car.find_children("Door*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi == null or mi.mesh == null or String(mi.name) in END_DOORS:
				continue
			var zc: float = mi.mesh.get_aabb().get_center().z
			var best: float = PAIR_CENTERS[0]
			for c in PAIR_CENTERS:
				if absf(zc - c) < absf(zc - best):
					best = c
			_doors.append({"node": mi, "dir": 1.0 if zc >= best else -1.0})


func open_train_doors(duration: float = 1.4) -> void:
	_slide_doors(true, duration)


func close_train_doors(duration: float = 1.4) -> void:
	_slide_doors(false, duration)


func _slide_doors(opened: bool, duration: float) -> void:
	_doors_open = opened
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for d in _doors:
		var mi: MeshInstance3D = d["node"]
		if not is_instance_valid(mi):
			continue
		tw.tween_property(mi, "position:z", train_door_slide * float(d["dir"]) if opened else 0.0, duration)
	train_doors_changed.emit(opened)


func _play_train_arrival() -> void:
	var t: Node3D = $Train
	t.position.z = -62.0
	var tw := create_tween()
	tw.tween_interval(2.0)
	tw.tween_property(t, "position:z", 0.0, train_arrival_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(open_train_doors)


# ------------------------------------------------------------ exit
func _on_exit_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return
	exit_reached.emit()
	if next_level_path == "":
		return
	if ResourceLoader.exists(next_level_path):
		get_tree().change_scene_to_file.call_deferred(next_level_path)
	else:
		push_error("MetroStation: next_level_path not found: " + next_level_path)


# تصادم الأعداء/اللاعب مالوش علاقة بالـ trimesh: بنتخطى أي mesh تحت CharacterBody3D
func _under_character(n: Node, root: Node) -> bool:
	var p := n.get_parent()
	while p != null and p != root:
		if p is CharacterBody3D:
			return true
		p = p.get_parent()
	return false


# ------------------------------------------------------------ navmesh (للأعداء)
func _bake_navmesh() -> void:
	for n in [$Models, $Train, $Props]:
		n.add_to_group("nav_src")
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"nav_src"
	nm.agent_radius = 0.5
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.3
	nm.agent_max_slope = 40.0
	var region := NavigationRegion3D.new()
	region.name = "NavRegion"
	region.navigation_mesh = nm
	add_child(region)
	region.bake_navigation_mesh(true)
