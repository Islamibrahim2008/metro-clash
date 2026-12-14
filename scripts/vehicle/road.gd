extends RefCounted
# Single source of truth for the shape of the world. Everything is a function of
# s = distance along the road (s = -z) and u = lateral offset from the road centre.

const BIOME_LEN := 1200.0
const PERIOD := 4800.0
const CITY := 0
const MOUNTAIN := 1
const COAST := 2
const DESERT := 3
const NAMES := ["City", "Mountain", "Coast", "Desert"]
const NAMES_AR := ["المدينة", "الجبل", "الساحل", "الصحراء"]

const HALF_W := 8.0              # paved half width (2 lanes each way + shoulder)
const LANES := [1.75, 5.25]      # lane centres, mirrored for the other direction
const SEA_Y := -16.0
const PLAZAS := [420.0, 900.0]   # squares, positions inside the period
const PLAZA_R := 45.0
const ISLAND_R := 6.5
const BRIDGES := [[2000.0, 2240.0], [2900.0, 3140.0]]
const TUNNEL := [1500.0, 1800.0]

## true while the ring road is glued to the station street (RoadLink):
## s < 0 is the flat station street, the road starts straight and bends away, Cairo city only.
static var linked := false
const BEND_FROM := 40.0
const BEND_TO := 260.0

static func _bend(z: float) -> float:
	return smoothstep(BEND_FROM, BEND_TO, -z) if linked else 1.0

static var _noise: FastNoiseLite
static var _ridge: FastNoiseLite

# sharp mountain crests, 0..1
static func ridge(u: float, s: float) -> float:
	if _ridge == null:
		_ridge = FastNoiseLite.new()
		_ridge.seed = 21
		_ridge.frequency = 0.0055
		_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		_ridge.fractal_octaves = 5
		_ridge.domain_warp_enabled = true
		_ridge.domain_warp_amplitude = 35.0
		_ridge.domain_warp_frequency = 0.01
	return clampf(_ridge.get_noise_2d(u, s) * 0.5 + 0.5, 0.0, 1.0)

static func noise() -> FastNoiseLite:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 7
		_noise.frequency = 0.012
		_noise.fractal_octaves = 4
	return _noise

static func road_x(z: float) -> float:
	return _curve_x(z) * _bend(z)

static func _curve_x(z: float) -> float:
	return sin(z * 0.0030) * 70.0 + sin(z * 0.0083 + 1.3) * 22.0 + sin(z * 0.019 + 0.5) * 4.0

static func road_dx(z: float) -> float:
	var d := _curve_dx(z) * _bend(z)
	if linked:
		var t := clampf((-z - BEND_FROM) / (BEND_TO - BEND_FROM), 0.0, 1.0)
		d -= _curve_x(z) * 6.0 * t * (1.0 - t) / (BEND_TO - BEND_FROM)
	return d

static func _curve_dx(z: float) -> float:
	return cos(z * 0.0030) * 0.21 + cos(z * 0.0083 + 1.3) * 0.1826 + cos(z * 0.019 + 0.5) * 0.076

static func road_yaw(z: float) -> float:
	return atan(road_dx(z))

static func road_y(z: float) -> float:
	var s := -z
	return (sin(s * 0.0045) * 6.0 + sin(s * 0.011 + 1.0) * 2.5 - sin(1.0) * 2.5) * _bend(z)

static func biome_weights(s: float) -> PackedFloat32Array:
	var w := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	if linked:
		w[CITY] = 1.0
		return w
	var p := fposmod(s, PERIOD) / BIOME_LEN
	var i := int(p) % 4
	var f := p - floorf(p)
	var edge := 120.0 / BIOME_LEN
	if f > 1.0 - edge:
		var t := smoothstep(0.0, 1.0, (f - (1.0 - edge)) / edge)
		w[i] = 1.0 - t
		w[(i + 1) % 4] = t
	else:
		w[i] = 1.0
	return w

static func biome_at(s: float) -> int:
	if linked:
		return CITY
	return int(fposmod(s, PERIOD) / BIOME_LEN) % 4

static func bridge_w(s: float) -> float:
	if linked:
		return 0.0
	var p := fposmod(s, PERIOD)
	for b in BRIDGES:
		if p > b[0] and p < b[1]:
			return smoothstep(0.0, 24.0, minf(p - b[0], b[1] - p))
	return 0.0

static func on_bridge(s: float) -> bool:
	if linked:
		return false
	var p := fposmod(s, PERIOD)
	for b in BRIDGES:
		if p > b[0] and p < b[1]:
			return true
	return false

static func in_tunnel(s: float) -> bool:
	if linked:
		return false
	var p := fposmod(s, PERIOD)
	return p >= TUNNEL[0] and p <= TUNNEL[1]

# 0..1, fades in just inside the portals
static func tunnel_w(s: float) -> float:
	if linked:
		return 0.0
	var p := fposmod(s, PERIOD)
	if p < TUNNEL[0] or p > TUNNEL[1]:
		return 0.0
	return smoothstep(0.0, 12.0, minf(p - TUNNEL[0], TUNNEL[1] - p))

# signed distance to the nearest plaza centre (large if none)
static func plaza_ds(s: float) -> float:
	var p := fposmod(s, PERIOD)
	for c in PLAZAS:
		if absf(p - c) < 80.0:
			return p - c
	return 1000.0

static func plaza_push(s: float) -> float:
	return 9.0 * (1.0 - smoothstep(10.0, PLAZA_R, absf(plaza_ds(s))))

static func half_w(s: float) -> float:
	if linked and s < 0.0:
		return lerpf(6.0, HALF_W, smoothstep(-20.0, 0.0, s))
	return HALF_W + plaza_push(s)

# lateral position of a lane (signed), bent around the plaza islands
static func lane_u(s: float, side: float, lane: float) -> float:
	var idx := clampf(lane, 0.0, 1.0)
	return side * (lerpf(LANES[0], LANES[1], idx) + plaza_push(s))

static func _relief(biome: int, s: float, u: float, d: float) -> float:
	var n := noise().get_noise_2d(u, s)
	match biome:
		CITY:
			return smoothstep(95.0, 260.0, d) * (8.0 + ridge(u, s) * 40.0 + n * 6.0)
		MOUNTAIN:
			var peak := ridge(u, s)
			var far := smoothstep(35.0, 190.0, d) * (peak * peak * 105.0)
			if u > 0.0:   # deep valley with a river on one side
				return -smoothstep(3.0, 30.0, d) * 17.0 + smoothstep(55.0, 190.0, d) * 20.0 + far + n * 5.0 * smoothstep(3.0, 20.0, d)
			return smoothstep(2.5, 34.0, d) * (15.0 + n * 16.0) + far
		COAST:
			if u > 0.0:   # beach, then open sea
				var drop := road_y(-s) - SEA_Y
				return -smoothstep(2.0, 24.0, d) * (drop - 0.8) - smoothstep(26.0, 75.0, d) * 9.0 + n * 1.2 * smoothstep(3.0, 14.0, d)
			# stepped cliffs inland
			var h := smoothstep(5.0, 60.0, d) * (18.0 + n * 20.0)
			var step_h := h / 7.0
			h = (floorf(step_h) + smoothstep(0.6, 1.0, step_h - floorf(step_h))) * 7.0
			return h + smoothstep(70.0, 220.0, d) * ridge(u, s) * 45.0
		_:
			var dune := absf(sin(u * 0.045 + n * 3.0) * sin(s * 0.022 + u * 0.01))
			var soft := smoothstep(6.0, 48.0, d) * (dune * 6.0 + n * 4.0)
			# flat topped mesas further out
			var mesa := smoothstep(0.60, 0.68, ridge(u * 0.8 + 900.0, s * 0.8))
			var tier := smoothstep(0.74, 0.79, ridge(u * 0.8 + 900.0, s * 0.8))
			return soft + smoothstep(45.0, 80.0, d) * (mesa * 30.0 + tier * 16.0)

# height of the landscape. With `bare` false the road area is kept at road level.
static func terrain_y(s: float, u: float) -> float:
	var base := road_y(-s)
	var d := absf(u) - half_w(s)
	var h := base - 0.12
	if d > 0.5:
		var w := biome_weights(s)
		for b in range(4):
			if w[b] > 0.001:
				h += w[b] * _relief(b, s, u, d)
	if in_tunnel(s):
		var roof := base + 12.0 + noise().get_noise_2d(u * 2.0, s * 2.0) * 7.0 + 14.0 * smoothstep(10.0, 80.0, absf(u))
		h = maxf(h, roof)
	var bw := bridge_w(s)
	if bw > 0.0:
		var cut := bw * (1.0 - smoothstep(140.0, 300.0, absf(u)))
		h = lerpf(h, minf(h, base - 27.0 + noise().get_noise_2d(u * 3.0, s * 3.0) * 6.0), cut)
	return h

# what the car actually stands on
static func ground_y(x: float, z: float) -> float:
	if linked and z > 0.0:
		return 0.0
	var s := -z
	var u := x - road_x(z)
	var hw := half_w(s)
	if absf(u) <= hw + 0.5 or on_bridge(s) or in_tunnel(s):
		return road_y(z)
	return terrain_y(s, u) + 0.12 * clampf((absf(u) - hw - 0.5) * 2.0, 0.0, 1.0)

# how far the car may stray from the road centre: x = left limit, y = right limit
static func limits(s: float) -> Vector2:
	if linked and s < 0.0:
		return Vector2(-7.5, 8.2)   # station street, curb to curb
	var hw := half_w(s)
	if on_bridge(s) or in_tunnel(s):
		return Vector2(-hw + 0.1, hw - 0.1)
	match biome_at(s):
		CITY:
			return Vector2(-hw - 30.0, hw + 30.0)
		MOUNTAIN:
			return Vector2(-hw - 0.6, hw + 0.6)
		COAST:
			return Vector2(-hw - 4.0, hw + 0.6)
	return Vector2(-hw - 40.0, hw + 40.0)

static func point(s: float, u: float, y_off: float = 0.0) -> Vector3:
	return Vector3(road_x(-s) + u, road_y(-s) + y_off, -s)

# traffic light state at time t: 0 green, 1 yellow, 2 red
static func light_state(plaza_s: float, t: float) -> int:
	var p := fposmod(t + plaza_s * 0.037, 26.0)
	if p < 14.0:
		return 0
	if p < 17.0:
		return 1
	return 2
