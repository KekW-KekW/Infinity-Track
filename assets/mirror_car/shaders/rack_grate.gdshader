shader_type spatial;
// Overhead luggage-rack net: a diamond wire mesh (alpha scissor), brushed steel.
render_mode cull_disabled;
uniform vec2 size_m = vec2(1.0, 1.0);
uniform float cells_per_m = 14.0;
uniform vec3 metal : source_color = vec3(0.62, 0.64, 0.66);
void fragment() {
	vec2 q = UV * size_m * cells_per_m;
	q = vec2(q.x + q.y, q.x - q.y) * 0.7071;
	vec2 g = abs(fract(q) - 0.5);
	float wire = step(0.38, max(g.x, g.y));
	ALBEDO = metal;
	METALLIC = 0.85;
	ROUGHNESS = 0.38;
	ALPHA = wire;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
