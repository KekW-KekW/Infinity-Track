shader_type spatial;
// Glowing veins: light runs along them (UV.y = metres along the vein, UV.x = phase).
render_mode unshaded, shadows_disabled;
uniform vec3 col : source_color = vec3(0.2, 0.95, 1.0);
uniform vec3 col_b : source_color = vec3(0.85, 0.35, 1.0);
uniform float energy = 1.0;
instance uniform float flash = 0.0;
instance uniform float dead = 0.0;
instance uniform vec4 alert : source_color = vec4(0.0);
varying float run;
varying float ph;
void vertex() { run = UV.y; ph = UV.x; }
// Dissolves right in front of the lens, so nothing organic can block the view when the camera swings through it.
void near_fade(float dist, vec2 px) {
	if (dist < 1.9) {
		float d = fract(52.9829189 * fract(dot(floor(px), vec2(0.06711056, 0.00583715))));
		if ((dist - 0.75) / 1.15 < d) discard;
	}
}
void fragment() {
	near_fade(-VERTEX.z, FRAGCOORD.xy);
	float w = pow(0.5 + 0.5 * sin(run * 2.6 - TIME * 2.4 + ph * 6.28), 6.0);
	vec3 c = mix(col, col_b, smoothstep(0.82, 0.95, fract(ph * 7.3)));
	c = mix(c, alert.rgb, alert.a);
	ALBEDO = mix(c * energy * (0.5 + 1.1 * w), vec3(0.03, 0.02, 0.03), dead) + flash;
}
