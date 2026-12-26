shader_type spatial;
// Baize: fine fibre noise, darker toward the rail, with the table's printed layout (gold / white / red / black ink) taken from a
// texture drawn at load time. UV 0..1 covers the layout rectangle.
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 felt_col : source_color = vec3(0.03, 0.27, 0.14);
uniform sampler2D print_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float has_print = 1.0;
uniform vec2 fibre_scale = vec2(900.0, 900.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float n = vnoise(UV * fibre_scale) * 0.5 + vnoise(UV * fibre_scale * 0.13) * 0.5;
	vec3 col = felt_col * (0.82 + 0.3 * n);
	vec2 e = min(UV, 1.0 - UV);
	col *= 0.82 + 0.18 * smoothstep(0.0, 0.08, min(e.x, e.y));
	if (has_print > 0.5) {
		vec4 pr = texture(print_tex, UV);
		col = mix(col, pr.rgb, pr.a * 0.92);
	}
	ALBEDO = col;
	ROUGHNESS = 0.97;
	SPECULAR = 0.2;
}
