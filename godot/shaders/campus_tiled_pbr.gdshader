shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D u_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D u_normal_tex : hint_roughness_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D u_orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 u_albedo_color : source_color = vec4(1.0);
uniform vec2 u_grid_freq = vec2(0.0, 0.0);
uniform float u_roughness = 0.85;
uniform float u_metallic = 0.0;
uniform float u_normal_scale = 0.60;
uniform bool u_has_normal = false;
uniform bool u_anti_tile = false;
uniform bool u_use_vcol = true;

uniform float u_rain_wet = 0.0;
uniform vec4 u_wet_profile = vec4(1.0, 1.0, 1.0, 0.35);
uniform float u_wet_darken = 0.24;
uniform float u_wet_roughness = 0.20;
uniform float u_wet_puddle = 0.55;
uniform float u_wet_ripple = 0.50;
uniform int u_wet_ripple_layers = 2;
uniform float u_wet_ripple_dist = 18.0;
uniform sampler2D u_roof_height_tex : filter_linear, repeat_disable;
uniform vec4 u_roof_bounds = vec4(-162.0, -212.0, 0.0026041667, 0.0026041667);
uniform vec2 u_roof_y_range = vec2(-8.0, 56.0);
uniform bool u_has_roof_map = false;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

vec2 puddle_ripple_grad(vec2 wp, float t, float scale, vec2 seed_off) {
	vec2 p = wp * scale + seed_off;
	vec2 cell = floor(p);
	vec2 local = fract(p) - 0.5;
	float h0 = hash21(cell + seed_off * 1.7);
	float freq = 1.85 + 1.15 * h0;
	float raw_t = t * freq + h0 * 7.31;
	float cycle = floor(raw_t);
	float phase = fract(raw_t);
	vec2 c_seed = cell + vec2(cycle * 13.7, cycle * 29.3) + seed_off;
	float h1 = hash21(c_seed);
	float h2 = hash21(c_seed + vec2(31.7, 17.3));
	float amp = mix(0.55, 1.0, hash21(c_seed + vec2(7.1, 41.9)));
	vec2 center = (vec2(h1, h2) - 0.5) * 0.46;
	float life = smoothstep(0.0, 0.08, phase) * (1.0 - smoothstep(0.42, 1.0, phase));
	vec2 d = local - center;
	float r = length(d);
	float ring_r = phase * 0.46;
	float dist_ring = r - ring_r;
	float env = exp(-dist_ring * dist_ring * 240.0) * smoothstep(0.01, 0.06, r) * life * amp;
	float wave = cos(dist_ring * 52.0);
	vec2 dir = r > 0.001 ? (d / r) : vec2(0.0);
	return dir * (wave * env);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv_dx = dFdx(UV);
	vec2 uv_dy = dFdy(UV);
	float uv_footprint = max(length(uv_dx), length(uv_dy));

	float at_w = 0.0;
	vec2 at_uv = UV;
	const mat2 AT_ROT = mat2(vec2(0.7986, 0.6018), vec2(-0.6018, 0.7986));
	if (u_anti_tile) {
		float at_mask = value_noise(v_world_pos.xz * 0.045 + v_world_pos.xy * 0.025);
		at_w = smoothstep(0.30, 0.72, at_mask) * 0.50;
		at_uv = (AT_ROT * UV) * 0.41 + vec2(0.37, 0.61);
	}

	vec3 tex_col;
	float nyquist_norm_fade = 1.0 - smoothstep(0.08, 0.28, uv_footprint);

	if (u_grid_freq.x > 0.5) {
		float freq_u = length(vec2(uv_dx.x, uv_dy.x)) * u_grid_freq.x;
		float freq_v = length(vec2(uv_dx.y, uv_dy.y)) * max(u_grid_freq.y, 0.5);
		float freq_px = max(freq_u, freq_v);

		float macro_fade = 1.0 - smoothstep(0.34, 0.86, freq_px);
		nyquist_norm_fade = 1.0 - smoothstep(0.18, 0.46, freq_px);
		if (macro_fade <= 0.002) {
			tex_col = textureLod(u_albedo_tex, UV, 6.5).rgb;
		} else {
			// Per-axis anisotropic footprint widening: integrates out over-Nyquist grout
			// along the foreshortened ground axis while keeping the orthogonal axis crisp.
			vec2 axis_boost = vec2(
				1.0 + 1.35 * smoothstep(0.18, 0.52, freq_u),
				1.0 + 1.35 * smoothstep(0.18, 0.52, freq_v)
			);
			vec3 grad_col = textureGrad(u_albedo_tex, UV, uv_dx * axis_boost, uv_dy * axis_boost).rgb;
			if (macro_fade >= 0.998) {
				tex_col = grad_col;
			} else {
				vec3 mean_col = textureLod(u_albedo_tex, UV, 6.5).rgb;
				tex_col = mix(mean_col, grad_col, macro_fade);
			}
		}
	} else {
		tex_col = textureGrad(u_albedo_tex, UV, uv_dx, uv_dy).rgb;
		if (u_anti_tile && at_w > 0.001) {
			vec2 alt_dx = (AT_ROT * uv_dx) * 0.41;
			vec2 alt_dy = (AT_ROT * uv_dy) * 0.41;
			vec3 tex_alt = textureGrad(u_albedo_tex, at_uv, alt_dx, alt_dy).rgb;
			tex_col = mix(tex_col, tex_alt, at_w);
		}
	}

	vec3 base = u_albedo_color.rgb * tex_col * (u_use_vcol ? COLOR.rgb : vec3(1.0));
	METALLIC = u_metallic;

	float view_dist = length(VERTEX);
	float dist_fade = 1.0 - smoothstep(10.0, 38.0, view_dist);
	float n_fade = nyquist_norm_fade * dist_fade;
	float rough = u_roughness;

	if (u_has_normal) {
		if (n_fade > 0.002) {
			float orm_r = textureGrad(u_orm_tex, UV, uv_dx, uv_dy).g;
			vec3 n_map = textureGrad(u_normal_tex, UV, uv_dx, uv_dy).rgb;
			if (u_anti_tile && at_w > 0.001 && view_dist < 18.0) {
				vec2 alt_dx = (AT_ROT * uv_dx) * 0.41;
				vec2 alt_dy = (AT_ROT * uv_dy) * 0.41;
				orm_r = mix(orm_r, textureGrad(u_orm_tex, at_uv, alt_dx, alt_dy).g, at_w);
				vec3 n_alt = textureGrad(u_normal_tex, at_uv, alt_dx, alt_dy).rgb;
				vec2 s_base = n_map.xy * 2.0 - 1.0;
				vec2 s_alt = transpose(AT_ROT) * (n_alt.xy * 2.0 - 1.0);
				vec2 s_mix = mix(s_base, s_alt, at_w);
				n_map = vec3(s_mix * 0.5 + 0.5, mix(n_map.z, n_alt.z, at_w));
			}
			rough = clamp(u_roughness * orm_r, 0.06, 0.98);
			NORMAL_MAP = n_map;
			NORMAL_MAP_DEPTH = u_normal_scale * n_fade;
			rough = clamp(sqrt(rough * rough + (1.0 - n_fade) * 0.085), 0.08, 0.98);
		} else {
			rough = clamp(sqrt(u_roughness * u_roughness + 0.085), 0.08, 0.98);
		}
	} else if (u_roughness < 0.60) {
		float w1 = value_noise(v_world_pos.xz * 0.70 + v_world_pos.xy * 0.35);
		float w2 = value_noise(v_world_pos.xz * 2.40 + vec2(17.3, 9.1));
		float wear = (w1 * 0.65 + w2 * 0.35 - 0.5) * 0.12;
		rough = clamp(u_roughness + wear * dist_fade, 0.16, 0.92);
	}

	if (u_rain_wet > 0.005 && (u_wet_profile.x > 0.001 || u_wet_profile.y > 0.001)) {
		vec3 wn = normalize(v_world_normal);
		float up_fac = smoothstep(0.45, 0.85, wn.y);
		float wall_fac = smoothstep(0.55, 0.15, abs(wn.y));
		float wall_wet_fac = wall_fac * u_wet_profile.w;
		if (max(up_fac, wall_wet_fac) > 0.002) {
			float exposed = 1.0;
			if (u_has_roof_map) {
				vec2 n_xz = wn.xz;
				float n_xz_len = length(n_xz);
				vec2 sample_xz = v_world_pos.xz + (n_xz_len > 0.01 ? (n_xz / n_xz_len) : vec2(0.0)) * (0.55 * wall_fac);
				vec2 r_uv = (sample_xz - u_roof_bounds.xy) * u_roof_bounds.zw;
				if (r_uv.x > 0.002 && r_uv.x < 0.998 && r_uv.y > 0.002 && r_uv.y < 0.998) {
					float roof_y = mix(u_roof_y_range.x, u_roof_y_range.y, textureLod(u_roof_height_tex, r_uv, 0.0).r);
					exposed = smoothstep(roof_y - 0.55, roof_y - 0.18, v_world_pos.y);
				}
			}

			if (exposed > 0.002) {
				float macro_n = value_noise(v_world_pos.xz * 0.08 + vec2(4.1, 7.3));
				float mid_n = value_noise(v_world_pos.xz * 0.32 + vec2(19.7, 3.5));
				float patch_w = mix(0.62, 1.0, smoothstep(0.22, 0.78, macro_n * 0.72 + mid_n * 0.28));
				float wet_base = clamp(u_rain_wet * exposed * patch_w, 0.0, 1.0);
				float ground_wet = wet_base * up_fac;
				float wall_wet = wet_base * wall_wet_fac;
				float total_wet = max(ground_wet, wall_wet);

				if (total_wet > 0.002) {
					// Porous darkening and slight chroma richness on soaked stone/paving/walls
					float dark_amt = clamp(total_wet * u_wet_darken * u_wet_profile.x, 0.0, 0.65);
					float lum = dot(base, vec3(0.2126, 0.7152, 0.0722));
					vec3 rich = mix(vec3(lum), base, 1.0 + 0.18 * total_wet);
					base = max(rich * (1.0 - dark_amt), vec3(0.0));

					// Puddles strictly on exposed flat ground (skip noise on non-puddle materials & beyond far fade)
					float puddle_mask = 0.0;
					if (wn.y > 0.75 && u_wet_profile.z > 0.01 && u_wet_puddle > 0.01 && view_dist < 95.0) {
						float p_lo = value_noise(v_world_pos.xz * 0.14 + vec2(11.3, 27.9));
						float p_mid = value_noise(v_world_pos.xz * 0.37 + vec2(5.7, 13.1));
						float p_hi = view_dist < 36.0 ? value_noise(v_world_pos.xz * 1.05 + vec2(23.1, 4.7)) : 0.5;
						float p_field = p_lo * 0.62 + p_mid * 0.28 + p_hi * 0.10;
						float cov = clamp(u_wet_puddle * u_wet_profile.z, 0.0, 1.0);
						float rain_fill = smoothstep(0.08, 0.60, u_rain_wet) * exposed * smoothstep(0.0, 0.18, cov);
						float thresh = mix(0.72, 0.36, cov);
						puddle_mask = smoothstep(thresh, thresh + 0.085, p_field) * rain_fill;
					}

					float wet_rough_target = min(rough, u_wet_roughness);
					rough = mix(rough, wet_rough_target, clamp(total_wet * u_wet_profile.y, 0.0, 1.0));
					if (puddle_mask > 0.002) {
						base *= (1.0 - 0.22 * puddle_mask);
						float puddle_dist_fade = 1.0 - smoothstep(42.0, 90.0, view_dist);
						float puddle_r = mix(0.032, 0.12, 1.0 - puddle_dist_fade);
						rough = mix(rough, puddle_r, puddle_mask);
						if (u_has_normal) {
							NORMAL_MAP_DEPTH *= (1.0 - puddle_mask * 0.96);
						}
					}
					SPECULAR = mix(0.50, 0.78, max(ground_wet * 0.35, puddle_mask));

					// Near/mid-range animated raindrop ripples in puddles (per-layer Nyquist cutoff)
					if (u_wet_ripple_layers > 0 && view_dist < u_wet_ripple_dist && puddle_mask > 0.08 && u_wet_ripple > 0.01) {
						float wp_span = length(fwidth(v_world_pos.xz));
						float rip_aa = 1.0 - smoothstep(0.025, 0.12, wp_span);
						float rip_fade = (1.0 - smoothstep(u_wet_ripple_dist * 0.42, u_wet_ripple_dist, view_dist)) * rip_aa * puddle_mask * u_wet_ripple;
						if (rip_fade > 0.004) {
							vec2 g = puddle_ripple_grad(v_world_pos.xz, TIME, 1.65, vec2(2.3, 5.1));
							if (u_wet_ripple_layers >= 2 && wp_span < 0.085) {
								g += puddle_ripple_grad(v_world_pos.xz, TIME * 1.13, 2.45, vec2(17.9, 9.4)) * 0.80;
							}
							if (u_wet_ripple_layers >= 3 && wp_span < 0.062) {
								g += puddle_ripple_grad(v_world_pos.xz, TIME * 0.91, 3.35, vec2(31.4, 14.2)) * 0.55;
							}
							g *= (0.105 * rip_fade);
							vec3 rip_wn = normalize(vec3(wn.x - g.x, wn.y, wn.z - g.y));
							NORMAL = normalize((VIEW_MATRIX * vec4(rip_wn, 0.0)).xyz);
						}
					}
				}
			}
		}
	}

	ALBEDO = base;
	ROUGHNESS = rough;
}
