@tool
class_name DayNightCycle
extends Node
## نظام نهار/ليل: شمس + قمر + سما + إضاءة + ضباب + أعمدة النور + شبابيك العمارات.
## Owner: Host (peer 1) هو صاحب الساعة؛ المزامنة (phase 2) = RPC بـ set_hour(). لحد وقتها كل جهاز بيمشّي ساعته.
## Debug (نسخة debug بس): لوحة أزرار فوق يمين (F9 = إخفاء/إظهار) + ] / [ = ساعة +1/-1 | \ = وقف/تشغيل الوقت.

signal phase_changed(phase: StringName)

const SKY_SHADER := "res://shaders/sky_day_night.gdshader"

const NIGHT_ZEN := Color(0.012, 0.02, 0.07)
const DAY_ZEN := Color(0.2, 0.4, 0.78)
const TW_ZEN := Color(0.1, 0.14, 0.38)
const NIGHT_HOR := Color(0.19, 0.15, 0.2)
const DAY_HOR := Color(0.64, 0.78, 0.93)
const TW_HOR := Color(0.95, 0.5, 0.28)
const DAY_AMB := Color(0.55, 0.66, 0.88)
const TW_AMB := Color(0.5, 0.36, 0.42)
const DAY_FOG := Color(0.62, 0.72, 0.84)
const TW_FOG := Color(0.85, 0.52, 0.38)

@export_range(0.0, 24.0, 0.01) var hour: float = 17.5:
	set(v):
		hour = fposmod(v, 24.0)
		_dirty = true
@export var auto_advance: bool = true
@export var debug_ui: bool = true  ## لوحة الديبج (نسخة debug بس)
@export_range(1.0, 120.0, 0.5) var day_length_minutes: float = 10.0   ## كام دقيقة حقيقية = 24 ساعة
@export_range(-180.0, 180.0, 1.0) var sun_path_yaw_deg: float = 25.0  ## اتجاه مسار الشمس
@export_range(0.0, 0.8, 0.01) var sun_tilt: float = 0.28              ## ميل المسار ناحية Z
@export_range(0.0, 1.0, 0.01) var cloud_cover: float = 0.45
@export_range(0.0, 6.0, 0.05) var sun_energy: float = 3.6   ## سطوع الشمس (الصبح الباكر ساطع جداً)

var world_env: WorldEnvironment
var env: Environment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var fill: DirectionalLight3D

var _sky_mat: ShaderMaterial
var _lamps: Array[Light3D] = []
var _lamp_base: Dictionary = {}
var _glow_nodes: Array[Node3D] = []
var _sky_mats: Array = []
var _lamps_on: bool = true
var _last_lamp_k: float = -1.0
var _phase: StringName = &""
var _dirty: bool = true
var _warm: int = 3
var _acc: float = 0.0
var _bound: bool = false
var speed_mult: float = 1.0
var _ui: CanvasLayer
var _ui_body: Control
var _ui_label: Label
var _ui_slider: HSlider
var _ui_busy: bool = false
var _ui_speed_btns: Array[Button] = []
var _b_exposure: float = 0.9
var _b_fog_density: float = 0.006
var _b_fog_color: Color = Color(0.2, 0.13, 0.1)
var _b_amb_color: Color = Color(0.16, 0.21, 0.36)
var _b_amb_energy: float = 0.75
var _b_glow: float = 0.5
var _moon_base: float = 0.35
var _fill_base: float = 0.12


## roots = [Generated, Props] | sky_mats = ShaderMaterial بتاعة العمارات (ps1_skyline)
func bind(roots: Array[Node], sky_mats: Array) -> void:
	_sky_mats = sky_mats
	for r in roots:
		if r == null:
			continue
		if world_env == null:
			world_env = r.find_child("WorldEnvironment", true, false) as WorldEnvironment
		if moon == null:
			moon = r.find_child("Moonlight", true, false) as DirectionalLight3D
		if fill == null:
			fill = r.find_child("CityGlowFill", true, false) as DirectionalLight3D
		for l in r.find_children("*", "Light3D", true, false):
			if (l is OmniLight3D or l is SpotLight3D) and String(l.name).findn("flicker") < 0:
				_lamps.append(l as Light3D)
				_lamp_base[l.get_instance_id()] = (l as Light3D).light_energy
		for n in r.find_children("*", "MeshInstance3D", true, false):
			var sm := (n as MeshInstance3D).material_override as ShaderMaterial
			if sm != null and sm.shader != null and sm.shader.resource_path.ends_with("ps1_glow.gdshader"):
				_glow_nodes.append(n as Node3D)
		var nl := r.find_child("NightLife", true, false) as Node3D
		if nl != null:
			_glow_nodes.append(nl)
	if world_env != null:
		env = world_env.environment
	_bound = env != null
	_warm = 3
	_dirty = true


func _capture_base() -> void:
	if env == null:
		return
	_b_exposure = env.tonemap_exposure
	_b_fog_density = env.fog_density
	_b_fog_color = env.fog_light_color
	_b_amb_color = env.ambient_light_color
	_b_amb_energy = env.ambient_light_energy
	_b_glow = env.glow_intensity
	if moon != null:
		_moon_base = maxf(moon.light_energy, 0.05)
		moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	if fill != null:
		_fill_base = maxf(fill.light_energy, 0.02)
		fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	if sun == null:
		sun = DirectionalLight3D.new()
		sun.name = "Sunlight"
		sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		sun.shadow_enabled = true
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 110.0
		sun.directional_shadow_blend_splits = true
		sun.shadow_bias = 0.05
		sun.shadow_normal_bias = 1.2
		sun.shadow_blur = 1.0
		sun.directional_shadow_pancake_size = 40.0
		sun.light_volumetric_fog_energy = 1.0
		add_child(sun)
	if _sky_mat == null:
		_sky_mat = ShaderMaterial.new()
		_sky_mat.shader = load(SKY_SHADER) as Shader
		var sky := Sky.new()
		sky.sky_material = _sky_mat
		sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		sky.radiance_size = Sky.RADIANCE_SIZE_128
		env.sky = sky
		env.background_mode = Environment.BG_SKY
		env.fog_sky_affect = 0.2
	var dbg := OS.is_debug_build() and not Engine.is_editor_hint()
	set_process_unhandled_key_input(dbg)
	if dbg and debug_ui and _ui == null:
		_build_debug_ui()


func set_hour(h: float) -> void:
	hour = h


func _process(delta: float) -> void:
	if not _bound:
		return
	if _warm > 0:
		_warm -= 1
		if _warm == 0:
			_capture_base()
			_dirty = true
		return
	if auto_advance and not Engine.is_editor_hint():
		hour += delta * 24.0 / (day_length_minutes * 60.0) * speed_mult
	_acc += delta
	if _dirty and _acc >= (0.1 if speed_mult < 5.0 else 0.033):
		_acc = 0.0
		_dirty = false
		_apply()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_BRACKETRIGHT:
		hour += 1.0
	elif k.keycode == KEY_BRACKETLEFT:
		hour -= 1.0
	elif k.keycode == KEY_BACKSLASH:
		auto_advance = not auto_advance
	elif k.keycode == KEY_F9 and _ui != null:
		_ui.visible = not _ui.visible


func _aim(l: DirectionalLight3D, to_body: Vector3) -> void:
	var up := Vector3.UP if absf(to_body.y) < 0.97 else Vector3.RIGHT
	l.basis = Basis.looking_at(-to_body, up)


func _apply() -> void:
	if env == null or sun == null or _sky_mat == null:
		return
	var a := (hour - 6.0) / 24.0 * TAU
	var sun_dir := Vector3(cos(a), sin(a), sun_tilt).normalized().rotated(Vector3.UP, deg_to_rad(sun_path_yaw_deg))
	var moon_dir := Vector3(-sun_dir.x, -sun_dir.y, sun_dir.z * -0.5 + 0.25).normalized()
	var elev := sun_dir.y
	var day := smoothstep(-0.04, 0.28, elev)
	var night := 1.0 - smoothstep(-0.2, 0.02, elev)
	var twilight := pow(clampf(1.0 - absf(elev) / 0.28, 0.0, 1.0), 1.4)
	var lamp_k := 1.0 - smoothstep(0.0, 0.22, elev)
	var sun_col := Color(1.0, 0.5, 0.22).lerp(Color(1.0, 0.95, 0.84), smoothstep(0.0, 0.2, elev))

	# أضواء الاتجاه (بنصفّر الطاقة بدل visible عشان maasra_level بيتحكم في visible تحت الأرض)
	_aim(sun, sun_dir)
	sun.light_color = sun_col
	sun.light_energy = sun_energy * smoothstep(-0.03, 0.10, elev)
	sun.shadow_enabled = sun.light_energy > 0.02
	if moon != null:
		_aim(moon, moon_dir)
		moon.light_energy = _moon_base * night * smoothstep(-0.05, 0.15, moon_dir.y)
		moon.shadow_enabled = moon.light_energy > 0.02
	if fill != null:
		fill.light_energy = _fill_base * night

	# السما
	_sky_mat.set_shader_parameter("sun_dir", sun_dir)
	_sky_mat.set_shader_parameter("moon_dir", moon_dir)
	var zen := NIGHT_ZEN.lerp(DAY_ZEN, day).lerp(TW_ZEN, twilight * 0.7)
	var hor := NIGHT_HOR.lerp(DAY_HOR, day).lerp(TW_HOR, twilight * 0.85)
	_sky_mat.set_shader_parameter("zenith_col", zen)
	_sky_mat.set_shader_parameter("horizon_col", hor)
	_sky_mat.set_shader_parameter("ground_col", hor.darkened(0.7))
	_sky_mat.set_shader_parameter("sun_col", sun_col)
	_sky_mat.set_shader_parameter("night", night)
	_sky_mat.set_shader_parameter("day", day)
	_sky_mat.set_shader_parameter("twilight", twilight)
	_sky_mat.set_shader_parameter("cloud_cover", cloud_cover)

	# البيئة
	env.ambient_light_color = _b_amb_color.lerp(DAY_AMB, day).lerp(TW_AMB, twilight * 0.6)
	env.ambient_light_energy = lerpf(_b_amb_energy, 1.0, day)
	env.fog_light_color = _b_fog_color.lerp(DAY_FOG, day).lerp(TW_FOG, twilight * 0.6)
	env.fog_density = _b_fog_density * lerpf(1.0, 0.55, day)
	env.tonemap_exposure = lerpf(_b_exposure, _b_exposure * 0.78, day)
	env.glow_intensity = lerpf(_b_glow, _b_glow * 0.7, day)

	# أعمدة النور والتوهج + شبابيك العمارات
	if absf(lamp_k - _last_lamp_k) > 0.004:
		_last_lamp_k = lamp_k
		for l in _lamps:
			if is_instance_valid(l):
				l.light_energy = float(_lamp_base.get(l.get_instance_id(), 1.0)) * lamp_k
				l.visible = lamp_k > 0.01
		var on := lamp_k > 0.08
		if on != _lamps_on:
			_lamps_on = on
			for g in _glow_nodes:
				if is_instance_valid(g):
					g.visible = on
	for m in _sky_mats:
		var sm := m as ShaderMaterial
		if sm != null:
			sm.set_shader_parameter("night_amount", lamp_k)
			sm.set_shader_parameter("day_amount", day)

	var post := get_node_or_null("/root/PostFX") if is_inside_tree() else null
	if post != null and post.has_method("set_day_amount"):
		post.call("set_day_amount", day)
	_refresh_ui(elev, moon_dir.y)

	var ph: StringName = &"night" if night > 0.6 else (&"day" if day > 0.6 else (&"dawn" if hour < 12.0 else &"dusk"))
	if ph != _phase:
		_phase = ph
		phase_changed.emit(ph)
	if is_inside_tree() and not Engine.is_editor_hint():
		get_tree().call_group("env_listener", "on_env_changed")


# ============================================================ debug panel

func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 32)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	return b


func _build_debug_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.name = "DayNightDebug"
	_ui.layer = 120
	add_child(_ui)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -8.0
	panel.offset_top = 8.0
	panel.custom_minimum_size = Vector2(330, 0)
	_ui.add_child(panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 4)
	panel.add_child(root)
	var head := _btn("Day / Night  (F9)", func() -> void: _ui_body.visible = not _ui_body.visible)
	root.add_child(head)
	_ui_body = VBoxContainer.new()
	_ui_body.add_theme_constant_override("separation", 4)
	root.add_child(_ui_body)
	_ui_label = Label.new()
	_ui_body.add_child(_ui_label)
	_ui_slider = HSlider.new()
	_ui_slider.min_value = 0.0
	_ui_slider.max_value = 24.0
	_ui_slider.step = 0.05
	_ui_slider.focus_mode = Control.FOCUS_NONE
	_ui_slider.custom_minimum_size = Vector2(0, 26)
	_ui_slider.value_changed.connect(func(v: float) -> void:
		if not _ui_busy:
			hour = v)
	_ui_body.add_child(_ui_slider)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	_ui_body.add_child(grid)
	for p in [["Dawn 5:30", 5.5], ["Sunrise 6:30", 6.5], ["Bright AM 8", 8.0], ["Noon 12", 12.0], ["Afternoon 16", 16.0], ["Sunset 18", 18.0], ["Dusk 19", 19.0], ["Night 22", 22.0], ["Midnight", 0.0]]:
		grid.add_child(_btn(p[0], func() -> void: hour = float(p[1])))
	var step := HBoxContainer.new()
	_ui_body.add_child(step)
	step.add_child(_btn("-1h", func() -> void: hour -= 1.0))
	step.add_child(_btn("-15m", func() -> void: hour -= 0.25))
	step.add_child(_btn("+15m", func() -> void: hour += 0.25))
	step.add_child(_btn("+1h", func() -> void: hour += 1.0))
	var spd := HBoxContainer.new()
	_ui_body.add_child(spd)
	for sp in [["Pause", 0.0], ["x1", 1.0], ["x10", 10.0], ["x60", 60.0], ["x300", 300.0]]:
		var b := _btn(sp[0], func() -> void: _set_speed(float(sp[1])))
		_ui_speed_btns.append(b)
		spd.add_child(b)
	var se := Label.new()
	se.text = "Sun brightness"
	_ui_body.add_child(se)
	var ss := HSlider.new()
	ss.min_value = 0.5
	ss.max_value = 6.0
	ss.step = 0.05
	ss.value = sun_energy
	ss.focus_mode = Control.FOCUS_NONE
	ss.value_changed.connect(func(v: float) -> void:
		sun_energy = v
		_dirty = true)
	_ui_body.add_child(ss)
	var cl := Label.new()
	cl.text = "Clouds"
	_ui_body.add_child(cl)
	var cs := HSlider.new()
	cs.min_value = 0.0
	cs.max_value = 1.0
	cs.step = 0.01
	cs.value = cloud_cover
	cs.focus_mode = Control.FOCUS_NONE
	cs.value_changed.connect(func(v: float) -> void:
		cloud_cover = v
		_dirty = true)
	_ui_body.add_child(cs)


func _set_speed(m: float) -> void:
	if m <= 0.0:
		auto_advance = false
	else:
		auto_advance = true
		speed_mult = m
	_dirty = true


func _refresh_ui(sun_elev: float, moon_elev: float) -> void:
	if _ui == null or not _ui.visible:
		return
	var hh := int(hour)
	var mm := int((hour - float(hh)) * 60.0)
	_ui_label.text = "%02d:%02d  %s\nSun %+.0f°   Moon %+.0f°   x%s" % [hh, mm, String(_phase), rad_to_deg(asin(clampf(sun_elev, -1.0, 1.0))), rad_to_deg(asin(clampf(moon_elev, -1.0, 1.0))), ("0 (paused)" if not auto_advance else str(speed_mult))]
	_ui_busy = true
	_ui_slider.value = hour
	_ui_busy = false
