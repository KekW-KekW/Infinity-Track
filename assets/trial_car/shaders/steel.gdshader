shader_type spatial;
// Structural steel of the Trial car: worn paint (vertex colour), bright scraped patches, oil drips and pen-drawn scratches.
// Vertex alpha = how battered it is. `stripes` paints hazard bars over it.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D tex_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform sampler2D pen : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float scale = 0.6;
uniform float metal = 0.5;
uniform float rough_mult = 0.75;
uniform float pen_amount = 0.6;
uniform float stripes = 0.0;
uniform vec3 stripe_col : source_color = vec3(0.86, 0.6, 0.08);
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
	vec4 tx = texture(tex_a, uv * scale);
	vec2 nm = texture(tex_n, uv * scale).xy * 2.0 - 1.0;
	vec4 g1 = texture(grime, uv * 0.11);
	vec4 g2 = texture(grime, uv * 0.47 + 0.37);
	float st = texture(grime, uv * vec2(0.3, 0.06)).b;
	vec3 pn = texture(pen, uv * 0.42 + 0.13).rgb;
	vec3 base = COLOR.rgb;
	if (stripes > 0.5) {
		float d = fract((uv.x + uv.y) * 2.6);
		float w = fwidth((uv.x + uv.y) * 2.6) * 1.2;
		base = mix(vec3(0.025), stripe_col, smoothstep(0.5 - w, 0.5 + w, abs(d - 0.5) * 2.0));
	}
	vec3 col = tx.rgb * base * 1.35;
	float worn = g2.g * 0.6 + g1.r * 0.35 + g2.a * 0.15;
	float th = 1.0 - 0.42 * COLOR.a;
	float bare = smoothstep(th, th + 0.05, worn);
	float rim = smoothstep(th - 0.04, th, worn) * (1.0 - bare);
	col = mix(col, vec3(0.34, 0.35, 0.37) * (0.7 + 0.5 * g2.r), bare * 0.85);
	col *= 1.0 - 0.45 * rim;
	float wall = 1.0 - smoothstep(0.35, 0.7, a.y);
	col *= 1.0 - wall * smoothstep(0.55, 0.8, st) * 0.45;
	col *= 0.62 + 0.6 * g1.r;
	col *= 1.0 - pen_amount * (pn.r * 0.7 + pn.b * 0.5) * 0.85;
	ALBEDO = col;
	METALLIC = mix(metal, 0.9, bare);
	ROUGHNESS = clamp(mix(tx.a * rough_mult, 0.32, bare) + (1.0 - g1.r) * 0.12, 0.15, 1.0);
	SPECULAR = 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + (t * nm.x + b * nm.y) * 0.8), 0.0)).xyz);
}
