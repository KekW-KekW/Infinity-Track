extends RefCounted
## Materials of the Cryo car (cryo_car_1), keyed by the names cryo_car_builder.gd and cryo_models.gd give the mesh kit.
## Textures are the project's painted steel, rust and wood (assets/lost_city/tex) and the Hivemind car's tread plate and ink;
## the shaders (frost on steel, snow, icicles, black ice, tank glass, cryo-fluid, the void outside) live in assets/cryo_car/shaders.

const DIR := "res://assets/cryo_car/shaders/"
const TEX := "res://assets/lost_city/tex/"
const HIVE := "res://assets/hivemind/"

static var _car: Dictionary = {}

static func tex(n: String) -> Texture2D:
	return load(TEX + n + ".png") as Texture2D

static func hive(n: String) -> Texture2D:
	return load(HIVE + n + ".png") as Texture2D

static func shader(n: String, p: Dictionary) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load(DIR + n + ".gdshader")
	for k: String in p:
		sm.set_shader_parameter(k, p[k])
	return sm

## Painted steel with rust, pen hatching, hoar frost and settled snow. `t` = texture set (paint, wood, tread...).
static func frosted(a: Texture2D, n: Texture2D, p: Dictionary) -> ShaderMaterial:
	var q := {"tex_a": a, "tex_n": n, "rust_a": tex("rust_a"), "grime": tex("grime"), "pen": hive("hull_ink")}
	return shader("frosted", q.merged(p, true))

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

static func snow() -> ShaderMaterial:
	return shader("snow", {"grime": tex("grime"), "pen": hive("hull_ink")})

static func ice(glow_amount: float = 0.15) -> ShaderMaterial:
	return shader("ice", {"grime": tex("grime"), "glow": glow_amount})

static func tank_glass() -> ShaderMaterial:
	var m := shader("tank_glass", {"grime": tex("grime")})
	m.render_priority = 1
	return m

static func fluid() -> ShaderMaterial:
	return shader("cryo_fluid", {"grime": tex("grime")})

static func void_sky() -> ShaderMaterial:
	return shader("void_sky", {"noise": tex("grime")})

static func frost_overlay(strength: float, uv_scale: float = 2.6) -> ShaderMaterial:
	return shader("frost_overlay", {"grime": tex("grime"), "strength": strength, "uv_scale": uv_scale})

## Everything inside the car. Built once and shared by every piece (tanks included).
static func car() -> Dictionary:
	if not _car.is_empty():
		return _car
	var d := {}
	var paint := [tex("paint_a"), tex("paint_n")]
	d["hull"] = frosted(paint[0], paint[1], {"scale": 0.5, "rust_amount": 0.16, "pen_amount": 0.95, "snow": 0.55, "frost": 0.5, "streaks": 0.6})
	d["frame"] = frosted(paint[0], paint[1], {"scale": 0.6, "rust_amount": 0.3, "pen_amount": 0.85, "snow": 0.7, "frost": 0.42})
	d["prop"] = frosted(paint[0], paint[1], {"scale": 0.8, "rust_amount": 0.2, "pen_amount": 0.6, "snow": 0.6, "frost": 0.35, "metal": 0.15})
	d["pod"] = frosted(paint[0], paint[1], {"scale": 0.9, "rust_amount": 0.12, "pen_amount": 0.55, "snow": 0.85, "frost": 0.55, "metal": 0.35, "streaks": 0.3})
	d["stripe"] = frosted(paint[0], paint[1], {"scale": 0.8, "rust_amount": 0.28, "pen_amount": 0.5, "snow": 0.0, "frost": 0.3, "metal": 0.05})
	d["tread"] = frosted(hive("tread"), hive("tread_n"), {"scale": 0.42, "rust_amount": 0.14, "pen_amount": 0.7, "snow": 0.0, "frost": 0.42, "metal": 0.4, "normal_strength": 1.3})
	d["wood"] = frosted(tex("wood_a"), tex("wood_n"), {"scale": 0.7, "rust_amount": 0.0, "pen_amount": 0.5, "snow": 0.75, "frost": 0.3, "metal": 0.0})
	d["grate"] = shader("slots", {"tex_a": tex("paint_a"), "rust_a": tex("rust_a"), "grime": tex("grime")})
	d["window"] = shader("window_glass", {"grime": tex("grime")})
	d["snow"] = snow()
	d["ice"] = ice(0.18)
	d["blackice"] = shader("black_ice", {"under": hive("tread"), "grime": tex("grime")})
	d["rubber"] = plain(0.65, 0.0)
	d["metal"] = plain(0.38, 0.75)
	d["dark"] = plain(0.8, 0.1)
	d["strip"] = glow(Color(0.45, 0.95, 1.0), 2.6)
	d["coil"] = glow(Color(1.0, 0.5, 0.12), 2.8)
	d["amber"] = glow(Color(1.0, 0.62, 0.25), 1.6)
	d["screen"] = glow(Color(0.35, 0.95, 1.0), 1.5)
	d["screen_g"] = glow(Color(0.4, 1.0, 0.55), 1.3)
	d["red"] = glow(Color(1.0, 0.12, 0.08), 2.2)
	d["exit"] = glow(Color(1.0, 0.16, 0.1), 2.0)
	d["doorglow"] = glow(Color(0.25, 0.95, 1.0), 0.0)
	_car = d
	return d
