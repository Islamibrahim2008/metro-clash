class_name PlayerStrip
extends CanvasLayer
## Small per-player scoreboard (bottom-left): name, HP bar (only in HP minigames), coins.
## Added by PlayerSpawner. Local player reads GameState, puppets read net_hp / net_coins.

var _box: VBoxContainer
var _rows := {}  # Node3D -> {"row","name","bar","coins"}


func _ready() -> void:
	layer = 19
	_box = VBoxContainer.new()
	_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_box.offset_left = 16.0
	_box.offset_bottom = -16.0
	_box.add_theme_constant_override("separation", 4)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)


func _process(_delta: float) -> void:
	var nodes: Array = get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("remote_players")
	nodes.sort_custom(func(a, b): return PvP.key_of(a) < PvP.key_of(b))
	for n in _rows.keys():
		if not is_instance_valid(n) or not nodes.has(n):
			(_rows[n]["row"] as Node).queue_free()
			_rows.erase(n)
	var hp_mode := PvP.uses_hp()
	for i in nodes.size():
		var p := nodes[i] as Node3D
		if not _rows.has(p):
			_rows[p] = _make_row(p)
		var r: Dictionary = _rows[p]
		_box.move_child(r["row"], i)
		var local := p.is_in_group("player")
		var hp := GameState.health if local else int(p.get("net_hp"))
		var mx := GameState.max_health if local else maxi(int(p.get("net_hp_max")), 1)
		var coins := GameState.coins if local else int(p.get("net_coins"))
		var bar := r["bar"] as ProgressBar
		bar.visible = hp_mode
		bar.max_value = mx
		bar.value = hp
		(r["coins"] as Label).text = str(coins)


func _make_row(p: Node3D) -> Dictionary:
	var key := PvP.key_of(p)
	var nm := String(Net.roster.get(key, {}).get("name", "P%d" % key))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_l := Label.new()
	name_l.text = nm
	name_l.custom_minimum_size = Vector2(110, 0)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(90, 12)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.86, 0.12, 0.12)
	bar.add_theme_stylebox_override("fill", fill)
	var coins := Label.new()
	coins.custom_minimum_size = Vector2(40, 0)
	coins.add_theme_color_override("font_color", Color(0.88, 0.69, 0.13))
	for l in [name_l, coins]:
		l.add_theme_font_size_override("font_size", 18)
		l.add_theme_constant_override("outline_size", 4)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
	row.add_child(name_l)
	row.add_child(bar)
	row.add_child(coins)
	_box.add_child(row)
	return {"row": row, "name": name_l, "bar": bar, "coins": coins}
