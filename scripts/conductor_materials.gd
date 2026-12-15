extends RefCounted
## Materials and shaders for the Conductor boss car (conductor_car_1.gd, conductor_shed.gd, conductor_boss.gd).
## Everything is procedural (no texture files): rust-eaten painted steel with rivets and drip streaks, corrugated roof sheet,
## cracked concrete with oil stains and puddles, worn hazard paint, brick, sleeper timber, cast "bone iron" for the skull face,
## animated furnace fire, floor telegraphs (ring / cone / rail lane), light shafts, particle sprites and the smoky overcast sky.
## Patterns are laid out in object space (triplanar), so the batched kit geometry needs no UVs. All functions are static.

const NOISE := """
float cd_h21(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}
float cd_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cd_h21(i), cd_h21(i + vec2(1.0, 0.0)), f.x), mix(cd_h21(i + vec2(0.0, 1.0)), cd_h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float cd_fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * cd_noise(p);
		p = p * 2.03 + vec2(11.7, 3.1);
		a *= 0.5;
	}
	return v;
}
float cd_h31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}
float cd_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(cd_h31(i), cd_h31(i + vec3(1.0, 0.0, 0.0)), f.x), mix(cd_h31(i + vec3(0.0, 1.0, 0.0)), cd_h31(i + vec3(1.0, 1.0, 0.0)), f.x), f.y);
	float b = mix(mix(cd_h31(i + vec3(0.0, 0.0, 1.0)), cd_h31(i + vec3(1.0, 0.0, 1.0)), f.x), mix(cd_h31(i + vec3(0.0, 1.0, 1.0)), cd_h31(i + vec3(1.0, 1.0, 1.0)), f.x), f.y);
	return mix(a, b, f.z);
}
float cd_fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * cd_noise3(p);
		p = p * 2.03 + vec3(11.7, 3.1, 7.9);
		a *= 0.5;
	}
	return v;
}
"""

const TRIPLANAR := """
varying vec3 lp;
varying vec3 ln;
void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}
vec2 cd_uv() {
	vec3 an = abs(ln);
	return an.y > 0.6 ? lp.xz : (an.x > an.z ? lp.zy : lp.xy);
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

static func _v(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)

## Painted steel being eaten by rust. `rust` 0..1 = how much of the paint is gone; `panel` > 0 adds plate seams and corner
## rivets every `panel` metres; drip streaks run down vertical faces. `glow` adds a heat glow (flash / hot metal), animated by
## the boss through the "glow" parameter.
static func steel(tint: Color, rust: float = 0.5, panel: float = 0.0, metal: float = 0.7, rough: float = 0.5) -> ShaderMaterial:
	return _sm("""shader_type spatial;
uniform vec3 tint = vec3(0.3, 0.3, 0.32);
uniform float rust = 0.5;
uniform float panel = 0.0;
uniform float metal = 0.7;
uniform float rough = 0.5;
uniform float glow = 0.0;
uniform vec3 glow_color = vec3(1.0, 0.42, 0.12);
""" + NOISE + TRIPLANAR + """
void fragment() {
	vec2 uv = cd_uv();
	float n = cd_fbm3(lp * 2.4) * 0.7 + cd_fbm3(lp * 6.5 + 3.0) * 0.3;
	float fine = cd_noise3(lp * 14.0);
	float drip = abs(ln.y) < 0.6 ? cd_noise(vec2(uv.x * 7.0, uv.y * 0.55 + 3.0)) : cd_noise(uv * 2.0);
	float r = smoothstep(0.62 - rust * 0.5, 0.78 - rust * 0.42, n * 0.62 + drip * 0.26 + fine * 0.12);
	float seam = 0.0;
	float rivet = 0.0;
	if (panel > 0.0) {
		vec2 f = fract(uv / panel);
		float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)) * panel;
		seam = 1.0 - smoothstep(0.008, 0.024, edge);
		vec2 rv = abs(fract(uv / (panel * 0.25)) - 0.5) * panel * 0.25;
		float band = 1.0 - smoothstep(0.05, 0.09, abs(edge - 0.075));
		rivet = (1.0 - smoothstep(0.016, 0.028, length(rv))) * band;
		r = max(r, seam * 0.7);
	}
	vec3 paint = tint * (0.78 + 0.34 * fine) * mix(0.8, 1.05, drip);
	vec3 rcol = mix(vec3(0.11, 0.05, 0.03), vec3(0.3, 0.135, 0.055), cd_noise3(lp * 5.0 + 4.0)) * (0.6 + 0.6 * fine);
	vec3 col = mix(paint, rcol, r);
	col = mix(col, col * 0.3, seam * 0.8);
	col = mix(col, col * 1.5 + 0.03, rivet * 0.7);
	float soot = smoothstep(0.55, 0.9, cd_fbm3(lp * 0.6 + 9.0));
	col *= 1.0 - soot * 0.45;
	ALBEDO = col;
	METALLIC = metal * (1.0 - r * 0.85);
	ROUGHNESS = clamp(rough + r * 0.45 + soot * 0.2 - rivet * 0.15, 0.08, 1.0);
	EMISSION = glow_color * glow;
}
""", {"tint": _v(tint), "rust": rust, "panel": panel, "metal": metal, "rough": rough})

## Corrugated sheet (roof and upper cladding): ribs run along local Z on the roof slopes and vertically on walls.
static func corrugated(tint: Color, rust: float = 0.55) -> ShaderMaterial:
	return _sm("""shader_type spatial;
render_mode cull_disabled;
uniform vec3 tint = vec3(0.3, 0.3, 0.32);
uniform float rust = 0.55;
""" + NOISE + TRIPLANAR + """
void fragment() {
	vec3 an = abs(ln);
	float across = an.z > 0.7 ? lp.x : lp.z;
	float along = an.y > 0.35 ? lp.x : lp.y;
	float wave = sin(across * 26.0);
	float n = cd_fbm3(lp * 1.3);
	float drip = cd_noise(vec2(across * 6.0, along * 0.5));
	float r = smoothstep(0.66 - rust * 0.5, 0.8 - rust * 0.4, n * 0.6 + drip * 0.4);
	vec3 col = mix(tint * (0.8 + 0.2 * drip), mix(vec3(0.12, 0.055, 0.03), vec3(0.3, 0.14, 0.06), cd_noise3(lp * 4.0)), r);
	col *= 0.62 + 0.38 * smoothstep(-1.0, 1.0, wave);
	float sheet = 1.0 - smoothstep(0.0, 0.02, abs(fract(along / 2.4) - 0.5) - 0.48);
	ALBEDO = col * mix(0.5, 1.0, sheet);
	METALLIC = 0.6 * (1.0 - r);
	ROUGHNESS = clamp(0.5 + r * 0.4, 0.1, 1.0);
}
""", {"tint": _v(tint), "rust": rust})

## Shed floor: poured concrete slabs with expansion joints, hairline cracks, oil stains, soot and standing water (the puddles
## are mirror-smooth, so the furnace and the amber lamps reflect in them).
static func concrete(tint: Color = Color(0.3, 0.3, 0.31)) -> ShaderMaterial:
	return _sm("""shader_type spatial;
uniform vec3 tint = vec3(0.3, 0.3, 0.31);
uniform float slab = 4.0;
uniform float wet = 0.5;
""" + NOISE + TRIPLANAR + """
void fragment() {
	vec2 uv = cd_uv();
	vec2 f = fract(uv / slab);
	float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)) * slab;
	float joint = 1.0 - smoothstep(0.012, 0.035, edge);
	float n = cd_fbm(uv * 0.9);
	float fine = cd_noise(uv * 22.0);
	float ridge = abs(cd_fbm(uv * 0.55 + 7.3) - 0.5);
	float crack = (1.0 - smoothstep(0.0, 0.012, ridge)) * smoothstep(0.35, 0.6, cd_noise(uv * 0.3 + 2.0));
	float oil = smoothstep(0.6, 0.78, cd_fbm(uv * 0.42 + 21.0));
	float puddle = smoothstep(0.66 - wet * 0.12, 0.72 - wet * 0.12, cd_fbm(uv * 0.23 + 40.0)) * step(0.6, abs(ln.y));
	vec3 col = tint * (0.7 + 0.5 * n) * (0.88 + 0.2 * fine);
	col = mix(col, col * vec3(0.9, 0.62, 0.42), smoothstep(0.5, 0.8, cd_fbm(uv * 0.7 + 60.0)) * 0.55);
	col = mix(col, vec3(0.025, 0.022, 0.02), oil * 0.75);
	col = mix(col, vec3(0.012), max(joint, crack) * 0.9);
	col = mix(col, col * 0.35, puddle);
	ALBEDO = col;
	METALLIC = puddle * 0.6;
	ROUGHNESS = clamp(mix(0.92 - oil * 0.5, 0.04, puddle), 0.03, 1.0);
}
""", {"tint": _v(tint)})

## Worn black / yellow hazard paint. `width` = stripe pitch in metres.
static func hazard(width: float = 0.5, wear: float = 0.5) -> ShaderMaterial:
	return _sm("""shader_type spatial;
uniform float width = 0.5;
uniform float wear = 0.5;
""" + NOISE + TRIPLANAR + """
void fragment() {
	vec2 uv = cd_uv();
	float ch = step(0.5, fract((uv.x + uv.y) / width));
	float n = cd_fbm(uv * 3.0);
	float chip = smoothstep(0.72 - wear * 0.4, 0.8 - wear * 0.3, n * 0.7 + cd_noise(uv * 30.0) * 0.3);
	vec3 col = mix(vec3(0.03, 0.03, 0.032), vec3(0.92, 0.6, 0.05), ch) * (0.65 + 0.5 * n);
	col = mix(col, vec3(0.2, 0.19, 0.18) * (0.6 + 0.6 * n), chip);
	ALBEDO = col;
	METALLIC = 0.1;
	ROUGHNESS = 0.75;
}
""", {"width": width, "wear": wear})

## Sooty engineering brick (plinth walls, rubble).
static func brick(tint: Color = Color(0.34, 0.14, 0.1)) -> ShaderMaterial:
	return _sm("""shader_type spatial;
uniform vec3 tint = vec3(0.34, 0.14, 0.1);
""" + NOISE + TRIPLANAR + """
void fragment() {
	vec2 uv = cd_uv();
	vec2 g = uv / vec2(0.44, 0.15);
	g.x += step(1.0, mod(floor(g.y), 2.0)) * 0.5;
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float mortar = 1.0 - smoothstep(0.03, 0.07, min(min(f.x, 1.0 - f.x) * 0.44, min(f.y, 1.0 - f.y) * 0.15) * 4.0);
	float tone = 0.65 + 0.6 * cd_h21(cell);
	float soot = smoothstep(0.4, 0.85, cd_fbm(uv * 0.5 + 5.0));
	vec3 col = tint * tone * (0.85 + 0.3 * cd_noise(uv * 18.0));
	col = mix(col, vec3(0.2, 0.19, 0.18), mortar);
	ALBEDO = col * (1.0 - soot * 0.6);
	ROUGHNESS = 0.92;
}
""", {"tint": _v(tint)})

## Creosoted timber (sleepers, crates): grain runs along the longest local axis picked by `grain_axis` (0 = X, 2 = Z).
static func wood(tint: Color = Color(0.2, 0.12, 0.07), grain_axis: int = 0) -> ShaderMaterial:
	return _sm("""shader_type spatial;
uniform vec3 tint = vec3(0.2, 0.12, 0.07);
uniform int grain_axis = 0;
""" + NOISE + TRIPLANAR + """
void fragment() {
	float along = grain_axis == 0 ? lp.x : (grain_axis == 2 ? lp.z : lp.y);
	vec3 q = lp * 22.0;
	if (grain_axis == 0) { q.x = along * 0.9; } else if (grain_axis == 2) { q.z = along * 0.9; } else { q.y = along * 0.9; }
	float g = cd_noise3(q);
	float split = smoothstep(0.8, 0.95, cd_noise3(q * vec3(1.0, 1.0, 1.0) + 13.0));
	vec3 col = tint * (0.6 + 0.8 * g);
	col = mix(col, col * 0.25, split);
	ALBEDO = col * (0.75 + 0.35 * cd_fbm3(lp * 0.8));
	ROUGHNESS = 0.9;
}
""", {"tint": _v(tint), "grain_axis": grain_axis})

## Cast "bone iron" for the skull face: pale, pitted, rust-stained in the hollows, with hairline cracks.
static func bone(tint: Color = Color(0.62, 0.55, 0.44)) -> ShaderMaterial:
	return _sm("""shader_type spatial;
uniform vec3 tint = vec3(0.62, 0.55, 0.44);
uniform float glow = 0.0;
uniform vec3 glow_color = vec3(1.0, 0.42, 0.12);
""" + NOISE + TRIPLANAR + """
void fragment() {
	float n = cd_fbm3(lp * 2.6);
	float pit = smoothstep(0.62, 0.8, cd_noise3(lp * 17.0));
	float ridge = abs(cd_fbm3(lp * 1.9 + 3.3) - 0.5);
	float crack = (1.0 - smoothstep(0.0, 0.014, ridge)) * smoothstep(0.4, 0.6, cd_noise3(lp * 0.9 + 8.0));
	float stain = smoothstep(0.42, 0.75, n + (0.5 - ln.y * 0.25) * 0.3);
	vec3 col = tint * (0.72 + 0.4 * n);
	col = mix(col, vec3(0.3, 0.19, 0.1) * (0.7 + 0.5 * n), stain * 0.42);
	col = mix(col, col * 0.45, pit * 0.6);
	col = mix(col, vec3(0.03, 0.02, 0.015), crack);
	ALBEDO = col;
	METALLIC = 0.25;
	ROUGHNESS = clamp(0.62 + pit * 0.2 + stain * 0.15, 0.1, 1.0);
	EMISSION = glow_color * glow;
}
""", {"tint": _v(tint)})

## Roiling furnace fire seen through an opening (mouth, boiler breach, firebox door). `power` is animated by the boss.
static func fire(power: float = 2.0) -> ShaderMaterial:
	return _sm("""shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float power = 2.0;
uniform float speed = 1.6;
varying vec3 lp;
""" + NOISE + """
void vertex() {
	lp = VERTEX;
}
void fragment() {
	float n = cd_fbm3(vec3(lp.x * 2.6, lp.y * 2.0 - TIME * speed, lp.z * 2.6 + TIME * 0.3));
	float n2 = cd_noise3(vec3(lp.x * 7.0, lp.y * 5.0 - TIME * speed * 2.2, lp.z * 7.0));
	float h = clamp(n * 1.25 + n2 * 0.3 - 0.2, 0.0, 1.0);
	vec3 col = mix(vec3(0.5, 0.03, 0.0), vec3(1.0, 0.36, 0.04), smoothstep(0.15, 0.55, h));
	col = mix(col, vec3(1.0, 0.86, 0.45), smoothstep(0.6, 0.95, h));
	ALBEDO = col * power * (0.35 + h * 1.3);
}
""", {"power": power})

## Emissive StandardMaterial (eyes, lamp lenses, neon conduits). Kept standard so its energy can be animated cheaply.
static func lamp(color: Color, energy: float = 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b).clamp() * 0.3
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

## Grimy clerestory glass lit from the overcast sky outside.
static func glass() -> ShaderMaterial:
	return _sm("""shader_type spatial;
render_mode cull_disabled;
""" + NOISE + TRIPLANAR + """
void fragment() {
	vec2 uv = cd_uv();
	float grime = cd_fbm(uv * 1.4);
	float pane = cd_h21(floor(uv / vec2(0.62, 0.8)));
	vec3 col = mix(vec3(0.08, 0.1, 0.11), vec3(0.42, 0.5, 0.56), grime * (0.4 + 0.6 * pane));
	ALBEDO = col * 0.35;
	ROUGHNESS = 0.25;
	EMISSION = col * (0.5 + 0.7 * pane) * (0.35 + 0.65 * grime);
}
""")

# ---------------------------------------------------------------- telegraphs and effects (flat quads with UVs)

## Floor warning for a quad lying on the floor: a ring whose disc fills to `fill` (0..1) as the attack winds up.
## `half_angle` below PI turns it into a cone opening along the quad's +Y (UV up).
static func tele_ring(color: Color) -> ShaderMaterial:
	return _sm("""shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 color = vec3(1.0, 0.4, 0.1);
uniform float fill = 0.0;
uniform float half_angle = 3.1416;
uniform float fade = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = abs(atan(p.x, p.y));
	float cone = 1.0 - smoothstep(half_angle - 0.03, half_angle, ang);
	float rim = smoothstep(0.9, 0.94, r) * (1.0 - smoothstep(0.97, 1.0, r));
	float side = half_angle < 3.0 ? (1.0 - smoothstep(0.0, 0.035, abs(ang - half_angle + 0.03))) * step(r, 0.97) : 0.0;
	float disc = (1.0 - smoothstep(fill * 0.94 - 0.02, fill * 0.94, r)) * (0.22 + 0.12 * sin(r * 40.0 - TIME * 9.0));
	float pulse = 0.75 + 0.25 * sin(TIME * (8.0 + fill * 14.0));
	float a = (rim * cone + side + disc * cone) * pulse;
	ALBEDO = color * (1.2 + fill * 1.6);
	ALPHA = clamp(a * fade, 0.0, 1.0);
}
""", {"color": _v(color)})

## Rail lane warning (quad along the track, UV.y = along the lane): chevrons race in the charge direction while the edges
## and the fill brighten with `fill`.
static func tele_lane(color: Color) -> ShaderMaterial:
	return _sm("""shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 color = vec3(1.0, 0.3, 0.08);
uniform float fill = 0.0;
uniform float fade = 1.0;
uniform float lane_length = 40.0;
uniform float dir = 1.0;
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float y = UV.y * lane_length;
	float chev = step(0.5, fract((y * dir + x * 1.4) / 3.0 - TIME * (1.5 + fill * 3.0)));
	float edge = smoothstep(0.9, 0.95, x);
	float a = edge * 0.9 + chev * (0.1 + 0.3 * fill) * (1.0 - edge);
	a *= smoothstep(0.0, 0.03, UV.y) * smoothstep(1.0, 0.97, UV.y);
	ALBEDO = color * (1.0 + fill * 1.8);
	ALPHA = clamp(a * fade * (0.55 + 0.45 * sin(TIME * (6.0 + fill * 16.0))), 0.0, 1.0);
}
""", {"color": _v(color)})

## Scorch mark with glowing cracks left by a slam (quad on the floor); `heat` 1..0 cools it, `fade` removes it.
static func scorch() -> ShaderMaterial:
	return _sm("""shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform float heat = 1.0;
uniform float fade = 1.0;
""" + NOISE + """
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float ray = abs(cd_noise(vec2(ang * 3.0, r * 1.2)) - 0.5);
	float crack = (1.0 - smoothstep(0.0, 0.05, ray)) * (1.0 - smoothstep(0.2, 0.95, r));
	float soot = (1.0 - smoothstep(0.25, 0.95, r + cd_noise(p * 5.0) * 0.25)) * 0.75;
	vec3 hot = mix(vec3(1.0, 0.25, 0.02), vec3(1.0, 0.8, 0.4), heat) * crack * heat * 3.0;
	ALBEDO = hot + vec3(0.01);
	ALPHA = clamp(max(soot, crack) * fade, 0.0, 1.0);
}
""")

## Dusty light shaft for an upright quad under a roof hole (UV.y 0 = top).
static func shaft(color: Color = Color(0.75, 0.82, 0.95), power: float = 0.35) -> ShaderMaterial:
	return _sm("""shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 color = vec3(0.75, 0.82, 0.95);
uniform float power = 0.35;
""" + NOISE + """
void fragment() {
	float x = 1.0 - abs(UV.x - 0.5) * 2.0;
	float dust = 0.6 + 0.4 * cd_noise(vec2(UV.x * 5.0 + TIME * 0.05, UV.y * 3.0 - TIME * 0.12));
	float a = smoothstep(0.0, 0.7, x) * (1.0 - UV.y * 0.8) * smoothstep(0.0, 0.08, UV.y) * dust;
	ALBEDO = color * power;
	ALPHA = clamp(a, 0.0, 1.0);
}
""", {"color": _v(color), "power": power})

## Soft round sprite for particles. additive = fire / sparks / embers, otherwise alpha-blended smoke and steam.
static func sprite(additive: bool, streak: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.disable_receive_shadows = true
	if not streak:
		m.albedo_texture = _soft_dot()
	return m

static var _dot: GradientTexture2D

static func _soft_dot() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(0.5, 0.0)
		_dot.width = 64
		_dot.height = 64
	return _dot

## Smoke-choked overcast sky seen through the torn roof: pale grey cloud deck, darker smoke banks, an ember tint low down.
static func sky() -> ShaderMaterial:
	return _sm("""shader_type sky;
uniform vec3 high = vec3(0.42, 0.47, 0.54);
uniform vec3 low = vec3(0.30, 0.25, 0.22);
uniform vec3 smoke = vec3(0.07, 0.07, 0.08);
""" + NOISE + """
void sky() {
	vec3 d = normalize(EYEDIR);
	vec2 uv = d.xz / max(d.y + 0.25, 0.08);
	float c = cd_fbm(uv * 0.9 + TIME * 0.01);
	float s = cd_fbm(uv * 0.5 + vec2(4.0, TIME * 0.02));
	vec3 col = mix(low, high, smoothstep(-0.1, 0.6, d.y));
	col *= 0.7 + 0.6 * c;
	col = mix(col, smoke, smoothstep(0.45, 0.8, s) * 0.8);
	COLOR = col;
}
""")
