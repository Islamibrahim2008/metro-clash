extends Node
## Lighting system (autoload name: Lighting). Forward+ / PC only.
## Owner: local on every peer (visual only, no netcode).
## - soft shadows tuned per GPU tier (auto: integrated GPU = "low")
## - all Omni/Spot lights tuned automatically + shadow budget (nearest lights only)
## - rim light on every CharacterBody3D (players + enemies) automatically
## - volumetric fog blended surface <-> underground (called from maasra_level.gd)

var volumetric: bool = true          ## false = turn volumetric fog off completely
var rim_enabled: bool = true
var quality_override: String = ""    ## "low" | "high" | "" = auto-detect

const RIM_COLOR := Color(0.62, 0.76, 1.0)   # cool moon rim
const RIM_STRENGTH := 0.55

const PRESETS := {
	"low": {
		"atlas_dir": 2048, "atlas_pos": 1024,
		"soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"moon_dist": 35.0, "shadow_lights": 1,
		"vol_size": 32, "vol_depth": 32, "vol_len": 40.0, "vol_filter": false,
		"fade": 35.0,
	},
	"high": {
		"atlas_dir": 4096, "atlas_pos": 2048,
		"soft": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"moon_dist": 60.0, "shadow_lights": 3,
		"vol_size": 64, "vol_depth": 64, "vol_len": 64.0, "vol_filter": true,
		"fade": 60.0,
	},
}

const FOG_SURFACE := {
	"density": 0.012, "albedo": Color(0.34, 0.25, 0.2),
	"emission": Color(0.03, 0.018, 0.012), "aniso": 0.3,
}
const FOG_UNDER := {
	"density": 0.022, "albedo": Color(0.5, 0.58, 0.66),
	"emission": Color(0.008, 0.014, 0.02), "aniso": 0.55,
}

var _p: Dictionary
var _omnis: Array[Light3D] = []
var _acc: float = 0.0


func _ready() -> void:
	var q := quality_override
	if q == "":
		q = "low" if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU else "high"
	_p = PRESETS[q]
	apply_globals()
	get_tree().node_added.connect(_on_node_added)
	for l in get_tree().root.find_children("*", "Light3D", true, false):
		_tune_light(l as Light3D)


## Project-wide shadow / volumetric settings. Re-run after a scene that changed them.
func apply_globals() -> void:
	RenderingServer.directional_shadow_atlas_set_size(_p["atlas_dir"], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(_p["soft"])
	RenderingServer.positional_soft_shadow_filter_set_quality(_p["soft"])
	RenderingServer.environment_set_volumetric_fog_volume_size(_p["vol_size"], _p["vol_depth"])
	RenderingServer.environment_set_volumetric_fog_filter_active(_p["vol_filter"])
	get_viewport().positional_shadow_atlas_size = _p["atlas_pos"]


func _on_node_added(n: Node) -> void:
	if get_tree().root.has_meta("gfx_off"):
		return
	if n is Light3D:
		_tune_light.call_deferred(n)
	elif rim_enabled and n is CharacterBody3D:
		_rim_later(n)


# ---------------------------------------------------------------- lights

func _tune_light(l: Light3D) -> void:
	if not is_instance_valid(l) or l.has_meta("lt"):
		return
	l.set_meta("lt", true)
	if l is DirectionalLight3D:
		var d := l as DirectionalLight3D
		if d.shadow_enabled:
			d.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			d.directional_shadow_max_distance = _p["moon_dist"]
			d.directional_shadow_blend_splits = true
			d.shadow_blur = 1.5
			d.light_volumetric_fog_energy = 0.3
		else:
			d.light_volumetric_fog_energy = 0.0
		return
	# Omni / Spot (lamps, signs, platform lights)
	l.light_specular = minf(l.light_specular, 0.3)
	l.distance_fade_enabled = true
	l.distance_fade_begin = _p["fade"]
	l.distance_fade_shadow = _p["fade"] * 0.5
	l.distance_fade_length = 10.0
	l.light_volumetric_fog_energy = 1.0
	if l is OmniLight3D:
		l.shadow_enabled = false   # the budget below decides who gets a shadow
		(l as OmniLight3D).omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	_omnis.append(l)


func _process(delta: float) -> void:
	if get_tree().root.has_meta("gfx_off"):
		return
	_acc += delta
	if _acc < 0.25:
		return
	_acc = 0.0
	var focus := _focus_pos()
	var cand: Array = []
	# erase() on a freed instance errors in a typed array -> remove by index instead
	for i in range(_omnis.size() - 1, -1, -1):
		if not is_instance_valid(_omnis[i]):
			_omnis.remove_at(i)
	for l in _omnis:
		if l is OmniLight3D and l.is_visible_in_tree() and (l as OmniLight3D).omni_range >= 4.0:
			var d := focus.distance_to(l.global_position)
			if d < (l as OmniLight3D).omni_range + 4.0:
				cand.append([d, l])
	cand.sort_custom(func(a, b): return a[0] < b[0])
	var want: Array[Light3D] = []
	for i in mini(cand.size(), _p["shadow_lights"]):
		want.append(cand[i][1])
	for l in _omnis:
		if is_instance_valid(l) and l is OmniLight3D:
			var on := want.has(l)
			if l.shadow_enabled != on:
				l.shadow_enabled = on


func _focus_pos() -> Vector3:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p != null:
		return p.global_position
	var c := get_viewport().get_camera_3d()
	return c.global_position if c != null else Vector3.ZERO


# ---------------------------------------------------------------- rim

func _rim_later(n: Node) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(n):
		apply_rim(n)


## Call manually if a character gets new meshes later (gear, skins).
func apply_rim(root: Node, color: Color = RIM_COLOR, strength: float = RIM_STRENGTH) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.has_meta("rim"):
			continue
		mi.set_meta("rim", true)
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			if mat is StandardMaterial3D:
				var sm := mat.duplicate() as StandardMaterial3D
				sm.rim_enabled = true
				sm.rim = strength
				sm.rim_tint = 0.3
				mi.set_surface_override_material(i, sm)
			elif mat is ShaderMaterial and (mat as ShaderMaterial).shader != null \
					and (mat as ShaderMaterial).shader.resource_path.ends_with("ps1_lit.gdshader"):
				var sh := mat.duplicate() as ShaderMaterial
				sh.set_shader_parameter("rim_color", color)
				sh.set_shader_parameter("rim_strength", strength)
				sh.set_shader_parameter("rim_power", 2.5)
				mi.set_surface_override_material(i, sh)


# ---------------------------------------------------------------- volumetric fog

## t: 0 = surface, 1 = underground. Called from maasra_level.gd.
func blend_atmosphere(m: Environment, t: float) -> void:
	m.volumetric_fog_enabled = volumetric
	if not volumetric:
		return
	m.volumetric_fog_density = lerpf(FOG_SURFACE.density, FOG_UNDER.density, t)
	m.volumetric_fog_albedo = (FOG_SURFACE.albedo as Color).lerp(FOG_UNDER.albedo, t)
	m.volumetric_fog_emission = (FOG_SURFACE.emission as Color).lerp(FOG_UNDER.emission, t)
	m.volumetric_fog_anisotropy = lerpf(FOG_SURFACE.aniso, FOG_UNDER.aniso, t)
	m.volumetric_fog_emission_energy = 1.0
	m.volumetric_fog_length = _p["vol_len"]
	m.volumetric_fog_detail_spread = 2.0
	m.volumetric_fog_gi_inject = 0.0
	m.volumetric_fog_ambient_inject = 0.25
	m.volumetric_fog_sky_affect = 0.15
	m.volumetric_fog_temporal_reprojection_enabled = true
	m.volumetric_fog_temporal_reprojection_amount = 0.9


# ---------------------------------------------------------------- phase 2: hit flashes + sign lights

const FLASH_POOL := 4
var _flash_pool: Array[OmniLight3D] = []


## Short light pop (pooled, no shadow, no new nodes after warmup). Max 4 at once.
func flash(pos: Vector3, color: Color = Color(1.0, 0.85, 0.55), energy: float = 3.0, radius: float = 4.0, time: float = 0.12) -> void:
	var l: OmniLight3D = null
	for f in _flash_pool:
		if is_instance_valid(f) and not f.visible:
			l = f
			break
	if l == null:
		if _flash_pool.size() >= FLASH_POOL:
			return
		l = OmniLight3D.new()
		l.set_meta("lt", true)   # skip auto-tuning / shadow budget
		l.shadow_enabled = false
		l.light_specular = 0.0
		l.light_volumetric_fog_energy = 0.0
		l.omni_attenuation = 1.6
		add_child(l)
		_flash_pool.append(l)
	l.global_position = pos
	l.light_color = color
	l.omni_range = radius
	l.light_energy = energy
	l.visible = true
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, time)
	tw.tween_callback(l.hide)


## Hit flash: normal = warm, heavy = stronger and wider (finisher, boss, ground slam).
func flash_hit(pos: Vector3, heavy: bool = false) -> void:
	if heavy:
		flash(pos, Color(1.0, 0.7, 0.35), 5.5, 6.0, 0.18)
	else:
		flash(pos, Color(1.0, 0.88, 0.6), 3.0, 4.0, 0.1)


## Light for a sign / neon / lamp. Auto-tuned by the system (fade, specular, shadow budget).
func add_sign_light(parent: Node3D, local_pos: Vector3, color: Color, energy: float = 1.2, radius: float = 5.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = local_pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = radius
	l.omni_attenuation = 1.4
	parent.add_child(l)
	return l
