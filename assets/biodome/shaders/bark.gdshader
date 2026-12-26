shader_type spatial;
// Fallen logs, stumps, exposed roots and hanging vines: bark wrapped along the wood (UV.x around in metres, UV.y along), green moss
// on whatever faces the sky, a few glowing bio-knots where glow > 0.
uniform sampler2D bark_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bark_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D turf_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.82, 0.72, 0.62);
uniform float moss = 0.8;
uniform float uv_scale = 0.7;
uniform float glow = 0.0;
uniform float wind = 0.0;
varying vec3 wn;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (wind > 0.0) {
		float f = (1.0 - COLOR.a) * wind;
		VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(sin(TIME * 1.3 + wpos.x * 0.7 + wpos.z * 0.4), 0.0, cos(TIME * 1.1 + wpos.z * 0.6)) * 0.08 * f;
	}
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}
void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 col = texture(bark_a, vec2(uv.y, uv.x)).rgb * tint * COLOR.rgb;
	vec2 bn = texture(bark_n, vec2(uv.y, uv.x)).xy * 2.0 - 1.0;
	float m1 = texture(noise_tex, wpos.xz / 3.0 + wpos.y * 0.1).b;
	float up = normalize(wn).y;
	float mm = smoothstep(0.15, 0.7, up + (m1 - 0.5) * 0.8) * moss;
	col = mix(col, texture(turf_a, wpos.xz / 1.6 + wpos.y * 0.3).rgb * vec3(0.75, 0.95, 0.5), mm * 0.85);
	ALBEDO = col;
	ROUGHNESS = mix(0.88, 0.95, mm);
	NORMAL_MAP = vec3(bn * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.2 * (1.0 - mm);
	if (glow > 0.0) {
		float k = smoothstep(0.78, 0.86, texture(noise_tex, UV * 0.21).g);
		EMISSION = vec3(0.25, 1.0, 0.45) * k * glow * (0.7 + 0.3 * sin(TIME * 2.0 + wpos.x));
	}
}
