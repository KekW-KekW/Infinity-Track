shader_type spatial;
// Yellow / black hazard stripes of the Lord of Snow's car (entry gate, exit frame): worn paint with frost in the scratches.
// Stripes run diagonally in world space, so any box painted with it lines up with its neighbours.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float stripe_scale = 1.6;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float s = step(0.5, fract((wp.x + wp.y + wp.z) * stripe_scale));
	vec2 uv = wp.xz + wp.yy * 0.7;
	vec4 g = texture(grime, uv * 0.31);
	vec4 g2 = texture(grime, uv * 1.3 + 0.2);
	vec3 col = mix(vec3(0.035, 0.04, 0.045), vec3(0.92, 0.66, 0.08), s);
	col *= 0.62 + 0.5 * g.r;
	float worn = smoothstep(0.62, 0.72, g2.g * 0.6 + g.b * 0.4);
	col = mix(col, vec3(0.36, 0.4, 0.44), worn * 0.8); // bare steel where the paint is chipped
	float frost = smoothstep(0.55, 0.75, g.a * 0.5 + g2.r * 0.5);
	col = mix(col, vec3(0.82, 0.9, 0.97), frost * 0.55);
	ALBEDO = col;
	ROUGHNESS = mix(0.55, 0.35, worn);
	METALLIC = worn * 0.6;
}
