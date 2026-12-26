shader_type spatial;
// The neon city sliding past the windows. Every instance is moved along the track here and wraps round after `loop` metres.
// Instance custom = (seed, kind, neon hue, -). kind 0 tower, 1 track post and parapet (lamp on top), 2 street grid.
render_mode unshaded, shadows_disabled, cull_back, fog_disabled;
uniform float speed = 30.0;
uniform float loop = 264.0;
uniform float z_mid = -26.0;
uniform float neon = 1.0;
uniform vec3 haze : source_color = vec3(0.16, 0.09, 0.22);
varying vec3 wp;
varying vec3 lp;
varying vec3 wn;
varying flat vec4 cu;
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec3 hue(float h) { return h < 0.45 ? vec3(0.1, 0.9, 1.0) : (h < 0.85 ? vec3(1.0, 0.16, 0.78) : vec3(1.0, 0.6, 0.16)); }
void vertex() {
	vec4 w = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float z0 = MODEL_MATRIX[3].z;
	float z1 = mod(z0 + TIME * speed, loop) - loop * 0.5 + z_mid;
	lp = w.xyz - vec3(0.0, 0.0, z0);
	w.z += z1 - z0;
	wp = w.xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	cu = INSTANCE_CUSTOM;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * w;
}
void fragment() {
	vec3 n = abs(wn);
	vec3 col;
	float d = length(wp - CAMERA_POSITION_WORLD);
	if (cu.y < 0.5) {
		vec2 uv = n.x > n.z ? vec2(lp.z, lp.y) : vec2(lp.x, lp.y);
		vec2 sz = mix(vec2(0.95, 1.5), vec2(1.7, 2.1), h2(vec2(cu.x, 2.0)));
		vec2 id = floor(uv / sz);
		vec2 f = fract(uv / sz);
		float lit = step(0.62 - 0.2 * h2(vec2(cu.x, id.y)), h2(id + cu.x * 57.0));
		float aa = clamp(fwidth(uv.x / sz.x) * 2.0, 0.0, 1.0);
		float pane = mix(step(0.16, f.x) * step(f.x, 0.84) * step(0.25, f.y) * step(f.y, 0.8), 0.4, aa);
		vec3 wc = mix(vec3(1.0, 0.72, 0.42), vec3(0.45, 0.8, 1.0), step(0.55, h2(id.yx + cu.x * 9.0)));
		col = vec3(0.018, 0.02, 0.034) * (n.x > n.z ? 1.0 : 1.6);
		// rooms, not flat squares: a lamp near the ceiling, a blind at its own height, a mullion, furniture along the bottom
		float r1 = h2(id * 1.7 + cu.x);
		float r2 = h2(id * 3.1 + cu.x * 5.0);
		float room = 0.30 + 0.9 * smoothstep(1.0, 0.0, length((f - vec2(0.3 + 0.4 * r2, 0.72)) * vec2(1.3, 1.6)));
		room *= mix(1.0, 0.35, step(1.0 - 0.5 * r2 * r2, f.y)) * mix(1.0, 0.3, step(f.y, 0.3 + 0.16 * h2(vec2(floor(f.x * 6.0), r1 * 60.0))));
		room *= mix(1.0, 0.2, step(abs(f.x - 0.5), 0.028)) * mix(0.55, 1.0, step(fract(f.y * 13.0), 0.8 + 0.2 * step(0.4, r2)));
		col += wc * lit * pane * (0.15 + 0.6 * r1 * r1) * mix(room, 0.6, aa);
		col += vec3(0.010, 0.013, 0.022) * step(0.5, fract(uv.y / (sz.y * 5.0))); // storeys in two tones
		if (n.y > 0.5) { col = vec3(0.012); }
		vec3 nc = hue(cu.z);
		float band = step(h2(vec2(cu.x, 8.0)), 0.6);
		float bx = abs(uv.x - (h2(vec2(cu.x, 5.0)) - 0.5) * 8.0);
		float glyph = step(0.3, h2(vec2(floor(uv.y / 1.1), floor(uv.x / 0.55)) + cu.x * 31.0));
		float sign_ = step(bx, 0.9) * step(h2(vec2(cu.x, 6.0)) * 18.0 - 8.0, uv.y) * step(uv.y, h2(vec2(cu.x, 6.0)) * 18.0 + 4.0);
		col = mix(col, nc * (0.35 + 1.7 * glyph) * neon, sign_ * band * (1.0 - n.y));
		col += nc * neon * 1.4 * step(abs(fract(uv.y / 17.0 + cu.x) - 0.5), 0.012) * step(0.5, h2(vec2(cu.x, 9.0))) * (1.0 - n.y);
	} else if (cu.y < 1.5) {
		col = vec3(0.03, 0.034, 0.045) * (0.6 + 0.8 * n.y);
		col = mix(col, hue(cu.z) * 3.2 * neon, step(3.15, lp.y) * step(lp.y, 3.5));
		col = mix(col, vec3(1.0, 0.55, 0.1) * 1.6 * neon, step(0.98, lp.y) * step(lp.y, 1.05));
	} else {
		vec2 uv = vec2(lp.x, lp.z);
		vec2 s = abs(fract(uv / vec2(22.0, 22.0)) - 0.5);
		float road = smoothstep(0.42, 0.47, max(s.x, s.y));
		float dots_ = step(0.55, fract(uv.y * 0.21 + TIME * 0.5 * (step(0.0, sin(uv.x)) * 2.0 - 1.0)));
		col = vec3(0.015, 0.014, 0.026) + mix(vec3(1.0, 0.5, 0.15), vec3(1.0, 0.1, 0.15), step(0.5, fract(uv.x / 44.0))) * road * (0.10 + 0.5 * dots_);
	}
	float f2 = 1.0 - exp(-max(d - 16.0, 0.0) * 0.0105);
	ALBEDO = mix(col, haze, clamp(f2, 0.0, 0.94));
}
