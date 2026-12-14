shader_type sky;
// Night over the Infinity Track: deep blue with the glow of the city on the horizon.
void sky() {
	float y = EYEDIR.y;
	vec3 c = mix(vec3(0.075, 0.045, 0.14), vec3(0.008, 0.012, 0.035), smoothstep(0.0, 0.5, y));
	c += vec3(0.30, 0.06, 0.26) * exp(-abs(y) * 9.0) * (0.6 + 0.4 * sin(atan(EYEDIR.x, EYEDIR.z) * 3.0 + 1.0));
	c += vec3(0.02, 0.16, 0.22) * exp(-abs(y + 0.04) * 14.0);
	vec3 q = floor(EYEDIR * 190.0);
	float s = fract(sin(dot(q, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	c += vec3(0.7, 0.8, 1.0) * step(0.9975, s) * smoothstep(0.12, 0.4, y);
	COLOR = c;
}
