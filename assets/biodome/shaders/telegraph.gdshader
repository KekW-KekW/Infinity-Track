shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Where a Forest Monster attack will land: a ring, wedge or strip of glowing spore-green cracks that fills toward amber as the blow
// comes. strip = a straight lane (roots): UV.y runs along it and fills from the near end.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float fill = 0.0;
uniform float half_angle = 3.2;
uniform float strength = 1.0;
uniform bool wave = false;
uniform bool strip = false;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float n = texture(noise_tex, wp.xz * 0.35).g;
	float body;
	float inside = 1.0;
	if (strip) {
		float edge_x = smoothstep(0.82, 0.97, abs(UV.x - 0.5) * 2.0);
		float swept = 1.0 - smoothstep(fill - 0.03, fill, 1.0 - UV.y);
		float crack = smoothstep(0.52, 0.6, n);
		body = edge_x * 0.8 + swept * (0.15 + 0.45 * crack) + 0.06;
		inside = 1.0 - smoothstep(0.97, 1.0, abs(UV.x - 0.5) * 2.0);
	} else {
		vec2 p = (UV - 0.5) * 2.0;
		float r = length(p);
		float a = abs(atan(p.x, p.y));
		float edge = fwidth(r) * 1.5 + 0.004;
		inside = 1.0 - smoothstep(1.0 - edge, 1.0, r);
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
	}
	vec3 col = mix(vec3(0.25, 1.0, 0.35), vec3(1.4, 0.55, 0.05), wave ? 0.0 : smoothstep(0.4, 1.0, fill));
	ALBEDO = col * body * inside * strength * 0.85;
}
