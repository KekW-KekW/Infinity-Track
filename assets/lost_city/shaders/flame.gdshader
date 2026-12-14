shader_type spatial;
// Painted flame on an upright card: three hard colour bands like an inked comic fire.
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float seed = 0.0;
uniform float energy = 1.0;
void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 to_cam = CAMERA_POSITION_WORLD - origin;
	to_cam.y = 0.0;
	vec3 f = normalize(to_cam + vec3(0.0001, 0.0, 0.0));
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f));
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 w = origin + r * VERTEX.x * sx + vec3(0.0, 1.0, 0.0) * VERTEX.y * sy;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}
void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float t = TIME + seed * 7.3;
	float n1 = texture(grime, vec2(uv.x * 0.35 + seed, uv.y * 0.22 - t * 0.28)).g;
	float n2 = texture(grime, vec2(uv.x * 0.8 - seed, uv.y * 0.45 - t * 0.55)).g;
	float n = n1 * 0.65 + n2 * 0.35;
	float x = (uv.x - 0.5) * 2.0 + (n - 0.5) * 1.1 * uv.y;
	float shape = 1.0 - abs(x) * (1.05 + uv.y * 1.5) - uv.y * 0.75;
	float v = shape + (n - 0.5) * 1.5;
	v *= smoothstep(0.0, 0.06, uv.y) * smoothstep(1.0, 0.6, abs(uv.x - 0.5) * 2.0);
	float a = smoothstep(0.10, 0.15, v);
	float m = smoothstep(0.28, 0.33, v);
	float c = smoothstep(0.50, 0.57, v);
	vec3 col = vec3(1.0, 0.16, 0.02) * a * 0.55 + vec3(1.0, 0.42, 0.04) * m * 0.9 + vec3(1.0, 0.8, 0.3) * c * 1.3;
	ALBEDO = col * energy;
	ALPHA = a;
}
