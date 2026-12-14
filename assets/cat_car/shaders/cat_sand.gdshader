shader_type spatial;
// Cat Tree Car: clumping cat litter. Fine granules over soft raked dunes (the mesh carries the dunes), damp clumps darker.
#include "res://assets/cat_car/shaders/cat_noise.gdshaderinc"

uniform sampler2D sand_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.93, 0.88, 0.78);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	vec3 s = texture(sand_tex, p * 0.45).rgb;
	float gl = dot(s, vec3(0.333));
	// granules: cells with a bright domed grain each
	vec2 g = p * 55.0;
	vec2 c = floor(g);
	vec2 o = cn_hash22(c);
	float d = length(fract(g) - (0.25 + 0.5 * o));
	float grain = 1.0 - smoothstep(0.1, 0.42, d);
	float tone = cn_hash21(c + 4.1);
	vec3 col = tint * mix(0.82, 1.05, gl * 1.4);
	col *= mix(0.85, 1.08, grain * tone);
	col = mix(col, col * vec3(0.82, 0.78, 0.7), smoothstep(0.62, 0.8, cn_noise2(p * 1.7)) * 0.6);
	ALBEDO = col;
	NORMAL_MAP = mix(texture(sand_nrm, p * 0.45).rgb, vec3(0.5 + (fract(g) - 0.5) * grain * 0.6, 1.0), 0.5);
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = 0.92 - grain * tone * 0.25;
	SPECULAR = 0.35;
}
