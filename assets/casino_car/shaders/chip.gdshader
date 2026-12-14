shader_type spatial;
// Casino chip: instance colour body, six white edge spots round the rim and a white dashed ring plus a lighter inlay on the faces.
// The chip mesh carries UV.x = angle (0..1) on the edge and face UVs centred on 0.5; UV2.x = 0 face, 1 edge.
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec3 inlay : source_color = vec3(0.95, 0.93, 0.85);

void fragment() {
	vec3 base = COLOR.rgb;
	vec3 col = base;
	if (UV2.x > 0.5) {
		float a = fract(UV.x * 6.0);
		col = mix(base, inlay, step(0.62, a) * step(a, 0.9));
	} else {
		vec2 c = UV - 0.5;
		float r = length(c) * 2.0;
		float ang = atan(c.y, c.x) / 6.2831853 + 0.5;
		float dash = step(0.5, fract(ang * 8.0));
		col = mix(col, inlay, step(0.78, r) * step(r, 0.92) * dash);
		col = mix(col, mix(base, inlay, 0.55), step(r, 0.55) * step(0.48, r));
		col = mix(col, base * 1.15, step(r, 0.48));
	}
	ALBEDO = col;
	ROUGHNESS = 0.38;
	SPECULAR = 0.45;
}
