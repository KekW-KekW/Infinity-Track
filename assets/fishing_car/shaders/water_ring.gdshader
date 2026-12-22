shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// One expanding ripple ring on the water (footsteps, splashes, the Angler's shock rings).
// progress 0..1 grows the ring; gap_count / gap_width cut safe gaps into a shock ring (0 = whole ring).
uniform float progress = 0.0;
uniform vec3 tint : source_color = vec3(0.3, 0.95, 1.0);
uniform float energy = 1.6;
uniform float thickness = 0.12;
uniform float gap_count = 0.0;
uniform float gap_width = 0.5;
uniform float gap_phase = 0.0;
uniform float crackle = 0.0;
uniform float echo = 0.35; // strength of the fainter inner ripple (0 for a clean shock ring)
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float rr = mix(0.08, 0.92, progress);
	float band = smoothstep(thickness, 0.0, abs(r - rr));
	float inner = smoothstep(thickness * 3.0, 0.0, abs(r - rr * 0.72)) * echo;
	float a = (band + inner) * (1.0 - progress * progress);
	if (gap_count > 0.5) {
		float ang = atan(p.y, p.x) + gap_phase;
		float s = cos(ang * gap_count) * 0.5 + 0.5; // 1 at the middle of each gap
		a *= smoothstep(gap_width, gap_width + 0.08, 1.0 - s);
	}
	float ck = 1.0 + crackle * (0.6 * sin(atan(p.y, p.x) * 23.0 + TIME * 31.0) + 0.4 * sin(atan(p.y, p.x) * 57.0 - TIME * 47.0));
	ALBEDO = tint * energy * ck;
	ALPHA = clamp(a, 0.0, 1.0);
}
