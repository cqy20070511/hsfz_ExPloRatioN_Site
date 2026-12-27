class_name CampusUi
extends CanvasLayer

@export var player: PlayerController
@export var weather: WeatherAtmosphere
@export var campus_world: CampusWorld

const GLASS_BG := Color(0.075, 0.180, 0.216, 0.81)
const GLASS_BG_HOVER := Color(0.110, 0.259, 0.306, 0.89)
const GLASS_BORDER := Color(1.0, 1.0, 1.0, 0.23)
const AMBER := Color(1.0, 0.882, 0.604, 1.0)
const DARK_INK := Color(0.090, 0.235, 0.259, 1.0)

var _font: Font
var _root: Control
var _hud_group: Control
var _backdrop: Control
var _crest_ctrl: Control
var _place_label: Label
var _lift_bar: PanelContainer
var _lift_btns: Array[Button] = []

var _weather_btn: Button
var _weather_icon_ctrl: Control
var _weather_label: Label
var _fly_btn_ctrl: Control
var _gi_btn_ctrl: Control
var _fs_btn_ctrl: Control
var _dbg_btn_ctrl: Control

var _minimap: MiniMapWidget
var _footprint_label: Label
var _fp_mode_label: Label

var _prompt_panel: PanelContainer
var _prompt_btn: Button
var _prompt_lift_row: HBoxContainer
var _hint_panel: PanelContainer
var _hint_label: Label
var _toast_panel: PanelContainer
var _toast_label: Label
var _crosshair: Control

var _debug_panel: PanelContainer
var _dbg_stats_label: Label
var _dbg_pos_label: Label
var _dbg_speed_label: Label
var _dbg_vp_label: Label
var _dbg_gi_chk: CheckBox
var _dbg_ssao_chk: CheckBox
var _dbg_ssil_chk: CheckBox
var _dbg_bloom_chk: CheckBox
var _dbg_pacing_btn: Button

var _map_modal: CampusMapModal
var _plan_modal: FloorPlanModal
var _views_modal: Control
var _views_search: LineEdit
var _views_count_label: Label
var _views_grid: GridContainer
var _sorted_view_indices: Array[int] = []
var _help_modal: Control

var _world_modal_wrap: Control
var _world_modal_box: PanelContainer
var _generals_modal: GeneralsModal
var _doudizhu_modal: DoudizhuModal
var _screen_601: InteractiveScreen3D
var _screen_203: InteractiveScreen3D
var _active_screen: InteractiveScreen3D = null
var _screen_2d_overlay: TextureRect
var _screen_3d_bar: PanelContainer
var _last_screen_weather: int = -1
var _last_world_modal_id: int = -1
var _shop_feedback: String = ""
var _quiz_feedback: String = ""

var _hud_visible: bool = true
var _debug_visible: bool = false
var _ui_sync_guard: bool = false
var _last_lift_floor: int = -2
var _last_prompt_kind: int = -1
var _last_prompt_text: String = ""
var _debug_refresh_timer: float = 0.0
var _last_place_name: String = ""
var _last_fp_bool: int = -1
var _last_weather_idx: int = -1
var _last_gi_bool: int = -1
var _last_fly_bool: int = -1
var _last_collected_count: int = -1
var _last_hint_captured: int = -1


func _ready() -> void:
	layer = 10
	_font = _create_cjk_font()

	_root = Control.new()
	_root.name = "UiRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme := Theme.new()
	theme.default_font = _font
	theme.default_font_size = 14
	_root.theme = theme
	add_child(_root)

	_hud_group = Control.new()
	_hud_group.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hud_group)

	_build_backdrop()
	_build_place_badge()
	_build_lift_bar()
	_build_top_right_bar()
	_build_minimap()
	_build_bottom_toolbar()
	_build_prompt_and_hint()
	_build_debug_panel()
	_build_toast_and_crosshair()
	_build_modals()

	if campus_world != null:
		campus_world.modal_changed.connect(_on_world_modal_changed)


func _create_cjk_font() -> Font:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray([
		"Noto Sans CJK SC",
		"WenQuanYi Zen Hei",
		"Microsoft YaHei",
		"PingFang SC",
		"WenQuanYi Micro Hei",
		"Droid Sans Fallback",
		"Sans-Serif",
	])
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return sf


func _make_glass_style(radius: int = 20, bg: Color = GLASS_BG, border: Color = GLASS_BORDER, bw: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	return sb


func _build_backdrop() -> void:
	_backdrop = Control.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.draw.connect(func() -> void:
		var sz := _backdrop.size
		var top_h := sz.y * 0.21
		var bot_y := sz.y * 0.74
		var c_top := Color(0.063, 0.176, 0.263, 0.32)
		var c_zero := Color(0.063, 0.176, 0.263, 0.0)
		var c_bot := Color(0.075, 0.165, 0.247, 0.30)
		_backdrop.draw_polygon(
			PackedVector2Array([Vector2(0, 0), Vector2(sz.x, 0), Vector2(sz.x, top_h), Vector2(0, top_h)]),
			PackedColorArray([c_top, c_top, c_zero, c_zero])
		)
		_backdrop.draw_polygon(
			PackedVector2Array([Vector2(0, bot_y), Vector2(sz.x, bot_y), Vector2(sz.x, sz.y), Vector2(0, sz.y)]),
			PackedColorArray([c_zero, c_zero, c_bot, c_bot])
		)
	)
	_hud_group.add_child(_backdrop)


func _build_place_badge() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(24, 20)
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_group.add_child(row)

	_crest_ctrl = Control.new()
	_crest_ctrl.custom_minimum_size = Vector2(56, 56)
	_crest_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crest_ctrl.draw.connect(_draw_crest)
	row.add_child(_crest_ctrl)

	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(v)

	var sub := Label.new()
	sub.text = "华师附中 · 石牌校区"
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color(0.965, 0.980, 0.988, 0.92))
	sub.add_theme_color_override("font_shadow_color", Color(0.031, 0.192, 0.286, 0.65))
	sub.add_theme_constant_override("shadow_offset_x", 1)
	sub.add_theme_constant_override("shadow_offset_y", 2)
	v.add_child(sub)

	_place_label = Label.new()
	_place_label.text = "状元桥"
	_place_label.add_theme_font_size_override("font_size", 26)
	_place_label.add_theme_color_override("font_color", Color.WHITE)
	_place_label.add_theme_color_override("font_shadow_color", Color(0.031, 0.192, 0.286, 0.65))
	_place_label.add_theme_constant_override("shadow_offset_x", 1)
	_place_label.add_theme_constant_override("shadow_offset_y", 2)
	v.add_child(_place_label)


func _draw_crest() -> void:
	var c := Vector2(28, 28)
	var r := 27.0
	_crest_ctrl.draw_circle(c + Vector2(0, 2), r, Color(0.0, 0.169, 0.224, 0.28))
	_crest_ctrl.draw_circle(c, r, Color(0.067, 0.267, 0.322, 0.85))
	_crest_ctrl.draw_arc(c, r, 0.0, TAU, 48, Color(1, 1, 1, 0.44), 1.3, true)
	var s := 39.0 / 40.0
	var col := Color(1.0, 0.894, 0.592, 1.0)
	var pt := func(x: float, y: float) -> Vector2:
		return c + Vector2((x - 20.0) * s, (y - 20.0) * s)
	_crest_ctrl.draw_circle(pt.call(20.0, 12.0), 5.0 * s, col)
	var arch1 := PackedVector2Array()
	var arch2 := PackedVector2Array()
	for k in 17:
		var t := float(k) / 16.0
		var it := 1.0 - t
		var p1: Vector2 = it * it * (pt.call(4.0, 24.0) as Vector2) + 2.0 * it * t * (pt.call(20.0, 9.0) as Vector2) + t * t * (pt.call(36.0, 24.0) as Vector2)
		var p2: Vector2 = it * it * (pt.call(4.0, 27.0) as Vector2) + 2.0 * it * t * (pt.call(20.0, 13.0) as Vector2) + t * t * (pt.call(36.0, 27.0) as Vector2)
		arch1.append(p1)
		arch2.append(p2)
	_crest_ctrl.draw_polyline(arch1, col, 1.7, true)
	_crest_ctrl.draw_polyline(arch2, col, 1.7, true)
	_crest_ctrl.draw_line(pt.call(7, 22), pt.call(7, 18), col, 1.6, true)
	_crest_ctrl.draw_line(pt.call(33, 22), pt.call(33, 18), col, 1.6, true)
	_crest_ctrl.draw_line(pt.call(12, 19), pt.call(12, 15), col, 1.6, true)
	_crest_ctrl.draw_line(pt.call(28, 19), pt.call(28, 15), col, 1.6, true)
	_crest_ctrl.draw_line(pt.call(3, 30), pt.call(12, 30), col, 1.6, true)
	_crest_ctrl.draw_line(pt.call(16, 30), pt.call(33, 30), col, 1.6, true)
	_crest_ctrl.draw_line(pt.call(10, 34), pt.call(23, 34), col, 1.6, true)
	_crest_ctrl.draw_line(pt.call(27, 34), pt.call(30, 34), col, 1.6, true)


func _build_lift_bar() -> void:
	_lift_bar = PanelContainer.new()
	_lift_bar.position = Vector2(24, 90)
	var sb := _make_glass_style(22, Color(0.075, 0.180, 0.216, 0.85))
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	_lift_bar.add_theme_stylebox_override("panel", sb)
	_lift_bar.visible = false
	_hud_group.add_child(_lift_bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	_lift_bar.add_child(row)

	_lift_btns.clear()
	for f in range(1, 7):
		var b := Button.new()
		b.text = "%dF" % f
		b.custom_minimum_size = Vector2(36, 30)
		b.focus_mode = Control.FOCUS_NONE
		var fl_num := f
		b.pressed.connect(func() -> void:
			if campus_world != null and player != null:
				campus_world.command_lift(fl_num, player.avatar)
		)
		row.add_child(b)
		_lift_btns.append(b)

	var face := Button.new()
	face.text = "转向厅门"
	face.custom_minimum_size = Vector2(76, 30)
	face.focus_mode = Control.FOCUS_NONE
	var fsb := _make_glass_style(15, Color(0.106, 0.361, 0.349, 0.95), Color(1, 1, 1, 0.2))
	var fhov := _make_glass_style(15, Color(0.145, 0.460, 0.440, 1.0), Color(1, 1, 1, 0.3))
	face.add_theme_stylebox_override("normal", fsb)
	face.add_theme_stylebox_override("hover", fhov)
	face.add_theme_stylebox_override("pressed", fhov)
	face.add_theme_color_override("font_color", Color.WHITE)
	face.pressed.connect(func() -> void:
		if player != null:
			player.face_lift_door()
	)
	row.add_child(face)


func _build_top_right_bar() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.offset_right = -24.0
	row.offset_top = 22.0
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_group.add_child(row)

	# Weather pill button
	_weather_btn = Button.new()
	_weather_btn.custom_minimum_size = Vector2(138, 40)
	_weather_btn.focus_mode = Control.FOCUS_NONE
	_weather_btn.tooltip_text = "切换天气 (T / 1-4)"
	_weather_btn.add_theme_stylebox_override("normal", _make_glass_style(20, GLASS_BG, GLASS_BORDER))
	_weather_btn.add_theme_stylebox_override("hover", _make_glass_style(20, GLASS_BG_HOVER, Color(1, 0.882, 0.604, 0.6)))
	_weather_btn.add_theme_stylebox_override("pressed", _make_glass_style(20, GLASS_BG_HOVER, AMBER))
	_weather_btn.pressed.connect(func() -> void:
		if weather != null:
			weather.apply_weather(weather.current_weather + 1)
			if player != null:
				player.show_toast(weather.weather_label())
	)
	row.add_child(_weather_btn)

	var wh := HBoxContainer.new()
	wh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wh.alignment = BoxContainer.ALIGNMENT_CENTER
	wh.add_theme_constant_override("separation", 6)
	wh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather_btn.add_child(wh)

	_weather_icon_ctrl = Control.new()
	_weather_icon_ctrl.custom_minimum_size = Vector2(20, 20)
	_weather_icon_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather_icon_ctrl.draw.connect(_draw_weather_icon)
	wh.add_child(_weather_icon_ctrl)

	_weather_label = Label.new()
	_weather_label.text = "晴朗 · 09:40"
	_weather_label.add_theme_font_size_override("font_size", 13)
	_weather_label.add_theme_color_override("font_color", Color.WHITE)
	wh.add_child(_weather_label)

	# 4 circular glass icon buttons
	_fly_btn_ctrl = _add_circle_icon_btn(row, "俯瞰飞行 (V)", _draw_fly_icon, func() -> void:
		if player != null:
			player.toggle_fly_mode()
	)
	_gi_btn_ctrl = _add_circle_icon_btn(row, "切换 VoxelGI (G)", _draw_gi_icon, func() -> void:
		if weather != null:
			var on := weather.toggle_voxel_gi()
			if player != null:
				player.show_toast("VoxelGI：%s" % ("开启" if on else "关闭"))
	)
	_fs_btn_ctrl = _add_circle_icon_btn(row, "全屏切换 (F11)", _draw_fs_icon, func() -> void:
		if player != null:
			player.toggle_fullscreen()
	)
	_dbg_btn_ctrl = _add_circle_icon_btn(row, "显示/隐藏调试信息 (F3)", _draw_dbg_icon, func() -> void:
		toggle_debug()
	)


func _add_circle_icon_btn(parent: HBoxContainer, tip: String, draw_fn: Callable, on_click: Callable) -> Control:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(40, 40)
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = tip
	btn.add_theme_stylebox_override("normal", _make_glass_style(20, GLASS_BG, GLASS_BORDER))
	btn.add_theme_stylebox_override("hover", _make_glass_style(20, GLASS_BG_HOVER, Color(1, 1, 1, 0.48)))
	btn.add_theme_stylebox_override("pressed", _make_glass_style(20, GLASS_BG_HOVER, AMBER))
	btn.pressed.connect(on_click)
	parent.add_child(btn)

	var icon := Control.new()
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(draw_fn)
	btn.add_child(icon)
	return icon


func _draw_weather_icon() -> void:
	var c := _weather_icon_ctrl.size * 0.5
	var r := 9.0
	var wm := weather.current_weather if weather != null else 0
	if wm == 0:
		_weather_icon_ctrl.draw_arc(c, r * 0.42, 0.0, TAU, 16, AMBER, 1.6, true)
		for i in 8:
			var a := float(i) * (PI * 0.25)
			_weather_icon_ctrl.draw_line(c + Vector2(cos(a), sin(a)) * (r * 0.64), c + Vector2(cos(a), sin(a)) * (r * 0.94), AMBER, 1.5, true)
	elif wm == 1:
		_weather_icon_ctrl.draw_line(c + Vector2(-r * 0.85, r * 0.35), c + Vector2(r * 0.85, r * 0.35), AMBER, 1.6, true)
		_weather_icon_ctrl.draw_line(c + Vector2(-r * 0.55, r * 0.65), c + Vector2(r * 0.55, r * 0.65), AMBER, 1.5, true)
		_weather_icon_ctrl.draw_arc(c + Vector2(0, r * 0.35), r * 0.52, PI, TAU, 14, AMBER, 1.6, true)
		_weather_icon_ctrl.draw_line(c + Vector2(0, -r * 0.78), c + Vector2(0, -r * 0.42), AMBER, 1.5, true)
	elif wm == 2:
		_weather_icon_ctrl.draw_circle(c + Vector2(-r * 0.3, -r * 0.05), r * 0.35, AMBER)
		_weather_icon_ctrl.draw_circle(c + Vector2(r * 0.05, -r * 0.22), r * 0.4, AMBER)
		_weather_icon_ctrl.draw_circle(c + Vector2(r * 0.36, -r * 0.02), r * 0.28, AMBER)
		for i in range(-1, 2):
			var rx := c.x + float(i) * r * 0.36
			_weather_icon_ctrl.draw_line(Vector2(rx, c.y + r * 0.38), Vector2(rx - 2.0, c.y + r * 0.78), AMBER, 1.5, true)
	else:
		_weather_icon_ctrl.draw_circle(c, r * 0.62, AMBER)
		_weather_icon_ctrl.draw_circle(c + Vector2(r * 0.32, -r * 0.22), r * 0.52, GLASS_BG)


func _draw_fly_icon() -> void:
	var c := _fly_btn_ctrl.size * 0.5
	var active := player != null and bool(player.avatar["fly_mode"])
	var col := AMBER if active else Color.WHITE
	var h := 9.0
	var top := PackedVector2Array([c + Vector2(0, -h * 0.78), c + Vector2(h * 0.85, -h * 0.32), c + Vector2(0, h * 0.14), c + Vector2(-h * 0.85, -h * 0.32), c + Vector2(0, -h * 0.78)])
	_fly_btn_ctrl.draw_polyline(top, col, 1.6, true)
	_fly_btn_ctrl.draw_line(c + Vector2(-h * 0.85, h * 0.14), c + Vector2(0, h * 0.56), col, 1.6, true)
	_fly_btn_ctrl.draw_line(c + Vector2(0, h * 0.56), c + Vector2(h * 0.85, h * 0.14), col, 1.6, true)
	_fly_btn_ctrl.draw_line(c + Vector2(-h * 0.85, h * 0.52), c + Vector2(0, h * 0.92), col, 1.6, true)
	_fly_btn_ctrl.draw_line(c + Vector2(0, h * 0.92), c + Vector2(h * 0.85, h * 0.52), col, 1.6, true)


func _draw_gi_icon() -> void:
	var c := _gi_btn_ctrl.size * 0.5
	var active := weather != null and weather.is_voxel_gi_enabled()
	var col := AMBER if active else Color(1, 1, 1, 0.55)
	_gi_btn_ctrl.draw_arc(c, 5.5, 0.0, TAU, 16, col, 1.7, true)
	if active:
		_gi_btn_ctrl.draw_circle(c, 2.5, col)
	for i in 4:
		var a := float(i) * (PI * 0.5) + PI * 0.25
		_gi_btn_ctrl.draw_line(c + Vector2(cos(a), sin(a)) * 7.5, c + Vector2(cos(a), sin(a)) * 10.0, col, 1.5, true)


func _draw_fs_icon() -> void:
	var c := _fs_btn_ctrl.size * 0.5
	var h := 7.5
	var k := 3.5
	var col := Color.WHITE
	_fs_btn_ctrl.draw_line(c + Vector2(-h, -h), c + Vector2(-h + k, -h), col, 1.6, true)
	_fs_btn_ctrl.draw_line(c + Vector2(-h, -h), c + Vector2(-h, -h + k), col, 1.6, true)
	_fs_btn_ctrl.draw_line(c + Vector2(h, -h), c + Vector2(h - k, -h), col, 1.6, true)
	_fs_btn_ctrl.draw_line(c + Vector2(h, -h), c + Vector2(h, -h + k), col, 1.6, true)
	_fs_btn_ctrl.draw_line(c + Vector2(-h, h), c + Vector2(-h + k, h), col, 1.6, true)
	_fs_btn_ctrl.draw_line(c + Vector2(-h, h), c + Vector2(-h, h - k), col, 1.6, true)
	_fs_btn_ctrl.draw_line(c + Vector2(h, h), c + Vector2(h - k, h), col, 1.6, true)
	_fs_btn_ctrl.draw_line(c + Vector2(h, h), c + Vector2(h, h - k), col, 1.6, true)


func _draw_dbg_icon() -> void:
	var c := _dbg_btn_ctrl.size * 0.5
	var col := AMBER if _debug_visible else Color.WHITE
	_dbg_btn_ctrl.draw_rect(Rect2(c - Vector2(8.0, 6.8), Vector2(16.0, 13.6)), col, false, 1.6)
	_dbg_btn_ctrl.draw_line(c + Vector2(-4.4, -2.6), c + Vector2(-1.2, 0.0), col, 1.5, true)
	_dbg_btn_ctrl.draw_line(c + Vector2(-1.2, 0.0), c + Vector2(-4.4, 2.6), col, 1.5, true)
	_dbg_btn_ctrl.draw_line(c + Vector2(0.4, 2.6), c + Vector2(4.4, 2.6), col, 1.5, true)


func _build_minimap() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_left = 24.0
	box.offset_bottom = -20.0
	box.add_theme_constant_override("separation", 8)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_group.add_child(box)

	var map_tex: Texture2D = load("res://assets/ui/map_campus.png") as Texture2D if ResourceLoader.exists("res://assets/ui/map_campus.png") else null
	_minimap = MiniMapWidget.new()
	_minimap.setup(map_tex, _font)
	_minimap.tooltip_text = "点击打开校园地图 (M)"
	_minimap.clicked.connect(func() -> void:
		if player != null:
			player.set_mouse_captured(false)
		toggle_modal("map")
	)
	box.add_child(_minimap)

	var pill := PanelContainer.new()
	var psb := _make_glass_style(13, GLASS_BG, GLASS_BORDER)
	psb.content_margin_left = 12.0
	psb.content_margin_right = 12.0
	psb.content_margin_top = 4.0
	psb.content_margin_bottom = 4.0
	pill.add_theme_stylebox_override("panel", psb)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_STOP
	pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pill.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if player != null:
				player.set_mouse_captured(false)
			toggle_modal("map")
	)
	box.add_child(pill)

	_footprint_label = Label.new()
	_footprint_label.text = "足迹 1 / 26"
	_footprint_label.add_theme_font_size_override("font_size", 12)
	_footprint_label.add_theme_color_override("font_color", AMBER)
	pill.add_child(_footprint_label)


func _build_bottom_toolbar() -> void:
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_right = -24.0
	bar.offset_bottom = -22.0
	var sb := _make_glass_style(22, GLASS_BG, GLASS_BORDER)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	bar.add_theme_stylebox_override("panel", sb)
	_hud_group.add_child(bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	bar.add_child(row)

	_fp_mode_label = _add_toolbar_btn(row, "C", "第一人称", func() -> void:
		if player != null:
			player.toggle_first_person()
	)
	_add_toolbar_btn(row, "P", "实景机位", func() -> void:
		if player != null:
			player.set_mouse_captured(false)
		toggle_modal("views")
	)
	_add_toolbar_btn(row, "M", "校园地图", func() -> void:
		if player != null:
			player.set_mouse_captured(false)
		toggle_modal("map")
	)
	_add_toolbar_btn(row, "L", "楼层图", func() -> void:
		if player != null:
			player.set_mouse_captured(false)
		toggle_modal("plan")
	)
	_add_toolbar_btn(row, "?", "操作", func() -> void:
		if player != null:
			player.set_mouse_captured(false)
		toggle_modal("help")
	)


func _add_toolbar_btn(parent: HBoxContainer, kbd: String, label_txt: String, on_click: Callable) -> Label:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 36)
	btn.focus_mode = Control.FOCUS_NONE
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 6.0
	empty.content_margin_right = 8.0
	var hov := StyleBoxFlat.new()
	hov.bg_color = Color(1, 1, 1, 0.12)
	hov.set_corner_radius_all(14)
	hov.content_margin_left = 6.0
	hov.content_margin_right = 8.0
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", hov)
	btn.pressed.connect(on_click)
	parent.add_child(btn)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(h)

	var kpanel := PanelContainer.new()
	var ksb := StyleBoxFlat.new()
	ksb.bg_color = Color(1, 1, 1, 0.08)
	ksb.border_color = Color(1, 1, 1, 0.52)
	ksb.set_border_width_all(1)
	ksb.set_corner_radius_all(5)
	ksb.content_margin_left = 6.0
	ksb.content_margin_right = 6.0
	ksb.content_margin_top = 1.0
	ksb.content_margin_bottom = 1.0
	kpanel.add_theme_stylebox_override("panel", ksb)
	kpanel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(kpanel)

	var klbl := Label.new()
	klbl.text = kbd
	klbl.add_theme_font_size_override("font_size", 12)
	klbl.add_theme_color_override("font_color", Color.WHITE)
	kpanel.add_child(klbl)

	var lbl := Label.new()
	lbl.text = label_txt
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	h.add_child(lbl)

	# Let button size match content neatly
	var k_w := maxf(20.0, _font.get_string_size(kbd, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 12.0)
	var l_w := _font.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	btn.custom_minimum_size = Vector2(k_w + l_w + 18.0, 34.0)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return lbl


func _build_prompt_and_hint() -> void:
	# Non-blocking bottom-center hint pill
	_hint_panel = PanelContainer.new()
	_hint_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_panel.offset_bottom = -24.0
	var hsb := _make_glass_style(18, Color(0.075, 0.180, 0.216, 0.74), Color(1, 1, 1, 0.18))
	hsb.content_margin_left = 16.0
	hsb.content_margin_right = 16.0
	hsb.content_margin_top = 6.0
	hsb.content_margin_bottom = 6.0
	_hint_panel.add_theme_stylebox_override("panel", hsb)
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_group.add_child(_hint_panel)

	_hint_label = Label.new()
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.add_theme_color_override("font_color", Color(0.96, 0.97, 0.98, 0.92))
	_hint_panel.add_child(_hint_label)

	# Interactive prompt pill
	_prompt_panel = PanelContainer.new()
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt_panel.offset_bottom = -64.0
	var psb := _make_glass_style(20, Color(0.075, 0.180, 0.216, 0.88), Color(1.0, 0.882, 0.604, 0.56))
	psb.content_margin_left = 14.0
	psb.content_margin_right = 14.0
	psb.content_margin_top = 6.0
	psb.content_margin_bottom = 6.0
	_prompt_panel.add_theme_stylebox_override("panel", psb)
	_prompt_panel.visible = false
	_hud_group.add_child(_prompt_panel)

	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 6)
	_prompt_panel.add_child(ph)

	_prompt_btn = Button.new()
	_prompt_btn.focus_mode = Control.FOCUS_NONE
	_prompt_btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_prompt_btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	_prompt_btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	_prompt_btn.add_theme_color_override("font_color", AMBER)
	_prompt_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_prompt_btn.pressed.connect(func() -> void:
		if player != null:
			player.trigger_current_interact()
	)
	ph.add_child(_prompt_btn)

	_prompt_lift_row = HBoxContainer.new()
	_prompt_lift_row.add_theme_constant_override("separation", 4)
	_prompt_lift_row.visible = false
	ph.add_child(_prompt_lift_row)
	for f in range(1, 7):
		var fb := Button.new()
		fb.text = "%dF" % f
		fb.custom_minimum_size = Vector2(30, 24)
		fb.focus_mode = Control.FOCUS_NONE
		var fl_num := f
		fb.pressed.connect(func() -> void:
			if campus_world != null and player != null:
				campus_world.command_lift(fl_num, player.avatar)
		)
		_prompt_lift_row.add_child(fb)


func _build_toast_and_crosshair() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_panel.offset_top = 86.0
	var tsb := _make_glass_style(18, Color(0.075, 0.180, 0.216, 0.88), GLASS_BORDER)
	tsb.content_margin_left = 18.0
	tsb.content_margin_right = 18.0
	tsb.content_margin_top = 7.0
	tsb.content_margin_bottom = 7.0
	_toast_panel.add_theme_stylebox_override("panel", tsb)
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.visible = false
	_root.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.add_theme_font_size_override("font_size", 14)
	_toast_label.add_theme_color_override("font_color", Color.WHITE)
	_toast_panel.add_child(_toast_label)

	_crosshair = Control.new()
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(func() -> void:
		var c := _crosshair.size * 0.5
		_crosshair.draw_circle(c, 3.0, Color(0, 0, 0, 0.48))
		_crosshair.draw_circle(c, 2.0, Color(1, 1, 1, 0.88))
	)
	_crosshair.visible = false
	_hud_group.add_child(_crosshair)


func _build_debug_panel() -> void:
	_debug_panel = PanelContainer.new()
	_debug_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_debug_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_debug_panel.offset_right = -24.0
	_debug_panel.offset_top = 72.0
	_debug_panel.custom_minimum_size = Vector2(310, 0)
	var dsb := _make_glass_style(12, Color(0.06, 0.12, 0.15, 0.78), Color(0.32, 0.48, 0.54, 0.48))
	dsb.content_margin_left = 12.0
	dsb.content_margin_right = 12.0
	dsb.content_margin_top = 10.0
	dsb.content_margin_bottom = 10.0
	_debug_panel.add_theme_stylebox_override("panel", dsb)
	_debug_panel.visible = _debug_visible
	_hud_group.add_child(_debug_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_debug_panel.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	var htitle := Label.new()
	htitle.text = "调试信息 (F3 关闭)"
	htitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	htitle.add_theme_font_size_override("font_size", 13)
	htitle.add_theme_color_override("font_color", AMBER)
	head.add_child(htitle)

	var close_x := Button.new()
	close_x.text = "×"
	close_x.custom_minimum_size = Vector2(24, 22)
	close_x.focus_mode = Control.FOCUS_NONE
	close_x.pressed.connect(func() -> void: set_debug_visible(false))
	head.add_child(close_x)

	_dbg_stats_label = Label.new()
	_dbg_stats_label.add_theme_font_size_override("font_size", 12)
	_dbg_stats_label.add_theme_color_override("font_color", Color(0.92, 0.96, 0.97))
	v.add_child(_dbg_stats_label)

	_dbg_pos_label = Label.new()
	_dbg_pos_label.add_theme_font_size_override("font_size", 12)
	_dbg_pos_label.add_theme_color_override("font_color", Color(0.84, 0.92, 0.94))
	v.add_child(_dbg_pos_label)

	_dbg_speed_label = Label.new()
	_dbg_speed_label.add_theme_font_size_override("font_size", 12)
	_dbg_speed_label.add_theme_color_override("font_color", AMBER)
	_dbg_speed_label.text = "速率: 0.000 m/s"
	v.add_child(_dbg_speed_label)

	var sep := HSeparator.new()
	v.add_child(sep)

	_dbg_vp_label = Label.new()
	_dbg_vp_label.add_theme_font_size_override("font_size", 12)
	_dbg_vp_label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.90))
	v.add_child(_dbg_vp_label)

	var vp_row := HBoxContainer.new()
	vp_row.add_theme_constant_override("separation", 6)
	v.add_child(vp_row)
	var b_prev := Button.new()
	b_prev.text = "上一机位 ["
	b_prev.focus_mode = Control.FOCUS_NONE
	b_prev.add_theme_font_size_override("font_size", 12)
	b_prev.pressed.connect(func() -> void:
		if player != null and campus_world != null:
			var n := campus_world.scene_data.views.size()
			if n > 0:
				player.apply_viewpoint((n - 1) if player.current_view <= 0 else (player.current_view - 1))
	)
	vp_row.add_child(b_prev)
	var b_next := Button.new()
	b_next.text = "下一机位 ]"
	b_next.focus_mode = Control.FOCUS_NONE
	b_next.add_theme_font_size_override("font_size", 12)
	b_next.pressed.connect(func() -> void:
		if player != null and campus_world != null:
			var n := campus_world.scene_data.views.size()
			if n > 0:
				player.apply_viewpoint(0 if player.current_view < 0 else ((player.current_view + 1) % n))
	)
	vp_row.add_child(b_next)
	var b_home := Button.new()
	b_home.text = "回状元桥 (R)"
	b_home.focus_mode = Control.FOCUS_NONE
	b_home.add_theme_font_size_override("font_size", 12)
	b_home.pressed.connect(func() -> void:
		if player != null:
			player.reset_to_bridge(true)
	)
	vp_row.add_child(b_home)

	var chk_row := HBoxContainer.new()
	chk_row.add_theme_constant_override("separation", 8)
	v.add_child(chk_row)
	_dbg_gi_chk = CheckBox.new()
	_dbg_gi_chk.text = "VoxelGI"
	_dbg_gi_chk.focus_mode = Control.FOCUS_NONE
	_dbg_gi_chk.add_theme_font_size_override("font_size", 12)
	_dbg_gi_chk.toggled.connect(func(on: bool) -> void:
		if not _ui_sync_guard and weather != null:
			weather.set_voxel_gi_enabled(on)
	)
	chk_row.add_child(_dbg_gi_chk)

	_dbg_ssao_chk = CheckBox.new()
	_dbg_ssao_chk.text = "SSAO"
	_dbg_ssao_chk.focus_mode = Control.FOCUS_NONE
	_dbg_ssao_chk.add_theme_font_size_override("font_size", 12)
	_dbg_ssao_chk.toggled.connect(func(on: bool) -> void:
		if not _ui_sync_guard and weather != null:
			weather.set_ssao_enabled(on)
	)
	chk_row.add_child(_dbg_ssao_chk)

	_dbg_ssil_chk = CheckBox.new()
	_dbg_ssil_chk.text = "SSIL"
	_dbg_ssil_chk.focus_mode = Control.FOCUS_NONE
	_dbg_ssil_chk.add_theme_font_size_override("font_size", 12)
	_dbg_ssil_chk.toggled.connect(func(on: bool) -> void:
		if not _ui_sync_guard and weather != null:
			weather.set_ssil_enabled(on)
	)
	chk_row.add_child(_dbg_ssil_chk)

	_dbg_bloom_chk = CheckBox.new()
	_dbg_bloom_chk.text = "Bloom"
	_dbg_bloom_chk.focus_mode = Control.FOCUS_NONE
	_dbg_bloom_chk.add_theme_font_size_override("font_size", 12)
	_dbg_bloom_chk.toggled.connect(func(on: bool) -> void:
		if not _ui_sync_guard and weather != null:
			weather.set_bloom_enabled(on)
	)
	chk_row.add_child(_dbg_bloom_chk)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	v.add_child(act_row)
	var b_events := Button.new()
	b_events.text = "场景事件"
	b_events.focus_mode = Control.FOCUS_NONE
	b_events.add_theme_font_size_override("font_size", 12)
	b_events.pressed.connect(func() -> void:
		if campus_world != null:
			if player != null:
				player.set_mouse_captured(false)
			campus_world.set_active_modal(CampusWorld.ActiveModal.EVENTS)
	)
	act_row.add_child(b_events)
	_dbg_pacing_btn = Button.new()
	_dbg_pacing_btn.text = "步调: 无限制 (Off)"
	_dbg_pacing_btn.focus_mode = Control.FOCUS_NONE
	_dbg_pacing_btn.add_theme_font_size_override("font_size", 12)
	_dbg_pacing_btn.tooltip_text = "切换帧步调 / VBlank 整除锁定以消除 180Hz 非整除拍频抖动"
	_dbg_pacing_btn.pressed.connect(func() -> void:
		if player != null:
			var lbl := player.cycle_frame_pacing()
			_dbg_pacing_btn.text = lbl
			player.show_toast(lbl)
	)
	act_row.add_child(_dbg_pacing_btn)
	var b_hide := Button.new()
	b_hide.text = "隐藏界面 (H)"
	b_hide.focus_mode = Control.FOCUS_NONE
	b_hide.add_theme_font_size_override("font_size", 12)
	b_hide.pressed.connect(func() -> void: set_hud_visible(false))
	act_row.add_child(b_hide)
	var b_quit := Button.new()
	b_quit.text = "退出"
	b_quit.focus_mode = Control.FOCUS_NONE
	b_quit.add_theme_font_size_override("font_size", 12)
	b_quit.pressed.connect(func() -> void: get_tree().quit(0))
	act_row.add_child(b_quit)


func _build_modals() -> void:
	var map_tex: Texture2D = load("res://assets/ui/map_campus.png") as Texture2D if ResourceLoader.exists("res://assets/ui/map_campus.png") else null
	_map_modal = CampusMapModal.new()
	_map_modal.setup(map_tex, _font)
	_map_modal.site_selected.connect(func(idx: int) -> void:
		if player != null:
			player.apply_site(idx)
	)
	_map_modal.switch_to_floor_plan.connect(func() -> void: open_modal("plan"))
	_map_modal.closed.connect(close_all_modals)
	_root.add_child(_map_modal)

	_plan_modal = FloorPlanModal.new()
	_plan_modal.setup(_font)
	_plan_modal.room_selected.connect(func(side: int, bay: int, fl: int) -> void:
		if player != null:
			player.apply_classroom(side, bay, fl)
	)
	_plan_modal.switch_to_campus_map.connect(func() -> void: open_modal("map"))
	_plan_modal.closed.connect(close_all_modals)
	_root.add_child(_plan_modal)

	_build_views_modal()
	_build_help_modal()
	_build_world_modal_wrap()

	_generals_modal = GeneralsModal.new()
	_generals_modal.setup(_font)
	_generals_modal.closed.connect(func() -> void:
		if campus_world != null:
			campus_world.set_active_modal(CampusWorld.ActiveModal.NONE)
	)

	_doudizhu_modal = DoudizhuModal.new()
	_doudizhu_modal.setup(_font)
	_doudizhu_modal.closed.connect(func() -> void:
		if campus_world != null:
			campus_world.set_active_modal(CampusWorld.ActiveModal.NONE)
	)

	var main_root := get_parent()
	_screen_601 = InteractiveScreen3D.new()
	_screen_601.setup("Screen601_Generals", Vector3(44.88572, 22.28, -11.32125), 20.39, _generals_modal)
	if main_root != null:
		main_root.add_child.call_deferred(_screen_601)

	_screen_203 = InteractiveScreen3D.new()
	_screen_203.setup("Screen203_Doudizhu", Vector3(44.88572, 6.08, 11.81875), 4.19, _doudizhu_modal)
	if main_root != null:
		main_root.add_child.call_deferred(_screen_203)

	call_deferred("_boot_3d_screen_previews")
	_build_screen_3d_bar()


func _boot_3d_screen_previews() -> void:
	if _screen_601 != null:
		_screen_601.boot_preview()
	if _screen_203 != null:
		_screen_203.boot_preview()


func _build_screen_3d_bar() -> void:
	_screen_2d_overlay = TextureRect.new()
	_screen_2d_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen_2d_overlay.stretch_mode = TextureRect.STRETCH_SCALE
	_screen_2d_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_screen_2d_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen_2d_overlay.visible = false
	_root.add_child(_screen_2d_overlay)

	_screen_3d_bar = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.10, 0.84)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.18)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	_screen_3d_bar.add_theme_stylebox_override("panel", sb)
	_screen_3d_bar.anchor_left = 0.5
	_screen_3d_bar.anchor_right = 0.5
	_screen_3d_bar.anchor_top = 1.0
	_screen_3d_bar.anchor_bottom = 1.0
	_screen_3d_bar.offset_bottom = -16.0
	_screen_3d_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_screen_3d_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_screen_3d_bar.visible = false
	_root.add_child(_screen_3d_bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_screen_3d_bar.add_child(row)

	var lbl := Label.new()
	lbl.text = "直接点击 / 键盘操作一体机"
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.96))
	row.add_child(lbl)

	var btn_fs := _make_screen_bar_btn("[F] 全屏", toggle_active_screen_fullscreen)
	row.add_child(btn_fs)

	var btn_exit := _make_screen_bar_btn("[Esc] 退出", func() -> void:
		if campus_world != null:
			campus_world.set_active_modal(CampusWorld.ActiveModal.NONE)
	)
	row.add_child(btn_exit)


func _make_screen_bar_btn(txt: String, on_click: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", Color(0.98, 0.98, 0.98))
	var ns := StyleBoxFlat.new()
	ns.bg_color = Color(1.0, 1.0, 1.0, 0.12)
	ns.border_color = Color(1.0, 1.0, 1.0, 0.22)
	ns.set_border_width_all(1)
	ns.set_corner_radius_all(12)
	ns.content_margin_left = 10.0
	ns.content_margin_right = 10.0
	ns.content_margin_top = 3.0
	ns.content_margin_bottom = 3.0
	var hs := ns.duplicate() as StyleBoxFlat
	hs.bg_color = Color(1.0, 1.0, 1.0, 0.22)
	b.add_theme_stylebox_override("normal", ns)
	b.add_theme_stylebox_override("hover", hs)
	b.add_theme_stylebox_override("pressed", hs)
	b.pressed.connect(on_click)
	return b


func _exit_tree() -> void:
	if _generals_modal != null:
		_generals_modal.dispose()
		if _generals_modal.get_parent() == null:
			_generals_modal.free()
		_generals_modal = null
	if _doudizhu_modal != null:
		_doudizhu_modal.dispose()
		if _doudizhu_modal.get_parent() == null:
			_doudizhu_modal.free()
		_doudizhu_modal = null


func _make_paper_modal_shell(title_txt: String, target_w: float, target_h: float, on_close: Callable) -> Dictionary:
	var wrap := Control.new()
	wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wrap.mouse_filter = Control.MOUSE_FILTER_STOP
	wrap.visible = false

	var bd := ColorRect.new()
	bd.color = Color(0.04, 0.10, 0.13, 0.56)
	bd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bd.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			on_close.call()
	)
	wrap.add_child(bd)

	var panel := PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.973, 0.969, 0.941, 0.985)
	psb.border_color = Color(0.750, 0.815, 0.785, 1.0)
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(14)
	psb.content_margin_left = 18.0
	psb.content_margin_right = 18.0
	psb.content_margin_top = 12.0
	psb.content_margin_bottom = 14.0
	panel.add_theme_stylebox_override("panel", psb)
	wrap.add_child(panel)

	var layout := func() -> void:
		var w := minf(target_w, wrap.size.x * 0.92)
		var h := minf(target_h, wrap.size.y * 0.88)
		panel.position = (wrap.size - Vector2(w, h)) * 0.5
		panel.size = Vector2(w, h)
	wrap.resized.connect(layout)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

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
	header.add_child(hrow)
	var title := Label.new()
	title.text = title_txt
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(0.98, 0.97, 0.92))
	hrow.add_child(title)

	var cbtn := Button.new()
	cbtn.text = "关闭"
	cbtn.add_theme_font_size_override("font_size", 13)
	cbtn.add_theme_color_override("font_color", Color(0.98, 0.97, 0.92))
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(1, 1, 1, 0.14)
	csb.set_corner_radius_all(7)
	csb.content_margin_left = 12.0
	csb.content_margin_right = 12.0
	csb.content_margin_top = 4.0
	csb.content_margin_bottom = 4.0
	cbtn.add_theme_stylebox_override("normal", csb)
	cbtn.pressed.connect(on_close)
	hrow.add_child(cbtn)

	return {"wrap": wrap, "vbox": vbox, "layout": layout}


func _build_views_modal() -> void:
	var shell := _make_paper_modal_shell("实景机位 · 华师附中石牌校区", 960.0, 680.0, close_all_modals)
	_views_modal = shell["wrap"]
	var vbox: VBoxContainer = shell["vbox"]
	_root.add_child(_views_modal)

	var tip := Label.new()
	tip.text = "输入 105 从东 505 走向小阳台，106 看晚霞。靠近门时按 E 开关。"
	tip.add_theme_font_size_override("font_size", 13)
	tip.add_theme_color_override("font_color", Color(0.32, 0.45, 0.45))
	vbox.add_child(tip)

	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 10)
	vbox.add_child(srow)

	_views_search = LineEdit.new()
	_views_search.placeholder_text = "搜索楼名、房号或机位编号"
	_views_search.clear_button_enabled = true
	_views_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var isb := StyleBoxFlat.new()
	isb.bg_color = Color.WHITE
	isb.border_color = Color(0.75, 0.82, 0.79)
	isb.set_border_width_all(1)
	isb.set_corner_radius_all(8)
	isb.content_margin_left = 10.0
	isb.content_margin_top = 6.0
	isb.content_margin_bottom = 6.0
	_views_search.add_theme_stylebox_override("normal", isb)
	_views_search.add_theme_color_override("font_color", DARK_INK)
	_views_search.add_theme_color_override("font_placeholder_color", Color(0.45, 0.56, 0.56))
	_views_search.text_changed.connect(func(_t: String) -> void: _rebuild_views_grid())
	srow.add_child(_views_search)

	_views_count_label = Label.new()
	_views_count_label.add_theme_font_size_override("font_size", 13)
	_views_count_label.add_theme_color_override("font_color", Color(0.22, 0.41, 0.34))
	srow.add_child(_views_count_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_views_grid = GridContainer.new()
	_views_grid.columns = 3
	_views_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_views_grid.add_theme_constant_override("h_separation", 10)
	_views_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(_views_grid)


func _rebuild_views_grid() -> void:
	if campus_world == null:
		return
	var views := campus_world.scene_data.views
	if _sorted_view_indices.size() != views.size():
		_sorted_view_indices.clear()
		for i in views.size():
			_sorted_view_indices.append(i)
		_sorted_view_indices.sort_custom(func(a: int, b: int) -> bool:
			var ra := (1 if a < 180 else 0) + (1 if a < 160 else 0) + (1 if a < 104 else 0)
			var rb := (1 if b < 180 else 0) + (1 if b < 160 else 0) + (1 if b < 104 else 0)
			if ra != rb:
				return ra < rb
			return a < b
		)

	for c in _views_grid.get_children():
		c.queue_free()

	var q := _views_search.text.strip_edges()
	var q_lower := q.to_lower()
	var is_digits := not q.is_empty() and q.is_valid_int() and str(q.to_int()) == q
	var target_num := q.to_int() if is_digits else -1

	var shown := 0
	var cur_idx := player.current_view if player != null else -1
	for idx in _sorted_view_indices:
		var v: Dictionary = views[idx]
		var vname := str(v["name"])
		var vref := str(v["ref"])
		if not q.is_empty():
			if is_digits and target_num >= 1 and target_num <= views.size():
				if idx + 1 != target_num:
					continue
			elif not vname.to_lower().contains(q_lower) and not vref.to_lower().contains(q_lower):
				continue

		shown += 1
		var is_cur := (idx == cur_idx)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 62)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var normal_sb := StyleBoxFlat.new()
		normal_sb.bg_color = Color(0.902, 0.937, 0.910) if is_cur else Color.WHITE
		normal_sb.border_color = Color(0.447, 0.651, 0.596) if is_cur else Color(0.839, 0.890, 0.863)
		normal_sb.set_border_width_all(2 if is_cur else 1)
		normal_sb.set_corner_radius_all(10)
		var hov_sb := normal_sb.duplicate() as StyleBoxFlat
		hov_sb.bg_color = Color(0.902, 0.937, 0.910)
		hov_sb.border_color = Color(0.447, 0.651, 0.596)
		btn.add_theme_stylebox_override("normal", normal_sb)
		btn.add_theme_stylebox_override("hover", hov_sb)
		btn.add_theme_stylebox_override("pressed", hov_sb)

		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 12.0
		row.offset_right = -10.0
		row.add_theme_constant_override("separation", 10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(row)

		var num_lbl := Label.new()
		num_lbl.text = "%02d" % (idx + 1)
		num_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num_lbl.add_theme_font_size_override("font_size", 15)
		num_lbl.add_theme_color_override("font_color", Color(0.741, 0.412, 0.176))
		row.add_child(num_lbl)

		var tv := VBoxContainer.new()
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_theme_constant_override("separation", 2)
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(tv)

		var n_lbl := Label.new()
		n_lbl.text = vname
		n_lbl.clip_text = true
		n_lbl.add_theme_font_size_override("font_size", 14)
		n_lbl.add_theme_color_override("font_color", DARK_INK)
		tv.add_child(n_lbl)

		var r_lbl := Label.new()
		r_lbl.text = vref
		r_lbl.clip_text = true
		r_lbl.add_theme_font_size_override("font_size", 12)
		r_lbl.add_theme_color_override("font_color", Color(0.388, 0.494, 0.471))
		tv.add_child(r_lbl)

		var captured := idx
		btn.pressed.connect(func() -> void:
			if player != null:
				player.apply_viewpoint(captured)
		)
		_views_grid.add_child(btn)

	_views_count_label.text = ("%d / %d" % [shown, views.size()]) if shown > 0 else "没有匹配机位"


func _build_help_modal() -> void:
	var shell := _make_paper_modal_shell("漫游操作 · 聚清漫游", 880.0, 640.0, close_all_modals)
	_help_modal = shell["wrap"]
	var vbox: VBoxContainer = shell["vbox"]
	_root.add_child(_help_modal)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 10)
	scroll.add_child(inner)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 8)
	inner.add_child(grid)

	const ROWS := [
		["W A S D / 方向键", "行走或转动视角"],
		["Shift", "按住奔跑（飞行模式下加速）"],
		["单击画面 / ESC", "锁定或释放鼠标视角（ESC 优先关闭弹窗）"],
		["C / 滚轮", "切换第一 / 第三人称，或缩放视野 / 视距"],
		["V", "切换步行碰撞与自由俯瞰飞行模式"],
		["M / L", "校园导览大地图 或 教学区 1F–6F 楼层图"],
		["P / [ ]", "实景机位检索弹窗，或快速切换上下机位"],
		["数字 1–6", "电梯内选择楼层；非电梯时 1–4 切换天气"],
		["E / F", "开关门、交互设施、升降电梯 / 坐下起身"],
		["T / G", "轮换晴朗 / 落日 / 阵雨 / 雨夜 或 开关 VoxelGI"],
		["R / H / ?", "返回状元桥 / 隐藏界面 / 打开本帮助"],
		["F3 / F11", "开关调试信息窗口 / 切换全屏"],
	]
	for pair in ROWS:
		var k_lbl := Label.new()
		k_lbl.text = pair[0]
		k_lbl.custom_minimum_size = Vector2(210, 0)
		k_lbl.add_theme_font_size_override("font_size", 14)
		k_lbl.add_theme_color_override("font_color", Color(0.086, 0.400, 0.337))
		grid.add_child(k_lbl)

		var d_lbl := Label.new()
		d_lbl.text = pair[1]
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d_lbl.add_theme_font_size_override("font_size", 14)
		d_lbl.add_theme_color_override("font_color", DARK_INK)
		grid.add_child(d_lbl)

	inner.add_child(HSeparator.new())
	for note in [
		"教学区：每层 01 至 04 从北到南斜排，05 在南端走廊另一侧，窗朝聚清园。蓝柜之间的两段短通道接前后门。",
		"交通与电梯：四角楼梯向楼外侧起步，北端首层为斜梯，北端楼梯旁是卫生间。东南、西南连接处各有一部观光电梯，靠近自动开门，进入轿厢后按 1-6 或点击楼层条前往二至六层。",
		"其他建筑：格物楼一至四层为化学实验室，五层为显微课堂，东西阶梯教室从南门进入。进德楼东二、东五、西五设有教师办公室，五楼中部是物理实验室。体育馆门厅大楼梯通往四楼礼堂，奥翔楼在自华园南侧。",
	]:
		var nl := Label.new()
		nl.text = note
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.add_theme_font_size_override("font_size", 13)
		nl.add_theme_color_override("font_color", Color(0.18, 0.32, 0.34))
		inner.add_child(nl)


func _build_world_modal_wrap() -> void:
	_world_modal_wrap = Control.new()
	_world_modal_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_world_modal_wrap.mouse_filter = Control.MOUSE_FILTER_STOP
	_world_modal_wrap.visible = false
	_root.add_child(_world_modal_wrap)

	var bd := ColorRect.new()
	bd.color = Color(0.04, 0.10, 0.13, 0.45)
	bd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bd.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if campus_world != null:
				campus_world.set_active_modal(CampusWorld.ActiveModal.NONE)
	)
	_world_modal_wrap.add_child(bd)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_modal_wrap.add_child(center)

	_world_modal_box = PanelContainer.new()
	_world_modal_box.custom_minimum_size = Vector2(380, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.075, 0.165, 0.200, 0.96)
	sb.border_color = Color(1.0, 0.882, 0.604, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 20.0
	sb.content_margin_right = 20.0
	sb.content_margin_top = 16.0
	sb.content_margin_bottom = 16.0
	_world_modal_box.add_theme_stylebox_override("panel", sb)
	center.add_child(_world_modal_box)


func _on_world_modal_changed(modal_id: int) -> void:
	_last_world_modal_id = modal_id
	_rebuild_world_modal(modal_id)


func _rebuild_world_modal(modal_id: int) -> void:
	if modal_id == CampusWorld.ActiveModal.SCREEN_601 or modal_id == CampusWorld.ActiveModal.SCREEN_203:
		if _world_modal_wrap != null:
			_world_modal_wrap.visible = false
		var target: InteractiveScreen3D = _screen_601 if modal_id == CampusWorld.ActiveModal.SCREEN_601 else _screen_203
		if _active_screen != null and _active_screen != target:
			_release_active_screen()
		_active_screen = target
		if _active_screen != null:
			_active_screen.ensure_booted()
			var want_2d := false
			if player != null and player.has_method("consume_next_screen_2d"):
				want_2d = bool(player.call("consume_next_screen_2d"))
			_active_screen.set_fullscreen_2d(want_2d, _root)
			_active_screen.set_focused(true)
			if player != null and player.has_method("enter_screen_focus"):
				player.call("enter_screen_focus", _active_screen, want_2d)
			if _screen_3d_bar != null:
				_screen_3d_bar.visible = not want_2d
		return

	_release_active_screen()
	if _world_modal_box == null:
		return
	for c in _world_modal_box.get_children():
		c.queue_free()
	if modal_id == CampusWorld.ActiveModal.NONE or campus_world == null:
		_world_modal_wrap.visible = false
		return

	_world_modal_wrap.visible = true
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_world_modal_box.add_child(v)

	var close_fn := func() -> void: campus_world.set_active_modal(CampusWorld.ActiveModal.NONE)

	match modal_id:
		CampusWorld.ActiveModal.STUDENT_TALK:
			_add_modal_title(v, campus_world.dialogue_speaker)
			_add_modal_text(v, campus_world.dialogue_line)
			_add_modal_btn(v, "好的", close_fn)
		CampusWorld.ActiveModal.OFFICE_QUIZ:
			_add_modal_title(v, "小办公室 · 周练卷与广播台")
			_add_modal_text(v, "高三数学周练卷 · 每日一题\n若数列满足 a_{n+1} = 2 a_n + 1 且 a_1 = 1，则 a_5 = ?")
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			v.add_child(row)
			var b1 := Button.new()
			b1.text = "31 (正确!)"
			b1.pressed.connect(func() -> void:
				_quiz_feedback = "回答正确，学霸认证！"
				_rebuild_world_modal(modal_id)
			)
			row.add_child(b1)
			var b2 := Button.new()
			b2.text = "15"
			b2.pressed.connect(func() -> void:
				_quiz_feedback = "差一点，再算一步~"
				_rebuild_world_modal(modal_id)
			)
			row.add_child(b2)
			if not _quiz_feedback.is_empty():
				var fl := _add_modal_text(v, _quiz_feedback)
				fl.add_theme_color_override("font_color", AMBER)
			_add_modal_btn(v, "关闭", close_fn)
		CampusWorld.ActiveModal.SCREEN_503:
			_add_modal_title(v, "东 503 · 高三7班一体机")
			_add_modal_text(v, "欢迎回到华师附中 · 石牌校区 高三(7)班\n距离高考还剩：全力以赴！")
			_add_modal_btn(v, "关闭", close_fn)
		CampusWorld.ActiveModal.WATER_DISPENSER:
			_add_modal_title(v, "直饮水机")
			var pb := ProgressBar.new()
			pb.max_value = 1.0
			pb.value = campus_world.water_level
			v.add_child(pb)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			v.add_child(row)
			var pour := Button.new()
			pour.text = "接温水"
			pour.pressed.connect(func() -> void:
				campus_world.pour_water()
				_rebuild_world_modal(modal_id)
			)
			row.add_child(pour)
			var leave := Button.new()
			leave.text = "离开"
			leave.pressed.connect(close_fn)
			row.add_child(leave)
		CampusWorld.ActiveModal.TUCK_SHOP:
			_add_modal_title(v, "校园小卖部 · 刷卡结算")
			_add_modal_text(v, "校园卡余额：¥%.2f" % campus_world.card_balance)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			v.add_child(row)
			for item in [["菠萝包", 4.5], ["柠檬茶", 4.0], ["鱼蛋面", 8.5]]:
				var ib := Button.new()
				var iname := str(item[0])
				var iprice := float(item[1])
				ib.text = "%s (¥%.1f)" % [iname, iprice]
				ib.pressed.connect(func() -> void:
					var res := campus_world.buy_item(iprice, iname)
					_shop_feedback = str(res["msg"])
					_rebuild_world_modal(modal_id)
				)
				row.add_child(ib)
			if not _shop_feedback.is_empty():
				var fl := _add_modal_text(v, _shop_feedback)
				fl.add_theme_color_override("font_color", AMBER)
			_add_modal_btn(v, "关闭", close_fn)
		CampusWorld.ActiveModal.EVENTS:
			_add_modal_title(v, "校园场景开关")
			var c1 := CheckBox.new()
			c1.text = "毕业季长联"
			c1.button_pressed = campus_world.graduation_banners_on
			c1.toggled.connect(func(on: bool) -> void: campus_world.set_graduation_banners(on))
			v.add_child(c1)
			var c2 := CheckBox.new()
			c2.text = "礼堂演出灯光"
			c2.button_pressed = campus_world.auditorium_show_on
			c2.toggled.connect(func(on: bool) -> void: campus_world.set_auditorium_show(on))
			v.add_child(c2)
			var c3 := CheckBox.new()
			c3.text = "棋艺社摆盘"
			c3.button_pressed = campus_world.chess_club_on
			c3.toggled.connect(func(on: bool) -> void: campus_world.set_chess_club(on))
			v.add_child(c3)
			var c4 := CheckBox.new()
			c4.text = "食堂隔板与座号"
			c4.button_pressed = campus_world.canteen_dividers_on
			c4.toggled.connect(func(on: bool) -> void: campus_world.set_canteen_dividers(on))
			v.add_child(c4)
			_add_modal_btn(v, "关闭", close_fn)


func _add_modal_title(parent: VBoxContainer, txt: String) -> void:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", AMBER)
	parent.add_child(l)


func _add_modal_text(parent: VBoxContainer, txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color.WHITE)
	parent.add_child(l)
	return l


func _add_modal_btn(parent: VBoxContainer, txt: String, on_click: Callable) -> void:
	var b := Button.new()
	b.text = txt
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.pressed.connect(on_click)
	parent.add_child(b)


func _release_active_screen() -> void:
	if _screen_2d_overlay != null:
		_screen_2d_overlay.visible = false
	if _screen_3d_bar != null:
		_screen_3d_bar.visible = false
	if _active_screen != null:
		var scr := _active_screen
		_active_screen = null
		if scr.is_fullscreen_2d:
			scr.set_fullscreen_2d(false, _root)
		scr.set_focused(false)
		if player != null and player.has_method("exit_screen_focus"):
			player.call("exit_screen_focus")
	elif player != null and player.has_method("is_screen_focused") and bool(player.call("is_screen_focused")):
		player.call("exit_screen_focus")


func toggle_active_screen_fullscreen() -> void:
	if _active_screen == null:
		return
	var next_2d := not _active_screen.is_fullscreen_2d
	_active_screen.set_fullscreen_2d(next_2d, _root)
	if next_2d and _screen_2d_overlay != null:
		_screen_2d_overlay.visible = false
	if _screen_3d_bar != null:
		_screen_3d_bar.visible = not next_2d
	if player != null and player.has_method("set_screen_fullscreen_2d"):
		player.call("set_screen_fullscreen_2d", next_2d)


func is_modal_open() -> bool:
	var screen_modal := campus_world != null and (campus_world.active_modal == CampusWorld.ActiveModal.SCREEN_601 or campus_world.active_modal == CampusWorld.ActiveModal.SCREEN_203)
	return _map_modal.visible or _plan_modal.visible or _views_modal.visible or _help_modal.visible or _world_modal_wrap.visible or screen_modal


func open_modal(which: String) -> void:
	close_all_modals()
	if player != null:
		player.set_mouse_captured(false)
	match which:
		"map":
			if campus_world != null and player != null:
				_map_modal.open_with_state(campus_world.scene_data.sites, player.collected_sites, player.avatar["pos"], float(player.avatar["yaw"]))
		"plan":
			if campus_world != null and player != null:
				_plan_modal.open_with_state(player.infer_current_plan_floor(), campus_world.scene_data.rooms, player.avatar["pos"], float(player.avatar["yaw"]))
		"views":
			_rebuild_views_grid()
			_views_modal.visible = true
		"help":
			_help_modal.visible = true
		"events":
			if campus_world != null:
				campus_world.set_active_modal(CampusWorld.ActiveModal.EVENTS)
		"generals":
			if campus_world != null:
				campus_world.set_active_modal(CampusWorld.ActiveModal.SCREEN_601)
		"doudizhu":
			if campus_world != null:
				campus_world.set_active_modal(CampusWorld.ActiveModal.SCREEN_203)


func toggle_modal(which: String) -> void:
	var already_open := false
	match which:
		"map": already_open = _map_modal.visible
		"plan": already_open = _plan_modal.visible
		"views": already_open = _views_modal.visible
		"help": already_open = _help_modal.visible
	if already_open:
		close_all_modals()
	else:
		open_modal(which)


func set_plan_floor(floor_num: int) -> void:
	if _plan_modal != null:
		_plan_modal.set_floor(floor_num)


func close_all_modals() -> void:
	if _map_modal != null:
		_map_modal.visible = false
	if _plan_modal != null:
		_plan_modal.visible = false
	if _views_modal != null:
		_views_modal.visible = false
	if _help_modal != null:
		_help_modal.visible = false
	_release_active_screen()
	if campus_world != null and campus_world.active_modal != CampusWorld.ActiveModal.NONE:
		campus_world.set_active_modal(CampusWorld.ActiveModal.NONE)


func set_hud_visible(on: bool) -> void:
	_hud_visible = on


func toggle_hud() -> void:
	_hud_visible = not _hud_visible


func set_debug_visible(on: bool) -> void:
	_debug_visible = on
	if _debug_panel != null:
		_debug_panel.visible = on
	if _dbg_btn_ctrl != null:
		_dbg_btn_ctrl.queue_redraw()


func toggle_debug() -> void:
	set_debug_visible(not _debug_visible)


func _process(delta: float) -> void:
	if player == null:
		return

	if weather != null and weather.current_weather != _last_screen_weather:
		_last_screen_weather = weather.current_weather
		if _screen_601 != null:
			_screen_601.apply_weather_tint(_last_screen_weather)
		if _screen_203 != null:
			_screen_203.apply_weather_tint(_last_screen_weather)
		if _screen_2d_overlay != null:
			_screen_2d_overlay.modulate = InteractiveScreen3D.get_2d_weather_modulate(_last_screen_weather)

	if _screen_2d_overlay != null:
		var show_2d_overlay := _active_screen != null and not _active_screen.is_fullscreen_2d and player.is_screen_focus_settled() and player.camera != null and _active_screen.sub_viewport != null
		if show_2d_overlay:
			_screen_2d_overlay.texture = _active_screen.sub_viewport.get_texture()
			var r := _active_screen.get_projected_screen_rect(player.camera)
			_screen_2d_overlay.position = r.position
			_screen_2d_overlay.size = r.size
			_screen_2d_overlay.visible = (r.size.x > 32.0 and r.size.y > 32.0)
		else:
			_screen_2d_overlay.visible = false

	var modal_any := is_modal_open()
	_hud_group.visible = _hud_visible and not modal_any

	# Toast
	if not player.toast_text.is_empty() and not modal_any:
		_toast_label.text = player.toast_text
		_toast_panel.visible = true
	else:
		_toast_panel.visible = false

	if modal_any:
		if _map_modal.visible:
			_map_modal.update_live_pose(player.avatar["pos"], float(player.avatar["yaw"]), player.collected_sites)
		elif _plan_modal.visible:
			_plan_modal.update_live_pose(player.avatar["pos"], float(player.avatar["yaw"]))
		return

	if not _hud_visible:
		return

	if player.place_name != _last_place_name:
		_last_place_name = player.place_name
		_place_label.text = _last_place_name
	var fp_st: int = 1 if bool(player.avatar["first_person"]) else 0
	if fp_st != _last_fp_bool:
		_last_fp_bool = fp_st
		_fp_mode_label.text = "第一人称" if fp_st == 1 else "第三人称"

	if weather != null:
		if weather.current_weather != _last_weather_idx:
			_last_weather_idx = weather.current_weather
			_weather_label.text = weather.weather_label()
			_weather_icon_ctrl.queue_redraw()
		var gi_st: int = 1 if weather.is_voxel_gi_enabled() else 0
		if gi_st != _last_gi_bool:
			_last_gi_bool = gi_st
			_gi_btn_ctrl.queue_redraw()
	var fly_st: int = 1 if bool(player.avatar["fly_mode"]) else 0
	if fly_st != _last_fly_bool:
		_last_fly_bool = fly_st
		_fly_btn_ctrl.queue_redraw()

	# Lift bar
	var lfl := player.get_active_lift_floor()
	if lfl != _last_lift_floor:
		_last_lift_floor = lfl
		_lift_bar.visible = lfl >= 0
		if lfl >= 0:
			for i in _lift_btns.size():
				var act := (i == lfl)
				var sb := _make_glass_style(15, Color(0.765, 0.475, 0.204, 0.96) if act else Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.22))
				_lift_btns[i].add_theme_stylebox_override("normal", sb)

	# Minimap & footprint pill
	if campus_world != null:
		var sites := campus_world.scene_data.sites
		_minimap.update_state(player.avatar["pos"], float(player.avatar["yaw"]), sites, player.collected_sites)
		var col_cnt := player.get_collected_count()
		if col_cnt != _last_collected_count:
			_last_collected_count = col_cnt
			_footprint_label.text = "足迹 %d / %d" % [col_cnt, sites.size()]

	# Prompt vs hint pill
	var pt := str(player.current_prompt.get("text", ""))
	var pk := int(player.current_prompt.get("kind", 0))
	if pt != _last_prompt_text or pk != _last_prompt_kind:
		_last_prompt_text = pt
		_last_prompt_kind = pk
		_prompt_panel.visible = not pt.is_empty()
		_hint_panel.visible = pt.is_empty()
		if not pt.is_empty():
			_prompt_btn.text = pt
			_prompt_lift_row.visible = (pk == CampusWorld.PromptKind.LIFT)
	if _hint_panel.visible:
		var cap_st: int = 1 if player.mouse_captured else 0
		if cap_st != _last_hint_captured:
			_last_hint_captured = cap_st
			_hint_label.text = "WASD 移动 · Shift 奔跑 · ESC 释放" if cap_st == 1 else "WASD 移动 · 单击锁定 · ESC 释放"

	_crosshair.visible = player.mouse_captured and bool(player.avatar["first_person"])

	# Debug panel (speed updates every frame; heavy stats throttled ~10 Hz)
	_debug_panel.visible = _debug_visible
	if _debug_visible and _dbg_speed_label != null:
		var dt_rng := player.get_dt_jitter_range_ms()
		_dbg_speed_label.text = "速率: %.3f m/s  |  帧时: %.1f..%.1f ms" % [
			player.get_current_speed(),
			dt_rng.x,
			dt_rng.y,
		]
	_debug_refresh_timer -= delta
	if _debug_visible and _debug_refresh_timer <= 0.0:
		_debug_refresh_timer = 0.10
		var dc := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		var p: Vector3 = player.avatar["pos"]
		var fov_val := player.camera.fov if player.camera != null else PlayerController.DEFAULT_FOV
		_dbg_stats_label.text = "FPS: %.1f (%.2f ms)  |  DC: %d  |  Prims: %.2fM" % [
			player.get_fps_smooth(),
			player.get_frame_ms_smooth(),
			dc,
			float(prims) / 1000000.0,
		]
		_dbg_pos_label.text = "坐标: (%.2f, %.2f, %.2f)  FOV: %.0f°  |  %s" % [
			p.x, p.y, p.z, fov_val,
			"飞行" if bool(player.avatar["fly_mode"]) else ("入座" if bool(player.avatar["seated"]) else "步行"),
		]
		if campus_world != null and not campus_world.scene_data.views.is_empty():
			var views := campus_world.scene_data.views
			var cur := player.current_view if (player.current_view >= 0 and player.current_view < views.size()) else 0
			_dbg_vp_label.text = "机位 [%d/%d]: %s" % [cur + 1, views.size(), str(views[cur]["name"])]
		else:
			_dbg_vp_label.text = "机位: -"

		_ui_sync_guard = true
		if weather != null:
			_dbg_gi_chk.button_pressed = weather.is_voxel_gi_enabled()
			_dbg_ssao_chk.button_pressed = weather.is_ssao_enabled()
			_dbg_ssil_chk.button_pressed = weather.is_ssil_enabled()
			_dbg_bloom_chk.button_pressed = weather.is_bloom_enabled()
		_ui_sync_guard = false
