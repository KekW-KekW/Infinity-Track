shader_type spatial;
// A school that swims itself: every fish follows the same loop with its own offset (INSTANCE_CUSTOM), tail beating as it goes.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec3 loop_size = vec3(6.0, 0.6, 9.0);
uniform float speed = 0.16;
uniform float spread = 1.0;
uniform float size = 1.0;
uniform float shine = 0.25;
vec3 path(float a, vec3 o) {
	return vec3(sin(a) * loop_size.x, sin(a * 2.0 + 0.7) * loop_size.y, cos(a) * loop_size.z + sin(a * 2.0) * loop_size.z * 0.18) + o;
}
void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	vec3 o = (c.xyz - 0.5) * vec3(2.6, 1.5, 2.6) * spread;
	o += vec3(sin(TIME * 0.7 + c.x * 30.0), sin(TIME * 0.9 + c.y * 30.0), cos(TIME * 0.6 + c.z * 30.0)) * 0.16 * spread;
	float a = TIME * speed + c.w * 0.55;
	vec3 p = path(a, o);
	vec3 f = normalize(path(a + 0.03 * sign(speed), o) - p);
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f));
	vec3 u = cross(f, r);
	vec3 v = VERTEX * size * (0.75 + 0.5 * c.y);
	v.x += sin(TIME * 11.0 + c.x * 40.0 - v.z / size * 5.0) * 0.10 * size * clamp(0.35 - VERTEX.z, 0.0, 1.0);
	VERTEX = p + r * v.x + u * v.y + f * v.z;
	NORMAL = normalize(r * NORMAL.x + u * NORMAL.y + f * NORMAL.z);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = 0.4;
	ROUGHNESS = 0.35;
	EMISSION = COLOR.rgb * shine;
}
