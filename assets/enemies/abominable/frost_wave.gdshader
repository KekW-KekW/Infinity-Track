shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The Frost Slam's travelling ring: a low curtain of flying snow (the height to jump) with a bright icy foot.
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
	float n = noise(vec2(around * 1.6, up * 2.0 - TIME * 5.0)) * 0.6 + noise(vec2(around * 4.0, up * 4.0 - TIME * 9.0)) * 0.4;
	float edge = 0.3 + 0.7 * noise(vec2(around * 0.9, TIME * 3.0));
	float a = (1.0 - smoothstep(edge * 0.35, edge, up)) * (0.45 + 0.75 * n);
	ALBEDO = mix(vec3(0.95, 1.05, 1.15), vec3(0.25, 0.95, 1.6), 1.0 - smoothstep(0.0, 0.3, up));
	ALPHA = clamp(a * strength, 0.0, 0.95);
}
