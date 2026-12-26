shader_type spatial;
// The Ritual Car's idol: black volcanic stone shot through with cracks that glow from inside. The cracks brighten with every
// beat of the heart in its ribs (`beat`) and with the rite (`power`).
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.2, 0.17, 0.18);
uniform vec3 crack_color : source_color = vec3(1.0, 0.14, 0.03);
uniform float uv_scale = 0.4;
uniform float crack_scale = 0.55;
uniform float beat = 0.0;
uniform float power = 0.0;
varying vec3 wpos;

vec3 h33(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}
// distance to the nearest cell wall of a 3D Voronoi: thin where two cells meet = a crack
float cracks(vec3 x) {
	vec3 n = floor(x);
	vec3 f = fract(x);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int k = -1; k <= 1; k++) for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec3 g = vec3(float(i), float(j), float(k));
		vec3 r = g + h33(n + g) - f;
		float d = dot(r, r);
		if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
	}
	return sqrt(d2) - sqrt(d1);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv = UV * uv_scale;
	vec3 orm = texture(orm_tex, uv).rgb;
	ALBEDO = texture(albedo_tex, uv).rgb * tint * COLOR.rgb;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = 1.3;
	ROUGHNESS = clamp(orm.g * 0.75, 0.05, 1.0);
	AO = orm.r;
	SPECULAR = 0.6;
	float c = cracks(wpos * crack_scale);
	float fine = cracks(wpos * crack_scale * 2.7 + 11.0);
	float line = (1.0 - smoothstep(0.0, 0.045, c)) + 0.45 * (1.0 - smoothstep(0.0, 0.03, fine));
	float halo = 1.0 - smoothstep(0.0, 0.3, c);
	// the heat sits low in the body and fades toward the horns
	float body = 1.0 - smoothstep(4.0, 15.5, wpos.y);
	float heat = (0.05 + 0.3 * beat + power * (0.55 + 0.55 * beat)) * body;
	EMISSION = crack_color * (line * 2.6 + halo * 0.2) * heat;
}
