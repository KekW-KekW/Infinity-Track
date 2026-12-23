shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
// What the idol drinks: ribbons of red light drawn from the altar to its heart, and the one it sends back.
// UV.x runs from the tail (0) to the head (1) of the ribbon, UV.y round it.

uniform vec3 color : source_color = vec3(1.0, 0.1, 0.04);
uniform vec3 core_color : source_color = vec3(1.0, 0.7, 0.5);
uniform float energy = 2.6;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float body = pow(clamp(sin(UV.x * 3.14159), 0.0, 1.0), 0.6);
	float head = smoothstep(0.82, 1.0, UV.x);
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float core = pow(facing, 3.0);
	float flow = noise(vec2(UV.x * 26.0 - TIME * 7.0, UV.y * 5.0 + TIME * 0.7));
	vec3 c = color * energy * (0.35 + 0.9 * flow) * (0.25 + 0.75 * facing);
	c += core_color * energy * (core * 0.9 + head * 1.6);
	ALBEDO = c * body * COLOR.a;
}
