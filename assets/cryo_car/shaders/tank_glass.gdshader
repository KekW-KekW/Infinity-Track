shader_type spatial;
// Cryo-tank glass: clear in the middle, frost crusted thick round the collars, condensation streaks, a cold rim of light, and the
// cracks that spread from the impact point while the tank is breaking (`crack` 0..1, per tank).
render_mode blend_mix, cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float height = 2.2;
uniform float frost = 0.6;
instance uniform float crack = 0.0;
instance uniform vec3 impact = vec3(0.0, 1.3, 0.75);
varying vec3 lp;
void vertex() { lp = VERTEX; }
vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}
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
	float ang = atan(lp.x, lp.z);
	vec2 cu = vec2(ang * 0.78, lp.y);
	float y = clamp(lp.y / height, 0.0, 1.0);
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float g = texture(grime, cu * 0.7).r;
	float g2 = texture(grime, cu * vec2(0.35, 1.4) + 0.2).g;
	float ends = (1.0 - smoothstep(0.0, 0.28, y)) * 0.95 + smoothstep(0.78, 1.0, y) * 0.8;
	float fr = smoothstep(0.55, 0.8, ends + g * 0.45 + g2 * 0.15) * frost;
	float fern = smoothstep(0.62, 0.75, texture(grime, cu * 2.3 + 0.7).b) * smoothstep(0.2, 0.7, ends + g * 0.3) * frost;
	float streak = smoothstep(0.64, 0.72, texture(grime, vec2(cu.x * 3.0, cu.y * 0.07)).b) * 0.22;
	// cracks: fine cells near the impact, coarse further out, only as far as the crack has run
	float d = distance(lp, impact);
	float reach = crack * 2.6;
	float cell = mix(7.0, 2.2, clamp(d / 2.0, 0.0, 1.0));
	float e = edge(cu * cell + vec2(3.7, 1.3));
	float cl = (1.0 - smoothstep(0.0, fwidth(e) * 1.5 + 0.01, e)) * (1.0 - smoothstep(reach * 0.75, reach, d + (g - 0.5) * 0.5));
	float star = (1.0 - smoothstep(0.0, 0.32 * crack, d)) * step(0.001, crack);
	float white = clamp(max(max(fr, fern * 0.7), cl) + star * 0.8, 0.0, 1.0);
	ALBEDO = mix(vec3(0.5, 0.7, 0.8), vec3(0.9, 0.96, 1.0), white);
	ALPHA = clamp(0.06 + f * 0.42 + fr * 0.82 + fern * 0.35 + streak + cl * 0.92 + star * 0.7, 0.0, 1.0);
	ROUGHNESS = mix(0.04, 0.55, max(fr, cl * 0.6));
	SPECULAR = 0.9;
	EMISSION = vec3(0.35, 0.85, 1.0) * (cl * 0.9 + star * 0.6) * crack + vec3(0.15, 0.5, 0.8) * f * 0.18;
}
