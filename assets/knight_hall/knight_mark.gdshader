shader_type spatial;
// Floor markers for the Black Knight's attacks: a wedge / circle (shape 0) or a lunge lane (shape 1) of dark violet sigil-fire
// that fills as the blow comes and turns hot red at the end. UV over a 2x2 plane, centre = the attacker (shape 0).
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform int shape = 0;
uniform float fill = 0.0;
uniform float half_angle = 4.0; // radians; > PI = full circle
varying vec3 wp;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float n = vnoise(wp.xz * 2.4 + TIME * 0.6) * 0.6 + vnoise(wp.xz * 6.0 - TIME) * 0.4;
	float inside;
	float rim;
	float prog;
	if (shape == 0) {
		vec2 p = (UV - 0.5) * 2.0;
		float r = length(p);
		float ang = abs(atan(p.x, p.y));
		inside = 1.0 - smoothstep(0.98, 1.0, r);
		rim = smoothstep(0.92, 0.96, r) * inside;
		if (half_angle < 3.14) {
			inside *= 1.0 - smoothstep(half_angle - 0.02, half_angle, ang);
			rim = max(rim * inside, smoothstep(half_angle - 0.06 / max(r, 0.1), half_angle - 0.03 / max(r, 0.1), ang) * inside);
		}
		prog = step(r, fill);
	} else {
		float across = abs(UV.x - 0.5) * 2.0;
		float along = UV.y;
		inside = 1.0 - smoothstep(0.96, 1.0, across);
		rim = smoothstep(0.86, 0.94, across) * inside;
		prog = step(along, fill);
	}
	vec3 cold = vec3(0.45, 0.12, 0.9);
	vec3 hot = vec3(1.6, 0.2, 0.35);
	vec3 col = mix(cold, hot, smoothstep(0.75, 1.0, fill));
	float body = inside * (0.18 + 0.5 * prog * (0.6 + 0.4 * n));
	float a = max(body, rim * 0.95);
	if (a < 0.01) { discard; }
	ALBEDO = col * (1.6 + rim * 1.5);
	ALPHA = clamp(a, 0.0, 1.0);
}
