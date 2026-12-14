extends RefCounted
## Materials of the Broken Car, keyed by the names the mesh kit uses (broken_car_builder.gd and broken_car_outside.gd).
## Textures are the project's painted steel, rust, concrete and wood; the frost, snow, ice and city shaders are in assets/broken_car/shaders.

const DIR := "res://assets/broken_car/shaders/"
const TEX := "res://assets/lost_city/tex/"
const PEN := "res://assets/hivemind/hull_ink.png"

static func tex(n: String) -> Texture2D:
	return load(TEX + n + ".png") as Texture2D

static func shader(n: String, p: Dictionary) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load(DIR + n + ".gdshader")
	for k: String in p:
		sm.set_shader_parameter(k, p[k])
	return sm

static func frosted(t: String, p: Dictionary) -> ShaderMaterial:
	var q := {"tex_a": tex(t + "_a"), "tex_n": tex(t + "_n"), "rust_a": tex("rust_a"), "grime": tex("grime"), "pen": load(PEN)}
	return shader("frosted", q.merged(p, true))

static func glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy)
	return m

static func _plain(rough: float, metal: float) -> StandardMaterial3D:
	var s := StandardMaterial3D.new()
	s.vertex_color_use_as_albedo = true
	s.roughness = rough
	s.metallic = metal
	return s

static func snow(p: Dictionary = {}) -> ShaderMaterial:
	return shader("snow", {"grime": tex("grime"), "pen": load(PEN)}.merged(p, true))

static func ice(p: Dictionary = {}) -> ShaderMaterial:
	return shader("ice", {"grime": tex("grime")}.merged(p, true))

## Inside the car.
static func car() -> Dictionary:
	var d := {}
	d["hull"] = frosted("paint", {"scale": 0.5, "rust_amount": 0.21, "pen_amount": 0.9, "snow": 0.75, "frost": 0.26, "streaks": 0.55})
	d["beam"] = frosted("paint", {"scale": 0.6, "rust_amount": 0.36, "pen_amount": 0.8, "snow": 0.6, "frost": 0.24})
	d["frame"] = frosted("paint", {"scale": 0.6, "rust_amount": 0.34, "pen_amount": 0.8, "snow": 0.3, "frost": 0.24})
	d["floor"] = frosted("paint", {"scale": 0.42, "rust_amount": 0.25, "pen_amount": 0.75, "snow": 0.0, "frost": 0.40, "metal": 0.25})
	d["prop"] = frosted("paint", {"scale": 0.8, "rust_amount": 0.22, "pen_amount": 0.55, "snow": 0.55, "frost": 0.22, "metal": 0.1})
	d["paint"] = d["prop"]
	d["rustmetal"] = d["beam"]
	d["stripe"] = frosted("paint", {"scale": 0.8, "rust_amount": 0.30, "pen_amount": 0.5, "snow": 0.0, "frost": 0.30, "metal": 0.05})
	d["wood"] = frosted("wood", {"scale": 0.7, "rust_amount": 0.0, "pen_amount": 0.5, "snow": 0.6, "frost": 0.25, "metal": 0.0})
	d["concrete"] = frosted("concrete", {"scale": 0.5, "rust_amount": 0.0, "pen_amount": 0.8, "snow": 0.42, "frost": 0.25, "metal": 0.0})
	d["ballast"] = frosted("concrete", {"scale": 0.9, "rust_amount": 0.0, "pen_amount": 0.8, "snow": 0.85, "frost": 0.3, "metal": 0.0})
	d["cloth"] = frosted("concrete", {"scale": 0.9, "rust_amount": 0.0, "pen_amount": 0.5, "snow": 0.75, "frost": 0.15, "metal": 0.0, "normal_strength": 0.5})
	d["grate"] = shader("slots", {"tex_a": tex("paint_a"), "rust_a": tex("rust_a"), "grime": tex("grime")})
	d["glass"] = shader("glass", {"grime": tex("grime")})
	d["snow"] = snow()
	d["ice"] = ice()
	d["rubber"] = _plain(0.6, 0.0)
	d["metal"] = _plain(0.5, 0.5)
	d["bulb"] = glow(Color(1.0, 0.80, 0.45), 2.6)
	d["deadbulb"] = _plain(0.3, 0.0)
	d["lampglow"] = glow(Color(1.0, 0.55, 0.2), 1.6)
	d["doorlamp"] = glow(Color(1.0, 0.45, 0.12), 2.6)
	d["doorlight"] = glow(Color(1.0, 0.12, 0.10), 2.4)
	d["doorglow"] = glow(Color(0.25, 0.95, 1.0), 0.0)
	return d

## The city outside. Everything there moves, so its textures stick to the mesh instead of the world.
static func city() -> Dictionary:
	var d := {}
	var loc := {"local_space": true, "rust_amount": 0.0, "pen_amount": 0.0, "metal": 0.0, "normal_strength": 0.7}
	d["concrete"] = frosted("concrete", loc.merged({"scale": 0.16, "snow": 0.95, "frost": 0.25, "streaks": 0.8}, true))
	d["rustmetal"] = frosted("paint", loc.merged({"scale": 0.4, "rust_amount": 0.35, "snow": 0.8, "frost": 0.2}, true))
	d["paint"] = d["rustmetal"]
	d["wood"] = frosted("wood", loc.merged({"scale": 0.5, "snow": 0.8, "frost": 0.2}, true))
	d["ballast"] = frosted("ballast", loc.merged({"scale": 0.8, "snow": 0.72, "frost": 0.3}, true))
	d["tower"] = shader("ruin", {"concrete": tex("concrete_a"), "grime": tex("grime")})
	d["snow"] = snow({"local_space": true})
	d["ice"] = ice()
	d["rubber"] = _plain(0.8, 0.0)
	d["metal"] = _plain(0.35, 0.8)
	return d
