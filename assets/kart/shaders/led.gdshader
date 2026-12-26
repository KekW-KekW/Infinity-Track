shader_type spatial;
// LED wall: real pixels up close, smooth from afar. Vertex colour tints; mode 0 chevrons running with the traffic, 1 checkers, 2 slow plasma,
// 3 plain. UV 0..1 over the panel, `size` in metres.
render_mode unshaded, shadows_disabled;
uniform int mode = 0;
uniform vec2 size = vec2(4.0, 1.0);
uniform float energy = 2.2;
uniform vec3 color_b : source_color = vec3(0.01, 0.01, 0.02);
uniform float speed = 1.6;
void fragment() {
	vec2 p = UV * size;
	float px = 0.055;
	vec2 cell = (floor(p / px) + 0.5) * px;
	float on = 1.0;
	if (mode == 0) {
		float v = abs(cell.y - size.y * 0.5);
		on = step(0.5, fract((cell.x + v) / 1.1 - TIME * speed));
	} else if (mode == 1) {
		vec2 q = floor(vec2(cell.x + sin(TIME * 2.0 + cell.y * 3.0) * 0.05, cell.y) / 0.36);
		on = mod(q.x + q.y, 2.0);
	} else if (mode == 2) {
		on = 0.35 + 0.65 * smoothstep(0.35, 0.65, 0.5 + 0.25 * sin(cell.x * 1.1 - TIME * speed) + 0.25 * sin(cell.y * 2.3 + cell.x * 0.6 + TIME * speed * 0.7));
	}
	vec3 c = mix(color_b, COLOR.rgb * energy, on);
	vec2 f = abs(fract(p / px) - 0.5);
	float fw = max(fwidth(p.x), fwidth(p.y)) / px;
	float dot_ = 1.0 - smoothstep(0.34, 0.48, length(f));
	c *= mix(dot_ * 1.7, 1.0, smoothstep(0.15, 0.6, fw));
	ALBEDO = c;
}
