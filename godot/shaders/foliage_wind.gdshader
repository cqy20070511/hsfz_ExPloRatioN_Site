shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx, alpha_to_coverage;

uniform sampler2D u_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D u_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D u_orm_tex : filter_linear_mipmap_anisotropic, repeat_disable;

uniform float u_normal_scale = 0.95;
uniform float u_alpha_scissor = 0.42;
uniform float u_roughness_scale = 1.0;
uniform float u_wind = 0.35;
uniform float u_backlight_gain = 1.0;
instance uniform vec3 u_inst_tint = vec3(1.0);

void vertex() {
	float phase = MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.53;
	float h_w = clamp((VERTEX.y - 0.35) / 1.15, 0.0, 1.0);
	float r_w = clamp(length(VERTEX.xz) * 0.75 + 0.25, 0.2, 1.0);

	float sway_t = TIME * 1.15 + phase;
	float sway_amp = 0.014 * u_wind * h_w * h_w;
	float flutter_t = TIME * 3.4 + phase + VERTEX.x * 5.2 + VERTEX.z * 4.7;
	float flutter_amp = 0.007 * u_wind * h_w * r_w;

	VERTEX.x += sin(sway_t) * sway_amp + sin(flutter_t) * flutter_amp;
	VERTEX.z += cos(sway_t * 0.87 + 0.9) * sway_amp * 0.78 + cos(flutter_t * 1.13) * flutter_amp * 0.82;
	VERTEX.y += sin(flutter_t * 0.92 + 0.4) * (0.003 * u_wind * h_w * r_w);
}

void fragment() {
	vec4 tex = texture(u_albedo_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = u_alpha_scissor;

	vec3 base_col = tex.rgb * COLOR.rgb * u_inst_tint;
	ALBEDO = base_col;
	METALLIC = 0.0;

	float orm_r = texture(u_orm_tex, UV).g;
	ROUGHNESS = clamp(orm_r * u_roughness_scale, 0.42, 0.96);

	float n_fade = 1.0 - smoothstep(18.0, 52.0, length(VERTEX));
	NORMAL_MAP = texture(u_normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = u_normal_scale * n_fade;

	float blossom_w = smoothstep(0.02, 0.18, base_col.r - base_col.g);
	vec3 leaf_bl = vec3(0.28, 0.40, 0.14);
	vec3 blossom_bl = vec3(0.56, 0.26, 0.36);
	BACKLIGHT = mix(leaf_bl, blossom_bl, blossom_w) * u_backlight_gain;
}
