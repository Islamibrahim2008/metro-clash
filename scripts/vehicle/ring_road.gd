extends Node3D

const U := preload("res://scripts/vehicle/util.gd")
const R := preload("res://scripts/vehicle/road.gd")
const WG := preload("res://scripts/vehicle/world_gen.gd")
const CarS := preload("res://scripts/vehicle/car.gd")
const HudS := preload("res://scripts/vehicle/hud.gd")
const WeatherS := preload("res://scripts/vehicle/weather.gd")
const DL := preload("res://scripts/vehicle/drive_link.gd")
const FxS := preload("res://scripts/vehicle/fx.gd")
const DAY_MINUTES := 20.0   # full day/night cycle length in real minutes
const GFX_OFF := "gfx_off"  # root meta: project graphics autoloads stand down while this scene runs

## 0 = Low, 1 = High (original look), 2 = Ultra. Key O cycles it in game.
@export_range(0, 2) var graphics_quality: int = 1
@export var start_hour: float = 16.6

var car: CarS
var world: WG
var weather: WeatherS
var fx: FxS
var cam: Camera3D
var hud: HudS
var tod := 16.6
var cam_mode := 0
var lights_mode := 0
var odo := 0.0
var traffic_on := true
var cam_yaw := 0.0
var cam_dist := 6.0
var shake := 0.0
var handoff := {}        # set when we arrive from the walking game (return_scene, hour)
var lock_t := 0.0        # ignition delay before the player gets control
var exiting := false
var exit_hint: Label

func _enter_tree() -> void:
	# this scene owns its sky, fog, post and car paint: switch the project-wide graphics autoloads off
	get_tree().root.set_meta(GFX_OFF, true)
	_render_defaults()

func _exit_tree() -> void:
	var root := get_tree().root
	root.remove_meta(GFX_OFF)
	for g in ["wetness", "rain_amt", "night"]:
		RenderingServer.global_shader_parameter_set(g, 0.0)
	for a in ["Lighting", "Gfx", "PostFX"]:
		var n := root.get_node_or_null(a)
		if n != null and n.has_method("apply_globals"):
			n.call("apply_globals")

# engine defaults the drive scene was built and tuned with (project autoloads change them)
func _render_defaults() -> void:
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	RenderingServer.environment_set_volumetric_fog_volume_size(64, 64)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)
	RenderingServer.environment_set_ssr_roughness_quality(RenderingServer.ENV_SSR_ROUGHNESS_QUALITY_LOW)
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM, true, 0.5, 4, 50.0, 300.0)
	get_viewport().positional_shadow_atlas_size = 4096

func _ready() -> void:
	process_priority = 100   # run after the car so the camera never lags a frame
	U.setup_input()
	tod = start_hour
	weather = WeatherS.new()
	weather.quality = graphics_quality
	add_child(weather)
	car = CarS.new()
	add_child(car)
	car.reset_on_road(0.0)
	world = WG.new()
	add_child(world)
	world.setup(car)
	fx = FxS.new()
	fx.car = car
	add_child(fx)
	cam = Camera3D.new()
	cam.near = 0.2
	cam.far = 2500.0
	add_child(cam)
	cam.current = true
	var post_layer := CanvasLayer.new()
	post_layer.layer = 1
	add_child(post_layer)
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	hud = HudS.new()
	layer.add_child(hud)
	cam_yaw = car.yaw
	weather.setup(car, cam, post_layer)
	_update_camera(1.0)
	handoff = DL.take_handoff(get_tree())
	if not handoff.is_empty():
		car.input_enabled = false
		lock_t = 1.6
		tod = float(handoff.get("hour", start_hour))
		DL.fade(get_tree(), 0.0, 1.2)
		if handoff.has("return_scene"):
			exit_hint = Label.new()
			exit_hint.text = "E  —  انزل من العربية   |   Exit car"
			exit_hint.add_theme_font_size_override("font_size", 24)
			exit_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0))
			exit_hint.add_theme_constant_override("outline_size", 8)
			exit_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			exit_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
			exit_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
			exit_hint.offset_top = -170.0
			exit_hint.offset_left = -300.0
			exit_hint.offset_right = 300.0
			exit_hint.visible = false
			layer.add_child(exit_hint)

func jump_to(s: float) -> void:
	car.reset_on_road(-s)
	world.rebuild()
	fx.clear()
	cam_yaw = car.yaw

func _exit_car() -> void:
	exiting = true
	car.input_enabled = false
	await DL.fade(get_tree(), 1.0, 0.6)
	DL.return_to(get_tree(), handoff)

func _process(delta: float) -> void:
	if lock_t > 0.0:
		lock_t -= delta
		if lock_t <= 0.0:
			car.input_enabled = true
	var can_exit := handoff.has("return_scene") and not exiting and lock_t <= 0.0 and absf(car.speed_ms) < 1.5 and not car.manual
	if exit_hint != null:
		exit_hint.visible = can_exit
	if can_exit and Input.is_action_just_pressed("interact"):
		_exit_car()
	tod = fposmod(tod + delta * 24.0 / (DAY_MINUTES * 60.0), 24.0)
	if Input.is_action_just_pressed("time_skip"):
		tod = fposmod(tod + 1.0, 24.0)
	if Input.is_action_just_pressed("toggle_cam"):
		cam_mode = (cam_mode + 1) % 3
	if Input.is_action_just_pressed("toggle_lights"):
		lights_mode = (lights_mode + 1) % 3
	if Input.is_action_just_pressed("reset_car"):
		car.reset_on_road(car.global_position.z)
		fx.clear()
	if Input.is_action_just_pressed("flip_model"):
		car.flip_model()
		world.flip_traffic()
	if Input.is_action_just_pressed("traffic_toggle"):
		traffic_on = not traffic_on
		world.set_traffic(traffic_on)
	if Input.is_action_just_pressed("weather_cycle"):
		weather.cycle_mode()
	if Input.is_action_just_pressed("quality_cycle"):
		weather.set_quality((weather.quality + 1) % 3)
	if Input.is_action_just_pressed("next_biome"):
		var s := -car.global_position.z
		jump_to((floorf(s / R.BIOME_LEN) + 1.0) * R.BIOME_LEN + 60.0)

	weather.update(delta, tod, car.linear_velocity)
	world.set_night(weather.night)
	world.set_horizon(weather.horizon, weather.fog, weather.night)
	car.wetness = weather.wetness
	car.rain = weather.rain_amt
	car.covered = R.in_tunnel(-car.global_position.z)
	match lights_mode:
		0: car.set_headlights(weather.night > 0.4 or weather.rain_amt > 0.3 or weather.fog > 0.008 or car.covered)
		1: car.set_headlights(true)
		2: car.set_headlights(false)
	_update_camera(delta)
	fx.update(delta, weather.wetness)
	odo += car.linear_velocity.length() * delta
	_update_hud()

func _update_hud() -> void:
	hud.kmh = absf(car.speed_ms) * 3.6
	hud.rpm = car.rpm
	if car.speed_ms < -0.5:
		hud.gear_txt = "R"
	elif absf(car.speed_ms) < 0.5 and not car.manual:
		hud.gear_txt = "N"
	else:
		hud.gear_txt = str(car.gear)
	hud.odo_km = odo / 1000.0
	hud.clock_txt = "%02d:%02d" % [int(tod) % 24, int((tod - floor(tod)) * 60.0)]
	hud.cam_txt = ["Chase cam", "Far cam", "Roof cam"][cam_mode] + ("   |   lights: " + ["auto", "on", "off"][lights_mode])
	hud.place_txt = "%s   |   %s   |   graphics: %s" % [R.NAMES[R.biome_at(-car.global_position.z)], weather.label(), weather.QUALITY[weather.quality]]
	hud.trans_txt = "MANUAL" if car.manual else "AUTO"
	hud.assists_txt = car.assists_text()
	hud.abs_on = car.abs_on
	hud.tcs_on = car.tcs_on
	hud.abs_active = car.abs_flash > 0.0
	hud.tcs_active = car.tcs_flash > 0.0
	hud.cruise_txt = ("CRUISE %d km/h" % int(car.cruise_speed * 3.6)) if car.cruise_on else ""

func _update_camera(delta: float) -> void:
	var pos := car.global_position
	var spd := absf(car.speed_ms)
	shake = maxf(shake * exp(-delta * 6.0), car.impact_cam)
	car.impact_cam = 0.0
	var jitter := Vector3(randf() - 0.5, randf() - 0.5, 0) * (shake * 0.25 + (0.012 if car.offroad else 0.0) * clampf(spd / 20.0, 0.0, 1.0))
	if cam_mode == 2:
		cam.global_transform = car.body.global_transform * Transform3D(Basis(), Vector3(0, 1.45, 0.3) + jitter * 0.3)
		cam.fov = 75.0
		return
	# rigid follow (no position lag) - only the heading is smoothed
	cam_yaw = lerp_angle(cam_yaw, car.yaw, 1.0 - exp(-delta * 4.5))
	var base_d := 5.8 if cam_mode == 0 else 9.5
	var base_h := 2.05 if cam_mode == 0 else 3.6
	cam_dist = lerpf(cam_dist, base_d + clampf(spd / 50.0, 0.0, 1.0) * 1.2, 1.0 - exp(-delta * 2.0))
	var b := Basis(Vector3.UP, cam_yaw)
	var at := pos + b * Vector3(0, base_h, cam_dist)
	# follow the slope and never sink into the ground
	at.y += sin(car.slope_pitch) * -cam_dist * 0.7
	at.y = maxf(at.y, R.ground_y(at.x, at.z) + 0.9)
	cam.global_position = at + jitter
	var look := pos + Vector3(0, 1.0, 0) + b * Vector3(0, 0, -6.0)
	look.y += sin(car.slope_pitch) * 6.0 * 0.7
	cam.look_at(look + jitter)
	var tf := 64.0 + clampf(spd / 55.0, 0.0, 1.0) * 16.0
	cam.fov = lerpf(cam.fov, tf, 1.0 - exp(-delta * 3.0))
