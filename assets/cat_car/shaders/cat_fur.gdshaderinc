// Cat Tree Car: coat patterns shared by the fur base pass and the fur shells. Every cat mesh carries
//   CUSTOM0.xyz = rest position in cat space (metres, cat faces +Z), CUSTOM0.w = part (0 torso, 1 head, 2 ear, 3 front leg,
//   4 back leg, 5 tail, 6 haunch/ruff), CUSTOM1 = part-local coords:
//   torso/haunch: x = side (-1..1), y = height (-1 belly .. 1 spine), z = 0 rump .. 1 chest
//   head: xyz = unit direction from the skull centre (z forward, y up); ear: z = 0 base .. 1 tip, w = 1 on the inner face
//   legs / tail: z = 0 root .. 1 tip, x = 1 on the outer side
#include "res://assets/cat_car/shaders/cat_noise.gdshaderinc"

uniform int pattern = 0; // 0 solid, 1 mackerel tabby, 2 calico, 3 tuxedo, 4 colorpoint, 5 mitted colorpoint, 6 brown tabby + white, 7 orange tabby
uniform vec3 base_col : source_color = vec3(0.5);
uniform vec3 under_col : source_color = vec3(0.7);
uniform vec3 dark_col : source_color = vec3(0.1);
uniform vec3 alt_col : source_color = vec3(0.85, 0.45, 0.12);
uniform vec3 white_col : source_color = vec3(0.95, 0.94, 0.9);
uniform float stripe_freq = 9.0;
uniform float patch_seed = 0.0;
uniform float fur_len = 0.03;

float fm_mask(float a, float b, float v) { return smoothstep(a, b, v); }

// Returns the coat colour at a point.
vec3 fur_color(vec3 cp, float part, vec4 lc) {
	int pr = int(part + 0.5);
	float t = lc.z;
	vec3 col = base_col;
	float belly = 0.0;
	float chest = 0.0;
	float muzzle = 0.0;
	float chin = 0.0;
	float paw = 0.0;
	float mask = 0.0; // colorpoint face mask
	if (pr == 0 || pr == 6) {
		belly = fm_mask(-0.15, -0.6, lc.y);
		chest = fm_mask(0.62, 0.9, t) * fm_mask(0.35, -0.2, lc.y);
	} else if (pr == 1) {
		muzzle = fm_mask(0.55, 0.85, lc.z) * fm_mask(0.12, -0.15, lc.y);
		chin = fm_mask(-0.35, -0.6, lc.y) * fm_mask(0.0, 0.4, lc.z);
		mask = 1.0 - smoothstep(0.55, 1.05, distance(lc.xyz, vec3(0.0, -0.1, 1.0)));
	} else if (pr == 3 || pr == 4) {
		paw = fm_mask(0.76, 0.86, t);
	}
	float n_lo = cn_fbm3(cp * 2.4 + patch_seed);
	float n_mid = cn_noise3(cp * 7.0 + patch_seed * 1.7);
	if (pattern == 1 || pattern == 6 || pattern == 7) {
		float stripe = 0.0;
		if (pr == 0 || pr == 6) {
			float s = t * stripe_freq + 0.35 * sin(lc.y * 2.2) + (n_mid - 0.5) * 0.9;
			stripe = fm_mask(0.62, 0.78, abs(fract(s) * 2.0 - 1.0)) * fm_mask(-0.55, -0.1, lc.y);
			stripe = max(stripe, fm_mask(0.78, 0.9, lc.y) * fm_mask(0.32, 0.12, abs(lc.x)));
			if (pattern == 6) {
				float d = length(vec2(t - 0.4, lc.y - 0.05) * vec2(1.6, 1.0));
				stripe = max(stripe * 0.6, fm_mask(0.55, 0.7, abs(fract(d * 3.0 + n_mid * 0.6) * 2.0 - 1.0)) * fm_mask(-0.45, 0.0, lc.y));
			}
		} else if (pr == 3 || pr == 4) {
			stripe = fm_mask(0.55, 0.75, abs(fract(t * 4.5 + n_mid * 0.4) * 2.0 - 1.0)) * fm_mask(0.75, 0.6, t) * fm_mask(-0.2, 0.4, lc.x);
		} else if (pr == 5) {
			stripe = fm_mask(0.5, 0.7, abs(fract(t * 6.5 + n_mid * 0.3) * 2.0 - 1.0));
			stripe = max(stripe, fm_mask(0.86, 0.94, t));
		} else if (pr == 1) {
			float m = fm_mask(0.3, 0.55, lc.y) * fm_mask(0.0, 0.3, lc.z) * fm_mask(0.55, 0.85, abs(fract(lc.x * 3.2 + 0.5) * 2.0 - 1.0));
			float cheek = fm_mask(0.55, 0.75, abs(lc.x)) * fm_mask(0.75, 0.9, abs(fract(lc.y * 3.5 + 0.2) * 2.0 - 1.0)) * fm_mask(-0.1, 0.3, lc.z);
			stripe = max(m, cheek);
			stripe = max(stripe, fm_mask(0.78, 0.92, lc.y) * fm_mask(0.55, 0.85, abs(fract(lc.x * 2.4) * 2.0 - 1.0)));
		} else if (pr == 2) {
			stripe = lc.w > 0.5 ? 0.0 : 0.3;
		}
		col = mix(base_col, dark_col, stripe);
		col = mix(col, under_col, max(belly, muzzle * 0.8));
		if (pattern == 6) {
			col = mix(col, white_col, max(max(chest, chin), max(muzzle, paw)));
		} else if (pattern == 7) {
			col = mix(col, under_col, max(chest * 0.7, chin));
		}
	} else if (pattern == 2) {
		col = white_col;
		float up = (pr == 0 || pr == 6) ? fm_mask(-0.3, 0.4, lc.y) : (pr == 1 ? fm_mask(-0.2, 0.3, lc.y) : (pr == 5 ? 1.0 : (pr == 2 ? 1.0 : 0.15)));
		float n = n_lo + (up - 0.5) * 0.35;
		float orange = fm_mask(0.5, 0.56, n) * up;
		float black = fm_mask(0.5, 0.56, cn_fbm3(cp * 2.1 + patch_seed + 19.0) + (up - 0.5) * 0.3) * up * (1.0 - orange * 0.7);
		if (pr == 1) {
			orange = fm_mask(0.05, 0.25, lc.x) * fm_mask(-0.1, 0.2, lc.y);
			black = fm_mask(-0.05, -0.25, lc.x) * fm_mask(-0.1, 0.2, lc.y);
		}
		col = mix(col, alt_col, orange);
		col = mix(col, dark_col, black);
		col = mix(col, white_col, max(belly, max(muzzle, max(chin, paw))));
	} else if (pattern == 3) {
		col = base_col;
		float white = 0.0;
		if (pr == 0 || pr == 6) {
			white = max(fm_mask(-0.1, -0.45, lc.y) * fm_mask(0.25, 0.5, t), fm_mask(0.66, 0.84, t) * fm_mask(0.45, 0.05, lc.y));
		} else if (pr == 1) {
			white = max(fm_mask(0.5, 0.72, lc.z) * fm_mask(0.05, -0.2, lc.y), chin);
			white = max(white, fm_mask(0.15, 0.06, abs(lc.x)) * fm_mask(0.6, 0.8, lc.z) * fm_mask(0.45, 0.25, lc.y));
		} else if (pr == 3) {
			white = fm_mask(0.62, 0.72, t);
		} else if (pr == 4) {
			white = fm_mask(0.7, 0.8, t);
		}
		col = mix(col, white_col, white);
	} else if (pattern == 4 || pattern == 5) {
		float pt = 0.0;
		if (pr == 2) {
			pt = 1.0;
		} else if (pr == 1) {
			pt = pattern == 4 ? mask : mask * 0.95;
		} else if (pr == 5) {
			pt = fm_mask(0.05, 0.35, t);
		} else if (pr == 3 || pr == 4) {
			pt = pattern == 4 ? fm_mask(0.0, 0.35, t) : fm_mask(0.0, 0.4, t) * 0.75;
		}
		float shade = (pr == 0 || pr == 6) ? fm_mask(0.0, 0.9, lc.y) * fm_mask(0.9, 0.2, t) * 0.35 : 0.0;
		col = mix(base_col, mix(base_col, dark_col, 0.45), shade);
		col = mix(col, dark_col, pt);
		col = mix(col, under_col, belly * 0.8);
		if (pattern == 5) {
			col = mix(col, white_col, max(max(paw, chin * 0.9), max(chest, belly)));
			if (pr == 1) {
				col = mix(col, white_col, fm_mask(0.66, 0.85, lc.z) * fm_mask(-0.05, -0.25, lc.y));
			}
		}
	} else {
		float shade = (pr == 0 || pr == 6) ? fm_mask(0.2, 1.0, lc.y) * 0.12 : 0.0;
		col = mix(base_col, base_col * 0.85, shade);
		col = mix(col, under_col, max(belly * 0.6, muzzle * 0.5));
	}
	if (pr == 2 && lc.w > 0.5) {
		col = mix(col, vec3(0.86, 0.58, 0.58), fm_mask(0.05, 0.35, t) * fm_mask(1.0, 0.7, t) * 0.85);
	}
	// fine colour variation in the coat
	col *= 0.93 + 0.12 * n_mid;
	return col;
}

// Fur length factor per part (shells): short on the face, ears and paws.
float fur_len_factor(float part, vec4 lc) {
	int pr = int(part + 0.5);
	if (pr == 2) { return 0.0; }
	if (pr == 1) { return mix(1.0, 0.25, smoothstep(0.35, 0.85, lc.z)); }
	if (pr == 3 || pr == 4) { return mix(0.8, 0.2, smoothstep(0.5, 0.95, lc.z)); }
	if (pr == 5) { return 1.15; }
	if (pr == 6) { return 1.35; }
	return 1.0;
}
