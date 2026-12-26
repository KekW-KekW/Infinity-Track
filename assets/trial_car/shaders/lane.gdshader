shader_type spatial;
// Lane markers let into the deck: worn light panels with a chase of light running towards the EXIT (-Z). UV.y = 0..1 across the marker.
render_mode unshaded, shadows_disabled;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float energy = 1.0;
uniform float speed = 9.0;
uniform float spacing = 16.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float p = fract((-wp.z - TIME * speed) / spacing);
	float run = pow(p, 5.0);
	float g = texture(grime, wp.xz * 0.45).g;
	float scuff = mix(0.35, 1.0, smoothstep(0.3, 0.55, g + 0.12));
	float cell = 0.82 + 0.18 * step(0.12, fract(wp.x * 12.0)) * step(0.12, fract(wp.z * 12.0));
	ALBEDO = COLOR.rgb * energy * scuff * cell * (COLOR.a * 0.42 + 1.9 * run);
}
