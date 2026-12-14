shader_type spatial;
// Yellow / black hazard chevrons on the entry bulkhead, scuffed through to bare steel. Object space (x across, y up).
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/backrooms/shaders/br_noise.gdshaderinc"

uniform float stripe = 0.32;
uniform float lean = 1.0;

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float s = fract((lp.x * lean + lp.y) / stripe);
	vec3 yel = vec3(0.86, 0.62, 0.06);
	vec3 blk = vec3(0.04, 0.035, 0.03);
	vec3 c = s < 0.5 ? yel : blk;
	float n = br_fbm(lp.xy * 6.0);
	float scuff = smoothstep(0.66, 0.74, n);
	c = mix(c, vec3(0.42, 0.42, 0.4), scuff);
	c *= 0.8 + 0.25 * br_fbm(lp.xy * 1.7 + 4.0);
	ALBEDO = c;
	METALLIC = scuff * 0.7;
	ROUGHNESS = mix(0.6, 0.4, scuff);
}
