shader_type spatial;
// Train window glass: thin, smeared at the edges, with rain-drawn streaks. Vertex colour red = distance from the frame.
render_mode cull_disabled, blend_mix, specular_schlick_ggx, depth_draw_opaque;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.16, 0.26, 0.33);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = vec2(wp.x + wp.z, wp.y);
	float g = texture(grime, uv * 0.4).r * 0.6 + texture(grime, uv * 1.3).g * 0.4;
	float dirt = smoothstep(0.45, 0.8, g + (0.4 - COLOR.r) * 0.6);
	float streak = smoothstep(0.6, 0.72, texture(grime, (uv * mat2(vec2(0.94, 0.34), vec2(-0.34, 0.94))) * vec2(0.14, 2.6)).b);
	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
	ALBEDO = mix(tint * 0.5, tint * 1.4, dirt);
	ALPHA = clamp(0.06 + dirt * 0.30 + streak * 0.10 + fres * 0.35, 0.0, 0.85) * COLOR.a;
	ROUGHNESS = mix(0.05, 0.5, dirt);
	SPECULAR = 0.8;
}
