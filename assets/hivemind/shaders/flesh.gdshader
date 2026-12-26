shader_type spatial;
// Hive surface: resin, brood flesh, chitin and gunmetal shells. Baked vertex colour: R openness (0 = deep crease), G flesh tint,
// B raised edge, A sway weight. Pen lines and hatching come from ink.png so it sits with the drawn look of the reference.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D ink : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ink_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 ridge : source_color = vec3(0.72, 0.57, 0.52);
uniform vec3 flesh : source_color = vec3(0.52, 0.25, 0.4);
uniform vec3 deep : source_color = vec3(0.2, 0.05, 0.12);
uniform vec3 glow : source_color = vec3(0.6, 0.16, 0.42);
uniform float glow_energy = 0.1;
uniform float ink_scale = 0.75;
uniform float line = 0.7;
uniform float hatch = 0.75;
uniform float bump = 1.0;
uniform float rough = 0.42;
uniform float metal = 0.0;
uniform float breathe = 0.01;
uniform float rim = 0.3;
uniform bool local_space = false;
instance uniform float flash = 0.0;
instance uniform float dead = 0.0;
instance uniform vec4 alert : source_color = vec4(0.0);
varying vec3 p;
varying vec3 n;
varying float beat;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	beat = 0.5 + 0.5 * sin(TIME * 1.9 - w.x * 0.55 - w.z * 0.7 - w.y * 0.5);
	VERTEX += NORMAL * (beat * 2.0 - 1.0) * breathe * (1.0 - dead) * (0.4 + 0.6 * COLOR.g);
	p = local_space ? VERTEX : w;
	n = local_space ? NORMAL : normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

// Dissolves right in front of the lens, so nothing organic can block the view when the camera swings through it.
void near_fade(float dist, vec2 px) {
	if (dist < 1.9) {
		float d = fract(52.9829189 * fract(dot(floor(px), vec2(0.06711056, 0.00583715))));
		if ((dist - 0.75) / 1.15 < d) discard;
	}
}
void fragment() {
	near_fade(-VERTEX.z, FRAGCOORD.xy);
	vec3 nn = normalize(n);
	vec3 b = pow(abs(nn), vec3(4.0));
	b /= b.x + b.y + b.z;
	vec3 q = p * ink_scale;
	vec4 k = texture(ink, q.zy) * b.x + texture(ink, q.xz) * b.y + texture(ink, q.xy) * b.z;
	vec2 m = (texture(ink_n, q.zy).xy * b.x + texture(ink_n, q.xz).xy * b.y + texture(ink_n, q.xy).xy * b.z) * 2.0 - 1.0;
	float open = COLOR.r;
	float up = clamp(COLOR.b + (k.r - 0.5) * 0.8, 0.0, 1.0);
	vec3 c = mix(flesh, ridge, smoothstep(0.15, 0.85, up));
	c = mix(c, flesh * 1.15, COLOR.g * 0.45);
	c = mix(deep, c, smoothstep(0.08, 0.75, open));
	c *= 0.75 + 0.5 * k.b + 0.35 * (k.r - 0.5);
	float shade = 1.0 - smoothstep(0.25, 0.95, open);
	c *= 1.0 - line * k.g * 0.8;
	c *= 1.0 - hatch * k.a * mix(0.35, 1.0, shade);
	float fr = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
	vec3 e = glow * glow_energy * (0.25 + 0.75 * beat) * smoothstep(0.75, 0.1, open) * (1.0 - k.g * 0.6);
	e += glow * rim * fr * 0.22 * open;
	e = mix(e, alert.rgb * (0.25 + fr) , alert.a * 0.75);
	ALBEDO = mix(c, vec3(dot(c, vec3(0.33))) * 0.32, dead);
	EMISSION = e * (1.0 - dead) + vec3(1.0, 0.95, 0.95) * flash * 1.6;
	METALLIC = metal;
	ROUGHNESS = clamp(rough + (k.b - 0.5) * 0.3 + k.g * 0.2 + dead * 0.3, 0.12, 1.0);
	SPECULAR = 0.55;
	AO = mix(1.0, open, 0.85);
	AO_LIGHT_AFFECT = 0.45;
	// bend the normal in world axes, then go to view space
	vec3 t = b.x > b.y && b.x > b.z ? vec3(0.0, m.y, m.x) : (b.y > b.z ? vec3(m.x, 0.0, m.y) : vec3(m.x, m.y, 0.0));
	vec3 wn = normalize(nn + t * bump);
	NORMAL = normalize((VIEW_MATRIX * vec4(local_space ? mat3(MODEL_MATRIX) * wn : wn, 0.0)).xyz);
}
