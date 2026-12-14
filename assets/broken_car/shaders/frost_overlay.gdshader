shader_type spatial;
// Ice coat laid over a whole enemy (material_overlay): blue-grey chill everywhere, frost ferns and hard ice in patches that stick
// to the body (UV), snow on the shoulders, a cold rim, and a white-blue flash when it is hit.
render_mode blend_mix, cull_back, depth_draw_never, specular_schlick_ggx;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float strength = 0.75;
uniform float flash = 0.0;
uniform float uv_scale = 2.6;
uniform float rim_power = 2.2;
varying vec3 wn;
void vertex() { wn = normalize(MODEL_NORMAL_MATRIX * NORMAL); VERTEX += NORMAL * 0.004; }
void fragment() {
	vec4 a = texture(grime, UV * uv_scale);
	vec4 b = texture(grime, UV * uv_scale * 3.7 + 0.3);
	float m = a.g * 0.55 + b.r * 0.45 + wn.y * 0.16;
	float th = mix(0.95, 0.42, strength);
	float ice = smoothstep(th, th + 0.07, m);
	float lip = smoothstep(th - 0.05, th, m) * (1.0 - ice);
	float snow = smoothstep(0.55, 0.85, wn.y + (b.g - 0.5) * 0.6) * smoothstep(0.1, 0.5, strength);
	float f = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);
	vec3 col = mix(vec3(0.20, 0.40, 0.56), mix(vec3(0.50, 0.74, 0.90), vec3(0.90, 0.97, 1.0), b.a), ice);
	col = mix(col, vec3(0.93, 0.97, 1.0), snow);
	ALBEDO = mix(col, vec3(0.85, 0.97, 1.0), flash);
	EMISSION = vec3(0.16, 0.62, 0.95) * (f * 0.9 * strength + lip * 0.22 * strength) + vec3(0.65, 0.92, 1.0) * flash * 1.3;
	ROUGHNESS = mix(0.5, 0.18, ice * (1.0 - snow));
	SPECULAR = 0.65;
	ALPHA = clamp(0.34 * strength + ice * 0.6 * strength + snow * 0.55 + f * 0.5 * strength + flash, 0.0, 1.0);
}
