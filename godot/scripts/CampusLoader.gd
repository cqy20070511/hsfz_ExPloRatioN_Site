class_name CampusLoader
extends Node3D

signal campus_loaded

var water_material: ShaderMaterial
var jinde_water_material: ShaderMaterial
var mirror_material: ShaderMaterial
var glass_materials: Array[ShaderMaterial] = []
var curtain_materials: Array[ShaderMaterial] = []
var tiled_pbr_materials: Array[ShaderMaterial] = []
var foliage_materials: Array[ShaderMaterial] = []
var light_materials: Array[Material] = []
var screen_materials: Array[StandardMaterial3D] = []
var bulletin_material: StandardMaterial3D = null
var _night_off_min: Array[Vector4] = []
var _night_off_max: Array[Vector4] = []
var _night_off_count: int = 0
var _night_off_loaded: bool = false
var _water_shader_full: Shader = null
var _water_shader_low: Shader = null
var _water_low_mode: bool = false
var _interior_mapping_enabled: bool = true
var _parametric_lod_enabled: bool = true
var _shadow_proxies_enabled: bool = true
var dynamic_root: Node3D
var dynamic_nodes_by_name: Dictionary = {}
var avatar_node: Node3D
var shell_root: Node3D = null
var indoor_root: Node3D = null
var reflection_probes: Array[ReflectionProbe] = []

var _mat_meta: Dictionary = {}
var _upgraded_materials: Dictionary = {}
var _mat_slot_count: int = 0
var _mat_cache_hits: int = 0
var _avatar_shadows_state: int = -1
var _warmup_root: Node3D = null
var _warmup_frames: int = 0

const TILED_GRID_FREQ := {
	"stone": Vector2(5.0, 5.0),
	"terrazzo": Vector2(2.0, 2.0),
	"ceramic": Vector2(24.0, 8.0),
	"reeds": Vector2(20.0, 6.0),
	"mosaic": Vector2(16.0, 16.0),
	"tiles": Vector2(4.0, 12.0),
	"floor": Vector2(4.0, 4.0),
	"宿舍 · 釉面地砖": Vector2(4.0, 4.0),
	"食堂 · 灰麻地砖": Vector2(4.0, 4.0),
	"jindeStone": Vector2(5.0, 1.0),
}

# Only true electronic displays, projection screens, and lamp diffusers stay unshaded.
# Printed signs (标牌1..5), posters (球馆海报), doormats, chessboards, and glass are lit physically.
const EMISSIVE_SCREEN_MATS := {
	"WestScreen": true,
	"EastScreen": true,
	"华附 · 一体机课件": true,
	"东503 · 一体机屏幕": true,
	"舞台映像": true,
	"食堂 · 屏幕": true,
	"校园视窗": true,
}
const CONTACT_SHADOW_MATS := {
	"食堂 · 桌底阴影": true,
	"课室贴地阴影": true,
}


func _ready() -> void:
	_load_materials_meta()
	_build_campus()
	_build_campus_trees()
	print("[CampusLoader] Material cache: %d unique materials across %d surface slots (%d cache hits)" % [_upgraded_materials.size(), _mat_slot_count, _mat_cache_hits])
	_build_occluders()
	_build_reflection_probes()
	_start_shader_warmup()
	emit_signal("campus_loaded")


func _load_materials_meta() -> void:
	var path := "res://assets/data/materials_meta.json"
	if not FileAccess.file_exists(path):
		push_warning("Missing materials_meta.json")
		return
	var txt := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Array:
		for item in parsed:
			if item is Dictionary:
				var mname: String = str(item.get("name", ""))
				_mat_meta[mname] = item


func _instantiate_gltf(res_path: String, node_name: String) -> Node3D:
	if not ResourceLoader.exists(res_path):
		push_warning("Missing glTF asset: %s" % res_path)
		return null
	var packed: PackedScene = load(res_path)
	if packed == null:
		push_error("Failed to load PackedScene: %s" % res_path)
		return null
	var inst := packed.instantiate() as Node3D
	inst.name = node_name
	add_child(inst)
	return inst


func _build_campus() -> void:
	_water_shader_full = load("res://shaders/water_planar.gdshader") as Shader
	_water_shader_low = load("res://shaders/water_low.gdshader") as Shader
	water_material = ShaderMaterial.new()
	water_material.render_priority = -2
	water_material.shader = _water_shader_low if _water_low_mode else _water_shader_full
	water_material.set_shader_parameter("u_probe_pos", Vector3(0.0, 2.65, 0.0))
	water_material.set_shader_parameter("u_box_min", Vector3(-26.5, -1.5, -36.5))
	water_material.set_shader_parameter("u_box_max", Vector3(26.5, 400.0, 31.0))
	water_material.set_shader_parameter("u_shallow_color", Color(0.28, 0.48, 0.33))
	water_material.set_shader_parameter("u_deep_color", Color(0.12, 0.26, 0.18))

	jinde_water_material = ShaderMaterial.new()
	jinde_water_material.render_priority = -2
	jinde_water_material.shader = _water_shader_low if _water_low_mode else _water_shader_full
	jinde_water_material.set_shader_parameter("u_probe_pos", Vector3(0.0, 1.45, 60.55))
	jinde_water_material.set_shader_parameter("u_box_min", Vector3(-42.0, -1.0, 53.5))
	jinde_water_material.set_shader_parameter("u_box_max", Vector3(42.0, 400.0, 118.0))

	mirror_material = ShaderMaterial.new()
	mirror_material.shader = load("res://shaders/mirror_planar.gdshader")

	const PARAM_BIN_PATH := "res://assets/campus/campus_param.bin"
	if FileAccess.file_exists(PARAM_BIN_PATH):
		var built := ParametricCampusBuilder.build(PARAM_BIN_PATH)
		shell_root = built["shell_root"] as Node3D
		indoor_root = built["indoor_root"] as Node3D
		add_child(shell_root)
		add_child(indoor_root)
		_upgrade_materials_recursive(shell_root, "CampusShell")
		_upgrade_materials_recursive(indoor_root, "CampusIndoor")
	else:
		var legacy_parts := [
			["res://assets/campus/campus_shell.gltf", "CampusShell"],
			["res://assets/campus/campus_indoor.gltf", "CampusIndoor"],
		]
		for pair in legacy_parts:
			var ln := _instantiate_gltf(pair[0], pair[1])
			if ln != null:
				_upgrade_materials_recursive(ln, pair[1])

	var parts := [
		["res://assets/campus/special_surfaces.gltf", "SpecialSurfaces"],
		["res://assets/campus/dynamic_props.gltf", "DynamicProps"],
	]
	for pair in parts:
		var n := _instantiate_gltf(pair[0], pair[1])
		if n != null:
			_upgrade_materials_recursive(n, pair[1])
			if pair[1] == "DynamicProps":
				dynamic_root = n
				_configure_dynamic_visibility(n)
				_link_door_leaf_visibility_parents(n)


func _configure_dynamic_visibility(root: Node) -> void:
	dynamic_nodes_by_name.clear()
	for child in root.get_children():
		var cname: String = child.name
		dynamic_nodes_by_name[cname] = child
		if cname.begins_with("社团日 · 棋艺社") or cname.begins_with("食堂 · 隔板与座号"):
			if child is Node3D:
				(child as Node3D).visible = false
		elif cname == "拾叶 · Explorer":
			if child is Node3D:
				avatar_node = child as Node3D
				avatar_node.visible = true
				_set_subtree_avatar_layers(avatar_node)


func _set_subtree_avatar_layers(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.layers = 32 # Layer 6: hidden from 1st-person main cam, visible in 3rd-person & mirrors/pond
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_set_subtree_avatar_layers(c)


func set_avatar_shadows(show_mesh: bool, allow_fp_shadow: bool = true) -> void:
	if avatar_node == null:
		return
	var st: int = 2 if show_mesh else (1 if allow_fp_shadow else 0)
	if _avatar_shadows_state == st:
		return
	_avatar_shadows_state = st
	if show_mesh:
		_set_subtree_avatar_mode(avatar_node, 32, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	elif allow_fp_shadow:
		_set_subtree_avatar_mode(avatar_node, 1, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	else:
		_set_subtree_avatar_mode(avatar_node, 32, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


func set_interior_mapping_enabled(enabled: bool) -> void:
	_interior_mapping_enabled = enabled
	for gm: ShaderMaterial in glass_materials:
		if gm != null:
			var allow: bool = bool(gm.get_meta("allow_interior", false))
			gm.set_shader_parameter("u_enable_interior", 1.0 if (enabled and allow) else 0.0)


func is_interior_mapping_enabled() -> bool:
	return _interior_mapping_enabled


func set_parametric_lod_enabled(enabled: bool) -> void:
	_parametric_lod_enabled = enabled
	var target_bias: float = 1.0 if enabled else 1024.0
	for grp: Node3D in [shell_root, indoor_root]:
		if grp == null:
			continue
		for ch: Node in grp.get_children():
			if ch is MeshInstance3D:
				(ch as MeshInstance3D).lod_bias = target_bias


func is_parametric_lod_enabled() -> bool:
	return _parametric_lod_enabled


func set_shadow_proxies_enabled(enabled: bool) -> void:
	_shadow_proxies_enabled = enabled
	if shell_root == null:
		return
	var proxy_grp: Node3D = shell_root.get_node_or_null("CampusShadowProxies") as Node3D
	if proxy_grp != null:
		proxy_grp.visible = enabled
	for ch: Node in shell_root.get_children():
		if ch is MeshInstance3D:
			var mi: MeshInstance3D = ch as MeshInstance3D
			if bool(mi.get_meta("has_shadow_proxy", false)):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func is_shadow_proxies_enabled() -> bool:
	return _shadow_proxies_enabled


func set_anti_tile_enabled(enabled: bool) -> void:
	for tm: ShaderMaterial in tiled_pbr_materials:
		if tm != null:
			var allow: bool = bool(tm.get_meta("allow_anti_tile", false))
			tm.set_shader_parameter("u_anti_tile", enabled and allow)


func set_water_low_shader(low_mode: bool) -> void:
	if _water_shader_full == null:
		_water_shader_full = load("res://shaders/water_planar.gdshader") as Shader
	if _water_shader_low == null:
		_water_shader_low = load("res://shaders/water_low.gdshader") as Shader
	if _water_low_mode == low_mode and water_material != null and jinde_water_material != null:
		return
	_water_low_mode = low_mode
	var target_sh: Shader = _water_shader_low if low_mode else _water_shader_full
	if target_sh == null:
		return
	if water_material != null:
		water_material.shader = target_sh
	if jinde_water_material != null:
		jinde_water_material.shader = target_sh


func _set_subtree_avatar_mode(node: Node, layer_mask: int, mode: GeometryInstance3D.ShadowCastingSetting) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.layers = layer_mask
		mi.cast_shadow = mode
	for c in node.get_children():
		_set_subtree_avatar_mode(c, layer_mask, mode)


func _build_campus_trees() -> void:
	var meta_path := "res://assets/trees/tree_instances.json"
	var gltf_path := "res://assets/trees/campus_trees.gltf"
	if not ResourceLoader.exists(gltf_path):
		gltf_path = "res://assets/trees/cc0_trees.gltf"
	if not FileAccess.file_exists(meta_path) or not ResourceLoader.exists(gltf_path):
		push_warning("Campus tree assets not found; skipping tree instancing")
		return
	var packed: PackedScene = load(gltf_path)
	if packed == null:
		push_error("Failed to load %s" % gltf_path)
		return
	var proto_root := packed.instantiate()
	var proto_meshes: Dictionary = {}
	_collect_meshes(proto_root, proto_meshes)

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if not (parsed is Dictionary):
		proto_root.queue_free()
		return

	var trees_group := Node3D.new()
	trees_group.name = "CampusTrees"
	add_child(trees_group)

	var entries: Array = parsed.get("meshes", [])
	var total_nodes := 0
	for entry in entries:
		if not (entry is Dictionary):
			continue
		var mname: String = str(entry.get("name", ""))
		var mat_name: String = str(entry.get("material", ""))
		var mats_list: Array = entry.get("matrices", [])
		var colors_list: Array = entry.get("colors", [])
		if not proto_meshes.has(mname) or mats_list.is_empty():
			continue

		var src_mi := proto_meshes[mname] as MeshInstance3D
		if src_mi.mesh == null:
			continue
		var is_branch := mname.contains("branches")
		var is_trunk := mname.contains("树干") or mname.contains("trunk")
		var is_canopy := not is_branch and not is_trunk

		var mesh_copy := src_mi.mesh.duplicate() as Mesh
		for si in mesh_copy.get_surface_count():
			var orig_mat := mesh_copy.surface_get_material(si)
			if is_canopy and orig_mat is StandardMaterial3D:
				_mat_slot_count += 1
				var canopy_key := "tree_canopy_wind|" + mat_name
				var canopy_mat: ShaderMaterial = null
				if _upgraded_materials.has(canopy_key):
					_mat_cache_hits += 1
					canopy_mat = _upgraded_materials[canopy_key] as ShaderMaterial
				else:
					var sm_orig := orig_mat as StandardMaterial3D
					canopy_mat = ShaderMaterial.new()
					canopy_mat.shader = load("res://shaders/foliage_wind.gdshader") as Shader
					if sm_orig.albedo_texture != null:
						canopy_mat.set_shader_parameter("u_albedo_tex", sm_orig.albedo_texture)
					if sm_orig.normal_texture != null:
						canopy_mat.set_shader_parameter("u_normal_tex", sm_orig.normal_texture)
					if sm_orig.roughness_texture != null:
						canopy_mat.set_shader_parameter("u_orm_tex", sm_orig.roughness_texture)
					canopy_mat.set_shader_parameter("u_normal_scale", 0.95)
					canopy_mat.set_shader_parameter("u_alpha_scissor", 0.42)
					_upgraded_materials[canopy_key] = canopy_mat
					foliage_materials.append(canopy_mat)
				if canopy_mat != null:
					mesh_copy.surface_set_material(si, canopy_mat)
			else:
				var upgraded := _upgrade_single_material(orig_mat, mat_name)
				if upgraded != null:
					mesh_copy.surface_set_material(si, upgraded)

		if mesh_copy is ArrayMesh:
			var am := mesh_copy as ArrayMesh
			var base_tris := am.surface_get_array_index_len(0) / 3
			var sd: Dictionary = RenderingServer.mesh_get_surface(am.get_rid(), 0)
			var vcount: int = int(sd.get("vertex_count", 0))
			var idx_stride: int = 2 if vcount <= 65536 else 4
			var lods: Array = sd.get("lods", [])
			var lod_parts: Array[String] = []
			for e in lods:
				if e is Dictionary:
					var elen: float = float(e.get("edge_length", 0.0))
					var ib: PackedByteArray = e.get("index_data", PackedByteArray())
					lod_parts.append("%.3f:%d" % [elen, ib.size() / (3 * idx_stride)])
			print("[CampusLoader] TREE_LOD %s base_tris=%d lods=[%s]" % [mname, base_tris, ", ".join(lod_parts)])

		var layer_group := Node3D.new()
		layer_group.name = mname
		trees_group.add_child(layer_group)

		for i in mats_list.size():
			var f: Array = mats_list[i]
			var bx := Vector3(float(f[0]), float(f[1]), float(f[2]))
			var by := Vector3(float(f[4]), float(f[5]), float(f[6]))
			var bz := Vector3(float(f[8]), float(f[9]), float(f[10]))
			var orig := Vector3(float(f[12]), float(f[13]), float(f[14]))
			var mi := MeshInstance3D.new()
			mi.mesh = mesh_copy
			mi.transform = Transform3D(Basis(bx, by, bz), orig)
			mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
			if is_branch:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = 42.0
				mi.visibility_range_end_margin = 6.0
				mi.lod_bias = 0.35
				mi.layers = 8
			elif is_trunk:
				var near_trunk_shadow: bool = Vector2(orig.x, orig.z).length() <= 115.0 or Vector2(orig.x - 76.0, orig.z - 28.0).length() <= 48.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near_trunk_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = 190.0
				mi.visibility_range_end_margin = 16.0
				mi.lod_bias = 0.65
				mi.layers = 16 # Layer 5: excluded from RainShelter & RoofHeightBake
			else:
				var near_shadow: bool = Vector2(orig.x, orig.z).length() <= 95.0 or Vector2(orig.x - 76.0, orig.z - 28.0).length() <= 44.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = 195.0
				mi.visibility_range_end_margin = 16.0
				mi.lod_bias = 0.65
				mi.layers = 16 # Layer 5: excluded from RainShelter & RoofHeightBake
				if i < colors_list.size() and colors_list[i] is Array:
					var c_arr: Array = colors_list[i]
					if c_arr.size() >= 3:
						mi.set_instance_shader_parameter("u_inst_tint", Vector3(float(c_arr[0]), float(c_arr[1]), float(c_arr[2])))
			layer_group.add_child(mi)
			total_nodes += 1

	proto_root.queue_free()
	print("[CampusLoader] Mounted %d campus tree MeshInstance3D nodes across %d prototypes (per-tree culling + LOD)" % [total_nodes, entries.size()])


func _is_indoor_detail_name(n: String) -> bool:
	const KEYWORDS := [
		"内饰", "课室", "板报与课件", "办公室", "实验室",
		"小卖部", "大餐厅", "锦鲤",
		"东2", "东3", "东4", "东5", "东6",
		"西2", "西3", "西4", "西5", "西6",
	]
	for k in KEYWORDS:
		if n.contains(k):
			return true
	return false


func _is_dynamic_door_name(n: String) -> bool:
	return n.contains("前门") or n.contains("后门") or n.contains("斜角门") or n.contains("门扇") or n.contains("电梯")


func _is_indoor_classroom_door_name(n: String) -> bool:
	return n.contains("前门") or n.contains("后门") or n.contains("斜角门")


func _classify_dynamic_prop_ancestors(mi: Node) -> Dictionary:
	var is_room_door: bool = false
	var is_lift: bool = false
	var is_banner: bool = false
	var cur: Node = mi
	while cur != null and cur != dynamic_root:
		var nm: String = cur.name
		if nm.contains("前门") or nm.contains("后门") or nm.contains("斜角门") or nm.contains("阳台门") or nm.contains("左扇") or nm.contains("右扇") or nm.contains("门扇"):
			is_room_door = true
		if nm.contains("电梯"):
			is_lift = true
		if nm.contains("毕业季 · 长联"):
			is_banner = true
		cur = cur.get_parent()
	return {"is_room_door": is_room_door, "is_lift": is_lift, "is_banner": is_banner}


func _is_door_leaf_container_name(nm: String) -> bool:
	return nm.contains("前门") or nm.contains("后门") or nm.contains("斜角门") or nm.contains("左扇") or nm.contains("右扇") or nm.contains("内门") or nm.contains("层门")


func _link_door_leaf_visibility_parents(node: Node) -> void:
	if node == null or node == avatar_node:
		return
	if node is Node3D and node != dynamic_root and _is_door_leaf_container_name(node.name):
		var direct_meshes: Array[MeshInstance3D] = []
		for ch in node.get_children():
			if ch is MeshInstance3D:
				direct_meshes.append(ch as MeshInstance3D)
		if direct_meshes.size() >= 2:
			var primary: MeshInstance3D = direct_meshes[0]
			var best_vol: float = primary.mesh.get_aabb().get_volume() if primary.mesh != null else -1.0
			for i in range(1, direct_meshes.size()):
				var cand: MeshInstance3D = direct_meshes[i]
				var vol: float = cand.mesh.get_aabb().get_volume() if cand.mesh != null else -1.0
				if vol > best_vol:
					best_vol = vol
					primary = cand
			for sub: MeshInstance3D in direct_meshes:
				if sub == primary:
					continue
				# Reset visibility_range before assigning visibility_parent so Godot emits no override warning
				sub.visibility_range_end = 0.0
				sub.visibility_range_end_margin = 0.0
				sub.visibility_parent = sub.get_path_to(primary)
	for ch in node.get_children():
		_link_door_leaf_visibility_parents(ch)


func _collect_meshes(node: Node, out_dict: Dictionary) -> void:
	if node is MeshInstance3D:
		out_dict[node.name] = node
	for c in node.get_children():
		_collect_meshes(c, out_dict)


func _upgrade_materials_recursive(node: Node, bucket: String = "") -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if bool(mi.get_meta("is_shadow_proxy", false)):
			var sp_bt: int = int(mi.get_meta("cell_bucket", 1))
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			mi.layers = 4 if sp_bt == 0 else 1
			return
		if mi.mesh != null:
			var direct_mesh_bind: bool = (bucket == "CampusShell" or bucket == "CampusIndoor") and (mi.mesh is ArrayMesh)
			var am_direct: ArrayMesh = (mi.mesh as ArrayMesh) if direct_mesh_bind else null
			for si in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(si)
				if mat == null:
					continue
				var upgraded := _upgrade_single_material(mat, mat.resource_name, bucket)
				if upgraded != null:
					if am_direct != null:
						am_direct.surface_set_material(si, upgraded)
					else:
						mi.set_surface_override_material(si, upgraded)
			# Water/mirror/transparent beams should not cast dark solid shadows
			var s0 := mi.get_active_material(0)
			if s0 == water_material and mi.name.contains("进德"):
				if am_direct != null:
					am_direct.surface_set_material(0, jinde_water_material)
				else:
					mi.set_surface_override_material(0, jinde_water_material)
				s0 = jinde_water_material
			if bucket == "CampusShell":
				var cb_shell: int = int(mi.get_meta("cell_bucket", 1))
				var use_sh_proxy: bool = bool(mi.get_meta("has_shadow_proxy", false))
				if cb_shell == 0 or mi.name == "场地":
					mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if use_sh_proxy else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					mi.layers = 4 # Flat campus ground slab excluded from under-water reflection camera
				elif cb_shell == 8:
					mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				elif cb_shell == 3:
					mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.visibility_range_end = 90.0
					mi.visibility_range_end_margin = 10.0
				elif cb_shell == 7:
					var is_lt_cell: bool = _mesh_has_only_light_surfaces(mi)
					mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED if (is_lt_cell or mi.name.begins_with("ExtSign_") or mi.name.begins_with("NoShadUnlit_")) else GeometryInstance3D.GI_MODE_DYNAMIC
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					if mi.name.begins_with("InSign_"):
						mi.visibility_range_end = 36.0
						mi.visibility_range_end_margin = 4.0
					elif mi.name.begins_with("ShellNoShad_In_"):
						mi.visibility_range_end = 48.0
						mi.visibility_range_end_margin = 6.0
				elif cb_shell == 4:
					mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				else:
					mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if use_sh_proxy else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			elif bucket == "CampusIndoor":
				var cb_ind: int = int(mi.get_meta("cell_bucket", 2))
				mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.layers = 8 # Layer 4: visible to main & mirror cams
				if cb_ind == 5:
					mi.visibility_range_end = 28.0
					mi.visibility_range_end_margin = 4.0
				elif cb_ind == 6:
					mi.visibility_range_end = 52.0
					mi.visibility_range_end_margin = 6.0
				else:
					mi.visibility_range_end = 32.0
					mi.visibility_range_end_margin = 4.0
			elif bucket == "SpecialSurfaces" or s0 == water_material or s0 == jinde_water_material or s0 == mirror_material:
				mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.layers = 2 # Excluded from planar mirror & water cubemap bake cameras
			elif bucket == "DynamicProps":
				var dp_info: Dictionary = _classify_dynamic_prop_ancestors(mi)
				var is_room_door: bool = bool(dp_info["is_room_door"])
				var is_lift: bool = bool(dp_info["is_lift"])
				var is_banner: bool = bool(dp_info["is_banner"])
				mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED if is_banner else GeometryInstance3D.GI_MODE_DYNAMIC
				mi.layers = 8 # Keep moving props off Layer 1 so RainShelter heightfield never re-bakes per frame
				var only_non_shadow: bool = is_room_door or _mesh_has_only_non_shadow_surfaces(mi)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if only_non_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				if is_room_door and not is_lift:
					mi.visibility_range_end = 48.0
					mi.visibility_range_end_margin = 5.0
	for c in node.get_children():
		_upgrade_materials_recursive(c, bucket)


func _ensure_night_off_boxes() -> void:
	if _night_off_loaded:
		return
	_night_off_loaded = true
	_night_off_min.clear()
	_night_off_max.clear()
	_night_off_count = 0
	var boxes_var: Variant = []
	for path: String in ["res://assets/data/campus_data.json", "res://assets/data/bake_luminaires.json"]:
		if not FileAccess.file_exists(path):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			var pd: Dictionary = parsed
			if pd.has("night_off_boxes") and pd["night_off_boxes"] is Array:
				boxes_var = pd["night_off_boxes"]
				break
	var raw_boxes: Array = boxes_var if boxes_var is Array else []
	for item_var in raw_boxes:
		if _night_off_count >= 32:
			break
		if item_var is Array:
			var b: Array = item_var
			if b.size() >= 6:
				_night_off_min.append(Vector4(float(b[0]), float(b[1]), float(b[2]), 0.0))
				_night_off_max.append(Vector4(float(b[3]), float(b[4]), float(b[5]), 0.0))
				_night_off_count += 1
	while _night_off_min.size() < 32:
		_night_off_min.append(Vector4.ZERO)
		_night_off_max.append(Vector4.ZERO)


func _mesh_has_only_light_surfaces(mi: MeshInstance3D) -> bool:
	if mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return false
	for si in mi.mesh.get_surface_count():
		var m := mi.get_active_material(si)
		if m != null and not light_materials.has(m):
			return false
	return true


func _mesh_has_only_non_shadow_surfaces(mi: MeshInstance3D) -> bool:
	if mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return true
	for si in mi.mesh.get_surface_count():
		var m := mi.get_active_material(si)
		if m is StandardMaterial3D:
			var sm := m as StandardMaterial3D
			if sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or sm.blend_mode == BaseMaterial3D.BLEND_MODE_ADD:
				continue
		return false
	return true


func _wet_profile_for_material(mat_name: String) -> Vector4:
	match mat_name:
		"stone", "jindeStone", "granite", "terrazzo":
			return Vector4(1.0, 1.0, 1.0, 0.40)
		"track":
			return Vector4(0.90, 0.90, 0.65, 0.0)
		"floor":
			return Vector4(0.85, 0.90, 0.70, 0.0)
		"grass":
			return Vector4(0.55, 0.28, 0.0, 0.0)
		"ceramic", "tiles", "reeds", "mosaic", "plaster":
			return Vector4(0.65, 0.45, 0.0, 0.55)
		"食堂 · 灰麻地砖", "宿舍 · 釉面地砖":
			return Vector4(0.0, 0.0, 0.0, 0.0)
		_:
			return Vector4(0.75, 0.70, 0.50, 0.35)


func _upgrade_single_material(mat: Material, mat_name: String, bucket: String = "") -> Material:
	if mat == null:
		return null
	_mat_slot_count += 1
	var info: Dictionary = _mat_meta.get(mat_name, {})
	var flags: int = int(info.get("flags", 0))

	var is_unlit := (flags & (1 << 0)) != 0
	var is_trans := (flags & (1 << 1)) != 0
	var is_double := (flags & (1 << 2)) != 0
	var is_anti_tile := (flags & (1 << 3)) != 0
	var is_mirror := (flags & (1 << 4)) != 0 or mat_name == "mirror"
	var is_water := (flags & (1 << 5)) != 0 or mat_name == "water"
	var is_foliage := (flags & (1 << 6)) != 0
	var is_light := (flags & (1 << 7)) != 0
	var is_ext_win := (flags & (1 << 8)) != 0
	var is_alpha_test := (flags & (1 << 9)) != 0
	var use_vcol := (flags & (1 << 10)) != 0
	var is_beam := (flags & (1 << 11)) != 0
	var is_bark := (flags & (1 << 13)) != 0

	if is_water:
		return water_material
	if is_mirror:
		return mirror_material

	# Library East Curtain Wall: replace flat painted fake-reflection texture with physical Fresnel curtain glass
	if mat_name == "West curtain • exterior":
		var cw_key := "curtain_wall|" + mat_name
		if _upgraded_materials.has(cw_key):
			_mat_cache_hits += 1
			return _upgraded_materials[cw_key]
		var cm := ShaderMaterial.new()
		cm.shader = load("res://shaders/curtain_glass.gdshader")
		curtain_materials.append(cm)
		_upgraded_materials[cw_key] = cm
		return cm

	# Only opaque exterior facade glass uses campus_glass.gdshader (preserves per-window vertex colors)
	if is_ext_win and not is_trans and not mat_name.contains("奖杯") and not mat_name.contains("透明篮板"):
		var is_dyn := (bucket == "DynamicProps")
		var ext_key := ("ext_win_dyn|" if is_dyn else "ext_win_opaque|") + mat_name
		if _upgraded_materials.has(ext_key):
			_mat_cache_hits += 1
			return _upgraded_materials[ext_key]
		var gm := ShaderMaterial.new()
		gm.shader = load("res://shaders/campus_glass.gdshader")
		gm.set_meta("allow_interior", not is_dyn)
		gm.set_shader_parameter("u_enable_interior", 0.0 if is_dyn else 1.0)
		glass_materials.append(gm)
		_upgraded_materials[ext_key] = gm
		return gm

	if not (mat is StandardMaterial3D):
		return mat

	var sm_in := mat as StandardMaterial3D
	var alb_id := sm_in.albedo_texture.get_rid().get_id() if sm_in.albedo_texture != null else 0
	var nrm_id := sm_in.normal_texture.get_rid().get_id() if sm_in.normal_texture != null else 0
	var orm_id := sm_in.roughness_texture.get_rid().get_id() if sm_in.roughness_texture != null else 0

	# Use anti-moiré / anti-tile architectural shader (fully compatible with LightmapGI)
	if not is_unlit and not is_trans and not is_alpha_test and not is_foliage and not is_bark and (TILED_GRID_FREQ.has(mat_name) or is_anti_tile) and sm_in.albedo_texture != null:
		var tkey := "tiled|%s|%s|%d|%d|%d" % [mat_name, sm_in.albedo_color.to_html(true), alb_id, nrm_id, orm_id]
		if _upgraded_materials.has(tkey):
			_mat_cache_hits += 1
			return _upgraded_materials[tkey]
		var tm := ShaderMaterial.new()
		tm.shader = load("res://shaders/campus_tiled_pbr.gdshader")
		tm.set_shader_parameter("u_albedo_tex", sm_in.albedo_texture)
		tm.set_shader_parameter("u_albedo_color", sm_in.albedo_color)
		var gfreq: Vector2 = TILED_GRID_FREQ.get(mat_name, Vector2.ZERO)
		var allow_anti_tile: bool = is_anti_tile and not TILED_GRID_FREQ.has(mat_name)
		tm.set_shader_parameter("u_grid_freq", gfreq)
		tm.set_shader_parameter("u_roughness", float(info.get("roughness", 0.85)))
		tm.set_shader_parameter("u_metallic", float(info.get("metalness", 0.0)))
		var has_nrm := sm_in.normal_texture != null
		tm.set_shader_parameter("u_has_normal", has_nrm)
		if has_nrm:
			tm.set_shader_parameter("u_normal_tex", sm_in.normal_texture)
			if sm_in.roughness_texture != null:
				tm.set_shader_parameter("u_orm_tex", sm_in.roughness_texture)
		var ngain := float(info.get("normalGain", 1.0))
		if gfreq.x > 0.5:
			ngain = minf(ngain, 0.55)
		tm.set_shader_parameter("u_normal_scale", ngain)
		tm.set_meta("allow_anti_tile", allow_anti_tile)
		tm.set_meta("mat_name", mat_name)
		tm.set_shader_parameter("u_anti_tile", allow_anti_tile)
		tm.set_shader_parameter("u_use_vcol", use_vcol)
		tm.set_shader_parameter("u_wet_profile", _wet_profile_for_material(mat_name))
		tm.set_shader_parameter("u_rain_wet", 0.0)
		tm.set_shader_parameter("u_has_roof_map", false)
		if not tiled_pbr_materials.has(tm):
			tiled_pbr_materials.append(tm)
		_upgraded_materials[tkey] = tm
		return tm

	var key := "std|%s|%s|%d|%d|%d" % [mat_name, sm_in.albedo_color.to_html(true), alb_id, nrm_id, orm_id]
	if _upgraded_materials.has(key):
		_mat_cache_hits += 1
		return _upgraded_materials[key]

	var sm := sm_in.duplicate() as StandardMaterial3D
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if mat_name == "tiles" or mat_name == "mosaic" or mat_name == "ceramic" or mat_name == "reeds":
		sm.normal_scale = minf(sm.normal_scale, 0.58)
	if use_vcol:
		sm.vertex_color_use_as_albedo = true
		sm.vertex_color_is_srgb = false
	if is_double:
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED

	if is_beam:
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		sm.albedo_color.a = 0.20
		_upgraded_materials[key] = sm
		return sm

	if is_light or mat_name in ["light", "light_corr", "light_outdoor", "教室 · 灯片与投影"]:
		_ensure_night_off_boxes()
		var lsm := ShaderMaterial.new()
		lsm.shader = load("res://shaders/campus_light_panel.gdshader")
		var lcat: String = "outdoor" if mat_name == "light_outdoor" else ("corr" if mat_name == "light_corr" else "indoor")
		lsm.set_meta("light_cat", lcat)
		lsm.set_shader_parameter("u_albedo_color", Color(1.18, 1.18, 1.18, 1.0))
		lsm.set_shader_parameter("u_use_vcol", use_vcol)
		lsm.set_shader_parameter("u_day_scale", 1.0)
		lsm.set_shader_parameter("u_night", 0.0)
		lsm.set_shader_parameter("u_off_count", _night_off_count if lcat == "indoor" else 0)
		lsm.set_shader_parameter("u_off_min", _night_off_min)
		lsm.set_shader_parameter("u_off_max", _night_off_max)
		if not light_materials.has(lsm):
			light_materials.append(lsm)
		_upgraded_materials[key] = lsm
		return lsm

	# Transparent architectural glazing (liftGlass, glazing, jindeGlass, stairGlass, canteen glass, backboard, trophy glass, clear doors)
	if (is_ext_win and is_trans) or mat_name == "West curtain • clear":
		var c_arr: Array = info.get("color", [0.85, 0.94, 0.96, 0.14])
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.roughness = 0.07
		sm.metallic = 0.14
		sm.albedo_color.a = 0.16 if mat_name.contains("奖杯") else clampf(float(c_arr[3]), 0.08, 0.48)
		if mat_name == "jindeGlass":
			sm.metallic = 0.0
			sm.roughness = 0.045
			sm.metallic_specular = 0.42
			sm.vertex_color_use_as_albedo = false
			sm.albedo_color = Color(0.88, 0.92, 0.94, 0.08)
		_upgraded_materials[key] = sm
		return sm

	if is_unlit:
		if EMISSIVE_SCREEN_MATS.has(mat_name):
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			if not screen_materials.has(sm):
				screen_materials.append(sm)
		elif CONTACT_SHADOW_MATS.has(mat_name):
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		else:
			# Non-emissive signs, posters, doormats, and boards must shade under real lighting
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			sm.roughness = 0.68
			sm.metallic = 0.0

	if is_alpha_test:
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		sm.alpha_scissor_threshold = maxf(float(info.get("alphaTest", 0.40)), 0.42 if is_foliage else float(info.get("alphaTest", 0.31)))
		sm.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED

	if is_foliage:
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.backlight_enabled = true
		if mat_name.contains("Blossom"):
			sm.backlight = Color(0.55, 0.26, 0.36)
			sm.roughness = 0.60
		else:
			sm.backlight = Color(0.28, 0.38, 0.14)
			if not is_alpha_test:
				sm.roughness = 0.56
		sm.metallic = 0.0
	elif is_bark:
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.roughness = 0.92
		sm.metallic = 0.0
	elif is_trans:
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		if mat_name == "课室贴地阴影" or mat_name == "食堂 · 桌底阴影":
			sm.render_priority = -1

	if mat_name == "校园视窗":
		bulletin_material = sm

	# Keep high-metalness sculptures crisp & bright under probes/sky
	if mat_name == "jindeFrame":
		sm.roughness = 0.42
		sm.metallic = 0.55
	elif not is_unlit and sm.metallic > 0.5 and sm.roughness < 0.45:
		sm.roughness = maxf(sm.roughness, 0.18)

	_upgraded_materials[key] = sm
	return sm


func _build_occluders() -> void:
	var path := "res://assets/campus/campus_occluders.bin"
	if not FileAccess.file_exists(path):
		push_warning("Missing campus_occluders.bin")
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var num_verts := f.get_32()
	var num_indices := f.get_32()
	if num_verts <= 0 or num_indices <= 0:
		f.close()
		return
	var v_bytes := f.get_buffer(num_verts * 12)
	var i_bytes := f.get_buffer(num_indices * 4)
	f.close()
	var v_f32 := v_bytes.to_float32_array()
	var verts := PackedVector3Array()
	verts.resize(num_verts)
	for i in num_verts:
		verts[i] = Vector3(v_f32[i * 3 + 0], v_f32[i * 3 + 1], v_f32[i * 3 + 2])
	var indices := i_bytes.to_int32_array()
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(verts, indices)
	var oi := OccluderInstance3D.new()
	oi.name = "CampusOccluders"
	oi.occluder = occ
	oi.bake_mask = 0xFFFFFFFF
	add_child(oi)
	print("[CampusLoader] Loaded Embree OccluderInstance3D: %d verts, %d tris" % [num_verts, num_indices / 3])


func _build_reflection_probes() -> void:
	# [name, aabb_center, aabb_size, origin_offset, box_projection, intensity, blend_dist]
	# All capture points (aabb_center + origin_offset) verified clear of static colliders;
	# outdoor box-projected probes extend to y>=44 m so upper-floor windows retain open sky headroom.
	var specs := [
		["ProbePond", Vector3(0.0, 22.0, 0.0), Vector3(52.0, 48.0, 68.0), Vector3(0.0, -14.0, 0.0), true, 1.15, 3.0],
		["ProbeJindeNorth", Vector3(0.0, 22.0, 31.5), Vector3(56.0, 48.0, 12.0), Vector3(0.0, -12.0, -4.5), true, 1.10, 2.0],
		["ProbeForecourt", Vector3(0.0, 22.0, 78.1), Vector3(94.0, 48.0, 55.8), Vector3(0.0, -13.0, -9.5), true, 1.10, 3.0],
		["ProbeGewuCourt", Vector3(0.0, 22.0, -33.5), Vector3(52.0, 48.0, 17.0), Vector3(0.0, -13.0, 3.5), true, 1.12, 2.5],
		["ProbeTrackField", Vector3(5.0, 24.0, -108.0), Vector3(134.0, 56.0, 92.0), Vector3(-5.0, -14.0, 0.0), false, 1.08, 5.0],
		["ProbeEastRoad", Vector3(68.5, 22.0, -17.0), Vector3(39.0, 48.0, 92.0), Vector3(-8.5, -13.0, 5.0), true, 1.10, 3.0],
		["ProbeAlumniGarden", Vector3(75.0, 22.0, 34.0), Vector3(52.0, 48.0, 56.0), Vector3(-3.0, -13.0, 0.0), true, 1.12, 3.0],
		["ProbeAoxiangNorth", Vector3(138.0, 24.0, 13.2), Vector3(84.0, 52.0, 18.6), Vector3(0.0, -14.0, 0.0), false, 1.10, 3.0],
		["ProbeCanteenWest", Vector3(72.0, 20.0, -84.0), Vector3(32.0, 44.0, 44.0), Vector3(0.0, -11.0, 0.0), false, 1.10, 3.5],
		["ProbeDormRoad", Vector3(140.0, 24.0, -17.5), Vector3(84.0, 52.0, 17.0), Vector3(0.0, -14.0, 0.0), false, 1.10, 3.0],
		["ProbeLibraryEast", Vector3(-61.5, 20.0, 15.5), Vector3(25.0, 44.0, 46.0), Vector3(0.0, -12.0, 0.0), true, 1.22, 2.5],
		["ProbeLibrarySouth", Vector3(-61.5, 22.0, 59.0), Vector3(25.0, 48.0, 42.0), Vector3(0.0, -13.0, 0.0), true, 1.15, 2.5],
		["ProbeGymEast", Vector3(-54.5, 22.0, -38.0), Vector3(11.0, 48.0, 60.0), Vector3(0.0, -12.0, 0.0), true, 1.10, 2.0],
		["ProbeEastWing", Vector3(37.5, 12.0, -7.5), Vector3(21.0, 26.0, 101.0), Vector3(-3.4, -1.8, 7.5), false, 0.82, 2.5],
		["ProbeWestWing", Vector3(-37.5, 12.0, -7.5), Vector3(21.0, 26.0, 101.0), Vector3(3.4, -1.8, 7.5), false, 0.82, 2.5],
		["ProbeWestLecture", Vector3(-34.0, 4.0, -48.0), Vector3(30.0, 16.0, 30.0), Vector3.ZERO, true, 1.15, 1.5],
		["ProbeEastLecture", Vector3(39.0, 4.0, -48.0), Vector3(30.0, 16.0, 30.0), Vector3.ZERO, true, 1.15, 1.5],
		["ProbeNorthEastRestroom", Vector3(29.0, 10.0, -25.0), Vector3(14.0, 22.0, 14.0), Vector3.ZERO, true, 1.0, 1.0],
		["ProbeNorthWestRestroom", Vector3(-29.0, 10.0, -25.0), Vector3(14.0, 22.0, 14.0), Vector3.ZERO, true, 1.0, 1.0],
		["ProbeLibraryInterior", Vector3(-94.0, 8.0, 15.5), Vector3(39.0, 14.0, 27.0), Vector3(10.0, -4.0, 4.0), false, 0.80, 1.5],
		["ProbeDezhengInterior", Vector3(-99.0, 13.0, 58.5), Vector3(49.0, 24.0, 39.0), Vector3(15.0, -8.0, -4.0), false, 0.80, 1.5],
		["ProbeCanteenInterior", Vector3(112.0, 6.0, -84.0), Vector3(46.0, 12.0, 38.0), Vector3(4.0, -3.0, -2.0), false, 0.85, 1.5],
		["ProbeHfiInterior", Vector3(138.0, 7.0, 30.0), Vector3(74.0, 14.0, 15.0), Vector3(-18.0, -4.0, 0.0), false, 0.80, 1.5],
		["ProbeGymInterior", Vector3(-84.0, 12.0, -42.0), Vector3(48.0, 26.0, 62.0), Vector3(0.0, -5.0, 6.0), false, 0.85, 2.0],
		["ProbeJindeInterior", Vector3(0.0, 12.5, 43.75), Vector3(64.0, 25.0, 12.5), Vector3(0.0, -6.7, -5.17), false, 0.65, 1.5],
		["ProbeJinde2FWestOffice", Vector3(-22.0, 5.85, 44.55), Vector3(20.2, 3.70, 9.85), Vector3(0.0, 0.20, 0.0), true, 0.72, 0.25],
		["ProbeJinde2FMath1", Vector3(-6.0, 5.85, 44.55), Vector3(12.2, 3.70, 9.85), Vector3(0.0, 0.20, 0.0), true, 0.72, 0.25],
		["ProbeJinde2FMath2", Vector3(6.0, 5.85, 44.55), Vector3(12.2, 3.70, 9.85), Vector3(0.0, 0.20, 0.0), true, 0.72, 0.25],
		["ProbeJinde2FEastOffice", Vector3(22.0, 5.85, 44.55), Vector3(20.2, 3.70, 9.85), Vector3(0.0, 0.20, 0.0), true, 0.72, 0.25],
		["ProbeJinde5FWestOffice", Vector3(-22.0, 18.00, 44.55), Vector3(20.2, 3.70, 9.85), Vector3(0.0, 0.20, 0.0), true, 0.72, 0.25],
		["ProbeJinde5FPhysMech", Vector3(-6.0, 18.00, 44.55), Vector3(12.2, 3.70, 9.85), Vector3(0.0, 0.20, 0.0), true, 0.72, 0.25],
		["ProbeJinde5FPhysElec", Vector3(6.0, 18.00, 44.55), Vector3(12.2, 3.70, 9.85), Vector3(0.0, 0.20, 0.0), true, 0.72, 0.25],
		["ProbeJinde5FEastOffice", Vector3(22.0, 18.00, 44.55), Vector3(20.2, 3.70, 9.85), Vector3(0.0, 0.20, 0.0), true, 0.72, 0.25],
	]
	for idx in specs.size():
		var sp: Array = specs[idx]
		var rp := ReflectionProbe.new()
		rp.name = str(sp[0])
		rp.position = sp[1]
		rp.size = sp[2]
		rp.origin_offset = sp[3]
		rp.box_projection = bool(sp[4])
		rp.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		rp.update_mode = ReflectionProbe.UPDATE_ONCE
		rp.intensity = float(sp[5])
		rp.blend_distance = float(sp[6])
		rp.cull_mask = 1 | 4 | 8 | 16 # Static shell, ground, indoor/dynamic props; exclude water/mirrors & avatar
		rp.enable_shadows = false
		rp.set_meta("base_intensity", float(sp[5]))
		rp.set_meta("is_outdoor", idx < 13)
		add_child(rp)
		reflection_probes.append(rp)


func upgrade_external_mesh_materials(root: Node, bucket: String = "CampusShell") -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		if mi.mesh != null:
			for si in mi.mesh.get_surface_count():
				var mat: Material = mi.get_active_material(si)
				if mat == null:
					continue
				var upgraded: Material = _upgrade_single_material(mat, mat.resource_name, bucket)
				if upgraded != null:
					mi.set_surface_override_material(si, upgraded)
	for c in root.get_children():
		upgrade_external_mesh_materials(c, bucket)


func _start_shader_warmup() -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--physics-test"):
		set_process(false)
		return
	var seen := {}
	var mats: Array[Material] = []
	for m_var in _upgraded_materials.values():
		if m_var is Material:
			var m := m_var as Material
			var mid := m.get_instance_id()
			if not seen.has(mid):
				seen[mid] = true
				mats.append(m)
	for extra_m_var in [water_material, jinde_water_material, mirror_material]:
		if extra_m_var is Material:
			var extra_m := extra_m_var as Material
			var emid: int = extra_m.get_instance_id()
			if not seen.has(emid):
				seen[emid] = true
				mats.append(extra_m)
	if mats.is_empty():
		set_process(false)
		return
	_warmup_root = Node3D.new()
	_warmup_root.name = "ShaderWarmup"
	for m in mats:
		var qm := QuadMesh.new()
		qm.size = Vector2(0.0001, 0.0001)
		var mi := MeshInstance3D.new()
		mi.mesh = qm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_warmup_root.add_child(mi)
	add_child(_warmup_root)
	_warmup_frames = 0
	set_process(true)


func _process(_delta: float) -> void:
	if _warmup_root == null:
		set_process(false)
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_warmup_root.global_position = cam.global_position - cam.global_basis.z * 1.2
		_warmup_root.global_basis = cam.global_basis
	_warmup_frames += 1
	if _warmup_frames >= 3:
		_warmup_root.queue_free()
		_warmup_root = null
		set_process(false)
