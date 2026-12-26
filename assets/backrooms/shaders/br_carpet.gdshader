shader_type spatial;
// Backrooms Car carpet: the woven loop pile of backrooms_floor.png in world metres, pushed toward a tired mustard, with traffic
// wear, damp patches (darker, with a faint wet sheen) and grime. The weave's own brightness becomes a small bump.
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/backrooms/shaders/br_noise.gdshaderinc"

uniform sampler2D weave : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float weave_size = 0.75;
uniform vec3 tint : source_color = vec3(0.7, 0.65, 0.45);
uniform vec3 damp : source_color = vec3(0.42, 0.33, 0.17);
uniform float damp_amount : hint_range(0.0, 1.0) = 0.6;
uniform float world_scale = 1.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wp.xz / world_scale;
	vec2 tuv = uv / weave_size;
	vec3 tx = texture(weave, tuv).rgb;
	float l = dot(tx, vec3(0.3, 0.59, 0.11));
	vec3 col = mix(vec3(l), tx, 0.25) * tint * 1.5;
	float big = br_fbm(uv * 0.21);
	col *= 0.8 + 0.3 * big;
	float g = texture(grime, uv * 0.11).r;
	col *= 0.88 + 0.16 * g;
	float d = br_fbm(uv * 0.16 + vec2(4.0, 1.0));
	float wet = smoothstep(0.6, 0.66, d) * damp_amount;
	float edge = smoothstep(0.58, 0.6, d) * (1.0 - smoothstep(0.6, 0.63, d)) * damp_amount;
	col = mix(col, damp * (0.7 + 0.6 * l), wet * 0.75);
	col *= 1.0 - edge * 0.3;
	float wear = smoothstep(0.55, 0.8, br_fbm(uv * 0.4 + vec2(11.0, 2.0)));
	col = mix(col, col * 1.12 + vec3(0.02), wear * 0.35);
	ALBEDO = col;
	ROUGHNESS = mix(0.96, 0.55, wet);
	SPECULAR = mix(0.2, 0.45, wet);
	vec2 e = vec2(1.0 / 350.0, 0.0);
	float hx = dot(texture(weave, tuv + e.xy).rgb, vec3(0.333)) - l;
	float hy = dot(texture(weave, tuv + e.yx).rgb, vec3(0.333)) - l;
	NORMAL_MAP = normalize(vec3(-hx * 3.0, -hy * 3.0, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.6 * (1.0 - wet * 0.6);
}
