shader_type spatial;
// The treasure chests: their own painted texture, darkened by grain and grime, weed creeping up from the sand, silt on the lid.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "ocean_common.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D wood_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D growth : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
varying vec3 wn;
varying vec3 lp;
varying vec3 ln;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	lp = VERTEX * length(MODEL_MATRIX[0].xyz);
	ln = NORMAL;
}
void fragment() {
	vec3 n = normalize(wn);
	vec2 uv; vec3 t; vec3 b;
	box_uv(lp, normalize(ln), uv, t, b);
	vec3 paint = texture(albedo_tex, UV).rgb;
	float g1 = texture(grime, uv * 0.35 + wp.x * 0.1).r;
	float g2 = texture(grime, uv * 1.3).g;
	float grain = dot(texture(wood_a, uv * 1.1).rgb, vec3(0.5));
	float gold = smoothstep(0.42, 0.62, paint.g); // the pale parts are the metal bands
	vec3 col = paint * 1.5 * mix(0.25 + 1.5 * grain, 0.75 + 0.5 * g2, gold) * (0.45 + 0.75 * g1);
	float low = 1.0 - smoothstep(0.1, 0.9, lp.y);
	float f = smoothstep(0.62, 0.80, texture(growth, uv * 0.7).r * 0.5 + g2 * 0.3 + low * 0.35 + g1 * 0.12);
	col = mix(col, mix(vec3(0.06, 0.15, 0.08), vec3(0.22, 0.31, 0.14), g2), f * 0.85);
	float ba = texture(growth, uv * 1.6 + 0.5).g * smoothstep(0.5, 0.75, f * 0.6 + g1 * 0.45);
	col = mix(col, vec3(0.60, 0.58, 0.52), clamp(ba * 1.3, 0.0, 1.0));
	float silt = smoothstep(0.55, 0.9, n.y) * smoothstep(0.42, 0.62, g1 * 0.6 + g2 * 0.4);
	col = mix(col, vec3(0.42, 0.42, 0.36), silt * 0.7);
	ALBEDO = col;
	METALLIC = gold * 0.6 * (1.0 - f) * (1.0 - silt);
	ROUGHNESS = mix(0.8, 0.45, gold * (1.0 - f));
	EMISSION = caustics(wp, n) * (0.08 + col * 1.6) + paint * vec3(1.0, 0.8, 0.5) * 0.06 * (1.0 - f);
}
