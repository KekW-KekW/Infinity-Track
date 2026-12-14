shader_type spatial;
// Race asphalt. UV = metres on the track (x sideways, + towards the infield; y along the lap). UV2.x = where the racing line runs,
// UV2.y = how hard karts brake here. Paint, grid slots, start line, rubber and skid marks are all drawn from those numbers.
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D road_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D road_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D pen : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float half_w = 7.0;
uniform float lap = 680.0;
uniform float grid_rows = 5.0;
uniform float grid_step = 6.0;
uniform float grid_first = 5.0;
uniform float grid_lane = 3.0;
uniform vec3 runoff_a : source_color = vec3(0.07, 0.20, 0.34);
uniform vec3 runoff_b : source_color = vec3(0.10, 0.34, 0.46);

float band(float x, float c, float w) { float f = fwidth(x) + 0.004; return 1.0 - smoothstep(w - f, w + f, abs(x - c)); }
float box(vec2 p, vec2 c, vec2 h) { return band(p.x, c.x, h.x) * band(p.y, c.y, h.y); }

void fragment() {
	vec2 p = UV;
	float s = p.y > lap * 0.5 ? p.y - lap : p.y;
	vec4 g1 = texture(grime, p.yx * vec2(0.011, 0.045));
	vec4 g2 = texture(grime, p.yx * vec2(0.05, 0.23) + 0.31);
	vec4 g3 = texture(grime, p * 0.37);
	// Laid in strips: each paving run has its own tone, with a sealed joint between runs.
	float run = floor(p.y / 43.0);
	float half_side = step(0.0, p.x + sin(run * 4.0) * 1.5);
	float tone = fract(sin(run * 12.71 + half_side * 5.3) * 437.5);
	vec4 a = texture(road_a, p * 0.21 + vec2(run * 0.37, 0.0));
	vec2 nm = texture(road_n, p * 0.21 + vec2(run * 0.37, 0.0)).xy * 2.0 - 1.0;
	vec3 col = a.rgb * mix(1.5, 2.1, tone) * mix(vec3(1.0, 0.97, 0.95), vec3(0.94, 0.98, 1.08), g1.g);
	float rough = a.a;
	float joint = max(band(p.x, -sin(run * 4.0) * 1.5, 0.035), band(fract(p.y / 43.0) * 43.0, 0.2, 0.05)) * 0.75;
	col = mix(col, vec3(0.02), joint);
	rough = mix(rough, 0.45, joint);
	// Rubber laid down on the racing line, marbles of it thrown to the sides.
	float off = p.x - UV2.x;
	float rub = exp(-off * off / 3.4) * (0.45 + 0.6 * g2.g);
	col *= 1.0 - 0.5 * clamp(rub, 0.0, 1.0);
	rough = mix(rough, 0.55, clamp(rub, 0.0, 1.0) * 0.7);
	float marb = smoothstep(0.62, 0.74, g3.r * 0.6 + g3.g * 0.4) * smoothstep(1.8, 3.2, abs(off)) * (1.0 - smoothstep(3.4, 5.0, abs(off)));
	col *= 1.0 - 0.45 * marb;
	// Twin skid marks into the braking zones.
	float lanes = 0.0;
	for (int k = 0; k < 4; k++) {
		float c = UV2.x + (float(k) - 1.5) * 1.15 + sin(p.y * 0.05 + float(k) * 2.1) * 0.5;
		float on = smoothstep(0.50, 0.60, texture(grime, vec2(p.y * 0.013 + float(k) * 0.27, 0.13 + float(k) * 0.2)).g);
		lanes = max(lanes, max(band(p.x, c - 0.42, 0.1), band(p.x, c + 0.42, 0.1)) * on);
	}
	col *= 1.0 - 0.78 * lanes * smoothstep(0.12, 0.5, UV2.y) * (0.7 + 0.3 * g3.b);
	// Pen strokes, like the rest of the train.
	vec3 pn = texture(pen, p * 0.14).rgb;
	col *= 1.0 - (pn.b * 0.22 + pn.g * 0.16);
	// ---- paint
	float worn = smoothstep(0.30, 0.46, g3.g * 0.5 + g2.r * 0.3 + g3.a * 0.2) * (1.0 - 0.55 * clamp(rub, 0.0, 1.0));
	float ax = abs(p.x);
	float white = band(ax, half_w - 0.32, 0.12);
	// Start line: three rows of checks between two solid lines.
	if (abs(s) < 1.6) {
		vec2 q = floor(vec2((p.x + half_w) / 0.5, (s + 0.75) / 0.5));
		float chk = mod(q.x + q.y, 2.0);
		float in_chk = band(s, 0.0, 0.75) * step(ax, half_w - 0.45);
		col = mix(col, vec3(0.018), in_chk * (1.0 - chk) * 0.9);
		white = max(white, in_chk * chk);
		white = max(white, max(band(s, 1.05, 0.1), band(s, -1.05, 0.1)) * step(ax, half_w - 0.45));
	}
	// Grid slots: an open bracket in front of every kart, staggered.
	if (s < -1.6 && s > -grid_first - grid_rows * grid_step) {
		for (int c = 0; c < 2; c++) {
			float stag = c == 0 ? 0.0 : grid_step * 0.5;
			float row = floor((-s - grid_first - stag + 3.6) / grid_step);
			float s0 = -(grid_first + stag + row * grid_step) + 1.9;
			float cx = c == 0 ? -grid_lane : grid_lane;
			if (row >= 0.0 && row < grid_rows) {
				white = max(white, box(vec2(p.x, s), vec2(cx, s0), vec2(1.2, 0.07)));
				white = max(white, box(vec2(abs(p.x - cx), s), vec2(1.13, s0 - 0.45), vec2(0.07, 0.5)));
			}
		}
	}
	// Direction arrows on the straights, stretched for the driver's eye.
	float cell = fract((p.y - 62.0) / 97.0) * 97.0;
	float stem = box(vec2(p.x, cell), vec2(0.0, 4.0), vec2(0.16, 2.2));
	float head = step(6.0, cell) * step(cell, 8.6) * (1.0 - smoothstep(0.0, 0.03, abs(p.x) - (8.6 - cell) * 0.32));
	white = max(white, max(stem, head) * step(UV2.y, 0.25) * 0.8);
	col = mix(col, vec3(0.80, 0.79, 0.75) * (0.78 + 0.3 * g2.a), clamp(white, 0.0, 1.0) * mix(0.45, 1.0, worn));
	rough = mix(rough, 0.6, white * worn);
	// Painted run-off strip outside the line.
	float out_ = smoothstep(half_w - 0.02, half_w + 0.02, ax);
	float st = step(0.5, fract((p.y + ax * 1.0) / 3.0));
	vec3 ro = mix(runoff_a, runoff_b, st) * (0.55 + 0.75 * a.r * 3.0) * (0.7 + 0.5 * g2.g);
	ro = mix(col, ro, smoothstep(0.24, 0.40, g3.g * 0.6 + g2.r * 0.4));
	col = mix(col, ro, out_);
	ALBEDO = col;
	ROUGHNESS = clamp(rough - 0.18 * smoothstep(0.55, 0.8, g1.r), 0.25, 1.0);
	SPECULAR = 0.5;
	NORMAL_MAP = vec3(nm * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = 0.8 * (1.0 - 0.6 * white);
}
