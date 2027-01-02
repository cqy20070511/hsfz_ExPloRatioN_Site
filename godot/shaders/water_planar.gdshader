shader_type spatial;
render_mode cull_disabled, unshaded;

uniform samplerCube u_env_cube : filter_linear_mipmap;
uniform bool u_has_cube = false;
uniform vec3 u_probe_pos = vec3(0.0, 2.65, 0.0);
uniform vec3 u_box_min = vec3(-26.5, -1.5, -36.5);
uniform vec3 u_box_max = vec3(26.5, 400.0, 31.0);

uniform sampler2D u_screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D u_depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

uniform float u_rain = 0.0;
uniform float u_night = 0.0;
uniform int u_rain_ripple_layers = 4;
uniform int u_ssr_steps = 16;
uniform float u_ssr_max_dist = 45.0;
uniform vec3 u_deep_color : source_color = vec3(0.042, 0.095, 0.068);
uniform vec3 u_shallow_color : source_color = vec3(0.115, 0.190, 0.132);
uniform float u_body_light = 0.58;
uniform vec3 u_body_tint = vec3(1.0, 1.0, 1.0);
uniform float u_refl_gain = 0.86;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.12);
	return fract(p.x * p.y);
}

// Analytical multi-octave swell + high-frequency capillary ripples (distance-faded against aliasing)
vec2 wave_grad(vec2 p, float t, float micro_fade) {
	vec2 g = vec2(0.0);
	float ph1 = dot(p, vec2(1.15, 0.72)) + t * 1.35;
	g += vec2(1.15, 0.72) * (cos(ph1) * 0.022);
	float ph2 = dot(p, vec2(-0.88, 1.48)) + t * 1.72;
	g += vec2(-0.88, 1.48) * (cos(ph2) * 0.016);
	float ph3 = dot(p, vec2(2.45, -1.92)) + t * 2.25;
	g += vec2(2.45, -1.92) * (cos(ph3) * 0.0095);
	float ph4 = dot(p, vec2(3.85, 3.15)) - t * 2.80;
	g += vec2(3.85, 3.15) * (cos(ph4) * 0.0055);

	if (micro_fade > 0.005) {
		vec2 m = vec2(0.0);
		float m1 = dot(p, vec2(5.6, 3.9)) + t * 3.45;
		m += vec2(5.6, 3.9) * (cos(m1) * 0.0026);
		float m2 = dot(p, vec2(-7.8, 6.4)) - t * 4.10;
		m += vec2(-7.8, 6.4) * (cos(m2) * 0.0019);
		float m3 = dot(p, vec2(12.3, -9.7)) + t * 5.20;
		m += vec2(12.3, -9.7) * (cos(m3) * 0.0011);
		float m4 = dot(p, vec2(-15.8, -13.1)) + t * 6.05;
		m += vec2(-15.8, -13.1) * (cos(m4) * 0.00075);
		g += m * micro_fade;
	}
	return g;
}

vec2 rain_ring_layer(vec2 wp, float t, float scale, vec2 offset, float seed_shift, mat2 rot) {
	vec2 q = rot * (wp + offset) * scale;
	vec2 cell = floor(q);
	vec2 f = fract(q) - 0.5;
	float rnd = hash21(cell + seed_shift);
	vec2 jitter = (vec2(hash21(cell + 17.3 + seed_shift), hash21(cell + 43.1 + seed_shift)) - 0.5) * 0.42;
	vec2 rel = f - jitter;
	float d = length(rel);
	float phase = fract(t * (0.85 + rnd * 0.45) + rnd);
	float front = phase * 0.48;
	float fade_in = smoothstep(0.0, 0.08, phase);
	float fade_out = (1.0 - phase) * (1.0 - phase);
	float ring = sin((d - front) * 58.0) * exp(-abs(d - front) * 21.0) * fade_in * fade_out;
	vec2 dir = d > 0.002 ? rel / d : vec2(0.0);
	return transpose(rot) * dir * ring;
}

float caustic_pattern(vec2 p, float t) {
	vec2 a = p * 1.45 + vec2(t * 0.34, -t * 0.27);
	vec2 b = p * 1.95 + vec2(-t * 0.29, t * 0.38);
	float c1 = sin(a.x + sin(a.y * 1.3 + t * 0.8)) * cos(a.y + cos(a.x * 1.15 - t * 0.7));
	float c2 = sin(b.x * 1.2 - cos(b.y * 1.4 - t * 0.9)) * cos(b.y * 1.1 + sin(b.x * 1.3 + t * 0.6));
	float web = 1.0 - abs(c1 + c2) * 0.55;
	return pow(clamp(web, 0.0, 1.0), 4.2);
}

vec3 box_project_open_sky(vec3 pos, vec3 dir, vec3 probe_pos, vec3 bmin, vec3 bmax) {
	vec3 safe_dir = vec3(
		abs(dir.x) > 1e-4 ? dir.x : (dir.x >= 0.0 ? 1e-4 : -1e-4),
		abs(dir.y) > 1e-4 ? dir.y : (dir.y >= 0.0 ? 1e-4 : -1e-4),
		abs(dir.z) > 1e-4 ? dir.z : (dir.z >= 0.0 ? 1e-4 : -1e-4)
	);
	vec3 t1 = (bmax - pos) / safe_dir;
	vec3 t2 = (bmin - pos) / safe_dir;
	vec3 tmax = max(t1, t2);
	float t = min(min(tmax.x, tmax.y), tmax.z);
	vec3 hit = pos + dir * max(t, 0.0);
	vec3 box_dir = normalize(hit - probe_pos);
	float sky_fade = smoothstep(23.5, 32.0, hit.y);
	return normalize(mix(box_dir, dir, sky_fade));
}

vec3 view_pos_from_depth(vec2 ndc_xy, float raw_d, mat4 inv_proj) {
	vec4 vp = inv_proj * vec4(ndc_xy, raw_d, 1.0);
	return vp.xyz / vp.w;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME;
	vec2 wp = v_world_pos.xz;
	float view_dist = length(VERTEX);
	float micro_fade = 1.0 - smoothstep(14.0, 42.0, view_dist);

	vec2 wg = wave_grad(wp, t, micro_fade);
	vec3 w_norm = normalize(vec3(-wg.x, 1.0, -wg.y));

	// 4-layer asynchronous raindrop concentric ripples with pixel-footprint anti-aliasing (sheltered beneath Zhuangyuan Bridge)
	float px_span = length(fwidth(wp));
	float rain_aa = 1.0 - smoothstep(0.035, 0.14, px_span);
	float rain_fade = (1.0 - smoothstep(12.0, 34.0, view_dist)) * rain_aa;
	float ripple_crest = 0.0;
	if (u_rain > 0.05 && rain_fade > 0.01) {
		float under_bridge = (1.0 - smoothstep(1.65, 2.05, abs(wp.x))) * (1.0 - smoothstep(10.8, 11.4, abs(wp.y)));
		float shelter = 1.0 - under_bridge;
		if (shelter > 0.01) {
			vec2 r_off = vec2(0.0);
			if (u_rain_ripple_layers >= 1) {
				r_off += rain_ring_layer(wp, t, 1.85, vec2(0.0, 0.0), 1.7, mat2(vec2(1.0, 0.0), vec2(0.0, 1.0))) * 0.17;
			}
			if (u_rain_ripple_layers >= 2) {
				r_off += rain_ring_layer(wp, t, 2.95, vec2(7.3, -4.1), 19.3, mat2(vec2(0.819, 0.574), vec2(-0.574, 0.819))) * 0.14;
			}
			if (u_rain_ripple_layers >= 3) {
				r_off += rain_ring_layer(wp, t, 4.35, vec2(-3.9, 11.2), 41.9, mat2(vec2(0.454, -0.891), vec2(0.891, 0.454))) * 0.11;
			}
			if (u_rain_ripple_layers >= 4) {
				r_off += rain_ring_layer(wp, t, 6.10, vec2(13.1, 6.7), 73.5, mat2(vec2(-0.259, 0.966), vec2(-0.966, -0.259))) * (0.08 * (1.0 - smoothstep(0.025, 0.09, px_span)));
			}
			float rip_amp = u_rain * rain_fade * shelter;
			ripple_crest = clamp(length(r_off) * rip_amp * 1.35, 0.0, 1.0);
			w_norm = normalize(w_norm + vec3(r_off.x, 0.0, r_off.y) * rip_amp * (1.0 + 0.24 * u_night));
		}
	}

	vec3 n_vs = normalize((VIEW_MATRIX * vec4(w_norm, 0.0)).xyz);
	NORMAL = n_vs;

	float ndv = clamp(dot(n_vs, VIEW), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);

	// 1. Center depth pre-probe -> shoreline-safe refraction + true world-space depth & ray length
	float center_raw_d = textureLod(u_depth_tex, SCREEN_UV, 0.0).r;
	float center_vert_depth = 0.8;
	vec3 center_under_vs = VERTEX + vec3(0.0, 0.0, -0.8);
	if (center_raw_d > 0.00002) {
		center_under_vs = view_pos_from_depth(SCREEN_UV * 2.0 - 1.0, center_raw_d, INV_PROJECTION_MATRIX);
		vec3 center_under_wp = (INV_VIEW_MATRIX * vec4(center_under_vs, 1.0)).xyz;
		center_vert_depth = max(0.0, v_world_pos.y - center_under_wp.y);
	}

	float shore_refr = smoothstep(0.0, 0.25, center_vert_depth);
	vec2 refr_uv = clamp(SCREEN_UV + w_norm.xz * 0.030 * shore_refr, vec2(0.002), vec2(0.998));
	float refr_raw_d = textureLod(u_depth_tex, refr_uv, 0.0).r;
	vec3 under_vs = center_under_vs;
	if (refr_raw_d > 0.00002) {
		vec3 candidate_vs = view_pos_from_depth(refr_uv * 2.0 - 1.0, refr_raw_d, INV_PROJECTION_MATRIX);
		if (candidate_vs.z > VERTEX.z + 0.02) {
			refr_uv = SCREEN_UV;
			under_vs = center_under_vs;
		} else {
			under_vs = candidate_vs;
		}
	} else {
		refr_uv = SCREEN_UV;
	}

	vec3 under_wp = (INV_VIEW_MATRIX * vec4(under_vs, 1.0)).xyz;
	float vert_depth = max(0.0, v_world_pos.y - under_wp.y);
	float ray_dist = clamp(length(under_vs) - view_dist, 0.0, 3.5);

	vec3 scene_under = textureLod(u_screen_tex, refr_uv, 0.0).rgb;

	// Animated sunlight caustics across the pond bed, submerged walls & koi (attenuated under bridge)
	float sun_vis = (1.0 - u_night) * (1.0 - u_rain * 0.85);
	if (sun_vis > 0.02 && view_dist < 36.0 && vert_depth > 0.02 && vert_depth < 2.5) {
		float bridge_shadow = abs(under_wp.z) < 11.2 ? smoothstep(1.6, 2.6, abs(under_wp.x)) : 1.0;
		float c_mask = sun_vis * bridge_shadow * smoothstep(0.02, 0.18, vert_depth) * exp(-vert_depth * 0.85);
		float caus = caustic_pattern(under_wp.xz, t);
		scene_under *= (1.0 + caus * c_mask * 1.15);
		scene_under += vec3(0.18, 0.24, 0.20) * caus * c_mask * 0.22;
	}

	// Beer-Lambert spectral absorption for submerged scene; scalar scatter depth for water body
	// (avoids 1.0 - transmit boosting red/blue over green and turning pond water milky cyan)
	vec3 transmit = exp(-ray_dist * vec3(1.18, 0.62, 0.96));
	float body_scatter = 1.0 - exp(-ray_dist * 0.95);
	vec3 body_col = mix(u_shallow_color, u_deep_color, 1.0 - exp(-vert_depth * 1.15));
	body_col *= u_body_tint * u_body_light;
	vec3 underwater_col = scene_under * transmit + body_col * body_scatter;

	// 2. Offline-baked 4-weather 512x512 HDR Box-Projected Cubemap
	vec3 cam_world = INV_VIEW_MATRIX[3].xyz;
	vec3 world_inc = normalize(v_world_pos - cam_world);
	vec3 world_refl = reflect(world_inc, w_norm);
	if (world_refl.y < 0.01) {
		world_refl = normalize(vec3(world_refl.x, max(world_refl.y, 0.01), world_refl.z));
	}
	vec3 cube_col = mix(vec3(0.22, 0.27, 0.30), vec3(0.020, 0.026, 0.042), u_night);
	if (u_has_cube) {
		vec3 corr_dir = box_project_open_sky(v_world_pos, world_refl, u_probe_pos, u_box_min, u_box_max);
		float rough_mip = mix(0.10, 0.52, u_rain * 0.65);
		cube_col = textureLod(u_env_cube, corr_dir, rough_mip).rgb;
	}

	// 3. Distance-adaptive Water-Only Mini-SSR (reach-preserving step scaling + 3-step binary refine)
	float view_z_dist = -VERTEX.z;
	float ssr_dist_fade = 1.0 - smoothstep(u_ssr_max_dist * 0.65, u_ssr_max_dist, view_z_dist);
	vec3 refl_col = cube_col;
	if (u_ssr_steps > 0 && ssr_dist_fade > 0.005) {
		vec3 p0 = VERTEX;
		vec3 r_vs = reflect(normalize(p0), n_vs);
		if (r_vs.z < 0.42) {
			float jitter = hash21(FRAGCOORD.xy);
			float min_far_steps = min(float(u_ssr_steps), 6.0);
			float f_steps = mix(float(u_ssr_steps), min_far_steps, smoothstep(8.0, 34.0, view_z_dist));
			int eff_steps = clamp(int(f_steps + jitter), 4, u_ssr_steps);
			float reach_base = max(pow(1.26, float(u_ssr_steps)) - 1.0, 0.26);
			float reach_eff = max(pow(1.26, f_steps) - 1.0, 0.26);
			float dt = 0.14 * (reach_base / reach_eff) * (0.91 + 0.18 * jitter);
			float t_prev = 0.05;
			float t_curr = t_prev + dt;
			for (int i = 0; i < 16; i++) {
				if (i >= eff_steps) {
					break;
				}
				vec3 p_curr = p0 + r_vs * t_curr;
				if (p_curr.z >= -0.14) {
					break;
				}
				vec4 clip = PROJECTION_MATRIX * vec4(p_curr, 1.0);
				vec3 ndc = clip.xyz / clip.w;
				vec2 uv = ndc.xy * 0.5 + 0.5;
				if (uv.x < 0.003 || uv.x > 0.997 || uv.y < 0.003 || uv.y > 0.997) {
					break;
				}
				float raw_d = textureLod(u_depth_tex, uv, 0.0).r;
				if (raw_d > 0.00002) {
					float scene_z = view_pos_from_depth(ndc.xy, raw_d, INV_PROJECTION_MATRIX).z;
					float diff = scene_z - p_curr.z;
					float max_thick = max(0.72, (t_curr - t_prev) * 1.75);
					if (diff > 0.0 && diff < max_thick) {
						float ta = t_prev;
						float tb = t_curr;
						vec2 uv_hit = uv;
						float hit_diff = diff;
						for (int b = 0; b < 3; b++) {
							float tm = 0.5 * (ta + tb);
							vec3 pm = p0 + r_vs * tm;
							vec4 cm = PROJECTION_MATRIX * vec4(pm, 1.0);
							vec3 nm = cm.xyz / cm.w;
							vec2 uvm = nm.xy * 0.5 + 0.5;
							float dm = textureLod(u_depth_tex, uvm, 0.0).r;
							if (dm > 0.00002) {
								float sz = view_pos_from_depth(nm.xy, dm, INV_PROJECTION_MATRIX).z;
								if (sz - pm.z > 0.0) {
									tb = tm;
									uv_hit = uvm;
									hit_diff = sz - pm.z;
								} else {
									ta = tm;
								}
							} else {
								ta = tm;
							}
						}
						if (hit_diff >= -0.05 && hit_diff < max_thick) {
							vec2 edge = smoothstep(vec2(0.003), vec2(0.095), uv_hit) * (1.0 - smoothstep(vec2(0.905), vec2(0.997), uv_hit));
							float ssr_w = clamp(edge.x * edge.y * ssr_dist_fade, 0.0, 1.0);
							vec3 ssr_col = textureLod(u_screen_tex, uv_hit, 0.0).rgb;
							refl_col = mix(cube_col, ssr_col, ssr_w);
						}
						break;
					}
				}
				t_prev = t_curr;
				dt *= 1.26;
				t_curr += dt;
			}
		}
	}

	float ring_fresnel = ripple_crest * (0.075 + 0.055 * u_night);
	float refl_w = clamp(fresnel + ring_fresnel, 0.02, 0.96);
	float refl_luma = dot(refl_col, vec3(0.2126, 0.7152, 0.0722));
	vec3 refl_tuned = mix(refl_col, vec3(refl_luma), 0.14) * vec3(1.0, 0.99, 0.91);
	ALBEDO = mix(underwater_col, refl_tuned * u_refl_gain, refl_w);
}
