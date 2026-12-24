// Opaque water so screen-space reflections mirror the skyline and bridges cast shadows on it.

uniform vec3 shallow_color : source_color = vec3(0.13, 0.42, 0.46);
uniform vec3 deep_color : source_color = vec3(0.045, 0.15, 0.21);
uniform vec3 shore_color : source_color = vec3(0.42, 0.50, 0.40);
uniform vec3 foam_color : source_color = vec3(0.90, 0.95, 0.98);
uniform float wave_speed = 0.6;
uniform sampler2D ripple_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D swell_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://shaders/city_common.gdshaderinc"

varying vec3 v_world_pos;
varying float v_depth;

uniform sampler2D height_tex : filter_nearest, repeat_disable;
uniform float grid_step = 16.0;
uniform int grid_n = 1025;
const float DEPTH_M = 9.0;

// Same rounded-off height as the bank in terrain_splat
float smooth_h(vec2 xz) {
	vec2 g = xz / grid_step;
	ivec2 c = ivec2(floor(g + 0.5));
	vec2 f = g - vec2(c);
	vec3 wx = vec3(0.5 * (0.5 - f.x) * (0.5 - f.x), 0.75 - f.x * f.x, 0.5 * (0.5 + f.x) * (0.5 + f.x));
	vec3 wy = vec3(0.5 * (0.5 - f.y) * (0.5 - f.y), 0.75 - f.y * f.y, 0.5 * (0.5 + f.y) * (0.5 + f.y));
	float s = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			s += texelFetch(height_tex, clamp(c + ivec2(x, y), ivec2(0), ivec2(grid_n - 1)), 0).r * wx[x + 1] * wy[y + 1];
		}
	}
	return s;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_depth = COLOR.r;
}

void fragment() {
	float depth = v_depth;
#ifdef LITE_GFX
	if (v_depth < 0.35) {      // the rounded shore line; the open water does not need it
		depth = mix(clamp((v_world_pos.y - smooth_h(v_world_pos.xz)) / DEPTH_M, 0.0, 1.0), v_depth, smoothstep(0.22, 0.35, v_depth));
	}
#else
	depth = clamp((v_world_pos.y - smooth_h(v_world_pos.xz)) / DEPTH_M, 0.0, 1.0);
#endif
	if (depth <= 0.004) {
		discard;
	}
	bool lite = low_gfx > 0.5;
	float t = TIME * wave_speed;
	vec3 to_cam = CAMERA_POSITION_WORLD - v_world_pos;
	float cam_d = length(to_cam);
	vec3 v = to_cam / cam_d;
	vec2 xz = v_world_pos.xz;

	// Scrolling normal maps: ripples (two directions) riding on a slow swell. Phones sample one ripple layer.
	vec3 n1 = texture(ripple_tex, xz * 0.045 + vec2(t * 0.020, t * 0.012)).rgb * 2.0 - 1.0;
	float amp = mix(1.0, 0.30, smoothstep(80.0, 1400.0, cam_d));
	vec2 slope = n1.xy * amp;
	float crest = n1.x;
	if (!lite) {
		vec3 n2 = texture(ripple_tex, xz * 0.071 - vec2(t * 0.014, -t * 0.019)).rgb * 2.0 - 1.0;
		vec3 n3 = texture(swell_tex, xz * 0.008 + vec2(-t * 0.004, t * 0.006)).rgb * 2.0 - 1.0;
		vec3 n4 = texture(ripple_tex, xz * 0.21 + vec2(-t * 0.05, t * 0.04)).rgb * 2.0 - 1.0;
		slope = (n1.xy + n2.xy) * 0.5 * amp + n3.xy * 0.8 + n4.xy * 0.35 * smoothstep(220.0, 40.0, cam_d);
		crest = (n1.x + n2.y) * 0.5;
		// calm and ruffled streaks where the wind touches down
		slope *= 0.45 + 0.9 * c_noise(xz * vec2(0.006, 0.011) + t * 0.01);
	}
	vec3 wn = normalize(vec3(slope.x * 0.55, 1.0, slope.y * 0.55));

	float depth_t = smoothstep(0.02, 0.62, depth);
	vec3 body = mix(shallow_color, deep_color, depth_t);
	body = mix(shore_color, body, smoothstep(0.0, 0.09, depth));
	body *= 1.0 + crest * 0.35;
	body = mix(body, vec3(dot(body, vec3(0.30, 0.48, 0.22))) * vec3(0.62, 0.66, 0.60), 0.85 * city_night);   // the moonlight itself is blue enough

	float ndotv = clamp(dot(wn, v), 0.0, 1.0);
	float fres = 0.03 + 0.97 * pow(1.0 - ndotv, 5.0);
	vec3 rdir = reflect(-v, wn);
	rdir.y = abs(rdir.y);
	vec3 sky = c_sky(rdir);
	sky = mix(sky, vec3(dot(sky, vec3(0.28, 0.44, 0.28))) * vec3(0.70, 0.90, 1.15), 0.6 * city_night);

	// Sun (or moon) glitter path
	vec3 hv = normalize(v + sun_dir);
	float spark = pow(max(dot(wn, hv), 0.0), lite ? 140.0 : 420.0) * smoothstep(-0.05, 0.12, sun_dir.y);
	vec3 glint = mix(vec3(1.0, 0.92, 0.78), vec3(0.55, 0.68, 1.0) * 0.18, city_night) * spark * (lite ? 0.8 : 0.5) * (1.0 - city_wet);

	float foam = 0.0;
	float shore = 1.0 - smoothstep(0.004, 0.10, depth);
	if (shore > 0.0) {
		// two lines of surf washing in and out along the bank
		float wash = sin(depth * 130.0 + t * 1.6 + (lite ? 0.0 : c_noise(xz * 0.09) * 6.0));
		float fn = lite ? 0.6 : c_noise(xz * 0.55 + vec2(t * 0.5, -t * 0.3)) * 0.6 + c_noise(xz * 1.9 - t * 0.4) * 0.5;
		foam = shore * smoothstep(0.35, 1.0, fn * (0.75 + 0.55 * wash) + shore * 0.25);
	}
	vec3 col = mix(body, foam_color * 0.8, foam * 0.7);
	if (!lite) {
		col *= mix(1.0, c_cloud(xz), 0.7);
	}

	ALBEDO = col * (1.0 - fres * 0.8);
	// The renderer's own sky/screen-space reflections cover part of this on PC, so the analytic share is smaller there
	EMISSION = (sky * fres * (lite ? 0.95 : 0.55) + glint) * (1.0 - foam);
	ROUGHNESS = mix(lite ? 0.35 : 0.10, 0.6, foam);
	METALLIC = 0.0;
	SPECULAR = lite ? 0.1 : mix(0.20, 0.15, foam);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
