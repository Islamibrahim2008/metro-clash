extends HBoxContainer
## Visual character picker: one portrait card per CharacterData.

signal picked(char_id: String)

const ORANGE := Color("f2a516")

var card_size := Vector2(240, 330)


func _init() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 24)


## selected: my current char id. taken: char ids held by other players.
func rebuild(selected: String = "", taken: Array = []) -> void:
	var had_focus := ""
	for c in get_children():
		if c.has_focus():
			had_focus = c.name
		remove_child(c)
		c.queue_free()
	for ch in Net.characters:
		var id := String(ch.id)
		var mine := id == selected
		var b := Button.new()
		b.name = id
		b.custom_minimum_size = card_size
		b.disabled = taken.has(id)
		b.add_theme_stylebox_override("normal", _box(Color(0.07, 0.07, 0.12, 0.92), ORANGE if mine else Color(0.35, 0.35, 0.4), 6 if mine else 2))
		b.add_theme_stylebox_override("hover", _box(Color(0.14, 0.12, 0.18, 0.95), ORANGE, 4))
		b.add_theme_stylebox_override("pressed", _box(Color(0.2, 0.15, 0.1, 0.95), ORANGE, 6))
		b.add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0), Color.WHITE, 3))
		b.add_theme_stylebox_override("disabled", _box(Color(0.05, 0.05, 0.05, 0.85), Color(0.25, 0.25, 0.25), 2))
		b.pressed.connect(func(): picked.emit(id))
		b.mouse_entered.connect(func():
			if not b.disabled:
				b.grab_focus())

		var pic := TextureRect.new()
		pic.texture = ch.portrait
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.modulate = Color(0.35, 0.35, 0.35) if b.disabled else Color.WHITE
		b.add_child(pic)
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pic.offset_left = 8
		pic.offset_top = 8
		pic.offset_right = -8
		pic.offset_bottom = -52

		var label := Label.new()
		label.text = ch.display_name.to_upper() + (" (TAKEN)" if b.disabled else "")
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 24)
		label.add_theme_color_override("font_color", ORANGE if mine else Color.WHITE)
		label.add_theme_constant_override("outline_size", 8)
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		b.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.offset_top = -44
		add_child(b)
		if id == had_focus:
			b.grab_focus.call_deferred()


func focus_first() -> void:
	for c in get_children():
		if not c.disabled:
			c.grab_focus.call_deferred()
			return


func _box(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(6)
	return s
