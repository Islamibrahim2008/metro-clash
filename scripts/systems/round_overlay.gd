class_name RoundOverlay
extends CanvasLayer
## Round HUD built in code: round counter, timer, intro (title + goal + countdown), results, final, notices.

var _root: Control
var _round: Label
var _timer: Label
var _title: Label
var _goal: Label
var _count: Label
var _panel: Label
var _notice: Label
var _intro_end := 0
var _panel_end := 0
var _notice_end := 0


func _ready() -> void:
	layer = 50
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_round = _label(26, Control.PRESET_TOP_LEFT, Vector2(24, 16))
	_timer = _label(56, Control.PRESET_CENTER_TOP, Vector2(0, 12))
	_title = _label(56, Control.PRESET_CENTER, Vector2(0, -150))
	_goal = _label(30, Control.PRESET_CENTER, Vector2(0, -70))
	_count = _label(110, Control.PRESET_CENTER, Vector2(0, 40))
	_panel = _label(30, Control.PRESET_CENTER, Vector2(0, 0))
	_notice = _label(32, Control.PRESET_CENTER_BOTTOM, Vector2(0, -90))
	hide_all()


func _label(size: int, preset: int, offset: Vector2) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(l)
	l.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	l.position += offset
	return l


func _process(_d: float) -> void:
	var r := Net.rounds
	_root.visible = r.in_match
	if not r.in_match:
		return
	var now := Time.get_ticks_msec()
	_round.text = "الجولة %d/%d" % [r.round_index, r.round_total]
	var mg := r.current_mg
	_timer.visible = is_instance_valid(mg) and mg.active
	if _timer.visible:
		_timer.text = str(int(ceil(mg.time_left)))
	if _intro_end > 0:
		if now < _intro_end:
			_count.text = str(int(ceil((_intro_end - now) / 1000.0)))
		else:
			_intro_end = 0
			_title.visible = false
			_goal.visible = false
			_count.visible = false
	if _panel.visible and now > _panel_end:
		_panel.visible = false
	if _notice.visible and now > _notice_end:
		_notice.visible = false


func show_intro(title: String, goal: String, secs: float) -> void:
	_panel.visible = false
	_title.text = title
	_goal.text = goal
	_title.visible = true
	_goal.visible = true
	_count.visible = true
	_intro_end = Time.get_ticks_msec() + int(secs * 1000.0)


func show_go() -> void:
	_title.visible = false
	_goal.visible = false
	_count.visible = false
	_intro_end = 0


func show_results(points: Dictionary, totals: Dictionary, secs: float) -> void:
	var keys := points.keys()
	keys.sort_custom(func(a, b): return int(points[a]) > int(points[b]))
	var t := "نتيجة الجولة\n\n"
	for k in keys:
		t += "%s   +%d   (%d)\n" % [Net.rounds.name_of(k), int(points[k]), int(totals.get(k, 0))]
	_show_panel(t, secs)


func show_final(totals: Dictionary, secs: float) -> void:
	var keys := totals.keys()
	keys.sort_custom(func(a, b): return int(totals[a]) > int(totals[b]))
	var t := "النتيجة النهائية\n\n"
	for k in keys:
		t += "%s   %d\n" % [Net.rounds.name_of(k), int(totals[k])]
	_show_panel(t, secs)


func _show_panel(text: String, secs: float) -> void:
	_timer.visible = false
	_panel.text = text
	_panel.visible = true
	_panel_end = Time.get_ticks_msec() + int(secs * 1000.0)


func notice(text: String, secs: float) -> void:
	_notice.text = text
	_notice.visible = true
	_notice_end = Time.get_ticks_msec() + int(secs * 1000.0)


func hide_all() -> void:
	_intro_end = 0
	_panel_end = 0
	_notice_end = 0
	for l in [_round, _timer, _title, _goal, _count, _panel, _notice]:
		if l != null:
			l.visible = false
