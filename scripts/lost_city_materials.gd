extends RefCounted
## Materials for the Lost City car, keyed by the names the mesh kit uses. Vertex colour tints every one of them;
## vertex alpha raises how rusted a painted or metal part is.

const TEX := "res://assets/lost_city/tex/"
const SH := "res://assets/lost_city/shaders/"

static func tex(n: String) -> Texture2D:
	return load(TEX + n + ".png") as Texture2D

static func _weather(t: String, scale: float, p: Dictionary, sheet: bool = false) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load(SH + ("weather_sheet" if sheet else "weather") + ".gdshader")
	sm.set_shader_parameter("tex_a", tex(t + "_a"))
	sm.set_shader_parameter("tex_n", tex(t + "_n"))
	sm.set_shader_parameter("grime", tex("grime"))
	sm.set_shader_parameter("rust_a", tex("rust_a"))
	sm.set_shader_parameter("scale", scale)
	for k: String in p:
		sm.set_shader_parameter(k, p[k])
	return sm

static func _plain(rough: float, metal: float, two_sided: bool = false) -> StandardMaterial3D:
	var s := StandardMaterial3D.new()
	s.vertex_color_use_as_albedo = true
	s.roughness = rough
	s.metallic = metal
	s.metallic_specular = 0.5
	if two_sided:
		s.cull_mode = BaseMaterial3D.CULL_DISABLED
	return s

static func _shader(n: String, p: Dictionary) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load(SH + n + ".gdshader")
	for k: String in p:
		sm.set_shader_parameter(k, p[k])
	return sm

static func build() -> Dictionary:
	var g := tex("grime")
	var d := {}
	d["concrete"] = _weather("concrete", 0.33, {"streak_amount": 0.8, "grime_amount": 0.75, "moss_amount": 0.3})
	d["brick"] = _weather("brick", 0.42, {"streak_amount": 0.7, "grime_amount": 0.75, "moss_amount": 0.25})
	d["sidewalk"] = _weather("sidewalk", 0.25, {"streak_amount": 0.0, "grime_amount": 0.7, "moss_amount": 0.45})
	d["ballast"] = _weather("ballast", 1.15, {"streak_amount": 0.0, "grime_amount": 0.6, "moss_amount": 0.25})
	d["wood"] = _weather("wood", 0.7, {"streak_amount": 0.2, "grime_amount": 0.5, "moss_amount": 0.1})
	d["paint"] = _weather("paint", 0.5, {"rust_amount": 0.31, "streak_amount": 0.55, "grime_amount": 0.55, "moss_amount": 0.05, "rough_mult": 0.75, "rust_tint": Vector3(1.75, 1.3, 1.05)})
	d["rustmetal"] = _weather("paint", 0.5, {"rust_amount": 0.47, "streak_amount": 0.45, "grime_amount": 0.5, "moss_amount": 0.05, "metal": 0.25, "rough_mult": 0.8})
	d["sheet"] = _weather("corrugated", 1.0, {"use_uv": true, "rust_amount": 0.33, "streak_amount": 0.6, "grime_amount": 0.5, "moss_amount": 0.1, "metal": 0.2}, true)
	d["cloth"] = _weather("concrete", 0.9, {"streak_amount": 0.5, "grime_amount": 0.6, "moss_amount": 0.05, "normal_strength": 0.5}, true)
	d["glass"] = _plain(0.12, 0.0, true)
	d["metal"] = _plain(0.55, 0.5)
	d["rubber"] = _plain(0.95, 0.0)
	(d["rubber"] as StandardMaterial3D).metallic_specular = 0.12
	d["bag"] = _plain(0.3, 0.0)
	(d["rubber"] as StandardMaterial3D).albedo_color = Color(0.4, 0.38, 0.36)
	(d["bag"] as StandardMaterial3D).albedo_color = Color(0.3, 0.3, 0.3)
	(d["glass"] as StandardMaterial3D).albedo_color = Color(0.75, 0.7, 0.66)
	(d["glass"] as StandardMaterial3D).metallic_specular = 0.32
	d["asphalt"] = _weather("asphalt", 0.25, {"streak_amount": 0.0, "grime_amount": 0.7, "moss_amount": 0.25})
	d["neon"] = _shader("neon", {"energy": 2.4})
	d["neon_dim"] = _shader("neon", {"energy": 0.28})
	d["ivy"] = _shader("foliage", {"tex": tex("ivy"), "sway": 0.02})
	d["grass"] = _shader("foliage", {"tex": tex("grass"), "sway": 0.05})
	d["decal"] = _shader("paint", {"grime": g})
	d["tower"] = _shader("tower", {"tex_a": tex("tower_a"), "tex_e": tex("tower_e"), "grime": g})
	d["road"] = _shader("road", {"tex_a": tex("asphalt_a"), "tex_n": tex("asphalt_n"), "gravel_a": tex("ballast_a"), "gravel_n": tex("ballast_n"), "grime": g})
	return d
