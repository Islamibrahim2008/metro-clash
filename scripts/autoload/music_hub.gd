class_name MusicHub
extends Node
## Persistent Freefy (https://freefy.app) player. Owns ONE native WebView that survives phone close / scene reload.
## When the phone UI isn't showing it, the WebView is parked just outside the window (still "visible" so audio keeps playing).
## Self-registering: PhoneMusic calls MusicHub.get_or_create(). Optional: add as autoload "MusicHub" (same effect).

const HOME_URL := "https://freefy.app/"
const MOBILE_UA := "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36"

static var inst: MusicHub = null

var playing: bool = false
var title: String = ""
var css_zoom: float = 0.6
var layout_w: float = 340.0  ## CSS px Freefy lays out at; zoom = web rect width / layout_w

var _wv: Control = null
var _host: Control = null
var _rect: Rect2 = Rect2(0, 0, 200, 400)
var _shown: bool = false
var _t: float = 0.0


static func get_or_create(tree: SceneTree) -> MusicHub:
	if inst != null and is_instance_valid(inst):
		return inst
	var h := MusicHub.new()
	h.name = "MusicHub"
	inst = h
	tree.root.add_child.call_deferred(h)
	return h


func _enter_tree() -> void:
	inst = self
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 1
	add_child(cl)
	_host = Control.new()
	_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(_host)


func available() -> bool:
	return ClassDB.class_exists("WebView")


func ensure_started() -> void:
	if _wv != null and is_instance_valid(_wv):
		return
	if not available():
		OS.shell_open(HOME_URL)
		return
	if _host == null:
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
	_host.add_child(w)
	_wv = w
	if w.has_signal("ipc_message"):
		w.connect("ipc_message", _on_ipc)
	_t = 99.0
	_apply()


func is_started() -> bool:
	return _wv != null and is_instance_valid(_wv)


func set_rect(r: Rect2) -> void:
	_rect = r
	var z := clampf(r.size.x / layout_w, 0.3, 1.0)
	if absf(z - css_zoom) > 0.01:
		css_zoom = z
		_t = 99.0
	_apply()


func set_shown(v: bool) -> void:
	if v == _shown:
		return
	_shown = v
	_apply()


func _apply() -> void:
	if not is_started():
		return
	var r := _rect
	if not _shown:
		var vs := get_viewport().get_visible_rect().size
		r = Rect2(Vector2(vs.x + 200.0, 0.0), Vector2(360.0, 640.0))  # parked outside the window, keeps playing
	if _wv.position != r.position:
		_wv.position = r.position
	if _wv.size != r.size:
		_wv.size = r.size
	_wv.visible = true


func _process(delta: float) -> void:
	if not is_started():
		return
	_t += delta
	if _t < 1.2:
		return
	_t = 0.0
	var z := "%.2f" % css_zoom
	js("(function(){var z='" + z + "';if(document.documentElement&&document.documentElement.style.zoom!==z){document.documentElement.style.zoom=z;}"
		+ "if(!window.__fp&&window.ipc){window.__fp=1;setInterval(function(){try{var m=document.querySelector('audio,video');var t='';var s=navigator.mediaSession&&navigator.mediaSession.metadata;"
		+ "if(s){t=[s.title,s.artist].filter(Boolean).join(' - ');}window.ipc.postMessage(JSON.stringify({p:!!(m&&!m.paused&&!m.ended),t:t}));}catch(e){}},1500);}})();")


func _on_ipc(msg: String) -> void:
	var d: Variant = JSON.parse_string(msg)
	if d is Dictionary:
		playing = bool(d.get("p", false))
		title = str(d.get("t", ""))


func js(code: String) -> void:
	if is_started() and _wv.has_method("eval"):
		_wv.call("eval", code)


# ---- transport (best effort: works when Freefy uses an <audio>/<video> element)
func toggle() -> void:
	js("var m=document.querySelector('audio,video');if(m){if(m.paused){m.play();}else{m.pause();}}")


func next_track() -> void:
	js("var b=document.querySelector('[aria-label*=\"next\" i],[title*=\"next\" i],[data-testid*=\"next\" i]');if(b){b.click();}else{var m=document.querySelector('audio,video');if(m&&isFinite(m.duration)){m.currentTime=m.duration;}}")


func prev_track() -> void:
	js("var m=document.querySelector('audio,video');if(m&&m.currentTime>4){m.currentTime=0;}else{var b=document.querySelector('[aria-label*=\"prev\" i],[title*=\"prev\" i],[data-testid*=\"prev\" i]');if(b){b.click();}else if(m){m.currentTime=0;}}")


func back() -> void:
	js("history.back()")


func reload() -> void:
	js("location.reload()")
