shader_type spatial;
// Kart bodywork: lacquered paint with flake, brushed scuffs and pen-drawn wear that travel with the kart (object space).
// Vertex colour = paint, vertex alpha = gloss (1 lacquer, 0 bare).
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D pen : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float metal = 0.25;
uniform float scuff_amount = 0.0;
uniform float paint_rough = 0.26;
uniform float rim_strength = 0.25;
uniform float rim_power = 3.0;
uniform float ao_strength = 0.0;
uniform float rim_mix = 0.0;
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
	// scuffs: sanded patches that are duller and a little paler (surface_detail_kit kart_scuff_amount)
	float scuff = smoothstep(0.55, 0.8, texture(grime, uv * 3.7 + 0.53).b * 0.6 + g2.r * 0.4) * scuff_amount;
	ALBEDO = mix(c, c * 0.8 + vec3(0.06), scuff);
	ROUGHNESS = clamp(mix(0.75, paint_rough, COLOR.a) + dirt * 0.4 + scuff * 0.35, 0.04, 1.0);
	AO = 1.0 - ao_strength * clamp(dirt * 0.5 + low * 0.35 + pn.r * 0.2, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.7;
	SPECULAR = 0.55;
	CLEARCOAT = 0.8 * COLOR.a * (1.0 - dirt);
	CLEARCOAT_ROUGHNESS = 0.08;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	RIM = rim_strength * mix(1.0, 0.4 + 1.6 * fres, rim_mix);
	RIM_TINT = 0.6;
}
