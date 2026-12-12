extends Node3D
# Tyre smoke, road spray, dust, sparks and skid marks.

const SKIDS := 1400

var car: Node3D
var smoke: Array = []
var spray: Array = []
var dust: Array = []
var sparks: GPUParticles3D
var skid_mm: MultiMesh
var skid_i := 0
var last_pos: Array = [null, null]
var spark_hold := 0.0

func _ready() -> void:
	for k in range(2):
		smoke.append(_puffs(Color(0.82, 0.82, 0.84, 0.5), 60, 1.4, 0.9, 1.0))
		spray.append(_puffs(Color(0.7, 0.76, 0.84, 0.16), 90, 0.6, 0.7, -1.5))
		dust.append(_puffs(Color(0.55, 0.42, 0.26, 0.35), 50, 1.3, 1.0, 0.4))
	sparks = _sparks()
	skid_mm = MultiMesh.new()
	skid_mm.transform_format = MultiMesh.TRANSFORM_3D
	skid_mm.use_colors = true
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	skid_mm.mesh = pm
	skid_mm.instance_count = SKIDS
	var hidden := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	for i in range(SKIDS):
		skid_mm.set_instance_transform(i, hidden)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = skid_mm
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.7
	m.render_priority = -1
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1e5, -100, -1e6), Vector3(2e5, 200, 2e6))
	add_child(mi)

func _soft_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t

func _puffs(color: Color, amount: int, life: float, size: float, rise: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 30, 80))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.2
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 75.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3(0, rise, 0)
	pm.damping_min = 0.5
	pm.damping_max = 1.5
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.3))
	sc.add_point(Vector2(1, 1.8))
	sc.max_value = 2.0
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.particles_anim_h_frames = 1
	m.particles_anim_v_frames = 1
	m.vertex_color_use_as_albedo = true
	m.albedo_color = color
	m.albedo_texture = _soft_texture()
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.6
	q.material = m
	p.draw_pass_1 = q
	add_child(p)
	return p

func _sparks() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 0.55
	p.local_coords = false
	p.emitting = false
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	p.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 30, 60))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 0.6, 0)
	pm.spread = 70.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 11.0
	pm.gravity = Vector3(0, -14, 0)
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.025, 0.28)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.62, 0.2) * 6.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	p.draw_pass_1 = q
	add_child(p)
	return p

func clear() -> void:
	last_pos = [null, null]

func update(delta: float, wetness: float) -> void:
	var xf: Transform3D = car.global_transform
	var speed: float = absf(car.speed_ms)
	var sliding: bool = car.squeal > 0.3 and speed > 2.0
	var burnout: bool = car.throttle_in > 0.8 and speed < 6.0 and car.gear == 1 and car.speed_ms > 0.3 and not car.tcs_on
	var marking: bool = (sliding or burnout) and not car.offroad
	for k in range(2):
		var local := Vector3(-0.82 if k == 0 else 0.82, 0.06, 1.45)
		var pos: Vector3 = xf * local
		pos.y = car.global_position.y + 0.035 + tan(car.slope_pitch) * 1.45 * -1.0
		smoke[k].global_position = pos + Vector3(0, 0.25, 0)
		smoke[k].emitting = marking and wetness < 0.4
		spray[k].global_position = pos + xf.basis.z * 0.6 + Vector3(0, 0.2, 0)
		spray[k].emitting = wetness > 0.25 and speed > 8.0 and not car.covered
		dust[k].global_position = pos + Vector3(0, 0.2, 0)
		dust[k].emitting = car.offroad and speed > 4.0
		if marking:
			if last_pos[k] != null:
				_skid(last_pos[k], pos, 0.75 if burnout else car.squeal)
			if last_pos[k] == null or (last_pos[k] as Vector3).distance_to(pos) > 0.35:
				last_pos[k] = pos
		else:
			last_pos[k] = null
	spark_hold = maxf(0.0, spark_hold - delta)
	if car.scrape > 0.05:
		spark_hold = 0.18
		sparks.global_position = car.scrape_pos
	sparks.emitting = spark_hold > 0.0

func _skid(a: Vector3, b: Vector3, strength: float) -> void:
	var d := b - a
	if d.length() < 0.35 or d.length() > 4.0:
		return
	var z := d.normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	var basis := Basis(x * 0.24, y, z * (d.length() + 0.04))
	skid_mm.set_instance_transform(skid_i, Transform3D(basis, (a + b) * 0.5))
	skid_mm.set_instance_color(skid_i, Color(0.008, 0.008, 0.01, clampf(strength, 0.2, 0.85)))
	skid_i = (skid_i + 1) % SKIDS
