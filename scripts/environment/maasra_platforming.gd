class_name MaasraPlatforming
extends Node3D
## WORLD: platforming + combat-space props for the Maasra surface platform (from resources/level_plans/maasara.json).
## Plan (px,pz) -> world via MaasraDressing.P. Everything is built at runtime (nothing saved in the scene).
## Owner: local on every peer (static geometry, no netcode). Collision: layer 1 (world), mask 0.
## Uses: VaultTrigger (vault_trigger.gd), existing Pipe_A2 from MaasraDressing (hang pipe, y 2.5, plan x 29.5..35.5).

const GATES_X := [3.0, 4.2, 5.4]          ## ticket gates (vault), plan x
const GATES_Z := -2.5
const LEDGES := [                          ## name, plan x, top y  (stairs up to Pipe_A2 on the back wall)
	["Ledge_A2_01", 27.4, 1.0],
	["Ledge_A2_02", 29.0, 2.0],
]
const LEDGE_Z := -9.9
const LEDGE_W := 1.6
const LEDGE_D := 1.6
const PILLARS_X := [52.0, 57.0, 61.0]     ## A3 edge pillars (catenary poles), plan x

var _m_crate: StandardMaterial3D
var _m_stone: StandardMaterial3D
var _m_metal: StandardMaterial3D


func _ready() -> void:
	_m_crate = _flat(Color(0.6, 0.42, 0.25))
	_m_stone = _flat(Color(0.5, 0.48, 0.44))
	_m_metal = _flat(Color(0.45, 0.47, 0.5))
	# ticket gates: low obstacle, vault along world X (the flow direction)
	for i in GATES_X.size():
		_gate("VaultGate_%02d" % (i + 1), MaasraDressing.P(GATES_X[i], GATES_Z))
	# A1: two stacked crates against the back wall = high ground
	_block("Crate_A1_01", MaasraDressing.P(21.5, -9.7), Vector3(2.2, 1.1, 2.0), 0.0, _m_crate)
	_block("Crate_A1_02", MaasraDressing.P(21.5, -9.7), Vector3(1.6, 1.1, 1.6), 1.1, _m_crate)
	# A2: ledge steps leading to the hang pipe
	for l in LEDGES:
		_block(l[0], MaasraDressing.P(l[1], LEDGE_Z), Vector3(LEDGE_W, l[2], LEDGE_D), 0.0, _m_stone)
	# A2: vending machine (static for now; push/tip = suggestion for DEV)
	_block("Vending_A2_01", MaasraDressing.P(33.0, -9.9), Vector3(1.0, 1.9, 0.8), 0.0, _flat(Color(0.75, 0.18, 0.18)))
	# A3: pillars on the edge (never in the camera lane) + one crate
	for i in PILLARS_X.size():
		_block("Pillar_A3_%02d" % (i + 1), MaasraDressing.P(PILLARS_X[i], -10.3), Vector3(0.6, 3.4, 0.6), 0.0, _m_metal)
	_block("Crate_A3_01", MaasraDressing.P(55.0, -9.0), Vector3(1.6, 1.0, 1.6), 0.0, _m_crate)


func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	return m


## Solid box standing on `base_y` (floor top = 0). pos = world XZ centre.
func _block(nm: String, pos: Vector3, size: Vector3, base_y: float, mat: Material) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = nm
	b.collision_layer = 1
	b.collision_mask = 0
	b.position = Vector3(pos.x, base_y + size.y * 0.5, pos.z)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	b.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	add_child(b)
	return b


func _gate(nm: String, pos: Vector3) -> void:
	# obstacle: thin in X (0.5), long in Z (2.4); player vaults along X
	_block(nm, pos, Vector3(0.5, 1.0, 2.4), 0.0, _m_metal)
	var vt := VaultTrigger.new()
	vt.name = nm + "_Vault"
	vt.size = Vector3(2.6, 1.2, 2.0)
	vt.landing_distance = 1.3
	vt.position = pos
	vt.rotation_degrees.y = 90.0  # local Z -> world X
	add_child(vt)
