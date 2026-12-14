shader_type spatial;
// Ivy, weeds and dead grass cards with a light sway.
render_mode cull_disabled, depth_prepass_alpha, diffuse_lambert_wrap;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float sway = 0.03;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += sin(TIME * 1.3 + w.x * 0.8 + w.z * 1.1) * sway * COLOR.a;
}
void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = t.rgb * COLOR.rgb * 1.5;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	BACKLIGHT = vec3(0.12, 0.14, 0.04);
	// Lit as if every leaf faced up: cards stay bright from any side.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * 0.8 + (FRONT_FACING ? NORMAL : -NORMAL) * 0.35);
}
