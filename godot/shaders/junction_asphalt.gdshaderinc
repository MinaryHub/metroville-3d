uniform vec3 asphalt_base : source_color = vec3(0.075, 0.078, 0.084);
uniform float congestion_tint = 0.0;
#include "res://shaders/city_common.gdshaderinc"

varying vec3 v_world_pos;
varying vec3 v_wn_road;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 v_world_n;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn_road = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	v_world_n = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	// World-space micro asphalt grain matching road_pbr.gdshader seamlessly (zero UV distortion on junctions!)
	float grain = 0.0;
	vec3 col = asphalt_base;
	if (low_gfx < 0.5) {
	float near_g = smoothstep(120.0, 15.0, length(CAMERA_POSITION_WORLD - v_world_pos));
	grain = (c_noise(v_world_pos.xz * 5.0) - 0.5) * 0.045 + (c_noise(v_world_pos.xz * 21.0) - 0.5) * 0.04 * near_g;
	float macro = (c_noise(v_world_pos.xz * 0.15) - 0.5) * 0.03;
	// tyre polish in the middle of the box junction
	float wear = (c_noise(v_world_pos.xz * 0.6) - 0.5) * 0.03;
	col += vec3(grain + macro + wear);
	col *= c_cloud(v_world_pos.xz);
	}

	if (congestion_tint > 0.01) {
		vec3 heat = mix(vec3(0.14, 0.80, 0.36), vec3(0.96, 0.24, 0.22), clamp(congestion_tint, 0.0, 1.0));
		col = mix(col, heat, 0.58);
	}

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
