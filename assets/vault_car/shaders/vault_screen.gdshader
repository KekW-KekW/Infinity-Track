shader_type spatial;
// Vault Car console screen: dark glass with scanlines, a scrolling ledger of figures (bars), a radial lock readout and
// a slow flicker. UV space (QuadMesh).
render_mode unshaded, cull_back;

uniform vec3 color : source_color = vec3(0.35, 0.95, 1.0);
uniform float energy = 1.6;
uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.0) * 43758.5453); }

void fragment() {
	vec2 uv = UV;
	vec3 col = vec3(0.01, 0.03, 0.04);
	// frame bevel
	vec2 e = min(uv, 1.0 - uv);
	float frame = 1.0 - smoothstep(0.02, 0.035, min(e.x, e.y));
	// ledger rows (left two thirds)
	if (uv.x > 0.06 && uv.x < 0.6 && uv.y > 0.1 && uv.y < 0.9) {
		float rows = 9.0;
		float r = floor((uv.y - 0.1) / 0.8 * rows + TIME * 0.6 + seed * 3.0);
		float fy = fract((uv.y - 0.1) / 0.8 * rows + TIME * 0.6 + seed * 3.0);
		float len = 0.25 + 0.7 * hash(vec2(r, 1.0));
		float bar = step(uv.x, 0.06 + 0.54 * len) * step(0.25, fy) * step(fy, 0.7);
		float digits = step(0.5, hash(vec2(floor(uv.x * 60.0), r)));
		col += color * bar * (0.35 + 0.5 * digits);
	}
	// lock dial (right third)
	vec2 p = (uv - vec2(0.79, 0.5)) * vec2(1.6, 1.0);
	float rr = length(p);
	float ang = atan(p.y, p.x);
	float ring = smoothstep(0.012, 0.0, abs(rr - 0.28));
	float ticks = step(0.8, fract(ang / 6.2831 * 24.0)) * step(0.3, rr) * step(rr, 0.36);
	float sweep = smoothstep(0.6, 0.0, fract((ang / 6.2831) - TIME * 0.15)) * step(rr, 0.27);
	col += color * (ring * 0.9 + ticks * 0.6 + sweep * 0.25);
	// scanlines + flicker
	col *= 0.8 + 0.2 * sin(uv.y * 420.0);
	col *= 0.93 + 0.07 * sin(TIME * 23.0 + seed * 5.0);
	col = mix(col, vec3(0.05, 0.06, 0.07), frame);
	ALBEDO = col * energy;
}
