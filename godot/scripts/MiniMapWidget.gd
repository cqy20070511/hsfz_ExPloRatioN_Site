class_name MiniMapWidget
extends Control

signal clicked

const CAMPUS_CENTER := Vector2(0.0, -35.0)
const CAMPUS_BASE_SPAN: float = 520.0
const MINIMAP_SPAN: float = 128.0
const MAP_DIAM: float = 164.0
const MAP_RAD: float = 82.0

var _map_tex: Texture2D
var _shader_mat: ShaderMaterial
var _tex_rect: TextureRect
var _overlay: Control

var _player_pos := Vector3.ZERO
var _player_yaw: float = 0.0
var _sites: Array[Dictionary] = []
var _collected := PackedByteArray()
var _hovered: bool = false
var _font: Font
var _last_drawn_x: float = 1e9
var _last_drawn_z: float = 1e9
var _last_drawn_yaw: float = 1e9
var _last_drawn_done: int = -1


func _init() -> void:
	custom_minimum_size = Vector2(MAP_DIAM, MAP_DIAM)
	size = Vector2(MAP_DIAM, MAP_DIAM)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func setup(map_tex: Texture2D, font: Font) -> void:
	_map_tex = map_tex
	_font = font

	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = load("res://shaders/circle_crop.gdshader")
	_shader_mat.set_shader_parameter("u_uv_half_span", (MINIMAP_SPAN * 0.5) / CAMPUS_BASE_SPAN)

	_tex_rect = TextureRect.new()
	_tex_rect.texture = _map_tex
	_tex_rect.material = _shader_mat
	_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_tex_rect.position = Vector2.ZERO
	_tex_rect.size = Vector2(MAP_DIAM, MAP_DIAM)
	_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tex_rect)

	_overlay = Control.new()
	_overlay.position = Vector2.ZERO
	_overlay.size = Vector2(MAP_DIAM, MAP_DIAM)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)

	mouse_entered.connect(func() -> void:
		_hovered = true
		_overlay.queue_redraw()
	)
	mouse_exited.connect(func() -> void:
		_hovered = false
		_overlay.queue_redraw()
	)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		emit_signal("clicked")


func update_state(pos: Vector3, yaw: float, sites: Array[Dictionary], collected: PackedByteArray) -> void:
	_player_pos = pos
	_player_yaw = yaw
	_sites = sites
	_collected = collected
	if _shader_mat != null:
		var u := 0.5 + (pos.x - CAMPUS_CENTER.x) / CAMPUS_BASE_SPAN
		var v := 0.5 + (pos.z - CAMPUS_CENTER.y) / CAMPUS_BASE_SPAN
		_shader_mat.set_shader_parameter("u_uv_center", Vector2(u, v))
	var done_cnt := 0
	for i in collected.size():
		if collected[i] != 0:
			done_cnt += 1
	var dx := pos.x - _last_drawn_x
	var dz := pos.z - _last_drawn_z
	if _overlay != null and (dx * dx + dz * dz > 0.0004 or absf(yaw - _last_drawn_yaw) > 0.002 or done_cnt != _last_drawn_done):
		_last_drawn_x = pos.x
		_last_drawn_z = pos.z
		_last_drawn_yaw = yaw
		_last_drawn_done = done_cnt
		_overlay.queue_redraw()


func _draw() -> void:
	# Soft outer shadow ring behind the circular map texture
	draw_circle(Vector2(MAP_RAD, MAP_RAD), MAP_RAD + 4.5, Color(0.078, 0.243, 0.267, 0.46))


func _draw_overlay() -> void:
	var center := Vector2(MAP_RAD, MAP_RAD)
	var ppm := MAP_DIAM / MINIMAP_SPAN
	var px := _player_pos.x
	var pz := _player_pos.z

	# Nearby site markers & outlined landmark labels
	for i in _sites.size():
		var s: Dictionary = _sites[i]
		var mxz: Vector2 = s["map_xz"]
		var dx := mxz.x - px
		var dz := mxz.y - pz
		var pt := center + Vector2(dx * ppm, dz * ppm)
		var dist_px := pt.distance_to(center)
		if dist_px > MAP_RAD - 9.0:
			continue
		var done := i < _collected.size() and _collected[i] != 0
		_overlay.draw_circle(pt, 5.2, Color(1.0, 1.0, 1.0, 0.97))
		_overlay.draw_circle(pt, 4.0, Color(0.098, 0.459, 0.400, 1.0) if done else Color(0.773, 0.455, 0.212, 1.0))
		if done and _font != null:
			var tsz := _font.get_string_size("✓", HORIZONTAL_ALIGNMENT_CENTER, -1, 9)
			_overlay.draw_string(_font, pt + Vector2(-tsz.x * 0.5, 3.0), "✓", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color.WHITE)
		else:
			_overlay.draw_circle(pt, 1.3, Color.WHITE)

		if (i < 7 or i >= 24) and Vector2(dx, dz).length() < 55.0 and dist_px < MAP_RAD - 20.0 and _font != null:
			var sname := str(s["name"])
			var sz := _font.get_string_size(sname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
			var tp := Vector2(pt.x - sz.x * 0.5, pt.y + 15.0)
			_overlay.draw_string_outline(_font, tp, sname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0.976, 0.965, 0.910, 0.96))
			_overlay.draw_string(_font, tp, sname, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.192, 0.337, 0.341, 1.0))

	# Player vision cone + arrow calibrated to forward=(sin(yaw), -cos(yaw))
	_draw_player_arrow(_overlay, center, _player_yaw, 1.12, true, Color(0.043, 0.298, 0.455, 1.0), Color(0.086, 0.345, 0.447, 0.22))

	# White bezel ring + hover highlight
	_overlay.draw_arc(center, MAP_RAD - 1.5, 0.0, TAU, 64, Color(1.0, 1.0, 1.0, 0.98), 3.0, true)
	if _hovered:
		_overlay.draw_arc(center, MAP_RAD + 1.0, 0.0, TAU, 64, Color(1.0, 0.882, 0.604, 0.92), 2.0, true)

	# North compass badge
	var north_ctr := Vector2(center.x, 11.5)
	_overlay.draw_circle(north_ctr, 9.5, Color(0.192, 0.337, 0.341, 0.96))
	_overlay.draw_arc(north_ctr, 9.5, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.78), 1.2, true)
	if _font != null:
		var nsz := _font.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		_overlay.draw_string(_font, north_ctr + Vector2(-nsz.x * 0.5, 4.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)


static func _draw_player_arrow(ctrl: Control, center: Vector2, yaw: float, scale_f: float, draw_cone: bool, fill_col: Color, cone_col: Color) -> void:
	var fwd := Vector2(sin(yaw), -cos(yaw))
	var rgt := Vector2(cos(yaw), sin(yaw))

	if draw_cone:
		var screen_ang := yaw - PI * 0.5
		var pts := PackedVector2Array([center])
		for k in 17:
			var a := screen_ang - 0.58 + (1.16 * float(k) / 16.0)
			pts.append(center + Vector2(cos(a), sin(a)) * (25.0 * scale_f))
		ctrl.draw_colored_polygon(pts, cone_col)

	var tip := center + fwd * (8.6 * scale_f)
	var wing_r := center - fwd * (6.0 * scale_f) + rgt * (5.4 * scale_f)
	var notch := center - fwd * (3.4 * scale_f)
	var wing_l := center - fwd * (6.0 * scale_f) - rgt * (5.4 * scale_f)
	var poly := PackedVector2Array([tip, wing_r, notch, wing_l])
	ctrl.draw_colored_polygon(poly, fill_col)
	var closed := PackedVector2Array([tip, wing_r, notch, wing_l, tip])
	ctrl.draw_polyline(closed, Color.WHITE, maxf(1.2, 1.4 * scale_f), true)
