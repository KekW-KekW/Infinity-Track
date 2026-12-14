shader_type sky;
// Night sky seen through the casino's skylights and windows: deep blue-black, three layers of twinkling stars, a faint
// dusty band, thin moonlit cloud streaks drifting past (the train is moving) and a dark land line with distant lights.
uniform vec3 zenith : source_color = vec3(0.004, 0.006, 0.018);
uniform vec3 horizon : source_color = vec3(0.03, 0.035, 0.07);
uniform vec3 ground : source_color = vec3(0.006, 0.006, 0.01);
uniform float star_gain = 1.0;
uniform float cloud_speed = 0.012;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float hash3(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) { s += vnoise(p) * a; p *= 2.03; a *= 0.5; }
	return s;
}
float stars(vec3 d, float scale, float thresh) {
	vec3 p = d * scale;
	vec3 id = floor(p);
	vec3 f = fract(p) - 0.5;
	float h = hash3(id);
	if (h < thresh) { return 0.0; }
	vec3 o = vec3(hash3(id + 1.3), hash3(id + 2.7), hash3(id + 5.1)) - 0.5;
	float dist = length(f - o * 0.7);
	float tw = 0.6 + 0.4 * sin(TIME * (1.5 + h * 4.0) + h * 40.0);
	return (1.0 - smoothstep(0.0, 0.09, dist)) * (h - thresh) / (1.0 - thresh) * tw;
}

void sky() {
	vec3 d = EYEDIR;
	float up = d.y;
	vec3 col = mix(horizon, zenith, pow(clamp(up, 0.0, 1.0), 0.45));
	// dusty band across the sky
	float band = exp(-pow((d.x * 0.6 + d.y * 0.8 - 0.35) * 2.4, 2.0));
	vec2 bp = vec2(atan(d.z, d.x) * 2.0, d.y * 3.0);
	col += vec3(0.05, 0.045, 0.07) * band * fbm(bp * 2.0) * smoothstep(-0.05, 0.25, up);
	float s = stars(d, 180.0, 0.92) * 1.6 + stars(d, 420.0, 0.955) * 1.0 + stars(d, 900.0, 0.975) * 0.7;
	s *= smoothstep(0.02, 0.18, up) * star_gain;
	col += vec3(0.95, 0.97, 1.0) * s;
	// moon glow (no disc: it stays behind the car's roof line most of the time)
	vec3 moon = normalize(vec3(-0.4, 0.55, -0.73));
	float m = max(dot(d, moon), 0.0);
	col += vec3(0.12, 0.13, 0.18) * pow(m, 18.0) + vec3(0.03, 0.035, 0.05) * pow(m, 3.0);
	// thin clouds drifting backwards along the train
	vec2 cp = d.xz / max(up + 0.25, 0.05) * 1.4 + vec2(0.0, TIME * cloud_speed * 6.0);
	float cl = smoothstep(0.52, 0.85, fbm(cp));
	col = mix(col, vec3(0.06, 0.065, 0.09) + vec3(0.06, 0.06, 0.08) * pow(m, 2.0), cl * 0.55 * smoothstep(-0.02, 0.3, up));
	// land line with a few distant lights
	if (up < 0.04) {
		float az = atan(d.z, d.x);
		float hill = 0.012 + 0.018 * fbm(vec2(az * 6.0, 1.0)) - 0.01;
		float land = 1.0 - smoothstep(hill - 0.004, hill + 0.002, up);
		vec3 g = ground;
		float lights = step(0.985, hash(floor(vec2(az * 420.0, up * 300.0)))) * smoothstep(-0.08, 0.0, up);
		g += vec3(1.0, 0.7, 0.35) * lights * 0.6;
		col = mix(col, g, land);
	}
	COLOR = col;
}
