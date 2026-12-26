shader_type spatial;
// Shafts of light under the skylights and lamps; they shimmer with the surface far above.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.35, 0.85, 1.0);
uniform float strength = 0.3;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float s = texture(grime, vec2(UV.x * 0.55 + TIME * 0.009, 0.3 + TIME * 0.004)).r;
	float s2 = texture(grime, vec2(UV.x * 1.7 - TIME * 0.013, 0.7)).g;
	float band = smoothstep(0.36, 0.72, s * 0.65 + s2 * 0.4);
	float side = sin(clamp(UV.x, 0.0, 1.0) * PI);
	float fall = pow(1.0 - UV.y, 1.3) * smoothstep(0.0, 0.06, UV.y);
	float near = smoothstep(0.6, 3.5, -VERTEX.z) * exp(VERTEX.z * 0.03);
	float a = band * side * fall * near * strength;
	ALBEDO = tint * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
