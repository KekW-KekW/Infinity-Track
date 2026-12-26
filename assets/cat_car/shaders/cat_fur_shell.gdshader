shader_type spatial;
render_mode cull_back, depth_draw_opaque;
// Cat Tree Car: one fur shell (next_pass of the coat). The mesh is pushed out along its normal by layer * fur_len and cut to
// strands with a 3D cell hash on the rest position, so strands stay glued to the coat while the cat moves.
#include "res://assets/cat_car/shaders/cat_fur.gdshaderinc"

uniform float layer = 0.2;
uniform float density = 150.0;
uniform float flash = 0.0;

varying vec3 v_cp;
varying vec4 v_lc;
varying float v_part;
varying float v_len;

void vertex() {
	v_cp = CUSTOM0.xyz;
	v_part = CUSTOM0.w;
	v_lc = CUSTOM1;
	v_len = fur_len_factor(v_part, v_lc);
	float l = fur_len * v_len * layer;
	VERTEX += NORMAL * l;
	VERTEX.y -= fur_len * v_len * layer * layer * 0.35;
}

void fragment() {
	if (v_len < 0.05) {
		discard;
	}
	vec3 g = v_cp * density;
	vec3 c = floor(g);
	vec3 j = vec3(cn_hash31(c), cn_hash31(c + 3.1), cn_hash31(c + 7.7));
	float d = length(fract(g) - (0.25 + 0.5 * j));
	float strand_len = cn_hash31(c + 11.3);
	float rad = 0.55 * (1.0 - layer * 0.8);
	if (d > rad || strand_len < layer * 0.9) {
		discard;
	}
	vec3 col = fur_color(v_cp, v_part, v_lc);
	col *= mix(0.62, 1.08, layer) * (0.9 + 0.2 * strand_len);
	ALBEDO = col;
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
	RIM = 0.7;
	RIM_TINT = 0.6;
	BACKLIGHT = col * 0.15;
	EMISSION = vec3(1.0, 0.95, 0.85) * flash * 2.0;
}
