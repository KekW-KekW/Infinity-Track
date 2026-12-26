shader_type spatial;
// Cat Tree Car: plush cat-tree carpet / faux fur. Procedural triplanar pile (clumps + fibres), soft sheen and rim fuzz so the
// edges of decks and condos read as fabric, not plastic.
#include "res://assets/cat_car/shaders/cat_noise.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.80, 0.70, 0.55);
uniform vec3 tint_dark : source_color = vec3(0.62, 0.52, 0.39);
uniform float pile_scale = 38.0;
uniform float clump_scale = 7.0;
uniform float fuzz = 0.55;
uniform float wear = 0.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float pile(vec2 p) {
	float clump = cn_noise2(p * clump_scale);
	float fib = cn_noise2(p * pile_scale);
	float fib2 = cn_noise2(p * pile_scale * 2.3 + 11.0);
	return clump * 0.45 + fib * 0.35 + fib2 * 0.2;
}

void fragment() {
	vec3 w = cn_tri_w(wnrm);
	float h = pile(wpos.zy) * w.x + pile(wpos.xz) * w.y + pile(wpos.xy) * w.z;
	float patch = cn_noise3(wpos * 0.9);
	vec3 col = mix(tint_dark, tint, smoothstep(0.2, 0.85, h));
	col *= 0.92 + 0.16 * patch;
	col = mix(col, col * vec3(0.86, 0.82, 0.78), wear * smoothstep(0.55, 0.8, cn_noise3(wpos * 2.2)));
	// derivative bump from the pile height
	vec3 dpdx = dFdx(wpos);
	vec3 dpdy = dFdy(wpos);
	float dhx = dFdx(h);
	float dhy = dFdy(h);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad * 0.35);
	ALBEDO = col;
	ROUGHNESS = 0.97;
	SPECULAR = 0.25;
	RIM = fuzz * 0.5;
	RIM_TINT = 0.65;
	BACKLIGHT = col * 0.05;
	AO = mix(0.75, 1.0, smoothstep(0.15, 0.7, h));
	AO_LIGHT_AFFECT = 0.35;
}
