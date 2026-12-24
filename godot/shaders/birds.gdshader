shader_type spatial;
render_mode cull_disabled, shadows_disabled, skip_vertex_transform, unshaded;

// A flock that circles by itself: INSTANCE_CUSTOM = radius, height, phase, speed
global uniform float city_night;
uniform vec3 centre;
uniform float show = 1.0;
uniform vec3 tint : source_color = vec3(0.92, 0.94, 0.96);

void vertex() {
	float a = INSTANCE_CUSTOM.z + TIME * INSTANCE_CUSTOM.w;
	float r = INSTANCE_CUSTOM.x * (1.0 + 0.18 * sin(a * 2.3 + INSTANCE_CUSTOM.z * 7.0));
	vec3 at = centre + vec3(cos(a) * r, INSTANCE_CUSTOM.y + 5.0 * sin(a * 1.7 + INSTANCE_CUSTOM.z * 5.0), sin(a) * r * 0.72);
	vec3 fwd = normalize(vec3(-sin(a), 0.0, cos(a) * 0.72)) * sign(INSTANCE_CUSTOM.w);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
	// wings beat for a while, then glide
	float beat = smoothstep(-0.2, 0.5, sin(TIME * 0.7 + INSTANCE_CUSTOM.z * 11.0));
	float flap = sin(TIME * 9.0 + INSTANCE_CUSTOM.z * 40.0) * 0.75 * beat + 0.16;
	float hand = max(abs(VERTEX.x) - 0.52, 0.0);       // the hand follows the arm a moment later
	float lift = (abs(VERTEX.x) - hand) * sin(flap) + hand * sin(flap * 0.6 + sin(TIME * 9.0 + INSTANCE_CUSTOM.z * 40.0 - 1.1) * 0.7 * beat);
	vec3 p = at + (fwd * VERTEX.z + side * VERTEX.x * cos(flap * 0.7) + vec3(0.0, 1.0, 0.0) * lift) * show;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec3 col = mix(tint * (0.72 + 0.28 * UV.y), vec3(0.16, 0.17, 0.19), smoothstep(1.0, 1.25, UV.x));   // black tips
	ALBEDO = col * mix(1.0, 0.12, city_night);
}
