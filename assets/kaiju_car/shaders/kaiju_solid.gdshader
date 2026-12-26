shader_type spatial;
// Kaiju Car: painted steel, concrete, glass and lamps of the street furniture, the viaduct, the train, the cars.
// COLOR.rgb = paint, COLOR.a = roughness. UV2.x = light: 0 none, 0..8 steady glow of the paint colour,
// 10 + phase = flashing beacon (police bars, aircraft lights). UV2.y = metallic.
render_mode diffuse_burley, specular_schlick_ggx;

uniform float wetness : hint_range(0.0, 1.0) = 0.6;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.5;
instance uniform float power = 1.0;

varying vec3 wpos;
varying vec3 wnrm;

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

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float n = vnoise(wpos * 1.3) * 0.6 + vnoise(wpos * 5.1) * 0.4;
	float drip = vnoise(vec3(wpos.x * 4.0, wpos.y * 0.5, wpos.z * 4.0));
	float up = clamp(wnrm.y, 0.0, 1.0);
	float glowv = UV2.x;
	float lamp = 0.0;
	if (glowv >= 10.0) {
		lamp = step(0.5, fract(TIME * 2.4 + (glowv - 10.0))) * 7.0;
	} else {
		lamp = glowv;
	}
	float dirt = grime_amount * (0.35 * n + 0.3 * drip * (1.0 - up)) * step(lamp, 0.01);
	ALBEDO = COLOR.rgb * (1.0 - dirt);
	ROUGHNESS = clamp(COLOR.a - wetness * 0.25 * (0.4 + 0.6 * up) + n * 0.12, 0.04, 1.0);
	METALLIC = UV2.y;
	SPECULAR = 0.5;
	EMISSION = COLOR.rgb * lamp * power;
}
