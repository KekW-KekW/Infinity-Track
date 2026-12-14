shader_type spatial;
// Sawn / broken end of a log or stump: growth rings around UV (0.5, 0.5), dark bark rim, a soft rotten heart.
uniform vec3 wood : source_color = vec3(0.62, 0.46, 0.30);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float n = texture(noise_tex, UV * 0.7).b;
	float rings = sin((r + n * 0.08) * 70.0) * 0.5 + 0.5;
	vec3 c = wood * (0.78 + 0.22 * rings);
	c = mix(c, wood * 0.45, smoothstep(0.82, 0.92, r));
	c = mix(c * 0.55, c, smoothstep(0.08, 0.25, r));
	float crack = smoothstep(0.96, 0.99, abs(sin(atan(p.y, p.x) * 3.0 + n * 6.0))) * smoothstep(0.1, 0.8, r);
	c *= 1.0 - crack * 0.6;
	ALBEDO = c;
	ROUGHNESS = 0.9;
}
