shader_type spatial;
// Hydraulic hoses and flesh tentacles that writhe. Vertex alpha = how freely a point moves, UV.x = phase, UV.y = 0..1 along it.
// `yaw` twists the crown hoses after the Host's head (alpha 1 = turns with the skull).
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D ink : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.4, 0.4, 0.44);
uniform vec3 tint_b : source_color = vec3(0.3, 0.13, 0.2);
uniform float metal = 0.55;
uniform float rough = 0.4;
uniform float sway = 0.28;
uniform float sway_speed = 1.3;
uniform float emission_energy = 0.0;
uniform vec3 emission_col : source_color = vec3(0.2, 0.95, 1.0);
uniform bool twist = false;
instance uniform float yaw = 0.0;
instance uniform float flash = 0.0;
instance uniform float dead = 0.0;
instance uniform vec4 alert : source_color = vec4(0.0);
varying vec3 lp;
void vertex() {
	float w = COLOR.a;
	if (twist) {
		float a = yaw * w;
		mat2 r = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a)));
		VERTEX.xz = r * VERTEX.xz;
		NORMAL.xz = r * NORMAL.xz;
		w = 4.0 * w * (1.0 - w) * 0.35;
	}
	float t = TIME * sway_speed * (1.0 - dead) + UV.x * 21.0;
	vec3 o = vec3(sin(t + UV.y * 4.0) + 0.5 * sin(t * 1.7 + UV.y * 7.0), 0.55 * sin(t * 0.8 + 1.3 + UV.y * 3.0), cos(t * 0.9 + UV.y * 4.5));
	VERTEX += o * w * sway;
	VERTEX.y -= dead * COLOR.a * (twist ? 0.0 : 0.25);
	lp = VERTEX;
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
	vec4 k = texture(ink, vec2(UV.x * 5.0, UV.y * 3.0));
	vec3 c = mix(tint, tint_b, smoothstep(0.45, 0.75, k.b)) * (0.7 + 0.6 * k.r);
	c *= (1.0 - 0.6 * k.a) * (1.0 - 0.5 * k.g);
	float fr = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(c, c * 0.35, dead);
	METALLIC = metal;
	ROUGHNESS = rough;
	vec3 g = emission_col * emission_energy * (0.6 + 0.4 * sin(TIME * 3.0 - UV.y * 14.0 + UV.x * 20.0));
	g = mix(g, alert.rgb * (emission_energy + fr * 0.4), alert.a * 0.8);
	EMISSION = (g + vec3(0.5, 0.12, 0.5) * fr * 0.12) * (1.0 - dead) + vec3(1.0) * flash * 1.5;
}
