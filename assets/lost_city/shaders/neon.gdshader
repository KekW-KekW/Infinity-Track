shader_type spatial;
// Neon tube and sign panel. Vertex alpha 1 = a dying sign that stutters.
render_mode unshaded, shadows_disabled;
uniform float energy = 2.0;
varying flat float fl;
void vertex() {
	float t = TIME;
	float s = floor(t * 14.0);
	float r = fract(sin(s * 12.9898 + floor(NODE_POSITION_WORLD.z)) * 43758.5453);
	float bad = step(0.55, fract(t * 0.13)) * step(0.45, r);
	fl = 1.0 - COLOR.a * bad * 0.85;
}
void fragment() { ALBEDO = COLOR.rgb * energy * fl; }
