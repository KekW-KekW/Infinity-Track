shader_type spatial;
// Cat Tree Car: sisal. mode 0 = rope wound round a post (UV.y = metres along the post, UV.x = metres round it, COLOR.r = post
// radius) with rounded strands, grooves and stray fibres. mode 1 = woven sisal mat (UV in metres) for ramps and scratch boards.
#include "res://assets/cat_car/shaders/cat_noise.gdshaderinc"

uniform int mode = 0;
uniform vec3 tint : source_color = vec3(0.80, 0.68, 0.47);
uniform vec3 tint_dark : source_color = vec3(0.55, 0.43, 0.27);
uniform float pitch = 0.055;
uniform float weave = 0.045;

void fragment() {
	vec3 col;
	float h;
	vec2 slope;
	if (mode == 0) {
		float circ = 6.2832 * max(COLOR.r, 0.02);
		float t = UV.y / pitch + UV.x / circ;
		float row = floor(t);
		float f = fract(t) * 2.0 - 1.0;
		h = sqrt(max(1.0 - f * f, 0.0));
		// strand twist: diagonal plies inside each wrap
		float ply = sin((UV.x / pitch * 2.4 + fract(t) * 3.1416) * 2.0) * 0.5 + 0.5;
		float fib = cn_noise2(vec2(UV.x * 70.0, t * 6.0));
		float rowtone = cn_hash21(vec2(row, 1.3));
		col = mix(tint_dark, tint, h * 0.75 + 0.25 * ply);
		col *= 0.86 + 0.2 * fib + 0.1 * (rowtone - 0.5);
		slope = vec2(0.0, -f * 0.9 / max(h, 0.25));
		h = h * (0.8 + 0.2 * ply);
	} else {
		vec2 p = UV / weave;
		vec2 c = floor(p);
		vec2 q = fract(p) * 2.0 - 1.0;
		bool warp = mod(c.x + c.y, 2.0) < 1.0;
		float a = warp ? q.y : q.x;
		h = sqrt(max(1.0 - a * a, 0.0));
		float fib = cn_noise2((warp ? vec2(UV.x * 90.0, UV.y * 12.0) : vec2(UV.x * 12.0, UV.y * 90.0)));
		col = mix(tint_dark, tint, h * 0.7 + 0.3 * fib);
		col *= 0.9 + 0.15 * cn_hash21(c);
		slope = warp ? vec2(0.0, -a) : vec2(-a, 0.0);
		slope *= 0.8 / max(h, 0.3);
	}
	ALBEDO = col;
	NORMAL_MAP = normalize(vec3(slope * 0.5, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = 0.95;
	SPECULAR = 0.3;
	AO = mix(0.55, 1.0, h);
	AO_LIGHT_AFFECT = 0.4;
	RIM = 0.25;
	RIM_TINT = 0.6;
}
