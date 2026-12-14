shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The Greataxe Slam's travelling shockwave: a low curtain of grit and stone dust (the height to jump) with an ember-lit foot.
uniform float strength = 1.0;
varying float up;
varying vec3 local;
varying float radius;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	up = VERTEX.y + 0.5;
	local = VERTEX;
	radius = length(MODEL_MATRIX[0].xyz);
}
void fragment() {
	float around = atan(local.x, local.z) * radius;
	float n = noise(vec2(around * 1.5, up * 2.0 - TIME * 4.0)) * 0.6 + noise(vec2(around * 4.2, up * 4.0 - TIME * 8.0)) * 0.4;
	float edge = 0.3 + 0.7 * noise(vec2(around * 0.8, TIME * 2.5));
	float a = (1.0 - smoothstep(edge * 0.35, edge, up)) * (0.45 + 0.75 * n);
	ALBEDO = mix(vec3(0.55, 0.5, 0.46), vec3(2.2, 0.7, 0.2), 1.0 - smoothstep(0.0, 0.22, up));
	ALPHA = clamp(a * strength, 0.0, 0.92);
}
