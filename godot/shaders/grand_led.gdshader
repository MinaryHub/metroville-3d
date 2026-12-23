shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Light skins of the national projects: colours drift around (or up) the building at night, plain pale panels by day.
#include "res://shaders/city_common.gdshaderinc"

uniform vec3 col_a : source_color = vec3(0.25, 0.45, 1.0);
uniform vec3 col_b : source_color = vec3(1.0, 0.30, 0.75);
uniform vec3 col_c : source_color = vec3(1.0, 0.85, 0.45);
uniform vec3 day_col : source_color = vec3(0.86, 0.88, 0.92);
uniform float speed = 0.6;
uniform float rise = 0.0;        // 0 colours travel around, 1 upwards
uniform float energy = 2.6;
uniform float day_glow = 0.0;

varying vec3 v_l;

void vertex() {
	v_l = VERTEX;
}

void fragment() {
	float ang = atan(v_l.x, v_l.z);
	float t = TIME * speed;
	float around = 0.5 + 0.5 * sin(ang * 3.0 + v_l.y * 0.10 - t * 2.0);
	float up = 0.5 + 0.5 * sin(v_l.y * 0.045 - t * 1.6 + ang);
	float w = mix(around, up, rise);
	float w2 = 0.5 + 0.5 * sin(t * 0.7 + v_l.y * 0.03 + ang);
	vec3 c = mix(mix(col_a, col_b, w), col_c, w2 * 0.45);
	float cells = 0.72 + 0.28 * step(0.18, fract(v_l.y * 0.9)) * step(0.12, fract(ang * 38.0));
	float n = max(city_night, day_glow);
	ALBEDO = mix(day_col, c * 0.25, n);
	EMISSION = c * energy * n * cells;
	ROUGHNESS = 0.35;
	METALLIC = 0.1;
}
