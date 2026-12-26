shader_type canvas_item;
// Cracks across the view, as if Space Nomad is standing behind a pane of glass. Each attack adds an impact (radial spokes +
// broken rings); `stress` grows a web of long cracks across the whole screen during the rumble.
uniform vec4 impacts[16]; // xy = centre (0..1 screen), z = radius (screen heights), w = seed
uniform int impact_count = 0;
uniform float stress = 0.0;
uniform float aspect = 1.7778;
uniform float alpha = 1.0;

float hash1(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

float noise1(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(hash1(vec2(i, 3.7)), hash1(vec2(i + 1.0, 3.7)), f * f * (3.0 - 2.0 * f));
}

// Distance to the nearest Voronoi cell edge.
float vor_edge(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	vec2 mg = vec2(0.0);
	vec2 mr = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + hash2(n + g) - f;
			float d = dot(r, r);
			if (d < md) { md = d; mr = r; mg = g; }
		}
	}
	md = 8.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 r = g + hash2(n + g) - f;
			if (dot(mr - r, mr - r) > 0.00001) {
				md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
			}
		}
	}
	return md;
}

void fragment() {
	vec2 p = vec2(UV.x * aspect, UV.y);
	float pw = max(fwidth(p.y), 0.0004);
	float line = 0.0;
	float shadow = 0.0;
	for (int k = 0; k < 16; k++) {
		if (k >= impact_count) { break; }
		vec4 im = impacts[k];
		vec2 d = p - vec2(im.x * aspect, im.y);
		float dist = length(d);
		if (dist > im.z * 1.05) { continue; }
		float n = 7.0 + floor(im.w * 6.0);
		float ang = atan(d.y, d.x) / 6.2831853 + 0.5;
		float wob = (noise1(dist * 9.0 + im.w * 40.0) - 0.5) * 0.08;
		float s = ang * n + wob + im.w * 7.0;
		float a = fract(s);
		float spoke_id = floor(s + 0.5);
		float spoke_len = im.z * (0.45 + 0.55 * hash1(vec2(spoke_id, im.w * 91.0)));
		float dl = min(a, 1.0 - a) / n * 6.2831853 * dist;
		float w = pw * (0.25 + 0.75 * (1.0 - clamp(dist / im.z, 0.0, 1.0)));
		float radial = (1.0 - smoothstep(w, w + pw, dl)) * (1.0 - smoothstep(spoke_len * 0.85, spoke_len, dist));
		float rr = dist / max(im.z, 0.001) * 3.5 + (noise1(ang * 30.0 + im.w * 13.0) - 0.5) * 0.3;
		float rf = fract(rr);
		float dr = min(rf, 1.0 - rf) * im.z / 3.5;
		float seg = step(0.42, hash1(vec2(floor(rr + 0.5), floor(ang * n * 1.5) + im.w * 17.0)));
		float ring = (1.0 - smoothstep(w * 0.8, w * 0.8 + pw, dr)) * seg * step(0.15, rr) * (1.0 - smoothstep(im.z * 0.6, im.z * 0.75, dist));
		float crush = (1.0 - smoothstep(0.004, 0.01, dist)) * 0.8;
		float l = max(max(radial, ring * 0.6), crush);
		line = max(line, l);
		shadow = max(shadow, (1.0 - smoothstep(w + pw, w + pw * 3.0, dl)) * (1.0 - smoothstep(spoke_len * 0.8, spoke_len, dist)) * 0.35);
	}
	if (stress > 0.0) {
		vec2 c = vec2(0.5 * aspect, 0.5);
		float reach = stress * 1.25;
		float e = vor_edge(p * 4.2 + 3.1);
		float e2 = vor_edge(p * 11.0 + 7.7);
		float web = (1.0 - smoothstep(pw * 0.4, pw * 1.2, e)) * (1.0 - smoothstep(reach - 0.1, reach, length(p - c)));
		float fine = (1.0 - smoothstep(pw * 0.6, pw * 1.4, e2)) * step(0.6, stress) * (1.0 - smoothstep(reach * 0.6 - 0.1, reach * 0.6, length(p - c)));
		line = max(line, max(web, fine * 0.7));
	}
	// Hairline cracks: bright where they catch the light, with a faint dark refraction edge beside them.
	vec3 col = mix(vec3(0.16, 0.22, 0.3), vec3(0.96, 0.99, 1.0), clamp(line * 1.2, 0.0, 1.0));
	COLOR = vec4(col, clamp(max(line * 0.85, shadow * 0.6) * alpha, 0.0, 1.0));
}
