shader_type sky;
// Kaiju Car: storm night over the city. Heavy cloud lit from below by the streets, lightning that flares
// one side of the sky.

uniform vec3 zenith : source_color = vec3(0.008, 0.012, 0.02);
uniform vec3 cloud_dark : source_color = vec3(0.016, 0.022, 0.032);
uniform vec3 cloud_light : source_color = vec3(0.085, 0.105, 0.135);
uniform vec3 city_glow : source_color = vec3(0.14, 0.1, 0.1);
uniform float cover = 0.55;
// Lightning: strength now, and the direction it comes from.
uniform float flash = 0.0;
uniform vec3 flash_dir = vec3(0.3, 0.5, -0.8);
uniform float drift = 0.0;

float hash1(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1.0, 0.0)), f.x), mix(hash1(i + vec2(0.0, 1.0)), hash1(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 5; i++) {
		s += a * vnoise2(p);
		p = p * 2.03 + vec2(17.0, 9.0);
		a *= 0.5;
	}
	return s;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = max(d.y, 0.0);
	vec2 uv = d.xz / (up + 0.22) * 1.25 + vec2(drift, drift * 0.6);
	float n = fbm(uv);
	float n2 = fbm(uv * 2.6 + 40.0);
	float cl = smoothstep(cover - 0.28, cover + 0.3, n * 0.75 + n2 * 0.25);
	vec3 col = mix(cloud_dark, cloud_light, cl * cl);
	col = mix(col, zenith, smoothstep(0.55, 0.2, n) * 0.6);
	// the streets light the cloud base, strongest toward the horizon
	float low = pow(1.0 - up, 5.0);
	col += city_glow * low * (0.45 + 0.55 * n2);
	col += city_glow * 0.05 * cl * (1.0 - up);
	float side = pow(max(dot(d, normalize(flash_dir)), 0.0), 3.0);
	col += vec3(0.55, 0.68, 1.0) * flash * (side * (0.5 + 1.8 * cl) + 0.06);
	if (d.y < 0.0) {
		col = mix(col, vec3(0.01, 0.012, 0.016), smoothstep(0.0, -0.08, d.y));
	}
	COLOR = col;
}
