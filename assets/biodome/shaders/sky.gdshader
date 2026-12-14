shader_type sky;
// Sky outside the biodome: soft morning blue, the sun, drifting clouds, and three hazy ridges of conifer forest on the horizon.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 top_col : source_color = vec3(0.42, 0.62, 0.86);
uniform vec3 horizon_col : source_color = vec3(0.82, 0.88, 0.90);
uniform vec3 forest_col : source_color = vec3(0.20, 0.30, 0.25);
uniform vec3 haze_col : source_color = vec3(0.74, 0.82, 0.82);
uniform float brightness = 1.0;

float ridge(float az, float k, float seed) {
	float t = az * k + seed;
	float tooth = 1.0 - abs(fract(t) * 2.0 - 1.0);             // one conifer per period
	float hgt = texture(noise_tex, vec2(floor(t) * 0.137 + seed, seed * 0.31)).b;
	float roll = texture(noise_tex, vec2(az * 0.08 + seed, 0.5)).g;
	return pow(tooth, 2.2) * (0.25 + 0.75 * hgt) * 0.035 + roll * 0.05;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float y = d.y;
	vec3 col = mix(horizon_col, top_col, smoothstep(0.0, 0.55, y));
	if (y > 0.0) {
		vec2 cuv = d.xz / (y + 0.15) * 0.35 + vec2(TIME * 0.003, 0.0);
		float c = texture(noise_tex, cuv).b * 0.65 + texture(noise_tex, cuv * 2.7).g * 0.35;
		c = smoothstep(0.5, 0.85, c) * smoothstep(0.02, 0.25, y);
		col = mix(col, vec3(0.97, 0.98, 1.0), c * 0.75);
	}
	vec3 sd = LIGHT0_DIRECTION;
	float sa = max(dot(d, sd), 0.0);
	col += LIGHT0_COLOR * (pow(sa, 600.0) * 18.0 + pow(sa, 12.0) * 0.35) * float(LIGHT0_ENABLED);
	if (!AT_CUBEMAP_PASS && !AT_HALF_RES_PASS) {
		float az = atan(d.x, d.z);
		// three ridges of forest, the farther ones lighter and bluer in the haze
		for (int i = 2; i >= 0; i--) {
			float fi = float(i);
			float base = 0.004 + 0.028 * (2.0 - fi);
			float hh = base + ridge(az, 34.0 + fi * 21.0, fi * 3.7);
			if (y < hh) {
				vec3 fc = mix(forest_col, haze_col, 0.25 + fi * 0.3);
				float lit = 0.85 + 0.15 * texture(noise_tex, vec2(az * 9.0, y * 30.0 + fi)).g;
				col = fc * lit;
			}
		}
		if (y < 0.0) {
			col = mix(forest_col * 0.7, haze_col, 0.35);
		}
	}
	COLOR = col * brightness;
}
