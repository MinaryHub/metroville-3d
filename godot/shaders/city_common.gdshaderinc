// Shared by the city's surface shaders: weather/lighting globals, cheap noise and an analytic sky for reflections.
// Colours in sky_top / sky_hor are linear and follow the time of day, so reflections match the sky on every
// renderer without relying on screen-space effects (phones get the same look for a few instructions).
global uniform vec2 cloud_offset;
global uniform float cloud_shadow;
#ifdef LITE_GFX
const float low_gfx = 1.0;         // phone / low preset: everything that is only visible up close is compiled out
#else
global uniform float low_gfx;
#endif
global uniform float city_night;   // 0 day .. 1 night
global uniform float city_glow;    // 1: tall buildings are floodlit (development plan)
global uniform float city_wet;     // 0 dry .. 1 rain-soaked
global uniform vec3 sun_dir;       // world space, towards the sun (or moon)
global uniform vec3 sky_top;
global uniform vec3 sky_hor;

float c_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float c_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(c_hash(i), c_hash(i + vec2(1.0, 0.0)), f.x), mix(c_hash(i + vec2(0.0, 1.0)), c_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Drifting cumulus shadows (1 = full sun)
float c_cloud(vec2 xz) {
	vec2 cp = xz * 0.0016 + cloud_offset;
	float cm = smoothstep(0.52, 0.78, c_noise(cp) * 0.6 + c_noise(cp * 2.3) * 0.3 + c_noise(cp * 5.1) * 0.1);
	return 1.0 - cm * cloud_shadow;
}

// Sky colour seen along r; below the horizon the reflected ground and streets
vec3 c_sky(vec3 r) {
	vec3 c = mix(sky_hor, sky_top, sqrt(clamp(r.y, 0.0, 1.0)));
	return mix(c, sky_hor * vec3(0.26, 0.29, 0.28), smoothstep(0.03, -0.22, r.y));
}

// Antialiased step: w = fwidth of x
float c_step(float edge, float x, float w) {
	return clamp((x - edge) / max(w, 1e-4) + 0.5, 0.0, 1.0);
}
