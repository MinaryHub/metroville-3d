shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;

// Plain coloured parts of a model in one piece (PlainPaint): COLOR = albedo, alpha = metallic (3 bits) and roughness (5 bits)
global uniform float city_night;
varying flat vec3 v_albedo;
varying flat vec2 v_surface;

void vertex() {
	v_albedo = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		v_albedo = mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	}
	// by moonlight lawns and hedges are as grey as the meadow next to them
	float green = clamp((v_albedo.g - max(v_albedo.r, v_albedo.b) * 1.25) * 12.0, 0.0, 1.0);
	v_albedo = mix(v_albedo, vec3(dot(v_albedo, vec3(0.30, 0.52, 0.18))) * vec3(0.84, 0.95, 1.10), 0.62 * city_night * green);
	// by day a mown lawn is a little lighter than the meadow, not glaring
	float grass = step(v_albedo.b, v_albedo.r) * clamp((v_albedo.g - v_albedo.r * 1.5) * 20.0, 0.0, 1.0) * smoothstep(0.08, 0.15, v_albedo.g);
	v_albedo *= 1.0 - 0.45 * grass;
	int a = int(COLOR.a * 255.0 + 0.5);
	v_surface = vec2(float(a / 32) / 7.0, float(a % 32) / 31.0);
}

void fragment() {
	ALBEDO = v_albedo;
	METALLIC = v_surface.x;
	ROUGHNESS = v_surface.y;
}
