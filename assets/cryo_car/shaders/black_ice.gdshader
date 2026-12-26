shader_type spatial;
// Black ice lying over the diamond plate: glassy and dark, the plate faintly visible under it, white fracture lines, milky frost
// round the rim (vertex colour red = 0 at the rim, 1 in the middle) and a cold glow down in the deepest cracks.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D under : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float under_scale = 0.42;
uniform vec3 deep : source_color = vec3(0.025, 0.055, 0.085);
uniform vec3 milk : source_color = vec3(0.62, 0.78, 0.9);
uniform float crack_glow = 0.35;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}
// distance to the nearest Voronoi edge
float edge(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	vec2 mg = vec2(0.0);
	vec2 mr = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + hash2(n + g) - f;
			float d = dot(r, r);
			if (d < md) { md = d; mr = r; mg = g; }
		}
	}
	md = 8.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 r = g + hash2(n + g) - f;
			if (dot(mr - r, mr - r) > 0.00001) { md = min(md, dot(0.5 * (mr + r), normalize(r - mr))); }
		}
	}
	return md;
}
void fragment() {
	vec2 uv = wp.xz;
	float g = texture(grime, uv * 0.21).r;
	float g2 = texture(grime, uv * 0.9 + 0.3).g;
	vec3 plate = texture(under, uv * under_scale).rgb;
	float c1 = edge(uv * 0.42 + vec2(g, g2) * 0.7);
	float c2 = edge(uv * 1.6 + 3.1);
	float w1 = fwidth(c1) + 0.012;
	float big = 1.0 - smoothstep(0.0, w1 * 2.2, c1);
	float fine = (1.0 - smoothstep(0.0, fwidth(c2) + 0.008, c2)) * smoothstep(0.35, 0.7, g2);
	float halo = (1.0 - smoothstep(0.0, 0.09, c1)) * 0.35;
	float rim = 1.0 - smoothstep(0.0, 0.4, COLOR.r + (g - 0.5) * 0.25);
	vec3 col = mix(deep, plate * vec3(0.30, 0.44, 0.56), 0.34 + 0.22 * g);
	col = mix(col, col * 1.6 + vec3(0.02, 0.05, 0.07), halo);
	col = mix(col, milk, clamp(big * 0.85 + fine * 0.45 + rim * (0.55 + 0.4 * g2), 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = clamp(mix(0.03, 0.55, big + fine * 0.6 + rim * 0.9), 0.03, 1.0);
	SPECULAR = 0.95;
	METALLIC = 0.0;
	EMISSION = vec3(0.12, 0.5, 0.78) * (halo * 0.5 + big * 0.25) * crack_glow * (0.5 + g);
}
