extends Node
## Graphics pack (autoload name: Gfx). Forward+ / PC only. Visual only, local on every peer.
## - Gfx.enhance_env(env): SSR (reflections), SSAO, SSIL, HDR glow on an Environment (maasra_level.gd calls it)
## - vehicles (car/microbus/tuktuk/taxi/train meshes) get clear-coat paint, glass windows get ps1_glass.gdshader
## - ReflectionProbe that follows the player (real reflections on glass / wet floor / metal)
## - weather: Gfx.set_weather("clear" | "damp" | "rain", time)  (wet floors + ripples + lens drops + rain streaks)
## - Gfx.set_speed_blur(0..1) for chases/dashes, light shafts toward the moon, neon streaks (via ps1_post)

var quality_override: String = ""   ## "low" | "high" | "" = auto
var default_weather: String = "damp"
var gloss_surface: float = 0.3      ## floor gloss outside
var gloss_under: float = 0.55       ## floor gloss in the metro (polished tiles)
var shafts_max: float = 0.4

const GLASS_SHADER := "res://shaders/ps1_glass.gdshader"
const VEHICLE_TOKENS := ["sedan", "microbus", "tuktuk", "taxi", "vehicle", "truck", "wagon", "train"]
const VEHICLE_WORDS := ["car", "bus"]
const GLASS_WORDS := ["glass", "window", "windshield", "windscreen"]
const SKIP_WORDS := ["tire", "tyre", "wheel", "rubber"]

const QUALITY := {
	"low": {"ssr": true, "ssr_steps": 24, "ssr_rq": RenderingServer.ENV_SSR_ROUGHNESS_QUALITY_LOW,
		"ssao_q": RenderingServer.ENV_SSAO_QUALITY_LOW, "ssil": false, "ssil_q": RenderingServer.ENV_SSIL_QUALITY_LOW,
		"probe": false, "rain_amount": 0, "streak": 0.12},
	"high": {"ssr": true, "ssr_steps": 64, "ssr_rq": RenderingServer.ENV_SSR_ROUGHNESS_QUALITY_MEDIUM,
		"ssao_q": RenderingServer.ENV_SSAO_QUALITY_MEDIUM, "ssil": true, "ssil_q": RenderingServer.ENV_SSIL_QUALITY_MEDIUM,
		"probe": true, "rain_amount": 1800, "streak": 0.25},
}

const WEATHER := {
	"clear": {"wet": 0.0, "rain": 0.0, "lens": 0.0},
	"damp": {"wet": 0.5, "rain": 0.0, "lens": 0.0},
	"rain": {"wet": 0.9, "rain": 1.0, "lens": 0.55},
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
var _sun: DirectionalLight3D
var _probe: ReflectionProbe
var _probe_last: Vector3 = Vector3(1e6, 0, 0)
var _probe_age: float = 99.0
var _capturing: bool = false
var _rain_fx: GPUParticles3D


func _ready() -> void:
	var q := quality_override
	if q == "":
		q = "low" if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU else "high"
	_p = QUALITY[q]
	_glass_shader = load(GLASS_SHADER) as Shader
	RenderingServer.environment_set_ssr_roughness_quality(_p["ssr_rq"])
	RenderingServer.environment_set_ssao_quality(_p["ssao_q"], true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(_p["ssil_q"], true, 0.5, 4, 50.0, 300.0)
	if _p["probe"]:
		_setup_probe()
	if _p["rain_amount"] > 0:
		_setup_rain()
	get_tree().node_added.connect(_on_node_added)
	for m in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		_queue.append([m, Engine.get_process_frames() + 3])
	await get_tree().process_frame
	await get_tree().process_frame
	_post(&"streak", _p["streak"])
	set_weather(default_weather, 0.01)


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
	e.glow_intensity = 0.45
	e.glow_strength = 1.0
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 1.0
	e.glow_hdr_scale = 2.0
	e.glow_hdr_luminance_cap = 12.0
	e.glow_normalized = false
	var lv := [0.0, 0.4, 1.0, 0.5, 0.8, 0.0, 0.0]
	for i in 7:
		e.set_glow_level(i, lv[i])
	e.set_meta("gfx", true)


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
	RenderingServer.global_shader_parameter_set("wet_level", _wet * (1.0 - 0.85 * _t))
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
	_post(&"shafts", shafts_max * (1.0 - _t) * smoothstep(0.1, 0.6, facing))


func _slow_tick() -> void:
	_sun = null
	for l in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		if (l as Node3D).is_visible_in_tree():
			_sun = l as DirectionalLight3D
			break
	_post(&"streak", _p["streak"])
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
	_probe.global_position = pos + Vector3(0.0, 2.5, 0.0)
	_probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(_probe):
		_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_capturing = false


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
