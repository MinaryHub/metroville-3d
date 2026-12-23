shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;

// One firework shell. Every quad carries its direction (VERTEX), its corner (UV) and a trail step with a random
// number (UV2); the whole explosion is computed here from its age, so a shell costs one draw call and no CPU work.
uniform float t = 0.0;
uniform float radius = 40.0;
uniform float size = 0.9;
uniform float fall = 7.0;
uniform float life = 2.4;
uniform vec3 col_a : source_color = vec3(1.0, 0.6, 0.2);
uniform vec3 col_b : source_color = vec3(1.0, 0.2, 0.3);
uniform float energy = 4.0;
varying vec3 v_col;
varying float v_a;

void vertex() {
	float tt = max(t - UV2.x * 0.06, 0.0);
	vec3 c = (MODEL_MATRIX * vec4(VERTEX * radius * (1.0 - exp(-2.4 * tt)), 1.0)).xyz;
	c.y -= fall * tt * tt * 0.5;
	float left = clamp(1.0 - t / (life * (0.72 + 0.28 * UV2.y)), 0.0, 1.0);
	float glint = 1.0 - 0.6 * step(0.55, t / life) * step(0.0, sin(t * 46.0 + UV2.y * 90.0));
	vec4 vp = VIEW_MATRIX * vec4(c, 1.0);
	float s = max(size, -vp.z * 0.0017) * (1.0 - UV2.x * 0.17) * (0.35 + 0.65 * left);
	vp.xy += (UV * 2.0 - 1.0) * s;
	VERTEX = vp.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_col = mix(mix(vec3(1.0, 0.96, 0.86), col_a, smoothstep(0.0, 0.25, t)), col_b, smoothstep(0.35, 0.8, t / life));
	v_a = left * (1.0 - UV2.x * 0.18) * glint * step(0.0, t);
}

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float core = max(1.0 - d, 0.0);
	ALBEDO = v_col * energy * (0.35 + core);
	ALPHA = clamp(core * 1.7, 0.0, 1.0) * v_a;
}
