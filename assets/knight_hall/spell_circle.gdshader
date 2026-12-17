shader_type spatial;
// Violet summoning circle of the Black Knight (knight_boss.gd, half-health cutscene): drawn on a 2x2 plane lying on the floor.
// Outer double ring, a slowly turning band of rune glyphs, an inner counter-turning ring of ticks, a six-pointed star of two
// interlaced triangles and a bright core, all in burning violet with a soft bloom. `grow` (0..1) opens and closes it.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float grow = 1.0;
uniform float seed = 0.0;
uniform vec3 tint : source_color = vec3(0.62, 0.22, 1.0);

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
float line(float d, float w) { return 1.0 - smoothstep(w * 0.5, w, abs(d)); }
// Distance from p to the segment a-b.
float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}
// One rune: a few strokes picked by hash inside a small cell (u across, v along the radius, both -1..1).
float rune(vec2 c, float id) {
	float s = 0.0;
	for (int k = 0; k < 4; k++) {
		float hk = h21(vec2(id, float(k)));
		vec2 a = vec2(h21(vec2(id, float(k) + 7.0)), h21(vec2(id, float(k) + 13.0))) * 1.6 - 0.8;
		vec2 b = vec2(h21(vec2(id, float(k) + 21.0)), h21(vec2(id, float(k) + 29.0))) * 1.6 - 0.8;
		if (hk > 0.3) { s = max(s, line(seg(c, a, b), 0.22)); }
	}
	return s;
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0 / max(grow, 0.001);
	float r = length(p);
	if (r > 1.08) { discard; }
	float a = atan(p.y, p.x);
	float t = TIME;
	float ink = 0.0;
	// Outer double ring.
	ink = max(ink, line(r - 0.97, 0.025));
	ink = max(ink, line(r - 0.9, 0.015));
	// Rune band between 0.72 and 0.88, turning slowly.
	float band_a = a + t * 0.25;
	float cells = 18.0;
	float cell = floor((band_a / 6.2831853 + 0.5) * cells);
	float fa = fract((band_a / 6.2831853 + 0.5) * cells);
	if (r > 0.72 && r < 0.88) {
		vec2 c = vec2(fa * 2.0 - 1.0, (r - 0.8) / 0.08);
		ink = max(ink, rune(c * 1.15, cell + seed));
	}
	ink = max(ink, line(r - 0.7, 0.015));
	// Inner ring of ticks turning the other way.
	float ticks = abs(fract((a - t * 0.5) / 6.2831853 * 48.0) - 0.5);
	ink = max(ink, line(r - 0.62, 0.012));
	if (r > 0.55 && r < 0.62) { ink = max(ink, 1.0 - smoothstep(0.06, 0.12, ticks)); }
	// Six-pointed star: two triangles inscribed in r = 0.55, turning slowly.
	float rot = t * 0.15;
	for (int k = 0; k < 6; k++) {
		float a0 = rot + float(k) * 2.0943951 + (k >= 3 ? 1.0471976 : 0.0);
		float a1 = a0 + 2.0943951;
		vec2 v0 = vec2(cos(a0), sin(a0)) * 0.55;
		vec2 v1 = vec2(cos(a1), sin(a1)) * 0.55;
		ink = max(ink, line(seg(p, v0, v1), 0.018));
	}
	ink = max(ink, line(r - 0.2, 0.015));
	// Bright core and a soft bloom over the whole disc.
	float core = exp(-r * r * 22.0);
	float bloom = exp(-r * 2.6) * 0.35;
	float pulse = 0.8 + 0.2 * sin(t * 6.0 + r * 8.0);
	vec3 col = tint * (ink * 2.6 * pulse + bloom) + vec3(1.0, 0.75, 1.2) * core * 1.6;
	float fade_edge = 1.0 - smoothstep(1.0, 1.08, r);
	ALBEDO = col * fade_edge * clamp(grow * 1.4, 0.0, 1.0);
	ALPHA = 1.0;
}
