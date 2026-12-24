shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Tree crowns built from leaf cards (PC). Shares the seasons and tints of foliage.gdshader.
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 base_tint : source_color = vec3(1.0);
uniform float sway = 0.10;
uniform bool evergreen = false;
uniform float blossom = 0.0;     // planted cherries: seasonal tints leave the petals alone
global uniform float city_night;
global uniform vec4 season;      // x blossom, y autumn, z snow cover, w winter dormancy

varying vec3 v_n;
varying vec3 v_wp;
varying float v_ao;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ph = TIME * 1.3 + wp.x * 0.05 + wp.z * 0.04;
	vec3 off = vec3(sin(ph) * 0.6 + sin(ph * 2.7 + wp.y) * 0.4, sin(ph * 3.1 + wp.x) * 0.25, cos(ph * 1.7) * 0.5) * sway;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * off;
	v_wp = wp;
	v_n = normalize((MODEL_NORMAL_MATRIX) * NORMAL);
	v_ao = -UV2.x;
}

void fragment() {
	vec4 t = texture(leaf_tex, UV);
	float cam_d = length(CAMERA_POSITION_WORLD - v_wp);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = mix(0.42, 0.16, smoothstep(40.0, 500.0, cam_d));   // keep distant crowns full
	float shade = t.r * mix(0.42, 1.0, v_ao);
	vec3 base = COLOR.rgb * base_tint;
	vec3 col = base * shade * 1.25;
	col = mix(col, col * vec3(1.22, 1.14, 0.72), smoothstep(0.65, 1.0, t.r) * v_ao * 0.6);
	float th = hash31(floor(v_wp / 7.0) + 0.37);
	if (blossom < 0.5) {
		if (!evergreen) {
			vec3 fall = th < 0.3 ? vec3(0.70, 0.14, 0.06) : (th < 0.55 ? vec3(0.86, 0.44, 0.08) : (th < 0.85 ? vec3(0.92, 0.76, 0.14) : vec3(0.48, 0.30, 0.12)));
			col = mix(col, fall * shade, season.y * 0.85);
			col = mix(col, vec3(0.98, 0.68, 0.80) * shade * 1.1, season.x * step(th, 0.38) * 0.95);
			col = mix(col, vec3(0.30, 0.25, 0.20) * shade, season.w * 0.7);
		} else {
			col *= 1.0 - season.w * 0.15;
		}
	}
	col = mix(col, vec3(0.93, 0.95, 0.98), season.z * smoothstep(0.1, 0.7, v_n.y) * 0.85);
	col = mix(col, vec3(dot(col, vec3(0.30, 0.52, 0.18))) * vec3(0.84, 0.95, 1.10), 0.55 * city_night);
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(v_n, 0.0)).xyz);
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = col * 0.45;
}
