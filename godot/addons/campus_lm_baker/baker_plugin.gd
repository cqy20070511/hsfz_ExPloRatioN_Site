@tool
extends EditorPlugin

const TMP_DIR := "res://assets/gi/_tmp_bake"
const TMP_MESH_DIR := TMP_DIR + "/meshes"
const DAY_SCENE := TMP_DIR + "/bake_day.tscn"
const NIGHT_SCENE := TMP_DIR + "/bake_night.tscn"
const TMP_DAY_LMBAKE := TMP_DIR + "/tmp_day.lmbake"
const TMP_NIGHT_LMBAKE := TMP_DIR + "/tmp_night.lmbake"
const OUT_DAY_RES := "res://assets/gi/campus_lm_day.res"
const OUT_NIGHT_RES := "res://assets/gi/campus_lm_night.res"

const PARAM_BIN := "res://assets/campus/campus_param.bin"
const LUMINAIRES_JSON := "res://assets/data/bake_luminaires.json"
const TREES_GLTF := "res://assets/trees/campus_trees.gltf"
const TREES_JSON := "res://assets/trees/tree_instances.json"

const MAT_UNLIT := 1 << 0
const MAT_TRANSPARENT := 1 << 1
const MAT_DOUBLE_SIDE := 1 << 2
const MAT_LIGHT := 1 << 7
const MAT_ALPHA_TEST := 1 << 9

enum Stage {
	IDLE,
	WAIT_READY,
	BUILD_SCENES,
	WAIT_SCAN_SCENES,
	OPEN_DAY,
	WAIT_DAY_BTN,
	WAIT_DAY_BAKE,
	OPEN_NIGHT,
	WAIT_NIGHT_BTN,
	WAIT_NIGHT_BAKE,
	WAIT_IMPORT,
	PACK_AND_REPORT,
	DONE,
}

var _stage: int = Stage.IDLE
var _timer: float = 0.0
var _wait_frames: int = 0
var _sel_sent: bool = false
var _dialog_sent: bool = false
var _last_open_retry: float = 0.0
var _bake_start_msec: int = 0
var _bake_started_mtime: int = 0
var _day_only: bool = false
var _day_bake_s: float = 0.0
var _night_bake_s: float = 0.0
var _expected_lm_users: Array[String] = []
var _dynamic_gi_cells: Array[Dictionary] = []


func _enter_tree() -> void:
	if OS.get_environment("CAMPUS_LM_AUTO_BAKE") != "1":
		return
	_day_only = (OS.get_environment("CAMPUS_LM_DAY_ONLY") == "1")
	print("[CampusLMBaker] CAMPUS_LM_AUTO_BAKE=1 detected — starting full-campus %s LightmapGI bake" % ("DAY_ONLY" if _day_only else "Day/Night"))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED, 0)
	OS.low_processor_usage_mode = false
	_stage = Stage.WAIT_READY
	_wait_frames = 0
	set_process(true)


func _exit_tree() -> void:
	set_process(false)


func _process(delta: float) -> void:
	if _stage == Stage.IDLE or _stage == Stage.DONE:
		return
	_timer += delta
	_wait_frames += 1

	match _stage:
		Stage.WAIT_READY:
			var efs: EditorFileSystem = EditorInterface.get_resource_filesystem()
			if _wait_frames >= 20 and (efs == null or not efs.is_scanning()):
				_stage = Stage.BUILD_SCENES
				_timer = 0.0

		Stage.BUILD_SCENES:
			if not _build_bake_scenes():
				_fail_and_quit("build_scenes_failed")
				return
			var efs_scan: EditorFileSystem = EditorInterface.get_resource_filesystem()
			if efs_scan != null:
				efs_scan.scan()
			_stage = Stage.WAIT_SCAN_SCENES
			_timer = 0.0
			_wait_frames = 0

		Stage.WAIT_SCAN_SCENES:
			var efs_s: EditorFileSystem = EditorInterface.get_resource_filesystem()
			if _wait_frames >= 12 and (efs_s == null or not efs_s.is_scanning()):
				_stage = Stage.OPEN_DAY
				_timer = 0.0
				_wait_frames = 0

		Stage.OPEN_DAY:
			print("[CampusLMBaker] Opening Day scene: %s" % DAY_SCENE)
			EditorInterface.set_main_screen_editor("3D")
			EditorInterface.open_scene_from_path(DAY_SCENE)
			EditorInterface.reload_scene_from_path(DAY_SCENE)
			_dialog_sent = false
			_sel_sent = false
			_last_open_retry = 0.0
			_wait_frames = 0
			_timer = 0.0
			_stage = Stage.WAIT_DAY_BTN

		Stage.WAIT_DAY_BTN:
			if _wait_frames < 12:
				return
			var r_day: Node = EditorInterface.get_edited_scene_root()
			if r_day == null or r_day.name != "CampusBakeRoot" or r_day.get_node_or_null("BakeSunDyn") == null:
				if _timer - _last_open_retry > 3.0:
					_last_open_retry = _timer
					EditorInterface.open_scene_from_path(DAY_SCENE)
					EditorInterface.reload_scene_from_path(DAY_SCENE)
				if _timer > 40.0:
					_fail_and_quit("day_scene_not_opened")
				return
			if not _sel_sent:
				_select_lightmap_node()
				_sel_sent = true
				_wait_frames = 0
				return
			if _wait_frames < 8:
				return
			if _trigger_bake_button(TMP_DAY_LMBAKE):
				_bake_start_msec = Time.get_ticks_msec()
				_bake_started_mtime = _get_file_mtime(TMP_DAY_LMBAKE)
				_stage = Stage.WAIT_DAY_BAKE
				_timer = 0.0
			elif _timer > 45.0:
				_fail_and_quit("day_bake_button_not_found")

		Stage.WAIT_DAY_BAKE:
			_handle_file_dialog_if_visible(TMP_DAY_LMBAKE)
			if _dialog_sent and _log_visible_accept_dialogs(EditorInterface.get_base_control()):
				return
			if _timer > 5.0 and _is_bake_finished(TMP_DAY_LMBAKE, _bake_started_mtime):
				_day_bake_s = float(Time.get_ticks_msec() - _bake_start_msec) / 1000.0
				print("[CampusLMBaker] Day bake finished in %.2f s" % _day_bake_s)
				if _day_only:
					var efs_d: EditorFileSystem = EditorInterface.get_resource_filesystem()
					if efs_d != null:
						efs_d.scan()
					_stage = Stage.WAIT_IMPORT
				else:
					_stage = Stage.OPEN_NIGHT
				_timer = 0.0
				_wait_frames = 0
			elif _timer > 1200.0:
				_fail_and_quit("day_bake_timeout")

		Stage.OPEN_NIGHT:
			if _wait_frames < 10:
				return
			print("[CampusLMBaker] Opening Night scene: %s" % NIGHT_SCENE)
			EditorInterface.set_main_screen_editor("3D")
			EditorInterface.open_scene_from_path(NIGHT_SCENE)
			EditorInterface.reload_scene_from_path(NIGHT_SCENE)
			_dialog_sent = false
			_sel_sent = false
			_last_open_retry = 0.0
			_wait_frames = 0
			_timer = 0.0
			_stage = Stage.WAIT_NIGHT_BTN

		Stage.WAIT_NIGHT_BTN:
			if _wait_frames < 12:
				return
			var r_nt: Node = EditorInterface.get_edited_scene_root()
			if r_nt == null or r_nt.name != "CampusBakeRoot" or r_nt.get_node_or_null("BakeSunDyn") != null:
				if _timer - _last_open_retry > 3.0:
					_last_open_retry = _timer
					EditorInterface.open_scene_from_path(NIGHT_SCENE)
					EditorInterface.reload_scene_from_path(NIGHT_SCENE)
				if _timer > 40.0:
					_fail_and_quit("night_scene_not_opened")
				return
			if not _sel_sent:
				_select_lightmap_node()
				_sel_sent = true
				_wait_frames = 0
				return
			if _wait_frames < 8:
				return
			if _trigger_bake_button(TMP_NIGHT_LMBAKE):
				_bake_start_msec = Time.get_ticks_msec()
				_bake_started_mtime = _get_file_mtime(TMP_NIGHT_LMBAKE)
				_stage = Stage.WAIT_NIGHT_BAKE
				_timer = 0.0
			elif _timer > 45.0:
				_fail_and_quit("night_bake_button_not_found")

		Stage.WAIT_NIGHT_BAKE:
			_handle_file_dialog_if_visible(TMP_NIGHT_LMBAKE)
			if _dialog_sent and _log_visible_accept_dialogs(EditorInterface.get_base_control()):
				return
			if _timer > 5.0 and _is_bake_finished(TMP_NIGHT_LMBAKE, _bake_started_mtime):
				_night_bake_s = float(Time.get_ticks_msec() - _bake_start_msec) / 1000.0
				print("[CampusLMBaker] Night bake finished in %.2f s" % _night_bake_s)
				var efs: EditorFileSystem = EditorInterface.get_resource_filesystem()
				if efs != null:
					efs.scan()
				_stage = Stage.WAIT_IMPORT
				_timer = 0.0
				_wait_frames = 0
			elif _timer > 1200.0:
				_fail_and_quit("night_bake_timeout")

		Stage.WAIT_IMPORT:
			var efs2: EditorFileSystem = EditorInterface.get_resource_filesystem()
			if _wait_frames >= 25 and (efs2 == null or not efs2.is_scanning()):
				_stage = Stage.PACK_AND_REPORT
			elif _timer > 180.0:
				_stage = Stage.PACK_AND_REPORT

		Stage.PACK_AND_REPORT:
			var ok_r: bool = _pack_and_write_report()
			_stage = Stage.DONE
			get_tree().quit(0 if ok_r else 1)


func _fail_and_quit(reason: String) -> void:
	push_error("[CampusLMBaker] ABORT: %s" % reason)
	var f: FileAccess = FileAccess.open(_get_report_path(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"ok": false, "error": reason}, "  "))
		f.close()
	_stage = Stage.DONE
	get_tree().quit(1)


func _get_file_mtime(res_path: String) -> int:
	var abs_p: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(abs_p):
		return 0
	return int(FileAccess.get_modified_time(abs_p))


func _find_bake_button(node: Node) -> Button:
	if node is Button:
		var b: Button = node as Button
		if b.visible and (b.text == "Bake Lightmaps" or b.text == "烘焙光照贴图" or b.text == b.tr("Bake Lightmaps")):
			return b
	for ch in node.get_children():
		var found: Button = _find_bake_button(ch)
		if found != null:
			return found
	return null


func _find_visible_file_dialog(node: Node) -> EditorFileDialog:
	var preferred: EditorFileDialog = _find_matching_file_dialog(node, true)
	if preferred != null:
		return preferred
	return _find_matching_file_dialog(node, false)


func _find_matching_file_dialog(node: Node, require_title_match: bool) -> EditorFileDialog:
	if node is EditorFileDialog:
		var d: EditorFileDialog = node as EditorFileDialog
		if d.visible:
			if not require_title_match:
				return d
			var t_low: String = d.title.to_lower()
			if t_low.contains("lightmap") or d.title.contains("光照贴图"):
				return d
	for ch in node.get_children():
		var found: EditorFileDialog = _find_matching_file_dialog(ch, require_title_match)
		if found != null:
			return found
	return null


func _log_visible_accept_dialogs(node: Node) -> bool:
	if node is AcceptDialog and not (node is EditorFileDialog):
		var d: AcceptDialog = node as AcceptDialog
		if d.visible:
			print("[CampusLMBaker] DIALOG title=%s text=%s" % [d.title, d.dialog_text])
			_fail_and_quit("editor_dialog: " + d.dialog_text)
			return true
	for ch in node.get_children():
		if _log_visible_accept_dialogs(ch):
			return true
	return false


func _select_lightmap_node() -> bool:
	var root: Node = EditorInterface.get_edited_scene_root()
	if root == null:
		return false
	var lm_node: Node = root.get_node_or_null("CampusLightmapGI")
	if lm_node == null or not (lm_node is LightmapGI):
		return false
	var sel: EditorSelection = EditorInterface.get_selection()
	sel.clear()
	sel.add_node(lm_node)
	EditorInterface.edit_node(lm_node)
	return true


func _trigger_bake_button(target_lmbake: String) -> bool:
	var btn: Button = _find_bake_button(EditorInterface.get_base_control())
	if btn == null:
		_select_lightmap_node()
		return false
	print("[CampusLMBaker] Triggering 'Bake Lightmaps' for %s" % target_lmbake)
	btn.pressed.emit()
	return true


func _handle_file_dialog_if_visible(target_lmbake: String) -> void:
	if _dialog_sent:
		return
	var dlg: EditorFileDialog = _find_visible_file_dialog(EditorInterface.get_base_control())
	if dlg != null:
		_dialog_sent = true
		print("[CampusLMBaker] Auto-answering EditorFileDialog title=%s -> %s" % [dlg.title, target_lmbake])
		dlg.current_path = target_lmbake
		dlg.hide()
		dlg.file_selected.emit(target_lmbake)


func _is_bake_finished(res_path: String, prev_mtime: int) -> bool:
	var cur_mtime: int = _get_file_mtime(res_path)
	if cur_mtime == 0 or cur_mtime == prev_mtime:
		return false
	var data: Resource = ResourceLoader.load(res_path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if data is LightmapGIData:
		var lmd: LightmapGIData = data as LightmapGIData
		if lmd.get_user_count() > 0:
			return true
	return false


func _sanitize_bake_material(mat: Material) -> Material:
	if not (mat is StandardMaterial3D):
		return mat
	var src: StandardMaterial3D = mat as StandardMaterial3D
	var sm: StandardMaterial3D = src.duplicate() as StandardMaterial3D
	sm.vertex_color_use_as_albedo = true
	sm.vertex_color_is_srgb = false
	sm.emission_enabled = false
	var mn: String = sm.resource_name
	if mn == "jindeGlass" or mn.contains("玻璃"):
		sm.albedo_color.a = clampf(sm.albedo_color.a, 0.08, 0.25)
		sm.roughness = 0.06
	elif mn in ["light", "light_corr", "light_outdoor", "教室 · 灯片与投影"]:
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	return sm


func _build_merged_ceil_panels(lights_arr: Array, out_mesh_path: String, is_night: bool) -> bool:
	var room_lights: Array = []
	var corr_lights: Array = []
	for ld_var in lights_arr:
		var ld: Dictionary = ld_var
		if int(ld.get("o", 0)) == 1:
			continue
		var e_val: float = float(ld.get("ne", 0.0)) if is_night else float(ld.get("de", 0.0))
		if e_val <= 0.001:
			continue
		if int(ld.get("c", 0)) == 1:
			corr_lights.append(ld)
		else:
			room_lights.append(ld)
	var total_n: int = room_lights.size() + corr_lights.size()
	if total_n == 0:
		return false
	var cols: int = maxi(1, int(ceil(sqrt(float(total_n)))))
	var rows: int = maxi(1, int(ceil(float(total_n) / float(cols))))
	var inv_c: float = 1.0 / float(cols)
	var inv_r: float = 1.0 / float(rows)

	var am := ArrayMesh.new()
	var slot_idx: int = 0
	for group_pair in [[room_lights, "room"], [corr_lights, "corr"]]:
		var grp: Array = group_pair[0]
		var gname: String = str(group_pair[1])
		var n: int = grp.size()
		if n == 0:
			continue
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uv2s := PackedVector2Array()
		var idxs := PackedInt32Array()
		verts.resize(n * 4)
		norms.resize(n * 4)
		uv2s.resize(n * 4)
		idxs.resize(n * 6)
		for i in n:
			var ld: Dictionary = grp[i]
			var pv: Array = ld["p"]
			var cx: float = float(pv[0])
			var cy: float = float(pv[1]) + 0.14
			var cz: float = float(pv[2])
			var hw: float = 0.58 if int(ld.get("t", 0)) == 0 else 0.90
			var hd: float = 0.28 if int(ld.get("t", 0)) == 0 else 0.45
			var vb: int = i * 4
			verts[vb + 0] = Vector3(cx - hw, cy, cz - hd)
			verts[vb + 1] = Vector3(cx + hw, cy, cz - hd)
			verts[vb + 2] = Vector3(cx + hw, cy, cz + hd)
			verts[vb + 3] = Vector3(cx - hw, cy, cz + hd)
			for k in 4:
				norms[vb + k] = Vector3.DOWN
			var gx: int = slot_idx % cols
			var gy: int = slot_idx / cols
			slot_idx += 1
			var u0: float = (float(gx) + 0.2) * inv_c
			var v0: float = (float(gy) + 0.2) * inv_r
			var du: float = 0.6 * inv_c
			var dv: float = 0.6 * inv_r
			uv2s[vb + 0] = Vector2(u0, v0)
			uv2s[vb + 1] = Vector2(u0 + du, v0)
			uv2s[vb + 2] = Vector2(u0 + du, v0 + dv)
			uv2s[vb + 3] = Vector2(u0, v0 + dv)
			var ib: int = i * 6
			# Downward-facing winding (CW seen from below)
			idxs[ib + 0] = vb + 0
			idxs[ib + 1] = vb + 1
			idxs[ib + 2] = vb + 2
			idxs[ib + 3] = vb + 0
			idxs[ib + 4] = vb + 2
			idxs[ib + 5] = vb + 3
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_TEX_UV2] = uv2s
		arr[Mesh.ARRAY_INDEX] = idxs
		var si: int = am.get_surface_count()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		am.surface_set_name(si, gname)

	am.lightmap_size_hint = Vector2i(maxi(32, cols * 2), maxi(32, rows * 2))
	return ResourceSaver.save(am, out_mesh_path) == OK


func _make_occluder_uv2_mesh(src_mesh: Mesh, sanitize_mats: bool) -> ArrayMesh:
	var out_am := ArrayMesh.new()
	var sc: int = src_mesh.get_surface_count()
	for si in sc:
		if src_mesh.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays: Array = src_mesh.surface_get_arrays(si)
		if arrays.size() < Mesh.ARRAY_MAX:
			continue
		var v_var: Variant = arrays[Mesh.ARRAY_VERTEX]
		var n_var: Variant = arrays[Mesh.ARRAY_NORMAL]
		if not (v_var is PackedVector3Array) or not (n_var is PackedVector3Array):
			continue
		var verts: PackedVector3Array = v_var
		var norms: PackedVector3Array = n_var
		if verts.is_empty() or norms.size() != verts.size():
			continue
		var bmin: Vector3 = verts[0]
		var bmax: Vector3 = verts[0]
		for vi in range(1, verts.size()):
			var p: Vector3 = verts[vi]
			bmin = bmin.min(p)
			bmax = bmax.max(p)
		var span: Vector3 = (bmax - bmin).max(Vector3(0.001, 0.001, 0.001))
		var uv2 := PackedVector2Array()
		uv2.resize(verts.size())
		for vi in verts.size():
			var vp: Vector3 = verts[vi]
			var vn: Vector3 = norms[vi]
			var ax: float = absf(vn.x)
			var ay: float = absf(vn.y)
			var az: float = absf(vn.z)
			var u: float = 0.0
			var w: float = 0.0
			if ay >= ax and ay >= az:
				u = (vp.x - bmin.x) / span.x
				w = (vp.z - bmin.z) / span.z
			elif ax >= az:
				u = (vp.z - bmin.z) / span.z
				w = (vp.y - bmin.y) / span.y
			else:
				u = (vp.x - bmin.x) / span.x
				w = (vp.y - bmin.y) / span.y
			uv2[vi] = Vector2(0.05 + 0.90 * clampf(u, 0.0, 1.0), 0.05 + 0.90 * clampf(w, 0.0, 1.0))
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		var out_si: int = out_am.get_surface_count()
		out_am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var src_mat: Material = src_mesh.surface_get_material(si)
		if src_mat != null:
			if sanitize_mats:
				out_am.surface_set_material(out_si, _sanitize_bake_material(src_mat))
			elif src_mat is StandardMaterial3D:
				var tm: StandardMaterial3D = (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				tm.emission_enabled = false
				out_am.surface_set_material(out_si, tm)
			else:
				out_am.surface_set_material(out_si, src_mat)
	out_am.lightmap_size_hint = Vector2i(4, 4)
	return out_am


func _build_bake_scenes() -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TMP_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TMP_MESH_DIR))
	var ign: FileAccess = FileAccess.open(TMP_MESH_DIR + "/.gdignore", FileAccess.WRITE)
	if ign != null:
		ign.close()
	var t0: int = Time.get_ticks_msec()

	var built: Dictionary = ParametricCampusBuilder.build(PARAM_BIN)
	var shell_root: Node3D = built["shell_root"] as Node3D
	var indoor_root: Node3D = built["indoor_root"] as Node3D
	if shell_root == null or indoor_root == null or shell_root.get_child_count() == 0:
		push_error("[CampusLMBaker] ParametricCampusBuilder returned empty scene")
		return false

	var lum_doc_var: Variant = JSON.parse_string(FileAccess.get_file_as_string(LUMINAIRES_JSON))
	if not (lum_doc_var is Dictionary):
		push_error("[CampusLMBaker] Invalid %s" % LUMINAIRES_JSON)
		return false
	var lum_doc: Dictionary = lum_doc_var
	var lights_arr: Array = lum_doc.get("lights", [])
	var probes_arr: Array = lum_doc.get("probes", [])

	var ceil_day_path: String = TMP_MESH_DIR + "/m_bake_ceil_panels_day.res"
	var ceil_night_path: String = TMP_MESH_DIR + "/m_bake_ceil_panels_night.res"
	_build_merged_ceil_panels(lights_arr, ceil_day_path, false)
	if not _day_only:
		_build_merged_ceil_panels(lights_arr, ceil_night_path, true)

	# Cache sanitized bake materials by resource_name
	var mat_cache: Dictionary = {}
	var saved_cells: Array[Dictionary] = []
	var occ_proxy_count: int = 0
	_expected_lm_users.clear()
	_dynamic_gi_cells.clear()

	for group_pair in [[shell_root, "CampusShell"], [indoor_root, "CampusIndoor"]]:
		var grp: Node3D = group_pair[0] as Node3D
		var gname: String = str(group_pair[1])
		for ch in grp.get_children():
			if not (ch is MeshInstance3D):
				continue
			var mi: MeshInstance3D = ch as MeshInstance3D
			var am: ArrayMesh = mi.mesh as ArrayMesh
			if am == null or am.get_surface_count() == 0:
				continue
			var bt: int = int(mi.get_meta("cell_bucket", 1))
			var has_uv2: bool = bool(mi.get_meta("has_uv2", false))
			for si in am.get_surface_count():
				var sm_orig: Material = am.surface_get_material(si)
				if sm_orig != null:
					var mk: String = sm_orig.resource_name + "|" + str(sm_orig.get_instance_id())
					if not mat_cache.has(mk):
						mat_cache[mk] = _sanitize_bake_material(sm_orig)
					am.surface_set_material(si, mat_cache[mk] as Material)
			var is_lm_recv: bool = (bt == 0 or bt == 1) and has_uv2
			var is_occ_static: bool = (not is_lm_recv) and (bt == 3 or bt == 8)
			var save_am: ArrayMesh = am
			if is_occ_static:
				var occ_am: ArrayMesh = _make_occluder_uv2_mesh(am, false)
				if occ_am.get_surface_count() > 0:
					save_am = occ_am
					occ_proxy_count += 1
				else:
					is_occ_static = false
			var m_path: String = "%s/m_%s.res" % [TMP_MESH_DIR, mi.name]
			var serr: int = ResourceSaver.save(save_am, m_path)
			if serr != OK:
				push_error("[CampusLMBaker] Failed saving %s (err=%d)" % [m_path, serr])
				shell_root.free()
				indoor_root.free()
				return false
			if is_lm_recv:
				_expected_lm_users.append("../CampusShell/" + mi.name)
			var is_dyn_gi: bool = (bt == 2 or bt == 3 or bt == 6) or (
				bt == 7
				and not mi.name.begins_with("LightNoShad_")
				and not mi.name.begins_with("ExtSign_")
				and not mi.name.begins_with("NoShadUnlit_")
			)
			if is_dyn_gi:
				var ab_dyn: AABB = am.get_aabb()
				_dynamic_gi_cells.append({
					"name": mi.name,
					"center": ab_dyn.position + ab_dyn.size * 0.5,
				})
			saved_cells.append({
				"parent": gname,
				"name": mi.name,
				"bucket": bt,
				"has_uv2": has_uv2,
				"is_lm_recv": is_lm_recv,
				"is_occ_static": is_occ_static,
				"mesh_path": m_path,
			})

	shell_root.free()
	indoor_root.free()
	print("[CampusLMBaker] Saved %d cell meshes (%d LM receivers, %d bt=3/8 static occluder proxies) in %d ms" % [
		saved_cells.size(), _expected_lm_users.size(), occ_proxy_count, Time.get_ticks_msec() - t0
	])

	var ok_d: bool = _save_single_bake_scene(DAY_SCENE, false, saved_cells, lights_arr, probes_arr, ceil_day_path)
	if _day_only:
		return ok_d
	var ok_n: bool = _save_single_bake_scene(NIGHT_SCENE, true, saved_cells, lights_arr, probes_arr, ceil_night_path)
	return ok_d and ok_n


func _save_single_bake_scene(
	scene_path: String,
	is_night: bool,
	saved_cells: Array[Dictionary],
	lights_arr: Array,
	probes_arr: Array,
	ceil_mesh_path: String
) -> bool:
	var root := Node3D.new()
	root.name = "CampusBakeRoot"

	var we := WorldEnvironment.new()
	we.name = "BakeEnv"
	var env := Environment.new()
	if is_night:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.05, 0.08, 0.14)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.11, 0.16, 0.26)
		env.ambient_light_energy = 0.13
	else:
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.68, 0.79, 0.94)
		sky_mat.sky_horizon_color = Color(0.90, 0.92, 0.96)
		sky_mat.ground_horizon_color = Color(0.82, 0.79, 0.73)
		sky_mat.ground_bottom_color = Color(0.53, 0.50, 0.46)
		sky_mat.sky_energy_multiplier = 1.10
		sky_mat.ground_energy_multiplier = 1.00
		sky_mat.sun_angle_max = 0.0
		var sky := Sky.new()
		sky.sky_material = sky_mat
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 1.0
	we.environment = env
	root.add_child(we)
	we.owner = root

	if not is_night:
		var sun_dyn := DirectionalLight3D.new()
		sun_dyn.name = "BakeSunDyn"
		var sun_z: Vector3 = Vector3(109.0, 186.0, 102.0).normalized()
		var sun_x: Vector3 = Vector3.UP.cross(sun_z).normalized()
		var sun_y: Vector3 = sun_z.cross(sun_x).normalized()
		sun_dyn.transform = Transform3D(Basis(sun_x, sun_y, sun_z), Vector3(0.0, 30.0, 0.0))
		sun_dyn.light_color = Color(1.0, 0.96, 0.89)
		sun_dyn.light_energy = 1.80
		sun_dyn.light_indirect_energy = 1.00
		sun_dyn.shadow_enabled = true
		sun_dyn.light_bake_mode = Light3D.BAKE_DYNAMIC
		root.add_child(sun_dyn)
		sun_dyn.owner = root

	var shell_node := Node3D.new()
	shell_node.name = "CampusShell"
	root.add_child(shell_node)
	shell_node.owner = root

	var indoor_node := Node3D.new()
	indoor_node.name = "CampusIndoor"
	root.add_child(indoor_node)
	indoor_node.owner = root

	for sc in saved_cells:
		var mesh_res: ArrayMesh = load(str(sc["mesh_path"])) as ArrayMesh
		if mesh_res == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = str(sc["name"])
		mi.mesh = mesh_res
		var bt: int = int(sc["bucket"])
		var is_lm: bool = bool(sc["is_lm_recv"])
		var is_occ: bool = bool(sc.get("is_occ_static", false))
		if is_lm or is_occ:
			mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		elif bt in [2, 3, 6, 8]:
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		else:
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var par: Node3D = shell_node if str(sc["parent"]) == "CampusShell" else indoor_node
		par.add_child(mi)
		mi.owner = root

	# Mount campus trees so courtyards cast realistic sky occlusion in the bake
	if ResourceLoader.exists(TREES_GLTF) and FileAccess.file_exists(TREES_JSON):
		var t_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TREES_JSON))
		var t_packed: PackedScene = load(TREES_GLTF) as PackedScene
		if t_parsed is Dictionary and t_packed != null:
			var t_root := Node3D.new()
			t_root.name = "CampusTrees"
			root.add_child(t_root)
			t_root.owner = root
			var proto_inst: Node = t_packed.instantiate()
			var pmap: Dictionary = {}
			_collect_meshes(proto_inst, pmap)
			var tree_occ_cache: Dictionary = {}
			var entries: Array = (t_parsed as Dictionary).get("meshes", [])
			var ti: int = 0
			for e_var in entries:
				if not (e_var is Dictionary):
					continue
				var e: Dictionary = e_var
				var mn: String = str(e.get("name", ""))
				if not pmap.has(mn):
					continue
				var src_mi: MeshInstance3D = pmap[mn] as MeshInstance3D
				if not tree_occ_cache.has(mn):
					var safe_mn: String = mn.replace("/", "_").replace(" ", "_").replace(":", "_")
					var t_path: String = "%s/m_tree_%s.res" % [TMP_MESH_DIR, safe_mn]
					var t_occ: ArrayMesh = null
					if ResourceLoader.exists(t_path):
						t_occ = load(t_path) as ArrayMesh
					if t_occ == null and src_mi.mesh != null:
						var built_t: ArrayMesh = _make_occluder_uv2_mesh(src_mi.mesh, false)
						if built_t.get_surface_count() > 0:
							ResourceSaver.save(built_t, t_path)
							t_occ = load(t_path) as ArrayMesh
							if t_occ == null:
								t_occ = built_t
					tree_occ_cache[mn] = t_occ
				var t_mesh: ArrayMesh = tree_occ_cache[mn] as ArrayMesh
				var mats_list: Array = e.get("matrices", [])
				for mv_var in mats_list:
					var m16: Array = mv_var
					if m16.size() < 16:
						continue
					var tmi := MeshInstance3D.new()
					tmi.name = "Tree_%d" % ti
					tmi.mesh = t_mesh if t_mesh != null else src_mi.mesh
					tmi.gi_mode = GeometryInstance3D.GI_MODE_STATIC if t_mesh != null else GeometryInstance3D.GI_MODE_DISABLED
					tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					var basis := Basis(
						Vector3(float(m16[0]), float(m16[1]), float(m16[2])),
						Vector3(float(m16[4]), float(m16[5]), float(m16[6])),
						Vector3(float(m16[8]), float(m16[9]), float(m16[10]))
					)
					var org := Vector3(float(m16[12]), float(m16[13]), float(m16[14]))
					tmi.transform = Transform3D(basis, org)
					t_root.add_child(tmi)
					tmi.owner = root
					ti += 1
			proto_inst.free()

	# Luminaires (BAKE_STATIC direct + indirect with shadows; skip night-off rooms)
	var l_root := Node3D.new()
	l_root.name = "BakeLuminaires"
	root.add_child(l_root)
	l_root.owner = root
	var active_spots: int = 0
	for li in lights_arr.size():
		var ld: Dictionary = lights_arr[li]
		var e_val: float = float(ld.get("ne", 0.78)) if is_night else float(ld.get("de", 0.38))
		if e_val <= 0.001:
			continue
		var pv: Array = ld["p"]
		var spot := SpotLight3D.new()
		spot.name = "Spot_%04d" % li
		spot.position = Vector3(float(pv[0]), float(pv[1]), float(pv[2]))
		spot.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		spot.light_color = Color(1.0, 0.96, 0.90) if is_night else Color(1.0, 0.95, 0.88)
		spot.light_energy = e_val
		spot.light_indirect_energy = 1.10
		spot.spot_range = float(ld["r"])
		var angle_deg: float = float(ld["a"])
		if angle_deg <= 0.0 or angle_deg >= 90.0:
			push_error("[CampusLMBaker] Invalid luminaire #%d zone=%s spot_angle=%.2f (must be strictly in (0, 90))" % [li, str(ld.get("z", "")), angle_deg])
			root.free()
			return false
		spot.spot_angle = angle_deg
		spot.spot_attenuation = 0.95
		spot.spot_angle_attenuation = float(ld["sa"])
		spot.shadow_enabled = true
		spot.light_bake_mode = Light3D.BAKE_STATIC
		l_root.add_child(spot)
		spot.owner = root
		active_spots += 1
	print("[CampusLMBaker] Scene %s active SpotLight3Ds=%d/%d" % ["NIGHT" if is_night else "DAY", active_spots, lights_arr.size()])

	# Subtle bake-only emissive ceiling proxies split into room vs corridor/stilt (stripped after baking)
	if ResourceLoader.exists(ceil_mesh_path):
		var ceil_mesh: ArrayMesh = load(ceil_mesh_path) as ArrayMesh
		if ceil_mesh != null and ceil_mesh.get_surface_count() > 0:
			var ceil_mi := MeshInstance3D.new()
			ceil_mi.name = "BakeCeilPanels"
			ceil_mi.mesh = ceil_mesh
			ceil_mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
			ceil_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for si in ceil_mesh.get_surface_count():
				var sname: String = ceil_mesh.surface_get_name(si)
				var is_corr_surf: bool = (sname == "corr")
				var em_mat := StandardMaterial3D.new()
				em_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
				em_mat.albedo_color = Color(0.95, 0.94, 0.91)
				em_mat.emission_enabled = true
				em_mat.emission = Color(1.0, 0.97, 0.92) if is_night else Color(1.0, 0.97, 0.93)
				if is_night:
					em_mat.emission_energy_multiplier = 0.50 if is_corr_surf else 0.90
				else:
					em_mat.emission_energy_multiplier = 0.45 if is_corr_surf else 0.70
				em_mat.cull_mode = BaseMaterial3D.CULL_BACK
				ceil_mi.set_surface_override_material(si, em_mat)
			root.add_child(ceil_mi)
			ceil_mi.owner = root

	# Explicit room-scale LightmapProbes for dynamic furniture, doors, lifts, trees, and player
	var p_root := Node3D.new()
	p_root.name = "BakeProbes"
	root.add_child(p_root)
	p_root.owner = root
	for pi in probes_arr.size():
		var pp: Array = probes_arr[pi]
		var lp := LightmapProbe.new()
		lp.name = "Probe_%04d" % pi
		lp.position = Vector3(float(pp[0]), float(pp[1]), float(pp[2]))
		p_root.add_child(lp)
		lp.owner = root

	var lm := LightmapGI.new()
	lm.name = "CampusLightmapGI"
	lm.quality = LightmapGI.BAKE_QUALITY_HIGH
	lm.directional = false
	lm.bounces = 4
	lm.bounce_indirect_energy = 1.00
	lm.use_denoiser = true
	lm.interior = false
	lm.max_texture_size = 2048
	lm.texel_scale = 1.0
	lm.generate_probes_subdiv = LightmapGI.GENERATE_PROBES_SUBDIV_8
	lm.bias = 0.002
	if is_night:
		lm.environment_mode = LightmapGI.ENVIRONMENT_MODE_CUSTOM_COLOR
		lm.environment_custom_color = Color(0.11, 0.16, 0.26)
		lm.environment_custom_energy = 0.13
	else:
		lm.environment_mode = LightmapGI.ENVIRONMENT_MODE_SCENE
	root.add_child(lm)
	lm.owner = root

	var ps := PackedScene.new()
	if ps.pack(root) != OK:
		root.free()
		return false
	var err: int = ResourceSaver.save(ps, scene_path)
	root.free()
	return err == OK


func _collect_meshes(node: Node, out_dict: Dictionary) -> void:
	if node is MeshInstance3D:
		out_dict[node.name] = node
	for c in node.get_children():
		_collect_meshes(c, out_dict)


func _pack_self_contained_lm(src_lmbake: String, out_res_path: String) -> Dictionary:
	var r: Resource = ResourceLoader.load(src_lmbake, "", ResourceLoader.CACHE_MODE_IGNORE)
	if not (r is LightmapGIData):
		return {"ok": false, "error": "not LightmapGIData"}
	var d: LightmapGIData = r as LightmapGIData

	# 1. Strip non-display BakeCeilPanels user
	var orig_count: int = d.get_user_count()
	var ud: Array = d.call("_get_user_data") as Array
	if orig_count <= 0 or ud.is_empty() or (ud.size() % orig_count) != 0:
		return {"ok": false, "error": "unexpected user_data layout"}
	var stride: int = ud.size() / orig_count
	var keep_set := {}
	for u: String in _expected_lm_users:
		keep_set[u] = true
	var filtered: Array = []
	var kept_users: Array[String] = []
	var removed: Array[String] = []
	for ui in orig_count:
		var base: int = ui * stride
		var p_str: String = str(ud[base])
		if keep_set.has(p_str):
			kept_users.append(p_str)
			for k in stride:
				filtered.append(ud[base + k])
		else:
			removed.append(p_str)
	d.call("_set_user_data", filtered)

	kept_users.sort()
	var exp_sorted: Array[String] = _expected_lm_users.duplicate()
	exp_sorted.sort()
	var exact_match: bool = (kept_users == exp_sorted)

	# 2. Embed BC6H GPU-compressed Texture2DArray(s) directly inside LightmapGIData (no external .exr needed!)
	var new_texs: Array[TextureLayered] = []
	var layer_stats: Array[Dictionary] = []
	var max_p95: float = 0.0
	var total_layers: int = 0
	var w0: int = 0
	var h0: int = 0
	for src_t in d.lightmap_textures:
		if src_t == null:
			continue
		var imgs: Array[Image] = []
		var n_l: int = src_t.get_layers()
		total_layers += n_l
		w0 = src_t.get_width()
		h0 = src_t.get_height()
		for li in n_l:
			var img: Image = src_t.get_layer_data(li)
			if img == null or img.is_empty():
				return {"ok": false, "error": "empty layer %d" % li}
			# Quick luma sample before ensuring BC6H
			var sample_img: Image = img.duplicate() as Image
			if sample_img.is_compressed():
				sample_img.decompress()
			var sw: int = sample_img.get_width()
			var sh: int = sample_img.get_height()
			var step: int = maxi(1, int(maxi(sw, sh) / 64))
			var lums := PackedFloat32Array()
			var yy: int = 0
			while yy < sh:
				var xx: int = 0
				while xx < sw:
					var c: Color = sample_img.get_pixel(xx, yy)
					var lum: float = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
					if lum > 0.0001:
						lums.append(lum)
					xx += step
				yy += step
			var p50: float = 0.0
			var p95: float = 0.0
			if lums.size() > 0:
				lums.sort()
				p50 = lums[int(lums.size() * 0.50)]
				p95 = lums[mini(lums.size() - 1, int(lums.size() * 0.95))]
				max_p95 = maxf(max_p95, p95)
			layer_stats.append({"layer": li, "p50": snappedf(p50, 0.0001), "p95": snappedf(p95, 0.0001)})

			if img.get_format() != Image.FORMAT_BPTC_RGBFU and img.get_format() != Image.FORMAT_BPTC_RGBF:
				img.convert(Image.FORMAT_RGBF)
				var cerr: int = img.compress(Image.COMPRESS_BPTC)
				if cerr != OK:
					return {"ok": false, "error": "BPTC compress failed (%d) on layer %d" % [cerr, li]}
			imgs.append(img)

		var ta := Texture2DArray.new()
		var terr: int = ta.create_from_images(imgs)
		if terr != OK:
			return {"ok": false, "error": "Texture2DArray.create_from_images failed (%d)" % terr}
		new_texs.append(ta)

	d.lightmap_textures = new_texs
	var save_err: int = ResourceSaver.save(d, out_res_path, ResourceSaver.FLAG_COMPRESS)
	var out_bytes: int = 0
	if FileAccess.file_exists(out_res_path):
		out_bytes = FileAccess.get_file_as_bytes(out_res_path).size()
	var pd_var: Variant = d.call("_get_probe_data")
	var probe_pts: PackedVector3Array = (pd_var as Dictionary).get("points", PackedVector3Array()) if pd_var is Dictionary else PackedVector3Array()
	var bsp_val: Dictionary = _validate_probe_bsp(d)
	var bsp_ok: bool = int(bsp_val.get("nan_probes", 0)) == 0 and int(bsp_val.get("zero_probes", 0)) == 0
	return {
		"ok": save_err == OK and exact_match and not new_texs.is_empty() and max_p95 >= 0.01 and bsp_ok,
		"save_err": save_err,
		"exact_match": exact_match,
		"user_count": kept_users.size(),
		"expected_count": _expected_lm_users.size(),
		"removed_user_count": removed.size(),
		"removed_users_sample": removed.slice(0, 12),
		"probe_count": probe_pts.size(),
		"bsp_validation": bsp_val,
		"tex_count": new_texs.size(),
		"w": w0,
		"h": h0,
		"layers": total_layers,
		"directional": d.is_using_spherical_harmonics(),
		"out_bytes": out_bytes,
		"layer_stats": layer_stats,
	}


func _validate_probe_bsp(d: LightmapGIData) -> Dictionary:
	var pd_var: Variant = d.call("_get_probe_data")
	if not (pd_var is Dictionary):
		return {"error": "missing_probe_data"}
	var pd: Dictionary = pd_var
	var pts: PackedVector3Array = pd.get("points", PackedVector3Array())
	var sh_arr: PackedColorArray = pd.get("sh", PackedColorArray())
	var tets: PackedInt32Array = pd.get("tetrahedra", PackedInt32Array())
	var bsp: PackedInt32Array = pd.get("bsp", PackedInt32Array())
	var n_p: int = pts.size()
	var nan_probes: int = 0
	var zero_probes: int = 0
	for pi in n_p:
		var has_bad: bool = false
		var max_abs: float = 0.0
		var base_sh: int = pi * 9
		if base_sh + 8 < sh_arr.size():
			for ci in 9:
				var c: Color = sh_arr[base_sh + ci]
				if is_nan(c.r) or is_nan(c.g) or is_nan(c.b) or is_inf(c.r) or is_inf(c.g) or is_inf(c.b):
					has_bad = true
				max_abs = maxf(max_abs, maxf(absf(c.r), maxf(absf(c.g), absf(c.b))))
		else:
			has_bad = true
		if has_bad:
			nan_probes += 1
		if max_abs <= 1e-7:
			zero_probes += 1

	var bsp_bytes: PackedByteArray = bsp.to_byte_array()
	var n_nodes: int = bsp.size() / 6
	var n_tets: int = tets.size() / 4
	var empty_leaves: int = 0
	var oob_0001: int = 0
	var oob_severe: int = 0
	var worst_min_w: float = 1.0
	var worst_max_w: float = 0.0
	var anomalies: Array[Dictionary] = []

	if n_nodes > 0 and n_tets > 0:
		for entry: Dictionary in _dynamic_gi_cells:
			var cname: String = str(entry["name"])
			var pt: Vector3 = entry["center"] as Vector3
			var cur: int = 0
			var guard: int = 0
			while cur >= 0 and cur < n_nodes and guard < 256:
				var boff: int = cur * 24
				var nx: float = bsp_bytes.decode_float(boff)
				var ny: float = bsp_bytes.decode_float(boff + 4)
				var nz: float = bsp_bytes.decode_float(boff + 8)
				var pd_d: float = bsp_bytes.decode_float(boff + 12)
				var dot_v: float = nx * pt.x + ny * pt.y + nz * pt.z
				cur = bsp[cur * 6 + 4] if dot_v > pd_d else bsp[cur * 6 + 5]
				guard += 1
			if cur == -2147483648 or cur >= 0:
				empty_leaves += 1
				continue
			var tet_id: int = -cur - 1
			if tet_id < 0 or tet_id >= n_tets:
				empty_leaves += 1
				continue
			var i0: int = tets[tet_id * 4 + 0]
			var i1: int = tets[tet_id * 4 + 1]
			var i2: int = tets[tet_id * 4 + 2]
			var i3: int = tets[tet_id * 4 + 3]
			var p0: Vector3 = pts[i0]
			var m_b := Basis(pts[i1] - p0, pts[i2] - p0, pts[i3] - p0)
			var det: float = m_b.determinant()
			if absf(det) <= 1e-8:
				oob_severe += 1
				continue
			var uvw: Vector3 = m_b.inverse() * (pt - p0)
			var w0: float = 1.0 - uvw.x - uvw.y - uvw.z
			var min_w: float = minf(minf(w0, uvw.x), minf(uvw.y, uvw.z))
			var max_w: float = maxf(maxf(w0, uvw.x), maxf(uvw.y, uvw.z))
			worst_min_w = minf(worst_min_w, min_w)
			worst_max_w = maxf(worst_max_w, max_w)
			if min_w < -0.001 or max_w > 1.001:
				oob_0001 += 1
				if min_w < -0.35 or max_w > 1.35:
					oob_severe += 1
					if anomalies.size() < 10:
						anomalies.append({
							"cell": cname,
							"pos": [snappedf(pt.x, 0.01), snappedf(pt.y, 0.01), snappedf(pt.z, 0.01)],
							"probes": [i0, i1, i2, i3],
							"weights": [snappedf(w0, 0.001), snappedf(uvw.x, 0.001), snappedf(uvw.y, 0.001), snappedf(uvw.z, 0.001)],
						})
	if nan_probes > 0 or zero_probes > 0 or oob_severe > 0:
		push_warning("[CampusLMBaker] BSP validation notice: nan=%d zero=%d empty=%d oob_0001=%d oob_severe=%d sample=%s" % [
			nan_probes, zero_probes, empty_leaves, oob_0001, oob_severe, JSON.stringify(anomalies)
		])
	else:
		print("[CampusLMBaker] BSP validation OK: probes=%d (nan=0, zero=0), dyn_cells=%d, empty=%d, oob_0001=%d, oob_severe=0" % [
			n_p, _dynamic_gi_cells.size(), empty_leaves, oob_0001
		])
	return {
		"nan_probes": nan_probes,
		"zero_probes": zero_probes,
		"checked_dynamic_cells": _dynamic_gi_cells.size(),
		"empty_leaves": empty_leaves,
		"bary_oob_0001": oob_0001,
		"bary_oob_severe": oob_severe,
		"worst_min_w": snappedf(worst_min_w, 0.001),
		"worst_max_w": snappedf(worst_max_w, 0.001),
		"anomalies_sample": anomalies,
	}


func _get_report_path() -> String:
	var env_p: String = OS.get_environment("CAMPUS_LM_REPORT_PATH")
	if not env_p.is_empty():
		return env_p
	return ProjectSettings.globalize_path(TMP_DIR + "/campus_lm_bake_report.json")


func _pack_and_write_report() -> bool:
	var day_r: Dictionary = _pack_self_contained_lm(TMP_DAY_LMBAKE, OUT_DAY_RES)
	if _day_only:
		var ok_d: bool = bool(day_r.get("ok", false))
		var rep_d: Dictionary = {
			"ok": ok_d,
			"day_only": true,
			"day_bake_s": snappedf(_day_bake_s, 0.01),
			"day": day_r,
		}
		var fd: FileAccess = FileAccess.open(_get_report_path(), FileAccess.WRITE)
		if fd != null:
			fd.store_string(JSON.stringify(rep_d, "  "))
			fd.close()
		print("[CampusLMBaker] DONE (DAY_ONLY) ok=%s day=%.2fs(%.2fMiB %dL %d/%d exact=%s probes=%d)" % [
			str(ok_d),
			_day_bake_s, float(day_r.get("out_bytes", 0)) / 1048576.0, int(day_r.get("layers", 0)),
			int(day_r.get("user_count", 0)), int(day_r.get("expected_count", 0)), str(day_r.get("exact_match", false)), int(day_r.get("probe_count", 0)),
		])
		return ok_d
	var night_r: Dictionary = _pack_self_contained_lm(TMP_NIGHT_LMBAKE, OUT_NIGHT_RES)
	var ok_all: bool = bool(day_r.get("ok", false)) and bool(night_r.get("ok", false))
	var rep: Dictionary = {
		"ok": ok_all,
		"day_bake_s": snappedf(_day_bake_s, 0.01),
		"night_bake_s": snappedf(_night_bake_s, 0.01),
		"day": day_r,
		"night": night_r,
	}
	var f: FileAccess = FileAccess.open(_get_report_path(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(rep, "  "))
		f.close()
	print("[CampusLMBaker] DONE ok=%s day=%.2fs(%.2fMiB %dL %d/%d exact=%s probes=%d) night=%.2fs(%.2fMiB %dL %d/%d exact=%s probes=%d)" % [
		str(ok_all),
		_day_bake_s, float(day_r.get("out_bytes", 0)) / 1048576.0, int(day_r.get("layers", 0)),
		int(day_r.get("user_count", 0)), int(day_r.get("expected_count", 0)), str(day_r.get("exact_match", false)), int(day_r.get("probe_count", 0)),
		_night_bake_s, float(night_r.get("out_bytes", 0)) / 1048576.0, int(night_r.get("layers", 0)),
		int(night_r.get("user_count", 0)), int(night_r.get("expected_count", 0)), str(night_r.get("exact_match", false)), int(night_r.get("probe_count", 0)),
	])
	return ok_all
