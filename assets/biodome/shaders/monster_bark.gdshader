shader_type spatial;
// The Forest Monster's hide: the Mixamo Mutant's body re-skinned as living bark. The original skin's light and dark keeps the muscle
// forms; its crystal mask turns into glowing green sap-knots. Moss gathers on shoulders and other upward surfaces. flash = hit flash.
uniform sampler2D skin_tex : source_color, filter_linear_mipmap;
uniform sampler2D knot_mask : filter_linear_mipmap;
uniform sampler2D bark_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bark_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D turf_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 glow_col : source_color = vec3(0.3, 1.0, 0.35);
uniform float glow = 1.0;
uniform float flash = 0.0;
uniform float moss = 1.0;
varying vec3 wn;
void vertex() {
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}
void fragment() {
	float lum = dot(texture(skin_tex, UV).rgb, vec3(0.333));
	vec2 buv = UV * vec2(7.0, 11.0);
	vec3 bark = texture(bark_a, buv).rgb * vec3(0.92, 0.80, 0.66);
	bark *= mix(0.45, 1.3, smoothstep(0.05, 0.6, lum));
	vec2 bn = texture(bark_n, buv).xy * 2.0 - 1.0;
	float n = texture(noise_tex, UV * 3.0).b;
	float mm = smoothstep(0.35, 0.8, normalize(wn).y + (n - 0.5) * 0.9) * moss;
	vec3 col = mix(bark, texture(turf_a, UV * 6.0).rgb * vec3(0.7, 0.95, 0.5), mm * 0.9);
	float knot = smoothstep(0.35, 0.7, texture(knot_mask, UV).r);
	col = mix(col, vec3(0.05, 0.12, 0.04), knot * 0.6);
	ALBEDO = col;
	ROUGHNESS = mix(0.85, 0.95, mm);
	NORMAL_MAP = vec3(bn * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.6 * (1.0 - mm);
	float pulse = 0.8 + 0.2 * sin(TIME * 2.4);
	EMISSION = glow_col * knot * glow * 2.2 * pulse + vec3(1.0, 0.95, 0.8) * flash * 1.6;
	RIM = 0.25;
	RIM_TINT = 0.5;
}
