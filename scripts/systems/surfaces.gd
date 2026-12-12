extends Node
## Material system (autoload name: Surfaces). Visual only, local on every peer.
## Presets on top of ps1_lit.gdshader: concrete / asphalt / metal / plastic,
## global wetness (puddles), optional toon per object, cheap reflections.

const SHADER := "res://shaders/ps1_lit.gdshader"

const KINDS := {
	"concrete": {"roughness": 0.85, "specular_strength": 0.3, "metallic": 0.0, "wet_amount": 0.7,
		"normal_strength": 0.8, "albedo_color": Color(0.92, 0.9, 0.86)},
	"asphalt": {"roughness": 0.92, "specular_strength": 0.35, "metallic": 0.0, "wet_amount": 1.0,
		"normal_strength": 1.0, "albedo_color": Color(0.55, 0.55, 0.57), "sand_amount": 0.1, "dust_amount": 0.1},
	"metal": {"roughness": 0.38, "specular_strength": 1.0, "metallic": 0.85, "wet_amount": 0.3,
		"normal_strength": 0.6, "sand_amount": 0.0, "dust_amount": 0.05, "band_mix": 0.2},
	"plastic": {"roughness": 0.45, "specular_strength": 0.8, "metallic": 0.0, "wet_amount": 0.15,
		"normal_strength": 0.3, "sand_amount": 0.0, "dust_amount": 0.0},
}

var _shader: Shader
var _wet: float = 0.0
var _tw: Tween


func _ready() -> void:
	_shader = load(SHADER) as Shader
	RenderingServer.global_shader_parameter_set("wet_level", 0.0)


## New material from a preset. Textures optional (orm: R=AO G=roughness B=metal).
func make(kind: String, albedo: Texture2D = null, normal: Texture2D = null, orm: Texture2D = null, extra: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader
	if albedo: m.set_shader_parameter("albedo_tex", albedo)
	if normal: m.set_shader_parameter("normal_tex", normal)
	if orm:
		m.set_shader_parameter("orm_tex", orm)
		m.set_shader_parameter("orm_amount", 1.0)
	_set_all(m, KINDS.get(kind, {}))
	_set_all(m, extra)
	return m


## Re-skin existing meshes (ps1_lit or StandardMaterial3D) with a preset. Textures are kept.
func apply(root: Node, kind: String, extra: Dictionary = {}) -> void:
	var params: Dictionary = KINDS.get(kind, {}).duplicate()
	params.merge(extra, true)
	_edit(root, params, true)


## Toon shading for selected objects only (amount 0..1). Pass 0.0 to turn it off.
func toonify(root: Node, amount: float = 1.0) -> void:
	_edit(root, {"toon": amount}, false)


## Global wetness 0..1 (rain, wet street). Fades over `time` seconds.
func set_wetness(v: float, time: float = 2.0) -> void:
	if _tw: _tw.kill()
	_tw = create_tween()
	_tw.tween_method(func(x: float) -> void:
		_wet = x
		RenderingServer.global_shader_parameter_set("wet_level", x), _wet, clampf(v, 0.0, 1.0), maxf(time, 0.01))


## One static probe (updates once, almost free). Good for metal in the metro.
func add_reflection_probe(parent: Node3D, local_pos: Vector3, size: Vector3 = Vector3(20, 6, 20), interior: bool = true) -> ReflectionProbe:
	var p := ReflectionProbe.new()
	p.update_mode = ReflectionProbe.UPDATE_ONCE
	p.size = size
	p.interior = interior
	p.box_projection = true
	p.position = local_pos
	parent.add_child(p)
	return p


func _set_all(m: ShaderMaterial, d: Dictionary) -> void:
	for k in d:
		m.set_shader_parameter(k, d[k])


func _edit(root: Node, params: Dictionary, convert_standard: bool) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i)
			var sm: ShaderMaterial = null
			if mat is ShaderMaterial and (mat as ShaderMaterial).shader == _shader:
				sm = mat.duplicate() as ShaderMaterial
			elif convert_standard and mat is StandardMaterial3D:
				var st := mat as StandardMaterial3D
				sm = make("", st.albedo_texture, st.normal_texture if st.normal_enabled else null)
				sm.set_shader_parameter("albedo_color", st.albedo_color)
			if sm == null:
				continue
			_set_all(sm, params)
			mi.set_surface_override_material(i, sm)
