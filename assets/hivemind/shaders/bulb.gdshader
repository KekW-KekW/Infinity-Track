shader_type spatial;
// Lamp bulb behind its cage; `level` follows the flicker of the light it belongs to.
render_mode unshaded, shadows_disabled;
uniform vec3 warm : source_color = vec3(1.0, 0.82, 0.55);
uniform float energy = 4.5;
instance uniform float level = 1.0;
void fragment() {
	float f = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	ALBEDO = warm * (0.06 + energy * level * (0.45 + 0.55 * f));
}
