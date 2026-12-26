shader_type sky;
// Mirror Car void: bright day sky with big lit cumulus, high wisps and stretched cloud bands on the horizon.
// Below the horizon the same sky is drawn upside down, slightly deeper in tone: the endless salt-flat mirror.
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
uniform vec3 zenith : source_color = vec3(0.10, 0.36, 0.78);
uniform vec3 middle : source_color = vec3(0.27, 0.58, 0.92);
uniform vec3 horizon : source_color = vec3(0.80, 0.90, 0.98);
uniform vec3 cloud_shade : source_color = vec3(0.60, 0.63, 0.80);
uniform float cloud_cover = 0.5;
uniform float mirror_tone = 0.86;
uniform float stress = 0.0;

vec3 sky_col(vec3 d, vec3 sun) {
	float h = max(d.y, 0.0);
	vec3 col = mix(horizon, middle, smoothstep(0.0, 0.2, h));
	col = mix(col, zenith, smoothstep(0.14, 0.85, h));
	float sd = max(dot(d, sun), 0.0);
	col += vec3(1.0, 0.97, 0.9) * pow(sd, 8.0) * 0.18;
	vec2 drift = vec2(TIME * 0.0009, TIME * 0.00025);
	// High wisps.
	vec2 q = d.xz / (h + 0.28);
	float wisp = texture(clouds, q * vec2(0.05, 0.13) + vec2(0.31, 0.7) + drift * 0.6).g;
	col = mix(col, vec3(0.97, 0.98, 1.0), smoothstep(0.56, 0.86, wisp) * 0.42 * smoothstep(0.08, 0.4, h));
	// Big cumulus, lit from above with lavender-grey bellies.
	vec2 p = d.xz / (h + 0.11);
	float a = texture(clouds, p * 0.045 + drift).r;
	float b = texture(clouds, p * 0.16 + drift * 1.7 + 0.37).r;
	float c = texture(clouds, p * 0.52 + drift * 2.3 + 0.71).r;
	float dens = a * 0.62 + b * 0.28 + c * 0.10;
	float lo = 0.60 - cloud_cover * 0.16;
	float cover = smoothstep(lo, lo + 0.1, dens) * smoothstep(0.0, 0.07, h);
	vec2 toward_sun = normalize(sun.xz + vec2(0.0001)) * 0.05;
	float a2 = texture(clouds, (p + toward_sun) * 0.045 + drift).r;
	float dens2 = a2 * 0.62 + b * 0.28 + c * 0.10;
	float lit = clamp(0.62 + (dens - dens2) * 4.5 + (c - 0.5) * 0.45 + h * 0.3, 0.0, 1.0);
	vec3 cl = mix(cloud_shade, vec3(1.05, 1.05, 1.07), lit);
	float rim = smoothstep(0.25, 0.5, cover) * (1.0 - smoothstep(0.5, 0.8, cover));
	cl = mix(cl, cl * 0.82, rim * 0.35); // a faint inked edge, like the picture's line art
	col = mix(col, cl, cover);
	// Long cloud bands stacked on the horizon.
	vec2 lp = d.xz / (h + 0.018);
	float band = texture(clouds, lp * vec2(0.004, 0.02) + drift * 2.0 + 0.13).r * 0.7 + texture(clouds, lp * vec2(0.012, 0.05) + 0.5).g * 0.3;
	float hb = exp(-h * 14.0);
	vec3 band_col = mix(vec3(0.95, 0.97, 1.0), cloud_shade * 1.08, smoothstep(0.62, 0.8, band) * 0.35);
	col = mix(col, band_col, smoothstep(0.52, 0.68, band) * hb * 0.9);
	return col;
}

void sky() {
	vec3 sun = LIGHT0_ENABLED ? LIGHT0_DIRECTION : normalize(vec3(0.3, 0.8, -0.5));
	vec3 d = EYEDIR;
	vec3 col;
	if (d.y >= 0.0) {
		col = sky_col(d, sun);
	} else {
		col = sky_col(vec3(d.x, -d.y, d.z), sun) * mirror_tone;
		col *= vec3(0.94, 0.98, 1.05);
	}
	col = mix(col, horizon * 1.04, exp(-abs(d.y) * 70.0) * 0.55);
	col *= 1.0 - stress * 0.22;
	COLOR = col;
}
