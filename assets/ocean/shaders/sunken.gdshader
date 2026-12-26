shader_type spatial;
// Every built surface of the Ocean car: painted steel, old wood, bone and bronze after years under water. Rust eats the paint,
// biofilm creeps up from the seabed, barnacles cluster in it, silt settles on whatever faces up, and the light nets play over all of it.
// Vertex colour tints, vertex alpha raises the rust. plate = 1 lays the project's techno panels over it, with their neon lines still lit.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "ocean_common.gdshaderinc"
uniform sampler2D tex_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rust_a : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D growth : repeat_enable, filter_linear_mipmap;
uniform sampler2D pen : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D techno : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool local_space = false;
uniform float scale = 0.5;
uniform float rust_amount = 0.3;
uniform float metal = 0.3;
uniform float rough_mult = 0.8;
uniform float pen_amount = 0.6;
uniform float normal_strength = 1.0;
uniform float film = 0.5;
uniform float silt = 0.6;
uniform float barnacles = 0.5;
uniform float bright = 1.0;
uniform float plate = 0.0;
uniform float plate_scale = 0.25;
uniform float plate_glow = 1.0;
varying vec3 wp;
varying vec3 wn;
varying vec3 lp;
varying vec3 ln;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	lp = local_space ? VERTEX : wp;
	ln = local_space ? NORMAL : wn;
}
void fragment() {
	vec3 n = normalize(wn);
	vec3 m = normalize(ln);
	vec2 uv; vec3 t; vec3 b;
	box_uv(lp, m, uv, t, b);
	vec4 tx = texture(tex_a, uv * scale);
	vec2 nm = texture(tex_n, uv * scale).xy * 2.0 - 1.0;
	vec4 g1 = texture(grime, uv * 0.071);
	vec4 g2 = texture(grime, uv * 0.29 + 0.37);
	float st = texture(grime, uv * vec2(0.22, 0.05)).b;
	vec3 col = tx.rgb * COLOR.rgb * bright;
	vec3 glow = vec3(0.0);
	if (plate > 0.0) {
		vec3 tp = texture(techno, uv * plate_scale).rgb;
		float hi = max(tp.r, max(tp.g, tp.b));
		float lo = min(tp.r, min(tp.g, tp.b));
		float neon = smoothstep(0.30, 0.62, hi - lo);
		col = mix(col, col * (0.35 + 2.9 * dot(tp, vec3(0.333))), plate * (1.0 - neon));
		float dead = smoothstep(0.44, 0.56, texture(grime, uv * 0.047 + 0.6).g + 0.06 * sin(TIME * 9.0 + g1.r * 60.0) * step(0.5, g1.g));
		glow = tp * neon * plate_glow * plate * mix(0.08, 1.0, dead);
	}
	float rmask = g2.g * 0.55 + g1.r * 0.3 + st * mix(0.12, 0.3, COLOR.a) + g2.a * 0.12;
	float rth = 1.0 - rust_amount * mix(0.6, 1.2, COLOR.a);
	float on = step(0.001, rust_amount);
	float rust = smoothstep(rth, rth + 0.05, rmask) * on;
	float rimr = smoothstep(rth - 0.04, rth, rmask) * (1.0 - rust) * on;
	col = mix(col, texture(rust_a, uv * 0.5).rgb * vec3(1.25, 0.80, 0.60), rust * 0.9);
	col *= 1.0 - 0.55 * rimr;
	float wall = 1.0 - smoothstep(0.35, 0.7, abs(m.y));
	col *= 1.0 - wall * 0.5 * smoothstep(0.5, 0.78, st);
	col = mix(col, col * vec3(1.2, 0.72, 0.5), wall * smoothstep(0.6, 0.85, st) * 0.6 * on);
	col *= 0.62 + 0.62 * g1.r;
	vec3 pn = texture(pen, uv * 0.36 + 0.13).rgb;
	col *= 1.0 - pen_amount * (pn.r * 0.75 + pn.b * 0.5) * 0.9;
	col *= 1.0 - pen_amount * pn.g * 0.6;
	float rough = mix(tx.a * rough_mult, 0.9, rust);
	float met = metal * (1.0 - rust);
	// biofilm: thick near the seabed, patchy higher up, brown-green to teal
	vec4 gr = texture(growth, uv * 0.31);
	vec4 gr2 = texture(growth, uv * 1.15 + 0.2);
	float low = 1.0 - smoothstep(-0.5, 5.5, wp.y);
	float fm = gr.r * 0.5 + g2.b * 0.32 + gr2.r * 0.22 + low * 0.30 + max(n.y, 0.0) * 0.1;
	float fth = 1.12 - film * 0.62;
	float f = smoothstep(fth, fth + 0.2, fm) * step(0.001, film);
	vec3 fc = mix(vec3(0.07, 0.15, 0.08), vec3(0.22, 0.32, 0.14), gr2.r);
	fc = mix(fc, vec3(0.06, 0.27, 0.25), smoothstep(0.45, 0.6, g1.g));
	fc = mix(fc, vec3(0.36, 0.14, 0.24), smoothstep(0.60, 0.68, g1.a) * 0.7);
	col = mix(col, fc, f * 0.82);
	glow *= 1.0 - f * 0.9;
	rough = mix(rough, 0.95, f);
	met *= 1.0 - f;
	// barnacles sit where the film is
	float ba = texture(growth, uv * 0.85 + 0.5).g * smoothstep(0.62, 0.74, g2.r * 0.5 + fm * 0.5) * step(0.001, barnacles) * barnacles;
	col = mix(col, vec3(0.62, 0.60, 0.54) * (0.6 + 0.6 * g2.g), clamp(ba * 1.5, 0.0, 1.0));
	// settled silt
	float sm = smoothstep(0.45, 0.8, n.y + (g2.r - 0.5) * 0.4) * smoothstep(1.0 - silt, 1.12 - silt, g1.r * 0.5 + g2.g * 0.35 + gr.r * 0.25) * step(0.001, silt);
	col = mix(col, vec3(0.42, 0.42, 0.36) * (0.75 + 0.5 * g2.b), sm * 0.85);
	glow *= 1.0 - sm;
	ALBEDO = col;
	METALLIC = met * (1.0 - sm);
	ROUGHNESS = clamp(mix(rough, 0.95, sm), 0.2, 1.0);
	SPECULAR = 0.4;
	EMISSION = glow + caustics(wp, n) * (0.07 + col * 2.1);
	float e = 0.004;
	vec2 bn = vec2(texture(growth, (uv + vec2(e, 0.0)) * 0.85 + 0.5).g, texture(growth, (uv + vec2(0.0, e)) * 0.85 + 0.5).g) - texture(growth, uv * 0.85 + 0.5).g;
	nm -= bn * clamp(ba * 3.0, 0.0, 1.0) * 2.2;
	NORMAL = normalize((VIEW_MATRIX * (local_space ? MODEL_MATRIX : mat4(1.0)) * vec4(normalize(m + (t * nm.x + b * nm.y) * normal_strength * (1.0 - sm * 0.7)), 0.0)).xyz);
}
