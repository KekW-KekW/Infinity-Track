shader_type spatial;
// Haze lit by a floodlight: a soft cone that fades with distance and thins where you look along it.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 color : source_color = vec3(0.75, 0.85, 1.0);
uniform float strength = 0.05;
void fragment() {
	float rim = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);
	ALBEDO = color * strength * rim * pow(1.0 - UV.y, 1.5);
}
