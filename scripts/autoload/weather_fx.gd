extends Node
## Weather system. Created by Gfx (path /root/Gfx/WeatherFX on every peer). Visual + audio only.
## Host owns the weather and replicates it (kind + seed). Everything else is simulated locally.
##   wind    : drifting direction + gusts. Slants the rain, drives clouds, debris, sand, mist and the wind sound
##   rain    : drizzle -> rain -> storm. Streaks slanted by the wind, ground splashes, roofs stop the rain
##   fog     : depth fog + volumetric fog (fog) and ground mist banks that drift with the wind (mist)
##   storm   : lightning (flash, sky flash, screen pulse) with distance-delayed thunder
##   dust    : sand streaks (Cairo khamsin)
##   audio   : synthesised rain / wind / thunder on a "Weather" bus, muffled under roofs
##   auto    : the host walks a weather "front" chain (clear -> cloudy -> drizzle -> rain -> storm ...)
## Underground everything stops (PostFX grade > 0.5). The scene's own sky is never replaced (sky_night_cairo only as a fallback).
## API: WeatherFX.change("storm", 8.0)  (host)  |  get_wind() -> Vector3 m/s  |  wind_strength 0..1.2  |  rain_amount 0..1
## Keys: ] next weather, [ previous (host/offline)  |  \\ motion blur on/off

signal weather_changed(kind: String)

const ORDER: Array[String] = ["clear", "cloudy", "mist", "windy", "damp", "drizzle", "rain", "storm", "fog", "dust"]

## Defaults. A preset only lists what differs.
## cloud, fog (depth density), fog_col, vol (volumetric density), tint + tint_amt (sky colour), stars, moon (light energy),
## wind 0..1, rain 0..1, mist (ground banks) 0..1, dust 0..1, bolt (lightning rate) 0..1
const BASE := {
	"cloud": 0.4, "fog": 0.5, "fog_col": Color(0.07, 0.1, 0.22), "vol": 0.008,
	"tint": Color(0.1, 0.16, 0.4), "tint_amt": 0.0, "stars": 2.4, "moon": 0.45,
	"wind": 0.1, "rain": 0.0, "mist": 0.0, "dust": 0.0, "bolt": 0.0,
}
const LOOK := {
	"clear": {"cloud": 0.25, "wind": 0.12},
	"cloudy": {"cloud": 0.75, "fog": 0.6, "fog_col": Color(0.14, 0.13, 0.18), "vol": 0.01,
		"tint": Color(0.2, 0.18, 0.26), "tint_amt": 0.35, "stars": 0.6, "moon": 0.25, "wind": 0.3},
	"mist": {"cloud": 0.5, "fog": 0.64, "fog_col": Color(0.16, 0.2, 0.3), "vol": 0.02,
		"tint": Color(0.2, 0.24, 0.36), "tint_amt": 0.3, "stars": 0.8, "moon": 0.3, "wind": 0.06, "mist": 0.85},
	"windy": {"cloud": 0.6, "fog": 0.55, "fog_col": Color(0.1, 0.12, 0.2), "vol": 0.008,
		"tint": Color(0.16, 0.2, 0.3), "tint_amt": 0.2, "stars": 1.4, "moon": 0.35, "wind": 0.85},
	"damp": {"cloud": 0.45, "fog": 0.6, "fog_col": Color(0.08, 0.11, 0.23), "vol": 0.011,
		"tint": Color(0.12, 0.16, 0.34), "tint_amt": 0.1, "stars": 1.8, "moon": 0.4, "wind": 0.15},
	"drizzle": {"cloud": 0.8, "fog": 0.66, "fog_col": Color(0.1, 0.13, 0.21), "vol": 0.013,
		"tint": Color(0.12, 0.15, 0.26), "tint_amt": 0.45, "stars": 0.2, "moon": 0.15, "wind": 0.22, "rain": 0.35, "mist": 0.25},
	"rain": {"cloud": 0.9, "fog": 0.72, "fog_col": Color(0.12, 0.15, 0.23), "vol": 0.016,
		"tint": Color(0.13, 0.16, 0.26), "tint_amt": 0.55, "stars": 0.0, "moon": 0.0, "wind": 0.45, "rain": 0.75, "mist": 0.15},
	"storm": {"cloud": 1.0, "fog": 0.82, "fog_col": Color(0.09, 0.11, 0.18), "vol": 0.02,
		"tint": Color(0.08, 0.09, 0.16), "tint_amt": 0.7, "stars": 0.0, "moon": 0.0, "wind": 0.95, "rain": 1.0, "bolt": 1.0},
	"fog": {"cloud": 0.5, "fog": 0.96, "fog_col": Color(0.3, 0.33, 0.42), "vol": 0.035,
		"tint": Color(0.3, 0.32, 0.42), "tint_amt": 0.6, "stars": 0.0, "moon": 0.2, "wind": 0.04, "mist": 1.0},
	"dust": {"cloud": 0.6, "fog": 0.9, "fog_col": Color(0.42, 0.27, 0.13), "vol": 0.028,
		"tint": Color(0.45, 0.28, 0.12), "tint_amt": 0.75, "stars": 0.0, "moon": 0.0, "wind": 0.9, "dust": 1.0, "mist": 0.3},
}
## What follows what, weighted. Fronts build and fade instead of jumping.
const NEXT := {
	"clear": {"clear": 1, "cloudy": 3, "mist": 2, "windy": 1},
	"cloudy": {"clear": 2, "windy": 1, "damp": 2, "drizzle": 2, "fog": 1},
	"mist": {"clear": 2, "cloudy": 2, "fog": 2},
	"windy": {"clear": 2, "cloudy": 2, "dust": 1, "drizzle": 1},
	"damp": {"cloudy": 2, "drizzle": 3, "mist": 1, "clear": 1},
	"drizzle": {"rain": 3, "damp": 2, "cloudy": 1},
	"rain": {"storm": 2, "drizzle": 3, "cloudy": 1, "windy": 1},
	"storm": {"rain": 4, "drizzle": 1},
	"fog": {"mist": 3, "cloudy": 2, "clear": 1},
	"dust": {"windy": 3, "clear": 2, "cloudy": 1},
}

var auto_cycle: bool = true
var blur_enabled: bool = false   ## زرار \\ يشغله. مقفول افتراضيًا (كوب بيقرا screen+depth كل فريم، مشتبه في الكراش)
var use_rain_collider: bool = false   ## HeightField collider بيصوّر المشهد من فوق كل ما الكاميرا تتحرك: مشتبه في كراش الدرايفر
var blur_strength: float = 0.55
var kind: String = "damp"
var wind_strength: float = 0.0     ## 0..1.2 (base wind + gusts)
var wind_dir: Vector2 = Vector2.RIGHT   ## unit vector on the XZ plane (x, z)
var rain_amount: float = 0.0       ## 0..1 as felt by the player (0 underground)

var _gfx: Node
var _presets: Dictionary = {}
var _cur: Dictionary = {}
var _from: Dictionary = {}
var _to: Dictionary = {}
var _blend: float = 1.0
var _blend_time: float = 6.0
var _next_change: float = 90.0
var _seed: int = 1
var _wind_ang: float = 0.0
var _t: float = 0.0
var _noise := FastNoiseLite.new()
var _active: bool = true
var _under: bool = false
var _roofed: bool = false
var _roof_t: float = 0.0
var _low: bool = false

var _quad: MeshInstance3D
var _blur_mat: ShaderMaterial
var _prev_xform: Transform3D
var _moon: DirectionalLight3D
var _sky: Sky
var _bolt: DirectionalLight3D
var _flash: float = 0.0
var _bolt_in: float = 6.0
var _rain: GPUParticles3D
var _splash: GPUParticles3D
var _mist: GPUParticles3D
var _mist_mat: StandardMaterial3D
var _debris: GPUParticles3D
var _dust: GPUParticles3D
var _collider: GPUParticlesCollisionHeightField3D
var _rain_snd: AudioStreamPlayer
var _wind_snd: AudioStreamPlayer
var _thunder: AudioStreamPlayer
var _thunders: Array[AudioStreamWAV] = []


func _ready() -> void:
	_gfx = get_parent()
	if _gfx.get("default_weather") == null:
		# stray copy (added as Autoload or placed in a scene): Gfx creates the real one
		set_process(false)
		set_process_unhandled_key_input(false)
		queue_free()
		return
	_low = RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
	for k: String in LOOK:
		_presets[k] = (BASE as Dictionary).merged(LOOK[k], true)
	kind = _gfx.get("default_weather")
	if not _presets.has(kind):
		kind = "damp"
	_cur = (_presets[kind] as Dictionary).duplicate()
	_from = _cur.duplicate()
	_to = _presets[kind]
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.05
	_setup_bus()
	_setup_blur()
	_setup_rain()
	_setup_splash()
	_setup_mist()
	_setup_debris()
	_setup_dust()
	_rain_snd = _player(_synth(2.0, 0.55, false), -60.0)
	_wind_snd = _player(_synth(3.0, 0.04, false), -60.0)
	_thunder = _player(null, -4.0)
	_bolt = DirectionalLight3D.new()
	_bolt.rotation_degrees = Vector3(-55.0, 40.0, 0.0)
	_bolt.light_color = Color(0.75, 0.82, 1.0)
	_bolt.light_energy = 0.0
	_bolt.visible = false
	add_child(_bolt)
	multiplayer.peer_connected.connect(_on_peer_connected)


# ---------------------------------------------------------------- control

## Host (or offline) only.
func change(to: String, time: float = 6.0) -> void:
	if _presets.has(to) and multiplayer.is_server():
		_apply_kind.rpc(to, time, randi())


@rpc("authority", "call_local", "reliable")
func _apply_kind(to: String, time: float, new_seed: int) -> void:
	if not _presets.has(to):
		return
	kind = to
	print("[Weather] ", to)
	_from = _cur.duplicate()
	_to = _presets[to]
	_blend = 0.0
	_blend_time = maxf(time, 0.01)
	_seed = new_seed
	_noise.seed = new_seed
	_wind_ang = float(new_seed % 628) / 100.0
	_gfx.call("set_weather", to, _blend_time)
	weather_changed.emit(to)


func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		_apply_kind.rpc_id(id, kind, 0.5, _seed)


## SceneGfx pauses the weather in scenes that have none (menus, indoor levels).
func set_active(on: bool) -> void:
	_active = on
	set_process(on)
	if not on:
		_effects_off()


## Wind in m/s on the XZ plane (x, 0, z). For props, particles, flags, ...
func get_wind() -> Vector3:
	return Vector3(wind_dir.x, 0.0, wind_dir.y) * wind_strength * 14.0


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	# F7/F8/F9/F10 محجوزين للإديتور (Pause/Stop/Breakpoint/Step) فاستخدمنا ] [ \\
	if k.keycode == KEY_BRACKETRIGHT or k.keycode == KEY_BRACKETLEFT:
		var step := -1 if k.keycode == KEY_BRACKETLEFT else 1
		change(ORDER[(ORDER.find(kind) + step + ORDER.size()) % ORDER.size()], 3.0)
	elif k.keycode == KEY_BACKSLASH:
		blur_enabled = not blur_enabled


func _next_kind() -> String:
	var w: Dictionary = NEXT.get(kind, NEXT["clear"])
	var total := 0.0
	for k: String in w:
		total += float(w[k])
	var r := randf() * total
	for k: String in w:
		r -= float(w[k])
		if r <= 0.0:
			return k
	return "clear"


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	_t += delta
	if auto_cycle and multiplayer.is_server():
		_next_change -= delta
		if _next_change <= 0.0:
			_next_change = randf_range(90.0, 180.0)
			change(_next_kind(), randf_range(10.0, 20.0))
	_blend = minf(_blend + delta / _blend_time, 1.0)
	var k := smoothstep(0.0, 1.0, _blend)
	for key: String in BASE:
		var a: Variant = _from[key]
		var b: Variant = _to[key]
		_cur[key] = (a as Color).lerp(b as Color, k) if a is Color else lerpf(float(a), float(b), k)
	_update_wind()
	var under := float(PostFX.get("_base_t")) > 0.5
	if under != _under:
		_under = under
		if under:
			_effects_off()
	_lightning(delta)
	if _under:
		rain_amount = 0.0
		return
	_apply_sky()
	_update_fx(delta)
	_sounds()


func _update_wind() -> void:
	var base := float(_cur["wind"])
	var g := _noise.get_noise_1d(_t * 6.0) * 0.5 + 0.5
	wind_strength = clampf(base * 0.65 + g * g * (0.1 + base * 0.55), 0.0, 1.2)
	var ang := _wind_ang + _noise.get_noise_1d(_t * 2.0 + 500.0) * 0.7
	wind_dir = Vector2(cos(ang), sin(ang))


func _update_fx(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_quad.visible = false
		return
	_update_blur(cam, delta)
	var cp := cam.global_position
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	var ground := pl.global_position.y if pl != null else cp.y - 2.5
	_roof_t -= delta
	if _roof_t <= 0.0:
		_roof_t = 0.25
		_roofed = pl != null and _has_roof(pl.global_position + Vector3.UP * 1.7)
	var w3 := Vector3(wind_dir.x, 0.0, wind_dir.y)

	# rain: streaks slanted by the wind, splashes on the ground (not under a roof)
	rain_amount = float(_cur["rain"])
	_rain.global_position = cp + Vector3(0.0, 12.0, 0.0)
	_set_emit(_rain, rain_amount > 0.03)
	_rain.amount_ratio = clampf(rain_amount, 0.05, 1.0)
	var rpm := _rain.process_material as ParticleProcessMaterial
	rpm.direction = Vector3(w3.x * wind_strength * 0.45, -1.0, w3.z * wind_strength * 0.45)
	rpm.scale_min = lerpf(0.45, 0.9, rain_amount)
	rpm.scale_max = lerpf(0.7, 1.15, rain_amount)
	_splash.global_position = Vector3(cp.x, ground + 0.04, cp.z)
	_set_emit(_splash, rain_amount > 0.08 and not _roofed)
	_splash.amount_ratio = clampf(rain_amount, 0.1, 1.0)

	# mist banks drifting along the wind
	var mist := float(_cur["mist"])
	_mist.global_position = Vector3(cp.x, ground + 0.5, cp.z)
	_set_emit(_mist, mist > 0.03)
	_mist.amount_ratio = clampf(mist, 0.05, 1.0)
	var mpm := _mist.process_material as ParticleProcessMaterial
	mpm.direction = w3
	mpm.initial_velocity_min = 0.2 + wind_strength * 1.5
	mpm.initial_velocity_max = 0.6 + wind_strength * 3.0
	var fc := _cur["fog_col"] as Color
	_mist_mat.albedo_color = Color(clampf(fc.r * 1.8 + 0.05, 0.0, 1.0), clampf(fc.g * 1.8 + 0.05, 0.0, 1.0),
			clampf(fc.b * 1.8 + 0.06, 0.0, 1.0), 0.2 * clampf(mist, 0.0, 1.0))

	# debris (paper, leaves) when it gets windy
	var dw := clampf((wind_strength - 0.3) / 0.6, 0.0, 1.0)
	_debris.global_position = cp - w3 * 7.0 + Vector3(0.0, 1.5, 0.0)
	_set_emit(_debris, dw > 0.02)
	_debris.amount_ratio = clampf(dw, 0.05, 1.0)
	var dpm := _debris.process_material as ParticleProcessMaterial
	dpm.direction = Vector3(w3.x, 0.12, w3.z)
	dpm.initial_velocity_min = 2.0 + wind_strength * 5.0
	dpm.initial_velocity_max = 4.0 + wind_strength * 10.0

	# sand streaks (khamsin)
	var dust := float(_cur["dust"])
	_dust.global_position = cp - w3 * 8.0 + Vector3(0.0, 2.0, 0.0)
	_set_emit(_dust, dust > 0.05)
	_dust.amount_ratio = clampf(dust, 0.05, 1.0)
	var upm := _dust.process_material as ParticleProcessMaterial
	upm.direction = Vector3(w3.x, 0.02, w3.z)
	upm.initial_velocity_min = 8.0 + wind_strength * 4.0
	upm.initial_velocity_max = 14.0 + wind_strength * 6.0


func _set_emit(p: GPUParticles3D, on: bool) -> void:
	if p.emitting != on:
		p.emitting = on


func _has_roof(from: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 14.0, 1)
	return not get_viewport().find_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _effects_off() -> void:
	for p: GPUParticles3D in [_rain, _splash, _mist, _debris, _dust]:
		if p != null:
			p.emitting = false
	if _quad != null:
		_quad.visible = false
	if _bolt != null:
		_bolt.visible = false
	for s: AudioStreamPlayer in [_rain_snd, _wind_snd]:
		if s != null:
			s.volume_db = -80.0
	rain_amount = 0.0


# ---------------------------------------------------------------- sky + fog

## The scene's own sky stays. Only a scene without any sky gets the night-Cairo shader.
func _install_sky(env: Environment) -> void:
	if _sky == null:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/sky_night_cairo.gdshader") as Shader
		_sky = Sky.new()
		_sky.sky_material = mat
		_sky.radiance_size = Sky.RADIANCE_SIZE_128
		_sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = _sky
	env.background_mode = Environment.BG_SKY


func _apply_sky() -> void:
	var cam := get_viewport().get_camera_3d()
	var env := get_viewport().find_world_3d().environment
	if cam != null and cam.environment != null:
		env = cam.environment
	if env == null:
		return
	if env.sky == null or env.background_mode != Environment.BG_SKY:
		_install_sky(env)
	var dens := float(_cur["fog"])
	var thick := clampf((dens - 0.5) / 0.46, 0.0, 1.0)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_density = dens
	env.fog_depth_begin = lerpf(28.0, 6.0, thick)
	env.fog_depth_end = lerpf(280.0, 80.0, thick)
	env.fog_depth_curve = 0.9
	env.fog_light_color = _cur["fog_col"]
	env.fog_sky_affect = clampf((dens - 0.7) * 2.0, 0.0, 0.55)
	env.volumetric_fog_density = float(_cur["vol"])
	env.background_energy_multiplier = 1.0 + _flash * 3.0
	env.glow_intensity = lerpf(0.32, 0.55, thick)   # lamps bloom more in fog
	if _moon == null or not is_instance_valid(_moon):
		_moon = get_tree().root.find_child("Moonlight", true, false) as DirectionalLight3D
	if _moon != null:
		_moon.light_energy = float(_cur["moon"])
	var m := env.sky.sky_material as ShaderMaterial
	if m == null or m.shader == null or not m.shader.resource_path.ends_with("sky_night_cairo.gdshader"):
		return
	if _moon != null:
		m.set_shader_parameter("moon_dir", _moon.global_transform.basis.z)
	var consts: Dictionary = (_gfx.get_script() as Script).get_script_constant_map()
	var mood: Dictionary = consts["MOODS"][_gfx.get("default_mood")]
	for key: String in ["zenith_color", "mid_color", "horizon_color"]:
		m.set_shader_parameter(key, (mood[key] as Color).lerp(_cur["tint"], float(_cur["tint_amt"])))
	m.set_shader_parameter("cloud_cover", float(_cur["cloud"]))
	m.set_shader_parameter("cloud_speed", 0.004 + wind_strength * 0.02)
	m.set_shader_parameter("star_brightness", float(_cur["stars"]) * 0.5)


# ---------------------------------------------------------------- lightning + thunder

func _lightning(delta: float) -> void:
	_flash = maxf(_flash - delta * 4.0, 0.0)
	var rate := float(_cur["bolt"])
	if rate > 0.1 and not _under:
		_bolt_in -= delta
		if _bolt_in <= 0.0:
			_bolt_in = randf_range(5.0, 14.0) / rate
			_strike()
	var flicker := _flash * (1.0 if randf() > 0.3 else 0.35)
	_bolt.visible = flicker > 0.01 and not _under
	_bolt.light_energy = flicker * 2.5


func _strike() -> void:
	_bolt.rotation_degrees = Vector3(randf_range(-70.0, -40.0), randf_range(0.0, 360.0), 0.0)
	_flash = 1.0
	PostFX.pulse(Color(0.75, 0.82, 1.0), 0.22, 0.18)
	if randf() < 0.6:   # double flash
		get_tree().create_timer(randf_range(0.1, 0.18)).timeout.connect(func() -> void: _flash = 0.85)
	var dist := randf_range(0.3, 3.5)   # seconds until the thunder arrives: far strikes are late and quiet
	get_tree().create_timer(dist).timeout.connect(func() -> void:
		if _under:
			return
		_thunder.stream = _thunder_stream()
		_thunder.volume_db = -3.0 - dist * 2.5
		_thunder.pitch_scale = randf_range(0.85, 1.1)
		_thunder.play())


func _thunder_stream() -> AudioStreamWAV:
	if _thunders.size() < 3:
		_thunders.append(_synth(randf_range(2.8, 4.2), randf_range(0.012, 0.03), true))
		return _thunders[-1]
	return _thunders.pick_random()


# ---------------------------------------------------------------- audio

func _setup_bus() -> void:
	if AudioServer.get_bus_index("Weather") != -1:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, "Weather")
	AudioServer.set_bus_send(idx, "Master")
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(idx, lp)


func _sounds() -> void:
	var roof := 0.45 if _roofed else 1.0
	_rain_snd.volume_db = linear_to_db(maxf(rain_amount * 0.35 * roof, 0.001))
	_rain_snd.pitch_scale = 0.9 + rain_amount * 0.25
	_wind_snd.volume_db = linear_to_db(maxf(wind_strength * wind_strength * 0.6 * roof, 0.001))
	_wind_snd.pitch_scale = 0.8 + wind_strength * 0.5
	var idx := AudioServer.get_bus_index("Weather")
	if idx != -1 and AudioServer.get_bus_effect_count(idx) > 0:
		var lp := AudioServer.get_bus_effect(idx, 0) as AudioEffectLowPassFilter
		lp.cutoff_hz = lerpf(lp.cutoff_hz, 1100.0 if _roofed else 20000.0, 0.12)


## Synthesised sounds, so no audio files are needed. soft: smaller = deeper.
func _synth(seconds: float, soft: float, one_shot: bool) -> AudioStreamWAV:
	var rate := 22050
	var n := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var v := 0.0
	var gain := 0.5 / sqrt(soft)
	for i in n:
		v += (randf_range(-1.0, 1.0) - v) * soft
		var env := 1.0
		if one_shot:
			var t := float(i) / float(n)
			env = minf(t * 25.0, 1.0) * pow(1.0 - t, 2.0) * (0.7 + 0.3 * sin(t * 40.0))
		data.encode_s16(i * 2, int(clampf(v * gain * env, -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = data
	if not one_shot:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = n
	return s


func _player(stream: AudioStreamWAV, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db
	p.bus = "Weather"
	add_child(p)
	if stream != null and stream.loop_mode != AudioStreamWAV.LOOP_DISABLED:
		p.play()
	return p


# ---------------------------------------------------------------- motion blur

func _setup_blur() -> void:
	_blur_mat = ShaderMaterial.new()
	_blur_mat.shader = load("res://shaders/motion_blur.gdshader") as Shader
	_blur_mat.render_priority = -128
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.material = _blur_mat
	_quad = MeshInstance3D.new()
	_quad.mesh = quad
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.extra_cull_margin = 16384.0
	_quad.set_meta("gfx_lamp", true)
	add_child(_quad)


func _update_blur(cam: Camera3D, delta: float) -> void:
	var now := cam.global_transform
	var proj := cam.get_camera_projection()
	_quad.global_position = now.origin - now.basis.z
	var cut := now.origin.distance_to(_prev_xform.origin) > 3.0
	_quad.visible = blur_enabled and not cut
	_blur_mat.set_shader_parameter("cur_vp", proj * Projection(now.affine_inverse()))
	_blur_mat.set_shader_parameter("prev_vp", proj * Projection(_prev_xform.affine_inverse()))
	# same shutter length at any frame rate
	_blur_mat.set_shader_parameter("strength", blur_strength * clampf((1.0 / 60.0) / maxf(delta, 0.001), 0.25, 2.0))
	_prev_xform = now


# ---------------------------------------------------------------- particle systems

func _particles(amount: int, life: float, aabb_half: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-aabb_half, -aabb_half, -aabb_half), Vector3(aabb_half, aabb_half, aabb_half) * 2.0)
	p.set_meta("gfx_lamp", true)
	add_child(p)
	return p


func _fade_ramp(peak: float = 1.0) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, peak), Color(1, 1, 1, peak), Color(1, 1, 1, 0)])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


func _setup_rain() -> void:
	# Gfx made its own rain streaks: this system replaces them (slant, splashes, roofs, every GPU tier)
	var old := _gfx.get("_rain_fx") as GPUParticles3D
	if old != null:
		_gfx.set("_rain_fx", null)
		old.queue_free()
	_rain = _particles(700 if _low else 2400, 0.75, 24.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(18.0, 0.5, 18.0)
	pm.direction = Vector3(0.0, -1.0, 0.0)
	pm.spread = 2.0
	pm.initial_velocity_min = 26.0
	pm.initial_velocity_max = 32.0
	pm.gravity = Vector3(0.0, -8.0, 0.0)
	pm.particle_flag_align_y = true   # streaks follow the slant
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT if use_rain_collider else ParticleProcessMaterial.COLLISION_DISABLED   # roofs stop the rain
	_rain.process_material = pm
	_rain.collision_base_size = 0.1
	var bm := BoxMesh.new()
	bm.size = Vector3(0.012, 0.6, 0.012)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.75, 0.82, 1.0, 0.35)
	bm.material = sm
	_rain.draw_pass_1 = bm
	if not use_rain_collider:
		return
	_collider = GPUParticlesCollisionHeightField3D.new()
	_collider.size = Vector3(48.0, 30.0, 48.0)
	_collider.follow_camera_enabled = true
	_collider.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	add_child(_collider)


func _setup_splash() -> void:
	_splash = _particles(150 if _low else 420, 0.35, 16.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(12.0, 0.02, 12.0)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 55.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3(0.0, -9.0, 0.0)
	pm.color_ramp = _fade_ramp(1.0)
	_splash.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(0.7, 0.82, 1.0, 0.55)
	q.material = m
	_splash.draw_pass_1 = q


func _setup_mist() -> void:
	_mist = _particles(18 if _low else 44, 16.0, 40.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(30.0, 0.7, 30.0)
	pm.direction = Vector3(1.0, 0.0, 0.0)
	pm.spread = 8.0
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 0.9
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.8
	pm.scale_max = 1.5
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.3
	pm.turbulence_noise_scale = 1.2
	pm.color_ramp = _fade_ramp(1.0)
	_mist.process_material = pm
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.4), Color(1, 1, 1, 0)])
	tex.gradient = g
	_mist_mat = StandardMaterial3D.new()
	_mist_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mist_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mist_mat.albedo_texture = tex
	_mist_mat.vertex_color_use_as_albedo = true
	_mist_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mist_mat.proximity_fade_enabled = true       # soft where it touches geometry
	_mist_mat.proximity_fade_distance = 1.5
	_mist_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA   # never a wall in the camera's face
	_mist_mat.distance_fade_min_distance = 1.0
	_mist_mat.distance_fade_max_distance = 4.0
	var q := QuadMesh.new()
	q.size = Vector2(9.0, 9.0)
	q.material = _mist_mat
	_mist.draw_pass_1 = q


func _setup_debris() -> void:
	_debris = _particles(30 if _low else 90, 6.0, 30.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(3.0, 1.6, 14.0)
	pm.direction = Vector3(1.0, 0.12, 0.0)
	pm.spread = 14.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 8.0
	pm.gravity = Vector3(0.0, -0.6, 0.0)
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	pm.angular_velocity_min = -240.0
	pm.angular_velocity_max = 240.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_noise_scale = 1.8
	var pal := Gradient.new()   # paper, dry leaf, plastic bag
	pal.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	pal.colors = PackedColorArray([Color(0.62, 0.6, 0.52), Color(0.4, 0.33, 0.18), Color(0.55, 0.57, 0.62)])
	var pt := GradientTexture1D.new()
	pt.gradient = pal
	pm.color_initial_ramp = pt
	_debris.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.13, 0.09)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.9
	q.material = m
	_debris.draw_pass_1 = q


func _setup_dust() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(4.0, 4.0, 20.0)
	pm.direction = Vector3(1.0, 0.02, 0.25)
	pm.spread = 6.0
	pm.initial_velocity_min = 9.0
	pm.initial_velocity_max = 16.0
	pm.gravity = Vector3.ZERO
	pm.particle_flag_align_y = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.75, 0.55, 0.3, 0.35)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.22, 0.015, 0.015)
	mesh.material = mat
	_dust = _particles(500 if _low else 1400, 2.0, 40.0)
	_dust.process_material = pm
	_dust.draw_pass_1 = mesh
