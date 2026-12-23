shader_type spatial;
// Ink outline for the Wildgrass creatures: the mesh pushed out along its normals and drawn inside-out.
render_mode unshaded, cull_front;

uniform float width = 0.02;
uniform vec3 line_col : source_color = vec3(0.14, 0.09, 0.1);
uniform float dissolve = 0.0;
varying vec3 op;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	op = VERTEX;
	VERTEX += NORMAL * width * (0.6 + 0.8 * vnoise(VERTEX * 6.0 + 1.3)); // the line swells and thins like a brush pen
}

void fragment() {
	if (dissolve > 0.0 && vnoise(op * 6.0 + 2.0) < dissolve) {
		discard;
	}
	ALBEDO = line_col;
}
