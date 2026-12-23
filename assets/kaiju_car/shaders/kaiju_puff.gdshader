shader_type spatial;
// Kaiju Car: dust, smoke, concrete haze and flames. Camera-facing puffs drawn by a MultiMesh (kaiju_fx.gd).
// INSTANCE_CUSTOM: x = age 0..1, y = own random number, z = heat (0 = dust or smoke, 1 = a flame tongue), w = spin.
// COLOR = tint and opacity. A flame is drawn as an upright tongue that is wide at its root, torn into licks at the
// tip and runs from a pale heart through orange to a deep red edge; the smoke above it is a separate cold puff.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, unshaded;

uniform vec3 fire_color : source_color = vec3(1.0, 0.45, 0.1);
uniform float fire_energy = 5.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear, repeat_disable;

varying float age;
varying float rnd;
varying float heat;

float hash1(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1.0, 0.0)), f.x), mix(hash1(i + vec2(0.0, 1.0)), hash1(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	age = INSTANCE_CUSTOM.x;
	rnd = INSTANCE_CUSTOM.y;
	heat = INSTANCE_CUSTOM.z;
	float sz = length(MODEL_MATRIX[0].xyz);
	vec2 v;
	if (heat > 0.5) {
		// a flame stands up from its root: taller than wide, leaning a little with the wind
		float lean = (rnd - 0.5) * 0.5 + 0.16;
		v = vec2(VERTEX.x * 0.8 + (VERTEX.y + 1.0) * lean * 0.5, VERTEX.y * 1.35 + 0.95) * sz;
	} else {
		float spin = INSTANCE_CUSTOM.w + age * (rnd - 0.5) * 1.5;
		vec2 c = vec2(cos(spin), sin(spin));
		v = vec2(VERTEX.x * c.x - VERTEX.y * c.y, VERTEX.x * c.y + VERTEX.y * c.x) * sz;
	}
	vec4 centre = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	centre.xy += v;
	POSITION = PROJECTION_MATRIX * centre;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	// soft where it meets the ground and the walls
	float scene = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 sp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene, 1.0);
	float scene_z = -sp.z / sp.w;
	float soft = clamp((scene_z + VERTEX.z) / 1.2, 0.0, 1.0);
	// thin out right in front of the lens so the player is never blinded
	float near = smoothstep(2.5, 11.0, -VERTEX.z);
	if (heat > 0.5) {
		float up = 0.5 - q.y * 0.5; // 0 at the root, 1 at the tip
		float lick = vnoise2(vec2(q.x * 2.6 + rnd * 19.0, q.y * 2.2 + TIME * 3.4 + rnd * 7.0));
		float fine = vnoise2(vec2(q.x * 6.5 + rnd * 5.0, q.y * 4.5 + TIME * 5.5 + rnd * 3.0));
		float sway = (lick - 0.5) * 0.6 * up;
		float width = mix(0.72, 0.05, pow(up, 1.3)) * (0.7 + 0.6 * fine);
		float tongue = smoothstep(width, width * 0.3, abs(q.x + sway));
		tongue *= smoothstep(0.0, 0.1, up) * (1.0 - smoothstep(0.5 + 0.42 * lick, 1.0, up));
		float burn = smoothstep(0.0, 0.14, age) * (1.0 - smoothstep(0.5, 1.0, age));
		vec3 col = mix(vec3(0.82, 0.12, 0.02), fire_color, smoothstep(0.05, 0.55, tongue));
		col = mix(col, vec3(1.0, 0.84, 0.46), smoothstep(0.55, 1.0, tongue * (1.0 - up * 0.85)));
		ALBEDO = col * fire_energy * (0.55 + 0.6 * fine);
		ALPHA = clamp(tongue * 1.3, 0.0, 1.0) * burn * soft * near * COLOR.a;
	} else {
		float n = vnoise2(q * 2.2 + rnd * 37.0) * 0.6 + vnoise2(q * 5.3 + rnd * 11.0 + age * 1.5) * 0.4;
		float body = smoothstep(1.0, 0.25, r + (n - 0.5) * 0.7);
		float fade = smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.45, 1.0, age));
		ALBEDO = COLOR.rgb * (0.55 + 0.6 * n) * (1.0 - 0.35 * r);
		ALPHA = COLOR.a * body * fade * soft * near;
	}
}
