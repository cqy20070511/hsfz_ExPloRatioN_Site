class_name GeneralsEngine
extends RefCounted

enum TileType {
	EMPTY,
	MOUNTAIN,
	CITY,
	GENERAL,
}

enum ResultState {
	PLAYING,
	VICTORY,
	DEFEAT,
}

const DEFAULT_GRID_W: int = 24
const DEFAULT_GRID_H: int = 24
const DEFAULT_AI_COUNT: int = 5
const MAX_QUEUE_LEN: int = 64
const DIRS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(1, 0),
	Vector2i(0, 1),
	Vector2i(-1, 0),
]

const FACTION_COLORS: Array[Color] = [
	Color(0.17, 0.43, 0.91), # 0: #2b6ee8 Royal Blue (Player)
	Color(0.88, 0.19, 0.19), # 1: #e03131 Crimson Red
	Color(0.17, 0.60, 0.26), # 2: #2b9a43 Emerald
	Color(0.49, 0.23, 0.93), # 3: #7c3aed Purple
	Color(0.91, 0.42, 0.10), # 4: #e86c1a Orange
	Color(0.05, 0.59, 0.62), # 5: #0e969e Teal
	Color(0.84, 0.20, 0.52), # 6: #d63384 Rose
	Color(0.79, 0.60, 0.08), # 7: #c99a14 Gold
]

const FACTION_NAMES: Array[String] = [
	"玩家 (你)",
	"人机 · 红",
	"人机 · 绿",
	"人机 · 紫",
	"人机 · 橙",
	"人机 · 青",
	"人机 · 粉",
	"人机 · 黄",
]

var grid_w: int = DEFAULT_GRID_W
var grid_h: int = DEFAULT_GRID_H
var tile_count: int = DEFAULT_GRID_W * DEFAULT_GRID_H

var tile_type := PackedByteArray()
var owner := PackedInt32Array()
var army := PackedInt32Array()
var player_visible := PackedByteArray()

var faction_count: int = 1 + DEFAULT_AI_COUNT
var alive: Array[bool] = []
var general_idx := PackedInt32Array()
var queues: Array = [] # Array of Array[Dictionary] ({"from": int, "to": int, "half": bool})
var faction_army := PackedInt32Array()
var faction_land := PackedInt32Array()
var last_from_idx := PackedInt32Array()
var last_to_idx := PackedInt32Array()

var half_turn: int = 0
var result_state: int = ResultState.PLAYING
var spectating: bool = false
var spectate_finished: bool = false
var winner_id: int = -1

var _rng := RandomNumberGenerator.new()


func new_game(w: int = DEFAULT_GRID_W, h: int = DEFAULT_GRID_H, ai_count: int = DEFAULT_AI_COUNT, seed_val: int = -1) -> void:
	grid_w = maxi(10, w)
	grid_h = maxi(10, h)
	tile_count = grid_w * grid_h
	var clamped_ai := clampi(ai_count, 1, FACTION_COLORS.size() - 1)
	faction_count = 1 + clamped_ai

	if seed_val < 0:
		_rng.randomize()
	else:
		_rng.seed = seed_val

	half_turn = 0
	result_state = ResultState.PLAYING
	spectating = false
	spectate_finished = false
	winner_id = -1

	alive.clear()
	queues.clear()
	general_idx.resize(faction_count)
	faction_army.resize(faction_count)
	faction_land.resize(faction_count)
	last_from_idx.resize(faction_count)
	last_to_idx.resize(faction_count)
	for p in faction_count:
		alive.append(true)
		general_idx[p] = -1
		var q: Array[Dictionary] = []
		queues.append(q)
		faction_army[p] = 0
		faction_land[p] = 0
		last_from_idx[p] = -1
		last_to_idx[p] = -1

	var target_mountains := int(roundf(float(tile_count) * 0.18))
	var target_cities := maxi(8, int(float(tile_count) * 0.025))
	var generated := false

	for attempt in 40:
		tile_type.resize(tile_count)
		tile_type.fill(TileType.EMPTY)
		owner.resize(tile_count)
		owner.fill(-1)
		army.resize(tile_count)
		army.fill(0)

		# 1. Organic mountains (~70% random seeds, ~30% ridge extensions)
		var mountain_list: Array[int] = []
		var m_tries := 0
		while mountain_list.size() < target_mountains and m_tries < target_mountains * 8:
			m_tries += 1
			var cand := -1
			if not mountain_list.is_empty() and _rng.randf() < 0.30:
				var base_idx: int = mountain_list[_rng.randi_range(0, mountain_list.size() - 1)]
				var bx := base_idx % grid_w
				var by := int(base_idx / grid_w)
				var d: Vector2i = DIRS[_rng.randi_range(0, 3)]
				var nx := bx + d.x
				var ny := by + d.y
				if nx >= 0 and nx < grid_w and ny >= 0 and ny < grid_h:
					cand = ny * grid_w + nx
			else:
				cand = _rng.randi_range(0, tile_count - 1)
			if cand >= 0 and tile_type[cand] == TileType.EMPTY:
				tile_type[cand] = TileType.MOUNTAIN
				mountain_list.append(cand)

		# 2. Generals with pairwise Manhattan spacing
		var min_dist := 8 if attempt <= 15 else 6
		var gens_ok := true
		for p in faction_count:
			var placed := false
			for _t in 300:
				var idx := _rng.randi_range(0, tile_count - 1)
				if tile_type[idx] != TileType.EMPTY:
					continue
				var ok := true
				for prev_p in p:
					if _manhattan(idx, general_idx[prev_p]) < min_dist:
						ok = false
						break
				if ok:
					general_idx[p] = idx
					tile_type[idx] = TileType.GENERAL
					owner[idx] = p
					army[idx] = 1
					placed = true
					break
			if not placed:
				gens_ok = false
				break
		if not gens_ok:
			continue

		# 3. Neutral cities (kept >= 2 Manhattan distance from every general)
		var cities_placed := 0
		var c_tries := 0
		while cities_placed < target_cities and c_tries < target_cities * 30:
			c_tries += 1
			var idx := _rng.randi_range(0, tile_count - 1)
			if tile_type[idx] != TileType.EMPTY:
				continue
			var too_close := false
			for p in faction_count:
				if _manhattan(idx, general_idx[p]) < 2:
					too_close = true
					break
			if too_close:
				continue
			tile_type[idx] = TileType.CITY
			owner[idx] = -1
			army[idx] = _rng.randi_range(40, 50)
			cities_placed += 1

		# 4. Connectivity BFS from player's general
		var reachable := PackedByteArray()
		reachable.resize(tile_count)
		reachable.fill(0)
		var bfs: Array[int] = [general_idx[0]]
		reachable[general_idx[0]] = 1
		var head := 0
		while head < bfs.size():
			var cur: int = bfs[head]
			head += 1
			var cx := cur % grid_w
			var cy := int(cur / grid_w)
			for d in DIRS:
				var nx := cx + d.x
				var ny := cy + d.y
				if nx < 0 or nx >= grid_w or ny < 0 or ny >= grid_h:
					continue
				var nxt := ny * grid_w + nx
				if reachable[nxt] == 0 and tile_type[nxt] != TileType.MOUNTAIN:
					reachable[nxt] = 1
					bfs.append(nxt)

		var all_gens := true
		for p in faction_count:
			if reachable[general_idx[p]] == 0:
				all_gens = false
				break
		if not all_gens:
			continue

		var passable_total := 0
		for i in tile_count:
			if tile_type[i] != TileType.MOUNTAIN:
				passable_total += 1
		if passable_total <= 0 or float(bfs.size()) / float(passable_total) < 0.88:
			continue

		# Convert unreachable pocket tiles into mountains so no isolated islands exist
		for i in tile_count:
			if reachable[i] == 0 and tile_type[i] != TileType.MOUNTAIN:
				tile_type[i] = TileType.MOUNTAIN
				owner[i] = -1
				army[i] = 0

		generated = true
		break

	if not generated:
		# Guaranteed fallback: open grid with spaced generals and neutral cities
		tile_type.resize(tile_count)
		tile_type.fill(TileType.EMPTY)
		owner.resize(tile_count)
		owner.fill(-1)
		army.resize(tile_count)
		army.fill(0)
		for p in faction_count:
			var gx := 3 + (p % 3) * maxi(4, int((grid_w - 6) / 2))
			var gy := 4 + int(p / 3) * maxi(5, grid_h - 9)
			gx = clampi(gx, 1, grid_w - 2)
			gy = clampi(gy, 1, grid_h - 2)
			var idx := gy * grid_w + gx
			general_idx[p] = idx
			tile_type[idx] = TileType.GENERAL
			owner[idx] = p
			army[idx] = 1
		for _c in target_cities:
			var idx := _rng.randi_range(0, tile_count - 1)
			if tile_type[idx] == TileType.EMPTY:
				tile_type[idx] = TileType.CITY
				owner[idx] = -1
				army[idx] = _rng.randi_range(40, 50)

	_recompute_stats()
	player_visible = compute_visibility(0)


func is_valid_idx(idx: int) -> bool:
	return idx >= 0 and idx < tile_count


func is_adjacent(a: int, b: int) -> bool:
	if not is_valid_idx(a) or not is_valid_idx(b):
		return false
	return _manhattan(a, b) == 1


func neighbor_in_dir(idx: int, dir: Vector2i) -> int:
	if not is_valid_idx(idx):
		return -1
	var nx := (idx % grid_w) + dir.x
	var ny := int(idx / grid_w) + dir.y
	if nx < 0 or nx >= grid_w or ny < 0 or ny >= grid_h:
		return -1
	return ny * grid_w + nx


func enqueue_move(faction_id: int, from_idx: int, to_idx: int, half: bool = false) -> bool:
	if faction_id < 0 or faction_id >= faction_count or not alive[faction_id]:
		return false
	if not is_adjacent(from_idx, to_idx):
		return false
	if tile_type[to_idx] == TileType.MOUNTAIN:
		return false
	var q: Array[Dictionary] = queues[faction_id]
	if q.size() >= MAX_QUEUE_LEN:
		return false
	q.append({"from": from_idx, "to": to_idx, "half": half})
	return true


func pop_last_move(faction_id: int) -> Dictionary:
	if faction_id < 0 or faction_id >= faction_count:
		return {}
	var q: Array[Dictionary] = queues[faction_id]
	if q.is_empty():
		return {}
	var popped: Variant = q.pop_back()
	if popped is Dictionary:
		return popped as Dictionary
	return {}


func clear_queue(faction_id: int) -> void:
	if faction_id < 0 or faction_id >= faction_count:
		return
	var q: Array[Dictionary] = queues[faction_id]
	q.clear()


func is_tile_visible_to_viewer(idx: int) -> bool:
	if not is_valid_idx(idx):
		return false
	if spectating or result_state != ResultState.PLAYING:
		return true
	return player_visible[idx] != 0


func enable_spectate() -> void:
	spectating = true
	var alive_cnt := 0
	for p in faction_count:
		if alive[p]:
			alive_cnt += 1
	spectate_finished = (alive_cnt <= 1)


func step_tick(infer: GeneralsInference = null) -> void:
	if result_state == ResultState.VICTORY:
		return
	if result_state == ResultState.DEFEAT and not spectating:
		return
	if spectate_finished:
		return

	half_turn += 1

	# Economy growth: cities & generals every 2 half-turns (1s); all owned tiles every 50 half-turns (25s)
	var city_tick := (half_turn % 2 == 0)
	var land_tick := (half_turn % 50 == 0)
	if city_tick or land_tick:
		for i in tile_count:
			if owner[i] >= 0:
				var tt := tile_type[i]
				if land_tick:
					army[i] += 1
				if city_tick and (tt == TileType.GENERAL or tt == TileType.CITY):
					army[i] += 1

	# AI planning (fair Fog of War): batched Vulkan FP16 NN inference with silent heuristic fallback
	var nn_ready := infer != null and infer.loaded and grid_w == 24 and grid_h == 24
	if nn_ready:
		var ai_ids: Array[int] = []
		var masks: Array = []
		for p in range(1, faction_count):
			if alive[p]:
				var q: Array[Dictionary] = queues[p]
				if q.is_empty():
					ai_ids.append(p)
		if not ai_ids.is_empty():
			var b := ai_ids.size()
			var obs_batch := PackedFloat32Array()
			obs_batch.resize(b * 16 * 576)
			obs_batch.fill(0.0)
			for bi in range(b):
				var pid := ai_ids[bi]
				var enc := encode_obs_and_mask(pid)
				var obs_p: PackedFloat32Array = enc["obs"]
				var off := bi * 16 * 576
				for i in range(16 * 576):
					obs_batch[off + i] = obs_p[i]
				masks.append(enc["mask"])
			var logits_batch := infer.evaluate_batch(obs_batch, b)
			if logits_batch.size() == b * 4609:
				for bi in range(b):
					var pid := ai_ids[bi]
					var mask_p: PackedByteArray = masks[bi]
					var act := _sample_masked_action(logits_batch, bi * 4609, mask_p, 0.25)
					if act >= 0 and act < 4608:
						var ch := int(act / 576)
						var src := act % 576
						var d := ch >> 1
						var half := (ch & 1) == 1
						var dst := neighbor_in_dir(src, DIRS[d])
						if dst >= 0:
							enqueue_move(pid, src, dst, half)
			else:
				for pid in ai_ids:
					_decide_ai_move(pid)
	else:
		for p in range(1, faction_count):
			if alive[p]:
				var q: Array[Dictionary] = queues[p]
				if q.is_empty():
					_decide_ai_move(p)

	# Randomized faction execution order for fairness
	var order: Array[int] = []
	for p in faction_count:
		order.append(p)
	for i in range(order.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: int = order[i]
		order[i] = order[j]
		order[j] = tmp

	for p in order:
		if not alive[p]:
			continue
		var q: Array[Dictionary] = queues[p]
		while not q.is_empty():
			var mv: Dictionary = q.pop_front()
			var from_idx := int(mv["from"])
			var to_idx := int(mv["to"])
			var half := bool(mv["half"])
			if not is_adjacent(from_idx, to_idx):
				continue
			if owner[from_idx] != p or army[from_idx] <= 1:
				continue
			if tile_type[to_idx] == TileType.MOUNTAIN:
				continue

			var send := int(army[from_idx] / 2) if half else (army[from_idx] - 1)
			if send <= 0:
				continue
			army[from_idx] -= send
			last_from_idx[p] = from_idx
			last_to_idx[p] = to_idx

			if owner[to_idx] == p:
				army[to_idx] += send
			elif send > army[to_idx]:
				var prev_owner := owner[to_idx]
				var was_gen := (tile_type[to_idx] == TileType.GENERAL)
				owner[to_idx] = p
				army[to_idx] = send - army[to_idx]
				if was_gen and prev_owner >= 0 and prev_owner != p:
					_eliminate_faction(prev_owner, p, to_idx)
			else:
				army[to_idx] -= send
			break

	_recompute_stats()
	player_visible = compute_visibility(0)

	var alive_count := 0
	var last_alive := -1
	for p in faction_count:
		if alive[p]:
			alive_count += 1
			last_alive = p

	if alive_count <= 1:
		winner_id = last_alive
		if alive[0]:
			result_state = ResultState.VICTORY
		else:
			result_state = ResultState.DEFEAT
			if spectating:
				spectate_finished = true
	elif not alive[0]:
		result_state = ResultState.DEFEAT


func encode_obs_and_mask(faction_id: int) -> Dictionary:
	var vis := compute_visibility(faction_id)
	var obs := PackedFloat32Array()
	obs.resize(16 * 576)
	obs.fill(0.0)
	var mask := PackedByteArray()
	mask.resize(4609)
	mask.fill(0)
	mask[4608] = 1

	var p_alive := faction_id >= 0 and faction_id < faction_count and alive[faction_id]
	var alive_cnt := 0
	var alive_army_sum := 0.0
	for p in range(faction_count):
		if alive[p]:
			alive_cnt += 1
			alive_army_sum += float(maxi(0, faction_army[p]))
	var mean_army := alive_army_sum / maxf(1.0, float(alive_cnt))
	var my_army := float(maxi(0, faction_army[faction_id])) if p_alive else 0.0
	var turn_prog := float(half_turn % 50) * (1.0 / 50.0)
	var rel_army := clampf((log(1.0 + my_army) - log(1.0 + mean_army)) * 0.5, -2.0, 2.0)

	var inv6 := 1.0 / 6.0
	for i in range(576):
		var ow := owner[i]
		var tt := tile_type[i]
		var is_vis := vis[i] != 0
		var is_own := p_alive and ow == faction_id
		var is_mtn := tt == TileType.MOUNTAIN
		var is_city := tt == TileType.CITY
		var is_gen := tt == TileType.GENERAL
		var is_neutral := ow < 0
		var is_enemy := ow >= 0 and ow != faction_id
		var log_ar := log(1.0 + float(maxi(0, army[i]))) * inv6

		if is_own:
			obs[i] = 1.0
			obs[576 + i] = log_ar
			if is_gen:
				obs[8 * 576 + i] = 1.0
			if is_city:
				obs[10 * 576 + i] = 1.0
		if is_vis and is_enemy:
			obs[2 * 576 + i] = 1.0
			obs[3 * 576 + i] = log_ar
			if is_gen:
				obs[9 * 576 + i] = 1.0
			if is_city:
				obs[11 * 576 + i] = 1.0
		if is_vis and is_neutral and is_city:
			obs[4 * 576 + i] = 1.0
			obs[5 * 576 + i] = log_ar
		if is_mtn or ((not is_vis) and is_neutral and is_city):
			obs[6 * 576 + i] = 1.0
		if not is_vis:
			obs[7 * 576 + i] = 1.0

		obs[14 * 576 + i] = turn_prog
		obs[15 * 576 + i] = rel_army

		if is_own and army[i] > 1:
			for d in range(4):
				var nb := neighbor_in_dir(i, DIRS[d])
				if nb >= 0 and tile_type[nb] != TileType.MOUNTAIN:
					mask[(d * 2) * 576 + i] = 1
					mask[(d * 2 + 1) * 576 + i] = 1

	var lf := last_from_idx[faction_id]
	if lf >= 0 and lf < 576:
		obs[12 * 576 + lf] = 1.0
	var lt := last_to_idx[faction_id]
	if lt >= 0 and lt < 576:
		obs[13 * 576 + lt] = 1.0

	return {"obs": obs, "mask": mask}


func _sample_masked_action(logits: PackedFloat32Array, off: int, mask: PackedByteArray, temperature: float) -> int:
	var inv_t := 1.0 / maxf(temperature, 1e-4)
	var max_l := -1.0e20
	for i in range(4609):
		if mask[i] != 0:
			var v := logits[off + i] * inv_t
			if v > max_l:
				max_l = v
	var sum_w := 0.0
	for i in range(4609):
		if mask[i] != 0:
			var v := logits[off + i] * inv_t - max_l
			if v > -30.0:
				sum_w += exp(v)
	if sum_w <= 0.0:
		return 4608
	var target := _rng.randf() * sum_w
	var acc := 0.0
	var fallback := 4608
	for i in range(4609):
		if mask[i] != 0:
			fallback = i
			var v := logits[off + i] * inv_t - max_l
			if v > -30.0:
				acc += exp(v)
				if acc >= target:
					return i
	return fallback


func compute_visibility(faction_id: int) -> PackedByteArray:
	var vis := PackedByteArray()
	vis.resize(tile_count)
	vis.fill(0)
	if faction_id < 0 or faction_id >= faction_count or not alive[faction_id]:
		return vis
	for i in tile_count:
		if owner[i] != faction_id:
			continue
		var x := i % grid_w
		var y := int(i / grid_w)
		var y0 := maxi(0, y - 1)
		var y1 := mini(grid_h - 1, y + 1)
		var x0 := maxi(0, x - 1)
		var x1 := mini(grid_w - 1, x + 1)
		for ny in range(y0, y1 + 1):
			var row_off := ny * grid_w
			for nx in range(x0, x1 + 1):
				vis[row_off + nx] = 1
	return vis


func _eliminate_faction(victim: int, killer: int, gen_tile: int) -> void:
	alive[victim] = false
	var vq: Array[Dictionary] = queues[victim]
	vq.clear()
	tile_type[gen_tile] = TileType.CITY
	general_idx[victim] = -1
	for i in tile_count:
		if owner[i] == victim:
			owner[i] = killer
			army[i] = maxi(1, int(ceili(float(army[i]) * 0.5)))


func _recompute_stats() -> void:
	faction_army.fill(0)
	faction_land.fill(0)
	for i in tile_count:
		var o := owner[i]
		if o >= 0 and o < faction_count:
			faction_army[o] += army[i]
			faction_land[o] += 1


func _manhattan(a: int, b: int) -> int:
	var ax := a % grid_w
	var ay := int(a / grid_w)
	var bx := b % grid_w
	var by := int(b / grid_w)
	return absi(ax - bx) + absi(ay - by)


func _decide_ai_move(p: int) -> void:
	var vis := compute_visibility(p)
	var my_gen := general_idx[p]
	if my_gen < 0 or owner[my_gen] != p:
		return

	# Collect owned tiles & locate strongest non-general army and strongest overall
	var strongest_idx := -1
	var strongest_army := 0
	var my_tiles: Array[int] = []
	for i in tile_count:
		if owner[i] == p:
			my_tiles.append(i)
			if army[i] > strongest_army:
				strongest_army = army[i]
				strongest_idx = i

	if strongest_army <= 1:
		return

	# Priority 1: Defense — enemy threat within Manhattan distance <= 3 of our general
	var threat_idx := -1
	var threat_army := 0
	var gen_thresh := maxi(2, int(army[my_gen] * 0.5))
	for i in tile_count:
		if vis[i] == 0:
			continue
		var o := owner[i]
		if o >= 0 and o != p and _manhattan(i, my_gen) <= 3 and army[i] >= gen_thresh:
			if army[i] > threat_army:
				threat_army = army[i]
				threat_idx = i

	if threat_idx >= 0:
		# Direct hit if an adjacent tile can kill the threat
		for d in DIRS:
			var nb := neighbor_in_dir(threat_idx, d)
			if nb >= 0 and owner[nb] == p and army[nb] - 1 > army[threat_idx]:
				enqueue_move(p, nb, threat_idx, false)
				return
		# Otherwise pull strongest tile (>= 3) toward threat or general
		if strongest_idx >= 0 and strongest_army >= 3 and strongest_idx != threat_idx:
			var def_target := threat_idx if strongest_army - 1 > threat_army else my_gen
			if strongest_idx != def_target:
				var def_path := _bfs_path(strongest_idx, def_target, 12)
				if _enqueue_path(p, def_path, 3):
					return

	# Priority 2: Kill / Snipe visible enemy general
	var visible_gens: Array[int] = []
	for i in tile_count:
		if vis[i] != 0 and tile_type[i] == TileType.GENERAL and owner[i] >= 0 and owner[i] != p:
			visible_gens.append(i)
			# Immediate lethal strike
			for d in DIRS:
				var nb := neighbor_in_dir(i, d)
				if nb >= 0 and owner[nb] == p and army[nb] - 1 > army[i]:
					enqueue_move(p, nb, i, false)
					return

	for eg in visible_gens:
		if strongest_idx >= 0:
			var path := _bfs_path(strongest_idx, eg, 8)
			var dist := path.size() - 1
			if dist > 0 and dist <= 8 and strongest_army - 1 > army[eg] + dist + 3:
				if _enqueue_path(p, path, 4):
					return

	# Priority 3: Expand / Capture beatable enemy tile or neutral city
	var best_score := -1.0e9
	var best_from := -1
	var best_to := -1

	for u in my_tiles:
		var au := army[u]
		if au < 2:
			continue
		var ux := u % grid_w
		var uy := int(u / grid_w)
		for d in DIRS:
			var nx := ux + d.x
			var ny := uy + d.y
			if nx < 0 or nx >= grid_w or ny < 0 or ny >= grid_h:
				continue
			var v := ny * grid_w + nx
			if tile_type[v] == TileType.MOUNTAIN:
				continue
			var ov := owner[v]
			if ov == p:
				continue
			var av := army[v]
			var tv := tile_type[v]
			var score := -1.0e9

			if ov >= 0:
				# Enemy tile: only engage when winning
				if au - 1 > av:
					score = 85.0 + float(av) * 1.5 + (45.0 if tv == TileType.CITY else 0.0)
			elif tv == TileType.CITY:
				# Neutral city: wait until turn >= 20 half-turns and clear margin
				if half_turn >= 20 and au - 1 > av + 2:
					score = 130.0 + float(au - av)
			else:
				# Empty neutral land
				score = 55.0 + minf(float(au), 20.0) * 1.2 + _rng.randf_range(0.0, 4.0)

			if score > best_score:
				best_score = score
				best_from = u
				best_to = v

	if best_from >= 0 and best_to >= 0:
		enqueue_move(p, best_from, best_to, false)
		return

	# Priority 4: Gather largest interior army (>= 4) toward nearest frontier owned tile
	var frontier_map := PackedByteArray()
	frontier_map.resize(tile_count)
	frontier_map.fill(0)
	for u in my_tiles:
		var ux := u % grid_w
		var uy := int(u / grid_w)
		for d in DIRS:
			var nx := ux + d.x
			var ny := uy + d.y
			if nx < 0 or nx >= grid_w or ny < 0 or ny >= grid_h:
				continue
			var v := ny * grid_w + nx
			if tile_type[v] != TileType.MOUNTAIN and owner[v] != p:
				frontier_map[u] = 1
				break

	var gather_idx := -1
	var gather_army := 3
	for u in my_tiles:
		if frontier_map[u] == 0 and army[u] > gather_army:
			gather_army = army[u]
			gather_idx = u

	if gather_idx < 0:
		# Fallback: if a large rear general/tile has troops behind stuck neighbors, push toward nearest frontier
		if strongest_army >= 4 and frontier_map[strongest_idx] == 0:
			gather_idx = strongest_idx

	if gather_idx >= 0:
		var fpath := _bfs_to_mask(gather_idx, frontier_map, 20)
		if _enqueue_path(p, fpath, 3):
			return


func _enqueue_path(p: int, path: Array[int], max_steps: int) -> bool:
	if path.size() < 2:
		return false
	var limit := mini(path.size() - 1, max_steps)
	var added := false
	for i in limit:
		if enqueue_move(p, path[i], path[i + 1], false):
			added = true
		else:
			break
	return added


func _bfs_path(start_idx: int, target_idx: int, max_dist: int) -> Array[int]:
	if start_idx == target_idx or not is_valid_idx(start_idx) or not is_valid_idx(target_idx):
		return []
	var prev := PackedInt32Array()
	prev.resize(tile_count)
	prev.fill(-2)
	var dist := PackedInt32Array()
	dist.resize(tile_count)
	dist.fill(-1)

	prev[start_idx] = -1
	dist[start_idx] = 0
	var queue: Array[int] = [start_idx]
	var head := 0
	var found := false

	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		if cur == target_idx:
			found = true
			break
		if dist[cur] >= max_dist:
			continue
		var cx := cur % grid_w
		var cy := int(cur / grid_w)
		for d in DIRS:
			var nx := cx + d.x
			var ny := cy + d.y
			if nx < 0 or nx >= grid_w or ny < 0 or ny >= grid_h:
				continue
			var nxt := ny * grid_w + nx
			if prev[nxt] != -2 or tile_type[nxt] == TileType.MOUNTAIN:
				continue
			prev[nxt] = cur
			dist[nxt] = dist[cur] + 1
			queue.append(nxt)

	if not found:
		return []
	var rev: Array[int] = []
	var node := target_idx
	while node != -1:
		rev.append(node)
		node = prev[node]
	rev.reverse()
	return rev


func _bfs_to_mask(start_idx: int, target_mask: PackedByteArray, max_dist: int) -> Array[int]:
	if not is_valid_idx(start_idx):
		return []
	var prev := PackedInt32Array()
	prev.resize(tile_count)
	prev.fill(-2)
	var dist := PackedInt32Array()
	dist.resize(tile_count)
	dist.fill(-1)

	prev[start_idx] = -1
	dist[start_idx] = 0
	var queue: Array[int] = [start_idx]
	var head := 0
	var found_idx := -1

	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		if cur != start_idx and target_mask[cur] != 0:
			found_idx = cur
			break
		if dist[cur] >= max_dist:
			continue
		var cx := cur % grid_w
		var cy := int(cur / grid_w)
		for d in DIRS:
			var nx := cx + d.x
			var ny := cy + d.y
			if nx < 0 or nx >= grid_w or ny < 0 or ny >= grid_h:
				continue
			var nxt := ny * grid_w + nx
			if prev[nxt] != -2 or tile_type[nxt] == TileType.MOUNTAIN:
				continue
			prev[nxt] = cur
			dist[nxt] = dist[cur] + 1
			queue.append(nxt)

	if found_idx < 0:
		return []
	var rev: Array[int] = []
	var node := found_idx
	while node != -1:
		rev.append(node)
		node = prev[node]
	rev.reverse()
	return rev
