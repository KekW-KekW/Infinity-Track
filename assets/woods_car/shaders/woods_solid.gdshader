shader_type spatial;
// Woods Car trunks, logs, stumps, rocks and timber. CUSTOM0.rgb is the base colour (sRGB); CUSTOM0.a picks the
// surface: 1 bark (long vertical furrows), 0.75 rock (speckle, moss where it faces the sky), 0.5 cut or plain wood.
// MultiMesh instance custom data: g brightness, a = 1.
render_mode cull_back, diffuse_burley;

uniform vec3 moss_col : source_color = vec3(0.17, 0.29, 0.09);
uniform float moss_amount : hint_range(0.0, 1.0) = 0.6;
// Bounce light from the forest floor, as a share of the surface colour: keeps shaded trunks readable instead of black.
uniform float fill : hint_range(0.0, 2.0) = 0.9;

varying vec3 col;
varying vec3 lp;
varying vec3 wn;
varying float kind;
varying float wy;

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
	float inst = step(0.5, INSTANCE_CUSTOM.a);
	col = pow(CUSTOM0.rgb, vec3(2.2)) * mix(1.0, INSTANCE_CUSTOM.g, inst);
	kind = CUSTOM0.a;
	lp = VERTEX;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec3 c = col;
	float n1 = vnoise(lp * 4.0);
	float n2 = vnoise(lp * 19.0);
	float up = clamp(wn.y, 0.0, 1.0);
	if (kind > 0.9) { // bark
		float furrow = vnoise(lp * vec3(26.0, 2.2, 26.0));
		c *= 0.62 + 0.62 * furrow;
		c *= 0.85 + 0.3 * n1;
		// moss and damp climb the foot of the trunk
		float foot = (1.0 - smoothstep(0.0, 2.2, wy)) * smoothstep(0.35, 0.6, n1 + n2 * 0.3);
		c = mix(c, moss_col * (0.7 + 0.5 * n2), foot * moss_amount);
		ROUGHNESS = 0.95;
	} else if (kind > 0.6) { // rock
		c *= 0.72 + 0.4 * n1 + 0.2 * n2;
		float crack = smoothstep(0.47, 0.5, vnoise(lp * 2.3 + 9.0)) * (1.0 - smoothstep(0.5, 0.53, vnoise(lp * 2.3 + 9.0)));
		c *= 1.0 - crack * 0.45;
		float m = smoothstep(0.45, 0.8, up) * smoothstep(0.3, 0.62, n1 + n2 * 0.35);
		c = mix(c, moss_col * (0.75 + 0.5 * n2), m * moss_amount);
		ROUGHNESS = 0.9;
	} else { // plain wood
		float grain = vnoise(lp * vec3(3.0, 30.0, 3.0));
		c *= 0.8 + 0.3 * grain + 0.1 * n2;
		float m = smoothstep(0.6, 0.9, up) * smoothstep(0.45, 0.7, n1);
		c = mix(c, moss_col, m * moss_amount * 0.7);
		ROUGHNESS = 0.85;
	}
	ALBEDO = c;
	SPECULAR = 0.25;
	EMISSION = c * fill;
}
