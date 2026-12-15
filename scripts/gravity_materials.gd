extends RefCounted
## Materials and shaders for the Gravity Car (gravity_car_1.gd, gravity_deck_builder.gd, gravity_enemy.gd, gravity_anchor.gd).
## Everything is procedural (no texture files): riveted hull plating, a hex grav-plate deck whose seams change colour with the
## gravity state, fresnel glass, animated plasma / beam energy, holographic warning rings, the Cyber Eye's iris, and the deep-space
## backdrop (nebula sky, banded gas giant and its ring). All functions are static and return fresh materials.

const NOISE := """
float gv_h21(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}
float gv_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(gv_h21(i), gv_h21(i + vec2(1.0, 0.0)), f.x), mix(gv_h21(i + vec2(0.0, 1.0)), gv_h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float gv_h31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}
float gv_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(gv_h31(i), gv_h31(i + vec3(1.0, 0.0, 0.0)), f.x), mix(gv_h31(i + vec3(0.0, 1.0, 0.0)), gv_h31(i + vec3(1.0, 1.0, 0.0)), f.x), f.y);
	float b = mix(mix(gv_h31(i + vec3(0.0, 0.0, 1.0)), gv_h31(i + vec3(1.0, 0.0, 1.0)), f.x), mix(gv_h31(i + vec3(0.0, 1.0, 1.0)), gv_h31(i + vec3(1.0, 1.0, 1.0)), f.x), f.y);
	return mix(a, b, f.z);
}
float gv_fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * gv_noise3(p);
		p = p * 2.03 + vec3(11.7, 3.1, 7.9);
		a *= 0.5;
	}
	return v;
}
"""

static func _shader(code: String) -> Shader:
	var sh := Shader.new()
	sh.code = code
	return sh

static func _sm(code: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(code)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

## Riveted, panelled hull steel. Pattern is laid out in object space (triplanar), so batched geometry gets panel seams, corner
## rivets, grime and brushed scratches without UVs. `panel` = panel size in metres; `stripe` > 0 paints hazard chevrons.
static func hull(tint: Color, panel: float = 1.5, metal: float = 0.6, rough: float = 0.45, stripe: float = 0.0) -> ShaderMaterial:
	return _sm("""shader_type spatial;
uniform vec3 tint = vec3(0.2, 0.22, 0.3);
uniform float panel = 1.5;
uniform float metal = 0.6;
uniform float rough = 0.45;
uniform float stripe = 0.0;
varying vec3 lp;
varying vec3 ln;
""" + NOISE + """
void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}
void fragment() {
	vec3 an = abs(ln);
	vec2 uv = an.y > 0.6 ? lp.xz : (an.x > an.z ? lp.zy : lp.xy);
	vec2 g = uv / panel;
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)) * panel;
	float seam = 1.0 - smoothstep(0.008, 0.022, edge);
	float lip = smoothstep(0.022, 0.05, edge) * (1.0 - smoothstep(0.05, 0.075, edge));
	vec2 rv = abs(f - 0.5) * panel;
	float rivet = 1.0 - smoothstep(0.014, 0.024, length(rv - vec2(panel * 0.5 - 0.075)));
	float tone = 0.82 + 0.32 * gv_h21(cell + 3.7);
	float grime = gv_noise(uv * 1.3) * 0.6 + gv_noise(uv * 6.0) * 0.4;
	float streak = gv_noise(vec2(uv.x * 9.0, uv.y * 0.7));
	vec3 col = tint * tone * mix(0.72, 1.12, grime) * mix(0.85, 1.0, streak);
	if (stripe > 0.0) {
		float ch = step(0.5, fract((uv.x + uv.y) / stripe));
		col = mix(vec3(0.03, 0.03, 0.035), vec3(0.95, 0.62, 0.06), ch) * mix(0.6, 1.0, grime);
	}
	col = mix(col, tint * 0.18, seam);
	col += tint * lip * 0.35;
	col = mix(col, tint * 1.5 + 0.04, rivet * 0.8);
	float scratch = smoothstep(0.74, 0.92, gv_noise(uv * vec2(46.0, 2.5)));
	ALBEDO = col + scratch * 0.05;
	METALLIC = metal;
	ROUGHNESS = clamp(rough + grime * 0.28 - scratch * 0.18 + seam * 0.3, 0.06, 1.0);
}
""", {"tint": Vector3(tint.r, tint.g, tint.b), "panel": panel, "metal": metal, "rough": rough, "stripe": stripe})

## Hex grav-plate deck. `surge` 0 = zero G (violet seams, slow drift), 1 = gravity surge (amber seams racing toward the exit).
static func deck() -> ShaderMaterial:
	return _sm("""shader_type spatial;
uniform float surge = 0.0;
uniform vec3 calm_color = vec3(0.5, 0.22, 1.25);
uniform vec3 surge_color = vec3(1.5, 0.62, 0.1);
uniform float hex_size = 1.15;
varying vec3 wp;
""" + NOISE + """
vec4 gv_hex(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec4 hc = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
	vec4 h = vec4(p - hc.xy * s, p - (hc.zw + 0.5) * s);
	return dot(h.xy, h.xy) < dot(h.zw, h.zw) ? vec4(h.xy, hc.xy) : vec4(h.zw, hc.zw + 0.5);
}
float gv_hexd(vec2 p) {
	p = abs(p);
	return max(dot(p, vec2(0.5, 0.8660254)), p.x);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec4 h = gv_hex(wp.xz / hex_size);
	float d = gv_hexd(h.xy);
	float id = gv_h21(h.zw + 0.37);
	float seam = smoothstep(0.455, 0.492, d);
	float groove = smoothstep(0.40, 0.43, d) * (1.0 - smoothstep(0.43, 0.455, d));
	float node = 1.0 - smoothstep(0.045, 0.06, d);
	float inlay = smoothstep(0.27, 0.285, d) * (1.0 - smoothstep(0.30, 0.315, d));
	float grime = gv_noise(wp.xz * 1.1) * 0.6 + gv_noise(wp.xz * 7.0) * 0.4;
	float brushed = gv_noise(vec2(wp.x * 60.0, wp.z * 1.5));
	vec3 base = mix(vec3(0.075, 0.08, 0.105), vec3(0.13, 0.135, 0.17), id) * mix(0.7, 1.1, grime);
	base = mix(base, vec3(0.02, 0.02, 0.03), max(seam, groove * 0.6));
	base += inlay * 0.04;
	vec3 glow = mix(calm_color, surge_color, surge);
	float wave = 0.5 + 0.5 * sin(wp.z * 0.42 + TIME * mix(0.9, 6.5, surge) + id * 2.0);
	float lit = step(mix(0.86, 0.55, surge), id);
	ALBEDO = base;
	METALLIC = 0.7;
	ROUGHNESS = clamp(0.34 + grime * 0.3 + brushed * 0.08, 0.1, 1.0);
	EMISSION = glow * (seam * (0.25 + 0.9 * wave) + node * lit * 1.6 + inlay * lit * wave * 0.7);
}
""")

## Hull glazing: nearly clear face-on, bright at glancing angles, with a faint hex heater mesh.
static func glass(tint: Color = Color(0.5, 0.72, 1.0)) -> ShaderMaterial:
	return _sm("""shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx, shadows_disabled;
uniform vec3 tint = vec3(0.5, 0.72, 1.0);
varying vec3 lp;
void vertex() {
	lp = VERTEX;
}
void fragment() {
	float f = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	vec2 g = fract(vec2(lp.z + lp.x, lp.y) * 2.2);
	float grid = (1.0 - smoothstep(0.0, 0.03, min(g.x, g.y))) * 0.05;
	ALBEDO = tint * 0.12;
	ROUGHNESS = 0.04;
	SPECULAR = 0.9;
	EMISSION = tint * (f * 0.16 + grid * 0.25);
	ALPHA = clamp(mix(0.03, 0.4, f) + grid, 0.0, 1.0);
}
""", {"tint": Vector3(tint.r, tint.g, tint.b)})

## Opaque churning plasma for cores (unshaded, HDR so it blooms).
static func plasma(color: Color, power: float = 1.0) -> ShaderMaterial:
	return _sm("""shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 color = vec3(0.6, 0.3, 1.6);
uniform float power = 1.0;
uniform float speed = 1.0;
varying vec3 lp;
""" + NOISE + """
void vertex() {
	lp = VERTEX;
}
void fragment() {
	float t = TIME * speed;
	float n = gv_noise3(lp * 5.0 + vec3(0.0, -t, t * 0.6)) * 0.6 + gv_noise3(lp * 11.0 + vec3(t * 0.8, 0.0, -t)) * 0.4;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float vein = smoothstep(0.46, 0.5, n) * (1.0 - smoothstep(0.5, 0.56, n));
	ALBEDO = color * power * (0.35 + 1.1 * n + vein * 1.6 + rim * 0.9);
}
""", {"color": Vector3(color.r, color.g, color.b), "power": power})

## Additive energy for beams, thruster cones and aim lines. `soft` fades the silhouette (volumetric columns); `flow` scrolls
## the noise along local Y.
static func energy(color: Color, power: float = 1.0, soft: float = 1.0, flow: float = 1.5) -> ShaderMaterial:
	return _sm("""shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 color = vec3(0.6, 0.3, 1.6);
uniform float power = 1.0;
uniform float soft = 1.0;
uniform float flow = 1.5;
uniform float fade = 1.0;
varying vec3 lp;
""" + NOISE + """
void vertex() {
	lp = VERTEX;
}
void fragment() {
	float n = gv_noise3(vec3(lp.x * 3.0, lp.y * 1.4 - TIME * flow, lp.z * 3.0));
	float bands = 0.5 + 0.5 * sin(lp.y * 5.0 - TIME * flow * 4.0);
	float face = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.6);
	float a = mix(1.0, face, soft) * (0.3 + 0.5 * n + 0.2 * bands);
	ALBEDO = color * power * (0.5 + n);
	ALPHA = clamp(a * fade, 0.0, 1.0);
}
""", {"color": Vector3(color.r, color.g, color.b), "power": power, "soft": soft, "flow": flow})

## Flat holographic warning ring for a quad lying on the floor (uses UV): outer ring, rotating ticks and a disc that fills to
## `fill` (0..1) as the telegraphed attack winds up.
static func holo_ring(color: Color) -> ShaderMaterial:
	return _sm("""shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 color = vec3(1.6, 0.5, 0.15);
uniform float fill = 0.0;
uniform float alpha = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float ring = smoothstep(0.9, 0.93, r) * (1.0 - smoothstep(0.97, 1.0, r));
	float inner = (1.0 - smoothstep(fill - 0.04, fill, r)) * 0.3 * step(0.001, fill);
	float front = smoothstep(fill - 0.07, fill - 0.02, r) * (1.0 - smoothstep(fill - 0.02, fill, r)) * step(0.001, fill);
	float ticks = step(0.5, fract(a * 16.0 / 6.2831853 + TIME * 0.4)) * smoothstep(0.78, 0.8, r) * (1.0 - smoothstep(0.86, 0.88, r)) * 0.55;
	float v = ring + inner + front + ticks;
	ALBEDO = color * v;
	ALPHA = clamp(v, 0.0, 1.0) * alpha;
}
""", {"color": Vector3(color.r, color.g, color.b)})

## Cyber Eye eyeball: sclera with circuit veins, fibrous glowing iris and a pupil that tightens as a shot charges. Front = +Z.
static func eyeball(iris: Color) -> ShaderMaterial:
	return _sm("""shader_type spatial;
uniform vec3 iris_color = vec3(0.2, 1.6, 2.4);
uniform float charge = 0.0;
uniform float flash = 0.0;
uniform float dim = 0.0;
varying vec3 lp;
""" + NOISE + """
void vertex() {
	lp = VERTEX;
}
void fragment() {
	vec3 n = normalize(lp);
	float ang = acos(clamp(n.z, -1.0, 1.0));
	float r = ang / 0.72;
	vec2 q = n.xy / max(length(n.xy), 0.0001);
	float fib = gv_noise(q * 7.0 + r * 1.5) * 0.6 + gv_noise(q * 19.0) * 0.4;
	float iris = 1.0 - smoothstep(0.95, 1.0, r);
	float pr = mix(0.36, 0.16, charge);
	float pup = 1.0 - smoothstep(pr - 0.04, pr, r);
	float limbal = smoothstep(0.8, 0.98, r) * iris;
	float ringline = smoothstep(0.60, 0.62, r) * (1.0 - smoothstep(0.64, 0.66, r));
	float vein = smoothstep(0.80, 0.86, gv_noise(n.xy * 9.0 + n.z * 4.0)) * (1.0 - iris);
	vec3 sclera = vec3(0.74, 0.79, 0.9) * (0.8 + 0.2 * gv_noise(n.xy * 3.0));
	sclera = mix(sclera, iris_color * 0.35, vein * 0.8);
	vec3 ic = iris_color * (0.18 + 0.5 * fib);
	vec3 col = mix(sclera, ic, iris);
	col = mix(col, vec3(0.0), max(pup, limbal * 0.75));
	ALBEDO = col;
	ROUGHNESS = 0.1;
	SPECULAR = 0.9;
	float live = 1.0 - dim * 0.9;
	EMISSION = (iris_color * iris * (1.0 - pup) * (0.35 + fib * 0.9 + ringline * 1.2) * (0.8 + 3.0 * charge) + iris_color * vein * 0.5) * live + vec3(flash);
}
""", {"iris_color": Vector3(iris.r, iris.g, iris.b)})

## Soft radial sprite (billboard quad, uses UV) for projectile halos and lamp flares.
static func halo(color: Color, power: float = 1.0) -> ShaderMaterial:
	return _sm("""shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 color = vec3(1.0, 0.8, 1.6);
uniform float power = 1.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	float r = length((UV - 0.5) * 2.0);
	float core = exp(-r * r * 9.0);
	float glow = pow(max(1.0 - r, 0.0), 2.2) * 0.45;
	vec2 p = abs(UV - 0.5);
	float spikes = exp(-min(p.x, p.y) * 60.0) * max(1.0 - r, 0.0) * 0.6;
	ALBEDO = color * power * (core + glow + spikes);
	ALPHA = clamp(core + glow + spikes, 0.0, 1.0);
}
""", {"color": Vector3(color.r, color.g, color.b), "power": power})

## Emissive StandardMaterial (status strips, lamp lenses). Kept as a StandardMaterial so its energy can be animated cheaply.
static func lamp(color: Color, energy: float = 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b).clamp() * 0.35
	m.roughness = 0.3
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

static func plain(col: Color, rough: float = 0.5, metal: float = 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

# ---------------------------------------------------------------- deep space backdrop

## Nebula sky: layered dust clouds in violet / teal with a faint star dust (the bright stars are the car's own star field).
static func sky() -> ShaderMaterial:
	return _sm("""shader_type sky;
uniform vec3 deep = vec3(0.004, 0.004, 0.014);
uniform vec3 neb_a = vec3(0.34, 0.10, 0.52);
uniform vec3 neb_b = vec3(0.05, 0.30, 0.42);
uniform vec3 neb_c = vec3(0.60, 0.22, 0.16);
uniform vec3 sun_dir = vec3(0.4, 0.5, -0.76);
""" + NOISE + """
void sky() {
	vec3 d = normalize(EYEDIR);
	float band = exp(-pow((d.y * 0.8 + d.x * 0.45 - 0.1) * 2.2, 2.0));
	float n1 = gv_fbm3(d * 2.4 + vec3(1.7, 0.0, 4.2));
	float n2 = gv_fbm3(d * 4.6 + vec3(-3.1, 2.2, 0.4) + n1 * 1.4);
	float cloud = smoothstep(0.38, 0.85, n1 * 0.6 + n2 * 0.55) * (0.25 + band * 0.9);
	vec3 col = deep;
	col += mix(neb_a, neb_b, smoothstep(0.3, 0.75, n2)) * cloud * 0.55;
	col += neb_c * smoothstep(0.62, 0.9, n1) * band * 0.22;
	float dark = smoothstep(0.55, 0.8, gv_fbm3(d * 6.5 + 9.0));
	col *= 1.0 - dark * 0.55 * band;
	vec3 sp = d * 170.0;
	vec3 sid = floor(sp);
	float sh = gv_h31(sid);
	float sd = length(fract(sp) - 0.5);
	col += vec3(0.8, 0.85, 1.0) * step(0.992, sh) * smoothstep(0.32, 0.0, sd) * (0.35 + 0.65 * gv_h31(sid + 5.0));
	float s = max(dot(d, normalize(sun_dir)), 0.0);
	col += vec3(1.0, 0.86, 0.7) * (pow(s, 900.0) * 14.0 + pow(s, 60.0) * 0.5 + pow(s, 8.0) * 0.07);
	COLOR = col;
}
""")

## Banded gas giant lit by the same sun as the car (object-space `sun_dir`), with an atmosphere rim.
static func planet(sun_dir: Vector3) -> ShaderMaterial:
	return _sm("""shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 sun_dir = vec3(0.4, 0.5, -0.76);
varying vec3 ln;
""" + NOISE + """
void vertex() {
	ln = NORMAL;
}
void fragment() {
	vec3 n = normalize(ln);
	float lat = n.y;
	float turb = gv_noise3(vec3(n.x * 3.0, lat * 9.0, n.z * 3.0));
	float fine = gv_noise3(vec3(n.x * 14.0, lat * 40.0, n.z * 14.0));
	float bands = sin(lat * 30.0 + turb * 2.6) * 0.5 + 0.5;
	vec3 col = mix(vec3(0.42, 0.24, 0.62), vec3(0.95, 0.66, 0.5), bands);
	col = mix(col, vec3(0.16, 0.1, 0.34), smoothstep(0.55, 0.9, gv_noise3(vec3(n.x * 2.0, lat * 16.0 + turb, n.z * 2.0))));
	col *= 0.85 + 0.3 * fine;
	float storm = 1.0 - smoothstep(0.0, 0.085, length(n - normalize(vec3(-0.55, -0.28, 0.78))));
	col = mix(col, vec3(1.0, 0.5, 0.35), storm * 0.7);
	float term = smoothstep(-0.08, 0.4, dot(n, normalize(sun_dir)));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = col * (0.02 + term * 0.62) + vec3(0.45, 0.5, 1.0) * rim * (0.06 + term * 0.4);
}
""", {"sun_dir": sun_dir})

## Planetary ring (annulus mesh, UV.x = 0 inner edge .. 1 outer edge): hundreds of fine dusty bands with gaps.
static func planet_ring() -> ShaderMaterial:
	return _sm("""shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
""" + NOISE + """
void fragment() {
	float r = UV.x;
	float b = gv_noise(vec2(r * 46.0, 0.5)) * 0.6 + gv_noise(vec2(r * 190.0, 3.5)) * 0.4;
	float gap = smoothstep(0.02, 0.05, abs(r - 0.58)) * smoothstep(0.0, 0.04, r) * (1.0 - smoothstep(0.93, 1.0, r));
	vec3 col = mix(vec3(0.75, 0.6, 0.85), vec3(0.95, 0.8, 0.62), b);
	ALBEDO = col * (0.22 + 0.36 * b);
	ALPHA = clamp(b * 1.2 - 0.15, 0.0, 1.0) * gap * 0.7;
}
""")
