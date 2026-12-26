shader_type spatial;
// Kaiju Car: tower walls. Window grid with lit and dark rooms, whole lit office floors, mullions, floor bands,
// shopfronts, rain streaks; plain weathered concrete for roofs, broken edges and rubble.
// UV = metres along the wall / metres above the street. COLOR.rgb = wall tint, COLOR.a = style
// (0 = glass curtain wall, 0.5 = concrete with punched windows, 1 = ribbon windows).
// UV2.x = the building's own random number. UV2.y = 0 wall, 0.5 shopfront, 1 plain concrete.
render_mode diffuse_burley, specular_schlick_ggx;

uniform float floor_height = 3.6;
uniform float bay_width = 3.2;
uniform float window_energy = 1.5;
uniform vec3 warm_light : source_color = vec3(1.0, 0.78, 0.48);
uniform vec3 cool_light : source_color = vec3(0.62, 0.82, 1.0);
uniform float wetness : hint_range(0.0, 1.0) = 0.7;
// 1 = the lights are on. Drops and flickers when the building is hit.
instance uniform float power = 1.0;
// 0 = clean, 1 = cracked and sooty.
instance uniform float damage = 0.0;

varying vec3 wpos;
// flat: an interpolated seed wobbles in its last bits and the hashes below turn that into speckle
varying flat float seed;

float hash1(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1.0, 0.0)), f.x), mix(hash1(i + vec2(0.0, 1.0)), hash1(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	seed = UV2.x * 97.0;
}

void fragment() {
	float style = COLOR.a;
	float plain = smoothstep(0.75, 0.95, UV2.y);
	float shop = (1.0 - plain) * smoothstep(0.25, 0.45, UV2.y);
	float bay = bay_width * mix(0.55, 1.0, step(0.25, style));
	vec2 g = vec2(UV.x / bay, UV.y / floor_height);
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float r1 = hash1(cell + vec2(seed, seed * 1.7));
	float r2 = hash1(cell * 1.31 + vec2(seed * 3.1, 7.0));
	float row = hash1(vec2(cell.y, seed * 5.3));

	// window opening per style
	vec2 lo = vec2(0.06, 0.3);
	vec2 hi = vec2(0.94, 0.9);
	if (style < 0.25) {
		lo = vec2(0.035, 0.1);
		hi = vec2(0.965, 0.955);
	} else if (style > 0.75) {
		lo = vec2(-0.1, 0.36);
		hi = vec2(1.1, 0.84);
	} else {
		lo = vec2(0.17, 0.3);
		hi = vec2(0.83, 0.86);
	}
	if (shop > 0.5) {
		lo = vec2(0.04, 0.04);
		hi = vec2(0.96, 0.8);
	}
	vec2 aa = fwidth(g) * 1.2;
	float win = smoothstep(lo.x - aa.x, lo.x + aa.x, f.x) * smoothstep(hi.x + aa.x, hi.x - aa.x, f.x)
		* smoothstep(lo.y - aa.y, lo.y + aa.y, f.y) * smoothstep(hi.y + aa.y, hi.y - aa.y, f.y);
	win *= 1.0 - plain;
	// far away the grid melts into its average
	float far = smoothstep(0.35, 0.9, max(aa.x, aa.y));

	// which rooms are lit
	float floor_lit = step(0.92, row);
	float lit = max(step(0.85, r1), floor_lit * step(0.14, r1));
	lit = mix(lit, 1.0, shop * step(0.2, r1));
	vec3 lamp = mix(warm_light, cool_light, step(0.55, hash1(vec2(seed, cell.y * 0.37 + floor(r2 * 3.0)))));
	lamp = mix(lamp, vec3(0.4, 0.6, 1.0), step(0.93, r2));
	// inside the room: blinds, a brighter ceiling strip, furniture shadows
	float blind = step(0.5, r2) * smoothstep(hi.y - (hi.y - lo.y) * r1 * 0.6, hi.y - (hi.y - lo.y) * r1 * 0.6 + 0.02, f.y);
	float inner = 0.55 + 0.45 * smoothstep(lo.y, hi.y, f.y);
	inner *= 0.75 + 0.25 * vnoise2(vec2(UV.x * 1.7 + seed, UV.y * 2.3));
	inner *= 1.0 - 0.55 * blind;
	float flick = 1.0;
	if (power < 0.999) {
		flick = step(hash1(vec2(floor(TIME * 18.0), seed + cell.y)), power * power);
	}
	vec3 glow = lamp * lit * win * inner * window_energy * power * flick * mix(1.0, 1.6, shop);

	// wall
	float grime = vnoise2(vec2(UV.x * 0.35 + seed, UV.y * 0.08)) * 0.6 + vnoise2(UV * vec2(2.1, 0.5) + seed) * 0.4;
	float streak = vnoise2(vec2(UV.x * 3.0 + seed, UV.y * 0.12));
	vec3 wall = COLOR.rgb * (0.62 + 0.5 * grime) * (0.85 + 0.15 * streak);
	float band = 1.0 - smoothstep(0.02, 0.06, f.y) * smoothstep(0.985, 0.95, f.y);
	wall *= mix(1.0, 0.72, band * (1.0 - plain));
	// plain concrete: pour lines and pits
	float pits = vnoise2(wpos.xz * 2.3 + wpos.y * 1.7);
	wall = mix(wall, COLOR.rgb * (0.55 + 0.5 * pits) * (0.8 + 0.3 * grime), plain);
	vec3 glass = mix(vec3(0.012, 0.018, 0.026), vec3(0.03, 0.045, 0.06), r2) * (0.6 + 0.4 * streak);
	// damage: soot and cracks
	float crack = 1.0 - smoothstep(0.0, 0.05, abs(vnoise2(UV * 0.22 + seed * 3.0) - 0.5));
	float soot = damage * (0.45 + 0.55 * vnoise2(UV * 0.11 + seed));
	wall *= 1.0 - 0.6 * soot - 0.5 * crack * damage;
	float w = win * (1.0 - far * 0.35);
	ALBEDO = mix(wall, glass, w);
	ROUGHNESS = mix(mix(0.78, 0.5, wetness * streak), mix(0.1, 0.55, lit * inner), w);
	METALLIC = 0.0;
	SPECULAR = 0.5;
	EMISSION = glow;
}
