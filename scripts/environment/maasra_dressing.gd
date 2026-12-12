class_name MaasraDressing
extends Node3D
## WORLD dressing for the SURFACE Maasra platform (maasra_station.gd). Plan (px,pz) -> world via P().
## Flow runs toward -X (player starts at plan x=23.7 -> world x=16.3, stairs hatch at world x ~ -47..-58).
## Chairs = Prop (RigidBody, layer 8). Pipe = Pipe node (group 'pipes'). Chairs in 'throwable_late' stay frozen until MaasraArenas unfreezes them.

const TEX := "res://assets/textures/"
const X0 := 40.0   ## world_x = X0 - plan_x
const ZOFF := -7.2  ## world_z = plan_z + ZOFF  (plan wall -10.7 -> -17.9)
const WALL_Z := -17.9 ## must equal PLAT_A_Z0 in maasra_station.gd

@export var wall_z_offset := 0.0

## name, texture, plan_x, y(center), plan_z(unused, on wall), height, emission, fallback_width
const POSTERS := [
	["Poster_01", "posters/poster_01.png", 20.0, 1.8, 0.0, 2.2, 0.25, 1.6],
	["Poster_02", "posters/poster_02.png", 31.0, 1.8, 0.0, 2.2, 0.2, 1.6],
	["Poster_03", "posters/poster_03.png", 51.5, 1.8, 0.0, 2.6, 0.3, 3.2],
	["Poster_04", "posters/poster_04.png", 75.0, 1.8, 0.0, 2.6, 0.3, 2.0],
]
const CHAIRS := [
	["Chair_01", 17.9, -8.6, "throwable_late"], ["Chair_02", 19.4, -8.6, "throwable_late"],
	["Chair_03", 23.4, -8.6, "throwable_late"], ["Chair_04", 24.4, -8.6, "throwable_late"],
	["Chair_05", 12.8, -9.5, "throwable"], ["Chair_06", 14.0, -9.5, "throwable"],
	["Chair_07", 9.6, -9.5, "throwable"], ["Chair_08", 35.0, -9.5, "throwable"],
	["Chair_09", 37.6, -9.5, "throwable"], ["Chair_10", 50.0, -9.5, "throwable"],
	["Chair_11", 61.2, -9.5, "throwable"],
]

var _mats: Dictionary = {}


static func P(px: float, pz: float) -> Vector3:
	return Vector3(X0 - px, 0.0, pz + ZOFF)


func _ready() -> void:
	_build_posters()
	for c in CHAIRS:
		_chair(c[0], P(c[1], c[2]), c[3])
	_build_bag()
	_build_kiosk()
	_build_pipe()


func _tex(path: String) -> Texture2D:
	if ResourceLoader.exists(TEX + path):
		return load(TEX + path) as Texture2D
	return null


func _mat(path: String, fallback: Color, emit := 0.0, uv := Vector3.ONE, tint := Color.WHITE) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s|%s" % [path, fallback, emit, uv, tint]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	var t := _tex(path)
	if t:
		m.albedo_texture = t
		m.albedo_color = tint
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		if emit > 0.0:
			m.emission_enabled = true
			m.emission_texture = t
			m.emission_energy_multiplier = emit
	else:
		m.albedo_color = fallback
		if emit > 0.0:
			m.emission_enabled = true
			m.emission = fallback
			m.emission_energy_multiplier = emit
	m.roughness = 1.0
	m.uv1_scale = uv
	_mats[key] = m
	return m


func _box(parent: Node, pos: Vector3, size: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi


func _quad(parent: Node, pos: Vector3, size: Vector2, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	mi.mesh = qm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _solid(parent: Node, pos: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	parent.add_child(cs)


func _body(nm: String, pos: Vector3, yaw := 0.0) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = nm
	b.position = pos
	b.rotation_degrees.y = yaw
	b.collision_layer = 1
	b.collision_mask = 0
	add_child(b)
	return b


func _build_posters() -> void:
	for p in POSTERS:
		var t := _tex(p[1])
		var h: float = p[5]
		var w: float = p[7]
		if t:
			w = h * float(t.get_width()) / float(t.get_height())
		var x: float = X0 - float(p[2])
		var z := WALL_Z + wall_z_offset
		var g := Node3D.new()
		g.name = p[0]
		g.position = Vector3(x, p[3], z)
		g.add_to_group("election_poster")
		add_child(g)
		_box(g, Vector3(0, 0, 0.05), Vector3(w + 0.14, h + 0.14, 0.1), _mat("", Color(0.16, 0.12, 0.09)))
		var m := _mat(p[1], Color(0.85, 0.7, 0.29), p[6])
		_quad(g, Vector3(0, 0, 0.11), Vector2(w, h), m)


func _chair(nm: String, pos: Vector3, grp: String) -> void:
	var c := Prop.new()
	c.name = nm
	c.mass = 4.0
	c.throw_damage = 12
	c.breaks_on_hit = false
	c.grip_offset = Vector3(0, 0.45, -0.2)
	c.position = pos + Vector3(0, 0.02, 0)
	c.add_to_group(grp)
	add_child(c)
	if grp == "throwable_late":
		c.freeze = true
		c.collision_layer = 1
		c.collision_mask = 0
	else:
		c.collision_layer = 8
		c.collision_mask = 13
	var seat := _mat("env/chair_blue.png", Color("#3b6ea5"))
	var metal := _mat("env/pipe_rust.png", Color(0.35, 0.33, 0.33), 0.0, Vector3.ONE, Color(0.55, 0.55, 0.6))
	_box(c, Vector3(0, 0.45, 0), Vector3(0.5, 0.06, 0.5), seat)
	_box(c, Vector3(0, 0.72, -0.225), Vector3(0.5, 0.42, 0.05), seat, Vector3(-6, 0, 0))
	for sx in [-0.21, 0.21]:
		for sz in [-0.21, 0.21]:
			_box(c, Vector3(sx, 0.21, sz), Vector3(0.04, 0.42, 0.04), metal)
	_solid(c, Vector3(0, 0.45, 0), Vector3(0.5, 0.9, 0.5))


func _build_bag() -> void:
	var b := _body("Bag_Swap", P(21.4, -8.7))
	b.add_to_group("bag_swap")
	var cloth := _mat("env/bag_cloth.png", Color(0.2, 0.3, 0.2))
	_box(b, Vector3(0, 0.15, 0), Vector3(0.55, 0.3, 0.28), cloth)
	_box(b, Vector3(0, 0.33, 0), Vector3(0.3, 0.05, 0.05), cloth)
	_solid(b, Vector3(0, 0.15, 0), Vector3(0.55, 0.3, 0.28))


func _build_kiosk() -> void:
	var kp := P(3.4, -9.7) # back face stays ~0.4m off the wall
	var k := _body("Kiosk", kp)
	var body := _mat("env/kiosk_body.png", Color(0.45, 0.2, 0.15), 0.0, Vector3(2, 2, 1))
	_box(k, Vector3(0, 1.2, 0), Vector3(2.6, 2.4, 1.2), body)
	_solid(k, Vector3(0, 1.2, 0), Vector3(2.6, 2.4, 1.2))
	_quad(k, Vector3(0, 1.35, 0.605), Vector2(1.9, 0.95), _mat("env/kiosk_front.png", Color(1.0, 0.8, 0.4), 0.7))
	_box(k, Vector3(0, 0.9, 0.8), Vector3(2.2, 0.07, 0.4), _mat("env/pipe_rust.png", Color(0.4, 0.3, 0.25), 0.0, Vector3(2, 1, 1), Color(0.6, 0.5, 0.4)))
	_box(k, Vector3(0, 1.98, 0.95), Vector3(2.8, 0.06, 0.9), _mat("env/kiosk_awning.png", Color(0.7, 0.15, 0.12), 0.0, Vector3(2, 1, 1)), Vector3(-12, 0, 0))
	_quad(k, Vector3(0, 2.2, 0.606), Vector2(2.2, 0.55), _mat("env/kiosk_sign.png", Color(1.0, 0.85, 0.3), 1.1))
	var l := OmniLight3D.new()
	l.position = Vector3(0, 1.7, 1.6)
	l.light_color = Color(1.0, 0.78, 0.45)
	l.light_energy = 0.9
	l.omni_range = 5.0
	k.add_child(l)


## A2 hangable pipe along the wall, plan x 29.5..35.5 (axis = world X)
func _build_pipe() -> void:
	var cx := X0 - 32.5
	var z := WALL_Z + 0.55
	var y := 2.5
	var pp := Pipe.new()
	pp.name = "Pipe_A2"
	pp.length = 6.0
	pp.radius = 0.09
	pp.ceiling_y = 0.0
	pp.position = Vector3(cx, y, z)
	add_child(pp)
	var rust := _mat("env/pipe_rust.png", Color(0.42, 0.25, 0.15), 0.0, Vector3(4, 1, 1))
	for dx in [-2.8, 0.0, 2.8]:
		_box(self, Vector3(cx + dx, y, (z + WALL_Z) * 0.5 + 0.02), Vector3(0.12, 0.12, 0.55), rust)
