extends Control
## Camera app page: a SubViewport with its own Camera3D looking into the game world (no HUD in photos).
## Hold RMB to aim, tap the shutter to save a PNG into user://gallery/.

signal photo_saved(path: String)

const GALLERY_DIR := "user://gallery"

var eye_height: float = 1.55  ## lens height above the player's feet
var lens_forward: float = 0.5  ## lens pushed forward so the own head / arm stay out of the shot
var pitch_offset_deg: float = 20.0  ## cancels the game camera's default downward pitch
var fov: float = 70.0
var selfie_dist: float = 1.15  ## front lens distance from the Head bone
var selfie_side: float = 0.14  ## front lens offset toward his right (the phone hand)
var selfie_fov: float = 63.0
var selfie_light: float = 0.55  ## soft fill light on the face (stations are dark)
var selfie: bool = false

var _player: Player
var _vp: SubViewport
var _cam: Camera3D
var _fill: OmniLight3D
var _sk: Skeleton3D
var _flash: ColorRect
var _toast: Label
var _busy: bool = false
var _active: bool = false


func setup(sz: Vector2, k: float, player: Player) -> void:
	_player = player
	size = sz
	var bar_h := int(76.0 * k)
	var view := Vector2(sz.x, sz.y - bar_h)

	_vp = SubViewport.new()
	_vp.size = Vector2i(view)
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_cam = Camera3D.new()
	_cam.fov = fov
	_cam.near = 0.25
	_cam.cull_mask = 0xFFFFF & ~(1 << 19)  # layer 20 = in-hand phone, never in photos
	_vp.add_child(_cam)
	_fill = OmniLight3D.new()
	_fill.omni_range = 2.2
	_fill.light_color = Color(1.0, 0.93, 0.85)
	_fill.visible = false
	_vp.add_child(_fill)

	var tr := TextureRect.new()
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.texture = _vp.get_texture()
	tr.size = view
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)

	_flash = ColorRect.new()
	_flash.size = view
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.modulate.a = 0.0
	add_child(_flash)

	_toast = Label.new()
	_toast.size = Vector2(sz.x, 30.0 * k)
	_toast.position = Vector2(0.0, view.y - 34.0 * k)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", int(14.0 * k))
	_toast.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_toast.modulate.a = 0.0
	add_child(_toast)

	var d := 64.0 * k
	var shutter := PhoneIcon.new("ctl_shutter", Color(0, 0, 0, 0), 0.0)
	shutter.size = Vector2(d, d)
	shutter.position = Vector2((sz.x - d) * 0.5, view.y + (bar_h - d) * 0.5)
	shutter.pressed.connect(take_photo)
	add_child(shutter)
	var flip := PhoneIcon.new("ctl_flip", Color(1, 1, 1, 0.12), 14.0 * k)
	flip.size = Vector2(52.0 * k, 52.0 * k)
	flip.position = Vector2(sz.x - 62.0 * k, view.y + (bar_h - flip.size.y) * 0.5)
	flip.pressed.connect(func() -> void: selfie = not selfie)
	add_child(flip)


func is_selfie() -> bool:
	return _active and selfie


func open_app() -> void:
	if _player == null:
		return
	_active = true
	_vp.world_3d = _player.get_world_3d()
	_update_lens()
	_cam.current = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func close_app() -> void:
	_active = false
	if _fill != null:
		_fill.visible = false
	if _vp != null:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:
	if not _active:
		return
	_update_lens()
	# Standing still: turn Islam toward what he is shooting.
	if Vector2(_player.velocity.x, _player.velocity.z).length() < 0.2:
		var v := _player.visuals
		var face := _player.cam_pivot.rotation.y + (0.0 if selfie else PI)
		v.rotation.y = lerp_angle(v.rotation.y, face, clampf(10.0 * delta, 0.0, 1.0))


## World position of the Head bone, so framing doesn't depend on how the model is offset in the scene.
func _head_position() -> Vector3:
	if _sk == null:
		_sk = _player.model.find_child("Skeleton3D", true, false) as Skeleton3D
	if _sk != null:
		var i := _sk.find_bone("Head")
		if i >= 0:
			return _sk.global_transform * _sk.get_bone_global_pose(i).origin
	return _player.global_position + Vector3.UP * eye_height


## Front camera: in front of the face, RMB up/down raises or lowers it. Stops at walls (layer 1).
func _update_selfie_lens() -> void:
	var b := Basis(Vector3.UP, _player.visuals.rotation.y)  # +Z = his forward, +X = his left
	var head := _head_position()
	var lift := clampf(0.14 - (_player.spring_arm.rotation.x + deg_to_rad(pitch_offset_deg)) * 0.6, -0.3, 0.6)
	var pos := head + b.z * selfie_dist - b.x * selfie_side + Vector3.UP * lift
	var q := PhysicsRayQueryParameters3D.create(head, pos, 1)
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(q)
	var near := 0.2
	if not hit.is_empty():
		var p: Vector3 = hit["position"]
		pos = p.lerp(head, 0.1)
		near = 0.05
	_cam.near = near
	_cam.fov = selfie_fov
	_cam.look_at_from_position(pos, head + b.x * 0.04 + Vector3.UP * 0.02, Vector3.UP)
	_fill.light_energy = selfie_light
	_fill.global_position = pos + Vector3.UP * 0.2


func _update_lens() -> void:
	_fill.visible = selfie
	if selfie:
		_update_selfie_lens()
		return
	_cam.near = 0.25
	_cam.fov = fov
	var yaw := _player.cam_pivot.rotation.y
	var pitch := _player.spring_arm.rotation.x + deg_to_rad(pitch_offset_deg)
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var pos := _player.global_position + Vector3.UP * eye_height + fwd * lens_forward
	_cam.global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), pos)


func take_photo() -> void:
	if _busy or not _active:
		return
	_busy = true
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(GALLERY_DIR)
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "")
	var path := "%s/IMG_%s_%03d.png" % [GALLERY_DIR, stamp, Time.get_ticks_msec() % 1000]
	var ok := img != null and img.save_png(path) == OK
	_flash.modulate.a = 1.0
	create_tween().tween_property(_flash, "modulate:a", 0.0, 0.25)
	_toast.text = "الصورة اتحفظت" if ok else "الصورة متحفظتش"
	_toast.modulate.a = 1.0
	create_tween().tween_property(_toast, "modulate:a", 0.0, 0.4).set_delay(1.0)
	if ok:
		photo_saved.emit(path)
	_busy = false
