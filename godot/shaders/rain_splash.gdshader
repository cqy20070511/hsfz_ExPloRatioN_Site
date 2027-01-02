shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D u_screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float u_base_alpha = 0.32;
uniform float u_splash_lifetime = 0.125;
uniform float u_night = 0.0;
uniform float u_rain = 1.0;
uniform vec2 u_near_fade = vec2(0.35, 0.90);
uniform vec2 u_far_fade = vec2(5.0, 11.0);
uniform vec4 u_lamp_pos[12];
uniform int u_lamp_count = 0;
uniform sampler2D u_roof_height_tex : filter_nearest, repeat_disable;
uniform vec4 u_roof_bounds = vec4(-162.0, -212.0, 0.0026041667, 0.0026041667);
uniform vec2 u_roof_y_range = vec2(-8.0, 56.0);
uniform bool u_has_roof_map = false;
uniform int u_max_droplets = 5;
uniform bool u_grad_check = true;
uniform float u_bg_aware = 1.0;
uniform vec2 u_roof_texel = vec2(0.0009765625, 0.0);

varying vec2 v_local;
varying float v_dist;
varying float v_life_env;
varying float v_coverage;
varying float v_glint;
varying float v_lamp_lit;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	// 1. Raw impact origin, seed, and early droplet-budget cull BEFORE any texture fetches
	vec3 impact_origin = MODEL_MATRIX[3].xyz;
	float p_scale = max(length(MODEL_MATRIX[0].xyz), 0.1);
	float age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	float drop_idx = floor(UV2.x + 0.5);
	float max_drops = clamp(float(u_max_droplets), 1.0, 5.0);
	bool alive = (drop_idx < max_drops);

	vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
	float max_vis_r = u_far_fade.y + 0.2;
	float horiz_d2 = 0.0;
	if (alive) {
		// 2. Conservative horizontal distance pre-cull (3D dist >= horiz_dist always)
		vec2 d_xz = cam_pos.xz - impact_origin.xz;
		horiz_d2 = dot(d_xz, d_xz);
		if (horiz_d2 > max_vis_r * max_vis_r) {
			alive = false;
		}
	}

	float impact_seed = 0.0;
	float r_cnt = 0.0;
	float base_cnt = 2.0;
	if (alive) {
		impact_seed = hash21(impact_origin.xz * 7.13 + vec2(float(INSTANCE_ID) * 0.173, p_scale * 13.37));
		r_cnt = hash11(impact_seed * 91.7 + 1.3);
		base_cnt = min(5.0, floor(2.0 + r_cnt * 4.0));
		float horiz_dist = sqrt(horiz_d2);
		float pre_cnt = base_cnt;
		if (horiz_dist > u_far_fade.y * 0.55) {
			pre_cnt = min(base_cnt, 1.0 + step(0.55, r_cnt));
		} else if (horiz_dist > u_far_fade.y * 0.27) {
			pre_cnt = min(base_cnt, 3.0);
		}
		if (drop_idx >= min(pre_cnt, max_drops)) {
			alive = false;
		}
	}

	// 3. Ballistic parabola lifetime pre-cull before roof heightmap reads
	float drop_life = 0.1;
	float t = 0.0;
	float h = 0.0;
	if (alive) {
		float r_vy = hash21(vec2(impact_seed * 31.7 + drop_idx * 9.13, drop_idx * 5.1 + 8.3));
		float r_life = hash21(vec2(impact_seed * 53.3 + drop_idx * 17.1, drop_idx * 13.3 + 6.9));
		float v_y = mix(0.35, 0.60, r_vy);
		drop_life = mix(0.070, 0.125, r_life);
		t = age * u_splash_lifetime;
		h = v_y * t - 4.9 * t * t;
		if (t > drop_life || h <= 0.0) {
			alive = false;
		}
	}

	// 4. Snap surviving impact origin to exact roof/ground/water surface and reject steep discontinuities
	if (alive && u_has_roof_map) {
		vec2 r_uv = (impact_origin.xz - u_roof_bounds.xy) * u_roof_bounds.zw;
		if (r_uv.x > 0.002 && r_uv.x < 0.998 && r_uv.y > 0.002 && r_uv.y < 0.998) {
			float y_span = u_roof_y_range.y - u_roof_y_range.x;
			float h_c = u_roof_y_range.x + textureLod(u_roof_height_tex, r_uv, 0.0).r * y_span;
			if (u_grad_check) {
				vec2 step_uv = u_roof_texel;
				float h_px = u_roof_y_range.x + textureLod(u_roof_height_tex, r_uv + step_uv.xy, 0.0).r * y_span;
				float h_nx = u_roof_y_range.x + textureLod(u_roof_height_tex, r_uv - step_uv.xy, 0.0).r * y_span;
				float h_pz = u_roof_y_range.x + textureLod(u_roof_height_tex, r_uv + step_uv.yx, 0.0).r * y_span;
				float h_nz = u_roof_y_range.x + textureLod(u_roof_height_tex, r_uv - step_uv.yx, 0.0).r * y_span;
				float max_grad = max(max(abs(h_px - h_c), abs(h_nx - h_c)), max(abs(h_pz - h_c), abs(h_nz - h_c)));
				if (max_grad > 0.32 && abs(h_c - impact_origin.y) > 0.25) {
					alive = false;
				}
			}
			if (alive) {
				float surf_y = (dot(impact_origin.xz, impact_origin.xz) < 14.55 * 14.55 && h_c < -0.05) ? 0.088 : h_c;
				float pen = surf_y - impact_origin.y;
				if (pen > -0.04 && pen < 1.15) {
					impact_origin.y = surf_y + 0.002;
				} else if (pen >= 1.15) {
					alive = false;
				}
			}
		}
	}

	float lod_size = 1.0;
	if (alive) {
		float dist = max(length(cam_pos - impact_origin), 0.001);
		float active_cnt = base_cnt;
		if (dist > max_vis_r) {
			alive = false;
		} else if (dist > u_far_fade.y * 0.55) {
			active_cnt = min(base_cnt, 1.0 + step(0.55, r_cnt));
			lod_size = 0.80;
		} else if (dist > u_far_fade.y * 0.27) {
			active_cnt = min(base_cnt, 3.0);
			lod_size = 0.90;
		}
		if (drop_idx >= min(active_cnt, max_drops)) {
			alive = false;
		}
	}

	if (alive) {
		// 5. Remaining droplet kinematics & vertex-stage nearby lamp attenuation
		float r_ang = hash21(vec2(impact_seed * 17.3 + drop_idx * 3.17, drop_idx * 11.9 + 2.7));
		float r_vxz = hash21(vec2(impact_seed * 23.1 + drop_idx * 5.71, drop_idx * 7.3 + 4.1));
		float r_diam = hash21(vec2(impact_seed * 41.9 + drop_idx * 13.7, drop_idx * 3.7 + 11.2));
		float r_glint = hash21(vec2(impact_seed * 67.1 + drop_idx * 19.9, drop_idx * 17.7 + 15.4));

		float ang = r_ang * 6.2831853;
		vec3 horiz_dir = vec3(cos(ang), 0.0, sin(ang));
		float v_xz = mix(0.10, 0.25, r_vxz);
		float drop_diam = mix(0.0015, 0.0040, r_diam) * clamp(p_scale, 0.80, 1.25) * lod_size;

		vec3 drop_pos = impact_origin + horiz_dir * (v_xz * t) + vec3(0.0, max(h, 0.0), 0.0);
		float drop_dist = max(length(cam_pos - drop_pos), 0.001);

		float px_world = (2.0 * drop_dist) / max(abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y, 1.0);
		float d_render = max(drop_diam, px_world * 1.45);
		v_coverage = pow(clamp(drop_diam / max(d_render, 1e-6), 0.0, 1.0), 0.65);

		float u_age = clamp(t / max(drop_life, 0.001), 0.0, 1.0);
		v_life_env = smoothstep(0.0, 0.14, u_age) * (1.0 - smoothstep(0.45, 1.0, u_age)) * smoothstep(0.0, 0.002, h);

		float lamp_lit = 0.0;
		if (u_night > 0.01 && u_lamp_count > 0) {
			for (int i = 0; i < 12; i++) {
				if (i >= u_lamp_count) {
					break;
				}
				vec3 dv = drop_pos - u_lamp_pos[i].xyz;
				float lr = max(u_lamp_pos[i].w, 1.0);
				float d2 = dot(dv, dv);
				if (d2 < lr * lr) {
					float att = 1.0 - sqrt(d2) / lr;
					lamp_lit += att * att;
				}
			}
		}
		v_lamp_lit = clamp(lamp_lit, 0.0, 1.0);

		vec3 cam_right = normalize(INV_VIEW_MATRIX[0].xyz);
		vec3 cam_up = normalize(INV_VIEW_MATRIX[1].xyz);
		vec2 quad_local = UV * 2.0 - 1.0;
		vec3 world_v = drop_pos + (cam_right * quad_local.x + cam_up * quad_local.y) * (d_render * 0.5);

		v_local = quad_local;
		v_dist = drop_dist;
		v_glint = r_glint;

		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world_v, 1.0);
	} else {
		v_local = vec2(0.0);
		v_dist = max_vis_r;
		v_life_env = 0.0;
		v_coverage = 0.0;
		v_glint = 0.0;
		v_lamp_lit = 0.0;
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

void fragment() {
	// Translucent water bead: hollow-ish center, subtle rim refraction, rare specular glint
	float r = length(v_local);
	float bead = 1.0 - smoothstep(0.68, 1.0, r);
	float rim = smoothstep(0.28, 0.84, r) * bead;
	vec2 spec_d = v_local - vec2(-0.24, 0.28);
	float spec_dot = exp(-dot(spec_d, spec_d) * 18.0);
	float sparkle = smoothstep(0.76, 0.98, v_glint) * spec_dot * 0.75;
	float shape = clamp(bead * 0.18 + rim * 0.62 + spec_dot * 0.38 + sparkle, 0.0, 1.0) * bead;

	float near_f = smoothstep(u_near_fade.x, u_near_fade.y, v_dist);
	float far_f = 1.0 - smoothstep(u_far_fade.x, u_far_fade.y, v_dist);
	float lamp_lit = v_lamp_lit;

	vec3 bg_safe = vec3(0.0);
	float bg_boost = 0.0;
	if (u_bg_aware > 0.01) {
		vec3 bg = textureLod(u_screen_tex, SCREEN_UV, 2.0).rgb;
		bg_safe = bg / (1.0 + bg * 0.45);
		float bg_lum = dot(bg_safe, vec3(0.2126, 0.7152, 0.0722));
		bg_boost = smoothstep(0.05, 0.40, bg_lum) * u_bg_aware;
	}

	vec3 day_col = mix(vec3(0.72, 0.78, 0.85), bg_safe * 1.15 + vec3(0.18, 0.21, 0.24), 0.55 * u_bg_aware);
	vec3 night_ambient_col = vec3(0.16, 0.21, 0.28);
	vec3 lamp_col = vec3(1.0, 0.88, 0.66);
	vec3 night_col = mix(night_ambient_col, lamp_col, clamp(lamp_lit * 0.88, 0.0, 1.0));

	float night_vis = clamp(max(lamp_lit, bg_boost * 0.50), 0.0, 1.0);
	float night_alpha_scale = mix(1.0, mix(0.30, 0.85, night_vis), u_night);

	ALBEDO = mix(day_col, night_col, u_night);
	ALPHA = clamp(shape * v_life_env * v_coverage * near_f * far_f * u_base_alpha * u_rain * night_alpha_scale, 0.0, 0.62);
}
