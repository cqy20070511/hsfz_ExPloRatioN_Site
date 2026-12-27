class_name PhysicsWorld
extends RefCounted

const GROUND: float = 0.069
const STOREY: float = 4.05
const RISE: float = 0.14
const SOUTH_STEP: float = 30.52
const RADIUS: float = 0.277
const CELL_SIZE: float = 8.0
const WEST_PLAZA: float = 2.229
const LIBRARY_FLOOR: float = 2.469
const WEST_STOREY: float = 3.8

var _stair_cos: float = cos(34.0 * PI / 180.0)
var _stair_sin: float = sin(34.0 * PI / 180.0)
var _gym_cos: float = cos(0.34)
var _gym_sin: float = sin(0.34)

var _bx := PackedFloat32Array()
var _bz := PackedFloat32Array()
var _bw := PackedFloat32Array()
var _bd := PackedFloat32Array()
var _blo := PackedFloat32Array()
var _bhi := PackedFloat32Array()
var _bc := PackedFloat32Array()
var _bs := PackedFloat32Array()
var _b_movable := PackedByteArray()
var _b_disabled := PackedByteArray()
var _b_cam := PackedByteArray()
var _count: int = 0
var _grid: Dictionary = {}

var _fp_edge: float = 2.28
var _fp_landing: float = 24.22
var _fp_radius: float = 0.74955
var _fp_polygons: Array = []
var _fp_balconies: Array = []

const LIFT_CUTS_DEG := [-90.0, -71.0, -24.0, 24.0, 71.0, 90.0]
var _lift_sides := PackedInt32Array([-1, 1])
var _lift_heights := PackedFloat32Array([0.069, 0.069])
var _lift_count: int = 0


func set_lift_count(n: int) -> void:
	_lift_count = maxi(0, n)
	_lift_sides.resize(_lift_count)
	_lift_heights.resize(_lift_count)
	for i in _lift_count:
		_lift_sides[i] = -1 if i == 0 else 1
		_lift_heights[i] = GROUND


func set_lift_state(idx: int, side: int, height: float) -> void:
	if idx >= 0 and idx < _lift_count:
		_lift_sides[idx] = side
		_lift_heights[idx] = height


func in_lift_deck(side: int, px: float, pz: float) -> bool:
	var x := float(side) * px
	var z := pz - 32.8
	if x > 30.36 or x < 26.14 or absf(z) > 2.03:
		return false
	for i in range(1, 6):
		var m: float = (float(LIFT_CUTS_DEG[i - 1]) + float(LIFT_CUTS_DEG[i])) * 0.5 * (PI / 180.0)
		if (28.17 - x) * cos(m) + z * sin(m) > 2.03 * cos(float(LIFT_CUTS_DEG[i]) * (PI / 180.0) - m):
			return false
	return true


func _round_level(n: float) -> int:
	return int(floor(n + 0.500001))


func _nearest(n: float, last: int, first: int = 0) -> int:
	return maxi(first, mini(last, _round_level(n)))


func _level_height(j: int, north: bool = false) -> float:
	if j == 0:
		return GROUND
	return float(j) * STOREY + (RISE if north else 0.0)


func _nonzero(v: float) -> float:
	return 0.000001 if v == 0.0 else v


func _cell_coord(v: float) -> int:
	return int(floor(v / CELL_SIZE))


func _cell_key(i: int, j: int) -> int:
	return i * 1000 + j


func _load_default_footprint() -> void:
	_fp_edge = 2.28
	_fp_landing = 24.22
	_fp_radius = 0.74955
	_fp_polygons = [
		PackedVector2Array([Vector2(-25.0, 2.28), Vector2(-20.24, 2.28), Vector2(-20.24, 1.04), Vector2(-23.57925, -4.74375), Vector2(-25.0, -5.0)]),
		PackedVector2Array([Vector2(-20.24, 2.28), Vector2(-20.24, 1.04), Vector2(-12.01276, -3.71), Vector2(-8.67, 1.04), Vector2(-8.67, 2.28)]),
		PackedVector2Array([Vector2(-23.57925, -4.74375), Vector2(-23.14807, -6.35293), Vector2(-15.89987, -10.53768), Vector2(-11.97162, -3.73375), Vector2(-20.24, 1.04)]),
		PackedVector2Array([Vector2(-8.67, 2.28), Vector2(-8.67, 1.04), Vector2(-0.44276, -3.71), Vector2(2.9, 1.04), Vector2(2.9, 2.28)]),
		PackedVector2Array([Vector2(-12.00925, -4.74375), Vector2(-11.57807, -6.35293), Vector2(-4.32987, -10.53768), Vector2(-0.40162, -3.73375), Vector2(-8.67, 1.04)]),
		PackedVector2Array([Vector2(2.9, 2.28), Vector2(2.9, 1.04), Vector2(11.12724, -3.71), Vector2(14.47, 1.04), Vector2(14.47, 2.28)]),
		PackedVector2Array([Vector2(-0.43925, -4.74375), Vector2(-0.00807, -6.35293), Vector2(7.24013, -10.53768), Vector2(11.16838, -3.73375), Vector2(2.9, 1.04)]),
		PackedVector2Array([Vector2(14.47, 2.28), Vector2(14.47, 1.04), Vector2(22.69724, -3.71), Vector2(24.22, -3.71), Vector2(24.22, 2.28)]),
		PackedVector2Array([Vector2(11.13075, -4.74375), Vector2(11.56193, -6.35293), Vector2(18.81013, -10.53768), Vector2(22.73838, -3.73375), Vector2(14.47, 1.04)]),
	]
	_fp_balconies = [
		{"x": -43.54834, "z": -20.36366, "c": 0.9659258, "sn": 0.2588190},
		{"x": -43.54834, "z": -8.79366, "c": 0.9659258, "sn": 0.2588190},
		{"x": -43.54834, "z": 2.77634, "c": 0.9659258, "sn": 0.2588190},
		{"x": -43.54834, "z": 14.34634, "c": 0.9659258, "sn": 0.2588190},
		{"x": -20.25200, "z": 20.20638, "c": 0.1908090, "sn": -0.9816272},
		{"x": 43.54834, "z": -20.36366, "c": 0.9659258, "sn": -0.2588190},
		{"x": 43.54834, "z": -8.79366, "c": 0.9659258, "sn": -0.2588190},
		{"x": 43.54834, "z": 2.77634, "c": 0.9659258, "sn": -0.2588190},
		{"x": 43.54834, "z": 14.34634, "c": 0.9659258, "sn": -0.2588190},
		{"x": 20.25200, "z": 20.20638, "c": 0.1908090, "sn": 0.9816272},
	]


func wing_footprint_contains(x: float, z: float) -> bool:
	var t := z - 3.0
	var v := 38.0 - absf(x)
	if v >= _fp_edge or (t >= _fp_landing and v >= 1.4):
		return true
	for p_var in _fp_polygons:
		var p: PackedVector2Array = p_var
		var n := p.size()
		var inside := false
		var k := n - 1
		for j in n:
			var a := p[k]
			var b := p[j]
			if (a.y > v) != (b.y > v) and t < a.x + (v - a.y) * (b.x - a.x) / (b.y - a.y):
				inside = not inside
			k = j
		if inside:
			return true
	var r2 := _fp_radius * _fp_radius
	for arc_var in _fp_balconies:
		var arc: Dictionary = arc_var
		var dx: float = x - float(arc["x"])
		var dz: float = z - float(arc["z"])
		if dx * dx + dz * dz <= r2 and dx * float(arc["sn"]) + dz * float(arc["c"]) <= 0.015:
			return true
	return false


func init_from_dict(doc: Dictionary) -> bool:
	var blocks_var: Variant = doc.get("blocks", [])
	var blocks: Array = blocks_var if blocks_var is Array else []
	_count = blocks.size()

	_bx.resize(_count)
	_bz.resize(_count)
	_bw.resize(_count)
	_bd.resize(_count)
	_blo.resize(_count)
	_bhi.resize(_count)
	_bc.resize(_count)
	_bs.resize(_count)
	_b_movable.resize(_count)
	_b_disabled.resize(_count)
	_b_cam.resize(_count)
	_grid.clear()

	for idx in _count:
		var jb: Dictionary = blocks[idx]
		var x := float(jb.get("x", 0.0))
		var z := float(jb.get("z", 0.0))
		var w := float(jb.get("w", 0.0))
		var d := float(jb.get("d", 0.0))
		var lo := float(jb.get("lo", 0.0))
		var hi := float(jb.get("hi", 0.0))
		var c := float(jb.get("c", 1.0))
		var s := float(jb.get("s", 0.0))
		var movable := bool(jb.get("movable", false))
		var disabled := bool(jb.get("disabled", false))
		var cam := bool(jb.get("cam", true))

		_bx[idx] = x
		_bz[idx] = z
		_bw[idx] = w
		_bd[idx] = d
		_blo[idx] = lo
		_bhi[idx] = hi
		_bc[idx] = c
		_bs[idx] = s
		_b_movable[idx] = 1 if movable else 0
		_b_disabled[idx] = 1 if disabled else 0
		_b_cam[idx] = 1 if cam else 0

		var u := 1.84 if movable else (absf(w * c) + absf(d * s) + 0.45)
		var v := 1.84 if movable else (absf(d * c) + absf(w * s) + 0.45)
		var x0 := _cell_coord(x - u)
		var x1 := _cell_coord(x + u)
		var z0 := _cell_coord(z - v)
		var z1 := _cell_coord(z + v)
		for i in range(x0, x1 + 1):
			for j in range(z0, z1 + 1):
				var key := _cell_key(i, j)
				var bucket: Variant = _grid.get(key)
				if bucket == null:
					var arr: Array[int] = [idx]
					_grid[key] = arr
				else:
					(bucket as Array[int]).append(idx)

	_load_default_footprint()
	var wf_var: Variant = doc.get("wingFloor")
	if wf_var is Dictionary:
		var jfp: Dictionary = wf_var
		_fp_edge = float(jfp.get("edge", _fp_edge))
		_fp_landing = float(jfp.get("landing", _fp_landing))
		_fp_radius = float(jfp.get("radius", _fp_radius))
		var polys_var: Variant = jfp.get("polygons")
		if polys_var is Array and not (polys_var as Array).is_empty():
			_fp_polygons.clear()
			for jp in polys_var:
				if jp is Dictionary:
					var pts := PackedVector2Array()
					for pt in jp.get("points", []):
						if pt is Dictionary:
							pts.append(Vector2(float(pt.get("x", 0.0)), float(pt.get("y", 0.0))))
					_fp_polygons.append(pts)
		var balcs_var: Variant = jfp.get("balconies")
		if balcs_var is Array and not (balcs_var as Array).is_empty():
			_fp_balconies.clear()
			for ja in balcs_var:
				if ja is Dictionary:
					_fp_balconies.append({
						"x": float(ja.get("x", 0.0)),
						"z": float(ja.get("z", 0.0)),
						"c": float(ja.get("c", 1.0)),
						"sn": float(ja.get("sn", 0.0)),
					})

	print("[PhysicsWorld] initialized: %d OBB blocks, %d spatial cells" % [_count, _grid.size()])
	return true


func _in_well(x: float, z: float) -> bool:
	var t := z - 3.0
	var v := 38.0 - absf(x)
	for i in 5:
		var u := (10.04 + 10.49 - t) if i == 4 else (t + 20.24 - 11.57 * float(i))
		var h := (7.78 - v) if i == 4 else v
		if u < 2.85 or u > 8.48 or h > 2.26:
			continue
		if h > -0.311 - (u - 2.85) * 1.799 / 3.10 and h > -2.11 + (u - 5.95) * 4.37 / 2.53:
			return true
	return false


func _wing_stairs(x: float, z: float, prev: float) -> Variant:
	var run := 3.85
	var width := 5.2
	var half := width * 0.5
	var north := z <= 0.0
	var start := 37.1 if north else 37.8
	var end_x := 43.0 if north else 43.5
	var u := (-22.03 - z) if north else (z - 31.43)
	var v := absf(x) - start
	var landing := (GROUND + _level_height(1, north)) * 0.5
	if north and prev < landing + 0.29:
		var dv := v - run
		var du := u - 1.37
		var along := _stair_cos * dv + _stair_sin * du
		var across := _stair_cos * du - _stair_sin * dv
		if absf(across) < 1.165 and along >= -4.4 and along <= 0.0:
			return landing + (landing - GROUND) * along / 4.4
		if u < half and u >= 0.0 and absf(x) <= end_x and dv >= -0.76 and along >= 0.0:
			return landing
		if u < half or v < 0.0:
			return null
	if absf(x) < 36.6 or absf(x) > end_x or u < 0.0 or u > width:
		return null
	if v <= 0.0:
		return _level_height(_nearest(prev / STOREY, 5), north)
	var progress := 0.5 if v >= run else v / (2.0 * run)
	if u >= half:
		progress = 1.0 - progress
	var j := _nearest(prev / STOREY - progress, 4)
	var fl := _level_height(j, north)
	return fl + (_level_height(j + 1, north) - fl) * progress


func _science_height(x: float, z: float, prev: float) -> Variant:
	var a := absf(x)
	var v := z + 51.0
	if prev > 3.75 and prev < 4.55:
		if a >= 25.28 and a <= 49.35 and z >= -41.01 and z <= -38.9:
			return STOREY
		if a >= 25.28 and a <= 27.62 and z >= -42.4 and z < -41.0:
			return STOREY
		if a >= 33.23 and a <= 35.77 and z >= -38.9 and z <= -34.0:
			return STOREY + RISE * (z + 38.9) / 4.9
	var depth := 39.0 - a
	var side := absf(v)
	if absf(depth) <= 10.5 and side <= 10.0:
		if depth < -8.48:
			return 2.409 + 2.7 * clampf((side - 4.05) / 4.28, 0.0, 1.0)
		if prev > 3.75 and depth < -3.0:
			if side >= 8.26:
				return 5.109
			return 5.109 + 0.18 * float(maxi(0, mini(3, int(floor((-4.65 - depth) / 0.885 + 0.000005)))))
		if side <= 7.15 and depth >= 6.5:
			return 0.589 + (0.16 if (depth >= 6.94 and side <= 6.71) else 0.0)
		return 0.429 + 0.18 * float(maxi(0, mini(11, int(floor((4.0 - depth) / 1.025 + 0.000005)))))
	if side > 10.0 and side <= 11.6 and absf(depth - 5.5) <= 1.8:
		return GROUND + 0.36 * clampf((11.6 - side) / 1.2, 0.0, 1.0)
	if prev < 1.0 and v > 5.48 and v < 8.96 and a < 5.82 and (v >= 6.03 or a <= 1.31):
		return GROUND + 0.303 * minf(1.0, minf((v - 5.48) / 0.92, (8.96 - v) / 1.02))
	if prev > 3.6 and v > 6.0 and v < 8.955 and a < 28.1:
		return _level_height(_nearest(prev / STOREY, 4, 1))
	if v < -7.64 or v > 6.09 or a > 28.12:
		return null
	var progress := 0.0
	if a >= 1.65 and a <= 9.4 and v <= -4.2:
		progress = 0.5 * minf(1.0, (a - 1.65) / (6.36 - 1.65))
	elif a >= 6.36 and a <= 9.4 and v <= 0.82:
		progress = 0.5 + 0.5 * (v + 4.2) / (0.82 + 4.2)
	else:
		return _level_height(_nearest(prev / STOREY, 4))
	var j := _nearest(prev / STOREY - progress, 3)
	return _level_height(j) + (_level_height(j + 1) - _level_height(j)) * progress


func _sports_height(x: float, z: float, prev: float) -> Variant:
	x += 84.0
	z += 42.0
	if absf(x) > 32.0 or absf(z) > 41.0:
		return null
	var u := _gym_cos * x + _gym_sin * z
	var v := _gym_cos * z - _gym_sin * x
	if u >= 14.83 and u <= 18.25 and v <= 4.0 and v >= -19.52:
		var d := 4.0 - v
		var i := mini(2, int(floor(d / 8.44)))
		var y := GROUND + (12.15 - GROUND) * (float(i) + minf(1.0, (d - float(i) * 8.44) / 6.64)) / 3.0
		if absf(prev - y) < 0.54:
			return y
	if prev < 1.0 and absf(v) < 11.2 and u >= 16.37 and u < 21.785:
		if u > 21.155:
			return 0.465 - (u - 21.155) * (0.465 - GROUND) / 0.63
		if u > 18.35:
			return 0.465
		if absf(absf(v) - 6.86) <= 2.02:
			return GROUND + 0.396 * (u - 16.37) / 1.98
	if prev < 10.0 or absf(u) > 18.7 or absf(v) > 34.8:
		return null
	var hall := 12.15
	var deck := 13.345
	var gallery := 18.25
	u = absf((u + 1.4) / 0.79)
	v /= 0.79
	if u > 18.0 or absf(v) > 34.0 or v >= -18.74:
		return hall
	if v > -20.95:
		return (hall + (-18.74 - v) * (deck - hall) / 2.21) if u < 2.75 else hall
	if u >= 14.65 and v >= -32.15 and v < -25.75:
		return deck + (gallery - deck) * (v + 32.15) / 6.4
	if u >= 11.42 and v >= -25.75 and v <= -22.36 and prev > 17.0:
		return gallery
	return deck


func _intl_story(i: int) -> float:
	return float(i) * STOREY if i > 0 else 0.429


func _international_height(x: float, z: float, prev: float) -> Variant:
	var u := x - 119.0
	var v := z - 30.0
	if x < 101.0 and x >= 94.55 and absf(v) < 3.5:
		return GROUND + 0.12 * float(mini(3, int(floor((x - 94.55) / 0.38))))
	if u < -18.0 or u > 57.3 or v < -7.3 or v > 7.15:
		return null
	if u < 0.5 and u >= -6.45 and v < -2.0 and v > -6.85:
		var q := minf(0.5, (0.5 - u) / 9.8)
		if v < -4.425:
			q = 1.0 - q
		var j := _nearest(prev / STOREY - q, 1)
		if prev > 7.95 and v >= -4.425 and u > -0.2:
			return 8.1
		return _intl_story(j) + (_intl_story(j + 1) - _intl_story(j)) * q
	return _intl_story(_nearest(prev / STOREY, 2))


func _dormitory_height(x: float, z: float, prev: float) -> Variant:
	if x < 97.96 or x > 182.04:
		return null
	var pitch := 3.3
	var start := 1.86
	var run := 3.96
	var north := z < -17.5
	var u := (x - 140.0) if north else (140.0 - x)
	var v := (z + 33.0) if north else (-2.0 - z)
	if v < -5.87 or v > 6.84:
		return null
	var j := (prev - GROUND) / pitch
	if absf(u) < 2.2 and v < start:
		var q := minf(0.5, (start - v) / (2.0 * run))
		var progress := q if u < 0.0 else (1.0 - q)
		return GROUND + pitch * (float(_nearest(j - progress, 5)) + progress)
	return GROUND + pitch * float(_nearest(j, 6))


func _west_height(x: float, z: float, prev: float) -> Variant:
	if x > -67.45 or x < -124.1 or z < 1.85 or z > 83.0:
		return null
	if z < 28.8 and x <= -74.9 and x >= -113.1:
		return WEST_PLAZA + (LIBRARY_FLOOR - WEST_PLAZA) * clampf((28.8 - z) / 0.8, 0.0, 1.0)
	if x >= -74.0 and z >= 28.8 and z <= 37.8:
		return GROUND + 2.16 * clampf((-67.5 - x) / 6.5, 0.0, 1.0)
	if x <= -74.0 and x >= -113.1 and z >= 27.9 and z < 39.0:
		return WEST_PLAZA

	var diag := 0.7071067812
	var v := (x + z + 14.0) * diag
	var u := (x - z + 151.0) * diag
	if v >= 0.0 and v <= 8.9 and absf(u) < 6.2:
		return WEST_PLAZA - 2.16 * clampf((v - 3.3) / 5.4, 0.0, 1.0)
	if x > -74.0 or z < 39.0 or z > 77.1 or v > 0.12 or (x < -113.1 and z < 49.0):
		return null
	if z < 55.5 or x > -101.9:
		return WEST_PLAZA

	var level := (prev - WEST_PLAZA) / WEST_STOREY
	if x >= -115.9 and x <= -111.6 and z >= 57.0 and z <= 62.45:
		var flight := 1.0 if z <= 58.95 else (clampf((62.45 - z) / 3.5, 0.0, 1.0) if x >= -113.75 else (1.0 + clampf((z - 58.95) / 3.5, 0.0, 1.0)))
		var lower := _nearest(level - 0.5 * flight, 4)
		return WEST_PLAZA + WEST_STOREY * float(lower) + 1.9 * flight
	return WEST_PLAZA + WEST_STOREY * float(_nearest(level, 5))


func _juqing_pond_height(x: float, z: float) -> Variant:
	var r := sqrt(x * x + z * z)
	if r >= 14.55:
		return null
	# 4 radial stone causeways across the outer moat
	if r >= 11.10 and (absf(x) <= 2.55 or absf(z) <= 2.55):
		return 0.094
	# Concentric stepped stone island & flagpole ring (r in [8.05, 11.55])
	if r >= 8.05 and r <= 11.55:
		if r < 8.91:
			return 0.133
		if r < 9.88:
			return 0.191
		if r < 10.85:
			return 0.249
		return 0.116
	# Outer moat water (r in (11.55, 14.55), off the 4 causeways): smooth 0.55 m rim slope to -0.57 m bed
	if r > 11.55:
		var edge_d := minf(minf(r - 11.55, 14.55 - r), minf(absf(x) - 2.55, absf(z) - 2.55))
		var t := clampf(edge_d / 0.55, 0.0, 1.0)
		return lerpf(0.094, -0.57, t * t * (3.0 - 2.0 * t))
	# Inner pond water (r < 8.05): smooth 0.55 m rim slope from 0.133 to -0.52, then pondBowl to -1.18
	if r > 7.50:
		var t_in := clampf((8.05 - r) / 0.55, 0.0, 1.0)
		return lerpf(0.133, -0.52, t_in * t_in * (3.0 - 2.0 * t_in))
	var u := clampf((r - 4.2) / (7.50 - 4.2), 0.0, 1.0)
	return -1.18 + 0.66 * u * u * (3.0 - 2.0 * u)


func sample_height(x: float, z: float, prev_y: float) -> float:
	for li in _lift_count:
		var lh := _lift_heights[li]
		if absf(prev_y - lh) < 0.85 and in_lift_deck(_lift_sides[li], x, z):
			return lh
	var w: Variant = _west_height(x, z, prev_y)
	if w != null:
		return float(w)
	var a := absf(x)
	if a < 1.67 and absf(z) < 11.92:
		var t := z / 10.9
		return 0.06 + maxf(0.0, 1.0 - t * t) * 0.99 + minf(0.42, (11.92 - absf(z)) * 0.42)
	if prev_y < 1.8:
		var pond_h: Variant = _juqing_pond_height(x, z)
		if pond_h != null:
			return float(pond_h)
	var s: Variant = _dormitory_height(x, z, prev_y)
	if s != null:
		return float(s)
	s = _international_height(x, z, prev_y)
	if s != null:
		return float(s)
	s = _sports_height(x, z, prev_y)
	if s != null:
		return float(s)
	s = _science_height(x, z, prev_y)
	if s != null:
		return float(s)
	s = _wing_stairs(x, z, prev_y)
	if s != null:
		return float(s)
	if prev_y > 3.6:
		var lvl := STOREY * float(_nearest(prev_y / STOREY, 5))
		if a < 32.0 and z >= 37.32 and z <= 48.6:
			return lvl
		if a >= 25.5 and a <= 36.66 and z >= -34.03 and z <= -21.92:
			return lvl + RISE
		if z > -22.12 and z < SOUTH_STEP and (a >= 32.39 or (a > 18.6 and z > 7.34)) and wing_footprint_contains(x, z):
			return lvl + RISE
		if (a >= 26.37 and a <= 36.68 and z >= SOUTH_STEP and z < 41.14) or \
		   (a >= 36.52 and a <= 42.35 and z >= 36.56 and z < 42.63) or \
		   (z >= 37.32 and z <= 39.84 and a < 26.59):
			return lvl
	return GROUND


func move_player(pos: Vector3, dx: float, dz: float) -> Vector3:
	var dist := sqrt(dx * dx + dz * dz)
	var steps := maxi(1, int(ceil(dist / 0.09)))
	var sx := dx / float(steps)
	var sz := dz / float(steps)
	var cur := pos
	for _i in steps:
		cur = _step_move(cur, sx, sz)
	return cur


func _step_move(p: Vector3, dx: float, dz: float) -> Vector3:
	var x := p.x + dx
	var z := p.z + dz
	var y := sample_height(x, z, p.y)
	for _pass in 2:
		var bucket: Variant = _grid.get(_cell_key(_cell_coord(x), _cell_coord(z)))
		if bucket == null:
			break
		var arr: Array[int] = bucket
		for idx in arr:
			if _b_disabled[idx] != 0 or y + 0.18 >= _bhi[idx] or y + 1.73 <= _blo[idx]:
				continue
			var c := _bc[idx]
			var s := _bs[idx]
			var rx := x - _bx[idx]
			var rz := z - _bz[idx]
			var u := rx * c - rz * s
			var v := rx * s + rz * c
			var du := _bw[idx] + RADIUS - absf(u)
			var dv := _bd[idx] + RADIUS - absf(v)
			if du <= 0.0 or dv <= 0.0:
				continue
			if du < dv:
				if u < 0.0:
					du = -du
				x += du * c
				z -= du * s
			else:
				if v < 0.0:
					dv = -dv
				x += dv * s
				z += dv * c
	y = sample_height(x, z, p.y)
	if y > 3.3 and _in_well(x, z):
		return p
	if absf(p.y - y) < 0.36:
		return Vector3(x, y, z)
	return p


func clear_sight(p: Vector3, end: Vector3) -> bool:
	var dir := end - p
	var ix := _cell_coord(p.x)
	var iz := _cell_coord(p.z)
	var min_y := minf(p.y, end.y)
	var max_y := maxf(p.y, end.y)
	var dy := _nonzero(dir.y)
	for i in range(ix - 1, ix + 2):
		for j in range(iz - 1, iz + 2):
			var bucket: Variant = _grid.get(_cell_key(i, j))
			if bucket == null:
				continue
			var arr: Array[int] = bucket
			for idx in arr:
				if _b_disabled[idx] != 0 or _bhi[idx] < min_y or _blo[idx] > max_y:
					continue
				var c := _bc[idx]
				var s := _bs[idx]
				var rx := p.x - _bx[idx]
				var rz := p.z - _bz[idx]
				var u := rx * c - rz * s
				var v := rx * s + rz * c
				var du := _nonzero(dir.x * c - dir.z * s)
				var dv := _nonzero(dir.x * s + dir.z * c)
				var bw := _bw[idx]
				var bd := _bd[idx]
				var x1 := (-bw - u) / du
				var x2 := (bw - u) / du
				var z1 := (-bd - v) / dv
				var z2 := (bd - v) / dv
				var y1 := (_blo[idx] - p.y) / dy
				var y2 := (_bhi[idx] - p.y) / dy
				var start := maxf(maxf(minf(x1, x2), minf(z1, z2)), maxf(0.002, minf(y1, y2)))
				var finish := minf(minf(maxf(x1, x2), maxf(z1, z2)), minf(0.998, maxf(y1, y2)))
				if start < finish:
					return false
	return true


func camera_limit(p: Vector3, dir: Vector3, dist: float, seated: bool = false) -> float:
	var ix := _cell_coord(p.x)
	var iz := _cell_coord(p.z)
	var uy := _nonzero(dir.y)
	for i in range(ix - 1, ix + 2):
		for j in range(iz - 1, iz + 2):
			var bucket: Variant = _grid.get(_cell_key(i, j))
			if bucket == null:
				continue
			var arr: Array[int] = bucket
			for idx in arr:
				var blo := _blo[idx]
				var bhi := _bhi[idx]
				if seated and bhi <= p.y + 0.19 and blo < p.y - 0.3:
					continue
				if _b_disabled[idx] != 0 or _b_cam[idx] == 0 or bhi < p.y - 4.0 or blo > p.y + 5.0:
					continue
				var c := _bc[idx]
				var s := _bs[idx]
				var rx := p.x - _bx[idx]
				var rz := p.z - _bz[idx]
				var u := rx * c - rz * s
				var v := rx * s + rz * c
				var ux := _nonzero(dir.x * c - dir.z * s)
				var uz := _nonzero(dir.x * s + dir.z * c)
				var bw := _bw[idx] + 0.137
				var bd := _bd[idx] + 0.137
				var x1 := (-bw - u) / ux
				var x2 := (bw - u) / ux
				var z1 := (-bd - v) / uz
				var z2 := (bd - v) / uz
				var y1 := (blo - 0.15 - p.y) / uy
				var y2 := (bhi + 0.15 - p.y) / uy
				var entry := maxf(maxf(minf(x1, x2), minf(z1, z2)), minf(y1, y2))
				var exit_t := minf(minf(maxf(x1, x2), maxf(z1, z2)), maxf(y1, y2))
				if exit_t > 0.0 and entry < exit_t and entry < dist:
					dist = maxf(0.0, entry - 0.05)
	return minf(dist, 1.35 / -dir.y) if dir.y < 0.0 else dist


func block_count() -> int:
	return _count


func set_block_disabled(idx: int, disabled: bool) -> void:
	if idx >= 0 and idx < _count:
		_b_disabled[idx] = 1 if disabled else 0


func set_block_pose(idx: int, x: float, z: float, c: float, s: float) -> void:
	if idx >= 0 and idx < _count:
		_bx[idx] = x
		_bz[idx] = z
		_bc[idx] = c
		_bs[idx] = s


func set_block_vertical(idx: int, lo: float, hi: float) -> void:
	if idx >= 0 and idx < _count:
		_blo[idx] = lo
		_bhi[idx] = hi


func get_block_w(idx: int) -> float:
	if idx >= 0 and idx < _count:
		return _bw[idx]
	return 0.0


func get_block_d(idx: int) -> float:
	if idx >= 0 and idx < _count:
		return _bd[idx]
	return 0.0


func get_block_pose(idx: int) -> Dictionary:
	if idx >= 0 and idx < _count:
		return {"x": _bx[idx], "z": _bz[idx], "c": _bc[idx], "s": _bs[idx], "lo": _blo[idx], "hi": _bhi[idx], "disabled": _b_disabled[idx] != 0}
	return {}


func is_point_in_block(idx: int, px: float, pz: float, pad: float) -> bool:
	if idx < 0 or idx >= _count:
		return false
	var dx := px - _bx[idx]
	var dz := pz - _bz[idx]
	var c := _bc[idx]
	var s := _bs[idx]
	return absf(dx * c - dz * s) < _bw[idx] + pad and absf(dx * s + dz * c) < _bd[idx] + pad
