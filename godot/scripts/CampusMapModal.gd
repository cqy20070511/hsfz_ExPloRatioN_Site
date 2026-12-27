class_name CampusMapModal
extends Control

signal site_selected(idx: int)
signal switch_to_floor_plan
signal closed

const CAMPUS_CENTER := Vector2(0.0, -35.0)
const CAMPUS_BASE_SPAN: float = 520.0
const CAMPUS_ATLAS_SPAN: float = 464.0

var _map_tex: Texture2D
var _font: Font
var _panel: PanelContainer
var _subtitle: Label
var _canvas: Control
var _search_edit: LineEdit
var _progress_label: Label
var _progress_bar: ProgressBar
var _site_list: VBoxContainer

var _sites: Array[Dictionary] = []
var _collected := PackedByteArray()
var _player_pos := Vector3.ZERO
var _player_yaw: float = 0.0

var _zoom: float = 1.0
var _pan := Vector2.ZERO
var _dragging: bool = false
var _press_pos := Vector2.ZERO
var _canvas_hover_pin: int = -1
var _list_hover_pin: int = -1
var _site_cards: Array[Button] = []


func setup(map_tex: Texture2D, font: Font) -> void:
	_map_tex = map_tex
	_font = font
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	# Dim backdrop (click outside closes)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.10, 0.13, 0.56)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			emit_signal("closed")
	)
	add_child(backdrop)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _make_paper_style())
	add_child(_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(root_vbox)

	# Title bar (deep teal #16444b)
	var header := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.086, 0.267, 0.294, 1.0)
	hsb.corner_radius_top_left = 10
	hsb.corner_radius_top_right = 10
	hsb.corner_radius_bottom_left = 6
	hsb.corner_radius_bottom_right = 6
	hsb.content_margin_left = 14.0
	hsb.content_margin_right = 10.0
	hsb.content_margin_top = 8.0
	hsb.content_margin_bottom = 8.0
	header.add_theme_stylebox_override("panel", hsb)
	root_vbox.add_child(header)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	header.add_child(hrow)

	var title := Label.new()
	title.text = "校园导览地图 · 华师附中石牌校区"
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(0.98, 0.97, 0.92))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(title)

	var btn_reset := _make_header_btn("重置缩放")
	btn_reset.pressed.connect(func() -> void:
		_zoom = 1.0
		_pan = Vector2.ZERO
		_canvas.queue_redraw()
	)
	hrow.add_child(btn_reset)

	var btn_plan := _make_header_btn("楼层图 (L)")
	btn_plan.pressed.connect(func() -> void: emit_signal("switch_to_floor_plan"))
	hrow.add_child(btn_plan)

	var btn_close := _make_header_btn("关闭")
	btn_close.pressed.connect(func() -> void: emit_signal("closed"))
	hrow.add_child(btn_close)

	_subtitle = Label.new()
	_subtitle.add_theme_font_size_override("font_size", 13)
	_subtitle.add_theme_color_override("font_color", Color(0.28, 0.42, 0.42))
	root_vbox.add_child(_subtitle)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(body)

	# Left interactive map canvas
	_canvas = Control.new()
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_stretch_ratio = 2.0
	_canvas.clip_contents = true
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_canvas)
	_canvas.gui_input.connect(_on_canvas_input)
	_canvas.mouse_exited.connect(func() -> void:
		_canvas_hover_pin = -1
		_canvas.tooltip_text = ""
		_canvas.queue_redraw()
	)
	body.add_child(_canvas)

	# Right sidebar
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(275, 0)
	side.add_theme_constant_override("separation", 8)
	body.add_child(side)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "搜索地点或副标题…"
	_search_edit.clear_button_enabled = true
	_search_edit.add_theme_stylebox_override("normal", _make_input_style())
	_search_edit.add_theme_color_override("font_color", Color(0.098, 0.239, 0.259))
	_search_edit.add_theme_color_override("font_placeholder_color", Color(0.45, 0.56, 0.56))
	_search_edit.text_changed.connect(func(_t: String) -> void: _rebuild_site_list())
	side.add_child(_search_edit)

	var prog_row := HBoxContainer.new()
	var pl := Label.new()
	pl.text = "足迹进度"
	pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pl.add_theme_font_size_override("font_size", 13)
	pl.add_theme_color_override("font_color", Color(0.098, 0.239, 0.259))
	prog_row.add_child(pl)

	_progress_label = Label.new()
	_progress_label.add_theme_font_size_override("font_size", 13)
	_progress_label.add_theme_color_override("font_color", Color(0.098, 0.459, 0.400))
	prog_row.add_child(_progress_label)
	side.add_child(prog_row)

	_progress_bar = ProgressBar.new()
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(0, 8)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.84, 0.89, 0.86)
	bg_sb.corner_radius_top_left = 4
	bg_sb.corner_radius_top_right = 4
	bg_sb.corner_radius_bottom_left = 4
	bg_sb.corner_radius_bottom_right = 4
	var fg_sb := StyleBoxFlat.new()
	fg_sb.bg_color = Color(0.098, 0.459, 0.400)
	fg_sb.corner_radius_top_left = 4
	fg_sb.corner_radius_top_right = 4
	fg_sb.corner_radius_bottom_left = 4
	fg_sb.corner_radius_bottom_right = 4
	_progress_bar.add_theme_stylebox_override("background", bg_sb)
	_progress_bar.add_theme_stylebox_override("fill", fg_sb)
	side.add_child(_progress_bar)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)

	_site_list = VBoxContainer.new()
	_site_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_site_list.add_theme_constant_override("separation", 5)
	scroll.add_child(_site_list)

	resized.connect(_layout_panel)
	_layout_panel()


func _layout_panel() -> void:
	if _panel == null:
		return
	var w := minf(980.0, size.x * 0.92)
	var h := minf(680.0, size.y * 0.88)
	_panel.position = (size - Vector2(w, h)) * 0.5
	_panel.size = Vector2(w, h)


func open_with_state(sites: Array[Dictionary], collected: PackedByteArray, pos: Vector3, yaw: float) -> void:
	_sites = sites
	_collected = collected
	_player_pos = pos
	_player_yaw = yaw
	_layout_panel()
	_update_progress()
	_rebuild_site_list()
	visible = true
	if _canvas != null:
		_canvas.queue_redraw()


func update_live_pose(pos: Vector3, yaw: float, collected: PackedByteArray) -> void:
	_player_pos = pos
	_player_yaw = yaw
	_collected = collected
	if visible:
		_update_progress()
		_canvas.queue_redraw()


func _update_progress() -> void:
	var done := 0
	for i in _collected.size():
		if _collected[i] != 0:
			done += 1
	var total := _sites.size()
	_subtitle.text = "点击编号或地点前往  ·  已收集 %d / %d 枚足迹  ·  滚轮缩放 / 拖拽平移" % [done, total]
	_progress_label.text = "%d / %d" % [done, total]
	_progress_bar.max_value = maxf(1.0, float(total))
	_progress_bar.value = float(done)


func _rebuild_site_list() -> void:
	for c in _site_list.get_children():
		c.queue_free()
	_site_cards.clear()
	var q := _search_edit.text.strip_edges().to_lower()
	for i in _sites.size():
		var s: Dictionary = _sites[i]
		var sname := str(s["name"])
		var sref := str(s["ref"])
		if not q.is_empty() and not sname.to_lower().contains(q) and not sref.to_lower().contains(q):
			continue
		var done := i < _collected.size() and _collected[i] != 0
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 42)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "%02d   %s  —  %s%s" % [i + 1, sname, sref, "  ✓" if done else ""]
		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_color_override("font_color", Color(0.098, 0.239, 0.259))
		btn.add_theme_color_override("font_hover_color", Color(0.075, 0.240, 0.267))
		var normal_sb := StyleBoxFlat.new()
		normal_sb.bg_color = Color(0.91, 0.96, 0.93) if done else Color.WHITE
		normal_sb.border_color = Color(0.84, 0.89, 0.86)
		normal_sb.set_border_width_all(1)
		normal_sb.set_corner_radius_all(8)
		normal_sb.content_margin_left = 10.0
		normal_sb.content_margin_right = 8.0
		var hov_sb := normal_sb.duplicate() as StyleBoxFlat
		hov_sb.bg_color = Color(0.831, 0.914, 0.867)
		hov_sb.border_color = Color(0.098, 0.459, 0.400)
		btn.add_theme_stylebox_override("normal", normal_sb)
		btn.add_theme_stylebox_override("hover", hov_sb)
		btn.add_theme_stylebox_override("pressed", hov_sb)
		var captured_idx := i
		btn.pressed.connect(func() -> void: emit_signal("site_selected", captured_idx))
		btn.mouse_entered.connect(func() -> void:
			_list_hover_pin = captured_idx
			_canvas.queue_redraw()
		)
		btn.mouse_exited.connect(func() -> void:
			if _list_hover_pin == captured_idx:
				_list_hover_pin = -1
				_canvas.queue_redraw()
		)
		_site_list.add_child(btn)
		_site_cards.append(btn)


func _compute_ppm() -> float:
	var side := minf(_canvas.size.x, _canvas.size.y)
	return (maxf(side, 100.0) / CAMPUS_ATLAS_SPAN) * _zoom


func _clamp_pan() -> void:
	var ppm := _compute_ppm()
	var base_half := CAMPUS_BASE_SPAN * 0.5
	var max_x := maxf(0.0, base_half - (_canvas.size.x * 0.5) / ppm)
	var max_z := maxf(0.0, base_half - (_canvas.size.y * 0.5) / ppm)
	_pan.x = clampf(_pan.x, -max_x, max_x)
	_pan.y = clampf(_pan.y, -max_z, max_z)


func _screen_to_world(sp: Vector2) -> Vector2:
	var ppm := _compute_ppm()
	var c := _canvas.size * 0.5
	return CAMPUS_CENTER + _pan + (sp - c) / ppm


func _world_to_screen(wx: float, wz: float) -> Vector2:
	var ppm := _compute_ppm()
	var c := _canvas.size * 0.5
	return c + (Vector2(wx, wz) - (CAMPUS_CENTER + _pan)) * ppm


func _on_canvas_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			var anchor := _screen_to_world(mb.position)
			_zoom = clampf(_zoom * 1.18, 1.0, 4.0)
			var ppm_after := _compute_ppm()
			_pan = anchor - CAMPUS_CENTER - (mb.position - _canvas.size * 0.5) / ppm_after
			_clamp_pan()
			_canvas.queue_redraw()
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			var anchor := _screen_to_world(mb.position)
			_zoom = clampf(_zoom / 1.18, 1.0, 4.0)
			var ppm_after := _compute_ppm()
			_pan = anchor - CAMPUS_CENTER - (mb.position - _canvas.size * 0.5) / ppm_after
			_clamp_pan()
			_canvas.queue_redraw()
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_press_pos = mb.position
			else:
				if _dragging and mb.position.distance_to(_press_pos) < 5.0 and _canvas_hover_pin >= 0:
					emit_signal("site_selected", _canvas_hover_pin)
				_dragging = false
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _dragging:
			var ppm := _compute_ppm()
			_pan -= mm.relative / ppm
			_clamp_pan()
			_canvas.queue_redraw()
		else:
			var best := -1
			var best_d := 16.0
			for i in _sites.size():
				var mxz: Vector2 = _sites[i]["map_xz"]
				var pt := _world_to_screen(mxz.x, mxz.y)
				var d := mm.position.distance_to(pt)
				if d < best_d:
					best_d = d
					best = i
			if best != _canvas_hover_pin:
				_canvas_hover_pin = best
				if best >= 0:
					var s: Dictionary = _sites[best]
					var done := best < _collected.size() and _collected[best] != 0
					_canvas.tooltip_text = "%d. %s · %s%s" % [best + 1, str(s["name"]), str(s["ref"]), "（已打卡）" if done else ""]
				else:
					_canvas.tooltip_text = ""
				_canvas.queue_redraw()


func _draw_canvas() -> void:
	var csz := _canvas.size
	_clamp_pan()
	_canvas.draw_rect(Rect2(Vector2.ZERO, csz), Color(0.890, 0.894, 0.831, 1.0))

	if _map_tex != null:
		var tl := _screen_to_world(Vector2.ZERO)
		var br := _screen_to_world(csz)
		var uv0 := Vector2(0.5 + (tl.x - CAMPUS_CENTER.x) / CAMPUS_BASE_SPAN, 0.5 + (tl.y - CAMPUS_CENTER.y) / CAMPUS_BASE_SPAN)
		var uv1 := Vector2(0.5 + (br.x - CAMPUS_CENTER.x) / CAMPUS_BASE_SPAN, 0.5 + (br.y - CAMPUS_CENTER.y) / CAMPUS_BASE_SPAN)
		var tex_sz := _map_tex.get_size()
		var src := Rect2(uv0 * tex_sz, (uv1 - uv0) * tex_sz)
		_canvas.draw_texture_rect_region(_map_tex, Rect2(Vector2.ZERO, csz), src)

	var hl_idx := _canvas_hover_pin if _canvas_hover_pin >= 0 else _list_hover_pin
	var base_r := clampf(10.0 + (_zoom - 1.0) * 2.2, 10.0, 14.5)
	for i in _sites.size():
		var s: Dictionary = _sites[i]
		var mxz: Vector2 = s["map_xz"]
		var pt := _world_to_screen(mxz.x, mxz.y)
		var done := i < _collected.size() and _collected[i] != 0
		var hl := (i == hl_idx)
		var r := (base_r + 3.0) if hl else base_r
		if hl:
			_canvas.draw_circle(pt, r + 4.5, Color(1.0, 0.839, 0.361, 0.55))
		_canvas.draw_circle(pt, r + 1.6, Color(1.0, 1.0, 1.0, 0.99))
		_canvas.draw_circle(pt, r, Color(0.098, 0.459, 0.400, 1.0) if done else Color(0.773, 0.455, 0.212, 1.0))
		if _font != null:
			var num_txt := str(i + 1)
			var fsz := 13 if hl else 11
			var tsz := _font.get_string_size(num_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
			_canvas.draw_string(_font, pt + Vector2(-tsz.x * 0.5, fsz * 0.36), num_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color.WHITE)

	var pp := _world_to_screen(_player_pos.x, _player_pos.z)
	MiniMapWidget._draw_player_arrow(_canvas, pp, _player_yaw, 1.15, true, Color(0.043, 0.298, 0.455, 1.0), Color(0.086, 0.345, 0.447, 0.20))

	# North arrow
	var nc := Vector2(28, 34)
	_canvas.draw_colored_polygon(PackedVector2Array([nc + Vector2(0, -20), nc + Vector2(-6, -7), nc + Vector2(6, -7)]), Color(0.192, 0.337, 0.341, 1.0))
	if _font != null:
		var nsz := _font.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		_canvas.draw_string(_font, nc + Vector2(-nsz.x * 0.5, 8), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.192, 0.337, 0.341, 1.0))

	# Zoom pill
	var zrect := Rect2(Vector2(csz.x - 56, csz.y - 30), Vector2(46, 22))
	var zsb := StyleBoxFlat.new()
	zsb.bg_color = Color(0.075, 0.180, 0.216, 0.78)
	zsb.set_corner_radius_all(8)
	_canvas.draw_style_box(zsb, zrect)
	if _font != null:
		var ztxt := "%.1fx" % _zoom
		var zsz := _font.get_string_size(ztxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		_canvas.draw_string(_font, zrect.position + Vector2((zrect.size.x - zsz.x) * 0.5, 15.5), ztxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.882, 0.604))

	_canvas.draw_rect(Rect2(Vector2.ZERO, csz), Color(0.714, 0.792, 0.761), false, 2.0)


func _make_paper_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.973, 0.969, 0.941, 0.985)
	sb.border_color = Color(0.750, 0.815, 0.785, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 14.0
	return sb


func _make_input_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.border_color = Color(0.75, 0.82, 0.79)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	return sb


func _make_header_btn(label: String) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", Color(0.98, 0.97, 0.92))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 1.0, 1.0, 0.14)
	sb.set_corner_radius_all(7)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	var hov := sb.duplicate() as StyleBoxFlat
	hov.bg_color = Color(1.0, 1.0, 1.0, 0.26)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	return btn
