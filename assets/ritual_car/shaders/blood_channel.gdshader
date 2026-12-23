shader_type spatial;
// The Ritual Car's blood channels: a carved gutter drawn on a ribbon laid just above the stone. UV.x runs along the channel in
// metres, UV.y across it (0..1); UV2.x is how far down the whole network this point lies (0 at the sacrificial platform,
// 1 at the drains). `fill` sweeps the blood along the network as the rite goes on.
render_mode cull_disabled;
uniform float fill = 0.0;
// Blood left in the channels glows faintly as the idol drinks it.
uniform float glow = 0.0;
varying float flow;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() {
	flow = UV2.x;
}
void fragment() {
	float across = abs(UV.y - 0.5) * 2.0;
	float lip = smoothstep(0.7, 0.86, across);
	float grit = vnoise(UV * vec2(9.0, 5.0));
	vec3 stone = vec3(0.05, 0.04, 0.045) * (0.7 + 0.6 * grit);
	vec3 col = mix(stone * 0.35, stone * 2.2, lip); // a dark bed between two worn lips
	col = mix(col, stone * 0.5, smoothstep(0.93, 1.0, across));
	float n = vnoise(vec2(UV.x * 2.4 - TIME * 0.5, UV.y * 3.0));
	float n2 = vnoise(vec2(UV.x * 7.0 - TIME * 1.1, UV.y * 6.0 + 4.0));
	float front = 1.0 - smoothstep(fill - 0.012, fill, flow + (n - 0.5) * 0.006);
	float liquid = front * (1.0 - smoothstep(0.66, 0.84, across + (n - 0.5) * 0.14));
	vec3 blood = mix(vec3(0.12, 0.0, 0.004), vec3(0.36, 0.006, 0.01), n * n2 * 1.6);
	float head = front * smoothstep(fill - 0.05, fill, flow); // the bright leading edge
	ALBEDO = mix(col, blood, liquid);
	ROUGHNESS = mix(0.9, 0.06, liquid);
	SPECULAR = mix(0.3, 0.9, liquid);
	EMISSION = vec3(0.9, 0.04, 0.02) * liquid * (head * 0.5 + glow * (0.25 + 0.5 * n2));
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), vec3(0.5 + (n - 0.5) * 0.5, 0.5 + (n2 - 0.5) * 0.5, 1.0), liquid);
}
