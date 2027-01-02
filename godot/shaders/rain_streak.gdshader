shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D u_screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D u_depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 u_wind_vel = vec3(1.6, -11.5, 0.8);
uniform float u_drop_width = 0.0022;
uniform float u_drop_length = 0.20;
uniform float u_min_ang_w = 0.00065;
uniform float u_base_alpha = 0.42;
uniform float u_night = 0.0;
uniform float u_rain = 1.0;
uniform float u_bg_aware = 0.75;
uniform float u_coverage_exp = 0.40;
uniform float u_sky_suppress = 0.45;
uniform float u_night_min_alpha = 0.32;
uniform float u_gust_strength = 0.35;
uniform vec2 u_near_fade = vec2(1.00, 2.30);
uniform vec2 u_far_fade = vec2(11.0, 17.0);
uniform vec4 u_lamp_pos[12];
uniform int u_lamp_count = 0;

varying vec2 v_local;
varying float v_dist;
varying vec3 v_world_pos;
varying float v_alpha_mod;
varying float v_bokeh;
varying float v_seed;
varying float v_coverage;
varying float v_lamp_lit;

void vertex() {
	vec3 p_origin = MODEL_MATRIX[3].xyz;
	vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
	vec3 to_cam = cam_pos - p_origin;
	float dist2 = dot(to_cam, to_cam);
	float cull_r = u_far_fade.y + 0.45;
	if (dist2 > cull_r * cull_r || COLOR.a <= 0.002) {
		v_local = vec2(0.0);
		v_dist = cull_r;
		v_world_pos = p_origin;
		v_alpha_mod = 0.0;
		v_bokeh = 0.0;
		v_seed = 0.0;
		v_coverage = 0.0;
		v_lamp_lit = 0.0;
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		float dist = max(sqrt(dist2), 0.001);
		vec3 view_dir = to_cam / dist;

		// True per-particle velocity direction from ParticleProcessMaterial.particle_flag_align_y = true
		float y_len = length(MODEL_MATRIX[1].xyz);
		float p_scale = max(y_len, 0.1);
		vec3 v_dir = y_len > 0.001 ? (MODEL_MATRIX[1].xyz / y_len) : normalize(u_wind_vel);
		float p_seed = fract(sin(float(INSTANCE_ID) * 12.9898 + p_scale * 78.233) * 43758.5453);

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

		float lamp_lit = 0.0;
		if (u_night > 0.01 && u_lamp_count > 0) {
			for (int i = 0; i < 12; i++) {
				if (i >= u_lamp_count) {
					break;
				}
				vec3 dv = world_v - u_lamp_pos[i].xyz;
				float lr = max(u_lamp_pos[i].w, 1.0);
				float d2 = dot(dv, dv);
				if (d2 < lr * lr) {
					float att = 1.0 - sqrt(d2) / lr;
					lamp_lit += att * att;
				}
			}
		}
		v_lamp_lit = clamp(lamp_lit, 0.0, 1.35);

		vec4 view_v = VIEW_MATRIX * vec4(world_v, 1.0);
		POSITION = PROJECTION_MATRIX * view_v;
	}
}

void fragment() {
	// Clean doubly-tapered fine filament (no teardrop pinhead)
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
	float lamp_lit = v_lamp_lit;

	// Zero-offset Mip-2 background perception with scene-depth proximity gating
	vec3 bg_safe = vec3(0.0);
	float bg_lum = 0.0;
	float prox_w = 0.0;
	if (u_bg_aware > 0.01) {
		vec3 bg = textureLod(u_screen_tex, SCREEN_UV, 2.0).rgb;
		bg_safe = bg / (1.0 + bg * 0.45);
		bg_lum = dot(bg_safe, vec3(0.2126, 0.7152, 0.0722));
		float raw_d = textureLod(u_depth_tex, SCREEN_UV, 0.0).r;
		if (raw_d > 0.00002) {
			vec4 bg_vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
			float bg_dist = length(bg_vp.xyz / bg_vp.w);
			float gap = max(bg_dist - v_dist, 0.0);
			prox_w = 1.0 - smoothstep(2.5, 9.0, gap);
		}
	}

	// Daytime shading: suppress against bright overcast sky, show subtle silver sheen on dark trees/walls
	float sky_suppress = mix(1.0, 1.0 - smoothstep(0.32, 0.88, bg_lum) * u_sky_suppress, u_bg_aware);
	vec3 bg_day = mix(vec3(min(bg_lum, 0.50)), bg_safe, prox_w);
	vec3 day_col = mix(vec3(0.68, 0.74, 0.80), bg_day * 1.18 + vec3(0.18, 0.21, 0.25), u_bg_aware * 0.68);

	// Night shading: subdued in dark sky, warm near lamps & nearby bright windows
	vec3 night_ambient_col = vec3(0.16, 0.22, 0.34);
	float win_w = clamp(smoothstep(0.06, 0.38, bg_lum) * u_bg_aware * prox_w, 0.0, 1.0);
	vec3 win_col = bg_safe * (1.28 + 0.35 * glint);
	vec3 lamp_col = vec3(1.0, 0.87, 0.62) * (0.95 + 0.38 * glint);
	vec3 night_col = mix(mix(night_ambient_col, win_col, win_w * 0.80), lamp_col, clamp(lamp_lit * 0.88, 0.0, 0.94));

	float night_vis = clamp(max(lamp_lit * 0.98, win_w * 0.80), 0.0, 1.0);
	float night_alpha_scale = mix(sky_suppress, mix(u_night_min_alpha, 0.95, night_vis), u_night);

	ALBEDO = mix(day_col, night_col, u_night);
	ALPHA = clamp(shape * v_coverage * near_f * far_f * bokeh_alpha * gust_mod * v_alpha_mod * u_base_alpha * u_rain * night_alpha_scale, 0.0, 0.82);
}
