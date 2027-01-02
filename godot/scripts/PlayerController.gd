class_name PlayerController
extends Node3D

@export var camera: Camera3D
@export var weather: WeatherAtmosphere
@export var campus_loader: CampusLoader
@export var campus_world: CampusWorld
@export var campus_ui: Node

const DEFAULT_FOV: float = 64.0
const MIN_FOV: float = 18.0
const MAX_FOV: float = 75.0
const FOV_WHEEL_STEP: float = 2.5
const MOUSE_SENS: float = 0.0024
const ARROW_TURN_SPEED: float = 1.85
const XIM_KEY_GRACE: float = 0.052
const XIM_SHIFT_GRACE: float = 0.068
const TRACKED_MOVE_KEYS: Array[Key] = [
	KEY_W, KEY_A, KEY_S, KEY_D,
	KEY_SPACE, KEY_E, KEY_Q, KEY_CTRL,
	KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN,
]

var avatar: Dictionary = {
	"pos": Vector3(0.0, 1.47, 0.0),
	"pre_seat_pos": Vector3(0.0, 1.47, 0.0),
	"yaw": 0.0,
	"pitch": -0.012,
	"move_speed": 0.0,
	"walk_phase": 0.0,
	"first_person": true,
	"fly_mode": false,
	"seated": false,
	"seat_index": -1,
	"riding_lift": false,
	"active_lift_index": -1,
}

var mouse_sens_scale: float = 1.0
var invert_y: bool = false
var base_fov: float = DEFAULT_FOV
var third_person_dist: float = 3.85
var current_view: int = -1
var place_name: String = "状元桥"
var collected_sites := PackedByteArray()
var current_prompt: Dictionary = {"text": "", "kind": 0, "target_index": -1}
var toast_text: String = ""
var _toast_timer: float = 0.0
var _footprint_timer: float = 0.0

var mouse_captured: bool = false
var _fps_smooth: float = 60.0
var _frame_ms_smooth: float = 16.67

var _qa_shots: Array = []
var _qa_shot_idx: int = -1
var _qa_pending_start: bool = false
var _qa_boot_frames: int = 0
var _qa_shot_failed: bool = false
var _qa_frames_waited: int = 0
var _qa_warmup_frames: int = 12
var _qa_target_frames: int = 60
var _qa_measure_start_usec: int = 0
var _qa_measure_frames: int = 0
var _qa_max_frame_ms: float = 0.0
var _qa_trans_max_ms: float = 0.0
var _qa_trans_over16: int = 0
var _qa_trans_frames: int = 0
var _qa_wait_refl: bool = false
var _qa_ablation_applied: bool = false
var _qa_saved_mesh_lod_threshold: float = 1.0
var _qa_prev_frame_usec: int = 0
var _qa_last_sig: Dictionary = {}
var _qa_wall_samples := PackedFloat32Array()
var _qa_cpu_setup_samples := PackedFloat32Array()
var _qa_cpu_render_samples := PackedFloat32Array()
var _qa_gpu_samples := PackedFloat32Array()
var _qa_bench_out_path: String = ""
var _qa_bench_results: Array[Dictionary] = []
var _qa_settings: SettingsManager = SettingsManager.new()
var _bake_water_requested: bool = false
var _bake_water_wait: int = 0
var _physics_test_requested: bool = false
var _douzero_test_path: String = ""
var _generals_test_path: String = ""
var _ime_active_state: int = -1
var _prompt_timer: float = 0.0
var _key_grace_timers: Dictionary = {}
var _shift_grace_timer: float = 0.0
var _mod_shift_latched: bool = false
var _horiz_vel := Vector2.ZERO
var _visual_y: float = 1.47
var _cam_boom_dist: float = 3.85
var _measured_speed: float = 0.0
var _prev_speed_pos := Vector3.ZERO
var _has_prev_speed_pos: bool = false
var _pending_mouse_delta := Vector2.ZERO
var _screen_focus: InteractiveScreen3D = null
var _last_screen_focus: InteractiveScreen3D = null
var _screen_fullscreen_2d: bool = false
var _next_screen_2d: bool = false
var _cam_blend: float = 0.0
var _cam_blend_target: float = 0.0
var _cam_from_pos := Vector3.ZERO
var _cam_from_rot := Vector3.ZERO
var _cam_from_fov: float = DEFAULT_FOV
var _dt_window_timer: float = 0.0
var _dt_win_min_ms: float = 999.0
var _dt_win_max_ms: float = 0.0
var _dt_last_min_ms: float = 0.0
var _dt_last_max_ms: float = 0.0
var _pacing_mode: int = 0


func _ready() -> void:
	if camera != null:
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
		camera.fov = base_fov
		camera.near = 0.12
		camera.far = 1600.0
	if campus_world != null:
		campus_world.ensure_initialized()
		collected_sites.resize(campus_world.scene_data.sites.size())
		collected_sites.fill(0)
	reset_to_bridge(false)
	_parse_cli_args()
	_resolve_place(false)
	if campus_world != null:
		campus_world.update_avatar_transform(avatar)
	_apply_camera_transform()
	_sync_ime_state()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		set_mouse_captured(false)


func _is_key_down(k: Key) -> bool:
	return Input.is_physical_key_pressed(k) or Input.is_key_pressed(k)


func _input(event: InputEvent) -> void:
	if event is InputEventWithModifiers:
		var em := event as InputEventWithModifiers
		if em.shift_pressed:
			_mod_shift_latched = true
			_shift_grace_timer = XIM_SHIFT_GRACE
		elif not (event is InputEventKey) and not _is_key_down(KEY_SHIFT):
			_mod_shift_latched = false
	if event is InputEventKey:
		var kev := event as InputEventKey
		var pk: Key = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
		if pk == KEY_SHIFT or kev.keycode == KEY_SHIFT:
			if kev.pressed:
				_mod_shift_latched = true
				_shift_grace_timer = XIM_SHIFT_GRACE
			else:
				_shift_grace_timer = maxf(_shift_grace_timer, XIM_SHIFT_GRACE)
		elif kev.pressed and TRACKED_MOVE_KEYS.has(pk):
			_key_grace_timers[pk] = XIM_KEY_GRACE


func _update_input_grace(delta: float) -> void:
	if _is_key_down(KEY_SHIFT):
		_shift_grace_timer = XIM_SHIFT_GRACE
		_mod_shift_latched = true
	else:
		_shift_grace_timer = maxf(0.0, _shift_grace_timer - delta)
		if _shift_grace_timer <= 0.0:
			_mod_shift_latched = false
	for k: Key in TRACKED_MOVE_KEYS:
		if _is_key_down(k):
			_key_grace_timers[k] = XIM_KEY_GRACE
		else:
			_key_grace_timers[k] = maxf(0.0, float(_key_grace_timers.get(k, 0.0)) - delta)


func _is_sprint_held() -> bool:
	if _is_key_down(KEY_SHIFT):
		_shift_grace_timer = XIM_SHIFT_GRACE
		return true
	return _mod_shift_latched or _shift_grace_timer > 0.0


func _is_move_key_held(k: Key, sprinting: bool) -> bool:
	if _is_key_down(k):
		return true
	var rem: float = float(_key_grace_timers.get(k, 0.0))
	return rem > (0.0 if sprinting else (XIM_KEY_GRACE - 0.012))


func _snap_visual_pose() -> void:
	var p: Vector3 = avatar["pos"]
	_pending_mouse_delta = Vector2.ZERO
	_visual_y = p.y
	_horiz_vel = Vector2.ZERO
	_cam_boom_dist = third_person_dist
	_prev_speed_pos = Vector3(p.x, _visual_y, p.z)
	_has_prev_speed_pos = true
	_measured_speed = 0.0


func _sync_ime_state() -> void:
	var want_ime: bool = (not mouse_captured) and _is_text_input_focused()
	var st: int = 1 if want_ime else 0
	if st != _ime_active_state:
		_ime_active_state = st
		DisplayServer.window_set_ime_active(want_ime, DisplayServer.MAIN_WINDOW_ID)


func set_mouse_captured(captured: bool) -> void:
	if mouse_captured == captured:
		return
	mouse_captured = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
	if captured:
		var fo := get_viewport().gui_get_focus_owner()
		if fo != null:
			fo.release_focus()
	_sync_ime_state()


func show_toast(msg: String) -> void:
	toast_text = msg
	_toast_timer = 2.6


func any_modal_open() -> bool:
	if campus_world != null and campus_world.active_modal != CampusWorld.ActiveModal.NONE:
		return true
	if campus_ui != null and campus_ui.has_method("is_modal_open"):
		return bool(campus_ui.call("is_modal_open"))
	return false


func _is_text_input_focused() -> bool:
	var fo := get_viewport().gui_get_focus_owner()
	return fo is LineEdit or fo is TextEdit


func get_fps_smooth() -> float:
	return _fps_smooth


func get_frame_ms_smooth() -> float:
	return _frame_ms_smooth


func get_current_speed() -> float:
	return _measured_speed


func get_dt_jitter_range_ms() -> Vector2:
	return Vector2(_dt_last_min_ms, _dt_last_max_ms)


func cycle_frame_pacing() -> String:
	return set_frame_pacing_mode((_pacing_mode + 1) % 5)


func get_frame_pacing_mode() -> int:
	return _pacing_mode


func set_frame_pacing_mode(mode: int) -> String:
	_pacing_mode = posmod(mode, 5)
	var hz := DisplayServer.screen_get_refresh_rate()
	if hz < 30.0:
		hz = 60.0
	var div2 := maxi(30, int(round(hz / 2.0)))
	var div3 := maxi(24, int(round(hz / 3.0)))
	match _pacing_mode:
		0:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			Engine.max_fps = 0
		1:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
			Engine.max_fps = 0
		2:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
			Engine.max_fps = div2
		3:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
			Engine.max_fps = div3
		4:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_MAILBOX)
			Engine.max_fps = 0
	return get_frame_pacing_label()


func set_base_fov(fov: float) -> void:
	base_fov = clampf(fov, 50.0, 75.0)
	if camera != null:
		camera.fov = base_fov


func set_first_person(fp: bool) -> void:
	avatar["first_person"] = fp
	_apply_camera_transform()


func is_fullscreen_enabled() -> bool:
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func set_fullscreen_enabled(on: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


func get_frame_pacing_label() -> String:
	var hz := DisplayServer.screen_get_refresh_rate()
	if hz < 30.0:
		hz = 60.0
	var div2 := maxi(30, int(round(hz / 2.0)))
	var div3 := maxi(24, int(round(hz / 3.0)))
	match _pacing_mode:
		0: return "步调: 无限制 (Off)"
		1: return "步调: VSync"
		2: return "步调: %dFPS (÷2)" % div2
		3: return "步调: %dFPS (÷3)" % div3
		4: return "步调: Mailbox"
	return "步调: 无限制"


func get_active_lift_floor() -> int:
	if int(avatar.get("active_lift_index", -1)) < 0:
		return -1
	var p: Vector3 = avatar["pos"]
	return clampi(int(round(p.y / 4.05)), 0, 5)


func get_collected_count() -> int:
	var cnt := 0
	for i in collected_sites.size():
		if collected_sites[i] != 0:
			cnt += 1
	return cnt


func infer_current_plan_floor() -> int:
	var p: Vector3 = avatar["pos"]
	if p.y > 3.65:
		return clampi(int(round(p.y / 4.05)) + 1, 2, 6)
	return 1 if (absf(p.x) > 26.0 and p.z > -33.0 and p.z < 40.0) else 2


func _mark_site_collected(index: int, notify: bool) -> void:
	if index < 0 or index >= collected_sites.size() or campus_world == null:
		return
	if collected_sites[index] != 0:
		return
	collected_sites[index] = 1
	if notify:
		var sites := campus_world.scene_data.sites
		var cnt := get_collected_count()
		if cnt == sites.size():
			show_toast("校园足迹已集齐！")
		else:
			show_toast("收集足迹 · %s (%d/%d)" % [str(sites[index]["name"]), cnt, sites.size()])


func _resolve_place(notify: bool) -> void:
	if campus_world == null:
		return
	if bool(avatar["fly_mode"]):
		place_name = "校园鸟瞰"
		return
	var info := campus_world.scene_data.describe_place(avatar["pos"])
	place_name = str(info["name"])
	var sidx := int(info["site_index"])
	if sidx >= 0:
		_mark_site_collected(sidx, notify)


func _reset_travel_state() -> void:
	avatar["seated"] = false
	avatar["seat_index"] = -1
	avatar["fly_mode"] = false
	avatar["riding_lift"] = false
	avatar["active_lift_index"] = -1
	_prompt_timer = 0.0


func reset_to_bridge(notify: bool = false) -> void:
	_reset_travel_state()
	var y := 1.47
	if campus_world != null:
		y = campus_world.physics.sample_height(0.0, 0.0, 1.47)
	avatar["pos"] = Vector3(0.0, y, 0.0)
	avatar["yaw"] = 0.0
	avatar["pitch"] = -0.012
	global_position = avatar["pos"]
	current_view = -1
	place_name = "状元桥"
	_mark_site_collected(0, false)
	if camera != null:
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
		camera.near = 0.12
		camera.far = 1600.0
	if campus_ui != null and campus_ui.has_method("close_all_modals"):
		campus_ui.call("close_all_modals")
	if campus_world != null:
		campus_world.set_active_modal(CampusWorld.ActiveModal.NONE)
		campus_world.update_avatar_transform(avatar)
	_snap_visual_pose()
	_apply_camera_transform()
	if notify:
		show_toast("已回到：聚清园 · 状元桥")


func apply_viewpoint(idx: int) -> void:
	if campus_world == null:
		return
	var views := campus_world.scene_data.views
	if views.is_empty():
		return
	current_view = clampi(idx, 0, views.size() - 1)
	var vp: Dictionary = views[current_view]
	_reset_travel_state()
	avatar["first_person"] = true
	avatar["pos"] = vp["pos"]
	avatar["yaw"] = float(vp["yaw"])
	avatar["pitch"] = -float(vp["pitch"])
	if camera != null:
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
	var vp_name := str(vp["name"])
	place_name = vp_name

	if vp_name.contains("食堂"):
		campus_world.set_canteen_dividers(current_view == 35)
	campus_world.set_chess_club(vp_name.contains("棋艺社"))
	if current_view == 10 or current_view == 16 or vp_name.begins_with("舞台") or vp_name.begins_with("体育馆 · ") or vp_name.begins_with("礼堂 · "):
		campus_world.set_auditorium_show(current_view != 10 and current_view != 16)
	var flag := int(vp["flag"])
	if flag == 0 or flag == 1:
		campus_world.set_graduation_banners(flag == 1)
	if current_view >= 104:
		campus_world.open_nearby_balcony_door(avatar["pos"])

	if weather != null:
		weather.apply_weather(int(vp["weather"]))
	if campus_ui != null and campus_ui.has_method("close_all_modals"):
		campus_ui.call("close_all_modals")
	campus_world.update_avatar_transform(avatar)
	_snap_visual_pose()
	_apply_camera_transform()


func apply_site(index: int) -> void:
	if campus_world == null:
		return
	var sites := campus_world.scene_data.sites
	if index < 0 or index >= sites.size():
		return
	var s: Dictionary = sites[index]
	if index == 13:
		campus_world.set_canteen_dividers(false)
	var fl := int(s["floor"])
	var guess_y := 0.069
	if index == 6:
		guess_y = 2.469
	elif index == 24 or index == 25:
		guess_y = 2.229
	elif index == 18 or index == 20 or index == 23:
		guess_y = 0.429
	elif fl > 1:
		guess_y = float(fl - 1) * 4.05
	elif fl == 1:
		guess_y = 4.05 + 0.14
	var xz: Vector2 = s["xz"]
	_reset_travel_state()
	avatar["pos"] = Vector3(xz.x, campus_world.physics.sample_height(xz.x, xz.y, guess_y), xz.y)
	avatar["yaw"] = float(s["yaw"])
	avatar["pitch"] = 0.097 if index == 12 else (-0.22 if index == 14 else (-0.06 if fl > 0 else -0.012))
	if campus_ui != null and campus_ui.has_method("close_all_modals"):
		campus_ui.call("close_all_modals")
	_mark_site_collected(index, false)
	place_name = str(s["name"])
	campus_world.update_avatar_transform(avatar)
	_snap_visual_pose()
	_apply_camera_transform()
	show_toast("已传送至：" + place_name)


func apply_classroom(side: int, bay_index: int, floor_2_to_6: int) -> void:
	if campus_world == null or floor_2_to_6 < 2 or floor_2_to_6 > 6 or bay_index < 0 or bay_index > 4:
		return
	var room := campus_world.scene_data.find_room(side, bay_index)
	if room.is_empty():
		return
	var guess_y := float(floor_2_to_6 - 1) * 4.05 + 0.14
	var entry: Vector2 = room["entry_xz"]
	_reset_travel_state()
	avatar["first_person"] = true
	avatar["pos"] = Vector3(entry.x, campus_world.physics.sample_height(entry.x, entry.y, guess_y), entry.y)
	avatar["yaw"] = float(room["yaw"])
	avatar["pitch"] = -0.065
	if campus_ui != null and campus_ui.has_method("close_all_modals"):
		campus_ui.call("close_all_modals")
	campus_world.update_avatar_transform(avatar)
	_snap_visual_pose()
	_apply_camera_transform()
	var wing_prefix := "东 " if side > 0 else "西 "
	var room_num := str(floor_2_to_6 * 100 + bay_index + 1)
	var labels: PackedStringArray = room["class_labels"]
	var lbl := labels[floor_2_to_6 - 2]
	show_toast("已进入：%s%s%s" % [wing_prefix, room_num, "" if lbl.is_empty() else (" · " + lbl)])


func toggle_first_person() -> void:
	set_first_person(not bool(avatar["first_person"]))


func toggle_fly_mode() -> void:
	if bool(avatar["riding_lift"]):
		return
	if bool(avatar["seated"]):
		campus_world.toggle_seat(avatar)
	avatar["fly_mode"] = not bool(avatar["fly_mode"])
	avatar["active_lift_index"] = -1
	_prompt_timer = 0.0
	if not bool(avatar["fly_mode"]) and campus_world != null:
		var p: Vector3 = avatar["pos"]
		p.y = campus_world.physics.sample_height(p.x, p.z, p.y)
		avatar["pos"] = p
		show_toast("步行碰撞模式")
	else:
		show_toast("飞行俯瞰模式")
	if campus_world != null:
		campus_world.update_avatar_transform(avatar)
	_snap_visual_pose()
	_apply_camera_transform()


func toggle_fullscreen() -> void:
	set_fullscreen_enabled(not is_fullscreen_enabled())


func face_lift_door() -> void:
	avatar["first_person"] = true
	var p: Vector3 = avatar["pos"]
	avatar["yaw"] = (PI * 0.5) if p.x > 0.0 else (-PI * 0.5)
	avatar["pitch"] = -0.015
	_apply_camera_transform()


func trigger_current_interact(seat_only: bool = false) -> void:
	if campus_world == null or any_modal_open() or bool(avatar["fly_mode"]):
		return
	var fb: String
	if seat_only:
		fb = campus_world.toggle_seat(avatar)
		if fb.is_empty():
			return
	else:
		fb = campus_world.trigger_interact(avatar, campus_world.evaluate_prompt(avatar))
	if not fb.is_empty():
		show_toast(fb)
	_prompt_timer = 0.0
	if campus_world.active_modal != CampusWorld.ActiveModal.NONE:
		set_mouse_captured(false)
	_snap_visual_pose()
	_apply_camera_transform()


func consume_next_screen_2d() -> bool:
	var v := _next_screen_2d
	_next_screen_2d = false
	return v


func is_screen_focused() -> bool:
	return _screen_focus != null


func is_screen_focus_settled() -> bool:
	return _screen_focus != null and not _screen_fullscreen_2d and _cam_blend >= 0.999


func enter_screen_focus(screen: InteractiveScreen3D, fullscreen_2d: bool = false) -> void:
	if screen == null:
		return
	var was_none := (_screen_focus == null and _cam_blend < 0.01)
	if was_none and camera != null:
		_cam_from_pos = camera.global_position
		_cam_from_rot = camera.rotation
		_cam_from_fov = camera.fov
	_screen_focus = screen
	_last_screen_focus = screen
	_screen_fullscreen_2d = fullscreen_2d
	set_mouse_captured(false)
	_cam_blend_target = 1.0
	if _qa_shot_idx >= 0:
		_cam_blend = 1.0
		_apply_screen_focus_camera()


func set_screen_fullscreen_2d(on: bool) -> void:
	_screen_fullscreen_2d = on


func exit_screen_focus() -> void:
	if _screen_focus == null and _cam_blend_target == 0.0:
		return
	_screen_focus = null
	_screen_fullscreen_2d = false
	_cam_blend_target = 0.0
	if _qa_shot_idx >= 0:
		_cam_blend = 0.0
		_last_screen_focus = null
		_apply_camera_transform()


func _apply_screen_focus_camera() -> void:
	if camera == null or _last_screen_focus == null:
		return
	var t := _cam_blend * _cam_blend * (3.0 - 2.0 * _cam_blend)
	camera.global_position = _cam_from_pos.lerp(_last_screen_focus.focus_cam_pos, t)
	camera.rotation = Vector3(
		lerp_angle(_cam_from_rot.x, _last_screen_focus.focus_cam_rot.x, t),
		lerp_angle(_cam_from_rot.y, _last_screen_focus.focus_cam_rot.y, t),
		lerp_angle(_cam_from_rot.z, _last_screen_focus.focus_cam_rot.z, t)
	)
	camera.fov = lerpf(_cam_from_fov, _last_screen_focus.focus_cam_fov, t)
	camera.cull_mask = 0x7FFDF


func _apply_camera_transform(dt: float = 0.0) -> void:
	if _screen_focus != null or _cam_blend > 0.001:
		_apply_screen_focus_camera()
		return
	var p: Vector3 = avatar["pos"]
	if dt <= 0.0 and _qa_shot_idx >= 0 and absf(p.y - _visual_y) > 0.001:
		_visual_y = p.y
	var vis_p := Vector3(p.x, _visual_y, p.z)
	var yaw := float(avatar["yaw"])
	var pitch := float(avatar["pitch"])
	global_position = vis_p
	if camera == null:
		return

	var cp := cos(pitch)
	var forward := Vector3(sin(yaw) * cp, sin(pitch), -cos(yaw) * cp)
	var eye_h := 1.15 if bool(avatar["seated"]) else 1.55
	var eye_pivot := vis_p + Vector3(0.0, eye_h, 0.0)
	var is_fp := bool(avatar["first_person"])

	var d_mirror: float = -22.3285 - p.z
	var near_mirror: bool = (d_mirror >= 0.05 and d_mirror <= 16.0 and absf(p.x) >= 18.0 and absf(p.x) <= 40.0)
	var allow_fp_shadow: bool = not bool(avatar["fly_mode"])
	if is_fp:
		camera.global_position = eye_pivot
		camera.cull_mask = 0x7FFDF # Exclude Layer 6 (Explorer avatar) and Layer 20 (RoofHeightBake quad)
		if campus_loader != null:
			campus_loader.set_avatar_shadows(near_mirror, allow_fp_shadow)
	else:
		var back_dir := -forward
		var allowed := third_person_dist
		if campus_world != null:
			allowed = campus_world.physics.camera_limit(eye_pivot, back_dir, third_person_dist, bool(avatar["seated"]))
		if dt > 0.0:
			var rate: float = 38.0 if allowed < _cam_boom_dist else 8.5
			_cam_boom_dist = lerpf(_cam_boom_dist, allowed, 1.0 - exp(-dt * rate))
		else:
			_cam_boom_dist = allowed
		var cam_pos := eye_pivot + back_dir * _cam_boom_dist + Vector3(0.0, 0.28, 0.0)
		if campus_world != null and not bool(avatar["fly_mode"]):
			cam_pos.y = maxf(cam_pos.y, campus_world.physics.sample_height(cam_pos.x, cam_pos.z, p.y) + 0.22)
		camera.global_position = cam_pos
		var show_av := _cam_boom_dist >= 0.65
		camera.cull_mask = 0x7FFFF if show_av else 0x7FFDF
		if campus_loader != null:
			campus_loader.set_avatar_shadows(show_av or near_mirror, allow_fp_shadow)
	camera.rotation = Vector3(pitch, -yaw, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if _screen_focus != null:
		if event is InputEventKey:
			var sk := event as InputEventKey
			var skc: Key = sk.physical_keycode if sk.physical_keycode != KEY_NONE else sk.keycode
			if sk.pressed and not sk.echo:
				if skc == KEY_ESCAPE:
					if campus_world != null:
						campus_world.set_active_modal(CampusWorld.ActiveModal.NONE)
					get_viewport().set_input_as_handled()
					return
				elif skc == KEY_F:
					if campus_ui != null and campus_ui.has_method("toggle_active_screen_fullscreen"):
						campus_ui.call("toggle_active_screen_fullscreen")
					get_viewport().set_input_as_handled()
					return
				elif skc == KEY_F3:
					if campus_ui != null and campus_ui.has_method("toggle_debug"):
						campus_ui.call("toggle_debug")
					get_viewport().set_input_as_handled()
					return
				elif skc == KEY_F11:
					toggle_fullscreen()
					get_viewport().set_input_as_handled()
					return
			if not _screen_fullscreen_2d:
				_screen_focus.forward_key(sk)
				get_viewport().set_input_as_handled()
			return
		elif not _screen_fullscreen_2d and (event is InputEventMouseButton or event is InputEventMouseMotion):
			_screen_focus.forward_mouse(event as InputEventMouse, camera)
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			if not mouse_captured and not any_modal_open():
				set_mouse_captured(true)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			if not any_modal_open():
				if not bool(avatar["first_person"]):
					third_person_dist = clampf(third_person_dist - 0.35, 1.6, 7.5)
					_apply_camera_transform()
				elif camera != null:
					camera.fov = clampf(camera.fov - FOV_WHEEL_STEP, MIN_FOV, MAX_FOV)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if not any_modal_open():
				if not bool(avatar["first_person"]):
					third_person_dist = clampf(third_person_dist + 0.35, 1.6, 7.5)
					_apply_camera_transform()
				elif camera != null:
					camera.fov = clampf(camera.fov + FOV_WHEEL_STEP, MIN_FOV, MAX_FOV)
	elif event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		var kc: Key = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode
		if kc == KEY_ESCAPE:
			if campus_world != null and campus_world.active_modal != CampusWorld.ActiveModal.NONE:
				campus_world.set_active_modal(CampusWorld.ActiveModal.NONE)
			elif any_modal_open() and campus_ui != null and campus_ui.has_method("close_all_modals"):
				campus_ui.call("close_all_modals")
			elif mouse_captured:
				set_mouse_captured(false)
				show_toast("鼠标已释放 · 再按 ESC 打开设置")
			elif campus_ui != null and campus_ui.has_method("open_modal"):
				campus_ui.call("open_modal", "settings")
			return
		elif kc == KEY_COMMA:
			if campus_ui != null and campus_ui.has_method("toggle_modal"):
				set_mouse_captured(false)
				campus_ui.call("toggle_modal", "settings")
			return
		elif kc == KEY_F3:
			if campus_ui != null and campus_ui.has_method("toggle_debug"):
				campus_ui.call("toggle_debug")
			return
		elif kc == KEY_F8:
			if campus_ui != null and campus_ui.has_method("toggle_lighting_tuner"):
				campus_ui.call("toggle_lighting_tuner")
			return
		elif kc == KEY_F11:
			toggle_fullscreen()
			return

		if _is_text_input_focused():
			return

		if campus_world != null and (campus_world.active_modal == CampusWorld.ActiveModal.SCREEN_601 or campus_world.active_modal == CampusWorld.ActiveModal.SCREEN_203):
			return

		match kc:
			KEY_H:
				if campus_ui != null and campus_ui.has_method("toggle_hud"):
					campus_ui.call("toggle_hud")
			KEY_M:
				if campus_ui != null and campus_ui.has_method("toggle_modal"):
					set_mouse_captured(false)
					campus_ui.call("toggle_modal", "map")
			KEY_L:
				if campus_ui != null and campus_ui.has_method("toggle_modal"):
					set_mouse_captured(false)
					campus_ui.call("toggle_modal", "plan")
			KEY_P:
				if campus_ui != null and campus_ui.has_method("toggle_modal"):
					set_mouse_captured(false)
					campus_ui.call("toggle_modal", "views")
			KEY_SLASH:
				if campus_ui != null and campus_ui.has_method("toggle_modal"):
					set_mouse_captured(false)
					campus_ui.call("toggle_modal", "help")
			KEY_T:
				if weather != null:
					weather.apply_weather(weather.current_weather + 1)
					show_toast(weather.weather_label())
			KEY_R:
				if not any_modal_open():
					reset_to_bridge(true)
			KEY_C:
				toggle_first_person()
			KEY_V:
				toggle_fly_mode()
			KEY_E:
				trigger_current_interact()
			KEY_F:
				trigger_current_interact(true)
			KEY_BRACKETLEFT:
				if campus_world != null:
					var n := campus_world.scene_data.views.size()
					if n > 0:
						apply_viewpoint((n - 1) if current_view <= 0 else (current_view - 1))
			KEY_BRACKETRIGHT:
				if campus_world != null:
					var n := campus_world.scene_data.views.size()
					if n > 0:
						apply_viewpoint(0 if current_view < 0 else ((current_view + 1) % n))
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
				var num := int(kc - KEY_1) + 1
				if int(avatar.get("active_lift_index", -1)) >= 0 and campus_world != null:
					campus_world.command_lift(num, avatar)
				elif num <= 4 and weather != null:
					weather.apply_weather(num - 1)
					show_toast(weather.weather_label())
	elif event is InputEventMouseMotion and mouse_captured and not bool(avatar["seated"]):
		_pending_mouse_delta += (event as InputEventMouseMotion).relative


func _process(delta: float) -> void:
	_sync_ime_state()
	_update_input_grace(delta)
	if delta > 0.0001 and delta < 1.0:
		var inst_ms := delta * 1000.0
		_frame_ms_smooth = lerpf(_frame_ms_smooth, inst_ms, 0.12)
		_fps_smooth = 1000.0 / maxf(_frame_ms_smooth, 0.1)
		_dt_win_min_ms = minf(_dt_win_min_ms, inst_ms)
		_dt_win_max_ms = maxf(_dt_win_max_ms, inst_ms)
		_dt_window_timer += delta
		if _dt_window_timer >= 0.45:
			_dt_last_min_ms = _dt_win_min_ms
			_dt_last_max_ms = _dt_win_max_ms
			_dt_win_min_ms = inst_ms
			_dt_win_max_ms = inst_ms
			_dt_window_timer = 0.0

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_text = ""

	if _physics_test_requested:
		_physics_test_requested = false
		var ok := _run_physics_tests()
		get_tree().quit(0 if ok else 1)
		return

	if not _douzero_test_path.is_empty():
		var ref_p := _douzero_test_path
		_douzero_test_path = ""
		var dz_ok := _run_douzero_test(ref_p)
		get_tree().quit(0 if dz_ok else 1)
		return

	if not _generals_test_path.is_empty():
		var gref_p := _generals_test_path
		_generals_test_path = ""
		var gn_ok := _run_generals_test(gref_p)
		get_tree().quit(0 if gn_ok else 1)
		return

	if _bake_water_requested:
		_bake_water_wait += 1
		if weather != null:
			if _bake_water_wait == 12:
				weather.start_water_cubemap_bake()
			elif _bake_water_wait > 12:
				var st := weather.step_water_cubemap_bake()
				if st != 0:
					get_tree().quit(0 if st > 0 else 1)
		return

	if campus_world != null:
		campus_world.tick_world_mechanisms(delta, avatar)

	if _qa_pending_start:
		_qa_boot_frames += 1
		if _qa_boot_frames >= 2:
			_qa_pending_start = false
			_qa_saved_mesh_lod_threshold = get_viewport().mesh_lod_threshold
			if DisplayServer.get_name() != "headless":
				RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
			_begin_qa_shot(0)
		return

	if _qa_shot_idx < 0:
		_update_movement(delta)
	else:
		var now_usec: int = Time.get_ticks_usec()
		var f_ms: float = 0.0
		if _qa_prev_frame_usec > 0:
			f_ms = float(now_usec - _qa_prev_frame_usec) / 1000.0
			if f_ms > _qa_max_frame_ms:
				_qa_max_frame_ms = f_ms
		_qa_prev_frame_usec = now_usec
		var syncing: bool = _qa_wait_refl and weather != null and (not weather.is_reflection_sync_ready() or weather.is_roof_bake_active())
		if syncing:
			if f_ms > 0.0:
				_qa_trans_frames += 1
				if f_ms > _qa_trans_max_ms:
					_qa_trans_max_ms = f_ms
				if f_ms > 16.67:
					_qa_trans_over16 += 1
			return
		if not _qa_ablation_applied:
			_qa_ablation_applied = true
			var cur_shot: Dictionary = _qa_shots[_qa_shot_idx]
			_apply_qa_post_weather_ablation(cur_shot)
			_verify_qa_ablation_state(cur_shot)
		_qa_frames_waited += 1
		if _qa_frames_waited <= _qa_warmup_frames:
			if f_ms > 0.0:
				_qa_trans_frames += 1
				if f_ms > _qa_trans_max_ms:
					_qa_trans_max_ms = f_ms
				if f_ms > 16.67:
					_qa_trans_over16 += 1
			if _qa_frames_waited == _qa_warmup_frames:
				_qa_measure_start_usec = Time.get_ticks_usec()
				_qa_measure_frames = 0
				_qa_max_frame_ms = 0.0
		else:
			_qa_measure_frames += 1
			if f_ms > 0.0:
				_qa_wall_samples.append(f_ms)
				if DisplayServer.get_name() != "headless":
					var vp_rid: RID = get_viewport().get_viewport_rid()
					_qa_cpu_setup_samples.append(float(RenderingServer.get_frame_setup_time_cpu()))
					_qa_cpu_render_samples.append(float(RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)))
					_qa_gpu_samples.append(float(RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)))
		if _qa_frames_waited >= _qa_target_frames:
			_capture_current_shot()

	if _screen_focus != null or _cam_blend > 0.001 or _cam_blend_target > 0.0:
		var prev_blend := _cam_blend
		_cam_blend = move_toward(_cam_blend, _cam_blend_target, delta * 3.8)
		if _cam_blend > 0.001:
			_apply_screen_focus_camera()
		elif prev_blend > 0.0:
			_last_screen_focus = null
			_apply_camera_transform()

	if campus_world != null:
		if bool(avatar.get("riding_lift", false)):
			_visual_y = (avatar["pos"] as Vector3).y
			_apply_camera_transform()
		campus_world.sync_avatar(delta, avatar, _visual_y)
		_prompt_timer -= delta
		if _prompt_timer <= 0.0:
			_prompt_timer = 0.065
			current_prompt = campus_world.evaluate_prompt(avatar)

	var cur_p: Vector3 = avatar["pos"]
	var cur_vis_pos := Vector3(cur_p.x, _visual_y, cur_p.z)
	if _has_prev_speed_pos and delta > 0.00001:
		_measured_speed = (cur_vis_pos - _prev_speed_pos).length() / delta
	else:
		_measured_speed = 0.0
	_prev_speed_pos = cur_vis_pos
	_has_prev_speed_pos = true

	_footprint_timer -= delta
	if _footprint_timer <= 0.0:
		_footprint_timer = 0.25
		_resolve_place(_qa_shot_idx < 0)


func _update_movement(delta: float) -> void:
	if _screen_focus != null or _cam_blend > 0.05 or (not mouse_captured and (any_modal_open() or _is_text_input_focused())) or bool(avatar["seated"]):
		avatar["move_speed"] = 0.0
		_horiz_vel = Vector2.ZERO
		return

	var sprint := _is_sprint_held()
	var yaw := float(avatar["yaw"])
	var pitch := float(avatar["pitch"])
	var turned := false
	if _pending_mouse_delta != Vector2.ZERO:
		if mouse_captured:
			var sens: float = MOUSE_SENS * mouse_sens_scale
			var dy_sign: float = 1.0 if invert_y else -1.0
			yaw += _pending_mouse_delta.x * sens
			pitch = clampf(pitch + _pending_mouse_delta.y * sens * dy_sign, -1.48, 1.48)
			turned = true
		_pending_mouse_delta = Vector2.ZERO
	if _is_move_key_held(KEY_LEFT, sprint):
		yaw -= ARROW_TURN_SPEED * delta
		turned = true
	if _is_move_key_held(KEY_RIGHT, sprint):
		yaw += ARROW_TURN_SPEED * delta
		turned = true
	if _is_move_key_held(KEY_UP, sprint):
		pitch = clampf(pitch + ARROW_TURN_SPEED * 0.7 * delta, -1.48, 1.48)
		turned = true
	if _is_move_key_held(KEY_DOWN, sprint):
		pitch = clampf(pitch - ARROW_TURN_SPEED * 0.7 * delta, -1.48, 1.48)
		turned = true
	if turned:
		avatar["yaw"] = yaw
		avatar["pitch"] = pitch

	var is_fly := bool(avatar["fly_mode"])
	var spd := (26.0 if sprint else 10.0) if is_fly else (8.2 if sprint else 4.2)

	var cp := cos(pitch)
	var forward := Vector3(sin(yaw) * cp, sin(pitch), -cos(yaw) * cp)
	var flat_fwd := Vector3(sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, sin(yaw))

	var move := Vector3.ZERO
	var moved := false
	if is_fly:
		if _is_move_key_held(KEY_W, sprint): move += forward
		if _is_move_key_held(KEY_S, sprint): move -= forward
		if _is_move_key_held(KEY_D, sprint): move += right
		if _is_move_key_held(KEY_A, sprint): move -= right
		if _is_move_key_held(KEY_SPACE, sprint) or _is_move_key_held(KEY_E, sprint): move += Vector3.UP
		if _is_move_key_held(KEY_Q, sprint) or _is_move_key_held(KEY_CTRL, sprint): move += Vector3.DOWN
		_horiz_vel = Vector2.ZERO
		if move.length_squared() > 0.0001:
			avatar["pos"] = (avatar["pos"] as Vector3) + move.normalized() * spd * delta
			avatar["move_speed"] = spd
			moved = true
		else:
			avatar["move_speed"] = 0.0
	else:
		if _is_move_key_held(KEY_W, sprint): move += flat_fwd
		if _is_move_key_held(KEY_S, sprint): move -= flat_fwd
		if _is_move_key_held(KEY_D, sprint): move += right
		if _is_move_key_held(KEY_A, sprint): move -= right
		var wish_dir := Vector2(move.x, move.z)
		var target_vel := (wish_dir.normalized() * spd) if wish_dir.length_squared() > 0.0001 else Vector2.ZERO
		_horiz_vel = _horiz_vel.lerp(target_vel, 1.0 - exp(-delta * 42.0))
		if _horiz_vel.length_squared() < 0.0004 and target_vel == Vector2.ZERO:
			_horiz_vel = Vector2.ZERO
		var cur_spd := 0.0
		if _horiz_vel.length_squared() > 0.0001 and delta > 0.0:
			var start: Vector3 = avatar["pos"]
			var step := _horiz_vel * delta
			# PhysicsWorld already subdivides long frames into steps of at most 9 cm.
			var p: Vector3
			if campus_world != null:
				p = campus_world.physics.move_player(start, step.x, step.y)
			else:
				p = start + Vector3(step.x, 0.0, step.y)
			avatar["pos"] = p
			cur_spd = Vector2(p.x - start.x, p.z - start.z).length() / delta
			moved = p != start
		avatar["move_speed"] = cur_spd
		if cur_spd >= 0.05:
			avatar["walk_phase"] = float(avatar["walk_phase"]) + delta * lerpf(8.5, 12.5, clampf((cur_spd - 4.2) / 4.0, 0.0, 1.0))

	var target_y: float = (avatar["pos"] as Vector3).y
	if is_fly or bool(avatar["seated"]) or bool(avatar.get("riding_lift", false)) or absf(target_y - _visual_y) > 0.85:
		_visual_y = target_y
	else:
		_visual_y = lerpf(_visual_y, target_y, 1.0 - exp(-delta * 28.0))

	if moved or turned or absf(target_y - _visual_y) > 0.0005 or not bool(avatar["first_person"]):
		_apply_camera_transform(delta)


func _parse_cli_args() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	var override_weather := -1
	var single_shot := ""
	var has_view := false
	var view_idx := -1
	var has_pos := false
	var pos_val := Vector3(0.0, 1.47, 0.0)
	var has_yaw := false
	var yaw_val := 0.0
	var has_pitch := false
	var pitch_val := -0.012
	var batch_path := ""

	while i < args.size():
		var a := args[i]
		if a == "--batch" and i + 1 < args.size():
			batch_path = args[i + 1]
			i += 2
		elif a == "--bench-out" and i + 1 < args.size():
			_qa_bench_out_path = args[i + 1]
			i += 2
		elif a == "--view" and i + 1 < args.size():
			has_view = true
			view_idx = int(args[i + 1])
			i += 2
		elif a == "--weather" and i + 1 < args.size():
			override_weather = int(args[i + 1])
			i += 2
		elif a == "--pos" and i + 1 < args.size():
			var parts := args[i + 1].split(",")
			if parts.size() == 3:
				has_pos = true
				pos_val = Vector3(float(parts[0]), float(parts[1]), float(parts[2]))
			i += 2
		elif a == "--yaw" and i + 1 < args.size():
			has_yaw = true
			yaw_val = float(args[i + 1])
			i += 2
		elif a == "--pitch" and i + 1 < args.size():
			has_pitch = true
			pitch_val = float(args[i + 1])
			i += 2
		elif a == "--screenshot" and i + 1 < args.size():
			single_shot = args[i + 1]
			i += 2
		elif a == "--frames" and i + 1 < args.size():
			_qa_target_frames = maxi(16, int(args[i + 1]))
			i += 2
		elif a == "--bake-water":
			_bake_water_requested = true
			i += 1
		elif a == "--physics-test":
			_physics_test_requested = true
			i += 1
		elif a == "--douzero-test" and i + 1 < args.size():
			_douzero_test_path = args[i + 1]
			i += 2
		elif a == "--generals-test" and i + 1 < args.size():
			_generals_test_path = args[i + 1]
			i += 2
		else:
			i += 1

	if not batch_path.is_empty():
		if FileAccess.file_exists(batch_path):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(batch_path))
			if parsed is Array:
				_qa_shots = parsed
			else:
				push_error("Invalid --batch JSON (expected Array): %s" % batch_path)
		else:
			push_error("Missing --batch file: %s" % batch_path)
	elif not single_shot.is_empty():
		var shot: Dictionary = {"out": single_shot, "frames": _qa_target_frames}
		if has_view:
			shot["view"] = view_idx
		if has_pos:
			shot["pos"] = [pos_val.x, pos_val.y, pos_val.z]
		if has_yaw:
			shot["yaw"] = yaw_val
		if has_pitch:
			shot["pitch"] = pitch_val
		if override_weather >= 0:
			shot["weather"] = override_weather
		_qa_shots.append(shot)

	if not _qa_shots.is_empty():
		_qa_pending_start = true
		_qa_boot_frames = 0
	else:
		if has_view:
			apply_viewpoint(view_idx)
		if has_pos:
			avatar["pos"] = pos_val
			place_name = "自定义坐标"
			_snap_visual_pose()
		if has_yaw:
			avatar["yaw"] = yaw_val
		if has_pitch:
			avatar["pitch"] = pitch_val
		if override_weather >= 0 and weather != null:
			weather.apply_weather(override_weather)


static func _percentile_sorted(sorted_arr: PackedFloat32Array, q: float) -> float:
	var n: int = sorted_arr.size()
	if n == 0:
		return 0.0
	if n == 1:
		return sorted_arr[0]
	var pos: float = clampf(q, 0.0, 1.0) * float(n - 1)
	var lo: int = int(floor(pos))
	var hi: int = mini(n - 1, lo + 1)
	return lerpf(sorted_arr[lo], sorted_arr[hi], pos - float(lo))


static func _summarize_samples(samples: PackedFloat32Array) -> Dictionary:
	var n: int = samples.size()
	if n == 0:
		return {"mean": 0.0, "p50": 0.0, "p95": 0.0, "p99": 0.0, "max": 0.0}
	var arr: Array[float] = []
	arr.resize(n)
	var sum_v: float = 0.0
	for i in n:
		var v: float = samples[i]
		arr[i] = v
		sum_v += v
	arr.sort()
	var sorted_pf := PackedFloat32Array(arr)
	return {
		"mean": sum_v / float(n),
		"p50": _percentile_sorted(sorted_pf, 0.50),
		"p95": _percentile_sorted(sorted_pf, 0.95),
		"p99": _percentile_sorted(sorted_pf, 0.99),
		"max": sorted_pf[n - 1],
	}


func _reset_qa_baseline_state(shot: Dictionary) -> void:
	var planar_ref: PlanarReflector = null
	if campus_ui is CampusUi:
		planar_ref = (campus_ui as CampusUi).planar_reflector
	get_viewport().mesh_lod_threshold = _qa_saved_mesh_lod_threshold
	if campus_loader != null:
		campus_loader.set_parametric_lod_enabled(true)
		campus_loader.set_shadow_proxies_enabled(true)
		campus_loader.set_interior_mapping_enabled(true)
	if weather != null:
		weather.set_water_ssr_override_steps(-1)
		weather.set_rain_shadow_tiering_enabled(true)
		weather.set_fixed_exposure_mode(false)
		if weather.sun_light != null:
			weather.sun_light.shadow_enabled = true
	if shot.has("window_size") and DisplayServer.get_name() != "headless":
		var ws_var: Variant = shot["window_size"]
		if ws_var is Array and (ws_var as Array).size() == 2:
			var ws_arr: Array = ws_var
			var target_sz := Vector2i(int(ws_arr[0]), int(ws_arr[1]))
			if DisplayServer.window_get_size() != target_sz:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_size(target_sz)
	# Always apply deterministic preset baseline so consecutive shots never pollute each other
	var pname: String = str(shot.get("preset", "high")).to_lower()
	if pname == "low":
		_qa_settings.apply_preset(SettingsManager.QualityPreset.LOW)
	elif pname == "medium":
		_qa_settings.apply_preset(SettingsManager.QualityPreset.MEDIUM)
	elif pname == "ultra":
		_qa_settings.apply_preset(SettingsManager.QualityPreset.ULTRA)
	elif pname == "bench_max":
		_qa_settings.apply_preset(SettingsManager.QualityPreset.ULTRA)
		_qa_settings.ssil = false
	else:
		_qa_settings.apply_preset(SettingsManager.QualityPreset.HIGH)
	_qa_settings.frame_pacing = 0
	_qa_settings.base_fov = clampf(float(shot.get("fov", DEFAULT_FOV)), MIN_FOV, 78.0)
	_qa_settings.apply_to_scene(get_viewport(), weather, campus_loader, planar_ref, self, campus_ui, false)


func _apply_qa_post_weather_ablation(shot: Dictionary) -> void:
	if not shot.has("ablation"):
		return
	var ab: String = str(shot["ablation"]).to_lower()
	if ab.is_empty() or ab == "none":
		return
	if ab == "no_shadow" and weather != null and weather.sun_light != null:
		weather.sun_light.shadow_enabled = false
	elif ab == "no_rain" and weather != null:
		if weather._rain_pm != null:
			weather._rain_pm.sub_emitter_mode = ParticleProcessMaterial.SUB_EMITTER_DISABLED
		if weather._rain_particles != null:
			weather._rain_particles.emitting = false
			weather._rain_particles.visible = false
		if weather._rain_far_particles != null:
			weather._rain_far_particles.emitting = false
			weather._rain_far_particles.visible = false
		if weather._rain_splash_particles != null:
			weather._rain_splash_particles.emitting = false
			weather._rain_splash_particles.visible = false
		if weather._lamp_rain_halos != null:
			weather._lamp_rain_halos.visible = false
	elif ab == "no_splash" and weather != null:
		if weather._rain_pm != null:
			weather._rain_pm.sub_emitter_mode = ParticleProcessMaterial.SUB_EMITTER_DISABLED
		if weather._rain_splash_particles != null:
			weather._rain_splash_particles.emitting = false
			weather._rain_splash_particles.visible = false
	elif ab == "no_wet" and weather != null:
		weather.set_wetness_quality(0)
	elif ab == "no_water_ssr" and weather != null:
		weather.set_water_ssr_override_steps(0)
	elif ab == "no_global_ssr" and weather != null:
		weather.set_ssr_mode(WeatherAtmosphere.SsrMode.OFF)
	elif ab == "no_clouds" and weather != null:
		weather.set_cloud_steps(0)
	elif ab == "no_interior_map" and campus_loader != null:
		campus_loader.set_interior_mapping_enabled(false)
	elif ab == "with_ssil" and weather != null:
		weather.set_ssil_enabled(true)
	elif ab == "force_4split_rain" and weather != null:
		weather.set_rain_shadow_tiering_enabled(false)
	elif ab == "no_lod" and campus_loader != null:
		campus_loader.set_parametric_lod_enabled(false)
	elif ab == "no_all_lod":
		get_viewport().mesh_lod_threshold = 0.0
	elif ab == "no_shadow_proxy" and campus_loader != null:
		campus_loader.set_shadow_proxies_enabled(false)


func _verify_qa_ablation_state(shot: Dictionary) -> void:
	var ab: String = str(shot.get("ablation", "")).to_lower()
	if ab.is_empty() or ab == "none":
		return
	var ok: bool = true
	if ab == "no_water_ssr" and campus_loader != null:
		if campus_loader.water_material != null and int(campus_loader.water_material.get_shader_parameter("u_ssr_steps")) != 0:
			ok = false
		if campus_loader.jinde_water_material != null and int(campus_loader.jinde_water_material.get_shader_parameter("u_ssr_steps")) != 0:
			ok = false
	elif ab == "no_splash" and weather != null:
		if weather._rain_pm != null and weather._rain_pm.sub_emitter_mode != ParticleProcessMaterial.SUB_EMITTER_DISABLED:
			ok = false
		if weather._rain_splash_particles != null and weather._rain_splash_particles.visible:
			ok = false
	elif ab == "no_rain" and weather != null:
		if weather._rain_particles != null and (weather._rain_particles.emitting or weather._rain_particles.visible):
			ok = false
		if weather._lamp_rain_halos != null and weather._lamp_rain_halos.visible:
			ok = false
	elif ab == "no_lod" and campus_loader != null:
		if campus_loader.is_parametric_lod_enabled() or get_viewport().mesh_lod_threshold <= 0.0:
			ok = false
	elif ab == "no_shadow_proxy" and campus_loader != null:
		if campus_loader.is_shadow_proxies_enabled():
			ok = false
	elif ab == "no_global_ssr" and weather != null:
		if weather._env != null and weather._env.ssr_enabled:
			ok = false
	if not ok:
		push_error("[GODOT_QA] Ablation state verification FAILED for ablation=%s on shot=%s" % [ab, str(shot.get("tag", ""))])
		_qa_shot_failed = true


func _begin_qa_shot(idx: int) -> void:
	_qa_shot_idx = idx
	_qa_ablation_applied = false
	_qa_frames_waited = 0
	_qa_measure_frames = 0
	_qa_measure_start_usec = 0
	_qa_max_frame_ms = 0.0
	_qa_trans_max_ms = 0.0
	_qa_trans_over16 = 0
	_qa_trans_frames = 0
	_qa_wall_samples.clear()
	_qa_cpu_setup_samples.clear()
	_qa_cpu_render_samples.clear()
	_qa_gpu_samples.clear()
	_qa_prev_frame_usec = Time.get_ticks_usec()
	var shot: Dictionary = _qa_shots[idx]
	if shot.has("measure_frames"):
		_qa_warmup_frames = maxi(0, int(shot.get("warmup_frames", 120)))
		_qa_target_frames = _qa_warmup_frames + maxi(1, int(shot["measure_frames"]))
	else:
		_qa_warmup_frames = maxi(0, int(shot.get("warmup_frames", 12)))
		_qa_target_frames = maxi(_qa_warmup_frames + 4, int(shot.get("frames", 60)))
	_qa_wait_refl = bool(shot.get("wait_refl", true))

	_reset_qa_baseline_state(shot)

	if shot.has("view") and int(shot["view"]) >= 0:
		apply_viewpoint(int(shot["view"]))
	else:
		reset_to_bridge(false)
		if not shot.has("pos") and weather != null:
			weather.apply_weather(0)

	if shot.has("pos"):
		var pv: Variant = shot["pos"]
		if pv is Array and pv.size() == 3:
			avatar["pos"] = Vector3(float(pv[0]), float(pv[1]), float(pv[2]))
			if not (shot.has("view") and int(shot["view"]) >= 0):
				_resolve_place(false)
	if shot.has("yaw"):
		avatar["yaw"] = float(shot["yaw"])
	if shot.has("pitch"):
		avatar["pitch"] = float(shot["pitch"])
	if shot.has("first_person"):
		avatar["first_person"] = bool(shot["first_person"])
	else:
		avatar["first_person"] = true
	if shot.has("fly_mode"):
		avatar["fly_mode"] = bool(shot["fly_mode"])
	if shot.has("fov") and camera != null:
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
		camera.fov = clampf(float(shot["fov"]), MIN_FOV, 78.0)
	if shot.has("weather") and weather != null:
		weather.apply_weather(int(shot["weather"]))
	if weather != null:
		if shot.has("fixed_exposure"):
			weather.set_fixed_exposure_mode(bool(shot["fixed_exposure"]))

	if campus_ui != null:
		if shot.has("show_hud") and campus_ui.has_method("set_hud_visible"):
			campus_ui.call("set_hud_visible", bool(shot["show_hud"]))
		elif campus_ui.has_method("set_hud_visible"):
			campus_ui.call("set_hud_visible", true)
		if shot.has("show_debug") and campus_ui.has_method("set_debug_visible"):
			campus_ui.call("set_debug_visible", bool(shot["show_debug"]))
		if campus_ui.has_method("close_all_modals"):
			campus_ui.call("close_all_modals")
		var ui_modal := str(shot.get("ui_modal", "none"))
		_next_screen_2d = bool(shot.get("screen_2d", false))
		if ui_modal == "plan" and shot.has("plan_floor") and campus_ui.has_method("set_plan_floor"):
			campus_ui.call("set_plan_floor", int(shot["plan_floor"]))
		if ui_modal != "none" and campus_ui.has_method("open_modal"):
			campus_ui.call("open_modal", ui_modal)
		_next_screen_2d = false

	if campus_world != null:
		campus_world.update_avatar_transform(avatar)
	_snap_visual_pose()
	_apply_camera_transform()


func _capture_current_shot() -> void:
	var shot: Dictionary = _qa_shots[_qa_shot_idx]
	var out_path := str(shot.get("out", ""))
	var elapsed_s := maxf((Time.get_ticks_usec() - _qa_measure_start_usec) / 1000000.0, 0.001)
	var avg_fps := _qa_measure_frames / elapsed_s if _qa_measure_frames > 0 else _fps_smooth
	var objects_cnt := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
	var draw_calls := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var vram_mb: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0
	var tex_mb: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0
	var buf_mb: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)) / 1048576.0
	var wall_st: Dictionary = _summarize_samples(_qa_wall_samples)
	var cset_st: Dictionary = _summarize_samples(_qa_cpu_setup_samples)
	var cren_st: Dictionary = _summarize_samples(_qa_cpu_render_samples)
	var gpu_st: Dictionary = _summarize_samples(_qa_gpu_samples)
	var cpu_tot_samples := PackedFloat32Array()
	var n_cs: int = mini(_qa_cpu_setup_samples.size(), _qa_cpu_render_samples.size())
	cpu_tot_samples.resize(n_cs)
	for csi in n_cs:
		cpu_tot_samples[csi] = _qa_cpu_setup_samples[csi] + _qa_cpu_render_samples[csi]
	var ctot_st: Dictionary = _summarize_samples(cpu_tot_samples)
	var vp_sz: Vector2i = get_viewport().size
	var err: int = OK
	var luma_str: String = ""
	if not out_path.is_empty() or bool(shot.get("log_luma", false)):
		var img := get_viewport().get_texture().get_image()
		if not out_path.is_empty():
			err = img.save_png(out_path)
			if err != OK:
				_qa_shot_failed = true
		if bool(shot.get("log_luma", false)) and img != null and not img.is_empty():
			var iw: int = img.get_width()
			var ih: int = img.get_height()
			var split_y: int = int(float(ih) * 0.40)
			var sum_all: float = 0.0
			var cnt_all: int = 0
			var sum_top: float = 0.0
			var cnt_top: int = 0
			var sum_bot: float = 0.0
			var cnt_bot: int = 0
			var yy: int = 0
			while yy < ih:
				var xx: int = 0
				while xx < iw:
					var px: Color = img.get_pixel(xx, yy)
					var lum: float = (0.2126 * px.r + 0.7152 * px.g + 0.0722 * px.b) * 255.0
					sum_all += lum
					cnt_all += 1
					if yy < split_y:
						sum_top += lum
						cnt_top += 1
					else:
						sum_bot += lum
						cnt_bot += 1
					xx += 4
				yy += 4
			if cnt_all > 0 and cnt_top > 0 and cnt_bot > 0:
				luma_str = " luma=%.1f(top=%.1f,bot=%.1f)" % [sum_all / cnt_all, sum_top / cnt_top, sum_bot / cnt_bot]
	var p: Vector3 = avatar["pos"]
	var w_mode := weather.current_weather if weather != null else -1
	var tag: String = str(shot.get("tag", ""))
	var gm_lbl: String = weather.get_gi_mode_label() if weather != null else "--"
	var eff_sig: Dictionary = weather.get_weather_lighting_effective(w_mode) if weather != null else {}
	var sig_str: String = ""
	if not eff_sig.is_empty():
		sig_str = "mode=%s ae=%d exp=%.3f amb=%.2f sun=%.2f" % [
			gm_lbl,
			1 if bool(eff_sig["ae_enabled"]) else 0,
			float(eff_sig["exposure"]),
			float(eff_sig["ambient_energy"]),
			float(eff_sig["sun_energy"]),
		]
	var rt_key: String = str(shot.get("roundtrip_key", ""))
	if not rt_key.is_empty():
		if _qa_last_sig.has(rt_key):
			var prev_s: String = str(_qa_last_sig[rt_key])
			var ok_rt: bool = (prev_s == sig_str)
			print("[ROUNDTRIP] %s %s: %s" % [rt_key, "PASS" if ok_rt else "FAIL", sig_str if ok_rt else ("prev=[%s] cur=[%s]" % [prev_s, sig_str])])
			if not ok_rt:
				_qa_shot_failed = true
		else:
			_qa_last_sig[rt_key] = sig_str
	var mean_ms: float = float(wall_st["mean"]) if _qa_wall_samples.size() > 0 else (1000.0 / maxf(avg_fps, 0.1))
	var eff_fps: float = 1000.0 / maxf(mean_ms, 0.01)
	print("[GODOT_QA] shot=%d/%d tag=%s %s%s vp=%dx%d view=%d place=%s weather=%d avg_fps=%.1f avg_ms=%.2f p95_ms=%.2f p99_ms=%.2f peak_ms=%.2f cpu_ms=%.2f(set=%.2f,ren=%.2f,p99=%.2f) gpu_ms=%.2f(p95=%.2f,p99=%.2f) trans_peak_ms=%.2f(over16=%d/%d) obj=%d dc=%d prims=%d vram=%.1fMB(tex=%.1f,buf=%.1f) fov=%.1f pos=(%.2f,%.2f,%.2f) err=%d -> %s" % [
		_qa_shot_idx + 1,
		_qa_shots.size(),
		tag,
		sig_str,
		luma_str,
		vp_sz.x,
		vp_sz.y,
		current_view,
		place_name,
		w_mode,
		eff_fps,
		mean_ms,
		float(wall_st["p95"]),
		float(wall_st["p99"]),
		_qa_max_frame_ms,
		float(ctot_st["mean"]),
		float(cset_st["mean"]),
		float(cren_st["mean"]),
		float(ctot_st["p99"]),
		float(gpu_st["mean"]),
		float(gpu_st["p95"]),
		float(gpu_st["p99"]),
		_qa_trans_max_ms,
		_qa_trans_over16,
		_qa_trans_frames,
		objects_cnt,
		draw_calls,
		primitives,
		vram_mb,
		tex_mb,
		buf_mb,
		camera.fov if camera != null else DEFAULT_FOV,
		p.x, p.y, p.z,
		err,
		out_path if not out_path.is_empty() else "(no-png)",
	])
	_qa_bench_results.append({
		"tag": tag,
		"preset": str(shot.get("preset", "")),
		"ablation": str(shot.get("ablation", "")),
		"weather": w_mode,
		"fov": camera.fov if camera != null else DEFAULT_FOV,
		"vp": [vp_sz.x, vp_sz.y],
		"samples": _qa_wall_samples.size(),
		"avg_fps": eff_fps,
		"wall_ms": wall_st,
		"cpu_total_ms": ctot_st,
		"cpu_setup_ms": cset_st,
		"cpu_render_ms": cren_st,
		"gpu_ms": gpu_st,
		"trans_peak_ms": _qa_trans_max_ms,
		"trans_over16": _qa_trans_over16,
		"trans_frames": _qa_trans_frames,
		"objects": objects_cnt,
		"draw_calls": draw_calls,
		"primitives": primitives,
		"vram_mb": vram_mb,
		"tex_mb": tex_mb,
		"buf_mb": buf_mb,
	})
	if _qa_shot_idx + 1 < _qa_shots.size():
		_begin_qa_shot(_qa_shot_idx + 1)
	else:
		get_viewport().mesh_lod_threshold = _qa_saved_mesh_lod_threshold
		if campus_loader != null:
			campus_loader.set_parametric_lod_enabled(true)
			campus_loader.set_shadow_proxies_enabled(true)
		if weather != null:
			weather.set_water_ssr_override_steps(-1)
		if not _qa_bench_out_path.is_empty():
			var bf := FileAccess.open(_qa_bench_out_path, FileAccess.WRITE)
			if bf != null:
				bf.store_string(JSON.stringify({"results": _qa_bench_results}, "\t"))
				bf.close()
		get_tree().quit(1 if _qa_shot_failed else 0)


func _run_physics_tests() -> bool:
	if campus_world == null:
		print("[PHYSICS_TEST] FAIL missing campus_world")
		return false
	campus_world.ensure_initialized()
	var ph := campus_world.physics
	var sd := campus_world.scene_data
	var failures: Array[String] = []

	var report := func(label: String, ok: bool, detail: String) -> void:
		print("[PHYSICS_TEST] %s %s: %s" % ["PASS" if ok else "FAIL", label, detail])
		if not ok:
			failures.append(label)

	# 1. Node bindings
	var bound := campus_world.get_bound_summary()
	var bind_ok: bool = int(bound["doors"]) == 100 and int(bound["balconies"]) == 50 and int(bound["lifts"]) == 2 and int(bound["ropes"]) == 2
	report.call("node_bindings", bind_ok, "doors=%d/100 balconies=%d/50 lifts=%d/2 ropes=%d/2 blocks=%d" % [
		int(bound["doors"]), int(bound["balconies"]), int(bound["lifts"]), int(bound["ropes"]), ph.block_count()
	])

	# 2. Zhuangyuan bridge height
	var by := ph.sample_height(0.0, 0.0, 1.47)
	report.call("bridge_height", absf(by - 1.47) < 0.05, "sample_height(0,0,1.47)=%.3f" % by)
	var landing_y := ph.sample_height(34.0, 0.0, 40.5)
	report.call("flight_landing", absf(landing_y - 20.39) < 0.001, "east wing y=%.3f (6F)" % landing_y)

	# 3. Wall collision stop (probe an actual static wall block)
	var wall_ok := false
	var wall_detail := "no wall block found"
	for bi in ph.block_count():
		var bp := ph.get_block_pose(bi)
		if bool(bp["disabled"]) or float(bp["lo"]) > 0.5 or float(bp["hi"]) < 2.0:
			continue
		var wx: float = float(bp["x"])
		var wz: float = float(bp["z"])
		var wc: float = float(bp["c"])
		var ws: float = float(bp["s"])
		var bw := ph.get_block_w(bi)
		var bd := ph.get_block_d(bi)
		if bw > 0.4 and bw < 3.0 and bd < 0.35 and absf(wx) < 60.0 and absf(wz) < 60.0:
			var nx := ws
			var nz := wc
			var start_p := Vector3(wx + nx * (bd + 0.75), ph.sample_height(wx + nx * (bd + 0.75), wz + nz * (bd + 0.75), 0.1), wz + nz * (bd + 0.75))
			var moved_p := ph.move_player(start_p, -nx * 1.5, -nz * 1.5)
			var clearance := (moved_p.x - wx) * nx + (moved_p.z - wz) * nz - bd
			wall_ok = absf(clearance - PhysicsWorld.RADIUS) < 0.001
			wall_detail = "block=%d clearance=%.4f expected=%.4f" % [bi, clearance, PhysicsWorld.RADIUS]
			break
	report.call("wall_collision", wall_ok, wall_detail)

	# 4. Wing stairs elevation (east wing south stairs at z=32.5, x=38..42)
	var st_low := ph.sample_height(37.8, 32.5, 0.1)
	var st_mid := ph.sample_height(39.725, 32.5, 1.0)
	var st_high := ph.sample_height(41.65, 32.5, 2.0)
	var st_ok := st_mid > st_low + 0.4 and st_high > st_mid + 0.4
	report.call("wing_stairs", st_ok, "low=%.2f mid=%.2f high=%.2f" % [st_low, st_mid, st_high])

	# 5. Atrium well prevents stepping into open void on upper floor
	var p_edge := Vector3(35.0, 4.19, -11.0)
	var well_hit := false
	var well_detail := "not triggered"
	for tx in range(350, 382, 2):
		var fx := float(tx) * 0.1
		if ph._in_well(fx, -11.5):
			var before_p := Vector3(fx - 0.5, ph.sample_height(fx - 0.5, -11.5, 4.19), -11.5)
			var after_p := ph.move_player(before_p, 0.5, 0.0)
			well_hit = not ph._in_well(after_p.x, after_p.z)
			well_detail = "well=(%.2f,-11.5) after=(%.2f,%.2f)" % [fx, after_p.x, after_p.z]
			break
	report.call("atrium_well", well_hit, well_detail)

	# 6. School door open/close + OBB pose update
	var d0: Dictionary = campus_world.school_doors[0]
	var d0_block := int(d0["block"])
	var pose_open := ph.get_block_pose(d0_block)
	d0["goal"] = 0.0
	var test_av := avatar.duplicate(true)
	test_av["pos"] = Vector3(100.0, 0.069, 100.0) # Far away so unobstructed
	for _k in 60:
		campus_world.tick(0.02, test_av)
	var pose_closed := ph.get_block_pose(d0_block)
	var d_moved := Vector2(float(pose_closed["x"]) - float(pose_open["x"]), float(pose_closed["z"]) - float(pose_open["z"])).length()
	var door_ok := absf(float(d0["phase"])) < 0.01 and d_moved > 0.2
	report.call("school_door", door_ok, "phase=%.2f obb_delta=%.3fm" % [float(d0["phase"]), d_moved])

	# 7. Balcony double door open/close + OBB pose update
	var b0: Dictionary = campus_world.balconies[0]
	var b0_l_open := ph.get_block_pose(int(b0["left_block"]))
	b0["goal"] = 0.0
	for _k in 60:
		campus_world.tick(0.02, test_av)
	var b0_l_closed := ph.get_block_pose(int(b0["left_block"]))
	var b_moved := Vector2(float(b0_l_closed["x"]) - float(b0_l_open["x"]), float(b0_l_closed["z"]) - float(b0_l_open["z"])).length()
	var balc_ok := absf(float(b0["phase"])) < 0.01 and b_moved > 0.2
	report.call("balcony_door", balc_ok, "phase=%.2f obb_delta=%.3fm" % [float(b0["phase"]), b_moved])

	# 8. Lift 1F -> 3F ride carrying avatar (SE lift, side=+1, center ~(28.17, 0.069, 32.8))
	var lift_av := avatar.duplicate(true)
	lift_av["pos"] = Vector3(28.17, 0.069, 32.8)
	campus_world.tick(0.02, lift_av)
	var inside_lift_idx := int(lift_av["active_lift_index"])
	campus_world.command_lift(3, lift_av)
	for _k in 240:
		campus_world.tick(0.02, lift_av)
	var ly := (lift_av["pos"] as Vector3).y
	var lift_ok := inside_lift_idx >= 0 and absf(ly - 8.10) < 0.05
	report.call("lift_ride", lift_ok, "lift_idx=%d final_y=%.3f (target 8.10)" % [inside_lift_idx, ly])

	# 8b. Lift active walking collision during 1F -> 4F ascent (no floor drop / wall escape)
	var walk_av := avatar.duplicate(true)
	walk_av["pos"] = Vector3(28.17, 0.069, 32.8)
	campus_world.tick(0.02, walk_av)
	var se_lift: Dictionary = campus_world.lifts[1]
	se_lift["current_floor"] = 0
	se_lift["target_floor"] = 0
	se_lift["height"] = 0.069
	se_lift["open"] = 0.0
	se_lift["riding"] = false
	campus_world.tick(0.02, walk_av)
	campus_world.command_lift(4, walk_av)
	var max_y_err := 0.0
	var stayed_inside_x := true
	for _k in 260:
		campus_world.tick(0.02, walk_av)
		var lh := float(se_lift["height"])
		walk_av["pos"] = ph.move_player(walk_av["pos"] as Vector3, 0.04 if _k % 120 < 60 else -0.04, 0.01)
		var wp := walk_av["pos"] as Vector3
		max_y_err = maxf(max_y_err, absf(wp.y - lh))
		if wp.x < 26.10 or wp.x > 30.40:
			stayed_inside_x = false
	var wf_y := (walk_av["pos"] as Vector3).y
	var walk_lift_ok := absf(wf_y - 12.15) < 0.05 and max_y_err < 0.005 and stayed_inside_x
	report.call("lift_walk_collision", walk_lift_ok, "final_y=%.3f (target 12.15) max_y_err=%.4f stayed_x=%s" % [wf_y, max_y_err, str(stayed_inside_x)])

	# 8c. Lift hoist rope retraction at 5F (zero interior clipping)
	var rope_av := avatar.duplicate(true)
	rope_av["pos"] = Vector3(28.17, 16.20, 32.8)
	se_lift["current_floor"] = 4
	se_lift["target_floor"] = 4
	se_lift["height"] = 16.20
	se_lift["riding"] = false
	campus_world.tick(0.02, rope_av)
	var rope_ok := false
	var rope_detail := "missing rope_node"
	if se_lift["rope_node"] is Node3D:
		var rn := se_lift["rope_node"] as Node3D
		var rope_bottom_y := rn.global_position.y + rn.scale.y * 3.496
		var cab_roof_y := 16.20 + 3.385
		rope_ok = rope_bottom_y > cab_roof_y and absf(rope_bottom_y - (3.496 + (16.20 - 0.069))) < 0.02
		rope_detail = "rope_bottom_y=%.3f cab_roof_y=%.3f scale_y=%.3f" % [rope_bottom_y, cab_roof_y, rn.scale.y]
	report.call("lift_ropes_no_clip", rope_ok, rope_detail)

	# 8d. The car continues moving after the rider returns to the bridge.
	campus_world.command_lift(6, rope_av)
	for _k in 30:
		campus_world.tick_world_mechanisms(0.02, rope_av)
	var old_height := float(se_lift["height"])
	var bridge := Vector3(0.0, by, 0.0)
	rope_av["pos"] = bridge
	campus_world.tick_world_mechanisms(0.02, rope_av)
	var detached: bool = rope_av["pos"] == bridge and int(rope_av["active_lift_index"]) == -1 and not bool(rope_av["riding_lift"])
	report.call("leave_moving_lift", detached and float(se_lift["height"]) > old_height, "bridge=%s" % rope_av["pos"])

	# 8e. Zhizhi 1F stilt hall, lift foyer entry, removed tree & shifted palm colliders
	var se_l: Dictionary = campus_world.lifts[1]
	se_l["current_floor"] = 0
	se_l["target_floor"] = 0
	se_l["height"] = 0.069
	se_l["open"] = 0.0
	se_l["riding"] = false
	var sw_l: Dictionary = campus_world.lifts[0]
	sw_l["current_floor"] = 0
	sw_l["target_floor"] = 0
	sw_l["height"] = 0.069
	sw_l["open"] = 0.0
	sw_l["riding"] = false
	var foyer_av := avatar.duplicate(true)
	foyer_av["pos"] = Vector3(32.0, 0.069, 32.8)
	for _k in 90:
		campus_world.tick(0.02, foyer_av)
	# Walk straight across SE lift foyer & south stilt hall (where shifted index 4981 previously dropped a slab)
	var p_foyer := ph.move_player(Vector3(31.5, 0.069, 35.5), 4.0, 0.0)
	var p_stilt := ph.move_player(Vector3(35.0, 0.069, 35.0), 0.0, -24.0)
	var p_enter := ph.move_player(Vector3(32.0, 0.069, 32.8), -3.5, 0.0)
	# Walk straight through removed SE corner tree spot (19.68, 27.86) and check shifted palm at (10.0, -37.99)
	var p_tree := ph.move_player(Vector3(18.5, 0.069, 27.86), 2.5, 0.0)
	var p_palm_old := ph.move_player(Vector3(8.8, 0.069, -40.69), 2.4, 0.0)
	var p_palm_new := ph.move_player(Vector3(8.8, 0.069, -37.99), 2.4, 0.0)
	# Verify tapered parterre colliders leave diagonal arcade walkway open in all 4 quadrants and block the real curb
	var parterre_walk_ok := true
	for sx_v in [-1.0, 1.0]:
		var sx_f: float = float(sx_v)
		for sz_v in [-1.0, 1.0]:
			var sz_f: float = float(sz_v)
			var p_pw := ph.move_player(Vector3(sx_f * 25.27, 0.069, sz_f * 18.90), -sx_f * 2.3, -sz_f * 1.3)
			if absf(p_pw.x - sx_f * 22.97) > 0.05 or absf(p_pw.z - sz_f * 17.60) > 0.05:
				parterre_walk_ok = false
	var p_curb := ph.move_player(Vector3(25.27, 0.069, 18.90), -4.5, -4.5)
	var parterre_curb_ok := p_curb.x > 21.5 and p_curb.z > 15.0
	var zhizhi_ok := absf(p_foyer.x - 35.5) < 0.05 and absf(p_stilt.z - 11.0) < 0.05 \
		and p_enter.x < 29.0 and absf(p_tree.x - 21.0) < 0.05 \
		and absf(p_palm_old.x - 11.2) < 0.05 and p_palm_new.x < 9.65 \
		and parterre_walk_ok and parterre_curb_ok
	report.call("zhizhi_and_tree_colliders", zhizhi_ok, "foyer_x=%.2f stilt_z=%.2f enter_x=%.2f tree_x=%.2f palm_old_x=%.2f palm_new_x=%.2f parterre_ok=%s/%s curb=(%.2f,%.2f)" % [
		p_foyer.x, p_stilt.z, p_enter.x, p_tree.x, p_palm_old.x, p_palm_new.x, str(parterre_walk_ok), str(parterre_curb_ok), p_curb.x, p_curb.z
	])

	# 8f. Juqingyuan pond flagpole air-wall removal & real pond basin wading
	var p_east := ph.move_player(Vector3(15.0, 0.069, 0.0), -5.5, 0.0)
	var p_ring := ph.move_player(Vector3(11.17, 0.116, 0.0), -0.67, 3.8)
	var p_moat_in := ph.move_player(Vector3(15.0, 0.069, 5.0), -3.0, 0.0)
	var p_moat_out := ph.move_player(p_moat_in, 3.0, 0.0)
	var p_inner_in := ph.move_player(Vector3(9.2, 0.191, 0.0), -4.2, 0.0)
	var p_inner_out := ph.move_player(p_inner_in, 4.2, 0.0)
	var pond_ok := absf(p_east.x - 9.5) < 0.05 and absf(p_east.y - 0.191) < 0.02 \
		and p_ring.z > 3.6 and absf(p_ring.x - 10.50) < 0.10 \
		and p_moat_in.y < -0.45 and absf(p_moat_out.x - 15.0) < 0.05 \
		and p_inner_in.y < -0.95 and absf(p_inner_out.x - 9.2) < 0.05
	report.call("pond_flagpole_and_wade", pond_ok, "east=(%.2f,%.3f) ring=(%.2f,%.2f) moat=(%.2f->%.2f) inner=(%.2f->%.2f)" % [
		p_east.x, p_east.y, p_ring.x, p_ring.z, p_moat_in.y, p_moat_out.x, p_inner_in.y, p_inner_out.x
	])

	# 9. Seating sit/stand
	var seat0: Dictionary = campus_world.seats[0]
	var sp: Vector3 = seat0["pos"]
	var seat_av := avatar.duplicate(true)
	seat_av["pos"] = Vector3(sp.x, sp.y - 0.48, sp.z)
	var sit_msg := campus_world.toggle_seat(seat_av)
	var was_seated := bool(seat_av["seated"])
	var stand_msg := campus_world.toggle_seat(seat_av)
	var seat_ok := was_seated and not bool(seat_av["seated"])
	report.call("seating", seat_ok, "sit='%s' stand='%s'" % [sit_msg, stand_msg])
	# SE office chair is within reach but behind the fixed glass panel.
	seat_av["pos"] = Vector3(36.4, 16.2, 37.827)
	var blocked := campus_world.toggle_seat(seat_av).is_empty()
	seat_av["pos"] = Vector3(37.784, 16.2, 38.55)
	var accessible := not campus_world.toggle_seat(seat_av).is_empty()
	report.call("seat_visibility", blocked and accessible, "outside blocked=%s inside accessible=%s" % [blocked, accessible])

	# 10. SceneData place naming
	var p_bridge := sd.describe_place(Vector3(0.0, 1.47, 0.0))
	var p_e503 := sd.describe_place(Vector3(44.8, 16.34, 11.8))
	var p_lib := sd.describe_place(Vector3(-90.0, 2.47, 15.0))
	var place_ok := str(p_bridge["name"]) == "状元桥" and str(p_e503["name"]).contains("东 503") and str(p_lib["name"]).contains("图书馆")
	report.call("place_names", place_ok, "bridge=%s e503=%s lib=%s" % [p_bridge["name"], p_e503["name"], p_lib["name"]])

	# 11. Jinde 2F/5F expanded rooms, doorway entry, aisles, glazing collision & place names
	var d_w2 := ph.move_player(Vector3(-29.55, 4.05, 38.8), 0.0, 2.4)
	var d_m1 := ph.move_player(Vector3(-10.65, 4.05, 38.8), 0.0, 2.4)
	var d_m2 := ph.move_player(Vector3(1.35, 4.05, 38.8), 0.0, 2.4)
	var d_e2 := ph.move_player(Vector3(29.55, 4.05, 38.8), 0.0, 2.4)
	var doors_ok: bool = d_w2.z > 40.9 and d_m1.z > 40.9 and d_m2.z > 40.9 and d_e2.z > 40.9

	var sw_2f := ph.move_player(Vector3(-22.0, 4.05, 47.6), 0.0, 1.3)
	var sw_5f := ph.move_player(Vector3(6.0, 16.20, 48.0), 0.0, 0.9)
	var slab_ok: bool = sw_2f.z > 48.6 and absf(sw_2f.y - 4.05) < 0.02 \
		and sw_5f.z > 48.6 and absf(sw_5f.y - 16.20) < 0.02

	var m1_col := ph.move_player(Vector3(-6.325, 4.05, 42.2), 0.0, 4.6)
	var m1_row := ph.move_player(Vector3(-9.6, 4.05, 44.70), 8.8, 0.0)
	var p5_row := ph.move_player(Vector3(-6.225, 16.20, 42.0), 0.0, 5.0)
	var p5_ctr := ph.move_player(Vector3(-10.0, 16.20, 44.55), 9.0, 0.0)
	var aisles_ok: bool = m1_col.z > 46.5 and m1_row.x > -1.0 \
		and p5_row.z > 46.7 and p5_ctr.x > -1.2

	var g_frost := ph.move_player(Vector3(-22.0, 4.05, 38.6), 0.0, 2.4)
	var g_clear := ph.move_player(Vector3(-6.0, 4.05, 38.6), 0.0, 2.4)
	var sight_blocked: bool = not ph.clear_sight(Vector3(-6.0, 5.5, 38.6), Vector3(-6.0, 5.5, 41.5))
	var glass_ok: bool = g_frost.z < 39.5 and g_clear.z < 39.5 and sight_blocked

	var j_names_ok: bool = str(sd.describe_place(Vector3(-22.0, 4.05, 48.9))["name"]).contains("西教师办公室") \
		and str(sd.describe_place(Vector3(-6.0, 4.05, 44.55))["name"]).contains("数学建模室Ⅰ") \
		and str(sd.describe_place(Vector3(6.0, 4.05, 44.55))["name"]).contains("数学建模室Ⅱ") \
		and str(sd.describe_place(Vector3(22.0, 4.05, 48.9))["name"]).contains("东教师办公室") \
		and str(sd.describe_place(Vector3(-6.0, 16.20, 48.9))["name"]).contains("力学实验室") \
		and str(sd.describe_place(Vector3(6.0, 16.20, 48.9))["name"]).contains("电学实验室") \
		and str(sd.describe_place(Vector3(22.0, 16.20, 48.9))["name"]).contains("5F 东教师办公室")
	report.call("jinde_2f_5f_rooms", doors_ok and slab_ok and aisles_ok and glass_ok and j_names_ok,
		"doors=%s(%.2f,%.2f,%.2f,%.2f) slab=%s(%.2f/%.2f) aisles=%s(m1=%.2f,%.2f p5=%.2f,%.2f) glass=%s(%.2f,%.2f,sight=%s) names=%s" % [
			str(doors_ok), d_w2.z, d_m1.z, d_m2.z, d_e2.z,
			str(slab_ok), sw_2f.z, sw_5f.z,
			str(aisles_ok), m1_col.z, m1_row.x, p5_row.z, p5_ctr.x,
			str(glass_ok), g_frost.z, g_clear.z, str(sight_blocked),
			str(j_names_ok),
		])

	return failures.is_empty()


func _run_douzero_test(ref_path: String) -> bool:
	if not FileAccess.file_exists(ref_path):
		print("[DOUZERO_TEST] FAIL missing ref JSON: %s" % ref_path)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ref_path))
	if not (parsed is Dictionary):
		print("[DOUZERO_TEST] FAIL invalid JSON")
		return false
	var inf := DouzeroInference.new()
	if not inf.load_weights():
		print("[DOUZERO_TEST] FAIL load_weights")
		return false
	var ok := inf.using_gpu
	print("[DOUZERO_TEST] backend=%s" % ("Vulkan FP16" if inf.using_gpu else "CPU FP16"))
	var cases: Array = (parsed as Dictionary)["cases"]
	for cv in cases:
		var c: Dictionary = cv
		var rid := int(c["role_id"])
		var rname := str(c["role_name"])
		var z := PackedFloat32Array()
		for v in (c["z"] as Array):
			z.append(float(v))
		var x_na := PackedFloat32Array()
		for v in (c["x_no_action"] as Array):
			x_na.append(float(v))
		var act_flat := PackedFloat32Array()
		for v in (c["actions_flat"] as Array):
			act_flat.append(float(v))
		var ref_q: Array = c["q_fp32"]
		var ref_am := int(c["argmax"])
		var k := ref_q.size()

		# Warmup 1 call, then benchmark 2nd call
		var _warm := inf.evaluate_batch(rid, z, x_na, act_flat, k)
		var out_q := inf.evaluate_batch(rid, z, x_na, act_flat, k)
		var gpu_ms := inf.last_infer_ms
		var max_diff := 0.0
		var got_am := 0
		var best_v := -1.0e9
		for i in range(k):
			var d := absf(out_q[i] - float(ref_q[i]))
			if d > max_diff:
				max_diff = d
			if out_q[i] > best_v:
				best_v = out_q[i]
				got_am = i
		var pass_case := (max_diff < 5e-3) and (got_am == ref_am)
		if not pass_case:
			ok = false
		print("[DOUZERO_TEST] %s %s: batch=%d max_diff=%.6f argmax=%d(ref=%d) gpu_ms=%.3f" % [
			"PASS" if pass_case else "FAIL", rname, k, max_diff, got_am, ref_am, gpu_ms
		])
	inf.dispose()
	return ok


func _run_generals_test(ref_path: String) -> bool:
	if not FileAccess.file_exists(ref_path):
		print("[GENERALS_TEST] FAIL missing ref JSON: %s" % ref_path)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ref_path))
	if not (parsed is Dictionary):
		print("[GENERALS_TEST] FAIL invalid JSON")
		return false
	var inf := GeneralsInference.new()
	if not inf.load_weights():
		print("[GENERALS_TEST] FAIL load_weights")
		return false
	var ok := inf.using_gpu
	print("[GENERALS_TEST] backend=%s" % ("Vulkan FP16" if inf.using_gpu else "CPU"))
	var cases: Array = (parsed as Dictionary)["cases"]
	var b := cases.size()
	var in_ch: int = GeneralsInference.IN_CH
	var n_cells: int = GeneralsInference.N_CELLS
	var n_move: int = GeneralsInference.N_MOVE_LOGITS
	var n_act: int = GeneralsInference.N_ACTIONS
	var obs_batch := PackedFloat32Array()
	obs_batch.resize(b * in_ch * n_cells)
	for ci in range(b):
		var c: Dictionary = cases[ci]
		var obs_arr: Array = c["obs"]
		var off := ci * in_ch * n_cells
		for i in range(in_ch * n_cells):
			obs_batch[off + i] = float(obs_arr[i])

	var _warm := inf.evaluate_batch(obs_batch, b)
	var got_batch := inf.evaluate_batch(obs_batch, b)
	var b3_ms := inf.last_infer_ms
	for ci in range(b):
		var c: Dictionary = cases[ci]
		var ref_logits: Array = c["logits"]
		var mask_arr: Array = c["mask"]
		var ref_am := int(c["argmax"])
		var off := ci * n_act
		var max_diff := 0.0
		var dot := 0.0
		var n_a := 0.0
		var n_b := 0.0
		var got_am := n_move
		var best_v := -1.0e9
		for i in range(n_act):
			var gv := got_batch[off + i]
			var rv := float(ref_logits[i])
			max_diff = maxf(max_diff, absf(gv - rv))
			dot += gv * rv
			n_a += gv * gv
			n_b += rv * rv
			if int(mask_arr[i]) != 0 and gv > best_v:
				best_v = gv
				got_am = i
		var cos_sim := dot / maxf(sqrt(n_a * n_b), 1e-8)
		var pass_c := (cos_sim > 0.999) and (max_diff < 5e-2) and (got_am == ref_am)
		if not pass_c:
			ok = false
		print("[GENERALS_TEST] %s case=%d max_diff=%.6f cos=%.6f argmax=%d(ref=%d)" % [
			"PASS" if pass_c else "FAIL", ci, max_diff, cos_sim, got_am, ref_am
		])

	# Benchmark batch=7 (7 AI opponents in one pass)
	var obs7 := PackedFloat32Array()
	obs7.resize(7 * in_ch * n_cells)
	for ci in range(7):
		var src_c := ci % b
		var c: Dictionary = cases[src_c]
		var obs_arr: Array = c["obs"]
		var off := ci * in_ch * n_cells
		for i in range(in_ch * n_cells):
			obs7[off + i] = float(obs_arr[i])
	var _w7 := inf.evaluate_batch(obs7, 7)
	var _g7 := inf.evaluate_batch(obs7, 7)
	print("[GENERALS_TEST] timing: batch=3 %.3f ms | batch=7 %.3f ms" % [b3_ms, inf.last_infer_ms])
	inf.dispose()
	return ok
