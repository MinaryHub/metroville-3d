// Concrete paver sidewalk with granite curbs on both edges (UV.x across 0..1, UV.y = metres * 0.1)
uniform float width_m = 3.2;
uniform vec3 paver_a : source_color = vec3(0.55, 0.54, 0.52);
uniform vec3 paver_b : source_color = vec3(0.62, 0.60, 0.57);
uniform vec3 curb_col : source_color = vec3(0.68, 0.68, 0.67);

varying vec3 v_world;
#include "res://shaders/city_common.gdshaderinc"

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float across = UV.x * width_m;
	float along = UV.y * 10.0;
	float cam_d = length(CAMERA_POSITION_WORLD - v_world);
	float detail = smoothstep(260.0, 50.0, cam_d);

	// 0.6 x 0.6 m pavers, staggered rows
	vec2 tp = vec2(along / 0.6, across / 0.6);
	tp.x += step(1.0, mod(floor(tp.y), 2.0)) * 0.5;
	vec2 cell = floor(tp);
	vec2 f = fract(tp);
	float joint = 1.0 - smoothstep(0.0, 0.05, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
	float h = c_hash(cell);
	vec3 col = mix(paver_a, paver_b, h);
	col *= 1.0 - joint * 0.28 * detail;
	// grime toward the lot edge & stains
	col *= 0.92 + 0.08 * c_hash(floor(v_world.xz * 2.0)) * detail;

	// Granite curbs (0.28 m) on both edges
	float curb = step(across, 0.28) + step(width_m - 0.22, across);
	col = mix(col, curb_col, clamp(curb, 0.0, 1.0));
	// shadow line where curb meets pavers
	float cl = smoothstep(0.24, 0.30, across) * (1.0 - smoothstep(0.30, 0.42, across));
	col *= 1.0 - cl * 0.18 * detail;

	if (low_gfx < 0.5) {
		col *= c_cloud(v_world.xz) * (0.86 + 0.26 * c_noise(v_world.xz * 0.31));
	}
	col *= 1.0 - 0.38 * city_wet;
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.86, 0.7, clamp(curb, 0.0, 1.0)), 0.25, city_wet * 0.8);
	SPECULAR = 0.35;
}
