shader_type spatial;
// Kaiju Car: the kaiju's hide. Charcoal armoured scales with deep crevices, ribbed belly plates, horn (claws, teeth),
// a glowing mouth and gill slits, and cracks that light up along the back while it charges the hyper beam.
// Vertex data (kaiju_model.gd): CUSTOM0.xyz = rest position in metres (the pattern is glued to the skin while it
// bends), CUSTOM0.w = 1 on the eyes. COLOR.r = mouth interior, COLOR.g = kind (0 hide, 0.5 belly, 1 horn),
// COLOR.b = how close to the spine, COLOR.a = place along the body (0 tail tip .. 1 head).
// UV = (metres along the limb, turn 0..1). UV2.x = horn tint (0 dark claw .. 1 ivory tooth), UV2.y = gill mask.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float scale_size = 0.62;
uniform vec3 hide_dark : source_color = vec3(0.03, 0.032, 0.037);
uniform vec3 hide_light : source_color = vec3(0.19, 0.195, 0.205);
uniform vec3 belly_tint : source_color = vec3(0.17, 0.162, 0.15);
uniform vec3 glow_color : source_color = vec3(0.06, 0.42, 1.0);
uniform vec3 hot_color : source_color = vec3(0.62, 0.9, 1.0);
uniform float bump_height = 0.075;
uniform float wetness : hint_range(0.0, 1.0) = 0.5;
// Hyper beam: how hard the cracks glow, and how far up the body they are lit (tail 0 .. head 1).
uniform float charge : hint_range(0.0, 1.0) = 0.0;
uniform float charge_front = 0.0;
uniform float mouth_glow = 0.45;
uniform float gill_glow = 0.7;
uniform float eye_glow = 0.9;
uniform float flash = 0.0;
// Death: 0 = solid, 1 = burnt away to ash.
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float glow_energy = 3.0;
// The city lights it from below and the storm from above, so it never sinks into a black cut-out at night.
uniform vec3 fill_sky : source_color = vec3(0.3, 0.38, 0.55);
uniform vec3 fill_street : source_color = vec3(0.75, 0.42, 0.25);
uniform float fill_light = 0.55;

varying vec3 rest;
varying float eye;
varying float up_w;

vec3 hash3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453123);
}

// x = distance to the nearest cell point, y = to the second nearest, z = the nearest cell's own random number
vec3 voronoi(vec3 x) {
	vec3 p = floor(x);
	vec3 f = fract(x);
	float f1 = 8.0;
	float f2 = 8.0;
	float id = 0.0;
	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = vec3(float(i), float(j), float(k));
				vec3 o = hash3(p + g);
				vec3 r = g + o - f;
				float d = dot(r, r);
				if (d < f1) {
					f2 = f1;
					f1 = d;
					id = o.x;
				} else if (d < f2) {
					f2 = d;
				}
			}
		}
	}
	return vec3(sqrt(f1), sqrt(f2), id);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash3(i).x;
	float b = hash3(i + vec3(1.0, 0.0, 0.0)).x;
	float c = hash3(i + vec3(0.0, 1.0, 0.0)).x;
	float d = hash3(i + vec3(1.0, 1.0, 0.0)).x;
	float e = hash3(i + vec3(0.0, 0.0, 1.0)).x;
	float g = hash3(i + vec3(1.0, 0.0, 1.0)).x;
	float h = hash3(i + vec3(0.0, 1.0, 1.0)).x;
	float k = hash3(i + vec3(1.0, 1.0, 1.0)).x;
	return mix(mix(mix(a, b, f.x), mix(c, d, f.x), f.y), mix(mix(e, g, f.x), mix(h, k, f.x), f.y), f.z);
}

void vertex() {
	rest = CUSTOM0.xyz;
	eye = CUSTOM0.w;
	up_w = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

void fragment() {
	float kind = COLOR.g;
	float belly = clamp(kind * 2.0, 0.0, 1.0) * (1.0 - clamp((kind - 0.5) * 2.0, 0.0, 1.0));
	float horn = clamp((kind - 0.5) * 2.0, 0.0, 1.0);
	float mouth = COLOR.r;

	// ---- scales: keeled armour scales riding on big craggy lumps, furrowed like bark
	// the head wears finer scales (the head mesh has place 0.97, the body stops at 0.93)
	float ss = scale_size * mix(1.0, 0.5, step(0.95, COLOR.a));
	vec3 v1 = voronoi(rest / ss);
	float edge = v1.y - v1.x;
	float cid = v1.z;
	vec3 v2 = voronoi(rest / (ss * 3.3) + vec3(11.3, 4.1, 7.7));
	float edge2 = v2.y - v2.x;
	float keel = 1.0 - smoothstep(0.0, 0.72, v1.x);
	float scale_h = smoothstep(0.02, 0.24, edge) * (0.42 + 0.3 * cid) + keel * 0.4;
	float lump = smoothstep(0.0, 0.34, edge2) * (0.55 + 0.45 * v2.z);
	float grain = vnoise(rest * 9.0) * 0.6 + vnoise(rest * 23.0) * 0.4;
	float furrow = 1.0 - abs(2.0 * vnoise(rest * 0.9 / ss + vec3(4.0)) - 1.0);
	float h_hide = scale_h * 0.42 + lump * 0.46 + furrow * 0.09 + grain * 0.07;
	// belly: broad plates in courses across the body, split like brickwork
	float bx = UV.x / (scale_size * 1.9);
	float bt = fract(bx);
	float band = smoothstep(0.0, 0.14, bt) * smoothstep(1.0, 0.84, bt);
	float ct = fract(UV.y * 17.0 + 0.5 * mod(floor(bx), 2.0));
	float brick = band * smoothstep(0.0, 0.07, ct) * smoothstep(1.0, 0.93, ct);
	float h_belly = brick * (0.7 + 0.3 * smoothstep(0.0, 0.3, edge)) + grain * 0.05;
	float h = mix(h_hide, h_belly, belly);
	h = mix(h, 0.5 + grain * 0.04, max(horn, step(0.02, mouth)));
	// gill slits: a few thin cuts across the side of the neck, tapering at both ends
	float gmask = smoothstep(0.25, 0.8, UV2.y) * (1.0 - horn);
	float gt = abs(fract(UV.x / (scale_size * 1.12)) - 0.5);
	float groove = (1.0 - smoothstep(0.08, 0.2, gt)) * smoothstep(0.0, 0.3, gmask);
	float slit = (1.0 - smoothstep(0.02 + 0.05 * gmask, 0.04 + 0.08 * gmask, gt)) * gmask;
	h -= groove * 0.9;

	// ---- bump from the height field (fades where a scale is smaller than a pixel)
	vec3 fw = fwidth(rest / ss);
	float fade = 1.0 - smoothstep(0.3, 0.95, max(fw.x, max(fw.y, fw.z)));
	float hh = h * bump_height * fade;
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	float dhx = dFdx(hh);
	float dhy = dFdy(hh);
	vec3 nn = normalize(NORMAL);
	vec3 r1 = cross(dpy, nn);
	vec3 r2 = cross(nn, dpx);
	float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	NORMAL = normalize(abs(det) * nn - grad);

	// ---- colour
	float crevice = smoothstep(0.0, 0.16, edge);
	vec3 hide = mix(hide_dark, hide_light, clamp(scale_h * 0.8 + cid * 0.2, 0.0, 1.0));
	hide *= mix(0.28, 1.0, crevice) * mix(0.4, 1.0, smoothstep(0.0, 0.14, edge2)) * (0.8 + 0.3 * furrow) * (0.86 + 0.28 * grain);
	vec3 bel = belly_tint * (0.3 + 0.75 * brick) * (0.8 + 0.3 * grain) * mix(0.6, 1.0, crevice * 0.5 + 0.5);
	vec3 alb = mix(hide, bel, belly);
	// horn: dark at the root, paler and streaked toward the point (UV2.y runs root 0 .. tip 1 on spikes)
	float streak = 0.75 + 0.25 * vnoise(vec3(UV.y * 60.0, UV.x * 4.0, rest.x));
	vec3 claw = mix(vec3(0.02, 0.02, 0.022), vec3(0.085, 0.08, 0.075), UV2.y * UV2.y) * streak;
	vec3 tooth = mix(vec3(0.2, 0.15, 0.09), vec3(0.6, 0.56, 0.46), smoothstep(0.0, 0.6, UV2.y)) * streak;
	alb = mix(alb, mix(claw, tooth, UV2.x), horn);
	float mouth_m = smoothstep(0.0, 0.12, mouth);
	alb = mix(alb, vec3(0.05, 0.012, 0.02) * (0.6 + 0.6 * grain), mouth_m);
	alb *= 1.0 - 0.75 * groove;
	ALBEDO = alb;
	float rough = mix(0.86, 0.5, scale_h) - wetness * 0.26;
	rough = mix(rough, 0.6 - wetness * 0.2, belly);
	rough = mix(rough, 0.42, horn);
	rough = mix(rough, 0.62, mouth_m);
	ROUGHNESS = clamp(rough, 0.08, 1.0);
	SPECULAR = 0.5;
	METALLIC = 0.0;

	// ---- light from inside
	float flick = 0.86 + 0.14 * sin(TIME * 9.0 + rest.y * 1.7) * sin(TIME * 5.3 + rest.z);
	vec3 em = vec3(0.0);
	// the throat burns from within: blue at rest, hotter the deeper you look and the closer the beam is. The level is
	// eased off past 1 so the open jaws keep their colour and their teeth instead of bleaching to a white disc.
	float deep = pow(mouth, 2.2);
	float heat = clamp(mouth_glow * 0.45 - 0.2 + deep * 0.35, 0.0, 1.0);
	float level = min(mouth_glow, 1.0 + 0.6 * max(mouth_glow - 1.0, 0.0));
	em += mix(glow_color * 1.15, hot_color, heat) * deep * level * 1.25 * (0.8 + 0.4 * grain);
	// gill slits: bright lines across the side of the neck
	em += mix(glow_color, hot_color, 0.3 + 0.5 * slit) * slit * gill_glow * flick * 2.4;
	// charging: the crevices of the back light up from the tail to the head
	float lit = smoothstep(charge_front + 0.015, charge_front - 0.05, COLOR.a);
	float crack = (1.0 - smoothstep(0.0, 0.11, edge)) * (1.0 - horn) * (1.0 - belly * 0.7);
	em += mix(glow_color, hot_color, charge * 0.22) * crack * COLOR.b * lit * charge * flick * 1.7;
	em += mix(glow_color, hot_color, 0.6) * eye * eye_glow;
	em += vec3(0.5, 0.75, 1.0) * flash * 0.5;

	// ---- death: burns away cell by cell with a hot rim
	float dn = v2.z * 0.62 + cid * 0.3 + grain * 0.08;
	float gone = dissolve * 1.08;
	if (dn < gone - 0.001) {
		discard;
	}
	float rim = smoothstep(gone + 0.09, gone, dn) * step(0.001, dissolve);
	em += mix(glow_color, hot_color, rim) * rim * 5.0;
	ALBEDO = mix(ALBEDO, vec3(0.0), rim);
	float rimf = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	vec3 fill = mix(fill_street, fill_sky, smoothstep(-0.5, 0.5, up_w)) * (0.35 + 1.4 * rimf);
	EMISSION = em * glow_energy + ALBEDO * fill * fill_light * (1.0 - step(0.02, mouth));
}
