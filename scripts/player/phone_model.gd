class_name PhoneModel
extends Node3D
## In-hand phone (scene: scenes/player/phone.tscn). Child of a BoneAttachment3D on Hand_R.
## Tune here only: size and grip, no code changes needed.

const MODEL_HEIGHT := 0.1576  ## phone.glb height in meters

@export var height_m: float = 0.26  ## on-screen size (a bit bigger than real so it reads from the 3rd-person camera)
@export var grip_forward: float = 0.09  ## phone center beyond the wrist, along the fingers
@export var grip_out: float = 0.035  ## phone center in front of the palm (toward the face)
@export var grip_side: float = 0.0


## grip = hand-bone-space basis from PhoneArmModifier.grip_basis().
func mount(grip: Basis, size_mult: float = 1.0) -> void:
	var s := height_m * size_mult / MODEL_HEIGHT
	transform = Transform3D(grip.scaled(Vector3.ONE * s), grip.y * grip_forward + grip.z * grip_out + grip.x * grip_side)
