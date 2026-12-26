shader_type spatial;
// Lagoon water: scrolling wave normals at four scales, true refraction of the sea bed, colour absorbed by real water depth,
// lace foam that washes up the beaches and clings to hulls, piles and rocks. Sky and sun reflections come from the PBR lighting.
render_mode cull_back, depth_draw_always, shadows_disabled;

uniform sampler2D wave_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wave_d_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D foam_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
// Plain linear filter: a mipmapped screen copy made the GPU rebuild the whole screen's mip chain every frame, for samples that never use it.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform vec3 shallow_col : source_color = vec3(0.10, 0.62, 0.58);
uniform vec3 mid_col : source_color = vec3(0.02, 0.36, 0.45);
uniform vec3 deep_col : source_color = vec3(0.008, 0.095, 0.20);
/** Absorption per metre of water (red dies first). */
uniform vec3 absorb = vec3(1.9, 0.55, 0.42);
uniform float wave_strength = 1.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 scene_world(vec2 uv, mat4 inv_p, mat4 inv_v) {
	float d = texture(depth_tex, uv).x;
	vec4 v = inv_p * vec4(uv * 2.0 - 1.0, d, 1.0);
	return (inv_v * vec4(v.xyz / v.w, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float dist = length(VERTEX);
	float t = TIME;
	vec2 big = texture(wave_n, p / 61.0 + t * vec2(0.006, 0.004)).xy + texture(wave_n, p.yx / 37.0 - t * vec2(0.008, 0.005)).xy - 1.0;
	vec2 med = texture(wave_n, p / 13.0 + t * vec2(-0.018, 0.022)).xy + texture(wave_d_n, p.yx / 8.3 + t * vec2(0.026, -0.015)).xy - 1.0;
	vec2 fine = texture(wave_d_n, p / 2.9 + t * vec2(0.055, 0.04)).xy + texture(wave_d_n, p.yx / 1.9 - t * vec2(0.045, 0.06)).xy - 1.0;
	float near = 1.0 - smoothstep(20.0, 160.0, dist);
	float mid = 1.0 - smoothstep(120.0, 700.0, dist);
	vec2 slope = (big * 0.16 * mix(0.35, 1.0, mid) + med * 0.14 * mid + fine * 0.07 * near) * wave_strength;

	// What lies under this pixel.
	vec3 bed = scene_world(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float vd0 = max(wpos.y - bed.y, 0.0);
	vec2 ruv = SCREEN_UV + slope * 0.16 * clamp(vd0 * 1.2, 0.0, 1.0) / (1.0 + dist * 0.06);
	vec3 bed_r = scene_world(ruv, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	if (bed_r.y > wpos.y - 0.005) { ruv = SCREEN_UV; bed_r = bed; }
	float vd = max(wpos.y - bed_r.y, 0.0);
	float path = min(length(bed_r - wpos), vd * 2.6) ;
	// The lagoon is wade-deep, so its optical depth is exaggerated to read as a real channel.
	float opt = path * 1.15 + vd * vd * 1.4;
	vec3 trans = exp(-absorb * opt);
	vec3 scat = mix(shallow_col, mid_col, smoothstep(0.05, 1.1, vd));
	scat = mix(scat, deep_col, smoothstep(0.8, 5.0, vd));
	vec3 under = texture(screen_tex, ruv).rgb;
	float fres = pow(1.0 - clamp(dot(VIEW, normalize((VIEW_MATRIX * vec4(-slope.x, 1.0, -slope.y, 0.0)).xyz)), 0.0, 1.0), 5.0);
	// Sun glowing through the thin crests.
	float crest = smoothstep(0.02, 0.22, dot(slope, vec2(0.8, -0.35)));
	scat += vec3(0.02, 0.13, 0.11) * crest * mid;

	// Foam: swash edge, advancing wash lines, lace texture.
	float n1 = texture(foam_tex, p / 17.0 + t * 0.006).b;
	float lace = texture(foam_tex, p / 4.2 + slope * 0.35 + t * vec2(0.012, -0.009)).r;
	float lace2 = texture(foam_tex, p.yx / 2.3 - slope * 0.3 - t * vec2(0.010, 0.013)).r;
	float l = max(lace, lace2 * 0.85);
	float swash = 0.045 + 0.035 * sin(t * 0.55 + n1 * 9.0 + p.x * 0.05);
	float edge = 1.0 - smoothstep(swash * 0.35, swash + 0.06, vd0);
	float ph = vd0 * 5.0 + t * 0.16 + n1 * 1.7;
	float wash = smoothstep(0.62, 0.97, fract(ph)) * (1.0 - smoothstep(0.1, 0.55, vd0));
	float foam = clamp(edge * (0.55 + 0.6 * l) + wash * l * 1.3, 0.0, 1.0);
	foam = max(foam, smoothstep(0.62, 0.95, l) * smoothstep(0.55, 0.8, n1) * 0.35 * near * smoothstep(0.1, 0.6, vd0));
	foam *= smoothstep(0.0, 0.012, vd0 + 0.004);

	vec3 body = under * trans + scat * (1.0 - trans);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-slope.x, 1.0, -slope.y)), 0.0)).xyz);
	ALBEDO = vec3(0.93, 0.97, 0.98) * foam * 0.85;
	EMISSION = body * (1.0 - foam * 0.92) * (1.0 - fres * 0.85);
	ROUGHNESS = mix(mix(0.11, 0.30, smoothstep(4.0, 200.0, dist)), 0.75, foam);
	SPECULAR = mix(0.55, 0.2, foam);
	METALLIC = 0.0;
	// Melts into the dry sand at the very edge.
	ALPHA = clamp(smoothstep(0.0, 0.03, vd0) + foam, 0.0, 1.0);
}
