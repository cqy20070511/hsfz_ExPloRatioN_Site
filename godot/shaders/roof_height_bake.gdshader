shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D u_depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float u_y_min = -8.0;
uniform float u_y_max = 56.0;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.5, 1.0);
}

void fragment() {
	float raw_d = textureLod(u_depth_tex, SCREEN_UV, 0.0).r;
	float norm_y = 0.0;
	if (raw_d > 0.00001) {
		vec4 view_p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
		view_p.xyz /= max(view_p.w, 1e-6);
		vec3 world_p = (INV_VIEW_MATRIX * vec4(view_p.xyz, 1.0)).xyz;
		norm_y = clamp((world_p.y - u_y_min) / max(u_y_max - u_y_min, 1.0), 0.0, 1.0);
	}
	ALBEDO = vec3(norm_y);
	ALPHA = 1.0;
}
