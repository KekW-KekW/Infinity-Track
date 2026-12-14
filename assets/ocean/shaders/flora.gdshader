shader_type spatial;
// Soft sea plants: kelp, seagrass, sea fans, anemones. Vertex alpha = how far from the root (bends more, glows more at the tips).
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx, world_vertex_coords;
#include "ocean_common.gdshaderinc"
uniform float current = 1.0;
uniform float sway = 0.5;
uniform float ripple = 0.06;
uniform float glow = 0.0;
uniform vec3 glow_tint : source_color = vec3(0.2, 1.0, 0.8);
uniform vec3 back : source_color = vec3(0.2, 0.3, 0.1);
uniform float vein = 0.0;
varying vec3 wp;
varying vec3 wn;
varying float tip;
void vertex() {
	vec3 w = VERTEX;
	vec3 root = MODEL_MATRIX[3].xyz;
	float a = COLOR.a;
	tip = a;
	float ph = root.x * 0.37 + root.z * 0.29;
	float surge = sin(TIME * 0.62 + ph) + 0.45 * sin(TIME * 1.13 + ph * 2.1);
	float b = a * a * sway * current;
	// The current runs down the car towards the exit; the surge rocks everything back and forth across it.
	vec3 off = vec3(0.38 * surge + 0.2 * sin(TIME * 0.41 + w.y * 0.5 + ph), 0.0, -0.75 + 0.5 * surge) * b;
	off.y = -0.22 * length(off.xz) * a;
	off += vec3(sin(w.y * 2.3 - TIME * 2.1 + ph * 3.0), 0.0, cos(w.y * 1.9 - TIME * 1.8 + w.x)) * ripple * a * current;
	w += off;
	wp = w;
	wn = NORMAL;
	VERTEX = w;
}
void fragment() {
	// leaves right in front of the camera dissolve, so swimming through a grove never blocks the view
	float cam = length(wp - CAMERA_POSITION_WORLD);
	if (cam < 1.7 && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) > smoothstep(0.5, 1.7, cam)) { discard; }
	vec3 n = normalize(wn) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 col = COLOR.rgb;
	float g = texture(grime, wp.xy * 0.35 + wp.zz * 0.2).r;
	col *= 0.62 + 0.75 * g;
	if (vein > 0.0) {
		float mid = abs(UV.x - 0.5) * 2.0;
		float rib = abs(fract(UV.y * 9.0 - mid * 0.9) - 0.5) * 2.0;
		col *= 1.0 - vein * 0.45 * smoothstep(0.35, 0.0, rib);
		col = mix(col, col * 1.7, vein * smoothstep(0.16, 0.0, mid));
		col *= 1.0 + vein * 0.35 * smoothstep(0.75, 1.0, mid);
	}
	ALBEDO = col;
	ROUGHNESS = 0.55;
	SPECULAR = 0.35;
	BACKLIGHT = back;
	float beat = 0.7 + 0.3 * sin(TIME * 1.4 + wp.x * 0.9 + wp.z * 0.7);
	EMISSION = caustics(wp, n) * (0.05 + col * 1.5) + glow_tint * glow * tip * tip * beat + col * 0.10;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
