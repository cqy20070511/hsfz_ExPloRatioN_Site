class_name CampusWorld
extends Node

@export var campus_loader: CampusLoader

signal lift_ding
signal door_sfx
signal modal_changed(modal_id: int)

enum ActiveModal {
	NONE,
	STUDENT_TALK,
	OFFICE_QUIZ,
	SCREEN_503,
	SCREEN_601,
	SCREEN_203,
	WATER_DISPENSER,
	TUCK_SHOP,
	EVENTS,
}

enum PromptKind {
	NONE,
	SCHOOL_DOOR,
	BALCONY_DOOR,
	STUDENT,
	SEAT,
	OFFICE,
	SCREEN_503,
	SCREEN_601,
	SCREEN_203,
	WATER,
	SHOP,
	LIFT,
	GYM_PORTAL,
}

const CAMPUS_DATA_PATH := "res://assets/data/campus_data.json"
const BALCONY_OPEN_ANGLE: float = 1.933
const LIFT_CUTS := [-90.0, -71.0, -24.0, 24.0, 71.0, 90.0]
const LIFT_ROPE_TOP: float = 28.57
const LIFT_ROPE_SHOE: float = 3.496
const LIFT_SEGMENTS := ["bc", "abdeg", "abcdg", "bcfg", "acdfg", "acdefg"]

const CAMPUS_LINES := [
	"「刚下课，聚清园今天风挺舒服的，要去荷塘边走走吗？」",
	"「东 503 那套数学周练卷最后一道压轴题太狠了，你写出来没？」",
	"「午饭准备冲食堂二楼还是小卖部买个菠萝包？」",
	"「听说体育馆四楼礼堂晚上有合唱排练，等会儿一起去看看！」",
	"「校运会快到了，下午田径场那边应该很多人练接力。」",
	"「致知楼南端的观光电梯可以看到整个石牌校区，视野超棒。」",
]

var physics := PhysicsWorld.new()
var scene_data := SceneData.new()

var school_doors: Array[Dictionary] = []
var balconies: Array[Dictionary] = []
var lifts: Array[Dictionary] = []
var seats: Array[Dictionary] = []
var _seat_x := PackedFloat32Array()
var _seat_floor_y := PackedFloat32Array()
var _seat_z := PackedFloat32Array()
var _seat_grid: Dictionary = {}
const SEAT_GRID_INV_XZ: float = 0.25 # 4.0 m horizontal buckets
const SEAT_GRID_INV_Y: float = 0.50  # 2.0 m vertical floor buckets

var _chess_start: int = 0
var _chess_end: int = 0
var _gym_hall_entry := Vector2(-91.6430165, -24.5923419)

var _avatar_root: Node3D = null
var _avatar_limbs: Dictionary = {}
var _avatar_limb_rest: Dictionary = {}

var _banner_nodes: Array[Node3D] = []
var _show_nodes: Array[Node3D] = []
var _chess_nodes: Array[Node3D] = []
var _canteen_divider_nodes: Array[Node3D] = []

var graduation_banners_on: bool = true
var auditorium_show_on: bool = true
var chess_club_on: bool = false
var canteen_dividers_on: bool = false

var active_modal: int = ActiveModal.NONE
var dialogue_speaker: String = ""
var dialogue_line: String = ""
var card_balance: float = 128.5
var water_level: float = 0.25
var _talk_cursor: int = 0
var _initialized: bool = false
var _nodes_bound: bool = false
var _walk_blend: float = 0.0
var _run_blend: float = 0.0
var _av_pose_valid: bool = false
var _last_av_pos := Vector3(1e9, 1e9, 1e9)
var _last_av_yaw: float = 1e9
var _last_av_seated: bool = false
var _last_av_fly: bool = false
var _last_av_walk_blend: float = -1.0
var _last_av_run_blend: float = -1.0


static func _pack_seat_cell(fy: int, gx: int, gz: int) -> int:
	return ((fy + 512) << 40) | (((gx + 32768) & 0xFFFFF) << 20) | ((gz + 32768) & 0xFFFFF)


func _ready() -> void:
	ensure_initialized()


func ensure_initialized() -> void:
	if not _initialized:
		_initialized = true
		_load_campus_json()
	if not _nodes_bound and campus_loader != null and not campus_loader.dynamic_nodes_by_name.is_empty():
		_nodes_bound = true
		_bind_scene_nodes()


func _load_campus_json() -> void:
	if not FileAccess.file_exists(CAMPUS_DATA_PATH):
		push_error("Missing %s" % CAMPUS_DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CAMPUS_DATA_PATH))
	if not (parsed is Dictionary):
		push_error("Invalid JSON in %s" % CAMPUS_DATA_PATH)
		return
	var doc: Dictionary = parsed

	scene_data.load_from_dict(doc)
	physics.init_from_dict(doc)

	school_doors.clear()
	for jd_var in doc.get("schoolDoors", []):
		if jd_var is Dictionary:
			var jd: Dictionary = jd_var
			school_doors.append({
				"name": str(jd.get("name", "")),
				"x": float(jd.get("x", 0.0)),
				"y": float(jd.get("y", 0.0)),
				"z": float(jd.get("z", 0.0)),
				"a": float(jd.get("a", 0.0)),
				"side": int(jd.get("side", 1)),
				"front": bool(jd.get("front", true)),
				"block": int(jd.get("block", -1)),
				"hx": 0.0,
				"hz": 0.0,
				"half": 0.45,
				"base_yaw": 0.0,
				"hinge_pos": Vector3.ZERO,
				"base_basis": Basis.IDENTITY,
				"node": null,
				"phase": 1.0,
				"goal": 1.0,
			})

	balconies.clear()
	for jb_var in doc.get("balconies", []):
		if jb_var is Dictionary:
			var jb: Dictionary = jb_var
			balconies.append({
				"name": str(jb.get("name", "")),
				"x": float(jb.get("x", 0.0)),
				"y": float(jb.get("y", 0.0)),
				"z": float(jb.get("z", 0.0)),
				"a": float(jb.get("a", 0.0)),
				"left_block": int(jb.get("left", -1)),
				"right_block": int(jb.get("right", -1)),
				"left_node": null,
				"right_node": null,
				"left_hinge": Vector3.ZERO,
				"right_hinge": Vector3.ZERO,
				"left_base_basis": Basis.IDENTITY,
				"right_base_basis": Basis.IDENTITY,
				"phase": 1.0,
				"goal": 1.0,
			})

	lifts.clear()
	for jl_var in doc.get("lifts", []):
		if jl_var is Dictionary:
			var jl: Dictionary = jl_var
			var fblocks: Array[int] = []
			for b_var in jl.get("blocks", []):
				fblocks.append(int(b_var))
			lifts.append({
				"side": int(jl.get("s", 1)),
				"name": str(jl.get("name", "")),
				"cab": str(jl.get("cab", "")),
				"inner_block": int(jl.get("inner", -1)),
				"roof_block": int(jl.get("roof", -1)),
				"floor_blocks": fblocks,
				"cabin_nodes": [],
				"cabin_base_pos": [],
				"rope_node": null,
				"rope_base_pos": Vector3.ZERO,
				"lamp_node": null,
				"lamp_base_pos": Vector3.ZERO,
				"digit_node": null,
				"digit_base_pos": Vector3.ZERO,
				"digit_mesh_inst": null,
				"digit_meshes": [],
				"inner_door_nodes": [[], []],
				"inner_door_base_pos": [[], []],
				"outer_door_nodes": [[[], []], [[], []], [[], []], [[], []], [[], []], [[], []]],
				"outer_door_base_pos": [[[], []], [[], []], [[], []], [[], []], [[], []], [[], []]],
				"current_floor": 0,
				"target_floor": 0,
				"height": 0.069,
				"open": 0.0,
				"last_dy": 0.0,
				"last_open": 0.0,
				"last_open_floor": 0,
				"last_digit_floor": -1,
				"last_sel_floor": -1,
				"phys_synced": false,
				"riding": false,
			})

	physics.set_lift_count(lifts.size())
	for li in lifts.size():
		physics.set_lift_state(li, int(lifts[li]["side"]), float(lifts[li]["height"]))

	seats.clear()
	_seat_x.clear()
	_seat_floor_y.clear()
	_seat_z.clear()
	_seat_grid.clear()
	var tmp_grid: Dictionary = {}
	for js_var in doc.get("seats", []):
		if js_var is Dictionary:
			var js: Dictionary = js_var
			var sx := float(js.get("x", 0.0))
			var sy := float(js.get("y", 0.0))
			var sz := float(js.get("z", 0.0))
			var s_idx: int = seats.size()
			var sfy: float = sy - 0.48
			seats.append({
				"pos": Vector3(sx, sy, sz),
				"yaw": float(js.get("yaw", 0.0)),
				"kind": str(js.get("kind", "chair")),
			})
			_seat_x.append(sx)
			_seat_floor_y.append(sfy)
			_seat_z.append(sz)
			var ck: int = _pack_seat_cell(
				int(floor(sfy * SEAT_GRID_INV_Y)),
				int(floor(sx * SEAT_GRID_INV_XZ)),
				int(floor(sz * SEAT_GRID_INV_XZ))
			)
			if not tmp_grid.has(ck):
				tmp_grid[ck] = []
			(tmp_grid[ck] as Array).append(s_idx)
	for ck_var: Variant in tmp_grid.keys():
		var ck_i: int = int(ck_var)
		_seat_grid[ck_i] = PackedInt32Array(tmp_grid[ck_i] as Array)

	_chess_start = int(doc.get("chessStart", 0))
	_chess_end = int(doc.get("chessEnd", 0))
	if scene_data.sites.size() > 12:
		var g12: Dictionary = scene_data.sites[12]
		_gym_hall_entry = g12["xz"]

	for bi in range(_chess_start, _chess_end):
		physics.set_block_disabled(bi, true)

	print("[CampusWorld] Loaded data: %d schoolDoors, %d balconies, %d lifts, %d seats" % [
		school_doors.size(), balconies.size(), lifts.size(), seats.size()
	])


func _bind_scene_nodes() -> void:
	var by_name: Dictionary = campus_loader.dynamic_nodes_by_name

	var bound_doors := 0
	for d in school_doors:
		var n: Variant = by_name.get(str(d["name"]))
		if n is Node3D:
			var n3 := n as Node3D
			var hinge := n3.global_position
			var side := int(d["side"])
			var a := float(d["a"])
			d["node"] = n3
			d["base_basis"] = n3.global_basis
			d["hinge_pos"] = hinge
			d["hx"] = hinge.x
			d["hz"] = hinge.z
			d["half"] = Vector2(float(d["x"]) - hinge.x, float(d["z"]) - hinge.z).length()
			d["base_yaw"] = a + (PI if side > 0 else 0.0) - float(side) * (PI * 0.5)
			bound_doors += 1

	var bound_balconies := 0
	for d in balconies:
		var root_var: Variant = by_name.get(str(d["name"]))
		if root_var is Node3D:
			var root := root_var as Node3D
			var left_n: Node3D = null
			var right_n: Node3D = null
			var leaves: Array[Node3D] = []
			for ch in root.get_children():
				if ch is Node3D:
					var ch3 := ch as Node3D
					var nm: String = ch3.name
					if nm.contains("左扇"):
						left_n = ch3
					elif nm.contains("右扇"):
						right_n = ch3
					leaves.append(ch3)
			if left_n == null and leaves.size() >= 2:
				left_n = leaves[0]
			if right_n == null and leaves.size() >= 2:
				right_n = leaves[1]
			if left_n != null and right_n != null:
				d["left_node"] = left_n
				d["right_node"] = right_n
				d["left_hinge"] = left_n.global_position
				d["right_hinge"] = right_n.global_position
				d["left_base_basis"] = left_n.global_basis
				d["right_base_basis"] = right_n.global_basis
				bound_balconies += 1

	var bound_lifts := 0
	var signs := ["-1", "1"]
	for l in lifts:
		var cab_name := str(l["cab"])
		var l_name := str(l["name"])
		var cab_nodes: Array = []
		var cab_pos: Array = []
		var cn: Variant = by_name.get(cab_name)
		if cn is Node3D:
			var cn3 := cn as Node3D
			cab_nodes.append(cn3)
			cab_pos.append(cn3.global_position)
			if cn3.get_node_or_null("CabCeilingLight") == null:
				var cab_omni := OmniLight3D.new()
				cab_omni.name = "CabCeilingLight"
				cab_omni.position = Vector3(float(l["side"]) * 28.59, 2.76, 32.80)
				cab_omni.light_color = Color(1.0, 0.95, 0.84)
				cab_omni.light_energy = 0.85
				cab_omni.omni_range = 3.35
				cab_omni.omni_attenuation = 1.35
				cab_omni.light_specular = 0.30
				cab_omni.shadow_enabled = false
				cab_omni.light_bake_mode = Light3D.BAKE_DISABLED
				cab_omni.distance_fade_enabled = true
				cab_omni.distance_fade_begin = 24.0
				cab_omni.distance_fade_length = 8.0
				cn3.add_child(cab_omni)
		l["cabin_nodes"] = cab_nodes
		l["cabin_base_pos"] = cab_pos
		if not cab_nodes.is_empty():
			bound_lifts += 1

		var rn: Variant = by_name.get(cab_name + " · 曳引绳")
		if rn is Node3D:
			l["rope_node"] = rn as Node3D
			l["rope_base_pos"] = (rn as Node3D).global_position

		var ln: Variant = by_name.get(cab_name + " · 选层灯")
		if ln is Node3D:
			l["lamp_node"] = ln as Node3D
			l["lamp_base_pos"] = (ln as Node3D).global_position

		var dn: Variant = by_name.get(cab_name + " · 数码屏")
		if dn is Node3D:
			var dn3 := dn as Node3D
			l["digit_node"] = dn3
			l["digit_base_pos"] = dn3.global_position
			var dmi: MeshInstance3D = _find_first_mesh_instance(dn3)
			if dmi != null and dmi.mesh is ArrayMesh:
				l["digit_mesh_inst"] = dmi
				l["digit_meshes"] = _build_lift_digit_meshes(dmi.mesh as ArrayMesh)
				if not (l["digit_meshes"] as Array).is_empty():
					dmi.mesh = l["digit_meshes"][0]
					l["last_digit_floor"] = 0

		for k in 2:
			var in_n: Variant = by_name.get(cab_name + " · 内门 " + signs[k])
			if in_n is Node3D:
				var in3 := in_n as Node3D
				l["inner_door_nodes"][k] = [in3]
				l["inner_door_base_pos"][k] = [in3.global_position]
		for f in 6:
			for k in 2:
				var out_key := "%s电梯 · %d层门 %s" % [l_name, f + 1, signs[k]]
				var out_n: Variant = by_name.get(out_key)
				if out_n is Node3D:
					var out3 := out_n as Node3D
					l["outer_door_nodes"][f][k] = [out3]
					l["outer_door_base_pos"][f][k] = [out3.global_position]

	# Toggleable scene groups
	_banner_nodes.clear()
	_show_nodes.clear()
	_chess_nodes.clear()
	_canteen_divider_nodes.clear()
	for cname_var in by_name.keys():
		var cname := str(cname_var)
		var node_var: Variant = by_name[cname_var]
		if not (node_var is Node3D):
			continue
		var n3 := node_var as Node3D
		if cname.begins_with("毕业季"):
			_banner_nodes.append(n3)
		elif cname.begins_with("礼堂 · 光束") or cname.begins_with("礼堂 · 演出"):
			_show_nodes.append(n3)
		elif cname.begins_with("社团日 · 棋艺社"):
			_chess_nodes.append(n3)
		elif cname.begins_with("食堂 · 隔板与座号"):
			_canteen_divider_nodes.append(n3)

	set_chess_club(false)
	set_canteen_dividers(false)
	set_graduation_banners(graduation_banners_on)
	set_auditorium_show(auditorium_show_on)

	# Explorer avatar & limb refs (Godot sanitizes '.' -> '_' in glTF node names)
	_avatar_root = campus_loader.avatar_node
	_avatar_limbs.clear()
	_avatar_limb_rest.clear()
	if _avatar_root != null:
		_collect_avatar_limbs(_avatar_root)

	print("[CampusWorld] Bound: %d/%d doors, %d/%d balconies, %d/%d lifts, banners=%d show=%d chess=%d dividers=%d limbs=%d" % [
		bound_doors, school_doors.size(),
		bound_balconies, balconies.size(),
		bound_lifts, lifts.size(),
		_banner_nodes.size(), _show_nodes.size(), _chess_nodes.size(), _canteen_divider_nodes.size(),
		_avatar_limbs.size()
	])


func _collect_avatar_limbs(node: Node) -> void:
	const LIMB_NAMES := [
		"Hips", "Spine",
		"Arm_R", "Arm_L", "Forearm_R", "Forearm_L",
		"Thigh_R", "Thigh_L", "Shin_R", "Shin_L", "Sneaker_R", "Sneaker_L",
	]
	var key: String = String(node.name).replace(".", "_")
	if node is Node3D and LIMB_NAMES.has(key):
		var n3 := node as Node3D
		_avatar_limbs[key] = n3
		_avatar_limb_rest[key] = n3.transform
	for ch in node.get_children():
		_collect_avatar_limbs(ch)


func get_bound_summary() -> Dictionary:
	var d_ok := 0
	for d in school_doors:
		if d["node"] != null:
			d_ok += 1
	var b_ok := 0
	for b in balconies:
		if b["left_node"] != null and b["right_node"] != null:
			b_ok += 1
	var l_ok := 0
	var r_ok := 0
	for l in lifts:
		if not (l["cabin_nodes"] as Array).is_empty():
			l_ok += 1
		if l["rope_node"] != null:
			r_ok += 1
	return {"doors": d_ok, "balconies": b_ok, "lifts": l_ok, "ropes": r_ok}


static func _dial_x(i: int) -> float:
	return 1.47 + (0.084 if (i % 2) == 1 else -0.084)


static func _dial_y(i: int) -> float:
	return 0.974 + float(i / 2) * 0.139


func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for ch in node.get_children():
		var found := _find_first_mesh_instance(ch)
		if found != null:
			return found
	return null


func _build_lift_digit_meshes(src: ArrayMesh) -> Array:
	var out: Array = []
	if src.get_surface_count() <= 0:
		return out
	var base_arrays := src.surface_get_arrays(0)
	var verts: Variant = base_arrays[Mesh.ARRAY_VERTEX]
	if not (verts is PackedVector3Array) or (verts as PackedVector3Array).is_empty():
		return out
	var vcount := (verts as PackedVector3Array).size()
	var stride := vcount / 7
	if stride <= 0:
		return out
	var orig_mat := src.surface_get_material(0)
	var seg_letters := "abcdefg"
	for f in 6:
		var arr := base_arrays.duplicate(true)
		var cols := PackedColorArray()
		cols.resize(vcount)
		var active_segs: String = LIFT_SEGMENTS[f]
		for vi in vcount:
			var seg_idx := mini(6, vi / stride)
			var lit := active_segs.contains(seg_letters[seg_idx])
			cols[vi] = Color(1.0, 0.87, 0.69, 1.0) if lit else Color(0.06, 0.049, 0.052, 1.0)
		arr[Mesh.ARRAY_COLOR] = cols
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if orig_mat != null:
			am.surface_set_material(0, orig_mat)
		out.append(am)
	return out


static func _smooth_swing(t: float) -> float:
	return t * t * (3.0 - 2.0 * t) * PI * 0.5


static func _move_towards(cur: float, target: float, max_delta: float) -> float:
	if absf(target - cur) <= max_delta:
		return target
	return cur + (max_delta if target > cur else -max_delta)


static func lift_floor_elevation(floor_idx: int) -> float:
	return float(floor_idx) * 4.05 if floor_idx > 0 else 0.069


func lift_contains_horizontal(l: Dictionary, p: Vector3) -> bool:
	var side := float(l["side"])
	var x := side * p.x
	var z := p.z - 32.8
	if x > 30.22 or x < 26.14 or absf(z) > 2.03:
		return false
	for i in range(1, 6):
		var m: float = (float(LIFT_CUTS[i - 1]) + float(LIFT_CUTS[i])) * 0.5 * (PI / 180.0)
		if (28.17 - x) * cos(m) + z * sin(m) > 2.03 * cos(float(LIFT_CUTS[i]) * (PI / 180.0) - m):
			return false
	return true


func _is_school_door_obstructed(d: Dictionary, p: Vector3, target_goal: float) -> bool:
	if absf(p.y - float(d["y"])) > 1.7:
		return false
	var dx := p.x - float(d["x"])
	var dz := p.z - float(d["z"])
	var a := float(d["a"])
	var c := cos(a)
	var s := sin(a)
	var half := float(d["half"])
	var side := float(d["side"])
	var u := half - side * (dx * c - dz * s)
	var v := -dx * s - dz * c
	var nearest_ang := atan2(maxf(v, 0.0), maxf(u, 0.0))
	var turn := _smooth_swing(float(d["phase"]))
	var angle := maxf(turn, nearest_ang) if target_goal > 0.5 else minf(turn, nearest_ang)
	var cc := cos(angle)
	var ss := sin(angle)
	var at := clampf(u * cc + v * ss, 0.0, 2.0 * half)
	u -= at * cc
	v -= at * ss
	return (u * u + v * v) < (0.32199 * 0.32199)


func _is_balcony_touching(d: Dictionary, p: Vector3) -> bool:
	if absf(float(d["y"]) - p.y) > 1.7:
		return false
	if physics.is_point_in_block(int(d["left_block"]), p.x, p.z, 0.277):
		return true
	if physics.is_point_in_block(int(d["right_block"]), p.x, p.z, 0.277):
		return true
	return false


func apply_school_door_pose(d: Dictionary) -> void:
	var phase := float(d["phase"])
	var turn := _smooth_swing(phase)
	var side := float(d["side"])
	var a := float(d["a"])
	var yaw := a + (PI if side > 0.0 else 0.0) - side * turn
	var bidx := int(d["block"])
	if bidx >= 0:
		var bc := cos(yaw)
		var bs := sin(yaw)
		var bw := physics.get_block_w(bidx)
		physics.set_block_pose(bidx, float(d["hx"]) + bw * bc, float(d["hz"]) - bw * bs, bc, bs)
	var n3: Variant = d["node"]
	if n3 is Node3D:
		var rot := Basis(Vector3.UP, yaw - float(d["base_yaw"]))
		(n3 as Node3D).global_transform = Transform3D(rot * (d["base_basis"] as Basis), d["hinge_pos"] as Vector3)


func apply_balcony_pose(d: Dictionary) -> void:
	var phase := float(d["phase"])
	var angle := BALCONY_OPEN_ANGLE * phase * phase * (3.0 - 2.0 * phase)
	var da := float(d["a"])
	var dx0 := float(d["x"])
	var dz0 := float(d["z"])
	var ca := cos(da)
	var sa := sin(da)
	for j in 2:
		var sign_f := -1.0 if j == 0 else 1.0
		var u := sign_f * (0.767 - 0.3795 * cos(angle))
		var v := 0.043 + 0.3795 * sin(angle)
		var bidx := int(d["left_block"] if j == 0 else d["right_block"])
		if bidx >= 0:
			physics.set_block_pose(
				bidx,
				dx0 + 0.95 * (u * ca + v * sa),
				dz0 + 0.95 * (v * ca - u * sa),
				cos(da + sign_f * angle),
				sin(da + sign_f * angle)
			)
		var leaf_var: Variant = d["left_node"] if j == 0 else d["right_node"]
		if leaf_var is Node3D:
			var hinge: Vector3 = d["left_hinge"] if j == 0 else d["right_hinge"]
			var base_b: Basis = d["left_base_basis"] if j == 0 else d["right_base_basis"]
			var rot := Basis(Vector3.UP, sign_f * (angle - BALCONY_OPEN_ANGLE))
			(leaf_var as Node3D).global_transform = Transform3D(rot * base_b, hinge)


func open_nearby_balcony_door(pos: Vector3) -> bool:
	for d in balconies:
		if absf(pos.y - float(d["y"])) < 0.35 and Vector2(pos.x - float(d["x"]), pos.z - float(d["z"])).length() < 2.23:
			if float(d["goal"]) < 0.5 or float(d["phase"]) < 0.999:
				d["phase"] = 1.0
				d["goal"] = 1.0
				apply_balcony_pose(d)
			return true
	return false


func tick(dt: float, avatar: Dictionary) -> void:
	tick_world_mechanisms(dt, avatar)
	sync_avatar(dt, avatar)


func tick_world_mechanisms(dt: float, avatar: Dictionary) -> void:
	var apos: Vector3 = avatar["pos"]

	# 1. School classroom doors
	for d in school_doors:
		var phase := float(d["phase"])
		var goal := float(d["goal"])
		if phase != goal and not _is_school_door_obstructed(d, apos, goal):
			d["phase"] = _move_towards(phase, goal, dt * 1.5)
			apply_school_door_pose(d)

	# 2. Balcony double doors
	for d in balconies:
		var phase := float(d["phase"])
		var goal := float(d["goal"])
		if phase != goal:
			var prev_phase := phase
			d["phase"] = _move_towards(phase, goal, dt * 1.5)
			apply_balcony_pose(d)
			if _is_balcony_touching(d, apos):
				d["phase"] = prev_phase
				apply_balcony_pose(d)
				d["goal"] = 1.0 - goal

	# 3. Scenic elevators
	avatar["riding_lift"] = false
	avatar["active_lift_index"] = -1
	var walking := not bool(avatar["fly_mode"])
	var ax := absf(apos.x)
	var player_floor := clampi(int(round(apos.y / 4.05)), 0, 5)
	for li in lifts.size():
		var l: Dictionary = lifts[li]
		var side := float(l["side"])
		var inside_horiz := walking and lift_contains_horizontal(l, apos)
		var is_close := inside_horiz or (walking and side * apos.x > 0.0 and ax >= 30.19 and ax < 36.4 and absf(apos.z - 32.8) < 2.35)
		var target_y := lift_floor_elevation(int(l["target_floor"]))
		var cur_h := float(l["height"])
		var is_moving := absf(cur_h - target_y) > 0.005
		var is_riding := bool(l["riding"])
		var cur_open := float(l["open"])
		var cur_floor := int(l["current_floor"])

		if not is_riding and not is_moving and is_close and cur_floor != player_floor and (inside_horiz or cur_open <= 0.01):
			cur_floor = player_floor
			l["current_floor"] = player_floor
			l["target_floor"] = player_floor
			cur_h = lift_floor_elevation(player_floor)
			l["height"] = cur_h
			target_y = cur_h
			is_moving = false

		# Test the current position against the deck before moving it.
		var inside := inside_horiz and absf(apos.y - cur_h) < 1.2
		if inside:
			avatar["active_lift_index"] = li
			avatar["riding_lift"] = is_riding or is_moving
		if is_riding and is_moving:
			cur_open = _move_towards(cur_open, 0.0, dt * 2.35)
			l["open"] = cur_open
			if cur_open <= 0.01:
				cur_h = _move_towards(cur_h, target_y, dt * 3.2)
				if absf(cur_h - target_y) <= 0.005:
					cur_h = target_y
					cur_floor = int(l["target_floor"])
					l["current_floor"] = cur_floor
					is_riding = false
					l["riding"] = false
					is_moving = false
					emit_signal("lift_ding")
				l["height"] = cur_h
				if inside:
					apos.y = cur_h
					avatar["pos"] = apos
		else:
			var should_open := is_close and not is_riding and (cur_floor == player_floor)
			cur_open = _move_towards(cur_open, 1.0 if should_open else 0.0, dt * 2.35)
			l["open"] = cur_open

		var dy := cur_h - 0.069
		var cab_dirty := absf(dy - float(l["last_dy"])) > 1e-4
		var door_dirty := absf(cur_open - float(l["last_open"])) > 1e-4
		var floor_changed := cur_floor != int(l["last_open_floor"])
		var phys_synced := bool(l.get("phys_synced", false))

		if cab_dirty or door_dirty or floor_changed or not phys_synced:
			physics.set_lift_state(li, int(l["side"]), cur_h)
			physics.set_block_vertical(int(l["roof_block"]), dy + 3.067, dy + 3.385)
			physics.set_block_vertical(int(l["inner_block"]), dy, dy + 3.12)
			physics.set_block_disabled(int(l["inner_block"]), cur_open > 0.96)
			var fblocks: Array = l["floor_blocks"]
			for f in fblocks.size():
				physics.set_block_disabled(int(fblocks[f]), f == cur_floor and not is_riding and not is_moving and cur_open > 0.96)
			l["phys_synced"] = true

		if cab_dirty:
			var c_nodes: Array = l["cabin_nodes"]
			var c_pos: Array = l["cabin_base_pos"]
			for k in c_nodes.size():
				var p0: Vector3 = c_pos[k]
				(c_nodes[k] as Node3D).global_position = Vector3(p0.x, p0.y + dy, p0.z)
			if l["rope_node"] is Node3D:
				var rope_sy := maxf(0.01, 1.0 - dy / (LIFT_ROPE_TOP - LIFT_ROPE_SHOE))
				var rn := l["rope_node"] as Node3D
				var rp0: Vector3 = l["rope_base_pos"]
				rn.scale = Vector3(1.0, rope_sy, 1.0)
				rn.global_position = Vector3(rp0.x, rp0.y + LIFT_ROPE_TOP * (1.0 - rope_sy), rp0.z)
			if l["digit_node"] is Node3D:
				var dp0: Vector3 = l["digit_base_pos"]
				(l["digit_node"] as Node3D).global_position = Vector3(dp0.x, dp0.y + dy, dp0.z)

		var sel_floor := int(l["target_floor"]) if is_riding else cur_floor
		if (cab_dirty or sel_floor != int(l["last_sel_floor"])) and l["lamp_node"] is Node3D:
			var lp0: Vector3 = l["lamp_base_pos"]
			(l["lamp_node"] as Node3D).global_position = lp0 + Vector3(
				0.0,
				dy + _dial_y(sel_floor) - _dial_y(0),
				side * (_dial_x(sel_floor) - _dial_x(0))
			)
			l["last_sel_floor"] = sel_floor

		var shown_floor := clampi(int(round(cur_h / 4.05)), 0, 5)
		if shown_floor != int(l["last_digit_floor"]) and l["digit_mesh_inst"] is MeshInstance3D:
			var dms: Array = l["digit_meshes"]
			if shown_floor < dms.size():
				(l["digit_mesh_inst"] as MeshInstance3D).mesh = dms[shown_floor]
			l["last_digit_floor"] = shown_floor
		if cab_dirty or door_dirty:
			for k in 2:
				var slide_z := (-1.0 if k == 0 else 1.0) * cur_open * 1.048
				var in_nodes: Array = l["inner_door_nodes"][k]
				var in_pos: Array = l["inner_door_base_pos"][k]
				for ni in in_nodes.size():
					var p0: Vector3 = in_pos[ni]
					(in_nodes[ni] as Node3D).global_position = Vector3(p0.x, p0.y + dy, p0.z + slide_z)
		if door_dirty or floor_changed:
			for f in 6:
				var amt := cur_open if f == cur_floor else 0.0
				for k in 2:
					var slide_z := (-1.0 if k == 0 else 1.0) * amt * 1.048
					var out_nodes: Array = l["outer_door_nodes"][f][k]
					var out_pos: Array = l["outer_door_base_pos"][f][k]
					for ni in out_nodes.size():
						var p0: Vector3 = out_pos[ni]
						(out_nodes[ni] as Node3D).global_position = Vector3(p0.x, p0.y, p0.z + slide_z)

		l["last_dy"] = dy
		l["last_open"] = cur_open
		l["last_open_floor"] = cur_floor

	if campus_loader != null and campus_loader.bulletin_material != null:
		var b := int(floor(Time.get_ticks_msec() / 5000.0)) % 4
		campus_loader.bulletin_material.uv1_offset = Vector3(float(b % 2) * 0.5, -float(b / 2) * 0.5, 0.0)


func update_avatar_transform(avatar: Dictionary) -> void:
	sync_avatar(0.0, avatar)


func sync_avatar(dt: float, avatar: Dictionary, visual_y: float = NAN) -> void:
	if _avatar_root == null:
		return
	var is_fly: bool = bool(avatar.get("fly_mode", false))
	if is_fly != _last_av_fly or not _av_pose_valid:
		_avatar_root.visible = not is_fly
		_last_av_fly = is_fly
	if is_fly:
		return
	var apos: Vector3 = avatar["pos"]
	var base_y: float = apos.y if is_nan(visual_y) else visual_y
	var eff_pos := Vector3(apos.x, base_y, apos.z)
	var yaw: float = float(avatar["yaw"])
	var seated: bool = bool(avatar.get("seated", false))
	var ph: float = float(avatar.get("walk_phase", 0.0))
	var spd: float = float(avatar.get("move_speed", 0.0))

	var target_walk: float = 0.0 if (seated or spd < 0.05) else 1.0
	var target_run: float = 1.0 if (not seated and spd > 6.0) else 0.0
	if dt > 0.0:
		_walk_blend = move_toward(_walk_blend, target_walk, dt * 7.5)
		_run_blend = move_toward(_run_blend, target_run, dt * 6.0)
	else:
		_walk_blend = target_walk
		_run_blend = target_run

	if _av_pose_valid \
		and _walk_blend <= 0.0001 \
		and _last_av_walk_blend <= 0.0001 \
		and seated == _last_av_seated \
		and absf(yaw - _last_av_yaw) <= 1e-5 \
		and eff_pos.distance_squared_to(_last_av_pos) <= 1e-8:
		return

	_av_pose_valid = true
	_last_av_pos = eff_pos
	_last_av_yaw = yaw
	_last_av_seated = seated
	_last_av_walk_blend = _walk_blend
	_last_av_run_blend = _run_blend

	var bob_amp: float = lerpf(0.015, 0.025, _run_blend)
	var bob: float = 0.0 if seated else (cos(ph * 2.0) * 0.65 * bob_amp - 0.15 * bob_amp) * _walk_blend
	var seat_drop: float = -0.14 if seated else 0.0
	_avatar_root.global_transform = Transform3D(Basis(Vector3.UP, -yaw), Vector3(apos.x, base_y + bob + seat_drop, apos.z))

	var s_r: float = sin(ph)
	var thigh_amp: float = lerpf(0.42, 0.62, _run_blend)
	var knee_amp: float = lerpf(0.56, 0.82, _run_blend)
	var arm_amp: float = lerpf(0.32, 0.52, _run_blend)

	var th_r: float = 0.05 + s_r * thigh_amp
	var th_l: float = 0.05 - s_r * thigh_amp
	var flex_r: float = 0.5 + 0.5 * cos(ph + 0.35)
	var flex_l: float = 0.5 + 0.5 * cos(ph + PI + 0.35)
	var kn_r: float = -0.08 - knee_amp * (flex_r * flex_r)
	var kn_l: float = -0.08 - knee_amp * (flex_l * flex_l)
	var ar_r: float = -s_r * arm_amp
	var ar_l: float = s_r * arm_amp
	var el_r: float = (0.08 + 0.24 * (0.5 - 0.5 * s_r)) * lerpf(1.0, 1.45, _run_blend)
	var el_l: float = (0.08 + 0.24 * (0.5 + 0.5 * s_r)) * lerpf(1.0, 1.45, _run_blend)

	for limb_key_var in _avatar_limbs.keys():
		var limb_name: String = str(limb_key_var)
		var ln: Node3D = _avatar_limbs[limb_name]
		var rest: Transform3D = _avatar_limb_rest[limb_name]
		var target_b: Basis = rest.basis
		if seated:
			match limb_name:
				"Spine":
					target_b = Basis.IDENTITY
				"Thigh_R", "Thigh_L":
					target_b = Basis(Vector3.RIGHT, 1.35)
				"Shin_R", "Shin_L":
					target_b = Basis(Vector3.RIGHT, -1.35)
				"Sneaker_R":
					target_b = Basis(Vector3.UP, -0.066)
				"Sneaker_L":
					target_b = Basis(Vector3.UP, 0.066)
				"Arm_R", "Arm_L":
					target_b = rest.basis * Basis(Vector3.RIGHT, 0.28)
				"Forearm_R", "Forearm_L":
					target_b = rest.basis * Basis(Vector3.RIGHT, 0.32)
		elif _walk_blend > 0.0001:
			var walk_b: Basis = rest.basis
			match limb_name:
				"Spine":
					walk_b = Basis(Vector3.RIGHT, lerpf(0.03, 0.08, _run_blend))
				"Thigh_R":
					walk_b = Basis(Vector3.RIGHT, th_r)
				"Thigh_L":
					walk_b = Basis(Vector3.RIGHT, th_l)
				"Shin_R":
					walk_b = Basis(Vector3.RIGHT, kn_r)
				"Shin_L":
					walk_b = Basis(Vector3.RIGHT, kn_l)
				"Sneaker_R":
					walk_b = Basis(Vector3.UP, -0.066) * Basis(Vector3.RIGHT, -0.45 * (th_r + kn_r))
				"Sneaker_L":
					walk_b = Basis(Vector3.UP, 0.066) * Basis(Vector3.RIGHT, -0.45 * (th_l + kn_l))
				"Arm_R":
					walk_b = rest.basis * Basis(Vector3.RIGHT, 0.134 + ar_r)
				"Arm_L":
					walk_b = rest.basis * Basis(Vector3.RIGHT, 0.134 + ar_l)
				"Forearm_R":
					walk_b = rest.basis * Basis(Vector3.RIGHT, el_r)
				"Forearm_L":
					walk_b = rest.basis * Basis(Vector3.RIGHT, el_l)
			target_b = rest.basis.orthonormalized().slerp(walk_b.orthonormalized(), _walk_blend)
		ln.transform = Transform3D(target_b, rest.origin)


func evaluate_prompt(avatar: Dictionary) -> Dictionary:
	if bool(avatar["fly_mode"]):
		return {"text": "", "kind": PromptKind.NONE, "target_index": -1}
	if bool(avatar.get("seated", false)):
		return {"text": "[E / F] 站起", "kind": PromptKind.SEAT, "target_index": int(avatar.get("seat_index", -1))}
	var lift_idx := int(avatar.get("active_lift_index", -1))
	if lift_idx >= 0:
		return {"text": "[1-6] 选择电梯楼层", "kind": PromptKind.LIFT, "target_index": lift_idx}

	var p: Vector3 = avatar["pos"]

	# School doors
	var best_r2 := 2.25 * 2.25
	var best_idx := -1
	for i in school_doors.size():
		var d: Dictionary = school_doors[i]
		if absf(p.y - float(d["y"])) > 0.55:
			continue
		var dx := p.x - float(d["x"])
		var dz := p.z - float(d["z"])
		var r2 := dx * dx + dz * dz
		if r2 < best_r2:
			best_r2 = r2
			best_idx = i
	if best_idx >= 0:
		var d: Dictionary = school_doors[best_idx]
		var is_open := float(d["goal"]) > 0.5
		var kind_txt := "前门" if bool(d["front"]) else "后门"
		return {"text": ("[E] 关上" if is_open else "[E] 打开") + kind_txt, "kind": PromptKind.SCHOOL_DOOR, "target_index": best_idx}

	# Balcony doors
	for i in balconies.size():
		var d: Dictionary = balconies[i]
		if absf(p.y - float(d["y"])) > 0.55:
			continue
		var dx := p.x - float(d["x"])
		var dz := p.z - float(d["z"])
		if dx * dx + dz * dz < 2.23 * 2.23:
			var is_open := float(d["goal"]) > 0.5
			return {"text": "[E] 关上阳台门" if is_open else "[E] 打开阳台门", "kind": PromptKind.BALCONY_DOOR, "target_index": i}

	# Gymnasium <-> 4F Auditorium portal
	if p.y < 1.0:
		var gx := p.x + 84.0
		var gz := p.z + 42.0
		var g_x := 0.942755 * gx + 0.333487 * gz
		var g_z := -0.333487 * gx + 0.942755 * gz
		if g_x > 21.0 and g_x < 26.24 and absf(g_z) < 9.56:
			return {"text": "[E] 前往体育馆四楼礼堂", "kind": PromptKind.GYM_PORTAL, "target_index": 1}
	elif p.y > 10.0 and Vector2(p.x - _gym_hall_entry.x, p.z - _gym_hall_entry.y).length() < 3.55:
		return {"text": "[E] 返回体育馆入口广场", "kind": PromptKind.GYM_PORTAL, "target_index": 2}

	# Campus hotspots
	if (absf(p.y - 16.2) < 0.45 and (Vector2(p.x - 39.58, p.z - 38.94).length() < 2.5 or Vector2(p.x - 41.34, p.z - 37.17).length() < 2.5 or Vector2(p.x - 33.01, p.z - 38.52).length() < 3.2)) or \
	   p.distance_to(Vector3(-37.47, 8.1, 38.84)) < 3.5:
		return {"text": "[E] 小办公室 · 周练卷与广播台", "kind": PromptKind.OFFICE, "target_index": 0}
	if absf(p.y - 16.34) < 0.45 and Vector2(p.x - 44.886, p.z - 11.819).length() < 2.85:
		return {"text": "[E] 高三7班一体机", "kind": PromptKind.SCREEN_503, "target_index": 0}
	if absf(p.y - 20.39) < 0.45 and Vector2(p.x - 44.886, p.z + 11.321).length() < 3.6:
		return {"text": "[E] 高三1班一体机 · Generals.io", "kind": PromptKind.SCREEN_601, "target_index": 0}
	if absf(p.y - 4.19) < 0.45 and Vector2(p.x - 44.886, p.z - 11.819).length() < 3.6:
		return {"text": "[E] 高二7班一体机 · 斗地主", "kind": PromptKind.SCREEN_203, "target_index": 0}
	for fl in range(1, 6):
		var wy := float(fl) * 4.05 + 0.14
		if absf(p.y - wy) < 0.45 and absf(absf(p.x) - 36.04) < 1.95 and p.z > 26.8 and p.z < 31.8:
			return {"text": "[E] 饮水机接水", "kind": PromptKind.WATER, "target_index": 0}
	if p.distance_to(Vector3(34.13, 12.15, -0.02)) < 2.8:
		return {"text": "[E] 饮水机接水", "kind": PromptKind.WATER, "target_index": 0}
	if p.y < 0.55 and p.x > 87.2 and p.x < 98.2 and absf(p.z + 81.5) < 4.6:
		return {"text": "[E] 校园小卖部刷卡", "kind": PromptKind.SHOP, "target_index": 0}

	var seat := _nearest_seat(p)
	if seat >= 0:
		return {"text": "[E / F] 坐下 · " + str(seats[seat]["kind"]), "kind": PromptKind.SEAT, "target_index": seat}

	return {"text": "", "kind": PromptKind.NONE, "target_index": -1}


func trigger_interact(avatar: Dictionary, prompt: Dictionary) -> String:
	var kind := int(prompt.get("kind", PromptKind.NONE))
	var tidx := int(prompt.get("target_index", -1))
	match kind:
		PromptKind.SCHOOL_DOOR:
			if tidx >= 0 and tidx < school_doors.size():
				var d: Dictionary = school_doors[tidx]
				var next_goal := 1.0 - float(d["goal"])
				if _is_school_door_obstructed(d, avatar["pos"], next_goal):
					return "门扇被挡住了"
				d["goal"] = next_goal
				emit_signal("door_sfx")
				return "教室门已打开" if next_goal > 0.5 else "教室门已关上"
		PromptKind.BALCONY_DOOR:
			if tidx >= 0 and tidx < balconies.size():
				var d: Dictionary = balconies[tidx]
				d["goal"] = 1.0 - float(d["goal"])
				emit_signal("door_sfx")
				return "阳台门已打开" if float(d["goal"]) > 0.5 else "阳台门已关上"
		PromptKind.SEAT:
			return toggle_seat(avatar, tidx)
		PromptKind.GYM_PORTAL:
			if tidx == 1:
				avatar["pos"] = Vector3(_gym_hall_entry.x, 12.15, _gym_hall_entry.y)
				avatar["yaw"] = 0.34
				avatar["pitch"] = 0.097
				avatar["first_person"] = true
				return "体育馆 · 四楼礼堂"
			elif tidx == 2:
				avatar["pos"] = Vector3(-62.788, 0.069, -34.496)
				avatar["yaw"] = 1.911
				avatar["pitch"] = -0.026
				avatar["first_person"] = true
				return "体育馆 · 入口广场"
		PromptKind.LIFT:
			var p: Vector3 = avatar["pos"]
			avatar["first_person"] = true
			avatar["yaw"] = (PI * 0.5) if p.x > 0.0 else (-PI * 0.5)
			avatar["pitch"] = -0.015
			return "已转向电梯厅门"
		PromptKind.STUDENT:
			dialogue_speaker = "华附同学"
			dialogue_line = CAMPUS_LINES[_talk_cursor % CAMPUS_LINES.size()]
			_talk_cursor += 1
			set_active_modal(ActiveModal.STUDENT_TALK)
		PromptKind.OFFICE:
			set_active_modal(ActiveModal.OFFICE_QUIZ)
		PromptKind.SCREEN_503:
			set_active_modal(ActiveModal.SCREEN_503)
		PromptKind.SCREEN_601:
			set_active_modal(ActiveModal.SCREEN_601)
		PromptKind.SCREEN_203:
			set_active_modal(ActiveModal.SCREEN_203)
		PromptKind.WATER:
			set_active_modal(ActiveModal.WATER_DISPENSER)
		PromptKind.SHOP:
			set_active_modal(ActiveModal.TUCK_SHOP)
	return ""


func _nearest_seat(p: Vector3) -> int:
	# Trace above desks and chair backs, so walls and closed doors block seating.
	var eye := p + Vector3.UP * 1.55
	var max_r: float = 1.65
	var best_r2: float = max_r * max_r
	var best_idx: int = -1
	var fy0: int = int(floor((p.y - 0.43) * SEAT_GRID_INV_Y))
	var fy1: int = int(floor((p.y + 0.43) * SEAT_GRID_INV_Y))
	var gx0: int = int(floor((p.x - max_r) * SEAT_GRID_INV_XZ))
	var gx1: int = int(floor((p.x + max_r) * SEAT_GRID_INV_XZ))
	var gz0: int = int(floor((p.z - max_r) * SEAT_GRID_INV_XZ))
	var gz1: int = int(floor((p.z + max_r) * SEAT_GRID_INV_XZ))
	for fy in range(fy0, fy1 + 1):
		for gx in range(gx0, gx1 + 1):
			for gz in range(gz0, gz1 + 1):
				var ck: int = _pack_seat_cell(fy, gx, gz)
				if not _seat_grid.has(ck):
					continue
				var bucket: PackedInt32Array = _seat_grid[ck]
				for bi in bucket.size():
					var i: int = bucket[bi]
					if absf(_seat_floor_y[i] - p.y) > 0.42:
						continue
					var dx: float = p.x - _seat_x[i]
					var dz: float = p.z - _seat_z[i]
					var r2: float = dx * dx + dz * dz
					if r2 < best_r2 and physics.clear_sight(eye, Vector3(_seat_x[i], eye.y, _seat_z[i])):
						best_r2 = r2
						best_idx = i
	return best_idx


func toggle_seat(avatar: Dictionary, best_idx: int = -1) -> String:
	if bool(avatar["seated"]):
		avatar["seated"] = false
		avatar["seat_index"] = -1
		var pre: Vector3 = avatar["pre_seat_pos"]
		pre.y = physics.sample_height(pre.x, pre.z, pre.y)
		avatar["pos"] = pre
		return "已起身"
	var p: Vector3 = avatar["pos"]
	if best_idx < 0:
		best_idx = _nearest_seat(p)
	if best_idx >= 0:
		var s: Dictionary = seats[best_idx]
		var sp: Vector3 = s["pos"]
		avatar["pre_seat_pos"] = p
		avatar["seated"] = true
		avatar["seat_index"] = best_idx
		avatar["pos"] = Vector3(sp.x, sp.y - 0.47, sp.z)
		avatar["yaw"] = float(s["yaw"])
		return "已入座 · " + str(s["kind"])
	return ""


func command_lift(floor_1_to_6: int, avatar: Dictionary) -> void:
	var li := int(avatar.get("active_lift_index", -1))
	if li < 0 or li >= lifts.size():
		return
	var l: Dictionary = lifts[li]
	var idx := clampi(floor_1_to_6 - 1, 0, 5)
	if not bool(l["riding"]) and idx != int(l["current_floor"]):
		l["target_floor"] = idx
		l["riding"] = true


func set_active_modal(modal_id: int) -> void:
	active_modal = modal_id
	emit_signal("modal_changed", modal_id)


func set_graduation_banners(on: bool) -> void:
	graduation_banners_on = on
	for n in _banner_nodes:
		n.visible = on


func set_auditorium_show(on: bool) -> void:
	auditorium_show_on = on
	for n in _show_nodes:
		n.visible = on


func set_chess_club(on: bool) -> void:
	chess_club_on = on
	for n in _chess_nodes:
		n.visible = on
	for bi in range(_chess_start, _chess_end):
		physics.set_block_disabled(bi, not on)


func set_canteen_dividers(on: bool) -> void:
	canteen_dividers_on = on
	for n in _canteen_divider_nodes:
		n.visible = on


func buy_item(price: float, item_name: String) -> Dictionary:
	if card_balance < price:
		return {"ok": false, "msg": "校园卡余额不足！"}
	card_balance -= price
	return {"ok": true, "msg": "刷卡成功：" + item_name}


func pour_water() -> void:
	water_level = minf(1.0, water_level + 0.25)
