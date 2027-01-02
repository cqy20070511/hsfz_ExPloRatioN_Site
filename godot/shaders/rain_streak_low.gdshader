shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

// Lightweight Low/Far rain shader: intentionally omits hint_screen_texture,
// hint_depth_texture, and streetlamp loops so Forward+ skips full-screen copy passes.
uniform vec3 u_wind_vel = vec3(1.6, -11.5, 0.8);
uniform float u_drop_width = 0.0022;
uniform float u_drop_length = 0.20;
uniform float u_min_ang_w = 0.00065;
uniform float u_base_alpha = 0.42;
uniform float u_night = 0.0;
uniform float u_rain = 1.0;
uniform float u_coverage_exp = 0.40;
uniform float u_night_min_alpha = 0.32;
uniform float u_gust_strength = 0.35;
uniform vec2 u_near_fade = vec2(1.00, 2.30);
uniform vec2 u_far_fade = vec2(11.0, 17.0);

varying vec2 v_local;
varying float v_dist;
varying vec3 v_world_pos;
varying float v_alpha_mod;
varying float v_bokeh;
varying float v_seed;
varying float v_coverage;

void vertex() {
	vec3 p_origin = MODEL_MATRIX[3].xyz;
	// True per-particle velocity direction from ParticleProcessMaterial.particle_flag_align_y = true
	float y_len = length(MODEL_MATRIX[1].xyz);
	float p_scale = max(y_len, 0.1);
	vec3 v_dir = y_len > 0.001 ? (MODEL_MATRIX[1].xyz / y_len) : normalize(u_wind_vel);
	float p_seed = fract(sin(float(INSTANCE_ID) * 12.9898 + p_scale * 78.233) * 43758.5453);

	vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
	vec3 to_cam = cam_pos - p_origin;
	float dist = max(length(to_cam), 0.001);
	vec3 view_dir = to_cam / dist;

	vec3 cross_v = cross(v_dir, view_dir);
	float side_len = length(cross_v);
	vec3 fallback_side = normalize(abs(view_dir.x) < 0.9
		? cross(v_dir, vec3(1.0, 0.0, 0.0))
		: cross(v_dir, vec3(0.0, 0.0, 1.0)));
	vec3 side_dir = side_len > 0.001 ? cross_v / side_len : fallback_side;

	float bokeh = 1.0 - smoothstep(u_near_fade.x, u_near_fade.y, dist);
	float len_proj = mix(0.22, 1.0, clamp(side_len * 1.4, 0.0, 1.0));

	// Resolution-independent energy-conserving sub-pixel anti-aliasing.
	// Use abs() because Vulkan NDC Y-flip makes PROJECTION_MATRIX[1][1] negative!
	float px_world = (2.0 * dist) / max(abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y, 1.0);
	float w_phys = u_drop_width * p_scale;
	float w_min = max(dist * u_min_ang_w, px_world * 1.45);
	float w_render = max(w_phys, w_min) * mix(1.0, 1.25, bokeh);
	v_coverage = pow(clamp(w_phys / max(w_render, 1e-6), 0.0, 1.0), clamp(u_coverage_exp, 0.0, 1.2));

	float half_w = w_render * 0.5;
	float half_l = u_drop_length * p_scale * 0.5 * len_proj;

	v_local = VERTEX.xy * 2.0;
	vec3 world_v = p_origin + side_dir * (v_local.x * half_w) + v_dir * (v_local.y * half_l);
	v_world_pos = world_v;
	v_dist = dist;
	v_alpha_mod = COLOR.a;
	v_bokeh = bokeh;
	v_seed = p_seed;

	vec4 view_v = VIEW_MATRIX * vec4(world_v, 1.0);
	POSITION = PROJECTION_MATRIX * view_v;
}

void fragment() {
	// Clean doubly-tapered fine filament
	float t = clamp(v_local.y * 0.5 + 0.5, 0.0, 1.0);
	float x_prof = exp(-v_local.x * v_local.x * mix(4.2, 2.2, v_bokeh));
	float y_prof = smoothstep(0.0, 0.28, t) * (1.0 - smoothstep(0.72, 1.0, t));
	float glint = 0.78 + 0.22 * pow(0.5 + 0.5 * sin(t * 10.0 + v_seed * 6.283185 + TIME * 14.0), 2.0);
	float shape = x_prof * y_prof * glint;

	float near_f = smoothstep(u_near_fade.x, u_near_fade.y, v_dist);
	float bokeh_alpha = mix(1.0, 0.52, v_bokeh);
	float far_f = 1.0 - smoothstep(u_far_fade.x, u_far_fade.y, v_dist);

	// Traveling world-space gust density wave along wind XZ direction
	vec2 wind_xz = u_wind_vel.xz;
	float w_len = length(wind_xz);
	vec2 w_dir = w_len > 0.001 ? wind_xz / w_len : vec2(0.8944, 0.4472);
	float wave_coord = dot(v_world_pos.xz, w_dir) * 0.14 - TIME * (0.95 + u_gust_strength * 0.65);
	float wave_cross = dot(v_world_pos.xz, vec2(-w_dir.y, w_dir.x)) * 0.09 + TIME * 0.18;
	float gust_raw = 0.5 + 0.32 * sin(wave_coord) + 0.18 * sin(wave_coord * 2.13 + wave_cross);
	float gust_mod = mix(0.78, 1.22, clamp(gust_raw * (0.65 + 0.55 * u_gust_strength), 0.0, 1.0));

	vec3 day_col = vec3(0.68, 0.74, 0.80);
	vec3 night_col = vec3(0.24, 0.31, 0.44);
	float night_alpha_scale = mix(0.82, max(u_night_min_alpha, 0.38), u_night);

	ALBEDO = mix(day_col, night_col, u_night);
	ALPHA = clamp(shape * v_coverage * near_f * far_f * bokeh_alpha * gust_mod * v_alpha_mod * u_base_alpha * u_rain * night_alpha_scale, 0.0, 0.76);
}
