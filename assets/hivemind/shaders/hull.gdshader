shader_type spatial;
// Old riveted train steel: flaking paint over rust, drips, pen-drawn cracks and hatching. World-space, picked by dominant axis.
// Vertex colour tints, vertex alpha raises the rust.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D tex_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rust_a : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform sampler2D pen : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float scale = 0.5;
uniform float rust_amount = 0.36;
uniform float metal = 0.35;
uniform float rough_mult = 0.8;
uniform float pen_amount = 0.8;
uniform float normal_strength = 1.0;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 n = normalize(wn);
	vec3 a = abs(n);
	vec2 uv;
	vec3 t;
	vec3 b;
	if (a.y > a.x && a.y > a.z) { uv = wp.xz; t = vec3(1.0, 0.0, 0.0); b = vec3(0.0, 0.0, -1.0); }
	else if (a.x > a.z) { uv = vec2(wp.z, -wp.y); t = vec3(0.0, 0.0, 1.0); b = vec3(0.0, 1.0, 0.0); }
	else { uv = vec2(wp.x, -wp.y); t = vec3(1.0, 0.0, 0.0); b = vec3(0.0, 1.0, 0.0); }
	vec4 tx = texture(tex_a, uv * scale);
	vec2 nm = texture(tex_n, uv * scale).xy * 2.0 - 1.0;
	vec4 g1 = texture(grime, uv * 0.071);
	vec4 g2 = texture(grime, uv * 0.29 + 0.37);
	float st = texture(grime, uv * vec2(0.22, 0.05)).b;
	vec3 pn = texture(pen, uv * 0.36 + 0.13).rgb;
	vec3 col = tx.rgb * COLOR.rgb;
	float rmask = g2.g * 0.55 + g1.r * 0.3 + st * mix(0.12, 0.3, COLOR.a) + g2.a * 0.12;
	float rth = 1.0 - rust_amount * mix(0.6, 1.2, COLOR.a);
	float rust = smoothstep(rth, rth + 0.04, rmask);
	float rimr = smoothstep(rth - 0.04, rth, rmask) * (1.0 - rust);
	vec3 rc = texture(rust_a, uv * 0.5).rgb * vec3(1.15, 0.8, 0.62);
	col = mix(col, rc, rust * 0.9);
	col *= 1.0 - 0.55 * rimr;
	float wall = 1.0 - smoothstep(0.35, 0.7, a.y);
	col *= 1.0 - wall * smoothstep(0.5, 0.78, st) * 0.4;
	col = mix(col, col * vec3(1.15, 0.72, 0.5), wall * smoothstep(0.62, 0.85, st) * 0.6);
	col *= 0.6 + 0.65 * g1.r;
	col *= 1.0 - pen_amount * (pn.r * 0.75 + pn.b * 0.5) * 0.9;
	col *= 1.0 - pen_amount * pn.g * 0.6;
	ALBEDO = col;
	METALLIC = metal * (1.0 - rust);
	ROUGHNESS = clamp(mix(tx.a * rough_mult, 0.92, rust), 0.2, 1.0);
	SPECULAR = 0.45;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + (t * nm.x + b * nm.y) * normal_strength), 0.0)).xyz);
}
