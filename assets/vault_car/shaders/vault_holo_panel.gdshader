shader_type spatial;
// Floating holo sign backing ("[E] OPEN VAULT CACHE" / locker prompts): dark translucent glass with a bright cyan
// rounded border and corner ticks. Billboarded in the vertex shader, drawn over the scene (no depth test).
render_mode unshaded, cull_disabled, depth_test_disabled, blend_mix;

uniform vec3 color : source_color = vec3(0.35, 0.95, 1.0);
uniform vec2 size = vec2(2.4, 0.5);
uniform float alpha : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

float rbox(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = (UV - 0.5) * size;
	float d = rbox(p, size * 0.5 - 0.02, 0.07);
	float aa = fwidth(d);
	float inside = 1.0 - smoothstep(-aa, aa, d);
	float border = 1.0 - smoothstep(0.0, aa * 1.5, abs(d + 0.025) - 0.012);
	vec2 c = abs(p) - (size * 0.5 - 0.1);
	float tick = step(0.0, c.x) * step(0.0, c.y) * (1.0 - smoothstep(0.0, aa * 1.5, abs(d + 0.06) - 0.01));
	float scan = 0.85 + 0.15 * sin(UV.y * 90.0 - TIME * 4.0);
	vec3 col = mix(vec3(0.02, 0.07, 0.09) * scan, color * 2.2, max(border, tick));
	ALBEDO = col;
	ALPHA = inside * mix(0.72, 1.0, max(border, tick)) * alpha;
}
