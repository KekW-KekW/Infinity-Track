shader_type spatial;
// Kaiju Car: the wet streets. Asphalt with lane lines, zebra crossings and stop lines at the scramble crossing,
// paved pavements with tactile strips, puddles that mirror the neon, rain rings.
render_mode diffuse_burley, specular_schlick_ggx;

uniform float road_half = 14.0;
uniform float walk_half = 20.0;
uniform float cross_z = -80.0;
uniform float cross_road_half = 14.0;
uniform float cross_walk_half = 20.0;
uniform float rain : hint_range(0.0, 1.0) = 1.0;
uniform float puddles : hint_range(0.0, 1.0) = 0.6;

varying vec3 wpos;

float hash1(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1.0, 0.0)), f.x), mix(hash1(i + vec2(0.0, 1.0)), hash1(i + vec2(1.0, 1.0)), f.x), f.y);
}

float line(float d, float half_w, float aa) {
	return 1.0 - smoothstep(half_w - aa, half_w + aa, abs(d));
}

// rain rings: height derivative of expanding circles in a jittered grid
vec2 rings(vec2 p, float t) {
	vec2 acc = vec2(0.0);
	for (int k = 0; k < 2; k++) {
		vec2 q = p * (1.0 + float(k) * 0.37) + float(k) * 13.7;
		vec2 c = floor(q);
		vec2 f = fract(q);
		float r0 = hash1(c + float(k));
		vec2 o = vec2(hash1(c * 1.7 + 3.0), hash1(c * 2.3 + 9.0)) * 0.6 + 0.2;
		float life = fract(t * (0.7 + r0 * 0.6) + r0 * 7.0);
		vec2 d = f - o;
		float dist = length(d);
		float w = sin((dist - life * 0.45) * 60.0) * smoothstep(0.06, 0.0, abs(dist - life * 0.45)) * (1.0 - life);
		acc += normalize(d + 0.0001) * w;
	}
	return acc;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float aa = max(fwidth(p.x), fwidth(p.y)) * 0.75 + 0.004;
	float ax = abs(p.x);
	float cz = p.y - cross_z;
	float az = abs(cz);
	float on_main = 1.0 - smoothstep(road_half - aa, road_half + aa, ax);
	float on_cross = 1.0 - smoothstep(cross_road_half - aa, cross_road_half + aa, az);
	float road = max(on_main, on_cross);
	float walk_main = 1.0 - smoothstep(walk_half - aa, walk_half + aa, ax);
	float walk_cross = 1.0 - smoothstep(cross_walk_half - aa, cross_walk_half + aa, az);
	float walk = max(walk_main, walk_cross) * (1.0 - road);
	float box = on_main * on_cross; // the crossing itself

	// asphalt
	float agg = vnoise2(p * 9.0) * 0.5 + vnoise2(p * 31.0) * 0.5;
	float patch = vnoise2(p * 0.23);
	vec3 asphalt = vec3(0.032, 0.034, 0.038) * (0.7 + 0.5 * agg) * (0.8 + 0.4 * patch);
	// lane paint
	float paint = 0.0;
	vec3 paint_col = vec3(0.62, 0.63, 0.6);
	float in_main_run = on_main * (1.0 - smoothstep(cross_walk_half + 3.0, cross_walk_half + 6.0, cross_walk_half + 6.0 - az + cross_walk_half));
	float off_cross = smoothstep(cross_walk_half + 5.5, cross_walk_half + 6.0, az);
	float off_main = smoothstep(walk_half + 5.5, walk_half + 6.0, ax);
	// main avenue: orange centre line, dashed lanes, edge lines
	float dash_z = step(0.45, fract(p.y / 9.0));
	float m_centre = line(ax, 0.09, aa) + line(ax - 0.32, 0.0, aa) * 0.0;
	float m_lanes = (line(ax - 3.5, 0.075, aa) + line(ax - 7.0, 0.075, aa) + line(ax - 10.5, 0.075, aa)) * dash_z;
	float m_edge = line(ax - (road_half - 0.5), 0.075, aa);
	float main_paint = (m_lanes + m_edge) * on_main * off_cross;
	float dash_x = step(0.45, fract(p.x / 9.0));
	float c_lanes = (line(az - 3.5, 0.075, aa) + line(az - 7.0, 0.075, aa) + line(az - 10.5, 0.075, aa)) * dash_x;
	float c_edge = line(az - (cross_road_half - 0.5), 0.075, aa);
	float cross_paint = (c_lanes + c_edge) * on_cross * off_main;
	paint = max(main_paint, cross_paint);
	float centre = max(m_centre * on_main * off_cross, line(az, 0.09, aa) * on_cross * off_main);
	// zebra crossings on the four sides of the crossing, and both diagonals across it
	float zb_main = on_main * line(az - (cross_road_half + 3.0), 2.2, aa) * step(0.5, fract(p.x / 1.1));
	float zb_cross = on_cross * line(ax - (road_half + 3.0), 2.2, aa) * step(0.5, fract(p.y / 1.1));
	float stop_main = on_main * line(az - (cross_road_half + 7.0), 0.22, aa) * step(0.0, p.x * cz);
	float stop_cross = on_cross * line(ax - (road_half + 7.0), 0.22, aa) * step(0.0, -p.x * cz);
	float d1 = (p.x + cz) * 0.7071;
	float d2 = (p.x - cz) * 0.7071;
	float diag = box * max(line(d1, 2.0, aa) * step(0.5, fract(d2 / 1.1)), line(d2, 2.0, aa) * step(0.5, fract(d1 / 1.1)));
	paint = max(paint, max(max(zb_main, zb_cross), max(max(stop_main, stop_cross), diag)));
	float wear = 0.55 + 0.45 * vnoise2(p * 2.7) * (0.5 + 0.5 * agg);
	vec3 col = mix(asphalt, paint_col * wear, paint * road);
	col = mix(col, vec3(0.75, 0.42, 0.06) * wear, centre * road * (1.0 - paint));

	// pavement: pavers, kerb stones, yellow tactile strip
	vec2 tile = fract(p / 0.6);
	float joint = 1.0 - smoothstep(0.0, 0.05, min(min(tile.x, 1.0 - tile.x), min(tile.y, 1.0 - tile.y)));
	float tr = hash1(floor(p / 0.6));
	vec3 paver = vec3(0.11, 0.108, 0.105) * (0.75 + 0.35 * tr) * (1.0 - 0.5 * joint);
	float kerb_d = min(abs(ax - road_half) + (1.0 - on_cross * 0.0) * 0.0, abs(az - cross_road_half));
	float kerb_main = line(ax - (road_half + 0.14), 0.14, aa) * (1.0 - on_cross);
	float kerb_cross = line(az - (cross_road_half + 0.14), 0.14, aa) * (1.0 - on_main);
	float kerb = max(kerb_main, kerb_cross);
	float tact_main = line(ax - (road_half + 1.3), 0.16, aa) * (1.0 - walk_cross);
	float tact_cross = line(az - (cross_road_half + 1.3), 0.16, aa) * (1.0 - walk_main);
	float tact = max(tact_main, tact_cross);
	float dots = step(0.35, fract(p.x / 0.1)) * step(0.35, fract(p.y / 0.1));
	paver = mix(paver, vec3(0.62, 0.46, 0.05) * (0.7 + 0.3 * dots), tact);
	paver = mix(paver, vec3(0.22, 0.22, 0.215) * (0.8 + 0.2 * tr), kerb);
	// lots and alleys behind the pavement
	vec3 lot = vec3(0.045, 0.045, 0.048) * (0.7 + 0.5 * vnoise2(p * 1.3));
	vec3 base = mix(lot, paver, walk);
	base = mix(base, col, road);
	float dummy = kerb_d * 0.0 + in_main_run * 0.0;

	// water: puddles where the ground dips
	float dip = vnoise2(p * 0.11 + 3.0) * 0.6 + vnoise2(p * 0.37) * 0.4;
	float pud = smoothstep(0.62 - puddles * 0.25, 0.7 - puddles * 0.2, dip) * (1.0 - kerb);
	float film = 0.35 + 0.65 * pud;
	ALBEDO = base * mix(1.0, 0.55, pud) + dummy;
	float dry_rough = mix(0.62, 0.8, walk);
	ROUGHNESS = mix(dry_rough, 0.035, pud) - rain * 0.22 * (1.0 - pud) * (0.5 + 0.5 * agg);
	ROUGHNESS = clamp(ROUGHNESS - paint * 0.1, 0.03, 1.0);
	SPECULAR = mix(0.5, 0.8, pud);
	METALLIC = 0.0;
	// surface relief: aggregate on the dry parts, rain rings on the wet
	vec2 rr = rings(p * 0.9, TIME) * rain * film;
	vec2 gr = vec2(vnoise2(p * 31.0 + 0.1) - vnoise2(p * 31.0 - 0.1), vnoise2(p * 31.0 + vec2(-0.1, 0.1)) - vnoise2(p * 31.0 + vec2(0.1, -0.1))) * (1.0 - pud);
	vec3 nw = normalize(vec3(rr.x * 0.5 + gr.x * 0.6, 1.0, rr.y * 0.5 + gr.y * 0.6));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
