extends RefCounted
# Small mesh-building helpers.

# Adds a triangle whose front faces the given normal (handles winding for you).
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3,
		ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b; b = c; c = t
		var tu := ub; ub = uc; uc = tu
	for v in [[a, ua], [b, ub], [c, uc]]:
		st.set_normal(n)
		st.set_uv(v[1])
		st.add_vertex(v[0])

static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3,
		ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, ud := Vector2.ZERO) -> void:
	tri(st, a, b, c, n, ua, ub, uc)
	tri(st, a, c, d, n, ua, uc, ud)

static func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

static func mat(color: Color, rough := 0.9, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m

static func glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := mat(color, 0.4)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

static func _part(st: SurfaceTool, m: Mesh, pos: Vector3, scale := Vector3.ONE, rot := Vector3.ZERO) -> void:
	st.append_from(m, 0, Transform3D(Basis.from_euler(rot).scaled_local(scale), pos))

static func _cyl(top: float, bottom: float, h: float, seg := 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

static func _ball(r: float, seg := 10, rings := 6) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = rings
	return s

static func pine() -> ArrayMesh:
	var st := begin()
	_part(st, _cyl(1.0, 2.0, 2.6), Vector3(0, 2.6, 0))
	_part(st, _cyl(0.6, 1.6, 2.3), Vector3(0, 4.3, 0))
	_part(st, _cyl(0.0, 1.15, 2.2), Vector3(0, 6.0, 0))
	return st.commit()

static func crown() -> ArrayMesh:
	var st := begin()
	_part(st, _ball(1.5), Vector3(0, 4.3, 0))
	_part(st, _ball(1.1), Vector3(1.0, 3.8, 0.3))
	_part(st, _ball(1.15), Vector3(-0.9, 3.9, -0.4))
	_part(st, _ball(0.95), Vector3(0.1, 5.4, 0.2))
	return st.commit()

static func trunk(h := 3.6) -> ArrayMesh:
	var st := begin()
	_part(st, _cyl(0.16, 0.3, h, 7), Vector3(0, h * 0.5, 0))
	return st.commit()

static func fronds() -> ArrayMesh:
	var st := begin()
	for k in range(9):
		var a := TAU * k / 9.0
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x) * 0.45
		var p0 := Vector3(0, 6.0, 0)
		var p1 := p0 + d * 1.6 + Vector3(0, 0.55, 0)
		var p2 := p0 + d * 3.1 + Vector3(0, -0.55, 0)
		tri(st, p0, p1 + side, p1 - side, Vector3.UP)
		tri(st, p1 + side, p2, p1 - side, Vector3.UP)
	return st.commit()

static func cactus() -> ArrayMesh:
	var st := begin()
	_part(st, _cyl(0.28, 0.34, 3.4), Vector3(0, 1.7, 0))
	_part(st, _ball(0.28), Vector3(0, 3.4, 0))
	for sx in [-1.0, 1.0]:
		var y := 1.6 if sx < 0 else 2.2
		_part(st, _cyl(0.18, 0.18, 0.8), Vector3(sx * 0.55, y, 0), Vector3.ONE, Vector3(0, 0, PI * 0.5))
		_part(st, _cyl(0.17, 0.18, 1.2), Vector3(sx * 0.9, y + 0.55, 0))
		_part(st, _ball(0.17), Vector3(sx * 0.9, y + 1.15, 0))
	return st.commit()

static func rock() -> ArrayMesh:
	var base := _ball(1.0, 7, 4).get_mesh_arrays()
	var verts: PackedVector3Array = base[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = base[Mesh.ARRAY_INDEX]
	var st := begin()
	st.set_smooth_group(-1)
	for i in idx:
		var v := verts[i]
		var k := 0.75 + 0.5 * absf(sin(v.x * 7.1 + v.y * 13.3 + v.z * 5.7))
		st.add_vertex(v * k * Vector3(1.0, 0.7, 1.0))
	st.generate_normals()
	return st.commit()

static func grass() -> ArrayMesh:
	var st := begin()
	for k in range(7):
		var a := TAU * k / 7.0 + k * 0.7
		var o := Vector3(cos(a), 0, sin(a)) * (0.05 + 0.04 * k)
		var side := Vector3(-sin(a * 2.0), 0, cos(a * 2.0)) * 0.035
		var top := o * 2.2 + Vector3(0, 0.35 + 0.05 * (k % 3), 0)
		tri(st, o - side, top, o + side, Vector3.UP)
	return st.commit()

static func bush() -> ArrayMesh:
	var st := begin()
	_part(st, _ball(0.55, 8, 5), Vector3(0, 0.35, 0))
	_part(st, _ball(0.4, 8, 5), Vector3(0.45, 0.25, 0.15))
	_part(st, _ball(0.42, 8, 5), Vector3(-0.4, 0.22, -0.2))
	return st.commit()

static func dead_tree() -> ArrayMesh:
	var st := begin()
	_part(st, _cyl(0.08, 0.22, 2.8, 6), Vector3(0, 1.4, 0))
	_part(st, _cyl(0.03, 0.09, 1.6, 5), Vector3(0.55, 2.4, 0), Vector3.ONE, Vector3(0, 0, -0.9))
	_part(st, _cyl(0.03, 0.08, 1.3, 5), Vector3(-0.45, 2.0, 0.1), Vector3.ONE, Vector3(0.2, 0, 1.0))
	_part(st, _cyl(0.02, 0.06, 1.1, 5), Vector3(0.1, 2.9, -0.3), Vector3.ONE, Vector3(-0.7, 0, -0.2))
	return st.commit()

static func flower() -> ArrayMesh:
	var st := begin()
	for k in range(5):
		var a := TAU * k / 5.0
		var o := Vector3(cos(a), 0, sin(a)) * (0.12 + 0.05 * k)
		var c := o + Vector3(0, 0.22 + 0.04 * (k % 3), 0)
		var x := Vector3(0.055, 0, 0)
		var z := Vector3(0, 0, 0.055)
		quad(st, c - x, c - z, c + x, c + z, Vector3.UP)
	return st.commit()
