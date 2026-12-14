extends RefCounted
## Materials of the Hivemind car: old train steel (tinted by vertex colour) and the living parts (assets/hivemind/shaders).
## steel() is keyed by the names hivemind_builder.gd uses. organic() is keyed by the last word of a part's name in the .glb files.

const DIR := "res://assets/hivemind/"
const TRAIN := "res://assets/lost_city/tex/" # the project's painted / rusted steel textures

static var _organic: Dictionary = {}

static func tex(n: String) -> Texture2D:
	return load(DIR + n + ".png") as Texture2D

static func _train(n: String) -> Texture2D:
	return load(TRAIN + n + ".png") as Texture2D

static func shader(n: String, p: Dictionary) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load(DIR + "shaders/%s.gdshader" % n)
	for k: String in p:
		sm.set_shader_parameter(k, p[k])
	return sm

static func glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy)
	return m

static func steel() -> Dictionary:
	var d := {}
	var base := {"tex_a": _train("paint_a"), "tex_n": _train("paint_n"), "rust_a": _train("rust_a"), "grime": _train("grime"), "pen": tex("hull_ink")}
	d["hull"] = shader("hull", base.merged({"scale": 0.5, "rust_amount": 0.15, "pen_amount": 1.0}))
	d["paint"] = shader("hull", base.merged({"scale": 0.8, "rust_amount": 0.2, "pen_amount": 0.45, "metal": 0.1}))
	d["tread"] = shader("hull", base.merged({"tex_a": tex("tread"), "tex_n": tex("tread_n"), "scale": 0.8, "rust_amount": 0.17, "normal_strength": 1.4}, true))
	d["grate"] = shader("grate", {"tex": tex("grate"), "tex_n": tex("grate_n"), "grime": _train("grime"), "scale": 1.0})
	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.75, 0.76, 0.8)
	chrome.metallic = 0.9
	chrome.roughness = 0.22
	d["chrome"] = chrome
	var rubber := StandardMaterial3D.new()
	rubber.vertex_color_use_as_albedo = true
	rubber.roughness = 0.7
	d["rubber"] = rubber
	var glass := StandardMaterial3D.new()
	glass.vertex_color_use_as_albedo = true
	glass.albedo_color = Color(0.9, 0.95, 1.0, 0.55)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.roughness = 0.08
	glass.metallic_specular = 0.8
	d["glass"] = glass
	d["pink"] = glow(Color(1.0, 0.32, 0.8), 2.4)
	d["lampglow"] = glow(Color(1.0, 0.55, 0.2), 1.8)
	d["doorlight"] = glow(Color(1.0, 0.12, 0.1), 2.2)
	d["doorglow"] = glow(Color(0.25, 0.95, 1.0), 0.0)
	d["bulb"] = shader("bulb", {})
	d["goo"] = shader("flesh", {"ink": tex("ink"), "ink_n": tex("ink_n"), "glow": Color(0.62, 0.14, 0.5), "glow_energy": 0.3, "breathe": 0.05, "rough": 0.2})
	return d

static func organic() -> Dictionary:
	if not _organic.is_empty():
		return _organic
	var ink := {"ink": tex("ink"), "ink_n": tex("ink_n")}
	var only := {"ink": tex("ink")}
	var d := {}
	# the webbing, world space
	d["resin"] = shader("flesh", ink)
	d["vein"] = shader("vein", {})
	d["egg"] = shader("egg", only.merged({"energy": 0.5, "core": Color(0.5, 0.92, 0.95), "shell": Color(0.88, 0.42, 0.72)}))
	# creatures, in their own space so the drawn lines travel with them
	var loc := ink.merged({"local_space": true, "breathe": 0.012})
	d["hostskin"] = shader("flesh", loc.merged({"ridge": Color(0.88, 0.67, 0.55), "flesh": Color(0.66, 0.3, 0.43), "ink_scale": 0.9, "breathe": 0.022, "glow_energy": 0.15}, true))
	d["tooth"] = shader("flesh", loc.merged({"ridge": Color(0.86, 0.76, 0.6), "flesh": Color(0.7, 0.55, 0.42), "ink_scale": 1.6, "hatch": 0.5, "rim": 0.2, "breathe": 0.0}, true))
	d["armor"] = shader("flesh", loc.merged({"ridge": Color(0.68, 0.69, 0.75), "flesh": Color(0.4, 0.39, 0.46), "deep": Color(0.08, 0.05, 0.08), "ink_scale": 1.7, "metal": 0.25, "rough": 0.38, "breathe": 0.0, "glow_energy": 0.25}, true))
	d["fur"] = shader("flesh", loc.merged({"ridge": Color(0.4, 0.33, 0.36), "flesh": Color(0.62, 0.16, 0.5), "deep": Color(0.07, 0.02, 0.07), "ink_scale": 2.4, "rough": 0.5, "breathe": 0.006, "glow_energy": 0.7}, true))
	d["leg"] = shader("flesh", loc.merged({"ridge": Color(0.55, 0.53, 0.56), "flesh": Color(0.34, 0.29, 0.34), "ink_scale": 2.4, "metal": 0.3, "breathe": 0.0}, true))
	d["eye"] = shader("egg", only.merged({"core": Color(0.35, 1.0, 1.0), "shell": Color(0.05, 0.5, 0.62), "dark": Color(0.01, 0.05, 0.08), "energy": 0.95, "embryo": 0.55, "swell": 0.0, "speed": 2.2}))
	d["eyemag"] = shader("egg", only.merged({"core": Color(1.0, 0.45, 0.95), "shell": Color(0.6, 0.08, 0.5), "dark": Color(0.08, 0.0, 0.07), "energy": 1.0, "embryo": 0.55, "swell": 0.0, "speed": 2.2}))
	d["sac"] = shader("egg", only.merged({"core": Color(1.0, 0.62, 0.86), "shell": Color(0.78, 0.2, 0.62), "energy": 0.38, "embryo": 0.25, "swell": 0.025, "spread": 0.9}))
	d["sting"] = shader("egg", only.merged({"core": Color(1.0, 0.55, 0.95), "shell": Color(0.95, 0.12, 0.75), "energy": 1.3, "embryo": 0.2, "swell": 0.012, "speed": 5.0}))
	d["glow"] = shader("egg", only.merged({"core": Color(0.5, 1.0, 1.0), "shell": Color(0.1, 0.8, 0.95), "dark": Color(0.0, 0.1, 0.13), "energy": 1.5, "embryo": 0.0, "swell": 0.0, "speed": 3.0}))
	d["hose"] = shader("hose", only.merged({"tint": Color(0.42, 0.42, 0.47), "metal": 0.2}))
	d["hoseglow"] = shader("hose", only.merged({"emission_energy": 1.3, "emission_col": Color(0.95, 0.4, 1.0), "metal": 0.0}))
	d["tentacle"] = shader("hose", only.merged({"tint": Color(0.56, 0.3, 0.36), "tint_b": Color(0.4, 0.12, 0.26), "metal": 0.0, "rough": 0.35, "sway": 0.2, "sway_speed": 1.9}))
	d["crown"] = shader("hose", only.merged({"twist": true}))
	d["crownglow"] = shader("hose", only.merged({"twist": true, "emission_energy": 2.0, "emission_col": Color(0.95, 0.4, 1.0), "metal": 0.0}))
	d["wing"] = shader("wing", {"tex": tex("wing")})
	_organic = d
	return d

## Meshes of a .glb by node name.
static func parts(file: String) -> Dictionary:
	var out := {}
	var ps := load(DIR + file + ".glb") as PackedScene
	if ps == null:
		return out
	var root := ps.instantiate()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		out[String(mi.name)] = mi.mesh
	root.free()
	return out
