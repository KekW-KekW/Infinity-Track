shader_type spatial;
// Kart bodywork: lacquered paint with flake, brushed scuffs and pen-drawn wear that travel with the kart (object space).
// Vertex colour = paint, vertex alpha = gloss (1 lacquer, 0 bare).
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D pen : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float metal = 0.25;
varying vec3 op;
varying vec3 on_;
void vertex() { op = VERTEX; on_ = NORMAL; }
void fragment() {
	vec3 a = abs(on_);
	vec2 uv = a.y > a.x && a.y > a.z ? op.xz : (a.x > a.z ? op.zy : op.xy);
	vec4 g = texture(grime, uv * vec2(0.5, 0.35) + 0.17);
	vec4 g2 = texture(grime, uv * 2.1);
	vec3 pn = texture(pen, uv * 0.45 + 0.4).rgb;
	vec3 c = COLOR.rgb * (0.86 + 0.28 * g.g);
	float low = 1.0 - smoothstep(0.12, 0.5, op.y);
	float dirt = smoothstep(0.52, 0.75, g2.g * 0.5 + g.r * 0.35 + low * 0.3);
	c = mix(c, vec3(0.09, 0.08, 0.075), dirt * 0.5);
	c *= 1.0 - pn.r * 0.5 - pn.b * 0.3;
	ALBEDO = c;
	METALLIC = metal * COLOR.a;
	ROUGHNESS = mix(0.75, 0.26, COLOR.a) + dirt * 0.4;
	SPECULAR = 0.55;
	CLEARCOAT = 0.8 * COLOR.a * (1.0 - dirt);
	CLEARCOAT_ROUGHNESS = 0.08;
	RIM = 0.25;
	RIM_TINT = 0.6;
}
