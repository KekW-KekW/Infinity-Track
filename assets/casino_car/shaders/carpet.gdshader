shader_type spatial;
// Casino carpet: crimson ground, art-deco lattice of gold diamonds, quatrefoil petals and corner medallions (world space, so
// every floor piece lines up), a darker border band along the walls, short-pile fibre noise and foot-traffic wear.
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 base_col : source_color = vec3(0.34, 0.045, 0.06);
uniform vec3 dark_col : source_color = vec3(0.17, 0.02, 0.03);
uniform vec3 gold_col : source_color = vec3(0.62, 0.42, 0.15);
uniform vec3 brown_col : source_color = vec3(0.24, 0.10, 0.05);
uniform float tile = 1.15;
// Border band: rect (xmin, zmin, xmax, zmax) in world metres and band width.
uniform vec4 border_rect = vec4(-7.0, -12.0, 7.0, 12.0);
uniform float border_w = 0.42;
// Worn path (x half width of the aisle, strength).
uniform vec2 aisle = vec2(1.6, 0.18);
varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float line(float d, float w) { return 1.0 - smoothstep(w * 0.5, w, abs(d)); }

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = wp.xz;
	vec2 p = q / tile;
	vec2 c = fract(p) - 0.5;
	float dia = abs(c.x) + abs(c.y);
	float gold = line(dia - 0.5, 0.05) * 0.9;
	gold = max(gold, line(dia - 0.43, 0.022) * 0.7);
	// four petals round the cell centre
	for (int k = 0; k < 4; k++) {
		float a = float(k) * 1.5707963;
		vec2 pc = vec2(cos(a), sin(a)) * 0.21;
		float d = length((c - pc) * vec2(1.0, 1.0));
		gold = max(gold, line(d - 0.13, 0.035));
	}
	float centre = 1.0 - smoothstep(0.045, 0.06, length(c));
	gold = max(gold, centre);
	// medallions at the cell corners
	vec2 cc = abs(c) - 0.5;
	float md = length(cc);
	float med_fill = 1.0 - smoothstep(0.11, 0.125, md);
	gold = max(gold, line(md - 0.16, 0.03));
	gold = max(gold, line(md - 0.07, 0.025));
	vec3 col = mix(base_col, dark_col, med_fill * 0.85 + (1.0 - smoothstep(0.25, 0.27, dia)) * 0.45);
	col = mix(col, brown_col, line(dia - 0.31, 0.03) * 0.8);
	col = mix(col, gold_col, clamp(gold, 0.0, 1.0));
	// border band
	vec2 bmin = border_rect.xy;
	vec2 bmax = border_rect.zw;
	float edge = min(min(q.x - bmin.x, bmax.x - q.x), min(q.y - bmin.y, bmax.y - q.y));
	if (edge < border_w) {
		float t = edge / border_w;
		vec3 bc = dark_col * 1.1;
		bc = mix(bc, gold_col, line(t - 0.22, 0.06) + line(t - 0.82, 0.08));
		float along = (abs(q.x - bmin.x) < border_w || abs(bmax.x - q.x) < border_w) ? q.y : q.x;
		float wave = sin(along * 9.0) * 0.12 + 0.52;
		bc = mix(bc, gold_col * 0.8, line(t - wave, 0.07) * step(0.3, t) * step(t, 0.75));
		col = bc;
	}
	// pile, fibre and wear
	float n = vnoise(q * 70.0) * 0.55 + vnoise(q * 190.0) * 0.45;
	col *= 0.80 + 0.32 * n;
	float wear = vnoise(q * 0.6) * 0.5 + vnoise(q * 2.3) * 0.5;
	float path = (1.0 - smoothstep(aisle.x * 0.6, aisle.x, abs(q.x))) * aisle.y;
	col *= 0.92 + 0.14 * wear - path * 0.5;
	col = mix(col, col * vec3(1.05, 0.95, 0.9), path);
	ALBEDO = col;
	ROUGHNESS = 0.96;
	SPECULAR = 0.18;
	// slight fuzz: brighter at grazing angles
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO += col * fres * 0.35;
}
