shader_type spatial;
// Backrooms Car wallpaper: the chevron-stripe paper of backrooms_wall.png, recoloured to the old mono-yellow (the file itself is
// green), projected in world metres so it runs on across panels. Yellowed in big soft patches, grimy near the carpet, water
// streaks from the top edge, blotchy damp stains with dark tide lines, and torn patches where the paper has peeled off the board.
// Maze partitions are MultiMesh instances: INSTANCE_CUSTOM.r = 1 marks a panel with no collision, g = its random seed,
// b = how weathered it is. ghost_hint > 0 lets those panels "slip" for a split second now and then (a faint misprint of the
// pattern), so the space can be read but nothing is labelled.
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/backrooms/shaders/br_noise.gdshaderinc"

uniform sampler2D pattern : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float pattern_size = 3.0;
uniform vec3 paper : source_color = vec3(0.85, 0.77, 0.49);
uniform vec3 ink : source_color = vec3(0.69, 0.59, 0.33);
uniform vec3 pinstripe : source_color = vec3(0.9, 0.84, 0.6);
uniform vec3 board : source_color = vec3(0.62, 0.58, 0.48);
uniform float stains : hint_range(0.0, 1.0) = 0.7;
uniform float peel : hint_range(0.0, 1.0) = 0.5;
uniform float floor_grime : hint_range(0.0, 1.0) = 0.75;
// World height (car scale applied) of the wall's top edge, where water streaks start.
uniform float top_y = 2.6;
uniform float world_scale = 1.0;
uniform bool partition = false;
uniform float ghost_hint : hint_range(0.0, 1.0) = 0.3;

varying vec3 wp;
varying vec3 wn;
varying vec4 ic;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	ic = partition ? INSTANCE_CUSTOM : vec4(0.0, 0.5, 0.5, 0.0);
}

void fragment() {
	vec3 p = wp / world_scale;
	vec3 a = abs(normalize(wn));
	vec2 uv = a.y > 0.6 ? p.xz : (a.x > a.z ? vec2(p.z, p.y) : vec2(p.x, p.y));
	float seed = ic.g * 37.0;
	float slip = 0.0;
	if (ic.r > 0.5 && ghost_hint > 0.0) {
		float period = mix(11.0, 4.5, ghost_hint) + ic.g * 4.0;
		float ph = mod(TIME + ic.g * 17.0, period);
		float on = 1.0 - step(0.06 + 0.1 * ghost_hint, ph);
		float band = step(0.45, fract(uv.y * 2.7 + floor(TIME * 24.0) * 0.37));
		slip = on * band;
	}
	vec2 puv = uv / pattern_size;
	puv.x += slip * 0.017;
	vec3 tx = texture(pattern, puv).rgb;
	// The texture is sampled linear: plain paper sits near 0.23, the chevrons near 0.17, the pin stripes near 0.29.
	float l = dot(tx, vec3(0.3, 0.59, 0.11));
	float inkm = 1.0 - smoothstep(0.188, 0.212, l);
	float pin = smoothstep(0.262, 0.285, l);
	vec3 col = mix(mix(paper, pinstripe, pin * 0.7), ink, inkm);
	col *= 1.0 - slip * 0.06;
	float wear = mix(0.55, 1.0, ic.b);
	float big = br_fbm(uv * 0.33 + seed);
	col *= 0.84 + 0.26 * big;
	float gt = texture(grime, uv * 0.23).r;
	float gy = 1.0 - smoothstep(0.0, 0.85, p.y);
	col *= 1.0 - floor_grime * gy * (0.3 + 0.4 * gt);
	float st = br_vn(vec2(uv.x * 5.0 + seed, uv.y * 0.32));
	float fromtop = smoothstep(top_y / world_scale - 2.0, top_y / world_scale, p.y);
	float streak = smoothstep(0.62, 0.86, st) * fromtop * stains * wear;
	col = mix(col, col * vec3(0.7, 0.58, 0.36), streak * 0.75);
	float b = br_fbm(uv * 0.5 + vec2(seed, 3.1));
	float blot = smoothstep(0.57, 0.65, b) * stains * wear;
	float tide = smoothstep(0.555, 0.57, b) * (1.0 - smoothstep(0.57, 0.59, b)) * stains * wear;
	col = mix(col, col * vec3(0.72, 0.6, 0.4), blot * 0.7);
	col *= 1.0 - tide * 0.4;
	float pf = br_fbm(uv * 1.05 + vec2(7.3 + seed, 1.7));
	float pe = peel * wear * 0.06;
	float hole = smoothstep(0.79 - pe, 0.8 - pe, pf);
	float rim = smoothstep(0.765 - pe, 0.79 - pe, pf) * (1.0 - hole);
	col = mix(col, board * (0.82 + 0.2 * gt), hole);
	col *= 1.0 - rim * 0.4;
	ALBEDO = col * COLOR.rgb;
	ROUGHNESS = mix(0.86, 0.62, blot);
	SPECULAR = 0.32;
}
