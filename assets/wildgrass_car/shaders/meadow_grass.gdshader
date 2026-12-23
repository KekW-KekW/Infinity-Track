shader_type spatial;
// Wildgrass Car meadow: every blade is real geometry (MultiMesh clumps). UV.y runs root to tip, COLOR is the clump's tint.
// The blades sway in slow gusts and lean away from up to eight "pushers" (Space Nomad, the creatures), so walking parts the grass.
render_mode cull_disabled, world_vertex_coords, diffuse_lambert, specular_disabled;

uniform vec3 base_col : source_color = vec3(0.03, 0.1, 0.04);
uniform vec3 tip_col : source_color = vec3(0.25, 0.44, 0.16);
uniform float wind = 1.0;
uniform float push_strength = 0.6;
uniform vec4 pushers[8];
varying float h;

void vertex() {
	h = UV.y;
	vec3 root = MODEL_MATRIX[3].xyz;
	float ph = root.x * 0.35 + root.z * 0.27;
	float gust = sin(TIME * 1.3 + ph) * 0.5 + sin(TIME * 2.9 + ph * 1.7) * 0.2 + sin(TIME * 0.45 + root.z * 0.08) * 0.6;
	vec3 off = vec3(0.1, 0.0, 0.055) * gust * wind;
	for (int i = 0; i < 8; i++) {
		float r = pushers[i].w;
		if (r > 0.0) {
			vec3 d = root - pushers[i].xyz;
			d.y = 0.0;
			float l = length(d);
			if (l < r) {
				float k = 1.0 - l / r;
				off += normalize(d + vec3(0.001, 0.0, 0.0)) * k * push_strength;
				off.y -= k * 0.35 * push_strength;
			}
		}
	}
	float len = length(MODEL_MATRIX[1].xyz);
	VERTEX += off * h * h * len;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.8));
}

void fragment() {
	vec3 c = mix(base_col, tip_col, smoothstep(0.0, 1.0, h)) * COLOR.rgb;
	c = mix(COLOR.rgb, c, COLOR.a); // alpha 0 = seed stalks keep their own colour
	ALBEDO = c * mix(0.55, 1.0, smoothstep(0.0, 0.35, h));
	ROUGHNESS = 0.85;
	BACKLIGHT = vec3(0.1, 0.2, 0.06) * h;
}
