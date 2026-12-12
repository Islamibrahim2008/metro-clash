extends Node
## Station life: moths around the globe lamps, faint steam from the track bed, litter on the platform.
## Visual only, local on every peer. Created by Gfx.

const MOTHS := 22          # per lamp post
const STEAM := 26          # per vent
const LITTER := 4

var _station: MaasraStation
var _moths: Array[GPUParticles3D] = []
var _litter: Array[GPUParticles3D] = []
var _timer: float = 0.0


func _ready() -> void:
	if get_parent().get("default_weather") == null:   # stray copy, Gfx creates the real one
		set_process(false)
		queue_free()


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 1.0
	if _station == null or not is_instance_valid(_station):
		_find_station()
	_apply_weather()


func _find_station() -> void:
	for n in get_tree().root.find_children("*", "Node3D", true, false):
		if n is MaasraStation:
			_station = n as MaasraStation
			_moths.clear()
			_litter.clear()
			_add_moths()
			_add_steam()
			_add_litter()
			_boost_neon()
			return


func _apply_weather() -> void:
	var w := get_parent().get_node_or_null("WeatherFX")
	if w == null:
		return
	var kind := String(w.get("kind"))
	var wet := ["drizzle", "rain", "storm", "windy", "dust"].has(kind)
	for p in _moths:
		if is_instance_valid(p):
			p.visible = not wet and kind != "dust"
	for p in _litter:
		if is_instance_valid(p):
			p.visible = not wet
			p.speed_scale = 3.0 if kind == "dust" else 1.0


## Coloured signs go HDR so they pass the glow threshold.
func _boost_neon() -> void:
	for n in _station.find_children("*", "Label3D", true, false):
		var l := n as Label3D
		var c := l.modulate
		if not l.shaded and c.s > 0.45 and c.v > 0.6 and not l.has_meta("neon"):
			l.set_meta("neon", true)
			l.modulate = Color(c.r * 2.4, c.g * 2.4, c.b * 2.4, c.a)


# ---------------------------------------------------------------- moths

## The globe lamps are the only 0.28 m spheres: one swarm per post.
func _add_moths() -> void:
	var posts := {}
	for n in _station.find_children("*", "MeshInstance3D", true, false):
		var sm := (n as MeshInstance3D).mesh as SphereMesh
		if sm != null and absf(sm.radius - 0.28) < 0.005:
			var post := n.get_parent() as Node3D
			posts[post] = (n as MeshInstance3D).global_position.y
	for post: Node3D in posts:
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm.emission_sphere_radius = 0.8
		pm.direction = Vector3(1, 0, 0)
		pm.spread = 180.0
		pm.initial_velocity_min = 0.2
		pm.initial_velocity_max = 0.6
		pm.gravity = Vector3.ZERO
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 2.5
		pm.turbulence_noise_scale = 1.5
		pm.turbulence_influence_min = 0.2
		pm.turbulence_influence_max = 0.5
		pm.scale_min = 0.5
		pm.scale_max = 1.3
		pm.color_ramp = _ramp(1.0)
		var mat := _billboard(Color(1.0, 0.88, 0.6), null)
		var p := _particles(MOTHS, 4.0, pm, _quad(0.035, mat))
		p.visibility_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
		p.visibility_range_end = 45.0
		_station.add_child(p)
		p.global_position = Vector3(post.global_position.x, posts[post], post.global_position.z)
		_moths.append(p)


# ---------------------------------------------------------------- steam

func _add_steam() -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var mat := _billboard(Color(0.8, 0.82, 0.9), tex)
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.5
	var grow := Curve.new()
	grow.max_value = 2.0
	grow.add_point(Vector2(0.0, 0.3))
	grow.add_point(Vector2(1.0, 2.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.7, 0.05, 0.3)
	pm.direction = Vector3.UP
	pm.spread = 18.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.55
	pm.gravity = Vector3(0.12, 0.04, 0.0)
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.scale_curve = grow_tex
	pm.color_ramp = _ramp(0.11)
	var quad := _quad(1.1, mat)
	var z := (MaasraStation.PLAT_A_Z1 + MaasraStation.PLAT_B_Z0) * 0.5
	for x: float in [-70.0, -42.0, -16.0, 14.0, 38.0, 68.0]:
		var p := _particles(STEAM, 6.0, pm, quad)
		p.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 7, 8))
		p.visibility_range_end = 70.0
		_station.add_child(p)
		p.global_position = Vector3(x, MaasraStation.GROUND_Y + 0.15, z + (1.5 if x > 0.0 else -1.5))


# ---------------------------------------------------------------- leaves / litter

func _add_litter() -> void:
	var colors: Array[Color] = [Color(0.45, 0.33, 0.12), Color(0.25, 0.3, 0.1), Color(0.8, 0.78, 0.7), Color(0.5, 0.22, 0.1)]
	for i in LITTER:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = colors[i % colors.size()]
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.9
		var mesh := PlaneMesh.new()
		mesh.size = Vector2(0.22, 0.15) if i != 2 else Vector2(0.3, 0.21)   # 2 = paper
		mesh.material = mat
		var pm := ParticleProcessMaterial.new()
		pm.particle_flag_rotate_y = true
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(7.0, 0.0, 4.0)
		pm.direction = Vector3(1.0, 0.0, 0.25)
		pm.spread = 25.0
		pm.flatness = 1.0
		pm.initial_velocity_min = 0.25
		pm.initial_velocity_max = 0.8
		pm.gravity = Vector3.ZERO
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		pm.angular_velocity_min = -70.0
		pm.angular_velocity_max = 70.0
		var p := _particles(1, 11.0 + i * 2.3, pm, mesh)
		p.visibility_aabb = AABB(Vector3(-20, -1, -12), Vector3(40, 3, 24))
		_station.add_child(p)
		var z := lerpf(MaasraStation.PLAT_A_Z0 + 5.0, MaasraStation.PLAT_A_Z1 - 4.5, float(i) / float(LITTER - 1))
		p.global_position = Vector3(-18.0 + i * 11.0, 0.03 + i * 0.004, z)
		_litter.append(p)


# ---------------------------------------------------------------- helpers

func _particles(amount: int, lifetime: float, pm: ParticleProcessMaterial, mesh: Mesh) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.preprocess = lifetime
	p.randomness = 1.0
	p.local_coords = false
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _quad(size: float, mat: Material) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = mat
	return q


func _billboard(color: Color, tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_color = color
	m.albedo_texture = tex
	return m


## fade in, hold, fade out
func _ramp(peak: float) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, peak), Color(1, 1, 1, peak), Color(1, 1, 1, 0)])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t
