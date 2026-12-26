shader_type sky;
// Late-afternoon trade-wind sky: warm haze low down, deep blue overhead, sun-lit cumulus and high cirrus.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform sampler2D soft : repeat_enable, filter_linear_mipmap;
uniform vec3 zenith : source_color = vec3(0.10, 0.28, 0.58);
uniform vec3 middle : source_color = vec3(0.35, 0.62, 0.82);
uniform vec3 horizon : source_color = vec3(0.96, 0.80, 0.60);
void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec3 sun = LIGHT0_ENABLED ? LIGHT0_DIRECTION : normalize(vec3(0.8, 0.5, -0.3));
	float sd = max(dot(d, sun), 0.0);
	vec3 col = mix(horizon, middle, smoothstep(0.0, 0.22, h));
	col = mix(col, zenith, smoothstep(0.15, 0.75, h));
	col += vec3(1.0, 0.62, 0.28) * pow(sd, 6.0) * 0.28 * (1.0 - h * 0.6);
	if (!AT_CUBEMAP_PASS) {
		col += vec3(1.0, 0.85, 0.6) * (smoothstep(0.99955, 0.99975, sd) * 14.0 + pow(sd, 900.0) * 2.5);
	}
	// Cirrus.
	vec2 q = d.xz / (h + 0.30);
	float ci = texture(soft, q * vec2(0.16, 0.05) + TIME * 0.0004).b * 0.6 + texture(clouds, q * vec2(0.05, 0.14) + 0.2).r * 0.5;
	col = mix(col, vec3(1.0, 0.95, 0.88), smoothstep(0.55, 0.95, ci) * 0.35 * smoothstep(0.1, 0.4, h));
	// Cumulus bank, lit from the sun side.
	vec2 p = d.xz / (h + 0.13);
	vec2 off = normalize(sun.xz + 0.001) * 0.018;
	vec2 drift = vec2(TIME * 0.0007, TIME * 0.0003);
	vec2 a = texture(clouds, p * 0.060 + drift).rg;
	vec2 b = texture(clouds, p * 0.19 + drift * 1.6 + 0.3).rg;
	float dens = a.r * 0.72 + b.r * 0.28;
	float dens2 = texture(clouds, (p + off * 6.0) * 0.060 + drift).r * 0.72 + b.r * 0.28;
	float cover = smoothstep(0.50, 0.66, dens) * smoothstep(0.015, 0.10, h);
	float lit = clamp(0.62 + (dens - dens2) * 3.2 + (b.g - 0.5) * 0.7, 0.0, 1.0);
	vec3 shade = mix(vec3(0.62, 0.56, 0.60), vec3(0.50, 0.60, 0.74), smoothstep(0.05, 0.5, h));
	vec3 glow = mix(vec3(1.12, 0.92, 0.70), vec3(1.12, 1.06, 0.98), smoothstep(0.05, 0.45, h));
	vec3 cl = mix(shade, glow, lit);
	cl += vec3(1.0, 0.75, 0.45) * pow(sd, 10.0) * 0.5 * (1.0 - cover * 0.5);
	col = mix(col, cl, cover * 0.95 * smoothstep(0.0, 0.16, h + 0.05));
	if (d.y < 0.0) { col = mix(horizon * 0.9, vec3(0.05, 0.22, 0.28), smoothstep(0.0, 0.12, -d.y)); }
	COLOR = col;
}
