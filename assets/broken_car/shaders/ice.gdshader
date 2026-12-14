shader_type spatial;
// Icicles and frozen crystals: deep blue core, milky streaks along the length, white rim.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float glow = 0.0;
uniform vec3 core : source_color = vec3(0.50, 0.65, 0.75);
uniform vec3 edge : source_color = vec3(0.92, 0.97, 1.0);
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float f = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.7);
	float s = texture(grime, vec2(lp.x + lp.z, lp.y * 0.18) * 1.9).r;
	float m = clamp(f * 0.9 + smoothstep(0.5, 0.72, s) * 0.45, 0.0, 1.0);
	ALBEDO = mix(core, edge, m);
	EMISSION = mix(core * 0.16, edge * 0.30, m) + vec3(0.25, 0.75, 1.0) * glow * (0.25 + f);
	ROUGHNESS = 0.12;
	SPECULAR = 0.8;
}
