shader_type sky;
// Snowstorm overcast: slate billows torn by the wind over a pale horizon.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform vec3 haze : source_color = vec3(0.46, 0.52, 0.575);
void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec2 p = d.xz / (h + 0.25);
	vec2 a = texture(clouds, p * 0.09 + vec2(0.1, TIME * 0.004)).rg;
	vec2 b = texture(clouds, p * 0.23 + vec2(0.3, TIME * 0.009)).rg;
	float dens = a.r * 0.66 + b.r * 0.34;
	float lit = (a.g - 0.5) * 1.3 + (b.g - 0.5) * 0.8;
	vec3 col = mix(haze, vec3(0.21, 0.255, 0.30), smoothstep(0.04, 0.55, h));
	float cover = smoothstep(0.34, 0.62, dens) * smoothstep(0.05, 0.3, h);
	vec3 cloud = mix(vec3(0.17, 0.21, 0.25), vec3(0.085, 0.11, 0.14), smoothstep(0.2, 0.75, h));
	cloud += vec3(0.26, 0.29, 0.32) * max(lit, 0.0);
	col = mix(col, cloud, cover * 0.85);
	COLOR = d.y < 0.0 ? haze : col;
}
