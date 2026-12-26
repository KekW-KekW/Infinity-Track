shader_type spatial;
// Boulders and cliffs: world-space triplanar rock, moss on the sheltered tops, a dark wet weed band at the water line.
uniform sampler2D rock_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_r : repeat_enable, filter_linear_mipmap;
uniform sampler2D turf_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D foam_tex : repeat_enable, filter_linear_mipmap;
uniform float water_y = -0.12;
uniform float moss = 1.0;
varying vec3 wpos;
varying vec3 wn;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}
void fragment() {
	vec3 N = normalize(wn);
	vec3 w3 = pow(abs(N), vec3(5.0));
	w3 /= w3.x + w3.y + w3.z;
	vec3 p = wpos / 3.0;
	vec3 col = texture(rock_a, p.zy).rgb * w3.x + texture(rock_a, p.xz).rgb * w3.y + texture(rock_a, p.xy).rgb * w3.z;
	vec2 rx = texture(rock_n, p.zy).xy * 2.0 - 1.0;
	vec2 ry = texture(rock_n, p.xz).xy * 2.0 - 1.0;
	vec2 rz = texture(rock_n, p.xy).xy * 2.0 - 1.0;
	vec3 nw = normalize(N + (vec3(0.0, -rx.y, rx.x) * w3.x + vec3(ry.x, 0.0, -ry.y) * w3.y + vec3(rz.x, -rz.y, 0.0) * w3.z) * 1.15);
	float rough = texture(rock_r, p.xy + p.z).g;
	float m1 = texture(foam_tex, wpos.xz / 8.0 + wpos.y * 0.05).b;
	col *= mix(0.78, 1.15, m1) * COLOR.rgb;
	float above = wpos.y - water_y;
	float mm = smoothstep(0.45, 0.85, nw.y + (m1 - 0.5) * 0.9) * moss * smoothstep(0.35, 1.1, above);
	col = mix(col, texture(turf_a, wpos.xz / 2.2).rgb * vec3(0.75, 0.95, 0.55), mm * 0.85);
	float weed = 1.0 - smoothstep(0.02, 0.30 + m1 * 0.15, above);
	col = mix(col, col * vec3(0.34, 0.42, 0.28), weed);
	rough = mix(mix(rough, 0.95, mm), 0.22, weed);
	float vd = -above;
	vec2 cu = wpos.xz / 3.1 + wpos.y * 0.2;
	float ca = min(texture(foam_tex, cu + TIME * vec2(0.021, 0.013)).g, texture(foam_tex, cu * 1.31 - TIME * vec2(0.017, 0.022) + 0.4).g);
	col *= 1.0 + smoothstep(0.0, 0.1, vd) * pow(ca, 1.6) * 3.0;
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
