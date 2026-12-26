shader_type spatial;
// Cat Tree Car: wound yarn ball. Three families of wraps on crossing great circles; patches decide which family is on top.
#include "res://assets/cat_car/shaders/cat_noise.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.9, 0.45, 0.12);
uniform float wraps = 26.0;

varying vec3 lp;

void vertex() {
	lp = normalize(VERTEX);
}

float fam(vec3 p, vec3 axis) {
	float a = asin(clamp(dot(p, axis), -1.0, 1.0));
	float t = fract(a / 3.1416 * wraps);
	return t;
}

void fragment() {
	vec3 a1 = normalize(vec3(1.0, 0.2, 0.1));
	vec3 a2 = normalize(vec3(-0.3, 1.0, 0.4));
	vec3 a3 = normalize(vec3(0.2, -0.4, 1.0));
	float n1 = cn_noise3(lp * 3.0);
	float n2 = cn_noise3(lp * 3.0 + 7.0);
	float n3 = cn_noise3(lp * 3.0 + 13.0);
	vec3 axis = a1;
	if (n2 > n1 && n2 > n3) { axis = a2; } else if (n3 > n1 && n3 > n2) { axis = a3; }
	float t = fam(lp, axis) * 2.0 - 1.0;
	float h = sqrt(max(1.0 - t * t, 0.0));
	float ply = sin(dot(lp, cross(axis, vec3(0.3, 0.6, 0.7))) * 220.0) * 0.5 + 0.5;
	vec3 col = tint * (0.55 + 0.45 * h) * (0.9 + 0.12 * ply);
	ALBEDO = col;
	ROUGHNESS = 0.95;
	AO = mix(0.5, 1.0, h);
	RIM = 0.4;
	RIM_TINT = 0.7;
}
