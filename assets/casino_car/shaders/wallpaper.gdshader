shader_type spatial;
// Flocked damask wallpaper (UV in metres): deep red ground, slightly raised velvet flock motifs in a half-drop repeat,
// thin gold pinstripes between the motif columns.
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 ground_col : source_color = vec3(0.30, 0.035, 0.05);
uniform vec3 flock_col : source_color = vec3(0.19, 0.015, 0.025);
uniform vec3 gold_col : source_color = vec3(0.60, 0.42, 0.18);
uniform vec2 repeat_size = vec2(0.42, 0.56);

float motif(vec2 c) {
	// c in -0.5..0.5; a lily-like damask figure built from ellipses
	c.x = abs(c.x);
	float m = 0.0;
	m = max(m, 1.0 - smoothstep(0.0, 0.02, length((c - vec2(0.0, 0.05)) / vec2(0.09, 0.22)) - 1.0));
	m = max(m, 1.0 - smoothstep(0.0, 0.02, length((c - vec2(0.13, -0.02)) / vec2(0.12, 0.07)) - 1.0));
	m = max(m, 1.0 - smoothstep(0.0, 0.02, length((c - vec2(0.17, 0.16)) / vec2(0.05, 0.11)) - 1.0));
	m = max(m, 1.0 - smoothstep(0.0, 0.02, length((c - vec2(0.0, -0.3)) / vec2(0.05, 0.08)) - 1.0));
	float ring = abs(length(c / vec2(1.0, 1.3)) - 0.36);
	m = max(m, 1.0 - smoothstep(0.012, 0.022, ring));
	return clamp(m, 0.0, 1.0);
}

void fragment() {
	vec2 uv = UV / repeat_size;
	float colx = floor(uv.x);
	uv.y += mod(colx, 2.0) * 0.5;
	vec2 c = fract(uv) - 0.5;
	float m = motif(c);
	float stripe = 1.0 - smoothstep(0.004, 0.012, abs(fract(UV.x / repeat_size.x) - 0.0) * repeat_size.x);
	vec3 col = mix(ground_col, flock_col, m) * COLOR.rgb;
	col = mix(col, gold_col, stripe * 0.8);
	ALBEDO = col;
	ROUGHNESS = mix(0.55, 0.95, m);
	SPECULAR = mix(0.4, 0.15, m);
	METALLIC = stripe * 0.6;
	float e = 0.01;
	NORMAL_MAP = normalize(vec3(0.0, 0.0, 1.0)) * 0.5 + 0.5;
}
