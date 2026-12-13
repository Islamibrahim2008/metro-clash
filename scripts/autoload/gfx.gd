extends Node
## Graphics pack (autoload name: Gfx). Forward+ / PC only. Visual only, local on every peer.
## - Gfx.enhance_env(env): SSR (reflections), SSAO, SSIL, HDR glow on an Environment (maasra_level.gd calls it)
## - vehicles (car/microbus/tuktuk/taxi/train meshes) get clear-coat paint, glass windows get ps1_glass.gdshader
## - ReflectionProbe that follows the player (real reflections on glass / wet floor / metal)
## - weather: Gfx.set_weather("clear" | "damp" | "rain", time)  (wet floors + ripples + lens drops + rain streaks)
## - Gfx.set_speed_blur(0..1) for chases/dashes, light shafts toward the moon, neon streaks (via ps1_post)

var quality_override: String = ""   ## "low" | "high" | "" = auto
var default_weather: String = "damp"
var gloss_surface: float = 0.35     ## floor gloss outside
var gloss_under: float = 0.9        ## floor gloss in the metro (polished tiles)
var shafts_max: float = 0.4
var default_mood: String = "night"   ## "dusk" | "night"
var auto_lamps: bool = true         ## halo + floor pool + light on every hanging emissive fixture

const GLASS_SHADER := "res://shaders/ps1_glass.gdshader"
const GLOW_SHADER := "res://shaders/ps1_glow.gdshader"
const MOODS := {
	"dusk": {"zenith_color": Color(0.13, 0.07, 0.24), "mid_color": Color(0.48, 0.16, 0.36),
		"horizon_color": Color(0.98, 0.4, 0.2), "glow_color": Color(1.0, 0.48, 0.16),
		"glow_strength": 0.55, "haze_color": Color(0.6, 0.24, 0.2), "haze_amount": 0.35},
	"night": {"zenith_color": Color(0.012, 0.02, 0.07), "mid_color": Color(0.045, 0.07, 0.17),
		"horizon_color": Color(0.19, 0.15, 0.2), "glow_color": Color(0.95, 0.5, 0.2),
		"glow_strength": 0.5, "haze_color": Color(0.3, 0.22, 0.2), "haze_amount": 0.3},
}
const VEHICLE_TOKENS := ["sedan", "microbus", "tuktuk", "taxi", "vehicle", "truck", "wagon", "train"]
const VEHICLE_WORDS := ["car", "bus"]
const GLASS_WORDS := ["glass", "window", "windshield", "windscreen"]
const SKIP_WORDS := ["tire", "tyre", "wheel", "rubber"]

const QUALITY := {
	"low": {"ssr": true, "ssr_steps": 24, "ssr_rq": RenderingServer.ENV_SSR_ROUGHNESS_QUALITY_LOW,
		"ssao_q": RenderingServer.ENV_SSAO_QUALITY_LOW, "ssil": false, "ssil_q": RenderingServer.ENV_SSIL_QUALITY_LOW,
		"probe": false, "rain_amount": 0, "streak": 0.12, "fog": false, "lamps": 8},
	"high": {"ssr": true, "ssr_steps": 64, "ssr_rq": RenderingServer.ENV_SSR_ROUGHNESS_QUALITY_MEDIUM,
		"ssao_q": RenderingServer.ENV_SSAO_QUALITY_MEDIUM, "ssil": true, "ssil_q": RenderingServer.ENV_SSIL_QUALITY_MEDIUM,
		"probe": true, "rain_amount": 1800, "streak": 0.25, "fog": true, "lamps": 28},
}

const WEATHER := {
	"clear": {"wet": 0.0, "rain": 0.0, "lens": 0.0},
	"damp": {"wet": 0.45, "rain": 0.0, "lens": 0.0},
	"rain": {"wet": 0.9, "rain": 1.0, "lens": 0.55},
	"cloudy": {"wet": 0.15, "rain": 0.0, "lens": 0.0},
	"storm": {"wet": 1.0, "rain": 1.0, "lens": 0.8},
	"fog": {"wet": 0.35, "rain": 0.0, "lens": 0.0},
	"dust": {"wet": 0.0, "rain": 0.0, "lens": 0.0},
	"mist": {"wet": 0.4, "rain": 0.0, "lens": 0.0},
	"windy": {"wet": 0.1, "rain": 0.0, "lens": 0.0},
	"drizzle": {"wet": 0.7, "rain": 0.35, "lens": 0.2},
}

var _p: Dictionary
var _t: float = 0.0            # 0 = surface, 1 = underground (read from PostFX)
var _wet: float = 0.0
var _rain: float = 0.0
var _lens: float = 0.0
var _speed_blur: float = 0.0
var _tw: Tween
var _acc: float = 0.0
var _queue: Array = []         # [node, frame_ready]
var _mat_cache: Dictionary = {}
var _glass_shader: Shader
var _glow_shader: Shader
var _sun: DirectionalLight3D
var _probe: ReflectionProbe
var _probe_last: Vector3 = Vector3(1e6, 0, 0)
var _probe_age: float = 99.0
var _capturing: bool = false
var _rain_fx: GPUParticles3D
var _parked: bool = false


func _ready() -> void:
	var q := quality_override
	if q == "":
		q = "low" if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU else "high"
	_p = QUALITY[q]
	_glass_shader = load(GLASS_SHADER) as Shader
	_glow_shader = load(GLOW_SHADER) as Shader
	apply_globals()
	if _p["probe"]:
		_setup_probe()
	if _p["rain_amount"] > 0:
		_setup_rain()
	var weather: Node = (load("res://scripts/autoload/weather_fx.gd") as GDScript).new()
	weather.name = "WeatherFX"
	add_child(weather)
	var ambient: Node = (load("res://scripts/autoload/ambient_fx.gd") as GDScript).new()
	ambient.name = "AmbientFX"
	add_child(ambient)
	get_tree().node_added.connect(_on_node_added)
	for m in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		_queue.append([m, Engine.get_process_frames() + 3])
	await get_tree().process_frame
	await get_tree().process_frame
	_post(&"streak", _p["streak"])
	set_weather(default_weather, 0.01)


## Project-wide SSR / SSAO / SSIL quality. Re-run after a scene that changed them.
func apply_globals() -> void:
	RenderingServer.environment_set_ssr_roughness_quality(_p["ssr_rq"])
	RenderingServer.environment_set_ssao_quality(_p["ssao_q"], true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(_p["ssil_q"], true, 0.5, 4, 50.0, 300.0)


# drive scene (root meta "gfx_off") has its own weather / probe / rain: park ours
func _set_parked(on: bool) -> void:
	if on == _parked:
		return
	_parked = on
	var w := get_node_or_null("WeatherFX")
	if w != null:
		w.call("set_active", not on)
	var a := get_node_or_null("AmbientFX")
	if a != null:
		a.set_process(not on)
	if _probe != null:
		_probe.visible = not on
	if _rain_fx != null:
		_rain_fx.visible = not on
		if on:
			_rain_fx.emitting = false
	if on:
		_queue.clear()


# ---------------------------------------------------------------- environment

## SSR + SSAO + SSIL + HDR glow. Idempotent; safe to call on any Environment.
func enhance_env(e: Environment) -> void:
	if e == null:
		return
	e.ssr_enabled = _p["ssr"]
	e.ssr_max_steps = _p["ssr_steps"]
	e.ssr_fade_in = 0.15
	e.ssr_fade_out = 2.0
	e.ssr_depth_tolerance = 0.25
	e.ssao_enabled = true
	e.ssao_radius = 1.6
	e.ssao_intensity = 2.0
	e.ssao_power = 1.6
	e.ssao_detail = 0.6
	e.ssao_light_affect = 0.25
	e.ssil_enabled = _p["ssil"]
	e.ssil_radius = 5.0
	e.ssil_intensity = 0.9
	e.ssil_sharpness = 0.9
	e.glow_enabled = true
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	e.glow_intensity = 0.32
	e.glow_strength = 1.0
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 1.35
	e.glow_hdr_scale = 2.0
	e.glow_hdr_luminance_cap = 12.0
	e.glow_normalized = false
	var lv := [0.0, 0.4, 1.0, 0.5, 0.8, 0.0, 0.0]
	for i in 7:
		e.set_glow_level(i, lv[i])
	# filmic look + light haze that the lamps cut through
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.05
	e.tonemap_white = 6.0
	e.volumetric_fog_enabled = _p["fog"]
	e.volumetric_fog_density = 0.012
	e.volumetric_fog_albedo = Color(0.9, 0.82, 0.75)
	e.volumetric_fog_anisotropy = 0.55
	e.volumetric_fog_length = 48.0
	e.volumetric_fog_sky_affect = 0.0
	# contrast + LUT: cool shadows, warm highlights
	var lut := Gradient.new()
	lut.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	lut.colors = PackedColorArray([Color(0.0, 0.004, 0.018), Color(0.225, 0.245, 0.285),
		Color(0.51, 0.495, 0.495), Color(0.79, 0.75, 0.715), Color(1.0, 0.97, 0.92)])
	var lut_tex := GradientTexture1D.new()
	lut_tex.gradient = lut
	e.adjustment_enabled = true
	e.adjustment_brightness = 1.0
	e.adjustment_contrast = 1.12
	e.adjustment_saturation = 1.1
	e.adjustment_color_correction = lut_tex
	e.set_meta("gfx", true)
	_apply_mood(e, default_mood)


## Sky colours: Gfx.set_mood("dusk" | "night")
func set_mood(kind: String) -> void:
	default_mood = kind
	_apply_mood(get_viewport().find_world_3d().environment, kind)


func _apply_mood(e: Environment, kind: String) -> void:
	if e == null or e.sky == null or not MOODS.has(kind):
		return
	var m := e.sky.sky_material as ShaderMaterial
	if m == null:
		return
	for k: String in MOODS[kind]:
		m.set_shader_parameter(k, MOODS[kind][k])


# ---------------------------------------------------------------- weather / dynamic params

func set_weather(kind: String, time: float = 2.0) -> void:
	if not WEATHER.has(kind):
		return
	var w: Dictionary = WEATHER[kind]
	var w0 := _wet
	var r0 := _rain
	var l0 := _lens
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_method(func(k: float) -> void:
		_wet = lerpf(w0, w["wet"], k)
		_rain = lerpf(r0, w["rain"], k)
		_lens = lerpf(l0, w["lens"], k)
		_apply_weather(), 0.0, 1.0, maxf(time, 0.01))


## 0..1, for chases / dashes. Fade it out yourself (tween) when the chase ends.
func set_speed_blur(v: float) -> void:
	_speed_blur = clampf(v, 0.0, 1.0)
	_post(&"speed_blur", _speed_blur)


func _apply_weather() -> void:
	var s := 1.0 - _t
	RenderingServer.global_shader_parameter_set("wet_level", _wet * (1.0 - 0.4 * _t))
	RenderingServer.global_shader_parameter_set("rain_amt", _rain * s)
	RenderingServer.global_shader_parameter_set("floor_gloss", lerpf(gloss_surface, gloss_under, _t))
	_post(&"lens_rain", _lens * s)
	if _rain_fx != null:
		_rain_fx.emitting = _rain * s > 0.05
		_rain_fx.amount_ratio = clampf(_rain * s, 0.05, 1.0)


func _post(k: StringName, v: Variant) -> void:
	var post := get_node_or_null("/root/PostFX")
	if post == null:
		return
	for m in post.get("_mats"):
		(m as ShaderMaterial).set_shader_parameter(k, v)


# ---------------------------------------------------------------- per-frame

func _process(delta: float) -> void:
	var off := get_tree().root.has_meta("gfx_off")
	_set_parked(off)
	if off:
		return
	_acc += delta
	_probe_age += delta
	_flush_queue()
	var post := get_node_or_null("/root/PostFX")
	if post != null:
		var t: float = post.get("_base_t")
		if absf(t - _t) > 0.01:
			_t = t
			_apply_weather()
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_update_shafts(cam)
		if _rain_fx != null:
			_rain_fx.global_position = cam.global_position + Vector3(0.0, 12.0, 0.0)
	_update_probe()
	if _acc >= 1.0:
		_acc = 0.0
		_slow_tick()


func _update_shafts(cam: Camera3D) -> void:
	if _sun == null or not is_instance_valid(_sun) or not _sun.is_visible_in_tree():
		_post(&"shafts", 0.0)
		return
	var dir := _sun.global_transform.basis.z   # towards the light source
	var facing := (-cam.global_transform.basis.z).dot(dir)
	var vs := Vector2(get_viewport().get_visible_rect().size)
	var uv := cam.unproject_position(cam.global_position + dir * 500.0) / vs
	_post(&"sun_uv", uv)
	_post(&"shaft_color", _sun.light_color)
	var pw := clampf(_sun.light_energy / 0.35, 0.0, 1.0)
	_post(&"shafts", shafts_max * pw * (1.0 - _t) * smoothstep(0.1, 0.6, facing))


func _slow_tick() -> void:
	_sun = null
	var best := 0.0
	for l in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		var dl := l as DirectionalLight3D
		if dl.is_visible_in_tree() and dl.light_energy > best:  # أقوى ضوء (شمس بالنهار، قمر بالليل)
			best = dl.light_energy
			_sun = dl
	_post(&"streak", _p["streak"])
	_post(&"bloom_strength", 0.15)
	_post(&"bloom_threshold", 0.8)
	if _speed_blur > 0.0:
		_post(&"speed_blur", _speed_blur)
	# fallback for scenes that don't call enhance_env themselves
	var env := get_viewport().find_world_3d().environment
	if env != null and not env.has_meta("gfx"):
		enhance_env(env)


# ---------------------------------------------------------------- reflection probe

func _setup_probe() -> void:
	_probe = ReflectionProbe.new()
	_probe.size = Vector3(70.0, 30.0, 70.0)
	_probe.box_projection = true
	_probe.interior = false
	_probe.intensity = 1.0
	_probe.blend_distance = 12.0
	_probe.mesh_lod_threshold = 8.0
	_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(_probe)


func _update_probe() -> void:
	if _probe == null or _capturing:
		return
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	if pl == null:
		return
	var pos := pl.global_position
	if pos.distance_to(_probe_last) > 14.0 or _probe_age > 10.0:
		_recapture(pos)


func _recapture(pos: Vector3) -> void:
	_capturing = true
	_probe_last = pos
	_probe_age = 0.0
	_fit_probe(pos + Vector3(0.0, 2.5, 0.0))
	_probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(_probe):
		_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_capturing = false


## Under a roof the probe box hugs the walls, so reflections line up with the station.
func _fit_probe(eye: Vector3) -> void:
	var roofed := not _ray(eye, Vector3.UP * 12.0).is_empty()
	_probe.interior = roofed
	if not roofed:
		_probe.size = Vector3(70.0, 30.0, 70.0)
		_probe.origin_offset = Vector3.ZERO
		_probe.global_position = eye
		return
	var lo := Vector3(_reach(eye, Vector3.LEFT, 30.0), _reach(eye, Vector3.DOWN, 8.0), _reach(eye, Vector3.FORWARD, 30.0))
	var hi := Vector3(_reach(eye, Vector3.RIGHT, 30.0), _reach(eye, Vector3.UP, 12.0), _reach(eye, Vector3.BACK, 30.0))
	_probe.size = lo + hi
	_probe.global_position = eye + (hi - lo) * 0.5
	_probe.origin_offset = (lo - hi) * 0.5


func _ray(from: Vector3, offset: Vector3) -> Dictionary:
	var world := get_viewport().find_world_3d()
	var q := PhysicsRayQueryParameters3D.create(from, from + offset)
	return world.direct_space_state.intersect_ray(q)


func _reach(from: Vector3, dir: Vector3, far: float) -> float:
	var hit := _ray(from, dir * far)
	if hit.is_empty():
		return far
	return maxf(from.distance_to(hit["position"]) + 0.1, 1.0)


# ---------------------------------------------------------------- lamps: halo + floor pool + real light

func _dress_lamp(mi: MeshInstance3D) -> void:
	if not auto_lamps or mi.mesh == null or mi.has_meta("gfx_lamp") or not mi.is_visible_in_tree():
		return
	mi.set_meta("gfx_lamp", true)
	if mi.mesh.get_surface_count() == 0 or _is_vehicle(mi):
		return
	var col := _lamp_color(mi.get_active_material(0))
	if col.a <= 0.0:
		return
	var box: AABB = mi.global_transform * mi.get_aabb()
	var width := box.get_longest_axis_size()
	if width > 4.0:
		return
	var pos := box.get_center()
	var hit := _ray(pos + Vector3.DOWN * (box.size.y * 0.5 + 0.05), Vector3.DOWN * 8.0)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7:
		return
	var floor_pos: Vector3 = hit["position"]
	var h := pos.y - floor_pos.y
	if h < 2.0 or _has_halo(mi.get_parent(), pos):
		return
	var halo := _glow_quad(col, clampf(width * 1.8, 0.9, 2.8), true)
	mi.add_child(halo)
	halo.global_position = pos
	var pool := _glow_quad(col, h * 1.5, false)
	mi.add_child(pool)
	pool.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), floor_pos + Vector3(0.0, 0.025, 0.0))
	var count := get_tree().get_nodes_in_group("gfx_lamp_light").size()
	if count >= int(_p["lamps"]):
		return
	var l := SpotLight3D.new()
	l.add_to_group("gfx_lamp_light")
	l.top_level = true
	l.light_color = Color(col.r, col.g, col.b)
	l.light_energy = 2.4
	l.light_specular = 1.0
	l.light_volumetric_fog_energy = 1.6
	l.spot_range = h + 3.0
	l.spot_angle = 68.0
	l.spot_angle_attenuation = 1.4
	l.shadow_enabled = _p["fog"] and count < 6
	l.distance_fade_enabled = true
	l.distance_fade_begin = 35.0
	l.distance_fade_length = 10.0
	mi.add_child(l)
	l.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), pos + Vector3.DOWN * (box.size.y * 0.5 + 0.05))


## alpha 0 = not a lamp
func _lamp_color(mat: Material) -> Color:
	var none := Color(0, 0, 0, 0)
	if mat is StandardMaterial3D:
		var s := mat as StandardMaterial3D
		if s.emission_enabled and s.emission_energy_multiplier >= 1.0 and s.emission.get_luminance() > 0.2:
			return Color(s.emission, 1.0)
	elif mat is ShaderMaterial:
		var m := mat as ShaderMaterial
		if m.shader == null or not m.shader.resource_path.ends_with("ps1_emissive.gdshader"):
			return none
		var cell: Variant = m.get_shader_parameter("cell_size")
		if cell != null and float(cell) > 0.0:
			return none
		var c: Variant = m.get_shader_parameter("emission_color")
		return Color(1.0, 0.85, 0.6) if c == null else Color(c as Color, 1.0)
	return none


func _has_halo(parent: Node, pos: Vector3) -> bool:
	for c in parent.get_children():
		var m := c as MeshInstance3D
		if m != null and m.material_override is ShaderMaterial \
				and (m.material_override as ShaderMaterial).shader == _glow_shader \
				and m.global_position.distance_to(pos) < 1.0:
			return true
	return false


func _glow_quad(col: Color, size: float, is_halo: bool) -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = _glow_shader
	mat.set_shader_parameter("glow_color", col)
	mat.set_shader_parameter("billboard", is_halo)
	mat.set_shader_parameter("intensity", 0.5 if is_halo else 0.16)
	mat.set_shader_parameter("hdr", 1.7 if is_halo else 1.0)
	mat.set_shader_parameter("flare_amount", 0.35 if is_halo else 0.0)
	mat.set_shader_parameter("soft_distance", 0.6 if is_halo else 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	mi.set_meta("gfx_lamp", true)
	mi.add_to_group("gfx_glow")   # SceneGfx hides halos + pools underground
	return mi


# ---------------------------------------------------------------- rain streaks

func _setup_rain() -> void:
	_rain_fx = GPUParticles3D.new()
	_rain_fx.amount = _p["rain_amount"]
	_rain_fx.lifetime = 0.75
	_rain_fx.local_coords = false
	_rain_fx.emitting = false
	_rain_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_fx.visibility_aabb = AABB(Vector3(-22, -26, -22), Vector3(44, 34, 44))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(18.0, 0.5, 18.0)
	pm.direction = Vector3(0.12, -1.0, 0.05)
	pm.spread = 2.0
	pm.initial_velocity_min = 26.0
	pm.initial_velocity_max = 32.0
	pm.gravity = Vector3(0.0, -8.0, 0.0)
	_rain_fx.process_material = pm
	var bm := BoxMesh.new()
	bm.size = Vector3(0.012, 0.6, 0.012)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.75, 0.82, 1.0, 0.35)
	bm.material = sm
	_rain_fx.draw_pass_1 = bm
	add_child(_rain_fx)


# ---------------------------------------------------------------- vehicles: clear-coat paint + glass

func _on_node_added(n: Node) -> void:
	if _parked or get_tree().root.has_meta("gfx_off"):
		return
	if n is MeshInstance3D:
		_queue.append([n, Engine.get_process_frames() + 3])


func _flush_queue() -> void:
	var done := 0
	while not _queue.is_empty() and done < 8:
		var item: Array = _queue[0]
		if Engine.get_process_frames() < int(item[1]):
			break
		_queue.pop_front()
		done += 1
		if is_instance_valid(item[0]):
			_tune_mesh(item[0] as MeshInstance3D)
			_dress_lamp(item[0] as MeshInstance3D)


func _tune_mesh(mi: MeshInstance3D) -> void:
	if mi.mesh == null or mi.has_meta("gfx") or not _is_vehicle(mi):
		return
	mi.set_meta("gfx", true)
	for i in mi.mesh.get_surface_count():
		var src := mi.get_active_material(i)
		if src == null:
			continue
		var dst := _enhanced(src)
		if dst != src:
			mi.set_surface_override_material(i, dst)


func _is_vehicle(mi: Node) -> bool:
	var n: Node = mi
	for i in 6:
		if n == null or n is CharacterBody3D:
			return false
		var nm := n.name.to_lower()
		for tk in VEHICLE_TOKENS:
			if nm.contains(tk):
				return true
		for seg in nm.split("_", false):
			if VEHICLE_WORDS.has(seg):
				return true
		n = n.get_parent()
	return false


func _has_any(s: String, words: Array) -> bool:
	for w in words:
		if s.contains(w):
			return true
	return false


func _enhanced(mat: Material) -> Material:
	if _mat_cache.has(mat):
		return _mat_cache[mat]
	var out: Material = mat
	if mat is StandardMaterial3D:
		var s := mat as StandardMaterial3D
		var nm := (s.resource_name + " " + s.resource_path).to_lower()
		var is_glass := _has_any(nm, GLASS_WORDS) or (s.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
				and s.albedo_color.a < 0.85 and not s.emission_enabled)
		if is_glass:
			var g := ShaderMaterial.new()
			g.shader = _glass_shader
			var c := s.albedo_color
			g.set_shader_parameter("tint", Color(c.r * 0.3, c.g * 0.3, c.b * 0.3, 1.0))
			out = g
		elif not s.emission_enabled and not _has_any(nm, SKIP_WORDS):
			var d := s.duplicate() as StandardMaterial3D
			d.metallic = maxf(d.metallic, 0.35)
			d.roughness = minf(d.roughness, 0.32)
			d.clearcoat_enabled = true
			d.clearcoat = 0.9
			d.clearcoat_roughness = 0.1
			out = d
	elif mat is ShaderMaterial:
		var sh := mat as ShaderMaterial
		if sh.shader != null and sh.shader.resource_path.ends_with("ps1_lit.gdshader"):
			var d2 := sh.duplicate() as ShaderMaterial
			d2.set_shader_parameter("metallic", 0.35)
			d2.set_shader_parameter("roughness", 0.3)
			d2.set_shader_parameter("specular_strength", 1.1)
			out = d2
	_mat_cache[mat] = out
	return out
