shader_type spatial;
// Wildgrass creatures: watercolour shading (two soft washes, pooled pigment, a wet highlight) painted from the vertex colours. Lit by one fixed key
// direction (not the scene lights) so a creature reads the same in the night hangar and in any car it is summoned into.
// Vertex alpha below 1 marks a glowing part (flames, droplets, spots). `flash` whites the body out on a hit, `dissolve`
// eats it away in star dust.
render_mode unshaded;

uniform vec3 light_dir = vec3(-0.45, 0.78, 0.5);
uniform vec3 shade_tint : source_color = vec3(0.55, 0.58, 0.82);
uniform vec3 ambient_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float flash = 0.0;
uniform vec3 flash_col : source_color = vec3(1.0, 1.0, 1.0);
uniform float glow = 0.0;
uniform float gloss = 0.3;
uniform float dissolve = 0.0;
uniform vec3 dissolve_col : source_color = vec3(1.0, 0.86, 0.4);
varying vec3 wn;
varying vec3 wp;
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
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	op = VERTEX;
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 l = normalize(light_dir);
	float ndl = dot(n, l);
	float paper = vnoise(op * 7.0) * 0.6 + vnoise(op * 19.0) * 0.4;
	// two washes laid wet: a broad half tone and a deeper core shadow, their edges wandering with the paper
	float lit = smoothstep(-0.3, 0.36, ndl + (paper - 0.5) * 0.34);
	float core = smoothstep(-0.8, -0.22, ndl + (paper - 0.5) * 0.22);
	vec3 base = COLOR.rgb;
	vec3 wash = base * shade_tint;
	vec3 col = mix(mix(wash * vec3(0.76, 0.74, 0.9), wash, core), base, lit);
	// where the light sits full on a form the paper shows through
	float top = smoothstep(0.5, 0.95, ndl);
	col = mix(col, mix(col, vec3(1.0), 0.2), top);
	col *= 0.9 + 0.16 * paper;
	col += (vnoise(op * 3.1 + 7.0) - 0.5) * vec3(0.05, 0.0, -0.05); // warm and cool drift through the wash
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	float ndv = max(dot(n, v), 0.0);
	// pigment pools toward the ink line
	col *= mix(0.84, 1.0, smoothstep(0.0, 0.5, ndv));
	// a soft wet highlight
	float spec = smoothstep(0.94, 0.985, dot(n, normalize(l + v)));
	col = mix(col, vec3(1.0), spec * gloss * lit);
	float rim = pow(1.0 - ndv, 3.0);
	col += vec3(0.5, 0.68, 1.0) * rim * 0.14 * (1.0 - lit * 0.5);
	float em = clamp(1.0 - COLOR.a, 0.0, 1.0);
	col = mix(col, base * (1.05 + glow * 0.6) + base * rim * 0.5, em);
	col *= ambient_tint;
	col = mix(col, flash_col, flash);
	if (dissolve > 0.0) {
		float d = vnoise(op * 6.0 + 2.0);
		if (d < dissolve) {
			discard;
		}
		col += dissolve_col * smoothstep(dissolve + 0.14, dissolve, d) * 3.0;
	}
	ALBEDO = col;
}
