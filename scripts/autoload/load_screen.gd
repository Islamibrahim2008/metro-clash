extends CanvasLayer
## LoadScreen (autoload name: LoadScreen - keep it FIRST in [autoload]). Visual only, local on every peer.
## Covers the screen from the very first frame and on every scene change, while the 3D scene keeps
## rendering underneath so shaders / pipelines compile hidden. Reveals only when:
##   scene built -> SceneGfx finished its setup -> Gfx + SmartCull queues drained -> frame times stable.
## Safety timeout: reveals after MAX_WAIT no matter what. Opt out for a scene: root.set_meta("no_loadscreen", true)

const STABLE_FRAMES := 24       # consecutive smooth frames required (shader-compile hitches are > 100 ms)
const SMOOTH_DELTA := 0.1
const MAX_WAIT := 14.0
const MIN_SHOW := 0.9
const FADE_TIME := 0.4
const BAR_W := 560.0
const GOLD := Color(1.0, 0.78, 0.32)

var _root: Control
var _bar_bg: ColorRect
var _bar_fill: ColorRect
var _pct: Label
var _msg: Label
var _active: bool = false
var _scene_seen: Node = null
var _scene_done: Node = null
var _scene_frames: int = 0
var _stable: int = 0
var _t: float = 0.0
var _target: float = 0.0
var _prog: float = 0.0
var _dyn_prev: bool = true


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -50
	_build_ui()
	_begin()


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color(0.025, 0.027, 0.04)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	box.add_child(_label("LAST STOP", 64, GOLD))
	box.add_child(_label("آخر محطة", 36, Color(0.92, 0.9, 0.85)))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 46)
	box.add_child(gap)
	_bar_bg = ColorRect.new()
	_bar_bg.color = Color(1, 1, 1, 0.1)
	_bar_bg.custom_minimum_size = Vector2(BAR_W, 10)
	box.add_child(_bar_bg)
	_bar_fill = ColorRect.new()
	_bar_fill.color = GOLD
	_bar_fill.size = Vector2(0, 10)
	_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_bg.add_child(_bar_fill)
	_pct = _label("0%", 22, Color(1, 1, 1, 0.85))
	box.add_child(_pct)
	_msg = _label("تحميل المشهد…", 20, Color(1, 1, 1, 0.55))
	box.add_child(_msg)


func _label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _begin() -> void:
	_active = true
	_scene_seen = null
	_scene_frames = 0
	_stable = 0
	_t = 0.0
	_target = 0.0
	_prog = 0.0
	_root.visible = true
	_root.modulate.a = 1.0
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	var sc := get_node_or_null("/root/SmartCull")
	if sc != null:
		_dyn_prev = bool(sc.get("dynamic_res"))
		sc.set("dynamic_res", false)   # loading frames must not drag the resolution down
	_draw_progress("تحميل المشهد…")


func _process(delta: float) -> void:
	var cs := get_tree().current_scene
	if not _active:
		if cs != _scene_done and not (cs != null and cs.has_meta("no_loadscreen")):
			_begin()
		return
	_t += delta
	if cs == null:
		_scene_seen = null
		_scene_frames = 0
		_stable = 0
		_draw_progress("تحميل المشهد…")
		return
	if cs != _scene_seen:
		_scene_seen = cs
		_scene_frames = 0
		_stable = 0
	_scene_frames += 1
	var p := 0.05
	var text := "تحميل المشهد…"
	if _scene_frames >= 3:
		p = 0.15
		text = "تجهيز الإضاءة والشادرز…"
		var gfx_ready := _scene_gfx_ready(cs)
		if not gfx_ready:
			p += 0.4 * minf(_t / 2.5, 0.95)
		else:
			p = 0.55
			if _pending() > 0:
				p = 0.6
				text = "تجهيز المؤثرات…"
			else:
				text = "تثبيت الأداء…"
				_stable = _stable + 1 if delta < SMOOTH_DELTA else 0
				p = 0.7 + 0.3 * minf(float(_stable) / float(STABLE_FRAMES), 1.0)
	_target = maxf(_target, p)
	var done := _stable >= STABLE_FRAMES and _t >= MIN_SHOW
	if done or _t >= MAX_WAIT:
		_target = 1.0
	_prog = move_toward(_prog, _target, delta * (0.9 if _target < 1.0 else 2.5))
	_draw_progress(text)
	if _target >= 1.0 and _prog >= 0.995:
		_finish(cs)


func _scene_gfx_ready(cs: Node) -> bool:
	var sg := get_node_or_null("/root/SceneGfx")
	if sg == null or not bool(sg.get("enabled")):
		return true
	return sg.get("_scene") == cs and not bool(sg.get("_busy"))


func _pending() -> int:
	var n := 0
	for a in ["Gfx", "SmartCull"]:
		var node := get_node_or_null("/root/" + a)
		if node != null:
			var q: Variant = node.get("_queue")
			if q is Array:
				n += (q as Array).size()
	return n


func _draw_progress(text: String) -> void:
	_bar_fill.size.x = BAR_W * clampf(_prog, 0.0, 1.0)
	_pct.text = "%d%%" % int(round(_prog * 100.0))
	_msg.text = text


func _finish(cs: Node) -> void:
	_active = false
	_scene_done = cs
	_msg.text = "جاهز"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sc := get_node_or_null("/root/SmartCull")
	if sc != null:
		sc.set("dynamic_res", _dyn_prev)
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, FADE_TIME)
	tw.tween_callback(func() -> void:
		if not _active:
			_root.visible = false)
