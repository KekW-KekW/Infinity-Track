shader_type spatial;
// Circuit grounds: mown grass, gravel traps and paved paddock. Vertex colour: R gravel, G mown stripes, B paving, A occlusion.
// UV = metres (x across, y along) for the mowing pattern.
uniform sampler2D grass_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grass_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D pave_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D pave_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D pen : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec2 p = wp.xz;
	vec4 m1 = texture(grime, p * 0.0065);
	vec4 m2 = texture(grime, p.yx * 0.041 + 0.2);
	vec4 m3 = texture(grime, p * 0.31);
	vec3 c1 = texture(grass_a, p * 0.28).rgb;
	vec3 c2 = texture(grass_a, vec2(-p.y, p.x) * 0.095 + 0.4).rgb;
	vec3 col = mix(c1, c2, 0.4) * mix(vec3(0.82, 0.78, 0.86), vec3(1.22, 1.00, 0.90), m1.r);
	vec2 nm = texture(grass_n, p * 0.28).xy * 2.0 - 1.0;
	// Mower stripes: the grass leans one way, then the other.
	float st = smoothstep(0.46, 0.54, abs(fract(UV.y / 11.0) - 0.5) * 2.0);
	col *= mix(1.0, mix(0.78, 1.20, st), COLOR.g);
	col = mix(col, col * vec3(1.25, 0.95, 0.55), smoothstep(0.58, 0.78, m2.g) * 0.5);
	float rough = 0.92;
	float gr = smoothstep(0.42, 0.58, COLOR.r + (m3.g - 0.5) * 0.5 + (m2.r - 0.5) * 0.25);
	// Raked lines in the gravel.
	vec3 gv = texture(gravel_a, p * 0.42).rgb * (0.84 + 0.22 * sin(UV.x * 7.0 + m2.g * 5.0));
	col = mix(col, gv, gr);
	nm = mix(nm, texture(gravel_n, p * 0.42).xy * 2.0 - 1.0, gr);
	float edge = gr * (1.0 - smoothstep(0.58, 0.75, COLOR.r + (m3.g - 0.5) * 0.5 + (m2.r - 0.5) * 0.25));
	col *= 1.0 - 0.45 * edge;
	float pv = smoothstep(0.45, 0.55, COLOR.b + (m3.r - 0.5) * 0.12);
	vec3 pc = texture(pave_a, p * 0.21).rgb * 1.9 * (0.75 + 0.45 * m2.g);
	vec2 slab = abs(fract(p / 4.0) - 0.5) * 4.0;
	float joint = smoothstep(1.965, 1.985, max(slab.x, slab.y));
	pc *= 1.0 - 0.6 * joint;
	col = mix(col, pc, pv);
	nm = mix(nm, (texture(pave_n, p * 0.21).xy * 2.0 - 1.0) * 0.7, pv);
	rough = mix(rough, 0.72, pv);
	vec3 pn = texture(pen, p * 0.17).rgb;
	col *= 1.0 - (pn.b * 0.22 + pn.g * 0.18);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.4;
	vec3 n = normalize(wn + vec3(nm.x, 0.0, -nm.y) * 0.8);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
