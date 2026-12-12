class_name PlazaModel
extends StaticBody3D
## جذر أي عمارة/موديل في ExitPlaza. حرّك/لف الجذر، وكبّر/صغّر النود "Model" جواه.
@export_range(0.2, 1.2, 0.01) var brightness := 0.8
@export var unshaded := true
@export var auto_ground := true  ## يوسّط الموديل ويقعده على y=0 عند التشغيل (قفلها لو ظبطت Model بإيدك)


func _ready() -> void:
	var m := get_node_or_null("Model") as Node3D
	if m == null:
		return
	if auto_ground:
		var bb := _aabb(m)
		if bb.size.y > 0.001:
			var c := bb.get_center()
			m.position -= Vector3(c.x, bb.position.y, c.z)
	_shade(m)


func _aabb(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != self:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		var bb: AABB = xf * mi.get_aabb()
		if first:
			out = bb
			first = false
		else:
			out = out.merge(bb)
	return out


func _shade(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s) as BaseMaterial3D
			if src == null:
				continue
			var m := src.duplicate() as BaseMaterial3D
			if unshaded:
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
			m.albedo_color = Color(brightness, brightness, brightness)
			mi.set_surface_override_material(s, m)
