shader_type canvas_item;
// Fog-of-war map: floor / wall images painted from the car's collision, shown only where the explored mask is set.
// Unexplored = pure black.

uniform sampler2D floor_tex : filter_linear, repeat_disable;
uniform sampler2D solid_tex : filter_linear, repeat_disable;
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform vec2 region_pos = vec2(0.0);
uniform vec2 region_size = vec2(1.0);
uniform vec2 meters_per_uv = vec2(40.0, 40.0);
uniform vec2 texel = vec2(0.001953125);
uniform int style = 0;              // 0 clean, 1 detailed, 2 textured deck plating
uniform bool fallback_blobs = false; // no floor found: show the explored area itself as white blobs
uniform bool side_view = false;      // explored empty air is shown dim grey
uniform vec3 floor_color = vec3(1.0);
uniform vec3 detailed_floor_color = vec3(0.80, 0.82, 0.86);
uniform vec3 wall_color = vec3(0.30, 0.31, 0.36);
uniform vec3 air_color = vec3(0.07, 0.07, 0.09);

float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

// Steel deck plating: 1.5 m panels with seams and rivets, per-panel tone, diamond tread, scratches and grime.
vec3 deck_texture(vec2 m, float rim) {
	vec2 pm = m / 1.5;
	vec2 cell = floor(pm);
	vec2 f = fract(pm);
	float tone = h21(cell);
	vec3 base = mix(vec3(0.70, 0.73, 0.78), vec3(0.93, 0.95, 0.98), tone);
	// seams (dark line + light bevel next to it)
	vec2 e = min(f, 1.0 - f);
	float seam = 1.0 - smoothstep(0.0, 0.028, min(e.x, e.y));
	float bevel = smoothstep(0.028, 0.06, min(e.x, e.y)) * (1.0 - smoothstep(0.06, 0.10, min(e.x, e.y)));
	// rivets at panel corners
	float rv = 1.0 - smoothstep(0.012, 0.03, length(e - vec2(0.09)));
	// diamond tread on every other panel
	vec2 d = fract(vec2(f.x + f.y, f.x - f.y) * 7.0) - 0.5;
	float tread = (1.0 - smoothstep(0.10, 0.22, abs(d.x) + abs(d.y) * 0.6)) * step(0.5, h21(cell + 7.3));
	// scratches + grime
	float sc = smoothstep(0.82, 1.0, vnoise(vec2(m.x * 9.0 + m.y * 1.5, m.y * 55.0)));
	float grime = vnoise(m * 1.7) * 0.55 + vnoise(m * 6.0) * 0.30 + vnoise(m * 24.0) * 0.15;
	vec3 c = base;
	c *= 1.0 - 0.20 * tread;
	c += 0.05 * bevel;
	c *= 1.0 - 0.45 * seam;
	c *= 1.0 - 0.28 * rv;
	c *= 1.0 - 0.07 * sc;
	c *= 0.80 + 0.28 * grime;
	c *= 1.0 - 0.30 * rim;
	return c;
}

void fragment() {
	vec2 uv = region_pos + UV * region_size;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		float ex = smoothstep(0.30, 0.62, texture(mask_tex, uv).a);
		float fl = smoothstep(0.35, 0.65, texture(floor_tex, uv).r);
		float so = smoothstep(0.35, 0.65, texture(solid_tex, uv).r);
		if (fallback_blobs) {
			fl = 1.0;
			so = 0.0;
		}
		// soft rim just inside the floor edge reads as a thin wall line
		float nb = 0.0;
		nb += texture(floor_tex, uv + vec2(texel.x * 2.0, 0.0)).r;
		nb += texture(floor_tex, uv - vec2(texel.x * 2.0, 0.0)).r;
		nb += texture(floor_tex, uv + vec2(0.0, texel.y * 2.0)).r;
		nb += texture(floor_tex, uv - vec2(0.0, texel.y * 2.0)).r;
		float rim = clamp(fl * (1.0 - nb * 0.25) * 1.6, 0.0, 1.0);
		vec3 fc = floor_color;
		if (style == 1) {
			vec2 m = uv * meters_per_uv;
			vec2 g = abs(fract(m / 2.0 - 0.5) - 0.5) * 2.0;
			float grid = 1.0 - smoothstep(0.0, 0.05, min(g.x, g.y) * 0.5);
			fc = detailed_floor_color * (1.0 - 0.07 * grid);
			fc *= 1.0 - 0.18 * rim;
		} else {
			fc *= 1.0 - 0.10 * rim;
		}
		if (style == 2) {
			fc = deck_texture(uv * meters_per_uv, rim);
			fc *= mix(0.72, 1.0, smoothstep(0.55, 1.0, texture(mask_tex, uv).a)); // fog fades the explored edge
		}
		vec3 col = vec3(0.0);
		if (side_view) {
			col = mix(col, air_color, ex);
		}
		col = mix(col, fc, fl * ex);
		col = mix(col, wall_color, so * ex);
		COLOR = vec4(col, 1.0);
	}
}
