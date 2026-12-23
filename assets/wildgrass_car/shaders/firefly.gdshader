shader_type spatial;
// Drifting, blinking light motes. One MultiMesh; each instance wanders round its own spot from its instance colour's alpha (a phase).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float size = 0.09;
varying vec3 col;
varying float blink;

void vertex() {
	float ph = COLOR.a * 6.2831 * 7.0;
	vec3 c = MODEL_MATRIX[3].xyz;
	c += vec3(sin(TIME * 0.31 + ph) * 0.9 + sin(TIME * 0.83 + ph * 1.7) * 0.3, sin(TIME * 0.47 + ph * 2.3) * 0.45, cos(TIME * 0.27 + ph * 1.3) * 0.9);
	blink = smoothstep(0.15, 0.9, sin(TIME * (0.7 + COLOR.a) + ph * 3.1) * 0.5 + 0.5);
	col = COLOR.rgb;
	vec4 v = VIEW_MATRIX * vec4(c, 1.0);
	v.xy += VERTEX.xy * size * (0.6 + 0.8 * blink);
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = smoothstep(1.0, 0.0, d);
	ALBEDO = col * (a * a * 2.6 + smoothstep(0.35, 0.0, d) * 2.0) * blink;
	ALPHA = a * blink;
}
