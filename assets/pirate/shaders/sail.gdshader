shader_type spatial;
// Weathered sailcloth bellying in the wind. UV = sail space (0..1 both ways), UV2 = metres. COLOR.a = how far the cloth may move.
// Stitched panels, stains, sun glowing through, a painted emblem and faint cyber seams along the bolt ropes.
render_mode cull_disabled;
uniform sampler2D canvas_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D canvas_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soft : repeat_enable, filter_linear_mipmap;
uniform sampler2D emblem : source_color, repeat_disable, filter_linear_mipmap;
uniform float emblem_amount = 0.0;
uniform float emblem_size = 0.6;
uniform vec2 emblem_center = vec2(0.5, 0.5);
uniform float emblem_aspect = 1.0;
uniform vec3 cloth : source_color = vec3(0.86, 0.78, 0.64);
uniform vec3 paint : source_color = vec3(0.10, 0.07, 0.07);
uniform vec3 seam_glow : source_color = vec3(0.1, 0.9, 1.0);
uniform float seam = 0.0;
uniform float flutter = 0.35;
void vertex() {
	float a = COLOR.a * flutter;
	float s = sin(TIME * 1.1 + UV.x * 3.0) * 0.5 + sin(TIME * 2.3 + UV.y * 5.0 + UV.x * 2.0) * 0.25;
	VERTEX += NORMAL * s * a * 0.35;
}
float h1(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1)) + emblem_size * 57.0 + cloth.g * 31.0) * 43758.5453); }
void fragment() {
	vec3 c = texture(canvas_a, UV2 / 3.0).rgb * cloth * 1.15;
	float st = texture(soft, UV2 / 11.0).b * 0.65 + texture(soft, UV2 / 3.1).b * 0.35;
	c *= mix(0.66, 1.08, smoothstep(0.25, 0.65, st));
	// A few sewn-on repairs, different on every sail.
	vec2 cell = floor(UV2 / 2.7);
	if (h1(cell) > 0.80) {
		vec2 half_s = vec2(0.30 + 0.35 * h1(cell + 3.1), 0.25 + 0.30 * h1(cell + 7.7));
		vec2 q = UV2 - (cell + 0.5) * 2.7 - 0.6 * (vec2(h1(cell + 1.3), h1(cell + 5.9)) - 0.5);
		float tilt = 0.5 * (h1(cell + 9.2) - 0.5);
		q = mat2(vec2(cos(tilt), sin(tilt)), vec2(-sin(tilt), cos(tilt))) * q;
		float d = min(half_s.x - abs(q.x), half_s.y - abs(q.y));
		float fw = fwidth(d) + 0.004;
		c = mix(c, c * mix(vec3(0.62, 0.56, 0.50), vec3(0.88, 0.80, 0.64), h1(cell + 2.2)), smoothstep(0.0, fw, d));
		float st_l = smoothstep(0.012 + fw, 0.0, abs(d - 0.04)) * step(0.45, fract((q.x + q.y) * 9.0));
		c *= 1.0 - 0.55 * st_l * smoothstep(0.05, 0.015, fw);
	}
	float hem = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	c *= mix(0.72, 1.0, smoothstep(0.0, 0.05, hem));
	vec2 e = (UV - emblem_center) / vec2(emblem_size, emblem_size * emblem_aspect) + 0.5;
	float em = texture(emblem, vec2(e.x, e.y)).a * step(0.0, min(min(e.x, e.y), min(1.0 - e.x, 1.0 - e.y)));
	em *= emblem_amount * smoothstep(0.22, 0.42, st + 0.08);
	c = mix(c, paint, em * 0.92);
	ALBEDO = c;
	NORMAL_MAP = texture(canvas_n, UV2 / 3.0).xyz;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	BACKLIGHT = c * vec3(0.75, 0.62, 0.42) * (1.0 - em * 0.8);
	float line = smoothstep(0.006, 0.0, abs(hem - 0.03));
	EMISSION = seam_glow * line * seam * (0.6 + 0.4 * sin(TIME * 1.7 + UV.y * 8.0));
}
