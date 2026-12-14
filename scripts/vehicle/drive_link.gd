class_name DriveLink
extends RefCounted
## Hand-off between the walking game and the Ring Road driving scene.
## No autoload needed: the data rides on the root node, the black fade layer lives on the root too
## so it survives the scene change.

const RING_ROAD := "res://scenes/levels/ring_road.tscn"
const KEY_GO := "drive_handoff"
const KEY_BACK := "drive_return"
const FADE_NODE := "DriveFade"

## data: return_scene (String), hour (float, optional)
static func start_drive(tree: SceneTree, data: Dictionary) -> void:
	tree.root.set_meta(KEY_GO, data)
	tree.change_scene_to_file(RING_ROAD)

static func take_handoff(tree: SceneTree) -> Dictionary:
	return _take(tree, KEY_GO)

static func return_to(tree: SceneTree, data: Dictionary) -> void:
	var path := String(data.get("return_scene", ""))
	if path == "":
		return
	tree.root.set_meta(KEY_BACK, data)
	tree.change_scene_to_file(path)

static func take_return(tree: SceneTree) -> Dictionary:
	return _take(tree, KEY_BACK)

static func _take(tree: SceneTree, key: String) -> Dictionary:
	if not tree.root.has_meta(key):
		return {}
	var d: Dictionary = tree.root.get_meta(key)
	tree.root.remove_meta(key)
	return d

static func _rect(tree: SceneTree, create: bool) -> ColorRect:
	var l := tree.root.get_node_or_null(FADE_NODE) as CanvasLayer
	if l == null:
		if not create:
			return null
		l = CanvasLayer.new()
		l.name = FADE_NODE
		l.layer = 128
		var r := ColorRect.new()
		r.name = "Rect"
		r.color = Color.BLACK
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		r.modulate.a = 0.0
		l.add_child(r)
		tree.root.add_child(l)
	return l.get_node("Rect") as ColorRect

## Fade the black layer to alpha (1 = black). Await the returned signal.
static func fade(tree: SceneTree, alpha: float, t: float) -> Signal:
	var r := _rect(tree, alpha > 0.0)
	if r == null:
		return tree.create_timer(0.01).timeout
	var tw := tree.create_tween()
	tw.tween_property(r, "modulate:a", alpha, t)
	return tw.finished
