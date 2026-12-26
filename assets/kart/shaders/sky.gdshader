shader_type sky;
// Race night falling: a band of fire on the horizon where the sun is going, violet overhead, first stars, lit clouds.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform vec3 zenith : source_color = vec3(0.055, 0.065, 0.20);
uniform vec3 middle : source_color = vec3(0.26, 0.20, 0.46);
uniform vec3 horizon : source_color = vec3(0.98, 0.50, 0.34);
uniform vec3 far_side : source_color = vec3(0.50, 0.30, 0.52);
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec3 sun = LIGHT0_ENABLED ? LIGHT0_DIRECTION : normalize(vec3(-0.8, 0.2, -0.5));
	float az = dot(normalize(d.xz + 1e-5), normalize(sun.xz)) * 0.5 + 0.5;
	vec3 hor = mix(far_side, horizon, smoothstep(0.15, 0.95, az));
	vec3 col = mix(hor, middle, smoothstep(0.0, 0.30, h));
	col = mix(col, zenith, smoothstep(0.18, 0.75, h));
	vec3 sd3 = normalize(vec3(sun.x, 0.06, sun.z));
	float sd = max(dot(d, sd3), 0.0);
	col += vec3(1.0, 0.46, 0.16) * (pow(sd, 7.0) * 0.45 + pow(sd, 60.0) * 0.7) * (1.0 - smoothstep(0.0, 0.5, h));
	if (!AT_CUBEMAP_PASS) {
		col += vec3(1.0, 0.72, 0.36) * smoothstep(0.9988, 0.9992, sd) * 5.0;
		vec2 sp = d.xz / (h + 0.25) * 52.0;
		vec2 id = floor(sp);
		float r = hash(id);
		float tw = 0.6 + 0.4 * sin(TIME * (1.0 + r * 3.0) + r * 60.0);
		float star = step(0.955, r) * (1.0 - smoothstep(0.0, 0.10 + 0.10 * hash(id + 7.0), length(fract(sp) - vec2(0.3) - 0.4 * vec2(hash(id + 3.0), hash(id + 5.0)))));
		col += vec3(0.9, 0.93, 1.0) * star * tw * smoothstep(0.16, 0.55, h) * (1.2 - az * 0.6);
	}
	// Long flat clouds, burning on the underside near the sun.
	vec2 p = d.xz / (h + 0.16);
	vec2 drift = vec2(TIME * 0.0009, TIME * 0.0004);
	vec2 a = texture(clouds, p * vec2(0.045, 0.085) + drift).rg;
	vec2 b = texture(clouds, p * vec2(0.14, 0.23) + drift * 1.7 + 0.3).rg;
	float dens = a.r * 0.68 + b.r * 0.32;
	float d2 = (texture(clouds, (p - normalize(sun.xz) * 0.22) * vec2(0.045, 0.085) + drift).r * 0.68 + b.r * 0.32);
	float cover = smoothstep(0.50, 0.70, dens) * smoothstep(0.02, 0.12, h);
	float lit = clamp(0.4 + (dens - d2) * 3.6 + (b.g - 0.5) * 0.6, 0.0, 1.0);
	vec3 shade = mix(vec3(0.24, 0.16, 0.32), vec3(0.11, 0.11, 0.25), smoothstep(0.05, 0.55, h));
	vec3 fire = mix(vec3(0.62, 0.36, 0.52), vec3(1.25, 0.56, 0.32), smoothstep(0.25, 0.95, az)) * mix(1.0, 0.6, smoothstep(0.15, 0.7, h));
	col = mix(col, mix(shade, fire, lit), cover * 0.9);
	if (d.y < 0.0) { col = mix(hor * 0.75, vec3(0.05, 0.05, 0.09), smoothstep(0.0, 0.2, -d.y)); }
	COLOR = col;
}
