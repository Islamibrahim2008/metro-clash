extends CanvasLayer
## Global pause + game-over overlay (autoload: PauseMenu).
## Esc / P toggles pause. Resume / Restart (last checkpoint) / Quit.
## On player death, shows GAME OVER and freezes the tree; Restart respawns at checkpoint.

const TITLE_PAUSE := "PAUSED"
const TITLE_OVER := "GAME OVER"

var _ui: Control
var _box: VBoxContainer
var _title: Label
var _subtitle: Label
var _resume: Button
var _restart: Button
var _quit: Button
var _game_over := false
var _dying := false
var _paused_by_menu := false


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_ui.visible = false
	GameState.player_died.connect(_on_player_died)


func _input(event: InputEvent) -> void:
	if _game_over or _dying:
		return
	if not event.is_action_pressed("pause"):
		return
	if get_tree().paused and _paused_by_menu:
		_resume_game()
	elif not get_tree().paused:
		_pause_game()
	get_viewport().set_input_as_handled()


func _pause_game() -> void:
	if get_tree().paused:
		return
	_paused_by_menu = true
	_title.text = TITLE_PAUSE
	_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.3, 1.0))
	_subtitle.text = "ESC / P  —  RESUME"
	_resume.visible = true
	_ui.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_resume.grab_focus()


func _resume_game() -> void:
	_paused_by_menu = false
	_ui.visible = false
	get_tree().paused = false
	_recapture_mouse()


func _restart_game() -> void:
	_paused_by_menu = false
	_game_over = false
	_dying = false
	_ui.visible = false
	get_tree().paused = false
	GameState.revive()
	# Full reload resets active encounters; the level spawns the player at GameState.checkpoint_pos.
	get_tree().reload_current_scene()


func _quit_game() -> void:
	_ui.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().quit()


func _on_player_died() -> void:
	if _game_over or _dying:
		return
	_dying = true
	# Let the death clip read before the overlay freezes the tree.
	var delay := 1.2
	var p := get_tree().get_first_node_in_group("player")
	if p != null:
		var d: Variant = p.get("respawn_delay")
		if d is float or d is int:
			delay = float(d)
	await get_tree().create_timer(delay, true, false, true).timeout
	_dying = false
	if not is_inside_tree():
		return
	if get_tree().get_first_node_in_group("player") == null:
		return
	_game_over = true
	_paused_by_menu = false
	_title.text = TITLE_OVER
	_title.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3, 1.0))
	_subtitle.text = "RESTART returns to the last checkpoint"
	_resume.visible = false
	_ui.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_restart.grab_focus()


func _recapture_mouse() -> void:
	if get_tree().get_first_node_in_group("player") != null:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _build_ui() -> void:
	_ui = Control.new()
	_ui.name = "PauseRoot"
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_ui)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.065, 0.09, 0.97)
	sb.border_color = Color(0.62, 0.70, 0.85, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 24
	sb.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 12)
	panel.add_child(_box)

	_title = Label.new()
	_title.text = TITLE_PAUSE
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 40)
	_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.3, 1.0))
	_box.add_child(_title)

	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle.add_theme_font_size_override("font_size", 14)
	_subtitle.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85, 1.0))
	_box.add_child(_subtitle)

	_box.add_child(HSeparator.new())

	_resume = _make_button("RESUME", _resume_game)
	_restart = _make_button("RESTART FROM CHECKPOINT", _restart_game)
	_quit = _make_button("QUIT", _quit_game)


func _make_button(text: String, target: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 46)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(target)
	_box.add_child(b)
	return b
