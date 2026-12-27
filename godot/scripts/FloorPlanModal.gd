class_name FloorPlanModal
extends Control

signal room_selected(side: int, bay_index: int, floor_num: int)
signal switch_to_campus_map
signal closed

const PLAN_WORLD_W: float = 142.0
const PLAN_WORLD_H: float = 98.0
const PLAN_ORIGIN_U: float = 0.5
const PLAN_ORIGIN_V: float = 0.393

var _plan_textures: Array[Texture2D] = []
var _font: Font
var _panel: PanelContainer
var _floor_btns: Array[Button] = []
var _hint_label: Label
var _canvas: Control

var _selected_floor: int = 2
var _rooms: Array[Dictionary] = []
var _player_pos := Vector3.ZERO
var _player_yaw: float = 0.0
var _hover_room: Dictionary = {}
var _hover_side: int = 1
var _hover_bay: int = -1


func setup(font: Font) -> void:
	_font = font
	_plan_textures.clear()
	for f in range(1, 7):
		var path := "res://assets/ui/plan_%df.png" % f
		_plan_textures.append(load(path) as Texture2D if ResourceLoader.exists(path) else null)

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.10, 0.13, 0.56)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			emit_signal("closed")
	)
	add_child(backdrop)

	_panel = PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.973, 0.969, 0.941, 0.985)
	psb.border_color = Color(0.750, 0.815, 0.785, 1.0)
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(14)
	psb.content_margin_left = 16.0
	psb.content_margin_right = 16.0
	psb.content_margin_top = 12.0
	psb.content_margin_bottom = 14.0
	_panel.add_theme_stylebox_override("panel", psb)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	# Title bar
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
	vbox.add_child(header)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	header.add_child(hrow)

	var title := Label.new()
	title.text = "教学区楼层图 · 修业楼 / 致知楼"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(0.98, 0.97, 0.92))
	hrow.add_child(title)

	var btn_map := _make_header_btn("全校地图 (M)")
	btn_map.pressed.connect(func() -> void: emit_signal("switch_to_campus_map"))
	hrow.add_child(btn_map)

	var btn_close := _make_header_btn("关闭")
	btn_close.pressed.connect(func() -> void: emit_signal("closed"))
	hrow.add_child(btn_close)

	# Floor tabs 1F..6F
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	vbox.add_child(tab_row)
	_floor_btns.clear()
	for f in range(1, 7):
		var fb := Button.new()
		fb.text = "%dF" % f
		fb.custom_minimum_size = Vector2(56, 30)
		fb.add_theme_font_size_override("font_size", 13)
		var fl_num := f
		fb.pressed.connect(func() -> void: set_floor(fl_num))
		tab_row.add_child(fb)
		_floor_btns.append(fb)

	_hint_label = Label.new()
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.add_theme_color_override("font_color", Color(0.32, 0.45, 0.45))
	vbox.add_child(_hint_label)

	_canvas = Control.new()
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_canvas)
	_canvas.gui_input.connect(_on_canvas_input)
	_canvas.mouse_exited.connect(func() -> void:
		_hover_bay = -1
		_hover_room = {}
		_canvas.tooltip_text = ""
		_canvas.queue_redraw()
	)
	vbox.add_child(_canvas)

	resized.connect(_layout_panel)
	_layout_panel()
	_refresh_tabs()


func _layout_panel() -> void:
	if _panel == null:
		return
	var w := minf(1000.0, size.x * 0.92)
	var h := minf(720.0, size.y * 0.90)
	_panel.position = (size - Vector2(w, h)) * 0.5
	_panel.size = Vector2(w, h)


func set_floor(fl: int) -> void:
	_selected_floor = clampi(fl, 1, 6)
	_hover_bay = -1
	_hover_room = {}
	_refresh_tabs()
	if _canvas != null:
		_canvas.queue_redraw()


func _refresh_tabs() -> void:
	for i in _floor_btns.size():
		var active := (i + 1 == _selected_floor)
		var btn := _floor_btns[i]
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.078, 0.361, 0.333) if active else Color(0.890, 0.922, 0.898)
		sb.set_corner_radius_all(8)
		var hov := sb.duplicate() as StyleBoxFlat
		hov.bg_color = Color(0.098, 0.425, 0.392) if active else Color(0.800, 0.886, 0.847)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", hov)
		btn.add_theme_stylebox_override("pressed", hov)
		btn.add_theme_color_override("font_color", Color(1.0, 0.969, 0.867) if active else Color(0.098, 0.239, 0.259))
	if _hint_label != null:
		_hint_label.text = "点击任意教室编号进入 · 北侧斜切角的粉色半圆是小阳台，05 靠聚清园" if _selected_floor > 1 else "一层 · 北端斜梯与南端电梯厅 · 切换 2F 至 6F 查看并点击进入教室"


func open_with_state(floor_num: int, rooms: Array[Dictionary], pos: Vector3, yaw: float) -> void:
	_rooms = rooms
	_player_pos = pos
	_player_yaw = yaw
	set_floor(floor_num)
	_layout_panel()
	visible = true
	_canvas.queue_redraw()


func update_live_pose(pos: Vector3, yaw: float) -> void:
	_player_pos = pos
	_player_yaw = yaw
	if visible:
		_canvas.queue_redraw()


func _compute_draw_rect() -> Rect2:
	var avail := _canvas.size
	var aspect := PLAN_WORLD_W / PLAN_WORLD_H
	var w := avail.x
	var h := w / aspect
	if h > avail.y:
		h = avail.y
		w = h * aspect
	return Rect2((avail - Vector2(w, h)) * 0.5, Vector2(w, h))


func _world_to_screen(r: Rect2, wx: float, wz: float) -> Vector2:
	var u := PLAN_ORIGIN_U + wx / PLAN_WORLD_W
	var v := PLAN_ORIGIN_V + wz / PLAN_WORLD_H
	return r.position + Vector2(u * r.size.x, v * r.size.y)


func _on_canvas_input(ev: InputEvent) -> void:
	var r := _compute_draw_rect()
	if ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _selected_floor <= 1 or not r.has_point(mm.position):
			_hover_bay = -1
			_hover_room = {}
			_canvas.tooltip_text = ""
			_canvas.queue_redraw()
			return
		var u := (mm.position.x - r.position.x) / r.size.x
		var v := (mm.position.y - r.position.y) / r.size.y
		var wx := (u - PLAN_ORIGIN_U) * PLAN_WORLD_W
		var wz := (v - PLAN_ORIGIN_V) * PLAN_WORLD_H
		var bay := SceneData.find_teaching_room_at(wx, wz)
		var side := 1 if wx >= 0.0 else -1
		if bay != _hover_bay or side != _hover_side:
			_hover_bay = bay
			_hover_side = side
			_hover_room = {}
			if bay >= 0:
				for rm in _rooms:
					if int(rm["side"]) == side and int(rm["bay_index"]) == bay:
						_hover_room = rm
						break
			if not _hover_room.is_empty():
				var labels: PackedStringArray = _hover_room["class_labels"]
				var cls := labels[_selected_floor - 2]
				var wing := "东" if side > 0 else "西"
				var num := _selected_floor * 100 + bay + 1
				_canvas.tooltip_text = "点击进入 %s %d%s" % [wing, num, "" if cls.is_empty() else (" · " + cls)]
			else:
				_canvas.tooltip_text = ""
			_canvas.queue_redraw()
	elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		if _selected_floor > 1 and _hover_bay >= 0 and not _hover_room.is_empty():
			emit_signal("room_selected", _hover_side, _hover_bay, _selected_floor)


func _draw_canvas() -> void:
	var r := _compute_draw_rect()
	var tex: Texture2D = _plan_textures[_selected_floor - 1]
	if tex != null:
		_canvas.draw_texture_rect(tex, r, false)
	else:
		_canvas.draw_rect(r, Color(0.984, 0.973, 0.933))
	_canvas.draw_rect(r, Color(0.745, 0.808, 0.776), false, 1.5)

	var unit_scale := r.size.x / PLAN_WORLD_W
	if _selected_floor > 1 and _hover_bay >= 0 and not _hover_room.is_empty():
		var cxz: Vector2 = _hover_room["center_xz"]
		var rc := _world_to_screen(r, cxz.x, cxz.y)
		_canvas.draw_circle(rc, 5.2 * unit_scale, Color(1.0, 0.769, 0.322, 0.36))
		_canvas.draw_arc(rc, 5.2 * unit_scale, 0.0, TAU, 32, Color(1.0, 0.698, 0.220, 0.96), 2.5, true)

	var px := _player_pos.x
	var py := _player_pos.y
	var pz := _player_pos.z
	var in_bounds := absf(px) < 67.0 and pz > -34.5 and pz < 51.5
	var cur_floor := clampi(1 + int(round(py / 4.05)), 1, 6)

	var dot_pos := _world_to_screen(r, 36.0, 56.15)
	_canvas.draw_circle(dot_pos, 1.05 * unit_scale, Color(0.847, 0.329, 0.196, 1.0))
	_canvas.draw_arc(dot_pos, 1.05 * unit_scale, 0.0, TAU, 16, Color(1.0, 0.992, 0.965), 1.0, true)

	if _font != null:
		var status_txt := ("你的位置 · %dF" % cur_floor) if in_bounds else "你在图外"
		var lfsz := maxi(11, int(round(1.92 * unit_scale)))
		var lsz := _font.get_string_size(status_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfsz)
		var lp := _world_to_screen(r, 44.53, 56.15)
		_canvas.draw_string(_font, lp + Vector2(-lsz.x * 0.5, lfsz * 0.35), status_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, lfsz, Color(0.090, 0.247, 0.251))

	if in_bounds:
		var pp := _world_to_screen(r, px, pz)
		var same_floor := (cur_floor == _selected_floor)
		_canvas.draw_circle(pp, 2.2 * unit_scale, Color(0.863, 0.333, 0.204, 0.22 if same_floor else 0.12))
		MiniMapWidget._draw_player_arrow(_canvas, pp, _player_yaw, maxf(0.75, 0.145 * unit_scale), false, Color(0.847, 0.329, 0.196, 1.0 if same_floor else 0.51), Color.TRANSPARENT)
		if not same_floor and _font != null:
			var ftxt := "%dF" % cur_floor
			var fsz := maxi(12, int(round(1.85 * unit_scale)))
			var tsz := _font.get_string_size(ftxt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
			var tp := pp + Vector2(-tsz.x * 0.5, -18.0)
			_canvas.draw_string_outline(_font, tp, ftxt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, 3, Color(1, 1, 1, 0.96))
			_canvas.draw_string(_font, tp, ftxt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.776, 0.259, 0.149))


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
