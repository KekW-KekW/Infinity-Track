shader_type spatial;
// Black ooze of dark power seeping from the Black Knight over the throne dais (knight_cathedral.gd) and the shadow crescents of his
// Dark Shadow Sweep (knight_boss.gd). Branching tendrils of near-black tar with violet light along their edges, slowly creeping.
// mode 0 = tendrils radiating from the centre of a 2x2 plane; mode 1 = a ring band (the sweep wave), `fade` fades it out;
// `arc` (radians) trims the ring to a crescent of that half-angle round the plane's local +Z (above PI = the whole ring).
render_mode cull_disabled, depth_draw_never, shadows_disabled;
uniform int mode = 0;
uniform float spread = 1.0;
uniform float fade = 1.0;
uniform float seed = 0.0;
uniform float arc = 4.0;
varying vec3 wp;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) { s += vnoise(p) * a; p *= 2.1; a *= 0.5; }
	return s;
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float a;
	float core;
	if (mode == 0) {
		// Tendrils: thin ridges of warped noise in polar space, longer where the noise allows, creeping with time.
		float w = fbm(vec2(ang * 2.5, r * 3.0 - TIME * 0.08) + seed);
		float rays = abs(sin(ang * 7.0 + w * 5.0 + seed));
		float reach = spread * (0.45 + 0.55 * vnoise(vec2(ang * 3.0 + seed, 0.0)));
		float tendril = (1.0 - smoothstep(0.08, 0.32, rays + r * 0.4)) * (1.0 - smoothstep(reach * 0.75, reach, r));
		float pool = 1.0 - smoothstep(0.1, 0.3 * spread, r + (w - 0.5) * 0.3);
		core = max(tendril, pool);
		a = smoothstep(0.15, 0.4, core);
	} else {
		float off = abs(atan(p.x, p.y));
		if (arc < 3.14 && off > arc + 0.12) { discard; }
		float band = 1.0 - smoothstep(0.0, 0.16, abs(r - 0.84 + (fbm(vec2(ang * 4.0, TIME * 2.0)) - 0.5) * 0.1));
		core = band * (0.6 + 0.6 * fbm(vec2(ang * 9.0, r * 8.0 - TIME * 3.0)));
		a = smoothstep(0.2, 0.55, core) * fade;
		if (arc < 3.14) { a *= 1.0 - smoothstep(arc - 0.25, arc + 0.12, off); }
	}
	if (a < 0.02) { discard; }
	float rim = smoothstep(0.3, 0.45, core) * (1.0 - smoothstep(0.55, 0.85, core));
	ALBEDO = vec3(0.015, 0.008, 0.025);
	ROUGHNESS = 0.15;
	METALLIC = 0.0;
	SPECULAR = 0.9;
	// The pools on the dais are tar with only a thread of violet at their edges; the sweep wave burns much brighter.
	float lit = mode == 1 ? rim * 1.8 + 0.2 : rim * 0.32 + 0.01;
	EMISSION = vec3(0.5, 0.12, 0.95) * lit * (0.75 + 0.25 * sin(TIME * 2.0 + r * 9.0));
	ALPHA = a;
}
