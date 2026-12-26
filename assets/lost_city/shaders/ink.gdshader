shader_type spatial;
// Thin ink outlines over the finished frame, from depth and normal breaks, so the 3D city reads like the drawn reference.
render_mode unshaded, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D nr_tex : hint_normal_roughness_texture, repeat_disable, filter_nearest;
uniform float strength = 0.7;
uniform float reach = 55.0;
void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }
float lin(vec2 uv, mat4 ip) {
	vec4 v = ip * vec4(uv * 2.0 - 1.0, texture(depth_tex, uv).r, 1.0);
	return -v.z / v.w;
}
vec3 nrm(vec2 uv) { return normalize(texture(nr_tex, uv).xyz * 2.0 - 1.0); }
void fragment() {
	vec2 px = max(VIEWPORT_SIZE.y / 1080.0, 0.8) / VIEWPORT_SIZE;
	vec2 uv = SCREEN_UV;
	float d = lin(uv, INV_PROJECTION_MATRIX);
	float l = lin(uv - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float r = lin(uv + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float u = lin(uv - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float b = lin(uv + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float dd = max(abs(l + r - 2.0 * d), abs(u + b - 2.0 * d)) / max(d, 0.1);
	float e1 = smoothstep(0.012, 0.045, dd);
	vec3 n = nrm(uv);
	float nn = max(1.0 - dot(nrm(uv + vec2(px.x, 0.0)), n), 1.0 - dot(nrm(uv + vec2(0.0, px.y)), n));
	float e2 = smoothstep(0.28, 0.6, nn) * 0.75 * exp(-d / (reach * 0.4));
	float e = max(e1 * exp(-d / reach), e2);
	ALBEDO = vec3(0.005, 0.004, 0.004);
	ALPHA = clamp(e, 0.0, 1.0) * strength;
}
