class_name InteractiveScreen3D
extends Node3D

const SCREEN_NORMAL := Vector3(-0.5, 0.0, -0.8660254)
const SCREEN_SIZE := Vector2(2.527, 1.500)
const VP_LOGICAL_SIZE := Vector2i(1280, 760)
const VP_SIZE := Vector2i(1920, 1140)
const SURFACE_OFFSET: float = 0.006
const FOCUS_DISTANCE: float = 1.84
const FOCUS_FOV: float = 52.0

var screen_center := Vector3.ZERO
var screen_right := Vector3.ZERO
var screen_normal := Vector3.ZERO
var floor_y: float = 0.0
var focus_cam_pos := Vector3.ZERO
var focus_cam_rot := Vector3.ZERO
var focus_cam_fov: float = FOCUS_FOV

var sub_viewport: SubViewport
var screen_mesh: MeshInstance3D
var modal: Control
var _screen_mat: StandardMaterial3D
var booted: bool = false
var is_focused: bool = false
var is_fullscreen_2d: bool = false

var _settle_frames: int = 0
var _reveal_delay: int = 0
var _mouse_down_inside: bool = false
var _hover_sent_outside: bool = true
var _last_vp_pos := Vector2.ZERO


func setup(p_name: String, raw_center: Vector3, p_floor_y: float, p_modal: Control) -> void:
	name = p_name
	screen_normal = SCREEN_NORMAL.normalized()
	screen_right = Vector3.UP.cross(screen_normal).normalized()
	screen_center = raw_center + screen_normal * SURFACE_OFFSET
	floor_y = p_floor_y
	modal = p_modal

	var basis := Basis(screen_right, Vector3.UP, screen_normal)
	transform = Transform3D(basis, screen_center)

	focus_cam_pos = screen_center + screen_normal * FOCUS_DISTANCE
	# Camera looks along -Z, rotated by Y to align with -screen_normal (+0.5, 0, +0.8660254)
	focus_cam_rot = Vector3(0.0, atan2(screen_normal.x, screen_normal.z), 0.0)
	focus_cam_fov = FOCUS_FOV

	sub_viewport = SubViewport.new()
	sub_viewport.name = p_name + "_Viewport"
	sub_viewport.size = VP_SIZE
	sub_viewport.size_2d_override = VP_LOGICAL_SIZE
	sub_viewport.size_2d_override_stretch = true
	sub_viewport.transparent_bg = false
	sub_viewport.disable_3d = true
	sub_viewport.handle_input_locally = true
	sub_viewport.gui_embed_subwindows = true
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(sub_viewport)

	var quad := QuadMesh.new()
	quad.size = SCREEN_SIZE

	_screen_mat = StandardMaterial3D.new()
	_screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_screen_mat.disable_fog = true
	_screen_mat.albedo_texture = sub_viewport.get_texture()
	_screen_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_screen_mat.cull_mode = BaseMaterial3D.CULL_BACK
	apply_weather_tint(0)

	screen_mesh = MeshInstance3D.new()
	screen_mesh.name = p_name + "_Quad"
	screen_mesh.mesh = quad
	screen_mesh.material_override = _screen_mat
	screen_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	screen_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen_mesh.visible = false
	add_child(screen_mesh)


func apply_weather_tint(weather_idx: int) -> void:
	if _screen_mat == null:
		return
	match weather_idx:
		1: # Dusk
			_screen_mat.albedo_color = Color(0.64, 0.61, 0.57, 1.0)
		2: # Rain
			_screen_mat.albedo_color = Color(0.60, 0.61, 0.63, 1.0)
		3: # Night
			_screen_mat.albedo_color = Color(0.50, 0.51, 0.54, 1.0)
		_: # Sunny
			_screen_mat.albedo_color = Color(0.68, 0.68, 0.68, 1.0)


static func get_2d_weather_modulate(weather_idx: int) -> Color:
	match weather_idx:
		1: # Dusk
			return Color(0.95, 0.92, 0.88, 1.0)
		2: # Rain
			return Color(0.91, 0.92, 0.94, 1.0)
		3: # Night
			return Color(0.80, 0.81, 0.84, 1.0)
		_: # Sunny
			return Color(1.00, 1.00, 1.00, 1.0)


func get_projected_screen_rect(cam: Camera3D) -> Rect2:
	var half_w := SCREEN_SIZE.x * 0.5
	var half_h := SCREEN_SIZE.y * 0.5
	var tl_w := screen_center - screen_right * half_w + Vector3.UP * half_h
	var br_w := screen_center + screen_right * half_w - Vector3.UP * half_h
	var tl_s := cam.unproject_position(tl_w)
	var br_s := cam.unproject_position(br_w)
	return Rect2(tl_s, br_s - tl_s)


func boot_preview() -> void:
	if booted or modal == null:
		return
	if DisplayServer.get_name() == "headless":
		return
	_boot_internal(false)


func ensure_booted() -> void:
	if booted or modal == null:
		return
	_boot_internal(true)


func _boot_internal(load_ai: bool) -> void:
	booted = true
	_mount_modal_in_viewport()
	modal.set("interaction_active", false)
	modal.call("open_game", load_ai)
	_reveal_delay = 2
	request_refresh(5)


func request_refresh(frames: int = 4) -> void:
	if sub_viewport == null:
		return
	_settle_frames = maxi(_settle_frames, frames)
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func set_focused(focused: bool) -> void:
	ensure_booted()
	_reveal_delay = 0
	if screen_mesh != null:
		screen_mesh.visible = true
	is_focused = focused
	_mouse_down_inside = false
	_hover_sent_outside = true
	if modal != null:
		if focused and modal.has_method("ensure_weights_loaded"):
			modal.call("ensure_weights_loaded")
		modal.set("interaction_active", focused)
	if focused:
		if not is_fullscreen_2d and sub_viewport != null:
			sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	else:
		request_refresh(4)


func set_fullscreen_2d(on: bool, ui_parent: Control) -> void:
	if modal == null or ui_parent == null:
		return
	ensure_booted()
	if is_fullscreen_2d == on:
		return
	is_fullscreen_2d = on
	modal.set("suppress_exit_dispose", true)
	if on:
		modal.reparent(ui_parent, false)
		modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		modal.call("set_embedded_mode", false)
		modal.visible = true
		modal.set("interaction_active", is_focused)
		if sub_viewport != null:
			sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		_mount_modal_in_viewport()
		modal.visible = true
		modal.set("interaction_active", is_focused)
		if is_focused and sub_viewport != null:
			sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		else:
			request_refresh(4)
	modal.set("suppress_exit_dispose", false)


func _mount_modal_in_viewport() -> void:
	if modal == null or sub_viewport == null:
		return
	modal.set("suppress_exit_dispose", true)
	if modal.get_parent() != sub_viewport:
		if modal.get_parent() != null:
			modal.reparent(sub_viewport, false)
		else:
			sub_viewport.add_child(modal)
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.call("set_embedded_mode", true)
	modal.call_deferred("set_embedded_mode", true)
	modal.set("suppress_exit_dispose", false)


func _process(_delta: float) -> void:
	if sub_viewport == null:
		return
	if _reveal_delay > 0:
		_reveal_delay -= 1
		if _reveal_delay == 0 and screen_mesh != null:
			screen_mesh.visible = true
	if is_focused and not is_fullscreen_2d:
		if sub_viewport.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
			sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		return
	if _settle_frames > 0:
		_settle_frames -= 1
		if _settle_frames == 0:
			sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func forward_mouse(event: InputEventMouse, cam: Camera3D) -> bool:
	if not booted or sub_viewport == null or cam == null or is_fullscreen_2d:
		return false
	var ray_orig := cam.project_ray_origin(event.position)
	var ray_dir := cam.project_ray_normal(event.position)
	var denom := ray_dir.dot(screen_normal)
	if denom >= -1e-5:
		return _handle_outside_mouse(event, Vector2(-10.0, -10.0))
	var t := (screen_center - ray_orig).dot(screen_normal) / denom
	if t <= 0.05:
		return _handle_outside_mouse(event, Vector2(-10.0, -10.0))
	var hit := ray_orig + ray_dir * t
	var rel := hit - screen_center
	var u := rel.dot(screen_right) / SCREEN_SIZE.x + 0.5
	var v := 0.5 - rel.dot(Vector3.UP) / SCREEN_SIZE.y
	if u < 0.0 or u > 1.0 or v < 0.0 or v > 1.0:
		var clamped := Vector2(clampf(u, 0.0, 1.0) * float(VP_LOGICAL_SIZE.x), clampf(v, 0.0, 1.0) * float(VP_LOGICAL_SIZE.y))
		return _handle_outside_mouse(event, clamped)

	var vp_pos := Vector2(u * float(VP_LOGICAL_SIZE.x), v * float(VP_LOGICAL_SIZE.y))
	var ev := event.duplicate() as InputEventMouse
	ev.position = vp_pos
	ev.global_position = vp_pos
	if ev is InputEventMouseMotion:
		(ev as InputEventMouseMotion).relative = vp_pos - _last_vp_pos
		_hover_sent_outside = false
	elif ev is InputEventMouseButton:
		_mouse_down_inside = (ev as InputEventMouseButton).pressed
		_hover_sent_outside = false
	_last_vp_pos = vp_pos
	sub_viewport.push_input(ev, true)
	return true


func _handle_outside_mouse(event: InputEventMouse, fallback_pos: Vector2) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed and _mouse_down_inside:
			var ev := mb.duplicate() as InputEventMouseButton
			ev.position = fallback_pos
			ev.global_position = fallback_pos
			_mouse_down_inside = false
			sub_viewport.push_input(ev, true)
			return true
	elif event is InputEventMouseMotion:
		if _mouse_down_inside:
			var ev_d := event.duplicate() as InputEventMouseMotion
			ev_d.position = fallback_pos
			ev_d.global_position = fallback_pos
			ev_d.relative = fallback_pos - _last_vp_pos
			_last_vp_pos = fallback_pos
			sub_viewport.push_input(ev_d, true)
			return true
		if not _hover_sent_outside:
			var ev_o := event.duplicate() as InputEventMouseMotion
			ev_o.position = Vector2(-10.0, -10.0)
			ev_o.global_position = Vector2(-10.0, -10.0)
			ev_o.relative = Vector2.ZERO
			_hover_sent_outside = true
			sub_viewport.push_input(ev_o, true)
	return false


func forward_key(event: InputEventKey) -> void:
	if not booted or sub_viewport == null or is_fullscreen_2d:
		return
	var ev := event.duplicate() as InputEventKey
	sub_viewport.push_input(ev, true)


func _exit_tree() -> void:
	if _screen_mat != null:
		_screen_mat.albedo_texture = null
