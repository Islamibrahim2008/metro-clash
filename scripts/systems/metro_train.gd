class_name MetroTrain
extends Node3D
## قطر مترو فعلي (من train_car.glb): بيدخل المحطة، يقف، يفتح الأبواب، يقفل ويمشي.
## الحركة على محور Z المحلي للنود (القدّام = +Z). ضع النود على مكان الوقوف وقدّم مكانه بالـ yaw.
## car_scene = null  -> بيتبنّى العربيات الموجودة تحت النود (زي Train في metro_station.tscn).

signal arrived
signal departed
signal doors_changed(opened: bool)

enum State { PARKED, ARRIVING, DWELL, DEPARTING, WAITING }

const END_DOORS := ["Door_014", "Door_015"]
const PAIR_CENTERS := [4.7, 11.7, 18.7]
const NO_COLLISION_PREFIX := ["Poster", "metro_map", "Glass", "light", "Railing", "Stairs"]
const CAR_LEN := 23.4
const CAR_PITCH := 24.0
const CAR_HALF_W := 1.95

@export var car_scene: PackedScene
@export var car_count := 2
@export var auto_loop := true
@export var approach_distance := 130.0
@export var depart_distance := 130.0
@export var arrive_time := 9.0
@export var depart_time := 9.0
@export var dwell_time := 18.0
@export var headway := 20.0
@export var first_delay := 3.0
@export var door_slide := 0.9
@export var cabin_lights := true
@export var hit_damage := 30
@export var build_collision := true
@export var prepare_materials := true
@export var platform_side := Vector3(0, 0, -1) ## اتجاه الرصيف بالعالم (لإنزال الراكب قبل الحركة)

var state: State = State.PARKED
var _home := Vector3.ZERO
var _fwd := Vector3.FORWARD
var _cars: Array[Node3D] = []
var _doors: Array = []
var _hit: Area3D
var _hit_on := false
var _cooldown := 0.0
var _z0 := 0.0
var _z1 := 0.0


func _ready() -> void:
	if car_scene != null:
		for i in car_count:
			var car := car_scene.instantiate() as Node3D
			car.name = "Car%d" % (i + 1)
			car.position = Vector3(0, 0, (float(i) - (car_count - 1) * 0.5) * CAR_PITCH - CAR_LEN * 0.5)
			add_child(car)
	for c in get_children():
		if c is Node3D and String(c.name).begins_with("Car"):
			_cars.append(c as Node3D)
	_z0 = 1e9
	_z1 = -1e9
	for c in _cars:
		_z0 = minf(_z0, c.position.z)
		_z1 = maxf(_z1, c.position.z + CAR_LEN)
	if prepare_materials:
		_prepare_materials()
	if build_collision:
		_build_collisions()
	_collect_doors()
	if cabin_lights and car_scene != null:
		_add_lights()
	_build_hit_zone()
	set_physics_process(false)
	_home = position
	_fwd = transform.basis.z.normalized()
	_park()
	if auto_loop:
		get_tree().create_timer(first_delay).timeout.connect(arrive)


func is_stopped() -> bool:
	return state == State.DWELL


func arrive() -> void:
	if state != State.PARKED and state != State.WAITING:
		return
	_set_s(-approach_distance)
	visible = true
	_set_collision(false)
	_set_hit(true)
	state = State.ARRIVING
	var tw := create_tween()
	tw.tween_method(_set_s, -approach_distance, 0.0, arrive_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_on_stopped)


func depart() -> void:
	if state != State.DWELL:
		return
	close_doors()
	var tw := create_tween()
	tw.tween_interval(2.2)
	tw.tween_callback(_begin_depart)


func open_doors(duration: float = 1.4) -> void:
	_slide_doors(true, duration)


func close_doors(duration: float = 1.4) -> void:
	_slide_doors(false, duration)


func _on_stopped() -> void:
	state = State.DWELL
	_set_s(0.0)
	_set_hit(false)
	_set_collision(true)
	arrived.emit()
	get_tree().create_timer(0.6).timeout.connect(open_doors)
	if auto_loop:
		get_tree().create_timer(dwell_time).timeout.connect(depart)


func _begin_depart() -> void:
	_eject_riders()
	_set_collision(false)
	_set_hit(true)
	state = State.DEPARTING
	var tw := create_tween()
	tw.tween_method(_set_s, 0.0, depart_distance, depart_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_on_gone)


func _on_gone() -> void:
	_park()
	state = State.WAITING
	departed.emit()
	if auto_loop:
		get_tree().create_timer(headway).timeout.connect(arrive)


func _park() -> void:
	_set_s(-approach_distance)
	visible = false
	_set_collision(false)
	_set_hit(false)
	state = State.PARKED


func _set_s(s: float) -> void:
	position = _home + _fwd * s


func _set_collision(on: bool) -> void:
	for b in find_children("*", "StaticBody3D", true, false):
		(b as StaticBody3D).collision_layer = 1 if on else 0


func _eject_riders() -> void:
	for p in get_tree().get_nodes_in_group("player"):
		var pn := p as Node3D
		if pn == null:
			continue
		var l := to_local(pn.global_position)
		if absf(l.x) < CAR_HALF_W + 0.3 and l.z > _z0 - 0.5 and l.z < _z1 + 0.5 and l.y > -0.5 and l.y < 5.0:
			var sx := signf(platform_side.dot(global_transform.basis.x))
			l.x = (sx if sx != 0.0 else 1.0) * (CAR_HALF_W + 1.4)
			pn.global_position = to_global(l)
			if pn is CharacterBody3D:
				(pn as CharacterBody3D).velocity = Vector3.ZERO


func _build_hit_zone() -> void:
	_hit = Area3D.new()
	_hit.name = "HitZone"
	_hit.collision_layer = 0
	_hit.collision_mask = 2
	_hit.monitoring = false
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(CAR_HALF_W * 2.0 + 0.2, 4.0, _z1 - _z0)
	cs.shape = box
	cs.position = Vector3(0, 2.4, (_z0 + _z1) * 0.5)
	_hit.add_child(cs)
	add_child(_hit)


func _set_hit(on: bool) -> void:
	_hit_on = on
	if _hit:
		_hit.set_deferred("monitoring", on)
	set_physics_process(on)


func _physics_process(delta: float) -> void:
	_cooldown -= delta
	if not _hit_on or _cooldown > 0.0 or _hit == null:
		return
	for b in _hit.get_overlapping_bodies():
		if b.is_in_group("player") and b.has_method("take_damage"):
			b.take_damage(hit_damage, global_position)
			_cooldown = 0.8
			break


func _add_lights() -> void:
	for c in _cars:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.92, 0.75)
		l.light_energy = 1.2
		l.omni_range = 10.0
		l.position = c.position + Vector3(0, 3.4, CAR_LEN * 0.5)
		add_child(l)
	var h := OmniLight3D.new()
	h.light_color = Color(1.0, 0.95, 0.8)
	h.light_energy = 2.5
	h.omni_range = 14.0
	h.position = Vector3(0, 1.4, _z1 + 1.0)
	add_child(h)


func _prepare_materials() -> void:
	for n in find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if src == null:
				continue
			var m := src.duplicate() as BaseMaterial3D
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			m.metallic = 0.0
			m.roughness = 1.0
			var mname := src.resource_name.to_lower()
			if mname.begins_with("light") and m.albedo_texture != null:
				m.emission_enabled = true
				m.emission = Color.WHITE
				m.emission_texture = m.albedo_texture
				m.emission_energy_multiplier = 2.0
			elif mname.begins_with("glass"):
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.albedo_color.a = minf(m.albedo_color.a, 0.35)
			mi.set_surface_override_material(s, m)


func _build_collisions() -> void:
	for n in find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var skip := false
		for p in NO_COLLISION_PREFIX:
			if String(mi.name).begins_with(p):
				skip = true
				break
		if skip:
			continue
		mi.create_trimesh_collision()
		for body in mi.get_children():
			if body is StaticBody3D:
				for c in body.get_children():
					if c is CollisionShape3D and c.shape is ConcavePolygonShape3D:
						(c.shape as ConcavePolygonShape3D).backface_collision = true


func _collect_doors() -> void:
	for car in _cars:
		for n in car.find_children("Door*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi == null or mi.mesh == null or String(mi.name) in END_DOORS:
				continue
			var zc: float = mi.mesh.get_aabb().get_center().z
			var best: float = PAIR_CENTERS[0]
			for c in PAIR_CENTERS:
				if absf(zc - c) < absf(zc - best):
					best = c
			_doors.append({"node": mi, "dir": 1.0 if zc >= best else -1.0})


func _slide_doors(opened: bool, duration: float) -> void:
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for d in _doors:
		var mi: MeshInstance3D = d["node"]
		if is_instance_valid(mi):
			tw.tween_property(mi, "position:z", door_slide * float(d["dir"]) if opened else 0.0, duration)
	doors_changed.emit(opened)
