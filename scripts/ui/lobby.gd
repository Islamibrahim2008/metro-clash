extends Control

const Cards := preload("res://scripts/ui/character_cards.gd")

var _name_edit: LineEdit
var _addr_edit: LineEdit
var _connect_box: VBoxContainer
var _session_box: VBoxContainer
var _roster_list: VBoxContainer
var _cards: Cards
var _start_btn: Button
var _status: Label
var _mode_pick: OptionButton
var _host_btn: Button
var _join_btn: Button
var _code_label: Label
var _copy_btn: Button


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Net.solo_char = ""
	_build_ui()
	_status.text = Net.last_message
	Net.last_message = ""
	Net.roster_changed.connect(_refresh)
	Net.session_ended.connect(_on_ended)
	Net.status_changed.connect(func(t: String): _status.text = t)
	_on_mode(0)
	_refresh()


func _build_ui() -> void:
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(420, 0)
	root.add_theme_constant_override("separation", 10)
	center.add_child(root)

	_status = Label.new()
	root.add_child(_status)

	_connect_box = VBoxContainer.new()
	root.add_child(_connect_box)
	_mode_pick = OptionButton.new()
	_mode_pick.add_item("Online (EOS)")
	_mode_pick.add_item("LAN (ENet)")
	_mode_pick.item_selected.connect(_on_mode)
	_connect_box.add_child(_mode_pick)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Name"
	_name_edit.text = "Player"
	_connect_box.add_child(_name_edit)
	_addr_edit = LineEdit.new()
	_addr_edit.text = "127.0.0.1"
	_connect_box.add_child(_addr_edit)
	_host_btn = Button.new()
	_host_btn.text = "Host"
	_host_btn.pressed.connect(_on_host)
	_connect_box.add_child(_host_btn)
	_join_btn = Button.new()
	_join_btn.text = "Join"
	_join_btn.pressed.connect(_on_join)
	_connect_box.add_child(_join_btn)

	var back_btn := Button.new()
	back_btn.text = "Main menu"
	back_btn.pressed.connect(func(): get_tree().change_scene_to_file(Net.MENU_PATH))
	_connect_box.add_child(back_btn)

	_session_box = VBoxContainer.new()
	root.add_child(_session_box)
	_code_label = Label.new()
	_code_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_code_label.custom_minimum_size = Vector2(420, 0)
	_session_box.add_child(_code_label)
	_copy_btn = Button.new()
	_copy_btn.text = "Copy code"
	_copy_btn.pressed.connect(func(): DisplayServer.clipboard_set(Net.join_code))
	_session_box.add_child(_copy_btn)
	_roster_list = VBoxContainer.new()
	_session_box.add_child(_roster_list)
	_cards = Cards.new()
	_cards.card_size = Vector2(180, 250)
	_cards.picked.connect(Net.request_character)
	_session_box.add_child(_cards)
	_start_btn = Button.new()
	_start_btn.text = "Start"
	_start_btn.pressed.connect(Net.start_game)
	_session_box.add_child(_start_btn)
	var leave_btn := Button.new()
	leave_btn.text = "Leave"
	leave_btn.pressed.connect(_on_leave)
	_session_box.add_child(leave_btn)


func _refresh() -> void:
	_connect_box.visible = not Net.in_session
	_session_box.visible = Net.in_session
	_host_btn.disabled = false
	_join_btn.disabled = false
	var has_code := Net.join_code != ""
	_code_label.visible = has_code
	_copy_btn.visible = has_code
	_code_label.text = "Code: " + Net.join_code
	if not Net.in_session:
		return
	for c in _roster_list.get_children():
		c.queue_free()
	for key in Net.roster:
		var e: Dictionary = Net.roster[key]
		var ch := Net.get_character(e["character"])
		var l := Label.new()
		l.text = "%s  -  %s" % [e["name"], ch.display_name if ch else "..."]
		_roster_list.add_child(l)
	_fill_picker()
	_start_btn.visible = multiplayer.is_server()
	_start_btn.disabled = not Net.can_start()


func _fill_picker() -> void:
	var mine := Net.my_key()
	var selected := ""
	var taken: Array = []
	for key in Net.roster:
		if key == mine:
			selected = Net.roster[key]["character"]
		else:
			taken.append(Net.roster[key]["character"])
	_cards.rebuild(selected, taken)


func _on_mode(idx: int) -> void:
	var eos := idx == 0
	Net.transport = Net.Transport.EOS if eos else Net.Transport.ENET
	_addr_edit.placeholder_text = "Host code" if eos else "IP address"
	_addr_edit.text = "" if eos else "127.0.0.1"


func _on_host() -> void:
	_status.text = "Starting..."
	_host_btn.disabled = true
	_join_btn.disabled = true
	Net.host_game(_name_edit.text)


func _on_join() -> void:
	_status.text = "Connecting..."
	_host_btn.disabled = true
	_join_btn.disabled = true
	Net.join_game(_addr_edit.text.strip_edges(), _name_edit.text)


func _on_leave() -> void:
	Net.leave()
	_status.text = ""
	_refresh()


func _on_ended(reason: String) -> void:
	_status.text = reason
	_refresh()
