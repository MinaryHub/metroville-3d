shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Exhaust of the rocket (cylinder, UV.y 0 at the nozzle .. 0.5 at the tip of the side wall)
uniform float energy = 3.0;
varying float v_down;

void vertex() {
	v_down = clamp(0.5 - VERTEX.y / 26.0, 0.0, 1.0);
	VERTEX.xz *= 1.0 + 0.10 * sin(TIME * 47.0 + VERTEX.y * 1.7) * v_down;
}

void fragment() {
	float rim = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.4);
	float diamonds = 0.75 + 0.25 * sin(v_down * 38.0 - TIME * 30.0);
	vec3 hot = mix(vec3(1.0, 0.95, 0.80), vec3(1.0, 0.42, 0.08), smoothstep(0.0, 0.7, v_down));
	ALBEDO = hot * energy * diamonds;
	ALPHA = rim * pow(1.0 - v_down, 0.7);
}
