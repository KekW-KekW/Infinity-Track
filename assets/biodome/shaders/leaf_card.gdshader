shader_type spatial;
// Leaf cards of the imported trees: cut-out texture, a slow canopy sway that grows with height, light glowing through the leaves.
render_mode cull_disabled, diffuse_burley;
uniform sampler2D leaf_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform float sway = 1.0;
uniform float cut = 0.45;
varying float tone;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	tone = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float hgt = max(VERTEX.y, 0.0);
	float ph = TIME * 0.9 + o.x * 0.3 + o.z * 0.21;
	vec3 d = vec3(sin(ph), 0.0, cos(ph * 0.77)) * 0.012 * hgt;
	d += vec3(sin(TIME * 3.1 + VERTEX.x * 2.0 + VERTEX.y), 0.0, cos(TIME * 2.7 + VERTEX.z * 2.0)) * 0.012;
	VERTEX += d * sway;
}
void fragment() {
	vec4 t = texture(leaf_tex, UV);
	vec3 c = t.rgb * tint * mix(vec3(0.88, 0.95, 0.84), vec3(1.08, 1.04, 0.92), tone);
	if (!FRONT_FACING) { c *= 0.88; }
	ALBEDO = c;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
	BACKLIGHT = c * vec3(0.35, 0.45, 0.2);
}
