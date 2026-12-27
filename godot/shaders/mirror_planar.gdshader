shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D u_reflect_tex : source_color, hint_default_black, filter_linear, repeat_disable;
uniform mat4 u_reflect_vp;
uniform float u_reflect_on = 0.0;
uniform float u_mirror_z = -22.3285;
uniform vec3 u_tint : source_color = vec3(0.92, 0.96, 0.95);

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (abs(v_world_normal.z) < 0.5) {
		ALBEDO = vec3(0.30, 0.39, 0.41);
	} else if (u_reflect_on > 0.5) {
		vec4 clip = u_reflect_vp * vec4(v_world_pos.x, v_world_pos.y, u_mirror_z, 1.0);
		vec2 ndc = clip.xy / max(abs(clip.w), 1e-5);
		vec2 ruv = clamp(vec2(0.5 + 0.5 * ndc.x, 0.5 - 0.5 * ndc.y), vec2(0.001), vec2(0.999));
		ALBEDO = texture(u_reflect_tex, ruv).rgb * u_tint;
	} else {
		ALBEDO = vec3(0.45, 0.52, 0.54);
	}
}
