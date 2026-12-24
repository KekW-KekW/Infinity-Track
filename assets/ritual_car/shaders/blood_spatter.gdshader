shader_type spatial;
// Blood flecked over the butcher (Space Nomad, the cleaver) in the Ritual Room: a lit, wet overlay that thickens with
// every cut. Skinned meshes take the pattern from their UVs (it must not swim as the body moves), rigid ones from
// their own space.
render_mode blend_mix, depth_draw_never, cull_back;

// 0 = clean .. 1 = drenched.
uniform float amount = 0.0;
// 1 = pattern laid out in UV space, 0 = in object space.
uniform float uv_space = 1.0;
uniform float pattern_scale = 1.0;
// Lifts the overlay off the surface along the normal (m); for small rigid gear pieces whose own shader moves them a little.
uniform float push = 0.0;
uniform vec3 blood_col : source_color = vec3(0.4, 0.012, 0.02);
uniform vec3 blood_dark : source_color = vec3(0.13, 0.0, 0.008);
// Keeps the red readable in the dark hall.
uniform float self_light = 0.3;
varying vec3 op;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	op = VERTEX;
	VERTEX += NORMAL * push;
}

void fragment() {
	vec3 q = (uv_space > 0.5 ? vec3(UV * 11.0, 0.37) : op * 13.0) * pattern_scale;
	float blot = vnoise(q) * 0.55 + vnoise(q * 2.6 + 5.0) * 0.3 + vnoise(q * 6.3 + 9.0) * 0.15;
	float cut_at = 1.0 - amount * 0.52;
	float a = smoothstep(cut_at, cut_at + 0.03, blot);
	float flecks = smoothstep(1.0 - amount * 0.34, 1.0 - amount * 0.34 + 0.02, vnoise(q * 11.0 + 2.0));
	a = max(a, flecks * 0.92);
	vec3 col = mix(blood_dark, blood_col, clamp(blot * 1.3, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 0.1;
	SPECULAR = 0.75;
	METALLIC = 0.0;
	EMISSION = col * self_light;
	ALPHA = a * 0.96;
}
