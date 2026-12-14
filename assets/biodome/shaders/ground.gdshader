shader_type spatial;
// Biodome forest floor: moss and leaf litter, trodden dirt trails, triplanar rock on the steep banks, and a wet pebbly stream bed.
// Vertex colour: R moss, G rock, B trail, A occlusion. UV2.x = wetness (stream / pond bed).
uniform sampler2D turf_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D turf_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D dirt_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 dirt_tint : source_color = vec3(0.50, 0.42, 0.34);
uniform vec3 moss_tint : source_color = vec3(0.70, 0.80, 0.52);
varying vec3 wpos;
varying vec3 wn;
varying float wetv;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	wetv = UV2.x;
}

vec2 unpack(vec3 t) { return t.xy * 2.0 - 1.0; }
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 p = wpos.xz;
	vec3 N = normalize(wn);
	float macro = texture(noise_tex, p / 37.0).b;
	float macro2 = texture(noise_tex, p / 8.3 + 0.21).b;

	vec2 tu = p / 2.4;
	vec2 tu2 = vec2(-p.y, p.x) / 5.7 + 0.31;
	vec3 moss = mix(texture(turf_a, tu).rgb, texture(turf_a, tu2).rgb, 0.4);
	moss *= moss_tint * mix(vec3(0.78, 0.82, 0.70), vec3(1.10, 1.08, 0.86), macro);
	vec2 mn = unpack(texture(turf_n, tu).xyz);

	vec2 du = p / 2.0;
	vec3 dirt = mix(texture(dirt_a, du).rgb, texture(dirt_a, vec2(du.y, -du.x) * 0.53 + 0.17).rgb, 0.45) * dirt_tint;
	dirt = mix(vec3(dot(dirt, vec3(0.33))), dirt, 0.6) * mix(0.72, 1.0, macro2);
	vec2 dn = unpack(texture(dirt_n, du).xyz) * 0.6;

	vec3 w3 = pow(abs(N), vec3(4.0));
	w3 /= w3.x + w3.y + w3.z;
	vec3 rp = wpos / 3.4;
	vec3 rock = texture(rock_a, rp.zy).rgb * w3.x + texture(rock_a, rp.xz).rgb * w3.y + texture(rock_a, rp.xy).rgb * w3.z;
	vec2 rx = unpack(texture(rock_n, rp.zy).xyz);
	vec2 ry = unpack(texture(rock_n, rp.xz).xyz);
	vec2 rz = unpack(texture(rock_n, rp.xy).xyz);
	vec3 rnw = normalize(N + (vec3(0.0, -rx.y, rx.x) * w3.x + vec3(ry.x, 0.0, -ry.y) * w3.y + vec3(rz.x, -rz.y, 0.0) * w3.z) * 1.1);

	float steep = 1.0 - smoothstep(0.55, 0.85, N.y);
	float wr = clamp(max(COLOR.g, steep * 0.9) + (macro2 - 0.5) * 0.3, 0.0, 1.0);
	wr = smoothstep(0.35, 0.65, wr);
	float wt = smoothstep(0.3, 0.7, COLOR.b + (dot(moss, vec3(0.5)) - 0.35) * 0.6 + (macro2 - 0.5) * 0.25);
	vec3 col = mix(moss, dirt, wt);
	// moss creeps over the trail edges, darker earth where it meets them
	col *= 1.0 - 0.18 * (smoothstep(0.25, 0.5, COLOR.b) - smoothstep(0.5, 0.8, COLOR.b));
	col = mix(col, rock, wr);
	vec2 tn = mix(mn, dn, wt);
	vec3 nw = normalize(N + vec3(tn.x, 0.0, -tn.y) * 0.7);
	nw = normalize(mix(nw, rnw, wr));
	float rough = mix(mix(0.92, 0.86, wt), 0.8, wr);

	// stream bed: dark wet gravel and smooth stones, glossy
	float wet = clamp(wetv, 0.0, 1.0);
	vec3 bed = mix(vec3(0.13, 0.12, 0.10), vec3(0.24, 0.23, 0.19), macro2);
	bed = mix(bed, rock * 0.6, 0.25);
	col = mix(col, bed, smoothstep(0.35, 0.8, wet));
	col *= mix(1.0, 0.72, smoothstep(0.05, 0.4, wet));
	rough = mix(rough, 0.22, smoothstep(0.2, 0.7, wet));

	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = mix(0.3, 0.6, wet);
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.45;
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
