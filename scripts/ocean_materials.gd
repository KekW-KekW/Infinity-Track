extends RefCounted
## Materials of the Ocean car, keyed by the names the mesh kit uses (ocean_builder.gd, ocean_flora.gd, ocean_outside.gd).
## Shaders: assets/ocean/shaders. Textures: assets/ocean/tex (baked by tools/bake_ocean_textures.gd) and the project's painted steel, rust,
## concrete and wood; the hull plates carry the project's techno wall / ceiling pictures.

const DIR := "res://assets/ocean/shaders/"
const TEX := "res://assets/ocean/tex/"
const CITY := "res://assets/lost_city/tex/"
const PEN := "res://assets/hivemind/hull_ink.png"
const TECHNO_WALL := "res://assets/Environment/techno wall.jpg"
const TECHNO_CEILING := "res://assets/Environment/techno ceiling.jpg"
const TECHNO_FLOOR := "res://assets/Environment/techno fall.jpg"

var caustic := 1.0
var current := 1.0
var all: Array[ShaderMaterial] = []

func shader(n: String, p: Dictionary = {}) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load(DIR + n + ".gdshader")
	sm.set_shader_parameter("caustic_tex", load(TEX + "caustics.png"))
	sm.set_shader_parameter("grime", load(CITY + "grime.png"))
	sm.set_shader_parameter("growth", load(TEX + "growth.png"))
	sm.set_shader_parameter("caustic_intensity", caustic)
	sm.set_shader_parameter("current", current)
	for k: String in p:
		sm.set_shader_parameter(k, p[k])
	all.append(sm)
	return sm

func sunken(t: String, p: Dictionary = {}) -> ShaderMaterial:
	return shader("sunken", {"tex_a": load(CITY + t + "_a.png"), "tex_n": load(CITY + t + "_n.png"), "rust_a": load(CITY + "rust_a.png"), "pen": load(PEN)}.merged(p, true))

func seabed(p: Dictionary = {}) -> ShaderMaterial:
	return shader("seabed", {"rock_a": load(TEX + "rock_a.png"), "rock_n": load(TEX + "rock_n.png"), "sand_a": load(TEX + "sand_a.png"), "sand_n": load(TEX + "sand_n.png")}.merged(p, true))

func set_all(key: String, value: float) -> void:
	for m in all:
		m.set_shader_parameter(key, value)

static func glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy)
	return m

static func plain(rough: float, metal: float) -> StandardMaterial3D:
	var s := StandardMaterial3D.new()
	s.vertex_color_use_as_albedo = true
	s.roughness = rough
	s.metallic = metal
	return s

func car(wall_tile: float, floor_tile: float, ceiling_tile: float, neon: float) -> Dictionary:
	var d := {}
	d["hull"] = sunken("paint", {"bright": 1.45, "plate": 1.0, "techno": load(TECHNO_WALL), "plate_scale": wall_tile, "plate_glow": neon, "rust_amount": 0.30, "film": 0.50})
	d["roof"] = sunken("paint", {"bright": 1.3, "plate": 1.0, "techno": load(TECHNO_CEILING), "plate_scale": ceiling_tile, "plate_glow": neon * 0.8, "rust_amount": 0.30, "film": 0.36})
	d["deck"] = sunken("paint", {"plate": 1.0, "techno": load(TECHNO_FLOOR), "plate_scale": floor_tile, "plate_glow": neon * 0.8, "rust_amount": 0.28, "film": 0.5, "silt": 0.5})
	d["beam"] = sunken("paint", {"bright": 1.5, "scale": 0.6, "rust_amount": 0.42, "film": 0.55, "metal": 0.35})
	d["rust"] = sunken("rust", {"bright": 1.4, "scale": 0.7, "rust_amount": 0.5, "film": 0.6, "metal": 0.2})
	d["pipe"] = sunken("paint", {"scale": 0.8, "rust_amount": 0.36, "film": 0.5})
	d["stripe"] = sunken("paint", {"scale": 0.8, "rust_amount": 0.30, "film": 0.35, "metal": 0.05})
	d["brass"] = sunken("paint", {"scale": 0.7, "rust_amount": 0.0, "film": 0.5, "metal": 0.75, "rough_mult": 0.5})
	d["bone"] = sunken("concrete", {"bright": 2.1, "scale": 0.5, "rust_amount": 0.0, "film": 0.22, "silt": 0.3, "metal": 0.0, "barnacles": 0.2, "pen_amount": 0.45})
	d["wood"] = sunken("wood", {"scale": 0.7, "rust_amount": 0.0, "film": 0.6, "metal": 0.0})
	d["train"] = sunken("paint", {"bright": 1.6, "scale": 0.5, "rust_amount": 0.48, "film": 0.66, "silt": 0.8, "metal": 0.2})
	d["grate"] = shader("grate", {"tex_a": load(CITY + "paint_a.png"), "rust_a": load(CITY + "rust_a.png")})
	d["glass"] = shader("window")
	d["seabed"] = seabed()
	d["rock"] = seabed({"rock_bias": 0.35})
	d["rubber"] = plain(0.7, 0.0)
	d["metal"] = plain(0.5, 0.4)
	d["dark"] = plain(0.9, 0.0)
	d["dead"] = plain(0.4, 0.1)
	d["cyan"] = glow(Color(0.16, 0.86, 1.0), 2.1)
	d["magenta"] = glow(Color(1.0, 0.20, 0.80), 2.0)
	d["lampc"] = glow(Color(0.62, 0.95, 1.0), 2.3)
	d["lampm"] = glow(Color(1.0, 0.45, 0.85), 2.2)
	d["lampw"] = glow(Color(1.0, 0.80, 0.50), 2.2)
	return d
