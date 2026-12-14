shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Deck markers that show where an Abominable Snowman attack will land. They fill up as the blow comes and turn red at the end.
// shape 0 = circle or wedge, 1 = charge lane (runs along +Z of the plane).
uniform int shape = 0;
uniform float fill = 0.0;
uniform float half_angle = 4.0; // radians; > PI = full circle
uniform float lane_length = 10.0;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float n = noise(wp.xz * 2.2) * 0.6 + noise(wp.xz * 5.1) * 0.4;
	float crack = 1.0 - smoothstep(0.0, 0.05, abs(n - 0.5));
	float a = 0.0;
	if (shape == 0) {
		vec2 p = (UV - 0.5) * 2.0;
		float r = length(p);
		float ang = abs(atan(p.x, p.y));
		float inside = 1.0 - smoothstep(0.985, 1.0, r);
		float rim = smoothstep(0.93, 0.96, r);
		if (half_angle < 3.14) {
			inside *= 1.0 - smoothstep(half_angle - 0.02, half_angle, ang);
			rim = max(rim, smoothstep(half_angle - 0.07 / max(r, 0.1), half_angle - 0.04 / max(r, 0.1), ang));
		}
		float swept = 1.0 - smoothstep(fill - 0.04, fill, r);
		a = inside * (0.12 + rim * 0.8 + swept * (0.28 + 0.45 * crack));
	} else {
		float x = abs(UV.x - 0.5) * 2.0;
		float rim = smoothstep(0.9, 0.95, x);
		float swept = 1.0 - smoothstep(fill - 0.02, fill, UV.y);
		float chevron = step(0.62, fract((UV.y * lane_length + x * 0.9) * 0.55 - TIME * 1.6));
		a = 0.1 + rim * 0.75 + swept * (0.22 + 0.35 * crack) + chevron * 0.3 * (1.0 - rim);
		a *= smoothstep(0.0, 0.05, UV.y) * (1.0 - smoothstep(0.97, 1.0, UV.y));
	}
	ALBEDO = mix(vec3(0.15, 0.75, 1.3), vec3(1.6, 0.16, 0.08), smoothstep(0.45, 1.0, fill));
	ALPHA = clamp(a, 0.0, 0.92);
}
