shader_type sky;
render_mode use_quarter_res_pass;

uniform float u_night : hint_range(0.0, 1.0) = 0.0;
uniform float u_dusk : hint_range(0.0, 1.0) = 0.0;
uniform float u_rain : hint_range(0.0, 1.0) = 0.0;
uniform float u_cloud_coverage : hint_range(0.0, 1.0) = 0.28;
uniform float u_cloud_density = 1.15;
uniform int u_cloud_steps = 12;
uniform float u_time_offset = 0.0;
uniform sampler3D u_cloud_3d : filter_linear, repeat_enable;
uniform sampler2D u_weather_tex : filter_linear_mipmap, repeat_enable;

const float R_EARTH = 6371.0;
const float H_BOTTOM = 1.60;
const float H_TOP = 3.05;
const float H_CIRRUS = 7.50;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float hg_phase(float cos_t, float g) {
	float g2 = g * g;
	return (1.0 - g2) / (4.0 * 3.14159265 * pow(max(0.001, 1.0 + g2 - 2.0 * g * cos_t), 1.5));
}

float shell_dist(float dir_y, float h) {
	float a = R_EARTH * max(dir_y, 0.0);
	float b = 2.0 * R_EARTH * h + h * h;
	return b / (sqrt(a * a + b) + a);
}

float sample_cloud_density(vec3 p_km, float h_frac, float lod_fade, float t, float cov_param, bool with_detail) {
	vec2 wind_2d = vec2(t * 0.0022, t * 0.0009);
	vec2 w_uv = p_km.xz * 0.052 + wind_2d;
	vec4 weather = texture(u_weather_tex, w_uv);

	float cov_raw = mix(weather.r, 0.52 + weather.a * 0.48, u_rain);
	float cov_lo = clamp(1.0 - cov_param * 1.65, 0.02, 0.78);
	float cov_hi = clamp(1.0 - cov_param * 0.65, 0.22, 0.98);
	float cov = smoothstep(cov_lo, cov_hi, cov_raw);
	if (cov <= 0.002) {
		return 0.0;
	}

	float top_h = mix(0.46, 0.98, weather.g) * mix(1.0, 0.82, u_rain);
	float h_norm = clamp(h_frac / max(top_h, 0.12), 0.0, 1.0);
	float h_prof = smoothstep(0.0, 0.14, h_norm) * (1.0 - smoothstep(mix(0.45, 0.72, u_rain), 1.0, h_norm));
	float mask = cov * h_prof;
	if (mask <= 0.002) {
		return 0.0;
	}

	vec3 wind_3d = vec3(t * 0.011, 0.0, t * 0.0045);
	vec3 uvw = vec3(p_km.x * 0.135, h_frac * 0.62, p_km.z * 0.135) + wind_3d;
	vec4 n1 = texture(u_cloud_3d, uvw);
	float base_cloud = clamp((n1.r - (1.0 - mask * 1.05)) / 0.55, 0.0, 1.0);
	base_cloud *= smoothstep(0.0, 0.24, h_prof);
	if (base_cloud <= 0.002) {
		return 0.0;
	}

	if (with_detail && lod_fade > 0.02) {
		vec3 d_uvw = p_km * 0.42 + wind_3d * 1.9 + vec3(0.0, -t * 0.002, 0.0);
		vec4 n2 = texture(u_cloud_3d, d_uvw);
		float detail_fbm = n2.g * 0.625 + n2.b * 0.375;
		float erode = (1.0 - detail_fbm) * 0.34 * lod_fade;
		base_cloud = clamp((base_cloud - erode * (1.0 - base_cloud * 0.55)) / max(1.0 - erode * 0.55, 0.25), 0.0, 1.0);
	}

	return base_cloud * u_cloud_density;
}

vec4 march_clouds(vec3 dir, vec3 sun_dir, float t, vec2 sky_uv) {
	if (dir.y <= 0.012) {
		return vec4(0.0);
	}

	float t0 = shell_dist(dir.y, H_BOTTOM);
	float t1 = min(shell_dist(dir.y, H_TOP), t0 + 22.0);
	float h_fade = smoothstep(0.012, 0.11, dir.y) * exp(-t0 * 0.022);
	if (h_fade <= 0.002) {
		return vec4(0.0);
	}

	vec3 accum_rgb = vec3(0.0);
	float trans = 1.0;

	if (u_cloud_steps > 0) {
		int steps = clamp(u_cloud_steps, 1, 16);
		float dt = (t1 - t0) / float(steps);
		float jitter = fract(52.9829189 * fract(dot(floor(sky_uv * vec2(1024.0, 512.0)), vec2(0.06711056, 0.00583715))));
		float dist = t0 + dt * (0.275 + jitter * 0.45);

		vec3 sun_m = normalize(vec3(sun_dir.x, max(sun_dir.y, 0.14), sun_dir.z));
		float cos_s = dot(dir, sun_dir);
		float hg_dual = mix(hg_phase(cos_s, -0.25), hg_phase(cos_s, 0.70), 0.62) * 4.2;
		float phase = mix(clamp(hg_dual, 0.58, 1.95), 0.85, u_rain * 0.75);

		vec3 c_sun = mix(vec3(1.55, 1.48, 1.38), vec3(2.25, 0.96, 0.42), u_dusk);
		vec3 c_amb = mix(vec3(0.36, 0.49, 0.74), vec3(0.30, 0.23, 0.34), u_dusk);
		c_sun = mix(c_sun, vec3(0.48, 0.54, 0.63), u_rain);
		c_amb = mix(c_amb, vec3(0.12, 0.15, 0.19), u_rain);
		c_sun = mix(c_sun, vec3(0.050, 0.068, 0.105), u_night);
		c_amb = mix(c_amb, vec3(0.009, 0.013, 0.024), u_night);

		for (int i = 0; i < 16; i++) {
			if (i >= steps) {
				break;
			}
			vec3 p_km = dir * dist;
			float h_km = length(p_km + vec3(0.0, R_EARTH, 0.0)) - R_EARTH;
			float h_frac = clamp((h_km - H_BOTTOM) / (H_TOP - H_BOTTOM), 0.0, 1.0);
			float lod_fade = 1.0 - smoothstep(6.0, 18.0, dist);
			float dens = sample_cloud_density(p_km, h_frac, lod_fade, t, u_cloud_coverage, true);
			if (dens > 0.002) {
				float od = 0.0;
				const float l_dists[4] = float[4](0.13, 0.32, 0.64, 1.15);
				const float l_wts[4] = float[4](0.16, 0.24, 0.38, 0.60);
				for (int j = 0; j < 4; j++) {
					vec3 lp = p_km + sun_m * l_dists[j];
					float lh_km = length(lp + vec3(0.0, R_EARTH, 0.0)) - R_EARTH;
					if (lh_km < H_TOP) {
						float lh_frac = clamp((lh_km - H_BOTTOM) / (H_TOP - H_BOTTOM), 0.0, 1.0);
						od += sample_cloud_density(lp, lh_frac, 0.0, t, u_cloud_coverage, false) * l_wts[j];
					}
				}
				float ms = max(exp(-od * 1.45), exp(-od * 0.34) * 0.56);
				float powder = 0.76 + 0.34 * (1.0 - exp(-dens * dt * 2.6));
				vec3 lum = c_amb * mix(0.58, 1.22, h_frac) + c_sun * ms * powder * phase;

				float step_tr = exp(-dens * dt * 1.85);
				accum_rgb += trans * (1.0 - step_tr) * lum;
				trans *= step_tr;
				if (trans < 0.02) {
					trans = 0.0;
					break;
				}
			}
			dist += dt;
		}
	}

	// 1-tap high-altitude wispy cirrus
	float tc = shell_dist(dir.y, H_CIRRUS);
	vec2 cuv = (dir.xz * tc) * 0.026 + vec2(t * 0.0008, -t * 0.0003);
	float cir = texture(u_weather_tex, cuv).b * (1.0 - u_rain * 0.85);
	float cir_alpha = clamp(cir * 0.52, 0.0, 0.55) * trans;
	vec3 cir_col = mix(vec3(1.18, 1.18, 1.22), vec3(1.75, 0.86, 0.44), u_dusk);
	cir_col = mix(cir_col, vec3(0.022, 0.030, 0.050), u_night);
	accum_rgb += cir_col * cir_alpha;
	trans *= (1.0 - cir_alpha);

	return vec4(accum_rgb * h_fade, clamp((1.0 - trans) * h_fade, 0.0, 1.0));
}

vec3 eval_atmosphere(vec3 dir, vec3 sun_dir) {
	float mu = clamp(dir.y, -0.25, 1.0);
	float up = clamp(mu, 0.0, 1.0);
	float cos_s = dot(dir, sun_dir);

	// Rayleigh clear day sky (linear HDR)
	vec3 day_zenith = vec3(0.085, 0.26, 0.72);
	vec3 day_horizon = vec3(0.56, 0.74, 0.96);
	float horizon_mix = pow(1.0 - up, 3.2);
	vec3 col_day = mix(day_zenith, day_horizon, horizon_mix);

	// Warm Mie forward scatter aureole
	float mie = hg_phase(cos_s, 0.76) * 0.35 + pow(max(0.0, cos_s), 8.0) * 0.14;
	col_day += vec3(1.0, 0.88, 0.68) * mie * (0.45 + 0.55 * (1.0 - up)) * (1.0 - u_rain * 0.82);

	// Dusk Rayleigh + Belt of Venus anti-solar band
	vec3 dusk_zenith = vec3(0.065, 0.11, 0.28);
	vec3 dusk_horizon = mix(vec3(0.42, 0.27, 0.38), vec3(1.35, 0.50, 0.18), pow(max(0.0, cos_s * 0.5 + 0.5), 2.2));
	vec3 col_dusk = mix(dusk_zenith, dusk_horizon, pow(1.0 - up, 2.7));
	float belt_height = (mu - 0.10) / 0.085;
	float belt = exp(-belt_height * belt_height) * clamp(-cos_s * 0.5 + 0.5, 0.0, 1.0);
	col_dusk += vec3(0.32, 0.14, 0.20) * belt;
	col_dusk += vec3(1.85, 0.76, 0.28) * hg_phase(cos_s, 0.80) * 0.42;

	vec3 col = mix(col_day, col_dusk, u_dusk);

	// Rain overcast sky
	vec3 rain_zenith = vec3(0.11, 0.14, 0.19);
	vec3 rain_horizon = vec3(0.24, 0.27, 0.32);
	vec3 col_rain = mix(rain_zenith, rain_horizon, pow(1.0 - up, 2.4));
	col = mix(col, col_rain, u_rain * (1.0 - u_night * 0.6));

	// Daytime rain cloud-diffused solar bright zone (soft silver sky gradient for overcast & pond ripples)
	float rain_day = u_rain * (1.0 - smoothstep(0.20, 0.75, u_night));
	if (rain_day > 0.01) {
		float rain_glow = hg_phase(cos_s, 0.56) * 0.24 + pow(max(0.0, cos_s), 3.2) * 0.15;
		col += vec3(0.42, 0.47, 0.55) * rain_glow * rain_day * smoothstep(-0.04, 0.22, mu);
	}

	// Urban Guangzhou night skyglow
	vec3 night_zenith = vec3(0.006, 0.010, 0.022);
	vec3 night_horizon = mix(vec3(0.020, 0.025, 0.040), vec3(0.028, 0.027, 0.032), u_rain);
	vec3 col_night = mix(night_zenith, night_horizon, pow(1.0 - up, 2.5));
	col = mix(col, col_night, u_night);

	// Lunar Mie aureole & atmospheric halo (natural night sky gradient & pond ripple sheen)
	float moon_sky_vis = smoothstep(0.30, 0.85, u_night) * smoothstep(-0.02, 0.16, mu);
	if (moon_sky_vis > 0.01) {
		float lunar_halo = hg_phase(cos_s, 0.65) * 0.042 + pow(max(0.0, cos_s), 5.0) * 0.020;
		col += vec3(0.18, 0.25, 0.38) * lunar_halo * moon_sky_vis;
	}

	// Below-horizon ground bounce
	if (dir.y < 0.0) {
		float down = smoothstep(0.0, 0.22, -dir.y);
		vec3 day_gnd = mix(vec3(0.24, 0.23, 0.20), vec3(0.14, 0.16, 0.15), u_rain);
		vec3 gnd = mix(day_gnd, vec3(0.007, 0.009, 0.014), u_night);
		gnd = mix(gnd, vec3(0.12, 0.09, 0.08), u_dusk * 0.5);
		col = mix(col, gnd, down);
	}
	return max(col, vec3(0.0));
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float t = TIME + u_time_offset;

	if (AT_QUARTER_RES_PASS) {
		vec4 c = march_clouds(dir, sun_dir, t, SKY_COORDS);
		COLOR = c.rgb;
		ALPHA = c.a;
	} else if (AT_CUBEMAP_PASS) {
		vec3 col = eval_atmosphere(dir, sun_dir);
		if (dir.y > 0.02) {
			float tc = shell_dist(dir.y, (H_BOTTOM + H_TOP) * 0.5);
			vec2 w_uv = dir.xz * tc * 0.052 + vec2(t * 0.0022, t * 0.0009);
			vec4 w = texture(u_weather_tex, w_uv);
			float cov_raw = mix(w.r, 0.52 + w.a * 0.48, u_rain);
			float cov_lo = clamp(1.0 - u_cloud_coverage * 1.65, 0.02, 0.78);
			float cov_hi = clamp(1.0 - u_cloud_coverage * 0.65, 0.22, 0.98);
			float c_tint = smoothstep(cov_lo, cov_hi, cov_raw) * smoothstep(0.02, 0.16, dir.y) * 0.38;
			vec3 env_cld = mix(vec3(0.95, 0.96, 0.98), vec3(1.10, 0.64, 0.40), u_dusk);
			env_cld = mix(env_cld, vec3(0.20, 0.23, 0.28), u_rain);
			env_cld = mix(env_cld, vec3(0.010, 0.014, 0.024), u_night);
			col = mix(col, env_cld, c_tint);
		}
		COLOR = col;
	} else {
		vec3 col = eval_atmosphere(dir, sun_dir);

		// Clear-night stars above horizon
		if (u_night > 0.2 && dir.y > 0.04 && u_rain < 0.65) {
			vec2 sp = dir.xz / max(dir.y, 0.08) * 140.0;
			vec2 cell = floor(sp);
			vec2 f = fract(sp) - 0.5;
			float h = hash21(cell);
			if (h > 0.992) {
				float d = length(f);
				float star = (1.0 - smoothstep(0.0, 0.24, d)) * (0.5 + 0.5 * sin(t * 2.0 + h * 60.0));
				col += vec3(0.85, 0.91, 1.0) * star * 1.4 * u_night * (1.0 - u_rain) * smoothstep(0.04, 0.25, dir.y);
			}
		}

		vec4 cld = QUARTER_RES_COLOR;

		// Limb-darkened sun disk occluded by cloud transmittance (perceptual angular scale + chord-angle AA)
		if (u_night < 0.8 && u_rain < 0.75) {
			float cos_s = dot(dir, sun_dir);
			if (cos_s > 0.94) {
				float sun_angle = 2.0 * asin(clamp(0.5 * length(dir - sun_dir), 0.0, 1.0));
				float radius = mix(radians(1.55), radians(1.95), u_dusk);
				float aa = max(fwidth(sun_angle), 0.00035);
				float sun_edge = 1.0 - smoothstep(radius - aa, radius + aa, sun_angle);
				if (sun_edge > 0.0) {
					float r_norm = clamp(sun_angle / max(radius, 1e-4), 0.0, 1.0);
					float sun_limb = pow(clamp(1.0 - r_norm * r_norm, 0.0, 1.0), 0.35);
					vec3 sun_col = mix(vec3(13.5, 12.2, 9.8), vec3(17.5, 7.0, 2.6), u_dusk) * (0.65 + 0.35 * sun_limb);
					float sun_occ = 1.0 - clamp(cld.a * 0.96, 0.0, 1.0);
					col += sun_col * sun_edge * sun_occ * (1.0 - u_rain) * (1.0 - u_night);
				}
			}
		}

		// Daytime heavy-rain translucent cloud-diffused solar glow
		if (u_night < 0.45 && u_rain >= 0.70 && dir.y > 0.02) {
			float cos_r = dot(dir, sun_dir);
			if (cos_r > 0.90) {
				float r_angle = 2.0 * asin(clamp(0.5 * length(dir - sun_dir), 0.0, 1.0));
				float rain_cld_glow = exp(-r_angle / radians(5.5)) * (0.28 + 0.72 * (1.0 - cld.a * 0.68));
				cld.rgb += vec3(0.16, 0.19, 0.23) * rain_cld_glow * smoothstep(0.65, 0.90, u_rain);
			}
		}

		// Cloud-veiled moon disk & translucent wet-cloud lunar corona
		if (u_night > 0.45 && dir.y > 0.02) {
			float cos_m = dot(dir, sun_dir);
			if (cos_m > 0.90) {
				float moon_angle = 2.0 * asin(clamp(0.5 * length(dir - sun_dir), 0.0, 1.0));
				float m_rad = radians(1.50);
				float m_aa = max(fwidth(moon_angle), 0.00035);
				float m_disk = 1.0 - smoothstep(m_rad - m_aa, m_rad + m_aa, moon_angle);
				float night_w = smoothstep(0.45, 0.90, u_night);
				if (m_disk > 0.0) {
					vec3 m_up = abs(sun_dir.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
					vec3 m_rt = normalize(cross(m_up, sun_dir));
					vec3 m_uv_up = cross(sun_dir, m_rt);
					vec2 d_uv = vec2(dot(dir - sun_dir, m_rt), dot(dir - sun_dir, m_uv_up)) / max(m_rad, 1e-4);
					float limb = sqrt(clamp(1.0 - dot(d_uv, d_uv) * 0.78, 0.12, 1.0));
					float mare1 = sin(d_uv.x * 2.4 + 0.6) * cos(d_uv.y * 2.1 - 0.3);
					float mare2 = sin(d_uv.x * 5.3 - d_uv.y * 3.7 + 1.4) * 0.45;
					float mare = clamp(0.82 + 0.18 * (mare1 + mare2), 0.62, 1.0);
					float cld_veil = pow(clamp(1.0 - cld.a * 1.05, 0.0, 1.0), 1.55);
					vec3 moon_rgb = vec3(0.24, 0.28, 0.36) * (1.0 - u_rain * 0.42) * limb * mare;
					col += moon_rgb * m_disk * cld_veil * night_w;
				}
				float through_cld = exp(-moon_angle / radians(3.6)) * (0.18 + 0.82 * (1.0 - cld.a * 0.72)) * cld.a;
				cld.rgb += vec3(0.034, 0.048, 0.074) * through_cld * night_w;
			}
		}

		col = col * (1.0 - cld.a) + cld.rgb;
		COLOR = col;
	}
}
