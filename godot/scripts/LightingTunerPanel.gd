class_name LightingTunerPanel
extends Control

const EXPORT_PATH := "user://lighting_tuner_export.json"
const WEATHER_KEYS := ["0_sunny", "1_dusk", "2_rain", "3_night"]
const WEATHER_LABELS := ["晴朗", "落日", "阵雨", "雨夜"]

var _weather: WeatherAtmosphere = null
var _player: PlayerController = null
var _campus_world: CampusWorld = null
var _campus_loader: CampusLoader = null
var _campus_ui: Node = null

var _built: bool = false
var _panel: PanelContainer = null
var _status_label: Label = null
var _footer_status: Label = null
var _weather_btns: Array[Button] = []

var _controls: Dictionary = {}
var _value_labels: Dictionary = {}
var _fmt_map: Dictionary = {}
var _updating_ui: bool = false
var _last_weather: int = -1
var _status_timer: float = 0.0
var _last_refl_ready: bool = true


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(false)


func setup(
	w: WeatherAtmosphere,
	p: PlayerController,
	cw: CampusWorld,
	cl: CampusLoader,
	ui: Node
) -> void:
	_weather = w
	_player = p
	_campus_world = cw
	_campus_loader = cl
	_campus_ui = ui


func is_open() -> bool:
	return visible


func set_open(on: bool) -> void:
	if on:
		if not _built:
			_build_ui()
			_built = true
		_last_weather = _cur_weather()
		_sync_ui_from_weather()
		_update_weather_btn_highlight()
		_refresh_status()
		visible = true
		set_process(true)
	else:
		visible = false
		set_process(false)


func _cur_weather() -> int:
	if _weather == null:
		return 0
	return clampi(_weather.current_weather, 0, 3)


func _make_box_style(bg: Color, border: Color, radius: int = 8, bw: int = 1, pad_h: int = 8, pad_v: int = 5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_h)
	sb.content_margin_right = float(pad_h)
	sb.content_margin_top = float(pad_v)
	sb.content_margin_bottom = float(pad_v)
	return sb


func _style_button(btn: Button, bg: Color, hover_bg: Color, border: Color = Color(1.0, 1.0, 1.0, 0.16), font_size: int = 12) -> void:
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Color(0.92, 0.95, 0.98, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	btn.add_theme_stylebox_override("normal", _make_box_style(bg, border, 6, 1, 7, 4))
	btn.add_theme_stylebox_override("hover", _make_box_style(hover_bg, Color(1.0, 1.0, 1.0, 0.30), 6, 1, 7, 4))
	btn.add_theme_stylebox_override("pressed", _make_box_style(hover_bg.darkened(0.15), Color(0.98, 0.80, 0.45, 0.70), 6, 1, 7, 4))
	btn.focus_mode = Control.FOCUS_NONE


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -382.0
	_panel.offset_right = -12.0
	_panel.offset_top = 12.0
	_panel.offset_bottom = -12.0
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.055, 0.082, 0.118, 0.92), Color(0.45, 0.65, 0.85, 0.32), 10, 1, 10, 10))
	add_child(_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	_panel.add_child(outer)

	# Header
	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 6)
	outer.add_child(head_row)

	var title := Label.new()
	title.text = "光照实时调参 · 全校 LightmapGI"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.60, 1.0))
	head_row.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "关闭 [F8]"
	_style_button(close_btn, Color(0.14, 0.20, 0.28, 0.95), Color(0.22, 0.32, 0.44, 1.0), Color(0.55, 0.78, 0.96, 0.40), 11)
	close_btn.pressed.connect(func() -> void:
		if _campus_ui != null and _campus_ui.has_method("set_lighting_tuner_visible"):
			_campus_ui.call("set_lighting_tuner_visible", false)
		else:
			set_open(false)
	)
	head_row.add_child(close_btn)

	_status_label = Label.new()
	_status_label.text = "FPS -- | -- | --"
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.add_theme_color_override("font_color", Color(0.76, 0.86, 0.95, 1.0))
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(_status_label)

	var hint := Label.new()
	hint.text = "ESC 释放鼠标拖滑条 · 点击画面漫游 · F8 隐显"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.62, 0.72, 0.82, 0.92))
	outer.add_child(hint)

	# Scrollable body
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	scroll.add_child(body)

	# Section 0: Exposure & SSR comparison switches
	_add_section_header(body, "0. 曝光与反射对照")
	_add_toggle_row(body, "fixed_exposure", "固定曝光对照 (关自动曝光)")
	_add_option_row(body, "ssr_mode", "SSR 屏幕空间反射", [
		["关闭", 0],
		["仅雨天", 1],
		["开启", 2],
	])

	# Weather switch row
	_add_section_header(body, "天气切换（每档独立记忆，仅当前会话生效）")
	var w_row := HBoxContainer.new()
	w_row.add_theme_constant_override("separation", 4)
	body.add_child(w_row)
	_weather_btns.clear()
	for wi in range(4):
		var wb := Button.new()
		wb.text = str(WEATHER_LABELS[wi])
		wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_button(wb, Color(0.11, 0.16, 0.22, 0.95), Color(0.18, 0.27, 0.36, 1.0))
		var cap_wi: int = wi
		wb.pressed.connect(func() -> void:
			if _weather != null:
				_weather.apply_weather(cap_wi)
				_handle_weather_changed(cap_wi)
		)
		w_row.add_child(wb)
		_weather_btns.append(wb)

	# Preset row
	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 4)
	body.add_child(preset_row)

	var p_btn_reset := Button.new()
	p_btn_reset.text = "重置当前天气"
	p_btn_reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(p_btn_reset, Color(0.14, 0.22, 0.30, 0.95), Color(0.20, 0.32, 0.44, 1.0), Color(1.0, 1.0, 1.0, 0.16), 11)
	p_btn_reset.pressed.connect(func() -> void:
		if _weather == null:
			return
		var cur: int = _cur_weather()
		_weather.clear_weather_lighting_override(cur)
		_sync_ui_from_weather()
		_refresh_status()
		_footer_status.text = "已重置当前天气：%s" % _weather.weather_label()
	)
	preset_row.add_child(p_btn_reset)

	var p_btn_reset_all := Button.new()
	p_btn_reset_all.text = "重置全部天气"
	p_btn_reset_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(p_btn_reset_all, Color(0.18, 0.20, 0.30, 0.95), Color(0.26, 0.29, 0.44, 1.0), Color(1.0, 1.0, 1.0, 0.16), 11)
	p_btn_reset_all.pressed.connect(func() -> void:
		if _weather == null:
			return
		_weather.clear_all_lighting_overrides()
		_sync_ui_from_weather()
		_refresh_status()
		_footer_status.text = "已重置全部天气为内置默认值"
	)
	preset_row.add_child(p_btn_reset_all)

	# Standardized FOV=64 verification teleport grid (3x4)
	_add_section_header(body, "标准验证机位（统一锁定 FOV=64°）")
	var tp_grid := GridContainer.new()
	tp_grid.columns = 3
	tp_grid.add_theme_constant_override("h_separation", 4)
	tp_grid.add_theme_constant_override("v_separation", 4)
	body.add_child(tp_grid)

	_add_tp_button(tp_grid, "进德广场→外墙", func() -> void:
		_teleport_pose(Vector3(-3.70, 0.07, 79.80), 0.103, 0.14, "进德广场 → 南立面")
	)
	_add_tp_button(tp_grid, "进德2F走廊", func() -> void:
		_teleport_pose(Vector3(-22.0, 4.05, 38.60), 1.45, -0.04, "进德楼 · 2F走廊")
	)
	_add_tp_button(tp_grid, "进德西办公", func() -> void:
		_teleport_pose(Vector3(-27.5, 4.05, 41.20), 2.35, -0.22, "进德楼 · 西办公室")
	)
	_add_tp_button(tp_grid, "进德建模室Ⅰ", func() -> void:
		_teleport_pose(Vector3(-2.50, 4.05, 44.55), -1.57, -0.08, "进德楼 · 建模室Ⅰ")
	)
	_add_tp_button(tp_grid, "进德5F力学室", func() -> void:
		_teleport_pose(Vector3(-6.0, 16.20, 42.20), 3.14, -0.08, "进德楼 · 5F力学实验室")
	)
	_add_tp_button(tp_grid, "格物2F化学室", func() -> void:
		_teleport_pose(Vector3(12.36, 4.05, -46.42), 0.27, -0.05, "格物楼 · 2F化学实验室")
	)
	_add_tp_button(tp_grid, "格物1F大厅", func() -> void:
		_teleport_pose(Vector3(0.0, 0.07, -45.62), 0.0, 0.02, "格物楼 · 1F大厅")
	)
	_add_tp_button(tp_grid, "东205走廊", _teleport_east_205_corridor)
	_add_tp_button(tp_grid, "东203教室", func() -> void:
		if _player != null:
			_player.apply_classroom(1, 2, 2)
			if _player.camera != null:
				_player.camera.keep_aspect = Camera3D.KEEP_HEIGHT
				_player.camera.fov = 64.0
	)
	_add_tp_button(tp_grid, "状元桥", func() -> void:
		if _player != null:
			_player.reset_to_bridge(false)
			if _player.camera != null:
				_player.camera.keep_aspect = Camera3D.KEEP_HEIGHT
				_player.camera.fov = 64.0
	)
	_add_tp_button(tp_grid, "聚清园→教学楼", func() -> void:
		_teleport_pose(Vector3(14.5, 0.07, 15.5), -2.55, 0.14, "聚清园 → 致知/进德")
	)
	_add_tp_button(tp_grid, "飞/步切换", func() -> void:
		if _player != null:
			_player.toggle_fly_mode()
	)

	# Section 1: Auto-exposure & tonemap
	_add_section_header(body, "1. 自动曝光与色调")
	_add_toggle_row(body, "ae_enabled", "auto_exposure_enabled")
	_add_slider_row(body, "ae_scale", "ae_scale", 0.040, 0.350, 0.005, "%.3f")
	_add_slider_row(body, "ae_min", "ae_min", 20.0, 120.0, 2.0, "%.0f")
	_add_slider_row(body, "ae_max", "ae_max", 30.0, 240.0, 2.0, "%.0f")
	_add_slider_row(body, "exposure", "tonemap_exposure", 0.50, 1.50, 0.02, "%.2f")

	# Section 2: Ambient / Sun or Moon / Fog
	_add_section_header(body, "2. 环境光 / 太阳或月光 / 雾")
	_add_slider_row(body, "ambient_energy", "ambient_light_energy", 0.00, 1.20, 0.01, "%.2f")
	_add_slider_row(body, "sun_energy", "sun_energy (太阳/月光)", 0.00, 3.00, 0.01, "%.2f")
	_add_slider_row(body, "fog_density", "fog_density", 0.0000, 0.0100, 0.0005, "%.4f")
	_add_slider_row(body, "fog_aerial", "fog_aerial_persp", 0.00, 1.00, 0.02, "%.2f")

	# Section 3: Outdoor lights & probes
	_add_section_header(body, "3. 室外路灯与反射探针")
	_add_slider_row(body, "outdoor_lamp_mult", "室外路灯倍率", 0.00, 1.50, 0.05, "%.2f")
	_add_slider_row(body, "outdoor_probe_mult", "室外反射探针倍率", 0.00, 1.50, 0.05, "%.2f")

	# Section 4: Water body brightness & reflection gain
	_add_section_header(body, "4. 水面通透度与反射")
	_add_slider_row(body, "water_body_light", "water_body_light (水体亮度)", 0.00, 1.20, 0.01, "%.2f")
	_add_slider_row(body, "water_refl_gain", "water_refl_gain (水面反光)", 0.20, 1.30, 0.02, "%.2f")

	# Section 5: Live rain & wetness tuning
	_add_section_header(body, "5. 降雨与潮湿实时调参（阵雨 / 雨夜生效）")
	var rain_reset_btn := Button.new()
	rain_reset_btn.text = "重置降雨与潮湿参数"
	_style_button(rain_reset_btn, Color(0.14, 0.22, 0.30, 0.95), Color(0.20, 0.32, 0.44, 1.0), Color(1.0, 1.0, 1.0, 0.16), 11)
	rain_reset_btn.pressed.connect(func() -> void:
		if _weather == null:
			return
		_weather.clear_rain_tuning_override()
		_sync_ui_from_weather()
		_refresh_status()
		_footer_status.text = "已重置降雨与潮湿参数为默认值"
	)
	body.add_child(rain_reset_btn)
	_add_slider_row(body, "rain_alpha", "雨丝透明度 (near)", 0.04, 1.00, 0.02, "%.2f")
	_add_slider_row(body, "rain_far_alpha", "中远雨丝透明度 (far)", 0.00, 0.60, 0.02, "%.2f")
	_add_slider_row(body, "rain_length", "雨丝长度 (m)", 0.06, 0.50, 0.01, "%.2f")
	_add_slider_row(body, "rain_width_mm", "雨丝宽度 (mm)", 0.8, 8.0, 0.2, "%.1f")
	_add_slider_row(body, "rain_near_dist", "近景淡入距离 (m)", 0.30, 3.00, 0.10, "%.2f")
	_add_slider_row(body, "rain_coverage_exp", "远距细化衰减 (cov exp)", 0.00, 1.00, 0.05, "%.2f")
	_add_slider_row(body, "rain_bg_aware", "背景自适应 (bg aware)", 0.00, 1.00, 0.05, "%.2f")
	_add_slider_row(body, "rain_sky_suppress", "亮天抑制 (sky suppress)", 0.00, 0.90, 0.05, "%.2f")
	_add_slider_row(body, "rain_night_min", "雨夜暗空保底可见度", 0.04, 1.00, 0.02, "%.2f")
	_add_slider_row(body, "rain_speed", "下落速度 (m/s)", 6.0, 22.0, 0.5, "%.1f")
	_add_slider_row(body, "rain_wind", "风偏斜强度 (0=垂直)", 0.00, 1.00, 0.02, "%.2f")
	_add_slider_row(body, "rain_splash_alpha", "落地微水花透明度", 0.00, 1.00, 0.02, "%.2f")
	_add_slider_row(body, "rain_halo_strength", "雨夜路灯光晕强度", 0.00, 0.50, 0.01, "%.2f")
	_add_option_row(body, "wet_quality", "雨天地表潮湿档位", [
		["关闭", 0],
		["基础湿润", 1],
		["积水与涟漪", 2],
		["完整积水", 3],
	])
	_add_slider_row(body, "wet_intensity", "潮湿总强度", 0.00, 1.50, 0.05, "%.2f")
	_add_slider_row(body, "wet_darken", "浸湿变暗 (darken)", 0.00, 0.60, 0.02, "%.2f")
	_add_slider_row(body, "wet_roughness", "湿面粗糙度 (rough)", 0.05, 0.55, 0.01, "%.2f")
	_add_slider_row(body, "wet_puddle", "积水范围 (puddle)", 0.00, 1.00, 0.05, "%.2f")
	_add_slider_row(body, "wet_ripple", "积水涟漪 (ripple)", 0.00, 1.00, 0.05, "%.2f")

	# Footer
	outer.add_child(HSeparator.new())

	var foot_row := HBoxContainer.new()
	foot_row.add_theme_constant_override("separation", 6)
	outer.add_child(foot_row)

	var refresh_btn := Button.new()
	refresh_btn.text = "刷新水面 & 反射探针"
	refresh_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(refresh_btn, Color(0.12, 0.24, 0.34, 0.96), Color(0.18, 0.36, 0.50, 1.0), Color(0.45, 0.78, 1.0, 0.45))
	refresh_btn.pressed.connect(_trigger_reflection_refresh)
	foot_row.add_child(refresh_btn)

	var export_btn := Button.new()
	export_btn.text = "导出参数 (JSON + 复制)"
	export_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(export_btn, Color(0.16, 0.36, 0.22, 0.96), Color(0.22, 0.48, 0.30, 1.0), Color(0.55, 0.95, 0.65, 0.45))
	export_btn.pressed.connect(_export_params)
	foot_row.add_child(export_btn)

	_footer_status = Label.new()
	_footer_status.text = "就绪（隐藏时零开销；修改仅当前会话有效）"
	_footer_status.add_theme_font_size_override("font_size", 11)
	_footer_status.add_theme_color_override("font_color", Color(0.75, 0.88, 0.78, 0.95))
	_footer_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(_footer_status)


func _add_section_header(parent: VBoxContainer, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.62, 0.84, 1.0, 0.95))
	parent.add_child(lbl)


func _add_tp_button(grid: GridContainer, label: String, action: Callable) -> void:
	var btn := Button.new()
	btn.text = label
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(btn, Color(0.11, 0.16, 0.22, 0.95), Color(0.19, 0.28, 0.38, 1.0), Color(1.0, 1.0, 1.0, 0.15), 11)
	btn.pressed.connect(action)
	grid.add_child(btn)


func _add_option_row(parent: VBoxContainer, key: String, label_text: String, items: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var name_lbl := Label.new()
	name_lbl.text = label_text
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 11)
	name_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.97, 1.0))
	row.add_child(name_lbl)

	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(130.0, 24.0)
	ob.focus_mode = Control.FOCUS_NONE
	ob.add_theme_font_size_override("font_size", 11)
	for pair_var: Variant in items:
		var pair: Array = pair_var as Array
		ob.add_item(str(pair[0]), int(pair[1]))
	ob.item_selected.connect(func(idx: int) -> void:
		if _updating_ui or _weather == null:
			return
		var sel_id: int = ob.get_item_id(idx)
		if key == "ssr_mode":
			_weather.set_ssr_mode(sel_id)
			var names: Array[String] = ["关闭", "仅雨天", "开启"]
			_footer_status.text = "SSR 屏幕空间反射：%s" % names[clampi(sel_id, 0, 2)]
		elif key == "wet_quality":
			_weather.set_wetness_quality(sel_id)
			var wnames: Array[String] = ["关闭", "基础湿润", "积水与涟漪", "完整积水"]
			_footer_status.text = "雨天地表潮湿：%s" % wnames[clampi(sel_id, 0, 3)]
		_refresh_status()
	)
	row.add_child(ob)
	_controls[key] = ob


func _add_toggle_row(parent: VBoxContainer, key: String, label_text: String) -> void:
	var cb := CheckButton.new()
	cb.text = label_text
	cb.focus_mode = Control.FOCUS_NONE
	cb.add_theme_font_size_override("font_size", 12)
	cb.add_theme_color_override("font_color", Color(0.92, 0.94, 0.97, 1.0))
	cb.toggled.connect(func(on: bool) -> void:
		if _updating_ui or _weather == null:
			return
		if key == "fixed_exposure":
			_weather.set_fixed_exposure_mode(on)
			_sync_ui_from_weather()
			_footer_status.text = "曝光模式：%s" % ("固定曝光对照" if on else "游戏自动曝光")
		elif key == "ssr_enabled":
			_weather.set_ssr_enabled(on)
			_footer_status.text = "SSR 屏幕空间反射：%s" % ("开启" if on else "关闭")
		elif key == "wet_enabled":
			_weather.set_wetness_enabled(on)
			_footer_status.text = "雨天潮湿效果：%s" % ("开启" if on else "关闭")
		else:
			var cur: int = _cur_weather()
			var p: Dictionary = _weather.get_weather_lighting_effective(cur)
			p[key] = on
			_weather.set_weather_lighting_override(cur, p)
		_refresh_status()
	)
	parent.add_child(cb)
	_controls[key] = cb


func _add_slider_row(
	parent: VBoxContainer,
	key: String,
	label_text: String,
	min_v: float,
	max_v: float,
	step_v: float,
	fmt: String
) -> void:
	_fmt_map[key] = fmt
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 1)
	parent.add_child(wrap)

	var top := HBoxContainer.new()
	wrap.add_child(top)

	var name_lbl := Label.new()
	name_lbl.text = label_text
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_size_override("font_size", 11)
	name_lbl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.95, 1.0))
	top.add_child(name_lbl)

	var val_lbl := Label.new()
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.custom_minimum_size = Vector2(56.0, 0.0)
	val_lbl.add_theme_font_size_override("font_size", 11)
	val_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.56, 1.0))
	top.add_child(val_lbl)
	_value_labels[key] = val_lbl

	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 4)
	wrap.add_child(ctrl_row)

	var minus_btn := Button.new()
	minus_btn.text = "-"
	minus_btn.custom_minimum_size = Vector2(22.0, 20.0)
	_style_button(minus_btn, Color(0.14, 0.19, 0.26, 0.95), Color(0.24, 0.32, 0.42, 1.0), Color(1.0, 1.0, 1.0, 0.16), 11)
	ctrl_row.add_child(minus_btn)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	ctrl_row.add_child(slider)

	var plus_btn := Button.new()
	plus_btn.text = "+"
	plus_btn.custom_minimum_size = Vector2(22.0, 20.0)
	_style_button(plus_btn, Color(0.14, 0.19, 0.26, 0.95), Color(0.24, 0.32, 0.42, 1.0), Color(1.0, 1.0, 1.0, 0.16), 11)
	ctrl_row.add_child(plus_btn)

	slider.value_changed.connect(func(v: float) -> void:
		if _updating_ui or _weather == null:
			return
		if key.begins_with("rain_") or key.begins_with("wet_"):
			var rp: Dictionary = _weather.get_rain_tuning_effective()
			rp[key] = v
			val_lbl.text = fmt % v
			_weather.set_rain_tuning_override(rp)
			return
		var cur: int = _cur_weather()
		var p: Dictionary = _weather.get_weather_lighting_effective(cur)
		p[key] = v
		if key == "ae_min":
			var cur_max: float = float(p["ae_max"])
			if cur_max < v + 1.0:
				p["ae_max"] = minf(240.0, v + 1.0)
				_sync_single_slider("ae_max", float(p["ae_max"]))
		elif key == "ae_max":
			var cur_min: float = float(p["ae_min"])
			if v < cur_min + 1.0:
				p["ae_min"] = maxf(20.0, v - 1.0)
				_sync_single_slider("ae_min", float(p["ae_min"]))
		val_lbl.text = fmt % float(p[key])
		_weather.set_weather_lighting_override(cur, p)
	)

	minus_btn.pressed.connect(func() -> void:
		slider.value = clampf(slider.value - step_v, min_v, max_v)
	)
	plus_btn.pressed.connect(func() -> void:
		slider.value = clampf(slider.value + step_v, min_v, max_v)
	)

	_controls[key] = slider


func _sync_single_slider(key: String, val: float) -> void:
	var ctrl_var: Variant = _controls.get(key)
	if ctrl_var is HSlider:
		var prev: bool = _updating_ui
		_updating_ui = true
		(ctrl_var as HSlider).value = val
		var lbl_var: Variant = _value_labels.get(key)
		if lbl_var is Label:
			var fmt: String = str(_fmt_map.get(key, "%.2f"))
			(lbl_var as Label).text = fmt % val
		_updating_ui = prev


func _sync_ui_from_weather() -> void:
	if not _built or _weather == null:
		return
	_updating_ui = true
	var p: Dictionary = _weather.get_weather_lighting_effective(_cur_weather())
	var rp: Dictionary = _weather.get_rain_tuning_effective()
	for k_var: Variant in _controls.keys():
		var k: String = str(k_var)
		var ctrl_var: Variant = _controls[k]
		if ctrl_var is CheckButton:
			if k == "fixed_exposure":
				(ctrl_var as CheckButton).button_pressed = _weather.is_fixed_exposure_mode()
			else:
				(ctrl_var as CheckButton).button_pressed = bool(p.get(k, false))
		elif ctrl_var is OptionButton:
			var ob: OptionButton = ctrl_var as OptionButton
			var target_id: int = 0
			if k == "ssr_mode":
				target_id = _weather.get_ssr_mode()
			elif k == "wet_quality":
				target_id = _weather.get_wetness_quality()
			for oi: int in ob.item_count:
				if ob.get_item_id(oi) == target_id:
					ob.select(oi)
					break
		elif ctrl_var is HSlider:
			var v: float = float(rp.get(k, 0.0)) if (k.begins_with("rain_") or k.begins_with("wet_")) else float(p.get(k, 0.0))
			(ctrl_var as HSlider).value = v
			var lbl_var: Variant = _value_labels.get(k)
			if lbl_var is Label:
				var fmt: String = str(_fmt_map.get(k, "%.2f"))
				(lbl_var as Label).text = fmt % v
	_updating_ui = false


func _handle_weather_changed(new_w: int) -> void:
	_last_weather = clampi(new_w, 0, 3)
	_sync_ui_from_weather()
	_update_weather_btn_highlight()
	_refresh_status()


func _update_weather_btn_highlight() -> void:
	var cur: int = _cur_weather()
	for i in range(_weather_btns.size()):
		var wb: Button = _weather_btns[i]
		if i == cur:
			_style_button(wb, Color(0.76, 0.48, 0.20, 0.96), Color(0.86, 0.56, 0.26, 1.0), Color(1.0, 0.88, 0.58, 0.80))
		else:
			_style_button(wb, Color(0.11, 0.16, 0.22, 0.95), Color(0.18, 0.27, 0.36, 1.0))


func _teleport_pose(pos: Vector3, yaw: float, pitch: float, label: String) -> void:
	if _player == null or _campus_world == null:
		return
	_player._reset_travel_state()
	_player.avatar["first_person"] = true
	_player.avatar["pos"] = pos
	_player.avatar["yaw"] = yaw
	_player.avatar["pitch"] = pitch
	if _player.camera != null:
		_player.camera.keep_aspect = Camera3D.KEEP_HEIGHT
		_player.camera.fov = 64.0
	_player.place_name = label
	_campus_world.update_avatar_transform(_player.avatar)
	_player._snap_visual_pose()
	_player._apply_camera_transform()
	_refresh_status()


func _teleport_east_205_corridor() -> void:
	_teleport_pose(Vector3(34.0, 4.19, 24.15), -0.993, -0.074, "东 205 · 走廊")


func _trigger_reflection_refresh() -> void:
	if _weather == null:
		return
	_weather.force_rebake_current_reflections()
	_last_refl_ready = false
	_footer_status.text = "正在强制重烘焙当前天气探针与水面（关面板不中断）..."


func _export_params() -> void:
	if _weather == null:
		return
	var weathers_out: Dictionary = {}
	var diff_out: Dictionary = {}
	for wi in range(4):
		var wk: String = str(WEATHER_KEYS[wi])
		var cur_d: Dictionary = _weather.get_weather_lighting_effective(wi)
		var base_d: Dictionary = _weather.get_weather_lighting_default(wi)
		weathers_out[wk] = cur_d
		var w_diff: Dictionary = {}
		for k_var: Variant in cur_d.keys():
			var k: String = str(k_var)
			var cv: Variant = cur_d[k]
			var bv: Variant = base_d[k]
			if cv is bool:
				if bool(cv) != bool(bv):
					w_diff[k] = bool(cv)
			else:
				if absf(float(cv) - float(bv)) > 1e-5:
					w_diff[k] = float(cv)
		if not w_diff.is_empty():
			diff_out[wk] = w_diff

	var rain_cur: Dictionary = _weather.get_rain_tuning_effective()
	var rain_base: Dictionary = _weather.get_rain_tuning_default()
	var rain_diff: Dictionary = {}
	for rk_var: Variant in rain_cur.keys():
		var rk: String = str(rk_var)
		if absf(float(rain_cur[rk]) - float(rain_base[rk])) > 1e-5:
			rain_diff[rk] = float(rain_cur[rk])

	var out_dict: Dictionary = {
		"active_weather": _cur_weather(),
		"gi_mode": _weather.get_gi_mode_label(),
		"ssr_mode": _weather.get_ssr_mode(),
		"rain_quality": _weather.get_rain_quality(),
		"wet_quality": _weather.get_wetness_quality(),
		"wet_enabled": _weather.is_wetness_enabled(),
		"weathers": weathers_out,
		"diff_from_default": diff_out,
		"rain": rain_cur,
		"rain_diff": rain_diff,
	}
	var pretty: String = JSON.stringify(out_dict, "  ", true)
	var compact: String = JSON.stringify(out_dict)
	var f: FileAccess = FileAccess.open(EXPORT_PATH, FileAccess.WRITE)
	if f == null:
		_footer_status.text = "导出失败：无法写入 %s" % EXPORT_PATH
		push_error("[LightingTuner] Failed to open %s for write" % EXPORT_PATH)
		return
	f.store_string(pretty + "\n")
	f.close()
	DisplayServer.clipboard_set(pretty)
	print("[LightingTuner] EXPORTED_PARAMS: %s" % compact)
	_footer_status.text = "已导出至 user://lighting_tuner_export.json 并已复制"


func _process(delta: float) -> void:
	if _weather == null or not _built:
		return
	if _weather.current_weather != _last_weather:
		_handle_weather_changed(_weather.current_weather)
	var refl_ready: bool = _weather.is_reflection_sync_ready()
	if refl_ready != _last_refl_ready:
		_last_refl_ready = refl_ready
		_footer_status.text = "对照就绪（反射与水面已同步）" if refl_ready else "刷新反射与水面中..."
	_status_timer -= delta
	if _status_timer <= 0.0:
		_status_timer = 0.20
		_refresh_status()


func _refresh_status() -> void:
	if _status_label == null or _weather == null or _player == null:
		return
	var mode_txt: String = _weather.get_gi_mode_label()
	var exp_txt: String = "FIX" if _weather.is_fixed_exposure_mode() else "AE"
	var ready_txt: String = "就绪" if _weather.is_reflection_sync_ready() else "刷新中"
	_status_label.text = "FPS: %.1f | %s | %s | %s | %s | %s" % [
		_player.get_fps_smooth(),
		_weather.weather_label(),
		_player.place_name,
		mode_txt,
		exp_txt,
		ready_txt,
	]
