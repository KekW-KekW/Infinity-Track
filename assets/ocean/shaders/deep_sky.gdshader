shader_type sky;
// Open water beyond the windows: a pale ripple of surface light overhead, falling away to nothing below.
void sky() {
	float h = EYEDIR.y;
	vec3 deep = vec3(0.002, 0.014, 0.026);
	vec3 mid = vec3(0.010, 0.120, 0.180);
	vec3 high = vec3(0.06, 0.42, 0.53);
	vec3 c = mix(deep, mid, smoothstep(-0.40, 0.10, h));
	c = mix(c, high, pow(smoothstep(0.05, 1.0, h), 1.5));
	if (h > 0.15) {
		vec2 p = EYEDIR.xz / h * 3.0;
		float t = TIME * 0.35;
		float a = sin(p.x * 2.1 + t + sin(p.y * 1.7 - t * 0.8));
		float b = sin(p.y * 2.6 - t * 1.1 + sin(p.x * 1.5 + t * 0.6));
		c += vec3(0.20, 0.62, 0.70) * pow(clamp(1.0 - abs(a + b) * 0.5, 0.0, 1.0), 6.0) * smoothstep(0.35, 0.95, h) * 0.45;
	}
	// pale shafts that lean away from the zenith
	float az = atan(EYEDIR.x, EYEDIR.z);
	float sh = sin(az * 9.0 + TIME * 0.05) * sin(az * 23.0 - TIME * 0.08) * sin(az * 5.0 + 1.3);
	c += vec3(0.02, 0.13, 0.16) * smoothstep(0.15, 0.9, sh) * smoothstep(-0.15, 0.55, h) * (1.0 - smoothstep(0.75, 1.0, h));
	COLOR = c;
}
