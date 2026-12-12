class_name PhoneIcon
extends Control
## Vector icon / button drawn in code (no image assets). kind: app glyph, nav_* or ctl_* (media controls).
signal pressed
var kind: String = ""
var col: Color = Color.WHITE
var radius: float = 16.0
var _down: bool = false

func _init(k: String = "", c: Color = Color.WHITE, r: float = 16.0) -> void:
	kind = k
	col = c
	radius = r
	mouse_filter = Control.MOUSE_FILTER_STOP

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_down = true
		else:
			if _down and Rect2(Vector2.ZERO, size).has_point((e as InputEventMouseButton).position):
				pressed.emit()
			_down = false
		queue_redraw()

func _draw() -> void:
	var s := minf(size.x, size.y)
	var u := s / 64.0
	var c := size * 0.5
	var sc := 0.92 if _down else 1.0
	draw_set_transform(c * (1.0 - sc), 0.0, Vector2(sc, sc))
	if col.a > 0.0:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(int(radius))
		sb.shadow_color = Color(0, 0, 0, 0.4)
		sb.shadow_size = int(s * 0.09)
		sb.shadow_offset = Vector2(0, s * 0.05)
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
		var gl := StyleBoxFlat.new()
		gl.bg_color = Color(1, 1, 1, 0.13)
		gl.corner_radius_top_left = int(radius)
		gl.corner_radius_top_right = int(radius)
		draw_style_box(gl, Rect2(Vector2.ZERO, Vector2(size.x, size.y * 0.5)))
	var w := Color.WHITE
	match kind:
		"youtube":
			var rr := StyleBoxFlat.new()
			rr.bg_color = Color("ff1f2e")
			rr.set_corner_radius_all(int(9.0 * u))
			draw_style_box(rr, Rect2(c + Vector2(-23, -16) * u, Vector2(46, 32) * u))
			draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -9) * u, c + Vector2(-6, 9) * u, c + Vector2(10, 0) * u]), w)
		"phone":
			var pts := PackedVector2Array()
			for i in 17:
				var a := lerpf(PI * 1.12, PI * 1.88, float(i) / 16.0)
				pts.append(c + (Vector2(cos(a), sin(a)) * 19.0 * u + Vector2(0, 4) * u).rotated(-0.75))
			draw_polyline(pts.duplicate(), w, 9.0 * u, true)
			for p in [pts[0], pts[16]]:
				draw_circle(p, 6.5 * u, w)
		"contacts":
			draw_circle(c + Vector2(0, -9) * u, 9.5 * u, w)
			var body := PackedVector2Array()
			for i in 13:
				var a := lerpf(PI, TAU, float(i) / 12.0)
				body.append(c + Vector2(0, 24) * u + Vector2(cos(a) * 20.0, sin(a) * 19.0) * u)
			draw_colored_polygon(body, w)
		"clock":
			draw_arc(c, 21.0 * u, 0.0, TAU, 40, w, 4.0 * u, true)
			draw_line(c, c + Vector2(0, -14) * u, w, 4.0 * u, true)
			draw_line(c, c + Vector2(10, 6) * u, w, 4.0 * u, true)
			draw_circle(c, 3.0 * u, w)
		"settings":
			for i in 8:
				var d := Vector2.from_angle(float(i) * TAU / 8.0)
				draw_line(c + d * 14.0 * u, c + d * 23.0 * u, w, 8.0 * u, true)
			draw_circle(c, 17.0 * u, w)
			draw_circle(c, 7.0 * u, col)
		"music":
			draw_circle(c + Vector2(-8, 15) * u, 8.0 * u, w)
			draw_line(c + Vector2(-1, 15) * u, c + Vector2(-1, -18) * u, w, 5.0 * u, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-3, -20) * u, c + Vector2(17, -10) * u, c + Vector2(17, -1) * u, c + Vector2(-3, -10) * u]), w)
		"ctl_back":
			draw_polyline(PackedVector2Array([c + Vector2(6, -13) * u, c + Vector2(-7, 0) * u, c + Vector2(6, 13) * u]), w, 4.5 * u, true)
		"ctl_rew":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-1, -11) * u, c + Vector2(-1, 11) * u, c + Vector2(-15, 0) * u]), w)
			draw_colored_polygon(PackedVector2Array([c + Vector2(14, -11) * u, c + Vector2(14, 11) * u, c + Vector2(0, 0) * u]), w)
		"ctl_fwd":
			draw_colored_polygon(PackedVector2Array([c + Vector2(1, -11) * u, c + Vector2(1, 11) * u, c + Vector2(15, 0) * u]), w)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-14, -11) * u, c + Vector2(-14, 11) * u, c + Vector2(0, 0) * u]), w)
		"ctl_play":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-8, -14) * u, c + Vector2(-8, 14) * u, c + Vector2(14, 0) * u]), w)
		"ctl_reload":
			draw_arc(c, 12.0 * u, 0.5, TAU - 0.9, 28, w, 4.0 * u, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(12, -13) * u, c + Vector2(12, 1) * u, c + Vector2(0, -6) * u]), w)
		"camera":
			draw_rect(Rect2(c + Vector2(-9, -19) * u, Vector2(18, 8) * u), w)
			draw_rect(Rect2(c + Vector2(-23, -13) * u, Vector2(46, 31) * u), w)
			draw_circle(c + Vector2(0, 3) * u, 11.0 * u, col)
			draw_circle(c + Vector2(0, 3) * u, 6.0 * u, w)
		"ctl_shutter":
			draw_arc(c, 28.0 * u, 0.0, TAU, 48, w, 4.0 * u, true)
			draw_circle(c, 22.0 * u, w)
		"gallery":
			draw_rect(Rect2(c + Vector2(-22, -19) * u, Vector2(44, 38) * u), w, false, 4.0 * u)
			draw_circle(c + Vector2(-9, -7) * u, 5.0 * u, w)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-19, 16) * u, c + Vector2(-6, 1) * u, c + Vector2(2, 9) * u, c + Vector2(9, -1) * u, c + Vector2(19, 16) * u]), w)
		"ctl_next":
			draw_polyline(PackedVector2Array([c + Vector2(-6, -13) * u, c + Vector2(7, 0) * u, c + Vector2(-6, 13) * u]), w, 4.5 * u, true)
		"ctl_grid":
			for gx in 2:
				for gy in 2:
					draw_rect(Rect2(c + Vector2(-13 + gx * 15, -13 + gy * 15) * u, Vector2(11, 11) * u), w)
		"ctl_trash":
			draw_rect(Rect2(c + Vector2(-10, -7) * u, Vector2(20, 21) * u), w)
			draw_rect(Rect2(c + Vector2(-14, -13) * u, Vector2(28, 4) * u), w)
			draw_rect(Rect2(c + Vector2(-5, -17) * u, Vector2(10, 4) * u), w)
		"ctl_flip":
			draw_arc(c, 15.0 * u, PI * 1.1, PI * 1.85, 20, w, 4.0 * u, true)
			draw_arc(c, 15.0 * u, PI * 0.1, PI * 0.85, 20, w, 4.0 * u, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(18, -13) * u, c + Vector2(17, 1) * u, c + Vector2(6, -7) * u]), w)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-18, 13) * u, c + Vector2(-17, -1) * u, c + Vector2(-6, 7) * u]), w)
		"nav_back":
			draw_colored_polygon(PackedVector2Array([c + Vector2(8, -13) * u, c + Vector2(8, 13) * u, c + Vector2(-10, 0) * u]), Color(1, 1, 1, 0.85))
		"nav_home":
			draw_arc(c, 11.0 * u, 0.0, TAU, 28, Color(1, 1, 1, 0.85), 3.5 * u, true)
		"nav_close":
			draw_line(c + Vector2(-9, -9) * u, c + Vector2(9, 9) * u, Color(1, 1, 1, 0.85), 3.5 * u, true)
			draw_line(c + Vector2(-9, 9) * u, c + Vector2(9, -9) * u, Color(1, 1, 1, 0.85), 3.5 * u, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
