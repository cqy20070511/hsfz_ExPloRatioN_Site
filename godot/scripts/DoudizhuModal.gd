class_name DoudizhuModal
extends Control

signal closed

const AI_THINK_DELAY: float = 0.55

# Fluent 2 Flat Dark tokens (no shadows, no custom shaders)
const COL_BG := Color(0.125, 0.125, 0.125, 1.0)         # #202020
const COL_BAR := Color(0.169, 0.169, 0.169, 1.0)        # #2b2b2b
const COL_TABLE := Color(0.141, 0.188, 0.161, 1.0)      # #243029 muted green-gray
const COL_CARD_SURF := Color(1.0, 1.0, 1.0, 0.05)       # #ffffff0d
const COL_CTRL_REST := Color(1.0, 1.0, 1.0, 0.08)       # #ffffff14
const COL_CTRL_HOVER := Color(1.0, 1.0, 1.0, 0.13)      # #ffffff21
const COL_CTRL_PRESS := Color(1.0, 1.0, 1.0, 0.05)      # #ffffff0c
const COL_CTRL_DISABLED := Color(1.0, 1.0, 1.0, 0.04)   # #ffffff0a
const COL_STROKE := Color(1.0, 1.0, 1.0, 0.10)          # #ffffff1a
const COL_STROKE_STRONG := Color(1.0, 1.0, 1.0, 0.13)   # #ffffff21

const COL_TEXT := Color(1.0, 1.0, 1.0, 1.0)
const COL_TEXT_SEC := Color(1.0, 1.0, 1.0, 0.78)        # #ffffffc7
const COL_TEXT_TER := Color(1.0, 1.0, 1.0, 0.54)        # #ffffff8a
const COL_TEXT_DIS := Color(1.0, 1.0, 1.0, 0.36)        # #ffffff5c

const COL_ACCENT := Color(0.376, 0.804, 1.0, 1.0)       # #60cdff (peasant / primary)
const COL_ACCENT_HOVER := Color(0.471, 0.839, 1.0, 1.0) # #78d6ff
const COL_ACCENT_PRESS := Color(0.298, 0.706, 0.910, 1.0) # #4cb4e8
const COL_LANDLORD := Color(1.0, 0.702, 0.341, 1.0)     # #ffb357 (landlord / bomb)
const COL_ALERT := Color(0.910, 0.325, 0.361, 1.0)      # #e8535c (<= 2 cards)

var engine: DoudizhuEngine = DoudizhuEngine.new()
var infer: DouzeroInference = DouzeroInference.new()

var content_root: Control
var suppress_exit_dispose: bool = false
var interaction_active: bool = true
var _font: Font
var _ui_font: Font
var _theme: Theme
var _backdrop: ColorRect
var _panel: PanelContainer
var _panel_sb: StyleBoxFlat
var _table_root: Control
var _table_ctrl: Control

var _role_group: ButtonGroup
var _role_btns: Array[Button] = []
var _mult_label: Label
var _counter_btn: Button
var _counter_bar: PanelContainer
var _counter_labels: Dictionary = {}

var _win_box: VBoxContainer
var _win_ll_label: Label
var _win_fm_label: Label
var _win_bar: ProgressBar
var _win_tween: Tween

var _msg_label: Label
var _action_row: HBoxContainer
var _play_btn: Button
var _pass_btn: Button
var _hint_btn: Button
var _clear_btn: Button

var _result_bar: PanelContainer
var _result_sb: StyleBoxFlat
var _overlay_title: Label
var _overlay_sub: Label

# Vector SVG textures
var _tex_spade: Texture2D
var _tex_heart: Texture2D
var _tex_club: Texture2D
var _tex_diamond: Texture2D
var _tex_joker: Texture2D
var _tex_hat_landlord: Texture2D
var _tex_hat_peasant: Texture2D
var _tex_card_back: Texture2D

# Cached flat StyleBoxes (zero shadow, zero per-frame allocations)
var _sb_card_normal: StyleBoxFlat
var _sb_card_hover: StyleBoxFlat
var _sb_card_selected: StyleBoxFlat
var _sb_card_mini: StyleBoxFlat
var _sb_tray: StyleBoxFlat
var _sb_speech_pill: StyleBoxFlat
var _sb_role_ll: StyleBoxFlat
var _sb_role_fm: StyleBoxFlat
var _sb_cnt_normal: StyleBoxFlat
var _sb_cnt_alert: StyleBoxFlat
var _sb_human_active: StyleBoxFlat
var _sb_human_idle: StyleBoxFlat
var _sb_win_tag_ll: StyleBoxFlat
var _sb_win_tag_fm: StyleBoxFlat
var _sb_rem_tag: StyleBoxFlat

var _initialized: bool = false
var _weights_ready: bool = false
var _embedded: bool = false
var _show_counter: bool = true
var _human_role: int = DoudizhuEngine.ROLE_LANDLORD
var _selected_indices: Array[int] = []
var _hover_card_idx: int = -1
var _dragging_select: bool = false
var _drag_last_idx: int = -1
var _ai_timer: float = 0.0
var _status_msg: String = ""

var _hand_rects: Array[Rect2] = []


func setup(font: Font) -> void:
	_font = font
	_ui_font = _create_ui_font()
	_load_textures()
	_init_styles()
	_theme = _build_fluent_theme()

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.0, 0.0, 0.0, 0.56)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)

	_panel = PanelContainer.new()
	content_root = _panel
	_panel.theme = _theme
	_panel_sb = _make_sb(COL_BG, COL_STROKE, 1, 8)
	_panel.add_theme_stylebox_override("panel", _panel_sb)
	add_child(_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 0)
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.add_child(root_vbox)

	# 1. Top Command Bar (40 px solid #2b2b2b)
	var top_bar := PanelContainer.new()
	top_bar.custom_minimum_size = Vector2(0, 40)
	var tb_sb := StyleBoxFlat.new()
	tb_sb.bg_color = COL_BAR
	tb_sb.border_color = Color(1.0, 1.0, 1.0, 0.08)
	tb_sb.border_width_bottom = 1
	tb_sb.content_margin_left = 14.0
	tb_sb.content_margin_right = 8.0
	tb_sb.content_margin_top = 0.0
	tb_sb.content_margin_bottom = 0.0
	top_bar.add_theme_stylebox_override("panel", tb_sb)
	root_vbox.add_child(top_bar)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	top_bar.add_child(hrow)

	var title := Label.new()
	title.text = "斗地主"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", COL_TEXT)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hrow.add_child(title)

	var vsep := ColorRect.new()
	vsep.custom_minimum_size = Vector2(1, 18)
	vsep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vsep.color = Color(1.0, 1.0, 1.0, 0.12)
	hrow.add_child(vsep)

	# Role segmented selector (ButtonGroup + 2 px bottom accent indicator)
	_role_group = ButtonGroup.new()
	_role_group.allow_unpress = false
	_role_btns.clear()
	var role_defs := [
		["地主", DoudizhuEngine.ROLE_LANDLORD],
		["下家", DoudizhuEngine.ROLE_DOWN],
		["上家", DoudizhuEngine.ROLE_UP],
	]
	for rd in role_defs:
		var lbl_txt := str(rd[0])
		var r_id := int(rd[1])
		var rb := _make_role_tab_btn(lbl_txt, r_id)
		_role_btns.append(rb)
		hrow.add_child(rb)

	# Multiplier flat tag
	var mult_tag := PanelContainer.new()
	var m_sb := _make_sb(Color(1.0, 0.702, 0.341, 0.15), Color(1.0, 0.702, 0.341, 0.34), 1, 4)
	m_sb.content_margin_left = 8.0
	m_sb.content_margin_right = 8.0
	m_sb.content_margin_top = 2.0
	m_sb.content_margin_bottom = 2.0
	mult_tag.add_theme_stylebox_override("panel", m_sb)
	mult_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(mult_tag)

	_mult_label = Label.new()
	_mult_label.text = "×1 倍"
	_mult_label.add_theme_font_size_override("font_size", 12)
	_mult_label.add_theme_color_override("font_color", COL_LANDLORD)
	mult_tag.add_child(_mult_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hrow.add_child(spacer)

	_counter_btn = _make_counter_toggle_btn()
	hrow.add_child(_counter_btn)

	var new_btn := _make_subtle_btn("新局", _start_new_match)
	new_btn.add_theme_font_size_override("font_size", 13)
	hrow.add_child(new_btn)

	var close_btn := _make_subtle_btn("×", func() -> void: emit_signal("closed"))
	close_btn.custom_minimum_size = Vector2(32, 28)
	close_btn.add_theme_font_size_override("font_size", 16)
	hrow.add_child(close_btn)

	# 2. Body Margin + Flat Tabletop Surface (#243029)
	var body_margin := MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 10)
	body_margin.add_theme_constant_override("margin_right", 10)
	body_margin.add_theme_constant_override("margin_top", 10)
	body_margin.add_theme_constant_override("margin_bottom", 10)
	body_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(body_margin)

	var table_panel := PanelContainer.new()
	var tp_sb := _make_sb(COL_TABLE, Color(1.0, 1.0, 1.0, 0.09), 1, 8)
	table_panel.add_theme_stylebox_override("panel", tp_sb)
	table_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_child(table_panel)

	_table_root = Control.new()
	_table_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_table_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_table_root.clip_contents = true
	_table_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_table_root.resized.connect(_layout_floating_controls)
	table_panel.add_child(_table_root)

	# Interactive card canvas
	_table_ctrl = Control.new()
	_table_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_table_ctrl.clip_contents = true
	_table_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	_table_ctrl.draw.connect(_draw_table)
	_table_ctrl.gui_input.connect(_on_table_gui_input)
	_table_ctrl.mouse_exited.connect(func() -> void:
		if _hover_card_idx != -1:
			_hover_card_idx = -1
			_table_ctrl.queue_redraw()
	)
	_table_root.add_child(_table_ctrl)

	# 3. Top-center Win-Rate (labels above built-in ProgressBar)
	_win_box = VBoxContainer.new()
	_win_box.add_theme_constant_override("separation", 4)
	_win_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_table_root.add_child(_win_box)

	var wlbl_row := HBoxContainer.new()
	wlbl_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win_box.add_child(wlbl_row)

	_win_ll_label = Label.new()
	_win_ll_label.text = "地主 50.0%"
	_win_ll_label.add_theme_font_size_override("font_size", 12)
	_win_ll_label.add_theme_color_override("font_color", COL_LANDLORD)
	wlbl_row.add_child(_win_ll_label)

	var w_sp := Control.new()
	w_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wlbl_row.add_child(w_sp)

	_win_fm_label = Label.new()
	_win_fm_label.text = "农民 50.0%"
	_win_fm_label.add_theme_font_size_override("font_size", 12)
	_win_fm_label.add_theme_color_override("font_color", COL_ACCENT)
	wlbl_row.add_child(_win_fm_label)

	_win_bar = ProgressBar.new()
	_win_bar.custom_minimum_size = Vector2(320, 6)
	_win_bar.min_value = 0.0
	_win_bar.max_value = 100.0
	_win_bar.value = 50.0
	_win_bar.show_percentage = false
	_win_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win_bar.add_theme_stylebox_override("background", _make_sb(COL_ACCENT, Color.TRANSPARENT, 0, 3))
	_win_bar.add_theme_stylebox_override("fill", _make_sb(COL_LANDLORD, Color.TRANSPARENT, 0, 3))
	_win_box.add_child(_win_bar)

	# 4. Collapsible flat card counter panel
	_counter_bar = PanelContainer.new()
	var csb := _make_sb(COL_CARD_SURF, COL_STROKE, 1, 6)
	csb.content_margin_left = 10.0
	csb.content_margin_right = 10.0
	csb.content_margin_top = 4.0
	csb.content_margin_bottom = 4.0
	_counter_bar.add_theme_stylebox_override("panel", csb)
	_counter_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_table_root.add_child(_counter_bar)

	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 3)
	crow.alignment = BoxContainer.ALIGNMENT_CENTER
	_counter_bar.add_child(crow)

	_counter_labels.clear()
	for r in DoudizhuRules.DISPLAY_RANKS_DESC:
		var box := VBoxContainer.new()
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.custom_minimum_size = Vector2(31, 0)
		box.add_theme_constant_override("separation", -1)
		crow.add_child(box)

		var rk := Label.new()
		rk.text = DoudizhuRules.rank_to_short(r)
		rk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rk.add_theme_font_size_override("font_size", 11)
		var rk_col := COL_LANDLORD if r == 30 else (COL_ACCENT if r == 20 else COL_TEXT_TER)
		rk.add_theme_color_override("font_color", rk_col)
		box.add_child(rk)

		var cnt_lbl := Label.new()
		cnt_lbl.text = "1" if r >= 20 else "4"
		cnt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cnt_lbl.add_theme_font_size_override("font_size", 13)
		cnt_lbl.add_theme_color_override("font_color", COL_TEXT)
		box.add_child(cnt_lbl)
		_counter_labels[r] = cnt_lbl

	# 5. Plain status text above action row (no capsule container)
	_msg_label = Label.new()
	_msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg_label.add_theme_font_size_override("font_size", 12)
	_msg_label.add_theme_color_override("font_color", COL_TEXT_SEC)
	_msg_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_msg_label.visible = false
	_table_root.add_child(_msg_label)

	# 6. Flat Fluent action buttons directly above human hand
	_action_row = HBoxContainer.new()
	_action_row.add_theme_constant_override("separation", 10)
	_action_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_table_root.add_child(_action_row)

	_clear_btn = _make_subtle_btn("重选", func() -> void:
		_selected_indices.clear()
		_refresh_ui()
	)
	_clear_btn.custom_minimum_size = Vector2(72, 34)
	_action_row.add_child(_clear_btn)

	_hint_btn = _make_std_btn("提示", _on_hint_pressed)
	_hint_btn.custom_minimum_size = Vector2(76, 34)
	_action_row.add_child(_hint_btn)

	_pass_btn = _make_std_btn("不出", _on_pass_pressed)
	_pass_btn.custom_minimum_size = Vector2(76, 34)
	_action_row.add_child(_pass_btn)

	_play_btn = _make_accent_btn("出牌", _on_play_pressed)
	_play_btn.custom_minimum_size = Vector2(92, 34)
	_action_row.add_child(_play_btn)

	# 7. Non-obstructing Flat Fluent result bar in the action slot (keeps all cards visible)
	_result_bar = PanelContainer.new()
	_result_sb = _make_sb(COL_BAR, COL_LANDLORD, 1, 6)
	_result_sb.content_margin_left = 16.0
	_result_sb.content_margin_right = 16.0
	_result_sb.content_margin_top = 8.0
	_result_sb.content_margin_bottom = 8.0
	_result_bar.add_theme_stylebox_override("panel", _result_sb)
	_result_bar.visible = false
	_table_root.add_child(_result_bar)

	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 12)
	res_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_result_bar.add_child(res_row)

	var res_txt_v := VBoxContainer.new()
	res_txt_v.add_theme_constant_override("separation", 1)
	res_txt_v.alignment = BoxContainer.ALIGNMENT_CENTER
	res_row.add_child(res_txt_v)

	_overlay_title = Label.new()
	_overlay_title.add_theme_font_size_override("font_size", 15)
	_overlay_title.add_theme_color_override("font_color", COL_TEXT)
	res_txt_v.add_child(_overlay_title)

	_overlay_sub = Label.new()
	_overlay_sub.add_theme_font_size_override("font_size", 12)
	_overlay_sub.add_theme_color_override("font_color", COL_TEXT_SEC)
	res_txt_v.add_child(_overlay_sub)

	var ov_retry := _make_accent_btn("再来一局", _start_new_match)
	ov_retry.custom_minimum_size = Vector2(96, 32)
	ov_retry.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	res_row.add_child(ov_retry)

	var ov_close := _make_std_btn("关闭", func() -> void: emit_signal("closed"))
	ov_close.custom_minimum_size = Vector2(72, 32)
	ov_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	res_row.add_child(ov_close)

	resized.connect(_apply_panel_layout)
	_apply_panel_layout()


func _create_ui_font() -> Font:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray([
		"Microsoft YaHei UI",
		"Segoe UI Variable",
		"Segoe UI",
		"Noto Sans CJK SC",
		"WenQuanYi Zen Hei",
		"PingFang SC",
		"Sans-Serif",
	])
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return sf


func _make_sb(bg: Color, border: Color, bw: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.shadow_size = 0
	return sb


func _build_fluent_theme() -> Theme:
	var th := Theme.new()
	th.default_font = _ui_font if _ui_font != null else _font
	th.default_font_size = 14

	var btn_norm := _make_sb(COL_CTRL_REST, Color(1.0, 1.0, 1.0, 0.12), 1, 4)
	btn_norm.content_margin_left = 14.0
	btn_norm.content_margin_right = 14.0
	btn_norm.content_margin_top = 5.0
	btn_norm.content_margin_bottom = 5.0

	var btn_hov := btn_norm.duplicate() as StyleBoxFlat
	btn_hov.bg_color = COL_CTRL_HOVER

	var btn_prs := btn_norm.duplicate() as StyleBoxFlat
	btn_prs.bg_color = COL_CTRL_PRESS
	btn_prs.border_color = Color(1.0, 1.0, 1.0, 0.08)

	var btn_dis := btn_norm.duplicate() as StyleBoxFlat
	btn_dis.bg_color = COL_CTRL_DISABLED
	btn_dis.border_color = Color(1.0, 1.0, 1.0, 0.06)

	th.set_stylebox("normal", "Button", btn_norm)
	th.set_stylebox("hover", "Button", btn_hov)
	th.set_stylebox("pressed", "Button", btn_prs)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_stylebox("disabled", "Button", btn_dis)
	th.set_color("font_color", "Button", COL_TEXT)
	th.set_color("font_hover_color", "Button", COL_TEXT)
	th.set_color("font_pressed_color", "Button", COL_TEXT_SEC)
	th.set_color("font_disabled_color", "Button", COL_TEXT_DIS)

	th.set_color("font_color", "Label", COL_TEXT)
	return th


func _make_role_tab_btn(txt: String, role_id: int) -> Button:
	var b := Button.new()
	b.text = txt
	b.toggle_mode = true
	b.button_group = _role_group
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(48, 36)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 13)
	b.set_meta("role_id", role_id)

	var norm := _make_sb(Color.TRANSPARENT, Color.TRANSPARENT, 0, 4)
	norm.content_margin_left = 10.0
	norm.content_margin_right = 10.0
	norm.content_margin_top = 4.0
	norm.content_margin_bottom = 4.0

	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = COL_CTRL_REST

	var prs := StyleBoxFlat.new()
	prs.bg_color = Color.TRANSPARENT
	prs.border_color = COL_ACCENT
	prs.border_width_bottom = 2
	prs.shadow_size = 0
	prs.content_margin_left = 10.0
	prs.content_margin_right = 10.0
	prs.content_margin_top = 4.0
	prs.content_margin_bottom = 4.0

	var hprs := prs.duplicate() as StyleBoxFlat
	hprs.bg_color = Color(1.0, 1.0, 1.0, 0.05)

	b.add_theme_stylebox_override("normal", norm)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", prs)
	b.add_theme_stylebox_override("hover_pressed", hprs)
	b.add_theme_color_override("font_color", COL_TEXT_SEC)
	b.add_theme_color_override("font_hover_color", COL_TEXT)
	b.add_theme_color_override("font_pressed_color", COL_ACCENT)
	b.add_theme_color_override("font_hover_pressed_color", COL_ACCENT)
	b.pressed.connect(func() -> void:
		if _human_role != role_id:
			_human_role = role_id
			_start_new_match()
	)
	return b


func _make_counter_toggle_btn() -> Button:
	var b := Button.new()
	b.text = "记牌器"
	b.toggle_mode = true
	b.button_pressed = _show_counter
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 28)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 13)

	var off_n := _make_sb(Color.TRANSPARENT, Color.TRANSPARENT, 0, 4)
	off_n.content_margin_left = 10.0
	off_n.content_margin_right = 10.0
	off_n.content_margin_top = 3.0
	off_n.content_margin_bottom = 3.0
	var off_h := off_n.duplicate() as StyleBoxFlat
	off_h.bg_color = COL_CTRL_REST

	var on_n := _make_sb(Color(0.376, 0.804, 1.0, 0.15), Color(0.376, 0.804, 1.0, 0.50), 1, 4)
	on_n.content_margin_left = 10.0
	on_n.content_margin_right = 10.0
	on_n.content_margin_top = 3.0
	on_n.content_margin_bottom = 3.0
	var on_h := on_n.duplicate() as StyleBoxFlat
	on_h.bg_color = Color(0.376, 0.804, 1.0, 0.22)

	b.add_theme_stylebox_override("normal", off_n)
	b.add_theme_stylebox_override("hover", off_h)
	b.add_theme_stylebox_override("pressed", on_n)
	b.add_theme_stylebox_override("hover_pressed", on_h)
	b.add_theme_color_override("font_color", COL_TEXT_SEC)
	b.add_theme_color_override("font_hover_color", COL_TEXT)
	b.add_theme_color_override("font_pressed_color", COL_ACCENT)
	b.add_theme_color_override("font_hover_pressed_color", COL_ACCENT)
	b.toggled.connect(func(pressed: bool) -> void:
		_show_counter = pressed
		if _counter_bar != null:
			_counter_bar.visible = _show_counter
	)
	return b


func _make_std_btn(txt: String, on_click: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_click)
	return b


func _make_subtle_btn(txt: String, on_click: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 28)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var ns := _make_sb(Color.TRANSPARENT, Color.TRANSPARENT, 0, 4)
	ns.content_margin_left = 10.0
	ns.content_margin_right = 10.0
	ns.content_margin_top = 4.0
	ns.content_margin_bottom = 4.0
	var hs := ns.duplicate() as StyleBoxFlat
	hs.bg_color = COL_CTRL_REST
	var ps := ns.duplicate() as StyleBoxFlat
	ps.bg_color = COL_CTRL_PRESS

	b.add_theme_stylebox_override("normal", ns)
	b.add_theme_stylebox_override("hover", hs)
	b.add_theme_stylebox_override("pressed", ps)
	b.add_theme_stylebox_override("disabled", ns)
	b.add_theme_color_override("font_color", COL_TEXT_SEC)
	b.add_theme_color_override("font_hover_color", COL_TEXT)
	b.add_theme_color_override("font_pressed_color", COL_TEXT_TER)
	b.add_theme_color_override("font_disabled_color", COL_TEXT_DIS)
	b.pressed.connect(on_click)
	return b


func _make_accent_btn(txt: String, on_click: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE

	var ns := _make_sb(COL_ACCENT, Color(1.0, 1.0, 1.0, 0.16), 1, 4)
	ns.content_margin_left = 16.0
	ns.content_margin_right = 16.0
	ns.content_margin_top = 5.0
	ns.content_margin_bottom = 5.0
	var hs := ns.duplicate() as StyleBoxFlat
	hs.bg_color = COL_ACCENT_HOVER
	var ps := ns.duplicate() as StyleBoxFlat
	ps.bg_color = COL_ACCENT_PRESS
	var ds := ns.duplicate() as StyleBoxFlat
	ds.bg_color = COL_CTRL_DISABLED
	ds.border_color = Color(1.0, 1.0, 1.0, 0.06)

	b.add_theme_stylebox_override("normal", ns)
	b.add_theme_stylebox_override("hover", hs)
	b.add_theme_stylebox_override("pressed", ps)
	b.add_theme_stylebox_override("disabled", ds)
	b.add_theme_color_override("font_color", Color(0.06, 0.06, 0.06))
	b.add_theme_color_override("font_hover_color", Color(0.04, 0.04, 0.04))
	b.add_theme_color_override("font_pressed_color", Color(0.08, 0.08, 0.08))
	b.add_theme_color_override("font_disabled_color", COL_TEXT_DIS)
	b.pressed.connect(on_click)
	return b


func _load_textures() -> void:
	_tex_spade = _load_svg_tex("res://ui/doudizhu/spade.svg")
	_tex_heart = _load_svg_tex("res://ui/doudizhu/heart.svg")
	_tex_club = _load_svg_tex("res://ui/doudizhu/club.svg")
	_tex_diamond = _load_svg_tex("res://ui/doudizhu/diamond.svg")
	_tex_joker = _load_svg_tex("res://ui/doudizhu/joker_crown.svg")
	_tex_hat_landlord = _load_svg_tex("res://ui/doudizhu/hat_landlord.svg")
	_tex_hat_peasant = _load_svg_tex("res://ui/doudizhu/hat_peasant.svg")
	_tex_card_back = _load_svg_tex("res://ui/doudizhu/card_back.svg")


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


func _init_styles() -> void:
	_sb_card_normal = _make_sb(Color(0.980, 0.976, 0.961, 1.0), Color(0.725, 0.753, 0.737, 1.0), 1, 6) # #faf9f5 / #b9c0bc
	_sb_card_hover = _make_sb(Color(1.0, 1.0, 1.0, 1.0), Color(0.588, 0.635, 0.616, 1.0), 1, 6) # #96a29d
	_sb_card_selected = _make_sb(Color(1.0, 1.0, 1.0, 1.0), COL_ACCENT, 2, 6)
	_sb_card_mini = _make_sb(Color(0.980, 0.976, 0.961, 1.0), Color(0.725, 0.753, 0.737, 1.0), 1, 4)

	_sb_tray = _make_sb(Color(1.0, 1.0, 1.0, 0.047), Color(1.0, 1.0, 1.0, 0.094), 1, 6)
	_sb_speech_pill = _make_sb(COL_BAR, Color(1.0, 1.0, 1.0, 0.14), 1, 4)
	_sb_role_ll = _make_sb(Color(1.0, 0.702, 0.341, 0.15), Color(1.0, 0.702, 0.341, 0.40), 1, 4)
	_sb_role_fm = _make_sb(Color(1.0, 1.0, 1.0, 0.06), Color(1.0, 1.0, 1.0, 0.13), 1, 4)
	_sb_cnt_normal = _make_sb(Color(0.125, 0.125, 0.125, 0.90), Color(1.0, 1.0, 1.0, 0.15), 1, 4)
	_sb_cnt_alert = _make_sb(COL_ALERT, Color(1.0, 1.0, 1.0, 0.35), 1, 4)
	_sb_human_active = _make_sb(Color(0.125, 0.125, 0.125, 0.85), COL_ACCENT, 2, 6)
	_sb_human_idle = _make_sb(Color(0.125, 0.125, 0.125, 0.72), Color(1.0, 1.0, 1.0, 0.13), 1, 6)
	_sb_win_tag_ll = _make_sb(Color(1.0, 0.702, 0.341, 0.18), Color(1.0, 0.702, 0.341, 0.55), 1, 4)
	_sb_win_tag_fm = _make_sb(Color(0.376, 0.804, 1.0, 0.18), Color(0.376, 0.804, 1.0, 0.55), 1, 4)
	_sb_rem_tag = _make_sb(Color(1.0, 1.0, 1.0, 0.08), Color(1.0, 1.0, 1.0, 0.13), 1, 4)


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
		_panel_sb.set_corner_radius_all(8)
		var w := minf(size.x * 0.95, 1380.0)
		var h := minf(size.y * 0.94, 860.0)
		_panel.position = (size - Vector2(w, h)) * 0.5
		_panel.size = Vector2(w, h)
	_layout_floating_controls()


func _layout_floating_controls() -> void:
	if _table_root == null or _win_box == null:
		return
	var sz := _table_root.size
	if sz.x < 100.0 or sz.y < 100.0:
		return

	var bcw := clampf(sz.x * 0.032, 34.0, 40.0)
	var bch := bcw * 1.38
	var wb_w := clampf(sz.x * 0.28, 280.0, 340.0)
	_win_bar.custom_minimum_size = Vector2(wb_w, 6.0)
	_win_box.reset_size()
	var wsz := _win_box.get_combined_minimum_size()
	_win_box.size = Vector2(wb_w, wsz.y)
	_win_box.position = Vector2((sz.x - wb_w) * 0.5, 12.0 + bch + 16.0)

	if _counter_bar != null:
		_counter_bar.reset_size()
		var csz := _counter_bar.get_combined_minimum_size()
		_counter_bar.size = csz
		_counter_bar.position = Vector2((sz.x - csz.x) * 0.5, _win_box.position.y + _win_box.size.y + 8.0)

	var cw := clampf(sz.x * 0.064, 58.0, 78.0)
	var ch := cw * 1.40
	var hand_top := sz.y - ch - 18.0
	var action_bottom := hand_top - 36.0

	if _action_row != null:
		var asz := _action_row.get_combined_minimum_size()
		_action_row.size = asz
		_action_row.position = Vector2((sz.x - asz.x) * 0.5, action_bottom - asz.y)

	if _result_bar != null:
		_result_bar.reset_size()
		var rsz := _result_bar.get_combined_minimum_size()
		_result_bar.size = rsz
		var res_y := (hand_top + 18.0) if (engine.game_over and (engine.hands[_human_role] as Array).is_empty()) else (action_bottom - rsz.y)
		_result_bar.position = Vector2((sz.x - rsz.x) * 0.5, res_y)

	if _msg_label != null and _action_row != null:
		var mw := minf(sz.x - 40.0, 420.0)
		_msg_label.size = Vector2(mw, 18.0)
		_msg_label.position = Vector2((sz.x - mw) * 0.5, _action_row.position.y - 24.0)


func _animate_win_rate(target_pct: float, immediate: bool = false) -> void:
	var pct := clampf(target_pct, 0.0, 100.0)
	if _win_ll_label != null:
		_win_ll_label.text = "地主 %.1f%%" % pct
	if _win_fm_label != null:
		_win_fm_label.text = "农民 %.1f%%" % (100.0 - pct)
	if _win_bar == null:
		return
	if _win_tween != null and _win_tween.is_valid():
		_win_tween.kill()
	if immediate or not is_inside_tree():
		_win_bar.value = pct
		return
	_win_tween = create_tween()
	_win_tween.set_trans(Tween.TRANS_CUBIC)
	_win_tween.set_ease(Tween.EASE_OUT)
	_win_tween.tween_property(_win_bar, "value", pct, 0.20)


func set_embedded_mode(embedded: bool) -> void:
	_embedded = embedded
	if _backdrop != null:
		_backdrop.visible = not embedded
	_apply_panel_layout()


func ensure_weights_loaded() -> void:
	if _weights_ready:
		return
	_weights_ready = infer.load_weights()
	if not _weights_ready:
		push_warning("[DoudizhuModal] DouZero weights unavailable")
		_status_msg = "AI 暂不可用"
		_refresh_ui(true)
		return
	if _initialized and not engine.game_over:
		engine.evaluate_current_turn(infer)
		_refresh_ui(false)


func open_game(load_ai: bool = true) -> void:
	visible = true
	if load_ai:
		ensure_weights_loaded()
	if not _initialized:
		_initialized = true
		_start_new_match()
	else:
		_refresh_ui(true)
	set_embedded_mode(_embedded)


func close_game() -> void:
	_dragging_select = false
	_hover_card_idx = -1
	visible = false


func dispose() -> void:
	if _win_tween != null and _win_tween.is_valid():
		_win_tween.kill()
	infer.dispose()
	_weights_ready = false


func _exit_tree() -> void:
	if not suppress_exit_dispose:
		dispose()


func _start_new_match() -> void:
	engine.new_game(_human_role)
	_selected_indices.clear()
	_hover_card_idx = -1
	_dragging_select = false
	_drag_last_idx = -1
	_ai_timer = AI_THINK_DELAY
	if _weights_ready and not engine.game_over:
		engine.evaluate_current_turn(infer)
	_status_msg = "轮到你出牌" if engine.acting_role == _human_role else ("%s 思考中" % DoudizhuEngine.ROLE_NAMES[engine.acting_role])
	_sync_role_tabs()
	_refresh_ui(true)


func _sync_role_tabs() -> void:
	for rb in _role_btns:
		var r_id := int(rb.get_meta("role_id"))
		rb.set_pressed_no_signal(r_id == _human_role)


func _process(delta: float) -> void:
	if not visible or not interaction_active or engine.game_over or not _weights_ready:
		return
	if engine.acting_role == _human_role:
		return
	_ai_timer -= delta
	if _ai_timer <= 0.0:
		_run_ai_turn()


func _run_ai_turn() -> void:
	var acting := engine.acting_role
	var ev := engine.evaluate_current_turn(infer)
	var act: Array[int] = ev["best_action"]
	engine.step_play(act)
	_ai_timer = AI_THINK_DELAY
	if engine.game_over:
		_status_msg = ""
	elif engine.acting_role == _human_role:
		_status_msg = "轮到你出牌"
	else:
		_status_msg = "%s %s" % [DoudizhuEngine.ROLE_NAMES[acting], ("不出" if act.is_empty() else "出牌")]
	_refresh_ui()


func _get_selected_ranks() -> Array[int]:
	var out: Array[int] = []
	var h: Array = engine.hands[_human_role]
	for idx in _selected_indices:
		if idx >= 0 and idx < h.size():
			out.append(int((h[idx] as Dictionary)["rank"]))
	out.sort()
	return out


func _on_play_pressed() -> void:
	if engine.game_over or engine.acting_role != _human_role:
		return
	var ranks := _get_selected_ranks()
	if not engine.is_action_legal(ranks):
		_status_msg = "所选牌型不合法或压不过上家"
		_refresh_ui()
		return
	engine.step_play(ranks, _selected_indices)
	_selected_indices.clear()
	_hover_card_idx = -1
	_ai_timer = AI_THINK_DELAY
	_status_msg = "" if engine.game_over else ("%s 思考中" % DoudizhuEngine.ROLE_NAMES[engine.acting_role])
	_refresh_ui()


func _on_pass_pressed() -> void:
	if engine.game_over or engine.acting_role != _human_role:
		return
	if engine.get_last_move().is_empty():
		return
	var empty_mv: Array[int] = []
	engine.step_play(empty_mv)
	_selected_indices.clear()
	_hover_card_idx = -1
	_ai_timer = AI_THINK_DELAY
	_status_msg = ""
	_refresh_ui()


func _on_hint_pressed() -> void:
	if engine.game_over or engine.acting_role != _human_role or not _weights_ready:
		return
	var ev := engine.evaluate_current_turn(infer)
	var best: Array[int] = ev["best_action"]
	_selected_indices.clear()
	if best.is_empty():
		_status_msg = "建议不出"
		_refresh_ui()
		return
	var h: Array = engine.hands[_human_role]
	var used: Dictionary = {}
	for r in best:
		for i in range(h.size()):
			if not used.has(i) and int((h[i] as Dictionary)["rank"]) == r:
				used[i] = true
				_selected_indices.append(i)
				break
	_status_msg = ""
	_refresh_ui()


func _on_table_gui_input(event: InputEvent) -> void:
	if engine.game_over or engine.acting_role != _human_role:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_selected_indices.clear()
			_dragging_select = false
			_refresh_ui()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var hit := _hit_test_hand(mb.position)
				if hit >= 0:
					_toggle_card_idx(hit)
					_dragging_select = true
					_drag_last_idx = hit
					_refresh_ui()
			else:
				_dragging_select = false
				_drag_last_idx = -1
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var hit := _hit_test_hand(mm.position)
		var dirty := false
		if hit != _hover_card_idx:
			_hover_card_idx = hit
			dirty = true
		if _dragging_select and hit >= 0 and hit != _drag_last_idx:
			_toggle_card_idx(hit)
			_drag_last_idx = hit
			dirty = true
		if dirty:
			_refresh_ui()


func _toggle_card_idx(idx: int) -> void:
	var pos := _selected_indices.find(idx)
	if pos >= 0:
		_selected_indices.remove_at(pos)
	else:
		_selected_indices.append(idx)


func _hit_test_hand(pt: Vector2) -> int:
	for i in range(_hand_rects.size() - 1, -1, -1):
		if _hand_rects[i].has_point(pt):
			return i
	return -1


func _refresh_ui(immediate_wp: bool = false) -> void:
	var counts := engine.get_remaining_counts(_human_role)
	for r in DoudizhuRules.DISPLAY_RANKS_DESC:
		var lbl: Label = _counter_labels[r]
		var v := int(counts.get(r, 0))
		lbl.text = str(v)
		if v == 0:
			lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.28))
		elif v == 4 and r < 20:
			lbl.add_theme_color_override("font_color", COL_LANDLORD)
		else:
			lbl.add_theme_color_override("font_color", COL_TEXT)

	_mult_label.text = "×%d 倍" % engine.get_multiplier()
	_msg_label.text = _status_msg
	_msg_label.visible = (not _status_msg.is_empty()) and (not engine.game_over)
	_animate_win_rate(engine.landlord_win_rate * 100.0, immediate_wp)

	var is_my_turn := (not engine.game_over and engine.acting_role == _human_role)
	var can_pass := is_my_turn and (not engine.get_last_move().is_empty())
	var can_play := is_my_turn and (not _selected_indices.is_empty()) and engine.is_action_legal(_get_selected_ranks())
	_play_btn.disabled = not can_play
	_pass_btn.disabled = not can_pass
	_hint_btn.disabled = not is_my_turn or not _weights_ready
	_clear_btn.disabled = not is_my_turn or _selected_indices.is_empty()
	_action_row.visible = not engine.game_over

	if engine.game_over:
		_result_bar.visible = true
		var ll_win := (engine.winner_side == 0)
		var you_win := (ll_win and _human_role == DoudizhuEngine.ROLE_LANDLORD) or ((not ll_win) and _human_role != DoudizhuEngine.ROLE_LANDLORD)
		_result_sb.border_color = COL_LANDLORD if ll_win else COL_ACCENT
		_overlay_title.text = ("胜利 · " if you_win else "惜败 · ") + ("地主胜" if ll_win else "农民胜")
		_overlay_sub.text = "炸弹 %d · ×%d 倍 · 胜方尾牌与余牌已展示" % [engine.bomb_num, engine.get_multiplier()]
	else:
		_result_bar.visible = false

	_layout_floating_controls()
	_table_ctrl.queue_redraw()


func _draw_table() -> void:
	var sz := _table_ctrl.size
	var ci := _table_ctrl.get_canvas_item()
	var f: Font = _ui_font if _ui_font != null else (_font if _font != null else ThemeDB.fallback_font)

	# 1. Three landlord bottom cards tray at top center
	var bcw := clampf(sz.x * 0.032, 34.0, 40.0)
	var bch := bcw * 1.38
	var gap := 6.0
	var three_w := bcw * 3.0 + gap * 2.0
	var top_x := (sz.x - three_w) * 0.5
	var tray := Rect2(top_x - 8.0, 12.0, three_w + 16.0, bch + 10.0)
	_sb_tray.draw(ci, tray)
	for i in range(engine.three_landlord_cards.size()):
		var cd: Dictionary = engine.three_landlord_cards[i]
		_draw_card(Rect2(top_x + float(i) * (bcw + gap), 17.0, bcw, bch), int(cd["rank"]), int(cd["suit"]), false, false, true, true)

	# 2. Left & Right AI seats
	var seat_y := maxf(166.0, sz.y * 0.29)
	var left_role := engine.get_left_seat_role()
	var right_role := engine.get_right_seat_role()
	_draw_ai_seat(left_role, Vector2(26.0, seat_y), true, sz, f)
	_draw_ai_seat(right_role, Vector2(sz.x - 166.0, seat_y), false, sz, f)

	# 3. Human last played row in center table
	var cw := clampf(sz.x * 0.064, 58.0, 78.0)
	var ch := cw * 1.40
	var hand_top := sz.y - ch - 18.0
	var action_bottom := hand_top - 36.0
	var play_y := clampf(sz.y * 0.44, 175.0, action_bottom - 148.0)

	var my_last: Array[int] = engine.last_move_by_role[_human_role]
	var my_won := engine.game_over and (engine.hands[_human_role] as Array).is_empty()
	if not engine.action_seq.is_empty():
		var played_w := clampf(sz.x * 0.036, 36.0, 44.0)
		if my_won and not my_last.is_empty():
			_draw_seat_tag(Vector2(sz.x * 0.5, play_y - 16.0), "胜出", true, _human_role == DoudizhuEngine.ROLE_LANDLORD, HORIZONTAL_ALIGNMENT_CENTER, f)
			_draw_played_row(my_last, sz.x * 0.5, play_y, HORIZONTAL_ALIGNMENT_CENTER, played_w)
		else:
			var show_my_pass := my_last.is_empty() and _has_role_acted(_human_role)
			if show_my_pass and engine.acting_role != _human_role and not engine.game_over:
				_draw_speech_pill(Vector2(sz.x * 0.5, play_y + 26.0), "不出", f)
			elif not my_last.is_empty():
				_draw_played_row(my_last, sz.x * 0.5, play_y, HORIZONTAL_ALIGNMENT_CENTER, played_w)

	# 4. Human role badge bottom-left (cached flat StyleBox)
	var human_active := (not engine.game_over and engine.acting_role == _human_role)
	var hbadge := Rect2(20.0, sz.y - 60.0, 124.0, 40.0)
	var hb_sb: StyleBoxFlat = _sb_human_active if human_active else _sb_human_idle
	hb_sb.draw(ci, hbadge)
	var my_hat := _tex_hat_landlord if _human_role == DoudizhuEngine.ROLE_LANDLORD else _tex_hat_peasant
	if my_hat != null:
		_table_ctrl.draw_texture_rect(my_hat, Rect2(hbadge.position.x + 8.0, hbadge.position.y + 6.0, 28.0, 28.0), false)
	var my_label := "你 · %s" % ("地主" if _human_role == DoudizhuEngine.ROLE_LANDLORD else "农民")
	_table_ctrl.draw_string(f, Vector2(hbadge.position.x + 40.0, hbadge.position.y + 25.0), my_label, HORIZONTAL_ALIGNMENT_LEFT, 80.0, 13, COL_TEXT)

	# 5. Human fanned hand at bottom
	_hand_rects.clear()
	var h: Array = engine.hands[_human_role]
	var n := h.size()
	if n > 0:
		var max_span := sz.x - 190.0 - cw
		var step := minf(cw * 0.52, max_span / float(maxi(1, n - 1))) if n > 1 else cw
		var total_w := cw + step * float(maxi(0, n - 1))
		var start_x := (sz.x - total_w) * 0.5
		for i in range(n):
			var cd: Dictionary = h[i]
			var sel := _selected_indices.has(i)
			var hov := (i == _hover_card_idx and not sel and engine.acting_role == _human_role and not engine.game_over)
			var lift := 22.0 if sel else (4.0 if hov else 0.0)
			var rect := Rect2(start_x + float(i) * step, hand_top - lift, cw, ch)
			_hand_rects.append(rect)
			_draw_card(rect, int(cd["rank"]), int(cd["suit"]), sel, hov, false, i == n - 1)


func _draw_ai_seat(role_id: int, pos: Vector2, is_left: bool, sz: Vector2, f: Font) -> void:
	var ci := _table_ctrl.get_canvas_item()
	var active := (not engine.game_over and engine.acting_role == role_id)
	var is_ll := (role_id == DoudizhuEngine.ROLE_LANDLORD)
	var left_cnt := (engine.hands[role_id] as Array).size()

	var avatar_r := 27.0
	var avatar_center := Vector2(pos.x + (avatar_r if is_left else (140.0 - avatar_r)), pos.y + avatar_r + 2.0)

	# Static turn ring (zero animation)
	if active:
		_table_ctrl.draw_arc(avatar_center, avatar_r + 2.5, 0.0, TAU, 36, COL_ACCENT, 2.5, true)
	else:
		_table_ctrl.draw_arc(avatar_center, avatar_r + 1.0, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.17), 1.5, true)

	_table_ctrl.draw_circle(avatar_center, avatar_r, Color(0.106, 0.141, 0.122, 1.0))
	var hat_tex := _tex_hat_landlord if is_ll else _tex_hat_peasant
	if hat_tex != null:
		_table_ctrl.draw_texture_rect(hat_tex, Rect2(avatar_center - Vector2(19, 19), Vector2(38, 38)), false)

	# Cached role pill beneath avatar
	var np := Rect2(avatar_center.x - 32.0, avatar_center.y + avatar_r + 7.0, 64.0, 20.0)
	var np_sb: StyleBoxFlat = _sb_role_ll if is_ll else _sb_role_fm
	np_sb.draw(ci, np)
	var role_short := "地主" if is_ll else ("下家" if role_id == DoudizhuEngine.ROLE_DOWN else "上家")
	_table_ctrl.draw_string(f, Vector2(np.position.x, np.position.y + 14.5), role_short, HORIZONTAL_ALIGNMENT_CENTER, np.size.x, 12, COL_LANDLORD if is_ll else COL_TEXT_SEC)

	# Stacked flat card-backs + cached count badge
	var back_w := 38.0
	var back_h := 53.0
	var stack_x := (avatar_center.x + avatar_r + 14.0) if is_left else (avatar_center.x - avatar_r - 14.0 - back_w - 8.0)
	var stack_y := pos.y + 4.0
	if left_cnt > 0 and _tex_card_back != null:
		var layers := mini(3, left_cnt)
		for li in range(layers):
			var lr := Rect2(stack_x + float(li) * 4.0, stack_y + float(li) * 1.5, back_w, back_h)
			_sb_card_mini.draw(ci, lr)
			_table_ctrl.draw_texture_rect(_tex_card_back, lr, false)

		var alert := (left_cnt <= 2)
		var badge_c := Vector2(stack_x + float(layers - 1) * 4.0 + back_w * 0.5, stack_y + float(layers - 1) * 1.5 + back_h * 0.5)
		var cnt_r := Rect2(badge_c - Vector2(14, 11), Vector2(28, 22))
		var csb: StyleBoxFlat = _sb_cnt_alert if alert else _sb_cnt_normal
		csb.draw(ci, cnt_r)
		_table_ctrl.draw_string(f, Vector2(cnt_r.position.x, cnt_r.position.y + 15.5), str(left_cnt), HORIZONTAL_ALIGNMENT_CENTER, cnt_r.size.x, 12, COL_TEXT)

	if active:
		var tx := avatar_center.x - 32.0
		_table_ctrl.draw_string(f, Vector2(tx, np.position.y + 36.0), "思考中", HORIZONTAL_ALIGNMENT_CENTER, 64.0, 12, COL_ACCENT)

	# Played cards OR winner's final play / loser's remaining hand on game over
	var play_w := clampf(sz.x * 0.034, 34.0, 42.0)
	var play_anchor_x := (pos.x + 154.0) if is_left else (pos.x - 14.0)
	var align_mode := HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
	if engine.game_over:
		var rem: Array = engine.hands[role_id]
		var rem_ranks: Array[int] = []
		for cv in rem:
			rem_ranks.append(int((cv as Dictionary)["rank"]))
		if rem_ranks.is_empty():
			var win_mv: Array[int] = engine.last_move_by_role[role_id]
			if not win_mv.is_empty():
				_draw_seat_tag(Vector2(play_anchor_x, pos.y - 16.0), "胜出", true, is_ll, align_mode, f)
				_draw_played_row(win_mv, play_anchor_x, pos.y + 4.0, align_mode, play_w)
		else:
			_draw_seat_tag(Vector2(play_anchor_x, pos.y - 16.0), "余牌 %d" % rem_ranks.size(), false, is_ll, align_mode, f)
			_draw_played_row(rem_ranks, play_anchor_x, pos.y + 4.0, align_mode, play_w * 0.88)
	else:
		var mv: Array[int] = engine.last_move_by_role[role_id]
		if mv.is_empty() and _has_role_acted(role_id) and engine.acting_role != role_id:
			_draw_speech_pill(Vector2(play_anchor_x + (32.0 if is_left else -32.0), pos.y + 30.0), "不出", f)
		elif not mv.is_empty():
			_draw_played_row(mv, play_anchor_x, pos.y + 4.0, align_mode, play_w)


func _has_role_acted(role_id: int) -> bool:
	var first_idx := 0 if role_id == DoudizhuEngine.ROLE_LANDLORD else (1 if role_id == DoudizhuEngine.ROLE_DOWN else 2)
	return engine.action_seq.size() > first_idx


func _draw_speech_pill(center: Vector2, txt: String, f: Font) -> void:
	var r := Rect2(center - Vector2(30, 13), Vector2(60, 26))
	_sb_speech_pill.draw(_table_ctrl.get_canvas_item(), r)
	_table_ctrl.draw_string(f, Vector2(r.position.x, r.position.y + 17.5), txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 12, COL_TEXT_SEC)


func _draw_seat_tag(anchor: Vector2, txt: String, is_winner: bool, is_ll: bool, align: int, f: Font) -> void:
	var tw := 46.0 if is_winner else 54.0
	var th := 18.0
	var tx := anchor.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		tx = anchor.x - tw * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		tx = anchor.x - tw
	var r := Rect2(tx, anchor.y - 2.0, tw, th)
	var sb: StyleBoxFlat = (_sb_win_tag_ll if is_ll else _sb_win_tag_fm) if is_winner else _sb_rem_tag
	sb.draw(_table_ctrl.get_canvas_item(), r)
	var col := (COL_LANDLORD if is_ll else COL_ACCENT) if is_winner else COL_TEXT_TER
	_table_ctrl.draw_string(f, Vector2(r.position.x, r.position.y + 13.0), txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 11, col)


func _draw_played_row(ranks: Array[int], anchor_x: float, top_y: float, align: int, cw: float) -> void:
	var sorted: Array[int] = ranks.duplicate()
	sorted.sort()
	sorted.reverse()
	var n := sorted.size()
	if n == 0:
		return
	var ch := cw * 1.40
	var step := minf(cw * 0.56, 28.0)
	var total_w := cw + step * float(n - 1)
	var start_x := anchor_x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		start_x = anchor_x - total_w * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		start_x = anchor_x - total_w
	for i in range(n):
		var rk := sorted[i]
		var suit := 5 if rk == 30 else (4 if rk == 20 else (i % 4))
		_draw_card(Rect2(start_x + float(i) * step, top_y, cw, ch), rk, suit, false, false, true, i == n - 1)


func _suit_tex(suit: int) -> Texture2D:
	match suit:
		0: return _tex_spade
		1: return _tex_heart
		2: return _tex_club
		3: return _tex_diamond
		_: return _tex_joker


func _draw_card(r: Rect2, rank: int, suit: int, selected: bool, hovered: bool, mini: bool, show_center: bool = true) -> void:
	var ci := _table_ctrl.get_canvas_item()
	var f: Font = _ui_font if _ui_font != null else (_font if _font != null else ThemeDB.fallback_font)
	var sb: StyleBoxFlat = _sb_card_mini if mini else (_sb_card_selected if selected else (_sb_card_hover if hovered else _sb_card_normal))
	sb.draw(ci, r)

	var is_red := (suit == 1 or suit == 3 or rank == 30)
	var ink := Color(0.784, 0.118, 0.157, 1.0) if is_red else (Color(0.141, 0.212, 0.290, 1.0) if rank == 20 else Color(0.102, 0.125, 0.157, 1.0))

	if rank >= 20:
		if mini:
			var short_j := "大" if rank == 30 else "小"
			var fs_j := maxi(10, int(roundf(r.size.x * 0.34)))
			_table_ctrl.draw_string(f, Vector2(r.position.x + 3.0, r.position.y + float(fs_j) + 2.0), short_j, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 6.0, fs_j, ink)
			if _tex_joker != null:
				var jsz := r.size.x * 0.48
				_table_ctrl.draw_texture_rect(_tex_joker, Rect2(r.position.x + (r.size.x - jsz) * 0.5, r.position.y + r.size.y * 0.42, jsz, jsz), false, ink)
		else:
			var letters: Array[String] = ["J", "O", "K", "E", "R"]
			var lfs := maxi(8, int(roundf(r.size.x * 0.165)))
			var ly := r.position.y + float(lfs) + 5.0
			for ch_s in letters:
				_table_ctrl.draw_string(f, Vector2(r.position.x + 4.0, ly), ch_s, HORIZONTAL_ALIGNMENT_CENTER, 14.0, lfs, ink)
				ly += float(lfs) * 0.96
			if show_center and _tex_joker != null:
				var jsz := r.size.x * 0.50
				_table_ctrl.draw_texture_rect(_tex_joker, Rect2(r.position.x + r.size.x * 0.34, r.position.y + r.size.y * 0.36, jsz, jsz), false, ink)
		return

	var txt := DoudizhuRules.rank_to_label(rank)
	var base_fs := maxi(11, int(roundf(r.size.x * (0.37 if mini else 0.31))))
	var fs := int(roundf(float(base_fs) * (0.82 if rank == 10 else 1.0)))
	var tx := r.position.x + (3.5 if mini else 5.0)
	_table_ctrl.draw_string(f, Vector2(tx, r.position.y + float(base_fs) + (2.0 if mini else 3.0)), txt, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 6.0, fs, ink)

	var stex := _suit_tex(suit)
	if stex != null:
		var small_sz := r.size.x * (0.30 if mini else 0.25)
		var sx := r.position.x + (5.0 if mini else 6.0)
		var sy := r.position.y + float(base_fs) + (5.0 if mini else 7.0)
		_table_ctrl.draw_texture_rect(stex, Rect2(sx, sy, small_sz, small_sz), false, ink)
		if show_center and not mini:
			var big_sz := r.size.x * 0.44
			_table_ctrl.draw_texture_rect(stex, Rect2(r.position.x + (r.size.x - big_sz) * 0.58, r.position.y + r.size.y * 0.46, big_sz, big_sz), false, Color(ink.r, ink.g, ink.b, 0.92))
