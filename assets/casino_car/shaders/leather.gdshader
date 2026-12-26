shader_type spatial;
// Button-tufted leather / velvet upholstery: a diamond lattice of buttons (UV in metres), the cushion puffs up between them
// and creases run button to button. Height is evaluated three times to get the normal, so it needs no texture.
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 col_a : source_color = vec3(0.36, 0.04, 0.055);
uniform vec3 col_b : source_color = vec3(0.20, 0.015, 0.03);
uniform float spacing = 0.19;
uniform float tufted = 1.0;
uniform float sheen = 0.5;
uniform float gloss = 0.42;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 15731.743); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// distance to the nearest button on a diamond lattice
float puff(vec2 uv) {
	vec2 p = uv / spacing;
	vec2 r = vec2(p.x + p.y, p.x - p.y) * 0.7071;
	vec2 c = fract(r) - 0.5;
	float d = length(c);
	float h = smoothstep(0.0, 0.5, d);
	float crease = min(abs(c.x), abs(c.y));
	h = 1.0 - h * 0.15 - (1.0 - smoothstep(0.0, 0.08, d)) * 0.6;
	h = mix(1.0, h, tufted);
	h -= (1.0 - smoothstep(0.0, 0.05, crease)) * 0.25 * tufted * smoothstep(0.08, 0.3, d);
	return h;
}

void fragment() {
	vec2 uv = UV;
	float e = 0.004;
	float h = puff(uv);
	float hx = puff(uv + vec2(e, 0.0));
	float hy = puff(uv + vec2(0.0, e));
	vec3 n = normalize(vec3((h - hx) * 0.9, (h - hy) * 0.9, e * 8.0));
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	float grain = vnoise(uv * 260.0) * 0.5 + vnoise(uv * 70.0) * 0.5;
	vec3 col = mix(col_b, col_a, clamp(h * 1.15 - 0.1, 0.0, 1.0)) * (0.9 + 0.18 * grain) * COLOR.rgb;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = col + col_a * fres * sheen;
	ROUGHNESS = gloss + grain * 0.12 + (1.0 - h) * 0.2;
	SPECULAR = 0.5;
}
