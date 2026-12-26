shader_type spatial;
// Shadow-only twin of the dome glazing: only the steel lattice and the grimiest panes block the sun, so the forest floor is
// dappled with the hexagon pattern.
render_mode cull_disabled, unshaded;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float cell = 1.45;
uniform float mullion = 0.035;
vec4 hexcoords(vec2 uv) {
	const vec2 r = vec2(1.0, 1.7320508);
	vec4 hc = floor(vec4(uv, uv - vec2(0.5, 1.0)) / r.xyxy) + 0.5;
	vec4 h = vec4(uv - hc.xy * r, uv - (hc.zw + 0.5) * r);
	return dot(h.xy, h.xy) < dot(h.zw, h.zw) ? vec4(h.xy, hc.xy) : vec4(h.zw, hc.zw + 0.5);
}
float hexdist(vec2 p) {
	p = abs(p);
	return max(dot(p, vec2(0.5, 0.8660254)), p.x);
}
void fragment() {
	vec4 h = hexcoords(UV / cell);
	float d = 0.5 - hexdist(h.xy);
	float n2 = texture(noise_tex, UV * 0.37 + 0.5).g;
	float block = step(d, mullion * 1.6 / cell) + step(0.82, n2);
	ALBEDO = vec3(0.0);
	ALPHA = clamp(block, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
