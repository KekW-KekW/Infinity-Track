shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_always, specular_schlick_ggx;
// Glass of the reactor cylinder and the lure bulb: almost clear face-on, bright at the rim, a few streaks of grime.
uniform vec3 tint : source_color = vec3(0.55, 0.95, 1.0);
uniform float rim_power = 2.4;
uniform float base_alpha = 0.08;
uniform float glow = 0.6;
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	float streak = smoothstep(0.92, 1.0, sin(UV.x * 40.0 + sin(UV.y * 6.0) * 2.0)) * 0.25;
	ALBEDO = tint * 0.4;
	EMISSION = tint * (f * glow + streak * 0.2);
	ALPHA = clamp(base_alpha + f * 0.75 + streak, 0.0, 1.0);
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
}
