shader_type spatial;
// Chain-link catch fence. UV in metres. Far away the wires melt into an even veil instead of shimmering.
render_mode cull_disabled, shadows_disabled, depth_draw_never;
uniform vec3 wire : source_color = vec3(0.62, 0.66, 0.72);
void fragment() {
	vec2 q = vec2(UV.x + UV.y, UV.x - UV.y) / 0.13;
	q.x += sin(UV.y * 48.0) * 0.06;
	vec2 f = abs(fract(q) - 0.5);
	float w = fwidth(q.x) + fwidth(q.y);
	float t = 0.075;
	float l = max(smoothstep(0.5 - t - w * 0.5, 0.5 - t + w * 0.5 + 0.001, f.x), smoothstep(0.5 - t - w * 0.5, 0.5 - t + w * 0.5 + 0.001, f.y));
	float a = mix(l, 0.2, smoothstep(0.35, 1.0, w));
	ALBEDO = wire;
	METALLIC = 0.4;
	ROUGHNESS = 0.5;
	ALPHA = a * 0.85;
}
