shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Where a Mutant attack will land: a cracked, burning ring or wedge on the road that fills up as the blow comes.
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float fill = 0.0;
uniform float half_angle = 3.2; // radians; > PI = full circle
uniform float strength = 1.0;
uniform bool wave = false; // thin travelling ring (shockwave)
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = abs(atan(p.x, p.y));
	float n = texture(grime, wp.xz * 0.35).g;
	float edge = fwidth(r) * 1.5 + 0.004;
	float inside = 1.0 - smoothstep(1.0 - edge, 1.0, r);
	float body;
	if (wave) {
		body = smoothstep(0.80, 0.97, r) * (0.5 + 1.2 * n);
	} else {
		float wedge = half_angle > 3.14 ? 1.0 : 1.0 - smoothstep(half_angle - 0.02, half_angle, a);
		inside *= wedge;
		float rim = smoothstep(0.93, 0.975, r);
		if (half_angle < 3.14) { rim = max(rim, smoothstep(half_angle - 0.045 / max(r, 0.1), half_angle - 0.02 / max(r, 0.1), a) * step(0.08, r)); }
		float swept = 1.0 - smoothstep(fill - 0.03, fill, r);
		float crack = smoothstep(0.54, 0.6, n);
		body = rim * 0.9 + swept * (0.12 + 0.35 * crack) + 0.05;
	}
	vec3 col = mix(vec3(0.04, 0.75, 0.9), vec3(1.5, 0.2, 0.03), wave ? 0.0 : smoothstep(0.35, 1.0, fill));
	ALBEDO = col * body * inside * strength * 0.8;
}
