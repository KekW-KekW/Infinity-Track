shader_type spatial;
// Boulders, stepping stones and the EXIT cliff: world-space triplanar rock, moss and leaf litter on the sheltered tops, dark wet
// stone close to the water. COLOR.rgb tints each rock.
uniform sampler2D rock_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_r : repeat_enable, filter_linear_mipmap;
uniform sampler2D turf_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float moss = 1.0;
uniform float wet_below = -0.05;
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
	vec3 p = wpos / 2.6;
	vec3 col = texture(rock_a, p.zy).rgb * w3.x + texture(rock_a, p.xz).rgb * w3.y + texture(rock_a, p.xy).rgb * w3.z;
	vec2 rx = texture(rock_n, p.zy).xy * 2.0 - 1.0;
	vec2 ry = texture(rock_n, p.xz).xy * 2.0 - 1.0;
	vec2 rz = texture(rock_n, p.xy).xy * 2.0 - 1.0;
	vec3 nw = normalize(N + (vec3(0.0, -rx.y, rx.x) * w3.x + vec3(ry.x, 0.0, -ry.y) * w3.y + vec3(rz.x, -rz.y, 0.0) * w3.z) * 1.15);
	float rough = texture(rock_r, p.xy + p.z).g;
	float m1 = texture(noise_tex, wpos.xz / 6.0 + wpos.y * 0.07).b;
	col *= mix(0.8, 1.12, m1) * COLOR.rgb * vec3(0.98, 1.0, 0.96);
	float mm = smoothstep(0.42, 0.82, nw.y + (m1 - 0.5) * 0.9) * moss;
	vec3 mosscol = texture(turf_a, wpos.xz / 2.0).rgb * vec3(0.78, 0.95, 0.55);
	col = mix(col, mosscol, mm * 0.9);
	float wet = 1.0 - smoothstep(wet_below, wet_below + 0.22, wpos.y);
	col *= mix(1.0, 0.6, wet);
	rough = mix(mix(rough, 0.95, mm), 0.2, wet);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
