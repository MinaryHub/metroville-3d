shader_type spatial;
render_mode unshaded, blend_mix, cull_back;

// Status beacons on power line ends (one instance each); disconnected ends pulse
uniform float blink = 0.0;
varying vec4 v_col;

void vertex() {
	VERTEX *= mix(1.0, 0.82 + 0.34 * (0.5 + 0.5 * sin(TIME * 5.2)), blink);
	v_col = COLOR;
}

void fragment() {
	vec3 c = v_col.rgb;
	ALBEDO = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
	ALPHA = v_col.a;
}
