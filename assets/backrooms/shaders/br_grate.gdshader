shader_type spatial;
// Backrooms Car floor grate: steel slats across the channel over a dark drain, rust in the gaps and on worn edges. World metres;
// `along_z` = the channel runs along z (slats across x) or along x.
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/backrooms/shaders/br_noise.gdshaderinc"

uniform sampler2D rust : source_color, repeat_enable, filter_linear_mipmap;
uniform bool along_z = true;
uniform float pitch = 0.075;
uniform float slat = 0.42;
uniform vec3 steel : source_color = vec3(0.34, 0.34, 0.33);
uniform float world_scale = 1.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wp.xz / world_scale;
	float s = along_z ? p.y : p.x;
	float q = fract(s / pitch);
	float d = abs(q - 0.5) * 2.0;
	float aa = fwidth(s / pitch) * 2.0;
	float on = 1.0 - smoothstep(slat - aa, slat + aa, d);
	vec3 rt = texture(rust, p * 0.7).rgb;
	float rn = br_fbm(p * 1.6);
	vec3 metal = mix(steel * (0.8 + 0.3 * rn), rt * 0.8, smoothstep(0.45, 0.75, rn) * 0.7);
	float edge = smoothstep(slat - 0.2, slat, d);
	metal *= 1.0 - edge * 0.35;
	vec3 pit = vec3(0.02, 0.018, 0.014) + rt * 0.03;
	ALBEDO = mix(pit, metal, on);
	METALLIC = on * mix(0.75, 0.2, smoothstep(0.45, 0.75, rn));
	ROUGHNESS = mix(1.0, mix(0.42, 0.85, rn), on);
	NORMAL_MAP = normalize(vec3((along_z ? vec2(0.0, 1.0) : vec2(1.0, 0.0)) * (q - 0.5) * on * 1.4, 1.0)) * 0.5 + 0.5;
}
