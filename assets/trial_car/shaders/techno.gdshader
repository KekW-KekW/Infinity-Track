shader_type spatial;
// The project's techno wall / floor / ceiling pictures as a real surface: relief, gloss and cavities come from the maps made out of them
// (assets/trial_car/tex), the painted cyan and magenta lines glow by themselves. World space, so panels line up across the whole car.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D pic : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_m : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform sampler2D pen : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float scale = 0.25;
uniform vec2 shift = vec2(0.0);
uniform float normal_strength = 1.0;
uniform float metal = 0.55;
uniform float rough_mult = 1.0;
uniform float pen_amount = 0.45;
uniform float dirt = 0.5;
uniform float neon = 1.0;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 n = normalize(wn);
	vec3 a = abs(n);
	vec2 uv;
	vec3 t;
	vec3 b;
	if (a.y > a.x && a.y > a.z) { uv = wp.xz; t = vec3(1.0, 0.0, 0.0); b = vec3(0.0, 0.0, -1.0); }
	else if (a.x > a.z) { uv = vec2(wp.z, -wp.y); t = vec3(0.0, 0.0, 1.0); b = vec3(0.0, 1.0, 0.0); }
	else { uv = vec2(wp.x, -wp.y); t = vec3(1.0, 0.0, 0.0); b = vec3(0.0, 1.0, 0.0); }
	vec2 q = uv * scale + shift;
	vec3 m = texture(tex_m, q).rgb;
	vec2 nm = texture(tex_n, q).xy * 2.0 - 1.0;
	vec4 g1 = texture(grime, uv * 0.083);
	vec4 g2 = texture(grime, uv * 0.31 + 0.37);
	vec3 pn = texture(pen, uv * 0.3 + 0.13).rgb;
	float dust = smoothstep(0.42, 0.75, g1.r * 0.6 + g2.g * 0.45) * dirt;
	vec3 col = texture(tex_a, q).rgb * COLOR.rgb * 1.55;
	col = mix(col, col * vec3(0.62, 0.55, 0.5), dust);
	col *= 1.0 - pen_amount * (pn.r * 0.7 + pn.b * 0.45) * (1.0 - m.r);
	col *= mix(1.0, m.b, 0.5);
	float breathe = 0.86 + 0.14 * sin(TIME * 1.7 + wp.z * 0.21) ;
	ALBEDO = col;
	AO = mix(0.55, 1.0, m.b);
	METALLIC = metal * (1.0 - dust * 0.7) * (1.0 - m.r);
	ROUGHNESS = clamp(m.g * rough_mult + dust * 0.3, 0.12, 1.0);
	SPECULAR = 0.5;
	EMISSION = texture(pic, q).rgb * m.r * neon * breathe;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + (t * nm.x + b * nm.y) * normal_strength), 0.0)).xyz);
}
