extends Control
## Gallery app page: thumbnail grid of user://gallery/ + full view (prev / grid / delete / next).

const GALLERY_DIR := "user://gallery"
const COLS := 3

var _k: float = 1.0
var _grid_page: Control
var _grid: GridContainer
var _empty: Label
var _view_page: Control
var _view: TextureRect
var _counter: Label
var _trash: PhoneIcon
var _files: Array[String] = []  ## newest first
var _thumbs: Dictionary = {}  ## path -> ImageTexture
var _index: int = 0
var _confirm: bool = false
var _cell: float = 100.0


func setup(sz: Vector2, k: float) -> void:
	_k = k
	size = sz
	var gap := int(4.0 * k)

	_grid_page = Control.new()
	_grid_page.size = sz
	add_child(_grid_page)
	var title := _label("الاستوديو", 22)
	title.size = Vector2(sz.x, 34.0 * k)
	_grid_page.add_child(title)
	var sc := ScrollContainer.new()
	sc.position = Vector2(0.0, 44.0 * k)
	sc.size = Vector2(sz.x, sz.y - 44.0 * k)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_grid_page.add_child(sc)
	_grid = GridContainer.new()
	_grid.columns = COLS
	_grid.add_theme_constant_override("h_separation", gap)
	_grid.add_theme_constant_override("v_separation", gap)
	sc.add_child(_grid)
	_cell = floorf((sz.x - 8.0 * k - gap * (COLS - 1)) / COLS)
	_empty = _label("مفيش صور لسه", 16)
	_empty.size = Vector2(sz.x, 30.0 * k)
	_empty.position = Vector2(0.0, sz.y * 0.4)
	_grid_page.add_child(_empty)

	_view_page = Control.new()
	_view_page.size = sz
	_view_page.visible = false
	add_child(_view_page)
	var bar_h := 54.0 * k
	_view = TextureRect.new()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_view.position = Vector2(0.0, 28.0 * k)
	_view.size = Vector2(sz.x, sz.y - bar_h - 34.0 * k)
	_view_page.add_child(_view)
	_counter = _label("", 14)
	_counter.size = Vector2(sz.x, 24.0 * k)
	_view_page.add_child(_counter)
	var kinds: Array[String] = ["ctl_back", "ctl_grid", "ctl_trash", "ctl_next"]
	var actions: Array[Callable] = [_step.bind(-1), _show_grid, _delete, _step.bind(1)]
	var g := 6.0 * k
	var bw := (sz.x - g * 3.0) / 4.0
	for i in 4:
		var b := PhoneIcon.new(kinds[i], Color(1, 1, 1, 0.12), 11.0 * k)
		b.position = Vector2(float(i) * (bw + g), sz.y - bar_h + 6.0 * k)
		b.size = Vector2(bw, bar_h - 8.0 * k)
		b.pressed.connect(actions[i])
		_view_page.add_child(b)
		if kinds[i] == "ctl_trash":
			_trash = b


func open_app() -> void:
	_scan()
	_show_grid()


## True if "back" was used up here (full view -> grid).
func handle_back() -> bool:
	if not _view_page.visible:
		return false
	_show_grid()
	return true


func _label(t: String, sz: int) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", int(sz * _k))
	return l


func _scan() -> void:
	_files.clear()
	var d := DirAccess.open(GALLERY_DIR)
	if d == null:
		return
	for f in d.get_files():
		if f.get_extension().to_lower() == "png":
			_files.append(GALLERY_DIR + "/" + f)
	_files.sort()
	_files.reverse()


func _show_grid() -> void:
	_set_confirm(false)
	_view_page.visible = false
	_view.texture = null
	_grid_page.visible = true
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_empty.visible = _files.is_empty()
	for i in _files.size():
		var t := TextureRect.new()
		t.custom_minimum_size = Vector2(_cell, _cell)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.texture = _thumb(_files[i])
		t.mouse_filter = Control.MOUSE_FILTER_PASS  # wheel still scrolls the grid
		t.gui_input.connect(_on_thumb_input.bind(i))
		_grid.add_child(t)


func _thumb(path: String) -> Texture2D:
	if not _thumbs.has(path):
		var img := Image.load_from_file(path)
		if img == null:
			return null
		var s := _cell / float(img.get_width())
		img.resize(int(_cell), maxi(1, int(img.get_height() * s)), Image.INTERPOLATE_BILINEAR)
		_thumbs[path] = ImageTexture.create_from_image(img)
	return _thumbs[path]


func _on_thumb_input(e: InputEvent, i: int) -> void:
	var mb := e as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
		_open_photo.call_deferred(i)


func _open_photo(i: int) -> void:
	if _files.is_empty():
		_show_grid()
		return
	_set_confirm(false)
	_index = wrapi(i, 0, _files.size())
	var img := Image.load_from_file(_files[_index])
	_view.texture = ImageTexture.create_from_image(img) if img != null else null
	_counter.text = "%d / %d" % [_index + 1, _files.size()]
	_grid_page.visible = false
	_view_page.visible = true


func _step(d: int) -> void:
	_open_photo(_index + d)


## First tap arms (red), second tap deletes.
func _delete() -> void:
	if not _confirm:
		_set_confirm(true)
		_counter.text = "دوس تاني للمسح"
		return
	var path := _files[_index]
	DirAccess.remove_absolute(path)
	_thumbs.erase(path)
	_files.remove_at(_index)
	_open_photo(mini(_index, _files.size() - 1))


func _set_confirm(on: bool) -> void:
	_confirm = on
	if _trash != null:
		_trash.col = Color("d12f2f") if on else Color(1, 1, 1, 0.12)
		_trash.queue_redraw()
