shader_type sky;
// Purple nebula and stars sliding past the broken windows.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
void sky() {
	vec3 d = EYEDIR;
	float dz = d.z + TIME * 0.012;
	vec2 uv = vec2(dz * 0.35, d.y * 0.4 + d.x * 0.08);
	float a = texture(noise, uv).r * 0.6 + texture(noise, uv * 2.7 + 0.3).g * 0.4;
	float b = texture(noise, uv * 1.4 + 0.6).b;
	vec3 c = mix(vec3(0.02, 0.008, 0.05), vec3(0.34, 0.07, 0.45), smoothstep(0.3, 0.75, a));
	c = mix(c, vec3(0.75, 0.2, 0.62), smoothstep(0.55, 0.9, a * b * 1.9) * 0.6);
	c += vec3(0.05, 0.2, 0.3) * smoothstep(0.55, 0.85, b) * 0.5;
	vec2 g = vec2(dz, d.y) * 60.0;
	vec2 id = floor(g);
	vec2 h = fract(sin(vec2(dot(id, vec2(127.1, 311.7)), dot(id, vec2(269.5, 183.3)))) * 43758.5453);
	float s = smoothstep(0.09 * h.x, 0.0, length(fract(g) - 0.2 - h * 0.6)) * step(0.72, h.y);
	COLOR = c + vec3(0.85, 0.9, 1.0) * s * 1.4;
}
