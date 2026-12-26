shader_type spatial;
// Rusted floor grating with long round-ended slots. Up close the slots are really open; far away they close into a dark pattern.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D tex_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rust_a : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform vec2 cell = vec2(0.80, 0.19);
uniform vec2 slot = vec2(0.31, 0.052);
uniform float open_range = 30.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float sd(vec2 p) {
	vec2 q = abs(mod(p + cell * 0.5, cell) - cell * 0.5);
	return length(vec2(max(q.x - (slot.x - slot.y), 0.0), q.y)) - slot.y;
}
void fragment() {
	float d = sd(wp.xz);
	float dist = length(wp - CAMERA_POSITION_WORLD);
	if (dist < open_range && d < 0.0) { discard; }
	float w = max(fwidth(d), 0.001);
	float steel = smoothstep(-w, w, d);
	vec4 g = texture(grime, wp.xz * 0.13);
	vec4 g2 = texture(grime, wp.xz * 0.61 + 0.4);
	vec3 col = texture(tex_a, wp.xz * 0.7).rgb * COLOR.rgb * (0.55 + 0.7 * g.r);
	col = mix(col, texture(rust_a, wp.xz * 0.8).rgb * vec3(1.15, 0.8, 0.6), smoothstep(0.44, 0.56, g.g * 0.6 + g2.r * 0.4));
	col *= 0.45 + 0.55 * smoothstep(0.0, 0.028, d); // worn dark lip round every slot
	float fr = smoothstep(0.6, 0.74, g.b * 0.5 + g2.a * 0.5);
	col = mix(col, vec3(0.74, 0.84, 0.92), fr * 0.75);
	ALBEDO = mix(vec3(0.02, 0.025, 0.03), col, steel);
	METALLIC = 0.35 * steel * (1.0 - fr);
	ROUGHNESS = 0.62;
	vec2 e = vec2(0.004, 0.0);
	vec2 gr = vec2(sd(wp.xz + e.xy) - d, sd(wp.xz + e.yx) - d) / 0.004 * (1.0 - smoothstep(0.0, 0.022, d)) * 0.7;
	vec3 wn = normalize(vec3(-gr.x, 1.0, -gr.y)) * (FRONT_FACING ? 1.0 : -1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
