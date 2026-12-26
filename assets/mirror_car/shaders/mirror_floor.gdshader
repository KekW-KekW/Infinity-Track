shader_type spatial;
// Glass lane on the mirror plane: almost clear panes (the mirrored sky and reflections below show through), thin dark seams,
// a fresnel sheen. Seams are in world space so they slide underfoot while the plane itself follows Space Nomad.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform float lane_half_width = 3.4;
uniform float seam_spacing = 4.2;
uniform float glass_alpha = 0.07;
uniform float seam_alpha = 0.7;
uniform float stress = 0.0;
uniform vec3 player_pos = vec3(0.0);
uniform vec3 seam_color : source_color = vec3(0.16, 0.21, 0.30);
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float line_aa(float d, float w, float aa) {
	return 1.0 - smoothstep(w, w + aa, d);
}

void fragment() {
	float ax = fwidth(wpos.x) * 1.3;
	float az = fwidth(wpos.z) * 1.3;
	float lx = abs(wpos.x);
	float inlane = 1.0 - smoothstep(lane_half_width, lane_half_width + ax + 0.02, lx);
	float wz = fract(wpos.z / seam_spacing);
	float dz = min(wz, 1.0 - wz) * seam_spacing;
	float cross_seam = line_aa(dz, 0.012, az) * inlane;
	float edge = line_aa(abs(lx - lane_half_width), 0.016, ax);
	// Faint pane grid over the rest of the mirror.
	vec2 g = abs(fract(wpos.xz / (seam_spacing * 2.0)) - 0.5) * seam_spacing * 2.0;
	float grid = max(line_aa(seam_spacing - g.x, 0.008, ax), line_aa(seam_spacing - g.y, 0.008, az)) * (1.0 - inlane) * 0.35;
	float lines = max(max(cross_seam, edge), grid);
	// The panes crack-flicker while the illusion rumbles.
	lines = max(lines, stress * 0.5 * line_aa(abs(fract(wpos.x * 0.37 + wpos.z * 0.21) - 0.5), 0.01, ax + az) * inlane);
	float dist = length(wpos.xz - player_pos.xz);
	float fade = 1.0 - smoothstep(35.0, 150.0, dist);
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.0);
	ALBEDO = mix(vec3(0.93, 0.97, 1.0), seam_color, lines);
	ALPHA = clamp((glass_alpha * inlane + fres * 0.16 + lines * seam_alpha) * fade, 0.0, 1.0);
}
