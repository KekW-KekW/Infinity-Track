shader_type spatial;
// Floor ring: the Host's pulse telegraph / shockwave and the barrel blast zone. Flat mesh, radius 1, centre at the origin.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 col : source_color = vec3(1.0, 0.2, 0.75);
uniform float energy = 2.0;
uniform float fill = 0.25;
uniform float width = 0.05;
uniform float alpha = 1.0;
varying vec2 p;
void vertex() { p = VERTEX.xz; }
void fragment() {
	float r = length(p);
	float a = atan(p.y, p.x);
	float wob = 0.012 * sin(a * 14.0 + TIME * 5.0) + 0.008 * sin(a * 31.0 - TIME * 7.0);
	float e = r + wob;
	float ring = smoothstep(1.0 - width * 2.0, 1.0 - width, e) * (1.0 - smoothstep(1.0 - width * 0.6, 1.0, e));
	float inner = pow(clamp(r, 0.0, 1.0), 3.0) * fill * step(e, 1.0 - width);
	float ray = 0.6 + 0.4 * sin(a * 24.0 + r * 18.0 - TIME * 10.0);
	ALBEDO = col * energy;
	ALPHA = clamp((ring + inner * ray) * alpha, 0.0, 1.0);
}
