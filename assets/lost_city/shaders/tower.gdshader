shader_type spatial;
// Far curtain-wall towers: window grid by UV, a few lit panes, soot streaks and big stains.
render_mode cull_disabled;
uniform sampler2D tex_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_e : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 t = texture(tex_a, UV);
	float st = texture(grime, vec2(wp.x + wp.z, -wp.y * 0.22) * 0.06).b;
	float g = texture(grime, vec2(wp.x + wp.z, wp.y) * 0.017).r;
	ALBEDO = mix(t.rgb, t.rgb * t.rgb * 1.6, 0.4) * 1.9 * COLOR.rgb * (0.5 + 0.85 * g) * (1.0 - 0.6 * smoothstep(0.5, 0.75, st));
	ROUGHNESS = mix(0.45, 0.9, t.a);
	SPECULAR = 0.4;
	// Only some tiles of the window pattern have power, so lit rooms look scattered.
	vec2 tile = floor(UV);
	float on = step(0.45, fract(sin(dot(tile, vec2(12.9898, 78.233)) + floor(wp.x * 0.05)) * 43758.5453));
	EMISSION = texture(tex_e, UV).rgb * COLOR.a * on * 1.3;
}
