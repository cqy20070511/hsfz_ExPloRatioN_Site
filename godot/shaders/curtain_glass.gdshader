shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

uniform float u_night = 0.0;
uniform float u_rain = 0.0;
uniform float u_rain_streaks = 1.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 cam_vec = CAMERA_POSITION_WORLD - v_world_pos;
	float view_dist = length(cam_vec);
	vec3 view_dir = cam_vec / max(view_dist, 1e-4);

	vec3 n_world = normalize(v_world_normal);
	if (dot(n_world, view_dir) < 0.0) {
		n_world = -n_world;
	}

	vec3 r_up = vec3(0.0, 1.0, 0.0);
	vec3 horiz_n = vec3(n_world.x, 0.0, n_world.z);
	vec3 n_horiz = length(horiz_n) > 0.001 ? normalize(horiz_n) : vec3(1.0, 0.0, 0.0);
	vec3 r_right = normalize(cross(r_up, n_horiz));

	// Library curtain wall mullion grid: 1.625 m horizontal bays, 2.77 m vertical lites
	float facade_u = dot(v_world_pos, r_right);
	float facade_v = v_world_pos.y;
	vec2 pane_coord = vec2(facade_u / 1.625, facade_v / 2.77);
	vec2 pane_id = floor(pane_coord);
	vec2 pane_uv = fract(pane_coord);

	float h1 = hash12(pane_id + vec2(19.1, 7.3));
	float h2 = hash12(pane_id + vec2(61.7, 43.2));
	float h3 = hash12(pane_id + vec2(3.7, 89.5));

	// Per-pane bow + slight architectural mounting tilt so reflected Xiuye Building ripples naturally
	float warp_fade = 1.0 - smoothstep(50.0, 140.0, view_dist);
	vec2 tilt = (vec2(h1, h2) - 0.5) * vec2(0.020, 0.015);
	float bow_sign = h3 > 0.45 ? 1.0 : -1.0;
	vec2 bow = cos(pane_uv * 3.14159265) * (0.012 + 0.008 * h3) * bow_sign;
	vec2 warp = (tilt + bow) * warp_fade;

	vec3 n_perturbed = normalize(n_world + r_right * warp.x + r_up * warp.y);
	if (dot(n_perturbed, view_dir) > 0.06) {
		NORMAL = normalize((VIEW_MATRIX * vec4(n_perturbed, 0.0)).xyz);
	} else {
		n_perturbed = n_world;
	}

	float ndv = clamp(dot(n_perturbed, view_dir), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.8);

	// Subtle per-pane glass tint & roughness imperfection
	float grime = vnoise2(vec2(facade_u, facade_v) * 0.75 + vec2(5.2, 1.8));
	float rain_streak = (u_rain > 0.01 && u_rain_streaks > 0.01 && view_dist < 48.0) ? vnoise2(vec2(facade_u * 8.0, facade_v * 1.4)) : 0.0;
	float rain_wet = u_rain * u_rain_streaks * smoothstep(0.45, 0.80, rain_streak);

	vec3 glass_tint = mix(vec3(0.46, 0.62, 0.72), vec3(0.58, 0.72, 0.80), h1) * (0.72 + 0.28 * COLOR.rgb);
	ALBEDO = glass_tint * mix(0.42, 0.26, u_night);
	METALLIC = mix(0.28, 0.42, fresnel);
	SPECULAR = 1.0;
	ROUGHNESS = clamp(0.026 + (h2 - 0.5) * 0.012 + grime * 0.020 - rain_wet * 0.012, 0.018, 0.068);

	// Clear view into the real 3D library interior straight-on; crisp probe reflection at grazing angles
	float base_alpha = mix(0.20, 0.13, u_night);
	ALPHA = clamp(mix(base_alpha, 0.70, fresnel), 0.12, 0.74);
}
