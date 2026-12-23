shader_type spatial;
// Kaiju Car: scars left on the street. Cracked craters under the feet, the burnt track of the hyper beam.
// UV 0..1 across the patch. instance uniforms: kind 0 = crater, 1 = scorch; heat 1 = just burnt .. 0 = cold.
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;

instance uniform float kind = 0.0;
instance uniform float heat = 0.0;
instance uniform float seed = 0.0;
instance uniform float fade = 1.0;
uniform vec3 glow_color : source_color = vec3(0.1, 0.5, 1.0);
uniform vec3 ember_color : source_color = vec3(1.0, 0.4, 0.08);

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453123);
}

float cells(vec2 x) {
	vec2 p = floor(x);
	vec2 f = fract(x);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + hash2(p + g) - f;
			float d = dot(r, r);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return sqrt(f2) - sqrt(f1);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float ang = atan(q.y, q.x);
	float e1 = cells(q * 3.2 + seed * 17.0);
	float e2 = cells(q * 8.5 + seed * 5.0);
	float crack = (1.0 - smoothstep(0.0, 0.05, e1)) + (1.0 - smoothstep(0.0, 0.035, e2)) * 0.6 * smoothstep(0.75, 0.2, r);
	float rays = pow(abs(sin(ang * 5.0 + seed * 9.0 + e1 * 2.0)), 14.0) * smoothstep(1.0, 0.3, r);
	crack = clamp(crack + rays * 0.7, 0.0, 1.0);
	float bowl = smoothstep(1.0, 0.35, r);
	float edge = smoothstep(1.0, 0.82, r);
	vec3 col = vec3(0.012, 0.012, 0.014);
	float a;
	vec3 em = vec3(0.0);
	if (kind < 0.5) {
		a = (crack * (0.35 + 0.65 * bowl) + bowl * 0.45) * edge;
	} else {
		float burn = smoothstep(1.0, 0.25, r + (e1 - 0.3) * 0.5);
		a = clamp(burn * 0.92 + crack * bowl * 0.3, 0.0, 1.0) * edge;
		float lines = (1.0 - smoothstep(0.0, 0.07, e2)) * smoothstep(0.85, 0.1, r);
		em = mix(ember_color, glow_color, smoothstep(0.55, 1.0, heat)) * lines * heat * 5.0;
		em += glow_color * smoothstep(0.6, 0.0, r) * smoothstep(0.7, 1.0, heat) * 2.0;
	}
	ALBEDO = col;
	ROUGHNESS = 0.9;
	EMISSION = em;
	ALPHA = clamp(a, 0.0, 1.0) * fade;
}
