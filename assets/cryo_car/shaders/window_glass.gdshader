shader_type spatial;
// Frozen window glass: frost ferns thick at the edges of the pane (vertex colour red = distance from the edge), clear in the middle.
render_mode cull_disabled, blend_mix, specular_schlick_ggx, depth_draw_opaque;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = vec2(wp.x + wp.z, wp.y);
	float g = texture(grime, uv * 0.55).r * 0.6 + texture(grime, uv * 1.7).g * 0.4;
	float fr = smoothstep(0.35, 0.65, g + (0.45 - COLOR.r) * 0.7);
	float scratch = smoothstep(0.62, 0.7, texture(grime, (uv * mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8))) * vec2(3.0, 0.16)).b);
	ALBEDO = mix(vec3(0.42, 0.53, 0.62), vec3(0.88, 0.95, 1.0), fr);
	ALPHA = clamp(mix(0.16, 0.78, fr) + scratch * 0.2, 0.0, 1.0) * COLOR.a;
	ROUGHNESS = mix(0.06, 0.6, fr);
	SPECULAR = 0.7;
}
