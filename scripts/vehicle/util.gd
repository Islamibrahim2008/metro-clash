extends RefCounted

const CAR_PATH := "res://assets/models/highway/car_sedan.glb"
const BUILDING_PATHS := [
	"res://assets/models/highway/building_01.glb",
	"res://assets/models/highway/building_02.glb",
	"res://assets/models/highway/building_03.glb",
	"res://assets/models/highway/building_04.glb",
	"res://assets/models/highway/building_05.glb",
	"res://assets/models/highway/building_06.glb",
	"res://assets/models/highway/building_07.glb",
	"res://assets/models/highway/building_08.glb",
	"res://assets/models/highway/building_09.glb",
	"res://assets/models/highway/building_10.glb",
]

static func setup_input() -> void:
	# actions live in project.godot (Input Map); only build them when running standalone
	if InputMap.has_action("accelerate") and not InputMap.action_get_events("accelerate").is_empty():
		return
	var keys := {
		"accelerate": [KEY_W, KEY_UP],
		"brake": [KEY_S, KEY_DOWN],
		"steer_left": [KEY_A, KEY_LEFT],
		"steer_right": [KEY_D, KEY_RIGHT],
		"handbrake": [KEY_SPACE],
		"toggle_cam": [KEY_C],
		"reset_car": [KEY_R],
		"toggle_lights": [KEY_L],
		"cruise": [KEY_Q],
		"time_skip": [KEY_T],
		"flip_model": [KEY_F],
		"traffic_toggle": [KEY_V],
		"assists_cycle": [KEY_G],
		"trans_toggle": [KEY_M],
		"shift_up": [KEY_SHIFT, KEY_E],
		"shift_down": [KEY_CTRL, KEY_Z],
		"toggle_abs": [KEY_1],
		"toggle_tcs": [KEY_2],
		"toggle_steer_assist": [KEY_3],
		"toggle_brake_assist": [KEY_4],
		"weather_cycle": [KEY_N],
		"quality_cycle": [KEY_O],
		"next_biome": [KEY_B],
	}
	for action in keys.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		for k in keys[action]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)
	_joy_axis("accelerate", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_joy_axis("brake", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_joy_axis("steer_left", JOY_AXIS_LEFT_X, -1.0)
	_joy_axis("steer_right", JOY_AXIS_LEFT_X, 1.0)
	_joy_btn("handbrake", JOY_BUTTON_A)
	_joy_btn("cruise", JOY_BUTTON_Y)
	_joy_btn("toggle_cam", JOY_BUTTON_X)
	_joy_btn("reset_car", JOY_BUTTON_BACK)
	_joy_btn("shift_up", JOY_BUTTON_RIGHT_SHOULDER)
	_joy_btn("shift_down", JOY_BUTTON_LEFT_SHOULDER)
	_joy_btn("trans_toggle", JOY_BUTTON_DPAD_UP)
	_joy_btn("assists_cycle", JOY_BUTTON_DPAD_DOWN)

static func _joy_axis(action: String, axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	InputMap.action_add_event(action, e)

static func _joy_btn(action: String, button: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)

# AABB of all meshes under a node (in the node's parent space)
static func calc_aabb(n: Node, xf: Transform3D = Transform3D.IDENTITY) -> AABB:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	var res := AABB()
	var has := false
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		res = t * (n as MeshInstance3D).mesh.get_aabb()
		has = true
	for c in n.get_children():
		var a := calc_aabb(c, t)
		if a.size != Vector3.ZERO:
			if has:
				res = res.merge(a)
			else:
				res = a
				has = true
	return res

# The car model is long on X (front assumed +X). Rotated so the front faces -Z.
# Press F in game to flip it if the car looks like it drives backwards.
static func make_car_model(length: float, bottom_y: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Flip"
	if not ResourceLoader.exists(CAR_PATH):
		holder.add_child(_placeholder_car(bottom_y))
		return holder
	var model := (load(CAR_PATH) as PackedScene).instantiate() as Node3D
	var raw := calc_aabb(model)
	var s := length / raw.size.x
	model.scale = Vector3.ONE * s
	model.rotation.y = -PI * 0.5
	var bb := calc_aabb(model)
	var c := bb.get_center()
	model.position = Vector3(-c.x, bottom_y - bb.position.y, -c.z)
	holder.add_child(model)
	return holder

static func tint(root: Node, color: Color) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var m := mi.get_active_material(s) as BaseMaterial3D
				if m != null:
					var d := m.duplicate() as BaseMaterial3D
					d.albedo_color = m.albedo_color * color
					mi.set_surface_override_material(s, d)
	for c in root.get_children():
		tint(c, color)

# glossy clear-coated paint so the car picks up sky, street lamps and reflections
static func paint(root: Node, color: Color) -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var m := mi.get_active_material(s) as BaseMaterial3D
				if m != null:
					var d := m.duplicate() as BaseMaterial3D
					d.albedo_color = m.albedo_color * color
					d.roughness = minf(d.roughness, 0.28)
					d.metallic = maxf(d.metallic, 0.3)
					d.clearcoat_enabled = true
					d.clearcoat = 1.0
					d.clearcoat_roughness = 0.04
					mi.set_surface_override_material(s, d)
	for c in root.get_children():
		paint(c, color)

# simple stand-in, used only if the car model file is missing
static func _placeholder_car(bottom_y: float) -> Node3D:
	var root := Node3D.new()
	var body := StandardMaterial3D.new()
	body.albedo_color = Color(0.6, 0.02, 0.02)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.02, 0.025, 0.03)
	dark.roughness = 0.15
	var parts := [[Vector3(1.85, 0.55, 4.5), Vector3(0, 0.62, 0), body], [Vector3(1.65, 0.5, 2.2), Vector3(0, 1.12, 0.25), dark],
		[Vector3(1.6, 0.08, 1.5), Vector3(0, 1.4, 0.35), body]]
	for sx in [-0.85, 0.85]:
		for sz in [-1.45, 1.45]:
			parts.append([Vector3(0.28, 0.66, 0.66), Vector3(sx, 0.33, sz), dark])
	for p in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[0]
		bm.material = p[2]
		mi.mesh = bm
		mi.position = p[1] + Vector3(0, bottom_y, 0)
		root.add_child(mi)
	return root
