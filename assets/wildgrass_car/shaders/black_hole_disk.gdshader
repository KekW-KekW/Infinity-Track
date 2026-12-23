shader_type spatial;
// Master Star (a small black hole): the flat disk of burning matter that circles the core. UV.x runs once round the
// disk, UV.y from its inner edge (0) to its outer edge (1). White-hot inside, cooling to orange and dull red outside,
// drawn out into streaks along the orbit; the side turning toward the eye burns brighter.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add, fog_disabled;

uniform vec3 hot : source_color = vec3(1.0, 0.96, 0.84);
uniform vec3 warm : source_color = vec3(1.0, 0.56, 0.14);
uniform vec3 cool : source_color = vec3(0.64, 0.13, 0.26);
// Turns of the streaks per second, roughly.
uniform float spin = 1.0;
uniform float energy = 1.9;

varying vec3 cam_local;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.37, 0.71));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void vertex() {
	cam_local = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	float a = UV.x * 6.2831853;
	float v = UV.y;
	float turn = TIME * spin * 6.2831853;
	// two layers of streaks wound into a spiral, the finer one running slower
	float a1 = a + turn * 0.55 + v * 5.0;
	float a2 = a + turn * 0.3 + v * 9.0;
	float n1 = vnoise(vec3(cos(a1) * 1.7, sin(a1) * 1.7, v * 6.0));
	float n2 = vnoise(vec3(cos(a2) * 3.4 + 5.0, sin(a2) * 3.4, v * 14.0));
	float streak = 0.16 + 1.1 * n1 * n1 * (0.35 + n2);
	float heat = pow(1.0 - v, 1.5);
	float dens = smoothstep(0.0, 0.08, v) * (1.0 - smoothstep(0.4, 1.0, v)) * (0.22 + 0.78 * heat) * streak;
	vec3 col = mix(cool, warm, smoothstep(0.0, 0.5, heat));
	col = mix(col, hot, smoothstep(0.5, 1.0, heat));
	// the streaks travel toward smaller angles, so that is the way the matter moves
	vec2 to_cam = normalize(cam_local.xz + vec2(0.00001, 0.0));
	float toward = dot(vec2(sin(a), -cos(a)), to_cam);
	ALBEDO = col * energy * (1.0 + 0.55 * toward);
	ALPHA = clamp(dens * 1.5, 0.0, 1.0);
}
