shader_type spatial;
// Frosted heraldic banner of the Lord of Snow's hall: heavy navy wool with a worn silver border and the frost-sun crest
// (ring, eight rays, star), stiff with ice at the hem, torn at the bottom, swaying a little in the draught. UV: x across, y down.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform vec3 cloth : source_color = vec3(0.10, 0.16, 0.27);
uniform vec3 trim : source_color = vec3(0.72, 0.80, 0.88);
uniform float sway = 1.0;
uniform float seed = 0.0;
uniform bool crest_on = true; // false for the Lord of Snow's cape: plain wool with a trim at the edges only
varying float down;

float hash1(float x) { return fract(sin(x * 91.7 + seed * 13.1) * 43758.5453); }

void vertex() {
	down = UV.y;
	float w = UV.y * UV.y;
	VERTEX.z += sin(TIME * 1.3 + seed * 4.0 + UV.y * 2.2) * 0.08 * w * sway + sin(TIME * 2.9 + UV.x * 3.0 + seed) * 0.025 * w * sway;
	VERTEX.x += sin(TIME * 0.9 + seed * 2.0) * 0.04 * w * sway;
}

float seg(vec2 p, vec2 a, vec2 b, float w) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return 1.0 - smoothstep(w, w + 0.012, length(pa - ba * h));
}

void fragment() {
	vec2 uv = UV;
	// torn hem: a jagged edge and a V cut in the middle
	float jag = 0.9 + 0.05 * hash1(floor(uv.x * 14.0)) + 0.04 * sin(uv.x * 37.0 + seed);
	float vcut = 0.86 + abs(uv.x - 0.5) * 0.3;
	if (uv.y > min(jag, vcut)) { discard; }
	float g = texture(grime, uv * vec2(1.3, 2.6) + seed).r;
	float weave = 0.5 + 0.5 * sin(uv.x * 420.0) * sin(uv.y * 380.0);
	vec3 col = cloth * (0.78 + 0.3 * g + 0.06 * weave);
	// silver border
	float bx = min(uv.x, 1.0 - uv.x);
	float border = 1.0 - smoothstep(0.065, 0.075, bx);
	border = max(border, (1.0 - smoothstep(0.05, 0.06, uv.y)) );
	float inner = smoothstep(0.095, 0.1, bx) * (1.0 - smoothstep(0.11, 0.12, bx));
	if (!crest_on) {
		border = 1.0 - smoothstep(0.025, 0.035, bx);
		inner = 0.0;
	}
	col = mix(col, trim * (0.7 + 0.4 * g), max(border, inner * 0.8));
	// crest: frost sun
	vec2 p = (uv - vec2(0.5, 0.36)) * vec2(1.0, 1.55);
	float r = length(p);
	float crest = 1.0 - smoothstep(0.012, 0.022, abs(r - 0.2));
	crest = max(crest, 1.0 - smoothstep(0.008, 0.016, abs(r - 0.135)));
	for (int k = 0; k < 8; k++) {
		float a = float(k) * 0.7853982;
		vec2 d = vec2(sin(a), cos(a));
		float l = (k % 2 == 0) ? 0.34 : 0.27;
		crest = max(crest, seg(p, d * 0.21, d * l, 0.012));
	}
	for (int k = 0; k < 4; k++) {
		float a = float(k) * 1.5707963 + 0.785398;
		vec2 d = vec2(sin(a), cos(a));
		crest = max(crest, seg(p, vec2(0.0), d * 0.11, 0.016));
	}
	crest = max(crest, 1.0 - smoothstep(0.03, 0.04, r));
	crest *= crest_on ? 1.0 : 0.0;
	col = mix(col, trim * 1.05, crest);
	// ice stiffening the hem, frost creeping up
	float ice = smoothstep(0.55, 0.95, uv.y + (g - 0.5) * 0.3);
	col = mix(col, vec3(0.78, 0.88, 0.95), ice * 0.7);
	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.25, ice);
	SPECULAR = mix(0.2, 0.7, ice);
	EMISSION = vec3(0.2, 0.75, 1.0) * crest * 0.35 + col * 0.04;
	BACKLIGHT = cloth * 0.4;
}
