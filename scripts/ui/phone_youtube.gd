class_name PhoneYouTube
extends Control
## YouTube app: native WebView (godot_wry addon) + in-game controls (search/URL, play, seek, back, reload).
## Without the addon it falls back to opening the system browser.

const HOME_URL := "https://m.youtube.com/"
const MOBILE_UA := "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36"

## CSS zoom injected into the page: <1 gives YouTube a wider mobile layout viewport. Tune 0.7..1.0.
var css_zoom: float = 0.6
## Layout width (CSS px) YouTube lays out at. zoom = web rect width / layout_w. Bigger = more content, smaller text.
var layout_w: float = 340.0

var _k: float = 1.0
var _wv: Control = null
var _web_area: Control
var _search: LineEdit
var _msg: Label
var _native_ok: bool = false
var _host: Control = null
var _rect: Rect2 = Rect2(0, 0, 200, 400)
var _zt: float = 0.0


func _glass(c: Color, r: float, mx: float = 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(int(r))
	sb.content_margin_left = mx
	sb.content_margin_right = mx
	return sb


func setup(sz: Vector2, k: float, host: Control = null) -> void:
	_k = k
	_host = host
	size = sz
	var top_h := int(38.0 * k)
	var bot_h := int(46.0 * k)
	var go_w := int(56.0 * k)
	var gap := 6.0 * k
	var rad := 11.0 * k
	_search = LineEdit.new()
	_search.placeholder_text = "ابحث أو الصق لينك"
	_search.position = Vector2.ZERO
	_search.size = Vector2(sz.x - go_w - gap, top_h)
	_search.add_theme_font_size_override("font_size", int(14.0 * k))
	_search.add_theme_color_override("font_color", Color.WHITE)
	_search.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.4))
	_search.add_theme_color_override("caret_color", Color.WHITE)
	_search.add_theme_stylebox_override("normal", _glass(Color(1, 1, 1, 0.10), rad, 12.0 * k))
	_search.add_theme_stylebox_override("focus", _glass(Color(1, 1, 1, 0.18), rad, 12.0 * k))
	_search.text_submitted.connect(_go)
	add_child(_search)
	var go := Button.new()
	go.text = "اذهب"
	go.focus_mode = Control.FOCUS_NONE
	go.position = Vector2(sz.x - go_w, 0.0)
	go.size = Vector2(go_w, top_h)
	go.add_theme_font_size_override("font_size", int(13.0 * k))
	go.add_theme_color_override("font_color", Color.WHITE)
	go.add_theme_stylebox_override("normal", _glass(Color("e5233a"), rad))
	go.add_theme_stylebox_override("hover", _glass(Color("f23a50"), rad))
	go.add_theme_stylebox_override("pressed", _glass(Color("b81a2c"), rad))
	go.pressed.connect(func() -> void: _go(_search.text))
	add_child(go)
	var wa := Panel.new()
	wa.position = Vector2(0.0, top_h + gap)
	wa.size = Vector2(sz.x, sz.y - top_h - bot_h - gap * 2.0)
	wa.clip_contents = true
	wa.add_theme_stylebox_override("panel", _glass(Color.BLACK, 8.0 * k))
	_web_area = wa
	add_child(wa)
	_msg = Label.new()
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.size = Vector2(sz.x - 20.0, 120.0 * k)
	_msg.position = Vector2(10.0, 40.0 * k)
	_msg.add_theme_font_size_override("font_size", int(14.0 * k))
	_msg.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	_msg.text = "جاري التحميل..."
	_web_area.add_child(_msg)
	var kinds: Array[String] = ["ctl_back", "ctl_rew", "ctl_play", "ctl_fwd", "ctl_reload"]
	var actions: Array[Callable] = [
		func() -> void: _js("history.back()"),
		func() -> void: _seek(-10),
		func() -> void: _js("var v=document.querySelector('video');if(v){if(v.paused){v.play();}else{v.pause();}}"),
		func() -> void: _seek(10),
		func() -> void: _js("location.reload()"),
	]
	var bw := (sz.x - gap * 4.0) / 5.0
	for i in 5:
		var b := PhoneIcon.new(kinds[i], Color(1, 1, 1, 0.12), rad)
		b.position = Vector2(float(i) * (bw + gap), sz.y - bot_h)
		b.size = Vector2(bw, bot_h)
		b.pressed.connect(actions[i])
		add_child(b)


func open_app() -> void:
	if _wv != null:
		return
	if not ClassDB.class_exists("WebView"):
		_msg.text = "إضافة WebView (godot_wry) مش متسطبة. أي بحث هيفتح في المتصفح."
		_msg.visible = true
		return
	var w := ClassDB.instantiate("WebView") as Control
	if w == null:
		return
	w.set("full_window_size", false)
	w.set("transparent", false)
	w.set("autoplay", true)
	w.set("devtools", false)
	w.set("user_agent", MOBILE_UA)
	w.set("url", HOME_URL)
	_wv = w
	(_host if _host != null else _web_area).add_child(w)
	w.position = _rect.position
	w.size = _rect.size
	w.visible = _native_ok
	_msg.visible = true


func close_app() -> void:
	if _wv != null and is_instance_valid(_wv):
		_wv.queue_free()
	_wv = null


## Web area in phone-screen (UI viewport) pixels; PhoneUI projects it onto the 3D phone.
func web_rect_in_ui(origin: Vector2) -> Rect2:
	return Rect2(origin + _web_area.position, _web_area.size)


## Native rect in window pixels.
func set_native_rect(r: Rect2) -> void:
	_rect = r
	var z := clampf(r.size.x / layout_w, 0.3, 1.0)
	if absf(z - css_zoom) > 0.01:
		css_zoom = z
		_zt = 99.0
	if _wv != null and (_wv.position != r.position or _wv.size != r.size):
		_wv.position = r.position
		_wv.size = r.size


func _process(delta: float) -> void:
	if _wv == null:
		return
	_zt += delta
	if _zt < 1.2:
		return
	_zt = 0.0
	_js("var z='%s';if(document.documentElement&&document.documentElement.style.zoom!==z){document.documentElement.style.zoom=z;}" % ("%.2f" % css_zoom))


## Native webviews float above Godot UI, so hide them while the phone slides.
func set_native_visible(v: bool) -> void:
	_native_ok = v
	if _wv != null:
		_wv.visible = v


func _js(code: String) -> void:
	if _wv != null and _wv.has_method("eval"):
		_wv.call("eval", code)


func _seek(d: int) -> void:
	_js("var v=document.querySelector('video');if(v){v.currentTime=Math.max(0,v.currentTime+(%d));}" % d)


func _go(text: String) -> void:
	if _search != null:
		_search.release_focus()
	var t := text.strip_edges()
	if t == "":
		return
	var url: String
	if t.begins_with("http"):
		url = t
	elif t.contains("youtu") and not t.contains(" "):
		url = "https://" + t
	else:
		url = "https://m.youtube.com/results?search_query=" + t.uri_encode()
	if _wv == null:
		if not ClassDB.class_exists("WebView"):
			OS.shell_open(url)
			return
		open_app()
	if _wv == null:
		return
	if _wv.has_method("load_url"):
		_wv.call_deferred("call", "load_url", url)
	else:
		_wv.set("url", url)
