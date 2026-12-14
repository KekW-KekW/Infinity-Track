shader_type spatial;
// Vault Car diamond tread plate (walkways, mezzanine decks): raised lozenges in alternating directions on a worn steel
// sheet, framed by a bevelled plate seam every `panel` metres. World-space top projection (the walkways are flat).
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform sampler2D tex_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(0.42, 0.44, 0.47);
uniform float cell = 0.075;
uniform vec2 panel = vec2(1.2, 2.4);
uniform float grime_amount : hint_range(0.0, 1.0) = 0.6;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec2 uv = wp.xz;
	vec2 c = uv / cell;
	vec2 id = floor(c);
	vec2 f = fract(c) - 0.5;
	// alternate the lozenge direction in a checker
	float flip = mod(id.x + id.y, 2.0);
	vec2 rf = flip > 0.5 ? vec2(f.x + f.y, f.x - f.y) : vec2(f.x - f.y, f.x + f.y);
	rf *= 0.7071;
	vec2 e = vec2(abs(rf.x) / 0.34, abs(rf.y) / 0.085); // long thin diamond
	float dm = e.x + e.y;
	float aa = fwidth(dm) + 0.002;
	float ridge = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, dm);
	vec2 rg = flip > 0.5 ? vec2(rf.x + rf.y, rf.x - rf.y) : vec2(rf.x + rf.y, -(rf.x - rf.y));
	vec2 grad = -sign(rg) * ridge * (1.0 - smoothstep(0.55, 1.0, dm)) * 0.9;

	vec2 lp = mod(uv, panel);
	vec2 de = min(lp, panel - lp);
	float d = min(de.x, de.y);
	float sa = fwidth(d) + 0.0004;
	float seam = 1.0 - smoothstep(0.008 - sa, 0.008 + sa, d);
	vec2 sg = vec2(lp.x < panel.x * 0.5 ? 1.0 : -1.0, lp.y < panel.y * 0.5 ? 1.0 : -1.0);
	grad += sg * (1.0 - smoothstep(0.0, 0.03, de)) * 0.7;

	float g1 = texture(grime, uv * 0.12).r;
	float g2 = texture(grime, uv * 0.53 + 0.4).g;
	vec2 nm = texture(tex_n, uv * 0.4).xy * 2.0 - 1.0;
	vec3 col = tint * (0.85 + 0.25 * ridge);
	col *= mix(1.0, 0.5 + 0.65 * g1, grime_amount);
	col *= 1.0 - seam * 0.7;
	// polished tops of the ridges where boots wear them
	col = mix(col, vec3(0.62, 0.63, 0.65), ridge * smoothstep(0.45, 0.8, g2) * 0.5);
	vec3 n = normalize(wn - vec3(1.0, 0.0, 0.0) * (grad.x + nm.x * 0.25) - vec3(0.0, 0.0, 1.0) * (grad.y + nm.y * 0.25));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = col;
	METALLIC = 0.7;
	ROUGHNESS = clamp(0.55 - ridge * 0.15 + (1.0 - g1) * 0.15 + seam * 0.2, 0.1, 1.0);
}
