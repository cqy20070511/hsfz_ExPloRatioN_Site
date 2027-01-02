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
var _rain_splash_particles: GPUParticles3D
var _rain_pm: ParticleProcessMaterial
var _rain_far_pm: ParticleProcessMaterial
var _rain_mat: ShaderMaterial
var _rain_far_mat: ShaderMaterial
var _rain_splash_mat: ShaderMaterial
var _rain_shelter: GPUParticlesCollisionHeightField3D
var _lamp_rain_halos: MultiMeshInstance3D
var _lamp_halo_mat: ShaderMaterial
var _night_lamps: Array[OmniLight3D] = []
var _rain_lamps: Array[OmniLight3D] = []
var _last_rain_lamp_pos := Vector3(1e9, 1e9, 1e9)
enum SsrMode { OFF = 0, RAIN_ONLY = 1, ON = 2 }

var _rain_shader_full: Shader
var _rain_shader_low: Shader
var _rain_glass_streaks: float = 1.0
var _rain_quality: int = 2
var _rain_far_enabled: bool = true
var _rain_splash_enabled: bool = true
var _lamp_halos_enabled: bool = true
var _rain_lamp_limit: int = 12
var _rain_ripple_layers: int = 4
var _rain_wind_time: float = 0.0
var _rain_wind_vel: Vector3 = Vector3(0.24, -14.0, 0.12)
var _rain_wind_strength: float = 0.08
var _rain_gust_strength: float = 0.35
var _rain_base_fall_speed: float = 14.0
var _rain_override: Dictionary = {}
var _wetness_quality: int = 2
var _last_nonzero_wetness_quality: int = 2
var _roof_height_tex: ImageTexture = null
var _roof_height_res: int = 0
var _roof_bake_target_res: int = ROOF_BAKE_RES
var _roof_bake_vp: SubViewport = null
var _roof_bake_active: bool = false
var _roof_bake_wait: int = 0
var _foliage_gust_timer: float = 0.0
var _base_tree_wind: float = 0.35
var _cloud_steps: int = 8
var _shadow_quality_level: int = 2
var _rain_shadow_tiering: bool = true
var _water_reflection_quality: int = 2
var _water_bake_res: int = WATER_CUBE_RES
var _water_bake_msaa: Viewport.MSAA = Viewport.MSAA_2X
var _water_bake_far: float = 420.0
var _water_bake_staggered: bool = false
var _water_ssr_steps: int = 10
var _water_ssr_override_steps: int = -1
var _water_ssr_max_dist: float = 28.0

var _lm_node: LightmapGI = null
var _lm_day_data: LightmapGIData = null
var _lm_night_data: LightmapGIData = null
var _weather_overrides: Dictionary = {}

var fixed_exposure_mode: bool = false
var _ssr_mode: int = SsrMode.OFF
var _pond_cubes: Array[Cubemap] = [null, null, null, null]
var _jinde_cubes: Array[Cubemap] = [null, null, null, null]
var _water_cube_sigs: Array[String] = ["", "", "", ""]
var _probes_initialized: bool = false
var _probe_refresh_stage: int = 0 # 0=idle, 1=wait sky radiance, 2..(2+SLICE_CNT)=sliced 1-frame probe updates
var _probe_active_slice_lo: int = -1
var _probe_active_slice_hi: int = -1
const PROBE_REFRESH_SLICES: int = 6
var _refl_refresh_gen: int = 0
var _refl_pending_water: bool = false
var _rt_wbake_gen: int = 0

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

const LM_DAY_PATH := "res://assets/gi/campus_lm_day.res"
const LM_NIGHT_PATH := "res://assets/gi/campus_lm_night.res"
const FIXED_EXPOSURE_BY_WEATHER := [0.95, 0.90, 1.00, 1.12]
const WEATHER_LAMP_SCALES := [0.0, 0.50, 0.42, 0.88]
const WEATHER_RAIN_LEVELS := [0.0, 0.0, 0.92, 0.88]
const WEATHER_NIGHT_LEVELS := [0.0, 0.14, 0.12, 1.0]
const WEATHER_WATER_TINTS := [
	Vector3(1.0, 1.0, 1.0),
	Vector3(1.05, 0.88, 0.72),
	Vector3(0.86, 0.92, 0.88),
	Vector3(0.78, 0.88, 0.96),
]
const WEATHER_LIGHTING_DEFAULTS := [
	{ # 0: Sunny · 09:40
		"ae_enabled": true,
		"ae_scale": 0.215,
		"ae_min": 58.0,
		"ae_max": 200.0,
		"exposure": 1.00,
		"ambient_energy": 0.52,
		"sun_energy": 2.00,
		"fog_density": 0.0009,
		"fog_aerial": 0.60,
		"outdoor_lamp_mult": 0.0,
		"outdoor_probe_mult": 0.65,
		"water_body_light": 0.58,
		"water_refl_gain": 0.86,
	},
	{ # 1: Dusk · 17:42
		"ae_enabled": true,
		"ae_scale": 0.20,
		"ae_min": 62.0,
		"ae_max": 200.0,
		"exposure": 0.90,
		"ambient_energy": 0.42,
		"sun_energy": 1.90,
		"fog_density": 0.0025,
		"fog_aerial": 0.72,
		"outdoor_lamp_mult": 1.00,
		"outdoor_probe_mult": 0.95,
		"water_body_light": 0.24,
		"water_refl_gain": 0.78,
	},
	{ # 2: Rain · 15:10
		"ae_enabled": true,
		"ae_scale": 0.18,
		"ae_min": 58.0,
		"ae_max": 200.0,
		"exposure": 0.96,
		"ambient_energy": 0.34,
		"sun_energy": 0.08,
		"fog_density": 0.0040,
		"fog_aerial": 0.72,
		"outdoor_lamp_mult": 0.95,
		"outdoor_probe_mult": 0.50,
		"water_body_light": 0.16,
		"water_refl_gain": 0.78,
	},
	{ # 3: Night · 20:15
		"ae_enabled": true,
		"ae_scale": 0.19,
		"ae_min": 58.0,
		"ae_max": 115.0,
		"exposure": 1.02,
		"ambient_energy": 0.10,
		"sun_energy": 0.04,
		"fog_density": 0.0028,
		"fog_aerial": 0.42,
		"outdoor_lamp_mult": 0.65,
		"outdoor_probe_mult": 0.50,
		"water_body_light": 0.045,
		"water_refl_gain": 0.86,
	},
]
const CLOUD_NOISE_3D_PATH := "res://assets/textures/cloud_noise_3d.bin"
const CLOUD_WEATHER_TEX_PATH := "res://assets/textures/cloud_weather.png"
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
const ROOF_BAKE_RES: int = 1024
const ROOF_BAKE_CENTER := Vector3(30.0, 56.0, -20.0)
const ROOF_BAKE_SIZE: float = 384.0
const ROOF_Y_MIN: float = -8.0
const ROOF_Y_MAX: float = 56.0
const ROOF_BAKE_LAYER: int = 1 << 19
const RAIN_TUNING_DEFAULTS := {
	"rain_alpha": 0.42,
	"rain_far_alpha": 0.22,
	"rain_length": 0.20,
	"rain_width_mm": 2.2,
	"rain_near_dist": 1.00,
	"rain_coverage_exp": 0.40,
	"rain_bg_aware": 0.75,
	"rain_sky_suppress": 0.45,
	"rain_night_min": 0.32,
	"rain_speed": 14.0,
	"rain_wind": 0.08,
	"rain_splash_alpha": 0.32,
	"rain_halo_strength": 0.07,
	"wet_intensity": 1.00,
	"wet_darken": 0.24,
	"wet_roughness": 0.20,
	"wet_puddle": 0.55,
	"wet_ripple": 0.50,
}


func _ready() -> void:
	_setup_environment()
	_setup_lightmap_gi()
	_setup_sun()
	_setup_rain_particles()
	_setup_night_campus_lights()
	load_water_cubemaps()
	apply_weather(0)


func _update_rain_wind_vectors(gust: float) -> void:
	# Steady prevailing wind azimuth with zero arbitrary yaw sway and strictly vertical gravity
	var base_az: float = atan2(0.45, 0.89)
	var h_speed: float = _rain_wind_strength * lerpf(1.6, 3.4, gust)
	_rain_wind_vel = Vector3(cos(base_az) * h_speed, -_rain_base_fall_speed, sin(base_az) * h_speed)
	var w_dir: Vector3 = _rain_wind_vel.normalized()
	if _rain_pm != null:
		_rain_pm.direction = w_dir
		_rain_pm.gravity = Vector3(0.0, -2.5, 0.0)
	if _rain_far_pm != null:
		_rain_far_pm.direction = w_dir
		_rain_far_pm.gravity = Vector3(0.0, -1.8, 0.0)
	if _rain_mat != null:
		_rain_mat.set_shader_parameter("u_wind_vel", _rain_wind_vel)
		_rain_mat.set_shader_parameter("u_gust_strength", gust)
	if _rain_far_mat != null:
		_rain_far_mat.set_shader_parameter("u_wind_vel", _rain_wind_vel)
		_rain_far_mat.set_shader_parameter("u_gust_strength", gust)
	if _lamp_halo_mat != null:
		_lamp_halo_mat.set_shader_parameter("u_gust_strength", gust)


func _process(delta: float) -> void:
	if _roof_bake_active:
		_step_roof_height_bake()
	var is_rain_emitting: bool = _rain_particles != null and _rain_particles.emitting
	if is_rain_emitting:
		_rain_wind_time += delta
		var g1: float = 0.5 + 0.5 * sin(_rain_wind_time * 0.48)
		var g2: float = 0.5 + 0.5 * sin(_rain_wind_time * 0.23 + 1.4)
		var gust: float = clampf(g1 * 0.62 + g2 * 0.38, 0.0, 1.0)
		_rain_gust_strength = gust
		_update_rain_wind_vectors(gust)
		if campus_loader != null:
			_foliage_gust_timer += delta
			if _foliage_gust_timer >= 0.08:
				_foliage_gust_timer = 0.0
				var dyn_wind: float = _base_tree_wind * (0.85 + 0.55 * gust)
				for fm in campus_loader.foliage_materials:
					fm.set_shader_parameter("u_wind", dyn_wind)
	if camera_node != null:
		if is_rain_emitting:
			_rain_particles.global_position = camera_node.global_position + Vector3(-_rain_wind_vel.x * 0.55, 13.0, -_rain_wind_vel.z * 0.55)
		if _rain_far_particles != null and _rain_far_particles.emitting:
			_rain_far_particles.global_position = camera_node.global_position + Vector3(-_rain_wind_vel.x * 0.9, 20.0, -_rain_wind_vel.z * 0.9)
		if _rain_splash_particles != null and _rain_splash_particles.visible:
			_rain_splash_particles.global_position = camera_node.global_position
		if is_rain_emitting and camera_node.global_position.distance_squared_to(_last_rain_lamp_pos) > 9.0:
			_update_rain_lamps(false)
	if _rt_wbake_active:
		_step_runtime_water_bake()
	if _probe_refresh_stage > 0 and campus_loader != null and not _wbake_active and not _rt_wbake_active:
		var probes: Array = campus_loader.reflection_probes
		var n_probes: int = probes.size()
		if _probe_refresh_stage == 1:
			# Let Sky.PROCESS_MODE_REALTIME converge full radiance cubemap on this frame
			_probe_active_slice_lo = -1
			_probe_active_slice_hi = -1
			_probe_refresh_stage = 2
		else:
			if _probe_active_slice_lo >= 0:
				for pi_old in range(_probe_active_slice_lo, mini(_probe_active_slice_hi, n_probes)):
					(probes[pi_old] as ReflectionProbe).update_mode = ReflectionProbe.UPDATE_ONCE
				_probe_active_slice_lo = -1
				_probe_active_slice_hi = -1
			var slice_idx: int = _probe_refresh_stage - 2
			if slice_idx < PROBE_REFRESH_SLICES and n_probes > 0:
				var lo: int = (slice_idx * n_probes) / PROBE_REFRESH_SLICES
				var hi: int = ((slice_idx + 1) * n_probes) / PROBE_REFRESH_SLICES
				for pi_cur in range(lo, hi):
					(probes[pi_cur] as ReflectionProbe).update_mode = ReflectionProbe.UPDATE_ALWAYS
				_probe_active_slice_lo = lo
				_probe_active_slice_hi = hi
				_probe_refresh_stage += 1
			else:
				_probe_refresh_stage = 0
				if _refl_pending_water and not _wbake_active:
					_refl_pending_water = false
					_start_runtime_water_bake(current_weather)
				elif _env != null and _env.sky != null:
					_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	elif _refl_pending_water and _probe_refresh_stage == 0 and not _wbake_active and not _rt_wbake_active:
		_refl_pending_water = false
		_start_runtime_water_bake(current_weather)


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
	_env.ambient_light_energy = 0.52
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 0.98
	_env.tonemap_white = 6.0

	_env.ssao_enabled = true
	_env.ssao_radius = 0.75
	_env.ssao_intensity = 1.05
	_env.ssao_detail = 0.60
	_env.ssao_power = 1.25
	_env.ssao_horizon = 0.06

	_env.ssr_enabled = false
	_env.ssr_max_steps = 32
	_env.ssr_fade_in = 0.15
	_env.ssr_fade_out = 2.0
	_env.ssr_depth_tolerance = 0.20

	_env.ssil_enabled = true
	_env.ssil_radius = 4.2
	_env.ssil_intensity = 1.15
	_env.ssil_sharpness = 0.96
	_env.ssil_normal_rejection = 1.0
	_env.sdfgi_enabled = false

	_cam_attrs = CameraAttributesPractical.new()
	_cam_attrs.exposure_multiplier = 1.0
	_cam_attrs.auto_exposure_enabled = true
	_cam_attrs.auto_exposure_scale = 0.20
	_cam_attrs.auto_exposure_speed = 1.8
	_cam_attrs.auto_exposure_min_sensitivity = 58.0
	_cam_attrs.auto_exposure_max_sensitivity = 200.0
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
	_env.fog_density = 0.0013
	_env.fog_light_color = Color(0.76, 0.86, 0.98)
	_env.fog_aerial_perspective = 0.72
	_env.fog_sky_affect = 0.16

	if world_env != null:
		world_env.environment = _env


func _setup_lightmap_gi() -> void:
	if DisplayServer.get_name() == "headless" or campus_loader == null:
		return
	if ResourceLoader.exists(LM_DAY_PATH):
		_lm_day_data = load(LM_DAY_PATH) as LightmapGIData
	if ResourceLoader.exists(LM_NIGHT_PATH):
		_lm_night_data = load(LM_NIGHT_PATH) as LightmapGIData
	if _lm_day_data == null and _lm_night_data == null:
		print("[WeatherAtmosphere] LightmapGI assets not found; running without baked LightmapGI")
		return
	_lm_node = LightmapGI.new()
	_lm_node.name = "CampusLightmapGI"
	_lm_node.light_data = _lm_day_data if _lm_day_data != null else _lm_night_data
	campus_loader.add_child(_lm_node)
	var day_users: int = _lm_day_data.get_user_count() if _lm_day_data != null else 0
	var night_users: int = _lm_night_data.get_user_count() if _lm_night_data != null else 0
	var day_pd: Variant = _lm_day_data.call("_get_probe_data") if _lm_day_data != null else {}
	var night_pd: Variant = _lm_night_data.call("_get_probe_data") if _lm_night_data != null else {}
	var day_probes: int = ((day_pd as Dictionary).get("points", PackedVector3Array()) as PackedVector3Array).size() if day_pd is Dictionary else 0
	var night_probes: int = ((night_pd as Dictionary).get("points", PackedVector3Array()) as PackedVector3Array).size() if night_pd is Dictionary else 0
	print("[WeatherAtmosphere] Mounted CampusLightmapGI (day_users=%d probes=%d, night_users=%d probes=%d)" % [day_users, day_probes, night_users, night_probes])


func get_gi_mode_label() -> String:
	if _lm_node == null:
		return "NO-LM"
	if current_weather == 3 and _lm_night_data != null:
		return "LM-NIGHT"
	if _lm_day_data != null:
		return "LM-DAY"
	if _lm_night_data != null:
		return "LM-NIGHT"
	return "NO-LM"


func set_fixed_exposure_mode(on: bool) -> void:
	fixed_exposure_mode = on
	apply_full_lighting_state(false, false)


func is_fixed_exposure_mode() -> bool:
	return fixed_exposure_mode


func set_ssao_enabled(enabled: bool) -> void:
	if _env != null:
		_env.ssao_enabled = enabled


func is_ssao_enabled() -> bool:
	return _env != null and _env.ssao_enabled


func is_ssr_effective() -> bool:
	if _ssr_mode == SsrMode.ON:
		return true
	if _ssr_mode == SsrMode.RAIN_ONLY:
		return current_weather == 2 or current_weather == 3
	return false


func set_ssr_mode(mode: int) -> void:
	_ssr_mode = clampi(mode, 0, 2)
	if _env != null:
		_env.ssr_enabled = is_ssr_effective()


func get_ssr_mode() -> int:
	return _ssr_mode


func set_ssr_enabled(enabled: bool) -> void:
	set_ssr_mode(SsrMode.ON if enabled else SsrMode.OFF)


func is_ssr_enabled() -> bool:
	return is_ssr_effective()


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
	sun_light.light_bake_mode = Light3D.BAKE_DYNAMIC
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_blend_splits = false
	sun_light.directional_shadow_pancake_size = 20.0
	sun_light.shadow_bias = 0.072
	sun_light.shadow_normal_bias = 1.55
	sun_light.shadow_blur = 0.85
	set_shadow_quality(2)


func get_shadow_quality() -> int:
	return _shadow_quality_level


func set_rain_shadow_tiering_enabled(enabled: bool) -> void:
	_rain_shadow_tiering = enabled
	_apply_effective_directional_shadow()


func is_rain_shadow_tiering_enabled() -> bool:
	return _rain_shadow_tiering


func set_shadow_quality(level: int) -> void:
	_shadow_quality_level = clampi(level, 0, 3)
	_apply_effective_directional_shadow()


func _apply_effective_directional_shadow() -> void:
	if sun_light == null:
		return
	var w: int = posmod(current_weather, 4)
	if _rain_shadow_tiering and (w == 2 or w == 3):
		match _shadow_quality_level:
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
				sun_light.directional_shadow_max_distance = 108.0 if w == 3 else 115.0
				sun_light.directional_shadow_split_1 = 0.20
				sun_light.directional_shadow_fade_start = 0.83 if w == 3 else 0.84
			_:
				# Keep 4_SPLITS on Ultra 4096 atlas so cascade texel density never coarsens into distant shadow-acne Moire
				sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				if w == 3:
					sun_light.directional_shadow_max_distance = 135.0
					sun_light.directional_shadow_split_1 = 0.090
					sun_light.directional_shadow_split_2 = 0.24
					sun_light.directional_shadow_split_3 = 0.52
					sun_light.directional_shadow_fade_start = 0.84
				else:
					sun_light.directional_shadow_max_distance = 145.0
					sun_light.directional_shadow_split_1 = 0.085
					sun_light.directional_shadow_split_2 = 0.23
					sun_light.directional_shadow_split_3 = 0.50
					sun_light.directional_shadow_fade_start = 0.85
		return
	match _shadow_quality_level:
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


func _build_splash_droplet_mesh(mat: Material) -> ArrayMesh:
	# 5 camera-facing unit quads per impact event; UV2.x encodes droplet index (0..4).
	const DROPLET_COUNT: int = 5
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idxs := PackedInt32Array()
	verts.resize(DROPLET_COUNT * 4)
	uvs.resize(DROPLET_COUNT * 4)
	uv2s.resize(DROPLET_COUNT * 4)
	idxs.resize(DROPLET_COUNT * 6)
	for di: int in DROPLET_COUNT:
		var vb: int = di * 4
		var ib: int = di * 6
		var uv2_tag := Vector2(float(di), float(di) / float(DROPLET_COUNT))
		verts[vb + 0] = Vector3(-0.5, -0.5, 0.0)
		verts[vb + 1] = Vector3(0.5, -0.5, 0.0)
		verts[vb + 2] = Vector3(0.5, 0.5, 0.0)
		verts[vb + 3] = Vector3(-0.5, 0.5, 0.0)
		uvs[vb + 0] = Vector2(0.0, 0.0)
		uvs[vb + 1] = Vector2(1.0, 0.0)
		uvs[vb + 2] = Vector2(1.0, 1.0)
		uvs[vb + 3] = Vector2(0.0, 1.0)
		uv2s[vb + 0] = uv2_tag
		uv2s[vb + 1] = uv2_tag
		uv2s[vb + 2] = uv2_tag
		uv2s[vb + 3] = uv2_tag
		idxs[ib + 0] = vb + 0
		idxs[ib + 1] = vb + 1
		idxs[ib + 2] = vb + 2
		idxs[ib + 3] = vb + 0
		idxs[ib + 4] = vb + 2
		idxs[ib + 5] = vb + 3
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idxs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	return mesh


func _setup_rain_particles() -> void:
	# Capture the campus roofs once. A drop below the top surface is sheltered
	# even when the emitter itself is inside a multi-storey building.
	_rain_shelter = GPUParticlesCollisionHeightField3D.new()
	_rain_shelter.name = "RainShelter"
	_rain_shelter.position = Vector3(30.0, 16.0, -20.0)
	_rain_shelter.size = Vector3(384.0, 64.0, 384.0)
	_rain_shelter.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_1024
	_rain_shelter.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	_rain_shelter.heightfield_mask = 1 | 2 | 4 # Pure static shell, water and ground
	_rain_shelter.visible = false
	add_child(_rain_shelter)

	_rain_shader_full = load("res://shaders/rain_streak.gdshader") as Shader
	_rain_shader_low = load("res://shaders/rain_streak_low.gdshader") as Shader
	var rain_sh: Shader = _rain_shader_full
	var splash_sh: Shader = load("res://shaders/rain_splash.gdshader") as Shader

	var alpha_curve := Curve.new()
	alpha_curve.add_point(Vector2(0.0, 0.0))
	alpha_curve.add_point(Vector2(0.12, 1.0))
	alpha_curve.add_point(Vector2(0.85, 1.0))
	alpha_curve.add_point(Vector2(1.0, 0.0))
	var alpha_tex := CurveTexture.new()
	alpha_tex.curve = alpha_curve

	# Lightweight collision-triggered ballistic multi-droplet splashes (emitting MUST stay false; parent triggers on contact)
	_rain_splash_particles = GPUParticles3D.new()
	_rain_splash_particles.name = "RainSplashParticles"
	_rain_splash_particles.amount = 4200
	_rain_splash_particles.lifetime = 0.125
	_rain_splash_particles.fixed_fps = 60
	_rain_splash_particles.emitting = false
	_rain_splash_particles.visible = false
	_rain_splash_particles.local_coords = false
	_rain_splash_particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_DISABLED
	_rain_splash_particles.layers = 64 # Layer 7: visible to main cam only (excluded from ReflectionProbes & water bake)
	_rain_splash_particles.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_rain_splash_particles.visibility_aabb = AABB(Vector3(-22, -20, -22), Vector3(44, 34, 44))

	var splash_pm := ParticleProcessMaterial.new()
	splash_pm.initial_velocity_min = 0.0
	splash_pm.initial_velocity_max = 0.0
	splash_pm.gravity = Vector3.ZERO
	splash_pm.scale_min = 0.80
	splash_pm.scale_max = 1.25
	_rain_splash_particles.process_material = splash_pm

	_rain_splash_mat = ShaderMaterial.new()
	_rain_splash_mat.render_priority = 2
	_rain_splash_mat.shader = splash_sh
	_rain_splash_mat.set_shader_parameter("u_base_alpha", 0.32)
	_rain_splash_mat.set_shader_parameter("u_splash_lifetime", 0.125)
	_rain_splash_mat.set_shader_parameter("u_near_fade", Vector2(0.35, 0.90))
	_rain_splash_mat.set_shader_parameter("u_far_fade", Vector2(5.0, 11.0))
	_rain_splash_particles.draw_pass_1 = _build_splash_droplet_mesh(_rain_splash_mat)
	add_child(_rain_splash_particles)

	# Near fine background-aware rain filaments (true velocity-aligned, triggers micro-splashes on contact)
	_rain_particles = GPUParticles3D.new()
	_rain_particles.name = "RainParticles"
	_rain_particles.amount = 11000
	_rain_particles.lifetime = 1.9
	_rain_particles.preprocess = 1.4
	_rain_particles.fixed_fps = 60
	_rain_particles.emitting = false
	_rain_particles.visible = false
	_rain_particles.local_coords = false
	_rain_particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_DISABLED
	_rain_particles.layers = 64 # Layer 7: visible to main cam only (excluded from ReflectionProbes & water bake)
	_rain_particles.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_rain_particles.visibility_aabb = AABB(Vector3(-28, -36, -28), Vector3(56, 46, 56))

	_rain_pm = ParticleProcessMaterial.new()
	_rain_pm.particle_flag_align_y = true
	_rain_pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	_rain_pm.sub_emitter_mode = ParticleProcessMaterial.SUB_EMITTER_AT_COLLISION
	_rain_pm.sub_emitter_amount_at_collision = 1
	_rain_pm.sub_emitter_keep_velocity = false
	_rain_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_rain_pm.emission_box_extents = Vector3(14.0, 4.0, 14.0)
	_rain_pm.direction = _rain_wind_vel.normalized()
	_rain_pm.spread = 3.0
	_rain_pm.initial_velocity_min = 9.5
	_rain_pm.initial_velocity_max = 13.5
	_rain_pm.gravity = Vector3(0.0, -2.5, 0.0)
	_rain_pm.scale_min = 0.65
	_rain_pm.scale_max = 1.30
	_rain_pm.alpha_curve = alpha_tex
	_rain_particles.process_material = _rain_pm

	_rain_mat = ShaderMaterial.new()
	_rain_mat.render_priority = 2
	_rain_mat.shader = rain_sh
	_rain_mat.set_shader_parameter("u_wind_vel", _rain_wind_vel)
	_rain_mat.set_shader_parameter("u_min_ang_w", 0.00065)
	_rain_mat.set_shader_parameter("u_gust_strength", _rain_gust_strength)
	_rain_mat.set_shader_parameter("u_far_fade", Vector2(11.0, 17.0))
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = _rain_mat
	_rain_particles.draw_pass_1 = quad
	add_child(_rain_particles)
	_rain_particles.sub_emitter = _rain_particles.get_path_to(_rain_splash_particles)

	# Mid-distance fine drizzle layer (10-28 m, replaces striped rectangular curtains)
	_rain_far_particles = GPUParticles3D.new()
	_rain_far_particles.name = "RainFarParticles"
	_rain_far_particles.amount = 3600
	_rain_far_particles.lifetime = 2.2
	_rain_far_particles.preprocess = 1.5
	_rain_far_particles.emitting = false
	_rain_far_particles.visible = false
	_rain_far_particles.local_coords = false
	_rain_far_particles.transform_align = GPUParticles3D.TRANSFORM_ALIGN_DISABLED
	_rain_far_particles.layers = 64 # Layer 7: visible to main cam only (excluded from ReflectionProbes & water bake)
	_rain_far_particles.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_rain_far_particles.visibility_aabb = AABB(Vector3(-42, -40, -42), Vector3(84, 54, 84))

	_rain_far_pm = ParticleProcessMaterial.new()
	_rain_far_pm.particle_flag_align_y = true
	_rain_far_pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	_rain_far_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_rain_far_pm.emission_box_extents = Vector3(26.0, 5.5, 26.0)
	_rain_far_pm.direction = _rain_wind_vel.normalized()
	_rain_far_pm.spread = 3.2
	_rain_far_pm.initial_velocity_min = 9.0
	_rain_far_pm.initial_velocity_max = 12.5
	_rain_far_pm.gravity = Vector3(0.0, -1.8, 0.0)
	_rain_far_pm.scale_min = 0.75
	_rain_far_pm.scale_max = 1.30
	_rain_far_pm.alpha_curve = alpha_tex
	_rain_far_particles.process_material = _rain_far_pm

	_rain_far_mat = ShaderMaterial.new()
	_rain_far_mat.render_priority = 1
	_rain_far_mat.shader = rain_sh
	_rain_far_mat.set_shader_parameter("u_wind_vel", _rain_wind_vel)
	_rain_far_mat.set_shader_parameter("u_min_ang_w", 0.00065)
	_rain_far_mat.set_shader_parameter("u_gust_strength", _rain_gust_strength)
	_rain_far_mat.set_shader_parameter("u_near_fade", Vector2(9.5, 14.0))
	_rain_far_mat.set_shader_parameter("u_far_fade", Vector2(20.0, 28.0))
	var quad_far := QuadMesh.new()
	quad_far.size = Vector2(1.0, 1.0)
	quad_far.material = _rain_far_mat
	_rain_far_particles.draw_pass_1 = quad_far
	add_child(_rain_far_particles)
	_apply_rain_tuning()


func _setup_night_campus_lights() -> void:
	# Unified data-driven outdoor lights from campus_data.json["outdoor_lamps"]:
	# - _night_lamps: all outdoor physical lamps + pure-diffuse auxiliary bounce fills (specular=0)
	# - _rain_lamps: ONLY physical open-air lamp heads (rain_fx==1) driving rain halos & raindrop/splash illumination
	_night_lamps.clear()
	_rain_lamps.clear()
	var lamp_entries: Array = []
	var cd_path := "res://assets/data/campus_data.json"
	if FileAccess.file_exists(cd_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(cd_path))
		if parsed is Dictionary:
			var cd_doc: Dictionary = parsed
			if cd_doc.has("outdoor_lamps") and cd_doc["outdoor_lamps"] is Array:
				lamp_entries = cd_doc["outdoor_lamps"] as Array

	for item_var: Variant in lamp_entries:
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var
		var pv_var: Variant = d.get("p", [])
		if not (pv_var is Array) or (pv_var as Array).size() < 3:
			continue
		var pv: Array = pv_var
		var pos := Vector3(float(pv[0]), float(pv[1]), float(pv[2]))
		var kind: String = str(d.get("kind", "street"))
		var is_b_spec: bool = (kind == "bollard")
		var is_fill: bool = (kind == "fill")
		var has_rain_fx: bool = (int(d.get("rain_fx", 0 if is_fill else 1)) != 0) and not is_fill
		var base_e: float = float(d.get("energy", 1.0))
		var base_r: float = float(d.get("range", 18.0))
		var spec_v: float = 0.0 if is_fill else float(d.get("specular", 0.35))
		var col := Color(1.0, 0.88, 0.68)
		if kind == "bollard":
			col = Color(1.0, 0.85, 0.62)
		elif kind == "floodlight" or kind == "canopy":
			col = Color(1.0, 0.90, 0.72)

		var omni := OmniLight3D.new()
		omni.position = pos
		omni.light_color = col
		omni.light_energy = 0.0
		omni.omni_range = base_r
		omni.omni_attenuation = 1.35
		omni.light_specular = spec_v
		omni.shadow_enabled = false
		omni.light_bake_mode = Light3D.BAKE_DISABLED
		omni.distance_fade_enabled = true
		omni.distance_fade_begin = 42.0 if is_b_spec else 95.0
		omni.distance_fade_length = 14.0 if is_b_spec else 25.0
		omni.set_meta("base_energy", base_e)
		omni.set_meta("base_range", base_r)
		omni.set_meta("is_bollard", is_b_spec)
		omni.set_meta("lamp_kind", kind)
		omni.set_meta("rain_fx", has_rain_fx)
		add_child(omni)
		_night_lamps.append(omni)
		if has_rain_fx:
			_rain_lamps.append(omni)

	# Single draw-call soft additive rain-mist halos strictly on real physical lamp heads (_rain_lamps)
	_lamp_halo_mat = ShaderMaterial.new()
	_lamp_halo_mat.render_priority = 3
	_lamp_halo_mat.shader = load("res://shaders/lamp_rain_halo.gdshader")
	_lamp_halo_mat.set_shader_parameter("u_halo_color", Color(1.0, 0.84, 0.56))
	_lamp_halo_mat.set_shader_parameter("u_halo_strength", 0.0)
	_lamp_halo_mat.set_shader_parameter("u_gust_strength", _rain_gust_strength)
	var halo_quad := QuadMesh.new()
	halo_quad.size = Vector2(1.0, 1.0)
	halo_quad.material = _lamp_halo_mat
	var halo_mm := MultiMesh.new()
	halo_mm.transform_format = MultiMesh.TRANSFORM_3D
	halo_mm.use_custom_data = true
	halo_mm.mesh = halo_quad
	halo_mm.instance_count = _rain_lamps.size()
	for hi in _rain_lamps.size():
		var rl: OmniLight3D = _rain_lamps[hi]
		var lp_h: Vector3 = rl.position
		var is_b: bool = bool(rl.get_meta("is_bollard", false))
		var lkind: String = str(rl.get_meta("lamp_kind", "street"))
		var sc: float = 0.55 if is_b else (0.95 if lkind == "canopy" else (1.45 if lp_h.y < 3.5 else 2.1))
		var cone_w: float = 0.0 if is_b else (0.28 if lkind == "canopy" else (0.35 if lp_h.y < 3.5 else 0.55))
		var xf := Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, sc)), lp_h)
		halo_mm.set_instance_transform(hi, xf)
		halo_mm.set_instance_custom_data(hi, Color(cone_w, 0.0, 0.0, 0.0))
	_lamp_rain_halos = MultiMeshInstance3D.new()
	_lamp_rain_halos.name = "LampRainHalos"
	_lamp_rain_halos.multimesh = halo_mm
	_lamp_rain_halos.layers = 64 # Layer 7: visible to main cam only (excluded from ReflectionProbes & water bake)
	_lamp_rain_halos.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_lamp_rain_halos.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lamp_rain_halos.visible = false
	add_child(_lamp_rain_halos)
	_apply_rain_tuning()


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


func get_weather_lighting_default(weather_id: int) -> Dictionary:
	var w: int = posmod(weather_id, 4)
	return (WEATHER_LIGHTING_DEFAULTS[w] as Dictionary).duplicate()


func get_weather_lighting_effective(weather_id: int) -> Dictionary:
	var w: int = posmod(weather_id, 4)
	var res: Dictionary
	if _weather_overrides.has(w):
		res = (_weather_overrides[w] as Dictionary).duplicate()
	else:
		res = get_weather_lighting_default(w)
	if fixed_exposure_mode:
		res["ae_enabled"] = false
		res["exposure"] = float(FIXED_EXPOSURE_BY_WEATHER[w])
	return res


func set_weather_lighting_override(weather_id: int, params: Dictionary) -> void:
	var w: int = posmod(weather_id, 4)
	var copy: Dictionary = params.duplicate()
	if fixed_exposure_mode:
		var prev: Dictionary = (_weather_overrides[w] as Dictionary) if _weather_overrides.has(w) else get_weather_lighting_default(w)
		copy["ae_enabled"] = bool(prev["ae_enabled"])
		copy["exposure"] = float(prev["exposure"])
	_weather_overrides[w] = copy
	if w == current_weather:
		apply_full_lighting_state(false, false)


func clear_weather_lighting_override(weather_id: int) -> void:
	var w: int = posmod(weather_id, 4)
	_weather_overrides.erase(w)
	if w == current_weather:
		apply_full_lighting_state(false, false)


func clear_all_lighting_overrides() -> void:
	_weather_overrides.clear()
	clear_rain_tuning_override()
	apply_full_lighting_state(false, false)


func get_rain_tuning_default() -> Dictionary:
	return RAIN_TUNING_DEFAULTS.duplicate()


func get_rain_tuning_effective() -> Dictionary:
	var res: Dictionary = RAIN_TUNING_DEFAULTS.duplicate()
	for k_var: Variant in _rain_override.keys():
		var k: String = str(k_var)
		res[k] = _rain_override[k]
	return res


func set_rain_tuning_override(params: Dictionary) -> void:
	_rain_override = params.duplicate()
	_apply_rain_tuning()


func clear_rain_tuning_override() -> void:
	_rain_override.clear()
	_apply_rain_tuning()


func set_wetness_quality(level: int) -> void:
	var next_q: int = clampi(level, 0, 3)
	var changed: bool = (next_q != _wetness_quality)
	_wetness_quality = next_q
	if _wetness_quality > 0:
		_last_nonzero_wetness_quality = _wetness_quality
	_ensure_roof_height_bake()
	_apply_wetness_to_materials()
	if changed:
		invalidate_water_reflection_cache(true)


func get_wetness_quality() -> int:
	return _wetness_quality


func set_wetness_enabled(enabled: bool) -> void:
	set_wetness_quality(_last_nonzero_wetness_quality if enabled else 0)


func is_wetness_enabled() -> bool:
	return _wetness_quality > 0


func has_roof_height_map() -> bool:
	return _roof_height_tex != null


func is_roof_bake_active() -> bool:
	return _roof_bake_active


func _desired_roof_bake_res() -> int:
	if _wetness_quality >= 2 or (_rain_splash_enabled and _rain_quality >= 2):
		return 1024
	if _wetness_quality == 1 or _rain_splash_enabled:
		return 512
	return 0


func _ensure_roof_height_bake() -> void:
	if DisplayServer.get_name() == "headless" or campus_loader == null or not is_inside_tree():
		return
	var want_res: int = _desired_roof_bake_res()
	if want_res <= 0:
		return
	if _roof_height_tex != null and _roof_height_res >= want_res:
		return
	if _roof_bake_active and _roof_bake_target_res >= want_res:
		return
	if _roof_bake_vp != null:
		_roof_bake_vp.queue_free()
		_roof_bake_vp = null
	_roof_bake_active = false
	_start_roof_height_bake(want_res)


func _start_roof_height_bake(res: int = ROOF_BAKE_RES) -> void:
	if DisplayServer.get_name() == "headless" or _roof_bake_active or campus_loader == null:
		return
	_roof_bake_target_res = res
	_roof_bake_vp = SubViewport.new()
	_roof_bake_vp.name = "RoofHeightBakeVP"
	_roof_bake_vp.size = Vector2i(res, res)
	_roof_bake_vp.use_hdr_2d = true
	_roof_bake_vp.own_world_3d = false
	_roof_bake_vp.msaa_3d = Viewport.MSAA_DISABLED
	_roof_bake_vp.positional_shadow_atlas_size = 0
	_roof_bake_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_roof_bake_vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 1.0)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.fog_enabled = false
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.glow_enabled = false

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = ROOF_BAKE_SIZE
	cam.near = 0.5
	cam.far = 68.0
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.cull_mask = 1 | 4 | ROOF_BAKE_LAYER
	cam.environment = env
	cam.current = true
	# Camera shines along local -Z => straight down (-Y), +X East, +Y North (-Z)
	cam.global_transform = Transform3D(Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(0.0, 1.0, 0.0)), ROOF_BAKE_CENTER)
	_roof_bake_vp.add_child(cam)

	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/roof_height_bake.gdshader") as Shader
	mat.set_shader_parameter("u_y_min", ROOF_Y_MIN)
	mat.set_shader_parameter("u_y_max", ROOF_Y_MAX)
	quad.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.layers = ROOF_BAKE_LAYER
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.position = Vector3(0.0, 0.0, -5.0)
	cam.add_child(mi)

	_roof_bake_wait = 0
	_roof_bake_active = true


func _step_roof_height_bake() -> void:
	if not _roof_bake_active or _roof_bake_vp == null:
		return
	_roof_bake_wait += 1
	if _roof_bake_wait < 2:
		return
	var tex: ViewportTexture = _roof_bake_vp.get_texture()
	if tex != null:
		var img: Image = tex.get_image()
		if img != null and not img.is_empty():
			img.convert(Image.FORMAT_RH)
			_roof_height_tex = ImageTexture.create_from_image(img)
			_roof_height_res = img.get_width()
			print("[WeatherAtmosphere] Captured roof heightmap %dx%d (FORMAT_RH, %.0f KB VRAM)" % [
				img.get_width(), img.get_height(), float(img.get_data().size()) / 1024.0
			])
	_roof_bake_vp.queue_free()
	_roof_bake_vp = null
	_roof_bake_active = false
	_apply_wetness_to_materials()


func _apply_wetness_to_materials() -> void:
	var bounds := Vector4(
		ROOF_BAKE_CENTER.x - ROOF_BAKE_SIZE * 0.5,
		ROOF_BAKE_CENTER.z - ROOF_BAKE_SIZE * 0.5,
		1.0 / ROOF_BAKE_SIZE,
		1.0 / ROOF_BAKE_SIZE
	)
	var y_range := Vector2(ROOF_Y_MIN, ROOF_Y_MAX)
	var has_map: bool = _roof_height_tex != null
	if _rain_splash_mat != null:
		var texel_step := Vector2(1.0 / float(maxi(_roof_height_res, 64)), 0.0)
		_rain_splash_mat.set_shader_parameter("u_roof_bounds", bounds)
		_rain_splash_mat.set_shader_parameter("u_roof_y_range", y_range)
		_rain_splash_mat.set_shader_parameter("u_roof_texel", texel_step)
		_rain_splash_mat.set_shader_parameter("u_has_roof_map", has_map)
		if has_map:
			_rain_splash_mat.set_shader_parameter("u_roof_height_tex", _roof_height_tex)
	if campus_loader == null:
		return
	var m: int = posmod(current_weather, 4)
	var rain_lvl: float = float(WEATHER_RAIN_LEVELS[m])
	var rp: Dictionary = get_rain_tuning_effective()
	var wet_active: bool = (_wetness_quality > 0 and rain_lvl > 0.05)
	var wet_val: float = (rain_lvl * float(rp["wet_intensity"])) if wet_active else 0.0
	var wet_darken: float = float(rp["wet_darken"])
	var wet_rough: float = float(rp["wet_roughness"])
	var wet_puddle: float = float(rp["wet_puddle"]) if _wetness_quality >= 2 else 0.0
	var wet_ripple: float = float(rp["wet_ripple"]) if _wetness_quality >= 2 else 0.0
	var wet_ripple_layers: int = 3 if _wetness_quality >= 3 else (2 if _wetness_quality == 2 else 0)
	var wet_ripple_dist: float = 24.0 if _wetness_quality >= 3 else 18.0
	for tm: ShaderMaterial in campus_loader.tiled_pbr_materials:
		if tm == null:
			continue
		tm.set_shader_parameter("u_rain_wet", wet_val)
		tm.set_shader_parameter("u_wet_darken", wet_darken)
		tm.set_shader_parameter("u_wet_roughness", wet_rough)
		tm.set_shader_parameter("u_wet_puddle", wet_puddle)
		tm.set_shader_parameter("u_wet_ripple", wet_ripple)
		tm.set_shader_parameter("u_wet_ripple_layers", wet_ripple_layers)
		tm.set_shader_parameter("u_wet_ripple_dist", wet_ripple_dist)
		tm.set_shader_parameter("u_roof_bounds", bounds)
		tm.set_shader_parameter("u_roof_y_range", y_range)
		tm.set_shader_parameter("u_has_roof_map", has_map)
		if has_map:
			tm.set_shader_parameter("u_roof_height_tex", _roof_height_tex)


func _apply_rain_tuning() -> void:
	var rp: Dictionary = get_rain_tuning_effective()
	var near_d: float = float(rp["rain_near_dist"])
	var w_mm: float = float(rp["rain_width_mm"])
	var r_len: float = float(rp["rain_length"])
	var cov_exp: float = float(rp["rain_coverage_exp"])
	var bg_aw_base: float = float(rp["rain_bg_aware"])
	var bg_aw: float = 0.0 if _rain_quality == 0 else (bg_aw_base * (0.75 if _rain_quality == 1 else 1.0))
	var sky_sup: float = float(rp["rain_sky_suppress"])
	var night_min: float = float(rp["rain_night_min"])
	var speed: float = float(rp["rain_speed"])
	_rain_base_fall_speed = speed
	_rain_wind_strength = clampf(float(rp["rain_wind"]), 0.0, 1.0)
	_update_rain_wind_vectors(_rain_gust_strength)
	if _rain_pm != null:
		_rain_pm.initial_velocity_min = speed * 0.85
		_rain_pm.initial_velocity_max = speed * 1.18
	if _rain_far_pm != null:
		_rain_far_pm.initial_velocity_min = speed * 0.78
		_rain_far_pm.initial_velocity_max = speed * 1.08
	if _rain_mat != null:
		_rain_mat.set_shader_parameter("u_base_alpha", float(rp["rain_alpha"]))
		_rain_mat.set_shader_parameter("u_drop_length", r_len)
		_rain_mat.set_shader_parameter("u_drop_width", (w_mm * 0.001) * (1.15 if _rain_quality == 0 else 1.0))
		_rain_mat.set_shader_parameter("u_near_fade", Vector2(near_d, near_d + 1.30))
		_rain_mat.set_shader_parameter("u_coverage_exp", cov_exp)
		_rain_mat.set_shader_parameter("u_night_min_alpha", night_min)
		if _rain_mat.shader == _rain_shader_full:
			_rain_mat.set_shader_parameter("u_bg_aware", bg_aw)
			_rain_mat.set_shader_parameter("u_sky_suppress", sky_sup)
	if _rain_far_mat != null:
		_rain_far_mat.set_shader_parameter("u_base_alpha", float(rp["rain_far_alpha"]))
		_rain_far_mat.set_shader_parameter("u_drop_length", r_len * 1.40)
		_rain_far_mat.set_shader_parameter("u_drop_width", w_mm * 0.0013)
		_rain_far_mat.set_shader_parameter("u_coverage_exp", cov_exp)
		_rain_far_mat.set_shader_parameter("u_night_min_alpha", night_min)
		if _rain_far_mat.shader == _rain_shader_full:
			_rain_far_mat.set_shader_parameter("u_bg_aware", bg_aw)
			_rain_far_mat.set_shader_parameter("u_sky_suppress", sky_sup)
	if _rain_splash_mat != null:
		_rain_splash_mat.set_shader_parameter("u_base_alpha", float(rp["rain_splash_alpha"]))
	if _lamp_halo_mat != null:
		var m: int = posmod(current_weather, 4)
		var out_mult: float = float(get_weather_lighting_effective(m)["outdoor_lamp_mult"])
		var rain_v: float = float(WEATHER_RAIN_LEVELS[m])
		var night_v: float = float(WEATHER_NIGHT_LEVELS[m])
		var night_d: float = clampf((night_v - 0.3) / 0.7, 0.0, 1.0)
		var halo_peak: float = float(rp["rain_halo_strength"])
		var halo_str: float = rain_v * lerpf(halo_peak * 0.14, halo_peak, night_d) * clampf(out_mult, 0.0, 1.5)
		_lamp_halo_mat.set_shader_parameter("u_halo_strength", halo_str)
	_apply_wetness_to_materials()


func _rain_mat_safe_set(mat: ShaderMaterial, param: String, val: Variant) -> void:
	mat.set_shader_parameter(param, val)


func _compute_water_cube_sig(mode: int) -> String:
	var w: int = posmod(mode, 4)
	var lp: Dictionary = get_weather_lighting_effective(w)
	var rp: Dictionary = get_rain_tuning_effective()
	var sun_sh_on: int = 1 if (sun_light != null and sun_light.shadow_enabled) else 0
	var int_map_on: int = 1 if (campus_loader != null and campus_loader.is_interior_mapping_enabled()) else 0
	return "%d|%d|%d|%.0f|%d|%.3f|%.3f|%.4f|%.3f|%.3f|%.3f|%d|%d|%d|%d|%.2f|%.2f|%d" % [
		w,
		_water_bake_res,
		int(_water_bake_msaa),
		_water_bake_far,
		_cloud_steps,
		float(lp.get("ambient_energy", 0.0)),
		float(lp.get("sun_energy", 0.0)),
		float(lp.get("fog_density", 0.0)),
		float(lp.get("fog_aerial", 0.0)),
		float(lp.get("outdoor_lamp_mult", 0.0)),
		float(lp.get("outdoor_probe_mult", 0.0)),
		sun_sh_on,
		1 if _rain_shadow_tiering else 0,
		_shadow_quality_level,
		_wetness_quality,
		float(rp.get("wet_intensity", 1.0)),
		float(rp.get("wet_darken", 0.24)),
		int_map_on,
	]


func invalidate_water_reflection_cache(all_weathers: bool = true) -> void:
	if all_weathers:
		for i in range(_water_cube_sigs.size()):
			_water_cube_sigs[i] = ""
	else:
		var w: int = posmod(current_weather, 4)
		_water_cube_sigs[w] = ""


func force_rebake_current_reflections() -> void:
	if DisplayServer.get_name() == "headless" or _wbake_active:
		return
	var w: int = posmod(current_weather, 4)
	_refl_refresh_gen += 1
	_cleanup_runtime_water_bake()
	_pond_cubes[w] = null
	_jinde_cubes[w] = null
	_water_cube_sigs[w] = ""
	_refl_pending_water = true
	trigger_reflection_refresh()


func set_water_ssr_override_steps(steps: int) -> void:
	_water_ssr_override_steps = steps
	_apply_water_for_weather(current_weather)


func get_effective_water_ssr_steps() -> int:
	return _water_ssr_steps if _water_ssr_override_steps < 0 else _water_ssr_override_steps


func _restore_active_probe_slice() -> void:
	if _probe_active_slice_lo >= 0 and campus_loader != null:
		var probes: Array = campus_loader.reflection_probes
		for pi_old in range(_probe_active_slice_lo, mini(_probe_active_slice_hi, probes.size())):
			(probes[pi_old] as ReflectionProbe).update_mode = ReflectionProbe.UPDATE_ONCE
	_probe_active_slice_lo = -1
	_probe_active_slice_hi = -1


func trigger_reflection_refresh() -> void:
	_restore_active_probe_slice()
	if _env != null and _env.sky != null:
		_env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	_probe_refresh_stage = 1


func request_full_reflection_refresh(invalidate_all_water: bool = false) -> void:
	if DisplayServer.get_name() == "headless" or _wbake_active:
		return
	_refl_refresh_gen += 1
	_cleanup_runtime_water_bake()
	if invalidate_all_water:
		for i in range(_pond_cubes.size()):
			_pond_cubes[i] = null
			_jinde_cubes[i] = null
			_water_cube_sigs[i] = ""
		_refl_pending_water = true
	else:
		var w: int = posmod(current_weather, 4)
		var want_sig: String = _compute_water_cube_sig(w)
		var cache_hit: bool = (
			_pond_cubes[w] != null
			and _jinde_cubes[w] != null
			and _water_cube_sigs[w] == want_sig
		)
		if cache_hit:
			_refl_pending_water = false
			_apply_water_for_weather(w)
		else:
			_pond_cubes[w] = null
			_jinde_cubes[w] = null
			_water_cube_sigs[w] = ""
			_refl_pending_water = true
	trigger_reflection_refresh()


func is_reflection_sync_ready() -> bool:
	return _probe_refresh_stage == 0 and not _refl_pending_water and not _rt_wbake_active and not _wbake_active


func rebake_runtime_water(mode: int) -> void:
	var w: int = posmod(mode, 4)
	_refl_refresh_gen += 1
	_pond_cubes[w] = null
	_jinde_cubes[w] = null
	_water_cube_sigs[w] = ""
	_cleanup_runtime_water_bake()
	_start_runtime_water_bake(w)


func is_probe_refresh_idle() -> bool:
	return _probe_refresh_stage == 0


func apply_full_lighting_state(refresh_reflections: bool = false, invalidate_all_water: bool = false) -> void:
	var m: int = posmod(current_weather, 4)
	_apply_lighting_values(m, get_weather_lighting_effective(m))
	if refresh_reflections:
		request_full_reflection_refresh(invalidate_all_water)


func _apply_lighting_values(mode: int, lp: Dictionary) -> void:
	var m: int = posmod(mode, 4)
	if _lm_node != null:
		var target_lm: LightmapGIData = _lm_night_data if m == 3 else _lm_day_data
		if target_lm != null and _lm_node.light_data != target_lm:
			_lm_node.light_data = target_lm

	if sun_light != null:
		sun_light.light_energy = float(lp["sun_energy"])

	var exposure: float = float(lp["exposure"])
	var ambient_energy: float = float(lp["ambient_energy"])
	if _env != null:
		_env.tonemap_exposure = exposure
		_env.fog_density = float(lp["fog_density"])
		_env.fog_aerial_perspective = float(lp["fog_aerial"])
		_env.ambient_light_energy = ambient_energy
		_env.ssr_enabled = is_ssr_effective()
		_env.ssao_radius = 0.75
		_env.ssao_intensity = 1.05
		_env.ssao_detail = 0.60
		_env.ssao_power = 1.25
		_env.ssao_horizon = 0.06
	if _reflect_env != null:
		_reflect_env.tonemap_exposure = exposure
		_reflect_env.ambient_light_energy = ambient_energy

	if _cam_attrs != null:
		var ae_min: float = float(lp["ae_min"])
		var ae_max: float = maxf(ae_min + 1.0, float(lp["ae_max"]))
		_cam_attrs.auto_exposure_enabled = bool(lp["ae_enabled"])
		_cam_attrs.auto_exposure_scale = float(lp["ae_scale"])
		_cam_attrs.auto_exposure_min_sensitivity = ae_min
		_cam_attrs.auto_exposure_max_sensitivity = ae_max

	var lamp_scale: float = float(WEATHER_LAMP_SCALES[m])
	var out_mult: float = float(lp["outdoor_lamp_mult"])
	if lamp_scale > 0.001:
		for omni: OmniLight3D in _night_lamps:
			var base_e: float = float(omni.get_meta("base_energy", 2.0))
			omni.light_energy = base_e * lamp_scale * out_mult
	if _lamp_halo_mat != null:
		var rain_v: float = float(WEATHER_RAIN_LEVELS[m])
		var night_v: float = float(WEATHER_NIGHT_LEVELS[m])
		var night_d: float = clampf((night_v - 0.3) / 0.7, 0.0, 1.0)
		var halo_peak: float = float(get_rain_tuning_effective()["rain_halo_strength"])
		var halo_str: float = rain_v * lerpf(halo_peak * 0.14, halo_peak, night_d) * clampf(out_mult, 0.0, 1.5)
		_lamp_halo_mat.set_shader_parameter("u_halo_strength", halo_str)

	if campus_loader != null:
		var probe_mult: float = float(lp["outdoor_probe_mult"])
		for rp: ReflectionProbe in campus_loader.reflection_probes:
			if bool(rp.get_meta("is_outdoor", false)):
				var base_i: float = float(rp.get_meta("base_intensity", 1.0))
				rp.intensity = base_i * probe_mult

	_apply_water_for_weather(m, lp)


func apply_weather(mode: int) -> void:
	var prev_weather := current_weather
	current_weather = posmod(mode, 4)
	var night := 0.0
	var dusk := 0.0
	var rain := 0.0
	var sun_dir := Vector3(109.0, 186.0, 102.0).normalized()
	var sun_col := Color(1.0, 0.95, 0.88)
	var fog_col := Color(0.76, 0.86, 0.98)
	var cloud_cov := 0.28
	var cloud_dens := 1.15
	var lamp_scale: float = float(WEATHER_LAMP_SCALES[current_weather])

	match current_weather:
		0: # Sunny · 09:40
			sun_dir = Vector3(109.0, 186.0, 102.0).normalized()
			sun_col = Color(1.0, 0.96, 0.89)
			fog_col = Color(0.76, 0.86, 0.98)
			cloud_cov = 0.28
			cloud_dens = 1.15
		1: # Dusk · 17:42
			night = 0.14
			dusk = 1.0
			sun_dir = Vector3(-0.78, 0.21, 0.58).normalized()
			sun_col = Color(1.0, 0.62, 0.34)
			fog_col = Color(0.88, 0.58, 0.46)
			cloud_cov = 0.34
			cloud_dens = 1.20
		2: # Rain · 15:10
			night = 0.12
			rain = 0.92
			sun_dir = Vector3(0.32, 0.65, 0.45).normalized()
			sun_col = Color(0.76, 0.82, 0.90)
			fog_col = Color(0.32, 0.37, 0.43)
			cloud_cov = 0.82
			cloud_dens = 1.40
		3: # Night · 20:15
			night = 1.0
			rain = 0.88
			sun_dir = Vector3(-0.30, 0.62, -0.52).normalized()
			sun_col = Color(0.34, 0.44, 0.70)
			fog_col = Color(0.024, 0.032, 0.052)
			cloud_cov = 0.72
			cloud_dens = 1.25

	var night_dark: float = clampf((night - 0.3) / 0.7, 0.0, 1.0)

	_aim_sun_toward(sun_dir)
	if sun_light != null:
		sun_light.light_color = sun_col
		sun_light.shadow_opacity = lerpf(1.0, 0.94, rain)
		sun_light.light_specular = lerpf(1.0, 0.18, rain)
		var elev_t := clampf((sun_dir.y - 0.18) / 0.55, 0.0, 1.0)
		sun_light.shadow_bias = lerpf(0.105, 0.072, elev_t)
		sun_light.shadow_blur = lerpf(0.85, 2.50, rain)
	_apply_effective_directional_shadow()

	if _sky_mat != null:
		_sky_mat.set_shader_parameter("u_night", night)
		_sky_mat.set_shader_parameter("u_dusk", dusk)
		_sky_mat.set_shader_parameter("u_rain", rain)
		_sky_mat.set_shader_parameter("u_cloud_coverage", cloud_cov)
		_sky_mat.set_shader_parameter("u_cloud_density", cloud_dens)

	if _env != null:
		_env.fog_light_color = fog_col
		_env.ambient_light_sky_contribution = lerpf(0.92, 0.95, night_dark)
		_env.glow_intensity = lerpf(0.40, 0.26, night)
		_env.glow_bloom = lerpf(0.10, 0.05, night)
	if _reflect_env != null:
		_reflect_env.ambient_light_sky_contribution = lerpf(0.92, 0.95, night_dark)

	var is_raining := rain > 0.3 and not _wbake_active
	if is_raining:
		_ensure_roof_height_bake()
	if _rain_shelter != null:
		_rain_shelter.visible = is_raining
	if _rain_particles != null:
		_rain_particles.emitting = is_raining
		_rain_particles.visible = is_raining
	if _rain_far_particles != null:
		_rain_far_particles.emitting = is_raining and _rain_far_enabled
		_rain_far_particles.visible = is_raining and _rain_far_enabled
	if _rain_splash_particles != null:
		_rain_splash_particles.visible = is_raining and _rain_splash_enabled
	if _lamp_rain_halos != null:
		_lamp_rain_halos.visible = is_raining and _lamp_halos_enabled
	for rm in [_rain_mat, _rain_far_mat, _rain_splash_mat]:
		if rm != null:
			rm.set_shader_parameter("u_night", night)
			rm.set_shader_parameter("u_rain", rain)
	_apply_wetness_to_materials()
	_update_rain_lamps(true)

	var lamps_on := lamp_scale > 0.001
	for omni in _night_lamps:
		omni.visible = lamps_on
		if lamps_on:
			var base_r: float = float(omni.get_meta("base_range", 20.0))
			var is_b: bool = bool(omni.get_meta("is_bollard", false))
			omni.omni_range = base_r if is_b else base_r * lerpf(1.0, 0.78, night_dark)
			omni.omni_attenuation = lerpf(1.35, 1.90, night_dark) if is_b else lerpf(1.35, 2.05, night_dark)

	if campus_loader != null:
		for gm in campus_loader.glass_materials:
			gm.set_shader_parameter("u_night", night)
			gm.set_shader_parameter("u_dusk", dusk)
			gm.set_shader_parameter("u_rain", rain)
			gm.set_shader_parameter("u_rain_streaks", _rain_glass_streaks)
		for cm in campus_loader.curtain_materials:
			cm.set_shader_parameter("u_night", night)
			cm.set_shader_parameter("u_rain", rain)
			cm.set_shader_parameter("u_rain_streaks", _rain_glass_streaks)
		var tree_wind: float = 0.35 if current_weather == 0 else (0.55 if current_weather == 1 else (1.10 if current_weather == 2 else 1.25))
		_base_tree_wind = tree_wind
		var tree_rough: float = lerpf(1.0, 0.72, rain)
		var tree_bl: float = lerpf(1.0, 0.35, night) * lerpf(1.0, 0.55, rain)
		for fm in campus_loader.foliage_materials:
			fm.set_shader_parameter("u_wind", tree_wind)
			fm.set_shader_parameter("u_roughness_scale", tree_rough)
			fm.set_shader_parameter("u_backlight_gain", tree_bl)
		var boost := lerpf(1.18, 1.24, night)
		var out_scales: Array[float] = [0.24, 0.85, 0.72, 1.00]
		var corr_scales: Array[float] = [0.42, 0.88, 0.82, 1.00]
		var in_scales: Array[float] = [0.72, 0.95, 0.92, 1.00]
		var w_idx: int = posmod(current_weather, 4)
		for lm in campus_loader.light_materials:
			if lm is ShaderMaterial:
				var lsm: ShaderMaterial = lm as ShaderMaterial
				var lcat: String = str(lsm.get_meta("light_cat", "indoor"))
				var d_scale: float = out_scales[w_idx] if lcat == "outdoor" else (corr_scales[w_idx] if lcat == "corr" else in_scales[w_idx])
				lsm.set_shader_parameter("u_albedo_color", Color(boost, boost, boost, 1.0))
				lsm.set_shader_parameter("u_day_scale", d_scale)
				lsm.set_shader_parameter("u_night", night)
			elif lm is StandardMaterial3D:
				(lm as StandardMaterial3D).albedo_color = Color(boost, boost, boost, 1.0)
		var scr_gain := lerpf(1.0, 0.80, night)
		for sm in campus_loader.screen_materials:
			sm.albedo_color = Color(scr_gain, scr_gain, scr_gain, 1.0)
		for rp in campus_loader.reflection_probes:
			var base_i: float = float(rp.get_meta("base_intensity", 1.0))
			var is_out: bool = bool(rp.get_meta("is_outdoor", false))
			if not is_out:
				rp.intensity = base_i
		if not _probes_initialized or current_weather != prev_weather:
			_probes_initialized = true
			if not _wbake_active:
				apply_full_lighting_state(true, false)
				return
	apply_full_lighting_state(false, false)


func _update_rain_lamps(force: bool = false) -> void:
	if _rain_mat == null and _rain_far_mat == null and _rain_splash_mat == null:
		return
	var cam_pos: Vector3 = camera_node.global_position if camera_node != null else Vector3.ZERO
	if not force and cam_pos.distance_squared_to(_last_rain_lamp_pos) <= 9.0:
		return
	_last_rain_lamp_pos = cam_pos
	var lamp_cnt: int = mini(_rain_lamps.size(), _rain_lamp_limit)
	if lamp_cnt <= 0:
		var zero_arr: Array[Vector4] = []
		for _s in 12:
			zero_arr.append(Vector4(0.0, 0.0, 0.0, 1.0))
		for rm in [_rain_mat, _rain_far_mat, _rain_splash_mat]:
			if rm != null:
				rm.set_shader_parameter("u_lamp_pos", zero_arr)
				rm.set_shader_parameter("u_lamp_count", 0)
		return
	var picked_idx: Array[int] = []
	var picked_d2: Array[float] = []
	picked_idx.resize(lamp_cnt)
	picked_d2.resize(lamp_cnt)
	var picked: int = 0
	for i in _rain_lamps.size():
		var lp: Vector3 = _rain_lamps[i].position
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
			var omni_l: OmniLight3D = _rain_lamps[picked_idx[slot]]
			var lp2: Vector3 = omni_l.position
			lamp_arr.append(Vector4(lp2.x, lp2.y, lp2.z, omni_l.omni_range * 0.72))
		else:
			lamp_arr.append(Vector4(0.0, 0.0, 0.0, 1.0))
	for rm in [_rain_mat, _rain_far_mat, _rain_splash_mat]:
		if rm != null:
			rm.set_shader_parameter("u_lamp_pos", lamp_arr)
			rm.set_shader_parameter("u_lamp_count", picked)


func _apply_water_params(mat: ShaderMaterial, cube: Cubemap, mode: int, lp: Dictionary) -> void:
	if mat == null:
		return
	var m: int = posmod(mode, 4)
	var rain: float = float(WEATHER_RAIN_LEVELS[m])
	var night: float = float(WEATHER_NIGHT_LEVELS[m])
	var body_tint: Vector3 = WEATHER_WATER_TINTS[m]
	var body_light: float = float(lp.get("water_body_light", 0.58))
	var refl_gain: float = float(lp.get("water_refl_gain", 0.86))
	mat.set_shader_parameter("u_rain", rain)
	mat.set_shader_parameter("u_night", night)
	mat.set_shader_parameter("u_body_light", body_light)
	mat.set_shader_parameter("u_body_tint", body_tint)
	mat.set_shader_parameter("u_refl_gain", refl_gain)
	mat.set_shader_parameter("u_rain_ripple_layers", _rain_ripple_layers)
	mat.set_shader_parameter("u_ssr_steps", get_effective_water_ssr_steps())
	mat.set_shader_parameter("u_ssr_max_dist", _water_ssr_max_dist)
	mat.set_shader_parameter("u_has_cube", cube != null)
	if cube != null:
		mat.set_shader_parameter("u_env_cube", cube)


func _apply_water_for_weather(mode: int, lp: Dictionary = {}) -> void:
	if campus_loader == null:
		return
	var m: int = posmod(mode, 4)
	var eff: Dictionary = get_weather_lighting_effective(m) if lp.is_empty() else lp
	_apply_water_params(campus_loader.water_material, _pond_cubes[m], m, eff)
	_apply_water_params(campus_loader.jinde_water_material, _jinde_cubes[m], m, eff)


func set_cloud_steps(steps: int) -> void:
	var next_s: int = clampi(steps, 0, 16)
	var changed: bool = (next_s != _cloud_steps)
	_cloud_steps = next_s
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("u_cloud_steps", _cloud_steps)
	if changed:
		invalidate_water_reflection_cache(true)


func get_rain_quality() -> int:
	return _rain_quality


func set_rain_quality(level: int) -> void:
	_rain_quality = clampi(level, 0, 2)
	if _rain_shader_full == null:
		_rain_shader_full = load("res://shaders/rain_streak.gdshader") as Shader
	if _rain_shader_low == null:
		_rain_shader_low = load("res://shaders/rain_streak_low.gdshader") as Shader
	if _rain_quality == 0:
		if _rain_shelter != null:
			_rain_shelter.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_256
		if _rain_particles != null:
			_rain_particles.amount_ratio = 0.35
			if _rain_particles.fixed_fps != 30:
				_rain_particles.fixed_fps = 30
		if _rain_mat != null and _rain_mat.shader != _rain_shader_low:
			_rain_mat.shader = _rain_shader_low
		if _rain_far_mat != null and _rain_far_mat.shader != _rain_shader_low:
			_rain_far_mat.shader = _rain_shader_low
		if _rain_pm != null:
			_rain_pm.sub_emitter_mode = ParticleProcessMaterial.SUB_EMITTER_DISABLED
		_rain_far_enabled = false
		_rain_splash_enabled = false
		_lamp_halos_enabled = false
		_rain_lamp_limit = 0
		_rain_ripple_layers = 1
		_rain_glass_streaks = 0.0
	elif _rain_quality == 1:
		if _rain_shelter != null:
			_rain_shelter.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
		if _rain_particles != null:
			_rain_particles.amount_ratio = 0.65
			if _rain_particles.fixed_fps != 60:
				_rain_particles.fixed_fps = 60
		if _rain_mat != null and _rain_mat.shader != _rain_shader_full:
			_rain_mat.shader = _rain_shader_full
		if _rain_far_mat != null and _rain_far_mat.shader != _rain_shader_low:
			_rain_far_mat.shader = _rain_shader_low
		if _rain_pm != null:
			_rain_pm.sub_emitter_mode = ParticleProcessMaterial.SUB_EMITTER_AT_COLLISION
		_rain_far_enabled = true
		if _rain_far_particles != null:
			_rain_far_particles.amount_ratio = 0.55
		_rain_splash_enabled = true
		if _rain_splash_particles != null:
			_rain_splash_particles.amount_ratio = 0.50
		if _rain_splash_mat != null:
			_rain_splash_mat.set_shader_parameter("u_max_droplets", 3)
			_rain_splash_mat.set_shader_parameter("u_grad_check", false)
			_rain_splash_mat.set_shader_parameter("u_bg_aware", 0.0)
			_rain_splash_mat.set_shader_parameter("u_far_fade", Vector2(4.0, 8.0))
		_lamp_halos_enabled = true
		_rain_lamp_limit = 6
		_rain_ripple_layers = 2
		_rain_glass_streaks = 1.0
	else:
		if _rain_shelter != null:
			_rain_shelter.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_1024
		if _rain_particles != null:
			_rain_particles.amount_ratio = 1.0
			if _rain_particles.fixed_fps != 60:
				_rain_particles.fixed_fps = 60
		if _rain_mat != null and _rain_mat.shader != _rain_shader_full:
			_rain_mat.shader = _rain_shader_full
		if _rain_far_mat != null and _rain_far_mat.shader != _rain_shader_full:
			_rain_far_mat.shader = _rain_shader_full
		if _rain_pm != null:
			_rain_pm.sub_emitter_mode = ParticleProcessMaterial.SUB_EMITTER_AT_COLLISION
		_rain_far_enabled = true
		if _rain_far_particles != null:
			_rain_far_particles.amount_ratio = 1.0
		_rain_splash_enabled = true
		if _rain_splash_particles != null:
			_rain_splash_particles.amount_ratio = 1.0
		if _rain_splash_mat != null:
			_rain_splash_mat.set_shader_parameter("u_max_droplets", 5)
			_rain_splash_mat.set_shader_parameter("u_grad_check", true)
			_rain_splash_mat.set_shader_parameter("u_bg_aware", 1.0)
			_rain_splash_mat.set_shader_parameter("u_far_fade", Vector2(5.0, 11.0))
		_lamp_halos_enabled = true
		_rain_lamp_limit = 12
		_rain_ripple_layers = 4
		_rain_glass_streaks = 1.0
	var wm: int = posmod(current_weather, 4)
	var cur_night: float = float(WEATHER_NIGHT_LEVELS[wm])
	var cur_rain: float = float(WEATHER_RAIN_LEVELS[wm])
	if _rain_mat != null:
		_rain_mat.set_shader_parameter("u_min_ang_w", 0.00065)
		_rain_mat.set_shader_parameter("u_far_fade", Vector2(11.0, 17.0))
	if _rain_far_mat != null:
		_rain_far_mat.set_shader_parameter("u_min_ang_w", 0.00065)
		_rain_far_mat.set_shader_parameter("u_near_fade", Vector2(9.5, 14.0))
		_rain_far_mat.set_shader_parameter("u_far_fade", Vector2(20.0, 28.0))
	for rm in [_rain_mat, _rain_far_mat, _rain_splash_mat]:
		if rm != null:
			rm.set_shader_parameter("u_night", cur_night)
			rm.set_shader_parameter("u_rain", cur_rain)
	_apply_rain_tuning()
	_ensure_roof_height_bake()
	var is_raining: bool = (current_weather == 2 or current_weather == 3) and not _wbake_active
	if _rain_particles != null:
		_rain_particles.emitting = is_raining
		_rain_particles.visible = is_raining
	if _rain_far_particles != null:
		_rain_far_particles.emitting = is_raining and _rain_far_enabled
		_rain_far_particles.visible = is_raining and _rain_far_enabled
	if _rain_splash_particles != null:
		_rain_splash_particles.visible = is_raining and _rain_splash_enabled
	if _lamp_rain_halos != null:
		_lamp_rain_halos.visible = is_raining and _lamp_halos_enabled
	_update_rain_lamps(true)
	if campus_loader != null:
		if campus_loader.water_material != null:
			campus_loader.water_material.set_shader_parameter("u_rain_ripple_layers", _rain_ripple_layers)
		if campus_loader.jinde_water_material != null:
			campus_loader.jinde_water_material.set_shader_parameter("u_rain_ripple_layers", _rain_ripple_layers)
		for gm: ShaderMaterial in campus_loader.glass_materials:
			gm.set_shader_parameter("u_rain_streaks", _rain_glass_streaks)
		for cm: ShaderMaterial in campus_loader.curtain_materials:
			cm.set_shader_parameter("u_rain_streaks", _rain_glass_streaks)


func set_water_reflection_quality(level: int) -> void:
	_water_reflection_quality = clampi(level, 0, 2)
	var old_res: int = _water_bake_res
	var old_msaa: Viewport.MSAA = _water_bake_msaa
	var old_far: float = _water_bake_far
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

	var need_rebake: bool = (_water_bake_res != old_res) or (_water_bake_msaa != old_msaa) or (absf(_water_bake_far - old_far) > 0.5)
	if need_rebake:
		_cleanup_runtime_water_bake()
		for i in range(_pond_cubes.size()):
			_pond_cubes[i] = null
			_jinde_cubes[i] = null
			_water_cube_sigs[i] = ""
	_apply_water_for_weather(current_weather)
	if need_rebake and DisplayServer.get_name() != "headless" and not _wbake_active:
		_refl_pending_water = true
		if _probe_refresh_stage == 0:
			_refl_pending_water = false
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
		_rain_particles.visible = false
	if _rain_far_particles != null:
		_rain_far_particles.emitting = false
		_rain_far_particles.visible = false
	if _rain_splash_particles != null:
		_rain_splash_particles.visible = false
	if _lamp_rain_halos != null:
		_lamp_rain_halos.visible = false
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
		_wbake_env.fog_aerial_perspective = _env.fog_aerial_perspective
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
	_rt_wbake_gen = _refl_refresh_gen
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
		_rt_wbake_env.fog_aerial_perspective = _env.fog_aerial_perspective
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

	var w: int = _rt_wbake_weather
	var gen_ok: bool = (_rt_wbake_gen == _refl_refresh_gen and w == current_weather)
	if gen_ok:
		var cm_p := Cubemap.new()
		if cm_p.create_from_images(_rt_wbake_imgs_pond) == OK:
			_pond_cubes[w] = cm_p
		var cm_j := Cubemap.new()
		if cm_j.create_from_images(_rt_wbake_imgs_jinde) == OK:
			_jinde_cubes[w] = cm_j
		if _pond_cubes[w] != null and _jinde_cubes[w] != null:
			_water_cube_sigs[w] = _compute_water_cube_sig(w)
	var baked_res: int = _water_bake_res
	_cleanup_runtime_water_bake()
	if gen_ok:
		_apply_water_for_weather(w)
		print("[WeatherAtmosphere] Runtime-baked lossless HDR water cubemaps (%dx%d) for weather=%d (gi=%s)" % [baked_res, baked_res, w, get_gi_mode_label()])
	else:
		print("[WeatherAtmosphere] Discarded stale water cubemap bake for weather=%d (gen mismatch)" % w)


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
	if _roof_bake_vp != null:
		_roof_bake_vp.queue_free()
		_roof_bake_vp = null
	_roof_bake_active = false
	if _rain_splash_mat != null:
		_rain_splash_mat.set_shader_parameter("u_roof_height_tex", null)
		_rain_splash_mat.set_shader_parameter("u_has_roof_map", false)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("u_cloud_3d", null)
		_sky_mat.set_shader_parameter("u_weather_tex", null)
	if _lm_node != null and is_instance_valid(_lm_node):
		_lm_node.light_data = null
	_roof_height_tex = null
	_cloud_tex_3d = null
	_cloud_weather_tex = null
	_lm_day_data = null
	_lm_night_data = null
	for i in range(_pond_cubes.size()):
		_pond_cubes[i] = null
		_jinde_cubes[i] = null
		_water_cube_sigs[i] = ""
	if campus_loader != null and is_instance_valid(campus_loader):
		if campus_loader.water_material != null:
			campus_loader.water_material.set_shader_parameter("u_env_cube", null)
			campus_loader.water_material.set_shader_parameter("u_has_cube", false)
		if campus_loader.jinde_water_material != null:
			campus_loader.jinde_water_material.set_shader_parameter("u_env_cube", null)
			campus_loader.jinde_water_material.set_shader_parameter("u_has_cube", false)
		for tm: ShaderMaterial in campus_loader.tiled_pbr_materials:
			if tm != null:
				tm.set_shader_parameter("u_roof_height_tex", null)
				tm.set_shader_parameter("u_has_roof_map", false)


func weather_label() -> String:
	const LABELS := ["晴朗 · 09:40", "落日 · 17:42", "阵雨 · 15:10", "雨夜 · 20:15"]
	return LABELS[clampi(current_weather, 0, 3)]
