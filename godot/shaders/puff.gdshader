shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

// Soft billboards for smoke, dust and flame (CityFX moves them): INSTANCE_CUSTOM = size, spin, alpha, heat
global uniform float city_night;
uniform float fire = 3.2;
varying vec4 v_c;
varying flat float v_heat;

void vertex() {
	vec4 vp = VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	vec2 q = UV * 2.0 - 1.0;
	float a = INSTANCE_CUSTOM.y;
	vp.xy += mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * q * INSTANCE_CUSTOM.x;
	VERTEX = vp.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_c = vec4(COLOR.rgb, INSTANCE_CUSTOM.z);
	v_heat = INSTANCE_CUSTOM.w;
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
	float d = length(q);
	float n = noise(UV * 5.0 + v_c.a * 3.0) * 0.6 + noise(UV * 11.0) * 0.4;
	float a = smoothstep(1.0, 0.15, d + (n - 0.5) * 0.7);
	float lit = 0.72 + 0.28 * clamp(q.y * -0.8 + q.x * 0.3 + n * 0.5, -1.0, 1.0);
	vec3 smoke = v_c.rgb * lit * mix(1.0, 0.13, city_night);
	ALBEDO = mix(smoke, vec3(1.0, 0.52 + 0.3 * (1.0 - d), 0.16) * fire, v_heat);
	ALPHA = a * v_c.a;
}
