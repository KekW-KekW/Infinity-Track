shader_type spatial;
// Every solid surface of the Broken Car: one tiling texture picked by the dominant axis, rust eating through the paint, drips,
// pen hatching, hoar frost creeping over it and snow lying on whatever faces up.
// Vertex colour tints, vertex alpha raises the rust. local_space = true for things that move (the city outside).
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D tex_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rust_a : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform sampler2D pen : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool local_space = false;
uniform float scale = 0.5;
uniform float rust_amount = 0.2;
uniform float metal = 0.3;
uniform float rough_mult = 0.9;
uniform float pen_amount = 0.8;
uniform float normal_strength = 1.0;
uniform float snow = 0.8;
uniform float frost = 0.4;
uniform float streaks = 0.5;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = local_space ? VERTEX : (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = local_space ? NORMAL : normalize(MODEL_NORMAL_MATRIX * NORMAL);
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
	vec3 col = tx.rgb * COLOR.rgb;
	float rmask = g2.g * 0.55 + g1.r * 0.3 + st * mix(0.12, 0.3, COLOR.a) + g2.a * 0.12;
	float rth = 1.0 - rust_amount * mix(0.6, 1.2, COLOR.a);
	float rust = rust_amount > 0.0 ? smoothstep(rth, rth + 0.04, rmask) : 0.0;
	float rimr = rust_amount > 0.0 ? smoothstep(rth - 0.04, rth, rmask) * (1.0 - rust) : 0.0;
	col = mix(col, texture(rust_a, uv * 0.5).rgb * vec3(1.25, 0.85, 0.65), rust * 0.92);
	col *= 1.0 - 0.6 * rimr;
	float wall = 1.0 - smoothstep(0.35, 0.7, a.y);
	col *= 1.0 - wall * streaks * smoothstep(0.5, 0.78, st) * 0.8;
	if (rust_amount > 0.0) { col = mix(col, col * vec3(1.2, 0.74, 0.5), wall * smoothstep(0.6, 0.85, st) * 0.7); }
	col *= 0.62 + 0.62 * g1.r;
	// drawn hatching and cracks
	if (pen_amount > 0.0) {
		vec3 pn = texture(pen, uv * 0.36 + 0.13).rgb;
		col *= 1.0 - pen_amount * (pn.r * 0.75 + pn.b * 0.5) * 0.9;
		col *= 1.0 - pen_amount * pn.g * 0.6;
	}
	float rough = mix(tx.a * rough_mult, 0.92, rust);
	float met = metal * (1.0 - rust);
	// hoar frost: feathery patches with a bright edge
	vec4 g3 = texture(grime, uv * 0.83 + 0.11);
	float fm = g1.g * 0.5 + g2.b * 0.3 + g3.r * 0.28;
	float fth = 1.0 - frost * 0.72;
	float fr = smoothstep(fth, fth + 0.16, fm) * step(0.001, frost);
	float fe = smoothstep(fth - 0.03, fth, fm) * (1.0 - smoothstep(fth, fth + 0.05, fm));
	vec3 fc = mix(vec3(0.50, 0.62, 0.72), vec3(0.80, 0.89, 0.95), g3.a);
	col = mix(col, fc, fr * 0.62 + fe * 0.25 * step(0.001, frost));
	rough = mix(rough, 0.55, fr * 0.6);
	// settled snow
	float sm = smoothstep(0.42, 0.75, n.y + (g2.r - 0.5) * 0.35) * smoothstep(1.0 - snow, 1.08 - snow, g1.r * 0.5 + g2.g * 0.35 + g3.b * 0.25);
	sm *= step(0.001, snow);
	vec3 sc = mix(vec3(0.66, 0.78, 0.89), vec3(0.93, 0.965, 1.0), smoothstep(0.2, 0.7, sm * 0.6 + g3.r * 0.5));
	col = mix(col, sc, sm);
	ALBEDO = col;
	METALLIC = met * (1.0 - max(sm, fr * 0.7));
	ROUGHNESS = clamp(mix(rough, 0.85, sm), 0.15, 1.0);
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * (local_space ? MODEL_MATRIX : mat4(1.0)) * vec4(normalize(n + (t * nm.x + b * nm.y) * normal_strength * (1.0 - sm * 0.8)), 0.0)).xyz);
}
