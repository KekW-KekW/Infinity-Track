shader_type spatial;
// Turbo flame: UV.y 0 at the nozzle, 1 at the tip. `power` 0..1 comes from the kart.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 color : source_color = vec3(0.2, 0.8, 1.0);
instance uniform float power = 0.0;
void vertex() {
	float f = 0.75 + 0.25 * sin(TIME * 61.0 + VERTEX.x * 20.0) * sin(TIME * 47.0);
	VERTEX.z *= power * f;
	VERTEX.xy *= mix(0.6, 1.0, power);
}
void fragment() {
	float rim = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.2);
	vec3 c = mix(vec3(1.0), color, smoothstep(0.0, 0.35, UV.y));
	ALBEDO = c * rim * (1.0 - UV.y) * 3.2 * power;
}
