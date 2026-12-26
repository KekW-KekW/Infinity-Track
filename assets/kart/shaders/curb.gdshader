shader_type spatial;
// Rumble strip paint: chipped, with tyre rubber dragged over it. Vertex colour = block colour.
uniform sampler2D road_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 g = texture(grime, wp.xz * 0.35);
	vec4 g2 = texture(grime, wp.xz * 0.08 + 0.4);
	vec3 base = texture(road_a, wp.xz * 0.5).rgb * 2.0;
	float keep = smoothstep(0.30, 0.38, g.g * 0.6 + g.r * 0.4);
	vec3 c = mix(base, COLOR.rgb * (0.82 + 0.3 * g2.g), keep);
	c *= 1.0 - 0.45 * smoothstep(0.5, 0.72, g2.r * 0.55 + g.b * 0.45);
	ALBEDO = c;
	ROUGHNESS = mix(0.9, 0.5, keep);
	SPECULAR = 0.4;
}
