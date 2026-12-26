shader_type spatial;
// Backrooms Car gangway footplates: steel diamond plate (raised lentil lugs in alternating directions), worn bright along the
// walking line, rusty and grimy in the seams and edges. World-projected on x/z (hall metres), so plates line up across pieces.
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/backrooms/shaders/br_noise.gdshaderinc"

uniform sampler2D rust_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform vec3 steel : source_color = vec3(0.46, 0.47, 0.48);
uniform float lug_pitch = 0.034;
uniform float rust_amount : hint_range(0.0, 1.0) = 0.12;
uniform float world_scale = 1.0;

varying vec3 wp;
varying float up;

// Height of the lug pattern at p (metres): two interleaved grids of lentils at +45 and -45 degrees.
float lugs(vec2 p) {
	vec2 g = p / lug_pitch;
	vec2 cell = floor(g);
	vec2 f = fract(g) - 0.5;
	float flip = mod(cell.x + cell.y, 2.0);
	float a = flip > 0.5 ? 0.785 : -0.785;
	vec2 r = vec2(cos(a) * f.x - sin(a) * f.y, sin(a) * f.x + cos(a) * f.y);
	float d = length(r * vec2(0.55, 2.6));
	return 1.0 - smoothstep(0.12, 0.2, d);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = step(0.7, normalize(MODEL_NORMAL_MATRIX * NORMAL).y);
}

void fragment() {
	vec2 p = wp.xz / world_scale;
	float e = 0.004;
	// Fade the lugs out where they get smaller than a couple of pixels (no moire down the gangway).
	float aa = clamp(1.6 - length(fwidth(p)) / lug_pitch * 2.5, 0.0, 1.0);
	float h = lugs(p) * aa;
	float hx = lugs(p + vec2(e, 0.0)) * aa;
	float hz = lugs(p + vec2(0.0, e)) * aa;
	vec3 n = normalize(vec3(-(hx - h) * 0.35, 1.0, -(hz - h) * 0.35));
	if (up > 0.5) {
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}
	float walk = 1.0 - smoothstep(0.25, 0.75, abs(p.x));
	float wear = clamp(walk * (0.6 + 0.4 * br_fbm(p * 3.0)), 0.0, 1.0);
	vec3 col = steel * (0.75 + 0.25 * br_fbm(p * 0.8));
	col = mix(col, col * 1.35, h * wear);
	float gt = texture(grime, p * 0.4).r;
	float n1 = br_fbm(p * 1.6 + 7.1);
	float edge = smoothstep(0.55, 1.2, abs(p.x));
	float rust = smoothstep(0.62 - rust_amount * 0.3, 0.7 - rust_amount * 0.3, n1 + edge * 0.25 + gt * 0.15) * (1.0 - h * wear);
	vec3 rt = texture(rust_a, p * 0.7).rgb;
	col = mix(col, rt * 0.8, rust);
	col *= 1.0 - (1.0 - h) * 0.25 * gt;
	ALBEDO = col;
	METALLIC = mix(0.85, 0.2, rust);
	ROUGHNESS = mix(mix(0.5, 0.3, h * wear), 0.85, rust);
}
