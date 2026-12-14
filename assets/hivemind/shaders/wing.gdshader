shader_type spatial;
render_mode cull_disabled, unshaded, shadows_disabled, depth_draw_never;
uniform sampler2D tex : source_color, repeat_disable, filter_linear_mipmap;
uniform float energy = 1.25;
instance uniform float flash = 0.0;
instance uniform float dead = 0.0;
instance uniform vec4 alert : source_color = vec4(0.0);
void fragment() {
	vec4 c = texture(tex, UV);
	float fr = 1.0 - abs(dot(normalize(NORMAL), VIEW));
	ALBEDO = mix(mix(c.rgb, alert.rgb, alert.a * 0.6), vec3(0.1), dead) * energy * (0.75 + fr * 0.6) + flash;
	ALPHA = c.a * (1.0 - dead * 0.6);
}
