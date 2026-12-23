shader_type spatial;
// Woods Car robot animals: one material for a whole machine. CUSTOM0 carries each face's paint / metal / glow colour
// (sRGB) and its alpha says which kind of surface the face is (1 painted plate, 0.75 bare frame metal, 0.5 rubber and
// cable, 0.2 glowing). UV.x marks the bevelled edge of a plate, where the paint has worn down to the metal.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 flash_color : source_color = vec3(1.0, 1.0, 1.0);
// Glow lines and eyes: 1 running, 0 powered down.
uniform float power : hint_range(0.0, 1.5) = 1.0;
// Extra glow while an attack winds up.
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform vec3 bare_metal : source_color = vec3(0.56, 0.57, 0.6);
uniform float wear_amount : hint_range(0.0, 1.0) = 0.55;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.45;

varying vec3 lpos;
varying float mclass;
varying vec3 paint_col;
varying float edge;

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
	lpos = VERTEX;
	mclass = CUSTOM0.a;
	paint_col = CUSTOM0.rgb;
	edge = UV.x;
}

void fragment() {
	vec3 base = pow(paint_col, vec3(2.2));
	float n1 = vnoise(lpos * 9.0);
	float n2 = vnoise(lpos * 38.0);
	float streak = vnoise(lpos * vec3(60.0, 7.0, 60.0));
	if (mclass < 0.35) { // glowing line, lens
		ALBEDO = base * 0.3;
		EMISSION = base * (2.4 * power + 3.5 * pulse) * (0.82 + 0.18 * n1);
		ROUGHNESS = 0.25;
		METALLIC = 0.0;
	} else if (mclass < 0.6) { // rubber, cable, pad
		ALBEDO = base * (0.8 + 0.3 * n2);
		ROUGHNESS = 0.82;
		METALLIC = 0.0;
	} else if (mclass < 0.85) { // bare frame metal
		ALBEDO = base * (0.78 + 0.34 * n1) * mix(1.0, 0.72, grime_amount * smoothstep(0.5, 0.95, streak));
		ROUGHNESS = 0.36 + 0.22 * n2;
		METALLIC = 0.88;
	} else { // painted armour
		float chip = smoothstep(0.86, 1.0, n2 * 0.62 + n1 * 0.5);
		float worn = clamp((edge * (0.5 + 0.7 * n2) + chip * 0.75) * wear_amount * 1.7, 0.0, 1.0);
		vec3 paint = base * (0.84 + 0.28 * n1) * mix(1.0, 0.74, grime_amount * smoothstep(0.45, 0.92, streak));
		ALBEDO = mix(paint, bare_metal * (0.68 + 0.42 * n2), worn);
		METALLIC = mix(0.1, 0.9, worn);
		ROUGHNESS = mix(0.46, 0.33, worn);
	}
	EMISSION += flash_color * flash * 1.8;
}
