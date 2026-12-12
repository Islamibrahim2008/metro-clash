extends RefCounted

const CAR_PATH := "res://assets/models/highway/car_sedan.glb"
const BUILDING_PATHS := ["res://assets/models/highway/building_01.glb", "res://assets/models/highway/building_02.glb"]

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
static func make_car_model(length: float, bottom_y: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Flip"
	if not ResourceLoader.exists(CAR_PATH):
		holder.add_child(_placeholder_car(bottom_y))
		return holder
	var model := (load(CAR_PATH) as PackedScene).instantiate() as Node3D
	var raw := calc_aabb(model)
	var s := length / raw.size.x
	model.scale = Vector3.ONE * s
	model.rotation.y = -PI * 0.5
	var bb := calc_aabb(model)
	var c := bb.get_center()
	model.position = Vector3(-c.x, bottom_y - bb.position.y, -c.z)
	holder.add_child(model)
	return holder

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

# glossy clear-coated paint so the car picks up sky, street lamps and reflections
static func paint(root: Node, color: Color) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var m := mi.get_active_material(s) as BaseMaterial3D
				if m != null:
					var d := m.duplicate() as BaseMaterial3D
					d.albedo_color = m.albedo_color * color
					d.roughness = minf(d.roughness, 0.28)
					d.metallic = minf(maxf(d.metallic, 0.1), 0.2)
					d.clearcoat_enabled = true
					d.clearcoat = 0.5
					d.clearcoat_roughness = 0.04
					mi.set_surface_override_material(s, d)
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
