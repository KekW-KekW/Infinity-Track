shader_type spatial;
render_mode unshaded, cull_back;
// Optic lens: concentric iris rings round a bright pupil, slowly rotating shutter blades. `alert` narrows and brightens it.
uniform vec3 col : source_color = vec3(0.2, 0.95, 1.0);
uniform float alert = 0.0;
uniform float energy = 2.4;
uniform float dim = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float pupil = smoothstep(0.3 - alert * 0.12, 0.2 - alert * 0.12, r);
	float rings = 0.5 + 0.5 * sin(r * 34.0 - TIME * 2.0);
	float blades = smoothstep(0.2, 0.6, abs(sin(a * 4.0 + TIME * 0.6 + r * 2.0)));
	float iris = smoothstep(1.0, 0.75, r) * (0.35 + 0.4 * rings * blades);
	vec3 c = col * (iris + pupil * 2.2) + vec3(1.0) * pupil * 0.9;
	ALBEDO = c * energy * (1.0 + alert * 1.2) * (1.0 - dim);
}
