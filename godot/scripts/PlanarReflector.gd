class_name PlanarReflector
extends Node

@export var main_camera: Camera3D
@export var campus_loader: CampusLoader
@export var weather: WeatherAtmosphere

const MIRROR_Z: float = -22.3285
const MIRROR_NEAR_BIAS: float = 0.005
const MIRROR_ROOM_DEPTH: float = 12.8
const MIRROR_VP_SIZE := Vector2i(1024, 576)
const MIRROR_FLOOR_Y: Array[Vector2] = [
	Vector2(1.28, 2.68),
	Vector2(5.40, 6.80),
	Vector2(9.45, 10.85),
	Vector2(13.50, 14.90),
	Vector2(17.55, 18.95),
	Vector2(21.60, 23.00),
]

var _mirror_vp: SubViewport
var _mirror_cam: Camera3D
var _mirror_quality: int = 2 # 0=off, 1=medium(512x288 no MSAA), 2=high(1024x576 MSAA 2x)


func _ready() -> void:
	process_priority = 10
	var refl_env: Environment = weather.create_lightweight_reflect_env() if weather != null else null
	_mirror_vp = _create_reflect_vp("MirrorReflectVP", MIRROR_VP_SIZE, Viewport.MSAA_2X, 0x7FFBD, refl_env)
	_mirror_cam = _mirror_vp.get_child(0) as Camera3D
	_mirror_cam.keep_aspect = Camera3D.KEEP_HEIGHT

	if campus_loader != null and campus_loader.mirror_material != null:
		campus_loader.mirror_material.set_shader_parameter("u_reflect_tex", _mirror_vp.get_texture())
		campus_loader.mirror_material.set_shader_parameter("u_mirror_z", MIRROR_Z)


func _exit_tree() -> void:
	if campus_loader != null and campus_loader.mirror_material != null:
		campus_loader.mirror_material.set_shader_parameter("u_reflect_tex", null)


func set_mirror_quality(level: int) -> void:
	_mirror_quality = clampi(level, 0, 2)
	if _mirror_vp == null:
		return
	if _mirror_quality == 0:
		_mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if campus_loader != null and campus_loader.mirror_material != null:
			campus_loader.mirror_material.set_shader_parameter("u_reflect_on", 0.0)
	elif _mirror_quality == 1:
		_mirror_vp.size = Vector2i(512, 288)
		_mirror_vp.msaa_3d = Viewport.MSAA_DISABLED
	else:
		_mirror_vp.size = MIRROR_VP_SIZE
		_mirror_vp.msaa_3d = Viewport.MSAA_2X


func _create_reflect_vp(vp_name: String, res: Vector2i, msaa_mode: Viewport.MSAA, mask: int, refl_env: Environment) -> SubViewport:
	var vp := SubViewport.new()
	vp.name = vp_name
	vp.size = res
	vp.own_world_3d = false
	vp.msaa_3d = msaa_mode
	vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)

	var cam := Camera3D.new()
	cam.name = vp_name + "Cam"
	cam.current = true
	cam.cull_mask = mask
	if refl_env != null:
		cam.environment = refl_env
	vp.add_child(cam)
	return vp


func _clip_poly_against_frustum(quad: Array[Vector3], planes: Array[Plane]) -> Array[Vector3]:
	var poly: Array[Vector3] = quad
	for pl: Plane in planes:
		if poly.size() < 3:
			return []
		var out_poly: Array[Vector3] = []
		var prev: Vector3 = poly[poly.size() - 1]
		var d_prev: float = pl.distance_to(prev)
		var in_prev: bool = d_prev <= 0.0
		for curr: Vector3 in poly:
			var d_curr: float = pl.distance_to(curr)
			var in_curr: bool = d_curr <= 0.0
			if in_prev != in_curr:
				var denom: float = d_prev - d_curr
				var t: float = clampf(d_prev / denom, 0.0, 1.0) if absf(denom) > 1e-7 else 0.0
				out_poly.append(prev.lerp(curr, t))
			if in_curr:
				out_poly.append(curr)
			prev = curr
			d_prev = d_curr
			in_prev = in_curr
		poly = out_poly
	return poly


func _process(_delta: float) -> void:
	if main_camera == null or campus_loader == null:
		return
	if _mirror_quality <= 0:
		if _mirror_vp != null:
			_mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if campus_loader.mirror_material != null:
			campus_loader.mirror_material.set_shader_parameter("u_reflect_on", 0.0)
		return
	var p: Vector3 = main_camera.global_position

	# Restroom coplanar mirrors (z = MIRROR_Z, normal toward -Z interior) using off-axis portal frustum
	var d: float = MIRROR_Z - p.z
	var ax: float = absf(p.x)
	var has_vis: bool = false
	var umin_x: float = 0.0
	var umax_x: float = 0.0
	var umin_y: float = 0.0
	var umax_y: float = 0.0

	if d >= 0.05 and d <= 16.0 and ax >= 18.0 and ax <= 40.0 and p.y >= -0.5 and p.y <= 25.5:
		var planes: Array[Plane] = main_camera.get_frustum()
		var x0: float = 26.68 if p.x >= 0.0 else -31.32
		var x1: float = 31.32 if p.x >= 0.0 else -26.68
		for yr: Vector2 in MIRROR_FLOOR_Y:
			if absf(0.5 * (yr.x + yr.y) - p.y) > 5.5:
				continue
			var quad: Array[Vector3] = [
				Vector3(x0, yr.x, MIRROR_Z),
				Vector3(x1, yr.x, MIRROR_Z),
				Vector3(x1, yr.y, MIRROR_Z),
				Vector3(x0, yr.y, MIRROR_Z),
			]
			var clipped: Array[Vector3] = _clip_poly_against_frustum(quad, planes)
			if clipped.size() >= 3:
				for pt: Vector3 in clipped:
					if not has_vis:
						umin_x = pt.x
						umax_x = pt.x
						umin_y = pt.y
						umax_y = pt.y
						has_vis = true
					else:
						umin_x = minf(umin_x, pt.x)
						umax_x = maxf(umax_x, pt.x)
						umin_y = minf(umin_y, pt.y)
						umax_y = maxf(umax_y, pt.y)

	if has_vis:
		umin_x -= 0.06
		umax_x += 0.06
		umin_y -= 0.06
		umax_y += 0.06
		var mp := Vector3(p.x, p.y, 2.0 * MIRROR_Z - p.z)
		_mirror_cam.global_transform = Transform3D(Basis.IDENTITY, mp)
		var z_near: float = d + MIRROR_NEAR_BIAS
		var z_far: float = z_near + MIRROR_ROOM_DEPTH
		var s: float = z_near / d
		var nx0: float = (umin_x - mp.x) * s
		var nx1: float = (umax_x - mp.x) * s
		var ny0: float = (umin_y - mp.y) * s
		var ny1: float = (umax_y - mp.y) * s
		var cx: float = 0.5 * (nx0 + nx1)
		var cy: float = 0.5 * (ny0 + ny1)
		var w: float = maxf(0.20, nx1 - nx0)
		var h: float = maxf(0.20, ny1 - ny0)
		var vp_aspect: float = float(_mirror_vp.size.x) / float(_mirror_vp.size.y)
		if w / h > vp_aspect:
			h = w / vp_aspect
		else:
			w = h * vp_aspect
		_mirror_cam.set_frustum(h, Vector2(cx, cy), z_near, z_far)
		var vp_proj: Projection = _mirror_cam.get_camera_projection() * Projection(_mirror_cam.global_transform.affine_inverse())
		if campus_loader.mirror_material != null:
			campus_loader.mirror_material.set_shader_parameter("u_reflect_on", 1.0)
			campus_loader.mirror_material.set_shader_parameter("u_reflect_vp", vp_proj)
			campus_loader.mirror_material.set_shader_parameter("u_mirror_z", MIRROR_Z)
		_mirror_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	else:
		if campus_loader.mirror_material != null:
			campus_loader.mirror_material.set_shader_parameter("u_reflect_on", 0.0)
		_mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
