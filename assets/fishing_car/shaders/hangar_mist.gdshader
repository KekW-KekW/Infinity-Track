shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// Low mist sheet lying on the water: scrolling noise, soft at the sheet's edge and when seen edge-on.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.17, 0.26, 0.34);
uniform float density = 0.3;
uniform float speed = 0.012;
uniform float storm : hint_range(0.0, 1.0) = 0.0;
uniform vec3 storm_col : source_color = vec3(0.25, 0.8, 0.9);
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv = wpos.xz * 0.035;
	float n = texture(noise_tex, uv + vec2(TIME * speed, TIME * speed * 0.6)).r;
	float m = texture(noise_tex, uv * 2.3 - vec2(TIME * speed * 1.7, 0.0)).r;
	float a = smoothstep(0.42, 0.95, n * 0.65 + m * 0.45);
	vec2 e = abs(UV - 0.5) * 2.0;
	a *= smoothstep(1.0, 0.7, max(e.x, e.y));
	vec3 view_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	a *= smoothstep(0.02, 0.28, abs(view_w.y));
	ALBEDO = mix(tint, storm_col, storm * 0.6);
	ALPHA = a * density * (1.0 + storm * 0.6);
}
