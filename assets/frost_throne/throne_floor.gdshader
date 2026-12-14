shader_type spatial;
// Deck of the Lord of Snow's throne car (frost_car_1): thick cracked sea-ice laid in plates over the steel deck, hoar frost in the
// cracks, a glossy wet sheen, and the summoning circle in front of the throne: a ring of glyphs, spokes, satellite seals and
// cyan / magenta circuit lanes running down the car (top-down reference). rune_power drives the glow (dim while he sleeps).
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform vec2 rune_center = vec2(0.8, -10.5);
uniform float rune_radius = 4.6;
uniform float rune_power = 1.0;
uniform float lane_length = 9.5;
// Length of the lanes towards -z (the exit side).
uniform float lane_length_back = 9.5;
// Distance from the circle centre (+x) to the seal near the wall the lower lanes run to.
uniform float side_seal = 6.2;
uniform vec3 cyan : source_color = vec3(0.25, 0.95, 1.0);
uniform vec3 magenta : source_color = vec3(1.0, 0.2, 0.85);
uniform float cell_size = 1.7;
varying vec3 wp;

float hash1(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec2 hash2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }

// Voronoi: x = distance to the nearest crack (cell border), yz = id of the cell.
vec3 cracks(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	vec2 mg;
	vec2 mr;
	float md = 8.0;
	for (int j = -1; j <= 1; j++)
	for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j));
		vec2 o = hash2(n + g);
		vec2 r = g + o - f;
		float d = dot(r, r);
		if (d < md) { md = d; mr = r; mg = g; }
	}
	md = 8.0;
	for (int j = -2; j <= 2; j++)
	for (int i = -2; i <= 2; i++) {
		vec2 g = mg + vec2(float(i), float(j));
		vec2 o = hash2(n + g);
		vec2 r = g + o - f;
		if (dot(mr - r, mr - r) > 0.00001) {
			md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
		}
	}
	return vec3(md, n + mg);
}

float line_seg(vec2 p, vec2 a, vec2 b, float w) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return 1.0 - smoothstep(w * 0.5, w * 0.5 + 0.02, length(pa - ba * h));
}

float ring(float r, float at, float w) {
	return 1.0 - smoothstep(w * 0.5, w * 0.5 + 0.02, abs(r - at));
}

// One glyph in a unit cell (0..1): up to five strokes picked from a 3x3 lattice.
float glyph(vec2 q, float seed, float w) {
	float g = 0.0;
	vec2 pts[9] = vec2[](vec2(0.2, 0.15), vec2(0.5, 0.15), vec2(0.8, 0.15), vec2(0.2, 0.5), vec2(0.5, 0.5), vec2(0.8, 0.5), vec2(0.2, 0.85), vec2(0.5, 0.85), vec2(0.8, 0.85));
	for (int k = 0; k < 5; k++) {
		float h = hash1(vec2(seed, float(k) * 7.31));
		float h2 = hash1(vec2(seed * 1.7 + 3.1, float(k) * 2.17));
		int a = int(h * 9.0);
		int b = int(h2 * 9.0);
		if (a == b || h < 0.12) { continue; }
		g = max(g, line_seg(q, pts[a], pts[b], w));
	}
	return g;
}

float circle_art(vec2 p, float R, out float mag) {
	float r = length(p);
	float ang = atan(p.x, p.y);
	float c = 0.0;
	mag = 0.0;
	c = max(c, ring(r, R, 0.09));
	c = max(c, ring(r, R * 0.8, 0.06));
	c = max(c, ring(r, R * 0.47, 0.07));
	c = max(c, ring(r, R * 0.36, 0.04));
	// Glyph band between the two outer rings.
	if (r > R * 0.82 && r < R * 0.98) {
		float n = 28.0;
		float u = (ang / 6.2831853 + 0.5) * n;
		float id = floor(u);
		vec2 q = vec2(fract(u), (r - R * 0.82) / (R * 0.16));
		q = vec2(q.x * 1.15 - 0.075, q.y);
		c = max(c, glyph(q, id + 3.0, 0.08) * step(0.25, hash1(vec2(id, 1.0))));
	}
	// Spokes between the inner rings and the glyph band, with arrow heads.
	for (int k = 0; k < 6; k++) {
		float a = float(k) * 1.0471976;
		vec2 d = vec2(sin(a), cos(a));
		c = max(c, line_seg(p, d * R * 0.47, d * R * 0.8, 0.05));
		vec2 tip = d * R * 0.7;
		vec2 sd = vec2(d.y, -d.x) * 0.22;
		c = max(c, line_seg(p, tip, tip - d * 0.3 + sd, 0.05));
		c = max(c, line_seg(p, tip, tip - d * 0.3 - sd, 0.05));
	}
	// Inner seal: a triangle with a short rune inside, magenta.
	vec2 t0 = vec2(0.0, R * 0.3);
	vec2 t1 = vec2(R * 0.26, -R * 0.15);
	vec2 t2 = vec2(-R * 0.26, -R * 0.15);
	mag = max(mag, max(line_seg(p, t0, t1, 0.05), max(line_seg(p, t1, t2, 0.05), line_seg(p, t2, t0, 0.05))));
	mag = max(mag, glyph((p + vec2(0.18)) / 0.36, 91.0, 0.1) * step(length(p), R * 0.2));
	// The ice under the outer ring is cut along it (the circle is older than the cracks).
	return c;
}

float seal(vec2 p, float R, float seed) {
	float r = length(p);
	float c = max(ring(r, R, 0.06), ring(r, R * 0.75, 0.035));
	if (r < R * 0.7) {
		c = max(c, glyph(p / (R * 1.2) + 0.5, seed, 0.11));
	}
	return c;
}

// Circuit lanes running from the circle: straight runs with one 45-degree jog, like traces on a board.
float trace(vec2 p, float x0, float x1, float z0, float z1, float jog_at) {
	vec2 a = vec2(x0, z0);
	vec2 b = vec2(x0, jog_at);
	vec2 c = vec2(x1, jog_at + sign(z1 - z0) * abs(x1 - x0));
	vec2 d = vec2(x1, z1);
	return max(line_seg(p, a, b, 0.055), max(line_seg(p, b, c, 0.055), line_seg(p, c, d, 0.055)));
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 xz = wp.xz;
	// ---- ice plates
	vec2 warp = (texture(grime, xz * 0.05).rg - 0.5) * 0.6;
	vec3 v = cracks((xz + warp) / cell_size);
	float crack_d = v.x * cell_size;
	float cid = hash1(v.yz);
	float crack = 1.0 - smoothstep(0.0, 0.035, crack_d);
	float crack_halo = 1.0 - smoothstep(0.0, 0.22, crack_d);
	float fine = texture(grime, xz * 0.9).b;
	float frost = smoothstep(0.45, 0.8, texture(grime, xz * 0.21 + 0.3).g * 0.7 + crack_halo * 0.5);
	vec3 deep = mix(vec3(0.16, 0.33, 0.47), vec3(0.24, 0.44, 0.58), cid);
	vec3 surface = mix(vec3(0.50, 0.70, 0.82), vec3(0.62, 0.80, 0.90), cid);
	vec3 col = mix(surface, deep, 0.45 + 0.3 * fine);
	col = mix(col, vec3(0.85, 0.93, 0.98), crack_halo * 0.45);
	col = mix(col, vec3(0.08, 0.15, 0.22), crack * 0.85);
	col = mix(col, vec3(0.90, 0.95, 1.0), frost * 0.55);
	// Plates are not quite level: tilt each one a little so the sheen breaks at the cracks.
	vec2 tilt = (hash2(v.yz + 5.0) - 0.5) * 0.14;
	vec3 nw = normalize(vec3(tilt.x + (fine - 0.5) * 0.05, 1.0, tilt.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	float rough = mix(0.06, 0.55, frost) + crack * 0.4;

	// ---- runes
	vec2 p = xz - rune_center;
	float mag = 0.0;
	float cy = circle_art(vec2(p.x, p.y), rune_radius, mag);
	float lanes_c = 0.0;
	float lanes_m = 0.0;
	for (int s = -1; s <= 1; s += 2) {
		float sz = float(s);
		float z0 = sz * rune_radius * 0.99;
		float z1 = sz * (rune_radius + (s > 0 ? lane_length : lane_length_back));
		lanes_c = max(lanes_c, trace(p, -0.38, -0.38, z0, z1, z0 + sz * 1.0));
		lanes_c = max(lanes_c, trace(p, 0.38, 0.38, z0, z1, z0 + sz * 1.0));
		lanes_m = max(lanes_m, trace(p, -1.05, -1.55, sz * rune_radius * 0.88, z1, z0 + sz * 1.6));
		lanes_m = max(lanes_m, trace(p, 1.05, 1.55, sz * rune_radius * 0.88, z1, z0 + sz * 1.6));
		// satellite seals where the lanes leave the circle
		cy = max(cy, seal(p - vec2(0.0, sz * (rune_radius + 1.2)), 0.62, 11.0 + sz));
	}
	// Lanes to the seal by the far wall (+x).
	lanes_c = max(lanes_c, line_seg(p, vec2(rune_radius, 0.0), vec2(side_seal - 0.7, 0.0), 0.055));
	lanes_m = max(lanes_m, line_seg(p, vec2(rune_radius * 0.9, -0.9), vec2(side_seal - 0.5, -0.9), 0.05));
	lanes_m = max(lanes_m, line_seg(p, vec2(rune_radius * 0.9, 0.9), vec2(side_seal - 0.5, 0.9), 0.05));
	cy = max(cy, seal(p - vec2(side_seal, 0.0), 0.68, 41.0));
	// cut the satellite gaps out of the lanes
	float pulse = 0.65 + 0.35 * sin(TIME * 1.7 - length(p) * 0.9);
	float travel = 0.7 + 0.6 * pow(0.5 + 0.5 * sin(TIME * 3.0 - abs(p.y) * 1.3), 6.0);
	vec3 glow = cyan * (cy * pulse + lanes_c * travel) + magenta * (mag * pulse + lanes_m * travel);
	float lit = clamp(cy + lanes_c + lanes_m + mag, 0.0, 1.0);
	// Lines are cut into the ice: darker groove under the light.
	col = mix(col, vec3(0.05, 0.12, 0.18), lit * 0.6);

	ALBEDO = col;
	ROUGHNESS = mix(rough, 0.25, lit);
	SPECULAR = 0.7;
	METALLIC = 0.0;
	EMISSION = glow * rune_power * 2.6 + col * 0.03;
}
