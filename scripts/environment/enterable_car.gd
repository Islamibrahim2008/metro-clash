class_name EnterableCar
extends Node3D
## Parked car the player can walk up to and drive, GTA style, with no scene change:
## prompt -> (walk around the car if on the passenger side) -> lights unlock -> door opens ->
## slide into the seat -> camera swings behind the car -> RoadLink hands over control.
## Getting out plays the same thing backwards, wherever the car was stopped.
## Local frame: forward = -Z, driver (left) = -X.
## The door only swings if the model has a node named like "door_fl" / "door_driver" / "door_left"
## (pivot at the hinge). The seated pose uses a "sit" clip if the player rig has one.

const U := preload("res://scripts/vehicle/util.gd")
const LEN := 4.6
const DRIVER_DOOR := Vector3(-1.3, 0.0, -0.3)   # standing spot outside the driver door
const SEAT := Vector3(-0.42, 0.3, -0.2)
const CAM_CHASE := Vector3(0.0, 2.05, 5.8)      # identical to ring_road's chase camera
const CAM_LOOK := Vector3(0.0, 1.0, -6.0)

@export var walk_speed := 2.4
@export var door_open_deg := -65.0                # flip the sign if the door swings into the car

var _door: Node3D
var _door_rest := 0.0
var _dome: OmniLight3D
var _heads: Array[SpotLight3D] = []
var _tails: Array[OmniLight3D] = []
var _prompt: CanvasLayer
var _busy := false
var link: RoadLink
var _model: Node3D
var _body: StaticBody3D
var _old_cam: Camera3D
var _player: CharacterBody3D

func _ready() -> void:
	var model := U.make_car_model(LEN, 0.0)
	add_child(model)
	_model = model
	U.paint(model, Color.WHITE)
	_find_door(model)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.85, 1.2, 4.4)
	cs.shape = bs
	cs.position = Vector3(0, 0.7, 0)
	body.add_child(cs)
	add_child(body)
	_body = body
	_dome = OmniLight3D.new()
	_dome.position = Vector3(0, 1.25, 0)
	_dome.omni_range = 2.6
	_dome.light_color = Color(1.0, 0.9, 0.7)
	_dome.light_energy = 0.0
	add_child(_dome)
	for sx in [-0.7, 0.7]:
		var sp := SpotLight3D.new()
		sp.position = Vector3(sx, 0.7, -2.2)
		sp.rotation_degrees.x = -5.0
		sp.spot_range = 30.0
		sp.spot_angle = 34.0
		sp.light_energy = 4.0
		sp.visible = false
		add_child(sp)
		_heads.append(sp)
		var tl := OmniLight3D.new()
		tl.position = Vector3(sx, 0.8, 2.5)
		tl.light_color = Color(1.0, 0.05, 0.03)
		tl.omni_range = 3.0
		tl.light_energy = 0.0
		add_child(tl)
		_tails.append(tl)
	_build_prompt()
	_post_ready.call_deferred()

func _build_prompt() -> void:
	_prompt = CanvasLayer.new()
	_prompt.layer = 10
	_prompt.visible = false
	var l := Label.new()
	l.text = "E  —  اركب العربية   |   Drive"
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_color", Color(1, 0.95, 0.8))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	l.offset_top = -150.0
	l.offset_bottom = -100.0
	l.offset_left = -300.0
	l.offset_right = 300.0
	_prompt.add_child(l)
	add_child(_prompt)

func _post_ready() -> void:
	_clear_parked_props()

# the street already has static traffic props: remove the ones overlapping this car
func _clear_parked_props() -> void:
	var root := get_parent()
	if root == null:
		return
	for n in root.find_children("Vehicle*", "Node3D", true, false):
		var v := n as Node3D
		if v == null or v == self:
			continue
		var d := v.global_position - global_position
		if absf(d.x) < 3.4 and absf(d.z) < 3.0:
			v.queue_free()

func _find_door(n: Node) -> void:
	if n is Node3D:
		var nm := String(n.name).to_lower()
		if nm.contains("door") and (nm.contains("fl") or nm.contains("driver") or nm.contains("left") or nm.ends_with("_l")):
			_door = n as Node3D
			_door_rest = _door.rotation.y
			return
	for c in n.get_children():
		_find_door(c)

func _find_player() -> CharacterBody3D:
	for n in get_tree().get_nodes_in_group("player"):
		if n is CharacterBody3D and (n as Node).is_multiplayer_authority():
			return n as CharacterBody3D
	return null

func _process(_d: float) -> void:
	if _busy:
		return
	var p := _find_player()
	if p == null:
		_prompt.visible = false
		return
	var lp := to_local(p.global_position)
	var near := absf(lp.x) < 3.2 and absf(lp.z) < 3.4 and p.is_on_floor()
	_prompt.visible = near
	if near and Input.is_action_just_pressed("interact"):
		_enter(p, -1 if lp.x <= 0.0 else 1)

func _play(p: Node, clip: String, spd: float) -> bool:
	if p.has_method("_play"):
		return bool(p.call("_play", clip, 0.12, spd, false))
	return false

func _enter(p: CharacterBody3D, side: int) -> void:
	_busy = true
	_prompt.visible = false
	p.set_physics_process(false)
	p.set_process(false)
	p.velocity = Vector3.ZERO
	var vis := p.get_node_or_null("Visuals") as Node3D
	var cam := Camera3D.new()
	get_parent().add_child(cam)
	var old := p.get_viewport().get_camera_3d()
	if old != null:
		cam.global_transform = old.global_transform
		cam.fov = old.fov
	cam.current = true
	_chirp()
	_play(p, "walk", 1.0)
	# from the passenger side walk around the front bumper, like a real person would
	var pts: Array[Vector3] = []
	if side > 0:
		pts.append(to_global(Vector3(2.0, 0.0, -3.2)))
		pts.append(to_global(Vector3(-2.0, 0.0, -3.2)))
	pts.append(to_global(DRIVER_DOOR))
	for pt in pts:
		await _walk_to(p, vis, pt, cam)
	_play(p, "idle", 1.0)
	if vis != null:
		var fwd := -global_transform.basis.z
		vis.rotation.y = atan2(fwd.x, fwd.z) - PI * 0.5   # face the door
	await _door_swing(true)
	# slide into the seat
	_play(p, "idle", 1.0)
	var tw := create_tween()
	tw.tween_property(p, "global_position", to_global(SEAT), 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	if vis != null:
		var f := -global_transform.basis.z
		vis.rotation.y = atan2(f.x, f.z)
		if not _play(p, "sit", 1.0):
			vis.visible = false     # no seated clip yet: the body is hidden behind the glass
	await _door_swing(false)
	# engine on: headlights, camera swings to the chase view, then the same frame is driveable
	for h in _heads:
		h.visible = true
	_dome.light_energy = 0.0
	await _swing_camera(cam)
	_player = p
	_old_cam = old
	_set_parked(false)
	link.begin_drive(self, p)
	cam.queue_free()

## Show / hide the parked version of the car (the driveable one takes its exact place).
func _set_parked(on: bool) -> void:
	visible = on
	_body.collision_layer = 1 if on else 0
	for h in _heads:
		h.visible = false

## Called by RoadLink once the car has stopped and the player presses E.
## The node has already been moved to where the car stopped.
func leave(from_cam: Camera3D, tilt: Vector3) -> void:
	_set_parked(true)
	_model.rotation = tilt
	var p := _player
	var side := -1.0 if _side_is_free(-1.0) else 1.0
	var cam := Camera3D.new()
	get_parent().add_child(cam)
	cam.global_transform = from_cam.global_transform
	cam.fov = from_cam.fov
	cam.current = true
	p.global_position = to_global(SEAT)
	p.velocity = Vector3.ZERO
	await _door_swing(true)
	var vis := p.get_node_or_null("Visuals") as Node3D
	var out := to_global(Vector3(DRIVER_DOOR.x * -side, 0.35, DRIVER_DOOR.z))
	if vis != null:
		vis.visible = true
		var d := out - to_global(SEAT)
		vis.rotation.y = atan2(d.x, d.z)
	p.process_mode = Node.PROCESS_MODE_INHERIT
	p.set_physics_process(false)
	p.set_process(false)
	_play(p, "walk", 1.0)
	var tw := create_tween()
	tw.tween_property(p, "global_position", out, 0.6).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_method(func(_t: float) -> void: _cam_follow(cam, get_process_delta_time()), 0.0, 1.0, 0.9)
	await tw.finished
	_play(p, "idle", 1.0)
	await _door_swing(false)
	p.set_process(true)
	p.set_physics_process(true)
	if _old_cam != null and is_instance_valid(_old_cam):
		_old_cam.current = true
	cam.queue_free()
	_busy = false

## -1 = driver side (local -X), +1 = passenger side. False when a wall / rail is in the way.
func _side_is_free(side: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(to_global(Vector3(0, 0.8, -0.3)),
		to_global(Vector3(-DRIVER_DOOR.x * side, 0.8, -0.3)), 1)
	q.exclude = [_body.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _walk_to(p: CharacterBody3D, vis: Node3D, target: Vector3, cam: Camera3D) -> void:
	target.y = p.global_position.y
	while p.global_position.distance_to(target) > 0.06:
		var dt := get_process_delta_time()
		var dir := target - p.global_position
		dir.y = 0.0
		var step := minf(walk_speed * dt, dir.length())
		p.global_position += dir.normalized() * step
		if vis != null:
			vis.rotation.y = lerp_angle(vis.rotation.y, atan2(dir.x, dir.z), 1.0 - exp(-14.0 * dt))
		_cam_follow(cam, dt)
		await get_tree().process_frame

# side view of the driver door, easing in
func _cam_follow(cam: Camera3D, dt: float) -> void:
	var want := to_global(Vector3(-5.2, 1.7, 2.6))
	cam.global_position = cam.global_position.lerp(want, 1.0 - exp(-2.4 * dt))
	var look := to_global(Vector3(-0.6, 0.9, -0.4))
	var dir := look - cam.global_position
	if dir.length() > 0.1:
		cam.global_transform.basis = cam.global_transform.basis.slerp(Basis.looking_at(dir, Vector3.UP), 1.0 - exp(-6.0 * dt))

func _swing_camera(cam: Camera3D) -> void:
	var a := cam.global_transform
	var at := to_global(CAM_CHASE)
	var look := to_global(CAM_LOOK)
	var b := Transform3D(Basis.looking_at(look - at, Vector3.UP), at)
	var fov0 := cam.fov
	var tw := create_tween()
	tw.tween_method(_step_cam.bind(cam, a, b, fov0), 0.0, 1.0, 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished

func _step_cam(t: float, cam: Camera3D, a: Transform3D, b: Transform3D, fov0: float) -> void:
	cam.global_transform = Transform3D(a.basis.slerp(b.basis, t), a.origin.lerp(b.origin, t))
	cam.fov = lerpf(fov0, 64.0, t)

func _door_swing(open: bool) -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_dome, "light_energy", 1.4 if open else 0.0, 0.4)
	if _door != null:
		tw.tween_property(_door, "rotation:y", _door_rest + (deg_to_rad(door_open_deg) if open else 0.0), 0.5)
	await tw.finished

# unlock chirp: two tail-light blinks
func _chirp() -> void:
	var tw := create_tween()
	for i in 2:
		tw.tween_callback(_set_tails.bind(5.0))
		tw.tween_interval(0.12)
		tw.tween_callback(_set_tails.bind(0.0))
		tw.tween_interval(0.12)

func _set_tails(e: float) -> void:
	for t in _tails:
		t.light_energy = e
