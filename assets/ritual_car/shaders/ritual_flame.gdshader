shader_type spatial;
// Fire of the Ritual Car's bowls and candles: an upright card turned to the camera around Y, a teardrop licked upward by
// scrolling noise. `crimson` shifts it from candle gold (0) to the blood-fed red of the idol's bowls (1). Additive.
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float seed = 0.0;
uniform float energy = 1.0;
uniform float crimson = 0.0;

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
	float t = TIME + seed * 13.7;
	float n1 = texture(noise_tex, vec2(uv.x * 0.6 + seed, uv.y * 0.5 - t * 0.9)).r;
	float n2 = texture(noise_tex, vec2(uv.x * 1.3 - seed * 0.5, uv.y * 1.1 - t * 1.7)).r;
	float n = n1 * 0.6 + n2 * 0.4;
	float sway = (n1 - 0.5) * 0.35 * uv.y;
	float x = (uv.x - 0.5 + sway) * 2.0;
	float width = mix(0.85, 0.05, pow(uv.y, 0.8));
	float body = 1.0 - smoothstep(width * 0.55, width, abs(x));
	body *= smoothstep(0.0, 0.12, uv.y);
	float tip = 1.0 - smoothstep(0.35 + n * 0.55, 0.95, uv.y);
	float v = body * tip * (0.65 + n * 0.7);
	float core = smoothstep(0.55, 0.95, v) * (1.0 - uv.y * 0.6);
	vec3 outer = mix(vec3(0.9, 0.18, 0.02), vec3(0.75, 0.01, 0.02), crimson);
	vec3 inner = mix(vec3(1.0, 0.55, 0.12), vec3(1.0, 0.12, 0.04), crimson);
	vec3 heart = mix(vec3(1.0, 0.8, 0.42), vec3(1.0, 0.42, 0.16), crimson);
	vec3 col = mix(outer, inner, smoothstep(0.15, 0.6, v));
	col = mix(col, heart, core);
	float a = smoothstep(0.08, 0.4, v);
	ALBEDO = col * a * energy * 1.45;
	ALPHA = a;
}
