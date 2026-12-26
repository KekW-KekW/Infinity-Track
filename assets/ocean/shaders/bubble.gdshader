shader_type spatial;
// Round bubble on a camera-facing card: bright rim, a glint, hollow in the middle. Wobbles as it rises.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	float w = TIME * 7.0 + MODEL_MATRIX[3].x * 9.0;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s * (1.0 + 0.10 * sin(w)), INV_VIEW_MATRIX[1] * s * (1.0 - 0.10 * sin(w)), INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float rim = smoothstep(0.62, 0.92, r) * smoothstep(1.0, 0.93, r);
	float glint = smoothstep(0.24, 0.05, length(p - vec2(-0.36, -0.42))) + 0.5 * smoothstep(0.16, 0.02, length(p - vec2(0.4, 0.45)));
	float body = smoothstep(1.0, 0.9, r) * 0.07;
	ALBEDO = mix(vec3(0.30, 0.78, 0.92), vec3(0.95, 1.0, 1.0), clamp(glint + rim * 0.4, 0.0, 1.0));
	ALPHA = clamp(rim * 0.62 + glint * 0.8 + body, 0.0, 1.0) * COLOR.a * smoothstep(0.25, 0.9, -VERTEX.z);
}
