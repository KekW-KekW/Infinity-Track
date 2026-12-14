extends RefCounted
## Materials of the Go-Kart car, keyed by the names kart_world.gd / kart_props.gd / kart_models.gd use with the lost_city_meshes kit.
## Vertex colour tints all of them; on painted steel and concrete the vertex alpha raises the wear.

const TEX := "res://assets/kart/tex/"
const SH := "res://assets/kart/shaders/"
const CITY := "res://assets/lost_city/tex/"
const CITY_SH := "res://assets/lost_city/shaders/"
const HIVE := "res://assets/hivemind/"

static var _d: Dictionary = {}

static func tex(path: String) -> Texture2D:
	return load(path) as Texture2D

static func shader(path: String, p: Dictionary) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load(path)
	for k: String in p:
		sm.set_shader_parameter(k, p[k])
	return sm

static func plain(rough: float, metal: float, two_sided: bool = false) -> StandardMaterial3D:
	var s := StandardMaterial3D.new()
	s.vertex_color_use_as_albedo = true
	s.roughness = rough
	s.metallic = metal
	if two_sided:
		s.cull_mode = BaseMaterial3D.CULL_DISABLED
	return s

static func led(mode: int, size: Vector2, energy: float = 2.2, speed: float = 1.6) -> ShaderMaterial:
	return shader(SH + "led.gdshader", {"mode": mode, "size": size, "energy": energy, "speed": speed})

static func all() -> Dictionary:
	if not _d.is_empty():
		return _d
	var grime := tex(CITY + "grime.png")
	var pen := tex(HIVE + "hull_ink.png")
	var hull := HIVE + "shaders/hull.gdshader"
	var base := {"tex_a": tex(CITY + "paint_a.png"), "tex_n": tex(CITY + "paint_n.png"), "rust_a": tex(CITY + "rust_a.png"), "grime": grime, "pen": pen}
	_d["steel"] = shader(hull, base.merged({"scale": 0.6, "rust_amount": 0.10, "pen_amount": 0.45, "metal": 0.35, "rough_mult": 0.7}))
	_d["panel"] = shader(hull, base.merged({"scale": 0.45, "rust_amount": 0.04, "pen_amount": 0.4, "metal": 0.05, "rough_mult": 0.65}))
	_d["concrete"] = shader(CITY_SH + "weather.gdshader", {"tex_a": tex(CITY + "concrete_a.png"), "tex_n": tex(CITY + "concrete_n.png"), "grime": grime, "rust_a": tex(CITY + "rust_a.png"),
		"scale": 0.3, "streak_amount": 0.55, "grime_amount": 0.5, "moss_amount": 0.08})
	_d["sheet"] = shader(CITY_SH + "weather_sheet.gdshader", {"tex_a": tex(CITY + "corrugated_a.png"), "tex_n": tex(CITY + "corrugated_n.png"), "grime": grime, "rust_a": tex(CITY + "rust_a.png"),
		"scale": 1.0, "use_uv": true, "rust_amount": 0.06, "streak_amount": 0.3, "grime_amount": 0.35, "moss_amount": 0.0, "metal": 0.2})
	_d["rubber"] = plain(0.82, 0.0)
	(_d["rubber"] as StandardMaterial3D).metallic_specular = 0.35
	_d["chrome"] = plain(0.24, 0.85)
	_d["plastic"] = plain(0.45, 0.0)
	_d["cloth"] = plain(0.92, 0.0, true)
	var glass := plain(0.06, 0.1, true)
	glass.metallic_specular = 0.8
	_d["glass"] = glass
	_d["neon"] = shader(CITY_SH + "neon.gdshader", {"energy": 2.6})
	_d["lamp"] = shader(CITY_SH + "neon.gdshader", {"energy": 4.5})
	_d["flag"] = shader(SH + "flag.gdshader", {})
	_d["checkflag"] = shader(SH + "flag.gdshader", {"checker": 1.0})
	_d["gloss"] = shader(SH + "gloss.gdshader", {"grime": grime, "pen": pen})
	_d["crowd"] = shader(SH + "crowd.gdshader", {})
	_d["fence"] = shader(SH + "fence.gdshader", {})
	_d["curb"] = shader(SH + "curb.gdshader", {"road_a": tex(TEX + "road_a.png"), "grime": grime})
	_d["grass"] = shader(CITY_SH + "foliage.gdshader", {"tex": tex(CITY + "grass.png"), "sway": 0.05})
	_d["led_chev"] = led(0, Vector2(2.6, 1.1), 2.6)
	_d["led_check"] = led(1, Vector2(16.0, 1.5), 1.5)
	_d["led_wave"] = led(2, Vector2(9.0, 2.0), 1.1)
	_d["road"] = shader(SH + "road.gdshader", {"road_a": tex(TEX + "road_a.png"), "road_n": tex(TEX + "road_n.png"), "grime": grime, "pen": pen})
	_d["ground"] = shader(SH + "ground.gdshader", {"grass_a": tex(TEX + "grass_a.png"), "grass_n": tex(TEX + "grass_n.png"), "gravel_a": tex(TEX + "gravel_a.png"), "gravel_n": tex(TEX + "gravel_n.png"),
		"pave_a": tex(TEX + "road_a.png"), "pave_n": tex(TEX + "road_n.png"), "grime": grime, "pen": pen})
	return _d
