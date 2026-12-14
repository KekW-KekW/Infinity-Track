shader_type spatial;
// Stony corals, sponges and spore pods. Vertex alpha = growing tip (paler, and glowing on the bioluminescent ones).
// maze = 1 carves the winding grooves of brain coral, polyps the dotted skin of the branching ones.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "ocean_common.gdshaderinc"
uniform sampler2D growth : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float maze = 0.0;
uniform float polyps = 1.0;
uniform float glow = 0.0;
uniform float glow_power = 2.0;
uniform float pale = 0.5;
varying vec3 wp;
varying vec3 wn;
varying vec3 lp;
varying vec3 ln;
varying float seed;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	lp = VERTEX * length(MODEL_MATRIX[1].xyz);
	ln = NORMAL;
	seed = MODEL_MATRIX[3].x * 1.7 + MODEL_MATRIX[3].z * 2.3;
}
void fragment() {
	vec3 n = normalize(wn) * (FRONT_FACING ? 1.0 : -1.0);
	vec2 uv; vec3 t; vec3 b;
	box_uv(lp, normalize(ln), uv, t, b);
	vec3 col = COLOR.rgb;
	float g = texture(grime, uv * 0.5 + seed).g;
	col *= 0.6 + 0.8 * g;
	float tip = COLOR.a;
	col = mix(col, vec3(1.0, 0.96, 0.9), tip * tip * pale);
	float po = texture(growth, uv * 1.6).b * polyps;
	col *= 0.78 + 0.55 * po;
	float mz = texture(growth, uv * 0.55 + seed).a;
	if (maze > 0.0) { col = mix(col * 0.35, col * 1.25, smoothstep(0.2, 0.62, mz)); }
	ALBEDO = col;
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	float beat = 0.62 + 0.38 * sin(TIME * 1.2 + seed * 3.0);
	EMISSION = caustics(wp, n) * (0.05 + col * 1.5) + COLOR.rgb * COLOR.rgb * glow * pow(tip, glow_power) * beat + col * 0.05;
	float e = 0.006;
	vec2 gp = vec2(texture(growth, (uv + vec2(e, 0.0)) * 1.6).b, texture(growth, (uv + vec2(0.0, e)) * 1.6).b) - texture(growth, uv * 1.6).b;
	vec2 gm = vec2(texture(growth, (uv + vec2(e, 0.0)) * 0.55 + seed).a, texture(growth, (uv + vec2(0.0, e)) * 0.55 + seed).a) - mz;
	vec3 bump = normalize(normalize(ln) - (t * gp.x - b * gp.y) * polyps * 1.4 - (t * gm.x - b * gm.y) * maze * 3.0);
	vec3 wb = normalize(MODEL_NORMAL_MATRIX * bump) * (FRONT_FACING ? 1.0 : -1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(wb, 0.0)).xyz);
}
