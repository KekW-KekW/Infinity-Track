shader_type spatial;
// Cat Tree Car: cat coat, base pass. Pattern from cat_fur.gdshaderinc, strand streaks along the lie of the fur, soft rim fuzz.
// `flash` is driven by cat_enemy.gd when the cat is hit.
#include "res://assets/cat_car/shaders/cat_fur.gdshaderinc"

uniform float flash = 0.0;
uniform float wet = 0.0;

varying vec3 v_cp;
varying vec4 v_lc;
varying float v_part;

void vertex() {
	v_cp = CUSTOM0.xyz;
	v_part = CUSTOM0.w;
	v_lc = CUSTOM1;
}

void fragment() {
	vec3 col = fur_color(v_cp, v_part, v_lc);
	float streak = cn_noise3(v_cp * vec3(140.0, 140.0, 26.0)) * 0.6 + cn_noise3(v_cp * vec3(320.0, 320.0, 60.0)) * 0.4;
	col *= 0.78 + 0.32 * streak;
	ALBEDO = col;
	ROUGHNESS = 0.82;
	SPECULAR = 0.3;
	RIM = 0.65;
	RIM_TINT = 0.55;
	BACKLIGHT = col * (int(v_part + 0.5) == 2 ? 0.5 : 0.12);
	AO = mix(0.75, 1.0, streak);
	AO_LIGHT_AFFECT = 0.25;
	EMISSION = vec3(1.0, 0.95, 0.85) * flash * 2.0;
}
