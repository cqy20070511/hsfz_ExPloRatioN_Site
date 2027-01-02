class_name SceneData
extends RefCounted

const PLAN_SCALE: float = 0.95
const PLAN_PITCH: float = 11.57
const STEP_Z: float = 30.52
const OUTER_ANGLE: float = 30.0 * PI / 180.0
const INNER_ANGLE: float = 34.0 * PI / 180.0
const BALCONY_JAMB: float = 0.112
const BALCONY_JAMB_IN: float = 2.81
const BALCONY_JAMB_OUT: float = 4.50
const BALCONY_HALF_DOOR: float = (BALCONY_JAMB_OUT - BALCONY_JAMB_IN - BALCONY_JAMB) * 0.5
const BALCONY_CUT: float = 1.24
const WEST_PLAZA_Y: float = 2.229
const DINING_X: float = 130.0
const DINING_Z: float = -70.0

var views: Array[Dictionary] = []
var sites: Array[Dictionary] = []
var rooms: Array[Dictionary] = []


static func _get_bay_geom(i: int) -> Dictionary:
	var q: int = -1 if i == 4 else 1
	var start: float = 10.49 if i == 4 else (-20.24 + PLAN_PITCH * float(i))
	var base: float = 7.78 if i == 4 else 0.0
	var a: float = INNER_ANGLE if i == 4 else OUTER_ANGLE
	var end_val: float = 10.04 if i == 4 else ((24.22 - start) if i == 3 else PLAN_PITCH)
	return {
		"q": q,
		"start": start,
		"base": base,
		"cos_a": cos(a),
		"sin_a": sin(a),
		"angle": a,
		"end": end_val,
	}


static func _bay_room_point(s: int, i: int, u: float, v: float) -> Vector2:
	var b := _get_bay_geom(i)
	var l := (5.0 + float(s) * u) * PLAN_SCALE
	var h := (v - 2.27) * PLAN_SCALE
	var q: int = b["q"]
	var cos_a: float = b["cos_a"]
	var sin_a: float = b["sin_a"]
	var start: float = b["start"]
	var end_val: float = b["end"]
	var along_val: float = start + ((cos_a * l + sin_a * h) if q > 0 else (end_val - (cos_a * l + sin_a * h)))
	var v_val: float = float(b["base"]) + float(q) * (1.04 - sin_a * l + cos_a * h)
	return Vector2(float(s) * (38.0 - v_val), along_val + 3.0)


static func _find_balcony_at(x: float, z: float) -> int:
	var rad := BALCONY_HALF_DOOR * PLAN_SCALE
	var rad_sq := rad * rad
	for s in [-1, 1]:
		for i in 5:
			var b := _get_bay_geom(i)
			var q: int = b["q"]
			var front: int = int(s) * q
			var corner := _bay_room_point(s, i, -float(front) * (5.0 - BALCONY_CUT * 0.5), -6.0 + BALCONY_CUT * 0.5)
			var yaw_delta := -float(s) * float(b["angle"]) - (PI if i == 4 else 0.0)
			var ang := -float(s) * PI * 0.5 - yaw_delta + float(front) * PI * 0.25
			var c := cos(ang)
			var sn := sin(ang)
			var dx := x - corner.x
			var dz := z - corner.y
			if dx * dx + dz * dz < rad_sq and dx * sn + dz * c < -0.012:
				return i
	return -1


static func find_teaching_room_at(wx: float, wz: float) -> int:
	var v_world := 38.0 - absf(wx)
	var t := wz - 3.0
	for i in 5:
		var b := _get_bay_geom(i)
		var q: int = b["q"]
		var start: float = b["start"]
		var end_val: float = b["end"]
		var base: float = b["base"]
		var cos_a: float = b["cos_a"]
		var sin_a: float = b["sin_a"]
		var dt := (t - start) if q > 0 else (end_val + start - t)
		var dv := (v_world - base) * float(q) - 1.04
		var u := (cos_a * dt - sin_a * dv) / PLAN_SCALE - 5.0
		var v := (sin_a * dt + cos_a * dv) / PLAN_SCALE + 2.27
		if absf(u) < 5.02 and v >= -6.04 and v <= 2.3:
			return i
	return -1


func load_from_dict(doc: Dictionary) -> bool:
	views.clear()
	var jvs: Variant = doc.get("views", [])
	if jvs is Array:
		for jv in jvs:
			if jv is Dictionary:
				views.append({
					"name": str(jv.get("name", "")),
					"ref": str(jv.get("ref", "")),
					"pos": Vector3(float(jv.get("x", 0.0)), float(jv.get("y", 1.7)), float(jv.get("z", 0.0))),
					"yaw": float(jv.get("yaw", 0.0)),
					"pitch": float(jv.get("pitch", 0.012)),
					"lens": float(jv.get("lens", 1.0)),
					"weather": int(jv.get("weather", 0)),
					"flag": int(jv.get("flag", -1)),
				})

	sites.clear()
	var jss: Variant = doc.get("sites", [])
	if jss is Array:
		for js in jss:
			if js is Dictionary:
				var sx := float(js.get("x", 0.0))
				var sz := float(js.get("z", 0.0))
				sites.append({
					"name": str(js.get("name", "")),
					"ref": str(js.get("ref", "")),
					"xz": Vector2(sx, sz),
					"map_xz": Vector2(float(js.get("u", sx)), float(js.get("v", sz))),
					"yaw": float(js.get("yaw", 0.0)),
					"floor": int(js.get("fl", 1)),
				})

	rooms.clear()
	var jrs: Variant = doc.get("rooms", [])
	if jrs is Array:
		for jr in jrs:
			if jr is Dictionary:
				var labels := PackedStringArray(["", "", "", "", ""])
				var cls: Variant = jr.get("classes", [])
				if cls is Array:
					for k in mini(5, (cls as Array).size()):
						if cls[k] is String:
							labels[k] = cls[k]
				rooms.append({
					"entry_xz": Vector2(float(jr.get("x", 0.0)), float(jr.get("z", 0.0))),
					"center_xz": Vector2(float(jr.get("cx", 0.0)), float(jr.get("cz", 0.0))),
					"yaw": float(jr.get("yaw", 0.0)),
					"side": int(jr.get("s", 1)),
					"bay_index": int(jr.get("i", 0)),
					"class_labels": labels,
				})

	print("[SceneData] loaded: %d viewpoints, %d sites, %d rooms" % [views.size(), sites.size(), rooms.size()])
	return true


func find_room(side: int, bay_index: int) -> Dictionary:
	for r in rooms:
		if int(r["side"]) == side and int(r["bay_index"]) == bay_index:
			return r
	return {}


func _describe_west_place(x: float, z: float, y: float) -> Variant:
	if x > -60.0 or z < 1.0 or z > 85.0:
		return null
	if x >= -113.15 and x <= -74.88 and z >= 1.85 and z <= 28.06:
		return {"name": "图书馆 · 入馆大厅" if (x > -89.4 and z > 18.0) else "图书馆 · 阅览室", "site_index": 6}
	if x >= -74.0 and x <= -67.5 and z >= 28.8 and z <= 37.8:
		return {"name": "图书馆 · 大台阶", "site_index": -1}
	if x >= -113.15 and x <= -74.0 and z > 28.0 and z < 39.0:
		return {"name": "图书馆 · 门前平台", "site_index": -1}
	if x < -104.0 and x >= -111.3 and z > 40.0 and z < 48.3:
		return {"name": "聚菁园 · 咖啡屋", "site_index": 25}
	if x >= -104.0 and x <= -84.0 and z >= 39.0 and z <= 62.0 and x + z <= -27.0:
		return {"name": "聚菁园", "site_index": 25}
	if y > 1.98 and x <= -74.0 and x >= -124.0 and z >= 39.0 and z <= 79.0:
		var level := int(round((y - WEST_PLAZA_Y) / 3.8)) + 1
		var is_room := x >= -120.8 and x <= -102.8 and z >= 65.75 and level >= 4
		if is_room:
			if level == 4:
				return {"name": "德政楼 · 408 会面室", "site_index": 24}
			elif level == 5:
				return {"name": "德政楼 · 513 会议室", "site_index": 24}
			else:
				return {"name": "德政楼 · 605 会议室", "site_index": 24}
		elif z < 55.0:
			return {"name": "德政楼 · 北门厅", "site_index": 24}
		elif x < -101.0:
			return {"name": "德政楼 · %dF 西翼" % level, "site_index": 24}
		else:
			return {"name": "德政楼 · 大厅", "site_index": 24}
	if x < -60.0 and z < 39.0:
		return {"name": "图书馆旁", "site_index": -1}
	return null


func _describe_dining_area(x: float, z: float) -> String:
	var u := z - DINING_Z
	var v := DINING_X - x
	if u >= -31.1 and u <= 21.1 and v >= -13.5 and v < 13.5:
		if u > 5.5 and v < 8.5:
			return "右侧餐室"
		if u > 5.5:
			return "露天餐区出口"
		if u < -4.0:
			return "售餐区"
		return "一楼过厅"
	if u >= 21.0 and u < 31.0 and v > -12.0 and v < 14.0:
		return "宿舍旁露天餐区"
	if v >= 13.5 and v <= 41.5 and u >= -31.1 and u <= 4.5:
		if v >= 32.0:
			if u < -23.0:
				return "小餐厅"
			if u < -6.9 and u >= -16.1:
				return "小卖部"
			return "露天餐区"
		if u < -26.35:
			return "回收走廊"
		if u < -6.3:
			return "大餐厅"
		if u < -2.0 and v > 19.0:
			return "洗手台"
		return "门前"
	if v > 41.5 and v < 49.0 and absf(u + 11.5) < 5.0:
		return "小卖部门前"
	return ""


func describe_place(pos: Vector3) -> Dictionary:
	var x := pos.x
	var y := pos.y
	var z := pos.z
	var a := absf(x)

	var west: Variant = _describe_west_place(x, z, y)
	if west != null:
		return west

	if y > 3.9:
		var balc_bay := _find_balcony_at(x, z)
		if balc_bay >= 0:
			var fl := 1 + int(round(y / 4.05))
			return {
				"name": "%s %d · 小阳台" % ["东" if x > 0.0 else "西", fl * 100 + balc_bay + 1],
				"site_index": 4 if x > 0.0 else 3,
			}

	var level := int(round(y / 4.05)) + 1
	if z >= 39.75 and z < 49.5 and a < 32.0 and (level == 5 or level == 2):
		if a >= 12.0:
			return {
				"name": "进德楼 · %dF %s教师办公室" % [level, "东" if x > 0.0 else "西"],
				"site_index": 22,
			}
		if level == 2:
			return {
				"name": "进德楼 · 2F 数学建模室%s" % ("Ⅰ" if x < 0.0 else "Ⅱ"),
				"site_index": 26,
			}
		return {
			"name": "进德楼 · 5F %s实验室" % ("力学" if x < 0.0 else "电学"),
			"site_index": 21,
		}
	if x >= 94.55 and x < 101.0 and absf(z - 30.0) < 7.0:
		return {"name": "奥翔楼 · 西门", "site_index": 23}
	if x >= 61.0 and x < 94.55 and z >= 17.0 and z < 49.0:
		return {"name": "奥翔楼 · 花坛边" if (x > 90.0 and absf(z - 25.0) < 2.0) else "奥翔楼 · 校友园", "site_index": -1}
	if x >= 101.0 and x <= 176.0 and z >= 23.0 and z <= 37.4:
		var label := "大堂"
		if level == 1 and x < 105.7:
			label = "门厅"
		elif z < 33.0 and x > 125.25:
			label = "讲学厅" if level == 3 else ("iStudy" if level == 1 else "国际部课室")
		elif z < 33.0 and x < 112.55:
			label = "国际部课室" if level == 2 else "国际部办公室"
		elif z < 28.0:
			label = "楼梯"
		return {"name": "奥翔楼 · %dF %s" % [level, label], "site_index": 23}

	var u_gym := 0.942755 * (x + 84.0) + 0.333487 * (z + 42.0)
	var v_gym := -0.333487 * (x + 84.0) + 0.942755 * (z + 42.0)
	if u_gym >= 14.8 and u_gym <= 18.3 and v_gym >= -19.52 and v_gym <= 4.0 and y > 0.08 and y < 12.15:
		return {"name": "体育馆 · 大楼梯", "site_index": -1}
	if y < 1.0 and u_gym >= -16.0 and u_gym <= 18.65 and absf(v_gym) < 21.0:
		return {"name": "体育馆 · 一楼门厅" if u_gym > 13.0 else "体育馆 · 首层球场", "site_index": 17}
	if y > 3.91 and y < 4.35 and z < -34.0 and z > -42.4 and a >= 25.28 and a < 49.55:
		return {"name": "格物楼 · 二层连廊", "site_index": 5}
	if a >= 28.5 and a <= 49.5 and z >= -61.0 and z <= -41.0:
		return {"name": "格物楼 · 东阶梯教室" if x > 0.0 else "格物楼 · 西阶梯教室", "site_index": 20 if x > 0.0 else 18}
	if y > 3.7 and z >= -44.97 and z <= -42.1 and a < 28.1:
		return {"name": "格物楼 · %dF 外廊" % level, "site_index": 5}
	if y > 10.0 and absf(x + 84.0) < 31.0 and absf(z + 42.0) < 40.0:
		return {"name": "体育馆 · 四楼礼堂", "site_index": 12}
	if z <= -22.0 and z >= -34.0 and a > 25.4 and a < 43.03 and not (y < 0.15 and a < 32.4 and z < -31.0):
		var part := "楼梯" if a > 36.58 else ("卫生间" if a < 32.4 else "走廊")
		return {"name": "%s%s · %dF" % ["东北" if x > 0.0 else "西北", part, level], "site_index": -1}
	if z >= STEP_Z and z <= 42.57 and a >= 26.41 and a <= 43.54:
		if a > 36.58 and a < 42.23 and z > 36.61 and y > 3.6:
			return {"name": "%s小办公室 · %dF" % ["东南" if x > 0.0 else "西南", level], "site_index": 14 if x > 0.0 else 15}
		var part := "楼梯" if (a > 36.58 and z >= 31.43 and z < 36.64) else ("电梯" if (a < 30.56 and absf(z - 32.8) < 2.27) else "连接厅")
		return {"name": "%s%s · %dF" % ["东南" if x > 0.0 else "西南", part, level], "site_index": 9 if x > 0.0 else 10}
	if y > 3.8 and z >= 23.53 and z < STEP_Z and a >= 24.62 and a < 36.7 and find_teaching_room_at(x, z) < 0:
		return {"name": "%s花坛前厅 · %dF" % ["东南" if x > 0.0 else "西南", level], "site_index": -1}
	if y > 3.95 and z >= 37.3 and z < 40.0 and a < 26.42:
		return {"name": "进德楼 · %dF 连廊" % level, "site_index": 2}
	if y > 3.9 and a >= 18.5 and a < 49.8 and z > -22.06 and z < 28.06:
		var room_bay := find_teaching_room_at(x, z)
		if room_bay >= 0 or a > 26.0 or z > 7.34:
			var prefix := "致知楼 · " if x > 0.0 else "修业楼 · "
			if room_bay >= 0:
				var cls_label := ""
				if level >= 2 and level <= 6:
					var r := find_room(1 if x > 0.0 else -1, room_bay)
					if not r.is_empty():
						var labels: PackedStringArray = r["class_labels"]
						cls_label = labels[level - 2]
				var base_name := "%s%s %d" % [prefix, "东" if x > 0.0 else "西", 100 * level + room_bay + 1]
				return {
					"name": base_name if cls_label.is_empty() else (base_name + " " + cls_label),
					"site_index": 4 if x > 0.0 else 3,
				}
			return {
				"name": "%s%dF %s" % [prefix, level, "教室短廊" if (a > 35.72 or a < 32.54) else "公共走廊"],
				"site_index": -1,
			}
	if y < 1.0 and a >= 6.78 and a < 32.0 and z > 37.25 and z < 40.73:
		return {"name": "进德楼 · 首层北走廊", "site_index": 2}
	if y < 3.91 and a > 36.6 and a < 43.0 and z > -22.0 and z < -19.87:
		return {"name": "%s · 首层斜梯" % ("东北" if x > 0.0 else "西北"), "site_index": -1}
	if a >= 31.0 and a < 45.0 and z > -22.0 and z < 28.0:
		return {"name": "%s · 架空层" % ("致知楼" if x > 0.0 else "修业楼"), "site_index": -1}
	if x >= 62.85 and x <= 81.1 and z >= -97.1 and z <= -71.9:
		return {"name": "气排球场", "site_index": -1}
	if z < -60.0 and x < 82.0:
		return {"name": "田径运动场", "site_index": 7}
	if z > 92.0 and x < -32.0 and z < 115.0:
		return {"name": "室外球场", "site_index": 8}
	if x < -49.0 and x > -74.0 and z < -17.0 and z > -48.0:
		return {"name": "体育馆 · 入口广场", "site_index": -1}
	if x < -55.0 and z < 0.0:
		return {"name": "体育馆旁", "site_index": -1}
	if x < -67.0 and z >= 35.0:
		return {"name": "德政楼旁", "site_index": -1}
	var hall := _describe_dining_area(x, z)
	if not hall.is_empty():
		return {"name": "师生食堂 · " + hall, "site_index": 13}
	if x > 90.0 and z < -47.0:
		return {"name": "北区" if z < -99.0 else "师生食堂", "site_index": -1}
	if x >= 98.0 and x <= 182.0:
		var north := z < -17.5
		var v := (z + 33.0) if north else (-2.0 - z)
		var u := absf(x - 140.0)
		if v > -5.87 and v < 6.84:
			var j := int(round((y - 0.069) / 3.3)) + 1
			var is_room := u > 2.245 and u < 38.165 and v < 4.55
			var area := "走廊"
			if is_room:
				area = "阳台" if v < -3.16 else ("宿舍样间" if (j == 1 and north and absf(x - 108.57) < 2.22) else "宿舍")
			elif u < 2.245 and v < 4.55:
				area = "楼梯"
			return {
				"name": "自华园 · %s%dF · %s" % ["北楼" if north else "南楼", j, area],
				"site_index": 19 if is_room else 11,
			}
	if x > 90.0 and z < 40.0:
		return {"name": "自华园", "site_index": 11}
	if x > 82.0 and z >= 40.0:
		return {"name": "游泳馆旁", "site_index": -1}
	if a < 28.1 and z < -44.91 and z > -58.65:
		var lab := a > 10.54
		var stairs := (z < -55.2 and a > 1.65) or (z < -50.18 and a > 6.36 and a < 9.4)
		if lab:
			var subj := "生物实验室" if level == 5 else "化学实验室"
			return {
				"name": "格物楼 · %dF %s%s%s" % [level, "东" if x > 0.0 else "西", "一" if a < 19.24 else "二", subj],
				"site_index": 16 if level != 5 else 5,
			}
		return {"name": "格物楼 · %dF %s" % [level, "折梯" if stairs else "中厅"], "site_index": 5}
	if z < -31.0 and a < 53.0:
		return {"name": "格物楼前", "site_index": -1}
	if a < 32.0 and z > 37.25 and z < 51.0:
		return {"name": "进德楼 · 首层穿堂", "site_index": 2}
	if a < 25.0 and z > 91.0:
		return {"name": "石牌校区正门", "site_index": 1}
	if a < 42.0 and z > 51.0:
		return {"name": "进德广场", "site_index": -1}
	if a < 26.0 and z > -32.0 and z <= 37.25:
		return {"name": "状元桥" if (a < 2.0 and absf(z) < 12.0) else "聚清园", "site_index": 0}
	return {"name": "东校道" if x > 0.0 else "西校道", "site_index": -1}
