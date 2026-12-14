shader_type spatial;
// Doorway light of the EXIT and SKIP doors: a soft curtain with light rushing inwards. Replaces the flat quad shader of the old scene.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float energy = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * vec2(3.42, 3.9);
	vec2 q = abs(UV - 0.5) * 2.0;
	float box = max(q.x, q.y);
	float edge = pow(box, 7.0);
	float rush = pow(0.5 + 0.5 * sin(box * 26.0 + TIME * 5.0), 10.0) * smoothstep(0.1, 0.9, box);
	float curtain = 0.5 + 0.5 * sin(p.x * 9.0 + sin(p.y * 1.6 + TIME * 1.3) * 1.4 + TIME * 0.6);
	vec3 col = mix(vec3(0.16, 0.92, 1.0), vec3(1.0, 0.22, 0.82), clamp(UV.y * 0.9 + 0.12 * curtain, 0.0, 1.0));
	float a = 0.10 + 0.5 * edge + 0.22 * rush + 0.10 * curtain;
	ALBEDO = col * 1.6 * energy;
	ALPHA = clamp(a, 0.0, 1.0);
}
