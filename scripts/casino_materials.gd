extends RefCounted
## Materials of the Casino Car (casino_car_1). register() files them in the pirate geometry kit's shared material table under
## casino ids, so the parlor is modelled with that kit (bevelled boxes, lathes, tubes, surfaces) without changing it.
## Shaders live in res://assets/casino_car/shaders/; the wood grain reuses the pirate timber scan.
## Neon materials are kept in a list so casino_neon_intensity can scale every tube at once (set_neon()).

const Kit := preload("res://scripts/pirate_kit.gd")
const SH := "res://assets/casino_car/shaders/"

const WOOD := &"cas_wood"
const WOOD_DARK := &"cas_wood_dark"
const WOOD_LIGHT := &"cas_wood_light"
const BRASS := &"cas_brass"
const LEATHER := &"cas_leather"
const LEATHER_PLAIN := &"cas_leather_plain"
const VELVET := &"cas_velvet"
const GLASS := &"cas_glass"
const GLASS_SKY := &"cas_glass_sky"
const WALLPAPER := &"cas_wallpaper"
const STEEL := &"cas_steel"
const GRATE := &"cas_grate"
const BLACK := &"cas_black"
const WHITE := &"cas_white"
const BOTTLE := &"cas_bottle"
const POT := &"cas_pot"
const SOIL := &"cas_soil"
const PAPER := &"cas_paper"
const ACRYLIC := &"cas_acrylic"
const GUNMETAL := &"cas_gunmetal"
const LAMP := &"cas_lamp"
const LAMP_DIM := &"cas_lamp_dim"
const SIGN_GLASS := &"cas_sign_glass"
const SCREEN := &"cas_screen"
const RUBBER := &"cas_rubber"
const NEON_CYAN := &"cas_neon_cyan"
const NEON_MAGENTA := &"cas_neon_magenta"
const NEON_AMBER := &"cas_neon_amber"
const NEON_RED := &"cas_neon_red"
const NEON_GREEN := &"cas_neon_green"
const NEON_GOLD := &"cas_neon_gold"

const NEON_COLORS := {
	&"cas_neon_cyan": Color(0.25, 0.95, 1.0),
	&"cas_neon_magenta": Color(1.0, 0.22, 0.75),
	&"cas_neon_amber": Color(1.0, 0.55, 0.15),
	&"cas_neon_red": Color(1.0, 0.12, 0.1),
	&"cas_neon_green": Color(0.25, 1.0, 0.45),
	&"cas_neon_gold": Color(1.0, 0.78, 0.35),
}
const NEON_BASE_ENERGY := 3.2

static var _cache: Dictionary = {}
static var _neon: Array[StandardMaterial3D] = []
static var _noise_tex: NoiseTexture2D

static func register() -> void:
	for id: StringName in [WOOD, WOOD_DARK, WOOD_LIGHT, BRASS, LEATHER, LEATHER_PLAIN, VELVET, GLASS, GLASS_SKY, WALLPAPER, STEEL,
			GRATE, BLACK, WHITE, BOTTLE, POT, SOIL, PAPER, ACRYLIC, GUNMETAL, LAMP, LAMP_DIM, SIGN_GLASS, SCREEN, RUBBER]:
		Kit._mats[id] = get_mat(id)
	for id: StringName in NEON_COLORS:
		Kit._mats[id] = get_mat(id)

## Scales every neon tube's glow (casino_neon_intensity).
static func set_neon(k: float) -> void:
	for m in _neon:
		m.emission_energy_multiplier = NEON_BASE_ENERGY * maxf(k, 0.0)

static func noise_tex() -> NoiseTexture2D:
	if _noise_tex == null:
		var n := FastNoiseLite.new()
		n.frequency = 0.03
		n.fractal_octaves = 4
		_noise_tex = NoiseTexture2D.new()
		_noise_tex.width = 256
		_noise_tex.height = 256
		_noise_tex.seamless = true
		_noise_tex.noise = n
	return _noise_tex

static func get_mat(id: StringName) -> Material:
	if _cache.has(id):
		return _cache[id]
	var m: Material
	match id:
		WOOD:
			m = _shader("wood", {"tint": Color(0.46, 0.17, 0.08), "gloss": 0.22})
		WOOD_DARK:
			m = _shader("wood", {"tint": Color(0.26, 0.09, 0.045), "gloss": 0.26})
		WOOD_LIGHT:
			m = _shader("wood", {"tint": Color(0.62, 0.32, 0.14), "gloss": 0.3})
		BRASS:
			var b := StandardMaterial3D.new()
			b.vertex_color_use_as_albedo = true
			b.albedo_color = Color(1.0, 0.74, 0.38)
			b.metallic = 1.0
			b.roughness = 0.3
			b.roughness_texture = noise_tex()
			b.uv1_scale = Vector3(2.0, 2.0, 1.0)
			b.metallic_specular = 0.6
			m = b
		LEATHER:
			m = _shader("leather", {})
		LEATHER_PLAIN:
			m = _shader("leather", {"tufted": 0.0, "gloss": 0.38})
		VELVET:
			m = _shader("velvet", {})
		GLASS:
			m = _shader("glass", {"streak": 1.0})
		GLASS_SKY:
			m = _shader("glass", {"streak": 0.0, "base_alpha": 0.06})
		WALLPAPER:
			m = _shader("wallpaper", {})
		STEEL:
			m = _shader("hazard", {})
		GRATE:
			m = _shader("hazard", {"grate": 1.0, "paint": Color(0.25, 0.26, 0.28)})
		BLACK:
			m = _flat(Color(0.015, 0.012, 0.012), 0.25, 0.0)
		WHITE:
			m = _flat(Color(0.86, 0.86, 0.83), 0.4, 0.0)
		BOTTLE:
			var bt := StandardMaterial3D.new()
			bt.albedo_color = Color(0.35, 0.65, 0.95, 0.55)
			bt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			bt.roughness = 0.08
			bt.metallic_specular = 0.8
			bt.vertex_color_use_as_albedo = true
			m = bt
		POT:
			m = _flat(Color(0.12, 0.1, 0.09), 0.35, 0.0)
		SOIL:
			m = _flat(Color(0.07, 0.05, 0.035), 1.0, 0.0)
		PAPER:
			m = _flat(Color(0.86, 0.82, 0.72), 0.9, 0.0)
		ACRYLIC:
			var ac := StandardMaterial3D.new()
			ac.albedo_color = Color(0.85, 0.9, 0.95, 0.25)
			ac.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ac.roughness = 0.05
			ac.vertex_color_use_as_albedo = true
			m = ac
		GUNMETAL:
			m = _flat(Color(0.08, 0.085, 0.09), 0.35, 0.85)
		LAMP:
			var l := StandardMaterial3D.new()
			l.vertex_color_use_as_albedo = true
			l.albedo_color = Color(1.0, 0.85, 0.6)
			l.emission_enabled = true
			l.emission = Color(1.0, 0.72, 0.38)
			l.emission_energy_multiplier = 2.6
			l.roughness = 0.3
			m = l
		LAMP_DIM:
			var ld := StandardMaterial3D.new()
			ld.vertex_color_use_as_albedo = true
			ld.albedo_color = Color(0.9, 0.7, 0.45)
			ld.emission_enabled = true
			ld.emission = Color(1.0, 0.62, 0.3)
			ld.emission_energy_multiplier = 0.9
			ld.roughness = 0.4
			m = ld
		SIGN_GLASS:
			var sg := StandardMaterial3D.new()
			sg.vertex_color_use_as_albedo = true
			sg.albedo_color = Color(0.02, 0.05, 0.035)
			sg.roughness = 0.08
			sg.metallic_specular = 0.9
			m = sg
		SCREEN:
			var sc := StandardMaterial3D.new()
			sc.vertex_color_use_as_albedo = true
			sc.albedo_color = Color(0.05, 0.25, 0.3)
			sc.emission_enabled = true
			sc.emission = Color(0.2, 0.9, 1.0)
			sc.emission_energy_multiplier = 1.2
			m = sc
		RUBBER:
			m = _flat(Color(0.03, 0.03, 0.035), 0.85, 0.0)
		_:
			if NEON_COLORS.has(id):
				var n := StandardMaterial3D.new()
				var c: Color = NEON_COLORS[id]
				n.albedo_color = c.lerp(Color(1, 1, 1), 0.55)
				n.emission_enabled = true
				n.emission = c
				n.emission_energy_multiplier = NEON_BASE_ENERGY
				n.roughness = 0.2
				_neon.append(n)
				m = n
	_cache[id] = m
	return m

static func _shader(name: String, params: Dictionary) -> ShaderMaterial:
	var s := ShaderMaterial.new()
	s.shader = load(SH + name + ".gdshader")
	if name == "wood":
		s.set_shader_parameter("grain_tex", load("res://assets/pirate/tex/timber_a.png"))
		s.set_shader_parameter("grain_n", load("res://assets/pirate/tex/timber_n.png"))
	for k: String in params:
		s.set_shader_parameter(k, params[k])
	return s

static func _flat(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

## Felt for one table with its printed layout.
static func felt(print_tex: Texture2D, col: Color = Color(0.03, 0.27, 0.14)) -> ShaderMaterial:
	var s := ShaderMaterial.new()
	s.shader = load(SH + "felt.gdshader")
	s.set_shader_parameter("felt_col", col)
	if print_tex != null:
		s.set_shader_parameter("print_tex", print_tex)
	else:
		s.set_shader_parameter("has_print", 0.0)
	return s

static func chip_mat() -> ShaderMaterial:
	if not _cache.has(&"chip"):
		var s := ShaderMaterial.new()
		s.shader = load(SH + "chip.gdshader")
		_cache[&"chip"] = s
	return _cache[&"chip"]

static func card_mat(atlas: Texture2D) -> ShaderMaterial:
	if not _cache.has(&"card"):
		var s := ShaderMaterial.new()
		s.shader = load(SH + "card.gdshader")
		s.set_shader_parameter("atlas", atlas)
		_cache[&"card"] = s
	return _cache[&"card"]

static func sky_mat() -> ShaderMaterial:
	var s := ShaderMaterial.new()
	s.shader = load(SH + "night_sky.gdshader")
	return s
