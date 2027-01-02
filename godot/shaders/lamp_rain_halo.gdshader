shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D u_depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 u_halo_color : source_color = vec3(1.0, 0.84, 0.56);
uniform float u_halo_strength = 0.0;
uniform float u_gust_strength = 0.35;

varying vec2 v_local;
varying float v_dist;
varying float v_seed;
varying float v_view_z;
varying float v_cone_weight;

void vertex() {
	vec3 p_origin = MODEL_MATRIX[3].xyz;
	float radius = max(length(MODEL_MATRIX[0].xyz), 0.1);
	float p_seed = fract(sin(float(INSTANCE_ID) * 17.31 + dot(p_origin, vec3(0.13, 0.29, 0.17))) * 43758.5453);
	float cone_w = INSTANCE_CUSTOM.r;

	vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
	vec3 cam_right = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 cam_up = normalize(INV_VIEW_MATRIX[1].xyz);
	vec3 center = p_origin - vec3(0.0, 0.16 * radius * step(0.05, cone_w), 0.0);

	// Keep the downward rain cone anchored to world vertical; blend smoothly toward camera billboard near zenith/nadir
	vec3 to_cam = normalize(cam_pos - center);
	float pitch_blend = smoothstep(0.65, 0.92, abs(to_cam.y));
	vec3 up_dir = vec3(0.0, 1.0, 0.0);
	vec3 cross_h = cross(up_dir, to_cam);
	float ch_len = length(cross_h);
	vec3 right_h = ch_len > 0.001 ? (cross_h / ch_len) : cam_right;
	vec3 bill_up = normalize(mix(up_dir, cam_up, pitch_blend));
	vec3 bill_right = normalize(mix(right_h, cam_right, pitch_blend));

	v_local = VERTEX.xy * 2.0;
	vec3 world_v = center + bill_right * (v_local.x * radius) + bill_up * (v_local.y * radius);
	v_dist = length(cam_pos - center);
	v_seed = p_seed;
	v_cone_weight = cone_w;

	vec4 view_v = VIEW_MATRIX * vec4(world_v, 1.0);
	v_view_z = -view_v.z;
	POSITION = PROJECTION_MATRIX * view_v;
}

void fragment() {
	vec2 p = v_local;
	float r = length(p);

	// Soft glowing bulb core centered on lamp head (shifted slightly upward when mist cone is enabled)
	vec2 bulb_p = p - vec2(0.0, 0.16 * step(0.05, v_cone_weight));
	float core = exp(-dot(bulb_p, bulb_p) * 11.0);

	// Soft downward misty rain cone beneath tall streetlamp heads (disabled on low bollards)
	float dy = clamp(0.16 - p.y, 0.0, 1.16);
	float cone_w = 0.16 + dy * 0.62;
	float cone_x = exp(-(p.x * p.x) / max(cone_w * cone_w, 0.01));
	float cone_y = smoothstep(0.24, 0.04, p.y) * smoothstep(-1.0, -0.08, p.y);
	float shimmer = 0.91 + 0.09 * sin(p.x * 16.0 - p.y * 8.0 + TIME * (3.2 + u_gust_strength * 2.4) + v_seed * 6.283185);
	float cone = cone_x * cone_y * shimmer * 0.42 * v_cone_weight;

	float edge_fade = smoothstep(1.0, 0.22, r);
	float glow = (core * 0.78 + cone) * edge_fade;

	float near_f = smoothstep(1.2, 3.2, v_dist);
	float far_f = 1.0 - smoothstep(75.0, 130.0, v_dist);

	// Reverse-Z safe depth fade against buildings/poles
	float depth_fade = 1.0;
	float raw_d = textureLod(u_depth_tex, SCREEN_UV, 0.0).r;
	if (raw_d > 0.00001) {
		vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
		float scene_z = -vp.z / vp.w;
		depth_fade = clamp((scene_z - v_view_z) / 1.2, 0.0, 1.0);
	}

	ALBEDO = u_halo_color * glow * near_f * far_f * depth_fade * u_halo_strength;
	ALPHA = 1.0;
}
