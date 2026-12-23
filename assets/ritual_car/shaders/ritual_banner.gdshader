shader_type spatial;
// Hanging banners of the Ritual Car: heavy red cloth that stirs in the draught, a black border, a horned sigil and a
// ragged hem. UV.x across, UV.y from the pole (0) down to the hem (1).
render_mode cull_disabled;
uniform float seed = 0.0;
uniform float sway = 1.0;
uniform vec3 cloth : source_color = vec3(0.38, 0.012, 0.02);
uniform vec3 trim : source_color = vec3(0.03, 0.02, 0.022);
uniform vec3 thread : source_color = vec3(0.85, 0.52, 0.2);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	float hang = UV.y;
	float w = sin(TIME * 0.9 + seed * 6.0 + UV.y * 3.2) * 0.11 + sin(TIME * 1.7 + seed * 2.0 + UV.y * 7.0 + UV.x * 2.0) * 0.035;
	VERTEX += NORMAL * w * hang * sway;
	VERTEX.x += sin(UV.y * 9.0 + seed) * 0.012 * hang;
}
void fragment() {
	vec2 p = UV;
	// ragged hem: teeth cut out of the bottom edge
	float teeth = abs(fract(p.x * 3.0) - 0.5) * 0.09;
	float tear = vnoise(vec2(p.x * 14.0, 3.0)) * 0.035;
	if (p.y > 0.955 - teeth + tear) {
		discard;
	}
	float weave = 0.86 + 0.14 * sin(p.x * 420.0) * sin(p.y * 1500.0);
	float stain = vnoise(p * vec2(5.0, 9.0)) * 0.5 + vnoise(p * vec2(17.0, 31.0)) * 0.5;
	vec3 col = cloth * (0.55 + 0.75 * stain) * weave;
	float bx = min(p.x, 1.0 - p.x);
	float border = 1.0 - smoothstep(0.075, 0.085, bx);
	col = mix(col, trim, border);
	float line = (1.0 - smoothstep(0.0, 0.006, abs(bx - 0.105))) + (1.0 - smoothstep(0.0, 0.004, abs(bx - 0.125)));
	col = mix(col, thread * (0.5 + 0.5 * stain), clamp(line, 0.0, 1.0));
	// sigil: a horned skull-eye in gold thread and black
	vec2 c = (p - vec2(0.5, 0.36)) * vec2(1.0, 3.6);
	float rr = length(c);
	float ring = 1.0 - smoothstep(0.0, 0.012, abs(rr - 0.3));
	float eye = max(length(c - vec2(0.0, -0.16)), length(c + vec2(0.0, -0.16))) - 0.27;
	float horn_l = abs(length(c - vec2(-0.2, 0.36)) - 0.26);
	float horn_r = abs(length(c - vec2(0.2, 0.36)) - 0.26);
	float horns = (1.0 - smoothstep(0.0, 0.02, min(horn_l, horn_r))) * step(0.27, c.y) * step(abs(c.x), 0.44);
	float sig = max(ring, max(1.0 - smoothstep(0.0, 0.014, abs(eye)), horns));
	col = mix(col, vec3(0.02, 0.0, 0.0), step(eye, 0.0) * 0.85);
	float slit = abs(c.x) - 0.022 * (1.0 - pow(clamp(abs(c.y) / 0.11, 0.0, 1.0), 2.0));
	col = mix(col, thread, step(eye, 0.0) * (1.0 - smoothstep(0.0, 0.01, slit)));
	col = mix(col, thread * (0.6 + 0.4 * stain), clamp(sig, 0.0, 1.0));
	// old blood soaked up from the hem
	float soak = smoothstep(0.62, 0.98, p.y + (stain - 0.5) * 0.3);
	col = mix(col, vec3(0.07, 0.0, 0.004), soak * 0.75);
	ALBEDO = col;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
	BACKLIGHT = vec3(0.22, 0.01, 0.01);
}
