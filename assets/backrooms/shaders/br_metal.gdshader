shader_type spatial;
// Backrooms Car steel: painted beams, pipes, frames, boxes and doors. The kit's vertex colour is the paint; the paint chips and
// streaks to rust in patches (rust_a / rust_n from the Lost City set), with grime in the low spots. World-projected (static parts)
// or object-projected (moving parts such as the EXIT door leaves).
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/backrooms/shaders/br_noise.gdshaderinc"

uniform sampler2D rust_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rust_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform float rust_amount : hint_range(0.0, 1.0) = 0.35;
uniform float metal = 0.6;
uniform float rough = 0.5;
uniform bool object_space = false;
uniform float world_scale = 1.0;

varying vec3 pp;
varying vec3 pn;

void vertex() {
	if (object_space) {
		pp = VERTEX;
		pn = NORMAL;
	} else {
		pp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz / world_scale;
		pn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	}
}

void fragment() {
	vec3 a = abs(normalize(pn));
	vec2 uv = a.y > a.x && a.y > a.z ? pp.xz : (a.x > a.z ? pp.zy : pp.xy);
	vec3 paint = COLOR.rgb * tint;
	float n = br_fbm(uv * 1.3 + pp.y * 0.2);
	float r = smoothstep(0.72 - rust_amount * 0.3, 0.78 - rust_amount * 0.3, n + 0.12 * texture(grime, uv * 0.5).r);
	vec3 rt = texture(rust_a, uv * 0.6).rgb;
	float g = texture(grime, uv * 0.31).g;
	vec3 col = mix(paint * (0.86 + 0.2 * n), rt * 0.85, r);
	col *= 0.82 + 0.22 * g;
	ALBEDO = col;
	METALLIC = mix(metal, 0.15, r);
	ROUGHNESS = mix(rough + 0.15 * (1.0 - g), 0.88, r);
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), texture(rust_n, uv * 0.6).rgb, r * 0.9);
}
