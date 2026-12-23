shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_disabled;

// Distant streets on phones (scripts/far_view.gd). UV.x: 0 asphalt (lane paint averaged in), 1 sidewalk, 2 pedestrian street
#include "res://shaders/city_common.gdshaderinc"

varying float v_tone;

void vertex() {
	v_tone = UV.x;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec3 col = v_tone < 0.5 ? vec3(0.052, 0.053, 0.057) : (v_tone < 1.5 ? vec3(0.60, 0.59, 0.57) : vec3(0.58, 0.48, 0.40));
	ALBEDO = col * (1.0 - 0.42 * city_wet);
	EMISSION = vec3(1.0, 0.72, 0.42) * city_night * 0.012;
	ROUGHNESS = 0.9;
}
