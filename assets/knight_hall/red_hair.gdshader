shader_type spatial;
// The Black Knight's long red hair-plume (knight_boss.gd): ribbon locks simulated as spring chains and rebuilt every frame.
// UV.x across a lock, UV.y root (0) to tip (1). Deep crimson at the root to scarlet tips, fine strand lines, ragged tapering tips,
// light glowing through the thin ends.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec3 root_color : source_color = vec3(0.4, 0.012, 0.018);
uniform vec3 tip_color : source_color = vec3(0.9, 0.09, 0.045);
uniform float seed = 0.0;

float h11(float x) { return fract(sin(x * 91.7 + seed * 3.1) * 43758.5453); }
void fragment() {
	float x = UV.x;
	float y = UV.y;
	float strand = h11(floor(x * 26.0));
	float lines = 0.75 + 0.25 * sin(x * 160.0 + strand * 6.0 + y * 3.0);
	// Ragged tips: each strand ends at its own length; edges thin out.
	float tip_len = 0.82 + strand * 0.18;
	float edge = 1.0 - smoothstep(0.38, 0.5, abs(x - 0.5) + y * 0.08);
	float a = step(y, tip_len) * edge;
	a *= 1.0 - smoothstep(tip_len - 0.12, tip_len, y) * step(0.5, h11(floor(x * 26.0) + 11.0));
	vec3 col = mix(root_color, tip_color, smoothstep(0.0, 0.85, y)) * lines;
	col *= 0.8 + strand * 0.35;
	ALBEDO = col;
	ROUGHNESS = 0.45;
	SPECULAR = 0.55;
	BACKLIGHT = tip_color * 0.6 * y;
	EMISSION = col * 0.14; // stays a vivid red in the gloom of the hall
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
