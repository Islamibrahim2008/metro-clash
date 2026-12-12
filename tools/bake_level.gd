@tool
extends EditorScript
## File > Run (Ctrl+Shift+X) while maasra_level.tscn (or maasra_station.tscn) is open and saved.
## Turns the code-built "Generated" world into real saved nodes: grouped sections, readable names,
## collision attached to its mesh (move the mesh = move the collision), MultiMesh expanded to single nodes.
## Undo the bake: select the MaasraStation node > Inspector > tick "Rebuild Now".

const MAX_MULTI := 2500    # MultiMesh bigger than this stays as MultiMesh
const MAX_TOTAL := 8000    # total expanded instances budget
const TEX_DIR := "res://resources/baked/"

var _expanded := 0
var _skipped: Array[String] = []


func _run() -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		push_error("bake: open the scene first")
		return
	var st := _find_station(root)
	if st == null:
		push_error("bake: no MaasraStation in this scene")
		return
	_apply_level_holes(root, st)
	st.rebuild_now = true # fresh code build with the final holes (Props are kept)
	var gen := st.get_node_or_null("Generated")
	if gen == null:
		push_error("bake: Generated missing after rebuild")
		return
	_expand_multimeshes(gen)
	_attach_collision(gen)
	_rename_tree(gen)
	var props := st.get_node_or_null("Props")
	if props != null:
		_rename_tree(props)
	_externalize_textures(gen, root.name)
	_set_owner(gen, gen, root)
	gen.set_meta("baked", true)
	var err := EditorInterface.save_scene()
	print("bake: done | expanded=%d | left as MultiMesh=%s | save=%s" % [_expanded, str(_skipped), error_string(err)])


func _find_station(root: Node) -> MaasraStation:
	if root is MaasraStation:
		return root as MaasraStation
	for n in root.find_children("*", "Node3D", true, false):
		if n is MaasraStation:
			return n as MaasraStation
	return null


## Same holes MaasraLevel._enter_tree applies at runtime, so the baked ground matches the metro trench.
func _apply_level_holes(root: Node, st: MaasraStation) -> void:
	var sc := root.get_script() as Script
	if sc == null or not sc.resource_path.ends_with("maasra_level.gd"):
		return
	var eh: Array[Rect2] = [MetroLine.exit_hole()]
	st.stair_hole_enabled = true
	st.stair_hole = MetroLine.trench_rect()
	st.extra_holes = eh


func _expand_multimeshes(gen: Node) -> void:
	var k := 0
	for n in gen.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		var mm := mmi.multimesh
		if mm == null or mm.mesh == null:
			continue
		if mm.use_colors or mm.use_custom_data or mm.instance_count > MAX_MULTI or _expanded + mm.instance_count > MAX_TOTAL:
			_skipped.append(String(mmi.name))
			continue
		var parent := mmi.get_parent()
		var holder := Node3D.new()
		holder.transform = mmi.transform
		var base := mm.mesh.get_class().replace("Mesh", "")
		k += 1
		parent.add_child(holder)
		parent.move_child(holder, mmi.get_index())
		holder.name = "Multi_%s_%02d" % [base, k]
		for i in mm.instance_count:
			var mi := MeshInstance3D.new()
			mi.mesh = mm.mesh
			mi.material_override = mmi.material_override
			mi.cast_shadow = mmi.cast_shadow
			mi.transform = mm.get_instance_transform(i)
			holder.add_child(mi)
			mi.name = "%s_%03d" % [base, i]
		_expanded += mm.instance_count
		parent.remove_child(mmi)
		mmi.free()


func _key(p: Vector3, s: Vector3) -> String:
	return "%.3f,%.3f,%.3f|%.3f,%.3f,%.3f" % [p.x, p.y, p.z, s.x, s.y, s.z]


## Moves each StaticBody3D under the mesh it was generated with (Box: same pos+size, Plane ground: slab under it).
func _attach_collision(gen: Node) -> void:
	var parents: Array[Node] = [gen]
	parents.append_array(gen.find_children("*", "Node3D", true, false))
	for par in parents:
		var boxes := {}
		var planes := {}
		for c in par.get_children():
			var mi := c as MeshInstance3D
			if mi == null or mi.rotation_degrees != Vector3.ZERO:
				continue
			if mi.mesh is BoxMesh:
				boxes[_key(mi.position, (mi.mesh as BoxMesh).size)] = mi
			elif mi.mesh is PlaneMesh:
				var ps := (mi.mesh as PlaneMesh).size
				planes[_key(mi.position + Vector3(0, -0.5, 0), Vector3(ps.x, 1.0, ps.y))] = mi
		var moves: Array = []
		for c in par.get_children():
			var sb := c as StaticBody3D
			if sb == null or sb.get_child_count() != 1:
				continue
			var cs := sb.get_child(0) as CollisionShape3D
			if cs == null or not (cs.shape is BoxShape3D) or sb.rotation != Vector3.ZERO:
				continue
			var k := _key(sb.position, (cs.shape as BoxShape3D).size)
			var is_box := boxes.has(k)
			var mi: MeshInstance3D = (boxes[k] if is_box else planes.get(k)) as MeshInstance3D
			if mi != null and mi.get_node_or_null("Collision") == null:
				moves.append([sb, mi, Vector3.ZERO if is_box else Vector3(0, -0.5, 0)])
		for m in moves:
			var sb2: StaticBody3D = m[0]
			var mesh: MeshInstance3D = m[1]
			par.remove_child(sb2)
			mesh.add_child(sb2)
			sb2.name = "Collision"
			sb2.position = m[2]
			sb2.get_child(0).name = "Shape"


func _prefix(n: Node) -> String:
	if n is MeshInstance3D:
		var m := (n as MeshInstance3D).mesh
		return "Mesh" if m == null else m.get_class().replace("Mesh", "")
	if n is StaticBody3D:
		return "Collision"
	if n is CollisionShape3D:
		return "Shape"
	if n is OmniLight3D or n is SpotLight3D or n is DirectionalLight3D:
		return "Light"
	if n is Label3D:
		return "Label"
	if n is GPUParticles3D:
		return "Particles"
	return n.get_class()


func _rename_tree(n: Node) -> void:
	var counts := {}
	for c in n.get_children():
		if c.has_meta("egy_mesh"):
			continue
		if String(c.name).contains("@"):
			var pf := _prefix(c)
			counts[pf] = int(counts.get(pf, 0)) + 1
			c.name = "%s_%03d" % [pf, counts[pf]]
		if c.scene_file_path == "":
			_rename_tree(c)


## Procedural ImageTextures -> small external .res files so the .tscn stays light.
func _externalize_textures(gen: Node, scene_name: String) -> void:
	var dir := "%s%s/" % [TEX_DIR, scene_name]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var seen := {}
	var i := 0
	for mi in gen.find_children("*", "MeshInstance3D", true, false):
		var mat := (mi as MeshInstance3D).material_override as BaseMaterial3D
		if mat == null:
			continue
		for prop in ["albedo_texture", "emission_texture"]:
			var t := mat.get(prop) as ImageTexture
			if t == null or seen.has(t) or t.resource_path != "":
				continue
			i += 1
			var path := "%stex_%03d.res" % [dir, i]
			if ResourceSaver.save(t, path) == OK:
				t.take_over_path(path)
			seen[t] = true


func _set_owner(n: Node, root_of_bake: Node, owner_root: Node) -> void:
	n.owner = owner_root
	if n != root_of_bake and n.scene_file_path != "":
		return
	for c in n.get_children():
		if c.has_meta("egy_mesh"):
			continue
		_set_owner(c, root_of_bake, owner_root)
