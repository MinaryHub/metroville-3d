uniform vec3 asphalt_base : source_color = vec3(0.15, 0.155, 0.165);
uniform vec3 lane_color : source_color = vec3(0.88, 0.91, 0.95);
uniform vec3 center_line_color : source_color = vec3(0.92, 0.74, 0.20);
uniform int lane_count = 4;
uniform float seg_length = 100.0;
uniform float has_start_xwalk = 0.0;
uniform float has_end_xwalk = 0.0;
uniform float has_start_stop = 0.0;   // stop line at a signalized junction on roads without a crosswalk
uniform float has_end_stop = 0.0;
uniform float congestion_tint = 0.0;
uniform float road_w = 8.0;
uniform float school_zone = 0.0;   // 어린이 보호구역: red anti-skid pavement
uniform float bus_lane = 0.0;      // 버스전용차로: blue lane line
uniform float oneway = 0.0;        // 일방통행: 1 = start→end, -1 = end→start (white centre line, arrows in every lane)
uniform float road_style = 0.0;    // 0 = normal asphalt, 1 = bus-only BRT road, 2 = pedestrian cobblestone street
#include "res://shaders/city_common.gdshaderinc"

varying vec3 v_world_pos;
varying vec3 v_wn_road;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

// Painted line of half width hw at distance d, antialiased: thin lines fade instead of breaking up into dots
float ln(float d, float hw, float w) {
	return clamp((hw - d) / w + 0.5, 0.0, 1.0) * min(1.0, 2.0 * hw / w);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn_road = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

// White straight-ahead arrow (노면 방향 표시): a = metres from tail toward the tip, l = lateral offset from lane centre
float lane_arrow(float a, float l) {
	float shaft = step(0.0, a) * step(a, 3.6) * step(abs(l), 0.17);
	float head = step(3.6, a) * step(a, 5.4) * step(abs(l), (5.4 - a) * 0.5);
	return max(shaft, head);
}

void fragment() {
	vec2 uv = UV;
	float lw = max(fwidth(uv.x), 1e-5);
	float dw = fwidth(uv.y) * 10.0 / 8.0;
	// World-space aggregate asphalt grain matching junction_asphalt.gdshader seamlessly!
	float grain = 0.0;
	float dist_start = uv.y * 10.0;
	vec3 col = asphalt_base;
	if (road_style > 1.5) {
		// Pedestrian plaza street (보행자 전용도로): warm brick/granite cobblestone pavers
		vec2 tile_uv = vec2(uv.x * road_w * 1.4, uv.y * 14.0);
		float row = floor(tile_uv.y);
		tile_uv.x += mod(row, 2.0) * 0.5;
		vec2 tf = fract(tile_uv);
		float grout = step(0.07, tf.x) * step(0.07, tf.y);
		float var_h = c_hash(floor(tile_uv));
		vec3 stone_a = vec3(0.68, 0.58, 0.48);
		vec3 stone_b = vec3(0.58, 0.46, 0.38);
		col = mix(stone_a, stone_b, var_h) * (0.86 + 0.14 * grout);
		float border = (1.0 - step(0.06, uv.x)) + step(0.94, uv.x);
		col = mix(col, vec3(0.45, 0.43, 0.42), clamp(border, 0.0, 1.0) * 0.55);
	} else {
		if (low_gfx < 0.5) {
			float near_g = smoothstep(120.0, 15.0, length(CAMERA_POSITION_WORLD - v_world_pos));
			grain = (c_noise(v_world_pos.xz * 5.0) - 0.5) * 0.045 + (c_noise(v_world_pos.xz * 21.0) - 0.5) * 0.04 * near_g;
			float macro = (c_noise(v_world_pos.xz * 0.15) - 0.5) * 0.03;
			col += vec3(grain + macro);
		}
		if (road_style > 0.5) {
			// Dedicated bus-only BRT carriageway (버스전용도로): distinctive Korean BRT crimson-red/blue lane tint
			col = mix(col, vec3(0.14, 0.24, 0.42), 0.58);
		}

		// Distance in real meters along the trimmed road ribbon (uv.y = meters * 0.1)
		float dist_end = max(0.0, seg_length - dist_start);

		// Subtle tire wear tracks centered in each lane
		float lane_phase = fract(uv.x * float(lane_count));
		float track = smoothstep(0.32, 0.0, abs(lane_phase - 0.5));
		col *= (1.0 - track * 0.10);

		float detail = 0.0;
		float across_m = uv.x * road_w;
		if (low_gfx < 0.5) {
			float cam_d = length(CAMERA_POSITION_WORLD - v_world_pos);
			detail = smoothstep(340.0, 40.0, cam_d);
			col *= 0.94 + 0.10 * c_noise(vec2(dist_start * 0.02, seg_length * 0.13));
			vec2 pg = vec2(dist_start / 7.5, across_m / 3.2);
			float ph = c_hash(floor(pg) + vec2(seg_length * 0.37, 1.7));
			vec2 pf = fract(pg);
			float inside = step(0.12, pf.x) * step(pf.x, 0.78) * step(0.15, pf.y) * step(pf.y, 0.85);
			if (ph > 0.84) {
				col = mix(col, col * (ph > 0.92 ? 1.13 : 0.84), inside * detail);
			}
			float cn = c_noise(v_world_pos.xz * 0.42 + vec2(seg_length));
			float crack = (1.0 - smoothstep(0.0, 0.022, abs(cn - 0.5))) * step(0.58, c_noise(v_world_pos.xz * 0.07 + 3.0));
			col *= 1.0 - crack * 0.38 * detail;
			float gut = 1.0 - smoothstep(0.0, 0.45, min(across_m, road_w - across_m));
			col *= 1.0 - gut * 0.22;
			float lane_c = (0.5 + 0.5 / float(lane_count)) * road_w;
			vec2 mp = vec2(mod(dist_start + 11.0, 37.0) - 18.5, across_m - lane_c);
			float md = length(mp);
			float cover = 1.0 - smoothstep(0.40, 0.46, md);
			float rim = smoothstep(0.36, 0.40, md) * cover;
			float grid = step(0.5, fract((mp.x + mp.y) * 3.5)) * 0.06;
			col = mix(col, vec3(0.17, 0.17, 0.18) + grid - rim * 0.06, cover * detail);
		}

		// Check if pixel lies in intersection approach crosswalk or stop-bar zone
		bool in_start_xwalk = (has_start_xwalk > 0.5) && (dist_start >= 0.45 && dist_start <= 3.35);
		bool in_end_xwalk = (has_end_xwalk > 0.5) && (dist_end >= 0.45 && dist_end <= 3.35);
		bool in_start_clear = ((has_start_xwalk > 0.5) && (dist_start < 4.4)) || ((has_start_stop > 0.5) && (dist_start < 1.25));
		bool in_end_clear = ((has_end_xwalk > 0.5) && (dist_end < 4.4)) || ((has_end_stop > 0.5) && (dist_end < 1.25));
		float s_lo = has_start_xwalk > 0.5 ? 3.85 : 0.70;
		float e_lo = has_end_xwalk > 0.5 ? 3.85 : 0.70;

		if (in_start_xwalk || in_end_xwalk) {
			// Crisp Korean / Cities: Skylines zebra crosswalk bars across carriageway
			float stripe_freq = float(lane_count) * 3.0;
			float stripe = step(0.42, fract(uv.x * stripe_freq));
			float margin = step(0.045, uv.x) * step(uv.x, 0.955);
			col = mix(col, lane_color, stripe * margin * 0.86);
		} else {
			// Solid white stop bars strictly on approaching right-hand lanes just behind crosswalk
			float sx0 = oneway < -0.5 ? 0.96 : 0.475;
			float ex0 = oneway > 0.5 ? 0.04 : 0.525;
			bool start_stop = (has_start_xwalk > 0.5 || has_start_stop > 0.5) && (oneway < 0.5) && (dist_start >= s_lo && dist_start <= s_lo + 0.5) && (uv.x > 0.04 && uv.x < sx0);
			bool end_stop = (has_end_xwalk > 0.5 || has_end_stop > 0.5) && (oneway > -0.5) && (dist_end >= e_lo && dist_end <= e_lo + 0.5) && (uv.x > ex0 && uv.x < 0.96);
			if (start_stop || end_stop) {
				col = mix(col, lane_color, 0.88);
			}

			col = mix(col, vec3(0.52, 0.15, 0.11) * (0.85 + 0.3 * fract(sin(dot(floor(UV * 40.0), vec2(12.9, 78.2))) * 437.5)), school_zone * 0.62);
			// Main carriageway markings (cleanly terminated before crosswalks!)
			if (!in_start_clear && !in_end_clear) {
				// Crisp outer shoulder lines (bold blue on bus-only road, white on normal roads)
				float edge = ln(abs(uv.x - 0.016), 0.009, lw) + ln(abs(uv.x - 0.984), 0.009, lw);
				vec3 edge_col = road_style > 0.5 ? vec3(0.22, 0.62, 1.0) : lane_color;
				col = mix(col, edge_col, clamp(edge, 0.0, 1.0) * (road_style > 0.5 ? 0.92 : 0.62));

				// Realistic 3m dash / 5m gap white lane dividers
				float dash = mix(step(0.625, fract(dist_start / 8.0)), 0.375, smoothstep(0.3, 0.9, dw));
				// Center divider (omitted on 1-lane highway ramps!)
				if (lane_count >= 2) {
					float cd = abs(uv.x - 0.5);
					if (abs(oneway) > 0.5) {
						col = mix(col, lane_color, ln(cd, 0.010, lw) * dash * 0.84);
					} else {
						float yellow_line = ln(abs(cd - 0.015), 0.007, lw);
						col = mix(col, center_line_color, yellow_line * 0.90);
					}
				}
				if (lane_count == 4) {
					float l4 = ln(abs(uv.x - 0.25), 0.010, lw) + ln(abs(uv.x - 0.75), 0.010, lw);
					if (bus_lane > 0.5) {
						col = mix(col, vec3(0.10, 0.36, 0.86), clamp(l4 * 1.6, 0.0, 1.0) * 0.92);
					} else {
						col = mix(col, lane_color, clamp(l4, 0.0, 1.0) * dash * 0.84);
					}
				} else if (lane_count >= 6) {
					float l6 = ln(abs(uv.x - 0.1667), 0.008, lw)
						+ ln(abs(uv.x - 0.3333), 0.008, lw)
						+ ln(abs(uv.x - 0.6667), 0.008, lw)
						+ ln(abs(uv.x - 0.8333), 0.008, lw);
					col = mix(col, lane_color, clamp(l6, 0.0, 1.0) * dash * 0.84);
				}
				// Direction arrows in each approach lane ahead of the stop line
				float lane_w = road_w / float(lane_count);
				float lane_mid = (floor(across_m / lane_w) + 0.5) * lane_w;
				float arr = 0.0;
				if (has_end_xwalk > 0.5 && (uv.x > 0.5 || oneway > 0.5) && oneway > -0.5) arr = lane_arrow(13.5 - dist_end, across_m - lane_mid);
				if (has_start_xwalk > 0.5 && (uv.x < 0.5 || oneway < -0.5) && oneway < 0.5) arr = max(arr, lane_arrow(13.5 - dist_start, across_m - lane_mid));
				if (oneway > 0.5) arr = max(arr, lane_arrow(mod(dist_start, 42.0) - 18.0, across_m - lane_mid));
				if (oneway < -0.5) arr = max(arr, lane_arrow(mod(dist_end, 42.0) - 18.0, across_m - lane_mid));
				col = mix(col, lane_color, arr * 0.85 * detail);
			} else {
				// Continuous edge lines & solid center divider between stop-bar and crosswalk
				float edge = (1.0 - step(0.020, uv.x)) + step(0.980, uv.x);
				col = mix(col, lane_color, clamp(edge, 0.0, 1.0) * 0.55);
				if (lane_count >= 2) {
					float cd = abs(uv.x - 0.5);
					float yellow_line = step(0.008, cd) * (1.0 - step(0.022, cd));
					col = mix(col, center_line_color, yellow_line * 0.88);
				}
			}
		}
	}

	if (congestion_tint > 0.01) {
		vec3 heat = mix(vec3(0.14, 0.80, 0.36), vec3(0.96, 0.24, 0.22), clamp(congestion_tint, 0.0, 1.0));
		col = mix(col, heat, 0.58);
	}

	if (low_gfx < 0.5) {
		col *= c_cloud(v_world_pos.xz);
	}
	// Rain: darker, glossier asphalt with standing water in the hollows
	float puddle = 0.0;
	if (city_wet > 0.01) {
		puddle = city_wet * (low_gfx > 0.5 ? 0.45 : mix(0.35, 1.0, smoothstep(0.48, 0.66, c_noise(v_world_pos.xz * 0.23) * 0.7 + c_noise(v_world_pos.xz * 0.9) * 0.3)));
		col *= 1.0 - 0.42 * city_wet;
	}
	ALBEDO = col;
	// Aggregate micro-normal from the engine noise texture (top surfaces only)
	if (low_gfx < 0.5 && abs(v_wn_road.y) > 0.5) {
		vec3 an = texture(asphalt_normal, v_world_pos.xz * 0.6).rgb * 2.0 - 1.0;
		float nf = smoothstep(150.0, 10.0, length(CAMERA_POSITION_WORLD - v_world_pos));
		vec3 wn = normalize(vec3(an.x * 0.6 * nf * (1.0 - puddle), 1.0, an.y * 0.6 * nf * (1.0 - puddle)));
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	}
	vec3 vd = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float fr = 0.03 + 0.75 * pow(1.0 - clamp(vd.y, 0.0, 1.0), 4.0);
	EMISSION = vec3(1.0, 0.72, 0.42) * city_night * 0.012 + c_sky(vec3(-vd.x, vd.y, -vd.z)) * fr * puddle * 0.8;
	ROUGHNESS = mix(0.80 + grain * 1.2, 0.08, puddle);
	METALLIC = 0.0;
	SPECULAR = 0.4;
}
