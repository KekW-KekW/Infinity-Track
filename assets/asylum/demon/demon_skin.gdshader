shader_type spatial;
// Undead Demon hide (asylum_demon_boss.gd): the Brute's skin map turned to ash-grey, cracked like old stone, with ember light
// in the deep cracks. glow = attack telegraph (cracks blaze), flash = blade hit, char = death (goes black from the cracks out).
uniform sampler2D skin_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D crack_tex : filter_linear_mipmap, repeat_enable; // cellular F2-F1: dark along the cell edges
uniform vec3 hide = vec3(0.4, 0.39, 0.4);
uniform vec3 hide_dark = vec3(0.11, 0.105, 0.11);
uniform vec3 ember = vec3(2.4, 0.62, 0.16);
uniform float crack_scale = 3.2;
instance uniform float flash = 0.0;
instance uniform float glow = 0.0;
instance uniform float charred = 0.0;
void fragment() {
	vec3 s = texture(skin_tex, UV).rgb;
	float l = dot(s, vec3(0.3, 0.59, 0.11));
	float c = texture(crack_tex, UV * crack_scale).r;
	float c2 = texture(crack_tex, UV * crack_scale * 2.7 + vec2(0.37, 0.11)).r;
	float crack = 1.0 - smoothstep(0.026, 0.07, c);
	float fine = 1.0 - smoothstep(0.02, 0.06, c2);
	vec3 base = mix(hide_dark, hide, smoothstep(0.12, 0.7, l));
	base *= 1.0 - 0.45 * fine;
	base = mix(base, vec3(0.04, 0.03, 0.03), crack * 0.85);
	base = mix(base, vec3(0.03), charred);
	ALBEDO = base;
	ROUGHNESS = mix(0.86, 0.6, smoothstep(0.3, 0.85, l));
	SPECULAR = 0.3;
	float pulse = 0.7 + 0.3 * sin(TIME * 2.1 + UV.y * 11.0);
	EMISSION = ember * crack * (0.14 * pulse + 1.3 * glow) * (1.0 + charred * 2.0) + vec3(1.0, 0.86, 0.72) * flash * 1.6;
}
