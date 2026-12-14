shader_type spatial;
// Island ground: sand, jungle floor, trampled path and triplanar rock blended by vertex colour (R turf, G rock, B path, A occlusion),
// wet swash band at the water line, rippling caustics on everything below it.
uniform sampler2D sand_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sand_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sand_r : repeat_enable, filter_linear_mipmap;
uniform sampler2D turf_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D turf_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D turf_r : repeat_enable, filter_linear_mipmap;
uniform sampler2D rock_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_r : repeat_enable, filter_linear_mipmap;
uniform sampler2D foam_tex : repeat_enable, filter_linear_mipmap;
uniform float water_y = -0.12;
uniform vec3 sand_tint : source_color = vec3(0.94, 0.87, 0.78);
uniform vec3 path_tint : source_color = vec3(0.70, 0.64, 0.56);
varying vec3 wpos;
varying vec3 wn;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

vec2 unpack(vec3 t) { return t.xy * 2.0 - 1.0; }

void fragment() {
	vec2 p = wpos.xz;
	vec3 N = normalize(wn);
	float macro = texture(foam_tex, p / 41.0).b;
	float macro2 = texture(foam_tex, p / 9.0 + 0.3).b;

	vec2 su = p / 3.0;
	vec2 su2 = vec2(p.y, -p.x) / 7.3 + 0.37;
	vec3 sand = mix(texture(sand_a, su).rgb, texture(sand_a, su2).rgb, 0.4) * sand_tint * mix(0.82, 1.08, macro);
	sand = mix(vec3(dot(sand, vec3(0.3, 0.59, 0.11))), sand, 0.66) * 1.06; // coral sand: pale, the sun adds the gold
	vec2 sn = unpack(texture(sand_n, su).xyz) * 0.8 + unpack(texture(sand_n, su2).xyz).yx * vec2(-1.0, 1.0) * 0.2;
	sn *= mix(0.25, 0.8, smoothstep(0.45, 0.7, macro2)); // wind ripples come in patches
	float sr = texture(sand_r, su).g;

	vec2 tu = p / 2.6;
	vec2 tu2 = vec2(-p.y, p.x) / 6.1 + 0.19;
	vec3 turf = mix(texture(turf_a, tu).rgb, texture(turf_a, tu2).rgb, 0.35) * mix(vec3(0.72, 0.78, 0.6), vec3(1.12, 1.06, 0.82), macro);
	vec2 tn = unpack(texture(turf_n, tu).xyz);
	float tr = texture(turf_r, tu).g;

	// Triplanar rock.
	vec3 w3 = pow(abs(N), vec3(4.0));
	w3 /= w3.x + w3.y + w3.z;
	vec3 rp = wpos / 4.2;
	vec3 rock = texture(rock_a, rp.zy).rgb * w3.x + texture(rock_a, rp.xz).rgb * w3.y + texture(rock_a, rp.xy).rgb * w3.z;
	vec2 rx = unpack(texture(rock_n, rp.zy).xyz);
	vec2 ry = unpack(texture(rock_n, rp.xz).xyz);
	vec2 rz = unpack(texture(rock_n, rp.xy).xyz);
	vec3 rnw = normalize(N + (vec3(0.0, -rx.y, rx.x) * w3.x + vec3(ry.x, 0.0, -ry.y) * w3.y + vec3(rz.x, -rz.y, 0.0) * w3.z) * 1.1);
	float rr = texture(rock_r, rp.xz).g;

	// Height-aware blending keeps grass clumps and stones crisp instead of a soft airbrush.
	float th = dot(turf, vec3(0.5)) + macro2 * 0.5;
	float wt = smoothstep(0.35, 0.65, COLOR.r + (th - 0.5) * 0.55);
	float wr = smoothstep(0.35, 0.6, COLOR.g + (dot(rock, vec3(0.4)) - 0.25) * 0.5 + (macro2 - 0.5) * 0.3);
	float wp = COLOR.b * (0.75 + 0.5 * (macro2 - 0.5));
	vec3 col = mix(sand, sand * path_tint, wp);
	col = mix(col, turf, wt * (1.0 - wp * 0.85));
	col = mix(col, rock, wr);
	sn *= 1.0 - 0.75 * wp; // trodden flat: no wind ripples
	vec2 tsn = mix(sn, tn, wt * (1.0 - wp * 0.85));
	vec3 nw = normalize(N + vec3(tsn.x, 0.0, -tsn.y) * 0.75);
	nw = normalize(mix(nw, rnw, wr));
	float rough = max(mix(mix(sr, tr, wt), rr, wr), 0.80);

	// Wet swash band.
	float n1 = texture(foam_tex, p / 17.0 + TIME * 0.006).b;
	float line = water_y + 0.05 + 0.035 * sin(TIME * 0.55 + n1 * 9.0 + p.x * 0.05) + (macro2 - 0.5) * 0.06;
	float wet = 1.0 - smoothstep(line, line + 0.09, wpos.y);
	float damp = 1.0 - smoothstep(line + 0.05, line + 0.30, wpos.y);
	// Level ground inland (paths, the arena) lies near the same height but never gets washed.
	float shore = 1.0 - smoothstep(0.02, 0.25, COLOR.r + COLOR.b);
	wet *= max(shore, smoothstep(0.0, 0.05, water_y - wpos.y));
	damp *= shore;
	col *= mix(1.0, 0.80, damp) * mix(1.0, 0.62, wet);
	rough = mix(rough, 0.16, wet * (1.0 - wr * 0.4));
	nw = normalize(mix(nw, N, wet * 0.5));

	// Caustics + weed tint under water.
	float vd = water_y - wpos.y;
	float under = smoothstep(0.0, 0.12, vd);
	vec2 cu = p / 3.1;
	float ca = min(texture(foam_tex, cu + TIME * vec2(0.021, 0.013)).g, texture(foam_tex, cu * 1.31 - TIME * vec2(0.017, 0.022) + 0.4).g);
	col *= 1.0 + under * (pow(ca, 1.6) * 3.2 - 0.18) * (1.0 - smoothstep(2.0, 6.0, vd));
	col = mix(col, col * vec3(0.55, 0.72, 0.55), smoothstep(0.5, 0.75, macro) * smoothstep(0.35, 0.9, vd) * 0.8);

	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = mix(0.22, 0.6, wet);
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
