shader_type spatial;
// The heart in the idol's ribs: a molten organ that swells on every beat, veined with brighter fire.
render_mode cull_back;
uniform float beat = 0.0;
uniform float power = 0.0;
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
	float lump = vnoise(VERTEX * 2.3) - 0.5;
	VERTEX += NORMAL * (0.11 * beat + lump * 0.16 + 0.02 * sin(TIME * 2.3 + VERTEX.y * 5.0));
}
void fragment() {
	float n = vnoise(op * 3.1 + vec3(0.0, TIME * 0.25, 0.0));
	float ridged = 1.0 - abs(vnoise(op * 4.6 + 3.0) * 2.0 - 1.0);
	float veins = smoothstep(0.78, 0.97, ridged);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float drive = 0.55 + 0.9 * beat + power * 1.2;
	ALBEDO = mix(vec3(0.2, 0.0, 0.006), vec3(0.5, 0.02, 0.01), n);
	ROUGHNESS = 0.22;
	SPECULAR = 0.8;
	EMISSION = (mix(vec3(0.55, 0.02, 0.006), vec3(1.0, 0.16, 0.03), n * n) * 0.9 + vec3(1.0, 0.55, 0.16) * veins * 2.4 + vec3(1.0, 0.1, 0.03) * fres * 0.8) * drive;
}
