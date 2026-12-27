shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

uniform vec3 u_wind_vel = vec3(1.4, -19.5, 0.7);
uniform float u_drop_width = 0.0038;
uniform float u_drop_length = 0.34;
uniform float u_min_ang_w = 0.00055;
uniform float u_base_alpha = 0.30;
uniform float u_night = 0.0;
uniform float u_rain = 1.0;
uniform vec2 u_near_fade = vec2(1.0, 2.4);
uniform vec2 u_far_fade = vec2(13.0, 18.5);
uniform vec4 u_lamp_pos[12];
uniform int u_lamp_count = 0;

varying vec2 v_local;
varying float v_dist;
varying vec3 v_world_pos;
varying float v_alpha_mod;

void vertex() {
	vec3 p_origin = MODEL_MATRIX[3].xyz;
	float p_scale = max(length(MODEL_MATRIX[0].xyz), 0.1);
	vec3 v_dir = normalize(u_wind_vel);
	vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
	vec3 to_cam = cam_pos - p_origin;
	float dist = max(length(to_cam), 0.001);
	vec3 view_dir = to_cam / dist;

	vec3 cross_v = cross(v_dir, view_dir);
	float side_len = length(cross_v);
	vec3 fallback_side = normalize(abs(view_dir.x) < 0.9
		? cross(v_dir, vec3(1.0, 0.0, 0.0))
		: cross(v_dir, vec3(0.0, 0.0, 1.0)));
	vec3 side_dir = side_len > 0.001 ? cross_v / side_len : fallback_side;

	float len_proj = mix(0.22, 1.0, clamp(side_len * 1.4, 0.0, 1.0));
	float half_w = max(u_drop_width * p_scale * 0.5, dist * u_min_ang_w * 0.5);
	float half_l = u_drop_length * p_scale * 0.5 * len_proj;

	v_local = VERTEX.xy * 2.0;
	vec3 world_v = p_origin + side_dir * (v_local.x * half_w) + v_dir * (v_local.y * half_l);
	v_world_pos = world_v;
	v_dist = dist;
	v_alpha_mod = COLOR.a;

	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world_v, 1.0);
}

void fragment() {
	// v_local.y = -1 is top tail; v_local.y = +1 is bottom leading head
	float t = clamp(v_local.y * 0.5 + 0.5, 0.0, 1.0);
	float taper = mix(0.42, 1.0, smoothstep(0.0, 0.85, t));
	float x_sc = v_local.x / max(taper, 0.25);
	float x_prof = exp(-x_sc * x_sc * 3.2);
	float y_tail = smoothstep(0.0, 0.58, t);
	float y_head = 1.0 - smoothstep(0.86, 1.0, t);
	float shape = x_prof * y_tail * y_head;

	float near_f = smoothstep(u_near_fade.x, u_near_fade.y, v_dist);
	float far_f = 1.0 - smoothstep(u_far_fade.x, u_far_fade.y, v_dist);

	float lamp_lit = 0.0;
	for (int i = 0; i < 12; i++) {
		if (i >= u_lamp_count) {
			break;
		}
		vec3 lp = u_lamp_pos[i].xyz;
		float lr = max(u_lamp_pos[i].w, 1.0);
		float d_l = length(v_world_pos - lp);
		float att = clamp(1.0 - d_l / lr, 0.0, 1.0);
		lamp_lit += att * att;
	}
	lamp_lit = clamp(lamp_lit, 0.0, 1.0);

	vec3 day_col = vec3(0.84, 0.90, 0.96);
	vec3 night_ambient_col = vec3(0.32, 0.39, 0.52);
	vec3 lamp_col = vec3(1.0, 0.88, 0.66);
	vec3 night_col = mix(night_ambient_col, lamp_col, lamp_lit * 0.88);
	vec3 final_col = mix(day_col, night_col, u_night);

	float night_alpha_scale = mix(1.0, mix(0.50, 0.95, lamp_lit), u_night);
	ALBEDO = final_col;
	ALPHA = clamp(shape * near_f * far_f * v_alpha_mod * u_base_alpha * u_rain * night_alpha_scale, 0.0, 1.0);
}
