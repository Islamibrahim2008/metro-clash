class_name MaasraLevel
extends Node3D
## محطة A السطحية (المعصرة) + خط مترو (MetroLine) بيهبط لمحطة B الجوفية (metro_station.tscn) البعيدة.
## محطة B بتتلف -90° (محور القضبان بتاعها Z -> X السالب) وتتحط عند u=U_B. كل محطة ليها مدخلها/مخرجها في مكانها.

const RAMP_TOP_END := Vector2(19.30, 11.34) ## station-local (x,y) لنهاية سطح السلم
const BEAM_X := 19.82
const BEAM_TOP_Y := 11.55
const RAMP_Z := 82.0
const RAMP_W := 4.88
const HOLE_L := Rect2(9.61, 79.447, 10.68, 5.17) ## بصمة سلم B (station-local x, z)
const CAP_TOP := 9.4
const CAP_BOTTOM := -1.0
const CAP_H := 18.0
const KEEP := ["Player", "HUD", "PS1Post", "WorldEnvironment"]

@export var player_start := Vector3(16.3, 0.1, -3.9)
@export var under_y := -5.0
@export var surface_y := -1.5

var _surface: Node3D
var _under: Node3D
var _player: Node3D
var _env_a: Environment
var _env_b: Environment
var _env_mix: Environment
var _vol_b: Environment
var _suns: Array[Node] = []
var _t := -1.0
var _acc := 0.0
var _xf := Transform3D.IDENTITY


func _enter_tree() -> void:
	_surface = get_node_or_null("Surface")
	_under = get_node_or_null("Underground")
	if _surface == null or _under == null:
		return
	var dup := _surface.get_node_or_null("Player")
	if dup:
		dup.free()
	var old_train := _surface.get_node_or_null("Props/Train")
	if old_train:
		old_train.free()
	var eh: Array[Rect2] = [MetroLine.exit_hole()]
	_surface.set("stair_hole_enabled", true)
	_surface.set("stair_hole", MetroLine.trench_rect())
	_surface.set("extra_holes", eh)
	var we := _under.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we:
		_env_b = we.environment
		we.free()
	var ex := _under.get_node_or_null("ExitTrigger") as Area3D
	if ex:
		ex.monitoring = false
	var tr := _under.get_node_or_null("Train")
	if tr:
		for c in tr.get_children():
			c.free() # القطر بتاع المحطة بقى MetroLine
	_under.set("train_doors_open_on_start", false)
	_clip_end_cap()
	_clean_underground_post()
	_move_station()
	# مفيش Dressing ولا Platforming: المعصرة ستيشن هي الديكور الوحيد (بوسترات/كراسي/مكعبات اتشالت)
	var arenas := MaasraArenas.new()
	arenas.name = "Arenas"
	add_child(arenas)
	var line := MetroLine.new()
	line.name = "MetroLine"
	add_child(line)


## PS1Post بتاع المترو بيبكسل الشاشة كلها (360p + 48 لون + dither + scanlines) وPostFX بيتبناه كطبقة أساسية.
## بنصفّر البكسلة عشان الليفل يطلع بنفس نضافة المعصرة ستيشن (الـ grade والـ bloom بيفضلوا من PostFX).
func _clean_underground_post() -> void:
	var rect := _under.get_node_or_null("PS1Post/Rect") as ColorRect
	if rect == null or not (rect.material is ShaderMaterial):
		return
	var pm := (rect.material as ShaderMaterial).duplicate() as ShaderMaterial
	rect.material = pm
	for k in ["pixel_height", "color_levels", "dither_strength", "scanlines"]:
		pm.set_shader_parameter(k, 0.0)


## يلف المحطة الجوفية -90° ويحطها عند u=U_B. اللاعب والـ HUD بيفضلوا تحت Underground من غير لف.
func _move_station() -> void:
	_xf = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-MetroLine.U_B, MetroLine.Y0 - MetroLine.DROP, 0.0))
	_under.transform = Transform3D.IDENTITY
	for c in _under.get_children():
		if String(c.name) in KEEP or not (c is Node3D):
			continue
		(c as Node3D).transform = _xf * (c as Node3D).transform
	var en := _under.get_node_or_null("Models/Enemy2") as Node3D
	if en:
		var w: Transform3D = (en.get_parent() as Node3D).transform * en.transform
		en.get_parent().remove_child(en)
		_under.add_child(en)
		en.transform = Transform3D(Basis.IDENTITY, w.origin)


func _ready() -> void:
	if _surface == null or _under == null:
		push_error("MaasraLevel: Surface/Underground missing in maasra_level.tscn")
		return
	# Game over -> Restart reloads this scene; honour the last checkpoint.
	var start := player_start
	if GameState.has_checkpoint:
		start = GameState.checkpoint_pos
	var sp := _surface.get_node_or_null("PlayerSpawn") as Marker3D
	if sp:
		sp.global_position = start
	_player = _under.get_node_or_null("Player") as Node3D
	if _player:
		_player.global_position = start
		if _player is CharacterBody3D:
			(_player as CharacterBody3D).velocity = Vector3.ZERO
	_build_hatch_collision()
	_build_sign()
	_build_exit_plaza()
	await get_tree().process_frame
	await get_tree().process_frame
	_unify_environment()


## CapEnd (لوح أسود ورا قاعة السلم) لازم يفضل تحت الأرض (station-local)
func _clip_end_cap() -> void:
	var h := CAP_TOP - CAP_BOTTOM
	var cy := (CAP_TOP + CAP_BOTTOM) * 0.5
	var cap := _under.get_node_or_null("Structure/CapEnd") as Node3D
	if cap:
		cap.position.y = cy
		cap.scale.y *= h / CAP_H
	var body := _under.get_node_or_null("Structure/CapEndBody") as Node3D
	if body:
		body.position.y = cy
		for c in body.get_children():
			var cs := c as CollisionShape3D
			if cs and cs.shape is BoxShape3D:
				var b := (cs.shape as BoxShape3D).duplicate() as BoxShape3D
				b.size.y = h
				cs.shape = b


## كولجن مخفي حوالين فتحة سلم B (يتحسب station-local ويتحول للعالم بـ _xf)
func _build_hatch_collision() -> void:
	var root := StaticBody3D.new()
	root.name = "HatchCollision"
	add_child(root)
	var x0 := HOLE_L.position.x - 0.01
	var x1 := HOLE_L.end.x + 0.01
	var za := HOLE_L.position.y
	var zb := HOLE_L.end.y
	var ry := 12.15
	var rails: Array = [
		[Vector3((x0 + x1) * 0.5, ry, za + 0.105), Vector3(x1 - x0, 1.2, 0.23)],
		[Vector3((x0 + x1) * 0.5, ry, zb - 0.105), Vector3(x1 - x0, 1.2, 0.23)],
		[Vector3(x0 + 0.1, ry, (za + zb) * 0.5), Vector3(0.2, 1.2, zb - za)],
	]
	for r in rails:
		_add_box(root, r[0], r[1], 0.0)
	var a := RAMP_TOP_END
	var b := Vector2(BEAM_X, BEAM_TOP_Y)
	var d := b - a
	if d.x > 0.05 and d.y > 0.02:
		var ang := atan2(d.y, d.x)
		var n := Vector2(-sin(ang), cos(ang))
		var c := (a + b) * 0.5 - n * 0.1
		_add_box(root, Vector3(c.x, c.y, RAMP_Z), Vector3(d.length() + 0.1, 0.2, RAMP_W), ang)


func _add_box(body: StaticBody3D, pos: Vector3, size: Vector3, rot_z: float) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = _xf * Transform3D(Basis(Vector3(0, 0, 1), rot_z), pos)
	body.add_child(cs)


func _build_sign() -> void:
	var lbl := Label3D.new()
	lbl.text = "المترو"
	lbl.language = "ar"
	lbl.font_size = 90
	lbl.pixel_size = 0.012
	lbl.outline_size = 16
	lbl.modulate = Color(0.3, 1.0, 0.45)
	lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	add_child(lbl)
	lbl.global_position = _xf * Vector3(HOLE_L.end.x + 0.8, 14.15, HOLE_L.get_center().y)


## ساحة مخرج محطة B على السطح: منصة مرفوعة (قمتها y=0 = قمة السلم) + درج نزول للأرض + سور + أعمدة إنارة + لوحة M.
func _pmat(c: Color, emit: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	return m


func _pbox(body: StaticBody3D, pos: Vector3, size: Vector3, m: Material, collide: bool = true, show: bool = true) -> void:
	if show:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = m
		mi.position = pos
		add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		cs.position = pos
		body.add_child(cs)


func _build_exit_plaza() -> void:
	var hole := MetroLine.exit_hole()
	var cx := hole.get_center().x
	var z0 := hole.end.y
	var w := 14.0
	var d := 10.0
	var body := StaticBody3D.new()
	body.name = "ExitPlaza"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var paving := _pmat(Color(0.36, 0.35, 0.34))
	var deck_m := _pmat(Color(0.44, 0.43, 0.41))
	var iron := _pmat(Color(0.2, 0.21, 0.24))
	# رصيف مبلّط حوالين الساحة (شكل بس)
	_pbox(body, Vector3(cx, -1.0, z0 + 8.0), Vector3(24.0, 0.1, 16.0), paving, false)
	# المنصة (قمتها y=0 نفس قمة السلم) + جسر كولجن صغير بين نهاية السلم وحرف الفتحة
	_pbox(body, Vector3(cx, -0.525, z0 + d * 0.5), Vector3(w, 1.05, d), deck_m)
	_pbox(body, Vector3(cx, -0.1, z0 - 0.25), Vector3(hole.size.x, 0.2, 0.55), deck_m, true, false)
	# درج نزول جنوبي: 3 درجات متداخلة
	for i in 3:
		var top := -0.26 * float(i + 1)
		var dep := 0.45 * float(i + 1)
		_pbox(body, Vector3(cx, (top - 1.05) * 0.5, z0 + d + dep * 0.5), Vector3(w, top + 1.05, dep), deck_m)
	# سور: جنبين المنصة + حرفها الشمالي على جنبي فتحة السلم (الدخول جنوب بالدرج)
	var hx := w * 0.5 - 0.1
	for sx in [-1.0, 1.0]:
		var x: float = cx + sx * hx
		_pbox(body, Vector3(x, 0.55, z0 + d * 0.5), Vector3(0.12, 0.06, d), iron, false)
		_pbox(body, Vector3(x, 0.95, z0 + d * 0.5), Vector3(0.12, 0.06, d), iron, false)
		_pbox(body, Vector3(x, 0.6, z0 + d * 0.5), Vector3(0.12, 1.2, d), iron, true, false)
		var pz := z0
		while pz <= z0 + d + 0.01:
			_pbox(body, Vector3(x, 0.5, pz), Vector3(0.14, 1.0, 0.14), iron, false)
			pz += 2.5
	var lw := hole.position.x - (cx - w * 0.5)
	var rw := (cx + w * 0.5) - hole.end.x
	for seg in [[cx - w * 0.5 + lw * 0.5, lw], [hole.end.x + rw * 0.5, rw]]:
		_pbox(body, Vector3(seg[0], 0.55, z0 + 0.1), Vector3(seg[1], 0.06, 0.1), iron, false)
		_pbox(body, Vector3(seg[0], 0.95, z0 + 0.1), Vector3(seg[1], 0.06, 0.1), iron, false)
		_pbox(body, Vector3(seg[0], 0.6, z0 + 0.1), Vector3(seg[1], 1.2, 0.2), iron, true, false)
	# أعمدة إنارة
	for sx in [-1.0, 1.0]:
		var lx: float = cx + sx * (w * 0.5 - 0.7)
		var lz := z0 + d - 1.5
		_pbox(body, Vector3(lx, 2.25, lz), Vector3(0.16, 4.5, 0.16), iron, false)
		_pbox(body, Vector3(lx, 4.55, lz), Vector3(0.7, 0.12, 0.35), _pmat(Color(1.0, 0.9, 0.7), 2.0), false)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.85, 0.6)
		l.light_energy = 1.4
		l.omni_range = 14.0
		l.position = Vector3(lx, 4.2, lz)
		add_child(l)
	# لوحة M بتبان من الاتجاهين
	var sp := Vector3(cx + w * 0.5 - 1.3, 0.0, z0 + 1.2)
	_pbox(body, sp + Vector3(0, 1.6, 0), Vector3(0.14, 3.2, 0.14), iron, false)
	_pbox(body, sp + Vector3(0, 3.5, 0), Vector3(1.1, 1.1, 0.1), _pmat(Color(0.75, 0.1, 0.1), 0.6), false)
	for fz in [1.0, -1.0]:
		var lb := Label3D.new()
		lb.text = "M"
		lb.font_size = 120
		lb.pixel_size = 0.01
		lb.outline_size = 8
		lb.modulate = Color(1, 1, 1)
		lb.position = sp + Vector3(0, 3.5, 0.07 * fz)
		lb.rotation_degrees.y = 0.0 if fz > 0.0 else 180.0
		add_child(lb)



func _unify_environment() -> void:
	var s := _surface.find_children("*", "WorldEnvironment", true, false)
	if s.is_empty() or _env_b == null:
		push_warning("MaasraLevel: WorldEnvironment missing (surface=%d under=%s)" % [s.size(), _env_b])
		return
	_env_a = (s[0] as WorldEnvironment).environment
	for n in s:
		n.queue_free()
	# A = بيئة المعصرة ستيشن نفسها (SSR/SSIL/glow/fog/exposure متظبطين في maasra_station._enhance_env):
	# ما نعملهاش Gfx.enhance_env تاني لأنه بيكتب فوق الظبط ده (ACES/exposure/fog/LUT) ويخلّي الليفل أضعف من المحطة.
	if not _env_a.has_meta("gfx"):
		Gfx.enhance_env(_env_a)
	Gfx.enhance_env(_env_b)
	_vol_b = Environment.new()
	Lighting.blend_atmosphere(_vol_b, 1.0)   # شكل الضباب الجوفي بس، والسطح بيفضل بقيم المحطة
	_env_mix = _env_a.duplicate() as Environment
	var we := WorldEnvironment.new()
	we.environment = _env_mix
	add_child(we)
	_suns = _surface.find_children("*", "DirectionalLight3D", true, false)
	add_to_group("env_listener")


## DayNightCycle بينادي ده كل ما الوقت يتغير عشان البيئة المدمجة تتحدّث.
func on_env_changed() -> void:
	if _env_mix != null:
		var cur := _surface.find_children("*", "DirectionalLight3D", true, false)
		if cur.size() != _suns.size():
			_suns = cur  # Sunlight بتتضاف بعد الـ ready
		_blend(_t)


## 0 = شكل السطح، 1 = شكل الجوفي. الخندق المفتوح = سطح، من البوابة = جوفي، سلم B بيرجع للسطح.
func _env_t(p: Vector3) -> float:
	if p.x > 130.0:
		return 0.0   # ring road: hills below y=0 are still outdoors
	if p.x > -61.0:
		return 1.0 - smoothstep(under_y, surface_y, p.y)
	var tr := smoothstep(MetroLine.U_P - 35.0, MetroLine.U_P + 5.0, -p.x)
	return tr * (1.0 - smoothstep(-4.0, -0.5, p.y))


func _process(delta: float) -> void:
	if _env_mix == null or _player == null:
		return
	_acc += delta
	if _acc < 0.05:
		return
	_acc = 0.0
	var t := _env_t(_player.global_position)
	if absf(t - _t) > 0.005:
		_t = t
		_blend(t)


func _blend(t: float) -> void:
	var a := _env_a
	var b := _env_b
	var m := _env_mix
	var h := b if t > 0.5 else a
	m.background_mode = h.background_mode
	m.sky = h.sky
	m.background_color = a.background_color.lerp(b.background_color, t)
	m.ambient_light_source = h.ambient_light_source
	m.ambient_light_color = a.ambient_light_color.lerp(b.ambient_light_color, t)
	m.ambient_light_energy = lerpf(a.ambient_light_energy, b.ambient_light_energy, t)
	m.ambient_light_sky_contribution = lerpf(a.ambient_light_sky_contribution, b.ambient_light_sky_contribution, t)
	m.fog_enabled = a.fog_enabled or b.fog_enabled
	m.fog_light_color = a.fog_light_color.lerp(b.fog_light_color, t)
	m.fog_density = lerpf(a.fog_density if a.fog_enabled else 0.0, b.fog_density if b.fog_enabled else 0.0, t)
	m.tonemap_mode = h.tonemap_mode
	m.glow_enabled = true
	m.adjustment_enabled = a.adjustment_enabled or b.adjustment_enabled
	m.adjustment_contrast = lerpf(a.adjustment_contrast, b.adjustment_contrast, t)
	m.adjustment_brightness = lerpf(a.adjustment_brightness, b.adjustment_brightness, t)
	m.adjustment_saturation = lerpf(a.adjustment_saturation, b.adjustment_saturation, t)
	m.tonemap_exposure = lerpf(a.tonemap_exposure, b.tonemap_exposure, t)
	m.glow_intensity = lerpf(a.glow_intensity, b.glow_intensity, t)
	m.glow_hdr_threshold = lerpf(a.glow_hdr_threshold, b.glow_hdr_threshold, t)
	m.glow_hdr_scale = lerpf(a.glow_hdr_scale, b.glow_hdr_scale, t)
	_blend_fog(m, t)
	PostFX.blend_grade(t)
	m.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if t < 0.5 else Environment.REFLECTION_SOURCE_DISABLED
	for s in _suns:
		(s as Node3D).visible = t < 0.5


## الضباب الحجمي: t=0 بقيم المعصرة ستيشن بالظبط، t=1 بقيم Lighting الجوفية.
func _blend_fog(m: Environment, t: float) -> void:
	var a := _env_a
	var b := _vol_b
	m.volumetric_fog_enabled = a.volumetric_fog_enabled or b.volumetric_fog_enabled
	if not m.volumetric_fog_enabled:
		return
	m.volumetric_fog_density = lerpf(a.volumetric_fog_density if a.volumetric_fog_enabled else 0.0, b.volumetric_fog_density if b.volumetric_fog_enabled else 0.0, t)
	m.volumetric_fog_albedo = a.volumetric_fog_albedo.lerp(b.volumetric_fog_albedo, t)
	m.volumetric_fog_emission = a.volumetric_fog_emission.lerp(b.volumetric_fog_emission, t)
	m.volumetric_fog_emission_energy = lerpf(a.volumetric_fog_emission_energy, b.volumetric_fog_emission_energy, t)
	m.volumetric_fog_anisotropy = lerpf(a.volumetric_fog_anisotropy, b.volumetric_fog_anisotropy, t)
	m.volumetric_fog_length = lerpf(a.volumetric_fog_length, b.volumetric_fog_length, t)
	m.volumetric_fog_detail_spread = lerpf(a.volumetric_fog_detail_spread, b.volumetric_fog_detail_spread, t)
	m.volumetric_fog_ambient_inject = lerpf(a.volumetric_fog_ambient_inject, b.volumetric_fog_ambient_inject, t)
	m.volumetric_fog_sky_affect = lerpf(a.volumetric_fog_sky_affect, b.volumetric_fog_sky_affect, t)
