shader_type spatial;
render_mode unshaded, cull_back;
// The lure bulb: a white-hot filament core inside a cyan-to-violet glow. `charge` gathers light before a Lure Snag,
// `flare` is the bright flash when the weak point is struck.
uniform vec3 col_a : source_color = vec3(0.35, 0.95, 1.0);
uniform vec3 col_b : source_color = vec3(0.85, 0.4, 1.0);
uniform float charge = 0.0;
uniform float flare = 0.0;
uniform float energy = 1.15;
void fragment() {
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float core = pow(f, 3.0);
	float rim = pow(1.0 - f, 1.6);
	float flick = 0.85 + 0.15 * sin(TIME * 17.0) * sin(TIME * 7.3);
	vec3 c = mix(col_b, col_a, f) * (0.7 + rim * 0.8) + vec3(1.0) * core * 0.7;
	ALBEDO = c * energy * flick * (1.0 + charge * 2.0 + flare * 4.0);
}
