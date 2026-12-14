extends RefCounted
## Cat Tree Car (cat_car_1) materials: wood floor, plush carpet, sisal, textiles, plaster, painted trim, plastics, ceramics, glass,
## litter, yarn and the yard outside the windows. Shaders live in res://assets/cat_car/shaders/. Textures are reused from other
## cars' folders (read only): biodome timber/sand, kart grass, biodome tree leaves and bark.

const SH := "res://assets/cat_car/shaders/"
const TEX_TIMBER := "res://assets/biodome/tex/timber_a.png"
const TEX_TIMBER_N := "res://assets/biodome/tex/timber_n.png"
const TEX_TIMBER_R := "res://assets/biodome/tex/timber_r.png"
const TEX_SAND := "res://assets/biodome/tex/sand_a.png"
const TEX_SAND_N := "res://assets/biodome/tex/sand_n.png"
const TEX_GRASS := "res://assets/kart/tex/grass_a.png"
const TEX_GRASS_N := "res://assets/kart/tex/grass_n.png"
const TEX_LEAVES := "res://assets/biodome/trees/Tree_Leaves.png"
const TEX_BARK := "res://assets/biodome/trees/Tree_Bark.jpg"

var floor_wood: ShaderMaterial
var carpet: ShaderMaterial
var carpet_light: ShaderMaterial
var carpet_dark: ShaderMaterial
var sisal_rope: ShaderMaterial
var sisal_mat: ShaderMaterial
var plaster: ShaderMaterial
var ceiling: ShaderMaterial
var wood_trim: StandardMaterial3D
var wood_beam: StandardMaterial3D
var wood_door: StandardMaterial3D
var wood_light: StandardMaterial3D
var paint_white: StandardMaterial3D
var glass: StandardMaterial3D
var brass: StandardMaterial3D
var plastic_grey: StandardMaterial3D
var plastic_white: StandardMaterial3D
var ceramic_blue: StandardMaterial3D
var ceramic_white: StandardMaterial3D
var steel: StandardMaterial3D
var kibble: StandardMaterial3D
var water: StandardMaterial3D
var litter: ShaderMaterial
var poop: StandardMaterial3D
var rug_jute: ShaderMaterial
var rug_grey: ShaderMaterial
var mat_coir: ShaderMaterial
var mat_rubber: ShaderMaterial
var canvas_cream: ShaderMaterial
var canvas_beige: ShaderMaterial
var fleece_tan: ShaderMaterial
var fleece_cream: ShaderMaterial
var fleece_grey: ShaderMaterial
var wicker: ShaderMaterial
var rope: StandardMaterial3D
var string_mat: StandardMaterial3D
var switch_plate: StandardMaterial3D
var exit_sign_red: StandardMaterial3D
var lamp_warm: StandardMaterial3D
var grass: StandardMaterial3D
var leaves: StandardMaterial3D
var hedge: StandardMaterial3D
var bark: StandardMaterial3D
var fence_wood: StandardMaterial3D
var siding_grey: ShaderMaterial
var siding_cream: ShaderMaterial
var roof: ShaderMaterial
var house_window: StandardMaterial3D
var stone: StandardMaterial3D
var mulch: StandardMaterial3D
var toy_cols: Array[StandardMaterial3D] = []
var flower_cols: Array[StandardMaterial3D] = []
var yarn: Dictionary = {}

var _tex_cache: Dictionary = {}

func _init() -> void:
	floor_wood = _shader("cat_wood_floor", {"grain_tex": _tex(TEX_TIMBER), "grain_nrm": _tex(TEX_TIMBER_N)})
	carpet = carpet_tint(Color(0.82, 0.72, 0.56), Color(0.64, 0.54, 0.4))
	carpet_light = carpet_tint(Color(0.88, 0.8, 0.66), Color(0.72, 0.63, 0.5))
	carpet_dark = carpet_tint(Color(0.66, 0.55, 0.41), Color(0.5, 0.41, 0.3))
	sisal_rope = _shader("cat_sisal", {"mode": 0})
	sisal_mat = _shader("cat_sisal", {"mode": 1})
	plaster = textile(7, Color(0.93, 0.9, 0.83), Color(0.85, 0.82, 0.75), 0.1, 0.92, 0.0)
	ceiling = textile(7, Color(0.95, 0.94, 0.9), Color(0.9, 0.88, 0.84), 0.1, 0.95, 0.0)
	wood_trim = _wood(Color(0.62, 0.42, 0.27), 0.5, 1.2)
	wood_beam = _wood(Color(0.55, 0.38, 0.25), 0.6, 0.7)
	wood_door = _wood(Color(0.5, 0.31, 0.18), 0.42, 0.9)
	wood_light = _wood(Color(0.78, 0.6, 0.42), 0.5, 1.4)
	paint_white = _std(Color(0.93, 0.93, 0.9), 0.35)
	glass = StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.85, 0.92, 0.95, 0.08)
	glass.roughness = 0.03
	glass.metallic_specular = 0.9
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	brass = _std(Color(0.8, 0.62, 0.3), 0.28, 0.9)
	plastic_grey = _std(Color(0.78, 0.79, 0.8), 0.32)
	plastic_grey.clearcoat_enabled = true
	plastic_grey.clearcoat = 0.4
	plastic_white = _std(Color(0.9, 0.9, 0.9), 0.3)
	ceramic_blue = _std(Color(0.55, 0.74, 0.82), 0.12)
	ceramic_blue.clearcoat_enabled = true
	ceramic_blue.clearcoat = 0.8
	ceramic_white = _std(Color(0.95, 0.95, 0.93), 0.1)
	steel = _std(Color(0.78, 0.79, 0.8), 0.22, 0.95)
	kibble = _std(Color(0.42, 0.24, 0.12), 0.7)
	water = StandardMaterial3D.new()
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.albedo_color = Color(0.55, 0.75, 0.85, 0.45)
	water.roughness = 0.02
	water.metallic_specular = 1.0
	litter = _shader("cat_sand", {"sand_tex": _tex(TEX_SAND), "sand_nrm": _tex(TEX_SAND_N)})
	poop = _std(Color(0.3, 0.17, 0.08), 0.55)
	rug_jute = textile(0, Color(0.78, 0.66, 0.47), Color(0.55, 0.45, 0.31), 0.16, 0.95, 0.2)
	rug_grey = textile(1, Color(0.56, 0.54, 0.5), Color(0.38, 0.37, 0.34), 0.035, 0.95, 0.2)
	mat_coir = textile(2, Color(0.72, 0.58, 0.38), Color(0.45, 0.33, 0.2), 0.05, 0.95, 0.1)
	mat_rubber = textile(3, Color(0.42, 0.43, 0.45), Color(0.24, 0.25, 0.27), 0.06, 0.8, 0.0)
	canvas_cream = textile(4, Color(0.93, 0.89, 0.8), Color(0.8, 0.75, 0.66), 0.008, 0.9, 0.35)
	canvas_beige = textile(4, Color(0.84, 0.76, 0.62), Color(0.7, 0.62, 0.5), 0.008, 0.9, 0.35)
	fleece_tan = textile(5, Color(0.8, 0.66, 0.5), Color(0.62, 0.5, 0.37), 0.02, 0.97, 0.55)
	fleece_cream = textile(5, Color(0.95, 0.92, 0.85), Color(0.82, 0.78, 0.7), 0.02, 0.97, 0.55)
	fleece_grey = textile(5, Color(0.52, 0.55, 0.6), Color(0.38, 0.4, 0.45), 0.02, 0.97, 0.55)
	wicker = textile(6, Color(0.72, 0.56, 0.36), Color(0.46, 0.33, 0.19), 0.09, 0.8, 0.15)
	rope = _std(Color(0.66, 0.52, 0.33), 0.95)
	string_mat = _std(Color(0.85, 0.8, 0.7), 0.9)
	switch_plate = _std(Color(0.95, 0.95, 0.93), 0.3)
	exit_sign_red = StandardMaterial3D.new()
	exit_sign_red.albedo_color = Color(0.9, 0.12, 0.08)
	exit_sign_red.emission_enabled = true
	exit_sign_red.emission = Color(1.0, 0.18, 0.1)
	exit_sign_red.emission_energy_multiplier = 3.0
	lamp_warm = StandardMaterial3D.new()
	lamp_warm.albedo_color = Color(1.0, 0.95, 0.85)
	lamp_warm.emission_enabled = true
	lamp_warm.emission = Color(1.0, 0.88, 0.7)
	lamp_warm.emission_energy_multiplier = 2.0
	grass = StandardMaterial3D.new()
	grass.albedo_texture = _tex(TEX_GRASS)
	grass.normal_enabled = true
	grass.normal_texture = _tex(TEX_GRASS_N)
	grass.albedo_color = Color(0.95, 1.05, 0.85)
	grass.roughness = 0.95
	grass.uv1_triplanar = true
	grass.uv1_world_triplanar = true
	grass.uv1_scale = Vector3.ONE * 0.18
	leaves = StandardMaterial3D.new()
	leaves.albedo_texture = _tex(TEX_LEAVES)
	leaves.albedo_color = Color(0.85, 1.0, 0.8)
	leaves.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaves.alpha_scissor_threshold = 0.45
	leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaves.roughness = 0.85
	leaves.backlight_enabled = true
	leaves.backlight = Color(0.35, 0.45, 0.2)
	hedge = _std(Color(0.2, 0.36, 0.14), 0.9)
	bark = StandardMaterial3D.new()
	bark.albedo_texture = _tex(TEX_BARK)
	bark.albedo_color = Color(0.75, 0.68, 0.62)
	bark.roughness = 0.95
	fence_wood = _wood(Color(0.72, 0.6, 0.48), 0.8, 0.8)
	siding_grey = textile(8, Color(0.66, 0.7, 0.74), Color(0.5, 0.53, 0.56), 0.5, 0.8, 0.0)
	siding_cream = textile(8, Color(0.88, 0.84, 0.74), Color(0.7, 0.66, 0.58), 0.5, 0.8, 0.0)
	roof = textile(9, Color(0.34, 0.34, 0.37), Color(0.2, 0.2, 0.22), 0.55, 0.9, 0.0)
	house_window = _std(Color(0.2, 0.25, 0.3), 0.15, 0.3)
	stone = _std(Color(0.62, 0.6, 0.56), 0.9)
	mulch = _std(Color(0.3, 0.2, 0.13), 0.95)
	for c in [Color(0.25, 0.55, 0.85), Color(0.85, 0.3, 0.55), Color(0.3, 0.7, 0.35), Color(0.95, 0.75, 0.2), Color(0.6, 0.35, 0.8), Color(0.9, 0.45, 0.2)]:
		var m := _std(c, 0.45)
		m.clearcoat_enabled = true
		m.clearcoat = 0.5
		toy_cols.append(m)
	for c in [Color(0.85, 0.35, 0.5), Color(0.55, 0.45, 0.85), Color(0.95, 0.9, 0.95), Color(0.95, 0.55, 0.6), Color(0.45, 0.55, 0.9)]:
		flower_cols.append(_std(c, 0.7))
	for k in ["orange", "teal", "pink", "purple"]:
		var col := {"orange": Color(0.9, 0.45, 0.12), "teal": Color(0.2, 0.6, 0.6), "pink": Color(0.85, 0.4, 0.55), "purple": Color(0.5, 0.35, 0.75)}[k] as Color
		yarn[k] = _shader("cat_yarn", {"tint": col})

func carpet_tint(a: Color, b: Color) -> ShaderMaterial:
	return _shader("cat_carpet", {"tint": a, "tint_dark": b})

func textile(mode: int, a: Color, b: Color, cell: float, rough: float, sheen: float) -> ShaderMaterial:
	return _shader("cat_textile", {"mode": mode, "tint": a, "tint_dark": b, "cell": cell, "rough": rough, "sheen": sheen})

func _shader(nm: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SH + nm + ".gdshader") as Shader
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

func _tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_tex_cache[path] = t
	return t

func _std(col: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

## Stained / varnished wood from the timber texture, world triplanar so beams and trims never stretch.
func _wood(col: Color, rough: float, uv_scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(TEX_TIMBER)
	m.albedo_color = col * 1.6
	m.normal_enabled = true
	m.normal_texture = _tex(TEX_TIMBER_N)
	m.normal_scale = 0.6
	m.roughness = rough
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * uv_scale
	m.clearcoat_enabled = true
	m.clearcoat = 0.3
	return m
