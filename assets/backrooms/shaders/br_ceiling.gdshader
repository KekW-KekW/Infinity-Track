shader_type spatial;
// Backrooms Car drop ceiling: fissured acoustic tiles in a T-bar grid (world metres). Every tile has its own tone; some carry a
// brown water ring, a few have sagged dark with damp, and a rare one is missing altogether, showing the black void above.
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/backrooms/shaders/br_noise.gdshaderinc"

uniform float tile = 0.62;
uniform vec3 tile_col : source_color = vec3(0.78, 0.75, 0.64);
uniform vec3 bar_col : source_color = vec3(0.66, 0.64, 0.58);
uniform float missing : hint_range(0.0, 0.2) = 0.03;
uniform float stained : hint_range(0.0, 1.0) = 0.22;
uniform float world_scale = 1.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wp.xz / world_scale / tile;
	vec2 c = floor(uv);
	vec2 f = fract(uv);
	float d = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)) * tile;
	float bar = 1.0 - smoothstep(0.011, 0.016, d);
	float shade = 1.0 - (1.0 - smoothstep(0.016, 0.05, d)) * 0.25;
	float r = br_h21(c);
	vec3 col = tile_col * (0.9 + 0.14 * r);
	float spk = br_vn(uv * 38.0);
	float fis = smoothstep(0.72, 0.8, br_vn(uv * 17.0 + 3.0));
	col *= 0.93 + 0.1 * spk;
	col *= 1.0 - fis * 0.18;
	if (br_h21(c + 5.0) < stained) {
		vec2 ctr = vec2(br_h21(c + 1.3), br_h21(c + 2.7)) * 0.6 + 0.2;
		float rr = length(f - ctr) + (br_vn(uv * 6.0) - 0.5) * 0.12;
		float rad = 0.18 + 0.28 * br_h21(c + 9.1);
		float inside = 1.0 - smoothstep(rad - 0.03, rad, rr);
		float ring = smoothstep(rad - 0.04, rad - 0.01, rr) * (1.0 - smoothstep(rad - 0.01, rad + 0.01, rr));
		col = mix(col, col * vec3(0.86, 0.76, 0.56), inside * 0.6);
		col = mix(col, vec3(0.42, 0.31, 0.16), ring * 0.65);
	}
	if (br_h21(c + 11.0) < 0.07) {
		col *= 0.74;
	}
	bool gone = br_h21(c + 23.0) < missing;
	col = mix(col, bar_col, bar);
	col *= shade;
	if (gone && bar < 0.5) {
		col = vec3(0.015, 0.014, 0.012);
	}
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.45, bar);
	METALLIC = bar * 0.4;
}
