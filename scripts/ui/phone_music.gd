class_name PhoneMusic
extends Control
## Music app page = Freefy inside the phone screen. The WebView lives in MusicHub so music keeps playing when the phone closes.

var _k: float = 1.0
var _web_area: Panel
var _msg: Label
const HubS := preload("res://scripts/autoload/music_hub.gd")

var _hub: HubS


func setup(sz: Vector2, k: float) -> void:
	_k = k
	size = sz
	var bot_h := int(46.0 * k)
	var gap := 6.0 * k
	var rad := 11.0 * k
	_hub = HubS.get_or_create(get_tree())
	var wa := Panel.new()
	wa.position = Vector2.ZERO
	wa.size = Vector2(sz.x, sz.y - bot_h - gap)
	wa.clip_contents = true
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("121212")
	sb.set_corner_radius_all(int(8.0 * k))
	wa.add_theme_stylebox_override("panel", sb)
	_web_area = wa
	add_child(wa)
	_msg = Label.new()
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.size = Vector2(sz.x - 20.0, 120.0 * k)
	_msg.position = Vector2(10.0, 60.0 * k)
	_msg.add_theme_font_size_override("font_size", int(14.0 * k))
	_msg.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	_msg.text = "جاري تحميل Freefy... (محتاج إنترنت)"
	_web_area.add_child(_msg)
	var kinds: Array[String] = ["ctl_back", "ctl_rew", "ctl_play", "ctl_fwd", "ctl_reload"]
	var actions: Array[Callable] = [
		func() -> void: _hub.back(),
		func() -> void: _hub.prev_track(),
		func() -> void: _hub.toggle(),
		func() -> void: _hub.next_track(),
		func() -> void: _hub.reload(),
	]
	var bw := (sz.x - gap * 4.0) / 5.0
	for i in 5:
		var b := PhoneIcon.new(kinds[i], Color(1, 1, 1, 0.12), rad)
		b.position = Vector2(float(i) * (bw + gap), sz.y - bot_h)
		b.size = Vector2(bw, bot_h)
		b.pressed.connect(actions[i])
		add_child(b)


func open_app() -> void:
	if not _hub.available():
		_msg.text = "إضافة WebView (godot_wry) مش متسطبة. Freefy اتفتح في المتصفح."
	_hub.ensure_started()


func web_rect_in_ui(origin: Vector2) -> Rect2:
	return Rect2(origin + _web_area.position, _web_area.size)


func set_native_rect(r: Rect2) -> void:
	_hub.set_rect(r)


func set_native_visible(v: bool) -> void:
	_hub.set_shown(v)
