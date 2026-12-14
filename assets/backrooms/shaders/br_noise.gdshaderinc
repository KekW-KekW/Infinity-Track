// Shared value noise for the Backrooms Car shaders.
float br_h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float br_vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(br_h21(i), br_h21(i + vec2(1.0, 0.0)), f.x), mix(br_h21(i + vec2(0.0, 1.0)), br_h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float br_fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * br_vn(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return s;
}
