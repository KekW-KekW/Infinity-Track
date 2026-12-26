shader_type spatial;
// Crimson velvet drapery: dark core, bright sheen at grazing angles, soft pile noise. The folds are real geometry.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec3 col : source_color = vec3(0.42, 0.03, 0.05);
uniform vec3 sheen_col : source_color = vec3(0.95, 0.32, 0.34);
uniform float sheen = 0.55;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float n = vnoise(UV * vec2(90.0, 160.0)) * 0.5 + vnoise(UV * 18.0) * 0.5;
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.2);
	vec3 c = col * COLOR.rgb * (0.82 + 0.25 * n);
	ALBEDO = c * (1.0 - fres * 0.3);
	EMISSION = vec3(0.0);
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
	BACKLIGHT = c * 0.25;
	// velvet: sheen added as light-independent rim (kept small) plus lit rim through ALBEDO boost
	ALBEDO += sheen_col * fres * sheen * 0.35;
}
