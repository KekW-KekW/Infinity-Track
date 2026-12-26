extends RefCounted
## Shared "techno" wall / floor / ceiling surface textures for the Trial car (level_plane_1) and the
## Ocean car (ocean_car_1). Static helpers only: each car calls apply_trial() / apply_ocean() once from
## its _ready, passing its exported Techno Surfaces values. Surfaces fall back to the cars' original
## procedural materials if a texture file is missing.

const WALL_PATHS := ["res://assets/Environment/techno wall.jpg", "res://assets/Environment/techno wall.png"]
# The delivered floor image is named "techno fall.jpg" (typo for "floor"); both spellings are accepted.
const FLOOR_PATHS := [
	"res://assets/Environment/techno floor.jpg", "res://assets/Environment/techno floor.png",
	"res://assets/Environment/techno fall.jpg",
]
const CEILING_PATHS := ["res://assets/Environment/techno ceiling.jpg", "res://assets/Environment/techno ceiling.png"]

## Dim cool emission tint (the scenes have glow/bloom on: a white emission washes everything out).
const EMISSION_TINT := Color(0.16, 0.2, 0.26)

const CORRIDOR_HALF_WIDTH := 13.0 # doubled tutorial car (was 6.5)
const Z_MIN := -73.0 # doubled tutorial car (was -27.7)
const Z_MAX := 17.6

static func load_tex(paths: Array) -> Texture2D:
	for p in paths:
		if ResourceLoader.exists(p):
			var t := load(p) as Texture2D
			if t != null:
				return t
	return null

static func _triplanar_mat(tex: Texture2D, tile: float, tint: Color, rough: float, neon: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = 0.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * tile
	m.texture_repeat = true
	m.emission_enabled = true
	m.emission = EMISSION_TINT
	m.emission_texture = tex
	m.emission_energy_multiplier = neon
	return m

## Textured deck shader. mode 0 = plain, 1 = trial car (cyan centre guide strip), 2 = ocean (caustics).
static func _floor_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform sampler2D floor_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float tile = 0.2;
uniform vec3 tint = vec3(0.6, 0.65, 0.7);
uniform vec3 emis_tint = vec3(0.16, 0.2, 0.26);
uniform float neon = 1.0;
uniform int mode = 0;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 tex = texture(floor_tex, wpos.xz * tile).rgb;
	vec3 em = emis_tint * tex * neon;
	if (mode == 1) {
		float lane = (1.0 - smoothstep(0.05, 0.11, abs(wpos.x))) * step(-24.2, wpos.z) * step(wpos.z, 13.0);
		float dash = step(0.35, fract(wpos.z * 0.35));
		em += vec3(0.14, 0.85, 1.0) * lane * dash * 0.45;
	} else if (mode == 2) {
		vec2 p = wpos.xz * 0.9;
		float t = TIME * 0.5;
		float a = sin(p.x * 2.1 + t + sin(p.y * 1.7 - t));
		float b = sin(p.y * 2.3 - t * 1.2 + sin(p.x * 1.9 + t));
		float c = 1.0 - abs(a + b) * 0.5;
		float caustic = pow(clamp(c, 0.0, 1.0), 8.0);
		em += vec3(0.25, 0.85, 1.0) * caustic * 0.9;
	}
	ALBEDO = tex * tint;
	ROUGHNESS = 0.8;
	METALLIC = 0.0;
	EMISSION = em;
}
"""
	return sh

static func _floor_mat(tex: Texture2D, tile: float, tint: Color, neon: float, mode: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _floor_shader()
	m.set_shader_parameter("floor_tex", tex)
	m.set_shader_parameter("tile", tile)
	m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("emis_tint", Vector3(EMISSION_TINT.r, EMISSION_TINT.g, EMISSION_TINT.b))
	m.set_shader_parameter("neon", neon)
	m.set_shader_parameter("mode", mode)
	return m

static func _mesh_instances(node: Node, out: Array) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		_mesh_instances(c, out)

## Single-sided overhead panel facing down (invisible from above, so a camera that rises over it is not blocked).
static func _add_ceiling_panel(parent: Node, mat: Material, y: float, size: Vector2, zc: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "TechnoCeiling"
	var pm := PlaneMesh.new()
	pm.size = size
	pm.material = mat
	mi.mesh = pm
	mi.rotation.x = PI # normal points down
	mi.position = Vector3(0.0, y, zc)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

# ---------------------------------------------------------------- Trial car (level_plane_1)

static func apply_trial(level: Node3D, wall_tile: float, floor_tile: float, ceiling_tile: float, neon: float) -> void:
	var wall_tex := load_tex(WALL_PATHS)
	var floor_tex := load_tex(FLOOR_PATHS)
	var ceil_tex := load_tex(CEILING_PATHS)
	if wall_tex != null:
		var walls := level.find_child("TrialCarWalls", true, false) # built under TutorialManager
		if walls != null:
			var wm := _triplanar_mat(wall_tex, wall_tile, Color(0.5, 0.55, 0.62), 0.7, neon)
			var meshes: Array = []
			_mesh_instances(walls, meshes)
			for mi in meshes:
				var m := mi as MeshInstance3D
				# Only the solid wall panels (their parent is a StaticBody); neon strips stay unshaded.
				if m.get_parent() is StaticBody3D:
					m.material_override = wm
	if floor_tex != null:
		var gmi := level.get_node_or_null("Ground/MeshInstance3D") as MeshInstance3D
		if gmi != null:
			gmi.material_override = _floor_mat(floor_tex, floor_tile, Color(0.6, 0.65, 0.72), neon, 1)
	if ceil_tex != null:
		var cm := _triplanar_mat(ceil_tex, ceiling_tile, Color(0.36, 0.4, 0.46), 0.7, neon)
		_add_ceiling_panel(level, cm, 7.0, Vector2(CORRIDOR_HALF_WIDTH * 2.0 + 6.0, Z_MAX - Z_MIN + 6.0), (Z_MAX + Z_MIN) * 0.5)

# ---------------------------------------------------------------- Ocean car (ocean_car_1)

static func apply_ocean(car: Node3D, wall_tile: float, floor_tile: float, ceiling_tile: float, neon: float) -> void:
	var world := car.get_node_or_null("OceanCarWorld")
	if world == null:
		return
	var wall_tex := load_tex(WALL_PATHS)
	var floor_tex := load_tex(FLOOR_PATHS)
	var ceil_tex := load_tex(CEILING_PATHS)
	var wm: StandardMaterial3D = null
	var cm: StandardMaterial3D = null
	if wall_tex != null:
		# Teal tint keeps the flooded-car mood.
		wm = _triplanar_mat(wall_tex, wall_tile, Color(0.36, 0.54, 0.62), 0.6, neon)
	if ceil_tex != null:
		cm = _triplanar_mat(ceil_tex, ceiling_tile, Color(0.36, 0.54, 0.62), 0.6, neon)
	if wm != null or cm != null:
		# The shell boxes (side/end walls and the sealed ceiling) are the solid BoxMesh bodies at least
		# 5 m tall or a thin slab; rocks (small boxes), pillars (cylinders) and ribs (not solid) are skipped.
		for child in world.get_children():
			if not (child is StaticBody3D):
				continue
			for g in child.get_children():
				var mi := g as MeshInstance3D
				if mi == null or not (mi.mesh is BoxMesh):
					continue
				var sz: Vector3 = (mi.mesh as BoxMesh).size
				if sz.y >= 5.0 and wm != null:
					mi.material_override = wm
				elif sz.y < 1.0 and maxf(sz.x, sz.z) > 10.0 and cm != null:
					mi.material_override = cm
	if floor_tex != null:
		var gmi: MeshInstance3D = null
		var ground := world.get_node_or_null("Ground")
		if ground != null:
			for g in ground.get_children():
				if g is MeshInstance3D:
					gmi = g
		if gmi != null:
			gmi.material_override = _floor_mat(floor_tex, floor_tile, Color(0.36, 0.54, 0.62), neon, 2)

# ---------------------------------------------------------------- Reactor car (reactor_car_1) detail materials
# Procedural (no texture files): layered plate metal, hazard stripes, floor grate, flowing coolant, energy shield,
# console screens, pressure gauges and warning decals. Materials with a "heat" uniform follow the Overload (0..1).

static var _reactor_shaders: Dictionary = {}

const _REACTOR_NOISE := """
float rhash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float rnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(rhash(i), rhash(i + vec2(1.0, 0.0)), f.x), mix(rhash(i + vec2(0.0, 1.0)), rhash(i + vec2(1.0, 1.0)), f.x), f.y);
}
"""

static func _reactor_shader(key: String, code: String) -> Shader:
	if not _reactor_shaders.has(key):
		var sh := Shader.new()
		sh.code = code
		_reactor_shaders[key] = sh
	return _reactor_shaders[key]

static func _reactor_mat(key: String, code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _reactor_shader(key, code)
	return m

## Plain PBR metal (pipes, copper coils, cable jackets).
static func reactor_metal(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

## Unshaded glow (lamp lenses, button caps, coil glow). Its albedo_color can be tweened.
static func reactor_glow(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m

## Bolted plate metal: panel seams, rivets, brushed grain, worn bright edges and floor-level grime (world-space triplanar).
static func reactor_plate(base: Color, edge: Color, panel: float, rough: float, metal: float) -> ShaderMaterial:
	var m := _reactor_mat("plate", """shader_type spatial;
uniform vec3 base_col : source_color = vec3(0.16, 0.18, 0.22);
uniform vec3 edge_col : source_color = vec3(0.45, 0.48, 0.52);
uniform float panel = 1.2;
uniform float rough = 0.45;
uniform float metal = 0.85;
uniform float wear = 0.55;
uniform float grime = 0.5;
varying vec3 wpos;
varying vec3 wnrm;
""" + _REACTOR_NOISE + """
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 an = abs(wnrm);
	vec2 uv = wpos.xy;
	if (an.x > an.y && an.x > an.z) {
		uv = wpos.zy;
	} else if (an.y > an.z) {
		uv = wpos.xz;
	}
	vec2 g = uv / panel;
	vec2 cell = floor(g);
	vec2 f = fract(g);
	float seam = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)) * panel;
	float groove = 1.0 - smoothstep(0.0, 0.016, seam);
	float tone = 0.82 + 0.36 * rhash(cell);
	float brushed = rnoise(vec2(uv.x * 90.0, uv.y * 3.0)) * 0.08;
	float blotch = rnoise(uv * 2.3) * 0.6 + rnoise(uv * 7.0) * 0.4;
	float worn = smoothstep(0.62, 0.9, blotch + (1.0 - smoothstep(0.02, 0.09, seam)) * 0.35) * wear;
	vec2 rp = (0.5 - abs(f - 0.5)) * panel;
	float rivet = 1.0 - smoothstep(0.014, 0.022, length(rp - vec2(0.07)));
	vec3 col = base_col * tone * (1.0 - brushed);
	col = mix(col, edge_col, worn);
	col = mix(col, base_col * 0.2, groove);
	col = mix(col, edge_col * 0.9, rivet * 0.8);
	float dirt = grime * (1.0 - smoothstep(0.0, 1.6, wpos.y)) * (0.4 + 0.6 * rnoise(uv * 4.0));
	col *= 1.0 - 0.55 * dirt;
	ALBEDO = col;
	METALLIC = metal * (1.0 - 0.6 * groove);
	ROUGHNESS = clamp(rough + brushed * 1.5 + dirt * 0.4 - worn * 0.12, 0.05, 1.0);
}
""")
	m.set_shader_parameter("base_col", Vector3(base.r, base.g, base.b))
	m.set_shader_parameter("edge_col", Vector3(edge.r, edge.g, edge.b))
	m.set_shader_parameter("panel", panel)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("metal", metal)
	return m

## Chipped yellow / black diagonal hazard stripes.
static func reactor_hazard() -> ShaderMaterial:
	return _reactor_mat("hazard", """shader_type spatial;
uniform float stripe = 0.28;
varying vec3 wpos;
varying vec3 wnrm;
""" + _REACTOR_NOISE + """
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 an = abs(wnrm);
	vec2 uv = wpos.xy;
	if (an.x > an.y && an.x > an.z) {
		uv = wpos.zy;
	} else if (an.y > an.z) {
		uv = wpos.xz;
	}
	float s = step(0.5, fract((uv.x + uv.y) / stripe));
	float chip = smoothstep(0.55, 0.75, rnoise(uv * 9.0) * 0.6 + rnoise(uv * 31.0) * 0.4);
	vec3 col = mix(vec3(0.035, 0.035, 0.04), vec3(0.95, 0.66, 0.05), s);
	col = mix(col, vec3(0.2, 0.2, 0.22), chip * 0.75);
	ALBEDO = col * (0.75 + 0.25 * rnoise(uv * 3.0));
	METALLIC = 0.35 + 0.5 * chip;
	ROUGHNESS = 0.6 - 0.2 * chip;
}
""")

## Steel bar grate with real see-through slots (alpha scissor), so the coolant channel shows underneath.
static func reactor_grate() -> ShaderMaterial:
	return _reactor_mat("grate", """shader_type spatial;
render_mode cull_disabled;
uniform float slot = 0.085;
uniform float cross_bar = 0.46;
varying vec3 wpos;
""" + _REACTOR_NOISE + """
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float fx = fract(wpos.x / slot);
	float fz = fract(wpos.z / cross_bar);
	float bar = step(fx, 0.42);
	float tie = step(fz, 0.12);
	float solid = max(bar, tie);
	float edge = max(bar * (1.0 - smoothstep(0.0, 0.12, min(fx, 0.42 - fx))), tie * (1.0 - smoothstep(0.0, 0.03, min(fz, 0.12 - fz))));
	vec3 col = mix(vec3(0.1, 0.11, 0.13), vec3(0.42, 0.44, 0.47), edge * 0.7 + 0.25 * rnoise(wpos.xz * 6.0));
	ALBEDO = col;
	METALLIC = 0.9;
	ROUGHNESS = 0.38;
	ALPHA = solid;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
""")

## Glowing reactor coolant that streams along the channel. heat 0 = cyan, 1 = molten orange and faster.
static func reactor_coolant() -> ShaderMaterial:
	return _reactor_mat("coolant", """shader_type spatial;
render_mode unshaded;
uniform float heat = 0.0;
uniform vec3 cold : source_color = vec3(0.08, 0.75, 1.0);
uniform vec3 hot : source_color = vec3(1.0, 0.3, 0.04);
uniform float flow = 0.5;
uniform float glow = 1.5;
varying vec3 wpos;
""" + _REACTOR_NOISE + """
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wpos.xz;
	float t = TIME * flow * (1.0 + heat * 2.0);
	float n = rnoise(vec2(p.x * 3.0, p.y * 1.2 - t * 2.0)) * 0.6 + rnoise(vec2(p.x * 7.0 + 3.0, p.y * 2.5 - t * 3.5)) * 0.4;
	float streak = n * n;
	float pulse = 0.75 + 0.25 * sin(p.y * 0.8 - t * 4.0);
	vec3 c = mix(cold, hot, heat);
	ALBEDO = c * (0.22 + glow * streak) * pulse;
}
""")

## Energy containment shield round the reactor core: additive fresnel shell with rising scan bands.
static func reactor_shield() -> ShaderMaterial:
	return _reactor_mat("shield", """shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform float heat = 0.0;
uniform vec3 cold : source_color = vec3(0.15, 0.8, 1.2);
uniform vec3 hot : source_color = vec3(1.3, 0.32, 0.08);
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	float scan = 0.5 + 0.5 * sin(wpos.y * 16.0 - TIME * (3.0 + heat * 7.0));
	float band = smoothstep(0.9, 1.0, fract(wpos.y * 1.6 - TIME * (0.35 + heat)));
	float seam = smoothstep(0.93, 1.0, fract((wpos.x + wpos.z) * 2.5));
	vec3 c = mix(cold, hot, heat);
	float a = 0.06 + fres * 0.55 + scan * 0.06 + band * 0.35 + seam * 0.12;
	ALBEDO = c * a * (1.0 + heat * 0.6);
	ALPHA = clamp(a, 0.0, 1.0);
}
""")

## Console screen (UV quad): bar graph or waveform read-out with scanlines; goes red and flashes with heat.
static func reactor_screen(pattern_seed: float) -> ShaderMaterial:
	var m := _reactor_mat("screen", """shader_type spatial;
render_mode unshaded;
uniform float heat = 0.0;
uniform float seed = 0.0;
""" + _REACTOR_NOISE + """
void fragment() {
	vec2 uv = UV;
	float t = TIME;
	float cols = 14.0;
	float ci = floor(uv.x * cols);
	float step_t = floor(t * 2.0);
	float h0 = rhash(vec2(ci * 1.7 + seed, step_t * 0.37));
	float h1 = rhash(vec2(ci * 1.7 + seed, (step_t + 1.0) * 0.37));
	float hgt = 0.2 + 0.65 * mix(h0, h1, fract(t * 2.0)) * (0.6 + 0.4 * heat);
	float bar = step(1.0 - uv.y, hgt) * step(0.18, fract(uv.x * cols));
	float wave = 1.0 - smoothstep(0.0, 0.035, abs((1.0 - uv.y) - (0.5 + 0.28 * sin(uv.x * 14.0 + t * 3.0 + seed) * (0.45 + 0.55 * heat))));
	float grid = max(step(0.96, fract(uv.x * 8.0)), step(0.94, fract(uv.y * 5.0))) * 0.12;
	float pat = mix(bar * 0.8, wave + grid, step(0.5, fract(seed * 0.37)));
	float line = 0.82 + 0.18 * sin(uv.y * 240.0);
	float border = 1.0 - smoothstep(0.0, 0.05, min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y)));
	vec3 c = mix(vec3(0.12, 0.95, 1.15), vec3(1.5, 0.28, 0.08), heat);
	float warn = heat * step(0.5, fract(t * 2.5));
	ALBEDO = c * (0.07 + pat) * line + c * border * (0.5 + warn);
}
""")
	m.set_shader_parameter("seed", pattern_seed)
	return m

## Pressure gauge dial (UV quad, round cut-out): ticks, red danger arc and a needle that climbs with heat.
static func reactor_gauge(needle_seed: float) -> ShaderMaterial:
	var m := _reactor_mat("gauge", """shader_type spatial;
render_mode unshaded;
uniform float heat = 0.0;
uniform float seed = 0.0;
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float ang = atan(p.y, p.x);
	float sweep = step(-0.9, ang) + step(ang, -2.25);
	float ring = smoothstep(0.68, 0.7, r) * (1.0 - smoothstep(0.84, 0.86, r));
	float tick = step(0.82, fract(ang / 6.28318 * 28.0)) * ring * clamp(sweep, 0.0, 1.0);
	float danger = step(-0.9, ang) * step(ang, 0.35) * smoothstep(0.74, 0.76, r) * (1.0 - smoothstep(0.84, 0.86, r));
	float level = clamp(0.3 + 0.08 * sin(TIME * 1.3 + seed * 5.0) + heat * (0.55 + 0.06 * sin(TIME * 17.0 + seed)), 0.0, 1.0);
	float na = mix(3.6, -0.6, level);
	vec2 d = vec2(cos(na), sin(na));
	float dl = length(p - d * clamp(dot(p, d), 0.0, 0.72));
	float needle = 1.0 - smoothstep(0.03, 0.055, dl);
	float hub = 1.0 - smoothstep(0.09, 0.11, r);
	float rim = smoothstep(0.9, 0.93, r);
	vec3 col = vec3(0.52, 0.55, 0.5);
	col = mix(col, vec3(0.05, 0.05, 0.06), tick);
	col = mix(col, vec3(0.85, 0.1, 0.06), danger);
	col = mix(col, vec3(0.95, 0.12, 0.05), needle);
	col = mix(col, vec3(0.08, 0.08, 0.09), hub);
	col = mix(col, vec3(0.22, 0.23, 0.25), rim);
	ALBEDO = col * (0.55 + 0.35 * heat);
}
""")
	m.set_shader_parameter("seed", needle_seed)
	return m

## Warning decal (UV quad, cut-out): black-bordered yellow triangle with an exclamation mark, scuffed.
static func reactor_decal() -> ShaderMaterial:
	return _reactor_mat("decal", """shader_type spatial;
""" + _REACTOR_NOISE + """
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float outer = step(-0.72, p.y) * step(abs(p.x), (0.88 - p.y) * 0.58);
	if (outer < 0.5) {
		discard;
	}
	float inner = step(-0.58, p.y) * step(abs(p.x), (0.62 - p.y) * 0.5);
	float mark = step(abs(p.x), 0.075) * step(-0.2, p.y) * step(p.y, 0.3);
	float dot_m = 1.0 - step(0.085, length(p - vec2(0.0, -0.38)));
	vec3 col = mix(vec3(0.03, 0.03, 0.035), vec3(0.95, 0.68, 0.05), inner);
	col = mix(col, vec3(0.03, 0.03, 0.035), max(mark, dot_m));
	float scuff = smoothstep(0.6, 0.8, rnoise(UV * 14.0));
	ALBEDO = mix(col, vec3(0.25, 0.25, 0.27), scuff * 0.6);
	ROUGHNESS = 0.7;
	METALLIC = 0.1;
}
""")
