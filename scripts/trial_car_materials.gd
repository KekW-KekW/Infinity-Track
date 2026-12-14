extends RefCounted
## Materials of the Trial car (level_plane_1), keyed by the names trial_car_builder.gd uses. The techno wall / floor / ceiling pictures come
## from assets/Environment; their relief, gloss and glow maps and all shaders are in assets/trial_car. techno_surfaces.gd is only read
## (the Ocean car shares it).

const TechnoSurfaces := preload("res://scripts/techno_surfaces.gd")
const DIR := "res://assets/trial_car/"
const TEX := "res://assets/lost_city/tex/"
const PEN := "res://assets/hivemind/hull_ink.png"

const CYAN := Color(0.10, 0.86, 1.0)
const MAGENTA := Color(1.0, 0.16, 0.74)
const AMBER := Color(1.0, 0.56, 0.14)
const RED := Color(1.0, 0.12, 0.12)
const GREEN := Color(0.2, 1.0, 0.45)
const WHITE := Color(0.82, 0.93, 1.0)

static func shader(n: String, p: Dictionary) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load(DIR + "shaders/%s.gdshader" % n)
	for k: String in p:
		sm.set_shader_parameter(k, p[k])
	return sm

static func tex(n: String) -> Texture2D:
	return load(TEX + n + ".png") as Texture2D

static func _techno(key: String, paths: Array, p: Dictionary) -> ShaderMaterial:
	var q := {"pic": TechnoSurfaces.load_tex(paths), "tex_a": load(DIR + "tex/%s_a.jpg" % key), "tex_n": load(DIR + "tex/%s_n.png" % key),
		"tex_m": load(DIR + "tex/%s_m.png" % key), "grime": tex("grime"), "pen": load(PEN)}
	return shader("techno", q.merged(p, true))

static func _steel(p: Dictionary) -> ShaderMaterial:
	return shader("steel", {"tex_a": tex("paint_a"), "tex_n": tex("paint_n"), "grime": tex("grime"), "pen": load(PEN)}.merged(p, true))

static func _plain(rough: float, metal: float) -> StandardMaterial3D:
	var s := StandardMaterial3D.new()
	s.vertex_color_use_as_albedo = true
	s.roughness = rough
	s.metallic = metal
	return s

## neon = tutorial_neon_intensity, pic_neon = the glow of the painted lines (techno_neon_emission on the scene root).
static func make(neon: float, wall_tile: float, floor_tile: float, ceiling_tile: float, pic_neon: float) -> Dictionary:
	var d := {}
	var g := neon * pic_neon
	d["wall"] = _techno("wall", TechnoSurfaces.WALL_PATHS, {"scale": wall_tile, "shift": Vector2(0.0, 0.06), "neon": 2.1 * g})
	d["ceil"] = _techno("ceiling", TechnoSurfaces.CEILING_PATHS, {"scale": ceiling_tile, "neon": 1.7 * g, "dirt": 0.35})
	d["deck"] = _techno("floor", TechnoSurfaces.FLOOR_PATHS, {"scale": floor_tile, "shift": Vector2(0.5, 0.0), "neon": 1.25 * g, "dirt": 0.75, "metal": 0.4, "normal_strength": 0.8})
	d["frame"] = _steel({"scale": 0.55})
	d["panel"] = _steel({"scale": 0.75, "metal": 0.35, "pen_amount": 0.5})
	d["pipe"] = _steel({"scale": 0.9, "metal": 0.65, "rough_mult": 0.55, "pen_amount": 0.35})
	d["hazard"] = _steel({"scale": 0.8, "metal": 0.15, "stripes": 1.0})
	d["grate"] = shader("grating", {"grime": tex("grime")})
	d["glass"] = shader("glass", {"grime": tex("grime")})
	d["pad"] = _steel({"scale": 1.3, "metal": 0.0, "rough_mult": 1.15, "pen_amount": 0.8})
	d["rubber"] = _plain(0.62, 0.0)
	d["chrome"] = _plain(0.24, 0.9)
	d["neon"] = shader("neon", {"energy": 1.75 * neon})
	d["lamp"] = shader("neon", {"energy": 2.5 * lerpf(1.0, neon, 0.35), "ripple": 0.03})
	d["lane"] = shader("lane", {"grime": tex("grime"), "energy": 1.15 * neon})
	d["screen"] = shader("screen", {"energy": 1.1 * lerpf(1.0, neon, 0.5)})
	return d
