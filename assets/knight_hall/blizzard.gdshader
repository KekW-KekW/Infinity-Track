shader_type spatial;
// The whiteout outside the Black Knight Hall (knight_cathedral.gd): an inward-facing shell round the hall, seen through the broken
// windows and the open south doors. Grey-white driving snow, gusting walls of spindrift rolling past, and several parallax layers of
// streaking flakes blowing along the train's direction of travel. Nothing beyond can be made out.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 haze_color : source_color = vec3(0.74, 0.78, 0.84);
uniform vec3 deep_color : source_color = vec3(0.46, 0.5, 0.6);
uniform float wind_speed = 11.0;
uniform float fall_speed = 2.2;
uniform float snow_density = 1.0;
uniform float brightness = 0.9;
varying vec3 wp;
varying vec3 wn;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 5; i++) { s += vnoise(p) * a; p = p * 2.03 + 11.7; a *= 0.5; }
	return s;
}
// One layer of wind-streaked flakes: soft dashes stretched along the wind.
float flakes(vec2 p, float cell, float stretch) {
	vec2 q = p / cell;
	vec2 id = floor(q);
	vec2 f = fract(q) - 0.5;
	float r = h21(id);
	vec2 o = vec2(h21(id + 3.1), h21(id + 7.7)) - 0.5;
	vec2 d = (f - o * 0.7);
	d.x /= stretch;
	float m = 1.0 - smoothstep(0.02, 0.09 + r * 0.05, length(d));
	return m * step(0.35, r);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 V = normalize(wp - CAMERA_POSITION_WORLD);
	// Plane coordinates: along the wall + height (side walls run along z, end walls along x, the roof uses x/z).
	vec2 base = abs(wn.x) > 0.5 ? vec2(wp.z, wp.y) : (abs(wn.y) > 0.5 ? vec2(wp.x, wp.z) : vec2(wp.x, wp.y));
	vec2 vdir = abs(wn.x) > 0.5 ? vec2(V.z, V.y) : (abs(wn.y) > 0.5 ? vec2(V.x, V.z) : vec2(V.x, V.y));
	float t = TIME;
	float h = clamp(wp.y / 24.0, 0.0, 1.0);
	vec3 col = mix(haze_color, deep_color, h * 0.8);
	// Gusts: big rolling walls of spindrift.
	float gust = fbm(base * 0.06 + vec2(t * 0.55, t * 0.04));
	float gust2 = fbm(base * 0.18 + vec2(t * 1.3, -t * 0.12) + 4.0);
	col = mix(col, vec3(0.93, 0.95, 0.98), smoothstep(0.35, 0.8, gust) * 0.55 + gust2 * 0.2);
	// Parallax layers of driving snow.
	float snow = 0.0;
	for (int i = 0; i < 4; i++) {
		float fi = float(i);
		float depth = 1.5 + fi * 4.0;
		vec2 p = base + vdir * depth + vec2(t * wind_speed * (1.0 + fi * 0.35), -t * fall_speed * (1.0 + fi * 0.2));
		p.y += sin(p.x * 0.15 + t * 0.7 + fi) * 0.6;
		snow += flakes(p, 0.22 + fi * 0.12, 3.0 + fi * 1.5) * (1.0 - fi * 0.18);
	}
	col += vec3(0.95, 0.97, 1.0) * snow * 0.75 * snow_density;
	ALBEDO = col * brightness;
}
