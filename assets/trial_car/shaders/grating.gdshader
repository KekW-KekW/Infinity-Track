shader_type spatial;
// Open bar grating over the side trenches. The gaps are really open near the camera and close into a dark pattern far away.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform vec2 cell = vec2(0.052, 0.21);
uniform vec2 bar = vec2(0.013, 0.02);
uniform float open_range = 26.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 q = abs(mod(wp.xz, cell) - cell * 0.5);
	vec2 e = cell * 0.5 - q;          // distance to the bar centre lines
	float far = smoothstep(open_range * 0.5, open_range, length(wp - CAMERA_POSITION_WORLD));
	bool solid = e.x < bar.x || e.y < bar.y;
	if (!solid && far < 0.98 && far < fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453) + 0.01) { discard; }
	vec4 g = texture(grime, wp.xz * 0.35);
	ALBEDO = (solid ? COLOR.rgb : vec3(0.012)) * (0.55 + 0.7 * g.r);
	METALLIC = solid ? 0.75 : 0.0;
	ROUGHNESS = 0.36 + 0.3 * g.g;
}
