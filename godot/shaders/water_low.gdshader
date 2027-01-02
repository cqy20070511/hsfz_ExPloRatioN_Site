shader_type spatial;
render_mode cull_disabled, unshaded;

// Lightweight Low-tier water shader: intentionally omits hint_screen_texture and
// hint_depth_texture so Godot skips full-screen copy passes on integrated GPUs.
uniform samplerCube u_env_cube : filter_linear_mipmap;
uniform bool u_has_cube = false;
uniform vec3 u_probe_pos = vec3(0.0, 2.65, 0.0);
uniform vec3 u_box_min = vec3(-26.5, -1.5, -36.5);
uniform vec3 u_box_max = vec3(26.5, 400.0, 31.0);

uniform float u_rain = 0.0;
uniform float u_night = 0.0;
uniform int u_rain_ripple_layers = 1;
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

vec2 wave_grad(vec2 p, float t) {
	vec2 g = vec2(0.0);
	float ph1 = dot(p, vec2(1.15, 0.72)) + t * 1.35;
	g += vec2(1.15, 0.72) * (cos(ph1) * 0.022);
	float ph2 = dot(p, vec2(-0.88, 1.48)) + t * 1.72;
	g += vec2(-0.88, 1.48) * (cos(ph2) * 0.016);
	float ph3 = dot(p, vec2(2.45, -1.92)) + t * 2.25;
	g += vec2(2.45, -1.92) * (cos(ph3) * 0.0095);
	float ph4 = dot(p, vec2(3.85, 3.15)) - t * 2.80;
	g += vec2(3.85, 3.15) * (cos(ph4) * 0.0055);
	return g;
}

vec2 rain_ring_layer(vec2 wp, float t, float scale) {
	vec2 q = wp * scale;
	vec2 cell = floor(q);
	vec2 f = fract(q) - 0.5;
	float rnd = hash21(cell + 1.7);
	vec2 jitter = (vec2(hash21(cell + 19.0), hash21(cell + 44.8)) - 0.5) * 0.42;
	vec2 rel = f - jitter;
	float d = length(rel);
	float phase = fract(t * (0.85 + rnd * 0.45) + rnd);
	float front = phase * 0.48;
	float fade_in = smoothstep(0.0, 0.08, phase);
	float fade_out = (1.0 - phase) * (1.0 - phase);
	float ring = sin((d - front) * 58.0) * exp(-abs(d - front) * 21.0) * fade_in * fade_out;
	vec2 dir = d > 0.002 ? rel / d : vec2(0.0);
	return dir * ring;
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

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME;
	vec2 wp = v_world_pos.xz;
	float view_dist = length(VERTEX);

	vec2 wg = wave_grad(wp, t);
	vec3 w_norm = normalize(vec3(-wg.x, 1.0, -wg.y));

	float ripple_crest = 0.0;
	if (u_rain > 0.05 && u_rain_ripple_layers >= 1 && view_dist < 30.0) {
		float rain_fade = 1.0 - smoothstep(10.0, 30.0, view_dist);
		float under_bridge = (1.0 - smoothstep(1.65, 2.05, abs(wp.x))) * (1.0 - smoothstep(10.8, 11.4, abs(wp.y)));
		float shelter = 1.0 - under_bridge;
		if (shelter > 0.01) {
			vec2 r_off = rain_ring_layer(wp, t, 1.85) * 0.19;
			float rip_amp = u_rain * rain_fade * shelter;
			ripple_crest = clamp(length(r_off) * rip_amp * 1.35, 0.0, 1.0);
			w_norm = normalize(w_norm + vec3(r_off.x, 0.0, r_off.y) * rip_amp * (1.0 + 0.24 * u_night));
		}
	}

	vec3 n_vs = normalize((VIEW_MATRIX * vec4(w_norm, 0.0)).xyz);
	NORMAL = n_vs;

	float ndv = clamp(dot(n_vs, VIEW), 0.0, 1.0);
	float fresnel = 0.04 + 0.96 * pow(1.0 - ndv, 4.5);

	vec3 body_col = mix(u_shallow_color, u_deep_color, 0.55);
	body_col *= u_body_tint * u_body_light;

	vec3 cam_world = INV_VIEW_MATRIX[3].xyz;
	vec3 world_inc = normalize(v_world_pos - cam_world);
	vec3 world_refl = reflect(world_inc, w_norm);
	if (world_refl.y < 0.01) {
		world_refl = normalize(vec3(world_refl.x, max(world_refl.y, 0.01), world_refl.z));
	}
	vec3 cube_col = mix(vec3(0.22, 0.27, 0.30), vec3(0.020, 0.026, 0.042), u_night);
	if (u_has_cube) {
		vec3 corr_dir = box_project_open_sky(v_world_pos, world_refl, u_probe_pos, u_box_min, u_box_max);
		float rough_mip = mix(0.16, 0.58, u_rain * 0.65);
		cube_col = textureLod(u_env_cube, corr_dir, rough_mip).rgb;
	}

	float refl_luma = dot(cube_col, vec3(0.2126, 0.7152, 0.0722));
	vec3 refl_tuned = mix(cube_col, vec3(refl_luma), 0.14) * vec3(1.0, 0.99, 0.91);
	float ring_fresnel = ripple_crest * (0.075 + 0.055 * u_night);
	float refl_w = clamp(fresnel + ring_fresnel, 0.04, 0.94);

	ALBEDO = mix(body_col, refl_tuned * u_refl_gain, refl_w);
}
