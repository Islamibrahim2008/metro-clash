extends Control

var kmh := 0.0
var rpm := 0.0
var gear_txt := "N"
var clock_txt := ""
var odo_km := 0.0
var cruise_txt := ""
var cam_txt := ""
var trans_txt := "AUTO"
var assists_txt := ""
var place_txt := ""
var abs_on := true
var tcs_on := true
var abs_active := false
var tcs_active := false
var fps := 0
var help_t := 25.0

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(d: float) -> void:
	help_t = maxf(0.0, help_t - d)
	queue_redraw()

func _txt(f: Font, pos: Vector2, s: String, w: float, size: int, col: Color, al: int = HORIZONTAL_ALIGNMENT_CENTER) -> void:
	draw_string(f, pos + Vector2(2, 2), s, al, w, size, Color(0, 0, 0, col.a * 0.6))
	draw_string(f, pos, s, al, w, size, col)

func _aid(f: Font, pos: Vector2, label: String, enabled: bool, active: bool) -> void:
	var col := Color(1, 1, 1, 0.12)
	if active:
		col = Color(1.0, 0.6, 0.1, 1.0)
	elif enabled:
		col = Color(0.5, 1.0, 0.6, 0.55)
	_txt(f, pos, label, 50.0, 14, col)

func _draw() -> void:
	var f := ThemeDB.fallback_font
	var vp := get_viewport_rect().size
	var c := Vector2(vp.x - 170.0, vp.y - 160.0)
	var r := 115.0
	draw_circle(c, r + 14.0, Color(0, 0, 0, 0.38))
	var a0 := deg_to_rad(135.0)
	var span := deg_to_rad(270.0)
	draw_arc(c, r, a0, a0 + span, 96, Color(1, 1, 1, 0.15), 7.0, true)
	var fr := clampf(kmh / 240.0, 0.0, 1.0)
	var col := Color(0.35, 0.85, 1.0).lerp(Color(1.0, 0.35, 0.2), clampf((fr - 0.5) * 2.0, 0.0, 1.0))
	if fr > 0.004:
		draw_arc(c, r, a0, a0 + span * fr, 96, col, 7.0, true)
	var rf := clampf(rpm / 7000.0, 0.0, 1.0)
	draw_arc(c, r - 16.0, a0, a0 + span, 96, Color(1, 1, 1, 0.08), 3.0, true)
	if rf > 0.004:
		draw_arc(c, r - 16.0, a0, a0 + span * rf, 96, Color(1.0, 0.8, 0.3, 0.9), 3.0, true)
	for k in range(0, 13):
		var ang := a0 + span * float(k) / 12.0
		var dir := Vector2(cos(ang), sin(ang))
		draw_line(c + dir * (r - 30.0), c + dir * (r - 24.0), Color(1, 1, 1, 0.5), 2.0)
		if k % 2 == 0:
			_txt(f, c + dir * (r - 46.0) + Vector2(-14, 5), str(k * 20), 28.0, 12, Color(1, 1, 1, 0.55))
	_txt(f, c + Vector2(-60, 16), str(int(kmh)), 120.0, 54, Color.WHITE)
	_txt(f, c + Vector2(-60, 38), "km/h", 120.0, 14, Color(1, 1, 1, 0.6))
	_txt(f, c + Vector2(-60, 78), gear_txt, 120.0, 30, Color(1.0, 0.85, 0.4))
	_txt(f, c + Vector2(-60, 96), trans_txt, 120.0, 12, Color(1, 1, 1, 0.5))
	_aid(f, c + Vector2(-100, 62), "ABS", abs_on, abs_active)
	_aid(f, c + Vector2(50, 62), "TCS", tcs_on, tcs_active)
	_txt(f, Vector2(vp.x - 220.0, 42.0), clock_txt, 190.0, 28, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_RIGHT)
	_txt(f, Vector2(vp.x - 220.0, 66.0), "%d fps" % fps, 190.0, 16, Color(0.55, 1.0, 0.65, 0.85), HORIZONTAL_ALIGNMENT_RIGHT)
	_txt(f, Vector2(24.0, 38.0), "%.1f km" % odo_km, 300.0, 26, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_LEFT)
	_txt(f, Vector2(24.0, 64.0), cam_txt, 500.0, 14, Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_LEFT)
	_txt(f, Vector2(24.0, 84.0), assists_txt, 600.0, 13, Color(1, 1, 1, 0.45), HORIZONTAL_ALIGNMENT_LEFT)
	_txt(f, Vector2(24.0, 104.0), place_txt, 600.0, 14, Color(1.0, 0.85, 0.5, 0.8), HORIZONTAL_ALIGNMENT_LEFT)
	if cruise_txt != "":
		_txt(f, Vector2(24.0, 130.0), cruise_txt, 300.0, 18, Color(0.4, 1.0, 0.6), HORIZONTAL_ALIGNMENT_LEFT)
	if help_t > 0.0:
		var a := clampf(help_t / 3.0, 0.0, 1.0)
		var lines := [
			"N  weather    B  jump to next area    O  graphics quality",
			"W / S  gas / brake-reverse    A / D  steer    Space  handbrake (drift)    Q  cruise",
			"M  auto/manual gearbox    Shift / E  shift up    Ctrl / Z  shift down",
			"G  assists preset    1 ABS    2 TCS    3 steering assist    4 brake assist",
			"C  camera    L  lights    R  reset    T  +1 hour    V  traffic    F  flip model    Esc  quit",
		]
		for k in range(lines.size()):
			_txt(f, Vector2(24.0, vp.y - 138.0 + k * 24.0), lines[k], 1000.0, 16, Color(1, 1, 1, 0.85 * a), HORIZONTAL_ALIGNMENT_LEFT)
