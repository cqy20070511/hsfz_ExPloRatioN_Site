class_name WeatherAtmosphere
extends Node

@export var world_env: WorldEnvironment
@export var sun_light: DirectionalLight3D
@export var campus_loader: CampusLoader
@export var camera_node: Node3D

var current_weather: int = 0
var _sky_mat: ShaderMaterial
var _cloud_tex_3d: ImageTexture3D
var _cloud_weather_tex: Texture2D
var _env: Environment
var _reflect_env: Environment
var _cam_attrs: CameraAttributesPractical
var _rain_particles: GPUParticles3D
var _rain_far_particles: GPUParticles3D
var _rain_mat: ShaderMaterial
var _rain_far_mat: ShaderMaterial
var _rain_shelter: GPUParticlesCollisionHeightField3D
var _night_lamps: Array[OmniLight3D] = []
var _indoor_pool: Array[OmniLight3D] = []
var _indoor_anchor_pos := PackedVector3Array()
var _indoor_anchor_energy := PackedFloat32Array()
var _indoor_anchor_range := PackedFloat32Array()
var _indoor_lamp_scale: float = 0.14
var _indoor_pool_limit: int = INDOOR_POOL_SIZE
var _last_indoor_cam_pos := Vector3(1e9, 1e9, 1e9)
var _indoor_pool_dirty: bool = true
var _last_rain_lamp_pos := Vector3(1e9, 1e9, 1e9)
var _rain_quality: int = 2
var _rain_far_enabled: bool = true
var _rain_lamp_limit: int = 12
var _rain_ripple_layers: int = 4
var _water_reflection_quality: int = 2
var _water_bake_res: int = WATER_CUBE_RES
var _water_bake_msaa: Viewport.MSAA = Viewport.MSAA_2X
var _water_bake_far: float = 420.0
var _water_bake_staggered: bool = false
var _water_ssr_steps: int = 10
var _water_ssr_max_dist: float = 28.0
var _vgi_core: VoxelGI
var _pond_cubes: Array[Cubemap] = [null, null, null, null]
var _jinde_cubes: Array[Cubemap] = [null, null, null, null]
var _probes_initialized: bool = false
var _probe_refresh_stage: int = 0 # 0=idle, 1..2=wait sky radiance, 3=enable UPDATE_ALWAYS, 4=restore UPDATE_ONCE

var _wbake_active: bool = false
var _wbake_failed: bool = false
var _wbake_weather: int = 0
var _wbake_face: int = -1
var _wbake_wait: int = 0
var _wbake_t0_msec: int = 0
var _wbake_total_bytes: int = 0
var _wbake_avatar_was_vis: bool = true

var _rt_wbake_active: bool = false
var _rt_wbake_weather: int = 0
var _rt_wbake_face: int = -1
var _rt_wbake_wait: int = 0
var _rt_wbake_vp_pond: SubViewport
var _rt_wbake_vp_jinde: SubViewport
var _rt_wbake_cam_pond: Camera3D
var _rt_wbake_cam_jinde: Camera3D
var _rt_wbake_env: Environment
var _rt_wbake_imgs_pond: Array[Image] = []
var _rt_wbake_imgs_jinde: Array[Image] = []
var _wbake_env: Environment
var _wbake_vp_pond: SubViewport
var _wbake_vp_jinde: SubViewport
var _wbake_cam_pond: Camera3D
var _wbake_cam_jinde: Camera3D
var _wbake_imgs_pond: Array[Image] = []
var _wbake_imgs_jinde: Array[Image] = []

const VGI_CORE_PATH := "res://assets/gi/voxelgi_core.res"
const STALE_VGI_WIDE_PATH := "res://assets/gi/voxelgi_wide.res"
const CLOUD_NOISE_3D_PATH := "res://assets/textures/cloud_noise_3d.bin"
const CLOUD_WEATHER_TEX_PATH := "res://assets/textures/cloud_weather.png"
const INDOOR_POOL_SIZE: int = 20
const INDOOR_POOL_MAX_DIST: float = 28.0
const CAMPUS_DATA_PATH := "res://assets/data/campus_data.json"
const WATER_POND_PROBE := Vector3(0.0, 2.65, 0.0)
const WATER_JINDE_PROBE := Vector3(0.0, 1.45, 60.55)
const WATER_CUBE_RES: int = 512
const CUBE_FACE_DIRS: Array = [
	[Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0)],
	[Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0)],
	[Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, -1.0)],
	[Vector3(0.0, -1.0, 0.0), Vector3(0.0, 0.0, 1.0)],
	[Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0)],
	[Vector3(0.0, 0.0, -1.0), Vector3(0.0, 1.0, 0.0)],
]


func _ready() -> void:
	_setup_environment()
	_setup_voxel_gi()
	_setup_sun()
	_setup_rain_particles()
	_setup_night_campus_lights()
	_setup_indoor_luminaire_pool()
	load_water_cubemaps()
	apply_weather(0)


func _process(_delta: float) -> void:
	if camera_node != null:
		if _rain_particles != null and _rain_particles.emitting:
			_rain_particles.global_position = camera_node.global_position + Vector3(0.0, 14.0, 0.0)
		if _rain_far_particles != null and _rain_far_particles.emitting:
			_rain_far_particles.global_position = camera_node.global_position + Vector3(0.0, 22.0, 0.0)
		if _rain_particles != null and _rain_particles.emitting and camera_node.global_position.distance_squared_to(_last_rain_lamp_pos) > 9.0:
			_update_rain_lamps(false)
	if camera_node != null and (_indoor_pool_dirty or camera_node.global_position.distance_squared_to(_last_indoor_cam_pos) > 0.20):
		_update_indoor_luminaire_pool(false)
	if _rt_wbake_active:
		_step_runtime_water_bake()
	if _probe_refresh_stage > 0 and campus_loader != null and not _wbake_active and not _rt_wbake_active:
		if _probe_refresh_stage == 1:
			# Let Sky.PROCESS_MODE_REALTIME converge full radiance cubemap on this frame
			_probe_refresh_stage = 2
		elif _probe_refresh_stage == 2:
			for rp in campus_loader.reflection_probes:
				rp.update_mode = ReflectionProbe.UPDATE_ALWAYS
			_probe_refresh_stage = 3
		elif _probe_refresh_stage == 3:
			# Keep UPDATE_ALWAYS one extra frame so all 19 probes finish re-rendering
			_probe_refresh_stage = 4
		elif _probe_refresh_stage >= 4:
			for rp in campus_loader.reflection_probes:
				rp.update_mode = ReflectionProbe.UPDATE_ONCE
			if _env != null and _env.sky != null:
				_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
			_probe_refresh_stage = 0


func _load_cloud_textures() -> void:
	if _sky_mat == null:
		return
	if ResourceLoader.exists(CLOUD_WEATHER_TEX_PATH):
		_cloud_weather_tex = load(CLOUD_WEATHER_TEX_PATH) as Texture2D
		if _cloud_weather_tex != null:
			_sky_mat.set_shader_parameter("u_weather_tex", _cloud_weather_tex)
	else:
		push_warning("[WeatherAtmosphere] Missing cloud weather map: %s" % CLOUD_WEATHER_TEX_PATH)

	if FileAccess.file_exists(CLOUD_NOISE_3D_PATH):
		var comp: PackedByteArray = FileAccess.get_file_as_bytes(CLOUD_NOISE_3D_PATH)
		var raw: PackedByteArray = comp.decompress_dynamic(-1, FileAccess.COMPRESSION_DEFLATE)
		if raw.size() >= 12:
			var w: int = raw.decode_u32(0)
			var h: int = raw.decode_u32(4)
			var d: int = raw.decode_u32(8)
			var slice_bytes: int = w * h * 4
			if w > 0 and h > 0 and d > 0 and raw.size() == 12 + slice_bytes * d:
				var slices: Array[Image] = []
				slices.resize(d)
				for z in d:
					var off: int = 12 + z * slice_bytes
					var slice_data: PackedByteArray = raw.slice(off, off + slice_bytes)
					slices[z] = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, slice_data)
				_cloud_tex_3d = ImageTexture3D.new()
				var err: Error = _cloud_tex_3d.create(Image.FORMAT_RGBA8, w, h, d, false, slices)
				if err == OK:
					_sky_mat.set_shader_parameter("u_cloud_3d", _cloud_tex_3d)
					print("[WeatherAtmosphere] Loaded 3D cloud noise %dx%dx%d (%.1f KB)" % [w, h, d, comp.size() / 1024.0])
				else:
					push_error("[WeatherAtmosphere] ImageTexture3D.create failed (%d)" % err)
			else:
				push_error("[WeatherAtmosphere] Invalid cloud_noise_3d.bin payload: %dx%dx%d bytes=%d" % [w, h, d, raw.size()])
		else:
			push_error("[WeatherAtmosphere] Failed to decompress %s" % CLOUD_NOISE_3D_PATH)
	else:
		push_warning("[WeatherAtmosphere] Missing 3D cloud noise: %s" % CLOUD_NOISE_3D_PATH)


func _setup_environment() -> void:
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://shaders/sky_atmosphere.gdshader")
	_load_cloud_textures()
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_color = Color(0.025, 0.035, 0.060)
	_env.ambient_light_sky_contribution = 0.92
	_env.ambient_light_energy = 0.58
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 1.05
	_env.tonemap_white = 6.0

	_env.ssao_enabled = true
	_env.ssao_radius = 0.95
	_env.ssao_intensity = 0.90
	_env.ssao_detail = 0.45

	_env.ssil_enabled = true
	_env.ssil_radius = 4.2
	_env.ssil_intensity = 1.15
	_env.ssil_sharpness = 0.96
	_env.ssil_normal_rejection = 1.0
	_env.sdfgi_enabled = false

	_cam_attrs = CameraAttributesPractical.new()
	_cam_attrs.exposure_multiplier = 1.0
	_cam_attrs.auto_exposure_enabled = true
	_cam_attrs.auto_exposure_scale = 0.22
	_cam_attrs.auto_exposure_speed = 1.8
	_cam_attrs.auto_exposure_min_sensitivity = 58.0
	_cam_attrs.auto_exposure_max_sensitivity = 165.0
	if camera_node is Camera3D:
		(camera_node as Camera3D).attributes = _cam_attrs

	_env.glow_enabled = true
	_env.glow_normalized = true
	_env.glow_intensity = 0.40
	_env.glow_bloom = 0.10
	_env.glow_hdr_threshold = 1.22

	_env.volumetric_fog_enabled = false
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_env.fog_density = 0.0014
	_env.fog_light_color = Color(0.76, 0.86, 0.98)
	_env.fog_aerial_perspective = 0.72
	_env.fog_sky_affect = 0.16

	if world_env != null:
		world_env.environment = _env


func _tune_voxel_gi_data(d: VoxelGIData) -> void:
	if d == null:
		return
	d.dynamic_range = 4.0
	d.energy = 0.86
	d.bias = 1.00
	d.normal_bias = 0.50
	d.propagation = 0.78
	d.use_two_bounces = true


func _setup_voxel_gi() -> void:
	_vgi_core = VoxelGI.new()
	_vgi_core.name = "VoxelGICore"
	# Single volume covering 100% of playable buildings, Main Gate & Track Stands:
	# x in [-130, 182], y in [-3, 31], z in [-144, 128]
	_vgi_core.position = Vector3(26.0, 14.0, -8.0)
	_vgi_core.size = Vector3(312.0, 34.0, 272.0)
	_vgi_core.subdiv = VoxelGI.SUBDIV_256
	_vgi_core.layers = 16
	if ResourceLoader.exists(VGI_CORE_PATH):
		_vgi_core.data = load(VGI_CORE_PATH) as VoxelGIData
		_tune_voxel_gi_data(_vgi_core.data)
		print("[WeatherAtmosphere] Loaded offline VoxelGICore from %s" % VGI_CORE_PATH)
	add_child(_vgi_core)


func set_voxel_gi_enabled(enabled: bool) -> void:
	if _vgi_core != null:
		_vgi_core.visible = enabled


func toggle_voxel_gi() -> bool:
	if _vgi_core == null:
		return false
	_vgi_core.visible = not _vgi_core.visible
	return _vgi_core.visible


func is_voxel_gi_enabled() -> bool:
	return _vgi_core != null and _vgi_core.visible


func set_ssao_enabled(enabled: bool) -> void:
	if _env != null:
		_env.ssao_enabled = enabled


func is_ssao_enabled() -> bool:
	return _env != null and _env.ssao_enabled


func set_ssil_enabled(enabled: bool) -> void:
	if _env != null:
		_env.ssil_enabled = enabled


func is_ssil_enabled() -> bool:
	return _env != null and _env.ssil_enabled


func set_bloom_enabled(enabled: bool) -> void:
	if _env != null:
		_env.glow_enabled = enabled


func is_bloom_enabled() -> bool:
	return _env != null and _env.glow_enabled


func bake_voxel_gi_offline() -> bool:
	if campus_loader == null or _vgi_core == null:
		push_error("Cannot bake VoxelGI: missing nodes")
		return false
	var t0 := Time.get_ticks_msec()
	var gi_dir := ProjectSettings.globalize_path("res://assets/gi")
	DirAccess.make_dir_recursive_absolute(gi_dir)

	var stale_wide := ProjectSettings.globalize_path(STALE_VGI_WIDE_PATH)
	if FileAccess.file_exists(STALE_VGI_WIDE_PATH):
		DirAccess.remove_absolute(stale_wide)
		print("[VoxelGI] Removed stale %s" % STALE_VGI_WIDE_PATH)

	print("[VoxelGI] Baking single VoxelGICore (SUBDIV_256, 312x34x272)...")
	_vgi_core.bake(campus_loader, false)
	_tune_voxel_gi_data(_vgi_core.data)
	var e1 := ResourceSaver.save(_vgi_core.data, VGI_CORE_PATH, ResourceSaver.FLAG_COMPRESS)

	var dt_s := (Time.get_ticks_msec() - t0) / 1000.0
	var s1 := FileAccess.get_file_as_bytes(VGI_CORE_PATH).size() / (1024.0 * 1024.0) if FileAccess.file_exists(VGI_CORE_PATH) else 0.0
	print("[VoxelGI] Bake complete in %.2f s: core=%.2f MB (err=%d)" % [dt_s, s1, e1])
	return e1 == OK


func create_lightweight_reflect_env() -> Environment:
	if _reflect_env == null:
		_reflect_env = Environment.new()
		_reflect_env.background_mode = Environment.BG_SKY
		if _env != null:
			_reflect_env.sky = _env.sky
			_reflect_env.tonemap_exposure = _env.tonemap_exposure
			_reflect_env.ambient_light_sky_contribution = _env.ambient_light_sky_contribution
			_reflect_env.ambient_light_color = _env.ambient_light_color
			_reflect_env.ambient_light_energy = _env.ambient_light_energy
		_reflect_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		_reflect_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		_reflect_env.tonemap_mode = Environment.TONE_MAPPER_AGX
		_reflect_env.tonemap_white = 6.0
		_reflect_env.ssao_enabled = false
		_reflect_env.ssil_enabled = false
		_reflect_env.sdfgi_enabled = false
		_reflect_env.glow_enabled = false
		_reflect_env.fog_enabled = false
		_reflect_env.volumetric_fog_enabled = false
	return _reflect_env


func _setup_sun() -> void:
	if sun_light == null:
		return
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_blend_splits = false
	sun_light.directional_shadow_pancake_size = 20.0
	sun_light.shadow_bias = 0.072
	sun_light.shadow_normal_bias = 1.55
	sun_light.shadow_blur = 0.85
	set_shadow_quality(2)


func set_shadow_quality(level: int) -> void:
	if sun_light == null:
		return
	match clampi(level, 0, 3):
		0:
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun_light.directional_shadow_max_distance = 75.0
			sun_light.directional_shadow_fade_start = 0.80
		1:
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun_light.directional_shadow_max_distance = 95.0
			sun_light.directional_shadow_split_1 = 0.22
			sun_light.directional_shadow_fade_start = 0.82
		2:
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun_light.directional_shadow_max_distance = 125.0
			sun_light.directional_shadow_split_1 = 0.20
			sun_light.directional_shadow_fade_start = 0.85
		_:
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun_light.directional_shadow_max_distance = 175.0
			sun_light.directional_shadow_split_1 = 0.075
			sun_light.directional_shadow_split_2 = 0.21
			sun_light.directional_shadow_split_3 = 0.48
			sun_light.directional_shadow_fade_start = 0.86


func _setup_rain_particles() -> void:
	# Capture the campus roofs once. A drop below the top surface is sheltered
	# even when the emitter itself is inside a multi-storey building.
	_rain_shelter = GPUParticlesCollisionHeightField3D.new()
	_rain_shelter.name = "RainShelter"
	_rain_shelter.position = Vector3(30.0, 16.0, -20.0)
	_rain_shelter.size = Vector3(384.0, 64.0, 384.0)
	_rain_shelter.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_1024
	_rain_shelter.heightfield_mask = 1 | 2 | 4 # Pure static shell, water and ground
	_rain_shelter.visible = false
	add_child(_rain_shelter)

	var rain_sh: Shader = load("res://shaders/rain_streak.gdshader")
	var alpha_curve := Curve.new()
	alpha_curve.add_point(Vector2(0.0, 0.0))
	alpha_curve.add_point(Vector2(0.12, 1.0))
	alpha_curve.add_point(Vector2(0.85, 1.0))
	alpha_curve.add_point(Vector2(1.0, 0.0))
	var alpha_tex := CurveTexture.new()
	alpha_tex.curve = alpha_curve

	# Near crisp feathered rain streaks (velocity-aligned, no splash sub-emitters)
	_rain_particles = GPUParticles3D.new()
	_rain_particles.name = "RainParticles"
	_rain_particles.amount = 11000
	_rain_particles.lifetime = 1.35
	_rain_particles.preprocess = 1.0
	_rain_particles.emitting = false
	_rain_particles.layers = 64 # Layer 7: visible to main cam only (excluded from ReflectionProbes & water bake)
	_rain_particles.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_rain_particles.visibility_aabb = AABB(Vector3(-28, -36, -28), Vector3(56, 46, 56))

	var pm := ParticleProcessMaterial.new()
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(15.5, 4.0, 15.5)
	pm.direction = Vector3(0.072, -1.0, 0.036)
	pm.spread = 2.0
	pm.initial_velocity_min = 17.5
	pm.initial_velocity_max = 22.5
	pm.gravity = Vector3(0.0, -4.0, 0.0)
	pm.scale_min = 0.72
	pm.scale_max = 1.28
	pm.alpha_curve = alpha_tex
	_rain_particles.process_material = pm

	_rain_mat = ShaderMaterial.new()
	_rain_mat.shader = rain_sh
	_rain_mat.set_shader_parameter("u_wind_vel", Vector3(1.4, -19.5, 0.7))
	_rain_mat.set_shader_parameter("u_drop_width", 0.0085)
	_rain_mat.set_shader_parameter("u_drop_length", 0.58)
	_rain_mat.set_shader_parameter("u_min_ang_w", 0.00135)
	_rain_mat.set_shader_parameter("u_base_alpha", 0.56)
	_rain_mat.set_shader_parameter("u_near_fade", Vector2(1.0, 2.4))
	_rain_mat.set_shader_parameter("u_far_fade", Vector2(12.5, 17.5))
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = _rain_mat
	_rain_particles.draw_pass_1 = quad
	add_child(_rain_particles)

	# Mid/far misty rain curtain for depth and overhead continuity
	_rain_far_particles = GPUParticles3D.new()
	_rain_far_particles.name = "RainFarParticles"
	_rain_far_particles.amount = 4200
	_rain_far_particles.lifetime = 1.80
	_rain_far_particles.preprocess = 1.2
	_rain_far_particles.emitting = false
	_rain_far_particles.layers = 64 # Layer 7: visible to main cam only (excluded from ReflectionProbes & water bake)
	_rain_far_particles.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_rain_far_particles.visibility_aabb = AABB(Vector3(-58, -46, -58), Vector3(116, 62, 116))

	var pm_far := ParticleProcessMaterial.new()
	pm_far.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	pm_far.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm_far.emission_box_extents = Vector3(38.0, 6.0, 38.0)
	pm_far.direction = Vector3(0.072, -1.0, 0.036)
	pm_far.spread = 2.0
	pm_far.initial_velocity_min = 17.5
	pm_far.initial_velocity_max = 22.5
	pm_far.gravity = Vector3(0.0, -4.0, 0.0)
	pm_far.scale_min = 0.78
	pm_far.scale_max = 1.32
	pm_far.alpha_curve = alpha_tex
	_rain_far_particles.process_material = pm_far

	_rain_far_mat = ShaderMaterial.new()
	_rain_far_mat.shader = rain_sh
	_rain_far_mat.set_shader_parameter("u_wind_vel", Vector3(1.4, -19.5, 0.7))
	_rain_far_mat.set_shader_parameter("u_drop_width", 0.025)
	_rain_far_mat.set_shader_parameter("u_drop_length", 1.48)
	_rain_far_mat.set_shader_parameter("u_min_ang_w", 0.0016)
	_rain_far_mat.set_shader_parameter("u_base_alpha", 0.19)
	_rain_far_mat.set_shader_parameter("u_near_fade", Vector2(11.0, 17.0))
	_rain_far_mat.set_shader_parameter("u_far_fade", Vector2(30.0, 44.0))
	var quad_far := QuadMesh.new()
	quad_far.size = Vector2(1.0, 1.0)
	quad_far.material = _rain_far_mat
	_rain_far_particles.draw_pass_1 = quad_far
	add_child(_rain_far_particles)


func _setup_night_campus_lights() -> void:
	# Physical fixture-anchored warm fill lights active at dusk, rain & night
	# (clustered OmniLight3D, shadow_enabled=false -> negligible Forward+ cost)
	var positions := [
		# Actual physical Juqing Garden bollard lamps (no phantom floating light above bridge center)
		[Vector3(-19.4, 1.35, 4.1), Color(1.0, 0.85, 0.62), 0.90, 14.0, 0.35],
		[Vector3(19.4, 1.35, 4.1), Color(1.0, 0.85, 0.62), 0.90, 14.0, 0.35],
		[Vector3(-19.4, 1.35, -4.1), Color(1.0, 0.85, 0.62), 0.90, 14.0, 0.35],
		[Vector3(19.4, 1.35, -4.1), Color(1.0, 0.85, 0.62), 0.90, 14.0, 0.35],
		[Vector3(-6.0, 1.35, 20.0), Color(1.0, 0.85, 0.62), 0.85, 14.0, 0.35],
		[Vector3(6.0, 1.35, 20.0), Color(1.0, 0.85, 0.62), 0.85, 14.0, 0.35],
		[Vector3(-6.0, 1.35, -20.0), Color(1.0, 0.85, 0.62), 0.85, 14.0, 0.35],
		[Vector3(6.0, 1.35, -20.0), Color(1.0, 0.85, 0.62), 0.85, 14.0, 0.35],
		# Jinde Portico, Forecourt Avenue Poles & South Gate Archway (all physically anchored)
		[Vector3(0.0, 4.5, 42.0), Color(1.0, 0.86, 0.65), 2.0, 22.0, 0.40],
		[Vector3(0.0, 3.20, 53.3), Color(1.0, 0.86, 0.65), 1.65, 18.0, 0.35],
		[Vector3(-10.86, 5.45, 65.0), Color(1.0, 0.88, 0.68), 1.65, 22.0, 0.40],
		[Vector3(10.86, 5.45, 65.0), Color(1.0, 0.88, 0.68), 1.65, 22.0, 0.40],
		[Vector3(-10.86, 5.45, 94.0), Color(1.0, 0.88, 0.68), 1.65, 22.0, 0.40],
		[Vector3(10.86, 5.45, 94.0), Color(1.0, 0.88, 0.68), 1.65, 22.0, 0.40],
		[Vector3(0.0, 5.85, 101.0), Color(1.0, 0.88, 0.68), 2.1, 22.0, 0.40],
		# West Road Poles, Library Entrance, Gym Basketball Court & 4F Auditorium
		[Vector3(-51.36, 5.45, -15.0), Color(1.0, 0.88, 0.68), 1.80, 24.0, 0.40],
		[Vector3(-51.36, 5.45, 27.0), Color(1.0, 0.88, 0.68), 1.80, 24.0, 0.40],
		[Vector3(-51.36, 5.45, 41.0), Color(1.0, 0.88, 0.68), 1.80, 24.0, 0.40],
		[Vector3(-84.0, 4.8, 30.0), Color(1.0, 0.90, 0.72), 2.2, 22.0, 0.45],
		[Vector3(-84.0, 8.2, -35.0), Color(1.0, 0.95, 0.85), 3.4, 34.0, 0.45, true],
		[Vector3(-84.0, 21.0, -35.0), Color(1.0, 0.92, 0.78), 3.8, 36.0, 0.45, true],
		# East Road Poles, Gallery, Alumni Garden Lanterns & Canteen
		[Vector3(51.36, 5.45, -15.0), Color(1.0, 0.88, 0.68), 1.75, 22.0, 0.40],
		[Vector3(51.36, 5.45, 13.0), Color(1.0, 0.88, 0.68), 1.75, 22.0, 0.40],
		[Vector3(60.0, 2.35, -14.5), Color(1.0, 0.88, 0.68), 1.75, 22.0, 0.40],
		[Vector3(65.4, 5.45, 28.37), Color(1.0, 0.88, 0.70), 1.55, 22.0, 0.40],
		[Vector3(85.65, 5.45, 27.19), Color(1.0, 0.88, 0.70), 1.55, 22.0, 0.40],
		[Vector3(78.88, 5.45, 41.19), Color(1.0, 0.88, 0.70), 1.55, 22.0, 0.40],
		[Vector3(102.0, 5.0, -78.0), Color(1.0, 0.89, 0.72), 2.4, 24.0, 0.45],
		[Vector3(118.0, 3.3, -88.0), Color(1.0, 0.96, 0.86), 2.6, 26.0, 0.40, true],
	]
	for spec_var in positions:
		var spec: Array = spec_var
		var is_indoor: bool = spec.size() > 5 and bool(spec[5])
		var omni := OmniLight3D.new()
		omni.position = spec[0]
		omni.light_color = spec[1]
		omni.light_energy = 0.0
		omni.omni_range = float(spec[3])
		omni.omni_attenuation = 1.35
		omni.light_specular = float(spec[4])
		omni.shadow_enabled = false
		omni.set_meta("base_energy", float(spec[2]))
		omni.set_meta("base_range", float(spec[3]))
		omni.set_meta("is_indoor", is_indoor)
		add_child(omni)
		_night_lamps.append(omni)


func _add_indoor_anchor(pos: Vector3, base_energy: float, max_range: float) -> void:
	_indoor_anchor_pos.append(pos)
	_indoor_anchor_energy.append(base_energy)
	_indoor_anchor_range.append(max_range)


func _setup_indoor_luminaire_pool() -> void:
	_indoor_anchor_pos.clear()
	_indoor_anchor_energy.clear()
	_indoor_anchor_range.clear()

	# 1. All 50 standard classrooms / study rooms from campus_data.json (10 bays x 5 upper floors)
	if FileAccess.file_exists(CAMPUS_DATA_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CAMPUS_DATA_PATH))
		if parsed is Dictionary:
			var doc: Dictionary = parsed
			var rooms_var: Variant = doc.get("rooms", [])
			if rooms_var is Array:
				var rooms: Array = rooms_var
				for r_var in rooms:
					if not (r_var is Dictionary):
						continue
					var r: Dictionary = r_var
					var cx: float = float(r.get("cx", 0.0))
					var cz: float = float(r.get("cz", 0.0))
					var ux: float = float(r.get("ux", 0.0))
					var uz: float = float(r.get("uz", 0.0))
					for j in range(1, 6):
						var floor_y: float = 4.05 * float(j) + 0.14
						_add_indoor_anchor(Vector3(cx - 2.3 * ux, floor_y + 2.82, cz - 2.3 * uz), 0.38, 7.8)
						_add_indoor_anchor(Vector3(cx + 2.3 * ux, floor_y + 2.82, cz + 2.3 * uz), 0.38, 7.8)

	# 2. East (Zhizhi) & West (Xiuye) wing arcades, corridors, lift lobbies, small offices, restrooms & stairwells
	const WING_ZS := [-18.0, -9.0, 0.0, 9.0, 18.0, 27.0]
	for s in [-1.0, 1.0]:
		# 1F arcade
		for z: float in WING_ZS:
			_add_indoor_anchor(Vector3(s * 36.5, 2.90, z), 0.42, 8.8)
		# 2F-6F main corridors & room-05 short return corridor
		for j in range(1, 6):
			var cy: float = 4.05 * float(j) + 0.14
			for z: float in WING_ZS:
				_add_indoor_anchor(Vector3(s * 34.1, cy + 2.90, z), 0.44, 8.5)
			_add_indoor_anchor(Vector3(s * 30.8, cy + 2.90, 11.7), 0.42, 8.2)
			_add_indoor_anchor(Vector3(s * 33.2, cy + 2.90, 23.8), 0.42, 8.2)
		# 1F-6F lift lobbies, corner small offices, north restrooms & north/south stairwells
		for j in range(0, 6):
			var fy: float = 0.07 if j == 0 else 4.05 * float(j)
			_add_indoor_anchor(Vector3(s * 34.5, fy + 2.90, 32.8), 0.45, 8.5)
			_add_indoor_anchor(Vector3(s * 39.4, fy + 2.72, 39.6), 0.40, 7.2)
			_add_indoor_anchor(Vector3(s * 31.0, fy + 2.62, -26.8), 0.38, 7.8)
			_add_indoor_anchor(Vector3(s * 40.0, fy + 2.85, 34.0), 0.38, 7.8)
			_add_indoor_anchor(Vector3(s * 40.0, fy + 2.85, -24.5), 0.38, 7.8)

	# 3. Jinde Building corridors, 1F vestibule, offices & labs
	for x: float in [-24.0, -12.0, 0.0, 12.0, 24.0]:
		_add_indoor_anchor(Vector3(x, 2.95, 39.2), 0.44, 9.0)
	_add_indoor_anchor(Vector3(0.0, 3.05, 44.5), 0.44, 9.0)
	for j in range(1, 6):
		var jy: float = 4.05 * float(j)
		for x: float in [-20.0, -7.0, 7.0, 20.0]:
			_add_indoor_anchor(Vector3(x, jy + 2.90, 38.8), 0.42, 8.8)
		for x: float in [-25.0, -15.0, -6.0, 6.0, 15.0, 25.0]:
			_add_indoor_anchor(Vector3(x, jy + 2.80, 44.2), 0.40, 8.2)

	# 4. Gewu Building halls, stepped lecture theatres & Library reading rooms
	for j in range(0, 5):
		var gy: float = 0.07 if j == 0 else 4.05 * float(j)
		for x: float in [-18.0, -6.0, 6.0, 18.0]:
			_add_indoor_anchor(Vector3(x, gy + 2.90, -48.5), 0.42, 9.0)
	for s in [-1.0, 1.0]:
		_add_indoor_anchor(Vector3(s * 39.0, 5.0, -48.0), 0.46, 11.5)
		_add_indoor_anchor(Vector3(s * 33.5, 4.0, -48.0), 0.46, 11.5)
	_add_indoor_anchor(Vector3(-82.0, 3.0, 12.0), 0.42, 10.0)
	_add_indoor_anchor(Vector3(-82.0, 3.0, 22.0), 0.42, 10.0)
	_add_indoor_anchor(Vector3(-82.0, 7.1, 17.0), 0.42, 10.0)

	# 5. Library West & Central Reading Rooms
	for lx: float in [-108.0, -98.0, -89.0]:
		for lz: float in [8.0, 16.0, 24.0]:
			_add_indoor_anchor(Vector3(lx, 4.65, lz), 0.42, 10.5)

	# 6. Dezheng Building 1F-6F (hall, lobbies, Jujing Coffee House, offices & stairwells)
	for dp in [Vector3(-82.0, 5.05, 46.0), Vector3(-82.0, 5.05, 56.0), Vector3(-82.0, 5.05, 67.0),
			Vector3(-95.0, 5.05, 68.0), Vector3(-111.0, 5.05, 68.0), Vector3(-109.0, 4.90, 44.0)]:
		_add_indoor_anchor(dp, 0.44, 10.0)
	for fl in range(1, 6):
		var ly: float = 2.16 + 3.8 * float(fl) + 3.05
		for dx: float in [-116.0, -108.0, -96.0, -84.0]:
			_add_indoor_anchor(Vector3(dx, ly, 69.5), 0.42, 9.5)
		_add_indoor_anchor(Vector3(-113.5, ly, 59.5), 0.42, 9.5)

	# 7. HFI / Aoxiang Building 1F-3F
	for fl in range(0, 3):
		var hly: float = 3.55 if fl == 0 else (7.55 if fl == 1 else 11.45)
		for hx: float in [104.0, 114.0, 124.0, 134.0, 144.0, 154.0, 166.0]:
			for hz: float in [28.0, 33.5]:
				_add_indoor_anchor(Vector3(hx, hly, hz), 0.42, 9.5)

	# 8. North & South Dormitories 1F-7F + sample room
	for fl in range(0, 7):
		var dly: float = 0.07 + 3.3 * float(fl) + 2.75
		for dz: float in [-33.0, -2.0]:
			for dx: float in [106.0, 116.0, 126.0, 136.0, 144.0, 154.0, 164.0, 174.0]:
				_add_indoor_anchor(Vector3(dx, dly, dz), 0.40, 9.0)
	_add_indoor_anchor(Vector3(108.6, 2.75, -29.8), 0.42, 8.5)

	# 9. Canteen 1F Dining Halls, Annex & Tuck Shop
	for cp in [Vector3(93.0, 3.05, -81.5), Vector3(95.0, 3.05, -93.0)]:
		_add_indoor_anchor(cp, 0.46, 10.5)
	for cp in [Vector3(106.0, 3.15, -80.0), Vector3(106.0, 3.15, -90.0),
			Vector3(116.0, 3.15, -80.0), Vector3(116.0, 3.15, -90.0),
			Vector3(128.0, 3.15, -72.0), Vector3(128.0, 3.15, -82.0), Vector3(128.0, 3.15, -92.0)]:
		_add_indoor_anchor(cp, 0.46, 10.5)

	# 10. Gymnasium 1F Foyer/Court, Grand Stairs & 4F Gallery/Auditorium
	for gp in [Vector3(-69.0, 3.10, -34.0), Vector3(-74.0, 6.80, -37.0),
			Vector3(-84.0, 7.60, -42.0), Vector3(-92.0, 7.60, -48.0)]:
		_add_indoor_anchor(gp, 0.50, 14.0)
	for gp in [Vector3(-68.0, 4.40, -40.0), Vector3(-72.0, 8.40, -46.0)]:
		_add_indoor_anchor(gp, 0.44, 10.0)
	for gp in [Vector3(-74.0, 15.1, -30.0), Vector3(-94.0, 15.1, -24.0),
			Vector3(-84.0, 15.2, -42.0), Vector3(-94.0, 15.1, -56.0), Vector3(-74.0, 15.1, -52.0)]:
		_add_indoor_anchor(gp, 0.52, 14.5)

	# Reusable pool of 20 soft shadowless clustered OmniLight3D nodes
	for i in INDOOR_POOL_SIZE:
		var omni := OmniLight3D.new()
		omni.name = "IndoorPoolLight_%02d" % i
		omni.light_color = Color(1.0, 0.95, 0.86)
		omni.light_energy = 0.0
		omni.omni_range = 8.0
		omni.omni_attenuation = 1.15
		omni.light_specular = 0.35
		omni.shadow_enabled = false
		omni.visible = false
		add_child(omni)
		_indoor_pool.append(omni)

	print("[WeatherAtmosphere] Initialized indoor luminaire pool: %d lights over %d anchors" % [_indoor_pool.size(), _indoor_anchor_pos.size()])


func _update_indoor_luminaire_pool(force: bool = false) -> void:
	if _indoor_pool.is_empty():
		return
	if _indoor_lamp_scale <= 0.001 or camera_node == null:
		for omni in _indoor_pool:
			omni.visible = false
		_indoor_pool_dirty = false
		return
	var cam_pos: Vector3 = camera_node.global_position
	if not force and not _indoor_pool_dirty and cam_pos.distance_squared_to(_last_indoor_cam_pos) <= 0.20:
		return
	_last_indoor_cam_pos = cam_pos
	_indoor_pool_dirty = false

	var active_limit: int = clampi(_indoor_pool_limit, 0, INDOOR_POOL_SIZE)
	if active_limit == 0:
		for omni in _indoor_pool:
			omni.visible = false
		return

	var max_d2: float = INDOOR_POOL_MAX_DIST * INDOOR_POOL_MAX_DIST
	var top_idx: Array[int] = []
	var top_d2: Array[float] = []
	top_idx.resize(active_limit)
	top_d2.resize(active_limit)
	var picked: int = 0

	var anchor_count: int = _indoor_anchor_pos.size()
	for i in anchor_count:
		var p: Vector3 = _indoor_anchor_pos[i]
		var dx: float = p.x - cam_pos.x
		var dy: float = (p.y - cam_pos.y) * 2.4
		var dz: float = p.z - cam_pos.z
		var d2: float = dx * dx + dy * dy + dz * dz
		if d2 > max_d2:
			continue
		if picked < active_limit:
			var ins: int = picked
			while ins > 0 and d2 < top_d2[ins - 1]:
				top_idx[ins] = top_idx[ins - 1]
				top_d2[ins] = top_d2[ins - 1]
				ins -= 1
			top_idx[ins] = i
			top_d2[ins] = d2
			picked += 1
		elif d2 < top_d2[active_limit - 1]:
			var ins2: int = active_limit - 1
			while ins2 > 0 and d2 < top_d2[ins2 - 1]:
				top_idx[ins2] = top_idx[ins2 - 1]
				top_d2[ins2] = top_d2[ins2 - 1]
				ins2 -= 1
			top_idx[ins2] = i
			top_d2[ins2] = d2

	for slot in INDOOR_POOL_SIZE:
		var omni: OmniLight3D = _indoor_pool[slot]
		if slot < picked:
			var ai: int = top_idx[slot]
			var dist: float = sqrt(top_d2[slot])
			var fade: float = clampf((INDOOR_POOL_MAX_DIST - dist) / 6.0, 0.0, 1.0)
			var energy: float = _indoor_anchor_energy[ai] * _indoor_lamp_scale * fade
			if energy > 0.002:
				omni.position = _indoor_anchor_pos[ai]
				omni.omni_range = _indoor_anchor_range[ai]
				omni.light_energy = energy
				omni.visible = true
			else:
				omni.visible = false
		else:
			omni.visible = false


func _aim_sun_toward(sun_dir_to_sky: Vector3) -> void:
	if sun_light == null:
		return
	var d := sun_dir_to_sky.normalized()
	# DirectionalLight3D shines along its local -Z, so local +Z points toward the sun
	var z_axis := d
	var up_ref := Vector3.UP if absf(z_axis.y) < 0.96 else Vector3.RIGHT
	var x_axis := up_ref.cross(z_axis).normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	sun_light.global_basis = Basis(x_axis, y_axis, z_axis)


func apply_weather(mode: int) -> void:
	var prev_weather := current_weather
	current_weather = posmod(mode, 4)
	var night := 0.0
	var dusk := 0.0
	var rain := 0.0
	var sun_dir := Vector3(109.0, 186.0, 102.0).normalized()
	var sun_col := Color(1.0, 0.95, 0.88)
	var sun_energy := 2.35
	var exposure := 1.02
	var fog_density := 0.0014
	var fog_col := Color(0.76, 0.86, 0.98)
	var cloud_cov := 0.28
	var cloud_dens := 1.15
	var lamp_scale := 0.0
	var vgi_energy := 0.86
	var indoor_lamp_scale := 0.24
	var ambient_energy := 0.58
	var ae_scale := 0.22
	var ae_min := 58.0
	var ae_max := 165.0

	match current_weather:
		0: # Sunny · 09:40
			sun_dir = Vector3(109.0, 186.0, 102.0).normalized()
			sun_col = Color(1.0, 0.96, 0.89)
			sun_energy = 2.05
			exposure = 0.96
			fog_density = 0.0013
			fog_col = Color(0.76, 0.86, 0.98)
			cloud_cov = 0.28
			cloud_dens = 1.15
			vgi_energy = 0.84
			indoor_lamp_scale = 0.24
			ambient_energy = 0.58
			ae_scale = 0.22
			ae_min = 58.0
			ae_max = 165.0
		1: # Dusk · 17:42
			night = 0.14
			dusk = 1.0
			sun_dir = Vector3(-0.78, 0.21, 0.58).normalized()
			sun_col = Color(1.0, 0.62, 0.34)
			sun_energy = 1.95
			exposure = 1.02
			fog_density = 0.0028
			fog_col = Color(0.88, 0.58, 0.46)
			cloud_cov = 0.34
			cloud_dens = 1.20
			lamp_scale = 0.50
			vgi_energy = 0.94
			indoor_lamp_scale = 0.54
			ambient_energy = 0.72
			ae_scale = 0.225
			ae_min = 68.0
			ae_max = 158.0
		2: # Rain · 15:10
			night = 0.12
			rain = 0.92
			sun_dir = Vector3(0.32, 0.65, 0.45).normalized()
			sun_col = Color(0.76, 0.82, 0.90)
			sun_energy = 0.40
			exposure = 0.98
			fog_density = 0.0052
			fog_col = Color(0.32, 0.37, 0.43)
			cloud_cov = 0.82
			cloud_dens = 1.40
			lamp_scale = 0.42
			vgi_energy = 0.98
			indoor_lamp_scale = 0.68
			ambient_energy = 0.48
			ae_scale = 0.205
			ae_min = 58.0
			ae_max = 158.0
		3: # Night · 20:15
			night = 1.0
			rain = 0.88
			sun_dir = Vector3(-0.35, 0.50, -0.60).normalized()
			sun_col = Color(0.30, 0.40, 0.68)
			sun_energy = 0.04
			exposure = 0.96
			fog_density = 0.0030
			fog_col = Color(0.024, 0.032, 0.052)
			cloud_cov = 0.72
			cloud_dens = 1.25
			lamp_scale = 0.88
			vgi_energy = 0.68
			indoor_lamp_scale = 1.32
			ambient_energy = 0.10
			ae_scale = 0.145
			ae_min = 60.0
			ae_max = 74.0

	var night_dark: float = clampf((night - 0.3) / 0.7, 0.0, 1.0)

	_aim_sun_toward(sun_dir)
	if sun_light != null:
		sun_light.light_color = sun_col
		sun_light.light_energy = sun_energy
		sun_light.shadow_opacity = lerpf(1.0, 0.35, rain)
		var elev_t := clampf((sun_dir.y - 0.18) / 0.55, 0.0, 1.0)
		sun_light.shadow_bias = lerpf(0.105, 0.072, elev_t)
		sun_light.shadow_blur = lerpf(0.85, 2.10, rain)

	if _sky_mat != null:
		_sky_mat.set_shader_parameter("u_night", night)
		_sky_mat.set_shader_parameter("u_dusk", dusk)
		_sky_mat.set_shader_parameter("u_rain", rain)
		_sky_mat.set_shader_parameter("u_cloud_coverage", cloud_cov)
		_sky_mat.set_shader_parameter("u_cloud_density", cloud_dens)

	if _env != null:
		_env.tonemap_exposure = exposure
		_env.fog_density = fog_density
		_env.fog_light_color = fog_col
		_env.fog_aerial_perspective = lerpf(0.72, 0.42, night_dark)
		_env.ambient_light_sky_contribution = lerpf(0.92, 0.95, night_dark)
		_env.ambient_light_energy = ambient_energy
		_env.glow_intensity = lerpf(0.40, 0.26, night)
		_env.glow_bloom = lerpf(0.10, 0.05, night)
	if _vgi_core != null and _vgi_core.data != null:
		_vgi_core.data.energy = vgi_energy
	if _cam_attrs != null:
		_cam_attrs.auto_exposure_scale = ae_scale
		_cam_attrs.auto_exposure_min_sensitivity = ae_min
		_cam_attrs.auto_exposure_max_sensitivity = ae_max
	if _reflect_env != null:
		_reflect_env.tonemap_exposure = exposure
		_reflect_env.ambient_light_sky_contribution = lerpf(0.92, 0.95, night_dark)
		_reflect_env.ambient_light_energy = ambient_energy

	var is_raining := rain > 0.3 and not _wbake_active
	if _rain_shelter != null:
		_rain_shelter.visible = is_raining
	if _rain_particles != null:
		_rain_particles.emitting = is_raining
	if _rain_far_particles != null:
		_rain_far_particles.emitting = is_raining and _rain_far_enabled
	for rm in [_rain_mat, _rain_far_mat]:
		if rm != null:
			rm.set_shader_parameter("u_night", night)
			rm.set_shader_parameter("u_rain", rain)
	_update_rain_lamps(true)

	var lamps_on := lamp_scale > 0.001
	for omni in _night_lamps:
		omni.visible = lamps_on
		if lamps_on:
			var base_e: float = float(omni.get_meta("base_energy", 2.0))
			var base_r: float = float(omni.get_meta("base_range", 20.0))
			var is_in: bool = bool(omni.get_meta("is_indoor", false))
			if is_in:
				omni.light_energy = base_e * lamp_scale
				omni.omni_range = base_r
				omni.omni_attenuation = 1.35
			else:
				omni.light_energy = base_e * lamp_scale * lerpf(1.0, 0.55, night_dark)
				omni.omni_range = base_r * lerpf(1.0, 0.78, night_dark)
				omni.omni_attenuation = lerpf(1.35, 2.05, night_dark)

	var indoor_atten: float = lerpf(1.15, 1.40, night_dark)
	for omni in _indoor_pool:
		omni.omni_attenuation = indoor_atten

	if campus_loader != null:
		_apply_water_params(campus_loader.water_material, _pond_cubes[current_weather], rain, night)
		_apply_water_params(campus_loader.jinde_water_material, _jinde_cubes[current_weather], rain, night)
		if not _wbake_active and (_pond_cubes[current_weather] == null or _jinde_cubes[current_weather] == null):
			_start_runtime_water_bake(current_weather)
		for gm in campus_loader.glass_materials:
			gm.set_shader_parameter("u_night", night)
			gm.set_shader_parameter("u_dusk", dusk)
			gm.set_shader_parameter("u_rain", rain)
		for cm in campus_loader.curtain_materials:
			cm.set_shader_parameter("u_night", night)
			cm.set_shader_parameter("u_rain", rain)
		var tree_wind: float = 0.35 if current_weather == 0 else (0.55 if current_weather == 1 else (1.10 if current_weather == 2 else 1.25))
		var tree_rough: float = lerpf(1.0, 0.72, rain)
		var tree_bl: float = lerpf(1.0, 0.35, night) * lerpf(1.0, 0.55, rain)
		for fm in campus_loader.foliage_materials:
			fm.set_shader_parameter("u_wind", tree_wind)
			fm.set_shader_parameter("u_roughness_scale", tree_rough)
			fm.set_shader_parameter("u_backlight_gain", tree_bl)
		var boost := lerpf(1.18, 1.24, night)
		for lm in campus_loader.light_materials:
			lm.albedo_color = Color(boost, boost, boost, 1.0)
		var scr_gain := lerpf(1.0, 0.80, night)
		for sm in campus_loader.screen_materials:
			sm.albedo_color = Color(scr_gain, scr_gain, scr_gain, 1.0)
		for rp in campus_loader.reflection_probes:
			var base_i: float = float(rp.get_meta("base_intensity", 1.0))
			var is_out: bool = bool(rp.get_meta("is_outdoor", false))
			rp.intensity = base_i * (lerpf(1.0, 0.45, night_dark) if is_out else 1.0)
		if not _probes_initialized or current_weather != prev_weather:
			_probes_initialized = true
			if not _wbake_active:
				if _env != null and _env.sky != null:
					_env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
				_probe_refresh_stage = 1
	_indoor_lamp_scale = indoor_lamp_scale
	_indoor_pool_dirty = true
	_update_indoor_luminaire_pool(true)


func _update_rain_lamps(force: bool = false) -> void:
	if _rain_mat == null and _rain_far_mat == null:
		return
	var cam_pos: Vector3 = camera_node.global_position if camera_node != null else Vector3.ZERO
	if not force and cam_pos.distance_squared_to(_last_rain_lamp_pos) <= 9.0:
		return
	_last_rain_lamp_pos = cam_pos
	var lamp_cnt: int = mini(_night_lamps.size(), _rain_lamp_limit)
	if lamp_cnt <= 0:
		var zero_arr: Array[Vector4] = []
		for _s in 12:
			zero_arr.append(Vector4(0.0, 0.0, 0.0, 1.0))
		for rm in [_rain_mat, _rain_far_mat]:
			if rm != null:
				rm.set_shader_parameter("u_lamp_pos", zero_arr)
				rm.set_shader_parameter("u_lamp_count", 0)
		return
	var picked_idx: Array[int] = []
	var picked_d2: Array[float] = []
	picked_idx.resize(lamp_cnt)
	picked_d2.resize(lamp_cnt)
	var picked: int = 0
	for i in _night_lamps.size():
		var lp: Vector3 = _night_lamps[i].position
		var d2: float = lp.distance_squared_to(cam_pos)
		if picked < lamp_cnt:
			var ins: int = picked
			while ins > 0 and d2 < picked_d2[ins - 1]:
				picked_idx[ins] = picked_idx[ins - 1]
				picked_d2[ins] = picked_d2[ins - 1]
				ins -= 1
			picked_idx[ins] = i
			picked_d2[ins] = d2
			picked += 1
		elif d2 < picked_d2[lamp_cnt - 1]:
			var ins2: int = lamp_cnt - 1
			while ins2 > 0 and d2 < picked_d2[ins2 - 1]:
				picked_idx[ins2] = picked_idx[ins2 - 1]
				picked_d2[ins2] = picked_d2[ins2 - 1]
				ins2 -= 1
			picked_idx[ins2] = i
			picked_d2[ins2] = d2
	var lamp_arr: Array[Vector4] = []
	for slot in 12:
		if slot < picked:
			var omni_l: OmniLight3D = _night_lamps[picked_idx[slot]]
			var lp2: Vector3 = omni_l.position
			lamp_arr.append(Vector4(lp2.x, lp2.y, lp2.z, omni_l.omni_range * 0.72))
		else:
			lamp_arr.append(Vector4(0.0, 0.0, 0.0, 1.0))
	for rm in [_rain_mat, _rain_far_mat]:
		if rm != null:
			rm.set_shader_parameter("u_lamp_pos", lamp_arr)
			rm.set_shader_parameter("u_lamp_count", picked)


func _apply_water_params(mat: ShaderMaterial, cube: Cubemap, rain: float, night: float) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("u_rain", rain)
	mat.set_shader_parameter("u_night", night)
	mat.set_shader_parameter("u_rain_ripple_layers", _rain_ripple_layers)
	mat.set_shader_parameter("u_ssr_steps", _water_ssr_steps)
	mat.set_shader_parameter("u_ssr_max_dist", _water_ssr_max_dist)
	mat.set_shader_parameter("u_has_cube", cube != null)
	if cube != null:
		mat.set_shader_parameter("u_env_cube", cube)


func set_cloud_steps(steps: int) -> void:
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("u_cloud_steps", clampi(steps, 0, 16))


func set_indoor_light_limit(limit: int) -> void:
	_indoor_pool_limit = clampi(limit, 0, INDOOR_POOL_SIZE)
	_indoor_pool_dirty = true
	_update_indoor_luminaire_pool(true)


func set_rain_quality(level: int) -> void:
	_rain_quality = clampi(level, 0, 2)
	if _rain_quality == 0:
		if _rain_shelter != null:
			_rain_shelter.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
		if _rain_particles != null:
			_rain_particles.amount_ratio = 0.35
		if _rain_mat != null:
			_rain_mat.set_shader_parameter("u_drop_width", 0.0085 * 1.15)
		_rain_far_enabled = false
		_rain_lamp_limit = 0
		_rain_ripple_layers = 1
	elif _rain_quality == 1:
		if _rain_shelter != null:
			_rain_shelter.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
		if _rain_particles != null:
			_rain_particles.amount_ratio = 0.65
		if _rain_mat != null:
			_rain_mat.set_shader_parameter("u_drop_width", 0.0085)
		_rain_far_enabled = true
		if _rain_far_particles != null:
			_rain_far_particles.amount_ratio = 0.50
		_rain_lamp_limit = 4
		_rain_ripple_layers = 2
	else:
		if _rain_shelter != null:
			_rain_shelter.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_1024
		if _rain_particles != null:
			_rain_particles.amount_ratio = 1.0
		if _rain_mat != null:
			_rain_mat.set_shader_parameter("u_drop_width", 0.0085)
		_rain_far_enabled = true
		if _rain_far_particles != null:
			_rain_far_particles.amount_ratio = 1.0
		_rain_lamp_limit = 12
		_rain_ripple_layers = 4
	var is_raining: bool = (current_weather == 2 or current_weather == 3) and not _wbake_active
	if _rain_far_particles != null:
		_rain_far_particles.emitting = is_raining and _rain_far_enabled
	_update_rain_lamps(true)
	if campus_loader != null:
		if campus_loader.water_material != null:
			campus_loader.water_material.set_shader_parameter("u_rain_ripple_layers", _rain_ripple_layers)
		if campus_loader.jinde_water_material != null:
			campus_loader.jinde_water_material.set_shader_parameter("u_rain_ripple_layers", _rain_ripple_layers)


func set_water_reflection_quality(level: int) -> void:
	_water_reflection_quality = clampi(level, 0, 2)
	var old_res: int = _water_bake_res
	var old_msaa: Viewport.MSAA = _water_bake_msaa
	if _water_reflection_quality == 0:
		_water_bake_res = 256
		_water_bake_msaa = Viewport.MSAA_DISABLED
		_water_bake_far = 200.0
		_water_bake_staggered = true
		_water_ssr_steps = 0
		_water_ssr_max_dist = 0.0
		if campus_loader != null:
			campus_loader.set_water_low_shader(true)
	elif _water_reflection_quality == 1:
		_water_bake_res = 256
		_water_bake_msaa = Viewport.MSAA_DISABLED
		_water_bake_far = 300.0
		_water_bake_staggered = true
		_water_ssr_steps = 10
		_water_ssr_max_dist = 28.0
		if campus_loader != null:
			campus_loader.set_water_low_shader(false)
	else:
		_water_bake_res = WATER_CUBE_RES
		_water_bake_msaa = Viewport.MSAA_2X
		_water_bake_far = 420.0
		_water_bake_staggered = false
		_water_ssr_steps = 16
		_water_ssr_max_dist = 45.0
		if campus_loader != null:
			campus_loader.set_water_low_shader(false)

	var rain: float = 0.92 if current_weather == 2 else (0.88 if current_weather == 3 else 0.0)
	var night: float = 0.14 if current_weather == 1 else (0.12 if current_weather == 2 else (1.0 if current_weather == 3 else 0.0))
	var need_rebake: bool = (_water_bake_res != old_res) or (_water_bake_msaa != old_msaa)
	if need_rebake:
		_cleanup_runtime_water_bake()
		for i in range(_pond_cubes.size()):
			_pond_cubes[i] = null
		for i in range(_jinde_cubes.size()):
			_jinde_cubes[i] = null
	if campus_loader != null:
		_apply_water_params(campus_loader.water_material, _pond_cubes[current_weather], rain, night)
		_apply_water_params(campus_loader.jinde_water_material, _jinde_cubes[current_weather], rain, night)
	if need_rebake and DisplayServer.get_name() != "headless" and not _wbake_active:
		_start_runtime_water_bake(current_weather)


func load_water_cubemaps() -> void:
	var loaded_cnt := 0
	for w in 4:
		var p_path := "res://assets/gi/water_pond_w%d.res" % w
		if ResourceLoader.exists(p_path):
			_pond_cubes[w] = load(p_path) as Cubemap
			if _pond_cubes[w] != null:
				loaded_cnt += 1
		var j_path := "res://assets/gi/water_jinde_w%d.res" % w
		if ResourceLoader.exists(j_path):
			_jinde_cubes[w] = load(j_path) as Cubemap
			if _jinde_cubes[w] != null:
				loaded_cnt += 1
	if loaded_cnt > 0:
		print("[WeatherAtmosphere] Loaded %d/8 offline HDR water cubemaps" % loaded_cnt)


func _aim_cube_cam(cam: Camera3D, origin: Vector3, face_idx: int) -> void:
	var pair: Array = CUBE_FACE_DIRS[face_idx]
	var fwd: Vector3 = pair[0]
	var up: Vector3 = pair[1]
	var z_axis := -fwd
	var x_axis := up.cross(z_axis).normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	cam.global_transform = Transform3D(Basis(x_axis, y_axis, z_axis), origin)


func start_water_cubemap_bake() -> void:
	if _wbake_active:
		return
	var gi_dir := ProjectSettings.globalize_path("res://assets/gi")
	DirAccess.make_dir_recursive_absolute(gi_dir)
	_wbake_t0_msec = Time.get_ticks_msec()
	_wbake_total_bytes = 0
	_wbake_failed = false
	_wbake_weather = 0
	_wbake_face = -1
	_wbake_wait = 0
	_wbake_active = true

	if _env != null and _env.sky != null:
		_env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	if _rain_particles != null:
		_rain_particles.emitting = false
	if _rain_far_particles != null:
		_rain_far_particles.emitting = false
	if campus_loader != null and campus_loader.avatar_node != null:
		_wbake_avatar_was_vis = campus_loader.avatar_node.visible
		campus_loader.avatar_node.visible = false

	_wbake_env = Environment.new()
	_wbake_env.background_mode = Environment.BG_SKY
	if _env != null:
		_wbake_env.sky = _env.sky
	_wbake_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_wbake_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_wbake_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_wbake_env.tonemap_exposure = 1.0
	_wbake_env.ssao_enabled = false
	_wbake_env.glow_enabled = false
	_wbake_env.fog_enabled = true
	_wbake_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_wbake_env.fog_aerial_perspective = 0.72
	_wbake_env.fog_sky_affect = 0.16

	var mk_vp := func(vp_name: String) -> SubViewport:
		var vp := SubViewport.new()
		vp.name = vp_name
		vp.size = Vector2i(WATER_CUBE_RES, WATER_CUBE_RES)
		vp.use_hdr_2d = true
		vp.own_world_3d = false
		vp.msaa_3d = Viewport.MSAA_2X
		vp.positional_shadow_atlas_size = 0
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var cam := Camera3D.new()
		cam.current = true
		cam.fov = 90.0
		cam.near = 0.18
		cam.far = 420.0
		cam.cull_mask = 1 | 4 | 8 | 16
		cam.environment = _wbake_env
		vp.add_child(cam)
		return vp

	_wbake_vp_pond = mk_vp.call("WaterBakePondVP")
	_wbake_cam_pond = _wbake_vp_pond.get_child(0) as Camera3D
	_wbake_vp_jinde = mk_vp.call("WaterBakeJindeVP")
	_wbake_cam_jinde = _wbake_vp_jinde.get_child(0) as Camera3D
	_begin_wbake_weather(0)


func _begin_wbake_weather(w: int) -> void:
	_wbake_weather = w
	_wbake_face = -1
	_wbake_wait = 0
	_wbake_imgs_pond.clear()
	_wbake_imgs_jinde.clear()
	apply_weather(w)
	if _env != null and _wbake_env != null:
		_wbake_env.ambient_light_sky_contribution = _env.ambient_light_sky_contribution
		_wbake_env.ambient_light_color = _env.ambient_light_color
		_wbake_env.ambient_light_energy = _env.ambient_light_energy
		_wbake_env.fog_density = _env.fog_density
		_wbake_env.fog_light_color = _env.fog_light_color
	_aim_cube_cam(_wbake_cam_pond, WATER_POND_PROBE, 0)
	_aim_cube_cam(_wbake_cam_jinde, WATER_JINDE_PROBE, 0)


func _save_baked_cubemap(imgs: Array[Image], out_path: String) -> Cubemap:
	var cm := Cubemap.new()
	var e1 := cm.create_from_images(imgs)
	if e1 != OK:
		push_error("[WaterBake] create_from_images failed (%d) for %s" % [e1, out_path])
		_wbake_failed = true
		return null
	var e2 := ResourceSaver.save(cm, out_path, ResourceSaver.FLAG_COMPRESS)
	if e2 != OK:
		push_error("[WaterBake] ResourceSaver.save failed (%d) for %s" % [e2, out_path])
		_wbake_failed = true
		return null
	if FileAccess.file_exists(out_path):
		_wbake_total_bytes += FileAccess.get_file_as_bytes(out_path).size()
	return cm


func step_water_cubemap_bake() -> int:
	if not _wbake_active:
		return -1
	if _wbake_face < 0:
		_wbake_wait += 1
		if _wbake_wait >= 3:
			_wbake_face = 0
		return 0

	var grab_face := func(vp: SubViewport) -> Image:
		var img := vp.get_texture().get_image()
		img.flip_x()
		img.convert(Image.FORMAT_RGBH)
		img.generate_mipmaps()
		return img

	_wbake_imgs_pond.append(grab_face.call(_wbake_vp_pond))
	_wbake_imgs_jinde.append(grab_face.call(_wbake_vp_jinde))
	_wbake_face += 1

	if _wbake_face < 6:
		_aim_cube_cam(_wbake_cam_pond, WATER_POND_PROBE, _wbake_face)
		_aim_cube_cam(_wbake_cam_jinde, WATER_JINDE_PROBE, _wbake_face)
		return 0

	var p_path := "res://assets/gi/water_pond_w%d.res" % _wbake_weather
	var j_path := "res://assets/gi/water_jinde_w%d.res" % _wbake_weather
	_pond_cubes[_wbake_weather] = _save_baked_cubemap(_wbake_imgs_pond, p_path)
	_jinde_cubes[_wbake_weather] = _save_baked_cubemap(_wbake_imgs_jinde, j_path)

	if _wbake_weather + 1 < 4:
		_begin_wbake_weather(_wbake_weather + 1)
		return 0

	# Cleanup & restore runtime state
	if _wbake_vp_pond != null:
		_wbake_vp_pond.queue_free()
		_wbake_vp_pond = null
	if _wbake_vp_jinde != null:
		_wbake_vp_jinde.queue_free()
		_wbake_vp_jinde = null
	if campus_loader != null and campus_loader.avatar_node != null:
		campus_loader.avatar_node.visible = _wbake_avatar_was_vis
	if _env != null and _env.sky != null:
		_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_wbake_active = false
	apply_weather(0)
	var dt_s := (Time.get_ticks_msec() - _wbake_t0_msec) / 1000.0
	print("[WaterBake] Baked 8 HDR water cubemaps (%dx%dx6) in %.2f s, total=%.1f KB" % [
		WATER_CUBE_RES, WATER_CUBE_RES, dt_s, _wbake_total_bytes / 1024.0
	])
	return -1 if _wbake_failed else 1


func is_water_bake_active() -> bool:
	return _wbake_active or _rt_wbake_active


func _make_water_bake_env() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	if _env != null:
		env.sky = _env.sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.ssao_enabled = false
	env.glow_enabled = false
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_aerial_perspective = 0.72
	env.fog_sky_affect = 0.16
	return env


func _make_water_bake_vp(vp_name: String, env: Environment) -> SubViewport:
	var vp := SubViewport.new()
	vp.name = vp_name
	vp.size = Vector2i(_water_bake_res, _water_bake_res)
	vp.use_hdr_2d = true
	vp.own_world_3d = false
	vp.msaa_3d = _water_bake_msaa
	vp.positional_shadow_atlas_size = 0
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new()
	cam.current = true
	cam.fov = 90.0
	cam.near = 0.18
	cam.far = _water_bake_far
	cam.cull_mask = 1 | 4 | 8 | 16
	cam.environment = env
	vp.add_child(cam)
	return vp


func _start_runtime_water_bake(w: int) -> void:
	if DisplayServer.get_name() == "headless" or _wbake_active or campus_loader == null:
		return
	if _rt_wbake_active and _rt_wbake_weather == w:
		return
	_rt_wbake_weather = w
	_rt_wbake_face = -1
	_rt_wbake_wait = 0
	_rt_wbake_imgs_pond.clear()
	_rt_wbake_imgs_jinde.clear()
	if _env != null and _env.sky != null:
		_env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	if _rt_wbake_env == null:
		_rt_wbake_env = _make_water_bake_env()
	if _env != null:
		_rt_wbake_env.sky = _env.sky
		_rt_wbake_env.ambient_light_sky_contribution = _env.ambient_light_sky_contribution
		_rt_wbake_env.ambient_light_color = _env.ambient_light_color
		_rt_wbake_env.ambient_light_energy = _env.ambient_light_energy
		_rt_wbake_env.fog_density = _env.fog_density
		_rt_wbake_env.fog_light_color = _env.fog_light_color
	if _rt_wbake_vp_pond == null:
		_rt_wbake_vp_pond = _make_water_bake_vp("RTWaterBakePondVP", _rt_wbake_env)
		_rt_wbake_cam_pond = _rt_wbake_vp_pond.get_child(0) as Camera3D
	if _rt_wbake_vp_jinde == null:
		_rt_wbake_vp_jinde = _make_water_bake_vp("RTWaterBakeJindeVP", _rt_wbake_env)
		_rt_wbake_cam_jinde = _rt_wbake_vp_jinde.get_child(0) as Camera3D
	_aim_cube_cam(_rt_wbake_cam_pond, WATER_POND_PROBE, 0)
	_aim_cube_cam(_rt_wbake_cam_jinde, WATER_JINDE_PROBE, 0)
	if _water_bake_staggered:
		_rt_wbake_vp_pond.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_rt_wbake_vp_jinde.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		_rt_wbake_vp_pond.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_rt_wbake_vp_jinde.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_rt_wbake_active = true


func _step_runtime_water_bake() -> void:
	if not _rt_wbake_active:
		return
	if _rt_wbake_vp_pond == null or _rt_wbake_vp_jinde == null:
		_cleanup_runtime_water_bake()
		return
	if _rt_wbake_face < 0:
		_rt_wbake_wait += 1
		if _rt_wbake_wait >= 2:
			_rt_wbake_face = 0
		return

	var grab_face := func(vp: SubViewport) -> Image:
		var img := vp.get_texture().get_image()
		img.flip_x()
		img.convert(Image.FORMAT_RGBH)
		img.generate_mipmaps()
		return img

	if _water_bake_staggered:
		if _rt_wbake_face < 6:
			_rt_wbake_imgs_pond.append(grab_face.call(_rt_wbake_vp_pond))
			_rt_wbake_face += 1
			if _rt_wbake_face < 6:
				_aim_cube_cam(_rt_wbake_cam_pond, WATER_POND_PROBE, _rt_wbake_face)
			else:
				_rt_wbake_vp_pond.render_target_update_mode = SubViewport.UPDATE_DISABLED
				_rt_wbake_vp_jinde.render_target_update_mode = SubViewport.UPDATE_ALWAYS
				_aim_cube_cam(_rt_wbake_cam_jinde, WATER_JINDE_PROBE, 0)
			return
		elif _rt_wbake_face < 12:
			_rt_wbake_imgs_jinde.append(grab_face.call(_rt_wbake_vp_jinde))
			_rt_wbake_face += 1
			if _rt_wbake_face < 12:
				_aim_cube_cam(_rt_wbake_cam_jinde, WATER_JINDE_PROBE, _rt_wbake_face - 6)
				return
	else:
		_rt_wbake_imgs_pond.append(grab_face.call(_rt_wbake_vp_pond))
		_rt_wbake_imgs_jinde.append(grab_face.call(_rt_wbake_vp_jinde))
		_rt_wbake_face += 1
		if _rt_wbake_face < 6:
			_aim_cube_cam(_rt_wbake_cam_pond, WATER_POND_PROBE, _rt_wbake_face)
			_aim_cube_cam(_rt_wbake_cam_jinde, WATER_JINDE_PROBE, _rt_wbake_face)
			return

	var w := _rt_wbake_weather
	var cm_p := Cubemap.new()
	if cm_p.create_from_images(_rt_wbake_imgs_pond) == OK:
		_pond_cubes[w] = cm_p
	var cm_j := Cubemap.new()
	if cm_j.create_from_images(_rt_wbake_imgs_jinde) == OK:
		_jinde_cubes[w] = cm_j
	var baked_res: int = _water_bake_res
	_cleanup_runtime_water_bake()
	if w == current_weather and campus_loader != null:
		var rain := 1.0 if (w == 2 or w == 3) else 0.0
		var night := 1.0 if w == 3 else 0.0
		_apply_water_params(campus_loader.water_material, _pond_cubes[w], rain, night)
		_apply_water_params(campus_loader.jinde_water_material, _jinde_cubes[w], rain, night)
	print("[WeatherAtmosphere] Runtime-baked lossless HDR water cubemaps (%dx%d) for weather=%d" % [baked_res, baked_res, w])


func _cleanup_runtime_water_bake() -> void:
	_rt_wbake_active = false
	_rt_wbake_face = -1
	_rt_wbake_wait = 0
	_rt_wbake_imgs_pond.clear()
	_rt_wbake_imgs_jinde.clear()
	if _rt_wbake_vp_pond != null:
		_rt_wbake_vp_pond.queue_free()
		_rt_wbake_vp_pond = null
		_rt_wbake_cam_pond = null
	if _rt_wbake_vp_jinde != null:
		_rt_wbake_vp_jinde.queue_free()
		_rt_wbake_vp_jinde = null
		_rt_wbake_cam_jinde = null
	if _probe_refresh_stage == 0 and not _wbake_active and _env != null and _env.sky != null:
		_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL


func _exit_tree() -> void:
	_cleanup_runtime_water_bake()
	for i in range(_pond_cubes.size()):
		_pond_cubes[i] = null
	for i in range(_jinde_cubes.size()):
		_jinde_cubes[i] = null
	if campus_loader != null and is_instance_valid(campus_loader):
		if campus_loader.water_material != null:
			campus_loader.water_material.set_shader_parameter("u_env_cube", null)
			campus_loader.water_material.set_shader_parameter("u_has_cube", false)
		if campus_loader.jinde_water_material != null:
			campus_loader.jinde_water_material.set_shader_parameter("u_env_cube", null)
			campus_loader.jinde_water_material.set_shader_parameter("u_has_cube", false)


func weather_label() -> String:
	const LABELS := ["晴朗 · 09:40", "落日 · 17:42", "阵雨 · 15:10", "雨夜 · 20:15"]
	return LABELS[clampi(current_weather, 0, 3)]
