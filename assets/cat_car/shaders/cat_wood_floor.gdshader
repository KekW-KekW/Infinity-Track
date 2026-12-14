shader_type spatial;
// Cat Tree Car: warm varnished wood-plank floor. Planks run along world X (toward the window wall), staggered per row, each with
// its own tone and grain offset from the timber texture, bevelled seams and a clear-coat sheen.
#include "res://assets/cat_car/shaders/cat_noise.gdshaderinc"

uniform sampler2D grain_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tone_a : source_color = vec3(0.56, 0.33, 0.17);
uniform vec3 tone_b : source_color = vec3(0.42, 0.24, 0.12);
uniform vec3 tone_c : source_color = vec3(0.66, 0.42, 0.24);
uniform float plank_width = 0.46;
uniform float plank_length = 4.6;
uniform float seam_width = 0.012;
uniform float grain_mix = 0.75;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float u = wpos.x;
	float v = wpos.z;
	float row = floor(v / plank_width);
	float off = cn_hash21(vec2(row, 3.7)) * plank_length;
	float len = plank_length * mix(0.7, 1.3, cn_hash21(vec2(row, 9.1)));
	float pu = u + off;
	float idx = floor(pu / len);
	vec2 id = vec2(row, idx);
	float h1 = cn_hash21(id);
	float h2 = cn_hash21(id + 31.7);
	float h3 = cn_hash21(id + 71.3);
	float lu = fract(pu / len) * len;          // metres along this plank
	float lv = v - row * plank_width;          // metres across
	vec2 guv = vec2(lu * 0.32 + h1 * 13.0, lv / plank_width * 0.22 + h2 * 7.0);
	vec3 g = texture(grain_tex, guv).rgb;
	float gl = dot(g, vec3(0.333));
	vec3 tone = mix(mix(tone_a, tone_b, h2), tone_c, h3 * h3);
	vec3 col = tone * mix(1.0, gl * 2.1, grain_mix);
	// slow colour drift along the plank and fine pores
	col *= 0.9 + 0.2 * cn_noise2(vec2(lu * 0.6, lv * 3.0 + h1 * 40.0));
	col *= 0.94 + 0.06 * cn_noise2(vec2(u * 90.0, v * 22.0));
	// seams: across rows and at butt joints
	float ev = min(lv, plank_width - lv);
	float eu = min(lu, len - lu);
	float e = min(ev, eu);
	float seam = 1.0 - smoothstep(seam_width * 0.4, seam_width, e);
	col = mix(col, col * 0.28, seam);
	// bevel normal near the seams
	vec3 n = texture(grain_nrm, guv).rgb;
	float bev = 1.0 - smoothstep(0.0, seam_width * 2.5, e);
	vec2 bdir = vec2(0.0);
	if (ev < eu) { bdir.y = lv < plank_width * 0.5 ? -1.0 : 1.0; } else { bdir.x = lu < len * 0.5 ? -1.0 : 1.0; }
	n.xy = mix(n.xy, vec2(0.5) + bdir * 0.35, bev * 0.8);
	ALBEDO = col;
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 0.6;
	float wear = cn_noise2(vec2(u, v) * 0.35);
	ROUGHNESS = mix(0.42, 0.66, wear) + seam * 0.4 + (1.0 - gl) * 0.12;
	SPECULAR = 0.35;
	CLEARCOAT = 0.18;
	CLEARCOAT_ROUGHNESS = 0.35 + wear * 0.25;
}
