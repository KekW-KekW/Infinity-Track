shader_type spatial;
// Training monitors: drawn with code, so they keep moving. Vertex colour = colour, vertex alpha * 10 = which picture.
// 1 bars and graphs, 2 a scanning target, 3 scrolling log, 4 the car's route map.
render_mode unshaded, shadows_disabled;
uniform float energy = 1.0;
float h1(float x) { return fract(sin(x * 91.7) * 4375.5); }
float ln(float d, float w) { return 1.0 - smoothstep(w, w + 0.006, abs(d)); }
void fragment() {
	vec2 u = UV;
	float kind = floor(COLOR.a * 10.0 + 0.5);
	float v = 0.0;
	float v2 = 0.0;
	vec2 c = (u - 0.5) * vec2(1.6, 1.0);
	float frame = max(step(0.965, abs(u.x - 0.5) * 2.0), step(0.95, abs(u.y - 0.5) * 2.0));
	if (kind < 1.5) {
		float col = floor(u.x * 18.0);
		float hh = 0.15 + 0.6 * abs(sin(TIME * (0.6 + h1(col)) + col * 1.7)) * h1(col + 3.0);
		v = step(1.0 - u.y, hh) * step(0.2, fract(u.x * 18.0)) * step(0.25, fract(u.y * 22.0)) * step(0.06, u.x) * step(u.x, 0.6);
		v2 = ln(u.y - 0.45 + 0.14 * sin(u.x * 26.0 - TIME * 3.0) * exp(-8.0 * abs(u.x - 0.8)), 0.006) * step(0.64, u.x);
	} else if (kind < 2.5) {
		float r = length(c);
		v = max(ln(r - 0.18, 0.004), max(ln(r - 0.32, 0.004), ln(r - 0.40 - 0.01 * sin(TIME * 3.0), 0.008)));
		float a = atan(c.y, c.x);
		v += (1.0 - smoothstep(0.0, 1.2, mod(a - TIME * 1.4, 6.2832))) * step(r, 0.4) * 0.45;
		v = max(v, max(ln(c.x, 0.002), ln(c.y, 0.002)) * step(r, 0.45));
		vec2 man = abs(c - vec2(0.0, 0.03));       // a statue in the cross-hairs
		v2 = step(length(c - vec2(0.0, -0.13)), 0.045) + step(man.x, 0.065 - 0.1 * max(c.y, 0.0)) * step(man.y, 0.12);
		v2 *= 0.8;
	} else if (kind < 3.5) {
		float row = floor(u.y * 14.0 + TIME * 1.6);
		float w = 0.15 + 0.65 * h1(row);
		float ch = step(0.35, h1(row * 13.0 + floor(u.x * 46.0)));
		v = step(0.06, u.x) * step(u.x, w) * ch * step(0.4, fract(u.y * 14.0 + TIME * 1.6));
		v2 = step(0.82, u.x) * step(u.x, 0.94) * step(0.5, fract(u.y * 6.0)) * step(0.5, h1(floor(u.y * 6.0) + floor(TIME)));
	} else {
		float y = 0.5 + 0.18 * sin(u.x * 7.0);
		v = ln(u.y - y, 0.008);
		for (int i = 0; i < 6; i++) {
			float x = 0.1 + float(i) * 0.16;
			float r = length((u - vec2(x, 0.5 + 0.18 * sin(x * 7.0))) * vec2(1.6, 1.0));
			v = max(v, ln(r - 0.035, 0.007));
		}
		float p = fract(TIME * 0.07);
		v2 = step(length((u - vec2(p, 0.5 + 0.18 * sin(p * 7.0))) * vec2(1.6, 1.0)), 0.028);
	}
	float scan = 0.82 + 0.18 * sin(u.y * 420.0);
	float sweep = exp(-30.0 * abs(fract(u.y - TIME * 0.13) - 0.5));
	vec3 back = COLOR.rgb * 0.055 * (1.0 + sweep);
	vec3 alt = COLOR.gbr * 0.6 + 0.4;
	ALBEDO = (back + COLOR.rgb * max(v * 0.95, frame * 0.5) * scan + alt * v2 * scan) * energy * 1.25;
}
