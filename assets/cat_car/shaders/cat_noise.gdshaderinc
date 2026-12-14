// Shared noise for the Cat Tree Car shaders (cat_car_1). Value noise + fbm, all procedural (no textures needed).

float cn_hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 cn_hash22(vec2 p) {
	float a = cn_hash21(p);
	return vec2(a, cn_hash21(p + a * 17.13));
}

float cn_hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float cn_noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = cn_hash21(i);
	float b = cn_hash21(i + vec2(1.0, 0.0));
	float c = cn_hash21(i + vec2(0.0, 1.0));
	float d = cn_hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float cn_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = cn_hash31(i);
	float n100 = cn_hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = cn_hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = cn_hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = cn_hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = cn_hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = cn_hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = cn_hash31(i + vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y), mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y), u.z);
}

float cn_fbm2(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * cn_noise2(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

float cn_fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * cn_noise3(p);
		p = p * 2.03 + vec3(17.1, 9.2, 4.7);
		a *= 0.5;
	}
	return v;
}

// Triplanar weights from a world normal.
vec3 cn_tri_w(vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	return w / (w.x + w.y + w.z);
}
