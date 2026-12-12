class_name PhoneUI
extends CanvasLayer
## In-game phone UI: home, contacts, dialer, calls (ring + voice lines), YouTube (WebView), clock, settings.
## Driven by PhoneSystem: begin_open / begin_close / set_slide(0..1).
## Voice files (optional): res://assets/audio/phone/<id>_<n>.ogg|mp3|wav  (n = 1..4). Without them you get subtitles only.

signal close_requested
signal call_started
signal call_ended
signal selfie_taken

const PhoneMusicS := preload("res://scripts/ui/phone_music.gd")
const PhoneCameraS := preload("res://scripts/ui/phone_camera.gd")
const PhoneGalleryS := preload("res://scripts/ui/phone_gallery.gd")
const HubS := preload("res://scripts/autoload/music_hub.gd")
const AUDIO_DIR := "res://assets/audio/phone/"
const FONT_DIR := "res://assets/fonts"
const PHONE_SCENE := "res://assets/models/phone.glb"
const DESIGN := Vector2(300.0, 680.0)  ## logical screen size (ratio = model screen 0.0696 x 0.1576)
const SS := 1.6  ## UI texture supersample
const SCREEN_HALF := Vector2(0.0348, 0.0788)  ## screen quad half-size in model space
const SCREEN_Z := 0.00425
const CAM_DIST := 0.51
const DAYS: Array[String] = ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"]

var contacts: Array[Dictionary] = [
	{"id": "mama", "name": "ماما", "number": "01001234567", "color": "e0507a", "lines": [
		"ألو يا حبيبي! إنت فين؟ قلقتني عليك.",
		"أكلت؟ متنساش تاكل يا إسلام.",
		"خلي بالك من نفسك، وابعد عن العيال الوحشة دي.",
		"ماشي يا حبيبي، ربنا يحفظك. مع السلامة."]},
	{"id": "tita", "name": "تيتا", "number": "01112223334", "color": "9b6bd6", "lines": [
		"ألو؟ مين؟ إسلام؟ يا حبيب تيتا!",
		"صوتك مش واضح يا ضنايا، ارفع الصوت!",
		"عملتلك محشي، تعالى خده قبل ما يبرد.",
		"ربنا يحرسك يا حبيبي. سلام يا قلب تيتا."]},
	{"id": "hossam", "name": "حسام صاحبي", "number": "01225556667", "color": "3b9d8f", "lines": [
		"إيه يا زعيم! اختفيت فين؟",
		"سمعت إن في ناس بتدور عليك في المترو.. إنت عملت إيه؟",
		"أي حاجة تحتاجها كلمني. بس متجيش عندي دلوقتي!",
		"سلام يا بطل."]},
]
var apps: Array[Dictionary] = [
	{"key": "clock", "label": "الساعة", "icon": "clock", "color": "f0922b", "dock": false},
	{"key": "camera", "label": "الكاميرا", "icon": "camera", "color": "3a3f4b", "dock": false},
	{"key": "gallery", "label": "الاستوديو", "icon": "gallery", "color": "8e4fd0", "dock": false},
	{"key": "music", "label": "Freefy", "icon": "music", "color": "16c25f", "dock": false},
	{"key": "youtube", "label": "يوتيوب", "icon": "youtube", "color": "f4f4f6", "dock": true},
	{"key": "phone", "label": "تليفون", "icon": "phone", "color": "30b45a", "dock": true},
	{"key": "contacts", "label": "جهات الاتصال", "icon": "contacts", "color": "3d8be8", "dock": true},
	{"key": "settings", "label": "الإعدادات", "icon": "settings", "color": "7b8494", "dock": true},
]

## Wallpaper: vertical gradient + two soft glows, drawn once.
class Wallpaper extends Control:
	func _draw() -> void:
		var h := size.y
		var n := 48
		for i in n:
			var t := float(i) / float(n - 1)
			var col := Color("1b1f4a").lerp(Color("5a3a9c"), smoothstep(0.0, 0.55, t)).lerp(Color("e0607e"), smoothstep(0.55, 1.0, t) * 0.75)
			draw_rect(Rect2(0, h * float(i) / float(n), size.x, h / float(n) + 1.0), col)
		draw_circle(Vector2(size.x * 0.8, h * 0.22), size.x * 0.55, Color(0.55, 0.65, 1.0, 0.10))
		draw_circle(Vector2(size.x * 0.15, h * 0.78), size.x * 0.65, Color(1.0, 0.55, 0.45, 0.10))


var _k: float = 1.0
var phone_height_frac: float = 0.56  ## phone height / window height (top stays below the HUD minimap)
var yt_zoom: float = 1.2  ## phone zooms in a bit + faces the camera while YouTube is open
var tilt_deg: Vector2 = Vector2(8.0, -16.0)  ## idle pitch / yaw of the phone
var _ui_vp: SubViewport
var _ov_box: SubViewportContainer
var _ov_vp: SubViewport
var _ov_cam: Camera3D
var _phone: Node3D
var _yt_host: Control
var _screen_mat: StandardMaterial3D
var _flat: float = 0.0
var _rest_x: float = 0.0
var _font: Font
var _root: Panel
var _scr: Panel
var _dim: ColorRect
var _area: Control
var _pages: Dictionary = {}
var _page: String = ""
var _stack: Array[String] = []
var _slide: float = 0.0
var _closing: bool = false
var _rest_y: float = 0.0
var _yt_shift: Vector2 = Vector2.ZERO
var _hide_y: float = 0.0

var _status_time: Label
var _home_time: Label
var _home_date: Label
var _clock_big: Label
var _clock_date: Label
var _dial_edit: LineEdit
var _call_avatar_lbl: Label
var _call_avatar: Panel
var _call_name: Label
var _call_status: Label
var _call_sub: Label
var _yt: PhoneYouTube
var _mu: PhoneMusicS
var _camapp: PhoneCameraS
var _gal: PhoneGalleryS
var _status_note: PhoneIcon
var _home_np: Label
var _nav: Array[Control] = []

var _ring: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _fx: AudioStreamPlayer
var _call_active: bool = false
var _talking: bool = false
var _call_token: int = 0
var _call_time: float = 0.0


func _ready() -> void:
	layer = 50
	visible = false
	_ring = AudioStreamPlayer.new()
	_voice = AudioStreamPlayer.new()
	_fx = AudioStreamPlayer.new()
	for p in [_ring, _voice, _fx]:
		add_child(p)
	var rs := _load_audio(AUDIO_DIR + "ringback")
	if rs is AudioStreamWAV:
		var w := rs as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * float(w.mix_rate))
	_ring.stream = rs
	_fx.stream = _load_audio(AUDIO_DIR + "hangup")
	_load_font()
	_build_overlay()
	_build()
	get_viewport().size_changed.connect(_layout)
	_layout()


# ---------------------------------------------------------------- PhoneSystem API
func begin_open() -> void:
	_closing = false
	_slide = 0.0
	_flat = 0.0
	_layout()
	_ui_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_ov_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	visible = true
	_stack.clear()
	_page = ""
	_show("home", false)


func begin_close() -> void:
	_closing = true
	_end_call(false)
	if _yt:
		_yt.close_app()
	if _camapp:
		_camapp.close_app()


func set_slide(t: float) -> void:
	_slide = t
	_apply_pos()
	_update_native_web()
	if _closing and t <= 0.0:
		visible = false
		_ui_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_ov_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _page == "home":
			close_requested.emit()
		else:
			_nav_back()
		get_viewport().set_input_as_handled()



# ---------------------------------------------------------------- 3D phone overlay (GTA style)
func _build_overlay() -> void:
	_ui_vp = SubViewport.new()
	_ui_vp.size = Vector2i(DESIGN * SS)
	_ui_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_ui_vp)

	_screen_mat = StandardMaterial3D.new()
	_screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_screen_mat.albedo_texture = _ui_vp.get_texture()
	_screen_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR

	_ov_box = SubViewportContainer.new()
	_ov_box.stretch = true
	_ov_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ov_box)
	_ov_vp = SubViewport.new()
	_ov_vp.own_world_3d = true
	_ov_vp.transparent_bg = true
	_ov_vp.msaa_3d = Viewport.MSAA_4X
	_ov_vp.handle_input_locally = false
	_ov_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_ov_box.add_child(_ov_vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.8, 0.88)
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	_ov_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30.0, 20.0, 0.0)
	sun.light_energy = 1.1
	_ov_vp.add_child(sun)
	_ov_cam = Camera3D.new()
	_ov_cam.fov = 20.0
	_ov_cam.near = 0.05
	_ov_cam.position = Vector3(0.0, 0.0, CAM_DIST)
	_ov_vp.add_child(_ov_cam)
	var res := load(PHONE_SCENE)
	if res is PackedScene:
		_phone = (res as PackedScene).instantiate() as Node3D
	else:
		push_warning("PhoneUI: missing " + PHONE_SCENE)
		_phone = Node3D.new()
	apply_screen_material(_phone)
	_ov_vp.add_child(_phone)

	_yt_host = Control.new()
	_yt_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_yt_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_yt_host)


## Puts the live UI texture on the "Screen" surface of any phone model (overlay + hand).
## NOTE: phone.glb's root node IS the MeshInstance3D, so the root itself must be checked too.
func apply_screen_material(root: Node) -> void:
	var list: Array = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		list.append(root)
	for n in list:
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var best := -1
		var best_n := 1 << 30
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			if m != null and String(m.resource_name).to_lower() == "screen":
				best = i
				break
			var vc: int = mi.mesh.surface_get_array_len(i)
			if vc < best_n:
				best_n = vc
				best = i
		if best >= 0:
			mi.set_surface_override_material(best, _screen_mat)
		# Fallback that always works: a quad with the live UI texture just above the screen surface.
		if not mi.has_node("ScreenQuad"):
			var q := MeshInstance3D.new()
			q.name = "ScreenQuad"
			var qm := QuadMesh.new()
			qm.size = Vector2(SCREEN_HALF.x * 2.0, SCREEN_HALF.y * 2.0)
			q.mesh = qm
			q.material_override = _screen_mat
			q.position = Vector3(0.0, 0.0, SCREEN_Z + 0.0004)
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.add_child(q)


func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	var ph := vs.y * phone_height_frac
	var z := yt_zoom * 1.04  # box is sized for the zoomed-in (YouTube) state
	var ch := ph * 1.143 * z
	var cw := ch * 0.75
	var phw := ph * 0.46
	_ov_box.size = Vector2(cw, ch)
	_rest_y = vs.y - 12.0 - ph * 0.5 - ch * 0.5
	_rest_x = vs.x - 18.0 - phw * 0.5 - cw * 0.5
	_hide_y = vs.y + 20.0
	_yt_shift = Vector2(-(yt_zoom - 1.0) * phw * 0.5, -(yt_zoom - 1.0) * ph * 0.5)
	_apply_pos()


func _apply_pos() -> void:
	var f := smoothstep(0.0, 1.0, _flat)
	_ov_box.position = Vector2(_rest_x + _yt_shift.x * f, lerpf(_hide_y, _rest_y, _slide) + _yt_shift.y * f)


## True while the camera app is on the front (selfie) camera.
func is_selfie() -> bool:
	return _page == "camera" and _camapp != null and _camapp.is_selfie()


## True while an editable text field inside the phone has keyboard focus.
func is_typing() -> bool:
	if _ui_vp == null:
		return false
	var fo: Control = _ui_vp.gui_get_focus_owner()
	return fo is LineEdit and (fo as LineEdit).editable


func _release_focus() -> void:
	var fo: Control = _ui_vp.gui_get_focus_owner() if _ui_vp else null
	if fo != null:
		fo.release_focus()


## Screen-space point -> pixel on the phone's UI viewport (null if outside the screen).
func _screen_to_ui(mp: Vector2) -> Variant:
	var lp := mp - _ov_box.position
	var o := _ov_cam.project_ray_origin(lp)
	var d := _ov_cam.project_ray_normal(lp)
	var inv := _phone.global_transform.affine_inverse()
	var lo := inv * o
	var ld := inv.basis * d
	if absf(ld.z) < 0.0001:
		return null
	var h := lo + ld * ((SCREEN_Z - lo.z) / ld.z)
	var uv := Vector2((h.x / SCREEN_HALF.x + 1.0) * 0.5, (1.0 - h.y / SCREEN_HALF.y) * 0.5)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return null
	return uv * DESIGN * SS


## Pixel on the phone's UI viewport -> screen-space point.
func _ui_to_screen(p: Vector2) -> Vector2:
	var x := (p.x / (DESIGN.x * SS) * 2.0 - 1.0) * SCREEN_HALF.x
	var y := (1.0 - p.y / (DESIGN.y * SS) * 2.0) * SCREEN_HALF.y
	var wp := _phone.global_transform * Vector3(x, y, SCREEN_Z)
	return _ov_cam.unproject_position(wp) + _ov_box.position


func _update_native_web() -> void:
	if _ov_cam == null:
		return
	var flat_ok := _slide >= 0.999 and not _closing and _flat >= 0.999
	if _yt != null:
		var sy := _page == "youtube" and flat_ok
		if sy:
			var r := _yt.web_rect_in_ui(_area.position)
			var a := _ui_to_screen(r.position)
			var b := _ui_to_screen(r.end)
			_yt.set_native_rect(Rect2(a, b - a))
		_yt.set_native_visible(sy)
	if _mu != null:
		var sm := _page == "music" and flat_ok
		if sm:
			var r2: Rect2 = _mu.web_rect_in_ui(_area.position)
			var a2: Vector2 = _ui_to_screen(r2.position)
			var b2: Vector2 = _ui_to_screen(r2.end)
			_mu.set_native_rect(Rect2(a2, b2 - a2))
		_mu.set_native_visible(sm)


func _input(event: InputEvent) -> void:
	if not visible or _closing or _slide < 0.5:
		return
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		var me := event as InputEventMouse
		var uv: Variant = _screen_to_ui(me.position)
		if uv == null:
			return
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			var fo: Control = _ui_vp.gui_get_focus_owner()
			if fo is LineEdit and not fo.get_global_rect().has_point(uv):
				fo.release_focus()  # tap outside the field = stop typing, WASD walks again
		var e := event.duplicate() as InputEventMouse
		e.position = uv
		e.global_position = uv
		_ui_vp.push_input(e, true)
		if event is InputEventMouseButton:
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and (event as InputEventKey).keycode != KEY_ESCAPE and _ui_vp.gui_get_focus_owner() != null:
		_ui_vp.push_input(event.duplicate(), true)
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- helpers
func _s(v: float) -> int:
	return int(v * _k)


func _style(c: Color, r: float = 10.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(int(r * _k))
	return sb


func _label(t: String, sz: int, col: Color = Color.WHITE, al: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", _s(sz))
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = al
	return l


func _button(t: String, sz: int, col: Color, cb: Callable) -> Button:  # glass-style rounded button
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", _s(sz))
	b.add_theme_stylebox_override("normal", _style(col, 16.0))
	b.add_theme_stylebox_override("hover", _style(col.lightened(0.12), 16.0))
	b.add_theme_stylebox_override("pressed", _style(col.darkened(0.2), 16.0))
	b.add_theme_stylebox_override("disabled", _style(col.darkened(0.5)))
	b.pressed.connect(cb)
	return b


func _avatar(initial: String, col: Color, d: int) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(d, d)
	p.size = Vector2(d, d)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(d / 2)
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = initial
	l.add_theme_font_size_override("font_size", int(d * 0.5))
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


func _new_page(n: String) -> Control:
	var p := Control.new()
	p.size = _area.size
	p.visible = false
	_area.add_child(p)
	_pages[n] = p
	return p


func _load_audio(base: String) -> AudioStream:
	for ext in ["ogg", "mp3", "wav"]:
		var path: String = base + "." + str(ext)
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null


func _load_font() -> void:
	var d := DirAccess.open(FONT_DIR)
	if d == null:
		return
	for f in d.get_files():
		var n := f.trim_suffix(".import").trim_suffix(".remap")
		if n.get_extension().to_lower() in ["ttf", "otf"]:
			_font = load(FONT_DIR + "/" + n) as Font
			return


# ---------------------------------------------------------------- build
func _build() -> void:
	_k = SS
	var pw := _s(DESIGN.x)
	var ph := _s(DESIGN.y)
	_root = Panel.new()
	_root.size = Vector2(pw, ph)
	_root.position = Vector2.ZERO
	_root.clip_contents = true
	_root.add_theme_stylebox_override("panel", _style(Color.BLACK, 0.0))  # black bezel
	if _font:
		var th := Theme.new()
		th.default_font = _font
		_root.theme = th
	_ui_vp.add_child(_root)

	# inner rounded screen (bezel stays black around it)
	var inset := _s(5)
	_scr = Panel.new()
	_scr.position = Vector2(inset, inset)
	_scr.size = Vector2(pw - inset * 2, ph - inset * 2)
	var sb := _style(Color("14172e"), 30.0)
	_scr.add_theme_stylebox_override("panel", sb)
	_scr.clip_contents = true
	_root.add_child(_scr)
	var wp := Wallpaper.new()
	wp.position = Vector2.ZERO
	wp.size = _scr.size
	wp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scr.add_child(wp)
	# dim layer on app pages (home keeps the bright wallpaper)
	_dim = ColorRect.new()
	_dim.color = Color(0.05, 0.06, 0.1, 0.92)
	_dim.position = Vector2.ZERO
	_dim.size = _scr.size
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.modulate.a = 0.0
	_scr.add_child(_dim)

	# status bar: time (left), signal + battery drawn (right), camera pill (center)
	_status_time = _label("00:00", 12, Color.WHITE)
	_status_time.position = Vector2(_s(22), _s(8))
	_status_time.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_status_time)
	_status_note = PhoneIcon.new("music", Color(0, 0, 0, 0), 0.0)
	_status_note.position = Vector2(_s(62), _s(8))
	_status_note.size = Vector2(_s(16), _s(16))
	_status_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_note.visible = false
	_root.add_child(_status_note)
	var sbar := Control.new()
	sbar.position = Vector2(pw - _s(86), _s(9))
	sbar.size = Vector2(_s(66), _s(16))
	sbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sbar.draw.connect(func() -> void:
		var u := sbar.size.y / 16.0
		for i in 4:
			var hh := (4.0 + float(i) * 3.0) * u
			sbar.draw_rect(Rect2(float(i) * 5.0 * u, 14.0 * u - hh, 3.5 * u, hh), Color(1, 1, 1, 0.9 if i < 3 else 0.4))
		var bx := 26.0 * u
		var bb := _style(Color(1, 1, 1, 0.9), 3.0)
		sbar.draw_style_box(bb, Rect2(bx, 2.0 * u, 26.0 * u, 12.0 * u))
		sbar.draw_rect(Rect2(bx + 27.0 * u, 5.0 * u, 2.5 * u, 6.0 * u), Color(1, 1, 1, 0.9)))
	_root.add_child(sbar)
	var cam := Control.new()
	cam.position = Vector2(pw * 0.5 - _s(7), _s(10))
	cam.size = Vector2(_s(14), _s(14))
	cam.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cam.draw.connect(func() -> void:
		cam.draw_circle(cam.size * 0.5, cam.size.x * 0.5, Color.BLACK)
		cam.draw_circle(cam.size * 0.5, cam.size.x * 0.22, Color("1a2440")))
	_root.add_child(cam)

	_area = Control.new()
	_area.position = Vector2(_s(10), _s(36))
	_area.size = Vector2(pw - _s(20), ph - _s(36) - _s(64))
	_root.add_child(_area)

	_build_home()
	_build_contacts()
	_build_dialer()
	_build_call()
	_build_clock()
	_build_settings()
	_yt = PhoneYouTube.new()
	_yt.visible = false
	_area.add_child(_yt)
	_yt.setup(_area.size, _k, _yt_host)
	_pages["youtube"] = _yt
	_mu = PhoneMusicS.new()
	_mu.visible = false
	_area.add_child(_mu)
	_mu.setup(_area.size, _k)
	_pages["music"] = _mu
	_camapp = PhoneCameraS.new()
	_camapp.visible = false
	_area.add_child(_camapp)
	_camapp.setup(_area.size, _k, get_parent().get_parent() as Player)
	_pages["camera"] = _camapp
	_camapp.photo_saved.connect(func(_path: String) -> void:
		if _camapp.selfie:
			selfie_taken.emit())
	_gal = PhoneGalleryS.new()
	_gal.visible = false
	_area.add_child(_gal)
	_gal.setup(_area.size, _k)
	_pages["gallery"] = _gal

	# navigation bar (back / home / close)
	var bar := HBoxContainer.new()
	bar.position = Vector2(_s(36), ph - _s(52))
	bar.size = Vector2(pw - _s(72), _s(38))
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", _s(30))
	_root.add_child(bar)
	var defs: Array = [["nav_back", _nav_back], ["nav_home", _nav_home], ["nav_close", func() -> void: close_requested.emit()]]
	for d in defs:
		var b := PhoneIcon.new(d[0], Color(0, 0, 0, 0), 0.0)
		b.custom_minimum_size = Vector2(_s(54), _s(38))
		b.pressed.connect(d[1])
		bar.add_child(b)
		_nav.append(b)


func _build_home() -> void:
	var p := _new_page("home")
	var w := _area.size.x
	_home_time = _label("00:00", 52, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_home_time.position = Vector2(0, _s(22))
	_home_time.size = Vector2(w, _s(70))
	_home_time.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	_home_time.add_theme_constant_override("shadow_offset_y", _s(2))
	p.add_child(_home_time)
	_home_date = _label("", 14, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER)
	_home_date.position = Vector2(0, _s(92))
	_home_date.size = Vector2(w, _s(24))
	p.add_child(_home_date)
	_home_np = _label("", 12, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER)
	_home_np.position = Vector2(_s(6), _s(116))
	_home_np.size = Vector2(w - _s(12), _s(20))
	_home_np.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	p.add_child(_home_np)

	var isz := _s(56)
	var cols := 4
	var cell := (w - _s(12)) / float(cols)
	var main: Array = []
	var dock: Array = []
	for a in apps:
		(dock if a["dock"] else main).append(a)
	for i in main.size():
		var a: Dictionary = main[i]
		var cx := _s(6) + cell * float(i % cols) + (cell - float(isz)) * 0.5
		var cy := _s(150) + float(i / cols) * _s(96)
		_home_icon(p, a, Vector2(cx, cy), isz, true)

	# dock
	var dh := _s(78)
	var dock_bg := Panel.new()
	dock_bg.position = Vector2(_s(2), _area.size.y - dh - _s(4))
	dock_bg.size = Vector2(w - _s(4), dh)
	dock_bg.add_theme_stylebox_override("panel", _style(Color(1, 1, 1, 0.16), 26.0))
	dock_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(dock_bg)
	var dcell := (w - _s(4)) / float(dock.size())
	for i in dock.size():
		var dx := dock_bg.position.x + dcell * float(i) + (dcell - float(isz)) * 0.5
		_home_icon(p, dock[i], Vector2(dx, dock_bg.position.y + (dh - isz) * 0.5), isz, false)


func _home_icon(p: Control, a: Dictionary, pos: Vector2, isz: int, with_label: bool) -> void:
	var ic := PhoneIcon.new(a["icon"], Color(a["color"]), float(isz) * 0.26)
	ic.position = pos
	ic.size = Vector2(isz, isz)
	ic.pressed.connect(_open_app.bind(a["key"]))
	p.add_child(ic)
	if with_label:
		var l := _label(a["label"], 11, Color(1, 1, 1, 0.92), HORIZONTAL_ALIGNMENT_CENTER)
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
		l.add_theme_constant_override("shadow_offset_y", _s(1))
		l.position = Vector2(pos.x - _s(12), pos.y + isz + _s(4))
		l.size = Vector2(isz + _s(24), _s(18))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(l)


func _build_contacts() -> void:
	var p := _new_page("contacts")
	var w := _area.size.x
	var t := _label("جهات الاتصال", 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	t.position = Vector2(0, _s(4))
	t.size = Vector2(w, _s(34))
	p.add_child(t)
	var sc := ScrollContainer.new()
	sc.position = Vector2(0, _s(44))
	sc.size = Vector2(w, _area.size.y - _s(44))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(sc)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(w - _s(6), 0)
	v.add_theme_constant_override("separation", _s(8))
	sc.add_child(v)
	for c in contacts:
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", _style(Color(1, 1, 1, 0.08), 16.0))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", _s(10))
		row.add_child(h)
		h.add_child(_avatar(String(c["name"]).substr(0, 1), Color(c["color"]), _s(46)))
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(_label(c["name"], 17))
		col.add_child(_label(c["number"], 12, Color("9aa4b2")))
		h.add_child(col)
		var cb := _button("اتصل", 14, Color("2fa84f"), _call_contact.bind(c))
		cb.custom_minimum_size = Vector2(_s(64), _s(40))
		cb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(cb)
		v.add_child(row)


func _build_dialer() -> void:
	var p := _new_page("dialer")
	var w := _area.size.x
	_dial_edit = LineEdit.new()
	_dial_edit.editable = false
	_dial_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dial_edit.placeholder_text = "اكتب الرقم"
	_dial_edit.add_theme_font_size_override("font_size", _s(26))
	_dial_edit.add_theme_stylebox_override("read_only", _style(Color(1, 1, 1, 0.08), 16.0))
	_dial_edit.add_theme_stylebox_override("normal", _style(Color(1, 1, 1, 0.08), 16.0))
	_dial_edit.add_theme_color_override("font_uneditable_color", Color.WHITE)
	_dial_edit.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.35))
	_dial_edit.position = Vector2(_s(8), _s(6))
	_dial_edit.size = Vector2(w - _s(16), _s(54))
	p.add_child(_dial_edit)
	var bw := _s(80)
	var bh := _s(54)
	var gap := _s(8)
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", gap)
	g.add_theme_constant_override("v_separation", gap)
	g.position = Vector2((w - bw * 3 - gap * 2) / 2.0, _s(72))
	p.add_child(g)
	for key in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#"]:
		var b := _button(key, 24, Color(1, 1, 1, 0.10), _dial_key.bind(key))
		b.custom_minimum_size = Vector2(bw, bh)
		g.add_child(b)
	var db := _button("حذف", 15, Color("3a4350"), _dial_back)
	db.position = Vector2(g.position.x, _s(72) + (bh + gap) * 4)
	db.size = Vector2(bw, bh)
	p.add_child(db)
	var cb := _button("اتصال", 17, Color("2fa84f"), _dial_call)
	cb.position = Vector2(g.position.x + bw + gap, db.position.y)
	cb.size = Vector2(bw * 2 + gap, bh)
	p.add_child(cb)


func _build_call() -> void:
	var p := _new_page("call")
	var w := _area.size.x
	_call_avatar = _avatar("?", Color("3a4350"), _s(120))
	_call_avatar.position = Vector2((w - _s(120)) / 2.0, _s(40))
	p.add_child(_call_avatar)
	_call_avatar_lbl = _call_avatar.get_child(0) as Label
	_call_name = _label("", 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_call_name.position = Vector2(0, _s(178))
	_call_name.size = Vector2(w, _s(40))
	p.add_child(_call_name)
	_call_status = _label("", 15, Color("9aa4b2"), HORIZONTAL_ALIGNMENT_CENTER)
	_call_status.position = Vector2(0, _s(220))
	_call_status.size = Vector2(w, _s(26))
	p.add_child(_call_status)
	_call_sub = _label("", 17, Color("ffd479"), HORIZONTAL_ALIGNMENT_CENTER)
	_call_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_call_sub.position = Vector2(_s(10), _s(266))
	_call_sub.size = Vector2(w - _s(20), _s(120))
	p.add_child(_call_sub)
	var hb := _button("إنهاء", 18, Color("d12f2f"), _hangup)
	hb.position = Vector2((w - _s(160)) / 2.0, _area.size.y - _s(70))
	hb.size = Vector2(_s(160), _s(52))
	p.add_child(hb)


func _build_clock() -> void:
	var p := _new_page("clock")
	var w := _area.size.x
	_clock_big = _label("", 52, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_clock_big.position = Vector2(0, _s(120))
	_clock_big.size = Vector2(w, _s(76))
	p.add_child(_clock_big)
	_clock_date = _label("", 18, Color("9aa4b2"), HORIZONTAL_ALIGNMENT_CENTER)
	_clock_date.position = Vector2(0, _s(200))
	_clock_date.size = Vector2(w, _s(30))
	p.add_child(_clock_date)


func _build_settings() -> void:
	var p := _new_page("settings")
	var w := _area.size.x
	var t := _label("الإعدادات", 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	t.position = Vector2(0, _s(4))
	t.size = Vector2(w, _s(34))
	p.add_child(t)
	var l := _label("مستوى الصوت", 16)
	l.position = Vector2(_s(16), _s(70))
	l.size = Vector2(w - _s(32), _s(26))
	p.add_child(l)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = db_to_linear(AudioServer.get_bus_volume_db(0))
	sl.position = Vector2(_s(16), _s(102))
	sl.size = Vector2(w - _s(32), _s(24))
	sl.value_changed.connect(func(v: float) -> void: AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001))))
	p.add_child(sl)
	var m := CheckButton.new()
	m.text = "كتم الصوت"
	m.focus_mode = Control.FOCUS_NONE
	m.add_theme_font_size_override("font_size", _s(16))
	m.position = Vector2(_s(16), _s(150))
	m.size = Vector2(w - _s(32), _s(40))
	m.toggled.connect(func(on: bool) -> void: AudioServer.set_bus_mute(0, on))
	p.add_child(m)


# ---------------------------------------------------------------- navigation
func _show(n: String, push: bool = true) -> void:
	if push and _page != "" and _page != n:
		_stack.append(_page)
	if _page == "youtube" and n != "youtube":
		_yt.close_app()
	if _page == "music" and n != "music":
		_mu.set_native_visible(false)  # music keeps playing, parked outside the window
	if _page == "camera" and n != "camera":
		_camapp.close_app()
	_page = n
	_release_focus()
	if _dim:
		create_tween().tween_property(_dim, "modulate:a", 0.0 if n == "home" else 1.0, 0.18)
	for k in _pages:
		(_pages[k] as Control).visible = (k == n)
	if n == "youtube":
		_yt.open_app()
		_update_native_web()
	elif n == "music":
		_mu.open_app()
		_update_native_web()
	elif n == "camera":
		_camapp.open_app()
	elif n == "gallery":
		_gal.open_app()


func _open_app(key: String) -> void:
	match key:
		"camera": _show("camera")
		"gallery": _show("gallery")
		"youtube": _show("youtube")
		"phone": _show("dialer")
		"contacts": _show("contacts")
		"clock": _show("clock")
		"music": _show("music")
		"settings": _show("settings")


func _nav_back() -> void:
	if _call_active:
		return
	if _page == "gallery" and _gal.handle_back():
		return
	if _stack.is_empty():
		_show("home", false)
	else:
		_show(_stack.pop_back(), false)


func _nav_home() -> void:
	if _call_active:
		return
	_stack.clear()
	_show("home", false)


# ---------------------------------------------------------------- dialer / calls
func _dial_key(k: String) -> void:
	if _dial_edit.text.length() < 15:
		_dial_edit.text += k


func _dial_back() -> void:
	_dial_edit.text = _dial_edit.text.substr(0, maxi(_dial_edit.text.length() - 1, 0))


func _dial_call() -> void:
	var num := _dial_edit.text
	if num == "":
		return
	for c in contacts:
		if c["number"] == num:
			_call_contact(c)
			return
	_start_call(num, "", ["الرقم اللي طلبته غير صحيح، تأكد من الرقم وحاول مرة تانية."], Color("3a4350"))


func _call_contact(c: Dictionary) -> void:
	_start_call(c["name"], c["id"], c["lines"], Color(c["color"]))


func _hangup() -> void:
	_end_call(false)
	_nav_back()


func _wait(t: float, tok: int) -> bool:
	await get_tree().create_timer(t).timeout
	return tok == _call_token and _call_active


func _start_call(cname: String, id: String, lines: Array, col: Color) -> void:
	if _call_active:
		return
	_call_active = true
	_talking = false
	_call_token += 1
	var tok := _call_token
	_call_time = 0.0
	_show("call")
	_call_avatar_lbl.text = cname.substr(0, 1)
	(_call_avatar.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = col
	_call_name.text = cname
	_call_status.text = "بيرن..."
	_call_sub.text = ""
	if _ring.stream:
		_ring.play()
	call_started.emit()
	if not await _wait(randf_range(2.6, 4.2), tok):
		return
	_ring.stop()
	_talking = true
	for i in lines.size():
		var line: String = lines[i]
		_call_sub.text = line
		var dur := 1.3 + line.length() * 0.06
		if id != "":
			var st := _load_audio(AUDIO_DIR + id + "_%d" % (i + 1))
			if st:
				_voice.stream = st
				_voice.play()
				dur = st.get_length() + 0.2
		if not await _wait(dur, tok):
			return
		_call_sub.text = ""
		if not await _wait(randf_range(0.8, 1.5), tok):
			return
	_end_call(true)


func _end_call(by_contact: bool) -> void:
	if not _call_active:
		return
	_call_active = false
	_talking = false
	_call_token += 1
	_ring.stop()
	_voice.stop()
	if _fx.stream and not _closing:
		_fx.play()
	_call_status.text = "المكالمة انتهت"
	_call_sub.text = ""
	call_ended.emit()
	if by_contact:
		await get_tree().create_timer(1.0).timeout
		if not _call_active and _page == "call":
			_nav_back()


# ---------------------------------------------------------------- live labels
func _process(delta: float) -> void:
	if not visible:
		return
	_flat = move_toward(_flat, 1.0 if _page in ["youtube", "music", "camera", "gallery"] else 0.0, delta * 4.0)
	var f := smoothstep(0.0, 1.0, _flat)
	var sway := sin(Time.get_ticks_msec() * 0.0017) * 0.8
	_phone.rotation_degrees = Vector3(tilt_deg.x + sway, tilt_deg.y, 0.0) * (1.0 - f)
	_ov_cam.position.z = CAM_DIST * yt_zoom * 1.04 / lerpf(1.0, yt_zoom, f)
	_apply_pos()
	_update_native_web()
	var t := Time.get_datetime_dict_from_system()
	var hm := "%02d:%02d" % [t["hour"], t["minute"]]
	_status_time.text = hm
	var hub: HubS = HubS.inst
	var pl: bool = hub != null and is_instance_valid(hub) and hub.playing
	_status_note.visible = pl
	if _page == "home":
		_home_np.text = hub.title if pl else ""
	if _page == "home":
		_home_time.text = hm
		_home_date.text = "%s %d/%d" % [DAYS[t["weekday"]], t["day"], t["month"]]
	elif _page == "clock":
		_clock_big.text = "%02d:%02d:%02d" % [t["hour"], t["minute"], t["second"]]
		_clock_date.text = "%s %d/%d/%d" % [DAYS[t["weekday"]], t["day"], t["month"], t["year"]]
	if _call_active and _talking:
		_call_time += delta
		_call_status.text = "متصل  %02d:%02d" % [floori(_call_time / 60.0), int(_call_time) % 60]
