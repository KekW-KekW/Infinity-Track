shader_type spatial;
// Blood-red stained glass for the Ritual Car's lancet windows (ritual_chamber_builder.gd). Drawn on a quad that fills the
// opening behind the stone tracery (UV.x across, UV.y down). Leaded diamond quarries in ruby, garnet and ember amber, a
// border of small oblong panes, and a slit-pupilled eye in a ringed medallion. A slow fire burns somewhere behind it.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform float width_m = 2.1;
uniform float height_m = 4.7;
// Height of the springing above the sill; the pointed head rises from here.
uniform float spring_m = 2.8;
uniform float seed = 0.0;
uniform float glow = 1.6;
// 0..1: the whole window flares (the rite).
uniform float flare = 0.0;
uniform vec3 lead_color : source_color = vec3(0.02, 0.012, 0.014);

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.13) * 43758.5453); }
float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
vec3 pane(float k) {
	if (k < 0.3) return vec3(0.55, 0.012, 0.02);    // ruby
	if (k < 0.55) return vec3(0.3, 0.004, 0.018);   // garnet
	if (k < 0.75) return vec3(0.82, 0.05, 0.03);    // blood
	if (k < 0.9) return vec3(0.95, 0.2, 0.04);      // ember
	return vec3(1.0, 0.5, 0.14);                    // amber
}
float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}
void fragment() {
	float u = (UV.x - 0.5) * width_m;
	float v = (1.0 - UV.y) * height_m;
	float hw = width_m * 0.5;
	float rise = height_m - spring_m;
	// pointed head: inside both arcs
	float off = (rise * rise - hw * hw) / (2.0 * hw);
	float r = hw + off;
	float in_head = step(length(vec2(u - off, v - spring_m)), r) * step(length(vec2(u + off, v - spring_m)), r);
	float inside = v < spring_m ? 1.0 : in_head;
	if (inside < 0.5) {
		discard;
	}
	// distance to the opening's edge (for the border band)
	float edge = hw - abs(u);
	if (v > spring_m) {
		edge = min(r - length(vec2(u - off, v - spring_m)), r - length(vec2(u + off, v - spring_m)));
	}
	edge = min(edge, v);
	vec3 col;
	float lead = 0.0;
	float border_w = 0.17;
	if (edge < border_w) {
		// border: oblong panes running round the opening
		float run = (abs(u) > hw - border_w * 1.5 && v < spring_m) ? v : u + v * 0.7;
		float id = floor(run / 0.34);
		float fr = fract(run / 0.34);
		lead = max(lead, 1.0 - smoothstep(0.0, 0.05, min(fr, 1.0 - fr)));
		lead = max(lead, 1.0 - smoothstep(0.0, 0.022, abs(edge - border_w)));
		col = mix(vec3(0.9, 0.3, 0.06), vec3(0.5, 0.02, 0.02), step(0.5, h21(vec2(id, 7.0))));
	} else {
		// diamond quarries
		vec2 d = vec2(u / 0.3 + v / 0.42, u / 0.3 - v / 0.42);
		vec2 id = floor(d);
		vec2 fr = fract(d);
		float e = min(min(fr.x, 1.0 - fr.x), min(fr.y, 1.0 - fr.y));
		lead = max(lead, 1.0 - smoothstep(0.03, 0.075, e));
		float k = h21(id);
		col = pane(k) * (0.72 + 0.5 * h21(id + 3.7));
	}
	// medallion: a ring round a slit-pupilled eye, two thirds of the way up
	vec2 mc = vec2(0.0, spring_m * 0.62);
	float mr = hw * 0.62;
	vec2 mp = vec2(u, v) - mc;
	float md = length(mp);
	if (md < mr) {
		float ring = abs(md - mr * 0.86);
		lead = 1.0 - smoothstep(0.012, 0.03, abs(md - mr * 0.985));
		lead = max(lead, 1.0 - smoothstep(0.012, 0.028, ring));
		col = vec3(0.24, 0.0, 0.012);
		// rays between the ring and the eye
		float ang = atan(mp.y, mp.x);
		float rays = abs(fract(ang / TAU * 12.0) - 0.5);
		if (md > mr * 0.52 && md < mr * 0.86) {
			col = mix(vec3(0.95, 0.24, 0.04), vec3(0.4, 0.0, 0.015), step(0.25, rays));
			lead = max(lead, 1.0 - smoothstep(0.0, 0.035, abs(rays - 0.25) * md * 2.0));
		}
		// the eye: an almond (two arcs), amber iris, black slit
		float ew = mr * 0.5;
		float almond = max(length(mp - vec2(0.0, -ew * 0.75)), length(mp + vec2(0.0, -ew * 0.75))) - ew * 1.25;
		if (almond < 0.0) {
			col = vec3(1.0, 0.62, 0.2);
			float iris = length(mp);
			col = mix(vec3(1.0, 0.86, 0.5), col, smoothstep(ew * 0.2, ew * 0.42, iris));
			float slit = abs(mp.x) - ew * 0.075 * (1.0 - pow(abs(mp.y) / (ew * 0.5), 2.0));
			col = mix(vec3(0.03, 0.0, 0.0), col, smoothstep(0.0, 0.012, slit));
		}
		lead = max(lead, 1.0 - smoothstep(0.012, 0.03, abs(almond)));
	}
	// uneven hand-blown glass, soot at the edges, a slow fire behind
	float streak = vnoise(vec2(u * 3.0, v * 1.1)) * 0.5 + vnoise(vec2(u * 11.0, v * 7.0)) * 0.5;
	float fire = 0.72 + 0.28 * sin(TIME * 1.7 + v * 0.8 + seed * 5.0) * sin(TIME * 0.9 + u * 2.0 + seed);
	float grime = smoothstep(0.0, 0.5, edge) * 0.7 + 0.3;
	vec3 lit = col * (0.6 + 0.8 * streak) * fire * grime * glow * (1.0 + flare * 1.6);
	lit += vec3(1.0, 0.3, 0.1) * flare * 0.25 * streak;
	ALBEDO = mix(lit, lead_color, clamp(lead, 0.0, 1.0));
}
