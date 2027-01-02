class_name SettingsModal
extends Control

signal closed
signal settings_changed

const GLASS_BG := Color(0.068, 0.160, 0.194, 0.94)
const GLASS_BORDER := Color(1.0, 1.0, 1.0, 0.22)
const CARD_BG := Color(1.0, 1.0, 1.0, 0.05)
const AMBER := Color(1.0, 0.882, 0.604, 1.0)
const SUB_INK := Color(0.76, 0.87, 0.90, 0.92)
const TAB_ACTIVE_BG := Color(0.765, 0.475, 0.204, 0.92)
const TAB_IDLE_BG := Color(1.0, 1.0, 1.0, 0.08)

var _manager: SettingsManager
var _player: PlayerController
var _weather: WeatherAtmosphere
var _campus_world: CampusWorld
var _campus_loader: CampusLoader
var _planar_reflector: PlanarReflector
var _campus_ui: Node
var _font: Font

var _sync_guard: bool = false
var _active_tab: int = 0
var _tab_btns: Array[Button] = []
var _tab_pages: Array[Control] = []
var _chk_icon_off: Texture2D
var _chk_icon_on: Texture2D

# Graphics controls
var _opt_preset: OptionButton
var _opt_scale: OptionButton
var _opt_aa: OptionButton
var _opt_shadow: OptionButton
var _chk_ssil: CheckBox
var _chk_ssao: CheckBox
var _opt_ssr: OptionButton
var _chk_bloom: CheckBox
var _opt_clouds: OptionButton
var _chk_interior: CheckBox
var _chk_antitile: CheckBox
var _opt_rain: OptionButton
var _opt_wetness: OptionButton
var _opt_water: OptionButton
var _opt_mirror: OptionButton
var _opt_tree_lod: OptionButton

# Display controls
var _chk_fullscreen: CheckBox
var _opt_pacing: OptionButton
var _sld_fov: HSlider
var _lbl_fov: Label

# Control controls
var _sld_sens: HSlider
var _lbl_sens: Label
var _chk_invert_y: CheckBox
var _opt_default_fp: OptionButton

# Campus & auxiliary controls
var _chk_ev_banners: CheckBox
var _chk_ev_show: CheckBox
var _chk_ev_chess: CheckBox
var _chk_ev_dividers: CheckBox
var _chk_debug_overlay: CheckBox


func setup(
	font: Font,
	manager: SettingsManager,
	player: PlayerController,
	weather: WeatherAtmosphere,
	campus_world: CampusWorld,
	campus_loader: CampusLoader,
	planar_reflector: PlanarReflector,
	campus_ui: Node
) -> void:
	_font = font
	_manager = manager
	_player = player
	_weather = weather
	_campus_world = campus_world
	_campus_loader = campus_loader
	_planar_reflector = planar_reflector
	_campus_ui = campus_ui

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.50)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			emit_signal("closed")
	)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 560)
	var psb := StyleBoxFlat.new()
	psb.bg_color = GLASS_BG
	psb.border_color = GLASS_BORDER
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(18)
	psb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	psb.shadow_size = 18
	psb.content_margin_left = 22.0
	psb.content_margin_right = 22.0
	psb.content_margin_top = 18.0
	psb.content_margin_bottom = 16.0
	panel.add_theme_stylebox_override("panel", psb)
	center.add_child(panel)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 12)
	panel.add_child(root_v)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	root_v.add_child(hdr)

	var title := Label.new()
	title.text = "设置"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", AMBER)
	hdr.add_child(title)

	var close_x := Button.new()
	close_x.text = "×"
	close_x.custom_minimum_size = Vector2(32, 30)
	close_x.focus_mode = Control.FOCUS_NONE
	close_x.pressed.connect(func() -> void: emit_signal("closed"))
	hdr.add_child(close_x)

	# Tab strip
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	root_v.add_child(tab_row)
	var tab_names: Array[String] = ["画质", "显示", "操作", "校园"]
	for i in tab_names.size():
		var tb := Button.new()
		tb.text = tab_names[i]
		tb.focus_mode = Control.FOCUS_NONE
		tb.custom_minimum_size = Vector2(110, 32)
		var idx: int = i
		tb.pressed.connect(func() -> void: _switch_tab(idx))
		tab_row.add_child(tb)
		_tab_btns.append(tb)

	root_v.add_child(HSeparator.new())

	# Scrollable content area
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_v.add_child(scroll)

	var page_host := VBoxContainer.new()
	page_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ph_margin := MarginContainer.new()
	ph_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph_margin.add_theme_constant_override("margin_right", 12)
	ph_margin.add_theme_constant_override("margin_top", 2)
	ph_margin.add_theme_constant_override("margin_bottom", 4)
	scroll.add_child(ph_margin)
	ph_margin.add_child(page_host)

	_chk_icon_off = _make_checkbox_icon(false)
	_chk_icon_on = _make_checkbox_icon(true)

	_tab_pages.append(_build_graphics_page(page_host))
	_tab_pages.append(_build_display_page(page_host))
	_tab_pages.append(_build_controls_page(page_host))
	_tab_pages.append(_build_campus_page(page_host))

	root_v.add_child(HSeparator.new())

	# Footer
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	root_v.add_child(foot)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)

	var b_reset := Button.new()
	b_reset.text = "恢复默认"
	b_reset.focus_mode = Control.FOCUS_NONE
	b_reset.custom_minimum_size = Vector2(96, 32)
	b_reset.pressed.connect(_on_reset_defaults)
	foot.add_child(b_reset)

	var b_close := Button.new()
	b_close.text = "关闭"
	b_close.focus_mode = Control.FOCUS_NONE
	b_close.custom_minimum_size = Vector2(88, 32)
	b_close.pressed.connect(func() -> void: emit_signal("closed"))
	foot.add_child(b_close)

	_switch_tab(0)


func open_modal() -> void:
	sync_from_live_state()
	visible = true


func sync_from_live_state() -> void:
	if _manager == null:
		return
	_sync_guard = true
	if _player != null:
		_manager.fullscreen = _player.is_fullscreen_enabled()
		_manager.frame_pacing = _player.get_frame_pacing_mode()
		_manager.base_fov = _player.base_fov
	if _weather != null:
		_manager.ssil = _weather.is_ssil_enabled()
		_manager.ssao = _weather.is_ssao_enabled()
		_manager.ssr_mode = _weather.get_ssr_mode()
		_manager.bloom = _weather.is_bloom_enabled()
		_manager.rain_quality = _weather.get_rain_quality()
		_manager.rain_wetness = _weather.get_wetness_quality()
	_manager.quality_preset = _manager.detect_matching_preset()

	_select_by_id(_opt_preset, _manager.quality_preset)
	_select_float_option(_opt_scale, SettingsManager.RENDER_SCALE_OPTIONS, _manager.render_scale)
	_select_by_id(_opt_aa, _manager.aa_mode)
	_select_by_id(_opt_shadow, _manager.shadow_quality)
	_chk_ssil.button_pressed = _manager.ssil
	_chk_ssao.button_pressed = _manager.ssao
	_select_by_id(_opt_ssr, _manager.ssr_mode)
	_chk_bloom.button_pressed = _manager.bloom
	_select_by_id(_opt_clouds, _manager.cloud_steps)
	_chk_interior.button_pressed = _manager.interior_mapping
	_chk_antitile.button_pressed = _manager.anti_tile
	_select_by_id(_opt_rain, _manager.rain_quality)
	_select_by_id(_opt_wetness, _manager.rain_wetness)
	_select_by_id(_opt_water, _manager.water_reflection)
	_select_by_id(_opt_mirror, _manager.mirror_quality)
	_select_float_option(_opt_tree_lod, SettingsManager.TREE_LOD_OPTIONS, _manager.tree_lod)

	_chk_fullscreen.button_pressed = _manager.fullscreen
	_select_by_id(_opt_pacing, _manager.frame_pacing)
	_sld_fov.value = _manager.base_fov
	_lbl_fov.text = "%.0f°" % _manager.base_fov

	_sld_sens.value = _manager.mouse_sens
	_lbl_sens.text = "%.2f×" % _manager.mouse_sens
	_chk_invert_y.button_pressed = _manager.invert_y
	_select_by_id(_opt_default_fp, 1 if _manager.default_first_person else 0)

	if _campus_world != null:
		_chk_ev_banners.button_pressed = _campus_world.graduation_banners_on
		_chk_ev_show.button_pressed = _campus_world.auditorium_show_on
		_chk_ev_chess.button_pressed = _campus_world.chess_club_on
		_chk_ev_dividers.button_pressed = _campus_world.canteen_dividers_on
	_chk_debug_overlay.button_pressed = _manager.show_debug_overlay
	_sync_guard = false


func _switch_tab(idx: int) -> void:
	_active_tab = clampi(idx, 0, _tab_pages.size() - 1)
	for i in _tab_pages.size():
		_tab_pages[i].visible = (i == _active_tab)
	for i in _tab_btns.size():
		var sb := StyleBoxFlat.new()
		sb.bg_color = TAB_ACTIVE_BG if i == _active_tab else TAB_IDLE_BG
		sb.border_color = AMBER if i == _active_tab else Color(1.0, 1.0, 1.0, 0.14)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(8)
		_tab_btns[i].add_theme_stylebox_override("normal", sb)
		_tab_btns[i].add_theme_stylebox_override("hover", sb)
		_tab_btns[i].add_theme_color_override("font_color", Color.WHITE)


func _make_row(parent: VBoxContainer, label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size = Vector2(0, 32)
	parent.add_child(row)

	var l := Label.new()
	l.text = label_text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color.WHITE)
	row.add_child(l)
	return row


func _make_checkbox_icon(checked: bool) -> Texture2D:
	var s: int = 18
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var border_col := AMBER if checked else Color(0.86, 0.93, 0.95, 0.78)
	var fill_col := Color(0.82, 0.56, 0.22, 0.95) if checked else Color(1.0, 1.0, 1.0, 0.08)
	for y in range(1, s - 1):
		for x in range(1, s - 1):
			var on_edge: bool = (x == 1 or x == s - 2 or y == 1 or y == s - 2)
			var corner: bool = (x == 1 or x == s - 2) and (y == 1 or y == s - 2)
			if corner:
				continue
			img.set_pixel(x, y, border_col if on_edge else fill_col)
	if checked:
		var tick_col := Color(0.08, 0.14, 0.16, 1.0)
		var pts: Array[Vector2i] = [
			Vector2i(4, 9), Vector2i(5, 10), Vector2i(6, 11), Vector2i(7, 12),
			Vector2i(8, 11), Vector2i(9, 10), Vector2i(10, 9), Vector2i(11, 8),
			Vector2i(12, 7), Vector2i(13, 6),
		]
		for p: Vector2i in pts:
			img.set_pixel(p.x, p.y, tick_col)
			if p.y + 1 < s - 2:
				img.set_pixel(p.x, p.y + 1, tick_col)
	return ImageTexture.create_from_image(img)


func _style_checkbox(chk: CheckBox) -> void:
	chk.add_theme_icon_override("unchecked", _chk_icon_off)
	chk.add_theme_icon_override("checked", _chk_icon_on)
	chk.add_theme_icon_override("unchecked_disabled", _chk_icon_off)
	chk.add_theme_icon_override("checked_disabled", _chk_icon_on)
	chk.add_theme_constant_override("h_separation", 8)
	chk.add_theme_color_override("font_color", Color.WHITE)
	chk.add_theme_color_override("font_hover_color", AMBER)
	chk.add_theme_color_override("font_pressed_color", AMBER)


func _make_option(items: Array, width: float = 180.0) -> OptionButton:
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(width, 30)
	ob.focus_mode = Control.FOCUS_NONE
	for pair in items:
		ob.add_item(str(pair[0]), int(pair[1]))
	return ob


func _select_by_id(ob: OptionButton, target_id: int) -> void:
	for i in ob.item_count:
		if ob.get_item_id(i) == target_id:
			ob.select(i)
			return
	if ob.item_count > 0:
		ob.select(0)


func _select_float_option(ob: OptionButton, values: Array[float], target: float) -> void:
	var best_idx: int = 0
	var best_d: float = 1e9
	for i in values.size():
		var d: float = absf(values[i] - target)
		if d < best_d:
			best_d = d
			best_idx = i
	ob.select(best_idx)


func _build_graphics_page(parent: VBoxContainer) -> Control:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	parent.add_child(v)

	var preset_items := [
		[SettingsManager.PRESET_NAMES[0], 0],
		[SettingsManager.PRESET_NAMES[1], 1],
		[SettingsManager.PRESET_NAMES[2], 2],
		[SettingsManager.PRESET_NAMES[3], 3],
		[SettingsManager.PRESET_NAMES[4], 4],
	]
	_opt_preset = _make_option(preset_items, 180.0)
	_opt_preset.item_selected.connect(func(idx: int) -> void:
		if _sync_guard:
			return
		var pid: int = _opt_preset.get_item_id(idx)
		if pid >= 0 and pid <= 3:
			_manager.apply_preset(pid)
			_apply_and_save(false)
			sync_from_live_state()
	)
	_make_row(v, "画质预设").add_child(_opt_preset)

	v.add_child(HSeparator.new())

	_opt_scale = _make_option([["75%", 0], ["85%", 1], ["100%", 2]], 180.0)
	_opt_scale.item_selected.connect(func(idx: int) -> void:
		if _sync_guard:
			return
		_manager.render_scale = SettingsManager.RENDER_SCALE_OPTIONS[idx]
		_on_custom_graphics_changed()
	)
	_make_row(v, "渲染缩放").add_child(_opt_scale)

	_opt_aa = _make_option([
		["关闭", 0],
		["FXAA", 1],
		["MSAA 2×", 2],
		["MSAA 2× + FXAA", 3],
		["MSAA 4× + FXAA", 4],
	], 180.0)
	_opt_aa.item_selected.connect(func(idx: int) -> void:
		if _sync_guard:
			return
		_manager.aa_mode = _opt_aa.get_item_id(idx)
		_on_custom_graphics_changed()
	)
	_make_row(v, "抗锯齿").add_child(_opt_aa)

	_opt_shadow = _make_option([
		["低", 0],
		["中", 1],
		["高", 2],
		["极高", 3],
	], 180.0)
	_opt_shadow.item_selected.connect(func(idx: int) -> void:
		if _sync_guard:
			return
		_manager.shadow_quality = _opt_shadow.get_item_id(idx)
		_on_custom_graphics_changed()
	)
	_make_row(v, "阴影质量").add_child(_opt_shadow)

	# GI / Post-processing toggles in compact 2x2 grid
	var gi_grid := GridContainer.new()
	gi_grid.columns = 2
	gi_grid.add_theme_constant_override("h_separation", 24)
	gi_grid.add_theme_constant_override("v_separation", 4)
	v.add_child(gi_grid)

	_chk_ssil = CheckBox.new()
	_chk_ssil.text = "SSIL 间接光"
	_chk_ssil.focus_mode = Control.FOCUS_NONE
	_style_checkbox(_chk_ssil)
	_chk_ssil.toggled.connect(func(on: bool) -> void:
		if _sync_guard:
			return
		_manager.ssil = on
		_on_custom_graphics_changed()
	)
	gi_grid.add_child(_chk_ssil)

	_chk_ssao = CheckBox.new()
	_chk_ssao.text = "SSAO 遮蔽"
	_chk_ssao.focus_mode = Control.FOCUS_NONE
	_style_checkbox(_chk_ssao)
	_chk_ssao.toggled.connect(func(on: bool) -> void:
		if _sync_guard:
			return
		_manager.ssao = on
		_on_custom_graphics_changed()
	)
	gi_grid.add_child(_chk_ssao)

	_chk_bloom = CheckBox.new()
	_chk_bloom.text = "Bloom 辉光"
	_chk_bloom.focus_mode = Control.FOCUS_NONE
	_style_checkbox(_chk_bloom)
	_chk_bloom.toggled.connect(func(on: bool) -> void:
		if _sync_guard:
			return
		_manager.bloom = on
		_on_custom_graphics_changed()
	)
	gi_grid.add_child(_chk_bloom)

	_opt_ssr = _make_option([["关闭", 0], ["仅雨天", 1], ["开启", 2]], 180.0)
	_opt_ssr.item_selected.connect(func(idx: int) -> void:
		if _sync_guard:
			return
		_manager.ssr_mode = _opt_ssr.get_item_id(idx)
		_on_custom_graphics_changed()
	)
	_make_row(v, "SSR 屏幕空间反射").add_child(_opt_ssr)

	_opt_clouds = _make_option([["关闭", 0], ["低", 6], ["中", 8], ["高", 16]], 180.0)
	_opt_clouds.item_selected.connect(func(idx: int) -> void:
		if _sync_guard:
			return
		_manager.cloud_steps = _opt_clouds.get_item_id(idx)
		_on_custom_graphics_changed()
	)
	_make_row(v, "体积云").add_child(_opt_clouds)

	var mat_row := HBoxContainer.new()
	mat_row.add_theme_constant_override("separation", 24)
	v.add_child(mat_row)
	_chk_interior = CheckBox.new()
	_chk_interior.text = "玻璃室内视差"
	_chk_interior.focus_mode = Control.FOCUS_NONE
	_style_checkbox(_chk_interior)
	_chk_interior.toggled.connect(func(on: bool) -> void:
		if _sync_guard:
			return
		_manager.interior_mapping = on
		_on_custom_graphics_changed()
	)
	mat_row.add_child(_chk_interior)
	_chk_antitile = CheckBox.new()
	_chk_antitile.text = "纹理反平铺"
	_chk_antitile.focus_mode = Control.FOCUS_NONE
	_style_checkbox(_chk_antitile)
	_chk_antitile.toggled.connect(func(on: bool) -> void:
		if _sync_guard:
			return
		_manager.anti_tile = on
		_on_custom_graphics_changed()
	)
	mat_row.add_child(_chk_antitile)

	_opt_rain = _make_option([
		["低", 0],
		["中", 1],
		["高", 2],
	], 180.0)
	_opt_rain.item_selected.connect(func(idx: int) -> void:
		if _sync_guard:
			return
		_manager.rain_quality = _opt_rain.get_item_id(idx)
		_on_custom_graphics_changed()
	)
	_make_row(v, "雨天特效").add_child(_opt_rain)

	_opt_wetness = _make_option([
		["关闭", 0],
		["基础湿润", 1],
		["积水与涟漪", 2],
		["完整积水", 3],
	], 180.0)
	_opt_wetness.item_selected.connect(func(idx: int) -> void:
		if _sync_guard:
			return
		_manager.rain_wetness = _opt_wetness.get_item_id(idx)
		_on_custom_graphics_changed()
	)
	_make_row(v, "雨天地表潮湿").add_child(_opt_wetness)

	_opt_water = _make_option([
		["低", 0],
		["中", 1],
		["高", 2],
	], 180.0)
	_opt_water.item_selected.connect(func(idx: int) -> void:
		if _sync_guard:
			return
		_manager.water_reflection = _opt_water.get_item_id(idx)
		_on_custom_graphics_changed()
	)
	_make_row(v, "水面反射").add_child(_opt_water)

	_opt_mirror = _make_option([
		["关闭", 0],
		["中", 1],
		["高", 2],
	], 180.0)
	_opt_mirror.item_selected.connect(func(idx: int) -> void:
		if _sync_guard:
			return
		_manager.mirror_quality = _opt_mirror.get_item_id(idx)
		_on_custom_graphics_changed()
	)
	_make_row(v, "镜面反射").add_child(_opt_mirror)

	_opt_tree_lod = _make_option([
		["低", 0],
		["中", 1],
		["高", 2],
		["极高", 3],
	], 180.0)
	_opt_tree_lod.item_selected.connect(func(idx: int) -> void:
		if _sync_guard:
			return
		_manager.tree_lod = SettingsManager.TREE_LOD_OPTIONS[idx]
		_on_custom_graphics_changed()
	)
	_make_row(v, "几何与树木细节").add_child(_opt_tree_lod)

	return v


func _build_display_page(parent: VBoxContainer) -> Control:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12)
	parent.add_child(v)

	_chk_fullscreen = CheckBox.new()
	_chk_fullscreen.text = "全屏 (F11)"
	_chk_fullscreen.focus_mode = Control.FOCUS_NONE
	_style_checkbox(_chk_fullscreen)
	_chk_fullscreen.toggled.connect(func(on: bool) -> void:
		if _sync_guard:
			return
		_manager.fullscreen = on
		if _player != null:
			_player.set_fullscreen_enabled(on)
		_manager.save_to_disk()
	)
	v.add_child(_chk_fullscreen)

	var hz: float = DisplayServer.screen_get_refresh_rate()
	if hz < 30.0:
		hz = 60.0
	var div2: int = maxi(30, int(round(hz / 2.0)))
	var div3: int = maxi(24, int(round(hz / 3.0)))
	_opt_pacing = _make_option([
		["关闭", 0],
		["VSync", 1],
		["%d FPS" % div2, 2],
		["%d FPS" % div3, 3],
		["Mailbox", 4],
	], 180.0)
	_opt_pacing.item_selected.connect(func(idx: int) -> void:
		if _sync_guard:
			return
		_manager.frame_pacing = _opt_pacing.get_item_id(idx)
		if _player != null:
			_player.set_frame_pacing_mode(_manager.frame_pacing)
		_manager.save_to_disk()
	)
	_make_row(v, "垂直同步").add_child(_opt_pacing)

	var fov_row := _make_row(v, "视野 (FOV)")
	_sld_fov = HSlider.new()
	_sld_fov.min_value = 50.0
	_sld_fov.max_value = 75.0
	_sld_fov.step = 1.0
	_sld_fov.custom_minimum_size = Vector2(180, 24)
	_sld_fov.value_changed.connect(func(val: float) -> void:
		_lbl_fov.text = "%.0f°" % val
		if _sync_guard:
			return
		_manager.base_fov = val
		if _player != null:
			_player.set_base_fov(val)
		_manager.save_to_disk()
	)
	fov_row.add_child(_sld_fov)
	_lbl_fov = Label.new()
	_lbl_fov.custom_minimum_size = Vector2(44, 0)
	_lbl_fov.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fov_row.add_child(_lbl_fov)

	return v


func _build_controls_page(parent: VBoxContainer) -> Control:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12)
	parent.add_child(v)

	var sens_row := _make_row(v, "鼠标灵敏度")
	_sld_sens = HSlider.new()
	_sld_sens.min_value = 0.3
	_sld_sens.max_value = 2.5
	_sld_sens.step = 0.05
	_sld_sens.custom_minimum_size = Vector2(180, 24)
	_sld_sens.value_changed.connect(func(val: float) -> void:
		_lbl_sens.text = "%.2f×" % val
		if _sync_guard:
			return
		_manager.mouse_sens = val
		if _player != null:
			_player.mouse_sens_scale = val
		_manager.save_to_disk()
	)
	sens_row.add_child(_sld_sens)
	_lbl_sens = Label.new()
	_lbl_sens.custom_minimum_size = Vector2(52, 0)
	_lbl_sens.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sens_row.add_child(_lbl_sens)

	_chk_invert_y = CheckBox.new()
	_chk_invert_y.text = "反转 Y 轴"
	_chk_invert_y.focus_mode = Control.FOCUS_NONE
	_style_checkbox(_chk_invert_y)
	_chk_invert_y.toggled.connect(func(on: bool) -> void:
		if _sync_guard:
			return
		_manager.invert_y = on
		if _player != null:
			_player.invert_y = on
		_manager.save_to_disk()
	)
	v.add_child(_chk_invert_y)

	_opt_default_fp = _make_option([["第一人称", 1], ["第三人称", 0]], 180.0)
	_opt_default_fp.item_selected.connect(func(idx: int) -> void:
		if _sync_guard:
			return
		_manager.default_first_person = (_opt_default_fp.get_item_id(idx) == 1)
		if _player != null:
			_player.set_first_person(_manager.default_first_person)
		_manager.save_to_disk()
	)
	_make_row(v, "默认视角").add_child(_opt_default_fp)

	return v


func _build_campus_page(parent: VBoxContainer) -> Control:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	parent.add_child(v)

	var ev_title := Label.new()
	ev_title.text = "场景布景"
	ev_title.add_theme_font_size_override("font_size", 14)
	ev_title.add_theme_color_override("font_color", AMBER)
	v.add_child(ev_title)

	var ev_grid := GridContainer.new()
	ev_grid.columns = 2
	ev_grid.add_theme_constant_override("h_separation", 24)
	ev_grid.add_theme_constant_override("v_separation", 6)
	v.add_child(ev_grid)

	_chk_ev_banners = CheckBox.new()
	_chk_ev_banners.text = "毕业季长联"
	_chk_ev_banners.focus_mode = Control.FOCUS_NONE
	_style_checkbox(_chk_ev_banners)
	_chk_ev_banners.toggled.connect(func(on: bool) -> void:
		if not _sync_guard and _campus_world != null:
			_campus_world.set_graduation_banners(on)
	)
	ev_grid.add_child(_chk_ev_banners)

	_chk_ev_show = CheckBox.new()
	_chk_ev_show.text = "礼堂演出灯光"
	_chk_ev_show.focus_mode = Control.FOCUS_NONE
	_style_checkbox(_chk_ev_show)
	_chk_ev_show.toggled.connect(func(on: bool) -> void:
		if not _sync_guard and _campus_world != null:
			_campus_world.set_auditorium_show(on)
	)
	ev_grid.add_child(_chk_ev_show)

	_chk_ev_chess = CheckBox.new()
	_chk_ev_chess.text = "棋艺社摆盘"
	_chk_ev_chess.focus_mode = Control.FOCUS_NONE
	_style_checkbox(_chk_ev_chess)
	_chk_ev_chess.toggled.connect(func(on: bool) -> void:
		if not _sync_guard and _campus_world != null:
			_campus_world.set_chess_club(on)
	)
	ev_grid.add_child(_chk_ev_chess)

	_chk_ev_dividers = CheckBox.new()
	_chk_ev_dividers.text = "食堂隔板与座号"
	_chk_ev_dividers.focus_mode = Control.FOCUS_NONE
	_style_checkbox(_chk_ev_dividers)
	_chk_ev_dividers.toggled.connect(func(on: bool) -> void:
		if not _sync_guard and _campus_world != null:
			_campus_world.set_canteen_dividers(on)
	)
	ev_grid.add_child(_chk_ev_dividers)

	v.add_child(HSeparator.new())

	_chk_debug_overlay = CheckBox.new()
	_chk_debug_overlay.text = "性能监控 (F3)"
	_chk_debug_overlay.focus_mode = Control.FOCUS_NONE
	_style_checkbox(_chk_debug_overlay)
	_chk_debug_overlay.toggled.connect(func(on: bool) -> void:
		if _sync_guard:
			return
		_manager.show_debug_overlay = on
		if _campus_ui != null and _campus_ui.has_method("set_debug_visible"):
			_campus_ui.call("set_debug_visible", on)
		_manager.save_to_disk()
	)
	v.add_child(_chk_debug_overlay)

	var tuner_row := _make_row(v, "光照实时调参 (F8)")
	var tuner_btn := Button.new()
	tuner_btn.text = "打开面板"
	tuner_btn.focus_mode = Control.FOCUS_NONE
	tuner_btn.custom_minimum_size = Vector2(112, 30)
	tuner_btn.pressed.connect(func() -> void:
		emit_signal("closed")
		if _campus_ui != null and _campus_ui.has_method("set_lighting_tuner_visible"):
			_campus_ui.call("set_lighting_tuner_visible", true)
	)
	tuner_row.add_child(tuner_btn)

	return v


func _on_custom_graphics_changed() -> void:
	_manager.quality_preset = _manager.detect_matching_preset()
	_sync_guard = true
	_select_by_id(_opt_preset, _manager.quality_preset)
	_sync_guard = false
	_apply_and_save(false)


func _on_reset_defaults() -> void:
	_manager.reset_defaults()
	_apply_and_save(true)
	sync_from_live_state()


func _apply_and_save(apply_window_and_fp: bool) -> void:
	_manager.apply_to_scene(
		get_viewport(),
		_weather,
		_campus_loader,
		_planar_reflector,
		_player,
		_campus_ui,
		apply_window_and_fp
	)
	_manager.save_to_disk()
	emit_signal("settings_changed")
