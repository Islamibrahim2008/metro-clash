class_name Pipe
extends Node3D
## Hang-able pipe. Axis = local X (rotate on Y only). Player grabs it in mid-air and holds it with both palms.
## Leave without children to get an auto mesh (pipe + ceiling hangers); or add your own mesh and set auto_mesh=false.

@export var length: float = 4.0
@export var radius: float = 0.05
@export var end_margin: float = 0.3  ## player can't shimmy past this distance from the ends
@export var auto_mesh: bool = true
@export var ceiling_y: float = 6.3  ## world Y hangers reach up to (0 = no hangers)
@export var hanger_spacing: float = 3.0


func _ready() -> void:
	add_to_group("pipes")
	if auto_mesh and get_child_count() == 0:
		_build_mesh()


func _build_mesh() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.24, 0.2)
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = length
	cyl.radial_segments = 8
	cyl.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.rotation_degrees.z = 90.0
	add_child(mi)
	var up := ceiling_y - global_position.y
	if ceiling_y <= 0.0 or up < 0.3:
		return
	var n := maxi(2, int(ceil(length / hanger_spacing)) + 1)
	for i in n:
		var x := lerpf(-length * 0.5 + 0.35, length * 0.5 - 0.35, float(i) / float(n - 1))
		var rod := CylinderMesh.new()
		rod.top_radius = 0.018
		rod.bottom_radius = 0.018
		rod.height = up
		rod.radial_segments = 6
		rod.material = mat
		var rm := MeshInstance3D.new()
		rm.mesh = rod
		rm.position = Vector3(x, up * 0.5, 0.0)
		add_child(rm)
		var collar := BoxMesh.new()
		collar.size = Vector3(0.09, radius * 2.0 + 0.05, radius * 2.0 + 0.05)
		collar.material = mat
		var cm := MeshInstance3D.new()
		cm.mesh = collar
		cm.position = Vector3(x, 0.0, 0.0)
		add_child(cm)


func axis() -> Vector3:
	return global_transform.basis.x.normalized()


## Closest point on the pipe centre line (clamped inside the end margins).
func closest_point(p: Vector3) -> Vector3:
	var a := axis()
	var half := maxf(length * 0.5 - end_margin, 0.0)
	var t := clampf((p - global_position).dot(a), -half, half)
	return global_position + a * t
