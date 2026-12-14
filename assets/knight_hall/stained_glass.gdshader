shader_type spatial;
// Stained glass for the Black Knight Hall's lancet windows (knight_cathedral.gd). Drawn on a quad that fills the opening
// (UV.x across, UV.y down). Pointed (equilateral) head, a central mullion splitting two lights under trefoil heads, a rose in the
// head, irregular leaded panes of violet, cobalt, ruby, amber and teal glowing with the white blizzard light behind, rain-streak
// grime, and jagged holes where the glass has been smashed out (the blizzard outside shows through them).
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;
uniform float width_m = 2.0;   // opening width in metres
uniform float height_m = 6.0;  // sill to apex in metres
uniform float broken = 0.0;    // 0 = intact, 1 = mostly smashed out
uniform float seed = 0.0;
uniform float glow = 1.0;
uniform bool mullion = true;
uniform vec3 lead_color : source_color = vec3(0.025, 0.022, 0.03);

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.13) * 43758.5453); }
vec2 h22(vec2 p) { return vec2(h21(p), h21(p + 19.19)); }
float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
// Voronoi: distance to the nearest cell edge (x) and the cell id (yz).
vec3 voronoi(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	vec2 mg = vec2(0.0);
	vec2 mr = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j));
		vec2 o = h22(n + g) * 0.8 + 0.1;
		vec2 r = g + o - f;
		float d = dot(r, r);
		if (d < md) { md = d; mr = r; mg = g; }
	}
	md = 8.0;
	for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) {
		vec2 g = mg + vec2(float(i), float(j));
		vec2 o = h22(n + g) * 0.8 + 0.1;
		vec2 r = g + o - f;
		if (dot(mr - r, mr - r) > 0.00001) { md = min(md, dot(0.5 * (mr + r), normalize(r - mr))); }
	}
	return vec3(md, n + mg);
}
vec3 palette(float k) {
	if (k < 0.34) return vec3(0.62, 0.58, 0.78);      // pale lavender
	if (k < 0.56) return vec3(0.76, 0.76, 0.84);      // clouded white
	if (k < 0.72) return vec3(0.38, 0.27, 0.64);      // violet
	if (k < 0.84) return vec3(0.27, 0.34, 0.6);       // slate blue
	if (k < 0.93) return vec3(0.6, 0.27, 0.45);       // faded rose
	return vec3(0.72, 0.58, 0.36);                    // old amber
}
void fragment() {
	float u = (UV.x - 0.5) * width_m;          // metres from the centre line
	float v = (1.0 - UV.y) * height_m;         // metres above the sill
	float hw = width_m * 0.5;
	float spring = height_m - 0.866 * width_m;
	// Pointed head: inside both arcs (radius = width, centres on the far springing points).
	float in_head = step(length(vec2(u - hw, v - spring)), width_m) * step(length(vec2(u + hw, v - spring)), width_m);
	float inside = v < spring ? 1.0 : in_head;
	if (inside < 0.5) { discard; }
	// Edge distance for the outer lead border.
	float edge = min(hw - abs(u), v);
	if (v >= spring) { edge = min(width_m - length(vec2(u - hw, v - spring)), width_m - length(vec2(u + hw, v - spring))); edge = min(edge, hw - abs(u) + 1.0); }
	float lead = 1.0 - smoothstep(0.035, 0.05, edge);
	// Tracery bars (painted as thick lead where the stone tracery sits in front).
	float lw = width_m * 0.5;
	if (mullion && width_m > 1.3) {
		lead = max(lead, (1.0 - smoothstep(0.04, 0.06, abs(u))) * step(v, spring + 0.05));
		// Trefoil heads of the two lights.
		for (int s = -1; s <= 1; s += 2) {
			vec2 c = vec2(float(s) * lw * 0.5, spring - lw * 0.15);
			float ring = abs(length(vec2(u, v) - c) - lw * 0.42);
			lead = max(lead, 1.0 - smoothstep(0.03, 0.05, ring));
		}
		// Rose in the head.
		vec2 rc = vec2(0.0, spring + 0.45 * width_m);
		float rr = length(vec2(u, v) - rc);
		lead = max(lead, 1.0 - smoothstep(0.03, 0.05, abs(rr - 0.28 * width_m)));
		float ang = atan(u - rc.x, v - rc.y);
		float spokes = abs(sin(ang * 3.0)) * rr;
		lead = max(lead, (1.0 - smoothstep(0.02, 0.035, spokes)) * step(rr, 0.28 * width_m));
	}
	// Leaded panes.
	vec3 vo = voronoi(vec2(u, v) * 5.0);
	lead = max(lead, 1.0 - smoothstep(0.018, 0.04, vo.x));
	float pk = h21(vo.yz);
	vec3 col = palette(pk);
	// Centuries of soot and frost: most of the colour has gone out of the glass, leaving clouded lavender-grey.
	col = mix(col, vec3(dot(col, vec3(0.333))) * vec3(0.9, 0.86, 1.0), 0.32);
	// Saint-window bands: brighter lilac/gold toward the head, deeper colours low down.
	col = mix(col, col * vec3(1.1, 1.0, 1.15), smoothstep(spring * 0.5, height_m, v));
	// Hand-blown glass: streaky density inside each pane and seeds of brighter light.
	float streak = vnoise(vec2(u * 14.0 + pk * 30.0, v * 2.0)) * 0.35 + vnoise(vec2(u, v) * 9.0) * 0.25;
	col *= 0.62 + streak;
	// Painted grisaille line-work on some panes.
	float paint = step(0.6, pk) * smoothstep(0.55, 0.62, vnoise(vec2(u, v) * 18.0 + pk * 7.0));
	col *= 1.0 - paint * 0.6;
	// Grime and frost creeping in from the edges.
	float grime = smoothstep(0.0, 0.6, edge) * 0.4 + 0.6;
	float frost = (1.0 - smoothstep(0.0, 0.5, edge)) * vnoise(vec2(u, v) * 6.0);
	col = mix(col * grime, vec3(0.85, 0.9, 1.0), frost * 0.45);
	// Smashed-out holes: jagged, whole panes missing near the worst damage (bottom and one side first).
	float dmg = broken * (1.25 - v / height_m * 0.7) + (vnoise(vec2(u, v) * 1.3 + seed) - 0.5) * 0.9;
	float pane_gone = step(1.0 - broken * 0.85, h21(vo.yz + 3.7)) * step(0.35, dmg);
	float crack_hole = step(0.62, dmg + vnoise(vec2(u, v) * 7.0) * 0.25 - 0.12);
	if (lead < 0.5 && (pane_gone > 0.5 || crack_hole > 0.5)) { discard; }
	// Cracks across the surviving glass near the holes.
	float cr = abs(vnoise(vec2(u, v) * 11.0 + seed * 3.0) - 0.5);
	float crack = (1.0 - smoothstep(0.0, 0.02, cr)) * smoothstep(0.1, 0.5, dmg);
	col = mix(col, vec3(0.92, 0.95, 1.0), crack * 0.6);
	float flicker = 0.92 + 0.08 * vnoise(vec2(TIME * 0.7, seed));
	vec3 glass = col * glow * 0.9 * flicker;
	ALBEDO = mix(glass, lead_color, lead);
}
