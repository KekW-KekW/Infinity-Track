shader_type spatial;
// Runes carved into the Ritual Car's platform ring and standing stones, drawn as light over the stone (additive). UV.x counts
// glyph cells along the band, UV.y runs across it (0..1). Every cell gets its own glyph, built from strokes on a small
// lattice. `power` takes them from banked embers (0) to a blaze (1); a pulse travels round the band.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float power = 0.0;
uniform float seed = 0.0;
uniform float speed = 0.35;
uniform vec3 ember : source_color = vec3(0.55, 0.03, 0.01);
uniform vec3 blaze : source_color = vec3(1.0, 0.22, 0.05);

float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1)) + seed * 3.1) * 43758.5453); }
float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}
vec2 node(float i) { // 3 x 4 lattice inside a cell
	return vec2(0.24 + mod(i, 3.0) * 0.26, 0.16 + floor(i / 3.0) * 0.226);
}
void fragment() {
	float cell = floor(UV.x);
	vec2 p = vec2(fract(UV.x), UV.y);
	float d = 9.0;
	for (int s = 0; s < 5; s++) {
		float fs = float(s);
		float a = floor(h(vec2(cell, fs)) * 12.0);
		float b = floor(h(vec2(cell, fs + 9.0)) * 12.0);
		if (a != b && h(vec2(cell, fs + 21.0)) > 0.18) {
			d = min(d, seg(p, node(a), node(b)));
		}
	}
	// a dot or a ring on some glyphs
	if (h(vec2(cell, 40.0)) > 0.55) {
		d = min(d, abs(length(p - node(floor(h(vec2(cell, 41.0)) * 12.0))) - 0.075));
	}
	float core = 1.0 - smoothstep(0.012, 0.038, d);
	float halo = 1.0 - smoothstep(0.03, 0.2, d);
	float wave = 0.5 + 0.5 * sin(TIME * (1.2 + power * 3.0) - cell * 0.9 + seed);
	float pulse = smoothstep(0.92, 1.0, 0.5 + 0.5 * sin(TIME * speed * 6.283 - cell * 0.55));
	float breathe = 0.16 + 0.1 * wave + power * (0.75 + 0.35 * wave) + pulse * (0.25 + power * 0.8);
	vec3 col = mix(ember, blaze, clamp(power * 0.8 + pulse * 0.5, 0.0, 1.0));
	float edge = smoothstep(0.0, 0.08, UV.y) * (1.0 - smoothstep(0.92, 1.0, UV.y));
	ALBEDO = col * (core * 2.6 + halo * 0.45 * (0.3 + power)) * breathe * edge;
}
