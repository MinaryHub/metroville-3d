shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

// Street-lamp light pools, lamp glints and headlight beams for the whole city: additive cards drawn in one instanced
// call, so phones without real lamp lights still get a lit night city.
#include "res://shaders/city_common.gdshaderinc"

uniform vec3 light_color : source_color = vec3(1.0, 0.74, 0.44);
uniform float strength = 0.46;

varying float v_kind;

void vertex() {
	v_kind = UV2.x;
	vec3 p = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = length(p);
	if (v_kind > 0.5 && v_kind < 1.5) {
		// glint: camera-facing, never smaller than about a pixel and a half
		p.xy += UV * max(0.9, d * 0.0024);
	}
	// pull toward the camera so the card clears the road surface without shifting on screen
	p *= 1.0 - min(1.1, d * 0.2) / d;
	VERTEX = p;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float a;
	if (v_kind > 1.5) {
		float spread = mix(0.30, 1.0, UV.y);
		float side = clamp(1.0 - abs(UV.x) / spread, 0.0, 1.0);
		a = side * side * (3.0 - 2.0 * side) * (1.0 - UV.y) * (1.0 - UV.y) * smoothstep(0.0, 0.06, UV.y) * 0.9;
	} else {
		float r = clamp(1.0 - dot(UV, UV), 0.0, 1.0);
		// a wide faint skirt that runs into the next lamp's, brighter right under the lamp
		a = v_kind > 0.5 ? r * r * r * r * 2.2 : r * r * (0.34 + 0.66 * r * r * r);
	}
	ALBEDO = light_color * (a * strength * smoothstep(0.12, 0.7, city_night));
	ALPHA = 1.0;
}
