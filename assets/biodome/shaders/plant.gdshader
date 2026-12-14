shader_type spatial;
// Ferns, grass, flytrap-edge plants and bio-luminescent flora: every frond is real geometry. COLOR.rgb tints it, COLOR.a says how
// freely it sways. UV.x runs across a leaf (0..1), UV.y along it. glow > 0 makes the tips shine (cyan / violet bio-flora).
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float wind = 1.0;
uniform float gloss = 0.5;
uniform float glow = 0.0;
uniform vec3 glow_col : source_color = vec3(0.3, 0.9, 1.0);
uniform float fringe = 0.0; // > 0: hanging moss, the ribbon frays into uneven strings toward its tip
varying float tone;
varying float tipv;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tone = fract(sin(dot(floor(w.xz * 0.5), vec2(12.9898, 78.233))) * 43758.5453);
	tipv = UV.y;
	float f = COLOR.a * COLOR.a * wind;
	float ph = TIME * 1.1 + w.x * 0.45 + w.z * 0.37;
	vec3 d = vec3(sin(ph), 0.0, cos(ph * 0.83) * 0.6) * 0.07;
	d += vec3(sin(TIME * 3.3 + w.x * 2.1 + w.y), 0.0, cos(TIME * 2.9 + w.z * 1.9)) * 0.02;
	mat3 inv = inverse(mat3(MODEL_MATRIX));
	VERTEX += inv * (d * f);
}
void fragment() {
	if (fringe > 0.0) {
		float sx = UV.x * 9.0;
		float id = floor(sx);
		float hs = fract(sin(id * 91.7 + floor(UV.y * 0.0) + COLOR.r * 37.0) * 43758.5453);
		float strand = abs(fract(sx + sin(UV.y * 9.0 + id) * 0.18) - 0.5) * 2.0;
		float solid = 1.0 - smoothstep(0.05, 0.35, UV.y);
		if (UV.y > 0.45 + hs * 0.55 || (strand > mix(0.55, 1.01, solid) )) { discard; }
	}
	float rib = abs(UV.x - 0.5) * 2.0;
	float vein = sin(UV.y * 40.0 + rib * 8.0) * 0.5 + 0.5;
	vec3 c = pow(COLOR.rgb, vec3(2.2)) * mix(vec3(0.85, 0.92, 0.80), vec3(1.1, 1.05, 0.92), tone);
	c *= 0.88 + 0.2 * vein;
	c = mix(c * 1.3, c, smoothstep(0.02, 0.15, rib));
	if (!FRONT_FACING) { c *= vec3(0.9, 0.97, 0.8); }
	ALBEDO = c;
	ROUGHNESS = gloss;
	SPECULAR = 0.35;
	BACKLIGHT = c * vec3(0.45, 0.55, 0.3);
	if (glow > 0.0) {
		float pulse = 0.75 + 0.25 * sin(TIME * 1.7 + tone * 6.283);
		EMISSION = glow_col * glow * pulse * (0.25 + smoothstep(0.35, 1.0, tipv) * 1.2 + (1.0 - smoothstep(0.0, 0.2, rib)) * 0.4);
	}
}
