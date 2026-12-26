shader_type spatial;
// Backrooms Car fluorescent troffer diffuser: four tube bands behind a prismatic lens, dusty edges. Object space x along the
// panel's width, z along it (size in `panel`); the tubes run along z. energy 0 = a dead panel (grey lens). Faulty panels get their energy driven from the car
// script, in step with their light.
render_mode unshaded, cull_disabled;
#include "res://assets/backrooms/shaders/br_noise.gdshaderinc"

uniform vec2 panel = vec2(1.2, 0.6);
uniform vec3 glow : source_color = vec3(1.0, 0.97, 0.82);
uniform float energy = 2.4;
uniform float tubes = 4.0;

varying vec3 lp;
varying vec4 ic;

void vertex() {
	lp = VERTEX;
	ic = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 u = lp.xz / panel + 0.5;
	float band = sin(u.x * tubes * PI);
	band = 0.55 + 0.45 * pow(abs(band), 2.0);
	float prism = 0.94 + 0.06 * step(0.5, fract(u.x * 60.0)) * step(0.5, fract(u.y * 30.0));
	float edge = smoothstep(0.0, 0.08, min(min(u.x, 1.0 - u.x), min(u.y, 1.0 - u.y)));
	float dust = 0.85 + 0.15 * br_vn(u * vec2(9.0, 5.0) + ic.g * 13.0);
	float e = energy * (1.0 - ic.r);
	vec3 lit = glow * e * band * prism * (0.55 + 0.45 * edge) * dust;
	vec3 dead = vec3(0.34, 0.33, 0.3) * (0.7 + 0.3 * band) * dust;
	ALBEDO = e > 0.01 ? lit : dead;
}
