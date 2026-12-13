extends Node3D
# Sky, sun, fog, rain, lightning, reflections, post-processing and graphics quality.

const R := preload("res://scripts/vehicle/road_path.gd")
const NAMES := ["Clear", "Cloudy", "Rain", "Storm", "Fog"]
# cloud cover, rain, fog density, volumetric density
const PRESETS := [
	[0.35, 0.0, 0.0011, 0.006],
	[0.72, 0.0, 0.0018, 0.010],
	[0.90, 0.65, 0.0032, 0.014],
	[1.00, 1.0, 0.0050, 0.018],
	[0.65, 0.0, 0.0150, 0.050],
]
const QUALITY := ["Low", "High", "Ultra"]

var car: Node3D
var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var attrs: CameraAttributesPractical
var post_mat: ShaderMaterial
var rain: GPUParticles3D
var rain_mat: ParticleProcessMaterial
var probe: ReflectionProbe

var mode := -1            # -1 = automatic
var auto_mode := 0
var auto_t := 90.0
var cloud := 0.35
var rain_amt := 0.0
var fog := 0.0011
var vfog := 0.006
var wetness := 0.0
var night := 0.0
var tunnel := 0.0
var flash := 0.0
var flash_t := 6.0
var horizon := Color(0.55, 0.72, 0.92)
var cloud_off := Vector2.ZERO
var quality := 1
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.randomize()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/vehicle/sky.gdshader")
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.fog_enabled = true
	env.fog_sky_affect = 0.15
	env.fog_aerial_perspective = 0.35
	env.volumetric_fog_length = 140.0
	env.volumetric_fog_anisotropy = 0.65
	env.volumetric_fog_ambient_inject = 0.1
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	attrs = CameraAttributesPractical.new()
	attrs.dof_blur_far_distance = 110.0
	attrs.dof_blur_far_transition = 140.0
	attrs.dof_blur_amount = 0.045
	we.camera_attributes = attrs
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.2
	sun.light_angular_distance = 0.9   # softer, PS2-era long shadows
	sun.shadow_normal_bias = 1.4
	add_child(sun)

	_make_rain()

	probe = ReflectionProbe.new()
	probe.size = Vector3(70, 30, 70)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.max_distance = 120.0
	probe.intensity = 0.8
	add_child(probe)

## `layer` null = this scene uses the project-wide PostFX autoload instead of the
## bundled post shader (one post stack only, so the PS1 grade is never applied twice).
func setup(c: Node3D, camera: Camera3D, layer: CanvasLayer = null) -> void:
	car = c
	cam = camera
	if layer != null:
		var rect := ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		post_mat = ShaderMaterial.new()
		post_mat.shader = load("res://shaders/vehicle/post.gdshader")
		rect.material = post_mat
		layer.add_child(rect)
	set_quality(quality)

func set_quality(q: int) -> void:
	quality = q
	env.glow_enabled = q >= 1                 # the bloom pass is the first thing to cost frames
	env.ssao_enabled = q >= 1
	env.ssao_intensity = 2.2
	env.ssr_enabled = q >= 1
	env.ssr_max_steps = 96 if q == 2 else 48
	env.ssr_fade_out = 2.5
	env.volumetric_fog_enabled = q >= 1
	env.ssil_enabled = q >= 2
	env.sdfgi_enabled = q >= 2
	env.sdfgi_use_occlusion = true
	env.sdfgi_max_distance = 200.0
	attrs.dof_blur_far_enabled = q >= 1
	sun.directional_shadow_max_distance = [45.0, 140.0, 220.0][q]
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X if q >= 2 else Viewport.MSAA_DISABLED
	# the project PostFX already runs FXAA inside ps1_post.gdshader: never pay for it twice
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	rain.amount = [1200, 5000, 9000][q]
	probe.visible = q >= 1
	if post_mat != null:
		post_mat.set_shader_parameter("high_quality", q >= 1)

func cycle_mode() -> void:
	mode = mode + 1 if mode < NAMES.size() - 1 else -1

func current() -> int:
	return auto_mode if mode < 0 else mode

func label() -> String:
	return NAMES[current()] + (" (auto)" if mode < 0 else "")

func _make_rain() -> void:
	rain = GPUParticles3D.new()
	rain.lifetime = 0.8
	rain.preprocess = 0.8
	rain.local_coords = false
	rain.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	rain.visibility_aabb = AABB(Vector3(-60, -40, -60), Vector3(120, 80, 120))
	rain_mat = ParticleProcessMaterial.new()
	rain_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rain_mat.emission_box_extents = Vector3(28, 1, 28)
	rain_mat.direction = Vector3(0.06, -1, 0.02)
	rain_mat.spread = 2.0
	rain_mat.initial_velocity_min = 22.0
	rain_mat.initial_velocity_max = 28.0
	rain_mat.gravity = Vector3(0, -9.8, 0)
	rain.process_material = rain_mat
	var q := QuadMesh.new()
	q.size = Vector2(0.012, 0.75)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.7, 0.78, 0.9, 0.28)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	rain.draw_pass_1 = q
	rain.emitting = false
	add_child(rain)

func update(delta: float, tod: float, cam_vel: Vector3) -> void:
	if mode < 0:
		auto_t -= delta
		if auto_t <= 0.0:
			auto_mode = [0, 0, 1, 1, 2, 3, 4][rng.randi() % 7]
			auto_t = rng.randf_range(70.0, 150.0)
	var p: Array = PRESETS[current()]
	var k := 1.0 - exp(-delta * 0.35)
	var s := -car.global_position.z
	var w := R.biome_weights(s)
	var desert: float = w[R.DESERT]
	cloud = lerpf(cloud, p[0], k)
	rain_amt = move_toward(rain_amt, p[1], delta * 0.15)
	fog = lerpf(fog, p[2], k)
	vfog = lerpf(vfog, p[3], k)
	# roads get wet quickly and dry slowly
	if rain_amt > 0.05:
		wetness = minf(1.0, wetness + delta * rain_amt * 0.09)
	else:
		wetness = maxf(0.0, wetness - delta * 0.012)
	tunnel = R.tunnel_w(-cam.global_position.z)

	var angle := (tod - 6.0) * 15.0
	var elev := sin(deg_to_rad(angle))
	var day := smoothstep(-0.08, 0.25, elev)
	night = 1.0 - day
	var dusk := clampf(1.0 - absf(elev - 0.03) / 0.3, 0.0, 1.0)
	var overcast := smoothstep(0.55, 0.95, cloud)

	sun.rotation_degrees = Vector3(-angle, 35.0, 0.0)
	var sun_col := Color(1.0, 0.94, 0.84).lerp(Color(1.0, 0.5, 0.2), dusk)
	var moon := elev <= 0.0
	if moon:
		sun.rotation_degrees = Vector3(-(angle - 180.0), 35.0, 0.0)
	sun.light_color = Color(0.45, 0.55, 0.85) if moon else sun_col
	sun.light_energy = (0.32 if moon else clampf(elev * 3.0, 0.0, 1.5)) * (1.0 - overcast * 0.8)
	sun.light_volumetric_fog_energy = 1.0 + dusk * 2.0

	var top := Color(0.006, 0.012, 0.035).lerp(Color(0.13, 0.32, 0.75), day).lerp(Color(0.16, 0.2, 0.45), dusk * 0.7)
	var hor := Color(0.035, 0.05, 0.1).lerp(Color(0.55, 0.72, 0.92), day).lerp(Color(1.0, 0.45, 0.2), dusk * 0.85)
	var haze := Color(0.04, 0.05, 0.08).lerp(Color(0.42, 0.46, 0.52), day)
	top = top.lerp(haze * 0.7, overcast)
	hor = hor.lerp(haze, overcast)
	hor = hor.lerp(Color(0.9, 0.68, 0.42) * maxf(day, 0.08), desert * 0.45 * (1.0 - overcast))

	horizon = hor
	cloud_off += Vector2(0.004, 0.0015) * delta * (1.0 + rain_amt * 4.0)
	_lightning(delta)
	var sd := -Vector3(0, 0, -1).rotated(Vector3.RIGHT, deg_to_rad(-angle)).rotated(Vector3.UP, deg_to_rad(35.0))
	sky_mat.set_shader_parameter("top_color", top)
	sky_mat.set_shader_parameter("horizon_color", hor)
	sky_mat.set_shader_parameter("sun_color", sun_col)
	sky_mat.set_shader_parameter("sun_dir", sd)
	sky_mat.set_shader_parameter("cloud_cover", cloud)
	sky_mat.set_shader_parameter("night_amt", night)
	sky_mat.set_shader_parameter("cloud_offset", cloud_off)
	sky_mat.set_shader_parameter("flash", flash)
	# warm sodium haze over the city after dark (gone in the desert)
	var glow := Color(0.30, 0.19, 0.10) * night * (1.0 - overcast * 0.55) * lerpf(1.0, 0.25, desert)
	sky_mat.set_shader_parameter("city_glow", glow)

	env.fog_light_color = hor.darkened(tunnel * 0.85)
	env.fog_density = fog * (1.0 - tunnel * 0.7)
	env.fog_sky_affect = clampf(fog * 30.0, 0.05, 0.6)
	env.volumetric_fog_density = vfog * (1.0 - tunnel * 0.6) * (1.0 + dusk * 0.5)
	env.volumetric_fog_albedo = Color(0.9, 0.92, 0.95).lerp(Color(1.0, 0.75, 0.5), dusk)
	env.ambient_light_energy = lerpf(2.1, 1.0, day) * (1.0 - tunnel * 0.85) + flash * 1.5
	env.adjustment_saturation = 1.08 - overcast * 0.18
	env.adjustment_contrast = 1.04
	env.tonemap_exposure = lerpf(1.15, 1.0, day)

	RenderingServer.global_shader_parameter_set("wetness", wetness)
	RenderingServer.global_shader_parameter_set("rain_amt", rain_amt * (1.0 - R.tunnel_w(s)))
	RenderingServer.global_shader_parameter_set("night", night)

	rain.emitting = rain_amt > 0.03 and tunnel < 0.3
	rain.visible = tunnel < 0.3
	rain.amount_ratio = clampf(rain_amt, 0.05, 1.0)
	rain.global_position = cam.global_position + Vector3(cam_vel.x, 0, cam_vel.z) * 0.5 + Vector3(0, 11, 0)

	if probe.global_position.distance_to(car.global_position) > 35.0:
		probe.global_position = car.global_position + Vector3(0, 5, 0)
	_post(sd, elev, sun_col, overcast, dusk)

func _lightning(delta: float) -> void:
	flash = maxf(0.0, flash - delta * 4.0)
	if current() != 3:
		return
	flash_t -= delta
	if flash_t <= 0.0:
		flash = rng.randf_range(0.5, 1.2)
		flash_t = rng.randf_range(0.15, 0.3) if rng.randf() < 0.35 else rng.randf_range(4.0, 12.0)

func _post(sun_dir: Vector3, elev: float, sun_col: Color, overcast: float, dusk: float) -> void:
	if post_mat == null:
		return
	var speed: float = absf(car.speed_ms)
	post_mat.set_shader_parameter("speed_blur", smoothstep(14.0, 60.0, speed))
	var shafts := 0.0
	var ahead := cam.global_position + sun_dir * 1000.0
	if elev > -0.03 and not cam.is_position_behind(ahead):
		var size := cam.get_viewport().get_visible_rect().size
		var uv := cam.unproject_position(ahead) / size
		post_mat.set_shader_parameter("sun_uv", uv)
		shafts = (0.6 + dusk) * (1.0 - overcast) * (1.0 - tunnel) * smoothstep(1.1, 0.5, uv.distance_to(Vector2(0.5, 0.5)))
	post_mat.set_shader_parameter("shafts", shafts)
	post_mat.set_shader_parameter("shaft_color", sun_col)
	post_mat.set_shader_parameter("lens_rain", rain_amt * (1.0 - tunnel) * clampf(0.35 + speed / 80.0, 0.0, 0.8))
	post_mat.set_shader_parameter("night_amt", night)
