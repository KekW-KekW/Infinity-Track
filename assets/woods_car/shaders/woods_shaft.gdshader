shader_type spatial;
// Woods Car sun shafts: soft additive sheets of light slanting down through gaps in the canopy.
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.93, 0.7);
uniform float strength = 0.11;

float hash(float p) {
	return fract(sin(p * 127.1) * 43758.5453);
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float along = smoothstep(0.0, 0.25, UV.y) * (1.0 - smoothstep(0.55, 1.0, UV.y));
	float streak = 0.55 + 0.45 * sin(UV.x * 37.0 + sin(TIME * 0.21 + UV.x * 5.0) * 2.0);
	float a = pow(across, 1.6) * along * streak;
	// fade when the sheet is seen edge on
	a *= smoothstep(0.05, 0.5, abs(dot(NORMAL, VIEW)));
	ALBEDO = tint * a * strength;
}
