extends RefCounted
## Materials of the Biodome Forest (jungle_car_1). Shaders live in assets/biodome/shaders, textures in assets/biodome/tex
## (copied from the project's own Pirate Map / Lost City texture sets) and assets/biodome/trees (Quaternius tree pack).

const SH := "res://assets/biodome/shaders/"
const TX := "res://assets/biodome/tex/"
const TR := "res://assets/biodome/trees/"

static var _cache: Dictionary = {}

static func tex(name: String) -> Texture2D:
	var p := (TX + name) if not name.begins_with("res://") else name
	if not _cache.has(p):
		_cache[p] = load(p) if ResourceLoader.exists(p) else null
	return _cache[p]

static func shader(name: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SH + name + ".gdshader")
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

static func ground() -> ShaderMaterial:
	return shader("ground", {"turf_a": tex("turf_a.png"), "turf_n": tex("turf_n.png"), "dirt_a": tex("sand_a.png"), "dirt_n": tex("sand_n.png"),
		"rock_a": tex("rock_a.png"), "rock_n": tex("rock_n.png"), "noise_tex": tex("foam.png")})

static func water() -> ShaderMaterial:
	var m := shader("water", {"noise_tex": tex("foam.png")})
	m.render_priority = 1
	return m

static func glass(opacity: float) -> ShaderMaterial:
	var m := shader("glass", {"noise_tex": tex("foam.png"), "opacity": opacity})
	m.render_priority = 2
	return m

static func glass_shadow() -> ShaderMaterial:
	return shader("glass_shadow", {"noise_tex": tex("foam.png")})

static func rock(moss: float = 1.0) -> ShaderMaterial:
	return shader("rock", {"rock_a": tex("rock_a.png"), "rock_n": tex("rock_n.png"), "rock_r": tex("rock_r.png"), "turf_a": tex("turf_a.png"),
		"noise_tex": tex("foam.png"), "moss": moss})

static func bark(moss: float = 0.8, glow: float = 0.0, wind: float = 0.0, tint := Color(0.82, 0.72, 0.62)) -> ShaderMaterial:
	return shader("bark", {"bark_a": tex("bark_a.png"), "bark_n": tex("bark_n.png"), "turf_a": tex("turf_a.png"), "noise_tex": tex("foam.png"),
		"moss": moss, "glow": glow, "wind": wind, "tint": tint})

static func wood_end() -> ShaderMaterial:
	return shader("wood_end", {"noise_tex": tex("foam.png")})

static func plant(glow: float = 0.0, glow_col := Color(0.3, 0.9, 1.0), wind: float = 1.0) -> ShaderMaterial:
	return shader("plant", {"glow": glow, "glow_col": glow_col, "wind": wind})

static func leaf_card(tex_name: String, tint := Color(1, 1, 1)) -> ShaderMaterial:
	return shader("leaf_card", {"leaf_tex": tex(TR + tex_name), "tint": tint})

static func tree_bark(birch: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex(TR + ("Birch_Bark.png" if birch else "Tree_Bark.jpg"))
	m.albedo_color = Color(0.95, 0.95, 0.93) if birch else Color(0.78, 0.7, 0.66)
	m.roughness = 0.95
	return m

## Painted structural steel (dome ribs, airlock, EXIT frame): world triplanar so long ribs never stretch.
static func steel(col := Color(0.66, 0.69, 0.7), rusty: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex("rust_a.png" if rusty else "iron_a.png")
	m.normal_enabled = true
	m.normal_texture = tex("rust_n.png" if rusty else "iron_n.png")
	m.albedo_color = col
	m.metallic = 0.55
	m.roughness = 0.55
	if not rusty:
		m.roughness_texture = tex("iron_r.png")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.6
	return m

static func timber() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex("timber_a.png")
	m.normal_enabled = true
	m.normal_texture = tex("timber_n.png")
	m.roughness_texture = tex("timber_r.png")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.albedo_color = Color(0.82, 0.74, 0.64)
	m.uv1_scale = Vector3(0.45, 0.45, 0.45)
	return m

static func concrete() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex("concrete_a.png")
	m.normal_enabled = true
	m.normal_texture = tex("concrete_n.png")
	m.albedo_color = Color(0.66, 0.68, 0.64)
	m.roughness = 0.9
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.35
	return m

static func neon(col: Color, energy: float = 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col * 0.3
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.3
	return m

static func telegraph() -> ShaderMaterial:
	return shader("telegraph", {"noise_tex": tex("foam.png")})
