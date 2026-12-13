extends Node
## Post-processing controller (autoload name: PostFX). Visual only, local on every peer.
## - adopts the existing ps1_post.gdshader ColorRect(s) (metro "PS1Post" etc.); creates one if none exists
## - quality tier per GPU (integrated GPU = "low"), AA setup (MSAA by tier, viewport FXAA off: the shader does FXAA)
## - environment grading: surface <-> underground blend (maasra_level.gd) + named grades + damage pulse
## Retro look (pixel_height / color_levels) stays whatever the post material already has, unless you call retro().

const POST_SHADER := "res://shaders/ps1_post.gdshader"

var quality_override: String = ""   # "low" | "high" | "" = auto

const QUALITY := {
	"low": {"bloom_taps": 3, "chroma": 0.0, "grain": 0.009, "sharpen": 0.2, "msaa": Viewport.MSAA_2X},
	"high": {"bloom_taps": 4, "chroma": 0.0007, "grain": 0.012, "sharpen": 0.25, "msaa": Viewport.MSAA_4X},
}

# Environment grades. Edit freely. Keys are shader uniforms.
const PRESETS := {
	"surface": {  # night Cairo: sodium-orange city haze, cool shadows
		"exposure": 1.0, "saturation": 1.12, "contrast": 1.08, "vibrance": 0.1, "highlight_soft": 0.35,
		"vignette": 0.3, "tint": Color(1.02, 0.99, 0.97), "shadow_tone": Color(0.82, 0.9, 1.1),
		"mid_tone": Color(1.0, 0.98, 0.95), "light_tone": Color(1.12, 1.0, 0.8), "grade_amount": 0.55,
		"black_lift": Color(0.008, 0.007, 0.016), "bloom_strength": 0.38, "bloom_threshold": 0.6,
		"bloom_tint": Color(1.0, 0.82, 0.6),
	},
	"day": {  # نهار: تدرج محايد، بلوم أقل، ظلال أنضف
		"exposure": 0.95, "saturation": 1.06, "contrast": 1.05, "vibrance": 0.06, "highlight_soft": 0.4,
		"vignette": 0.2, "tint": Color(1.0, 1.0, 0.99), "shadow_tone": Color(0.9, 0.95, 1.06),
		"mid_tone": Color(1.0, 1.0, 1.0), "light_tone": Color(1.06, 1.01, 0.92), "grade_amount": 0.4,
		"black_lift": Color(0.012, 0.012, 0.018), "bloom_strength": 0.26, "bloom_threshold": 0.75,
		"bloom_tint": Color(1.0, 0.95, 0.85),
	},
	"underground": {  # metro: cold fluorescent, slightly desaturated, tighter vignette
		"exposure": 1.25, "saturation": 1.08, "contrast": 1.03, "vibrance": 0.0, "highlight_soft": 0.4,
		"vignette": 0.2, "tint": Color(0.98, 1.0, 1.01), "shadow_tone": Color(0.8, 0.92, 1.0),
		"mid_tone": Color(0.97, 1.0, 1.0), "light_tone": Color(1.04, 1.06, 0.92), "grade_amount": 0.6,
		"black_lift": Color(0.022, 0.028, 0.038), "bloom_strength": 0.32, "bloom_threshold": 0.62,
		"bloom_tint": Color(0.85, 0.95, 1.0),
	},
	"tunnel": {  # suggestion: train tunnels / chase, cold + dark
		"exposure": 0.92, "saturation": 0.85, "contrast": 1.15, "vibrance": 0.0, "highlight_soft": 0.45,
		"vignette": 0.42, "tint": Color(0.97, 0.99, 1.02), "shadow_tone": Color(0.75, 0.82, 0.95),
		"mid_tone": Color(0.95, 0.97, 1.0), "light_tone": Color(1.0, 0.92, 0.8), "grade_amount": 0.7,
		"black_lift": Color(0.006, 0.008, 0.014), "bloom_strength": 0.3, "bloom_threshold": 0.62,
		"bloom_tint": Color(0.9, 0.92, 1.0),
	},
	"danger": {  # suggestion: boss / low health
		"exposure": 1.0, "saturation": 1.15, "contrast": 1.14, "vibrance": 0.0, "highlight_soft": 0.35,
		"vignette": 0.45, "tint": Color(1.03, 0.97, 0.97), "shadow_tone": Color(1.1, 0.8, 0.8),
		"mid_tone": Color(1.04, 0.96, 0.95), "light_tone": Color(1.15, 0.95, 0.9), "grade_amount": 0.7,
		"black_lift": Color(0.016, 0.006, 0.006), "bloom_strength": 0.4, "bloom_threshold": 0.58,
		"bloom_tint": Color(1.0, 0.7, 0.55),
	},
}

var day_k: float = 0.0   # 0 = ليل، 1 = نهار (DayNightCycle)
var _q: Dictionary
var _mats: Array[ShaderMaterial] = []
var _primary: Node = null
var _base_t: float = 0.0
var _ov_name: String = ""
var _ov_w: float = 0.0
var _tw: Tween
var _pulse_tw: Tween
var _opt := {"grain": true, "dither": true, "bloom": true, "sharpen": true, "fxaa": true, "motion_blur": true}
var motion_blur_strength: float = 0.6
var _prev_cam: Transform3D
var _was_off: bool = false


func _ready() -> void:
	var q := quality_override
	if q == "":
		q = "low" if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU else "high"
	_q = QUALITY[q]
	get_tree().node_added.connect(_on_node_added)
	for n in get_tree().root.find_children("*", "ColorRect", true, false):
		_adopt(n)
	await get_tree().process_frame
	await get_tree().process_frame
	if _mats.is_empty():
		_create_layer()
	apply_globals()
	_refresh()


## Viewport AA for this project (the post shader does FXAA). Re-run after a scene that changed it.
func apply_globals() -> void:
	var vp := get_viewport()
	vp.msaa_3d = _q["msaa"]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED


func _set_layer_visible(v: bool) -> void:
	if _primary == null or not is_instance_valid(_primary):
		return
	var cl := _primary.get_parent()
	if cl is CanvasLayer:
		(cl as CanvasLayer).visible = v
	else:
		(_primary as CanvasItem).visible = v


# camera motion blur done in the post shader (no depth texture, safe on weak drivers)
func _process(delta: float) -> void:
	if get_tree().root.has_meta("gfx_off"):   # drive scene has its own post shader
		_set_layer_visible(false)
		_was_off = true
		return
	if _was_off:
		_was_off = false
		_set_layer_visible(true)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var now := cam.global_transform
	var basis := now.basis.orthonormalized()
	var old_fwd: Vector3 = basis.inverse() * -_prev_cam.basis.z.normalized()   # previous forward, camera space
	var move: Vector3 = basis.inverse() * (now.origin - _prev_cam.origin)
	_prev_cam = now
	var vel := Vector2.ZERO
	var zoom := 0.0
	var cut := move.length() > 2.0 or old_fwd.z > -0.9
	if _opt["motion_blur"] and not cut:
		var k := motion_blur_strength * clampf((1.0 / 60.0) / maxf(delta, 0.001), 0.25, 2.0)
		var f := 0.5 / tan(deg_to_rad(cam.fov) * 0.5)
		vel = (Vector2(old_fwd.x, -old_fwd.y) * f + Vector2(move.x, -move.y) * 0.05) * k
		vel = vel.limit_length(0.035)
		zoom = clampf(-move.z * 0.25 * k, -0.04, 0.04)
	for m in _mats:
		m.set_shader_parameter("motion_vec", vel)
		m.set_shader_parameter("motion_zoom", zoom)


func _on_node_added(n: Node) -> void:
	if n is ColorRect:
		_adopt.call_deferred(n)


func _adopt(n: Node) -> void:
	if not is_instance_valid(n) or not (n is ColorRect):
		return
	var m := (n as ColorRect).material as ShaderMaterial
	if m == null or m.shader == null or not m.shader.resource_path.ends_with("ps1_post.gdshader"):
		return
	if _mats.has(m):
		return
	if _primary != null and is_instance_valid(_primary):
		# a second post layer would double-apply the effect: hide it
		var cl := n.get_parent()
		if cl is CanvasLayer:
			(cl as CanvasLayer).visible = false
		else:
			(n as CanvasItem).visible = false
		return
	_primary = n
	_mats.append(m)
	_refresh()


func _create_layer() -> void:
	var layer := CanvasLayer.new()
	layer.name = "PostFXLayer"
	layer.layer = 10   # HUD must stay above 10
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load(POST_SHADER) as Shader
	rect.material = m
	layer.add_child(rect)
	add_child(layer)
	_primary = rect
	_mats.append(m)


# ---------------------------------------------------------------- grading

func _mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var o := {}
	for k in a:
		var x = a[k]
		var y = b.get(k, x)
		o[k] = (x as Color).lerp(y, t) if x is Color else lerpf(x, y, t)
	return o


func _refresh() -> void:
	if _mats.is_empty():
		return
	var p := PRESETS["surface"] as Dictionary
	if day_k > 0.001:
		p = _mix(p, PRESETS["day"], day_k)
	p = _mix(p, PRESETS["underground"], _base_t)
	if _ov_name != "" and _ov_w > 0.0:
		p = _mix(p, PRESETS[_ov_name], _ov_w)
	p["bloom_strength"] = p["bloom_strength"] if _opt["bloom"] else 0.0
	p["grain"] = _q["grain"] if _opt["grain"] else 0.0
	p["dither_strength"] = 0.8 if _opt["dither"] else 0.0
	p["sharpen"] = _q["sharpen"] if _opt["sharpen"] else 0.0
	p["fxaa_strength"] = 1.0 if _opt["fxaa"] else 0.0
	p["chroma_aberration"] = _q["chroma"]
	p["bloom_taps"] = _q["bloom_taps"]
	for m in _mats:
		for k in p:
			m.set_shader_parameter(k, p[k])


func set_day_amount(k: float) -> void:
	k = clampf(k, 0.0, 1.0)
	if absf(k - day_k) > 0.004:
		day_k = k
		_refresh()


## 0 = surface grade, 1 = underground grade. Called from maasra_level.gd _blend().
func blend_grade(t: float) -> void:
	_base_t = clampf(t, 0.0, 1.0)
	_refresh()


## Fade to a named grade ("tunnel", "danger", ...). clear_grade() goes back to the environment grade.
func set_grade(grade_name: String, time: float = 1.0) -> void:
	if not PRESETS.has(grade_name):
		return
	_ov_name = grade_name
	_fade_override(1.0, time)


func clear_grade(time: float = 1.0) -> void:
	_fade_override(0.0, time)


func _fade_override(target: float, time: float) -> void:
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_method(func(w: float) -> void:
		_ov_w = w
		_refresh(), _ov_w, target, maxf(time, 0.01))


## Screen flash (edges first). e.g. PostFX.pulse(Color(0.8, 0.05, 0.05), 0.5, 0.3) when the player is hit.
func pulse(color: Color = Color(0.8, 0.05, 0.05), amount: float = 0.5, time: float = 0.3) -> void:
	if _pulse_tw:
		_pulse_tw.kill()
	for m in _mats:
		m.set_shader_parameter("flash_color", color)
	_pulse_tw = create_tween()
	_pulse_tw.tween_method(func(a: float) -> void:
		for m in _mats:
			m.set_shader_parameter("flash_amount", a), clampf(amount, 0.0, 1.0), 0.0, maxf(time, 0.01))


# ---------------------------------------------------------------- options

## opt: "grain" | "dither" | "bloom" | "sharpen" | "fxaa"
func set_option(opt: String, on: bool) -> void:
	if _opt.has(opt):
		_opt[opt] = on
		_refresh()


## Retro pixelation + colour quantization. retro(0, 0) = clean modern image.
func retro(pixel_height: float, levels: float) -> void:
	for m in _mats:
		m.set_shader_parameter("pixel_height", pixel_height)
		m.set_shader_parameter("color_levels", levels)
