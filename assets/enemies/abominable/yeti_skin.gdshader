shader_type spatial;
// Bare skin of the Abominable Snowman (face, hands, feet, and what shows between the hairs).
uniform sampler2D skin_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D crystal_mask : filter_linear_mipmap;
instance uniform float flash = 0.0;
instance uniform float frost = 0.0;
instance uniform float melt = 0.0;
varying vec3 rest;
void vertex() { rest = CUSTOM0.xyz; }
float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
void fragment() {
	if (melt > 0.0 && hash(floor(rest * 60.0)) < melt) { discard; }
	float l = dot(texture(skin_tex, UV).rgb, vec3(0.35, 0.45, 0.1));
	vec3 col = mix(vec3(0.07, 0.11, 0.17), vec3(0.42, 0.53, 0.66), smoothstep(0.02, 0.55, l));
	// Under the fur the skin is pale, so gaps read as deep fur rather than holes.
	col = mix(col, vec3(0.42, 0.5, 0.6), clamp(COLOR.r * 1.6, 0.0, 1.0));
	ALBEDO = mix(col, vec3(1.0), flash);
	ROUGHNESS = 0.6;
	SPECULAR = 0.4;
	float eye = texture(crystal_mask, UV).g * (1.0 - clamp(COLOR.r * 4.0, 0.0, 1.0));
	EMISSION = vec3(0.25, 0.85, 1.0) * eye * (1.0 + 1.5 * frost) + vec3(flash * 0.6);
}
