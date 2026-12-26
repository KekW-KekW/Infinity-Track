shader_type spatial;
// Drifted snow: soft blue in its folds, fine wind ripples, pen strokes on the steep sides, a glint here and there.
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform sampler2D pen : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool local_space = false;
uniform float scroll = 0.0;
uniform float ripple = 1.0;
uniform vec3 light_tone : source_color = vec3(0.90, 0.94, 0.99);
uniform vec3 fold_tone : source_color = vec3(0.60, 0.72, 0.85);
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = local_space ? VERTEX : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wp.z -= scroll;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
float h(vec2 p) { return texture(grime, p * 0.13).r * 0.6 + texture(grime, p * vec2(0.55, 0.23) + 0.3).g * 0.28 + texture(grime, p * 1.3).b * 0.06; }
void fragment() {
	vec3 n = normalize(FRONT_FACING ? wn : -wn);
	vec2 p = wp.xz + vec2(wp.y * 0.7, 0.0);
	float e = 0.06;
	float h0 = h(p);
	vec2 g = vec2(h(p + vec2(e, 0.0)) - h0, h(p + vec2(0.0, e)) - h0) / e;
	vec3 nn = normalize(n - vec3(g.x, 0.0, g.y) * 0.42 * ripple);
	float fold = smoothstep(0.95, 0.35, nn.y) * 0.8 + smoothstep(0.55, 0.3, h0) * 0.45;
	vec3 col = mix(light_tone, fold_tone, clamp(fold, 0.0, 1.0));
	float hatch = texture(pen, p * 0.5 + 0.21).r * smoothstep(0.96, 0.55, n.y);
	col *= 1.0 - hatch * 0.4;
	ALBEDO = col;
	ROUGHNESS = 0.82;
	SPECULAR = 0.3;
	vec2 cell = floor(p * 46.0);
	float r = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float gl = step(0.9965, r) * smoothstep(0.35, 0.95, fract(r * 913.0 + dot(VIEW, vec3(3.1, 5.7, 2.3))));
	float near = 1.0 - smoothstep(5.0, 15.0, length(VERTEX));
	EMISSION = vec3(0.7, 0.85, 1.0) * gl * near * 0.9;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
}
