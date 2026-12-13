extends CharacterBody3D
# Arcade-sim driving model: weight transfer, friction circle (combined grip), slip-dependent
# grip falloff, ABS, traction control, optional steering/brake assist, manual or auto gearbox,
# gamepad rumble, wheel animation (when the model has separate wheel nodes), procedural sound.

const U := preload("res://scripts/vehicle/car_util.gd")
const R := preload("res://scripts/vehicle/road_path.gd")

const GEARS := [3.6, 2.2, 1.55, 1.15, 0.9]
const FINAL := 3.7
const WHEEL_R := 0.34
const IDLE_RPM := 900.0
const MAX_RPM := 6500.0
const PEAK_TORQUE := 260.0
const MASS := 1300.0
const WHEELBASE := 2.7
const G := 9.81
const MU := 0.95               # tyre grip coefficient
const CG_H := 0.5              # centre of gravity height (weight transfer)
const BRAKE_DECEL := 9.0
const MIX := 22050.0
const WHEEL_AXLE := Vector3(0, 0, 1)   # axle axis in the model's local space
const WHEEL_SPIN_SIGN := 1.0           # set -1.0 if wheels spin backwards

# ---- driver aids (toggle in game: G cycle, 1 ABS, 2 TCS, 3 steer assist, 4 brake assist, M gearbox)
var abs_on := true
var tcs_on := true
var steer_assist := true
var brake_assist := true
var manual := false
var assist_level := 2
var abs_flash := 0.0
var tcs_flash := 0.0

var yaw := 0.0
var vel := Vector3.ZERO
var linear_velocity := Vector3.ZERO
var yaw_rate := 0.0
var speed_ms := 0.0
var steer_cur := 0.0
var long_acc := 0.0
var lat_acc := 0.0
var gear := 1
var rpm := IDLE_RPM
var shift_cd := 0.0
var cruise_on := false
var cruise_speed := 0.0
var throttle_in := 0.0
var lights_on := false
var wetness := 0.0
var rain := 0.0
var covered := false
var offroad := false
var slope_pitch := 0.0
var slope_roll := 0.0
var scrape := 0.0
var scrape_pos := Vector3.ZERO
var impact_cam := 0.0
var rig: Node3D
var rain_lp := 0.0
var tilt_pitch := 0.0
var tilt_roll := 0.0
var vib_t := 0.0
var squeal := 0.0
var impact := 0.0
var rumble_t := 0.0
var wheel_spin := 0.0
var wheels: Array = []
var body: Node3D
var flip_pivot: Node3D
var paint_color := Color(0.58, 0.09, 0.08)   ## player body paint
var headlights: Array[SpotLight3D] = []
var tail_lights: Array[OmniLight3D] = []
var lit: Dictionary = {}   ## brake/head/turn lamp quads from car_util.build_lights
var playback: AudioStreamGeneratorPlayback
var phase := 0.0
var _input_frame := true
var noise_lp := 0.0
var out_lp := 0.0

func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	# The car is simulated every rendered frame (not in _physics_process), so it must not be
	# interpolated by the engine or the mesh would lag behind the camera.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(1.85, 1.0, 4.4)
	cs.shape = b
	cs.position = Vector3(0, 0.65, 0)
	add_child(cs)
	rig = Node3D.new()          # tilts with the terrain
	add_child(rig)
	body = Node3D.new()         # tilts with weight transfer
	rig.add_child(body)
	flip_pivot = U.make_car_model(4.6, 0.0, paint_color)
	body.add_child(flip_pivot)
	lit = U.build_lights(body, flip_pivot, false)
	_find_wheels(flip_pivot)
	var sz := U.car_size(flip_pivot)
	var lamp_y := maxf(sz.y * 0.36, 0.55)
	for sx in [-sz.x * 0.33, sz.x * 0.33]:
		var sp := SpotLight3D.new()
		sp.position = Vector3(sx, lamp_y, -sz.z * 0.5 + 0.12)
		sp.rotation_degrees.x = -5.0
		sp.spot_range = 70.0
		sp.spot_angle = 34.0
		sp.spot_angle_attenuation = 1.3
		sp.light_color = Color(1.0, 0.94, 0.82)
		sp.light_energy = 7.0
		sp.visible = false
		sp.light_volumetric_fog_energy = 2.5
		sp.shadow_enabled = sx < 0.0
		rig.add_child(sp)
		headlights.append(sp)
		var tl := OmniLight3D.new()
		tl.position = Vector3(sx, lamp_y, sz.z * 0.5 - 0.08)
		tl.light_color = Color(1.0, 0.05, 0.03)
		tl.omni_range = 3.2
		tl.light_energy = 0.0
		tl.shadow_enabled = false
		rig.add_child(tl)
		tail_lights.append(tl)
	var audio := AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX
	gen.buffer_length = 0.12
	audio.stream = gen
	audio.volume_db = -9.0
	add_child(audio)
	audio.play()
	playback = audio.get_stream_playback() as AudioStreamGeneratorPlayback

# Wheels are animated only if the model has separate nodes named like "wheel_FL", "tire_rr"...
# (pivot must be at the wheel centre). The current single-mesh model has none, so this is skipped.
func _find_wheels(n: Node) -> void:
	if n is Node3D:
		var nm := n.name.to_lower()
		if nm.contains("wheel") or nm.contains("tire") or nm.contains("tyre"):
			var front := nm.contains("front") or nm.contains("_f") or nm.contains("fl") or nm.contains("fr")
			wheels.append({"node": n, "rest": (n as Node3D).transform, "front": front})
			return
	for c in n.get_children():
		_find_wheels(c)

func set_headlights(on: bool) -> void:
	lights_on = on
	for s in headlights:
		s.visible = on

func flip_model() -> void:
	flip_pivot.rotation.y += PI
	# keep the lamps glued to the body they belong to
	for s in headlights:
		s.position.z = -s.position.z
		s.rotation.y += PI
	for t in tail_lights:
		t.position.z = -t.position.z
	var rig := lit.get("root") as Node3D
	if rig != null:
		rig.rotation.y += PI

func cycle_assists() -> void:
	assist_level = (assist_level + 1) % 3
	abs_on = assist_level >= 1
	tcs_on = assist_level >= 1
	brake_assist = assist_level >= 1
	steer_assist = assist_level >= 2

func assists_text() -> String:
	var t := PackedStringArray()
	t.append("ABS" if abs_on else "abs-off")
	t.append("TCS" if tcs_on else "tcs-off")
	t.append("STEER-AST" if steer_assist else "steer-ast-off")
	t.append("BRAKE-AST" if brake_assist else "brake-ast-off")
	return " | ".join(t)

func reset_on_road(z: float) -> void:
	yaw = R.road_yaw(z)
	var x := R.road_x(z) + R.lane_u(-z, 1.0, 0.0)
	global_position = Vector3(x, R.road_y(z), z)
	rotation = Vector3(0, yaw, 0)
	vel = Vector3.ZERO
	linear_velocity = Vector3.ZERO
	velocity = Vector3.ZERO
	yaw_rate = 0.0
	steer_cur = 0.0
	speed_ms = 0.0
	long_acc = 0.0
	gear = 1
	cruise_on = false
	reset_physics_interpolation()

func _just(action: String) -> bool:
	return _input_frame and Input.is_action_just_pressed(action)

func _drive(delta: float) -> void:
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var vf := vel.dot(fwd)
	var vl := vel.dot(right)
	var old_vf := vf
	if _just("assists_cycle"):
		cycle_assists()
	if _just("toggle_abs"):
		abs_on = not abs_on
	if _just("toggle_tcs"):
		tcs_on = not tcs_on
	if _just("toggle_steer_assist"):
		steer_assist = not steer_assist
	if _just("toggle_brake_assist"):
		brake_assist = not brake_assist
	if _just("trans_toggle"):
		manual = not manual
	var throttle := Input.get_action_strength("accelerate")
	var brk := Input.get_action_strength("brake")
	var hand := Input.is_action_pressed("handbrake")
	if brk > 0.05 or hand:
		cruise_on = false
	if _just("cruise"):
		cruise_on = not cruise_on
		cruise_speed = maxf(vf, 10.0)
	var t_cmd := throttle
	var b_cmd := brk
	if cruise_on:
		if throttle < 0.05:
			var err := cruise_speed - vf
			t_cmd = clampf(err * 0.35, 0.0, 1.0)
			b_cmd = clampf(-err * 0.15, 0.0, 0.4) if err < -3.0 else 0.0
		else:
			cruise_speed = maxf(cruise_speed, vf)
	if brake_assist and b_cmd > 0.5 and vf > 1.5:
		b_cmd = 1.0
	throttle_in = t_cmd
	# ---- gearbox / rpm
	var wheel_rpm := absf(vf) / (TAU * WHEEL_R) * 60.0
	shift_cd -= delta
	var up := _just("shift_up")
	var down := _just("shift_down")
	if manual:
		if shift_cd <= 0.0:
			if up and gear < 5:
				gear += 1
				shift_cd = 0.2
			elif down and gear > 1:
				gear -= 1
				shift_cd = 0.2
	var ratio: float = float(GEARS[gear - 1]) * FINAL
	var rpm_target := maxf(IDLE_RPM + t_cmd * 1500.0 * (1.0 - clampf(absf(vf) / 6.0, 0.0, 1.0)), wheel_rpm * ratio)
	rpm = lerpf(rpm, minf(rpm_target, 7000.0), 1.0 - exp(-delta * 12.0))
	if not manual and shift_cd <= 0.0:
		if rpm > 5600.0 and gear < 5 and vf > 0.0:
			gear += 1
			shift_cd = 0.45
		elif rpm < 2300.0 and gear > 1:
			gear -= 1
			shift_cd = 0.3
	# ---- axle loads (weight transfer): braking loads the front, accelerating loads the rear
	var mu := MU * (1.0 - 0.22 * wetness) * (0.7 if offroad else 1.0)
	var lf := clampf(0.5 - long_acc * CG_H / (G * WHEELBASE), 0.25, 0.75)
	var lr := 1.0 - lf
	var grip_f := mu * G * lf
	var grip_r := mu * G * lr
	var lat_used := absf(lat_acc)
	# ---- driver demand
	var drive_a := 0.0
	var brake_frac := 0.0
	if t_cmd > 0.01 and vf < -1.5 and brk < 0.01:
		brake_frac = 0.8 * t_cmd
	elif t_cmd > 0.01:
		var r_eff := rpm if manual else maxf(rpm, 2400.0)
		r_eff = maxf(r_eff, 1000.0)
		var tq := PEAK_TORQUE * maxf(0.25, 1.0 - pow((r_eff - 4200.0) / 4500.0, 2.0))
		if rpm > MAX_RPM:
			tq = 0.0
		drive_a = t_cmd * tq * ratio * 0.9 / WHEEL_R / MASS
	if b_cmd > 0.01:
		if vf > 1.5:
			brake_frac = maxf(brake_frac, b_cmd)
		else:
			drive_a = -3.2 * b_cmd if vf > -9.0 else 0.0
	# ---- ABS (friction circle: lateral use reduces available braking)
	var desired_dec := BRAKE_DECEL * brake_frac
	var dec := desired_dec
	var front_lock := false
	var abs_now := false
	var avail_dec := sqrt(maxf(pow(mu * G, 2.0) - lat_used * lat_used, 0.0))
	if desired_dec > avail_dec * 0.97:
		if abs_on:
			dec = avail_dec * 0.97
			abs_now = true
		else:
			dec = avail_dec * 0.75
			front_lock = true
	if hand:
		dec += 3.0
	# ---- traction control (rear-wheel drive uses rear grip only)
	var rear_scale := 1.0
	var tcs_now := false
	if drive_a > 0.0:
		var avail_drive := sqrt(maxf(grip_r * grip_r - pow(lat_used * lr, 2.0), 0.0))
		if drive_a > avail_drive:
			if tcs_on:
				drive_a = avail_drive
				tcs_now = true
			else:
				drive_a = avail_drive * 0.9
				rear_scale = 0.55
	if hand:
		drive_a = 0.0
	abs_flash = 0.2 if abs_now else maxf(abs_flash - delta, 0.0)
	tcs_flash = 0.2 if (tcs_now or rear_scale < 1.0) else maxf(tcs_flash - delta, 0.0)
	# ---- apply longitudinal
	vf = move_toward(vf, 0.0, dec * delta)
	if t_cmd < 0.01 and b_cmd < 0.01 and not hand:
		vf = move_toward(vf, 0.0, 0.5 * delta)
	var drag := 0.92 * vf * absf(vf) / MASS
	var roll_res := (0.11 * signf(vf)) if absf(vf) > 0.3 else 0.0
	if offroad and absf(vf) > 0.3:
		roll_res += (0.8 + absf(vf) * 0.05) * signf(vf)
	vf += (drive_a - drag - roll_res) * delta
	# gravity along the slope (the handbrake / brake holds the car on a hill)
	if absf(vf) > 0.6 or (b_cmd < 0.01 and not hand):
		vf -= G * sin(slope_pitch) * 0.8 * delta
	var long_raw := (vf - old_vf) / maxf(delta, 0.0001)
	long_acc = lerpf(long_acc, long_raw, 1.0 - exp(-delta * 8.0))
	vel = fwd * vf + right * vl
	# ---- steering
	var axis := Input.get_axis("steer_right", "steer_left")
	var max_st := 0.55 / (1.0 + absf(vf) * 0.11)
	var st_target := axis * max_st
	if steer_assist and vf > 6.0:
		var beta := atan2(-vl, maxf(absf(vf), 3.0))   # velocity direction vs heading (left positive)
		st_target += clampf(beta * 0.9, -0.25, 0.25)  # automatic counter-steer in slides
	var rate := 4.5 if absf(st_target) > absf(steer_cur) else 7.0
	steer_cur = move_toward(steer_cur, st_target, rate * delta)
	var target_yr := 0.0
	if absf(vf) > 0.1:
		target_yr = vf * tan(steer_cur) / WHEELBASE
	var front_lat := sqrt(maxf(grip_f * grip_f - pow(0.65 * dec, 2.0), 0.0))
	if front_lock:
		front_lat *= 0.3
	var max_yr := front_lat * 2.6 / maxf(absf(vf), 1.0)
	if hand:
		target_yr *= 1.4
		max_yr *= 1.5
	target_yr = clampf(target_yr, -max_yr, max_yr)
	yaw_rate = lerpf(yaw_rate, target_yr, 1.0 - exp(-delta * 10.0))
	yaw += yaw_rate * delta
	# ---- tyres: remove lateral slip, limited by what the rear/front axles can give
	fwd = Vector3(-sin(yaw), 0, -cos(yaw))
	right = Vector3(cos(yaw), 0, -sin(yaw))
	var vf2 := vel.dot(fwd)
	var vl2 := vel.dot(right)
	var rear_long := sqrt(drive_a * drive_a + pow(0.35 * dec, 2.0))
	var rear_lat := sqrt(maxf(grip_r * grip_r - rear_long * rear_long, 0.0))
	var beta_abs := absf(atan2(vl2, maxf(absf(vf2), 2.0)))
	var slide_fall := 1.0 - 0.3 * clampf((beta_abs - 0.25) / 0.35, 0.0, 1.0)
	var lat_cap := (rear_lat * rear_scale * (0.35 if hand else 1.0) + 0.9 * front_lat) * slide_fall
	var grip_rate := 2.0 if hand else 9.0
	var vl3 := vl2 * exp(-grip_rate * delta)
	var removed := clampf(vl2 - vl3, -lat_cap * delta, lat_cap * delta)
	vl3 = vl2 - removed
	vf2 -= absf(removed) * 0.2 * signf(vf2)
	lat_acc = yaw_rate * vf2
	vel = fwd * vf2 + right * vl3
	vel.y = 0.0
	speed_ms = vf2
	squeal = clampf((absf(vl3) - 1.0) / 4.0, 0.0, 1.0)
	if abs_now or tcs_now or rear_scale < 1.0:
		squeal = maxf(squeal, 0.5)
	# ---- move + collide
	# move_and_slide() always integrates with the FULL frame delta, not our sub-step, so the car
	# travelled 2x-4x too far and jittered whenever the sub-step count changed. move_and_collide
	# takes an explicit motion, so the distance is exactly vel * h at any frame rate.
	scrape = 0.0
	rotation = Vector3(0, yaw, 0)
	var speed_before := vel.length()
	var rem := vel * delta
	var hit := false
	for i in 3:
		var col := move_and_collide(rem)
		if col == null:
			break
		hit = true
		var n := col.get_normal()
		n.y = 0.0
		if n.length() < 0.001:
			break
		n = n.normalized()
		if i == 0:
			scrape_pos = col.get_position()
		vel = vel.slide(n)
		rem = col.get_remainder().slide(n)
	vel.y = 0.0
	if hit:
		var lost := speed_before - vel.length()
		vel *= 0.985
		if lost > 4.0:
			yaw_rate *= 0.5
			impact_cam = maxf(impact_cam, clampf(lost / 14.0, 0.2, 1.0))
			scrape = 1.0
			impact = maxf(impact, clampf(lost / 12.0, 0.3, 1.0))
	_follow_ground(delta)
	linear_velocity = vel
	var braking := b_cmd > 0.01 or hand
	for tl in tail_lights:
		tl.light_energy = 1.5 if braking else (0.3 if lights_on else 0.0)
	# the lamp quads read as dark boxes at night without their own emission
	if not lit.is_empty():
		var on := 1.0 if lights_on else 0.0
		(lit["brake"] as StandardMaterial3D).emission_energy_multiplier = 4.5 if braking else on * 1.1
		(lit["head"] as StandardMaterial3D).emission_energy_multiplier = on * 3.2

# keep on the terrain, stop at guardrails and tunnel walls
func _follow_ground(delta: float) -> void:
	var s := -position.z
	var rx := R.road_x(position.z)
	var u := position.x - rx
	# The playable strip is the asphalt + a 1 m shoulder. Letting the car wander onto the
	# sidewalk/grass made it wallow at 20 km/h, drop off the kerb and point at random angles.
	var edge := R.half_w(s) + 1.0
	var lim := Vector2(-edge, edge)
	if R.on_bridge(s) or R.in_tunnel(s):
		lim = R.limits(s)
	if u < lim.x or u > lim.y:
		var side := -1.0 if u < 0.0 else 1.0
		var e := lim.x if u < 0.0 else lim.y
		position.x = rx + e
		var tangent := Vector3(-R.road_dx(position.z), 0, -1).normalized()
		var normal := Vector3(-tangent.z, 0, tangent.x)     # points to +u
		var into := vel.dot(normal) * side
		if into > 0.0:
			vel -= normal * side * into * 1.25
			vel *= 1.0 - clampf(into * 0.015, 0.0, 0.2)
			if vel.length() > 6.0:
				scrape = 1.0
				scrape_pos = position + normal * side * 1.0 + Vector3(0, 0.45, 0)
			if into > 3.0:
				impact = maxf(impact, clampf(into / 12.0, 0.3, 1.0))
				impact_cam = maxf(impact_cam, clampf(into / 14.0, 0.1, 1.0))
				yaw_rate *= 0.5
	var x := position.x
	var z := position.z
	# Vertical follow: snapping to ground_y() every substep made the whole car bob and
	# "drop" wherever the ground function changes slope. Spring it, snap only on big steps.
	var gy := R.ground_y(x, z)
	if absf(gy - position.y) > 1.5:
		position.y = gy
	else:
		position.y = lerpf(position.y, gy, 1.0 - exp(-delta * 16.0))
	offroad = absf(x - rx) > R.half_w(s) + 0.4 and not R.on_bridge(s) and not covered
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw)) * 1.35
	var side_v := Vector3(cos(yaw), 0, -sin(yaw)) * 0.85
	var p := atan2(R.ground_y(x + fwd.x, z + fwd.z) - R.ground_y(x - fwd.x, z - fwd.z), 2.7)
	var r := atan2(R.ground_y(x + side_v.x, z + side_v.z) - R.ground_y(x - side_v.x, z - side_v.z), 1.7)
	var k := 1.0 - exp(-delta * 14.0)
	slope_pitch = lerpf(slope_pitch, clampf(p, -0.5, 0.5), k)
	slope_roll = lerpf(slope_roll, clampf(r, -0.4, 0.4), k)
	rig.rotation = Vector3(slope_pitch, 0.0, slope_roll)

func _process(delta: float) -> void:
	# Fixed-max-step simulation: the car always advances in steps of <= 1/60 s (max 4 per
	# frame), so handling, grip and braking feel identical at 30, 60 or 144 fps and a frame
	# spike can never teleport the car. Buttons are only sampled on the first step.
	var steps := clampi(ceili(delta / 0.0175), 1, 4)
	var h := minf(delta, 0.1) / float(steps)
	_input_frame = true
	for i in steps:
		_drive(h)
		_input_frame = false
	# body pitch / roll for weight transfer + tiny road vibration
	var sp := clampf(absf(speed_ms) / 30.0, 0.0, 1.0)
	vib_t += delta * (6.0 + sp * 10.0)
	var tp := clampf(long_acc * 0.010, -0.06, 0.06) + sin(vib_t) * 0.0008 * sp
	var tr := clampf(-lat_acc * 0.007, -0.07, 0.07) + sin(vib_t * 0.7 + 1.0) * 0.0006 * sp
	tilt_pitch = lerpf(tilt_pitch, tp, 1.0 - exp(-delta * 6.0))
	tilt_roll = lerpf(tilt_roll, tr, 1.0 - exp(-delta * 6.0))
	body.rotation = Vector3(tilt_pitch, 0.0, tilt_roll)
	_animate_wheels(delta)
	_rumble(delta)
	_fill_audio()

func _animate_wheels(delta: float) -> void:
	if wheels.is_empty():
		return
	wheel_spin += speed_ms / WHEEL_R * delta * WHEEL_SPIN_SIGN
	for w in wheels:
		var rest: Transform3D = w["rest"]
		var st := steer_cur if w["front"] else 0.0
		var bs := Basis(Vector3.UP, st) * rest.basis * Basis(WHEEL_AXLE, wheel_spin)
		(w["node"] as Node3D).transform = Transform3D(bs, rest.origin)

func _rumble(delta: float) -> void:
	if Input.get_connected_joypads().is_empty():
		return
	rumble_t -= delta
	if rumble_t > 0.0:
		return
	rumble_t = 0.08
	var weak := clampf((rpm - 5200.0) / 1800.0, 0.0, 1.0) * 0.35 + clampf(absf(speed_ms) / 60.0, 0.0, 1.0) * 0.12
	weak = maxf(weak, squeal * 0.5)
	var strong := impact
	if abs_flash > 0.0:
		strong = maxf(strong, 0.45)
	if tcs_flash > 0.0:
		strong = maxf(strong, 0.3)
	Input.start_joy_vibration(0, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), 0.12)
	impact = 0.0

func _fill_audio() -> void:
	if playback == null:
		return
	var n := mini(playback.get_frames_available(), 2048)
	var f := rpm / 60.0 * 2.0
	var amp := 0.25 + 0.55 * throttle_in
	var wind := clampf(absf(speed_ms) / 50.0, 0.0, 1.0)
	for i in range(n):
		phase += f / MIX
		if phase >= 1.0:
			phase -= 1.0
		var p := phase * TAU
		var s := sin(p) + 0.55 * sin(2.0 * p + 0.6) + 0.35 * sin(3.0 * p + 1.1) + 0.22 * sin(4.0 * p) + 0.12 * sin(6.0 * p)
		s *= 0.28 * amp
		var nz := randf() * 2.0 - 1.0
		noise_lp += (nz - noise_lp) * 0.12
		s += noise_lp * (0.05 * wind + 0.03 * throttle_in)
		s += (nz - noise_lp) * squeal * 0.07
		rain_lp += (nz - rain_lp) * 0.55
		s += rain_lp * rain * (0.012 if covered else 0.05) + noise_lp * wetness * wind * 0.12
		out_lp += (s - out_lp) * 0.4
		var o := clampf(out_lp, -1.0, 1.0)
		playback.push_frame(Vector2(o, o))
