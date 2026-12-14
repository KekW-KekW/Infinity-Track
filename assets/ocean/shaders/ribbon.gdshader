shader_type spatial;
// A thread of moving water: soft streaks that slide along the ribbon and fade at its edges.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float current = 1.0;
uniform float strength = 0.5;
uniform vec3 tint : source_color = vec3(0.25, 0.85, 1.0);
void vertex() {
	float a = UV.y * 30.0;
	VERTEX += vec3(sin(a * 0.45 - TIME * 0.7 * current), cos(a * 0.6 - TIME * 0.55 * current) * 0.6, 0.0) * 0.28;
}
void fragment() {
	// thin along, fine across: combed threads of water rather than blotches
	float s = texture(grime, vec2(UV.x * 0.95 + COLOR.r, UV.y * 0.55 - TIME * 0.040 * current)).g;
	float s2 = texture(grime, vec2(UV.x * 2.3 - COLOR.r, UV.y * 0.9 - TIME * 0.065 * current)).r;
	float edge = sin(clamp(UV.x, 0.0, 1.0) * PI);
	float ends = smoothstep(0.0, 0.2, UV.y) * smoothstep(1.0, 0.8, UV.y);
	float line = smoothstep(0.47, 0.62, s) * smoothstep(0.36, 0.60, s2);
	float near = smoothstep(1.5, 6.0, -VERTEX.z) * exp(VERTEX.z * 0.035);
	float face = smoothstep(0.02, 0.45, abs(dot(normalize(NORMAL), normalize(VIEW))));
	float a = (line * 0.85 + 0.05) * edge * ends * near * face * strength * clamp(current, 0.0, 2.0);
	ALBEDO = tint * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
