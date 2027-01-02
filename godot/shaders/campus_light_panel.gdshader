shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 u_albedo_color : source_color = vec4(1.18, 1.18, 1.18, 1.0);
uniform bool u_use_vcol = true;
uniform float u_day_scale = 1.0;
uniform float u_night = 0.0;
uniform int u_off_count = 0;
uniform vec4 u_off_min[32];
uniform vec4 u_off_max[32];

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 base_col = u_albedo_color.rgb * u_day_scale * (u_use_vcol ? COLOR.rgb : vec3(1.0));
	float off_mask = 0.0;
	if (u_night > 0.01 && u_off_count > 0) {
		for (int i = 0; i < 32; i++) {
			if (i >= u_off_count) {
				break;
			}
			if (all(greaterThanEqual(v_world_pos, u_off_min[i].xyz)) &&
				all(lessThanEqual(v_world_pos, u_off_max[i].xyz))) {
				off_mask = 1.0;
				break;
			}
		}
	}
	float night_off = off_mask * smoothstep(0.35, 0.70, u_night);
	vec3 unlit_fixture = vec3(0.048, 0.055, 0.068);
	ALBEDO = mix(base_col, unlit_fixture, night_off);
}
