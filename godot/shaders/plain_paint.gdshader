shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;

// Plain coloured parts of a model in one piece (PlainPaint): COLOR = albedo, alpha = metallic (3 bits) and roughness (5 bits)
varying flat vec3 v_albedo;
varying flat vec2 v_surface;

void vertex() {
	v_albedo = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		v_albedo = mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	}
	int a = int(COLOR.a * 255.0 + 0.5);
	v_surface = vec2(float(a / 32) / 7.0, float(a % 32) / 31.0);
}

void fragment() {
	ALBEDO = v_albedo;
	METALLIC = v_surface.x;
	ROUGHNESS = v_surface.y;
}
