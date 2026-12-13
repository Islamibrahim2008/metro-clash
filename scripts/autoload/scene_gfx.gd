extends Node
## Scene graphics director (autoload name: SceneGfx). Visual only, local on every peer, no netcode.
## Makes every scene get the full graphics stack automatically, even scenes that never call Gfx / PostFX:
##  - 3D scene without an Environment -> creates one (Cairo night sky, ambient, reflections)
##  - Environment not yet enhanced     -> Gfx.enhance_env (SSR / SSAO / SSIL / HDR glow / ACES / volumetric fog)
##  - grade + fog + floor gloss        -> surface or underground profile (PostFX.blend_grade + Lighting.blend_atmosphere)
##  - bare StandardMaterial3D meshes   -> ps1_lit via Surfaces (spec, wet reflections, contact AO)
##  - sun without shadow               -> soft cascaded shadow
##  - floating dust motes that follow the camera (warm outside, cold underground)
##  - 2D scenes (menu / lobby)         -> animated light beams + dust overlay
## MaasraLevel and scenes that already enhanced their own Environment (meta "gfx") are left alone.
## Force a profile from any scene root:  set_meta("gfx_profile", "surface" | "underground")

const SKY_SHADER := "res://shaders/sky_night_cairo.gdshader"
const FLOOR_WORDS := ["floor", "ground", "road", "plane", "street", "platform", "track"]

const DUST := {
	"surface": {"color": Color(1.5, 1.28, 0.95, 0.55), "box": Vector3(16.0, 5.0, 16.0)},
	"underground": {"color": Color(1.25, 1.42, 1.7, 0.45), "box": Vector3(13.0, 4.0, 13.0)},
}

const MENU_SHADER := """
shader_type canvas_item;
render_mode blend_add;
uniform float strength = 1.0;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 uv = UV;
	float t = TIME;
	vec3 col = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float x = uv.x + uv.y * 0.42 - (0.18 + fi * 0.33) - sin(t * 0.13 + fi * 2.1) * 0.05;
		float beam = smoothstep(0.1, 0.0, abs(x)) * (1.1 - uv.y * 0.8);
		col += mix(vec3(1.0, 0.72, 0.4), vec3(0.45, 0.65, 1.0), fi * 0.4) * beam * 0.06;
	}
	vec2 g = uv * vec2(46.0, 26.0);
	g.y += t * 0.35;
	vec2 cell = floor(g);
	vec2 f = fract(g) - 0.5;
	float r = h21(cell);
	vec2 off = vec2(h21(cell + 7.0), h21(cell + 13.0)) - 0.5;
	float mote = smoothstep(0.09, 0.0, length(f - off * 0.6)) * step(0.8, r);
	mote *= 0.5 + 0.5 * sin(t * 1.6 + r * 40.0);
	col += vec3(1.0, 0.86, 0.62) * mote * 0.5;
	COLOR = vec4(col * strength, 1.0);
}
"""

var enabled: bool = true
var dust_enabled: bool = true
var upgrade_materials: bool = true

var _low: bool = false
var _scene: Node = null
var _acc: float = 0.0
var _dust: GPUParticles3D
var _dust_mat: StandardMaterial3D
var _dust_profile: String = ""
var _menu_layer: CanvasLayer
var _busy: bool = false
var _under: bool = false


func _ready() -> void:
	_low = RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
	process_priority = 100


func _process(delta: float) -> void:
	if not enabled:
		return
	if get_tree().root.has_meta("gfx_off"):   # drive scene owns its look
		_free_dust()
		_scene = get_tree().current_scene
		return
	var cam := get_viewport().get_camera_3d()
	if _dust != null and cam != null:
		_dust.global_position = cam.global_position
	_acc += delta
	if _acc < 0.5:
		return
	_acc = 0.0
	var cs := get_tree().current_scene
	if cs != null and cs != _scene and not _busy:
		_scene = cs
		_setup_scene(cs)
	_sync_look()


# ---------------------------------------------------------------- scene setup

func _setup_scene(cs: Node) -> void:
	_busy = true
	if _menu_layer != null:
		_menu_layer.queue_free()
		_menu_layer = null
	# let the level build itself first (runtime geometry, lights, Environment)
	for i in 4:
		await get_tree().process_frame
	await get_tree().create_timer(0.6).timeout
	_busy = false
	if not is_instance_valid(cs) or cs != get_tree().current_scene:
		return
	if cs is Control:
		_setup_menu(cs)
		_free_dust()
		return
	var managed := cs is MaasraLevel
	var profile := _profile_of(cs)
	if not managed:
		var env := _find_env(cs)
		if env == null:
			env = _create_env(cs, profile)
		if not (cs is MaasraStation):   # MaasraStation builds + enhances its own Environment
			if not env.has_meta("gfx"):
				Gfx.enhance_env(env)
			_grade_env(env, profile)
		PostFX.blend_grade(1.0 if profile == "underground" else 0.0)
		_shade_sun(cs)
		if upgrade_materials and not (cs is MetroStation) and not (cs is MaasraStation):
			_upgrade_materials(cs)
	_make_dust(profile)


func _profile_of(cs: Node) -> String:
	var forced := String(cs.get_meta("gfx_profile", ""))
	if forced != "":
		return forced
	if cs is MetroStation:
		return "underground"
	if cs is MaasraLevel or cs is MaasraStation:
		return "surface"
	var env := _find_env(cs)
	if env != null and env.sky == null and env.background_mode == Environment.BG_COLOR \
			and cs.find_children("*", "OmniLight3D", true, false).size() >= 6:
		return "underground"
	return "surface"


func _find_env(cs: Node) -> Environment:
	for n in cs.find_children("*", "WorldEnvironment", true, false):
		var e := (n as WorldEnvironment).environment
		if e != null:
			return e
	return get_viewport().find_world_3d().environment


## Scene had no Environment at all: build a night-Cairo one.
func _create_env(cs: Node, profile: String) -> Environment:
	var e := Environment.new()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	if profile == "underground":
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.008, 0.01, 0.018)
		e.ambient_light_color = Color(0.3, 0.34, 0.42)
		e.ambient_light_energy = 0.75
	else:
		e.ambient_light_color = Color(0.2, 0.26, 0.42)
		e.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.name = "SceneGfxEnvironment"
	we.environment = e
	cs.add_child(we)
	return e


## Sky + reflections for surface scenes, fog / tint for underground. Runs once per Environment.
func _grade_env(e: Environment, profile: String) -> void:
	if profile == "underground":
		Lighting.blend_atmosphere(e, 1.0)
		return
	if e.sky == null and e.background_mode == Environment.BG_COLOR:
		var sh := load(SKY_SHADER) as Shader
		if sh != null:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			var sky := Sky.new()
			sky.sky_material = sm
			e.sky = sky
			e.background_mode = Environment.BG_SKY
			e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
			Gfx.set_mood(Gfx.default_mood)
	Lighting.blend_atmosphere(e, 0.0)


## First visible sun without shadows gets soft cascaded shadows (same settings Lighting uses).
func _shade_sun(cs: Node) -> void:
	for n in cs.find_children("*", "DirectionalLight3D", true, false):
		var d := n as DirectionalLight3D
		if d.visible and not d.shadow_enabled:
			d.shadow_enabled = true
			d.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			d.directional_shadow_max_distance = 35.0 if _low else 60.0
			d.directional_shadow_blend_splits = true
			d.shadow_blur = 1.5
			d.light_volumetric_fog_energy = 0.3
		return


## Bare StandardMaterial3D meshes (test scenes, props) -> ps1_lit with a preset. Characters / glass / emissive are skipped.
func _upgrade_materials(cs: Node) -> void:
	var done := 0
	for node in cs.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.has_meta("scene_gfx") or _under_character(mi):
			continue
		mi.set_meta("scene_gfx", true)
		var low_name := String(mi.name).to_lower() + " " + String(mi.get_parent().name).to_lower()
		var kind := "concrete"
		for w in FLOOR_WORDS:
			if low_name.contains(w):
				kind = "asphalt"
				break
		for i in mi.mesh.get_surface_count():
			var st := mi.get_active_material(i) as StandardMaterial3D
			if st == null or st.emission_enabled or st.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var extra := {"albedo_color": st.albedo_color, "sand_amount": 0.0, "dust_amount": 0.08}
			if st.albedo_texture == null:
				extra["mapping_mode"] = 2
				extra["tile_size"] = Vector2(2.5, 2.5)
			mi.set_surface_override_material(i, Surfaces.make(kind, st.albedo_texture,
					st.normal_texture if st.normal_enabled else null, null, extra))
			done += 1
		if done >= 400:
			return


func _under_character(n: Node) -> bool:
	var p := n.get_parent()
	while p != null:
		if p is CharacterBody3D:
			return true
		p = p.get_parent()
	return false


# ---------------------------------------------------------------- dust motes (3D scenes)

func _make_dust(profile: String) -> void:
	if not dust_enabled:
		return
	if _dust == null or not is_instance_valid(_dust):
		_dust = GPUParticles3D.new()
		_dust.amount = 70 if _low else 190
		_dust.lifetime = 9.0
		_dust.preprocess = 9.0
		_dust.local_coords = false
		_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dust.visibility_aabb = AABB(Vector3(-20, -8, -20), Vector3(40, 16, 40))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.direction = Vector3(0.0, 0.4, 0.0)
		pm.spread = 180.0
		pm.initial_velocity_min = 0.02
		pm.initial_velocity_max = 0.14
		pm.gravity = Vector3.ZERO
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 0.5
		pm.turbulence_noise_scale = 2.5
		pm.turbulence_influence_min = 0.05
		pm.turbulence_influence_max = 0.2
		pm.scale_min = 0.5
		pm.scale_max = 1.5
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		var gt := GradientTexture1D.new()
		gt.gradient = g
		pm.color_ramp = gt
		_dust.process_material = pm
		_dust_mat = StandardMaterial3D.new()
		_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dust_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dust_mat.vertex_color_use_as_albedo = true
		_dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_dust_mat.disable_receive_shadows = true
		_dust_mat.albedo_texture = PlayerFX.soft_tex()   # round motes, not squares
		var q := QuadMesh.new()
		q.size = Vector2(0.045, 0.045)
		q.material = _dust_mat
		_dust.draw_pass_1 = q
		add_child(_dust)
	_dust_profile = ""
	_apply_dust(profile)


func _apply_dust(profile: String) -> void:
	if _dust == null or profile == _dust_profile or not DUST.has(profile):
		return
	_dust_profile = profile
	var d: Dictionary = DUST[profile]
	_dust_mat.albedo_color = d["color"]
	(_dust.process_material as ParticleProcessMaterial).emission_box_extents = (d["box"] as Vector3) * 0.5


## MaasraLevel blends surface <-> underground at runtime: follow PostFX's grade.
## Underground = no weather (its pink dusk sky + thick depth fog), no lamp halos / cones, thin haze.
func _sync_look() -> void:
	var under := float(PostFX.get("_base_t")) > 0.5
	if under:
		_weather(false)
		_calm_env()
		get_tree().call_group("gfx_glow", "set", "visible", false)
		get_tree().call_group("gfx_lamp_light", "set", "visible", false)
	elif _under:
		_weather(true)
		get_tree().call_group("gfx_glow", "set", "visible", true)
		get_tree().call_group("gfx_lamp_light", "set", "visible", true)
	_under = under
	_apply_dust("underground" if under else "surface")


func _weather(on: bool) -> void:
	var w := Gfx.get_node_or_null("WeatherFX")
	if w != null:
		w.call("set_active", on)


func _calm_env() -> void:
	var env := get_viewport().find_world_3d().environment
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.environment != null:
		env = cam.environment
	if env == null:
		return
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.006
	env.fog_light_color = Color(0.05, 0.06, 0.075)
	env.fog_sky_affect = 0.0
	env.background_energy_multiplier = 1.0
	if env.volumetric_fog_enabled:
		env.volumetric_fog_density = 0.008
	if not (_scene is MaasraLevel):
		env.sky = null
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.008, 0.01, 0.018)


func _free_dust() -> void:
	if _dust != null and is_instance_valid(_dust):
		_dust.queue_free()
	_dust = null


# ---------------------------------------------------------------- 2D scenes (menu / lobby)

func _setup_menu(cs: Control) -> void:
	_menu_layer = CanvasLayer.new()
	_menu_layer.layer = 1
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = MENU_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("strength", 0.6 if _low else 1.0)
	r.material = m
	_menu_layer.add_child(r)
	cs.add_child(_menu_layer)
	PostFX.blend_grade(0.0)
