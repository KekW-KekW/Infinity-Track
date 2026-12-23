shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
// Binding chains of the Ritual Room: links of red light thrown from the pylons. Drawn with a MultiMesh; each link's
// place along its chain (0 at the pylon, 1 at the creature) comes in INSTANCE_CUSTOM.x.

uniform vec3 color : source_color = vec3(1.0, 0.09, 0.05);
uniform float energy = 2.0;
// how far the chain has been thrown (0 = still in the pylon, 1 = on the creature)
uniform float reach = 0.0;
// 1 = whole, 0 = let go and gone
uniform float fade = 1.0;
// the creature pulling against it
uniform float strain = 0.0;

varying float along;

void vertex() {
	along = INSTANCE_CUSTOM.x;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.5);
	// light running from the pylon into the creature
	float run = 0.5 + 0.5 * sin(along * 30.0 - TIME * 8.0);
	run = pow(run, 3.0);
	float made = 1.0 - smoothstep(reach - 0.03, reach + 0.01, along);
	// the leading links burn white while the chain is still flying
	float flying = 1.0 - step(0.995, reach);
	float lead = smoothstep(reach - 0.16, reach, along) * flying;
	// letting go: the chain breaks up from the creature's end
	float gone = smoothstep(fade - 0.05, fade + 0.25, along) * (1.0 - step(0.999, fade));
	vec3 c = color * energy * (0.3 + 1.1 * rim) * (0.75 + 0.9 * run + 1.4 * strain);
	c += vec3(1.0, 0.55, 0.4) * lead * 3.0;
	// links right in front of the lens thin out, so a chain never hides the cut
	float near = smoothstep(0.7, 2.0, length(VERTEX));
	ALBEDO = c * made * (1.0 - gone) * clamp(fade * 3.0, 0.0, 1.0) * (0.12 + 0.88 * near);
}
