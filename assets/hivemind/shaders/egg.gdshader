shader_type spatial;
// Egg sacs, brain sacs and eyes: a lit shell with something curled up inside. UV.x = phase, UV.y = 0 at the crown.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D ink : repeat_enable, filter_linear_mipmap;
uniform vec3 core : source_color = vec3(0.35, 0.95, 1.0);
uniform vec3 shell : source_color = vec3(0.85, 0.3, 0.8);
uniform vec3 dark : source_color = vec3(0.16, 0.03, 0.16);
uniform float energy = 0.9;
uniform float spread = 1.0; // how far the core colour reaches over the shell
uniform float embryo = 0.7;
uniform float speed = 1.5;
uniform float swell = 0.02;
instance uniform float flash = 0.0;
instance uniform float dead = 0.0;
instance uniform vec4 alert : source_color = vec4(0.0);
varying vec3 lp;
varying float beat;
varying float ph;

void vertex() {
	ph = UV.x;
	beat = 0.5 + 0.5 * sin(TIME * speed + ph * 6.28 + (MODEL_MATRIX * vec4(VERTEX, 1.0)).z * 0.4);
	VERTEX += NORMAL * beat * swell * (1.0 - dead);
	lp = VERTEX;
}

// Dissolves right in front of the lens, so nothing organic can block the view when the camera swings through it.
void near_fade(float dist, vec2 px) {
	if (dist < 1.9) {
		float d = fract(52.9829189 * fract(dot(floor(px), vec2(0.06711056, 0.00583715))));
		if ((dist - 0.75) / 1.15 < d) discard;
	}
}
void fragment() {
	near_fade(-VERTEX.z, FRAGCOORD.xy);
	vec3 V = normalize(VIEW);
	vec3 N = normalize(NORMAL);
	float f = clamp(dot(N, V), 0.0, 1.0);
	vec2 s = N.xy; // position on the disc as seen by the camera: cheap look inside
	vec4 k1 = texture(ink, lp.xy * 0.9 + lp.z * 0.5 + ph * 3.0);
	vec4 k2 = texture(ink, s * 0.16 + ph * 7.0 + lp.yz * 0.15);
	float swirl = clamp(k2.b * 1.1 + k1.r * 0.45 - 0.35, 0.0, 1.0);
	float mixc = smoothstep(0.3, 0.8, (0.35 + 0.5 * f) * spread * (0.45 + swirl) + 0.18 * N.y);
	vec3 c = mix(shell, core, mixc);
	c = mix(c, shell * 0.55, smoothstep(0.45, 0.85, k2.g + k1.b * 0.5) * 0.35);
	vec2 bl = s - vec2(sin(ph * 40.0), cos(ph * 23.0)) * 0.16 - vec2(0.03 * sin(TIME * 0.7 + ph * 9.0), 0.02 * cos(TIME * 0.9 + ph * 5.0));
	float a = atan(bl.y, bl.x) + ph * 6.0;
	float body = 1.0 - smoothstep(0.16, 0.36, length(bl) * (1.0 + 0.35 * sin(a * 2.0) + 0.15 * sin(a * 5.0)));
	c = mix(c, mix(dark, shell, 0.35), body * embryo * 0.6);
	float veins = k1.g * smoothstep(0.1, 0.6, 1.0 - f * 0.6);
	c = mix(c, dark, veins * 0.5);
	float edge = smoothstep(0.62, 0.12, f);
	c = mix(c, dark, edge * 0.8);
	c *= 0.62 + 0.5 * smoothstep(-0.7, 0.8, N.y + N.x * 0.25); // lit from above, like the drawing
	float spark = smoothstep(0.93, 0.965, dot(N, normalize(vec3(-0.35, 0.55, 0.75))));
	spark += 0.5 * smoothstep(0.985, 0.995, dot(N, normalize(vec3(0.1, 0.62, 0.78))));
	ALBEDO = mix(c * 0.7, vec3(0.06, 0.04, 0.05), dead);
	vec3 e = (c * (0.6 + 0.4 * beat) + vec3(0.8, 0.95, 1.0) * spark * 0.5) * energy;
	e = mix(e, alert.rgb * energy * (0.5 + f), alert.a * 0.8);
	EMISSION = e * (1.0 - dead) + vec3(1.0) * flash * 1.5;
	ROUGHNESS = mix(0.12, 0.7, dead);
	SPECULAR = 0.7;
	RIM = 0.25 * (1.0 - dead);
	RIM_TINT = 0.6;
}
