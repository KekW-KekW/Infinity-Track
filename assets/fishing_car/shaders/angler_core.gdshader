shader_type spatial;
render_mode unshaded, cull_back;
// Reactor core plasma behind the belly glass: cyan and magenta bands crawling round the core, arcs, a slow heartbeat.
// `charge` (0..1) winds it up for the Reactor Vent Pulse; `rage` shifts it toward magenta in phase 2.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 col_a : source_color = vec3(0.1, 0.9, 1.0);
uniform vec3 col_b : source_color = vec3(1.0, 0.2, 0.85);
uniform float charge = 0.0;
uniform float rage = 0.0;
uniform float energy = 2.2;
void fragment() {
	vec2 uv = UV * vec2(3.0, 2.0);
	float t = TIME * (0.25 + charge * 1.4);
	float n = texture(noise_tex, uv * 0.35 + vec2(t, t * 0.6)).r;
	float m = texture(noise_tex, uv * 0.8 - vec2(t * 1.3, 0.0)).r;
	float band = smoothstep(0.35, 0.75, n * 0.6 + m * 0.5);
	float arc = pow(smoothstep(0.0, 0.03, abs(n - m) ) , 1.0);
	arc = 1.0 - arc;
	float beat = 0.7 + 0.3 * sin(TIME * (2.2 + charge * 9.0));
	vec3 c = mix(col_a, col_b, clamp(band * (0.55 + rage * 0.45) + rage * 0.25, 0.0, 1.0));
	ALBEDO = c * energy * beat * (0.5 + band * 0.7) * (1.0 + charge * 2.2) + vec3(1.0) * arc * (0.8 + charge * 2.0);
}
