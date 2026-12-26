shader_type spatial;
// Clear flowing brook: refracted bed, depth-tinted, scrolling ripples along the flow (UV.y = metres downstream, UV.x across 0..1).
// Steep stretches (waterfalls) churn white. COLOR.r = foam boost at falls and rocks, COLOR.a = edge fade.
render_mode blend_mix, cull_disabled, depth_draw_always, specular_schlick_ggx;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 shallow : source_color = vec3(0.42, 0.72, 0.70);
uniform vec3 deep : source_color = vec3(0.07, 0.24, 0.27);
uniform float flow_speed = 0.9;
varying vec3 wn;
varying float edge;
varying float boost;
void vertex() {
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	edge = COLOR.a;
	boost = COLOR.r;
}
float ht(vec2 uv) {
	return texture(noise_tex, uv).g * 0.6 + texture(noise_tex, uv * 2.3 + 0.37).b * 0.4;
}
void fragment() {
	float steep = 1.0 - smoothstep(0.5, 0.92, wn.y);
	float sp = flow_speed * (1.0 + steep * 4.0);
	vec2 uv = vec2(UV.x * 0.9, UV.y * 0.25);
	vec2 a = uv + vec2(0.0, -TIME * sp * 0.25);
	vec2 b = uv * 1.7 + vec2(0.31, -TIME * sp * 0.41);
	float e = 0.004;
	float h0 = ht(a) + ht(b) * 0.6;
	float hx = ht(a + vec2(e, 0.0)) + ht(b + vec2(e, 0.0)) * 0.6;
	float hy = ht(a + vec2(0.0, e)) + ht(b + vec2(0.0, e)) * 0.6;
	vec3 bump = vec3((h0 - hx) / e, 1.0, (h0 - hy) / e) * vec3(0.012, 1.0, 0.012);
	vec3 n = normalize(vec3(bump.x, 1.0, bump.z));
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(n.x, n.y, n.z, 0.0)).xyz, 0.55));

	float scene_depth = texture(depth_tex, SCREEN_UV).r;
	vec4 world = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_depth, 1.0);
	float lin_scene = -world.z / world.w;
	float lin_here = -VERTEX.z;
	float thick = clamp(lin_scene - lin_here, 0.0, 4.0);
	vec2 refr = SCREEN_UV + n.xz * 0.025 * smoothstep(0.0, 0.25, thick);
	vec3 under = texture(screen_tex, refr).rgb;
	float dt = smoothstep(0.0, 0.55, thick);

	float churn = texture(noise_tex, vec2(UV.x * 1.3, UV.y * 0.6 - TIME * sp * 0.6)).g;
	float foam = steep * smoothstep(0.25, 0.65, churn + 0.25);
	foam += boost * smoothstep(0.45, 0.8, churn);
	foam += (1.0 - smoothstep(0.0, 0.07, thick)) * 0.55 * smoothstep(0.4, 0.7, churn);
	foam = clamp(foam, 0.0, 1.0);
	// the refracted bed shows through as light (it is already lit); the water's own body and foam take the lighting
	EMISSION = under * shallow * 1.3 * (1.0 - dt * 0.62) * (1.0 - foam);
	ALBEDO = mix(deep * dt * 0.62, vec3(0.92, 0.97, 0.98), foam);
	ROUGHNESS = mix(0.04, 0.5, foam);
	SPECULAR = 0.7;
	ALPHA = clamp(edge, 0.0, 1.0);
}
