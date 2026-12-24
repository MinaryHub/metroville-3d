shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;

// Distant buildings on phones (scripts/far_view.gd): plain boxes with the average look of the facade shader once
// its windows have shrunk to pixels. COLOR.rgb = wall colour, COLOR.a = 0 plain, 0.25 / 0.5 masonry with windows
// (grey / green roof), 1 curtain wall
#include "res://shaders/city_common.gdshaderinc"

varying vec3 v_pos;
varying vec3 v_norm;
varying vec4 v_col;

void vertex() {
	v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_norm = MODEL_NORMAL_MATRIX * NORMAL;
	v_col = COLOR;
}

void fragment() {
	vec3 n = normalize(v_norm);
	vec3 albedo = v_col.rgb;
	vec3 emission = vec3(0.0);
	float kind = v_col.a;
	if (kind > 0.1) {
		if (n.y > 0.6) {
			albedo = mix(vec3(0.53, 0.525, 0.51), vec3(0.25, 0.44, 0.32), step(0.4, kind) * step(kind, 0.75));
		} else {
			float curtain = step(0.75, kind);
			float area = mix(0.348, 0.75, curtain);
			vec3 v = normalize(CAMERA_POSITION_WORLD - v_pos);
			vec3 tint = mix(vec3(0.45, 0.53, 0.60), vec3(0.52, 0.76, 1.0), curtain);
			vec3 r = reflect(-v, n);
			float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 5.0);
			albedo = mix(v_col.rgb * mix(0.97, 0.72, curtain), mix(vec3(0.17, 0.17, 0.16), vec3(0.06, 0.08, 0.10), curtain), area);
			emission = c_sky(normalize(r + vec3(0.0, 0.42, 0.0))) * tint * mix(0.12 + 0.80 * fres, 0.46 + 0.52 * fres, curtain) * 0.72 * area;
			if (city_night > 0.01) {
				// a few storeys share one light level, so towers still sparkle a little
				float lit = c_hash(floor(vec2(v_pos.x + v_pos.z, v_pos.y) / vec2(9.0, 7.0)));
				vec3 lamp = mix(vec3(1.0, 0.74, 0.46), vec3(0.95, 0.90, 0.82), curtain);
				emission += lamp * city_night * (0.12 + 0.60 * lit) * area * 0.75;
			}
		}
	}
	if (kind < 0.1 && n.y > 0.6) {
		float grass = step(albedo.b, albedo.r) * clamp((albedo.g - albedo.r * 1.5) * 20.0, 0.0, 1.0);
		albedo = min(albedo * (2.4 - 1.08 * grass), vec3(0.8));   // lawns and yards: matches the standard material they have up close
	}
	albedo *= 1.0 - 0.2 * city_wet;
	ALBEDO = albedo;
	EMISSION = emission;
	ROUGHNESS = 0.9;
	if (kind > 0.1) {
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);   // lit exactly like the facade shader up close
	}
}
