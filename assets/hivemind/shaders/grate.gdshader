shader_type spatial;
// Open steel grating. Close up the holes are really open; far away they close into a dark mesh so they never shimmer.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float scale = 1.0;
uniform float open_range = 26.0;
uniform vec3 under : source_color = vec3(0.05, 0.02, 0.05);
varying vec3 wp;
varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize(MODEL_NORMAL_MATRIX * NORMAL); }
void fragment() {
	vec3 a = abs(wn);
	vec2 uv = a.y > 0.6 ? wp.xz : (a.x > a.z ? wp.zy : wp.xy);
	vec4 c = texture(tex, uv * scale);
	float d = length(wp - CAMERA_POSITION_WORLD);
	float steel = smoothstep(0.35, 0.65, c.a);
	if (d < open_range && c.a < 0.5) { discard; }
	vec4 g = texture(grime, uv * 0.13);
	vec3 col = c.rgb * COLOR.rgb * (0.6 + 0.7 * g.r);
	col = mix(col, col * vec3(1.35, 0.75, 0.5), smoothstep(0.5, 0.65, g.g) * 0.7);
	ALBEDO = mix(vec3(0.01), col, steel);
	EMISSION = under * (1.0 - steel) * 0.5;
	METALLIC = 0.45 * steel;
	ROUGHNESS = 0.62;
	vec2 nm = texture(tex_n, uv * scale).xy * 2.0 - 1.0;
	vec3 w = normalize(wn * (FRONT_FACING ? 1.0 : -1.0) + vec3(nm.x, 0.0, -nm.y) * step(0.6, a.y) * 0.8);
	NORMAL = normalize((VIEW_MATRIX * vec4(w, 0.0)).xyz);
}
