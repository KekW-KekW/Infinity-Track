shader_type sky;
// Night sky over the open hangar roof: star field, Milky Way band, crescent moon, shooting stars.
// `storm` (0..1) blends in the cyan/magenta storm glow of the Techno-Angler fight.
uniform vec3 zenith : source_color = vec3(0.012, 0.022, 0.06);
uniform vec3 horizon : source_color = vec3(0.05, 0.09, 0.16);
uniform vec3 milky_a : source_color = vec3(0.42, 0.36, 0.62);
uniform vec3 milky_b : source_color = vec3(0.75, 0.55, 0.45);
uniform vec3 moon_dir = vec3(0.35, 0.62, -0.7);
uniform float moon_size = 0.045;
uniform float star_density = 1.0;
uniform float storm : hint_range(0.0, 1.0) = 0.0;
uniform vec3 storm_a : source_color = vec3(0.1, 0.75, 0.9);
uniform vec3 storm_b : source_color = vec3(0.8, 0.15, 0.75);

float hash3(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}
float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
float fbm(vec3 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		s += vnoise(p) * a;
		p = p * 2.03 + vec3(7.1, 3.3, 1.7);
		a *= 0.5;
	}
	return s;
}
float stars(vec3 d, float scale, float thresh) {
	vec3 p = d * scale;
	vec3 c = floor(p);
	vec3 f = fract(p) - 0.5;
	float h = hash3(c);
	vec3 off = vec3(hash3(c + 3.1), hash3(c + 7.7), hash3(c + 11.3)) - 0.5;
	float dist = length(f - off * 0.6);
	float tw = 0.7 + 0.3 * sin(TIME * (1.0 + h * 4.0) + h * 40.0);
	return step(thresh, h) * smoothstep(0.09, 0.0, dist) * tw * (0.4 + 1.6 * fract(h * 37.0));
}
void sky() {
	vec3 d = normalize(EYEDIR);
	float up = clamp(d.y, -0.2, 1.0);
	vec3 col = mix(horizon, zenith, pow(max(up, 0.0), 0.55));
	// Milky Way: a tilted great-circle band of dusty light.
	vec3 axis = normalize(vec3(0.75, 0.35, 0.56));
	float band = 1.0 - abs(dot(d, axis));
	float dust = fbm(d * 5.0 + vec3(2.0));
	float core = smoothstep(0.72, 1.0, band) * (0.35 + dust * 1.1);
	float lanes = smoothstep(0.45, 0.7, fbm(d * 11.0 + vec3(9.0)));
	col += mix(milky_a, milky_b, dust) * core * (1.0 - lanes * 0.65) * 0.55;
	float sd = star_density * (1.0 + smoothstep(0.6, 1.0, band) * 1.4);
	float st = stars(d, 70.0, 1.0 - 0.10 * sd) + stars(d, 130.0, 1.0 - 0.08 * sd) * 0.7 + stars(d, 34.0, 1.0 - 0.035 * sd) * 1.6;
	col += vec3(0.85, 0.92, 1.0) * st * smoothstep(-0.05, 0.25, d.y);
	// Crescent moon: a lit disc with a second disc biting into it.
	vec3 md = normalize(moon_dir);
	float m = distance(d, md);
	float disc = smoothstep(moon_size, moon_size * 0.9, m);
	vec3 bite_dir = normalize(md + vec3(0.028, 0.012, 0.0));
	float bite = smoothstep(moon_size * 0.98, moon_size * 0.86, distance(d, bite_dir));
	float crescent = clamp(disc - bite, 0.0, 1.0);
	col += vec3(1.0, 0.97, 0.86) * crescent * 2.4;
	col += vec3(0.35, 0.45, 0.7) * exp(-m * 14.0) * 0.35;
	// Shooting stars: short streaks that cross a slowly changing great circle.
	for (int i = 0; i < 2; i++) {
		float fi = float(i);
		float period = 7.0 + fi * 4.3;
		float tt = TIME / period + fi * 0.37;
		float k = floor(tt);
		float ph = fract(tt);
		vec3 a0 = normalize(vec3(hash3(vec3(k, fi, 1.0)) - 0.5, 0.55 + 0.4 * hash3(vec3(k, fi, 2.0)), hash3(vec3(k, fi, 3.0)) - 0.5));
		vec3 dirv = normalize(cross(a0, vec3(0.3, 1.0, 0.2)));
		vec3 head = normalize(a0 + dirv * (ph * 5.0 - 0.6) * 0.35);
		float along = dot(d - head, -dirv);
		float perp = length((d - head) + dirv * along);
		float streak = smoothstep(0.004, 0.0, perp) * smoothstep(0.12, 0.0, along) * step(0.0, along);
		col += vec3(0.9, 0.95, 1.0) * streak * smoothstep(0.0, 0.05, ph) * smoothstep(0.22, 0.12, ph) * 2.5;
	}
	// Storm: rolling charged cloud glow.
	if (storm > 0.001) {
		float cl = fbm(d * 3.0 + vec3(TIME * 0.12, 0.0, TIME * 0.07));
		float fl = pow(max(sin(TIME * 9.0 + cl * 20.0), 0.0), 24.0) * step(0.6, fract(sin(floor(TIME * 1.3)) * 43758.5));
		vec3 sc = mix(storm_a, storm_b, smoothstep(0.35, 0.7, cl));
		col = mix(col, col * 0.35 + sc * (0.10 + cl * 0.22), storm * 0.85);
		col += sc * fl * storm * 0.6;
	}
	COLOR = col;
}
