shader_type sky;
// Heavy storm overcast: near-black billows overhead, a sickly yellow glow burning along the horizon and catching their undersides.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec2 p = d.xz / (h + 0.22);
	vec2 a = texture(clouds, p * 0.085 + vec2(TIME * 0.0006, 0.1)).rg;
	vec2 b = texture(clouds, p * 0.21 + vec2(0.3, TIME * 0.0012)).rg;
	float dens = a.r * 0.68 + b.r * 0.32;
	float lit = (a.g - 0.5) * 1.3 + (b.g - 0.5) * 0.7;
	float front = 0.65 + 0.45 * smoothstep(-0.4, 1.0, -d.z);
	vec3 glow = vec3(0.50, 0.385, 0.185) * front;
	vec3 haze = vec3(0.26, 0.225, 0.135);
	vec3 high = vec3(0.115, 0.125, 0.115);
	vec3 back = mix(glow, haze, smoothstep(0.02, 0.30, h));
	back = mix(back, high, smoothstep(0.25, 0.8, h));
	float cover = smoothstep(0.36, 0.60, dens) * smoothstep(0.03, 0.26, h);
	vec3 cloud = mix(vec3(0.060, 0.058, 0.046), vec3(0.030, 0.034, 0.036), smoothstep(0.2, 0.7, h));
	cloud += (vec3(0.17, 0.14, 0.075) * (1.0 - smoothstep(0.1, 0.75, h)) + vec3(0.035, 0.04, 0.04)) * max(lit, 0.0) * 1.6;
	vec3 col = mix(back, cloud, cover * 0.94);
	col *= 1.0 + 0.4 * min(lit, 0.0);
	if (d.y < 0.0) { col = mix(glow, vec3(0.10, 0.09, 0.06), smoothstep(0.0, 0.25, -d.y)); }
	COLOR = col;
}
