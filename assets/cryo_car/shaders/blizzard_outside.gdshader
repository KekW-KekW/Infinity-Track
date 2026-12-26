shader_type spatial;
// A blizzard wall outside the Cryo car's windows. Several of these sheets stand one behind another outside the hull; the far one is
// a solid white-out, the nearer ones are driven snow and gusts racing past the train, so the view out of the windows is never clear.
// Lives only outside the hull: the steel walls hide it everywhere but the window holes.
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 haze_col : source_color = vec3(0.5, 0.62, 0.72);
uniform vec3 snow_col : source_color = vec3(0.93, 0.97, 1.0);
uniform float wind = 18.0;      // m/s the snow tears past along the car
uniform float fall = 4.0;       // m/s it drops while doing so
uniform float pattern = 1.0;    // size of the pattern (bigger on the far sheets)
uniform float haze = 0.4;       // how much white-out this sheet adds (1 = can't see past it at all)
uniform float streaks = 0.8;    // how much driven snow this sheet adds
uniform float strength = 1.0;   // overall (cryo_car_1.gd blizzard_strength)
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float t = TIME;
	// along the car / up, the snow slanting down the way the wind drives it
	float u = wp.z;
	float v = wp.y + wp.z * (fall / wind);
	// gusts: big slow clouds of snow thickening and thinning
	vec2 gu = vec2(u - t * wind * 0.55, v + t * fall * 0.3) / (pattern * 26.0);
	float gust = texture(noise, gu).r * 0.6 + texture(noise, gu * 2.3 + vec2(0.37, 0.11)).g * 0.4;
	gust = smoothstep(0.25, 0.75, gust);
	// streaks: snow stretched out by the speed, two layers at different rates
	vec2 s1u = vec2((u - t * wind) / (pattern * 7.0), (v + t * fall) / (pattern * 0.45));
	vec2 s2u = vec2((u - t * wind * 1.35) / (pattern * 4.5), (v + t * fall * 1.2) / (pattern * 0.3)) + vec2(0.53, 0.29);
	float s1 = smoothstep(0.6, 0.86, texture(noise, s1u).b);
	float s2 = smoothstep(0.64, 0.9, texture(noise, s2u).r);
	float s = clamp(s1 + s2 * 0.8, 0.0, 1.0);
	ALBEDO = mix(haze_col, snow_col, clamp(gust * 0.45 + s, 0.0, 1.0));
	ALPHA = clamp((haze * (0.55 + 0.9 * gust) + streaks * s) * strength, 0.0, 1.0);
}
