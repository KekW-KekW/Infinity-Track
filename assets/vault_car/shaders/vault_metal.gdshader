shader_type spatial;
// Vault Car riveted plate metal (steel and brass). Painted-over plate panels with bevelled seams, a row of dome rivets
// along every panel edge, scuffs and grime. Projection: triplanar in world space (static hull), triplanar in object space
// (moving parts: vault door, locker doors) or the mesh UVs in metres (the curved ceiling shell, which has real UVs).
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D tex_a : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tex_n : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.55, 0.57, 0.6);
// How much of tex_a's own colour shows through the paint (0 = flat tint, 1 = the raw texture).
uniform float tex_mix : hint_range(0.0, 1.0) = 0.25;
uniform float tex_scale = 0.35;
uniform float metal : hint_range(0.0, 1.0) = 0.65;
uniform float rough : hint_range(0.0, 1.0) = 0.48;
// Panel size in metres (x = along the first projected axis, y = the second). 0 = no panels.
uniform vec2 panel = vec2(1.25, 1.25);
uniform vec2 panel_offset = vec2(0.0, 0.0);
uniform float seam_width = 0.01;
uniform float rivets : hint_range(0.0, 1.0) = 1.0;
uniform float rivet_spacing = 0.16;
uniform float rivet_radius = 0.02;
uniform float rivet_inset = 0.055;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.5;
uniform float normal_strength = 0.22;
uniform vec3 emission_tint : source_color = vec3(0.0);
// 0 = world triplanar, 1 = object-space triplanar, 2 = mesh UV (metres).
uniform int projection = 0;

varying vec3 pp;
varying vec3 pn;

void vertex() {
	if (projection == 1) {
		pp = VERTEX;
		pn = NORMAL;
	} else {
		pp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		pn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	}
}

void fragment() {
	vec2 uv;
	vec3 n;
	vec3 t;
	vec3 b;
	if (projection == 2) {
		uv = UV;
		n = NORMAL;
		t = TANGENT;
		b = BINORMAL;
	} else {
		n = normalize(pn);
		vec3 a = abs(n);
		if (a.y > a.x && a.y > a.z) { uv = pp.xz; t = vec3(1.0, 0.0, 0.0); b = vec3(0.0, 0.0, 1.0); }
		else if (a.x > a.z) { uv = pp.zy; t = vec3(0.0, 0.0, 1.0); b = vec3(0.0, 1.0, 0.0); }
		else { uv = pp.xy; t = vec3(1.0, 0.0, 0.0); b = vec3(0.0, 1.0, 0.0); }
	}
	vec3 tx = texture(tex_a, uv * tex_scale).rgb;
	vec2 nm = texture(tex_n, uv * tex_scale).xy * 2.0 - 1.0;
	float g1 = texture(grime, uv * 0.09).r;
	float g2 = texture(grime, uv * 0.41 + vec2(0.31, 0.17)).g;
	vec3 col = tint * mix(vec3(1.0), tx * 2.1, tex_mix);

	vec2 grad = vec2(0.0); // height gradient along (t, b)
	float seam = 0.0;
	float rv = 0.0;
	float edge = 0.0;
	if (panel.x > 0.0 && panel.y > 0.0) {
		vec2 q = (uv + panel_offset) / panel;
		vec2 f = fract(q);
		vec2 lp = f * panel;
		vec2 de = min(lp, panel - lp); // metres to the nearest seam on each axis
		float d = min(de.x, de.y);
		float aa = fwidth(d) + 0.0004;
		seam = 1.0 - smoothstep(seam_width - aa, seam_width + aa, d);
		edge = 1.0 - smoothstep(0.0, 0.12, d);
		vec2 sg = vec2(lp.x < panel.x * 0.5 ? 1.0 : -1.0, lp.y < panel.y * 0.5 ? 1.0 : -1.0);
		grad += sg * (1.0 - smoothstep(0.0, 0.035, de)) * 0.7;
		if (rivets > 0.5) {
			float ins = rivet_inset;
			float ry = lp.y < panel.y * 0.5 ? ins : panel.y - ins;
			float rx = lp.x < panel.x * 0.5 ? ins : panel.x - ins;
			float kx = clamp(round((lp.x - ins) / rivet_spacing) * rivet_spacing + ins, ins, panel.x - ins);
			float ky = clamp(round((lp.y - ins) / rivet_spacing) * rivet_spacing + ins, ins, panel.y - ins);
			vec2 d1 = lp - vec2(kx, ry);
			vec2 d2 = lp - vec2(rx, ky);
			vec2 dd = dot(d1, d1) < dot(d2, d2) ? d1 : d2;
			float r = length(dd);
			float raa = fwidth(r) + 0.0004;
			rv = 1.0 - smoothstep(rivet_radius - raa, rivet_radius + raa, r);
			grad -= (dd / max(rivet_radius, 0.001)) * rv * 1.3;
			// faint dark ring of grime round each rivet head
			col *= 1.0 - 0.35 * (smoothstep(rivet_radius, rivet_radius * 1.25, r) * (1.0 - smoothstep(rivet_radius * 1.25, rivet_radius * 1.9, r)));
		}
	}
	col *= 1.0 - seam * 0.7;
	col = mix(col, col * 1.25 + vec3(0.02), rv);
	float dirt = mix(1.0, 0.55 + 0.6 * g1, grime_amount);
	col *= dirt;
	col *= 1.0 - edge * 0.18 * grime_amount;
	// bright scratches where paint wore through
	float scr = smoothstep(0.78, 0.86, g2) * 0.35;
	col = mix(col, vec3(0.55, 0.56, 0.58) * (0.8 + 0.3 * tx.r), scr * (1.0 - rv));

	vec3 nn = normalize(n - t * (grad.x + nm.x * normal_strength) - b * (grad.y + nm.y * normal_strength));
	if (projection == 2) {
		NORMAL = nn;
	} else if (projection == 1) {
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(MODEL_NORMAL_MATRIX * nn), 0.0)).xyz);
	} else {
		NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	}
	ALBEDO = col;
	METALLIC = clamp(metal + scr * 0.3, 0.0, 1.0);
	ROUGHNESS = clamp(rough + (1.0 - g1) * 0.14 - rv * 0.15 + seam * 0.2, 0.08, 1.0);
	EMISSION = emission_tint;
}
