shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, skip_vertex_transform;

// What the seasons send through the air (SeasonAir). INSTANCE_CUSTOM = angle, age 0..1, a number of its own 0..1
global uniform float city_night;
uniform int kind = 0;                     // 0 snowflakes, 1 petals, 2 leaves, 3 fireflies
uniform vec3 tint : source_color = vec3(1.0);
varying flat float v_own;
varying flat float v_fade;

void vertex() {
	v_own = INSTANCE_CUSTOM.z;
	v_fade = smoothstep(0.0, 0.08, INSTANCE_CUSTOM.y) * (1.0 - smoothstep(0.88, 1.0, INSTANCE_CUSTOM.y));
	vec3 at = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 q = VERTEX.xy * (0.75 + 0.5 * v_own) * max(1.0, -at.z / (kind == 3 ? 90.0 : 150.0));      // (never less than a dot)
	float a = INSTANCE_CUSTOM.x;
	if (kind == 1 || kind == 2) {
		q.x *= 0.25 + 0.75 * abs(cos(a * 0.9 + v_own * 6.0));      // turning over as they fall
	}
	at.xy += mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * q;
	VERTEX = at;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float shape;
	ALBEDO = vec3(0.0);
	if (kind == 0) {
		shape = 1.0 - smoothstep(0.30, 1.0, length(p));
		EMISSION = tint * mix(0.95, 0.32, city_night);
	} else if (kind == 1) {
		// broad and notched at the tip, narrow and deeper pink at the stalk
		float w = sqrt(max(1.0 - p.y * p.y, 0.0)) * mix(0.42, 0.92, p.y * 0.5 + 0.5);
		shape = (1.0 - smoothstep(0.80, 1.0, abs(p.x) / max(w, 0.01))) * smoothstep(0.0, 0.10, 0.70 + abs(p.x) * 0.7 - p.y);
		ALBEDO = mix(tint * vec3(0.98, 0.62, 0.72), tint, smoothstep(-0.9, 0.1, p.y));
	} else if (kind == 2) {
		float w = 0.66 * (1.0 - p.y * p.y) * (1.0 + 0.16 * sin(p.y * 22.0));
		shape = 1.0 - smoothstep(0.84, 1.0, abs(p.x) / max(w, 0.01));
		ALBEDO = mix(tint, mix(vec3(0.62, 0.40, 0.05), vec3(0.42, 0.06, 0.02), smoothstep(0.35, 0.8, v_own)), abs(v_own - 0.5) * 1.6);
		ALBEDO *= 1.0 - 0.35 * (1.0 - smoothstep(0.02, 0.09, abs(p.x)));      // the rib
	} else {
		float d = dot(p, p);
		float beat = smoothstep(0.30, 0.95, 0.5 + 0.5 * sin(TIME * (1.0 + v_own * 1.4) + v_own * 50.0));      // each at its own pace
		float core = exp(-d * 55.0);
		shape = clamp(core + 0.20 * exp(-d * 6.5) - 0.001, 0.0, 1.0) * beat;
		EMISSION = mix(tint, vec3(1.0, 1.0, 0.70), core) * 2.2;
	}
	ALPHA = shape * v_fade;
}
