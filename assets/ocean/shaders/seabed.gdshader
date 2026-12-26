shader_type spatial;
// Seabed and trench: rippled sand on the flats, layered rock on the slopes, encrusting algae on the rock, and small lights that live in
// the cracks of the trench. Vertex colour red forces rock.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "ocean_common.gdshaderinc"
uniform sampler2D rock_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sand_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sand_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D growth : repeat_enable, filter_linear_mipmap;
uniform float rock_bias = 0.0;
uniform float life = 1.0;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 n = normalize(wn);
	vec2 uv; vec3 t; vec3 b;
	box_uv(wp, n, uv, t, b);
	vec4 g1 = texture(grime, uv * 0.043);
	vec4 g2 = texture(grime, uv * 0.21 + 0.3);
	float steep = 1.0 - n.y;
	float rk = smoothstep(0.16, 0.34, steep + (g2.r - 0.5) * 0.30 + rock_bias + COLOR.r);
	// rock: the three projections blended so cliffs show no seam
	vec3 w = pow(abs(n), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec2 ux = vec2(wp.z, -wp.y) * 0.27;
	vec2 uy = wp.xz * 0.27;
	vec2 uz = vec2(wp.x, -wp.y) * 0.27;
	vec3 rc = texture(rock_a, ux).rgb * w.x + texture(rock_a, uy).rgb * w.y + texture(rock_a, uz).rgb * w.z;
	vec2 rx = texture(rock_n, ux).xy * 2.0 - 1.0;
	vec2 ry = texture(rock_n, uy).xy * 2.0 - 1.0;
	vec2 rz = texture(rock_n, uz).xy * 2.0 - 1.0;
	vec3 rn = vec3(0.0, rx.y, rx.x) * w.x + vec3(ry.x, 0.0, -ry.y) * w.y + vec3(rz.x, rz.y, 0.0) * w.z;
	rc *= mix(vec3(0.72, 0.90, 1.0), vec3(1.15, 1.0, 0.86), g1.g) * 1.7;
	// encrusting life on the rock: coralline pink, teal film, ochre sponge
	vec4 gr = texture(growth, uv * 0.23);
	float lf = smoothstep(0.50, 0.66, gr.r * 0.5 + g2.g * 0.5) * life;
	vec3 lc = mix(vec3(0.42, 0.15, 0.27), vec3(0.08, 0.33, 0.30), smoothstep(0.42, 0.56, g1.r));
	lc = mix(lc, vec3(0.52, 0.34, 0.10), smoothstep(0.58, 0.68, g1.b));
	rc = mix(rc, lc * (0.55 + 0.8 * texture(growth, uv * 0.9).b), lf * 0.72);
	// sand
	vec2 su = wp.xz * 0.16;
	vec3 sc = texture(sand_a, su).rgb * 1.35 * (0.74 + 0.5 * g1.r);
	vec2 sn = texture(sand_n, su).xy * 2.0 - 1.0;
	sc = mix(sc, vec3(0.20, 0.27, 0.22), smoothstep(0.55, 0.75, g2.b * 0.6 + g1.g * 0.5) * 0.55);
	vec3 col = mix(sc * vec3(0.92, 0.98, 1.0), rc, rk);
	float down = smoothstep(0.0, -5.0, wp.y);
	col *= mix(1.0, 0.62, down);
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.8, rk);
	SPECULAR = 0.3;
	// the small lights in the cracks
	vec4 sp = texture(growth, uv * 0.62 + 0.11);
	float spot = smoothstep(0.72, 0.95, sp.b) * smoothstep(0.60, 0.74, g2.a * 0.6 + gr.r * 0.45) * rk * (0.35 + 0.65 * down) * life;
	float beat = 0.55 + 0.45 * sin(TIME * 1.1 + g1.b * 40.0);
	vec3 bio = mix(vec3(0.10, 0.95, 0.85), vec3(0.95, 0.25, 0.85), smoothstep(0.48, 0.56, g1.a));
	EMISSION = caustics(wp, n) * (0.06 + col * 1.5) + bio * spot * beat * 1.6;
	vec3 sand_nrm = normalize(n + vec3(sn.x, 0.0, -sn.y) * 0.75);
	vec3 rock_nrm = normalize(n + rn * 1.25);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(sand_nrm, rock_nrm, rk)), 0.0)).xyz);
}
