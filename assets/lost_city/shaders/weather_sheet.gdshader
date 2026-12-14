shader_type spatial;
// Weathered surface for every solid thing in the Lost City: one tiling texture picked by the dominant axis (world metres, or UV),
// plus drip streaks, grime, moss on ledges and rust that eats into paint with a dark inked rim.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D tex_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform sampler2D rust_a : source_color, repeat_enable, filter_linear_mipmap;
uniform float scale = 0.4;
uniform bool use_uv = false;
uniform float normal_strength = 1.0;
uniform float rust_amount = 0.0;
uniform float streak_amount = 0.5;
uniform float grime_amount = 0.5;
uniform float moss_amount = 0.2;
uniform float metal = 0.0;
uniform float rough_mult = 1.0;
uniform vec3 rust_tint = vec3(0.85);
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(FRONT_FACING ? wn : -wn);
	vec3 a = abs(n);
	vec2 uv;
	vec3 t;
	vec3 b;
	if (a.y > a.x && a.y > a.z) { uv = wp.xz; t = vec3(1.0, 0.0, 0.0); b = vec3(0.0, 0.0, -1.0); }
	else if (a.x > a.z) { uv = vec2(wp.z, -wp.y); t = vec3(0.0, 0.0, 1.0); b = vec3(0.0, 1.0, 0.0); }
	else { uv = vec2(wp.x, -wp.y); t = vec3(1.0, 0.0, 0.0); b = vec3(0.0, 1.0, 0.0); }
	vec2 guv = uv;
	if (use_uv) {
		uv = UV;
		vec3 p1 = dFdx(wp);
		vec3 p2 = dFdy(wp);
		vec2 u1 = dFdx(UV);
		vec2 u2 = dFdy(UV);
		float det = u1.x * u2.y - u2.x * u1.y;
		t = (p1 * u2.y - p2 * u1.y) * sign(det);
		b = -(p2 * u1.x - p1 * u2.x) * sign(det);
		t = t / max(length(t), 1e-6);
		b = b / max(length(b), 1e-6);
	}
	vec4 tx = texture(tex_a, uv * scale);
	vec2 nm = texture(tex_n, uv * scale).xy * 2.0 - 1.0;
	vec4 g1 = texture(grime, guv * 0.071);
	vec4 g2 = texture(grime, guv * 0.29 + 0.37);
	float st = texture(grime, guv * vec2(0.22, 0.05)).b;
	vec3 col = tx.rgb * COLOR.rgb;
	float rough = tx.a * rough_mult;
	float met = metal;
	// Rust breaking through, worst where the vertex alpha says so.
	float rmask = g2.g * 0.55 + g1.r * 0.3 + st * 0.3 + g2.a * 0.12;
	float rth = 1.0 - rust_amount * mix(0.6, 1.15, COLOR.a);
	float rust = rust_amount > 0.0 ? smoothstep(rth, rth + 0.035, rmask) : 0.0;
	float rim = rust_amount > 0.0 ? smoothstep(rth - 0.035, rth, rmask) * (1.0 - rust) : 0.0;
	col = mix(col, texture(rust_a, uv * 0.5).rgb * rust_tint, rust);
	col *= 1.0 - 0.5 * rim;
	rough = mix(rough, 0.92, rust);
	met *= 1.0 - rust;
	float wall = 1.0 - smoothstep(0.35, 0.7, a.y);
	col *= 1.0 - streak_amount * wall * smoothstep(0.5, 0.78, st) * 0.65;
	col *= mix(1.0, 0.55 + 0.75 * g1.r, grime_amount);
	float moss = smoothstep(0.62, 0.74, g1.g * 0.6 + g2.r * 0.45 + n.y * 0.16 - 0.1) * moss_amount;
	col = mix(col, vec3(0.17, 0.2, 0.06) * (0.6 + 0.9 * g2.a), moss);
	rough = mix(rough, 0.95, moss);
	ALBEDO = col;
	ROUGHNESS = clamp(rough - smoothstep(0.6, 0.95, n.y) * 0.12, 0.05, 1.0);
	METALLIC = met;
	SPECULAR = 0.4;
	vec3 wnn = normalize(n + (t * nm.x + b * nm.y) * normal_strength);
	NORMAL = normalize((VIEW_MATRIX * vec4(wnn, 0.0)).xyz);
}
