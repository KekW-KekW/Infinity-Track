shader_type spatial;
// Vault Car light strips and floor inlays: a lit core with soft falloff to the strip edges, and a slow pulse travelling
// along `flow_axis` (world space) so the cyan circuit lines read as live power. Gold inlays use flow_speed 0.
render_mode unshaded, cull_back;

uniform vec3 color : source_color = vec3(0.3, 0.95, 1.0);
uniform float energy = 2.2;
uniform float flow_speed = 1.4;
uniform float flow_scale = 0.35;
uniform float flow_amount : hint_range(0.0, 1.0) = 0.35;
uniform vec3 flow_axis = vec3(0.0, 0.0, 1.0);
// Brightness multiplier the car drives (vault door power-up, locker status, etc.).
uniform float power : hint_range(0.0, 2.0) = 1.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float along = dot(wp, normalize(flow_axis));
	float wave = 0.5 + 0.5 * sin(along * flow_scale * 6.2831 - TIME * flow_speed * 6.2831 * 0.25);
	float pulse = mix(1.0, 0.6 + 0.8 * pow(wave, 3.0), flow_amount);
	vec2 uvc = abs(UV - 0.5) * 2.0;
	float core = 1.0 - 0.35 * smoothstep(0.3, 1.0, max(uvc.x, uvc.y));
	ALBEDO = color * energy * pulse * core * power;
}
