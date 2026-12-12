extends Node3D

const U := preload("res://scripts/vehicle/car_util.gd")
const R := preload("res://scripts/vehicle/road_path.gd")
const WG := preload("res://scripts/vehicle/road_world.gd")
const CarS := preload("res://scripts/vehicle/car_controller.gd")
const HudS := preload("res://scripts/vehicle/car_hud.gd")
const WeatherS := preload("res://scripts/vehicle/road_weather.gd")
const FxS := preload("res://scripts/vehicle/car_fx.gd")
const DAY_MINUTES := 20.0   # full day/night cycle length in real minutes

var car: CarS
var world: WG
var weather: WeatherS
var fx: FxS
var cam: Camera3D
var hud: HudS
var tod := 16.6
var cam_mode := 0
@export_enum("0 Integrated", "1 Dedicated", "2 Ultra") var graphics_quality := 0
var lights_mode := 0
var odo := 0.0
var traffic_on := true
var cam_yaw := 0.0
var cam_dist := 6.0
var shake := 0.0
var _fps_log := false
var _dbg := {}
var _ft := 0.0
var _fn := 0

func _ready() -> void:
	process_priority = 100   # run after the car so the camera never lags a frame
	_fps_log = "--fps-log" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dbg="):
			for k in a.substr(6).split(","):
				_dbg[k] = true
	U.setup_input()
	weather = WeatherS.new()
	add_child(weather)
	car = CarS.new()
	add_child(car)
	car.reset_on_road(0.0)
	world = WG.new()
	add_child(world)
	# view budget from the graphics preset (0 = integrated GPU / weak laptop)
	world.cheap_lights = graphics_quality == 0
	world.ahead = 5 if graphics_quality == 0 else 7
	world.behind = 1 if graphics_quality == 0 else 2
	world.traffic_count = 8 if graphics_quality == 0 else 14
	world.setup(car)
	fx = FxS.new()
	fx.car = car
	add_child(fx)
	cam = Camera3D.new()
	cam.near = 0.2
	cam.far = 2500.0
	add_child(cam)
	cam.current = true
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	hud = HudS.new()
	layer.add_child(hud)
	cam_yaw = car.yaw
	weather.setup(car, cam)   # post-processing = the project-wide PostFX stack
	_apply_quality()
	_update_camera(1.0)

## Graphics preset: 0 = integrated GPU (default), 1 = dedicated, 2 = ultra.
## The car itself is simulated at a fixed step, so handling is identical on all three.
func _apply_quality() -> void:
	weather.set_quality(graphics_quality)
	var low := graphics_quality == 0
	world.cheap_lights = low
	world.ahead = 5 if low else 7
	world.behind = 1 if low else 2
	# internal resolution: PS1 chunky pixels + a huge win on integrated GPUs
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = [0.6, 0.75, 1.0][graphics_quality]
	cam.far = [900.0, 1600.0, 2500.0][graphics_quality]
	var postfx := get_node_or_null("/root/PostFX")
	if postfx != null:
		postfx.set_option("motion_blur", false)   # full-screen re-projection: never worth it here
		postfx.set_option("bloom", true)
		postfx.set_option("sharpen", true)
	# profiling aids: run with `-- --dbg=nopost,noshadow,noworld`
	if _dbg.has("nopost") and postfx != null:
		for c in postfx.get_children():
			if c is CanvasLayer:
				(c as CanvasLayer).visible = false
	if _dbg.has("noshadow"):
		weather.sun.shadow_enabled = false
	if _dbg.has("noworld"):
		world.visible = false
	if _dbg.has("nosky"):
		weather.env.sky = null
		weather.env.background_mode = Environment.BG_COLOR
		weather.env.background_color = weather.horizon
	if _dbg.has("noautoloads"):
		for n in ["PostFX", "Lighting", "Gfx", "SceneGfx", "EnvDecals", "Surfaces"]:
			var a := get_node_or_null("/root/" + n)
			if a != null:
				a.process_mode = Node.PROCESS_MODE_DISABLED

func jump_to(s: float) -> void:
	car.reset_on_road(-s)
	world.rebuild()
	fx.clear()
	cam_yaw = car.yaw

func _process(delta: float) -> void:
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
		graphics_quality = (graphics_quality + 1) % 3
		_apply_quality()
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
	_log_fps(delta)

## Run the scene with `-- --fps-log` to print a stable average frame time every 2 seconds.
func _log_fps(delta: float) -> void:
	if not _fps_log:
		return
	_ft += delta
	_fn += 1
	if _ft < 2.0:
		return
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	print("[ring_road] avg %.1f fps | %.2f ms | process %.2f ms | physics %.2f ms | draw calls %d | q%d" % [
		_fn / _ft, _ft * 1000.0 / _fn,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		calls, graphics_quality])
	_ft = 0.0
	_fn = 0

func _update_hud() -> void:
	hud.kmh = absf(car.speed_ms) * 3.6
	hud.fps = Engine.get_frames_per_second()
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
