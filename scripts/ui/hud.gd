class_name GameHUD
extends CanvasLayer
## HUD logic only. All visuals are real nodes + PNGs in scenes/ui/hud.tscn (edit them in the editor).
## Needs autoload GameState (health_changed, coins_changed). Auto-hooks every EnemyBase + ArenaDirector.

@export var portrait: Texture2D  ## optional: overrides the portrait image
@export var force_touch_ui := false
@export var minimap_radius := 22.0
@export var combo_window := 2.2
@export var combo_bonus_coins := true

const BAR_SCENE := preload("res://scenes/ui/enemy_bar.tscn")
const TEX_ENEMY := preload("res://assets/ui/hud/dot_enemy.png")
const TEX_BRUTE := preload("res://assets/ui/hud/dot_brute.png")
const KIND_COL := {
	"thug": Color(0.86, 0.1, 0.1), "runner": Color(1.0, 0.6, 0.1),
	"bruiser": Color(0.7, 0.3, 0.9), "brute": Color(0.6, 0.05, 0.05),
}

@onready var root: Control = %Root
@onready var bar_fill: TextureProgressBar = %BarFill
@onready var bar_trail: TextureProgressBar = %BarTrail
@onready var coin_label: Label = %CoinLabel
@onready var dots: Control = %Dots
@onready var combo: Control = %Combo
@onready var combo_count: Label = %ComboCount
@onready var combo_rating: Label = %ComboRating
@onready var combo_timer: TextureProgressBar = %ComboTimer
@onready var banner: Control = %Banner
@onready var banner_label: Label = %BannerLabel
@onready var enemies_label: Label = %EnemiesLabel
@onready var enemy_bars: Control = %EnemyBars
@onready var touch: Control = %Touch

var _hp := 1.0
var _hp_show := 1.0
var _hp_trail := 1.0
var _last_hp := 100
var _coins := 0
var _coins_show := 0.0
var _combo := 0
var _combo_t := 0.0
var _pop := 0.0
var _banner_t := 0.0
var _dir: Node
var _dir_t := 0.0
var _bars := {}
var _bar_t := {}
var _warn := {}
var _dots: Array[TextureRect] = []

func _ready() -> void:
	layer = 20
	if portrait: (%Portrait as TextureRect).texture = portrait
	_fit()
	get_viewport().size_changed.connect(_fit)
	_last_hp = GameState.health
	_hp = float(GameState.health) / maxf(GameState.max_health, 1)
	_hp_show = _hp
	_hp_trail = _hp
	_coins = GameState.coins
	_coins_show = _coins
	GameState.health_changed.connect(_on_health)
	GameState.coins_changed.connect(func(t: int) -> void: _coins = t)
	get_tree().node_added.connect(func(n: Node) -> void: if n is EnemyBase: _hook(n))
	_scan.call_deferred()
	touch.visible = force_touch_ui or DisplayServer.is_touchscreen_available()
	for b in touch.get_children():
		if b is TextureButton:
			var act := String(b.get_meta("action", ""))
			if act == "": continue
			b.button_down.connect(func() -> void: Input.action_press(act))
			b.button_up.connect(func() -> void: Input.action_release(act))

func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	var u := vp.y / 720.0
	root.position = Vector2.ZERO
	root.scale = Vector2(u, u)
	root.size = vp / u

func _scan() -> void:
	for e in get_tree().get_nodes_in_group("enemies"): _hook(e)

func _hook(e: EnemyBase) -> void:
	if _bars.has(e): return
	var b := BAR_SCENE.instantiate() as Control
	b.visible = false
	var kind := String(e.get_meta("kind", "thug"))
	(b.get_node("Bar") as TextureProgressBar).tint_progress = KIND_COL.get(kind, KIND_COL["thug"])
	if kind == "brute": b.scale = Vector2(1.4, 1.0)
	enemy_bars.add_child(b)
	_bars[e] = b
	e.damaged.connect(_on_enemy_damaged.bind(e))
	e.telegraph.connect(func(_t: float) -> void: _warn[e] = 0.5)
	e.tree_exiting.connect(func() -> void:
		b.queue_free()
		_bars.erase(e)
		_bar_t.erase(e)
		_warn.erase(e))

func _on_health(cur: int, mx: int) -> void:
	if cur < _last_hp: _end_combo(false)
	_last_hp = cur
	_hp = float(cur) / maxf(mx, 1)

func _on_enemy_damaged(_a: int, _f: Vector3, _h: int, e: EnemyBase) -> void:
	_bar_t[e] = 3.0
	if e.state == EnemyBase.S.BLOCK: return
	_combo += 1
	_combo_t = combo_window
	_pop = 1.0

func _end_combo(bonus: bool) -> void:
	if bonus and combo_bonus_coins and _combo >= 5: GameState.add_coins(_combo / 5)
	_combo = 0

func _say(t: String, time: float = 2.0) -> void:
	banner_label.text = t
	_banner_t = time

func _process(delta: float) -> void:
	# health
	_hp_show = move_toward(_hp_show, _hp, delta * 2.0)
	_hp_trail = move_toward(_hp_trail, _hp, delta * 0.35) if _hp_trail > _hp else _hp
	bar_fill.value = _hp_show * 100.0
	bar_trail.value = _hp_trail * 100.0
	bar_fill.modulate = Color.WHITE.lerp(Color(1.4, 0.7, 0.7), 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)) if _hp_show < 0.3 else Color.WHITE
	# coins
	_coins_show = move_toward(_coins_show, _coins, maxf(60.0 * delta, absf(_coins - _coins_show) * 4.0 * delta))
	coin_label.text = str(int(round(_coins_show)))
	# combo
	_pop = maxf(_pop - delta * 5.0, 0.0)
	if _combo > 0:
		_combo_t -= delta
		if _combo_t <= 0.0: _end_combo(true)
	combo.visible = _combo >= 2
	if combo.visible:
		combo_count.text = str(_combo)
		combo_rating.text = _rating(_combo)
		combo_timer.value = clampf(_combo_t / combo_window, 0.0, 1.0) * 100.0
		combo.scale = Vector2.ONE * (1.0 + _pop * 0.35)
		combo_count.modulate = Color(1, 1, 1).lerp(Color(1, 0.45, 0.3), clampf(_combo / 20.0, 0.0, 1.0))
	# banner / arena
	_banner_t = maxf(_banner_t - delta, 0.0)
	banner.visible = _banner_t > 0.0
	banner.modulate.a = clampf(_banner_t / 0.5, 0.0, 1.0)
	_dir_t -= delta
	if _dir == null and _dir_t <= 0.0:
		_dir_t = 0.5
		_dir = get_tree().get_first_node_in_group("arena_director")
		if _dir:
			_dir.wave_started.connect(func(n: int, t: int) -> void: _say("WAVE %d / %d" % [n, t]))
			_dir.wave_cleared.connect(func(_n: int) -> void: _say("WAVE CLEAR"))
			_dir.arena_cleared.connect(func() -> void: _say("AREA CLEARED", 3.0))
	enemies_label.visible = _dir != null and _dir.is_running() and _banner_t <= 0.0
	if enemies_label.visible: enemies_label.text = "ENEMIES  %d" % _dir.remaining()
	_update_bars(delta)
	_update_minimap()

func _rating(n: int) -> String:
	if n >= 15: return "UNSTOPPABLE"
	if n >= 10: return "AWESOME"
	if n >= 6: return "GREAT"
	if n >= 3: return "NICE"
	return ""

func _update_bars(delta: float) -> void:
	for k in _bar_t.keys(): _bar_t[k] = float(_bar_t[k]) - delta
	for k in _warn.keys(): _warn[k] = float(_warn[k]) - delta
	var cam := get_viewport().get_camera_3d()
	var u := root.scale.x
	for e in _bars.keys():
		var b: Control = _bars[e]
		if not is_instance_valid(e): continue
		var en := e as EnemyBase
		var show_bar := float(_bar_t.get(e, 0.0)) > 0.0
		var warn := float(_warn.get(e, 0.0)) > 0.0
		var wp := en.global_position + Vector3(0, 2.25, 0)
		var vis := cam != null and en.state != EnemyBase.S.DEAD and (show_bar or warn) and not cam.is_position_behind(wp)
		b.visible = vis
		if not vis: continue
		var bar := b.get_node("Bar") as TextureProgressBar
		bar.visible = show_bar
		bar.value = clampf(float(en.hp) / en.max_hp, 0.0, 1.0) * 100.0
		b.modulate.a = clampf(float(_bar_t.get(e, 0.5)) / 0.5, 0.0, 1.0) if not warn else 1.0
		(b.get_node("Warn") as TextureRect).visible = warn
		b.position = cam.unproject_position(wp) / u - Vector2(28.0 * b.scale.x, 0.0)

func _update_minimap() -> void:
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	var cam := get_viewport().get_camera_3d()
	var es := get_tree().get_nodes_in_group("enemies")
	while _dots.size() < es.size():
		var d := TextureRect.new()
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		d.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		dots.add_child(d)
		_dots.append(d)
	var right := Vector3.RIGHT
	var fwd := Vector3.FORWARD
	if cam:
		right = cam.global_basis.x
		right.y = 0.0
		right = right.normalized()
		fwd = -cam.global_basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
	var lim := 60.0
	var k := lim / minimap_radius
	for i in _dots.size():
		var d := _dots[i]
		if i >= es.size() or pl == null or cam == null:
			d.visible = false
			continue
		var e := es[i] as Node3D
		var off := e.global_position - pl.global_position
		off.y = 0.0
		var v := Vector2(off.dot(right), -off.dot(fwd)) * k
		var far := v.length() > lim
		if far: v = v.normalized() * lim
		var brute := String(e.get_meta("kind", "thug")) == "brute"
		d.texture = TEX_BRUTE if brute else TEX_ENEMY
		d.size = Vector2(14, 14) if brute else Vector2(10, 10)
		d.position = Vector2(70, 70) + v - d.size * 0.5
		d.modulate.a = 0.45 if far else 1.0
		d.visible = true
