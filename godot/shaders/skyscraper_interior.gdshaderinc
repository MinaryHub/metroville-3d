// Building facades: windows laid out per wall, recessed panes with sky reflections, rooms behind the glass,
// storefronts, roofs and night lighting.
//
// Baked by BuildingBuilder:
//   UV   0..1 across and up each wall (roof: across x / z)
//   UV2  wall size in metres; y < 0 when the wall does not start at the ground; x = 0: not baked (world mapping)
//   COLOR.rgb facade tint, COLOR.a = 1 - (shopfront*128 + abandoned*64 + seed6) / 255

#include "res://shaders/city_common.gdshaderinc"

uniform vec3 facade_color : source_color = vec3(0.84, 0.88, 0.92);
uniform vec3 glass_tint : source_color = vec3(0.32, 0.55, 0.78);
uniform float floors_per_meter = 0.28;
uniform float windows_per_meter = 0.25;
uniform float mullion_width = 0.14;
uniform float punched = 0.0;   // 1 = masonry wall with window openings, 0 = glass curtain wall
uniform float brick = 0.0;     // 1 = visible brick courses

varying vec3 v_world_pos;
varying vec3 v_world_norm;
varying vec4 v_attr;
varying vec2 v_dim;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = MODEL_NORMAL_MATRIX * NORMAL;
	v_attr = COLOR;
	v_dim = UV2;
}

void fragment() {
	vec3 n = normalize(v_world_norm);
	vec3 to_cam = CAMERA_POSITION_WORLD - v_world_pos;
	float cam_d = length(to_cam);
	vec3 v = to_cam / cam_d;
	float code = floor((1.0 - v_attr.a) * 255.0 + 0.5);
	float shopfront = step(127.5, code);
	code -= shopfront * 128.0;
	float abandoned = step(63.5, code);
	code -= abandoned * 64.0;
	float seed = code * 0.15625;
	float lay = mod(code, 4.0);      // how this building's windows are set out
	bool lite = low_gfx > 0.5;
	vec3 fcol = facade_color * v_attr.rgb * 0.86;
	vec3 emission = vec3(0.0);
	vec3 albedo;
	float rough = 0.86;
	float spec = 0.35;
	vec3 wn = n;

	if (n.y > 0.6) {
		// Flat roof: waterproofed concrete with stains and sheet seams, a pale parapet rim and its shade
		bool green_roof = punched > 0.5 && fract(seed * 1.7) < 0.55;
		vec3 base = green_roof ? vec3(0.20, 0.33, 0.24) : mix(vec3(0.36, 0.36, 0.35), fcol, 0.22);
		if (lite) {
			base = green_roof ? vec3(0.25, 0.44, 0.32) : vec3(0.53, 0.525, 0.51);      // (the roofs of the real models)
		}
		if (!lite) {
			float blot = c_noise(v_world_pos.xz * 0.35 + seed) * 0.6 + c_noise(v_world_pos.xz * 1.9) * 0.4;
			base *= 0.74 + 0.46 * blot;
			vec2 s2 = abs(fract(v_world_pos.xz * 0.28) - 0.5);
			base *= 1.0 - 0.16 * step(0.485, max(s2.x, s2.y)) * smoothstep(420.0, 120.0, cam_d);
		}
		if (v_dim.x > 0.5) {
			vec2 e = min(UV, 1.0 - UV) * abs(v_dim);
			float rim = min(e.x, e.y);
			base = mix(base, base * 0.62, smoothstep(1.7, 0.45, rim));
			base = mix(base, fcol * 0.82, step(rim, 0.42));
		}
		albedo = base * mix(1.0, 0.6, abandoned);
		rough = mix(0.92, 0.35, city_wet);
	} else {
		// ---- wall space: metres along the wall (x), up (y), out of the wall (z) ----
		vec3 tang = normalize(vec3(n.z, 0.0, -n.x) + vec3(1e-5, 0.0, 0.0));
		float wall_w = v_dim.x;
		float wall_h = abs(v_dim.y);
		float up_m = UV.y * wall_h;            // height above the foot of this wall
		vec2 cells;
		vec2 grid;
		if (wall_w > 0.5) {
			cells = max(floor(vec2(wall_w * windows_per_meter, wall_h * floors_per_meter) + 0.5), vec2(1.0));
			grid = UV * cells;
		} else {
			grid = vec2(dot(v_world_pos, tang) * windows_per_meter, v_world_pos.y * floors_per_meter);
			up_m = 100.0;
			wall_h = 200.0;
			cells = vec2(1.0);
		}
		vec2 csz = wall_w > 0.5 ? vec2(wall_w, wall_h) / cells : vec2(1.0 / windows_per_meter, 1.0 / floors_per_meter);
		vec2 fw = fwidth(grid);
		float px = max(fw.x, fw.y);
		float far = smoothstep(0.28, 0.75, px);   // windows approach pixel size: blend to their average
		vec2 cell = floor(grid);
		vec2 f = fract(grid);

		// Window opening inside the cell
		vec2 lo;
		vec2 hi;
		if (punched > 0.5) {
			if (lay < 0.5) {            // single windows
				lo = vec2(0.20, 0.27);
				hi = vec2(0.80, 0.85);
			} else if (lay < 1.5) {     // ribbon windows between light bands
				lo = vec2(0.03, 0.38);
				hi = vec2(0.97, 0.84);
			} else if (lay < 2.5) {     // tall windows between piers
				lo = vec2(0.28, 0.13);
				hi = vec2(0.74, 0.90);
			} else {                    // pairs
				float odd = mod(cell.x, 2.0);
				lo = vec2(mix(0.28, 0.05, odd), 0.26);
				hi = vec2(mix(0.95, 0.72, odd), 0.86);
			}
		} else {
			if (lay < 1.5) {            // full grid
				lo = vec2(mullion_width * 0.42, mullion_width * 0.9);
				hi = vec2(1.0 - mullion_width * 0.42, 1.0 - mullion_width * 0.35);
			} else if (lay < 2.5) {     // glass bands and pale spandrels
				lo = vec2(0.03, 0.32);
				hi = vec2(0.97, 0.95);
			} else {                    // upright fins
				lo = vec2(0.17, 0.05);
				hi = vec2(0.83, 0.97);
			}
		}
		vec2 op = vec2(c_step(lo.x, f.x, fw.x) * (1.0 - c_step(hi.x, f.x, fw.x)), c_step(lo.y, f.y, fw.y) * (1.0 - c_step(hi.y, f.y, fw.y)));
		float area = (hi.x - lo.x) * (hi.y - lo.y);
		float win = mix(op.x * op.y, area, far);

		// Per-window randomness that stays stable when several windows fall into one pixel
		float mip = exp2(max(0.0, ceil(log2(max(px, 1e-3)))));
		vec2 rid = floor(grid / mip) + vec2(seed * 17.0, seed * 5.0 + floor(n.x * 3.0) * 7.0);
		float r1 = c_hash(rid);
		float r2 = c_hash(rid * 1.73 + vec2(11.4, 5.2));

		vec3 vt = vec3(dot(v, tang), v.y, max(dot(v, n), 0.08));
		vec3 st = vec3(dot(sun_dir, tang), sun_dir.y, dot(sun_dir, n));
		float dep = punched > 0.5 ? 0.24 : 0.10;
		float shade = 1.0;       // shadow of the reveal on the pane
		float reveal = 0.0;
		vec2 fp = f;
		if (!lite && far < 0.99) {
			// recessed pane: look past the edge of the opening
			fp = f - vt.xy / vt.z * dep / csz;
			vec2 ins = step(lo, fp) * step(fp, hi);
			reveal = (1.0 - ins.x * ins.y) * (1.0 - far);
			if (st.z > 0.02) {
				vec2 sp = fp + st.xy / st.z * dep / csz;
				vec2 sl = smoothstep(lo - 0.02, lo + 0.02, sp) * (1.0 - smoothstep(hi - 0.02, hi + 0.02, sp));
				shade = mix(0.42, 1.0, sl.x * sl.y);
			}
			shade = mix(shade, 0.8, far);
		} else {
			// cheap version: the lintel shades the top of the pane
			shade = mix(1.0 - 0.45 * smoothstep(hi.y - 0.16, hi.y - 0.02, f.y), 0.82, far);
		}

		// ---- glass ----
		float curtain = step(0.42, r2) * step(mix(0.35, 0.95, fract(r2 * 7.3)), (fp.y - lo.y) / (hi.y - lo.y));
		vec3 room = vec3(0.10, 0.11, 0.12) * (0.55 + 0.9 * r1);
		float room_light = 0.62;
		if (!lite && far < 0.6) {
			// a real room behind the pane: ray / box intersection in metres
			vec3 ro = vec3(fp * csz, 0.0);
			vec3 rd = vec3(-vt.xy, vt.z);
			vec3 rs = vec3(csz, 3.6 + 2.0 * r1);
			vec3 tw = (mix(vec3(0.0), rs, step(0.0, rd)) - ro) / (rd + vec3(1e-4) * sign(rd + 1e-6));
			float th = min(min(tw.x, tw.y), tw.z);
			vec3 hit = ro + rd * th;
			float back = step(tw.z, min(tw.x, tw.y));
			float ceilf = step(tw.y, min(tw.x, tw.z)) * step(0.0, rd.y);
			vec3 paint = mix(vec3(0.50, 0.46, 0.40), vec3(0.42, 0.46, 0.50), step(0.5, fract(r1 * 9.0)));
			room_light = (0.45 + 0.35 * back + 0.75 * ceilf) * (1.0 - 0.10 * hit.z);
			// furniture silhouettes against the back wall
			float furn = back * step(hit.y, 0.9 + 0.7 * c_hash(vec2(floor(hit.x * 1.4), r1 * 40.0)));
			room = paint * room_light * 0.34 * (1.0 - 0.55 * furn);
			room_light *= 1.0 - 0.5 * furn;
		}
		room = mix(room, vec3(0.58, 0.55, 0.50) * (0.75 + 0.35 * r1), curtain * 0.8 * punched + curtain * 0.35 * (1.0 - punched));

		// each pane sits at a slightly different angle, so reflections break up like real glazing
		vec3 pn = normalize(n + (tang * (r1 - 0.5) + vec3(0.0, r2 - 0.5, 0.0)) * 0.055 * (1.0 - 0.6 * far));
		vec3 rdir = reflect(-v, pn);
		float ndv = clamp(dot(n, v), 0.0, 1.0);
		float fres = pow(1.0 - ndv, 5.0);
		float mirror = punched > 0.5 ? 0.12 + 0.80 * fres : 0.46 + 0.52 * fres;
		vec3 env = c_sky(normalize(rdir + vec3(0.0, 0.42, 0.0)));   // lifted: seen from above, glass still shows sky
		if (!lite && rdir.y < 0.42) {
			// the skyline across the street
			float az = atan(rdir.x, rdir.z) * 9.0 + v_world_pos.y * 0.004;
			float bh = 0.05 + 0.30 * c_hash(vec2(floor(az), 3.0 + floor(seed)));
			env = mix(env, sky_hor * vec3(0.36, 0.39, 0.44) * (0.7 + 0.6 * c_hash(vec2(floor(az), 9.0))),
				smoothstep(bh + 0.015, bh - 0.015, rdir.y + 0.12) * mix(0.62, 0.22, smoothstep(0.0, -0.45, rdir.y)));   // seen from above: more sky
		}
		env = mix(env, sky_hor * 0.9 + sky_top * 0.25, 0.42 * (1.0 - punched));      // the bright lower sky dominates in curtain walls
		vec3 tint = mix(vec3(1.0), sqrt(glass_tint) * 1.35, 0.8);
		vec3 glass = mix(room * tint, glass_tint * 0.10, (1.0 - punched) * 0.35) * shade;
		vec3 glass_em = env * tint * mirror * (0.55 + 0.45 * shade) * mix(0.78, 1.12, UV.y * (1.0 - punched));   // towers brighten towards the sky

		// ---- wall ----
		vec3 wall = fcol;
		float along = grid.x * csz.x;
		float up_abs = grid.y * csz.y;
		if (punched > 0.5) {
			if (!lite) {
				if (brick > 0.5) {
					vec2 bq = vec2(along / 0.44, up_abs / 0.15);
					float near_w = smoothstep(0.55, 0.18, max(fwidth(bq.x), fwidth(bq.y)));
					bq.x += 0.5 * mod(floor(bq.y), 2.0);
					vec2 bf = fract(bq);
					float mortar = 1.0 - step(0.06, bf.x) * step(0.14, bf.y);
					float bv = c_hash(floor(bq));
					wall *= mix(1.0, 0.80 + 0.36 * bv, near_w);
					wall = mix(wall, vec3(0.50, 0.47, 0.43), mortar * 0.55 * near_w);
				} else {
					// panel joints at every floor and second bay
					float jy = 1.0 - smoothstep(0.0, 0.02 + fw.y, min(f.y, 1.0 - f.y));
					float jx = 1.0 - smoothstep(0.0, 0.015 + fw.x, abs(fract(grid.x * 0.5) - 0.5) * 2.0 - 0.0);
					wall *= 1.0 - (0.20 * jy + 0.10 * jx) * (1.0 - far);
				}
				// rain streaks and soot
				float grime = c_noise(vec2(along * 1.6, up_abs * 0.12)) * 0.55 + c_noise(vec2(along * 0.25, up_abs * 0.35)) * 0.45;
				wall *= 0.84 + 0.24 * grime;
				// sill below the window: light ledge, stain under it
				float sx = step(lo.x - 0.04, f.x) * step(f.x, hi.x + 0.04);
				float ledge = step(lo.y - 0.045, f.y) * step(f.y, lo.y) * sx;
				wall = mix(wall, min(wall * 1.25 + 0.05, vec3(0.75)), ledge * (1.0 - far));
				wall *= 1.0 - 0.26 * sx * smoothstep(lo.y - 0.22, lo.y - 0.05, f.y) * (1.0 - step(lo.y - 0.045, f.y)) * (1.0 - far);
			} else {
				wall *= 0.92 + 0.10 * r2;
			}
		} else {
			// curtain wall: metal mullions and dark glass spandrels between floors
			float spandrel = 1.0 - step(lo.y, f.y);
			wall = lay > 1.5 ? wall * (lay > 2.5 ? 0.92 : 0.86) : mix(wall * 0.80, wall * 0.55, spandrel * 0.6);
			rough = 0.42;
			spec = 0.5;
		}
		// a darker stone base under two floors of the lighter styles
		if (punched > 0.5 && lay > 0.5 && v_dim.y > 0.0 && wall_h > 14.0) {
			wall *= mix(vec3(0.58, 0.56, 0.55), vec3(1.0), step(csz.y * 2.0, up_m));
		}
		// reveal sides: lit sill, dark head
		vec3 rev = wall * mix(0.95, 0.40, step(hi.y, fp.y + 0.001)) * mix(1.0, 0.62, step(fp.x, lo.x) + step(hi.x, fp.x));

		vec3 inner = mix(glass, rev, reveal);
		vec3 inner_em = glass_em * (1.0 - reveal);
		albedo = mix(wall, inner, win);
		emission = inner_em * win;
		float glassy = win * (1.0 - reveal);
		rough = mix(rough, 0.09, glassy);
		spec = mix(spec, 0.55, glassy);
		wn = normalize(mix(n, pn, glassy * 0.7));

		// ---- lights in the windows ----
		float dusk = clamp(city_night, 0.0, 1.0);
		if (dusk > 0.01) {
			float lit;
			vec3 lamp;
			if (punched > 0.5) {
				lit = mix(step(1.0 - 0.46 * dusk, r1), 0.40 * dusk, smoothstep(0.8, 1.8, px));
				lamp = mix(vec3(1.0, 0.62, 0.30), vec3(1.0, 0.84, 0.62), r2);
				lamp = mix(lamp, vec3(0.62, 0.80, 1.0), step(0.93, r2));     // television light
			} else {
				float fl = c_hash(vec2(rid.y, seed * 3.1));                  // whole office floors stay lit
				lit = step(1.0 - mix(0.14, 0.80, step(0.52, fl)) * dusk, r1);
				lit = mix(lit, 0.45 * dusk, smoothstep(0.8, 1.8, px));
				lamp = mix(vec3(1.0, 0.86, 0.66), vec3(0.86, 0.94, 1.0), step(0.6, fract(fl * 7.0)));
			}
			float glow = (0.35 + 0.65 * r2) * mix(1.0, 0.55, curtain) * mix(room_light * 1.35, 0.85, far);
			emission += lamp * lit * glow * win * (1.0 - reveal) * mix(0.95, 1.5, max(far, low_gfx));
		}

		// ---- street level: shops ----
		if (shopfront > 0.5 && v_dim.y > 0.0 && up_m < 4.7 && wall_h > 3.0) {
			float bays = max(floor(wall_w / 4.6 + 0.5), 1.0);
			float bx = UV.x * bays;
			float id = c_hash(vec2(floor(bx) + 3.0, seed * 9.0 + floor(n.x * 2.0 + n.z * 5.0)));
			float u = fract(bx);
			vec3 brand = 0.5 + 0.5 * cos(6.2831 * (id + vec3(0.0, 0.36, 0.66)));
			brand = mix(brand, vec3(dot(brand, vec3(0.33))), 0.42) * 0.62;
			float dn = clamp(city_night, 0.0, 1.0);
			if (up_m > 3.35) {
				// signboard with lettering
				float edge = step(0.03, u) * step(u, 0.97) * step(3.5, up_m) * step(up_m, 4.55);
				vec2 lq = vec2(u * 11.0, (up_m - 3.72) / 0.60);
				float glyph = step(0.0, lq.y) * step(lq.y, 1.0) * step(2.0, lq.x) * step(lq.x, 3.0 + 5.0 * id)
					* step(0.18, fract(lq.x)) * step(0.38, c_hash(floor(vec2(lq.x * 4.0, lq.y * 4.0)) + id * 50.0));
				vec3 sign_c = mix(brand, vec3(0.92), glyph * smoothstep(260.0, 90.0, cam_d));
				albedo = mix(wall * 0.5, sign_c, edge);
				emission = sign_c * edge * dn * 0.85;
				rough = 0.45;
			} else {
				float frame = 1.0 - step(0.035, u) * step(u, 0.965) * step(0.30, up_m) * step(up_m, 3.22);
				float door = step(0.62, u) * step(u, 0.84);
				frame = max(frame, step(abs(u - 0.62), 0.012) + step(abs(u - 0.84), 0.012));
				vec2 par = lite ? vec2(0.0) : vt.xy / vt.z * 0.22;
				vec2 g = vec2(u * 9.0 - par.x, (up_m - par.y) * 2.0);
				float goods = c_hash(floor(g * vec2(1.6, 1.0)) + id * 31.0);
				float board = smoothstep(0.16, 0.05, fract(g.y));
				vec3 shelf = mix(vec3(0.46, 0.38, 0.29), 0.5 + 0.5 * cos(6.2831 * (goods + vec3(0.0, 0.33, 0.67))), 0.10) * (0.62 + 0.30 * goods) * (1.0 - 0.45 * board);
				shelf = mix(shelf, vec3(0.52, 0.47, 0.40), smoothstep(1.9, 2.3, up_m));   // bright back wall above the shelves
				shelf = mix(shelf, vec3(0.30, 0.26, 0.22) * 0.7, smoothstep(0.35, 0.9, fwidth(u) * 14.0));
				shelf *= mix(1.0, 0.55, door);
				vec3 er = c_sky(reflect(-v, n)) * (0.10 + 0.6 * fres);
				albedo = mix(shelf * 0.45, vec3(0.14, 0.145, 0.15), clamp(frame, 0.0, 1.0));
				emission = (shelf * vec3(1.0, 0.84, 0.62) * mix(0.14, 0.72, dn) + er) * (1.0 - clamp(frame, 0.0, 1.0));
				rough = mix(0.10, 0.5, frame);
			}
		}

		// soft contact darkening at the foot of the wall and under the cornice
		albedo *= v_dim.y > 0.0 ? mix(0.62, 1.0, smoothstep(0.0, 2.6, up_m)) : 1.0;
		albedo *= mix(0.82, 1.0, smoothstep(0.0, 1.4, wall_h - up_m));
		// 야간 경관 조명: tall walls washed from below, a line of light around the crown and up the corners
		if (city_glow * city_night > 0.02 && wall_h > 26.0 && wall_w > 0.5) {
			float pick = fract(seed * 2.37 + 0.13);
			vec3 hue = pick < 0.38 ? vec3(1.0, 0.76, 0.46) : (pick < 0.56 ? vec3(1.0, 0.94, 0.84) : (pick < 0.72 ? vec3(0.38, 0.70, 1.0)
				: (pick < 0.82 ? vec3(0.34, 0.96, 0.90) : (pick < 0.92 ? vec3(0.76, 0.46, 1.0) : vec3(1.0, 0.44, 0.58)))));
			float top_m = wall_h - up_m;
			float crown = smoothstep(0.5, 0.9, top_m) * (1.0 - smoothstep(1.9, 2.6, top_m)) + 0.45 * exp(-max(top_m - 1.8, 0.0) / 7.0);
			float corner = (1.0 - smoothstep(0.35, 0.75, min(UV.x, 1.0 - UV.x) * wall_w)) * step(fract(seed * 3.7), 0.5);
			float foot = exp(-up_m / 15.0) * step(0.0, v_dim.y);
			emission += hue * (crown * 1.25 + corner * 0.9 + foot * 0.42) * city_night * city_glow;
		}
		if (abandoned > 0.5) {
			albedo *= vec3(0.55, 0.52, 0.48) * (0.6 + 0.4 * r1);
			emission *= 0.08;
			rough = 0.9;
		}
	}
	if (!lite) {
		float cl = c_cloud(v_world_pos.xz);
		albedo *= cl;
	}
	ALBEDO = albedo;
	EMISSION = emission;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = spec;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
