shader_type spatial;
// Energy curtain of the locked gates: hexagonal cells, a rolling scan and bright edges. `fade` switches it off.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float fade = 1.0;
uniform vec3 tint = vec3(1.0, 0.13, 0.16);
uniform float energy = 1.0;
uniform vec2 size = vec2(19.0, 3.4);
float hex(vec2 p) {
	p.x *= 1.1547;
	p.y += mod(floor(p.x), 2.0) * 0.5;
	p = abs(fract(p) - 0.5);
	return abs(max(p.x * 1.5 + p.y, p.y * 2.0) - 1.0);
}
void fragment() {
	vec2 q = UV * size;
	float w = fwidth(q.y) * 3.0;
	float h = 1.0 - smoothstep(0.03, 0.10 + w, hex(q * 2.1));
	float near = min(min(q.x, size.x - q.x), min(q.y, size.y - q.y));
	float edge = exp(-near * 5.0);
	float roll = pow(0.5 + 0.5 * sin(q.y * 2.2 - TIME * 2.6 + sin(q.x * 0.7 + TIME) * 0.8), 6.0);
	float flick = 0.94 + 0.06 * sin(TIME * 31.0);
	float a = (0.05 + h * (0.14 + 0.45 * roll) + 0.10 * roll + 0.75 * edge) * flick * fade;
	ALBEDO = tint * energy * 1.7;
	ALPHA = clamp(a, 0.0, 1.0);
}
