class_name PlayerFX
extends Node
## كل مؤثرات اللاعب (visual only، محلي على كل peer): تراب ناعم مع الخطوات، هبوط بموجة، تراب الدودج/الزحلقة،
## آثار حركة للإيد والرجل، ضربات (فلاش + موجة + شرار + دخان + نور)، بلل المطر وظل تحت الرجل.
## الاستخدام: PlayerFX.attach(self) من player.gd، وبعدين fx.impact(pos, heavy) و fx.puff(pos, color).

@export_range(0.0, 2.0, 0.05) var intensity: float = 1.0
@export var rim_amount: float = 0.18
@export var step_distance: float = 1.3     ## متر بين كل خطوة
@export var soak_speed: float = 0.12       ## سرعة التبلل تحت المطر (1/ثانية × شدة المطر)
@export var dry_speed: float = 0.025
@export var trail_color := Color(0.75, 0.86, 1.0, 0.45)

# player.gd enum State
const ST_ATTACK := 1
const ST_DODGE := 3
const ST_ROLL := 13
const ST_SLIDE := 14
const ST_WALLRUN := 16
const TRAIL_LIFE := 0.13
const DUST_COL := Color(0.62, 0.6, 0.57)

static var _tex: Dictionary = {}

var _body: Node3D
var _mats: Array = []                      ## [mat, base_rough, base_albedo, base_spec]
var _soak: float = 0.0
var _roofed: bool = false
var _grounded: bool = true
var _air_speed: float = 0.0
var _last_pos: Vector3
var _vel: Vector3
var _step_t: float = 1.3
var _side: float = 1.0
var _tick: float = 0.0
var _slide_t: float = 0.0
var _steps: Array[GPUParticles3D] = []
var _step_i: int = 0
var _splash: GPUParticles3D
var _land: GPUParticles3D
var _drips: GPUParticles3D
var _blob: Decal
var _sk: Skeleton3D
var _trails: Array = []                    ## {bone, prev, pts}
var _trail_mesh := ImmediateMesh.new()
var _trail_node: MeshInstance3D


static func attach(p: Node3D) -> void:
	if p == null or p.has_node("PlayerFX"):
		return
	var fx := PlayerFX.new()
	fx.name = "PlayerFX"
	p.add_child(fx)


# ---------------------------------------------------------------- textures (generated once)

static func soft_tex() -> Texture2D:
	return _make_tex("soft")


static func _make_tex(kind: String) -> Texture2D:
	if _tex.has(kind):
		return _tex[kind]
	var size := 96
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.045
	noise.fractal_octaves = 4
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(size, size) * 0.5) / (size * 0.5)
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 1.6)
			if kind == "smoke":
				a *= clampf(0.75 + noise.get_noise_2d(x, y) * 1.4, 0.0, 1.0)
			elif kind == "ring":
				a = clampf(1.0 - absf(d - 0.82) / 0.14, 0.0, 1.0)
				a *= a
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[kind] = t
	return t


func _sprite_mat(tex: String, additive: bool, lit: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _make_tex(tex)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.vertex_color_use_as_albedo = true
	m.billboard_keep_scale = true
	m.disable_receive_shadows = true
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	else:
		m.proximity_fade_enabled = true     # no hard edge where it meets the floor
		m.proximity_fade_distance = 0.25
	if lit:
		m.emission_enabled = true           # a little fill so dust never turns black
		m.emission = Color(0.07, 0.07, 0.08)
	return m


func _curve(a: float, b: float) -> CurveTexture:
	var c := Curve.new()
	c.add_point(Vector2(0.0, a))
	c.add_point(Vector2(0.35, lerpf(a, b, 0.7)))
	c.add_point(Vector2(1.0, b))
	var t := CurveTexture.new()
	t.curve = c
	return t


func _fade() -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.12, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


## Soft smoke / dust burst. flat = 1 pushes it outwards along the ground.
func _smoke(col: Color, amount: int, size: float, v0: float, v1: float, life: float, flat: float = 0.0) -> GPUParticles3D:
	var p := _particles(amount, life)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.1
	pm.direction = Vector3.RIGHT if flat > 0.0 else Vector3.UP
	pm.spread = 180.0 if flat > 0.0 else 75.0
	pm.flatness = flat
	pm.initial_velocity_min = v0
	pm.initial_velocity_max = v1
	pm.damping_min = 2.0
	pm.damping_max = 3.5
	pm.gravity = Vector3(0.0, 0.25, 0.0)
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -35.0
	pm.angular_velocity_max = 35.0
	pm.scale_min = size * 0.7
	pm.scale_max = size * 1.3
	pm.scale_curve = _curve(0.3, 1.0)
	pm.color = col
	pm.color_ramp = _fade()
	p.process_material = pm
	var m := _sprite_mat("smoke", false, true)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var q := QuadMesh.new()
	q.material = m
	p.draw_pass_1 = q
	return p


## Thin streaks aligned to their velocity (sparks, rain splash).
func _sparks(col: Color, amount: int, v0: float, v1: float, length: float, life: float) -> GPUParticles3D:
	var p := _particles(amount, life)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 140.0
	pm.initial_velocity_min = v0
	pm.initial_velocity_max = v1
	pm.damping_min = 3.0
	pm.damping_max = 6.0
	pm.gravity = Vector3(0.0, -11.0, 0.0)
	pm.particle_flag_align_y = true
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	pm.scale_curve = _curve(1.0, 0.15)
	pm.color_ramp = _fade()
	p.process_material = pm
	var b := BoxMesh.new()
	b.size = Vector3(0.012, length, 0.012)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	b.material = m
	p.draw_pass_1 = b
	return p


func _particles(amount: int, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.92
	p.randomness = 0.5
	p.emitting = false
	p.local_coords = false
	p.top_level = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-4, -3, -4), Vector3(8, 6, 8))
	add_child(p)
	return p


func _ready() -> void:
	_body = get_parent() as Node3D
	_last_pos = _body.global_position
	_build_blob()
	for i in 4:
		_steps.append(_smoke(Color(DUST_COL, 0.3), 7, 0.42, 0.25, 0.8, 0.75))
	_land = _smoke(Color(DUST_COL, 0.42), 26, 0.75, 1.8, 3.6, 0.95, 0.9)
	_splash = _sparks(Color(0.5, 0.62, 0.8, 0.8), 16, 1.0, 2.4, 0.06, 0.35)
	_drips = _sparks(Color(0.45, 0.55, 0.75, 0.6), 20, 0.2, 0.6, 0.08, 0.5)
	_drips.one_shot = false
	_drips.explosiveness = 0.0
	_drips.top_level = false
	_drips.position = Vector3(0, 1.5, 0)
	_build_trails()
	await get_tree().process_frame
	await get_tree().process_frame
	_collect_materials()


## خامات اللاعب: rim خفيف يفصله عن الخلفية، ونحتفظ بالقيم الأصلية عشان التبلل يرجع.
func _collect_materials() -> void:
	for n in _body.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_surface_override_material(i)
			if src == null:
				src = mi.get_active_material(i)
			var bm := src as BaseMaterial3D
			if bm == null:
				continue
			var d := bm.duplicate() as BaseMaterial3D
			d.rim_enabled = true
			d.rim = rim_amount
			d.rim_tint = 0.6
			d.roughness = 0.9
			d.metallic_specular = 0.25
			mi.set_surface_override_material(i, d)
			_mats.append([d, d.roughness, d.albedo_color, d.metallic_specular])


func _build_blob() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0.7), Color(0, 0, 0, 0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	_blob = Decal.new()
	_blob.texture_albedo = gt
	_blob.size = Vector3(1.4, 1.6, 1.4)
	_blob.position = Vector3(0, 0.7, 0)
	_blob.albedo_mix = 1.0
	_blob.upper_fade = 0.6
	_blob.lower_fade = 0.4
	add_child(_blob)


func _rain() -> float:
	var w := get_node_or_null("/root/Gfx/WeatherFX")
	if w == null:
		return 0.0
	return float(w.get("rain_amount"))


## global_shader_parameter_get() is editor-only (returns null in game), so read it from Gfx.
func _wet_ground() -> float:
	var g := get_node_or_null("/root/Gfx")
	if g == null:
		return 0.0
	var wet: Variant = g.get("_wet")
	var under: Variant = g.get("_t")
	if wet == null or under == null:
		return 0.0
	return float(wet) * (1.0 - 0.4 * float(under))   # same formula as Gfx._apply_weather()


var _applied: float = -1.0

func _apply_soak() -> void:
	if absf(_soak - _applied) < 0.01:
		return
	_applied = _soak
	for e in _mats:
		var m: BaseMaterial3D = e[0]
		m.roughness = lerpf(e[1], 0.3, _soak)
		m.metallic_specular = lerpf(e[3], 1.0, _soak)
		m.albedo_color = (e[2] as Color) * lerpf(1.0, 0.76, _soak)
		m.albedo_color.a = (e[2] as Color).a


# ---------------------------------------------------------------- public FX

## Dust puff (wall jump, slide start). A warm colour means metal scrape: adds sparks.
func puff(pos: Vector3, col: Color = DUST_COL) -> void:
	_step_puff(pos, 1.0)
	if col.r > 0.9 and col.b < 0.6:
		_burst_sparks(pos, 14, 0.8)


## Hit impact: flash core, shock ring, sparks, dust and a short light.
func impact(pos: Vector3, heavy: bool) -> void:
	var k := (1.45 if heavy else 1.0) * intensity
	if k <= 0.0:
		return
	_flare(pos, "soft", Color(2.6, 2.1, 1.5, 1.0), 0.25 * k, 0.95 * k, 0.11)
	_flare(pos, "ring", Color(1.3, 1.25, 1.2, 0.8), 0.2, 1.5 * k, 0.2)
	_burst_sparks(pos, 26 if heavy else 14, k)
	var sm := _smoke(Color(0.75, 0.73, 0.7, 0.28), 8, 0.45 * k, 0.6, 1.8, 0.5)
	_fire(sm, pos, 1.2)
	Lighting.flash(pos, Color(1.0, 0.82, 0.6), 2.6 * k, 4.5, 0.14)
	if heavy:
		_flare(pos, "soft", Color(1.8, 0.9, 0.35, 0.7), 0.3, 2.0 * k, 0.2)


func _burst_sparks(pos: Vector3, amount: int, k: float) -> void:
	var p := _sparks(Color(3.2, 1.9, 0.75, 1.0), amount, 3.0 * k, 7.5 * k, 0.17, 0.32)
	_fire(p, pos, 0.8)


## One-off emitter: fire it, then free it.
func _fire(p: GPUParticles3D, pos: Vector3, ttl: float) -> void:
	p.global_position = pos
	p.restart()
	get_tree().create_timer(ttl).timeout.connect(p.queue_free)


## Expanding billboard (or flat on the ground) that fades out.
func _flare(pos: Vector3, tex: String, col: Color, from: float, to: float, time: float, flat: bool = false) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	if flat:
		q.orientation = PlaneMesh.FACE_Y
	var m := _sprite_mat(tex, true)
	m.vertex_color_use_as_albedo = false
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not flat:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m
	mi.mesh = q
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * from
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * to, time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, time).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


func _step_puff(at: Vector3, strength: float) -> void:
	var p := _steps[_step_i]
	_step_i = (_step_i + 1) % _steps.size()
	p.amount_ratio = clampf(strength * intensity, 0.15, 1.0)
	_emit(p, at)


func _emit(p: GPUParticles3D, at: Vector3) -> void:
	p.global_position = at + Vector3(0, 0.08, 0)
	p.restart()


# ---------------------------------------------------------------- limb trails

func _build_trails() -> void:
	_sk = _body.find_child("Skeleton3D", true, false) as Skeleton3D
	if _sk == null:
		return
	for keys: Array in [["hand", "wrist"], ["foot", "ankle"]]:
		for right: bool in [true, false]:
			var b := _find_bone(keys, right)
			if b >= 0:
				_trails.append({"bone": b, "prev": Vector3.ZERO, "pts": []})
	_trail_node = MeshInstance3D.new()
	_trail_node.mesh = _trail_mesh
	_trail_node.top_level = true
	_trail_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_node.extra_cull_margin = 16384.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail_node.material_override = m
	add_child(_trail_node)
	_trail_node.global_transform = Transform3D.IDENTITY


func _find_bone(keys: Array, right: bool) -> int:
	for key: String in keys:
		for i in _sk.get_bone_count():
			var l := _sk.get_bone_name(i).to_lower()
			if not l.contains(key):
				continue
			if right and (l.ends_with("_r") or l.ends_with(".r") or l.contains("right")):
				return i
			if not right and (l.ends_with("_l") or l.ends_with(".l") or l.contains("left")):
				return i
	return -1


func _state() -> int:
	var v: Variant = _body.get("_state")
	return -1 if v == null else int(v)


func _process(delta: float) -> void:
	if _sk == null or delta <= 0.0 or not is_instance_valid(_sk):
		return
	_trail_mesh.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	if cam == null or not _sk.is_visible_in_tree():
		return
	var attacking := _state() == ST_ATTACK
	for t: Dictionary in _trails:
		var p: Vector3 = _sk.global_transform * _sk.get_bone_global_pose(t["bone"]).origin
		var speed := ((p - (t["prev"] as Vector3)) / delta - _vel).length()
		t["prev"] = p
		var pts: Array = t["pts"]
		for e: Array in pts:
			e[1] += delta
		while not pts.is_empty() and float(pts[0][1]) > TRAIL_LIFE:
			pts.pop_front()
		if speed < 40.0 and ((attacking and speed > 3.0) or speed > 11.0):
			pts.append([p, 0.0])
		if pts.size() < 2:
			continue
		_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in pts.size():
			var a: Vector3 = pts[maxi(i - 1, 0)][0]
			var b: Vector3 = pts[mini(i + 1, pts.size() - 1)][0]
			var at: Vector3 = pts[i][0]
			var fade := clampf(1.0 - float(pts[i][1]) / TRAIL_LIFE, 0.0, 1.0)
			var side := (b - a).cross(cam.global_position - at).normalized() * 0.085 * fade * intensity
			_trail_mesh.surface_set_color(Color(trail_color, trail_color.a * fade * fade))
			_trail_mesh.surface_add_vertex(at + side)
			_trail_mesh.surface_set_color(Color(trail_color, 0.0))
			_trail_mesh.surface_add_vertex(at - side)
		_trail_mesh.surface_end()


# ---------------------------------------------------------------- movement

func _physics_process(delta: float) -> void:
	if _body == null or delta <= 0.0:
		return
	var pos := _body.global_position
	_vel = (pos - _last_pos) / delta
	_last_pos = pos
	if _vel.length() > 40.0:      # teleport / respawn
		_vel = Vector3.ZERO
		return
	var space := _body.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.2, pos + Vector3.DOWN * 0.35, 1)
	var on_ground := not space.intersect_ray(q).is_empty()
	var flat := Vector2(_vel.x, _vel.z).length()
	var wet := _wet_ground() > 0.35 or (_rain() > 0.25 and not _roofed)
	var state := _state()
	if on_ground and not _grounded and _air_speed > 5.0:
		var hard := clampf(_air_speed / 11.0, 0.45, 1.0)
		_land.amount_ratio = clampf(hard * intensity, 0.2, 1.0)
		_emit(_land, pos)
		_flare(pos + Vector3.UP * 0.06, "ring", Color(0.5, 0.48, 0.45, 0.55 * hard), 0.4, 3.2 * hard * intensity, 0.32, true)
		if wet:
			_emit(_splash, pos)
		if _air_speed > 9.0 and _body.is_multiplayer_authority() and _body.get("_shake") != null:
			_body.set("_shake", maxf(float(_body.get("_shake")), 0.08))
	if not on_ground:
		_air_speed = maxf(_air_speed, -_vel.y)
	else:
		_air_speed = 0.0
	_grounded = on_ground
	# dash / roll / slide / wall run: continuous trail of dust
	_slide_t -= delta
	if _slide_t <= 0.0 and flat > 3.0 and (state == ST_WALLRUN or (on_ground and state in [ST_DODGE, ST_ROLL, ST_SLIDE])):
		_slide_t = 0.07
		_step_puff(pos, 0.8)
		if state == ST_SLIDE:
			_burst_sparks(pos + Vector3.UP * 0.05, 4, 0.45)
	elif on_ground and flat > 1.5 and state != ST_SLIDE:
		_step_t -= flat * delta
		if _step_t <= 0.0:
			_step_t = step_distance
			_side = -_side
			var foot := pos + _body.global_transform.basis.x * 0.15 * _side
			if wet:
				_emit(_splash, foot)
			elif flat > 4.5:      # walking leaves no cloud, only running does
				_step_puff(foot, 0.65)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.25
		var head := pos + Vector3.UP * 1.8
		var up := PhysicsRayQueryParameters3D.create(head, head + Vector3.UP * 12.0, 1)
		_roofed = not space.intersect_ray(up).is_empty()
	var rain := 0.0 if _roofed else _rain()
	var target := maxf(rain, _wet_ground() * 0.35)
	if rain > 0.05:
		_soak = minf(_soak + soak_speed * rain * delta * 4.0, 1.0)
	elif _soak > target:
		_soak = maxf(_soak - dry_speed * delta, target)
	_drips.emitting = rain > 0.1
	_drips.amount_ratio = clampf(rain, 0.1, 1.0)
	_apply_soak()
