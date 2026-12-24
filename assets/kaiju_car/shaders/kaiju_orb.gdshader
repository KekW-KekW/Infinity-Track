shader_type spatial;
// Kaiju Car: the ball of light that builds in IKAZURON's jaws while the hyper beam charges.
// Drawn twice on the same sphere. shell = 0: the ball itself, a white-hot heart inside a skin of blue plasma that
// crawls with bright veins and is wound by lines of force. shell = 1: the corona round it, tongues of light
// streaming in toward the ball. charge 0..1 = how far it has built; squeeze 0..1 = the last moment, pressed white.
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 glow_color : source_color = vec3(0.04, 0.36, 1.0);
uniform vec3 hot_color : source_color = vec3(0.72, 0.92, 1.0);
uniform float shell = 0.0;
uniform float charge = 0.0;
uniform float squeeze = 0.0;
uniform float energy = 1.25;

varying vec3 lp;

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453123);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash3(i + vec3(0.0, 1.0, 0.0)), hash3(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0.0, 0.0, 1.0)), hash3(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash3(i + vec3(0.0, 1.0, 1.0)), hash3(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.1 + 3.7) * 0.3 + vnoise(p * 4.3 + 9.1) * 0.15;
}

vec3 spin(vec3 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(p.x * c - p.z * s, p.y, p.x * s + p.z * c);
}

void vertex() {
	lp = VERTEX;
	if (shell > 0.5) {
		// the corona is ragged: tongues reach out and fall back
		float n = vnoise(VERTEX * 2.6 + vec3(0.0, TIME * 1.3, TIME * 0.7));
		VERTEX += NORMAL * (n - 0.35) * 0.34;
	} else {
		// the ball boils
		float n = vnoise(VERTEX * 3.4 + vec3(TIME * 1.1, 0.0, -TIME * 0.8));
		VERTEX += NORMAL * (n - 0.5) * 0.07;
	}
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rate = 1.0 + 1.6 * charge + 3.0 * squeeze;
	float pulse = 0.9 + 0.1 * sin(TIME * (9.0 + 22.0 * charge));
	vec3 col;
	if (shell < 0.5) {
		// the skin turns, twisting faster at the poles than at the waist
		vec3 p = spin(lp, TIME * 0.9 * rate + lp.y * 2.2);
		float n = fbm(p * 2.6 + vec3(0.0, -TIME * 0.5 * rate, 0.0));
		float veins = pow(1.0 - abs(n * 2.0 - 1.0), 7.0);
		float cells = smoothstep(0.35, 0.75, fbm(spin(lp, -TIME * 0.5 * rate) * 5.5));
		// lines of force wound round it, sliding from pole to pole
		float lat = asin(clamp(lp.y, -1.0, 1.0));
		float lon = atan(p.z, p.x);
		float coil = pow(max(sin(lon * 3.0 + lat * 5.0 - TIME * 3.0 * rate), 0.0), 26.0);
		float heart = pow(facing, 3.2);
		float rim = pow(1.0 - facing, 2.4);
		col = glow_color * (0.28 + 0.5 * cells) * (0.35 + 0.65 * facing);
		col += mix(glow_color * 2.4, hot_color, 0.6) * veins * (0.5 + 0.5 * facing);
		col += hot_color * coil * 0.7;
		col += hot_color * heart * (0.35 + 0.45 * charge + 1.0 * squeeze);
		col += glow_color * rim * 1.5;
		col *= 0.55 + 0.45 * charge;
	} else {
		// tongues streaming inward: noise sliding along the way in, brightest looking through the middle
		vec3 d = normalize(lp);
		float n1 = vnoise(d * 3.2 + vec3(0.0, TIME * 1.7 * rate, 0.0));
		float n2 = vnoise(spin(d, TIME * 0.6) * 7.0 - vec3(TIME * 2.6 * rate));
		float body = pow(facing, 3.0);
		float fringe = pow(facing, 0.9) * (1.0 - facing);
		float wisp = smoothstep(0.35, 0.8, n1) * (0.4 + 0.6 * n2);
		col = glow_color * (body * (0.03 + 0.3 * wisp) + fringe * wisp * 1.5);
		col += hot_color * pow(wisp * n2, 3.0) * body * 0.5;
		col *= smoothstep(0.0, 0.4, facing) * (0.35 + 0.65 * charge + 0.4 * squeeze);
	}
	ALBEDO = col * energy * pulse;
}
