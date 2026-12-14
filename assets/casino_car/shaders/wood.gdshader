shader_type spatial;
// Varnished mahogany / walnut: the pirate timber scan supplies the grain (UV is in metres, U along the grain, as the pirate
// geometry kit lays it out); the tint turns it into deep red-brown lacquered wood with a clear coat. COLOR varies each piece.
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D grain_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.45, 0.17, 0.08);
uniform float uv_scale = 0.55;
uniform float gloss = 0.22;
uniform float contrast = 1.25;

void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 g = texture(grain_tex, uv).rgb;
	float l = dot(g, vec3(0.3, 0.59, 0.11));
	l = clamp((l - 0.42) * contrast + 0.5, 0.0, 1.0);
	vec3 col = tint * (0.42 + 1.05 * l) * COLOR.rgb;
	// darker flame figure running across the grain
	float figure = sin(uv.y * 38.0 + sin(uv.x * 3.1) * 2.0) * 0.5 + 0.5;
	col *= 0.9 + 0.12 * figure;
	ALBEDO = col;
	ROUGHNESS = gloss + (1.0 - l) * 0.15;
	SPECULAR = 0.45;
	CLEARCOAT = 0.7;
	CLEARCOAT_ROUGHNESS = 0.12;
	NORMAL_MAP = texture(grain_n, uv).rgb;
	NORMAL_MAP_DEPTH = 0.35;
}
