shader_type spatial;
// Master Star (a small black hole): a disc that always faces the eye. It bends the picture behind it in toward the
// core, draws the thin ring of light that hugs the core's edge, and the glow of the far side of the disk of matter,
// which the bending lifts over the top of the core and under it.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
// Radius of the black core, as a share of this disc's radius.
uniform float horizon : hint_range(0.05, 0.9) = 0.27;
// How hard the scene behind is pulled round the core (0 = no bending).
uniform float bend : hint_range(0.0, 3.0) = 1.0;
uniform vec3 ring_color : source_color = vec3(1.0, 0.88, 0.64);
uniform vec3 halo_color : source_color = vec3(1.0, 0.5, 0.14);
uniform float ring_energy = 3.2;
uniform float halo_energy = 1.1;

void vertex() {
	// face the eye, keeping the model's size
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sx, INV_VIEW_MATRIX[1] * sy, INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// screen distance covered by one unit of this disc (taken before anything is thrown away)
	vec2 per_unit = vec2(dFdx(SCREEN_UV.x) / dFdx(p.x), dFdy(SCREEN_UV.y) / dFdy(p.y));
	float r = length(p);
	if (r >= 1.0) {
		discard;
	}
	vec2 dir = p / max(r, 0.0001);
	// Light that reaches the eye at distance r from the core set out from nearer the core: the closer to the edge
	// of the core, the further it was bent, until the far side of the scene shows through as a ring.
	float ein = horizon * 1.3;
	float fade = smoothstep(1.0, 0.5, r);
	float shift = min(bend * ein * ein / max(r, 0.03) * fade, r + 0.8);
	vec3 bg = texture(screen_tex, SCREEN_UV - dir * shift * per_unit).rgb;
	// the picture dims as it nears the core
	bg *= mix(1.0, smoothstep(horizon * 0.95, horizon * 1.5, r), clamp(bend, 0.0, 1.0) * 0.85);
	float x_ring = (r - horizon * 1.08) / (horizon * 0.07);
	float ring = exp(-x_ring * x_ring);
	float x_halo = (r - horizon * 1.36) / (horizon * 0.2);
	float halo = exp(-x_halo * x_halo) * (0.12 + 0.88 * dir.y * dir.y);
	halo *= 0.85 + 0.15 * sin(TIME * 5.0 + atan(dir.y, dir.x) * 5.0);
	vec3 col = bg + ring_color * ring * ring_energy + halo_color * halo * halo_energy;
	col *= step(horizon, r); // the core itself gives back nothing
	ALBEDO = col;
	ALPHA = smoothstep(1.0, 0.9, r);
}
