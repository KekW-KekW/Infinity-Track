shader_type spatial;
// Cracked avenue: asphalt with worn lane paint, gravel spilling off the track bed, potholes and still rainwater.
// Vertex colour: R = standing water, G = pothole, B = gravel / dirt, A = lane paint allowed.
uniform sampler2D tex_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float lane_x = 6.4;
uniform float edge_x = 10.0;
varying vec3 wp;

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wp.xz;
	vec4 g1 = texture(grime, p * 0.053);
	vec4 g2 = texture(grime, p * 0.21 + 0.3);
	vec4 as1 = texture(tex_a, p * 0.17);
	vec4 as2 = texture(tex_a, p.yx * 0.37 + 0.5);
	vec3 col = mix(as1.rgb, as2.rgb, smoothstep(0.5, 0.62, g1.g)) * 1.25;
	vec2 nm = mix(texture(tex_n, p * 0.17).xy, texture(tex_n, p.yx * 0.37 + 0.5).xy, smoothstep(0.5, 0.62, g1.g)) * 2.0 - 1.0;
	float rough = 0.9;
	// Worn paint: dashed lane line and solid edge line on both sides.
	float ax = abs(p.x);
	float dash = step(0.5, fract(p.y / 5.2));
	float line = (1.0 - smoothstep(0.075, 0.10, abs(ax - lane_x))) * dash + (1.0 - smoothstep(0.05, 0.075, abs(ax - edge_x)));
	float worn = smoothstep(0.34, 0.47, g2.g * 0.7 + g2.a * 0.3) * smoothstep(0.12, 0.24, dot(as1.rgb, vec3(0.333)) * 1.6);
	col = mix(col, vec3(0.78, 0.76, 0.66) * (0.7 + 0.4 * g2.a), clamp(line, 0.0, 1.0) * worn * COLOR.a);
	// Gravel and dirt.
	float gr = smoothstep(0.42, 0.56, COLOR.b * 0.9 + (g2.g - 0.5) * 0.7 + (g2.a - 0.5) * 0.3);
	vec3 gcol = texture(gravel_a, p * 1.1).rgb * 1.1;
	col = mix(col, gcol, gr);
	nm = mix(nm, texture(gravel_n, p * 1.1).xy * 2.0 - 1.0, gr);
	// Potholes: a dark broken rim, then rough sub-base.
	float ph = COLOR.g + (g2.g - 0.5) * 0.5;
	float hole = smoothstep(0.5, 0.54, ph);
	float lip = smoothstep(0.43, 0.5, ph) * (1.0 - hole);
	col = mix(col, gcol * 0.55, hole);
	col *= 1.0 - 0.75 * lip;
	col *= 0.62 + 0.75 * g1.r;
	// Water fills the low spots: dark, flat and mirror-smooth, with a wet band around it.
	float w = COLOR.r + (g2.r - 0.5) * 0.55 + (g1.g - 0.5) * 0.3;
	float wet = smoothstep(0.3, 0.5, w);
	float pool = smoothstep(0.5, 0.53, w);
	float ring = smoothstep(0.47, 0.5, w) * (1.0 - smoothstep(0.515, 0.55, w));
	col *= 1.0 - 0.45 * wet;
	rough = mix(rough, 0.5, wet);
	vec2 rip = vec2(texture(grime, p * 0.5 + vec2(TIME * 0.02, 0.0)).g - 0.5, texture(grime, p * 0.5 + vec2(0.4, TIME * 0.017)).g - 0.5) * 0.05;
	col = mix(col, mix(vec3(0.045, 0.055, 0.04), col * 0.4, 0.35), pool);
	col *= 1.0 - 0.6 * ring;
	nm = mix(nm * 1.1, rip, pool);
	rough = mix(rough, 0.03, pool);
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = mix(0.4, 0.75, pool);
	vec3 n = normalize(vec3(nm.x, 1.0, -nm.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
