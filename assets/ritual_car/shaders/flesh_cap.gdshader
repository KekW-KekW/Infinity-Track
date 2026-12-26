shader_type spatial;
// Cross-section of a cut creature part (Ritual Room), painted flat like the creatures' own watercolour shader: a skin rim,
// fat, bundled muscle and, on a limb's main section, bone with marrow. Jelly creatures show veined jelly instead.
// Vertex data from ritual_slicer.gd: UV.x = 0 middle .. 1 skin, UV.y = 1 on a main section, UV2 = metres on the cut plane,
// COLOR.rgb = skin colour at the rim, COLOR.a = ring radius / 0.5 m.
render_mode unshaded, cull_disabled;

uniform vec3 ambient_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 muscle_col : source_color = vec3(0.66, 0.06, 0.07);
uniform vec3 muscle_dark : source_color = vec3(0.33, 0.015, 0.035);
uniform vec3 fat_col : source_color = vec3(0.95, 0.8, 0.62);
uniform vec3 bone_col : source_color = vec3(0.95, 0.91, 0.8);
uniform vec3 marrow_col : source_color = vec3(0.45, 0.03, 0.09);
uniform vec3 blood_col : source_color = vec3(0.5, 0.01, 0.025);
// 1 = bone and marrow in the main section, 0 = boneless.
uniform float bone_amount = 1.0;
// 1 = jelly flesh in the creature's own colour, shot through with red.
uniform float jelly = 0.0;
// Wet glints on the fresh cut.
uniform float wet = 1.0;
// 0 = just cut .. 1 = the section has drowned in its own blood.
uniform float ooze = 0.0;
uniform float seed = 0.0;
varying vec3 wpos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	float n = hash21(p);
	return vec2(n, hash21(p + n + 17.17));
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

// x = distance to the cell point, y = distance to the nearest cell border, z = the cell's own random number
vec3 voronoi(vec2 p) {
	vec2 g = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 r = o + hash22(g + o) - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = hash21(g + o + 3.1);
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec3(sqrt(d1), sqrt(d2) - sqrt(d1), id);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = UV.x;
	float main_sec = step(0.5, UV.y);
	float radius = max(COLOR.a * 0.5, 0.012);
	vec2 p = UV2 + vec2(seed * 3.7, seed * 1.3);
	float n1 = vnoise(p * 55.0);
	float n2 = vnoise(p * 160.0 + 9.0);
	// metres in from the skin, with a ragged edge
	float depth = (1.0 - r) * radius + (n1 - 0.5) * 0.005;
	float skin_t = 0.0035 + radius * 0.035;
	float fat_t = skin_t + 0.004 + radius * 0.085;

	// muscle: bundles of fibres, each its own red, pale sheaths between them
	vec3 vor = voronoi(p * mix(95.0, 60.0, clamp(radius * 4.0, 0.0, 1.0)));
	float sheath = smoothstep(0.0, 0.085, vor.y);
	vec3 col = mix(muscle_dark, muscle_col, 0.3 + 0.7 * vor.z);
	col *= 0.8 + 0.34 * n2;
	col *= 0.86 + 0.14 * smoothstep(0.0, 0.3, vor.x); // each bundle dips at its core
	col = mix(mix(fat_col, muscle_col, 0.55), col, sheath);

	// bone with a spongy, bloody core
	float br = 0.34 + 0.05 * vnoise(p * 21.0 + 4.0);
	float has_bone = main_sec * bone_amount * (1.0 - jelly);
	float bone = has_bone * (1.0 - smoothstep(br - 0.018, br + 0.018, r));
	float marrow = has_bone * (1.0 - smoothstep(br * 0.52 - 0.02, br * 0.52 + 0.02, r));
	vec3 bcol = bone_col * (0.84 + 0.16 * n2);
	float pores = step(0.6, vnoise(p * 240.0 + 2.0)) * (1.0 - smoothstep(br * 0.5, br * 0.86, r));
	bcol = mix(bcol, marrow_col, pores * 0.75);
	col *= 1.0 - 0.5 * has_bone * smoothstep(0.035, 0.0, abs(r - br - 0.03)); // dark sleeve round the bone
	col = mix(col, bcol, bone);
	col = mix(col, marrow_col * (0.65 + 0.6 * n1), marrow);

	// jelly creatures: their own colour, darker toward the middle, red threads along the cell walls and a blood core
	vec3 jel = COLOR.rgb * (0.5 + 0.28 * n1 + 0.22 * r);
	jel = mix(jel, blood_col * 1.3, (1.0 - sheath) * 0.8);
	jel = mix(jel, blood_col, (1.0 - smoothstep(0.0, 0.5, r)) * 0.75);
	col = mix(col, jel, jelly);

	// fat under the skin, then the skin itself
	float fat = smoothstep(fat_t, skin_t, depth) * (1.0 - jelly);
	col = mix(col, fat_col * (0.86 + 0.22 * n1), fat * mix(0.35, 1.0, main_sec));
	float skin = smoothstep(skin_t, skin_t * 0.55, depth);
	col = mix(col, COLOR.rgb * mix(0.5, 0.74, main_sec), skin);

	// blood wells up from the middle and the bundle seams
	float well = smoothstep(1.0 - ooze * 1.15, 1.0 - ooze * 1.15 + 0.3, (1.0 - r) * 0.55 + n1 * 0.45 + (1.0 - sheath) * 0.25);
	col = mix(col, blood_col * (0.75 + 0.5 * n2), well * 0.86);

	// wet glints that shift as the camera moves
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	float glint = pow(vnoise(p * 210.0 + v.xz * 9.0 + v.y * 5.0), 7.0) * 2.2 + pow(n2, 9.0) * 0.5;
	col += vec3(1.0, 0.86, 0.82) * glint * wet * (0.35 + 0.65 * well + 0.3 * (1.0 - skin));

	ALBEDO = col * ambient_tint;
}
