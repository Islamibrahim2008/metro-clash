extends RefCounted

const CAR_PATH := "res://assets/models/highway/car_sedan.glb"
const BUILDING_PATHS := ["res://assets/models/highway/building_01.glb", "res://assets/models/highway/building_02.glb"]

## Cairo traffic palette: mostly white/silver, a few dark cars and the odd bright one.
## Repetition is the weighting, so there is no extra table to keep in sync.
const PAINTS := [
	Color(0.94, 0.94, 0.92), Color(0.94, 0.94, 0.92), Color(0.94, 0.94, 0.92),
	Color(0.82, 0.83, 0.84), Color(0.82, 0.83, 0.84), Color(0.62, 0.64, 0.66),
	Color(0.08, 0.09, 0.10), Color(0.10, 0.14, 0.24),
	Color(0.52, 0.05, 0.04), Color(0.66, 0.24, 0.04),
	Color(0.80, 0.70, 0.42), Color(0.24, 0.30, 0.24),
]
## Silhouettes carved out of the one supplied model: 0 sedan, 1 microbus, 2 tall estate.
const STYLE_SCALE := [Vector3(1.0, 1.0, 1.0), Vector3(1.0, 1.30, 1.06), Vector3(1.0, 1.14, 1.0)]

static func setup_input() -> void:
	# Car actions now live in project.godot ([input]) like every other action.
	pass

# AABB of all meshes under a node (in the node's parent space)
static func calc_aabb(n: Node, xf: Transform3D = Transform3D.IDENTITY) -> AABB:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	var res := AABB()
	var has := false
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		res = t * (n as MeshInstance3D).mesh.get_aabb()
		has = true
	for c in n.get_children():
		var a := calc_aabb(c, t)
		if a.size != Vector3.ZERO:
			if has:
				res = res.merge(a)
			else:
				res = a
				has = true
	return res

# The car model is long on X (front assumed +X). Rotated so the front faces -Z.
# Press F in game to flip it if the car looks like it drives backwards.
## `style` picks a silhouette from STYLE_SCALE, `col` is the body paint (applied by the
## car_paint shader: dark trim keeps the baked atlas, the panels take the colour).
static func make_car_model(length: float, bottom_y: float, col := Color.WHITE, style := 0) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Flip"
	if not ResourceLoader.exists(CAR_PATH):
		holder.add_child(_placeholder_car(bottom_y))
		paint(holder, col)
		return holder
	var model := (load(CAR_PATH) as PackedScene).instantiate() as Node3D
	var raw := calc_aabb(model)
	var s := length / maxf(raw.size.x, 0.001)
	var stretch: Vector3 = STYLE_SCALE[clampi(style, 0, STYLE_SCALE.size() - 1)]
	model.scale = Vector3(s * stretch.x, s * stretch.y, s * stretch.z)
	model.rotation.y = -PI * 0.5
	var bb := calc_aabb(model)
	var c := bb.get_center()
	model.position = Vector3(-c.x, bottom_y - bb.position.y, -c.z)
	holder.add_child(model)
	paint(holder, col)
	return holder

## Bounding box size of a ready car holder (paint/base already applied).
static func car_size(holder: Node3D) -> Vector3:
	return calc_aabb(holder).size

static func random_paint(rng: RandomNumberGenerator) -> Color:
	return PAINTS[rng.randi() % PAINTS.size()]

## Head, brake and indicator lights fitted to the model bounding box, so they sit on
## the real body instead of a hardcoded car size. Returns the materials to drive.
static func build_lights(body: Node3D, holder: Node3D, with_spot := false) -> Dictionary:
	var bb := calc_aabb(holder)
	var size := bb.size
	if size.z < 0.01:
		size = Vector3(1.9, 1.4, 4.6)
	var hz := size.z * 0.5
	var y := bb.position.y + size.y * 0.46
	var brake_mesh := BoxMesh.new()
	brake_mesh.size = Vector3(size.x * 0.13, size.y * 0.055, 0.05)
	var turn_mesh := BoxMesh.new()
	turn_mesh.size = Vector3(0.10, size.y * 0.07, size.z * 0.12)
	var brake := _lamp(Color(1.0, 0.04, 0.02))
	var head := _lamp(Color(1.0, 0.93, 0.75))
	var tl := _lamp(Color(1.0, 0.45, 0.0))
	var tr := _lamp(Color(1.0, 0.45, 0.0))
	var root := Node3D.new()
	root.name = "Lights"
	body.add_child(root)
	for sx in [-0.37, 0.37]:
		_add_lamp(root, brake_mesh, brake, Vector3(sx * size.x, y, hz - 0.035))
		_add_lamp(root, brake_mesh, head, Vector3(sx * size.x, y - size.y * 0.06, -hz + 0.035))
	for sz in [-0.34, 0.36]:
		_add_lamp(root, turn_mesh, tl, Vector3(-size.x * 0.5 + 0.05, y - size.y * 0.06, sz * size.z))
		_add_lamp(root, turn_mesh, tr, Vector3(size.x * 0.5 - 0.05, y - size.y * 0.06, sz * size.z))
	var spot: SpotLight3D = null
	if with_spot:
		spot = SpotLight3D.new()
		spot.position = Vector3(0.0, y - size.y * 0.10, -hz + 0.12)
		spot.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
		spot.spot_range = 44.0
		spot.spot_angle = 38.0
		spot.spot_angle_attenuation = 1.4
		spot.light_energy = 4.5
		spot.light_color = Color(1.0, 0.95, 0.85)
		spot.shadow_enabled = false
		spot.light_volumetric_fog_energy = 1.2
		spot.distance_fade_enabled = true
		spot.distance_fade_begin = 90.0
		spot.distance_fade_length = 40.0
		spot.visible = false
		root.add_child(spot)
	return {"brake": brake, "head": head, "tl": tl, "tr": tr, "spot": spot, "root": root}

static func _lamp(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color * 0.25
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 0.0
	return m

static func _add_lamp(body: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)

static func tint(root: Node, color: Color) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var m := mi.get_active_material(s) as BaseMaterial3D
				if m != null:
					var d := m.duplicate() as BaseMaterial3D
					d.albedo_color = m.albedo_color * color
					mi.set_surface_override_material(s, d)
	for c in root.get_children():
		tint(c, color)

static var _paint_shader: Shader = null

static func _car_shader() -> Shader:
	if _paint_shader == null:
		_paint_shader = load("res://shaders/vehicle/car_paint.gdshader") as Shader
	return _paint_shader

## Repaints the supplied car model: the baked atlas is dark, so the bright panels are
## recoloured through the car_paint shader while tyres/glass keep the baked detail.
## Safe to call twice (a second call finds the shader override and does nothing).
static func paint(root: Node, color: Color) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var m := mi.get_active_material(s) as BaseMaterial3D
				if m == null:
					continue
				if m.albedo_texture == null:
					var d := m.duplicate() as BaseMaterial3D
					d.albedo_color = m.albedo_color * color
					mi.set_surface_override_material(s, d)
					continue
				var sm := ShaderMaterial.new()
				sm.shader = _car_shader()
				sm.set_shader_parameter("paint", color)
				sm.set_shader_parameter("albedo_tex", m.albedo_texture)
				sm.set_shader_parameter("mr_tex", m.metallic_texture)
				sm.set_shader_parameter("normal_tex", m.normal_texture)
				sm.set_shader_parameter("use_normal", m.normal_texture != null)
				sm.set_shader_parameter("metallic_factor", m.metallic)
				sm.set_shader_parameter("roughness_factor", m.roughness)
				mi.set_surface_override_material(s, sm)
	for c in root.get_children():
		paint(c, color)

# simple stand-in, used only if the car model file is missing
static func _placeholder_car(bottom_y: float) -> Node3D:
	var root := Node3D.new()
	var body := StandardMaterial3D.new()
	body.albedo_color = Color(0.6, 0.02, 0.02)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.02, 0.025, 0.03)
	dark.roughness = 0.15
	var parts := [[Vector3(1.85, 0.55, 4.5), Vector3(0, 0.62, 0), body], [Vector3(1.65, 0.5, 2.2), Vector3(0, 1.12, 0.25), dark],
		[Vector3(1.6, 0.08, 1.5), Vector3(0, 1.4, 0.35), body]]
	for sx in [-0.85, 0.85]:
		for sz in [-1.45, 1.45]:
			parts.append([Vector3(0.28, 0.66, 0.66), Vector3(sx, 0.33, sz), dark])
	for p in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[0]
		bm.material = p[2]
		mi.mesh = bm
		mi.position = p[1] + Vector3(0, bottom_y, 0)
		root.add_child(mi)
	return root
