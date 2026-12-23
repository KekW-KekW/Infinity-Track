shader_type spatial;
// Brace guard around Space Nomad: honeycomb plates that only show at the rim and where the sweep passes.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.35, 0.9, 1.0, 1.0);
uniform float alpha = 1.0;
uniform float hex_scale = 8.0;
uniform float hit = 0.0;

varying vec3 lp;

float hex_edge(vec2 p) {
	p.x *= 1.1547;
	p.y += mod(floor(p.x), 2.0) * 0.5;
	p = abs(fract(p) - 0.5);
	return abs(max(p.x * 1.5 + p.y, p.y * 2.0) - 1.0);
}

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.4);
	vec2 uv = vec2(atan(lp.x, lp.z) / 6.2831853 * hex_scale * 2.0, lp.y * hex_scale * 0.6);
	float line = smoothstep(0.1, 0.0, hex_edge(uv));
	float sweep = smoothstep(0.22, 0.0, abs(fract(lp.y * 0.4 - TIME * 0.55) - 0.5));
	float a = fres * 0.7 + line * (0.1 + fres * 0.55 + sweep * 0.4) + hit * 0.45;
	ALBEDO = tint.rgb * (1.0 + hit * 1.4 + sweep * line * 0.6);
	ALPHA = clamp(a, 0.0, 1.0) * alpha * tint.a;
}
