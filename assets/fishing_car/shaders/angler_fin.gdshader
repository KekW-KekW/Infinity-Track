shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, specular_disabled, shadows_disabled;
// Translucent bioluminescent fin membrane of the Techno-Angler: purple at the root, cyan at the edge, glowing veins that
// pulse outward, and a soft flutter. UV.x = 0 at the root .. 1 at the edge, UV.y = across the rays. COLOR.a = flutter weight.
uniform vec3 root_col : source_color = vec3(0.55, 0.12, 0.85);
uniform vec3 edge_col : source_color = vec3(0.15, 0.85, 1.0);
uniform vec3 vein_col : source_color = vec3(0.55, 1.0, 1.0);
uniform float glow = 1.0;
uniform float flutter = 1.0;
uniform float opacity = 0.72;
uniform float charge = 0.0; // 0..1: the fins light up when the reactor charges
void vertex() {
	float w = COLOR.a * flutter;
	VERTEX += NORMAL * sin(TIME * 5.5 + UV.x * 6.0 + UV.y * 9.0) * 0.06 * w;
}
float vein(vec2 uv) {
	float ray = abs(fract(uv.y * 1.0) - 0.5);
	float main = smoothstep(0.06, 0.0, abs(ray - 0.25 - 0.05 * sin(uv.x * 9.0 + uv.y * 3.0)));
	float br = smoothstep(0.035, 0.0, abs(fract(uv.x * 4.0 + ray * 3.0 + sin(uv.y * 17.0) * 0.3) - 0.5) - 0.42) * smoothstep(0.1, 0.4, uv.x);
	return clamp(main + br * 0.6, 0.0, 1.0);
}
void fragment() {
	vec3 base = mix(root_col, edge_col, smoothstep(0.4, 1.0, UV.x));
	float v = vein(UV);
	float pulse = 0.55 + 0.45 * sin(TIME * 2.6 - UV.x * 7.0 + UV.y * 2.0);
	float rim = smoothstep(0.86, 1.0, UV.x);
	ALBEDO = base * 0.55;
	EMISSION = (base * 0.5 + vein_col * v * pulse * 0.7 + edge_col * rim * 0.5) * glow * (1.0 + charge * 1.6);
	ALPHA = clamp(opacity * (0.75 + 0.25 * v) + rim * 0.2, 0.0, 1.0);
	ROUGHNESS = 0.4;
}
