class_name DoudizhuEngine
extends RefCounted

const ROLE_LANDLORD: int = 0
const ROLE_UP: int = 1
const ROLE_DOWN: int = 2

const ROLE_NAMES: Array[String] = ["地主", "农民上家", "农民下家"]

# Visual hands hold Dictionaries: {"rank": int, "suit": int} (suit 0=S, 1=H, 2=C, 3=D, 4=BJ, 5=RJ)
var hands: Array = [[], [], []]
var three_landlord_cards: Array = []
var played_cards: Array = [[], [], []]       # Array of Array[int]
var last_move_by_role: Array = [[], [], []]  # Array of Array[int]
var action_seq: Array = []                   # Array of Array[int]
var legal_actions: Array = []                # Array of Array[int]

var acting_role: int = ROLE_LANDLORD
var human_role: int = ROLE_LANDLORD
var bomb_num: int = 0
var game_over: bool = false
var winner_side: int = -1 # 0=landlord, 1=farmers
var landlord_win_rate: float = 0.5
var last_infer_ms: float = 0.0

var _rng := RandomNumberGenerator.new()


func new_game(p_human_role: int = ROLE_LANDLORD, seed_val: int = -1) -> void:
	human_role = clampi(p_human_role, 0, 2)
	if seed_val < 0:
		_rng.randomize()
	else:
		_rng.seed = seed_val

	var deck: Array = []
	for r in range(3, 15):
		for s in range(4):
			deck.append({"rank": r, "suit": s})
	for s in range(4):
		deck.append({"rank": 17, "suit": s})
	deck.append({"rank": 20, "suit": 4})
	deck.append({"rank": 30, "suit": 5})

	# Fisher-Yates shuffle
	for i in range(deck.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: Variant = deck[i]
		deck[i] = deck[j]
		deck[j] = tmp

	hands = [[], [], []]
	three_landlord_cards = []
	for i in range(20):
		(hands[ROLE_LANDLORD] as Array).append(deck[i])
	for i in range(17, 20):
		three_landlord_cards.append(deck[i])
	for i in range(20, 37):
		(hands[ROLE_UP] as Array).append(deck[i])
	for i in range(37, 54):
		(hands[ROLE_DOWN] as Array).append(deck[i])

	for r in range(3):
		_sort_visual_hand(hands[r] as Array)
	_sort_visual_hand(three_landlord_cards)

	var p0: Array[int] = []
	var p1: Array[int] = []
	var p2: Array[int] = []
	played_cards = [p0, p1, p2]
	var l0: Array[int] = []
	var l1: Array[int] = []
	var l2: Array[int] = []
	last_move_by_role = [l0, l1, l2]
	action_seq = []
	bomb_num = 0
	acting_role = ROLE_LANDLORD
	game_over = false
	winner_side = -1
	landlord_win_rate = 0.5
	last_infer_ms = 0.0
	_refresh_legal_actions()


static func _sort_visual_hand(h: Array) -> void:
	h.sort_custom(func(a: Variant, b: Variant) -> bool:
		var da: Dictionary = a
		var db: Dictionary = b
		var ra := int(da["rank"])
		var rb := int(db["rank"])
		if ra != rb:
			return ra > rb
		return int(da["suit"]) < int(db["suit"])
	)


func get_hand_ranks(role_id: int) -> Array[int]:
	var out: Array[int] = []
	var h: Array = hands[role_id]
	for cv in h:
		out.append(int((cv as Dictionary)["rank"]))
	out.sort()
	return out


func get_last_move() -> Array[int]:
	var n := action_seq.size()
	if n == 0:
		var e: Array[int] = []
		return e
	var last: Array[int] = action_seq[n - 1]
	if last.is_empty() and n >= 2:
		var prev: Array[int] = action_seq[n - 2]
		return prev.duplicate()
	return last.duplicate()


func get_cards_left() -> PackedInt32Array:
	var left := PackedInt32Array()
	left.resize(3)
	for r in range(3):
		left[r] = (hands[r] as Array).size()
	return left


func get_multiplier() -> int:
	return 1 << mini(bomb_num, 10)


func is_action_legal(cards_in: Array[int]) -> bool:
	var target: Array[int] = cards_in.duplicate()
	target.sort()
	var tk := DoudizhuRules._move_key(target)
	for mv_v in legal_actions:
		var mv: Array[int] = mv_v
		if DoudizhuRules._move_key(mv) == tk:
			return true
	return false


func step_play(cards_in: Array[int], selected_visual_indices: Array[int] = []) -> bool:
	if game_over:
		return false
	var cards: Array[int] = cards_in.duplicate()
	cards.sort()
	if not is_action_legal(cards):
		return false

	var cur_hand: Array = hands[acting_role]
	if not selected_visual_indices.is_empty() and selected_visual_indices.size() == cards.size():
		# Remove exact suit cards selected by player
		var idxs: Array[int] = selected_visual_indices.duplicate()
		idxs.sort()
		idxs.reverse()
		for idx in idxs:
			if idx >= 0 and idx < cur_hand.size():
				cur_hand.remove_at(idx)
	else:
		# Remove first matching rank for AI / hint
		for r in cards:
			for i in range(cur_hand.size() - 1, -1, -1):
				if int((cur_hand[i] as Dictionary)["rank"]) == r:
					cur_hand.remove_at(i)
					break

	if DoudizhuRules.is_bomb_move(cards):
		bomb_num += 1

	var mv_copy: Array[int] = cards.duplicate()
	last_move_by_role[acting_role] = mv_copy
	action_seq.append(mv_copy.duplicate())
	var pc: Array[int] = played_cards[acting_role]
	pc.append_array(mv_copy)

	if cur_hand.is_empty():
		game_over = true
		winner_side = 0 if acting_role == ROLE_LANDLORD else 1
		landlord_win_rate = 1.0 if winner_side == 0 else 0.0
		legal_actions = []
		return true

	# Official DouZero turn order: landlord (0) -> landlord_down (2) -> landlord_up (1) -> landlord (0)
	if acting_role == ROLE_LANDLORD:
		acting_role = ROLE_DOWN
	elif acting_role == ROLE_DOWN:
		acting_role = ROLE_UP
	else:
		acting_role = ROLE_LANDLORD

	_refresh_legal_actions()
	return true


func _refresh_legal_actions() -> void:
	legal_actions = DoudizhuRules.generate_legal_actions(get_hand_ranks(acting_role), get_last_move())


func evaluate_current_turn(infer: DouzeroInference) -> Dictionary:
	if game_over or legal_actions.is_empty():
		return {"best_idx": -1, "best_action": [], "best_q": 0.0, "all_q": PackedFloat32Array(), "landlord_wp": landlord_win_rate, "infer_ms": 0.0}

	var my_hand := get_hand_ranks(acting_role)
	var other_hand: Array[int] = []
	for r in range(3):
		if r != acting_role:
			other_hand.append_array(get_hand_ranks(r))
	other_hand.sort()

	var last_mv := get_last_move()
	var left := get_cards_left()
	var z := DoudizhuRules.encode_z(action_seq)
	var x_no_action := DoudizhuRules.encode_x_no_action(
		acting_role,
		my_hand,
		other_hand,
		last_mv,
		played_cards,
		last_move_by_role,
		left,
		bomb_num
	)
	var actions_flat := DoudizhuRules.encode_actions_batch(legal_actions)
	var k := legal_actions.size()

	var q_vals := infer.evaluate_batch(acting_role, z, x_no_action, actions_flat, k)
	var best_idx := 0
	var best_q := -1.0e9
	for i in range(q_vals.size()):
		if q_vals[i] > best_q:
			best_q = q_vals[i]
			best_idx = i

	var wp_self := clampf((best_q + 1.0) * 0.5, 0.0, 1.0)
	var ll_wp := wp_self if acting_role == ROLE_LANDLORD else (1.0 - wp_self)
	landlord_win_rate = ll_wp
	last_infer_ms = infer.last_infer_ms

	var best_act: Array[int] = (legal_actions[best_idx] as Array[int]).duplicate()
	return {
		"best_idx": best_idx,
		"best_action": best_act,
		"best_q": best_q,
		"all_q": q_vals,
		"landlord_wp": ll_wp,
		"infer_ms": infer.last_infer_ms,
	}


func get_remaining_counts(exclude_role: int = -1) -> Dictionary:
	var counts: Dictionary = {}
	for r in DoudizhuRules.ALL_RANKS:
		counts[r] = 1 if r >= 20 else 4
	for role_i in range(3):
		var pc: Array[int] = played_cards[role_i]
		for c in pc:
			counts[c] = maxi(0, int(counts.get(c, 0)) - 1)
	if exclude_role >= 0 and exclude_role < 3:
		var h: Array = hands[exclude_role]
		for cv in h:
			var r := int((cv as Dictionary)["rank"])
			counts[r] = maxi(0, int(counts.get(r, 0)) - 1)
	return counts


func get_left_seat_role() -> int:
	# Counter-clockwise table layout: left seat played BEFORE human (human's up-seat)
	if human_role == ROLE_LANDLORD:
		return ROLE_UP
	if human_role == ROLE_DOWN:
		return ROLE_LANDLORD
	return ROLE_DOWN


func get_right_seat_role() -> int:
	# Right seat plays AFTER human (human's down-seat)
	if human_role == ROLE_LANDLORD:
		return ROLE_DOWN
	if human_role == ROLE_DOWN:
		return ROLE_UP
	return ROLE_LANDLORD
