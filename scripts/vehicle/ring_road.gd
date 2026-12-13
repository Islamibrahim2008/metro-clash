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
@export_enum("0 Integrated", "1 Dedicated", "2 Ultra") var graphics_quality := 2
var lights_mode := 0
var odo := 0.0
var traffic_on := true
var cam_yaw := 0.0
var cam_dist := 6.0
var cam_head := 0.0
var cam_pos := Vector3.ZERO
var cam_look := Vector3.ZERO
var _cam_ready := false
var shake := 0.0
var _fps_log := false
var _dbg := {}
var _ft := 0.0
var _fn := 0

func _ready() -> void:
	# Everything here (car, camera, traffic, world) is moved from _process, so engine physics
	# interpolation would fight it and make objects step forward, jump ahead and snap back.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 100   # run after the car so the camera never lags a frame
	_fps_log = "--fps-log" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dbg="):
			for k in a.substr(6).split(","):
				_dbg[k] = true
		elif a.begins_with("--tod="):
			tod = clampf(a.substr(6).to_float(), 0.0, 24.0)      # e.g. -- --tod=21.5
		elif a.begins_with("--quality="):
			graphics_quality = clampi(a.substr(10).to_int(), 0, 2)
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
	world.ahead = 4 if graphics_quality == 0 else 7
	world.behind = 0 if graphics_quality == 0 else 2
	world.traffic_count = 6 if graphics_quality == 0 else 14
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
	# view budget: the whole scenery is procedural, so draw calls are the main cost here
	world.cheap_lights = low
	world.ahead = 4 if low else 7
	world.behind = 0 if low else 2
	world.traffic_count = 6 if low else 14
	# This scene builds its own world, lights, weather and car paint. The level-dressing
	# autoloads hook every MeshInstance3D in the tree, and with a streaming world that is
	# thousands of nodes per second of pure overhead - switch them off here.
	for n in ["Gfx", "SceneGfx", "EnvDecals", "Surfaces"]:
		var a := get_node_or_null("/root/" + n)
		if a != null:
			a.process_mode = Node.PROCESS_MODE_DISABLED
	# internal resolution: PS1 chunky pixels + a huge win on integrated GPUs
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = [0.62, 0.78, 1.0][graphics_quality]
	cam.far = [900.0, 1600.0, 2500.0][graphics_quality]
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][graphics_quality]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if graphics_quality == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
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
	_cam_ready = false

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
		_cam_ready = false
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

	if _dbg.has("auto"):
		_autopilot()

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

## Debug autopilot (`-- --dbg=auto`): holds the lane so the whole streaming world, traffic
## and particles are exercised while profiling. Never active without the flag.
func _autopilot() -> void:
	var z := car.global_position.z
	var err := wrapf(R.road_yaw(z) - car.yaw, -PI, PI)
	var u := car.global_position.x - R.road_x(z)
	var steer := clampf(err * 2.2 - u * 0.06, -1.0, 1.0)
	Input.action_release("steer_left")
	Input.action_release("steer_right")
	if steer > 0.03:
		Input.action_press("steer_left", minf(steer, 1.0))
	elif steer < -0.03:
		Input.action_press("steer_right", minf(-steer, 1.0))
	if absf(car.speed_ms) < 24.0:
		Input.action_press("accelerate", 0.9)
	else:
		Input.action_release("accelerate")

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
	var sh := maxf(shake, 0.0) * 0.22
	var jitter := Vector3(sin(Time.get_ticks_usec() * 0.0037), cos(Time.get_ticks_usec() * 0.0051), 0.0) * sh
	if cam_mode == 2:
		cam.global_transform = car.rig.global_transform * Transform3D(Basis(), Vector3(0, 1.45, 0.3) + jitter * 0.3)
		cam.fov = lerpf(cam.fov, 72.0, 1.0 - exp(-delta * 5.0))
		return
	# ---- heading: the nose, blended towards the real travel direction while sliding
	var v := Vector3(car.vel.x, 0.0, car.vel.z)
	var head := car.yaw
	if v.length() > 3.0 and car.speed_ms > 0.0:
		head = lerp_angle(car.yaw, atan2(-v.x, -v.z), 0.45)
	var base_d := 6.0 if cam_mode == 0 else 9.4
	var base_h := 2.05 if cam_mode == 0 else 3.4
	if not _cam_ready:
		cam_head = head
		cam_dist = base_d
	else:
		cam_head = lerp_angle(cam_head, head, 1.0 - exp(-delta * (5.0 + spd * 0.10)))
		cam_dist = lerpf(cam_dist, base_d + clampf(spd / 45.0, 0.0, 1.0) * 1.3, 1.0 - exp(-delta * 3.0))
	var snap := not _cam_ready
	_cam_ready = true
	var b := Basis(Vector3.UP, cam_head)
	var desired := pos + b * Vector3(0.0, base_h, cam_dist)
	desired.y += sin(car.slope_pitch) * -cam_dist * 0.6
	desired.y = maxf(desired.y, R.ground_y(desired.x, desired.z) + 1.0)
	var ahead := 3.0 + clampf(spd * 0.09, 0.0, 4.5)
	var want := pos + Vector3(0.0, 1.05, 0.0) + b * Vector3(0.0, 0.0, -ahead)
	want.y += sin(car.slope_pitch) * ahead * 0.6
	if snap:
		cam_pos = desired
		cam_look = want
	else:
		cam_pos = cam_pos.lerp(desired, 1.0 - exp(-delta * 12.0))
		cam_look = cam_look.lerp(want, 1.0 - exp(-delta * 16.0))
	cam.global_position = cam_pos + jitter
	cam.look_at(cam_look + jitter * 0.6, Vector3.UP)
	var tf := 62.0 + clampf(spd / 55.0, 0.0, 1.0) * 14.0
	cam.fov = lerpf(cam.fov, tf, 1.0 - exp(-delta * 3.0))
