shader_type spatial;
// Woods Car pond: dark still water with slow ripple rings, sky sheen at grazing angles and a soft edge.
render_mode blend_mix, cull_back, depth_draw_opaque, specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.05, 0.1, 0.09);
uniform vec3 sheen : source_color = vec3(0.5, 0.66, 0.7);

varying vec3 wp;

float hash(vec2 p) {
	p = fract(p * vec2(0.3183099, 0.3678794) + vec2(0.71, 0.113));
	p *= 17.0;
	return fract(p.x * p.y * (p.x + p.y));
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wp.xz;
	float t = TIME * 0.35;
	float h1 = vnoise(p * 1.7 + vec2(t, t * 0.6));
	float h2 = vnoise(p * 3.9 - vec2(t * 0.8, t));
	vec2 e = vec2(0.12, 0.0);
	float dx = (vnoise((p + e.xy) * 1.7 + vec2(t, t * 0.6)) - h1) + 0.5 * (vnoise((p + e.xy) * 3.9 - vec2(t * 0.8, t)) - h2);
	float dz = (vnoise((p + e.yx) * 1.7 + vec2(t, t * 0.6)) - h1) + 0.5 * (vnoise((p + e.yx) * 3.9 - vec2(t * 0.8, t)) - h2);
	vec3 wn = normalize(vec3(-dx * 1.4, 1.0, -dz * 1.4));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(deep, sheen, fres * 0.7);
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
	METALLIC = 0.0;
	ALPHA = mix(0.78, 0.96, fres) * smoothstep(0.0, 0.25, UV.x);
}
