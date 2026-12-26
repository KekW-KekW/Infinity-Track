// Shared by the Ocean car's surfaces: light nets falling through the water, cyan with drifting magenta pools.
uniform sampler2D caustic_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform float caustic_intensity = 1.0;

vec3 caustics(vec3 wp, vec3 n) {
	vec2 uv = wp.xz + wp.y * vec2(0.42, 0.27);
	float t = TIME * 0.028;
	vec2 wob = vec2(sin(uv.y * 0.9 + TIME * 0.55), cos(uv.x * 0.8 - TIME * 0.47)) * 0.10;
	float a = texture(caustic_tex, (uv + wob) * 0.105 + vec2(t, t * 0.55)).r;
	float b = texture(caustic_tex, (uv.yx - wob) * 0.088 + vec2(-t * 0.8, t * 0.65)).g;
	float k = min(a, b) * 1.7 + a * b * 0.9 + (a + b) * 0.045;
	float pool = texture(grime, wp.xz * 0.019 + vec2(0.31, TIME * 0.0012)).r;
	vec3 tint = mix(vec3(0.16, 0.78, 0.95), vec3(0.95, 0.20, 0.78), smoothstep(0.52, 0.66, pool));
	float cloud = smoothstep(0.25, 0.62, texture(grime, wp.xz * 0.031 + vec2(-TIME * 0.004, 0.2)).g);
	float face = n.y > 0.0 ? mix(0.26, 1.0, n.y) : mix(0.26, 0.34, -n.y);
	float deep = smoothstep(-6.5, 0.5, wp.y) * 0.85 + 0.15;
	return tint * k * face * deep * mix(0.3, 1.0, cloud) * 0.62 * caustic_intensity;
}

// Dominant axis projection: uv plus the tangent frame that goes with it.
void box_uv(vec3 p, vec3 n, out vec2 uv, out vec3 t, out vec3 b) {
	vec3 a = abs(n);
	if (a.y > a.x && a.y > a.z) { uv = p.xz; t = vec3(1.0, 0.0, 0.0); b = vec3(0.0, 0.0, -1.0); }
	else if (a.x > a.z) { uv = vec2(p.z, -p.y); t = vec3(0.0, 0.0, 1.0); b = vec3(0.0, 1.0, 0.0); }
	else { uv = vec2(p.x, -p.y); t = vec3(1.0, 0.0, 0.0); b = vec3(0.0, 1.0, 0.0); }
}
