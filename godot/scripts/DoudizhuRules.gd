class_name DoudizhuRules
extends RefCounted

const TYPE_0_PASS: int = 0
const TYPE_1_SINGLE: int = 1
const TYPE_2_PAIR: int = 2
const TYPE_3_TRIPLE: int = 3
const TYPE_4_BOMB: int = 4
const TYPE_5_KING_BOMB: int = 5
const TYPE_6_3_1: int = 6
const TYPE_7_3_2: int = 7
const TYPE_8_SERIAL_SINGLE: int = 8
const TYPE_9_SERIAL_PAIR: int = 9
const TYPE_10_SERIAL_TRIPLE: int = 10
const TYPE_11_SERIAL_3_1: int = 11
const TYPE_12_SERIAL_3_2: int = 12
const TYPE_13_4_2: int = 13
const TYPE_14_4_22: int = 14
const TYPE_15_WRONG: int = 15

const MIN_SINGLE_CARDS: int = 5
const MIN_PAIRS: int = 3
const MIN_TRIPLES: int = 2

const ALL_RANKS: Array[int] = [3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 17, 20, 30]
const DISPLAY_RANKS_DESC: Array[int] = [30, 20, 17, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3]


static func rank_to_label(r: int) -> String:
	match r:
		3: return "3"
		4: return "4"
		5: return "5"
		6: return "6"
		7: return "7"
		8: return "8"
		9: return "9"
		10: return "10"
		11: return "J"
		12: return "Q"
		13: return "K"
		14: return "A"
		17: return "2"
		20: return "小王"
		30: return "大王"
	return "?"


static func rank_to_short(r: int) -> String:
	if r == 20:
		return "小"
	if r == 30:
		return "大"
	return rank_to_label(r)


static func is_bomb_move(sorted_cards: Array[int]) -> bool:
	var n := sorted_cards.size()
	if n == 2 and sorted_cards[0] == 20 and sorted_cards[1] == 30:
		return true
	if n == 4 and sorted_cards[0] == sorted_cards[1] and sorted_cards[1] == sorted_cards[2] and sorted_cards[2] == sorted_cards[3]:
		return true
	return false


static func _is_continuous_seq(seq: Array[int]) -> bool:
	for i in range(seq.size() - 1):
		if seq[i + 1] - seq[i] != 1:
			return false
	return true


static func _count_cards(cards: Array[int]) -> Dictionary:
	var cnt: Dictionary = {}
	for c in cards:
		cnt[c] = int(cnt.get(c, 0)) + 1
	return cnt


static func get_move_type(cards: Array[int]) -> Dictionary:
	var move: Array[int] = cards.duplicate()
	move.sort()
	var sz := move.size()
	if sz == 0:
		return {"type": TYPE_0_PASS, "rank": 0, "len": 0}
	if sz == 1:
		return {"type": TYPE_1_SINGLE, "rank": move[0], "len": 1}
	if sz == 2:
		if move[0] == move[1]:
			return {"type": TYPE_2_PAIR, "rank": move[0], "len": 1}
		if move[0] == 20 and move[1] == 30:
			return {"type": TYPE_5_KING_BOMB, "rank": 30, "len": 1}
		return {"type": TYPE_15_WRONG, "rank": 0, "len": 0}

	var md := _count_cards(move)
	if sz == 3:
		if md.size() == 1:
			return {"type": TYPE_3_TRIPLE, "rank": move[0], "len": 1}
		return {"type": TYPE_15_WRONG, "rank": 0, "len": 0}
	if sz == 4:
		if md.size() == 1:
			return {"type": TYPE_4_BOMB, "rank": move[0], "len": 1}
		if md.size() == 2:
			if (move[0] == move[1] and move[1] == move[2]) or (move[1] == move[2] and move[2] == move[3]):
				return {"type": TYPE_6_3_1, "rank": move[1], "len": 1}
		return {"type": TYPE_15_WRONG, "rank": 0, "len": 0}

	if _is_continuous_seq(move):
		return {"type": TYPE_8_SERIAL_SINGLE, "rank": move[0], "len": sz}

	if sz == 5:
		if md.size() == 2:
			return {"type": TYPE_7_3_2, "rank": move[2], "len": 1}
		return {"type": TYPE_15_WRONG, "rank": 0, "len": 0}

	var freq_cnt: Dictionary = {}
	for k in md.keys():
		var v := int(md[k])
		freq_cnt[v] = int(freq_cnt.get(v, 0)) + 1

	if sz == 6:
		if (md.size() == 2 or md.size() == 3) and int(freq_cnt.get(4, 0)) == 1 and (int(freq_cnt.get(2, 0)) == 1 or int(freq_cnt.get(1, 0)) == 2):
			return {"type": TYPE_13_4_2, "rank": move[2], "len": 1}

	if sz == 8:
		var cond1 := (md.size() == 3 or md.size() == 2) and int(freq_cnt.get(4, 0)) == 1 and int(freq_cnt.get(2, 0)) == 2
		var cond2 := int(freq_cnt.get(4, 0)) == 2
		if cond1 or cond2:
			var max_q := -1
			for k in md.keys():
				if int(md[k]) == 4:
					max_q = maxi(max_q, int(k))
			return {"type": TYPE_14_4_22, "rank": max_q, "len": 1}

	var md_keys: Array[int] = []
	for k in md.keys():
		md_keys.append(int(k))
	md_keys.sort()

	if md.size() == int(freq_cnt.get(2, 0)) and _is_continuous_seq(md_keys):
		return {"type": TYPE_9_SERIAL_PAIR, "rank": md_keys[0], "len": md_keys.size()}

	if md.size() == int(freq_cnt.get(3, 0)) and _is_continuous_seq(md_keys):
		return {"type": TYPE_10_SERIAL_TRIPLE, "rank": md_keys[0], "len": md_keys.size()}

	if int(freq_cnt.get(3, 0)) >= MIN_TRIPLES:
		var serial_3: Array[int] = []
		var singles_c := 0
		var pairs_c := 0
		for k in md.keys():
			var v := int(md[k])
			if v == 3:
				serial_3.append(int(k))
			elif v == 1:
				singles_c += 1
			elif v == 2:
				pairs_c += 1
			else:
				return {"type": TYPE_15_WRONG, "rank": 0, "len": 0}
		serial_3.sort()
		if _is_continuous_seq(serial_3):
			if serial_3.size() == singles_c + pairs_c * 2:
				return {"type": TYPE_11_SERIAL_3_1, "rank": serial_3[0], "len": serial_3.size()}
			if serial_3.size() == pairs_c and md.size() == serial_3.size() * 2:
				return {"type": TYPE_12_SERIAL_3_2, "rank": serial_3[0], "len": serial_3.size()}
		if serial_3.size() == 4:
			var tail: Array[int] = [serial_3[1], serial_3[2], serial_3[3]]
			var head: Array[int] = [serial_3[0], serial_3[1], serial_3[2]]
			if _is_continuous_seq(tail):
				return {"type": TYPE_11_SERIAL_3_1, "rank": serial_3[1], "len": 3}
			if _is_continuous_seq(head):
				return {"type": TYPE_11_SERIAL_3_1, "rank": serial_3[0], "len": 3}

	return {"type": TYPE_15_WRONG, "rank": 0, "len": 0}


static func can_beat(play_cards: Array[int], rival_move: Array[int]) -> bool:
	if play_cards.is_empty():
		return false
	var pt := get_move_type(play_cards)
	var p_type := int(pt["type"])
	if p_type == TYPE_15_WRONG or p_type == TYPE_0_PASS:
		return false
	var rt := get_move_type(rival_move)
	var r_type := int(rt["type"])
	if r_type == TYPE_0_PASS:
		return true
	if r_type == TYPE_5_KING_BOMB:
		return false
	if p_type == TYPE_5_KING_BOMB:
		return true
	if p_type == TYPE_4_BOMB:
		if r_type != TYPE_4_BOMB:
			return true
		return int(pt["rank"]) > int(rt["rank"])
	if p_type != r_type or int(pt["len"]) != int(rt["len"]):
		return false
	return int(pt["rank"]) > int(rt["rank"])


static func _gen_serial(unique_sorted: Array[int], min_serial: int, repeat: int, repeat_num: int) -> Array:
	var moves: Array = []
	var req := repeat_num if repeat_num >= min_serial else 0
	var n := unique_sorted.size()
	var i := 0
	while i < n:
		var start := i
		var length := 1
		while i + 1 < n and unique_sorted[i + 1] - unique_sorted[i] == 1:
			length += 1
			i += 1
		i += 1
		if length < min_serial:
			continue
		if req > 0:
			if length >= req:
				for s in range(start, start + length - req + 1):
					var mv: Array[int] = []
					for k in range(s, s + req):
						for _r in range(repeat):
							mv.append(unique_sorted[k])
					moves.append(mv)
		else:
			for ln in range(min_serial, length + 1):
				for s in range(start, start + length - ln + 1):
					var mv: Array[int] = []
					for k in range(s, s + ln):
						for _r in range(repeat):
							mv.append(unique_sorted[k])
					moves.append(mv)
	return moves


static func _select_combos_unique(sorted_items: Array[int], k: int) -> Array:
	var res: Array = []
	var cur: Array[int] = []
	_combo_rec(sorted_items, 0, k, cur, res)
	return res


static func _combo_rec(items: Array[int], start: int, need: int, cur: Array[int], res: Array) -> void:
	if need == 0:
		var copy: Array[int] = cur.duplicate()
		res.append(copy)
		return
	var n := items.size()
	if n - start < need:
		return
	var prev_val := -999
	for i in range(start, n - need + 1):
		var v := items[i]
		if v == prev_val:
			continue
		prev_val = v
		cur.append(v)
		_combo_rec(items, i + 1, need - 1, cur, res)
		cur.pop_back()


static func _move_key(mv: Array[int]) -> String:
	var parts := PackedStringArray()
	for c in mv:
		parts.append(str(c))
	return ",".join(parts)


static func generate_legal_actions(hand_in: Array[int], rival_in: Array[int]) -> Array:
	var hand: Array[int] = hand_in.duplicate()
	hand.sort()
	var rival: Array[int] = rival_in.duplicate()
	rival.sort()

	var cnt := _count_cards(hand)
	var unique_all: Array[int] = []
	var pair_ranks: Array[int] = []
	var triple_ranks: Array[int] = []
	var quad_ranks: Array[int] = []
	for r in ALL_RANKS:
		var c := int(cnt.get(r, 0))
		if c >= 1:
			unique_all.append(r)
		if c >= 2:
			pair_ranks.append(r)
		if c >= 3:
			triple_ranks.append(r)
		if c == 4:
			quad_ranks.append(r)

	var singles: Array = []
	for r in unique_all:
		var m: Array[int] = [r]
		singles.append(m)
	var pairs: Array = []
	for r in pair_ranks:
		var m: Array[int] = [r, r]
		pairs.append(m)
	var triples: Array = []
	for r in triple_ranks:
		var m: Array[int] = [r, r, r]
		triples.append(m)
	var bombs: Array = []
	for r in quad_ranks:
		var m: Array[int] = [r, r, r, r]
		bombs.append(m)
	var king_bombs: Array = []
	if int(cnt.get(20, 0)) >= 1 and int(cnt.get(30, 0)) >= 1:
		var kb: Array[int] = [20, 30]
		king_bombs.append(kb)

	var rt := get_move_type(rival)
	var r_type := int(rt["type"])
	var r_rank := int(rt["rank"])
	var r_len := int(rt["len"])

	var raw_moves: Array = []

	if r_type == TYPE_0_PASS:
		raw_moves.append_array(singles)
		raw_moves.append_array(pairs)
		raw_moves.append_array(triples)
		raw_moves.append_array(bombs)
		raw_moves.append_array(king_bombs)
		raw_moves.append_array(_gen_3_1(unique_all, triple_ranks))
		raw_moves.append_array(_gen_3_2(pair_ranks, triple_ranks))
		raw_moves.append_array(_gen_serial(unique_all, MIN_SINGLE_CARDS, 1, 0))
		raw_moves.append_array(_gen_serial(pair_ranks, MIN_PAIRS, 2, 0))
		raw_moves.append_array(_gen_serial(triple_ranks, MIN_TRIPLES, 3, 0))
		raw_moves.append_array(_gen_serial_3_1(hand, triple_ranks, 0))
		raw_moves.append_array(_gen_serial_3_2(pair_ranks, triple_ranks, 0))
		raw_moves.append_array(_gen_4_2(hand, quad_ranks))
		raw_moves.append_array(_gen_4_22(pair_ranks, quad_ranks))
	elif r_type == TYPE_1_SINGLE:
		for m in singles:
			if (m as Array[int])[0] > r_rank:
				raw_moves.append(m)
	elif r_type == TYPE_2_PAIR:
		for m in pairs:
			if (m as Array[int])[0] > r_rank:
				raw_moves.append(m)
	elif r_type == TYPE_3_TRIPLE:
		for m in triples:
			if (m as Array[int])[0] > r_rank:
				raw_moves.append(m)
	elif r_type == TYPE_4_BOMB:
		for m in bombs:
			if (m as Array[int])[0] > r_rank:
				raw_moves.append(m)
		raw_moves.append_array(king_bombs)
	elif r_type == TYPE_5_KING_BOMB:
		pass
	elif r_type == TYPE_6_3_1:
		for m in _gen_3_1(unique_all, triple_ranks):
			var ma: Array[int] = m
			if int(get_move_type(ma)["rank"]) > r_rank:
				raw_moves.append(ma)
	elif r_type == TYPE_7_3_2:
		for m in _gen_3_2(pair_ranks, triple_ranks):
			var ma: Array[int] = m
			if int(get_move_type(ma)["rank"]) > r_rank:
				raw_moves.append(ma)
	elif r_type == TYPE_8_SERIAL_SINGLE:
		for m in _gen_serial(unique_all, MIN_SINGLE_CARDS, 1, r_len):
			if (m as Array[int])[0] > r_rank:
				raw_moves.append(m)
	elif r_type == TYPE_9_SERIAL_PAIR:
		for m in _gen_serial(pair_ranks, MIN_PAIRS, 2, r_len):
			if (m as Array[int])[0] > r_rank:
				raw_moves.append(m)
	elif r_type == TYPE_10_SERIAL_TRIPLE:
		for m in _gen_serial(triple_ranks, MIN_TRIPLES, 3, r_len):
			if (m as Array[int])[0] > r_rank:
				raw_moves.append(m)
	elif r_type == TYPE_11_SERIAL_3_1:
		for m in _gen_serial_3_1(hand, triple_ranks, r_len):
			var ma: Array[int] = m
			if int(get_move_type(ma)["rank"]) > r_rank:
				raw_moves.append(ma)
	elif r_type == TYPE_12_SERIAL_3_2:
		for m in _gen_serial_3_2(pair_ranks, triple_ranks, r_len):
			var ma: Array[int] = m
			if int(get_move_type(ma)["rank"]) > r_rank:
				raw_moves.append(ma)
	elif r_type == TYPE_13_4_2:
		for m in _gen_4_2(hand, quad_ranks):
			var ma: Array[int] = m
			if int(get_move_type(ma)["rank"]) > r_rank:
				raw_moves.append(ma)
	elif r_type == TYPE_14_4_22:
		for m in _gen_4_22(pair_ranks, quad_ranks):
			var ma: Array[int] = m
			if int(get_move_type(ma)["rank"]) > r_rank:
				raw_moves.append(ma)

	if r_type != TYPE_0_PASS and r_type != TYPE_4_BOMB and r_type != TYPE_5_KING_BOMB:
		raw_moves.append_array(bombs)
		raw_moves.append_array(king_bombs)

	if not rival.is_empty():
		var pass_mv: Array[int] = []
		raw_moves.append(pass_mv)

	# Deduplicate preserving deterministic order
	var seen: Dictionary = {}
	var out: Array = []
	for m in raw_moves:
		var ma: Array[int] = (m as Array[int]).duplicate()
		ma.sort()
		var key := _move_key(ma)
		if not seen.has(key):
			seen[key] = true
			out.append(ma)
	return out


static func _gen_3_1(unique_all: Array[int], triple_ranks: Array[int]) -> Array:
	var res: Array = []
	for tr in triple_ranks:
		for sg in unique_all:
			if sg != tr:
				var m: Array[int] = [tr, tr, tr, sg]
				m.sort()
				res.append(m)
	return res


static func _gen_3_2(pair_ranks: Array[int], triple_ranks: Array[int]) -> Array:
	var res: Array = []
	for tr in triple_ranks:
		for pr in pair_ranks:
			if pr != tr:
				var m: Array[int] = [tr, tr, tr, pr, pr]
				m.sort()
				res.append(m)
	return res


static func _gen_serial_3_1(hand: Array[int], triple_ranks: Array[int], req_len: int) -> Array:
	var s3_moves := _gen_serial(triple_ranks, MIN_TRIPLES, 3, req_len)
	var res: Array = []
	for s3v in s3_moves:
		var s3: Array[int] = s3v
		var s3_set: Dictionary = {}
		for c in s3:
			s3_set[c] = true
		var k := s3_set.size()
		var pool: Array[int] = []
		for c in hand:
			if not s3_set.has(c):
				pool.append(c)
		for combo_v in _select_combos_unique(pool, k):
			var combo: Array[int] = combo_v
			var mv: Array[int] = s3.duplicate()
			mv.append_array(combo)
			mv.sort()
			res.append(mv)
	return res


static func _gen_serial_3_2(pair_ranks: Array[int], triple_ranks: Array[int], req_len: int) -> Array:
	var s3_moves := _gen_serial(triple_ranks, MIN_TRIPLES, 3, req_len)
	var res: Array = []
	for s3v in s3_moves:
		var s3: Array[int] = s3v
		var s3_set: Dictionary = {}
		for c in s3:
			s3_set[c] = true
		var k := s3_set.size()
		var pool: Array[int] = []
		for pr in pair_ranks:
			if not s3_set.has(pr):
				pool.append(pr)
		for combo_v in _select_combos_unique(pool, k):
			var combo: Array[int] = combo_v
			var mv: Array[int] = s3.duplicate()
			for pr in combo:
				mv.append(pr)
				mv.append(pr)
			mv.sort()
			res.append(mv)
	return res


static func _gen_4_2(hand: Array[int], quad_ranks: Array[int]) -> Array:
	var res: Array = []
	for qr in quad_ranks:
		var pool: Array[int] = []
		for c in hand:
			if c != qr:
				pool.append(c)
		for combo_v in _select_combos_unique(pool, 2):
			var combo: Array[int] = combo_v
			var mv: Array[int] = [qr, qr, qr, qr, combo[0], combo[1]]
			mv.sort()
			res.append(mv)
	return res


static func _gen_4_22(pair_ranks: Array[int], quad_ranks: Array[int]) -> Array:
	var res: Array = []
	for qr in quad_ranks:
		var pool: Array[int] = []
		for pr in pair_ranks:
			if pr != qr:
				pool.append(pr)
		for combo_v in _select_combos_unique(pool, 2):
			var combo: Array[int] = combo_v
			var mv: Array[int] = [qr, qr, qr, qr, combo[0], combo[0], combo[1], combo[1]]
			mv.sort()
			res.append(mv)
	return res


static func _card_col(card: int) -> int:
	if card == 17:
		return 12
	return card - 3


static func write_cards_54(out: PackedFloat32Array, offset: int, cards: Array[int]) -> void:
	for i in range(54):
		out[offset + i] = 0.0
	if cards.is_empty():
		return
	var counts: Array[int] = []
	counts.resize(13)
	counts.fill(0)
	for c in cards:
		if c < 20:
			var col := _card_col(c)
			if col >= 0 and col < 13:
				counts[col] += 1
		elif c == 20:
			out[offset + 52] = 1.0
		elif c == 30:
			out[offset + 53] = 1.0
	for col in range(13):
		var n := mini(4, counts[col])
		var base := offset + col * 4
		for r in range(n):
			out[base + r] = 1.0


static func cards_to_54(cards: Array[int]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(54)
	write_cards_54(out, 0, cards)
	return out


static func encode_z(action_seq: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(810)
	out.fill(0.0)
	var seq_len := action_seq.size()
	var start_slot := maxi(0, 15 - seq_len)
	var start_src := maxi(0, seq_len - 15)
	var copy_cnt := mini(15, seq_len)
	for i in range(copy_cnt):
		var mv: Array[int] = action_seq[start_src + i]
		write_cards_54(out, (start_slot + i) * 54, mv)
	return out


static func encode_x_no_action(
	role_id: int,
	my_hand: Array[int],
	other_hand: Array[int],
	last_move: Array[int],
	played_cards: Array,
	last_move_by_role: Array,
	cards_left: PackedInt32Array,
	bomb_num: int
) -> PackedFloat32Array:
	var bomb_idx := clampi(bomb_num, 0, 14)
	if role_id == 0:
		var out := PackedFloat32Array()
		out.resize(319)
		out.fill(0.0)
		write_cards_54(out, 0, my_hand)
		write_cards_54(out, 54, other_hand)
		write_cards_54(out, 108, last_move)
		write_cards_54(out, 162, played_cards[1] as Array[int]) # landlord_up played
		write_cards_54(out, 216, played_cards[2] as Array[int]) # landlord_down played
		var up_left := clampi(cards_left[1], 1, 17)
		var down_left := clampi(cards_left[2], 1, 17)
		out[270 + up_left - 1] = 1.0
		out[287 + down_left - 1] = 1.0
		out[304 + bomb_idx] = 1.0
		return out
	else:
		var tm_id := 2 if role_id == 1 else 1
		var out := PackedFloat32Array()
		out.resize(430)
		out.fill(0.0)
		write_cards_54(out, 0, my_hand)
		write_cards_54(out, 54, other_hand)
		write_cards_54(out, 108, played_cards[0] as Array[int])
		write_cards_54(out, 162, played_cards[tm_id] as Array[int])
		write_cards_54(out, 216, last_move)
		write_cards_54(out, 270, last_move_by_role[0] as Array[int])
		write_cards_54(out, 324, last_move_by_role[tm_id] as Array[int])
		var ll_left := clampi(cards_left[0], 1, 20)
		var tm_left := clampi(cards_left[tm_id], 1, 17)
		out[378 + ll_left - 1] = 1.0
		out[398 + tm_left - 1] = 1.0
		out[415 + bomb_idx] = 1.0
		return out


static func encode_actions_batch(legal_actions: Array) -> PackedFloat32Array:
	var k := legal_actions.size()
	var out := PackedFloat32Array()
	out.resize(k * 54)
	out.fill(0.0)
	for i in range(k):
		var mv: Array[int] = legal_actions[i]
		write_cards_54(out, i * 54, mv)
	return out
