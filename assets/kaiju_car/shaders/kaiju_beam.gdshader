shader_type spatial;
// Kaiju Car: the hyper beam. A tube from the mouth to where it lands: white-hot down the middle, blue plasma
// tearing along its skin.
// UV.x = round the tube, UV.y = 0 at the mouth .. 1 where it lands. COLOR.r = 1 on the inner core tube,
// COLOR.g = 1 on the wide outer haze tube.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 glow_color : source_color = vec3(0.05, 0.4, 1.0);
uniform vec3 hot_color : source_color = vec3(0.75, 0.94, 1.0);
uniform float intensity = 1.0;
uniform float beam_length = 60.0;
uniform float energy = 3.4;

float hash1(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1.0, 0.0)), f.x), mix(hash1(i + vec2(0.0, 1.0)), hash1(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float core = COLOR.r;
	float halo = COLOR.g;
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float along = UV.y * beam_length;
	float a = UV.x * 6.2831;
	vec2 wrap = vec2(cos(a), sin(a)) * 1.4;
	float n1 = vnoise2(vec2(wrap.x * 2.0 + wrap.y, along * 0.35 - TIME * 26.0));
	float n2 = vnoise2(vec2(wrap.y * 5.0 - wrap.x * 3.0, along * 1.1 - TIME * 44.0));
	float streak = n1 * 0.65 + n2 * 0.35;
	float pulse = 0.88 + 0.12 * sin(TIME * 70.0 + along * 0.4);
	float open = smoothstep(0.0, 0.03, UV.y);
	vec3 col;
	if (core > 0.5) {
		// white-hot down the middle
		col = hot_color * pow(facing, 1.4) * (1.5 + 0.8 * streak) * pulse;
	} else if (halo > 0.5) {
		// the air around it: a faint blue haze, thickest looking through its middle
		col = glow_color * pow(facing, 3.0) * (0.09 + 0.12 * n1) * pulse;
	} else {
		// blue plasma tearing along the skin, and two bright threads winding round it
		float skin = pow(facing, 2.0) * (0.25 + 1.2 * streak * streak);
		float thread = pow(max(sin(a * 2.0 + along * 0.55 - TIME * 34.0), 0.0), 20.0) * (0.5 + 0.5 * n2);
		float edge = pow(1.0 - facing, 2.0) * 0.2;
		col = glow_color * (skin * 1.6 + edge) * pulse + hot_color * thread * 0.9 * pow(facing, 0.6);
	}
	ALBEDO = col * intensity * energy * open;
}
