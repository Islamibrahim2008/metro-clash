extends Control

const Cards := preload("res://scripts/ui/character_cards.gd")
const BG := preload("res://assets/ui/menu_bg.png")
const DESIGN := Vector2(1672, 941)
const ORANGE := Color("f2a516")

var _stage: Control
var _menu: VBoxContainer
var _panel: PanelContainer
var _body: VBoxContainer
var _font: SystemFont
var _last: Button


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Net.leave()
	Net.solo_char = ""
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Impact", "Arial Black", "sans-serif"])
	_font.font_weight = 900
	_font.font_italic = true

	_stage = Control.new()
	_stage.size = DESIGN
	add_child(_stage)
	var bg := TextureRect.new()
	bg.texture = BG
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.size = DESIGN
	_stage.add_child(bg)

	_menu = VBoxContainer.new()
	_menu.position = Vector2(62, 405)
	_menu.add_theme_constant_override("separation", 0)
	_stage.add_child(_menu)
	_item("PLAY GAME", _show_select)
	_item("ONLINE", func(): get_tree().change_scene_to_file(Net.LOBBY_PATH))
	_item("SETTINGS", _show_settings)
	_item("CONTROLS", _show_controls)
	_item("CREDITS", _show_credits)
	_item("QUIT", func(): get_tree().quit())

	_panel = PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.03, 0.03, 0.08, 0.94)
	s.border_color = ORANGE
	s.set_border_width_all(4)
	s.set_content_margin_all(28)
	_panel.add_theme_stylebox_override("panel", s)
	_panel.visible = false
	_stage.add_child(_panel)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 16)
	_panel.add_child(_body)

	resized.connect(_fit)
	_fit()
	_menu.get_child(0).grab_focus.call_deferred()


func _fit() -> void:
	var k := maxf(size.x / DESIGN.x, size.y / DESIGN.y)
	_stage.scale = Vector2(k, k)
	_stage.position = (size - DESIGN * k) * 0.5


func _item(text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = "     " + text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(548, 68)
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 52)
	b.add_theme_color_override("font_color", Color(0.92, 0.92, 0.92))
	for c in ["font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Color(0.07, 0.05, 0.02))
	var empty := StyleBoxEmpty.new()
	var lit := StyleBoxFlat.new()
	lit.bg_color = ORANGE
	lit.skew = Vector2(0.2, 0)
	for state in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(state, empty)
	b.add_theme_stylebox_override("pressed", lit)
	b.focus_entered.connect(func():
		b.add_theme_stylebox_override("normal", lit)
		b.add_theme_stylebox_override("hover", lit)
		b.text = "  ▶ " + text)
	b.focus_exited.connect(func():
		b.add_theme_stylebox_override("normal", empty)
		b.add_theme_stylebox_override("hover", empty)
		b.text = "     " + text)
	b.mouse_entered.connect(b.grab_focus)
	b.pressed.connect(func():
		_last = b
		action.call())
	_menu.add_child(b)


func _open(title: String, rect: Rect2) -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_menu.visible = false
	_panel.visible = true
	_panel.position = rect.position
	_panel.size = rect.size
	var t := _label(title, 48)
	t.add_theme_color_override("font_color", ORANGE)
	_body.add_child(t)


func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", font_size)
	return l


func _back_button() -> Button:
	var b := Button.new()
	b.text = "BACK"
	b.custom_minimum_size = Vector2(220, 52)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 28)
	b.pressed.connect(_close)
	_body.add_child(b)
	return b


func _close() -> void:
	_panel.visible = false
	_menu.visible = true
	if _last:
		_last.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if _panel.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _show_select() -> void:
	_open("CHOOSE YOUR FIGHTER", Rect2(386, 200, 900, 540))
	var cards := Cards.new()
	_body.add_child(cards)
	cards.picked.connect(_play)
	cards.rebuild()
	_back_button()
	cards.focus_first()


func _play(char_id: String) -> void:
	Net.solo_char = char_id
	get_tree().change_scene_to_file(Net.LEVEL_PATH)


func _show_settings() -> void:
	_open("SETTINGS", Rect2(536, 280, 600, 360))
	var full := CheckButton.new()
	full.text = "Fullscreen"
	full.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	full.toggled.connect(func(on: bool):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED))
	_body.add_child(full)
	_body.add_child(_label("Volume", 26))
	var vol := HSlider.new()
	vol.max_value = 1.0
	vol.step = 0.05
	vol.value = db_to_linear(AudioServer.get_bus_volume_db(0))
	vol.value_changed.connect(func(v: float): AudioServer.set_bus_volume_db(0, linear_to_db(v)))
	_body.add_child(vol)
	_back_button()
	full.grab_focus.call_deferred()


func _show_controls() -> void:
	_open("CONTROLS", Rect2(486, 90, 700, 760))
	var lines := PackedStringArray()
	for action in ["jump", "run", "punch", "kick", "block", "dodge", "grab", "interact", "pause"]:
		var keys := PackedStringArray()
		for e in InputMap.action_get_events(action):
			keys.append(e.as_text().get_slice(" (", 0))
		lines.append("%s:  %s" % [action.to_upper(), " / ".join(keys)])
	_body.add_child(_label("\n".join(lines), 24))
	_back_button().grab_focus.call_deferred()


func _show_credits() -> void:
	_open("CREDITS", Rect2(536, 300, 600, 300))
	_body.add_child(_label("LAST STOP: CAIRO METRO\nA game by Islam", 30))
	_back_button().grab_focus.call_deferred()
