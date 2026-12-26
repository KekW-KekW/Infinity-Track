shader_type spatial;
// Overlay laid over the Black Knight's plate (material_overlay on the Mixamo knight): blackened, battle-scarred steel with worn
// gunmetal edges, a cold sheen, and violet veins of dark power that crack across the plates and pulse. States:
//   charge : the veins flare while he winds up a blow.   flash: violet-white hit flash.   dissolve: he burns away into shadow on death.
render_mode blend_mix, cull_back, depth_draw_never, specular_schlick_ggx;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float flash = 0.0;
uniform float charge = 0.0;
uniform float veins = 1.0;
uniform float dissolve = 0.0;
uniform float uv_scale = 2.4;
uniform vec3 vein_color : source_color = vec3(0.62, 0.22, 1.0);

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
// Cracked veins: thin bright lines along the edges of a warped cell pattern.
float vein_lines(vec2 uv) {
	vec2 p = uv * vec2(9.0, 7.0) + vec2(vnoise(uv * 13.0), vnoise(uv * 13.0 + 5.0)) * 0.9;
	vec2 n = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j));
		vec2 o = vec2(h21(n + g), h21(n + g + 7.3));
		float d = length(g + o - f);
		if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
	}
	float e = d2 - d1;
	float keep = step(0.6, h21(floor(p * 0.5)));
	return (1.0 - smoothstep(0.02, 0.07, e)) * keep;
}
void vertex() {
	VERTEX += NORMAL * 0.004;
}
void fragment() {
	vec4 a = texture(grime, UV * uv_scale);
	vec4 b = texture(grime, UV * uv_scale * 3.1 + 0.37);
	float f = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	float wear = smoothstep(0.62, 0.86, a.r * 0.6 + b.g * 0.4);
	vec3 plate = mix(vec3(0.03, 0.028, 0.038), vec3(0.2, 0.19, 0.23), wear);
	float vl = vein_lines(UV) * veins;
	float pulse = 0.65 + 0.35 * sin(TIME * 2.1 + UV.y * 24.0 + UV.x * 9.0);
	vec3 glow = vein_color * vl * pulse * (0.6 + charge * 3.8);
	// Death: burns away from the edges of the vein pattern into drifting shadow.
	float n = vnoise(UV * 22.0) * 0.6 + vnoise(UV * 61.0) * 0.4;
	float burn = dissolve * 1.25 - n;
	float edge = smoothstep(0.0, 0.08, burn) * (1.0 - smoothstep(0.08, 0.2, burn));
	if (burn > 0.2) { discard; }
	ALBEDO = mix(plate, vec3(0.85, 0.7, 1.0), flash);
	METALLIC = 0.82;
	ROUGHNESS = mix(0.32, 0.55, b.b);
	SPECULAR = 0.6;
	EMISSION = glow + vein_color * f * (0.08 + charge * 0.9) + vec3(0.8, 0.55, 1.0) * flash * 1.4 + vein_color * edge * 4.0;
	ALPHA = clamp(0.93 + flash * 0.07, 0.0, 1.0);
}
