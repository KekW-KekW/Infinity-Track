shader_type spatial;
// Passenger-car window: night outside with a dark snowy slope sliding past and blowing snow streaks (the train is moving).
render_mode unshaded, cull_back;
uniform float speed = 1.0;
uniform float seed = 0.0;

float h1(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

float streaks(vec2 uv, float scale, float spd, float t) {
	vec2 p = uv * vec2(scale * 0.4, scale);
	p.x += t * spd;
	vec2 id = floor(p);
	vec2 f = fract(p);
	float h = h1(id + seed);
	vec2 c = vec2(fract(h * 13.7), fract(h * 71.3)) * 0.8 + 0.1;
	vec2 d = f - c;
	d.x *= 0.22;
	return smoothstep(0.07, 0.0, length(d)) * step(0.45, h);
}

void fragment() {
	vec2 uv = UV;
	float t = TIME * speed;
	vec3 col = mix(vec3(0.10, 0.15, 0.24), vec3(0.02, 0.04, 0.09), uv.y * 0.2 + (1.0 - uv.y) * 0.8);
	float x = uv.x + t * 0.06 + seed;
	float hill = 0.58 + 0.07 * sin(x * 3.1) + 0.04 * sin(x * 8.3 + 1.7);
	col = mix(col, vec3(0.16, 0.21, 0.30), smoothstep(hill - 0.02, hill + 0.03, uv.y));
	float x2 = uv.x + t * 0.5 + seed * 3.0;
	float near_ = 0.8 + 0.05 * sin(x2 * 5.0) + 0.03 * sin(x2 * 13.0);
	col = mix(col, vec3(0.30, 0.36, 0.46), smoothstep(near_ - 0.01, near_ + 0.02, uv.y));
	float s = streaks(uv, 9.0, 3.0, t) * 0.5 + streaks(uv + 0.37, 16.0, 5.0, t) * 0.35 + streaks(uv + 0.71, 26.0, 8.0, t) * 0.25;
	col += vec3(0.85, 0.9, 1.0) * s;
	ALBEDO = col;
}
