shader_type spatial;
// Sunken catwalk grating: round-ended slots that are really open up close, with rust, weed and silt caught in the bars.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "ocean_common.gdshaderinc"
uniform sampler2D tex_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rust_a : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D growth : repeat_enable, filter_linear_mipmap;
uniform vec2 cell = vec2(0.56, 0.17);
uniform vec2 slot = vec2(0.22, 0.052);
uniform float open_range = 26.0;
varying vec3 wp;
varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize(MODEL_NORMAL_MATRIX * NORMAL); }
float sd(vec2 p) {
	p.x += step(0.5, fract(p.y / (cell.y * 2.0) + 0.25)) * cell.x * 0.5;
	vec2 q = abs(mod(p + cell * 0.5, cell) - cell * 0.5);
	return length(vec2(max(q.x - (slot.x - slot.y), 0.0), q.y)) - slot.y;
}
void fragment() {
	vec2 uv = UV;
	float d = sd(uv);
	vec4 g = texture(grime, wp.xz * 0.13);
	vec4 gr = texture(growth, wp.xz * 0.4);
	float weed = smoothstep(0.50, 0.62, gr.r * 0.55 + g.b * 0.5);
	float dist = length(wp - CAMERA_POSITION_WORLD);
	if (dist < open_range && d < 0.0 && weed < 0.75) { discard; }
	float w = max(fwidth(d), 0.001);
	float steel = max(smoothstep(-w, w, d), weed);
	vec4 g2 = texture(grime, wp.xz * 0.61 + 0.4);
	vec3 col = texture(tex_a, wp.xz * 0.7).rgb * COLOR.rgb * (0.55 + 0.7 * g.r);
	col = mix(col, texture(rust_a, wp.xz * 0.8).rgb * vec3(1.15, 0.75, 0.55), smoothstep(0.40, 0.54, g.g * 0.6 + g2.r * 0.4));
	col *= 0.45 + 0.55 * smoothstep(0.0, 0.028, d + weed);
	col = mix(col, mix(vec3(0.08, 0.17, 0.09), vec3(0.24, 0.31, 0.15), g2.g), weed * 0.85);
	ALBEDO = mix(vec3(0.02, 0.03, 0.035), col, steel);
	METALLIC = 0.35 * steel * (1.0 - weed);
	ROUGHNESS = 0.65;
	vec3 n = normalize(wn) * (FRONT_FACING ? 1.0 : -1.0);
	EMISSION = caustics(wp, n) * (0.08 + col * 2.0) * steel;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
