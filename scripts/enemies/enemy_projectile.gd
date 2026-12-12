extends Area3D
## Thrown bottle / rock (EnemyBase._fire). Glowing spinning mesh + trail, hurts the player, bursts on walls.
const VFX := preload("res://scripts/enemies/enemy_vfx.gd")

var vel := Vector3.ZERO
var dmg := 5
var life := 3.0
var _origin := Vector3.ZERO
var _col := Color(1.0, 0.7, 0.2)
var _mesh: MeshInstance3D
var _trail: CPUParticles3D
var _done := false
var visual := false  ## client copy: no damage

func _init() -> void:
	collision_layer = 0
	collision_mask = 3  # world (1) + player (2)
	monitoring = true

func setup(origin: Vector3, dir: Vector3, speed: float, damage: int, col: Color) -> void:
	_origin = origin
	vel = dir * speed
	dmg = damage
	_col = col

func _ready() -> void:
	global_position = _origin
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.3
	cs.shape = sh
	add_child(cs)
	_mesh = MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.09
	bm.bottom_radius = 0.13
	bm.height = 0.42
	bm.radial_segments = 6
	var sm := StandardMaterial3D.new()
	sm.albedo_color = _col.darkened(0.3)
	sm.emission_enabled = true
	sm.emission = _col
	sm.emission_energy_multiplier = 1.6
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	bm.material = sm
	_mesh.mesh = bm
	add_child(_mesh)
	_trail = VFX.make_particles("glow", Color(_col.r, _col.g, _col.b, 0.9), Color(_col.r, _col.g * 0.4, 0.0), 24, 0.35, 0.2, 0.0, 0.3, true, 180.0, false)
	add_child(_trail)
	_trail.emitting = true
	body_entered.connect(_on_body)

func _physics_process(delta: float) -> void:
	if _done: return
	global_position += vel * delta
	_mesh.rotate_object_local(Vector3.RIGHT, 14.0 * delta)
	_trail.global_position = global_position
	life -= delta
	if life <= 0.0: _burst()

func _on_body(b: Node3D) -> void:
	if _done or b.is_in_group("enemies"): return
	if not visual and (b.is_in_group("player") or b.is_in_group("remote_players")):
		if b.has_method("take_damage"): b.call("take_damage", dmg, global_position - vel.normalized() * 1.5)
	_burst()

func _burst() -> void:
	_done = true
	set_deferred("monitoring", false)
	var p := VFX.make_particles("glow", Color(_col.r, _col.g, _col.b, 1.0), Color(_col.r, _col.g * 0.4, 0.0), 18, 0.4, 5.0, -10.0, 0.18, true, 180.0)
	get_tree().current_scene.add_child(p)
	p.global_position = global_position
	p.restart()
	p.emitting = true
	get_tree().create_timer(0.7).timeout.connect(p.queue_free)
	queue_free()
