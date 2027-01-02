class_name SettingsManager
extends RefCounted

const CONFIG_PATH := "user://settings.cfg"

enum QualityPreset {
	LOW = 0,
	MEDIUM = 1,
	HIGH = 2,
	ULTRA = 3,
	CUSTOM = 4,
}

const PRESET_NAMES: Array[String] = [
	"低",
	"中",
	"高",
	"极高",
	"自定义",
]

const PRESET_CONFIGS: Array[Dictionary] = [
	# 0: LOW
	{
		"render_scale": 0.75,
		"aa_mode": 1,           # 仅 FXAA
		"shadow_quality": 0,    # 1024 / Hard
		"ssil": false,
		"ssao": false,
		"ssr_mode": 0,
		"bloom": false,
		"cloud_steps": 0,
		"interior_mapping": false,
		"anti_tile": false,
		"tree_lod": 3.0,
		"rain_quality": 0,
		"rain_wetness": 0,
		"water_reflection": 0,
		"mirror_quality": 0,
	},
	# 1: MEDIUM
	{
		"render_scale": 0.85,
		"aa_mode": 1,           # 仅 FXAA
		"shadow_quality": 1,    # 2048 / Soft Low
		"ssil": false,
		"ssao": true,
		"ssr_mode": 0,
		"bloom": true,
		"cloud_steps": 6,
		"interior_mapping": true,
		"anti_tile": false,
		"tree_lod": 1.5,
		"rain_quality": 1,
		"rain_wetness": 1,
		"water_reflection": 1,
		"mirror_quality": 1,
	},
	# 2: HIGH (default)
	{
		"render_scale": 1.0,
		"aa_mode": 1,           # 仅 FXAA
		"shadow_quality": 2,    # 2048 / 16-bit / 2-Split / Soft Med
		"ssil": false,
		"ssao": true,
		"ssr_mode": 0,
		"bloom": true,
		"cloud_steps": 8,
		"interior_mapping": true,
		"anti_tile": true,
		"tree_lod": 1.0,
		"rain_quality": 2,
		"rain_wetness": 2,
		"water_reflection": 1,
		"mirror_quality": 2,
	},
	# 3: ULTRA
	{
		"render_scale": 1.0,
		"aa_mode": 4,           # MSAA 4x + FXAA
		"shadow_quality": 3,    # 4096 / Soft High
		"ssil": true,
		"ssao": true,
		"ssr_mode": 1,          # 仅雨天
		"bloom": true,
		"cloud_steps": 16,
		"interior_mapping": true,
		"anti_tile": true,
		"tree_lod": 0.6,
		"rain_quality": 2,
		"rain_wetness": 3,
		"water_reflection": 2,
		"mirror_quality": 2,
	},
]

const RENDER_SCALE_OPTIONS: Array[float] = [0.75, 0.85, 1.0]
const CLOUD_STEP_OPTIONS: Array[int] = [0, 6, 8, 16]
const TREE_LOD_OPTIONS: Array[float] = [3.0, 1.5, 1.0, 0.6]

# Graphics state
var quality_preset: int = QualityPreset.HIGH
var render_scale: float = 1.0
var aa_mode: int = 1           # 0=关, 1=仅FXAA, 2=MSAA 2x, 3=MSAA 2x+FXAA, 4=MSAA 4x+FXAA
var shadow_quality: int = 2    # 0=1024/16b/Hard, 1=2048/16b/SoftLow, 2=2048/16b/SoftMed, 3=4096/32b/SoftHigh
var ssil: bool = false
var ssao: bool = true
var ssr_mode: int = 0          # 0=关闭, 1=仅雨天, 2=开启
var bloom: bool = true
var cloud_steps: int = 8
var interior_mapping: bool = true
var anti_tile: bool = true
var tree_lod: float = 1.0
var rain_quality: int = 2      # 0=低, 1=中, 2=高
var rain_wetness: int = 2      # 0=关闭, 1=基础湿润, 2=积水与涟漪, 3=完整积水
var water_reflection: int = 1  # 0=低, 1=中, 2=高
var mirror_quality: int = 2    # 0=关闭, 1=中, 2=高

# Display state
var fullscreen: bool = false
var frame_pacing: int = 0
var base_fov: float = 64.0

# Control state
var mouse_sens: float = 1.0
var invert_y: bool = false
var default_first_person: bool = true

# Campus & auxiliary state
var show_debug_overlay: bool = false


func is_cli_automated_mode() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for flag: String in ["--physics-test", "--batch", "--bake-gi", "--bake-water", "--douzero-test", "--generals-test"]:
		if args.has(flag):
			return true
	return false


func apply_preset(preset_id: int) -> void:
	if preset_id < 0 or preset_id >= PRESET_CONFIGS.size():
		return
	var cfg: Dictionary = PRESET_CONFIGS[preset_id]
	quality_preset = preset_id
	render_scale = float(cfg["render_scale"])
	aa_mode = int(cfg["aa_mode"])
	shadow_quality = int(cfg["shadow_quality"])
	ssil = bool(cfg["ssil"])
	ssao = bool(cfg["ssao"])
	ssr_mode = int(cfg["ssr_mode"])
	bloom = bool(cfg["bloom"])
	cloud_steps = int(cfg["cloud_steps"])
	interior_mapping = bool(cfg["interior_mapping"])
	anti_tile = bool(cfg["anti_tile"])
	tree_lod = float(cfg["tree_lod"])
	rain_quality = int(cfg["rain_quality"])
	rain_wetness = int(cfg["rain_wetness"])
	water_reflection = int(cfg["water_reflection"])
	mirror_quality = int(cfg["mirror_quality"])


func detect_matching_preset() -> int:
	for i in PRESET_CONFIGS.size():
		var cfg: Dictionary = PRESET_CONFIGS[i]
		if is_equal_approx(render_scale, float(cfg["render_scale"])) \
			and aa_mode == int(cfg["aa_mode"]) \
			and shadow_quality == int(cfg["shadow_quality"]) \
			and ssil == bool(cfg["ssil"]) \
			and ssao == bool(cfg["ssao"]) \
			and ssr_mode == int(cfg["ssr_mode"]) \
			and bloom == bool(cfg["bloom"]) \
			and cloud_steps == int(cfg["cloud_steps"]) \
			and interior_mapping == bool(cfg["interior_mapping"]) \
			and anti_tile == bool(cfg["anti_tile"]) \
			and is_equal_approx(tree_lod, float(cfg["tree_lod"])) \
			and rain_quality == int(cfg["rain_quality"]) \
			and rain_wetness == int(cfg["rain_wetness"]) \
			and water_reflection == int(cfg["water_reflection"]) \
			and mirror_quality == int(cfg["mirror_quality"]):
			return i
	return QualityPreset.CUSTOM


func reset_defaults() -> void:
	apply_preset(QualityPreset.HIGH)
	fullscreen = false
	frame_pacing = 0
	base_fov = 64.0
	mouse_sens = 1.0
	invert_y = false
	default_first_person = true
	show_debug_overlay = false


func load_from_disk() -> void:
	reset_defaults()
	if is_cli_automated_mode():
		return
	var cf := ConfigFile.new()
	if cf.load(CONFIG_PATH) != OK:
		return

	quality_preset = clampi(int(cf.get_value("graphics", "quality_preset", quality_preset)), 0, QualityPreset.CUSTOM)
	render_scale = clampf(float(cf.get_value("graphics", "render_scale", render_scale)), 0.5, 1.0)
	aa_mode = clampi(int(cf.get_value("graphics", "aa_mode", aa_mode)), 0, 4)
	shadow_quality = clampi(int(cf.get_value("graphics", "shadow_quality", shadow_quality)), 0, 3)
	ssil = bool(cf.get_value("graphics", "ssil", ssil))
	ssao = bool(cf.get_value("graphics", "ssao", ssao))
	ssr_mode = clampi(int(cf.get_value("graphics", "ssr_mode", ssr_mode)), 0, 2)
	bloom = bool(cf.get_value("graphics", "bloom", bloom))
	cloud_steps = clampi(int(cf.get_value("graphics", "cloud_steps", cloud_steps)), 0, 16)
	interior_mapping = bool(cf.get_value("graphics", "interior_mapping", interior_mapping))
	anti_tile = bool(cf.get_value("graphics", "anti_tile", anti_tile))
	tree_lod = clampf(float(cf.get_value("graphics", "tree_lod", tree_lod)), 0.25, 5.0)
	rain_quality = clampi(int(cf.get_value("graphics", "rain_quality", rain_quality)), 0, 2)
	var rw_raw: Variant = cf.get_value("graphics", "rain_wetness", rain_wetness)
	if typeof(rw_raw) == TYPE_BOOL:
		rain_wetness = 2 if bool(rw_raw) else 0
	else:
		rain_wetness = clampi(int(rw_raw), 0, 3)
	water_reflection = clampi(int(cf.get_value("graphics", "water_reflection", water_reflection)), 0, 2)
	mirror_quality = clampi(int(cf.get_value("graphics", "mirror_quality", mirror_quality)), 0, 2)
	quality_preset = detect_matching_preset()

	fullscreen = bool(cf.get_value("display", "fullscreen", fullscreen))
	frame_pacing = clampi(int(cf.get_value("display", "frame_pacing", frame_pacing)), 0, 4)
	base_fov = clampf(float(cf.get_value("display", "base_fov", base_fov)), 50.0, 75.0)

	mouse_sens = clampf(float(cf.get_value("controls", "mouse_sens", mouse_sens)), 0.3, 2.5)
	invert_y = bool(cf.get_value("controls", "invert_y", invert_y))
	default_first_person = bool(cf.get_value("controls", "default_first_person", default_first_person))

	show_debug_overlay = bool(cf.get_value("campus", "show_debug_overlay", show_debug_overlay))


func save_to_disk() -> void:
	if is_cli_automated_mode():
		return
	var cf := ConfigFile.new()
	cf.set_value("graphics", "quality_preset", quality_preset)
	cf.set_value("graphics", "render_scale", render_scale)
	cf.set_value("graphics", "aa_mode", aa_mode)
	cf.set_value("graphics", "shadow_quality", shadow_quality)
	cf.set_value("graphics", "ssil", ssil)
	cf.set_value("graphics", "ssao", ssao)
	cf.set_value("graphics", "ssr_mode", ssr_mode)
	cf.set_value("graphics", "bloom", bloom)
	cf.set_value("graphics", "cloud_steps", cloud_steps)
	cf.set_value("graphics", "interior_mapping", interior_mapping)
	cf.set_value("graphics", "anti_tile", anti_tile)
	cf.set_value("graphics", "tree_lod", tree_lod)
	cf.set_value("graphics", "rain_quality", rain_quality)
	cf.set_value("graphics", "rain_wetness", rain_wetness)
	cf.set_value("graphics", "water_reflection", water_reflection)
	cf.set_value("graphics", "mirror_quality", mirror_quality)

	cf.set_value("display", "fullscreen", fullscreen)
	cf.set_value("display", "frame_pacing", frame_pacing)
	cf.set_value("display", "base_fov", base_fov)

	cf.set_value("controls", "mouse_sens", mouse_sens)
	cf.set_value("controls", "invert_y", invert_y)
	cf.set_value("controls", "default_first_person", default_first_person)

	cf.set_value("campus", "show_debug_overlay", show_debug_overlay)
	cf.save(CONFIG_PATH)


func apply_to_scene(
	root_vp: Viewport,
	weather: WeatherAtmosphere,
	campus_loader: CampusLoader,
	planar_reflector: PlanarReflector,
	player: PlayerController,
	campus_ui: Node,
	apply_window_and_fp: bool = false
) -> void:
	var automated: bool = is_cli_automated_mode()
	var headless: bool = DisplayServer.get_name() == "headless"

	if root_vp != null:
		root_vp.scaling_3d_scale = render_scale
		root_vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if render_scale < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR
		match aa_mode:
			0:
				root_vp.msaa_3d = Viewport.MSAA_DISABLED
				root_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			1:
				root_vp.msaa_3d = Viewport.MSAA_DISABLED
				root_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			2:
				root_vp.msaa_3d = Viewport.MSAA_2X
				root_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			3:
				root_vp.msaa_3d = Viewport.MSAA_2X
				root_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			_:
				root_vp.msaa_3d = Viewport.MSAA_4X
				root_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		root_vp.mesh_lod_threshold = tree_lod

	if not headless:
		match shadow_quality:
			0:
				RenderingServer.directional_shadow_atlas_set_size(1024, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
			1:
				RenderingServer.directional_shadow_atlas_set_size(2048, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
			2:
				RenderingServer.directional_shadow_atlas_set_size(2048, true)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
			_:
				RenderingServer.directional_shadow_atlas_set_size(4096, false)
				RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
		var use_half_gi: bool = not (shadow_quality >= 3 and ssil)
		RenderingServer.gi_set_use_half_resolution(use_half_gi)

	if weather != null:
		weather.set_shadow_quality(shadow_quality)
		weather.set_ssil_enabled(ssil)
		weather.set_ssao_enabled(ssao)
		weather.set_ssr_mode(ssr_mode)
		weather.set_bloom_enabled(bloom)
		weather.set_cloud_steps(cloud_steps)
		weather.set_rain_quality(rain_quality)
		weather.set_wetness_quality(rain_wetness)
		weather.set_water_reflection_quality(water_reflection)

	if campus_loader != null:
		campus_loader.set_interior_mapping_enabled(interior_mapping)
		campus_loader.set_anti_tile_enabled(anti_tile)

	if planar_reflector != null:
		planar_reflector.set_mirror_quality(mirror_quality)

	if player != null:
		player.mouse_sens_scale = mouse_sens
		player.invert_y = invert_y
		player.set_base_fov(base_fov)
		player.set_frame_pacing_mode(frame_pacing)
		if apply_window_and_fp and not automated:
			player.set_fullscreen_enabled(fullscreen)
			player.set_first_person(default_first_person)

	if not automated and campus_ui != null and campus_ui.has_method("set_debug_visible"):
		campus_ui.call("set_debug_visible", show_debug_overlay)
