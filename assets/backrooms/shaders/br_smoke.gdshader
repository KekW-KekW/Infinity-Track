shader_type spatial;
// Smiler body: billboarded sheets of living darkness. Animated noise eats the edges, so the shape never quite holds still.
// `dissolve` 0..1 thins it out (death / lurking), `flash` whitens it for the hit flash.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://assets/backrooms/shaders/br_noise.gdshaderinc"

uniform vec3 col : source_color = vec3(0.012, 0.01, 0.012);
uniform float density = 1.0;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float flash = 0.0;
uniform float seed = 0.0;

void vertex() {
	// Upright billboard: turns to the camera around Y only, keeps its scale.
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 side = normalize(cross(up, INV_VIEW_MATRIX[2].xyz));
	vec3 fwd = normalize(cross(side, up));
	mat4 bb = mat4(vec4(side * length(MODEL_MATRIX[0].xyz), 0.0), vec4(up * length(MODEL_MATRIX[1].xyz), 0.0), vec4(fwd * length(MODEL_MATRIX[2].xyz), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 u = UV * 2.0 - 1.0;
	float r = length(u * vec2(1.0, 0.85));
	float t = TIME * 0.35;
	float n = br_fbm(UV * 3.2 + vec2(seed, -t)) * 0.65 + br_fbm(UV * 7.0 + vec2(t * 0.7, seed)) * 0.35;
	float a = (1.0 - smoothstep(0.35, 1.0, r + (n - 0.5) * 0.7)) * density;
	a *= smoothstep(dissolve, dissolve + 0.25, n + 0.2);
	ALBEDO = mix(col, vec3(1.0, 0.95, 0.9), flash);
	ALPHA = clamp(a, 0.0, 1.0);
}
