shader_type spatial;
// Spectators: one modelled body, dressed and moved per instance. INSTANCE_CUSTOM: x phase, y how excited, z shirt pick, w skin pick.
// Vertex colour R marks the part: 0 skin, 0.25 hair / cap, 0.5 shirt, 0.75 trousers; G = raised arm weight, B = part shading.
render_mode diffuse_burley, cull_disabled;
varying vec3 tint;
varying flat float part;
uniform float cheer = 0.35;
void vertex() {
	float ph = INSTANCE_CUSTOM.x * 6.283;
	float ex = clamp(INSTANCE_CUSTOM.y * 0.8 + cheer, 0.0, 1.0);
	float hop = abs(sin(TIME * (3.2 + INSTANCE_CUSTOM.y * 1.6) + ph)) * ex;
	float wave = sin(TIME * 5.0 + ph * 2.0);
	if (COLOR.g > 0.5) {
		float up = smoothstep(0.35, 0.7, ex);
		VERTEX.y += (VERTEX.y - 0.92) * 0.0 + COLOR.g * 0.0;
		VERTEX.x += wave * 0.10 * up * max(VERTEX.y - 1.0, 0.0);
	}
	VERTEX.y += hop * 0.16;
	VERTEX.x += sin(TIME * 1.3 + ph) * 0.03 * VERTEX.y;
	part = COLOR.r;
	vec3 shirts[8] = { vec3(0.85, 0.10, 0.12), vec3(0.95, 0.62, 0.08), vec3(0.40, 0.16, 0.75), vec3(0.08, 0.62, 0.40), vec3(0.85, 0.22, 0.55), vec3(0.75, 0.77, 0.80), vec3(0.06, 0.20, 0.70), vec3(0.04, 0.62, 0.80) };
	vec3 skins[4] = { vec3(0.80, 0.55, 0.42), vec3(0.58, 0.36, 0.24), vec3(0.33, 0.19, 0.12), vec3(0.88, 0.66, 0.52) };
	vec3 shirt = shirts[int(INSTANCE_CUSTOM.z * 7.99)];
	vec3 skin = skins[int(INSTANCE_CUSTOM.w * 3.99)];
	vec3 hair = mix(vec3(0.05, 0.035, 0.03), shirts[int(fract(INSTANCE_CUSTOM.z * 37.0) * 7.99)], step(0.55, fract(INSTANCE_CUSTOM.w * 17.0)));
	tint = part < 0.12 ? skin : (part < 0.38 ? hair : (part < 0.62 ? shirt : mix(vec3(0.05, 0.07, 0.13), vec3(0.22, 0.18, 0.14), fract(INSTANCE_CUSTOM.w * 9.0))));
	tint *= COLOR.b * 0.62;
}
void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
