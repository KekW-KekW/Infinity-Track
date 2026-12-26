shader_type spatial;
// Geodesic biodome glazing: hexagonal panes in a steel lattice. UV is in metres over the dome (x around, y up the meridian).
// Panes are clear with a faint green cast, fog up and gather grime and algae toward the base, and catch the sky at grazing angles.
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float opacity = 0.22;
uniform float cell = 1.45;
uniform float mullion = 0.035;
uniform vec3 tint : source_color = vec3(0.80, 0.92, 0.90);
uniform vec3 steel : source_color = vec3(0.56, 0.60, 0.61);
varying vec3 wpos;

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
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV / cell;
	vec4 h = hexcoords(uv);
	float d = 0.5 - hexdist(h.xy);               // 0 on the lattice line, 0.5 in the pane centre
	float lw = mullion / cell;
	float aa = fwidth(d) * 1.2;
	float bar = 1.0 - smoothstep(lw, lw + aa, d);
	float pane = h21(h.zw);
	float n = texture(noise_tex, UV * 0.11).b;
	float n2 = texture(noise_tex, UV * 0.37 + 0.5).g;
	// grime, condensation and algae: heavier low down and along each pane's lower rim
	float low = 1.0 - smoothstep(0.4, 3.2, UV.y + n * 1.2);
	float rim = 1.0 - smoothstep(lw, lw + 0.16, d);
	float grime = clamp(low * 0.75 + rim * 0.25 + smoothstep(0.62, 0.9, n2) * 0.35 + step(0.93, pane) * 0.3, 0.0, 1.0);
	vec3 glass = tint * mix(1.0, 0.86, pane);
	vec3 grime_col = mix(vec3(0.45, 0.52, 0.36), vec3(0.30, 0.38, 0.22), n2);
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.0);
	vec3 col = mix(glass, grime_col, grime * 0.8);
	float a = opacity * (0.55 + 0.45 * pane) + grime * 0.4 + fres * 0.25;
	// steel lattice
	col = mix(col, steel * (0.85 + 0.3 * n), bar);
	a = mix(a, 1.0, bar);
	ALBEDO = col;
	METALLIC = bar * 0.6;
	ROUGHNESS = mix(mix(0.06, 0.6, grime), 0.45, bar);
	SPECULAR = mix(0.6, 0.4, bar);
	ALPHA = clamp(a, 0.0, 1.0);
}
