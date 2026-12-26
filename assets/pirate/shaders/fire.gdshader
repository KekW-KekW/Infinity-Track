shader_type spatial;
// Camp fire on an upright card that always faces the camera.
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
uniform sampler2D soft : repeat_enable, filter_linear_mipmap;
uniform float seed = 0.0;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 f = CAMERA_POSITION_WORLD - o;
	f.y = 0.0;
	f = normalize(f + vec3(0.0001, 0.0, 0.0));
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f));
	vec3 w = o + r * VERTEX.x * length(MODEL_MATRIX[0].xyz) + vec3(0.0, VERTEX.y * length(MODEL_MATRIX[1].xyz), 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}
void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float t = TIME + seed * 7.3;
	float n = texture(soft, vec2(uv.x * 0.30 + seed, uv.y * 0.20 - t * 0.30)).b * 0.6 + texture(soft, vec2(uv.x * 0.75 - seed, uv.y * 0.42 - t * 0.62)).b * 0.4;
	float x = (uv.x - 0.5) * 2.0 + (n - 0.5) * 1.5 * uv.y;
	float v = 1.0 - abs(x) * (1.1 + uv.y * 1.7) - uv.y * 0.85 + (n - 0.5) * 1.3;
	v *= smoothstep(0.0, 0.08, uv.y) * smoothstep(1.0, 0.55, abs(uv.x - 0.5) * 2.0) * smoothstep(1.0, 0.7, uv.y);
	v = clamp(v, 0.0, 1.0);
	vec3 col = mix(vec3(1.0, 0.13, 0.02), vec3(1.0, 0.55, 0.12), smoothstep(0.12, 0.5, v));
	col = mix(col, vec3(1.0, 0.92, 0.62), smoothstep(0.45, 0.85, v));
	ALBEDO = col * smoothstep(0.03, 0.4, v) * 2.4;
	ALPHA = smoothstep(0.03, 0.3, v);
}
