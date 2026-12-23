shader_type spatial;
// Kaiju Car: neon sign faces and video billboards.
// UV = the sign's cell in the lettering atlas. COLOR.rgb = tube colour. UV2.x = the sign's random number.
// UV2.y: 0 = neon lettering on a dark panel, 1 = lettering on a lit panel (light box), 2 = video billboard.
render_mode unshaded;

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform float energy = 3.2;
instance uniform float power = 1.0;

varying vec2 local;

float hash1(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1.0, 0.0)), f.x), mix(hash1(i + vec2(0.0, 1.0)), hash1(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 pal(float t) {
	return 0.5 + 0.5 * cos(6.2831 * (t + vec3(0.0, 0.33, 0.67)));
}

varying flat float rnd;

void vertex() {
	rnd = UV2.x;
}

void fragment() {
	float mode = UV2.y;
	float buzz = 0.9 + 0.1 * sin(TIME * 50.0 + rnd * 40.0);
	float drop = step(0.03, hash1(vec2(floor(TIME * 9.0), rnd * 71.0))) * 0.25 + 0.75;
	float live = power * (power < 0.999 ? step(hash1(vec2(floor(TIME * 20.0), rnd * 13.0)), power * power) : 1.0);
	vec3 col;
	if (mode > 1.5) {
		// video billboard: slow colour fields, hard cuts, moving shapes, a ticker, LED dots
		vec2 q = UV;
		float cut = floor(TIME * 0.33 + rnd * 9.0);
		float sc = hash1(vec2(cut, rnd * 3.0));
		vec2 m = q * vec2(3.0, 2.0) + vec2(TIME * (0.12 + sc * 0.3), sc * 20.0);
		float fld = vnoise2(m) * 0.6 + vnoise2(m * 2.7 + 5.0) * 0.4;
		vec3 a = pal(sc + fld * 0.45);
		vec3 b = pal(sc + 0.5);
		float disc = smoothstep(0.26, 0.24, length((q - vec2(0.35 + 0.3 * sin(TIME * 0.5 + sc * 6.0), 0.55)) * vec2(1.6, 1.0)));
		float bars = step(0.5, fract(q.x * 6.0 - TIME * 0.6)) * step(q.y, 0.2);
		col = mix(a * (0.35 + 0.65 * fld), b, disc * 0.85);
		col = mix(col, vec3(1.0), bars * 0.75);
		float tk = step(0.86, q.y) * step(0.45, hash1(vec2(floor(q.x * 46.0 - TIME * 7.0), cut)));
		col = mix(col, vec3(1.0, 0.95, 0.8), tk);
		vec2 led = fract(UV * vec2(150.0, 84.0));
		col *= 0.55 + 0.45 * smoothstep(0.15, 0.4, led.x) * smoothstep(0.15, 0.4, led.y);
		col *= 0.9 + 0.1 * sin(q.y * 300.0 + TIME * 30.0);
		col *= energy * 0.62 * live;
	} else {
		float ink = texture(atlas, UV).r;
		float halo = texture(atlas, UV, 3.0).r;
		if (mode > 0.5) {
			// light box: lit panel, dark lettering
			vec3 panel = COLOR.rgb * (0.75 + 0.25 * vnoise2(UV * 7.0 + rnd * 5.0));
			col = mix(panel, vec3(0.02), smoothstep(0.35, 0.6, ink)) * energy * 0.55 * live;
		} else {
			vec3 tube = mix(COLOR.rgb, vec3(1.0), smoothstep(0.55, 0.95, ink) * 0.7);
			col = tube * smoothstep(0.25, 0.6, ink) * energy * buzz * drop * live;
			col += COLOR.rgb * halo * 0.5 * live;
			col += COLOR.rgb * 0.012;
		}
	}
	ALBEDO = col;
}
