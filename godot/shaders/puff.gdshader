shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

// Billowing billboards for smoke, dust and flame (CityFX moves them): INSTANCE_CUSTOM = size, spin, alpha, heat
global uniform float city_night;
uniform float fire = 3.2;
varying vec4 v_c;
varying vec2 v_o;
varying flat float v_heat;
varying flat float v_seed;

void vertex() {
	vec4 vp = VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	vec2 q = UV * 2.0 - 1.0;
	float a = INSTANCE_CUSTOM.y;
	v_o = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * q;
	vp.xy += v_o * INSTANCE_CUSTOM.x;
	VERTEX = vp.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_c = vec4(COLOR.rgb, INSTANCE_CUSTOM.z);
	v_heat = INSTANCE_CUSTOM.w;
	v_seed = fract(a * 7.31) * 19.0;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	vec2 s = UV + v_seed;
	float n = noise(s * 3.5) * 0.55 + noise(s * 8.0) * 0.30 + noise(s * 17.0) * 0.15;
	float a = 1.0 - smoothstep(0.42, 0.90, length(q) + (n - 0.5) * 0.9);
	// each billow is lit from above and dark in its creases
	float lit = 0.60 + 0.40 * clamp(0.45 + v_o.y * 0.55 + (n - 0.5) * 1.5, 0.0, 1.0);
	vec3 smoke = v_c.rgb * lit * mix(vec3(1.0), vec3(0.12, 0.14, 0.19), city_night);
	ALBEDO = mix(smoke, vec3(1.0, 0.50 + 0.35 * a, 0.16) * fire, v_heat);
	ALPHA = a * v_c.a;
}
