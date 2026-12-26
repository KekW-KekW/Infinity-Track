shader_type spatial;
// Glowing tubes and lamps. Vertex colour = colour, `energy` follows tutorial_neon_intensity. A slow ripple runs down the car.
render_mode unshaded, shadows_disabled;
uniform float energy = 2.0;
uniform float ripple = 0.16;
varying float wz;
void vertex() { wz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).z; }
void fragment() {
	float k = 1.0 - ripple + ripple * sin(wz * 0.35 - TIME * 2.2);
	float f = pow(clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.4);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), 0.16 * f) * energy * k;
}
