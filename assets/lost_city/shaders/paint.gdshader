shader_type spatial;
// Worn street paint (crosswalks, hazard stripes on the ground).
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 g = texture(grime, wp.xz * 0.27);
	vec4 f = texture(grime, wp.xz * 0.9 + 0.2);
	ALBEDO = COLOR.rgb * (0.7 + 0.5 * g.a);
	ROUGHNESS = 0.8;
	ALPHA = smoothstep(0.42, 0.54, g.g * 0.65 + f.g * 0.35) * 0.85 * COLOR.a;
}
