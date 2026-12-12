extends Node
## Enemy VFX (auto-added by EnemyBase._ready). Shader driven, PS1-chunky look (stepped glows, nearest filter):
## rim flash + aura overlay, ground attack telegraph, noise dissolve death, afterimages, glow particles, rings, comic words.
## Untyped on purpose: no class cycle with EnemyBase. Static helpers are shared with enemy_projectile.gd.

const AFTERIMAGES := true  ## set false if a model's ghost copies ever look wrong
const S_ATTACK := 3
const S_BLOCK := 8
const S_SPECIAL := 9
const S_HELD := 11
const S_THROWN := 12
const WORDS := ["POW!", "BAM!", "WHAM!", "BONK!", "SMACK!"]

const RIM := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
uniform vec3 col : source_color = vec3(1.0);
uniform float amount = 0.0;
uniform vec3 aura : source_color = vec3(1.0, 0.7, 0.2);
uniform float aura_amt = 0.0;
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float pulse = 0.75 + 0.25 * sin(TIME * 6.0 + VERTEX.y * 4.0);
	vec3 c = col * amount * (0.45 + f);
	c += aura * aura_amt * (0.08 + f * 1.3) * pulse;
	ALBEDO = c;
	ALPHA = 1.0;
}
"""

const DISSOLVE := """
shader_type spatial;
render_mode cull_back;
uniform sampler2D tex : source_color, filter_nearest;
uniform vec4 base : source_color = vec4(1.0);
uniform bool has_tex = false;
uniform float k = 0.0;
uniform vec3 edge : source_color = vec3(1.0, 0.45, 0.1);
varying vec3 wp;
float h(vec3 p) { return fract(sin(dot(floor(p * 16.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 a = has_tex ? texture(tex, UV) * base : base;
	float d = h(wp) - k * 1.1;
	if (d < 0.0) discard;
	ALBEDO = a.rgb;
	ROUGHNESS = 1.0;
	EMISSION = edge * smoothstep(0.16, 0.0, d) * 3.0;
}
"""

const RING := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 col : source_color = vec4(1.0);
uniform float prog = 0.0;
uniform float width = 0.12;
void fragment() {
	float r = length((UV - 0.5) * 2.0);
	float ring = smoothstep(width, 0.0, abs(r - prog)) * step(r, 1.0);
	float cel = floor(ring * 3.0 + 0.5) / 3.0;
	ALBEDO = col.rgb * cel * (1.0 - prog * 0.8) * 2.0;
	ALPHA = 1.0;
}
"""

const TELE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 col : source_color = vec4(1.0, 0.25, 0.1, 1.0);
uniform float half_size = 3.0;
uniform float rng = 2.0;
uniform float arc = 2.0;
uniform float prog = 0.0;
uniform float hit = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * half_size;
	float r = length(p);
	float ang = abs(atan(p.x, p.y));
	float inside = step(r, rng) * step(ang, arc * 0.5);
	float fill = step(r, rng * prog);
	float edge = step(rng - 0.1, r);
	float a = inside * (0.14 + 0.45 * fill + 0.5 * edge);
	vec3 c = mix(col.rgb, vec3(1.0), hit);
	ALBEDO = c * a * (1.0 + hit * 2.0);
	ALPHA = 1.0;
}
"""

static var _tex: Dictionary = {}
static var _shaders: Dictionary = {}

var e
var meshes: Array = []
var mat: ShaderMaterial
var tw: Tween
var decal_tw: Tween
var sparks: CPUParticles3D
var dust: CPUParticles3D
var embers: CPUParticles3D
var trail: CPUParticles3D
var decal: MeshInstance3D
var decal_mat: ShaderMaterial
var _dis_mats: Array = []
var _amt := 0.0
var _aura_amt := 0.0
var _base_col := Color(1, 0.75, 0.2)
var _base_amt := 0.0
var _ghost_t := 0.0
var _ghosts := 0
var _step_t := 0.0
var _prev := 0

# ---------------------------------------------------------------- shared static helpers
static func shader(code: String) -> Shader:
	if not _shaders.has(code):
		var sh := Shader.new()
		sh.code = code
		_shaders[code] = sh
	return _shaders[code]

## Procedural 32px sprites: "glow" / "smoke" (stepped discs) and "star" (4-point comic star).
static func tex(kind: String) -> Texture2D:
	if _tex.has(kind): return _tex[kind]
	var n := 32
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var a := 0.0
			if kind == "star":
				a = clampf((1.0 - (sqrt(absf(u)) + sqrt(absf(v)))) * 2.5, 0.0, 1.0)
			else:
				a = clampf((1.0 - sqrt(u * u + v * v)) * (1.6 if kind == "smoke" else 1.0), 0.0, 1.0)
				a = floorf(a * 4.0) / 4.0
			img.set_pixel(x, y, Color(1, 1, 1, a))
	var t := ImageTexture.create_from_image(img)
	_tex[kind] = t
	return t

static func pmat(kind: String, additive: bool = true, billboard_particles: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex(kind)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.billboard_keep_scale = true
	if billboard_particles:
		m.vertex_color_use_as_albedo = true
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.particles_anim_h_frames = 1
		m.particles_anim_v_frames = 1
	else:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return m

static func make_particles(kind: String, col_a: Color, col_b: Color, n: int, life: float, vel: float, grav: float, size: float, additive: bool = true, spread: float = 180.0, one_shot: bool = true) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.top_level = true
	p.one_shot = one_shot
	p.emitting = false
	p.amount = n
	p.lifetime = life
	p.explosiveness = 1.0 if one_shot else 0.0
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = vel * 0.4
	p.initial_velocity_max = vel
	p.damping_min = vel * 0.2
	p.damping_max = vel * 0.5
	p.gravity = Vector3(0, grav, 0)
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = pmat(kind, additive)
	p.mesh = q
	set_ramp(p, col_a, col_b)
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.4))
	c.add_point(Vector2(0.15, 1.0))
	c.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = c
	return p

static func set_ramp(p: CPUParticles3D, col_a: Color, col_b: Color) -> void:
	var g := Gradient.new()
	g.set_color(0, col_a)
	g.set_color(1, Color(col_b.r, col_b.g, col_b.b, 0.0))
	p.color_ramp = g

# ---------------------------------------------------------------- setup
func _ready() -> void:
	e = get_parent()
	meshes = e.model.find_children("*", "MeshInstance3D", true, false)
	mat = ShaderMaterial.new()
	mat.shader = shader(RIM)
	_apply_tint()
	sparks = make_particles("glow", Color(1.0, 0.9, 0.35), Color(1.0, 0.45, 0.1), 16, 0.35, 5.5, -14.0, 0.16, true, 70.0)
	dust = make_particles("smoke", Color(0.75, 0.7, 0.6, 0.7), Color(0.5, 0.47, 0.42), 10, 0.7, 1.8, 0.6, 0.55, false, 80.0)
	embers = make_particles("glow", Color(1.0, 0.55, 0.15), Color(1.0, 0.15, 0.0), 14, 1.1, 0.9, 1.4, 0.13, true, 40.0, false)
	trail = make_particles("glow", Color(0.6, 0.85, 1.0), Color(0.3, 0.4, 1.0), 30, 0.4, 0.3, 0.0, 0.4, true, 180.0, false)
	for p in [sparks, dust, embers, trail]: add_child(p)
	_make_decal()
	e.damaged.connect(_on_damaged)
	e.telegraph.connect(_on_telegraph)
	e.knocked_down.connect(_on_down)
	e.dying.connect(_on_dying)
	e.attack_landed.connect(_on_landed)
	e.attack_started.connect(_on_attack_started)
	e.shockwave.connect(_on_shockwave)
	e.enraged.connect(_on_enraged)
	e.grabbed.connect(_on_grabbed)
	e.thrown.connect(_on_thrown)
	if e.has_signal("wall_slam"): e.connect("wall_slam", _on_wall)
	if e.elite:
		_base_col = Color(1.0, 0.75, 0.2)
		_base_amt = 0.8
		_set_aura(_base_col, _base_amt)

func _apply_tint() -> void:
	if e.tint == Color(1, 1, 1): return
	for mi in meshes:
		var m3 := mi as MeshInstance3D
		if m3.mesh == null: continue
		for i in m3.mesh.get_surface_count():
			var src := m3.get_active_material(i) as BaseMaterial3D
			if src == null: continue
			var d := src.duplicate() as BaseMaterial3D
			d.albedo_color = d.albedo_color * e.tint
			m3.set_surface_override_material(i, d)

func _physics_process(delta: float) -> void:
	if e == null: return
	var sp := Vector2(e.velocity.x, e.velocity.z).length()
	var st: int = e.state
	if decal.visible:
		decal.global_position = e.global_position + Vector3(0, 0.05, 0)
		decal.global_rotation = Vector3(0, e.model.global_rotation.y, 0)
		if st != S_ATTACK and st != S_SPECIAL: _hide_decal()
	if AFTERIMAGES and (st == S_ATTACK or st == S_SPECIAL) and sp > 5.5:
		_ghost_t -= delta
		if _ghost_t <= 0.0:
			_ghost_t = 0.055
			_ghost(Color(1.0, 0.55, 0.2) if st == S_SPECIAL else Color(0.4, 0.8, 1.0))
	_step_t -= delta
	if sp > 2.8 and _step_t <= 0.0 and e.is_on_floor() and st < 10:
		_step_t = 0.2 if sp > 3.6 else 0.32
		_burst(dust, e.global_position + Vector3(0, 0.1, 0), Vector3.UP, 3)
	embers.global_position = e.global_position + Vector3(0, 0.9, 0)
	trail.global_position = e.global_position + Vector3(0, 1.0, 0)
	trail.emitting = st == S_THROWN
	if (_prev == S_HELD or _prev == S_THROWN) and st != S_HELD and st != S_THROWN: _set_aura(_base_col, _base_amt)
	_prev = st

# ---------------------------------------------------------------- primitives
func _burst(p: CPUParticles3D, pos: Vector3, dir: Vector3, n: int = -1) -> void:
	p.global_position = pos
	p.direction = dir
	if n > 0: p.amount = n
	p.restart()
	p.emitting = true

func _refresh() -> void:
	var m: Material = mat if (_amt > 0.01 or _aura_amt > 0.01) else null
	for mi in meshes: (mi as MeshInstance3D).material_overlay = m

func _glow(c: Color, from: float, to: float, time: float, tail: bool = true) -> void:
	if tw: tw.kill()
	mat.set_shader_parameter("col", Vector3(c.r, c.g, c.b))
	tw = create_tween()
	tw.tween_method(_set_amount, from, to, maxf(time, 0.02))
	if tail: tw.tween_method(_set_amount, to, 0.0, 0.1)

func _set_amount(a: float) -> void:
	_amt = a
	mat.set_shader_parameter("amount", a)
	_refresh()

func _set_aura(c: Color, amt: float) -> void:
	_aura_amt = amt
	mat.set_shader_parameter("aura", Vector3(c.r, c.g, c.b))
	mat.set_shader_parameter("aura_amt", amt)
	if amt > 0.05: set_ramp(embers, Color(c.r, c.g, c.b, 1.0), Color(c.r, c.g * 0.3, 0.0))
	embers.emitting = amt > 0.05
	_refresh()

## Billboard comic star / flash that pops in and fades.
func _pop(kind: String, col: Color, pos: Vector3, size: float, life: float) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := pmat(kind, true, false)
	m.albedo_color = col
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * size * 0.3
	var t2 := mi.create_tween().set_parallel(true)
	t2.tween_property(mi, "scale", Vector3.ONE * size, life * 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t2.tween_property(m, "albedo_color", Color(col.r, col.g, col.b, 0.0), life * 0.6).set_delay(life * 0.4)
	t2.finished.connect(mi.queue_free)

## Flat expanding ring on the ground.
func _ring(pos: Vector3, col: Color, radius: float, life: float, width: float = 0.14) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = pm
	var sm := ShaderMaterial.new()
	sm.shader = shader(RING)
	sm.set_shader_parameter("col", col)
	sm.set_shader_parameter("width", width)
	sm.set_shader_parameter("prog", 0.0)
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	add_child(mi)
	mi.global_position = pos
	var t2 := mi.create_tween()
	t2.tween_method(func(k: float) -> void: sm.set_shader_parameter("prog", k), 0.0, 1.0, maxf(life, 0.05)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t2.tween_callback(mi.queue_free)

## Floating comic word (English on purpose: the default font has no Arabic shaping guarantee).
func _word(pos: Vector3, txt: String, col: Color, size: int) -> void:
	var l := Label3D.new()
	l.text = txt
	l.font_size = size
	l.pixel_size = 0.008
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = col
	l.outline_size = 14
	l.outline_modulate = Color(0.12, 0.05, 0.0)
	l.shaded = false
	l.no_depth_test = true
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.top_level = true
	add_child(l)
	l.global_position = pos
	l.scale = Vector3.ONE * 0.4
	var t2 := l.create_tween().set_parallel(true)
	t2.tween_property(l, "scale", Vector3.ONE * 1.2, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t2.tween_property(l, "global_position:y", pos.y + 0.8, 0.55).set_ease(Tween.EASE_OUT)
	t2.tween_property(l, "modulate:a", 0.0, 0.25).set_delay(0.3)
	t2.finished.connect(l.queue_free)

func _shake(strength: float, dur: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var old: Variant = cam.get_meta("shk_tw", null)
	if old is Tween: (old as Tween).kill()
	var t2 := cam.create_tween()
	cam.set_meta("shk_tw", t2)
	t2.tween_method(func(k: float) -> void:
		cam.h_offset = randf_range(-1.0, 1.0) * k
		cam.v_offset = randf_range(-1.0, 1.0) * k, minf(strength, 0.4), 0.0, dur)
	t2.tween_callback(func() -> void:
		cam.h_offset = 0.0
		cam.v_offset = 0.0)

## Frozen translucent copy of the model (dash / slide / charge afterimages).
func _ghost(col: Color) -> void:
	if _ghosts >= 5: return
	var g := e.model.duplicate(0) as Node3D
	var ap := g.find_child("AnimationPlayer", true, false)
	if ap:
		ap.get_parent().remove_child(ap)
		ap.free()
	g.top_level = true
	get_tree().current_scene.add_child(g)
	g.global_transform = e.model.global_transform
	var gm := ShaderMaterial.new()
	gm.shader = shader(RIM)
	gm.set_shader_parameter("col", Vector3(col.r, col.g, col.b))
	for mi in g.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = gm
		(mi as MeshInstance3D).material_overlay = null
	_ghosts += 1
	var t2 := g.create_tween()
	t2.tween_method(func(k: float) -> void: gm.set_shader_parameter("amount", k), 0.85, 0.0, 0.32)
	t2.tween_callback(func() -> void:
		_ghosts -= 1
		g.queue_free())

# ---------------------------------------------------------------- ground telegraph
func _make_decal() -> void:
	decal = MeshInstance3D.new()
	decal.mesh = PlaneMesh.new()
	decal_mat = ShaderMaterial.new()
	decal_mat.shader = shader(TELE)
	decal.material_override = decal_mat
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	decal.top_level = true
	decal.visible = false
	add_child(decal)

func _hide_decal() -> void:
	if decal_tw: decal_tw.kill()
	decal.visible = false

func _kind_color(kind: String) -> Color:
	match kind:
		"ranged": return Color(1.0, 0.75, 0.15)
		"charge": return Color(1.0, 0.1, 0.1)
		"slam": return Color(1.0, 0.45, 0.0)
	return Color(1.0, 0.25, 0.1)

func _on_attack_started(reach: float, arc: float, time: float, kind: String) -> void:
	var half := maxf(reach, 1.0) * 1.05
	(decal.mesh as PlaneMesh).size = Vector2(half * 2.0, half * 2.0)
	decal_mat.set_shader_parameter("half_size", half)
	decal_mat.set_shader_parameter("rng", reach)
	decal_mat.set_shader_parameter("arc", deg_to_rad(minf(arc, 360.0)))
	decal_mat.set_shader_parameter("col", _kind_color(kind))
	decal_mat.set_shader_parameter("prog", 0.0)
	decal_mat.set_shader_parameter("hit", 0.0)
	decal.global_position = e.global_position + Vector3(0, 0.05, 0)
	decal.visible = true
	if decal_tw: decal_tw.kill()
	decal_tw = create_tween()
	decal_tw.tween_method(func(k: float) -> void: decal_mat.set_shader_parameter("prog", k), 0.0, 1.0, maxf(time, 0.05))
	decal_tw.tween_method(func(k: float) -> void: decal_mat.set_shader_parameter("hit", k), 1.0, 0.0, 0.14)
	decal_tw.tween_callback(func() -> void: decal.visible = false)

# ---------------------------------------------------------------- event reactions
func _on_telegraph(time: float) -> void:
	_glow(Color(1.0, 0.25, 0.08), 0.0, 0.7, time)

func _on_damaged(amount: int, from: Vector3, _hp: int) -> void:
	var away: Vector3 = e.global_position - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.BACK
	var blocked: bool = e.state == S_BLOCK
	var pos: Vector3 = e.global_position + Vector3(0, 1.15, 0) - away * 0.25
	_glow(Color(0.5, 0.7, 1.0) if blocked else Color(1, 1, 1), 0.9, 0.0, 0.12, false)
	_burst(sparks, pos, (-away + Vector3.UP * 0.6).normalized(), clampi(8 + amount, 8, 28))
	_pop("star", Color(0.55, 0.8, 1.0) if blocked else Color(1.0, 0.85, 0.25), pos, 0.7 + amount * 0.05, 0.22)
	if amount >= 12 and not blocked:
		_ring(e.global_position + Vector3(0, 0.06, 0), Color(1.0, 0.7, 0.3), 1.6, 0.3)
		_word(pos + Vector3(0, 0.5, 0), WORDS.pick_random(), Color(1.0, 0.9, 0.3), 44)
	_shake(0.02 + amount * 0.003, 0.1)

func _on_landed(d: int) -> void:
	var p: Node3D = e.target
	if p:
		var pos := p.global_position + Vector3(0, 1.2, 0)
		_pop("star", Color(1.0, 0.45, 0.2), pos, 0.9 + d * 0.04, 0.22)
		_burst(sparks, pos, Vector3.UP, 12)
	_shake(0.04 + d * 0.004, 0.14)

func _on_down(_en: Node) -> void:
	_burst(dust, e.global_position + Vector3(0, 0.15, 0), Vector3.UP, 14)
	_ring(e.global_position + Vector3(0, 0.06, 0), Color(1.0, 0.8, 0.4), 2.0, 0.4)
	_word(e.global_position + Vector3(0, 1.7, 0), "THUD!", Color(1.0, 0.8, 0.3), 52)
	_shake(0.1, 0.2)

func _on_wall(pos: Vector3, normal: Vector3) -> void:
	_burst(dust, pos + Vector3(0, 0.8, 0), normal + Vector3.UP * 0.4, 20)
	_burst(sparks, pos + Vector3(0, 1.0, 0), normal, 24)
	_pop("star", Color(1.0, 0.9, 0.4), pos + Vector3(0, 1.0, 0) + normal * 0.3, 1.8, 0.3)
	_ring(Vector3(pos.x, e.global_position.y + 0.06, pos.z), Color(1.0, 0.7, 0.3), 2.8, 0.45)
	_word(pos + Vector3(0, 1.9, 0), "CRASH!", Color(1.0, 0.6, 0.2), 64)
	_shake(0.25, 0.35)

func _on_shockwave(pos: Vector3, radius: float, speed: float) -> void:
	var life := radius / maxf(speed, 1.0)
	_ring(pos + Vector3(0, 0.08, 0), Color(1.0, 0.7, 0.3), radius, life, 0.1)
	_ring(pos + Vector3(0, 0.09, 0), Color(1.0, 0.3, 0.1), radius * 0.65, life * 0.65, 0.08)
	_burst(dust, pos + Vector3(0, 0.2, 0), Vector3.UP, 18)
	_burst(sparks, pos + Vector3(0, 0.3, 0), Vector3.UP, 22)
	_word(pos + Vector3(0, 2.0, 0), "BOOM!", Color(1.0, 0.55, 0.15), 72)
	_shake(0.22, 0.3)

func _on_enraged() -> void:
	_base_col = Color(1.0, 0.12, 0.05)
	_base_amt = 1.0
	_set_aura(_base_col, _base_amt)
	_glow(Color(1.0, 0.2, 0.1), 0.0, 1.5, 0.3)
	_ring(e.global_position + Vector3(0, 0.06, 0), Color(1.0, 0.2, 0.1), 3.5, 0.6)
	_burst(sparks, e.global_position + Vector3(0, 1.0, 0), Vector3.UP, 28)
	_word(e.global_position + Vector3(0, 2.2, 0), "RAAAH!", Color(1.0, 0.25, 0.1), 72)
	_shake(0.15, 0.4)

func _on_grabbed() -> void:
	_hide_decal()
	_set_aura(Color(1.0, 1.0, 0.7), 0.5)
	_pop("star", Color(1.0, 1.0, 0.7), e.global_position + Vector3(0, 1.4, 0), 1.0, 0.2)

func _on_thrown() -> void:
	_set_aura(Color(0.5, 0.8, 1.0), 0.9)
	_ring(e.global_position + Vector3(0, 0.9, 0), Color(0.6, 0.85, 1.0), 1.4, 0.25)
	_word(e.global_position + Vector3(0, 1.9, 0), "WHOOSH!", Color(0.6, 0.85, 1.0), 52)

func _on_dying(dur: float) -> void:
	_hide_decal()
	if tw: tw.kill()
	_amt = 0.0
	_base_amt = 0.0
	_set_aura(Color(0, 0, 0), 0.0)
	for mi in meshes: (mi as MeshInstance3D).material_overlay = null
	_burst(dust, e.global_position + Vector3(0, 0.2, 0), Vector3.UP, 14)
	_ring(e.global_position + Vector3(0, 0.06, 0), Color(1.0, 0.6, 0.2), 2.4, 0.5)
	_word(e.global_position + Vector3(0, 2.0, 0), "K.O.!", Color(1.0, 0.85, 0.2), 64)
	_shake(0.12, 0.25)
	_build_dissolve()
	var t2 := create_tween()
	t2.tween_interval(dur * 0.7)
	t2.tween_callback(func() -> void:
		set_ramp(embers, Color(1.0, 0.6, 0.15), Color(1.0, 0.2, 0.0))
		embers.amount = 40
		embers.emitting = true)
	t2.tween_method(_dissolve, 0.0, 1.0, 1.1)
	t2.tween_callback(func() -> void: embers.emitting = false)

func _build_dissolve() -> void:
	_dis_mats.clear()
	for mi in meshes:
		var m3 := mi as MeshInstance3D
		if m3.mesh == null: continue
		for i in m3.mesh.get_surface_count():
			var src := m3.get_active_material(i) as BaseMaterial3D
			var sm := ShaderMaterial.new()
			sm.shader = shader(DISSOLVE)
			if src:
				sm.set_shader_parameter("base", src.albedo_color)
				if src.albedo_texture:
					sm.set_shader_parameter("tex", src.albedo_texture)
					sm.set_shader_parameter("has_tex", true)
			sm.set_shader_parameter("k", 0.0)
			m3.set_surface_override_material(i, sm)
			_dis_mats.append(sm)

func _dissolve(k: float) -> void:
	for sm in _dis_mats: (sm as ShaderMaterial).set_shader_parameter("k", k)
