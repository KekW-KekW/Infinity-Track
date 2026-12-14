shader_type spatial;
// Glowing cryo-fluid inside a tank: brighter towards the edges so the frozen specimen reads as a dark silhouette in the middle,
// slow caustic bands, bubbles rising, a bright meniscus line at the surface. `level` (local height) drains it after a breakout.
render_mode blend_mix, cull_disabled, depth_draw_never, diffuse_burley, specular_disabled, shadows_disabled;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.3, 0.85, 1.0);
uniform float energy = 1.0;
instance uniform float level = 2.15;
instance uniform float seed = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	if (lp.y > level) { discard; }
	float ang = atan(lp.x, lp.z);
	vec2 cu = vec2(ang * 0.7 + seed, lp.y);
	float f = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.6);
	float caus = texture(grime, vec2(cu.x * 0.9, cu.y * 0.6 - TIME * 0.05)).g * 0.6 + texture(grime, cu * 1.7 + vec2(0.0, -TIME * 0.11)).r * 0.4;
	vec2 bc = vec2(cu.x * 7.0, cu.y * 4.0 - TIME * 1.3 - seed);
	vec2 id = floor(bc);
	vec2 fc = fract(bc) - 0.5;
	float rnd = fract(sin(dot(id, vec2(12.9898, 78.233))) * 43758.5453);
	float bub = step(0.78, rnd) * (1.0 - smoothstep(0.06, 0.13, length(fc + vec2(0.0, (rnd - 0.8) * 1.5))));
	float top = 1.0 - smoothstep(0.0, 0.05, level - lp.y);
	float glow = 0.42 + f * 0.75 + caus * 0.35 + bub * 1.4 + top * 1.8;
	ALBEDO = tint * 0.25;
	EMISSION = tint * glow * energy;
	ALPHA = clamp(0.24 + f * 0.5 + bub * 0.4 + top * 0.5, 0.0, 0.92);
}
