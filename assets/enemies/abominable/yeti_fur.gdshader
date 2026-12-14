shader_type spatial;
render_mode cull_disabled;
// One layer of shell fur; the boss stacks SHELLS of these as next passes (shell = 0 at the skin, 1 at the tips).
uniform float shell = 0.5;
uniform float fur_length = 0.15;
uniform float density = 112.0;
instance uniform float flash = 0.0;
instance uniform float frost = 0.0;
instance uniform float melt = 0.0;
uniform vec3 wind = vec3(-0.25, 0.0, 0.2);
varying vec3 rest;
varying float len;
float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
vec3 hash3(vec3 p) { return vec3(hash(p), hash(p + 19.7), hash(p + 43.1)); }
float noise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() {
	rest = CUSTOM0.xyz;
	float tuft = noise(rest * 14.0);
	len = COLOR.r * (0.55 + 0.75 * tuft);
	vec3 side = vec3(noise(rest * 9.0 + 3.0), noise(rest * 9.0 + 11.0), noise(rest * 9.0 + 23.0)) - 0.5;
	vec3 down = inverse(mat3(MODEL_MATRIX)) * vec3(0.0, -1.0, 0.0);
	down = normalize(down);
	float h = shell;
	vec3 dir = NORMAL * h + (down * 0.75 + side * 0.9 + wind * (0.6 + 0.4 * sin(TIME * 6.0 + rest.y * 9.0 + rest.x * 5.0))) * h * h;
	VERTEX += dir * len * fur_length;
}
void fragment() {
	if (len < 0.03) { discard; }
	vec3 q = rest * density;
	vec3 cell = floor(q);
	vec3 rnd = hash3(cell);
	float d = length(fract(q) - 0.5 - (rnd - 0.5) * 0.45);
	float tall = 0.35 + 0.65 * rnd.x;
	float keep = (1.0 - shell / tall) * 0.66;
	// Far away single hairs become sparkle, so the thinnest tips are dropped there.
	keep -= clamp(length(fwidth(q)) * 0.10, 0.0, 0.12);
	if (d > keep) { discard; }
	if (melt > 0.0 && hash(floor(rest * 60.0)) < melt * 1.15) { discard; }
	float clump = noise(rest * 14.0);
	vec3 root = vec3(0.34, 0.42, 0.54);
	vec3 tip = mix(vec3(0.80, 0.86, 0.93), vec3(0.97, 0.98, 1.0), rnd.y);
	tip = mix(tip, vec3(0.66, 0.77, 0.90), 0.3 * (1.0 - clump));
	vec3 col = mix(root, tip, smoothstep(0.0, 0.6, shell) * (0.62 + 0.38 * clump));
	ALBEDO = mix(col, vec3(1.0), flash);
	NORMAL = normalize(NORMAL);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	BACKLIGHT = vec3(0.12, 0.14, 0.18) * shell;
	// A little light of its own keeps him snow-white in the dim car.
	EMISSION = col * vec3(1.0, 0.98, 0.94) * 0.26 * shell + vec3(0.25, 0.7, 1.0) * frost * shell * shell * 0.16 + vec3(flash * 0.5);
}
