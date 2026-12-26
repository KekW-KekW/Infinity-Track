shader_type spatial;
// Backrooms Car loose paper: printed office sheets (text rows, a few forms with boxes), yellowed and scuffed. Object space
// (x across, z down the sheet). INSTANCE_CUSTOM.g varies the layout and dirt of each MultiMesh sheet.
render_mode diffuse_burley, cull_disabled;
#include "res://assets/backrooms/shaders/br_noise.gdshaderinc"

uniform vec2 sheet = vec2(0.21, 0.297);

varying vec3 lp;
varying vec4 ic;

void vertex() {
	lp = VERTEX;
	ic = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 u = lp.xz / sheet + 0.5;
	float seed = ic.g * 91.0;
	vec3 col = vec3(0.86, 0.84, 0.76) * (0.9 + 0.1 * br_vn(u * 4.0 + seed));
	float margin = step(0.1, u.x) * step(u.x, 0.9) * step(0.1, u.y) * step(u.y, 0.92);
	float row = floor(u.y * 34.0);
	float line = step(0.35, fract(u.y * 34.0)) * step(fract(u.y * 34.0), 0.7);
	float len = 0.45 + 0.45 * br_h21(vec2(row, seed));
	float words = step(0.22, br_vn(vec2(u.x * 26.0, row * 3.1 + seed)));
	float txt = margin * line * step(u.x, 0.1 + len * 0.8) * words;
	if (ic.g > 0.7) {
		float box = step(0.5, u.y) * (step(abs(fract(u.y * 6.0) - 0.5), 0.47) < 0.5 ? 1.0 : 0.0);
		txt = max(txt * step(u.y, 0.5), box * margin * 0.8);
	}
	col = mix(col, vec3(0.22, 0.22, 0.24), txt * 0.75);
	float dirt = smoothstep(0.55, 0.85, br_fbm(u * 3.0 + seed));
	col = mix(col, col * vec3(0.72, 0.62, 0.42), dirt * 0.7);
	ALBEDO = col;
	ROUGHNESS = 0.9;
}
