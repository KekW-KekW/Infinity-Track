shader_type spatial;
// Every leaf, frond and blade is real geometry; COLOR.rgb tints it, COLOR.a says how freely it moves in the trade wind.
// UV.x runs across the leaf (0..1), UV.y along it.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float wind = 1.0;
uniform float gloss = 0.45;
uniform float ribs = 1.0;
varying float tone;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tone = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float f = COLOR.a * COLOR.a * wind;
	float gust = 0.55 + 0.45 * sin(TIME * 0.45 + o.x * 0.06 + o.z * 0.045);
	float ph = TIME * 1.35 + o.x * 0.35 + o.z * 0.27;
	vec3 d = vec3(sin(ph) + 0.6, 0.0, cos(ph * 0.83) * 0.5) * gust * 0.22;
	d += vec3(sin(TIME * 4.3 + w.x * 2.1 + w.y), sin(TIME * 5.1 + w.z * 2.7) * 0.8, cos(TIME * 4.7 + w.z * 1.9)) * 0.028;
	d.y -= length(d.xz) * 0.25;
	mat3 inv = inverse(mat3(MODEL_MATRIX));
	VERTEX += inv * (d * f);
}
void fragment() {
	float rib = abs(UV.x - 0.5) * 2.0;
	float vein = sin(UV.y * 46.0 + rib * 9.0) * 0.5 + 0.5;
	vec3 c = COLOR.rgb * mix(vec3(0.86, 0.92, 0.80), vec3(1.12, 1.05, 0.95), tone);
	c *= mix(1.0, 0.86 + 0.22 * vein, ribs);
	c = mix(c * 1.35 + vec3(0.02, 0.02, 0.0), c, mix(1.0, smoothstep(0.02, 0.14, rib), ribs));
	if (!FRONT_FACING) { c *= vec3(0.92, 0.98, 0.80); }
	ALBEDO = c;
	ROUGHNESS = gloss;
	SPECULAR = 0.4;
	BACKLIGHT = c * vec3(0.75, 0.85, 0.35);
}
