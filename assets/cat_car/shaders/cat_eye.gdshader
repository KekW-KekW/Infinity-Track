shader_type spatial;
// Cat Tree Car: cat eye. Iris with radial fibres and a dark limbal ring, a vertical slit pupil (`pupil` 0.05 slit .. 1 round),
// glossy cornea. The mesh's local +Z looks out of the face.
#include "res://assets/cat_car/shaders/cat_noise.gdshaderinc"

uniform vec3 iris : source_color = vec3(0.8, 0.7, 0.2);
uniform vec3 iris_inner : source_color = vec3(0.55, 0.6, 0.15);
uniform float pupil = 0.25;
uniform float glow = 0.0;

varying vec3 lp;

void vertex() {
	lp = normalize(VERTEX);
}

void fragment() {
	vec2 p = lp.xy / max(lp.z, 0.05);
	float r = length(p);
	if (lp.z < 0.0) {
		ALBEDO = vec3(0.02);
	} else {
		float ang = atan(p.y, p.x);
		float fib = cn_noise2(vec2(ang * 8.0, r * 3.0)) * 0.5 + cn_noise2(vec2(ang * 23.0, r * 9.0)) * 0.5;
		vec3 col = mix(iris_inner, iris, smoothstep(0.1, 0.8, r)) * (0.75 + 0.45 * fib);
		col = mix(col, col * 0.25, smoothstep(0.75, 0.98, r));
		float pw = mix(0.06, 0.55, pupil);
		float slit = abs(p.x) / max(pw * sqrt(max(1.0 - p.y * p.y / 0.81, 0.0)), 0.001);
		col = mix(vec3(0.01), col, smoothstep(0.85, 1.15, slit));
		ALBEDO = col;
		EMISSION = col * glow;
	}
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.02;
}
