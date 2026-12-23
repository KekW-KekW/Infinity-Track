shader_type spatial;
// Kaiju Car: the dorsal plates. Dark bone that burns blue from the root, with ridges fanning out to the points.
// CUSTOM0.xyz = rest position (m), CUSTOM0.w = place along the back (0 tail tip .. 1 head).
// UV = (across -0.5 .. 0.5, root 0 .. point 1). UV2.x = 1 on the outline, 0 at the core. COLOR.r = the plate's own random number, COLOR.g = 1 on the side rows.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 bone_dark : source_color = vec3(0.085, 0.092, 0.105);
uniform vec3 glow_color : source_color = vec3(0.045, 0.36, 1.0);
uniform vec3 hot_color : source_color = vec3(0.6, 0.9, 1.0);
// Resting glow of every plate.
uniform float idle_glow = 0.55;
// Hyper beam: extra glow of the plates that are lit, and how far up the back they are lit (tail 0 .. head 1).
uniform float charge : hint_range(0.0, 2.0) = 0.0;
uniform float charge_front = 0.0;
// Lightning flash over the whole back.
uniform float flash = 0.0;
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float glow_energy = 3.2;

varying vec3 rest;
varying float place;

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
	rest = CUSTOM0.xyz;
	place = CUSTOM0.w;
}

void fragment() {
	float rnd = COLOR.r;
	float a = UV.x;
	float b = clamp(UV.y, 0.0, 1.0);
	// ridges fan out from below the root
	vec2 q = vec2(a, b + 0.3);
	float ang = atan(q.x, q.y);
	float fan = 0.5 + 0.5 * sin(ang * 52.0 + rnd * 31.0 + vnoise2(vec2(ang * 9.0, b * 3.0 + rnd * 7.0)) * 3.0);
	float ridge = smoothstep(0.25, 0.95, fan);
	float grain = vnoise2(vec2(a * 22.0 + rnd * 13.0, b * 9.0));
	// bump from the ridges
	float hh = ridge * 0.03 * (1.0 - b * 0.5);
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	float dhx = dFdx(hh);
	float dhy = dFdy(hh);
	vec3 nn = normalize(NORMAL);
	if (!FRONT_FACING) {
		nn = -nn;
	}
	vec3 r1 = cross(dpy, nn);
	vec3 r2 = cross(nn, dpx);
	float det = dot(dpx, r1);
	NORMAL = normalize(abs(det) * nn - sign(det) * (dhx * r1 + dhy * r2));

	float e = clamp(UV2.x, 0.0, 1.0);
	ALBEDO = bone_dark * (0.45 + 0.8 * ridge) * (0.75 + 0.5 * grain) * mix(0.55, 1.0, e);
	ROUGHNESS = 0.5;
	SPECULAR = 0.5;

	// heat: strongest at the root and along the middle, the points and the rim stay dark bone
	float root = pow(1.0 - b, 1.35);
	float mid = 1.0 - smoothstep(0.08, 0.46, abs(a) * (1.0 + b * 0.9));
	float veins = smoothstep(0.55, 0.95, fan) * (1.0 - b * 0.75);
	// the outline and the points stay dark bone: the fire sits in the body of the plate and in its veins
	float body = 1.0 - smoothstep(0.3, 0.97, e + (fan - 0.5) * 0.22);
	float heat = body * (0.3 + 0.7 * root) * (0.55 + 0.45 * mid) + veins * body * 0.5 + root * root * 0.35;
	float lit = smoothstep(charge_front + 0.012, charge_front - 0.03, place);
	float pulse = 0.82 + 0.18 * sin(TIME * (1.6 + rnd * 1.4) + rnd * 40.0);
	float crackle = step(0.985, hash1(vec2(floor(TIME * 24.0), rnd * 91.0))) * 0.8;
	float level = idle_glow * pulse + lit * charge * (0.8 + crackle) + flash + crackle * idle_glow * 0.6;
	float g = heat * level * (1.0 + 0.25 * lit * charge);
	// a thin live rim when fully charged
	float rim = pow(1.0 - abs(dot(nn, normalize(VIEW))), 3.0);
	g += rim * 0.25 * (lit * charge + flash) * (1.0 - b * 0.5);
	// stays blue: only the hottest roots go toward white, and never all the way
	vec3 em = mix(glow_color * 0.55, hot_color, clamp(g * 0.8 - 0.3, 0.0, 0.55)) * g;

	float dn = hash1(floor(vec2(a * 9.0 + rnd * 17.0, b * 9.0))) * 0.7 + grain * 0.3;
	float gone = dissolve * 1.08;
	if (dn < gone - 0.001) {
		discard;
	}
	float burn = smoothstep(gone + 0.1, gone, dn) * step(0.001, dissolve);
	em += hot_color * burn * 4.0;
	EMISSION = em * glow_energy;
}
