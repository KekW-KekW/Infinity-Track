shader_type spatial;
// Overlay laid on the Lord of Snow's plate armour (material_overlay over the Mixamo Paladin): cold silver-blue plate, rime in the
// joints, snow on top surfaces, faintly etched runes that glow cyan, and two states:
//   statue = 1 : asleep on the throne, sealed in clear ice (glossy, pale, glinting), runes dark
//   flash       : white-blue hit flash.   charge: the runes flare while he winds up a blow.
render_mode blend_mix, cull_back, depth_draw_never, specular_schlick_ggx;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float statue = 0.0;
uniform float flash = 0.0;
uniform float charge = 0.0;
uniform float rune_glow = 1.0;
uniform float uv_scale = 2.4;
varying vec3 wn;

float hash1(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float seg(vec2 p, vec2 a, vec2 b, float w) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return 1.0 - smoothstep(w, w * 1.8, length(pa - ba * h));
}

// Runes etched in rows on the plates (atlas space, so they stay on the metal as it moves).
float runes(vec2 uv) {
	vec2 q = uv * vec2(26.0, 18.0);
	vec2 id = floor(q);
	vec2 f = fract(q);
	if (hash1(id * 0.37) < 0.55) { return 0.0; }
	float g = 0.0;
	for (int k = 0; k < 3; k++) {
		vec2 a = vec2(hash1(id + float(k) * 3.1), hash1(id + float(k) * 5.7)) * 0.7 + 0.15;
		vec2 b = vec2(hash1(id + float(k) * 7.3), hash1(id + float(k) * 1.9)) * 0.7 + 0.15;
		g = max(g, seg(f, a, b, 0.05));
	}
	return g;
}

void vertex() {
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	VERTEX += NORMAL * (0.003 + statue * 0.012);
}

void fragment() {
	vec4 a = texture(grime, UV * uv_scale);
	vec4 b = texture(grime, UV * uv_scale * 3.3 + 0.41);
	float f = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	float rime = smoothstep(0.62, 0.8, a.g * 0.6 + b.r * 0.4);
	float snow = smoothstep(0.6, 0.9, wn.y + (b.g - 0.5) * 0.5);
	// awake: a thin cold glaze that turns the dark plate silver-blue
	vec3 plate = mix(vec3(0.42, 0.56, 0.68), vec3(0.82, 0.92, 1.0), rime);
	plate = mix(plate, vec3(0.94, 0.97, 1.0), snow * 0.85);
	float glaze_a = 0.38 + rime * 0.35 + snow * 0.5;
	// asleep: sealed in ice
	float glint = step(0.996, hash1(floor(UV * 340.0) + floor(TIME * 3.0))) * statue;
	vec3 ice = mix(vec3(0.62, 0.80, 0.92), vec3(0.93, 0.98, 1.0), clamp(f * 1.4 + b.a * 0.3, 0.0, 1.0));
	vec3 col = mix(plate, ice, statue);
	float alpha = mix(glaze_a, 0.72 + 0.25 * f, statue);
	float r = runes(UV) * (1.0 - statue) * rune_glow;
	vec3 rune_col = vec3(0.2, 0.85, 1.0) * (0.9 + 0.5 * sin(TIME * 2.3 + UV.y * 30.0)) * (1.0 + charge * 3.0);
	col = mix(col, vec3(0.85, 0.97, 1.0), flash);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.35, 0.6, snow), 0.06, statue);
	METALLIC = mix(0.55, 0.0, statue);
	SPECULAR = 0.75;
	EMISSION = rune_col * r * 1.6 + vec3(0.15, 0.6, 0.95) * f * (0.35 + statue * 0.4 + charge * 0.8) + vec3(0.9, 0.97, 1.0) * glint * 3.0 + vec3(0.6, 0.9, 1.0) * flash * 1.2;
	ALPHA = clamp(max(alpha, r) + flash * 0.6, 0.0, 1.0);
}
