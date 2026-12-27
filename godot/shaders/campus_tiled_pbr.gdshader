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

varying vec3 v_world_pos;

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

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	ALBEDO = base;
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
	}
	ROUGHNESS = rough;
}
