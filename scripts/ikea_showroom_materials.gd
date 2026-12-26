extends RefCounted
## Materials for the IKEA / Showroom Car (ikea_car_1). Built once per car load, all procedural: shaders for the big surfaces
## (polished concrete with saw-cut joints, scuffs and hairline cracks; painted block wall; ribbed metal wall panels; corrugated roof
## deck; worn floor paint; hazard stripes; frosted, snow-rimmed skylights and windows; cardboard flat-pack boxes with tape, flap seams,
## shipping labels and shrink-wrap) and generated textures for wood planks, fabric, plaster and slotted rack uprights.
## Colours are sRGB like StandardMaterial3D's (shader colour uniforms use source_color).

const COMMON := """
float hash12(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) { float s = 0.0; float a = 0.5; for (int i = 0; i < 5; i++) { s += a * vnoise(p); p = p * 2.03 + vec2(17.1, 9.3); a *= 0.5; } return s; }
"""

const WORLD_VARYINGS := """
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
"""

const CONCRETE := """
uniform vec3 tint : source_color = vec3(0.62, 0.62, 0.6);
uniform float joint = 4.0;
void fragment() {
	vec2 p = wp.xz;
	float big = fbm(p * 0.09);
	float mid = fbm(p * 0.55 + 3.1);
	float fine = vnoise(p * 7.0);
	vec3 col = tint * (0.8 + 0.22 * big + 0.12 * mid + 0.05 * fine);
	float sp = hash12(floor(p * 70.0));
	col *= 1.0 - 0.1 * step(0.95, sp) + 0.07 * step(sp, 0.03);
	float scuff = smoothstep(0.6, 0.8, fbm(vec2(p.x * 2.2, p.y * 0.06) + 7.0));
	col *= 1.0 - 0.1 * scuff;
	float stain = smoothstep(0.6, 0.76, fbm(p * 0.22 + 21.0));
	col *= 1.0 - 0.13 * stain;
	float aa = fwidth(p.x) + fwidth(p.y);
	float cn = fbm(p * 0.45 + 40.0);
	float crack = (1.0 - smoothstep(0.0, 0.01 + aa * 0.5, abs(cn - 0.5))) * smoothstep(0.56, 0.7, fbm(p * 0.12 + 5.0));
	col *= 1.0 - 0.4 * crack;
	vec2 g = abs(fract(p / joint + 0.5) - 0.5) * joint;
	float j = 1.0 - smoothstep(0.004, 0.016 + aa, min(g.x, g.y));
	col *= 1.0 - 0.5 * j;
	ALBEDO = col;
	ROUGHNESS = clamp(0.16 + 0.26 * mid + 0.2 * scuff + 0.45 * j + 0.2 * stain, 0.08, 0.92);
	SPECULAR = 0.5;
}
"""

const PAINT := """
uniform vec3 color : source_color = vec3(0.92, 0.92, 0.9);
uniform float wear = 0.3;
void fragment() {
	float n = fbm(wp.xz * 3.5) * 0.7 + vnoise(wp.xz * 28.0) * 0.3;
	ALBEDO = color * (0.86 + 0.14 * n);
	ROUGHNESS = 0.5;
	ALPHA = smoothstep(wear - 0.05, wear + 0.06, n);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
"""

const BLOCK_WALL := """
uniform vec3 paint : source_color = vec3(0.66, 0.67, 0.66);
void fragment() {
	float u = abs(wn.x) > 0.5 ? wp.z : wp.x;
	float v = wp.y;
	float row = floor(v / 0.2);
	float uu = u / 0.4 + 0.5 * mod(row, 2.0);
	vec2 f = vec2(fract(uu) * 0.4, fract(v / 0.2) * 0.2);
	float m = min(min(f.x, 0.4 - f.x), min(f.y, 0.2 - f.y));
	float aa = fwidth(u) + fwidth(v);
	float mortar = 1.0 - smoothstep(0.003, 0.01 + aa, m);
	float blockv = hash12(vec2(floor(uu), row)) * 0.06;
	vec3 col = paint * (0.9 + blockv + 0.1 * fbm(vec2(u, v) * 3.0));
	col *= 1.0 - 0.16 * mortar;
	float grime = (1.0 - smoothstep(0.0, 1.3, v)) * (0.25 + 0.3 * fbm(vec2(u * 0.7, v * 2.0)));
	col *= 1.0 - 0.45 * grime;
	float drip = smoothstep(0.7, 0.86, fbm(vec2(u * 1.3, v * 0.15) + 11.0));
	col *= 1.0 - 0.14 * drip;
	ALBEDO = col;
	ROUGHNESS = 0.84 + 0.1 * mortar;
}
"""

const SIDING := """
uniform vec3 paint : source_color = vec3(0.6, 0.63, 0.66);
uniform float pitch = 0.333;
void fragment() {
	float u = abs(wn.x) > 0.5 ? wp.z : wp.x;
	float r = fract(u / pitch);
	float aa = fwidth(u) / pitch;
	float groove = 1.0 - smoothstep(0.0, 0.03 + aa, min(r, 1.0 - r));
	float rib = smoothstep(0.1, 0.16 + aa, r) * (1.0 - smoothstep(0.34, 0.4 + aa, r));
	vec3 col = paint * (0.86 + 0.12 * rib + 0.08 * fbm(vec2(u * 0.5, wp.y * 0.3)));
	col *= 1.0 - 0.35 * groove;
	float streak = smoothstep(0.64, 0.86, fbm(vec2(u * 2.0, wp.y * 0.08) + 3.0));
	col *= 1.0 - 0.14 * streak;
	ALBEDO = col;
	METALLIC = 0.4;
	ROUGHNESS = 0.48 + 0.2 * streak;
}
"""

const ROOF := """
uniform vec3 paint : source_color = vec3(0.42, 0.44, 0.46);
void fragment() {
	float r = fract(wp.z / 0.2);
	float aa = fwidth(wp.z) / 0.2;
	float ridge = 0.5 + 0.5 * sin(r * 6.2831);
	vec3 col = paint * (0.75 + 0.3 * ridge) * (0.9 + 0.15 * fbm(wp.xz * 0.4));
	col = mix(col, paint * 0.9, clamp(aa * 2.0, 0.0, 1.0));
	float rust = smoothstep(0.68, 0.85, fbm(wp.xz * 0.3 + 2.0));
	col = mix(col, vec3(0.36, 0.25, 0.18), rust * 0.35);
	ALBEDO = col;
	METALLIC = 0.5;
	ROUGHNESS = 0.55;
}
"""

const HAZARD := """
void fragment() {
	float s = step(0.5, fract((wp.x + wp.z + wp.y) * 2.2));
	vec3 col = mix(vec3(0.05, 0.05, 0.05), vec3(0.95, 0.72, 0.06), s);
	col *= 0.85 + 0.2 * fbm(wp.xz * 4.0 + wp.y);
	float chip = smoothstep(0.66, 0.74, fbm(wp.xz * 6.0 + wp.y * 3.0));
	col = mix(col, vec3(0.45, 0.45, 0.44), chip * 0.6);
	ALBEDO = col;
	ROUGHNESS = 0.6;
}
"""

## Frosted wired glass lit by the snowy sky. `snow_all` 1 = snow drifted against every edge (roof skylight), 0 = only the sill (window).
const FROST := """
shader_type spatial;
render_mode unshaded, cull_disabled;
""" + COMMON + """
uniform vec3 sky : source_color = vec3(0.86, 0.92, 1.0);
uniform float energy = 2.0;
uniform vec2 size = vec2(4.0, 2.4);
uniform float snow_all = 1.0;
void fragment() {
	vec2 m = (UV - 0.5) * size;
	float e_all = min(size.x * 0.5 - abs(m.x), size.y * 0.5 - abs(m.y));
	float e_sill = size.y * 0.5 - m.y;
	float e = mix(e_sill, e_all, snow_all);
	float frost = fbm(m * 3.0);
	float crystals = smoothstep(0.55, 0.9, fbm(m * 14.0 + 5.0));
	float snow = 1.0 - smoothstep(0.04, 0.2 + 0.3 * fbm(m * 2.0 + 9.0), e);
	vec3 col = sky * energy * (0.72 + 0.38 * frost) * (1.0 - 0.2 * crystals);
	vec2 grid = abs(fract(m / 0.6 + 0.5) - 0.5);
	col *= 1.0 - 0.22 * (1.0 - smoothstep(0.0, 0.012, min(grid.x, grid.y)));
	col = mix(col, vec3(0.96, 0.98, 1.0) * 1.15, snow);
	ALBEDO = col;
}
"""

## Cardboard flat-pack boxes for MultiMeshes of a unit BoxMesh. INSTANCE_CUSTOM = (size x, size y, size z, seed 0..1).
const CARDBOARD := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
""" + COMMON + """
varying vec3 lp;
varying vec3 ln;
varying flat vec4 cust;
void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	cust = INSTANCE_CUSTOM;
}
void fragment() {
	vec3 s = max(cust.xyz, vec3(0.05));
	float sd = cust.w;
	vec3 a = abs(ln);
	vec2 m;
	vec2 fs;
	float top = 0.0;
	float xface = 0.0;
	float zface = 0.0;
	if (a.y > 0.5) { m = lp.xz * s.xz; fs = s.xz; top = 1.0; }
	else if (a.x > 0.5) { m = vec2(lp.z * s.z, lp.y * s.y); fs = s.zy; xface = 1.0; }
	else { m = vec2(lp.x * s.x, lp.y * s.y); fs = s.xy; zface = 1.0; }
	float h1 = fract(sd * 13.7);
	float h2 = fract(sd * 71.3);
	float h3 = fract(sd * 157.1);
	vec3 board = mix(vec3(0.6, 0.44, 0.27), vec3(0.75, 0.59, 0.4), h1);
	vec2 q0 = m + sd * 37.0;
	vec3 col = board * (0.9 + vnoise(q0 * vec2(90.0, 12.0)) * 0.06 + fbm(q0 * 6.0) * 0.1);
	float rough = 0.88;
	float e = min(fs.x * 0.5 - abs(m.x), fs.y * 0.5 - abs(m.y));
	col *= mix(0.7, 1.0, smoothstep(0.0, 0.03, e));
	vec3 tape_col = vec3(0.8, 0.62, 0.4);
	if (top > 0.5) {
		col *= 1.0 - 0.4 * (1.0 - smoothstep(0.0015, 0.004, abs(m.y)));
		float tape = step(abs(m.y), 0.026);
		col = mix(col, tape_col * (0.94 + 0.1 * vnoise(m * 30.0)), tape * 0.85);
		rough = mix(rough, 0.3, tape);
	}
	if (xface > 0.5) {
		float tape = step(abs(m.x), 0.026) * step(fs.y * 0.5 - 0.07, m.y);
		col = mix(col, tape_col, tape * 0.85);
		rough = mix(rough, 0.3, tape);
	}
	if (zface > 0.5) {
		col *= 1.0 - 0.25 * (1.0 - smoothstep(0.002, 0.006, abs(m.y - (fs.y * 0.5 - 0.006))));
		float face_side = ln.z > 0.0 ? 1.0 : -1.0;
		float label_side = h3 > 0.5 ? 1.0 : -1.0;
		if (h2 > 0.2 && face_side == label_side) {
			vec2 lc = vec2((h3 - 0.5) * fs.x * 0.45, -fs.y * 0.06);
			vec2 lsz = vec2(min(0.17, fs.x * 0.36), min(0.11, fs.y * 0.32));
			vec2 q = m - lc;
			float lab = step(abs(q.x), lsz.x * 0.5) * step(abs(q.y), lsz.y * 0.5);
			float bars = step(0.5, hash12(vec2(floor((q.x + 1.0) * 260.0), sd * 91.0))) * step(abs(q.y + lsz.y * 0.22), lsz.y * 0.15) * step(abs(q.x), lsz.x * 0.4);
			float lines = step(0.55, fract(q.y * 70.0)) * step(lsz.y * 0.02, q.y) * step(q.y, lsz.y * 0.38) * step(abs(q.x + lsz.x * 0.08), lsz.x * 0.32);
			vec3 lcol = vec3(0.94, 0.93, 0.89) * (1.0 - 0.85 * bars - 0.45 * lines);
			col = mix(col, lcol, lab);
			rough = mix(rough, 0.62, lab);
		} else if (h2 > 0.45) {
			vec2 q = m - vec2(-fs.x * 0.3, fs.y * 0.22);
			float stem = step(abs(q.x), 0.006) * step(abs(q.y), 0.03);
			float head = step(abs(q.x), 0.022 - (q.y - 0.03) * 0.8) * step(0.03, q.y) * step(q.y, 0.055);
			float stem2 = step(abs(q.x - 0.06), 0.006) * step(abs(q.y), 0.03);
			float head2 = step(abs(q.x - 0.06), 0.022 - (q.y - 0.03) * 0.8) * step(0.03, q.y) * step(q.y, 0.055);
			col *= 1.0 - 0.6 * clamp(stem + head + stem2 + head2, 0.0, 1.0);
		}
	}
	if (h2 > 0.87) {
		float wr = fbm(m * 9.0 + sd * 10.0);
		col = mix(col, vec3(0.86, 0.88, 0.9) * (0.82 + 0.22 * wr), 0.74);
		rough = 0.2 + 0.25 * wr;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
}
"""

var concrete: ShaderMaterial
var paint_white: ShaderMaterial
var paint_yellow: ShaderMaterial
var block_wall: ShaderMaterial
var siding: ShaderMaterial
var roof: ShaderMaterial
var hazard: ShaderMaterial
var cardboard: ShaderMaterial
var plaster: StandardMaterial3D
var plaster_warm: StandardMaterial3D
var oak_floor: StandardMaterial3D
var birch: StandardMaterial3D
var walnut: StandardMaterial3D
var pine: StandardMaterial3D
var white_trim: StandardMaterial3D
var steel_dark: StandardMaterial3D
var rack_upright: StandardMaterial3D
var rack_beam: StandardMaterial3D
var galvanized: StandardMaterial3D
var chrome: StandardMaterial3D
var brass: StandardMaterial3D
var safety_yellow: StandardMaterial3D
var sign_yellow: StandardMaterial3D
var sign_black: StandardMaterial3D
var rubber: StandardMaterial3D
var glass: StandardMaterial3D
var snow: StandardMaterial3D
var ice: StandardMaterial3D
var sprinkler_red: StandardMaterial3D
var rope_blue: StandardMaterial3D
var counter_white: StandardMaterial3D
var screen_dark: StandardMaterial3D
var lamp_shade: StandardMaterial3D
var bulb: StandardMaterial3D
var exit_green: StandardMaterial3D
var light_red: StandardMaterial3D
var light_green: StandardMaterial3D
var placard_paper: StandardMaterial3D
var tag_red: StandardMaterial3D
var tag_yellow: StandardMaterial3D
var tile_white: StandardMaterial3D
var _cloth_tex: NoiseTexture2D
var _shaders: Dictionary = {}

func _init() -> void:
	concrete = _world_mat("concrete", CONCRETE)
	paint_white = _world_mat("paint", PAINT, {"color": Color(0.93, 0.93, 0.9), "wear": 0.3})
	paint_yellow = _world_mat("paint", PAINT, {"color": Color(0.98, 0.78, 0.08), "wear": 0.24})
	block_wall = _world_mat("block", BLOCK_WALL)
	siding = _world_mat("siding", SIDING)
	roof = _world_mat("roof", ROOF)
	hazard = _world_mat("hazard", HAZARD)
	cardboard = ShaderMaterial.new()
	cardboard.shader = _shader("cardboard", CARDBOARD)
	plaster = _tex_mat(_noise_tex(0.05, 0.9), Color(0.93, 0.91, 0.86), 0.86, 0.0, 0.4)
	plaster_warm = _tex_mat(_noise_tex(0.05, 0.9), Color(0.95, 0.9, 0.8), 0.86, 0.0, 0.4)
	oak_floor = _tex_mat(plank_tex(Color(0.72, 0.53, 0.33), 32, 4242), Color(1, 1, 1), 0.48, 0.0, 0.55)
	birch = _tex_mat(plank_tex(Color(0.88, 0.72, 0.5), 32, 77), Color(1, 1, 1), 0.55, 0.0, 0.7)
	walnut = _tex_mat(plank_tex(Color(0.5, 0.33, 0.2), 32, 91), Color(1, 1, 1), 0.5, 0.0, 0.7)
	pine = _tex_mat(plank_tex(Color(0.78, 0.64, 0.44), 48, 515), Color(1, 1, 1), 0.85, 0.0, 1.2)
	white_trim = std(Color(0.93, 0.93, 0.9), 0.45, 0.0)
	steel_dark = std(Color(0.2, 0.22, 0.25), 0.45, 0.75)
	rack_upright = _tex_mat(_slot_tex(), Color(0.27, 0.35, 0.47), 0.42, 0.55, 10.0)
	rack_beam = std(Color(0.33, 0.4, 0.5), 0.4, 0.6)
	galvanized = _tex_mat(_noise_tex(0.2, 0.75), Color(0.72, 0.74, 0.76), 0.38, 0.85, 1.0)
	chrome = std(Color(0.8, 0.82, 0.84), 0.18, 1.0)
	brass = std(Color(0.8, 0.6, 0.25), 0.35, 0.85)
	safety_yellow = std(Color(0.98, 0.76, 0.06), 0.5, 0.1)
	sign_yellow = std(Color(0.99, 0.8, 0.12), 0.42, 0.0)
	sign_yellow.emission_enabled = true
	sign_yellow.emission = Color(1.0, 0.78, 0.15)
	sign_yellow.emission_energy_multiplier = 0.25
	sign_black = std(Color(0.06, 0.06, 0.06), 0.6, 0.0)
	rubber = std(Color(0.07, 0.07, 0.075), 0.75, 0.0)
	glass = std(Color(0.62, 0.74, 0.8), 0.06, 0.0)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color.a = 0.28
	snow = _tex_mat(_noise_tex(0.4, 0.82), Color(0.97, 0.98, 1.0), 0.75, 0.0, 2.0)
	snow.emission_enabled = true
	snow.emission = Color(0.75, 0.82, 0.95)
	snow.emission_energy_multiplier = 0.35
	ice = std(Color(0.8, 0.9, 1.0), 0.08, 0.0)
	ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ice.albedo_color.a = 0.6
	ice.emission_enabled = true
	ice.emission = Color(0.6, 0.78, 1.0)
	ice.emission_energy_multiplier = 0.5
	sprinkler_red = std(Color(0.7, 0.1, 0.08), 0.5, 0.3)
	rope_blue = std(Color(0.12, 0.2, 0.55), 0.7, 0.0)
	counter_white = std(Color(0.86, 0.87, 0.86), 0.4, 0.05)
	screen_dark = std(Color(0.04, 0.05, 0.06), 0.15, 0.2)
	lamp_shade = std(Color(0.18, 0.19, 0.2), 0.4, 0.8)
	bulb = glow(Color(1.0, 0.92, 0.75), Color(1.0, 0.97, 0.9), 4.0)
	exit_green = glow(Color(0.2, 1.0, 0.45), Color(0.3, 0.95, 0.5), 3.0)
	light_red = glow(Color(1.0, 0.1, 0.08), Color(1.0, 0.2, 0.15), 3.0)
	light_green = glow(Color(0.15, 1.0, 0.3), Color(0.3, 1.0, 0.4), 3.0)
	placard_paper = std(Color(0.96, 0.95, 0.92), 0.85, 0.0)
	tag_red = std(Color(0.82, 0.12, 0.1), 0.6, 0.0)
	tag_yellow = std(Color(0.98, 0.82, 0.15), 0.6, 0.0)
	tile_white = _tex_mat(_tile_tex(), Color(1, 1, 1), 0.25, 0.0, 3.3)

# ---------------------------------------------------------------- builders

func std(col: Color, rough: float = 0.6, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func glow(col: Color, base: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = base
	m.roughness = 0.5
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m

func cloth(col: Color) -> StandardMaterial3D:
	if _cloth_tex == null:
		_cloth_tex = _noise_tex(0.25, 0.78)
	return _tex_mat(_cloth_tex, col, 0.95, 0.0, 2.5)

## A new skylight / window pane material (its own uniforms: size in metres, snow on all edges or only the sill).
func frost(size: Vector2, snow_all: bool, energy: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader("frost", FROST)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("snow_all", 1.0 if snow_all else 0.0)
	m.set_shader_parameter("energy", energy)
	return m

func _shader(key: String, code: String) -> Shader:
	if not _shaders.has(key):
		var sh := Shader.new()
		sh.code = code
		_shaders[key] = sh
	return _shaders[key]

func _world_mat(key: String, body: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var cull := "cull_disabled" if key == "paint" else "cull_back"
	m.shader = _shader(key, "shader_type spatial;\nrender_mode blend_mix, depth_draw_opaque, %s;\n" % cull + COMMON + WORLD_VARYINGS + body)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

func _tex_mat(tex: Texture2D, tint: Color, rough: float, metal: float, tile: float) -> StandardMaterial3D:
	var m := std(tint, rough, metal)
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * tile
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func plank_tex(base: Color, plank_px: int, seed_v: int) -> ImageTexture:
	var w := 256
	var img := Image.create_empty(w, w, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var planks := int(w / plank_px)
	for p in planks:
		var tint := rng.randf_range(0.86, 1.1)
		var off := rng.randf() * 40.0
		var joint := rng.randi_range(40, 220)
		for y in w:
			var seg := 1.0 if y < joint else 0.94
			for x in plank_px:
				var grain := 0.5 + 0.5 * sin(float(x) * 0.5 + sin((float(y) + off) * 0.05) * 2.2 + float(p) * 1.7)
				var g := (0.84 + 0.16 * grain) * tint * seg
				if x == 0 or x == plank_px - 1 or y == joint or y == joint + 1:
					g *= 0.5
				img.set_pixel(p * plank_px + x, y, Color(clampf(base.r * g, 0.0, 1.0), clampf(base.g * g, 0.0, 1.0), clampf(base.b * g, 0.0, 1.0)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _noise_tex(freq: float, lo: float) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = 3
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(lo, lo, lo), Color(1.0, 1.0, 1.0)])
	ramp.offsets = PackedFloat32Array([0.2, 0.9])
	var t := NoiseTexture2D.new()
	t.noise = n
	t.color_ramp = ramp
	t.seamless = true
	t.width = 256
	t.height = 256
	return t

## Pallet-rack upright: painted steel with a column of teardrop slots (one tile = 10 cm).
func _slot_tex() -> ImageTexture:
	var img := Image.create_empty(32, 32, false, Image.FORMAT_RGB8)
	img.fill(Color(1, 1, 1))
	for y in range(6, 24):
		var half := 3 if y < 18 else 2
		for x in range(16 - half, 16 + half):
			img.set_pixel(x, y, Color(0.12, 0.12, 0.14))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## Kitchen backsplash: white metro tiles with grey grout (one tile = 30 cm).
func _tile_tex() -> ImageTexture:
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var row := y / 16
			var xx := (x + (16 if row % 2 == 1 else 0)) % 32
			var grout := xx == 0 or y % 16 == 0
			var v := 0.93 + 0.04 * sin(float(x) * 0.2 + float(y) * 0.13)
			img.set_pixel(x, y, Color(0.62, 0.62, 0.6) if grout else Color(v, v, v * 0.98))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
