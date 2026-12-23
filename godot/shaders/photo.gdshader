shader_type canvas_item;
render_mode unshaded;

// Film looks of the photo mode, drawn over the finished 3D picture
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float contrast = 1.0;
uniform float saturation = 1.0;
uniform vec3 lift = vec3(0.0);        // colour of the shadows
uniform vec3 gain = vec3(1.0);        // colour of the lights
uniform float vignette = 0.0;
uniform float grain = 0.0;
uniform float tilt = 0.0;             // miniature: everything away from the focus line blurs
uniform float focus = 0.55;           // 0 top .. 1 bottom
uniform float paint = 0.0;            // brush strokes and ink lines

vec3 grab(vec2 uv) {
	return textureLod(screen, uv, 0.0).rgb;
}

float lum(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

// The calmest of the four quarters around a pixel (Kuwahara): flat strokes, crisp edges
vec3 stroke(vec2 uv, vec2 px) {
	vec3 best = vec3(0.0);
	float least = 1e9;
	for (int q = 0; q < 4; q++) {
		vec2 d = vec2(q % 2 == 0 ? 1.0 : -1.0, q < 2 ? 1.0 : -1.0) * px;
		vec3 m = vec3(0.0);
		float s = 0.0;
		for (int i = 0; i < 4; i++) {
			for (int j = 0; j < 4; j++) {
				vec3 c = grab(uv + d * vec2(float(i), float(j)));
				m += c;
				s += dot(c, c);
			}
		}
		m /= 16.0;
		float v = s / 16.0 - dot(m, m);
		if (v < least) {
			least = v;
			best = m;
		}
	}
	return best;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	float aspect = px.x / px.y;
	vec3 c = grab(uv);
	float r = tilt * smoothstep(0.05, 0.50, abs(uv.y - focus)) * 0.015;
	if (r > px.y * 0.6) {
		vec3 sum = c;
		float n = 1.0;
		for (int i = 1; i < 32; i++) {
			float a = float(i) * 2.39996;
			vec3 s = grab(uv + vec2(cos(a) * aspect, sin(a)) * sqrt(float(i) / 32.0) * r);
			float w = 0.35 + lum(s) * lum(s) * 2.0;       // lights swell into discs
			sum += s * w;
			n += w;
		}
		c = sum / n;
	}
	if (paint > 0.001) {
		vec2 o = px * max(1.0, 1.0 / px.y / 900.0);
		c = mix(c, stroke(uv, o * 1.35), paint);
		float e = length(vec2(lum(grab(uv + vec2(o.x, 0.0))) - lum(grab(uv - vec2(o.x, 0.0))), lum(grab(uv + vec2(0.0, o.y))) - lum(grab(uv - vec2(0.0, o.y)))));
		c *= 1.0 - paint * 0.55 * smoothstep(0.12, 0.42, e);
	}
	float l = lum(c);
	c = mix(vec3(l), c, saturation);
	c = (c - 0.5) * contrast + 0.5;
	c = c * mix(vec3(1.0), gain, smoothstep(0.0, 0.8, l)) + lift * (1.0 - smoothstep(0.0, 0.6, l));
	c *= 1.0 - vignette * smoothstep(0.36, 0.86, length((uv - 0.5) * vec2(1.12, 1.0)));
	c += (fract(sin(dot(floor(uv / px / max(1.0, 1.0 / px.y / 900.0)) + fract(TIME) * 61.0, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * grain;
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
