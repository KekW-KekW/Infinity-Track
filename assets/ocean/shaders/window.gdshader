shader_type spatial;
// Reinforced viewing glass: nearly clear in the middle, weed and scale round the rim (vertex red = distance from the edge), a faint sheen.
render_mode cull_disabled, blend_mix, specular_schlick_ggx, depth_draw_never;
#include "ocean_common.gdshaderinc"
uniform sampler2D growth : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize(MODEL_NORMAL_MATRIX * NORMAL); }
void fragment() {
	vec2 uv = abs(wn.y) > 0.7 ? wp.xz : vec2(wp.x + wp.z, wp.y);
	float g = texture(growth, uv * 0.45).r * 0.6 + texture(grime, uv * 0.9).g * 0.45;
	float rim = smoothstep(0.42, 0.66, g * 0.8 + (0.42 - COLOR.r) * 0.75);
	float scr = smoothstep(0.64, 0.72, texture(grime, (uv * mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8))) * vec2(2.4, 0.14)).b);
	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
	ALBEDO = mix(vec3(0.20, 0.55, 0.62), mix(vec3(0.07, 0.15, 0.09), vec3(0.16, 0.27, 0.14), g), rim);
	ALPHA = clamp(0.05 + rim * 0.75 + scr * 0.10 + fres * 0.22, 0.0, 0.92);
	ROUGHNESS = mix(0.08, 0.8, rim);
	SPECULAR = 0.7;
	EMISSION = caustics(wp, wn) * 0.10;
}
