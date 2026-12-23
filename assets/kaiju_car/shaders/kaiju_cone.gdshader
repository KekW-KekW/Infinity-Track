shader_type spatial;
// Kaiju Car: searchlight and helicopter lamp beams. A cone that reads as lit rain and haze: brightest where
// you look through its middle, gone at its edges, fading along its length. COLOR.a = strength at this vertex.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float energy = 1.0;
uniform float softness = 2.2;

void fragment() {
	float through = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), softness);
	// rain drifting through the beam
	float streak = 0.82 + 0.18 * sin(UV.x * 40.0 + TIME * 0.7) * sin(UV.y * 9.0 - TIME * 2.0);
	ALBEDO = COLOR.rgb * COLOR.a * through * streak * energy;
}
