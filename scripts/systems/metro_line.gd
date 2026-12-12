class_name MetroLine
extends Node3D
## خط المترو: محطة A (سطح) -> خندق مفتوح بيهبط -> بوابة نفق -> نفق مغطى (cut-and-cover) -> محطة B (جوفية).
## المسار على X السالب: u = المسافة غرب مركز رصيف A (x = -u). القطر عربيتين MetroTrain بيمشوا على المسار ويشيلوا اللاعب.
## u: 0 رصيف A | U_C1..U_G0 منحنى نزول | ميل G | U_C2..U_END منحنى تسطيح | U_P بوابة النفق | U_B بداية محطة B (z=0 المحلي)

signal arrived(at_b: bool)

const CAR_SCENE := preload("res://assets/models/metro/train_car.glb")

const Y0 := -1.4            ## ارتفاع أصل العربية (قضبان) على السطح
const DROP := 10.15         ## النزول الكلي لحد أرضية محطة B (y=-11.55)
const G := 0.08             ## ميل 8%
const LC := 50.0            ## طول كل منحنى رأسي
const U_C1 := 64.0
const U_G0 := 114.0
const U_C2 := 190.875
const U_END := 240.875
const U_P := 165.875        ## بوابة النفق: سقف النفق بيلمس الأرض
const U_B := 262.0
const U_MESH0 := 59.0       ## بداية الهندسة (عند حيطة نهاية رصيف A)
const U_STOP_B := 297.7     ## مركز القطر عند محطة B
const ZL := -2.35           ## داخل النفق (يطابق فتحة st_entrance)
const ZR := 3.85
const GROUND := -1.05
const BED := 0.5
const ROOF_CLEAR := 5.7
const STEP := 2.0
const CAR_OFFSET := 12.0

@export var travel_time := 34.0
@export var dwell_time := 22.0
@export var first_delay := 3.0

var _cars: Array[MetroTrain] = []
var _u := 0.0
var _at_a := true
var _player: Node3D


# ------------------------------------------------------------ path (static)
static func y_at(u: float) -> float:
	if u <= U_C1:
		return Y0
	if u <= U_G0:
		var t := u - U_C1
		return Y0 - G * t * t / (2.0 * LC)
	if u <= U_C2:
		return Y0 - G * LC * 0.5 - G * (u - U_G0)
	if u <= U_END:
		var t2 := U_END - u
		return Y0 - DROP + G * t2 * t2 / (2.0 * LC)
	return Y0 - DROP


static func center_at(u: float) -> Vector3:
	return Vector3(-u, y_at(u), 0.0)


static func pose_at(u: float) -> Transform3D:
	var t := (center_at(u + 0.5) - center_at(u - 0.5)).normalized()
	var x := Vector3.UP.cross(t).normalized()
	return Transform3D(Basis(x, t.cross(x), t), center_at(u))


## مستطيل قص الأرض فوق الخندق المفتوح (x, z, طول X, عرض Z)
static func trench_rect() -> Rect2:
	var u0 := U_C1
	while y_at(u0) + BED > GROUND - 0.12 and u0 < U_P:
		u0 += 0.5
	return Rect2(-U_P, ZL, U_P - u0, ZR - ZL)


## فتحة سلم محطة B على السطح
static func exit_hole() -> Rect2:
	return Rect2(-U_B - 84.617, 9.61, 5.17, 10.68)


# ------------------------------------------------------------ setup
func _ready() -> void:
	_build_geometry()
	_build_right_of_way()
	_build_cars()
	_place()
	_run()


func _tex(base: Color, amt: float, panels: bool) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(base.r * 1000.0) + int(base.g * 100.0)
	var img := Image.create(32, 32, false, Image.FORMAT_RGB8)
	for y in 32:
		for x in 32:
			var k := 1.0 + rng.randf_range(-amt, amt)
			if panels and (x % 16 == 0 or y % 16 == 0):
				k *= 0.7
			img.set_pixel(x, y, Color(base.r * k, base.g * k, base.b * k))
	return ImageTexture.create_from_image(img)


func _mat(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return m


func _flat(c: Color, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _st(m: Material) -> SurfaceTool:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_material(m)
	return s


func _q(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, u0: float, u1: float, v0: float, v1: float) -> void:
	st.set_normal((b - a).cross(d - a).normalized())
	var vs: Array = [[a, u0, v0], [b, u1, v0], [c, u1, v1], [a, u0, v0], [c, u1, v1], [d, u0, v1]]
	for p in vs:
		st.set_uv(Vector2(p[1], p[2]))
		st.add_vertex(p[0])


func _wire_h(u: float) -> float:
	return lerpf(6.35, 5.55, smoothstep(U_C1, U_G0, u))


func _build_geometry() -> void:
	var sw := _st(_mat(_tex(Color(0.5, 0.49, 0.47), 0.07, true)))
	var sb := _st(_mat(_tex(Color(0.36, 0.33, 0.3), 0.18, false)))
	var sr := _st(_flat(Color(0.32, 0.18, 0.13)))
	var sx := _st(_flat(Color(0.08, 0.08, 0.09)))
	var pts: Array[float] = []
	var uu := U_MESH0
	while uu < U_B:
		pts.append(uu)
		uu += STEP
	pts.append(U_B)
	pts.append(U_P)
	pts.sort()
	for i in pts.size() - 1:
		var ua: float = pts[i]
		var ub: float = pts[i + 1]
		var ya := y_at(ua)
		var yb := y_at(ub)
		var xa := -ua
		var xb := -ub
		var roofed := ua >= U_P - 0.001
		var tu0 := ua / 4.0
		var tu1 := ub / 4.0
		var ba := ya + BED
		var bb := yb + BED
		_q(sb, Vector3(xa, ba, ZL), Vector3(xb, bb, ZL), Vector3(xb, bb, ZR), Vector3(xa, ba, ZR), tu0, tu1, ZL / 4.0, ZR / 4.0)
		var ta := (ya + ROOF_CLEAR) if roofed else GROUND
		var tb := (yb + ROOF_CLEAR) if roofed else GROUND
		if ta - ba > 0.05 or tb - bb > 0.05:
			ta = maxf(ta, ba)
			tb = maxf(tb, bb)
			for z in [ZL, ZR]:
				_q(sw, Vector3(xa, ba, z), Vector3(xb, bb, z), Vector3(xb, tb, z), Vector3(xa, ta, z), tu0, tu1, ba / 4.0, ta / 4.0)
		if roofed:
			_q(sw, Vector3(xa, ya + ROOF_CLEAR, ZL), Vector3(xb, yb + ROOF_CLEAR, ZL), Vector3(xb, yb + ROOF_CLEAR, ZR), Vector3(xa, ya + ROOF_CLEAR, ZR), tu0, tu1, ZL / 4.0, ZR / 4.0)
		for rz in [-0.7175, 0.7175]:
			var t0 := ya + 0.70
			var t1 := yb + 0.70
			var b0 := ya + 0.54
			var b1 := yb + 0.54
			_q(sr, Vector3(xa, t0, rz - 0.035), Vector3(xb, t1, rz - 0.035), Vector3(xb, t1, rz + 0.035), Vector3(xa, t0, rz + 0.035), 0.0, 1.0, 0.0, 1.0)
			_q(sr, Vector3(xa, b0, rz - 0.035), Vector3(xb, b1, rz - 0.035), Vector3(xb, t1, rz - 0.035), Vector3(xa, t0, rz - 0.035), 0.0, 1.0, 0.0, 1.0)
			_q(sr, Vector3(xa, b0, rz + 0.035), Vector3(xb, b1, rz + 0.035), Vector3(xb, t1, rz + 0.035), Vector3(xa, t0, rz + 0.035), 0.0, 1.0, 0.0, 1.0)
		var wa := ya + _wire_h(ua)
		var wb := yb + _wire_h(ub)
		_q(sx, Vector3(xa, wa, -0.03), Vector3(xb, wb, -0.03), Vector3(xb, wb, 0.03), Vector3(xa, wa, 0.03), 0.0, 1.0, 0.0, 1.0)
	# portal head wall (face toward the open trench)
	var yp := y_at(U_P) + ROOF_CLEAR
	_q(sw, Vector3(-U_P, yp, ZL), Vector3(-U_P, yp, ZR), Vector3(-U_P, GROUND, ZR), Vector3(-U_P, GROUND, ZL), ZL / 4.0, ZR / 4.0, yp / 4.0, GROUND / 4.0)

	var vis := ArrayMesh.new()
	var col := ArrayMesh.new()
	sb.commit(col)
	sw.commit(col)
	sb.commit(vis)
	sw.commit(vis)
	sr.commit(vis)
	sx.commit(vis)
	var mi := MeshInstance3D.new()
	mi.name = "RouteMesh"
	mi.mesh = vis
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "RouteBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shp := col.create_trimesh_shape()
	shp.backface_collision = true
	cs.shape = shp
	body.add_child(cs)
	add_child(body)

	# sleepers
	var n := int((U_B - U_MESH0) / 0.65)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3(0.26, 0.14, 2.5)
	mm.mesh = bm
	mm.instance_count = n
	for i in n:
		var su := U_MESH0 + i * 0.65
		var e := (center_at(su - 0.5) - center_at(su + 0.5)).normalized()
		var zax := Vector3(0, 0, 1)
		mm.set_instance_transform(i, Transform3D(Basis(e, zax.cross(e), zax), center_at(su) + Vector3(0, 0.47, 0)))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Sleepers"
	mmi.multimesh = mm
	mmi.material_override = _flat(Color(0.3, 0.28, 0.27))
	add_child(mmi)

	# tunnel lights + lamp strips
	var lamp := MultiMesh.new()
	lamp.transform_format = MultiMesh.TRANSFORM_3D
	var lm := BoxMesh.new()
	lm.size = Vector3(1.6, 0.08, 0.3)
	lamp.mesh = lm
	var lus: Array[float] = []
	var lu := U_P + 6.0
	while lu < U_B - 4.0:
		lus.append(lu)
		lu += 14.0
	lamp.instance_count = lus.size()
	for i in lus.size():
		var c := center_at(lus[i])
		lamp.set_instance_transform(i, Transform3D(Basis.IDENTITY, c + Vector3(0, ROOF_CLEAR - 0.06, 0.75)))
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.9, 0.7)
		l.light_energy = 1.2
		l.omni_range = 13.0
		l.position = c + Vector3(0, ROOF_CLEAR - 0.7, 0.75)
		add_child(l)
	var lmi := MultiMeshInstance3D.new()
	lmi.name = "TunnelLamps"
	lmi.multimesh = lamp
	lmi.material_override = _flat(Color(1.0, 0.95, 0.8), true)
	add_child(lmi)
	var tu := 100.0
	while tu < U_P - 8.0:
		var tl := OmniLight3D.new()
		tl.light_color = Color(0.75, 0.82, 1.0)
		tl.light_energy = 0.7
		tl.omni_range = 14.0
		tl.position = center_at(tu) + Vector3(0, 3.0, 0.75)
		add_child(tl)
		tu += 26.0


# ------------------------------------------------------------ right of way (سياج، بارابيت، أعمدة كهرباء، بوابة النفق)
func _bx(body: StaticBody3D, pos: Vector3, size: Vector3, m: Material, collide: bool = true, show: bool = true) -> void:
	if show:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = m
		mi.position = pos
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		cs.position = pos
		body.add_child(cs)


func _build_right_of_way() -> void:
	var u0 := U_P - trench_rect().size.x          # بداية الخندق (القضبان بتنزل تحت الأرض)
	var uf := U_MESH0 + 1.2                        # بعد حيطة المحطة
	var body := StaticBody3D.new()
	body.name = "RightOfWayBody"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var conc := _mat(_tex(Color(0.5, 0.49, 0.47), 0.07, true))
	var iron := _flat(Color(0.56, 0.58, 0.62))
	var rail := _flat(Color(0.16, 0.17, 0.19))
	var edge_z: Array[float] = [ZL - 0.12, ZR + 0.12]
	# 1) سور حديد على جناب القضبان السطحية (من المحطة لحد بداية الخندق)
	var fl := u0 - uf
	var fcx := -(uf + u0) * 0.5
	for z in edge_z:
		for ry in [GROUND + 0.45, GROUND + 0.95]:
			_bx(body, Vector3(fcx, ry, z), Vector3(fl, 0.06, 0.06), rail, false)
		_bx(body, Vector3(fcx, GROUND + 0.8, z), Vector3(fl, 1.6, 0.2), iron, true, false)
		var pu := uf
		while pu <= u0:
			_bx(body, Vector3(-pu, GROUND + 0.5, z), Vector3(0.14, 1.1, 0.14), iron, false)
			pu += 3.0
	# 2) بارابيت خرساني على حرفي الخندق المفتوح + عقب عند البوابة
	var pl := U_P - u0
	var pcx := -(U_P + u0) * 0.5
	for z in [ZL - 0.2, ZR + 0.2]:
		_bx(body, Vector3(pcx, GROUND + 0.45, z), Vector3(pl, 0.9, 0.4), conc, true)
		_bx(body, Vector3(pcx, GROUND + 0.93, z), Vector3(pl, 0.08, 0.55), conc, false)
	_bx(body, Vector3(-U_P + 0.2, GROUND + 0.45, (ZL + ZR) * 0.5), Vector3(0.4, 0.9, ZR - ZL + 0.8), conc, true)
	# 3) أعمدة الكهرباء على طول الجزء المفتوح (z=2.9 زي المحطة)
	var steel := _flat(Color(0.25, 0.27, 0.3))
	var pu2 := 68.0
	while pu2 < U_P - 6.0:
		var ya := y_at(pu2)
		var base := ya + BED
		var top := ya + _wire_h(pu2) + 1.25
		_bx(body, Vector3(-pu2, (base + top) * 0.5, 2.9), Vector3(0.24, top - base, 0.24), steel, false)
		_bx(body, Vector3(-pu2, ya + _wire_h(pu2) + 0.5, 1.45), Vector3(0.12, 0.14, 3.0), steel, false)
		pu2 += 18.0


# ------------------------------------------------------------ train
func _build_cars() -> void:
	for i in 2:
		var t := MetroTrain.new()
		t.name = "Car%d" % (i + 1)
		t.car_scene = CAR_SCENE
		t.car_count = 1
		t.auto_loop = false
		add_child(t)
		t.visible = true
		t._set_collision(true)
		_cars.append(t)


func _place() -> void:
	for i in _cars.size():
		_cars[i].global_transform = pose_at(_u + (CAR_OFFSET if i == 0 else -CAR_OFFSET))


func _set_u(nu: float) -> void:
	if _player == null or not is_instance_valid(_player) or not _player.is_inside_tree():
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player != null and not _player.is_inside_tree():
		_player = null
	var rider: Node3D = null
	var rl := Vector3.ZERO
	if _player != null:
		for c in _cars:
			var l := c.to_local(_player.global_position)
			if absf(l.x) < 1.7 and absf(l.z) < 11.6 and l.y > 0.9 and l.y < 4.8:
				rider = c
				rl = l
				break
	_u = nu
	_place()
	if rider != null:
		_player.global_position = rider.to_global(rl)


func _doors(open: bool) -> void:
	for c in _cars:
		if open:
			c.open_doors(1.4)
		else:
			c.close_doors(1.4)


func _run() -> void:
	await get_tree().create_timer(first_delay).timeout
	while is_inside_tree():
		_doors(true)
		await get_tree().create_timer(dwell_time).timeout
		_doors(false)
		await get_tree().create_timer(2.4).timeout
		var to := U_STOP_B if _at_a else 0.0
		var tw := create_tween()
		tw.tween_method(_set_u, _u, to, travel_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await tw.finished
		_at_a = not _at_a
		arrived.emit(not _at_a)
		await get_tree().create_timer(0.3).timeout
