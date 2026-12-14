shader_type spatial;
// Twisted One tendrils: wet black fibre wound along each vine (UV.x runs along it, metres from the root). The free end sways.
// `flash` whitens it for the hit flash, `glow` warms the fibres during an attack wind-up.
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/backrooms/shaders/br_noise.gdshaderinc"

uniform float sway = 0.035;
uniform float flash = 0.0;
uniform float glow = 0.0;
uniform float phase = 0.0;

void vertex() {
	float k = UV.x;
	VERTEX += vec3(sin(TIME * 2.3 + k * 3.0 + phase), sin(TIME * 1.7 + k * 2.1 + phase * 1.3) * 0.6, cos(TIME * 2.0 + k * 2.6 + phase)) * sway * k * k;
}

void fragment() {
	float fib = br_vn(vec2(UV.x * 18.0, UV.y * 5.0 + UV.x * 2.0));
	float knot = smoothstep(0.7, 0.9, br_vn(vec2(UV.x * 4.0, UV.y * 0.7 + 3.0)));
	vec3 c = vec3(0.028, 0.022, 0.026) * (0.6 + 0.8 * fib) + vec3(0.05, 0.035, 0.03) * knot;
	ALBEDO = mix(c, vec3(1.0), flash);
	EMISSION = vec3(0.5, 0.12, 0.08) * glow * fib + vec3(flash * 2.0);
	ROUGHNESS = mix(0.32, 0.7, fib);
	SPECULAR = 0.6;
	NORMAL_MAP = normalize(vec3((fib - 0.5) * 1.2, (knot - 0.5) * 0.8, 1.0)) * 0.5 + 0.5;
}
