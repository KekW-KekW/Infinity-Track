shader_type spatial;
// Woods Car forest floor. One mesh, no textures: leaf litter, moss, meadow grass, trodden dirt and bare rock are mixed
// from the masks the builder stores per vertex (CUSTOM0: r trail, g meadow, b rock, a damp shore) and broken up with
// world-space noise, so nothing tiles.
render_mode cull_back, diffuse_burley;

uniform vec3 litter_a : source_color = vec3(0.23, 0.17, 0.1);
uniform vec3 litter_b : source_color = vec3(0.36, 0.27, 0.15);
uniform vec3 moss_col : source_color = vec3(0.13, 0.21, 0.08);
uniform vec3 grass_a : source_color = vec3(0.15, 0.25, 0.08);
uniform vec3 grass_b : source_color = vec3(0.27, 0.34, 0.12);
uniform vec3 dirt_a : source_color = vec3(0.33, 0.25, 0.17);
uniform vec3 dirt_b : source_color = vec3(0.47, 0.38, 0.27);
uniform vec3 rock_a : source_color = vec3(0.34, 0.34, 0.33);
uniform vec3 rock_b : source_color = vec3(0.5, 0.49, 0.46);
uniform vec3 mud_col : source_color = vec3(0.14, 0.11, 0.08);
uniform float bump : hint_range(0.0, 2.0) = 0.8;

varying vec3 wpos;
varying vec4 mask;

float hash(vec2 p) {
	p = fract(p * vec2(0.3183099, 0.3678794) + vec2(0.71, 0.113));
	p *= 17.0;
	return fract(p.x * p.y * (p.x + p.y));
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(13.1, 7.7);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mask = CUSTOM0;
}

void fragment() {
	vec2 p = wpos.xz;
	float n_big = fbm(p * 0.07);
	float n_mid = fbm(p * 0.45 + 3.0);
	float n_fine = vnoise(p * 6.0);
	float n_grit = vnoise(p * 23.0);
	// forest floor: litter with mossy patches and darker needle beds
	vec3 col = mix(litter_a, litter_b, n_mid * 0.7 + n_grit * 0.45);
	col *= 0.82 + 0.3 * n_fine;
	float moss = smoothstep(0.56, 0.78, n_big + n_mid * 0.35);
	col = mix(col, moss_col * (0.75 + 0.5 * n_fine), moss * 0.85);
	// fallen leaves: scattered warm flecks
	float fleck = smoothstep(0.83, 0.9, vnoise(p * 11.0 + 40.0)) * (1.0 - moss);
	col = mix(col, vec3(0.42, 0.25, 0.09), fleck * 0.6);
	// meadow
	float gm = clamp(mask.g * 1.25 + (n_mid - 0.5) * 0.5 * step(0.02, mask.g), 0.0, 1.0);
	vec3 grass = mix(grass_a, grass_b, n_big * 0.6 + n_fine * 0.5);
	col = mix(col, grass * (0.85 + 0.25 * n_grit), smoothstep(0.25, 0.7, gm));
	// trail: packed dirt with pebbles, ragged edges
	float tm = clamp(mask.r * 1.3 + (n_mid - 0.5) * 0.7 * step(0.02, mask.r), 0.0, 1.0);
	vec3 dirt = mix(dirt_a, dirt_b, n_fine * 0.55 + n_big * 0.3);
	float pebble = smoothstep(0.84, 0.9, vnoise(p * 27.0 + 9.0));
	dirt = mix(dirt, vec3(0.46, 0.43, 0.39), pebble * 0.55);
	col = mix(col, dirt, smoothstep(0.35, 0.75, tm));
	// rock
	float rm = clamp(mask.b * 1.2 + (n_mid - 0.5) * 0.4 * step(0.02, mask.b), 0.0, 1.0);
	vec3 rock = mix(rock_a, rock_b, fbm(p * 0.9 + wpos.y * 0.7) * 0.9 + n_grit * 0.25);
	rock = mix(rock, moss_col * 0.9, smoothstep(0.55, 0.75, n_big + n_fine * 0.3) * 0.55);
	col = mix(col, rock, smoothstep(0.3, 0.7, rm));
	// damp shore
	col = mix(col, mud_col * (0.8 + 0.4 * n_fine), smoothstep(0.1, 0.8, mask.a));
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.55, smoothstep(0.3, 0.9, mask.a));
	SPECULAR = 0.2;
	// small relief from the noise itself
	float e = 0.11;
	float hx = fbm((p + vec2(e, 0.0)) * 1.9) - fbm((p - vec2(e, 0.0)) * 1.9);
	float hz = fbm((p + vec2(0.0, e)) * 1.9) - fbm((p - vec2(0.0, e)) * 1.9);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz + vec3(-hx, 0.0, -hz) * bump * 1.6);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
