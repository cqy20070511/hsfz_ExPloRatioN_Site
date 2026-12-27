class_name GeneralsModal
extends Control

signal closed

const AI_COUNT_OPTIONS: Array[int] = [3, 5, 7]
const SPEED_OPTIONS: Array[int] = [1, 2, 4]
const BASE_TICK_SEC: float = 0.5

const BOARD_BG := Color(0.133, 0.133, 0.133, 1.0)       # #222222
const BOARD_FRAME := Color(0.078, 0.078, 0.078, 1.0)    # #141414
const TILE_FOG := Color(0.224, 0.224, 0.224, 1.0)       # #393939
const TILE_NEUTRAL := Color(0.863, 0.863, 0.863, 1.0)   # #dcdcdc
const TILE_MOUNTAIN := Color(0.733, 0.733, 0.733, 1.0)  # #bbbbbb
const TILE_CITY_NEUT := Color(0.502, 0.502, 0.502, 1.0) # #808080

var engine: GeneralsEngine = GeneralsEngine.new()
var infer: GeneralsInference = GeneralsInference.new()

var content_root: Control
var suppress_exit_dispose: bool = false
var interaction_active: bool = true
var _font: Font
var _backdrop: ColorRect
var _panel: PanelContainer
var _panel_sb: StyleBoxFlat
var _inner_root: Control
var _board_ctrl: Control
var _turn_badge: Control
var _leaderboard_ctrl: Control
var _ctrl_bar: PanelContainer
var _speed_btn: Button
var _pause_btn: Button
var _ai_btn: Button
var _help_popover: PanelContainer
var _overlay_wrap: CenterContainer
var _overlay_title: Label
var _overlay_sub: Label
var _spectate_btn: Button

var _tex_crown: Texture2D
var _tex_city: Texture2D
var _tex_mountain: Texture2D
var _sb_hud_card: StyleBoxFlat

var _ai_count: int = GeneralsEngine.DEFAULT_AI_COUNT
var _weights_ready: bool = false
var _embedded: bool = false
var _speed_idx: int = 0
var _paused: bool = false
var _tick_accum: float = 0.0
var _initialized: bool = false

var _selected_idx: int = -1
var _hover_idx: int = -1
var _split_half: bool = false
var _is_dragging: bool = false
var _drag_anchor: int = -1

var _board_origin := Vector2.ZERO
var _cell_size: float = 24.0


func setup(font: Font) -> void:
	_font = font
	_tex_crown = _load_svg_tex("res://ui/generals/crown.svg")
	_tex_city = _load_svg_tex("res://ui/generals/city.svg")
	_tex_mountain = _load_svg_tex("res://ui/generals/mountain.svg")

	_sb_hud_card = StyleBoxFlat.new()
	_sb_hud_card.bg_color = Color(1.0, 1.0, 1.0, 0.98)
	_sb_hud_card.border_color = Color(0.80, 0.80, 0.80, 1.0)
	_sb_hud_card.set_border_width_all(1)
	_sb_hud_card.set_corner_radius_all(4)
	_sb_hud_card.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
	_sb_hud_card.shadow_size = 6
	_sb_hud_card.shadow_offset = Vector2(0, 2)

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.0, 0.0, 0.0, 0.62)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)

	_panel = PanelContainer.new()
	content_root = _panel
	_panel_sb = StyleBoxFlat.new()
	_panel_sb.bg_color = BOARD_BG
	_panel_sb.border_color = Color(0.24, 0.24, 0.24, 1.0)
	_panel_sb.set_border_width_all(1)
	_panel_sb.set_corner_radius_all(10)
	_panel_sb.content_margin_left = 0.0
	_panel_sb.content_margin_right = 0.0
	_panel_sb.content_margin_top = 0.0
	_panel_sb.content_margin_bottom = 0.0
	_panel.add_theme_stylebox_override("panel", _panel_sb)
	add_child(_panel)

	_inner_root = Control.new()
	_inner_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inner_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inner_root.clip_contents = true
	_inner_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_inner_root)

	# Full-bleed board canvas
	_board_ctrl = Control.new()
	_board_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board_ctrl.clip_contents = true
	_board_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	_board_ctrl.draw.connect(_draw_board)
	_board_ctrl.gui_input.connect(_on_board_gui_input)
	_board_ctrl.mouse_exited.connect(func() -> void:
		if _hover_idx != -1:
			_hover_idx = -1
			_board_ctrl.queue_redraw()
	)
	_inner_root.add_child(_board_ctrl)

	# Top-left floating Turn Badge (generals.io white square)
	_turn_badge = Control.new()
	_turn_badge.position = Vector2(12, 12)
	_turn_badge.size = Vector2(210, 38)
	_turn_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_badge.draw.connect(_draw_turn_badge)
	_inner_root.add_child(_turn_badge)

	# Top-right floating classic Leaderboard table
	_leaderboard_ctrl = Control.new()
	_leaderboard_ctrl.anchor_left = 1.0
	_leaderboard_ctrl.anchor_right = 1.0
	_leaderboard_ctrl.anchor_top = 0.0
	_leaderboard_ctrl.anchor_bottom = 0.0
	_leaderboard_ctrl.offset_left = -208.0
	_leaderboard_ctrl.offset_right = -12.0
	_leaderboard_ctrl.offset_top = 12.0
	_leaderboard_ctrl.offset_bottom = 180.0
	_leaderboard_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_leaderboard_ctrl.draw.connect(_draw_leaderboard)
	_inner_root.add_child(_leaderboard_ctrl)

	# Bottom-left minimal dark control pill
	_ctrl_bar = PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.071, 0.071, 0.071, 0.86)
	csb.border_color = Color(1.0, 1.0, 1.0, 0.14)
	csb.set_border_width_all(1)
	csb.set_corner_radius_all(6)
	csb.content_margin_left = 6.0
	csb.content_margin_right = 6.0
	csb.content_margin_top = 4.0
	csb.content_margin_bottom = 4.0
	_ctrl_bar.add_theme_stylebox_override("panel", csb)
	_ctrl_bar.anchor_left = 0.0
	_ctrl_bar.anchor_right = 0.0
	_ctrl_bar.anchor_top = 1.0
	_ctrl_bar.anchor_bottom = 1.0
	_ctrl_bar.offset_left = 12.0
	_ctrl_bar.offset_bottom = -12.0
	_ctrl_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_inner_root.add_child(_ctrl_bar)

	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 4)
	_ctrl_bar.add_child(crow)

	_speed_btn = _make_pill_btn("1x", func() -> void:
		_speed_idx = (_speed_idx + 1) % SPEED_OPTIONS.size()
		_speed_btn.text = "%dx" % SPEED_OPTIONS[_speed_idx]
	)
	crow.add_child(_speed_btn)

	_pause_btn = _make_pill_btn("暂停", _toggle_pause)
	crow.add_child(_pause_btn)

	_ai_btn = _make_pill_btn("%d AI" % _ai_count, func() -> void:
		var idx := AI_COUNT_OPTIONS.find(_ai_count)
		_ai_count = AI_COUNT_OPTIONS[(idx + 1) % AI_COUNT_OPTIONS.size()]
		_ai_btn.text = "%d AI" % _ai_count
		_start_new_match()
	)
	crow.add_child(_ai_btn)

	crow.add_child(_make_pill_btn("重开", _start_new_match))

	var help_btn := _make_pill_btn("?", func() -> void:
		_help_popover.visible = not _help_popover.visible
	)
	crow.add_child(help_btn)

	crow.add_child(_make_pill_btn("×", func() -> void: emit_signal("closed")))

	# Collapsible compact help popover above bottom-left bar
	_help_popover = PanelContainer.new()
	var hpsb := StyleBoxFlat.new()
	hpsb.bg_color = Color(0.08, 0.08, 0.08, 0.94)
	hpsb.border_color = Color(1.0, 1.0, 1.0, 0.18)
	hpsb.set_border_width_all(1)
	hpsb.set_corner_radius_all(6)
	hpsb.content_margin_left = 12.0
	hpsb.content_margin_right = 12.0
	hpsb.content_margin_top = 8.0
	hpsb.content_margin_bottom = 8.0
	_help_popover.add_theme_stylebox_override("panel", hpsb)
	_help_popover.anchor_left = 0.0
	_help_popover.anchor_right = 0.0
	_help_popover.anchor_top = 1.0
	_help_popover.anchor_bottom = 1.0
	_help_popover.offset_left = 12.0
	_help_popover.offset_bottom = -54.0
	_help_popover.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_help_popover.visible = false
	_inner_root.add_child(_help_popover)

	var help_v := VBoxContainer.new()
	help_v.add_theme_constant_override("separation", 3)
	_help_popover.add_child(help_v)
	var tips: Array[String] = [
		"左键 / 拖拽：选格行军",
		"WASD / 方向键：连续移动",
		"Z / 再点同格：50% 分兵",
		"E 撤销 · Q / 右键 清空队列",
		"Space 暂停 · Esc 退出",
	]
	for t in tips:
		var lbl := Label.new()
		lbl.text = t
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.90, 0.90, 0.90))
		help_v.add_child(lbl)

	# Clean light Victory / Defeat overlay card
	_overlay_wrap = CenterContainer.new()
	_overlay_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_wrap.visible = false
	_inner_root.add_child(_overlay_wrap)

	var ov_box := PanelContainer.new()
	var osb := StyleBoxFlat.new()
	osb.bg_color = Color(1.0, 1.0, 1.0, 0.98)
	osb.border_color = Color(0.82, 0.82, 0.82, 1.0)
	osb.set_border_width_all(1)
	osb.set_corner_radius_all(10)
	osb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	osb.shadow_size = 16
	osb.shadow_offset = Vector2(0, 6)
	osb.content_margin_left = 30.0
	osb.content_margin_right = 30.0
	osb.content_margin_top = 22.0
	osb.content_margin_bottom = 22.0
	ov_box.add_theme_stylebox_override("panel", osb)
	_overlay_wrap.add_child(ov_box)

	var ov_v := VBoxContainer.new()
	ov_v.add_theme_constant_override("separation", 10)
	ov_v.alignment = BoxContainer.ALIGNMENT_CENTER
	ov_box.add_child(ov_v)

	_overlay_title = Label.new()
	_overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_title.add_theme_font_size_override("font_size", 24)
	_overlay_title.add_theme_color_override("font_color", Color(0.10, 0.10, 0.10))
	ov_v.add_child(_overlay_title)

	_overlay_sub = Label.new()
	_overlay_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_sub.add_theme_font_size_override("font_size", 13)
	_overlay_sub.add_theme_color_override("font_color", Color(0.35, 0.35, 0.35))
	ov_v.add_child(_overlay_sub)

	var ov_row := HBoxContainer.new()
	ov_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ov_row.add_theme_constant_override("separation", 10)
	ov_v.add_child(ov_row)

	var ov_retry := _make_overlay_btn("再来一局", _start_new_match, true)
	ov_retry.custom_minimum_size = Vector2(108, 34)
	ov_row.add_child(ov_retry)

	_spectate_btn = _make_overlay_btn("观战全图", func() -> void:
		engine.enable_spectate()
		_overlay_wrap.visible = false
		_paused = false
		_pause_btn.text = "暂停"
		_refresh_ui()
	, false)
	_spectate_btn.custom_minimum_size = Vector2(108, 34)
	ov_row.add_child(_spectate_btn)

	resized.connect(_apply_panel_layout)
	_apply_panel_layout()


func _load_svg_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is Texture2D:
			return res as Texture2D
	if FileAccess.file_exists(path):
		var svg_str := FileAccess.get_file_as_string(path)
		var img := Image.new()
		if img.load_svg_from_string(svg_str, 2.0) == OK:
			return ImageTexture.create_from_image(img)
	return null


func _apply_panel_layout() -> void:
	if _panel == null:
		return
	if _embedded:
		_panel_sb.set_border_width_all(0)
		_panel_sb.set_corner_radius_all(0)
		_panel.position = Vector2.ZERO
		_panel.size = size
	else:
		_panel_sb.set_border_width_all(1)
		_panel_sb.set_corner_radius_all(10)
		var w := minf(size.x * 0.96, maxf(1040.0, size.y * 0.94 * 1.58))
		var h := size.y * 0.94
		_panel.position = (size - Vector2(w, h)) * 0.5
		_panel.size = Vector2(w, h)


func set_embedded_mode(embedded: bool) -> void:
	_embedded = embedded
	if _backdrop != null:
		_backdrop.visible = not embedded
	_apply_panel_layout()
	_refresh_ui()


func ensure_weights_loaded() -> void:
	if not _weights_ready:
		_weights_ready = infer.load_weights()


func open_game(load_ai: bool = true) -> void:
	visible = true
	if load_ai:
		ensure_weights_loaded()
	if not _initialized:
		_initialized = true
		_start_new_match()
	else:
		_refresh_ui()
	set_embedded_mode(_embedded)


func close_game() -> void:
	_is_dragging = false
	_hover_idx = -1
	if _help_popover != null:
		_help_popover.visible = false
	visible = false


func dispose() -> void:
	infer.dispose()
	_weights_ready = false


func _exit_tree() -> void:
	if not suppress_exit_dispose:
		dispose()


func _start_new_match() -> void:
	engine.new_game(GeneralsEngine.DEFAULT_GRID_W, GeneralsEngine.DEFAULT_GRID_H, _ai_count)
	_selected_idx = engine.general_idx[0]
	_hover_idx = -1
	_split_half = false
	_is_dragging = false
	_drag_anchor = -1
	_tick_accum = 0.0
	_paused = false
	if _pause_btn != null:
		_pause_btn.text = "暂停"
	if _overlay_wrap != null:
		_overlay_wrap.visible = false
	_refresh_ui()


func _toggle_pause() -> void:
	_paused = not _paused
	if _pause_btn != null:
		_pause_btn.text = "继续" if _paused else "暂停"
	if _turn_badge != null:
		_turn_badge.queue_redraw()


func _process(delta: float) -> void:
	if not visible or not interaction_active or _paused:
		return
	var step_sec := BASE_TICK_SEC / float(SPEED_OPTIONS[_speed_idx])
	_tick_accum += minf(delta, 0.25)
	var ticked := false
	while _tick_accum >= step_sec:
		_tick_accum -= step_sec
		engine.step_tick(infer if _weights_ready else null)
		ticked = true
	if ticked:
		_refresh_ui()


func _input(event: InputEvent) -> void:
	if not visible or not interaction_active:
		return
	if not (event is InputEventKey):
		return
	var kev := event as InputEventKey
	if not kev.pressed or kev.echo:
		return
	var kc: Key = kev.physical_keycode if kev.physical_keycode != KEY_NONE else kev.keycode

	# Allow Escape, F3, F11 to propagate to PlayerController
	if kc == KEY_ESCAPE or kc == KEY_F3 or kc == KEY_F11:
		return

	var dir := Vector2i.ZERO
	match kc:
		KEY_W, KEY_UP:
			dir = Vector2i(0, -1)
		KEY_S, KEY_DOWN:
			dir = Vector2i(0, 1)
		KEY_A, KEY_LEFT:
			dir = Vector2i(-1, 0)
		KEY_D, KEY_RIGHT:
			dir = Vector2i(1, 0)
		KEY_Z:
			_split_half = not _split_half
			_board_ctrl.queue_redraw()
			get_viewport().set_input_as_handled()
			return
		KEY_E:
			var popped := engine.pop_last_move(0)
			if not popped.is_empty():
				_selected_idx = int(popped["from"])
				_split_half = false
				_board_ctrl.queue_redraw()
			get_viewport().set_input_as_handled()
			return
		KEY_Q:
			engine.clear_queue(0)
			_split_half = false
			_board_ctrl.queue_redraw()
			get_viewport().set_input_as_handled()
			return
		KEY_SPACE:
			_toggle_pause()
			get_viewport().set_input_as_handled()
			return
		_:
			return

	if dir != Vector2i.ZERO:
		_try_step_direction(dir)
		get_viewport().set_input_as_handled()


func _try_step_direction(dir: Vector2i) -> void:
	if not engine.alive[0]:
		return
	var src := _selected_idx
	if not engine.is_valid_idx(src):
		src = engine.general_idx[0]
		_selected_idx = src
	var nxt := engine.neighbor_in_dir(src, dir)
	if nxt < 0:
		return
	if engine.enqueue_move(0, src, nxt, _split_half):
		_selected_idx = nxt
		_split_half = false
		_board_ctrl.queue_redraw()


func _on_board_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			engine.clear_queue(0)
			_split_half = false
			_is_dragging = false
			_board_ctrl.queue_redraw()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _help_popover != null and _help_popover.visible:
					_help_popover.visible = false
				var idx := _pick_tile(mb.position)
				if idx >= 0:
					if idx == _selected_idx and engine.owner[idx] == 0:
						_split_half = not _split_half
					else:
						_selected_idx = idx
						_split_half = false
					_is_dragging = true
					_drag_anchor = idx
					_board_ctrl.queue_redraw()
			else:
				_is_dragging = false
				_drag_anchor = -1
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var idx := _pick_tile(mm.position)
		var dirty := false
		if idx != _hover_idx:
			_hover_idx = idx
			dirty = true
		if _is_dragging and engine.alive[0]:
			if idx >= 0 and idx != _drag_anchor and engine.is_adjacent(_drag_anchor, idx):
				if engine.enqueue_move(0, _drag_anchor, idx, _split_half):
					_drag_anchor = idx
					_selected_idx = idx
					_split_half = false
					dirty = true
		if dirty:
			_board_ctrl.queue_redraw()


func _pick_tile(local_pos: Vector2) -> int:
	if _cell_size <= 0.0:
		return -1
	var gx := int(floorf((local_pos.x - _board_origin.x) / _cell_size))
	var gy := int(floorf((local_pos.y - _board_origin.y) / _cell_size))
	if gx < 0 or gx >= engine.grid_w or gy < 0 or gy >= engine.grid_h:
		return -1
	return gy * engine.grid_w + gx


func _refresh_ui() -> void:
	if _turn_badge != null:
		_turn_badge.queue_redraw()
	if _leaderboard_ctrl != null:
		var lb_h := float(24 + engine.faction_count * 24)
		_leaderboard_ctrl.offset_bottom = 12.0 + lb_h
		_leaderboard_ctrl.queue_redraw()
	_update_overlay()
	if _board_ctrl != null:
		_board_ctrl.queue_redraw()


func _update_overlay() -> void:
	if _overlay_wrap == null:
		return
	if engine.result_state == GeneralsEngine.ResultState.VICTORY:
		_overlay_wrap.visible = true
		_overlay_title.text = "胜利"
		_overlay_sub.text = "用时 %d 回合 · 最终兵力 %d · 领地 %d 格" % [
			int(engine.half_turn / 2),
			engine.faction_army[0],
			engine.faction_land[0],
		]
		_spectate_btn.visible = false
	elif engine.result_state == GeneralsEngine.ResultState.DEFEAT and not engine.spectating:
		_overlay_wrap.visible = true
		_overlay_title.text = "主城沦陷"
		_overlay_sub.text = "存活 %d 回合 · 剩余领地已转换" % int(engine.half_turn / 2)
		_spectate_btn.visible = true
	else:
		_overlay_wrap.visible = false


func _draw_turn_badge() -> void:
	var f: Font = _font if _font != null else ThemeDB.fallback_font
	var box := Rect2(0.0, 0.0, 114.0, 36.0)
	_sb_hud_card.draw(_turn_badge.get_canvas_item(), box)

	var full_turn := int(engine.half_turn / 2)
	var dot := "." if (engine.half_turn % 2 == 1) else ""
	var turn_txt := "Turn %d%s" % [full_turn, dot]
	_turn_badge.draw_string(f, Vector2(10.0, 22.0), turn_txt, HORIZONTAL_ALIGNMENT_LEFT, 94.0, 15, Color(0.10, 0.10, 0.10))

	# 25-turn land-bonus progress bar along bottom edge
	var bar_x := 4.0
	var bar_w := box.size.x - 8.0
	var bar_y := box.size.y - 6.0
	_turn_badge.draw_rect(Rect2(bar_x, bar_y, bar_w, 3.0), Color(0.89, 0.90, 0.91))
	var frac := float(engine.half_turn % 50) / 50.0
	if frac > 0.0:
		_turn_badge.draw_rect(Rect2(bar_x, bar_y, bar_w * frac, 3.0), Color(0.17, 0.43, 0.91))

	if _paused or engine.spectating:
		var badge_txt := "暂停" if _paused else "观战"
		var pr := Rect2(box.size.x + 8.0, 6.0, 52.0, 24.0)
		var psb := StyleBoxFlat.new()
		psb.bg_color = Color(0.12, 0.12, 0.12, 0.90) if not _paused else Color(0.86, 0.36, 0.12, 0.95)
		psb.set_corner_radius_all(4)
		psb.border_color = Color(1.0, 1.0, 1.0, 0.20)
		psb.set_border_width_all(1)
		psb.draw(_turn_badge.get_canvas_item(), pr)
		_turn_badge.draw_string(f, Vector2(pr.position.x, pr.position.y + 17.0), badge_txt, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 12, Color(1.0, 1.0, 1.0))


func _draw_leaderboard() -> void:
	var f: Font = _font if _font != null else ThemeDB.fallback_font
	var w := 196.0
	var row_h := 24.0
	var header_h := 24.0
	var total_h := header_h + float(engine.faction_count) * row_h
	var full_rect := Rect2(0.0, 0.0, w, total_h)
	_sb_hud_card.draw(_leaderboard_ctrl.get_canvas_item(), full_rect)

	var col_name_x := 14.0
	var col_army_x := 112.0
	var col_land_x := 156.0
	var div_col := Color(0.90, 0.90, 0.90, 1.0)

	# Header background
	_leaderboard_ctrl.draw_rect(Rect2(1.0, 1.0, w - 2.0, header_h - 1.0), Color(0.953, 0.957, 0.965, 1.0))
	var h_ink := Color(0.33, 0.33, 0.33, 1.0)
	_leaderboard_ctrl.draw_string(f, Vector2(col_name_x + 6.0, 16.5), "玩家", HORIZONTAL_ALIGNMENT_LEFT, col_army_x - col_name_x - 8.0, 11, h_ink)
	_leaderboard_ctrl.draw_string(f, Vector2(col_army_x, 16.5), "兵力", HORIZONTAL_ALIGNMENT_RIGHT, col_land_x - col_army_x - 6.0, 11, h_ink)
	_leaderboard_ctrl.draw_string(f, Vector2(col_land_x, 16.5), "领地", HORIZONTAL_ALIGNMENT_RIGHT, w - col_land_x - 6.0, 11, h_ink)

	var ids: Array[int] = []
	for p in engine.faction_count:
		ids.append(p)
	ids.sort_custom(func(a: int, b: int) -> bool:
		if engine.alive[a] != engine.alive[b]:
			return engine.alive[a]
		if engine.faction_army[a] != engine.faction_army[b]:
			return engine.faction_army[a] > engine.faction_army[b]
		return engine.faction_land[a] > engine.faction_land[b]
	)

	for ri in range(ids.size()):
		var p: int = ids[ri]
		var is_alive := engine.alive[p]
		var ry := header_h + float(ri) * row_h
		_leaderboard_ctrl.draw_line(Vector2(1.0, ry), Vector2(w - 1.0, ry), div_col, 1.0)

		if p == 0 and is_alive:
			_leaderboard_ctrl.draw_rect(Rect2(col_name_x, ry + 1.0, w - col_name_x - 1.0, row_h - 1.0), Color(0.929, 0.957, 1.0, 1.0))
		elif not is_alive:
			_leaderboard_ctrl.draw_rect(Rect2(col_name_x, ry + 1.0, w - col_name_x - 1.0, row_h - 1.0), Color(0.97, 0.97, 0.97, 0.95))

		var base_c: Color = GeneralsEngine.FACTION_COLORS[p]
		var swatch_c := base_c if is_alive else base_c.lerp(Color(0.65, 0.65, 0.65), 0.72)
		_leaderboard_ctrl.draw_rect(Rect2(1.0, ry + 1.0, col_name_x - 1.0, row_h - 1.0), swatch_c)

		var txt_col := Color(0.07, 0.07, 0.07) if is_alive else Color(0.60, 0.60, 0.60)
		var pname: String = GeneralsEngine.FACTION_NAMES[p]
		_leaderboard_ctrl.draw_string(f, Vector2(col_name_x + 6.0, ry + 16.5), pname, HORIZONTAL_ALIGNMENT_LEFT, col_army_x - col_name_x - 10.0, 12, txt_col)
		_leaderboard_ctrl.draw_string(f, Vector2(col_army_x, ry + 16.5), str(engine.faction_army[p]), HORIZONTAL_ALIGNMENT_RIGHT, col_land_x - col_army_x - 6.0, 12, txt_col)
		_leaderboard_ctrl.draw_string(f, Vector2(col_land_x, ry + 16.5), str(engine.faction_land[p]), HORIZONTAL_ALIGNMENT_RIGHT, w - col_land_x - 6.0, 12, txt_col)

	# Crisp column dividers
	_leaderboard_ctrl.draw_line(Vector2(col_name_x, header_h), Vector2(col_name_x, total_h - 1.0), div_col, 1.0)
	_leaderboard_ctrl.draw_line(Vector2(col_army_x, 1.0), Vector2(col_army_x, total_h - 1.0), div_col, 1.0)
	_leaderboard_ctrl.draw_line(Vector2(col_land_x, 1.0), Vector2(col_land_x, total_h - 1.0), div_col, 1.0)


func _draw_board() -> void:
	var sz := _board_ctrl.size
	var gw := engine.grid_w
	var gh := engine.grid_h
	_cell_size = floorf(minf((sz.x - 28.0) / float(gw), (sz.y - 28.0) / float(gh)))
	if _cell_size < 4.0:
		return
	var board_w := _cell_size * float(gw)
	var board_h := _cell_size * float(gh)
	_board_origin = Vector2(floorf((sz.x - board_w) * 0.5), floorf((sz.y - board_h) * 0.5))

	# Outer board frame
	_board_ctrl.draw_rect(Rect2(_board_origin - Vector2(2, 2), Vector2(board_w + 4, board_h + 4)), BOARD_FRAME)

	var font_sz := maxi(9, int(roundf(_cell_size * 0.40)))
	var gap := 1.0 if _cell_size >= 14.0 else 0.0
	var inner_sz := _cell_size - gap
	var f: Font = _font if _font != null else ThemeDB.fallback_font
	var m_pad := inner_sz * 0.16
	var c_pad := inner_sz * 0.10

	for gy in gh:
		var py := _board_origin.y + float(gy) * _cell_size
		var row_off := gy * gw
		for gx in gw:
			var px := _board_origin.x + float(gx) * _cell_size
			var idx := row_off + gx
			var rect := Rect2(px, py, inner_sz, inner_sz)
			var vis := engine.is_tile_visible_to_viewer(idx)
			var tt := engine.tile_type[idx]
			var ow := engine.owner[idx]
			var ar := engine.army[idx]

			if not vis:
				_board_ctrl.draw_rect(rect, TILE_FOG)
				if tt == GeneralsEngine.TileType.MOUNTAIN or (tt == GeneralsEngine.TileType.CITY and ow == -1):
					if _tex_mountain != null:
						_board_ctrl.draw_texture_rect(_tex_mountain, Rect2(px + m_pad, py + m_pad, inner_sz - m_pad * 2.0, inner_sz - m_pad * 2.0), false, Color(0.14, 0.14, 0.14, 0.92))
				continue

			if tt == GeneralsEngine.TileType.MOUNTAIN:
				_board_ctrl.draw_rect(rect, TILE_MOUNTAIN)
				if _tex_mountain != null:
					_board_ctrl.draw_texture_rect(_tex_mountain, Rect2(px + m_pad, py + m_pad, inner_sz - m_pad * 2.0, inner_sz - m_pad * 2.0), false, Color(0.30, 0.30, 0.30, 0.92))
				continue

			if ow >= 0 and ow < GeneralsEngine.FACTION_COLORS.size():
				_board_ctrl.draw_rect(rect, GeneralsEngine.FACTION_COLORS[ow])
			elif tt == GeneralsEngine.TileType.CITY:
				_board_ctrl.draw_rect(rect, TILE_CITY_NEUT)
			else:
				_board_ctrl.draw_rect(rect, TILE_NEUTRAL)

			if tt == GeneralsEngine.TileType.CITY and _tex_city != null:
				var city_tint := Color(0.0, 0.0, 0.0, 0.26) if ow >= 0 else Color(1.0, 1.0, 1.0, 0.36)
				_board_ctrl.draw_texture_rect(_tex_city, Rect2(px + c_pad, py + c_pad, inner_sz - c_pad * 2.0, inner_sz - c_pad * 2.0), false, city_tint)
			elif tt == GeneralsEngine.TileType.GENERAL and _tex_crown != null:
				_board_ctrl.draw_texture_rect(_tex_crown, Rect2(px + inner_sz * 0.19, py + inner_sz * 0.04, inner_sz * 0.62, inner_sz * 0.34), false, Color(1.0, 1.0, 1.0, 0.90))

			if ar > 0 and (ow >= 0 or tt == GeneralsEngine.TileType.CITY):
				var num_txt := str(ar)
				var baseline_y := py + inner_sz * 0.5 + float(font_sz) * 0.36
				if tt == GeneralsEngine.TileType.GENERAL:
					baseline_y = py + inner_sz * 0.68 + float(font_sz) * 0.26
				var pos := Vector2(px, baseline_y)
				_board_ctrl.draw_string_outline(f, pos, num_txt, HORIZONTAL_ALIGNMENT_CENTER, inner_sz, font_sz, 2, Color(0.0, 0.0, 0.0, 0.88))
				_board_ctrl.draw_string(f, pos, num_txt, HORIZONTAL_ALIGNMENT_CENTER, inner_sz, font_sz, Color(1.0, 1.0, 1.0, 1.0))

	# Orthogonal neighbor highlight around selected tile (generals.io signature feel)
	if engine.is_valid_idx(_selected_idx):
		var sx := _selected_idx % gw
		var sy := int(_selected_idx / gw)
		var dirs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
		for d in dirs:
			var nx := sx + d.x
			var ny := sy + d.y
			if nx < 0 or nx >= gw or ny < 0 or ny >= gh:
				continue
			var nidx := ny * gw + nx
			if engine.is_tile_visible_to_viewer(nidx) and engine.tile_type[nidx] == GeneralsEngine.TileType.MOUNTAIN:
				continue
			var nrect := Rect2(_board_origin.x + float(nx) * _cell_size, _board_origin.y + float(ny) * _cell_size, inner_sz, inner_sz)
			_board_ctrl.draw_rect(nrect, Color(1.0, 1.0, 1.0, 0.22))

	# Subtle hover highlight
	if engine.is_valid_idx(_hover_idx) and _hover_idx != _selected_idx:
		var hx := _hover_idx % gw
		var hy := int(_hover_idx / gw)
		var hrect := Rect2(_board_origin.x + float(hx) * _cell_size, _board_origin.y + float(hy) * _cell_size, inner_sz, inner_sz)
		_board_ctrl.draw_rect(hrect, Color(1.0, 1.0, 1.0, 0.13))

	# Queued move arrows (clean compact edge-crossing arrows that keep numbers legible)
	var pq: Array[Dictionary] = engine.queues[0]
	for mv in pq:
		var from_idx := int(mv["from"])
		var to_idx := int(mv["to"])
		var half := bool(mv["half"])
		var fc := _cell_center(from_idx)
		var tc := _cell_center(to_idx)
		var dir := (tc - fc).normalized()
		var p0 := fc + dir * (_cell_size * 0.28)
		var tip := tc - dir * (_cell_size * 0.24)
		var head_len := maxf(4.0, _cell_size * 0.16)
		var shaft_end := tip - dir * (head_len * 0.72)
		var col := Color(0.30, 0.95, 1.0, 0.95) if half else Color(1.0, 1.0, 1.0, 0.92)
		var shadow_col := Color(0.0, 0.0, 0.0, 0.45)
		var perp := Vector2(-dir.y, dir.x)
		var sw := maxf(1.8, _cell_size * 0.085)
		_board_ctrl.draw_line(p0, shaft_end, shadow_col, sw + 1.5, true)
		_board_ctrl.draw_line(p0, shaft_end, col, sw, true)
		var tri := PackedVector2Array([
			tip,
			tip - dir * head_len + perp * (head_len * 0.62),
			tip - dir * head_len - perp * (head_len * 0.62),
		])
		_board_ctrl.draw_colored_polygon(tri, col)

	# Selected tile crisp border
	if engine.is_valid_idx(_selected_idx):
		var sx := _selected_idx % gw
		var sy := int(_selected_idx / gw)
		var srect := Rect2(_board_origin.x + float(sx) * _cell_size, _board_origin.y + float(sy) * _cell_size, inner_sz, inner_sz)
		if _split_half:
			_board_ctrl.draw_rect(srect, Color(0.247, 0.910, 1.0, 1.0), false, 2.5)
			var tag_r := Rect2(srect.position.x + 1.0, srect.position.y + 1.0, srect.size.x - 2.0, minf(13.0, srect.size.y * 0.42))
			_board_ctrl.draw_rect(tag_r, Color(0.05, 0.16, 0.20, 0.85))
			_board_ctrl.draw_string(f, Vector2(tag_r.position.x, tag_r.position.y + tag_r.size.y - 2.0), "50%", HORIZONTAL_ALIGNMENT_CENTER, tag_r.size.x, maxi(8, int(_cell_size * 0.30)), Color(0.247, 0.910, 1.0, 1.0))
		else:
			_board_ctrl.draw_rect(srect, Color(1.0, 1.0, 1.0, 1.0), false, 2.0)


func _cell_center(idx: int) -> Vector2:
	var gx := idx % engine.grid_w
	var gy := int(idx / engine.grid_w)
	return _board_origin + Vector2((float(gx) + 0.5) * _cell_size, (float(gy) + 0.5) * _cell_size)


func _make_pill_btn(txt: String, on_click: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", Color(0.92, 0.92, 0.92))
	var ns := StyleBoxFlat.new()
	ns.bg_color = Color(1.0, 1.0, 1.0, 0.08)
	ns.border_color = Color(1.0, 1.0, 1.0, 0.10)
	ns.set_border_width_all(1)
	ns.set_corner_radius_all(4)
	ns.content_margin_left = 8.0
	ns.content_margin_right = 8.0
	ns.content_margin_top = 3.0
	ns.content_margin_bottom = 3.0
	var hs := ns.duplicate() as StyleBoxFlat
	hs.bg_color = Color(1.0, 1.0, 1.0, 0.20)
	b.add_theme_stylebox_override("normal", ns)
	b.add_theme_stylebox_override("hover", hs)
	b.add_theme_stylebox_override("pressed", hs)
	b.pressed.connect(on_click)
	return b


func _make_overlay_btn(txt: String, on_click: Callable, primary: bool) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0) if primary else Color(0.18, 0.18, 0.18))
	var ns := StyleBoxFlat.new()
	ns.bg_color = Color(0.17, 0.43, 0.91, 1.0) if primary else Color(0.925, 0.933, 0.941, 1.0)
	ns.border_color = Color(0.12, 0.34, 0.78, 1.0) if primary else Color(0.80, 0.82, 0.84, 1.0)
	ns.set_border_width_all(1)
	ns.set_corner_radius_all(6)
	ns.content_margin_left = 14.0
	ns.content_margin_right = 14.0
	ns.content_margin_top = 6.0
	ns.content_margin_bottom = 6.0
	var hs := ns.duplicate() as StyleBoxFlat
	hs.bg_color = ns.bg_color.darkened(0.08)
	b.add_theme_stylebox_override("normal", ns)
	b.add_theme_stylebox_override("hover", hs)
	b.add_theme_stylebox_override("pressed", hs)
	b.pressed.connect(on_click)
	return b
