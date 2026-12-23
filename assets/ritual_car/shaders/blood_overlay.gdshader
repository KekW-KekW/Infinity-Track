shader_type spatial;
// Blood on a creature in the Ritual Room, drawn over its own watercolour shader (material_overlay): a soaked patch round
// every wound, runs that creep down from it, and flecks all over. Wounds are given in one fixed space (the creature's rig,
// or a cut-off part's own node) so the stains stay put while the body shakes or the part tumbles.
render_mode unshaded, blend_mix, depth_draw_never, cull_back;

uniform mat4 space_inv;
// World "down" in that space.
uniform vec3 down_dir = vec3(0.0, -1.0, 0.0);
uniform int wound_count = 0;
uniform vec3 wound_pos[12];
// x = radius of the soaked patch, y = how far the blood has run down (m), z = half width of the run (m)
uniform vec3 wound_par[12];
// 0..1 flecks and splashes all over the body.
uniform float spatter = 0.0;
uniform vec3 blood_col : source_color = vec3(0.56, 0.02, 0.035);
uniform vec3 blood_dark : source_color = vec3(0.22, 0.0, 0.012);
uniform vec3 ambient_tint : source_color = vec3(1.0, 1.0, 1.0);
varying vec3 lp;
varying vec3 wpos;
varying vec3 wn;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Round blood spots scattered through space (one candidate per grid cell): `share` of the cells hold a spot, `size` is its
// radius in cells. A spot that sits on the surface shows as a drop; the bigger ones trail a short run downwards.
float spots(vec3 p, vec3 dn, float scale, float share, float size) {
	vec3 g = p * scale;
	vec3 id = floor(g);
	float best = 0.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 c = id + vec3(float(x), float(y), float(z));
				float h = hash(c + 0.37);
				if (h > share) {
					continue;
				}
				vec3 o = vec3(hash(c + 1.1), hash(c + 2.3), hash(c + 3.7));
				vec3 d = g - (c + o);
				float r = size * (0.45 + 0.9 * hash(c + 5.9));
				float along = dot(d, dn);
				vec3 side = d - dn * along;
				float tail = r * 3.2 * step(0.55, hash(c + 7.7));
				float body = length(d);
				float run = length(side) / 0.42 + max(-along, 0.0) * 4.0 + max(along - tail, 0.0) * 4.0;
				best = max(best, max(1.0 - smoothstep(r * 0.8, r, body), (1.0 - smoothstep(r * 0.8, r, run)) * step(0.001, tail)));
			}
		}
	}
	return best;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lp = (space_inv * vec4(wpos, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float n = vnoise(lp * 31.0);
	float n2 = vnoise(lp * 84.0 + 3.0);
	vec3 dn = normalize(down_dir);
	vec3 t1 = normalize(cross(dn, abs(dn.z) < 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)));
	vec3 t2 = cross(dn, t1);
	float a = 0.0;
	float thick = 0.0;
	for (int i = 0; i < wound_count; i++) {
		vec3 d = lp - wound_pos[i];
		vec3 par = wound_par[i];
		// a ragged-edged soaked patch (the edge wanders by centimetres, however wide the patch)
		float soak = 1.0 - smoothstep(par.x * 0.62, par.x, length(d) + (n - 0.5) * min(par.x * 0.7, 0.06) + (n2 - 0.5) * 0.02);
		float along = dot(d, dn);
		vec2 side = vec2(dot(d, t1), dot(d, t2));
		// streaks: a pattern that only changes across the fall line, so each run keeps its own width and reach
		float lane = vnoise(vec3(side * 46.0, float(i) * 7.3));
		float reach = par.y * (0.3 + 0.95 * lane);
		float run = step(0.0, along) * (1.0 - smoothstep(reach - 0.012, reach + 0.004, along));
		run *= 1.0 - smoothstep(par.z * 0.55, par.z, length(side));
		run *= smoothstep(0.36, 0.52, lane);
		float bead = run * smoothstep(reach - 0.035, reach - 0.008, along); // the fat drop at the end of a run
		a = max(a, max(soak, run * 0.94));
		thick = max(thick, max(soak * 0.6, bead));
	}
	// thrown drops: round spots of every size, the big ones with a short run below them
	float drops = max(spots(lp, dn, 15.0, spatter * 0.5, 0.3), max(spots(lp + 3.7, dn, 34.0, spatter * 0.62, 0.22), spots(lp + 9.1, dn, 76.0, spatter * 0.5, 0.2)));
	a = max(a, drops);
	vec3 col = mix(blood_dark, blood_col, 0.35 + 0.65 * n2);
	col = mix(col, blood_dark, thick * 0.5);
	// a wet highlight, same fixed key light as the creature shader
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	vec3 l = normalize(vec3(-0.45, 0.78, 0.5));
	float spec = smoothstep(0.9, 0.985, dot(normalize(wn + (n2 - 0.5) * 0.25), normalize(l + v)));
	col += vec3(1.0, 0.8, 0.78) * spec * 0.55;
	ALBEDO = col * ambient_tint;
	ALPHA = clamp(a, 0.0, 1.0) * 0.95;
}
