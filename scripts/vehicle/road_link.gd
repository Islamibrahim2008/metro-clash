class_name RoadLink
extends Node3D
## The ring road as part of the station's own world (no scene change, no fade).
## This node's transform maps "road space" (road.gd: starts at 0, runs to -Z) onto the end of the
## station street, so the same car / world / traffic scripts as ring_road.tscn work here.
## Time of day, sky, sun and post-processing stay the station's: one world, one look.

const R := preload("res://scripts/vehicle/road.gd")
const WG := preload("res://scripts/vehicle/world_gen.gd")
const CarS := preload("res://scripts/vehicle/car.gd")
const HudS := preload("res://scripts/vehicle/hud.gd")
const FxS := preload("res://scripts/vehicle/fx.gd")
const U := preload("res://scripts/vehicle/util.gd")
const STATION_HIDE_S := 260.0   # past this the station cannot be seen: stop drawing it
const UNDERGROUND_Y := -4.0

var station: Node3D
var car: CarS
var world: WG
var fx: FxS
var cam: Camera3D
var driving := false

var _parked: EnterableCar
var _player: CharacterBody3D
var _layers := Vector2i.ZERO
var _hud_layer: CanvasLayer
var _hud: HudS
var _hint: Label
var _day: DayNightCycle
var _cam_mode := 0
var _cam_yaw := 0.0
var _cam_dist := 5.8
var _shake := 0.0
var _lock := 0.0
var _odo := 0.0
var _floor: StaticBody3D
var _floor_shape: CollisionShape3D
var _floor_s := INF


func _enter_tree() -> void:
	R.linked = true


func _exit_tree() -> void:
	R.linked = false
	RenderingServer.global_shader_parameter_set("night", 0.0)


func _ready() -> void:
	process_priority = 100     # after the car, so the camera never lags a frame
	U.setup_input()
	car = CarS.new()
	add_child(car)
	car.reset_on_road(314.0)   # start of the street, out of the way
	world = WG.new()
	add_child(world)
	world.setup(car)           # built during level load, so driving out never hitches
	var fx_root := Node3D.new()
	fx_root.top_level = true   # skid marks and smoke are written in world space
	add_child(fx_root)
	fx = FxS.new()
	fx.car = car
	fx_root.add_child(fx)
	cam = Camera3D.new()
	cam.top_level = true
	cam.near = 0.2
	cam.far = 2500.0
	add_child(cam)
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 9
	_hud_layer.visible = false
	add_child(_hud_layer)
	_hud = HudS.new()
	_hud_layer.add_child(_hud)
	_hint = Label.new()
	_hint.text = "E  —  انزل من العربية   |   Exit car"
	_hint.add_theme_font_size_override("font_size", 24)
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_hint.add_theme_constant_override("outline_size", 8)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.offset_top = -170.0
	_hint.offset_left = -300.0
	_hint.offset_right = 300.0
	_hud_layer.add_child(_hint)
	_floor = StaticBody3D.new()
	_floor.collision_layer = 1
	_floor.collision_mask = 0
	_floor_shape = CollisionShape3D.new()
	_floor.add_child(_floor_shape)
	add_child(_floor)
	_set_car_active(false)


func _set_car_active(on: bool) -> void:
	car.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	car.visible = on
	car.collision_layer = 1 if on else 0
	car.collision_mask = 1 if on else 0


## The parked car has finished its "get in" sequence: take over from the exact same spot.
func begin_drive(parked: EnterableCar, p: CharacterBody3D) -> void:
	_parked = parked
	_player = p
	_layers = Vector2i(p.collision_layer, p.collision_mask)
	p.collision_layer = 0       # no triggers, no pushing while seated
	p.collision_mask = 0
	p.visible = false
	p.process_mode = Node.PROCESS_MODE_DISABLED
	car.place(to_local(parked.global_position), parked.global_rotation.y - global_rotation.y)
	_set_car_active(true)
	car.input_enabled = true
	fx.clear()
	_cam_yaw = car.yaw + global_rotation.y
	_cam_dist = 5.8
	_cam_mode = 0
	cam.fov = 64.0
	_update_camera(0.0)
	cam.current = true
	_show_walk_hud(false)
	_hud_layer.visible = true
	_lock = 0.6                 # the E that opened the door must not close it
	driving = true


func _end_drive() -> void:
	driving = false
	_hud_layer.visible = false
	car.input_enabled = false
	Input.stop_joy_vibration(0)
	_parked.global_position = car.global_position
	_parked.global_rotation = Vector3(0, car.yaw + global_rotation.y, 0)
	var tilt := car.rig.rotation
	_set_car_active(false)
	_build_floor(-car.position.z)
	_player.visible = true
	_player.collision_layer = _layers.x
	_player.collision_mask = _layers.y
	_show_walk_hud(true)
	_parked.leave(cam, tilt)


func _show_walk_hud(on: bool) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	for n in scene.find_children("HUD", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = on


## Solid ground for walking around out on the road (the car itself rides on math, not colliders).
func _build_floor(s_mid: float) -> void:
	_floor_s = s_mid
	var faces := PackedVector3Array()
	var s := maxf(-2.0, s_mid - 80.0)
	while s < s_mid + 80.0:
		var u := -30.0
		while u < 30.0:
			var a := _floor_point(s, u)
			var b := _floor_point(s + 4.0, u)
			var c := _floor_point(s + 4.0, u + 5.0)
			var d := _floor_point(s, u + 5.0)
			faces.append_array([a, b, c, a, c, d])
			u += 5.0
		s += 4.0
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	_floor_shape.shape = shape


func _floor_point(s: float, u: float) -> Vector3:
	var x := R.road_x(-s) + u
	return Vector3(x, R.ground_y(x, -s), -s)


func _process(delta: float) -> void:
	var p := _player if driving else _local_player()
	var under := not driving and p != null and p.global_position.y < UNDERGROUND_Y
	visible = not under
	world.process_mode = Node.PROCESS_MODE_DISABLED if under else Node.PROCESS_MODE_INHERIT
	if under:
		return
	if driving:
		_drive_frame(delta)
	elif p != null:
		# on foot: the hidden car follows the player, so streaming stays around him
		# and traffic brakes for him like it does for a car
		var at := to_local(p.global_position)
		car.position = at
		car.linear_velocity = Vector3.ZERO
		car.speed_ms = 0.0
		if -at.z > -2.0 and absf(-at.z - _floor_s) > 40.0:
			_build_floor(-at.z)
	_update_world(-car.position.z)


func _local_player() -> CharacterBody3D:
	for n in get_tree().get_nodes_in_group("player"):
		if n is CharacterBody3D and (n as Node).is_multiplayer_authority():
			return n as CharacterBody3D
	return null


func _hour() -> float:
	if _day == null:
		for n in get_tree().current_scene.find_children("*", "Node", true, false):
			if n is DayNightCycle:
				_day = n as DayNightCycle
				break
	return _day.hour if _day != null else 17.5


func _update_world(s: float) -> void:
	var elev := sin(deg_to_rad((_hour() - 6.0) * 15.0))
	var night := 1.0 - smoothstep(-0.08, 0.25, elev)
	RenderingServer.global_shader_parameter_set("night", night)
	world.set_night(night)
	world.set_horizon(Color(0.55, 0.72, 0.92).lerp(Color(0.035, 0.05, 0.1), night), 0.004, night)
	world.ring.visible = s > 200.0
	world.water.visible = false
	var near_station := s < STATION_HIDE_S
	for nm in ["Generated", "Props"]:
		var n := station.get_node_or_null(nm) as Node3D
		if n != null and n.visible != near_station:
			n.visible = near_station
	if driving:
		car.set_headlights(night > 0.4)


func _drive_frame(delta: float) -> void:
	_lock = maxf(_lock - delta, 0.0)
	_player.global_position = car.global_position   # lighting / audio / minimap follow the car
	var can_exit := _lock <= 0.0 and absf(car.speed_ms) < 1.5 and not car.manual
	_hint.visible = can_exit
	if can_exit and Input.is_action_just_pressed("interact"):
		_end_drive()
		return
	if Input.is_action_just_pressed("toggle_cam"):
		_cam_mode = (_cam_mode + 1) % 3
	if Input.is_action_just_pressed("reset_car"):
		car.reset_on_road(car.position.z)
		fx.clear()
	_update_camera(delta)
	fx.update(delta, 0.0)
	_odo += car.linear_velocity.length() * delta
	_update_hud()


func _update_camera(delta: float) -> void:
	var pos := car.global_position
	var spd := absf(car.speed_ms)
	_shake = maxf(_shake * exp(-delta * 6.0), car.impact_cam)
	car.impact_cam = 0.0
	var jitter := Vector3(randf() - 0.5, randf() - 0.5, 0) * (_shake * 0.25)
	if _cam_mode == 2:
		cam.global_transform = car.body.global_transform * Transform3D(Basis(), Vector3(0, 1.45, 0.3) + jitter * 0.3)
		cam.fov = 75.0
		return
	var heading := car.yaw + global_rotation.y
	_cam_yaw = lerp_angle(_cam_yaw, heading, 1.0 - exp(-delta * 4.5))
	var base_d := 5.8 if _cam_mode == 0 else 9.5
	var base_h := 2.05 if _cam_mode == 0 else 3.6
	_cam_dist = lerpf(_cam_dist, base_d + clampf(spd / 50.0, 0.0, 1.0) * 1.2, 1.0 - exp(-delta * 2.0))
	var b := Basis(Vector3.UP, _cam_yaw)
	var at := pos + b * Vector3(0, base_h, _cam_dist)
	at.y += sin(car.slope_pitch) * -_cam_dist * 0.7
	var local := to_local(at)
	at.y = maxf(at.y, global_position.y + R.ground_y(local.x, local.z) + 0.9)
	var look := pos + Vector3(0, 1.0, 0) + b * Vector3(0, 0, -6.0)
	look.y += sin(car.slope_pitch) * 6.0 * 0.7
	cam.global_position = at + jitter
	cam.look_at(look + jitter)
	cam.fov = lerpf(cam.fov, 64.0 + clampf(spd / 55.0, 0.0, 1.0) * 16.0, 1.0 - exp(-delta * 3.0))


func _update_hud() -> void:
	var tod := _hour()
	_hud.kmh = absf(car.speed_ms) * 3.6
	_hud.rpm = car.rpm
	if car.speed_ms < -0.5:
		_hud.gear_txt = "R"
	elif absf(car.speed_ms) < 0.5 and not car.manual:
		_hud.gear_txt = "N"
	else:
		_hud.gear_txt = str(car.gear)
	_hud.odo_km = _odo / 1000.0
	_hud.clock_txt = "%02d:%02d" % [int(tod) % 24, int((tod - floor(tod)) * 60.0)]
	_hud.cam_txt = ["Chase cam", "Far cam", "Roof cam"][_cam_mode]
	_hud.place_txt = "الدائري" if -car.position.z > 0.0 else "المعصرة"
	_hud.trans_txt = "MANUAL" if car.manual else "AUTO"
	_hud.assists_txt = car.assists_text()
	_hud.abs_on = car.abs_on
	_hud.tcs_on = car.tcs_on
	_hud.abs_active = car.abs_flash > 0.0
	_hud.tcs_active = car.tcs_flash > 0.0
	_hud.cruise_txt = ("CRUISE %d km/h" % int(car.cruise_speed * 3.6)) if car.cruise_on else ""
