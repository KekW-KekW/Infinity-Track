shader_type spatial;
// Cat Tree Car: textiles and wovens, UV in metres. mode 0 jute basket-weave rug, 1 low loop-pile rug, 2 coir door mat,
// 3 rubber litter-catcher mat (raised grid), 4 cotton canvas (pillows, hammock, tunnel), 5 plush fleece (round beds),
// 6 wicker (the tabby's basket), 7 painted wall plaster, 8 lap siding (houses outside), 9 roof shingles.
#include "res://assets/cat_car/shaders/cat_noise.gdshaderinc"

uniform int mode = 0;
uniform vec3 tint : source_color = vec3(0.7, 0.6, 0.45);
uniform vec3 tint_dark : source_color = vec3(0.5, 0.42, 0.3);
uniform float cell = 0.06;
uniform float rough = 0.9;
uniform float sheen = 0.3;

varying vec3 lpos;
varying vec3 lnrm;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
}

void fragment() {
	vec2 uv = UV;
	vec3 col = tint;
	float h = 0.5;
	vec2 slope = vec2(0.0);
	float r = rough;
	if (mode == 0 || mode == 6) {
		// basket weave: bundles of 3 strands alternating direction
		vec2 p = uv / cell;
		vec2 c = floor(p);
		vec2 q = fract(p);
		bool horiz = mod(c.x + c.y, 2.0) < 1.0;
		float a = horiz ? q.y : q.x;
		float strand = fract(a * 3.0) * 2.0 - 1.0;
		float along = horiz ? q.x : q.y;
		h = sqrt(max(1.0 - strand * strand, 0.0)) * (0.75 + 0.25 * sin(along * 3.1416));
		float fib = cn_noise2(horiz ? vec2(uv.x * 60.0, uv.y * 8.0) : vec2(uv.x * 8.0, uv.y * 60.0));
		col = mix(tint_dark, tint, h * 0.7 + fib * 0.3) * (0.9 + 0.18 * cn_hash21(c));
		slope = horiz ? vec2(0.0, -strand) : vec2(-strand, 0.0);
		slope *= 0.6 / max(h, 0.3);
	} else if (mode == 1) {
		vec2 p = uv / cell;
		vec2 q = fract(p) * 2.0 - 1.0;
		h = 1.0 - smoothstep(0.3, 1.0, length(q));
		float n = cn_noise2(uv * 9.0);
		col = mix(tint_dark, tint, h * 0.6 + n * 0.4) * (0.94 + 0.12 * cn_noise2(uv * 120.0));
		slope = -q * 0.5;
	} else if (mode == 2) {
		float n = cn_noise2(vec2(uv.x * 140.0, uv.y * 18.0)) * 0.6 + cn_noise2(uv * 40.0) * 0.4;
		h = n;
		col = mix(tint_dark, tint, n);
		float border = min(min(uv.x, uv.y), 1.0);
		slope = vec2(dFdx(n), dFdy(n)) * 30.0;
	} else if (mode == 3) {
		vec2 p = uv / cell;
		vec2 q = abs(fract(p) * 2.0 - 1.0);
		float rib = max(q.x, q.y);
		h = smoothstep(0.55, 0.85, rib);
		col = mix(tint_dark, tint, h) * (0.95 + 0.08 * cn_noise2(uv * 50.0));
		slope = (fract(p) - 0.5) * h * 1.5;
		r = mix(0.95, 0.7, h);
	} else if (mode == 4) {
		vec2 p = uv / cell;
		float wx = sin(p.x * 6.2832) * 0.5 + 0.5;
		float wy = sin(p.y * 6.2832) * 0.5 + 0.5;
		h = max(wx * step(0.5, fract(p.y * 0.5)), wy * step(fract(p.y * 0.5), 0.5));
		h = mix(h, 0.5, 0.4);
		col = tint * (0.93 + 0.1 * h) * (0.96 + 0.08 * cn_noise2(uv * 18.0));
		slope = vec2(cos(p.x * 6.2832), cos(p.y * 6.2832)) * 0.15;
	} else if (mode == 5) {
		float n = cn_noise2(uv * 60.0) * 0.5 + cn_noise2(uv * 170.0) * 0.3 + cn_noise2(uv * 12.0) * 0.2;
		h = n;
		col = mix(tint_dark, tint, smoothstep(0.25, 0.8, n));
		slope = vec2(dFdx(n), dFdy(n)) * 25.0;
	} else if (mode == 8) {
		float b = fract(lpos.y / cell);
		float bid = floor(lpos.y / cell);
		h = smoothstep(0.0, 0.12, b);
		col = tint * mix(0.55, 1.0, h) * (0.95 + 0.06 * cn_hash21(vec2(bid, 2.0)));
		col *= 0.96 + 0.06 * cn_noise2(vec2(lpos.x + lpos.z, lpos.y) * 3.0);
		slope = vec2(0.0, (1.0 - h) * 1.5);
	} else if (mode == 9) {
		float row = floor(lpos.y / cell);
		float sx = (lpos.x + lpos.z) / (cell * 1.6) + row * 0.5;
		float tab = fract(sx);
		float b = fract(lpos.y / cell);
		h = smoothstep(0.0, 0.15, b) * smoothstep(0.0, 0.06, min(tab, 1.0 - tab));
		col = mix(tint_dark, tint, h) * (0.85 + 0.25 * cn_hash21(vec2(floor(sx), row)));
		slope = vec2(0.0, (1.0 - h) * 1.2);
	} else {
		vec3 wp = lpos;
		float n = cn_fbm3(wp * 2.5) * 0.7 + cn_noise3(wp * 40.0) * 0.3;
		h = n;
		col = tint * (0.95 + 0.07 * n);
		slope = vec2(dFdx(n), dFdy(n)) * 4.0;
	}
	ALBEDO = col;
	NORMAL_MAP = normalize(vec3(clamp(slope, vec2(-2.0), vec2(2.0)) * 0.5, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = r;
	SPECULAR = 0.3;
	AO = mix(0.6, 1.0, h);
	AO_LIGHT_AFFECT = 0.3;
	RIM = sheen;
	RIM_TINT = 0.6;
}
