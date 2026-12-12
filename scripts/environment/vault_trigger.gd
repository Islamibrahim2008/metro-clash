class_name VaultTrigger
extends Area3D
## Vault zone over a low obstacle (crate, barrier, turnstile). Place the node at the obstacle centre ON THE FLOOR.
## Local Z is the vault direction (both ways). Player presses jump inside the zone, moving along Z.
## Box covers obstacle + ~0.5 m approach on both sides. landing_distance must clear the obstacle's half thickness.

@export var size: Vector3 = Vector3(2.0, 1.2, 2.0)
@export var landing_distance: float = 1.3


func _ready() -> void:
	add_to_group("vault_zones")
	collision_layer = 0
	collision_mask = 2  # layer 2 = player
	monitoring = true
	if find_children("*", "CollisionShape3D", false, false).is_empty():
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		cs.position.y = size.y * 0.5
		add_child(cs)


## Landing point for a player at `from` moving along `dir`, or null if this zone doesn't apply.
func landing_for(from: Vector3, dir: Vector3) -> Variant:
	var z := global_transform.basis.z.normalized()
	var d := dir.dot(z)
	if absf(d) < 0.35:
		return null
	var s := signf(d)
	if (from - global_position).dot(z * s) > 0.2:
		return null  # already past the middle
	var rel := from - global_position
	var lateral := rel - z * rel.dot(z)
	lateral.y = 0.0
	return global_position + lateral + z * s * landing_distance
