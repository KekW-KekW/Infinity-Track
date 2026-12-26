shader_type spatial;
// Playing card (quad, UV 0..1): the face comes from the 13 x 4 atlas drawn at load time, picked by the instance uniform `face`
// (0..51); the back is a maroon diamond lattice with a white border.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D atlas : source_color, filter_linear_mipmap;
instance uniform int face = 0;

void fragment() {
	vec2 uv = UV;
	if (FRONT_FACING) {
		int col = face % 13;
		int row = face / 13;
		vec2 a = (vec2(float(col), float(row)) + uv) / vec2(13.0, 4.0);
		ALBEDO = texture(atlas, a).rgb;
	} else {
		vec2 c = (uv - 0.5) * vec2(1.0, 1.4);
		float border = step(0.42, abs(uv.x - 0.5)) + step(0.44, abs(uv.y - 0.5));
		vec2 p = uv * vec2(9.0, 13.0);
		vec2 f = fract(vec2(p.x + p.y, p.x - p.y) * 0.5) - 0.5;
		float lat = step(0.38, max(abs(f.x), abs(f.y)));
		vec3 back = mix(vec3(0.45, 0.04, 0.07), vec3(0.85, 0.8, 0.75), lat * 0.6);
		ALBEDO = mix(back, vec3(0.95, 0.94, 0.9), clamp(border, 0.0, 1.0));
	}
	ROUGHNESS = 0.45;
	SPECULAR = 0.4;
}
