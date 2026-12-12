extends Node
## Environment decals (autoload name: EnvDecals). Visual only, local on every peer.
## Dirt streaks, stains, surface wear, graffiti, and big soft colour patches (variation).
## Deterministic: same seed = same layout. Decals fade out with distance (cheap on iGPU).

const DIR := "res://assets/textures/decals/"
const FADE := 40.0

const KINDS := {
	"dirt": ["dirt_streak_a", "dirt_streak_b", "dirt_streak_c"],
	"stain": ["stain_a", "stain_b", "stain_c"],
	"wear": ["wear_a", "wear_b"],
	"graffiti": ["graffiti_tag", "graffiti_stencil", "graffiti_buff"],
	"patch": ["patch_a", "patch_b"],
}
const SIZES := {
	"dirt": Vector2(1.5, 3.0), "stain": Vector2(1.0, 2.2), "wear": Vector2(1.5, 3.0),
	"graffiti": Vector2(1.2, 2.2), "patch": Vector2(6.0, 10.0),
}
const PATCH_TINTS: Array[Color] = [Color(0.35, 0.28, 0.2), Color(0.75, 0.65, 0.5), Color(0.25, 0.3, 0.35)]

# Maasra surface layout (match maasra_station.gd). Adjust here if a decal floats.
const PLAT_Y := 0.0      # platform top
const WALL_Z := -9.6     # back wall of platform A (faces +Z)
const X_HALF := 56.0

var _cache: Dictionary = {}


func _tex(n: String) -> Texture2D:
	if not _cache.has(n):
		var p := DIR + n + ".png"
		_cache[n] = load(p) as Texture2D if ResourceLoader.exists(p) else null
	return _cache[n]


func _tint(kind: String, r: RandomNumberGenerator) -> Color:
	match kind:
		"patch":
			var c: Color = PATCH_TINTS[r.randi() % PATCH_TINTS.size()]
			return Color(c.r, c.g, c.b, r.randf_range(0.12, 0.3))
		"graffiti":
			return Color(1, 1, 1, r.randf_range(0.7, 0.95))
	return Color(1, 1, 1, r.randf_range(0.45, 0.9))


func _pick(weights: Dictionary, r: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var x := r.randf() * total
	for k in weights:
		x -= float(weights[k])
		if x <= 0.0:
			return k
	return weights.keys()[0]


func _spawn(parent: Node3D, kind: String, pos: Vector3, size: Vector3, basis: Basis, r: RandomNumberGenerator) -> void:
	var names: Array = KINDS[kind]
	var tex := _tex(names[r.randi() % names.size()])
	if tex == null:
		return
	var d := Decal.new()
	d.texture_albedo = tex
	d.size = size
	d.modulate = _tint(kind, r)
	d.normal_fade = 0.4
	d.upper_fade = 0.25
	d.lower_fade = 0.25
	d.distance_fade_enabled = true
	d.distance_fade_begin = FADE
	d.distance_fade_length = 12.0
	parent.add_child(d)
	d.transform = Transform3D(basis, pos)


## Decals on a floor. y = floor height. weights e.g. {"dirt": 0.3, "stain": 0.35, "wear": 0.35}
func scatter_floor(parent: Node3D, rect: Rect2, y: float, count: int, weights: Dictionary, seed_: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	for i in count:
		var kind := _pick(weights, r)
		var s := r.randf_range(SIZES[kind].x, SIZES[kind].y)
		var pos := Vector3(r.randf_range(rect.position.x, rect.end.x), y + 0.1, r.randf_range(rect.position.y, rect.end.y))
		_spawn(parent, kind, pos, Vector3(s, 0.8, s), Basis(Vector3.UP, r.randf() * TAU), r)


## Decals on a wall along segment a->b (z/x of the wall surface in a,b). facing_yaw_deg: 0 = wall faces +Z, 180 = faces -Z, 90 = faces +X, -90 = faces -X.
func scatter_wall(parent: Node3D, a: Vector3, b: Vector3, ymin: float, ymax: float, facing_yaw_deg: float, count: int, weights: Dictionary, seed_: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	for i in count:
		var kind := _pick(weights, r)
		var s := r.randf_range(SIZES[kind].x, SIZES[kind].y)
		var pos := a.lerp(b, r.randf())
		pos.y = r.randf_range(ymin, ymax)
		var basis := Basis(Vector3.UP, deg_to_rad(facing_yaw_deg)) * Basis(Vector3.RIGHT, deg_to_rad(90.0)) \
			* Basis(Vector3.UP, r.randf_range(-0.12, 0.12))
		_spawn(parent, kind, pos, Vector3(s, 1.0, s), basis, r)


## Ready-made layout for the Maasra surface station. Call once after the station is built.
func scatter_maasra(parent: Node3D) -> void:
	var floor_mix := {"dirt": 0.3, "stain": 0.35, "wear": 0.35}
	scatter_floor(parent, Rect2(-X_HALF, -9.0, X_HALF * 2.0, 6.8), PLAT_Y, 60, floor_mix, 1337)
	scatter_floor(parent, Rect2(-X_HALF, 8.3, X_HALF * 2.0, 4.5), PLAT_Y, 40, floor_mix, 7331)
	scatter_floor(parent, Rect2(-X_HALF, -9.0, X_HALF * 2.0, 22.0), PLAT_Y, 30, {"patch": 1.0}, 4242)
	scatter_wall(parent, Vector3(-X_HALF, 0.0, WALL_Z - 0.1), Vector3(X_HALF, 0.0, WALL_Z - 0.1), 0.4, 3.5, 0.0, 50,
		{"dirt": 0.35, "stain": 0.2, "graffiti": 0.15, "patch": 0.2, "wear": 0.1}, 9001)
