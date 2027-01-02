shader_type spatial;
render_mode depth_draw_opaque, cull_disabled;

uniform float u_night = 0.0;
uniform float u_dusk = 0.0;
uniform float u_rain = 0.0;
uniform float u_rain_streaks = 1.0;
uniform float u_enable_interior = 1.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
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
	float horiz_len = length(horiz_n);
	vec3 n_horiz = horiz_len > 0.001 ? (horiz_n / horiz_len) : vec3(0.0, 0.0, 1.0);
	vec3 r_in = -n_horiz;
	vec3 r_right = normalize(cross(r_up, n_horiz));

	float facade_u = dot(v_world_pos, r_right);
	float facade_v = v_world_pos.y;
	float is_vertical = smoothstep(0.32, 0.12, abs(n_world.y));

	// --- Solution 3: Per-pane architectural glass micro-warp & surface imperfection ---
	vec2 pane_pitch = v_world_pos.y > 28.0 ? vec2(2.4, 3.25) : vec2(1.22, 2.35);
	vec2 pane_coord = vec2(facade_u, facade_v) / pane_pitch;
	vec2 pane_id = floor(pane_coord);
	vec2 pane_uv = fract(pane_coord);

	float p_h1 = hash12(pane_id + vec2(17.3, 41.9));
	float p_h2 = hash12(pane_id + vec2(83.1, 12.7));
	float p_h3 = hash12(pane_id + vec2(5.9, 97.2));

	// Subtle per-pane installation tilt + thermal/wind pillow bow + float-glass wave
	float warp_fade = is_vertical * (1.0 - smoothstep(55.0, 150.0, view_dist));
	vec2 pane_tilt = (vec2(p_h1, p_h2) - 0.5) * vec2(0.022, 0.018);
	float bow_sign = p_h3 > 0.45 ? 1.0 : -1.0;
	vec2 bow_slope = cos(pane_uv * 3.14159265) * (0.011 + 0.009 * p_h3) * bow_sign;
	float wave_n1 = vnoise2(vec2(facade_u, facade_v) * 1.15 + vec2(p_h1 * 7.0, 0.0)) - 0.5;
	float wave_n2 = vnoise2(vec2(facade_u, facade_v) * 1.15 + vec2(4.2, p_h2 * 7.0)) - 0.5;
	vec2 total_warp = (pane_tilt + bow_slope + vec2(wave_n1, wave_n2) * 0.010) * warp_fade;

	vec3 n_perturbed = normalize(n_world + r_right * total_warp.x + r_up * total_warp.y);
	if (dot(n_perturbed, view_dir) > 0.06) {
		NORMAL = normalize((VIEW_MATRIX * vec4(n_perturbed, 0.0)).xyz);
	} else {
		n_perturbed = n_world;
	}

	float ndv = clamp(dot(n_perturbed, view_dir), 0.0, 1.0);

	// Subtle grime, bottom-sill dust, per-pane roughness jitter, and rain streaks
	// Keep roughness low (0.024..0.078) so architectural reflections stay crisp rather than frosted
	float grime_lo = vnoise2(vec2(facade_u, facade_v) * 0.55 + vec2(3.1, 9.7));
	float grime_hi = view_dist < 48.0 ? vnoise2(vec2(facade_u, facade_v) * 1.85 + vec2(14.2, 2.3)) : 0.5;
	float sill_dust = pow(1.0 - pane_uv.y, 6.0) * 0.032 * is_vertical;
	float rain_streak = (u_rain > 0.01 && u_rain_streaks > 0.01 && view_dist < 48.0) ? vnoise2(vec2(facade_u * 8.5, facade_v * 1.35 + p_h1 * 3.0)) : 0.0;
	float rain_wet = u_rain * u_rain_streaks * smoothstep(0.42, 0.78, rain_streak);

	float rough = 0.032 + (p_h2 - 0.5) * 0.016 + (grime_lo * 0.6 + grime_hi * 0.4) * 0.024 + sill_dust;
	rough = mix(rough, 0.016, rain_wet * 0.75);
	ROUGHNESS = clamp(rough, 0.016, 0.082);
	METALLIC = mix(0.16, 0.22, rain_wet);
	SPECULAR = 1.0;

	// Exclude indoor office / library computer monitors and floor thresholds from Interior Mapping
	bool is_jinde_monitor = (
		v_world_pos.z > 40.7 && v_world_pos.z < 46.3 &&
		abs(v_world_pos.x) > 16.4 && abs(v_world_pos.x) < 31.7 &&
		((v_world_pos.y > 4.8 && v_world_pos.y < 6.3) || (v_world_pos.y > 16.9 && v_world_pos.y < 18.4))
	);
	bool is_lib_monitor = (
		v_world_pos.x > -83.5 && v_world_pos.x < -75.8 &&
		v_world_pos.z > 6.5 && v_world_pos.z < 27.5 &&
		v_world_pos.y > 3.2 && v_world_pos.y < 4.5
	);
	float is_ext_win = u_enable_interior * is_vertical * smoothstep(0.20, 0.45, v_world_pos.y);
	if (is_jinde_monitor || is_lib_monitor) {
		is_ext_win = 0.0;
	}

	// Subtle per-pane glass color variation
	vec3 pane_tint_var = vec3(0.96 + 0.08 * p_h1, 0.97 + 0.06 * p_h2, 0.96 + 0.08 * p_h3);
	vec3 base_tint = COLOR.rgb * pane_tint_var;

	if (is_ext_win > 0.01) {
		// --- Solution 1: Multi-archetype 3D Interior Mapping ---
		// Classify building zone: 0=Classroom, 1=Office, 2=Dorm/Skyline, 3=Hall/Gym/Canteen/Lib
		int zone = 0;
		if (v_world_pos.y > 26.5 || v_world_pos.z < -102.0 ||
		    (v_world_pos.x > 125.0 && v_world_pos.z > -45.0 && v_world_pos.z < 12.0)) {
			zone = 2;
		} else if ((v_world_pos.x < -54.0 && v_world_pos.z < 30.0) ||
		           (v_world_pos.x > 95.0 && v_world_pos.z < -45.0)) {
			zone = 3;
		} else if (v_world_pos.x < -70.0 && v_world_pos.z >= 35.0) {
			zone = 1;
		}

		vec3 r_size = vec3(4.2, 4.05, 4.8);
		if (zone == 1) {
			r_size = vec3(3.8, 4.05, 4.3);
		} else if (zone == 2) {
			r_size = vec3(3.2, 3.25, 3.8);
		} else if (zone == 3) {
			r_size = vec3(5.2, 4.25, 6.2);
		}

		vec3 fp = vec3(facade_u, v_world_pos.y, dot(v_world_pos, r_in));
		vec3 room_id = floor(fp / r_size);
		vec2 uv_w = fract(fp.xy / r_size.xy);

		float h1 = hash13(room_id + vec3(12.7, 31.1, 7.4));
		float h2 = hash13(room_id + vec3(26.9, 18.3, 24.6));
		float h3 = hash13(room_id + vec3(11.3, 27.1, 12.4));
		float h4 = hash13(room_id + vec3(47.2, 5.8, 39.1));
		float h5 = hash13(room_id + vec3(71.5, 62.9, 19.3));

		// Mix ~28% office-like rooms into teaching buildings for natural variety
		int arch = zone;
		if (zone == 0 && h5 > 0.72) {
			arch = 1;
		}

		// Per-room lighting state across Sunny / Rain / Dusk / Night
		float night_amt = clamp(max(u_night, u_dusk * 0.65), 0.0, 1.0);
		float lit_thresh = mix(0.66, 0.42, clamp(u_rain * 0.55 + u_dusk * 0.45 + u_night * 0.65, 0.0, 1.0));
		if (arch == 2) {
			lit_thresh = mix(0.82, 0.38, night_amt);
		}
		float is_lit = step(lit_thresh, h3);

		// Real world bounds of lightwells.js corner() windows (East/West wings, 2F-6F)
		bool is_corner_transit = (
			abs(v_world_pos.x) > 20.0 && abs(v_world_pos.x) < 25.2 &&
			v_world_pos.z > 13.2 && v_world_pos.z < 19.8
		);
		if (is_corner_transit && u_night > 0.35) {
			int c_fl = int(floor((v_world_pos.y - 4.14) / 4.05));
			bool bay4_lit = (v_world_pos.x > 0.0) ? (c_fl == 0 || c_fl == 3 || c_fl == 4) : (c_fl == 3 || c_fl == 4);
			is_lit = bay4_lit ? 1.0 : 0.0;
		}

		// Realistic fixture color temperature per archetype
		vec3 lamp_tint = mix(vec3(1.16, 0.96, 0.68), vec3(1.02, 0.99, 0.90), h2); // evening study classroom
		if (is_corner_transit) {
			lamp_tint = mix(vec3(1.00, 0.96, 0.89), vec3(0.96, 0.95, 0.91), h2);
		} else if (arch == 1) {
			lamp_tint = mix(vec3(1.14, 0.92, 0.66), vec3(0.98, 0.97, 0.94), h2);
		} else if (arch == 2) {
			lamp_tint = mix(vec3(1.22, 0.84, 0.46), vec3(1.12, 0.92, 0.68), h2);
		} else if (arch == 3) {
			lamp_tint = mix(vec3(1.12, 0.90, 0.64), vec3(0.98, 0.98, 1.02), h2);
		}

		// Distance early-out: skip 3D Interior Mapping ray-box & details beyond 78 m
		float im_fade = 1.0 - smoothstep(55.0, 78.0, view_dist);
		vec3 far_day = vec3(0.09, 0.10, 0.11) * mix(1.0, 0.78, u_rain) + lamp_tint * (0.14 * is_lit * (0.45 + 0.55 * u_rain));
		vec3 far_night = mix(vec3(0.012, 0.019, 0.038), lamp_tint * (is_corner_transit ? 0.14 : 0.28), is_lit);
		vec3 far_interior = mix(far_day, far_night, night_amt);
		vec3 interior = far_interior;

		if (im_fade > 0.005) {
			// Randomly mirror room horizontally for 2x layout variety with exact parallax
			float flip_x = step(0.5, h4);
			float u_local = mix(uv_w.x, 1.0 - uv_w.x, flip_x);
			vec3 rd_world = -view_dir;
			vec3 rd = vec3(
				dot(rd_world, r_right) * (1.0 - 2.0 * flip_x),
				rd_world.y,
				max(dot(rd_world, r_in), 0.035)
			);
			vec3 ro = vec3(u_local, uv_w.y, 0.0);
			vec3 rd_n = rd / r_size;

			vec3 t_wall = vec3(
				rd_n.x > 1e-4 ? (1.0 - ro.x) / rd_n.x : (rd_n.x < -1e-4 ? -ro.x / rd_n.x : 1e4),
				rd_n.y > 1e-4 ? (1.0 - ro.y) / rd_n.y : (rd_n.y < -1e-4 ? -ro.y / rd_n.y : 1e4),
				(1.0 - ro.z) / max(rd_n.z, 1e-4)
			);
			float t_hit = min(min(t_wall.x, t_wall.y), t_wall.z);
			vec3 hit = clamp(ro + rd_n * t_hit, 0.0, 1.0);

			bool hit_ceil_floor = (t_wall.y < t_wall.x && t_wall.y < t_wall.z);
			bool hit_back = (t_wall.z <= t_wall.x && t_wall.z <= t_wall.y);

			// Per-archetype interior palette & architectural fixtures
			vec3 wall_col = mix(vec3(0.79, 0.78, 0.73), vec3(0.71, 0.76, 0.76), h1);
			vec3 dado_col = mix(vec3(0.46, 0.52, 0.54), vec3(0.54, 0.50, 0.44), h2);
			vec3 ceil_col = vec3(0.88, 0.88, 0.85);
			vec3 floor_col = mix(vec3(0.32, 0.31, 0.28), vec3(0.24, 0.28, 0.30), h2);
			if (arch == 1) {
				wall_col = mix(vec3(0.82, 0.78, 0.70), vec3(0.76, 0.75, 0.71), h1);
				dado_col = vec3(0.48, 0.42, 0.36);
			} else if (arch == 2) {
				wall_col = mix(vec3(0.84, 0.76, 0.65), vec3(0.74, 0.72, 0.68), h1);
				dado_col = vec3(0.44, 0.36, 0.30);
				floor_col = vec3(0.36, 0.28, 0.22);
			} else if (arch == 3) {
				wall_col = mix(vec3(0.68, 0.64, 0.58), vec3(0.56, 0.58, 0.62), h1);
				dado_col = vec3(0.36, 0.32, 0.28);
				floor_col = vec3(0.28, 0.26, 0.24);
			}

			vec3 room_col = wall_col;
			float emissive_lamp = 0.0;
			float desk_accent = 0.0;

			if (hit_ceil_floor) {
				if (rd_n.y > 0.0) {
					// Ceiling with archetype-specific lighting fixtures
					room_col = ceil_col;
					if (arch == 0) {
						float sx = smoothstep(0.11, 0.05, abs(fract(hit.x * 2.0) - 0.5));
						float sz = smoothstep(0.12, 0.06, abs(hit.z - 0.35)) +
						           smoothstep(0.12, 0.06, abs(hit.z - 0.72));
						emissive_lamp = clamp(sx * sz, 0.0, 1.0);
					} else if (arch == 1) {
						vec2 g = abs(fract(hit.xz * vec2(2.0, 2.0)) - 0.5);
						emissive_lamp = smoothstep(0.18, 0.12, max(g.x, g.y));
					} else if (arch == 2) {
						float d_c = length(hit.xz - vec2(0.5, 0.48));
						emissive_lamp = smoothstep(0.18, 0.08, d_c);
					} else {
						float row = smoothstep(0.09, 0.04, abs(fract(hit.x * 3.0) - 0.5));
						float col_z = smoothstep(0.09, 0.04, abs(fract(hit.z * 3.0) - 0.5));
						emissive_lamp = row * col_z;
					}
				} else {
					// Floor + subtle rhythmic furniture / desk-top silhouette band
					float tile = 0.90 + 0.18 * step(0.5, fract(hit.x * 4.0)) * step(0.5, fract(hit.z * 4.0));
					room_col = floor_col * tile;
					if (arch == 0 || arch == 1) {
						float desk_row = step(0.32, fract(hit.z * 3.0)) * step(0.18, fract(hit.x * 2.0));
						vec3 desk_c = arch == 0 ? vec3(0.52, 0.42, 0.30) : vec3(0.40, 0.36, 0.32);
						room_col = mix(room_col, desk_c, desk_row * 0.48);
					}
				}
			} else {
				// Walls: lower dado + archetype back/side details
				room_col = mix(dado_col, wall_col, smoothstep(0.27, 0.30, hit.y));
				if (hit_back) {
					if (arch == 0) {
						// Classroom chalkboard / bulletin board + subtle wooden door on right
						float board = smoothstep(0.16, 0.19, hit.x) * smoothstep(0.76, 0.73, hit.x) *
						              smoothstep(0.36, 0.39, hit.y) * smoothstep(0.72, 0.69, hit.y);
						vec3 board_c = h2 > 0.35 ? vec3(0.12, 0.24, 0.19) : vec3(0.32, 0.26, 0.20);
						// Subtle chalk / poster bands on board
						float chalk = smoothstep(0.65, 0.85, vnoise2(hit.xy * vec2(18.0, 24.0) + h1 * 11.0));
						board_c += vec3(0.16, 0.18, 0.17) * chalk * 0.35;
						room_col = mix(room_col, board_c, board * 0.85);

						float door = smoothstep(0.81, 0.83, hit.x) * smoothstep(0.95, 0.93, hit.x) *
						             smoothstep(0.76, 0.73, hit.y);
						room_col = mix(room_col, vec3(0.38, 0.30, 0.23), door * 0.82);
					} else if (arch == 1) {
						// Office bookshelves / filing cabinets with multi-tone book rows
						float shelf_box = smoothstep(0.10, 0.13, hit.x) * smoothstep(0.84, 0.81, hit.x) *
						                  smoothstep(0.74, 0.71, hit.y);
						float shelf_bar = smoothstep(0.10, 0.04, abs(fract(hit.y * 6.0) - 0.5));
						float book_h = hash12(floor(hit.xy * vec2(22.0, 6.0)) + room_id.xy);
						vec3 book_c = mix(vec3(0.24, 0.28, 0.34), vec3(0.56, 0.42, 0.28), book_h);
						vec3 cab_c = mix(book_c, vec3(0.32, 0.28, 0.24), shelf_bar);
						room_col = mix(room_col, cab_c, shelf_box * 0.78);
						// Soft monitor glow accent on office desk
						float mon = smoothstep(0.12, 0.04, length((hit.xy - vec2(0.52, 0.36)) * vec2(1.0, 1.8)));
						desk_accent = mon * step(0.55, h3);
					} else if (arch == 2) {
						// Dorm wardrobe + framed poster / shelf
						float ward = smoothstep(0.66, 0.69, hit.x) * smoothstep(0.94, 0.91, hit.x) *
						             smoothstep(0.78, 0.75, hit.y);
						room_col = mix(room_col, vec3(0.44, 0.34, 0.26), ward * 0.80);
						float poster = smoothstep(0.18, 0.20, hit.x) * smoothstep(0.50, 0.48, hit.x) *
						               smoothstep(0.44, 0.46, hit.y) * smoothstep(0.70, 0.68, hit.y);
						vec3 post_c = mix(vec3(0.68, 0.62, 0.52), vec3(0.42, 0.52, 0.60), h2);
						room_col = mix(room_col, post_c, poster * 0.65);
					} else {
						// Auditorium / Canteen / Library acoustic slats or tall shelving bays
						float slats = 0.80 + 0.20 * sin(hit.x * 48.0);
						float bay = smoothstep(0.08, 0.12, fract(hit.x * 3.0)) * smoothstep(0.92, 0.88, fract(hit.x * 3.0));
						room_col = mix(room_col * 0.68, room_col * slats, bay);
					}
				} else {
					// Side wall subtle strip / vertical frame
					float side_strip = smoothstep(0.38, 0.40, hit.y) * smoothstep(0.66, 0.64, hit.y) *
					                   smoothstep(0.15, 0.20, hit.z) * smoothstep(0.85, 0.80, hit.z);
					room_col = mix(room_col, mix(wall_col * 0.78, vec3(0.32, 0.38, 0.42), h3), side_strip * 0.42);
				}
			}

			// Depth falloff and room corner AO
			float depth_fade = exp(-hit.z * 1.25);
			float corner_ao = clamp(0.62 + 0.38 * min(min(hit.x, 1.0 - hit.x), min(hit.y, 1.0 - hit.y)) * 4.5, 0.62, 1.0);

			// Daylight interior is realistically dimmer than outdoor sunlit walls
			vec3 day_ambient = room_col * (0.09 + 0.19 * depth_fade) * mix(1.0, 0.78, u_rain);
			vec3 day_lit_add = (room_col * 0.13 + vec3(0.28) * emissive_lamp) * lamp_tint * is_lit * (0.45 + 0.55 * u_rain);
			vec3 day_room = (day_ambient + day_lit_add) * corner_ao;

			// Night / Dusk interior: deep cool unlit rooms vs calibrated warm lit rooms
			vec3 night_unlit = room_col * vec3(0.012, 0.020, 0.042) * (0.5 + 0.5 * depth_fade);
			vec3 night_lit = room_col * lamp_tint * (0.24 + 0.28 * depth_fade) + lamp_tint * emissive_lamp * 1.15;
			night_lit += vec3(0.35, 0.58, 0.95) * desk_accent * 0.65;
			if (is_corner_transit) {
				night_lit *= 0.45;
			}
			vec3 night_room = mix(night_unlit, night_lit, is_lit) * corner_ao;

			vec3 near_interior = mix(day_room, night_room, night_amt);

			// --- Window Treatments (anti-aliased blinds & pleated side curtains) ---
			float treat_r = hash13(room_id + vec3(91.4, 14.2, 53.8));
			vec3 fab_tint = mix(vec3(0.76, 0.74, 0.68), vec3(0.60, 0.68, 0.72), h2);
			if (arch == 2) {
				fab_tint = mix(vec3(0.78, 0.70, 0.60), vec3(0.52, 0.60, 0.66), h1);
			}

			if (treat_r < 0.34) {
				// Venetian blinds pulled partway down (anti-aliased slat shading)
				float blind_drop = 0.14 + 0.46 * h2;
				float blind_mask = smoothstep(1.0 - blind_drop - 0.015, 1.0 - blind_drop + 0.015, uv_w.y);
				float slat_aa = 1.0 - smoothstep(0.008, 0.036, fwidth(uv_w.y));
				float slat = 1.0 - 0.18 * slat_aa * (0.5 + 0.5 * sin(uv_w.y * 92.0));
				vec3 blind_day = fab_tint * (0.24 + 0.09 * is_lit) * slat;
				vec3 blind_night = fab_tint * mix(vec3(0.014, 0.022, 0.045), lamp_tint * (is_corner_transit ? 0.15 : 0.28), is_lit) * slat;
				near_interior = mix(near_interior, mix(blind_day, blind_night, night_amt), blind_mask * 0.94);
			} else if (treat_r < 0.70) {
				// Left / right fabric curtains with anti-aliased vertical pleats
				float left_w = 0.10 + 0.28 * h1;
				float right_w = 0.08 + 0.26 * h5;
				if (h4 > 0.75) {
					// Fully pulled to one side
					left_w = 0.0;
					right_w = 0.24 + 0.24 * h2;
				}
				float c_mask = max(
					smoothstep(left_w + 0.02, left_w - 0.02, uv_w.x),
					smoothstep(1.0 - right_w - 0.02, 1.0 - right_w + 0.02, uv_w.x)
				);
				float pleat_aa = 1.0 - smoothstep(0.010, 0.045, fwidth(uv_w.x));
				float pleat = 0.86 + 0.14 * pleat_aa * sin(uv_w.x * 52.0 + h2 * 6.283);
				vec3 curt_day = fab_tint * (0.22 + 0.07 * is_lit) * pleat;
				vec3 curt_night = fab_tint * mix(vec3(0.014, 0.022, 0.045), lamp_tint * (is_corner_transit ? 0.14 : 0.26), is_lit) * pleat;
				near_interior = mix(near_interior, mix(curt_day, curt_night, night_amt), c_mask * 0.92);
			} else if (treat_r < 0.80) {
				// Translucent closed shade / sheer drape (glows softly when backlit at night)
				float pleat_aa = 1.0 - smoothstep(0.012, 0.050, fwidth(uv_w.x));
				float sheer = 0.92 + 0.08 * pleat_aa * sin(uv_w.x * 38.0 + h1 * 6.283);
				vec3 sheer_day = fab_tint * 0.21 * sheer;
				vec3 sheer_night = fab_tint * mix(vec3(0.016, 0.024, 0.048), lamp_tint * (is_corner_transit ? 0.16 : 0.30), is_lit) * sheer;
				near_interior = mix(near_interior, mix(sheer_day, sheer_night, night_amt), 0.78);
			}

			// Subtle inner window-frame / sash vignette per pane
			float frame_ao = smoothstep(0.0, 0.055, pane_uv.x) * smoothstep(0.0, 0.055, 1.0 - pane_uv.x) *
			                 smoothstep(0.0, 0.045, pane_uv.y) * smoothstep(0.0, 0.045, 1.0 - pane_uv.y);
			near_interior *= mix(0.68, 1.0, frame_ao);
			interior = mix(far_interior, near_interior, im_fade);
		}

		// Physical Fresnel transmission: interior shows straight-on, probe/sky reflection dominates at grazing
		float fresnel = mix(0.22, 0.90, pow(1.0 - ndv, 4.0));
		float transmit = 1.0 - mix(fresnel, fresnel * 0.62, night_amt * is_lit);
		vec3 win_tint = mix(vec3(0.86, 0.92, 0.97), clamp(base_tint * 1.85, 0.45, 1.0), 0.42);

		// Dark tinted glass albedo (PBR reflection probes + sun specular render on top)
		ALBEDO = mix(base_tint * 0.72, base_tint * 0.16, is_ext_win);
		EMISSION = interior * win_tint * transmit * is_ext_win;
	} else {
		ALBEDO = base_tint * 0.72;
		EMISSION = vec3(0.0);
	}
}
