shader_type sky;
// The icy void outside the Cryo car's windows: black-blue above, a pale frozen haze on the horizon, jagged ice ridges far off, and a
// blizzard tearing past the train.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float speed = 0.35;
uniform vec3 top_col : source_color = vec3(0.02, 0.035, 0.07);
uniform vec3 haze_col : source_color = vec3(0.36, 0.55, 0.66);
uniform vec3 abyss_col : source_color = vec3(0.04, 0.07, 0.1);
void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	float az = atan(d.x, d.z);
	vec3 col = mix(haze_col, top_col, smoothstep(0.0, 0.55, h));
	col = mix(col, abyss_col, smoothstep(0.0, -0.35, h));
	// far ridges of ice along the horizon
	float ridge = texture(noise, vec2(az * 0.35, 0.21)).r * 0.12 + texture(noise, vec2(az * 1.3, 0.63)).g * 0.05 - 0.02;
	float below = 1.0 - smoothstep(ridge - 0.004, ridge + 0.004, h);
	col = mix(col, mix(vec3(0.16, 0.24, 0.3), vec3(0.42, 0.58, 0.68), smoothstep(ridge - 0.12, ridge, h)), below * step(-0.2, h));
	col += haze_col * exp(-abs(h - 0.02) * 10.0) * 0.35;
	// blizzard streaks rushing past
	vec2 uv = vec2(az * 3.0 - TIME * speed * sign(d.x + 0.0001), h * 9.0);
	float s = texture(noise, uv * vec2(0.18, 0.9)).r * 0.6 + texture(noise, uv * vec2(0.5, 2.2) + 0.4).b * 0.4;
	col += vec3(0.75, 0.88, 1.0) * smoothstep(0.58, 0.82, s) * 0.32 * (1.0 - smoothstep(0.3, 0.7, abs(h)));
	COLOR = col;
}
