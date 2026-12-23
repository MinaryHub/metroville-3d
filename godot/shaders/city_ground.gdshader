shader_type canvas_item;
render_mode blend_add, unshaded;

// One building or stretch of road drawn into the top-down city ground map (city_ground.gd).
// INSTANCE_CUSTOM = half width, half depth, soft edge in metres, light reach in metres.
// COLOR = hard standing, garden, light / built-up weight.
varying vec2 v_p;
varying flat vec4 v_dim;
varying flat vec4 v_col;

void vertex() {
	v_dim = INSTANCE_CUSTOM;
	v_col = COLOR;
	v_p = VERTEX * (INSTANCE_CUSTOM.xy + vec2(max(INSTANCE_CUSTOM.z, INSTANCE_CUSTOM.w)));
	VERTEX = v_p;
}

void fragment() {
	float d = length(max(abs(v_p) - v_dim.xy, vec2(0.0)));
	float lot = 1.0 - smoothstep(0.0, v_dim.z, d);
	float lit = 1.0 - smoothstep(0.0, v_dim.w, d);
	COLOR = vec4(v_col.r * lot, v_col.g * lot, v_col.b * lit * lit, 1.0);
}
