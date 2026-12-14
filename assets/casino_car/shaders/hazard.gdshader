shader_type spatial;
// Airlock metal: painted steel with diagonal yellow / black hazard bands where COLOR.a < 0.5, brushed grey otherwise; scuffs
// and grime from noise. UV in metres.
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 paint : source_color = vec3(0.34, 0.36, 0.39);
uniform float grate = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	float n = vnoise(uv * 3.0) * 0.6 + vnoise(uv * 23.0) * 0.4;
	vec3 col = paint * COLOR.rgb * (0.85 + 0.25 * n);
	float rough = 0.45 + n * 0.25;
	float metal = 0.55;
	if (COLOR.a < 0.5) {
		float s = step(0.5, fract((uv.x + uv.y) * 3.2));
		col = mix(vec3(0.03, 0.03, 0.03), vec3(0.85, 0.62, 0.05), s) * (0.8 + 0.3 * n);
		rough = 0.6;
		metal = 0.1;
	}
	if (grate > 0.5) {
		vec2 g = abs(fract(uv * vec2(14.0, 4.0)) - 0.5);
		float slot = step(0.32, g.x) + step(0.4, g.y);
		col *= mix(0.15, 1.0, clamp(slot, 0.0, 1.0));
		rough = mix(0.8, rough, clamp(slot, 0.0, 1.0));
	}
	float scuff = smoothstep(0.62, 0.8, vnoise(uv * 9.0 + 4.0));
	col = mix(col, vec3(0.55, 0.56, 0.58), scuff * 0.35);
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
}
