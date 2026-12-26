extends RefCounted
## Materials of the Backrooms Car (backrooms_car_1). Shaders live in res://assets/backrooms/shaders/; textures are the car's own
## backrooms_wall.png / backrooms_floor.png plus the Lost City rust, grime and wood sets and the pirate timber set (all already in
## the project). register() files them in the pirate geometry kit's shared material table under br_ ids, so the hall is modelled
## with that kit (bevelled boxes, beams, tubes) without changing it. Kit geometry carries a vertex colour (its `tint`), which the
## metal, cardboard and plastic materials use as their paint colour.

const Kit := preload("res://scripts/pirate_kit.gd")
const SH := "res://assets/backrooms/shaders/"
const WALL_TEX := "res://assets/backrooms/backrooms_wall.png"
const FLOOR_TEX := "res://assets/backrooms/backrooms_floor.png"
const GRIME := "res://assets/lost_city/tex/grime.png"
const RUST_A := "res://assets/lost_city/tex/rust_a.png"
const RUST_N := "res://assets/lost_city/tex/rust_n.png"
const TIMBER_A := "res://assets/pirate/tex/timber_a.png"
const TIMBER_N := "res://assets/pirate/tex/timber_n.png"

const WALLPAPER := &"br_wallpaper"
const WALLPAPER_TALL := &"br_wallpaper_tall"
const PARTITION := &"br_partition"
const TRIM := &"br_trim"
const BASEBOARD := &"br_baseboard"
const CARPET := &"br_carpet"
const CEILING := &"br_ceiling"
const GRATE_Z := &"br_grate_z"
const GRATE_X := &"br_grate_x"
const STEEL := &"br_steel"
const PAINTED := &"br_painted"
const CHROME := &"br_chrome"
const DOOR_LEAF := &"br_door_leaf"
const WOOD := &"br_wood"
const CARDBOARD := &"br_cardboard"
const PLASTIC := &"br_plastic"
const SCREEN := &"br_screen"
const DRYWALL := &"br_drywall"
const TILE_BITS := &"br_tile_bits"
const HAZARD := &"br_hazard"
const TREAD := &"br_tread"
const VOID := &"br_void"
const RUBBER := &"br_rubber"
const BELLOWS := &"br_bellows"
const GLASS := &"br_glass"
const SIGN_GREEN := &"br_sign_green"
const LAMP_RED := &"br_lamp_red"
const LAMP_GREEN := &"br_lamp_green"
const LAMP_AMBER := &"br_lamp_amber"
const TENDRIL := &"br_tendril"
const NEON_CYAN := &"neon_cyan"
const NEON_MAGENTA := &"neon_magenta"

static var _cache: Dictionary = {}
static var world_scale: float = 1.0

static func register(scale: float = 1.0) -> void:
	if not is_equal_approx(scale, world_scale):
		_cache.clear()
	world_scale = scale
	for id: StringName in [WALLPAPER, WALLPAPER_TALL, PARTITION, TRIM, BASEBOARD, CARPET, CEILING, GRATE_Z, GRATE_X, STEEL, PAINTED, CHROME,
			DOOR_LEAF, WOOD, CARDBOARD, PLASTIC, SCREEN, DRYWALL, TILE_BITS, HAZARD, TREAD, VOID, RUBBER, BELLOWS, SIGN_GREEN, LAMP_RED, LAMP_GREEN, LAMP_AMBER]:
		Kit._mats[id] = get_mat(id)

## For the creatures' kit meshes only: leaves the hall's materials (and their scale) alone.
static func register_creature_mats() -> void:
	Kit._mats[DRYWALL] = get_mat(DRYWALL)
	if not Kit._mats.has(TENDRIL):
		Kit._mats[TENDRIL] = tendril()

static func _tex(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

static func _shader(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SH + file) as Shader
	return m

static func _metal(tint: Color, rust: float, metal: float, rough: float, object_space: bool = false) -> ShaderMaterial:
	var m := _shader("br_metal.gdshader")
	m.set_shader_parameter("rust_a", _tex(RUST_A))
	m.set_shader_parameter("rust_n", _tex(RUST_N))
	m.set_shader_parameter("grime", _tex(GRIME))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("rust_amount", rust)
	m.set_shader_parameter("metal", metal)
	m.set_shader_parameter("rough", rough)
	m.set_shader_parameter("object_space", object_space)
	m.set_shader_parameter("world_scale", world_scale)
	return m

static func _wallpaper(top_y: float, partition: bool) -> ShaderMaterial:
	var m := _shader("br_wallpaper.gdshader")
	m.set_shader_parameter("pattern", _tex(WALL_TEX))
	m.set_shader_parameter("grime", _tex(GRIME))
	m.set_shader_parameter("top_y", top_y * world_scale)
	m.set_shader_parameter("world_scale", world_scale)
	m.set_shader_parameter("partition", partition)
	return m

static func _plain(col: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

static func _lamp(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m

static func get_mat(id: StringName) -> Material:
	if _cache.has(id):
		return _cache[id]
	var m: Material
	match id:
		WALLPAPER: # hull walls: wallpaper runs up to the pipe tray
			m = _wallpaper(4.2, false)
		WALLPAPER_TALL:
			m = _wallpaper(4.2, false)
		PARTITION: # maze partitions (MultiMesh; INSTANCE_CUSTOM carries the no-collision flag)
			m = _wallpaper(2.6, true)
		TRIM: # mustard-brown painted cap rail on top of the partitions
			m = _metal(Color(0.46, 0.36, 0.17), 0.05, 0.2, 0.55)
		BASEBOARD:
			m = _plain(Color(0.2, 0.14, 0.08), 0.75)
		CARPET:
			var c := _shader("br_carpet.gdshader")
			c.set_shader_parameter("weave", _tex(FLOOR_TEX))
			c.set_shader_parameter("grime", _tex(GRIME))
			c.set_shader_parameter("world_scale", world_scale)
			m = c
		CEILING:
			var c := _shader("br_ceiling.gdshader")
			c.set_shader_parameter("world_scale", world_scale)
			m = c
		GRATE_Z, GRATE_X:
			var g := _shader("br_grate.gdshader")
			g.set_shader_parameter("rust", _tex(RUST_A))
			g.set_shader_parameter("along_z", id == GRATE_Z)
			g.set_shader_parameter("world_scale", world_scale)
			m = g
		STEEL: # structural steel: trusses, columns, pipes, trays (vertex colour = paint)
			m = _metal(Color(1, 1, 1), 0.2, 0.55, 0.5)
		PAINTED: # painted sheet steel: electrical boxes, frames, filing cabinets
			m = _metal(Color(1, 1, 1), 0.08, 0.3, 0.55)
		CHROME: # handrails, bare worn steel
			m = _metal(Color(0.85, 0.86, 0.88), 0.1, 0.9, 0.3)
		DOOR_LEAF:
			m = _metal(Color(1, 1, 1), 0.12, 0.45, 0.48, true)
		WOOD: # desks: oiled timber, triplanar so any model takes it
			var w := StandardMaterial3D.new()
			w.albedo_texture = _tex(TIMBER_A)
			w.normal_enabled = true
			w.normal_texture = _tex(TIMBER_N)
			w.albedo_color = Color(0.78, 0.5, 0.33)
			w.roughness = 0.62
			w.uv1_triplanar = true
			w.uv1_scale = Vector3.ONE * 1.4
			w.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			m = w
		CARDBOARD:
			var cb := _plain(Color(1, 1, 1), 0.92)
			cb.vertex_color_is_srgb = true
			m = cb
		PLASTIC:
			var p := _plain(Color(1, 1, 1), 0.6)
			p.vertex_color_is_srgb = true
			m = p
		SCREEN: # dead CRT glass
			var s := StandardMaterial3D.new()
			s.albedo_color = Color(0.03, 0.04, 0.035)
			s.roughness = 0.08
			s.metallic_specular = 0.8
			s.emission_enabled = true
			s.emission = Color(0.02, 0.05, 0.03)
			m = s
		DRYWALL:
			var d := _plain(Color(0.86, 0.84, 0.78), 0.95)
			d.vertex_color_is_srgb = true
			m = d
		TILE_BITS:
			var t := _plain(Color(0.78, 0.75, 0.64), 0.95)
			t.vertex_color_is_srgb = true
			m = t
		HAZARD:
			m = _shader("br_hazard.gdshader")
		TREAD: # gangway footplates: diamond plate
			var t := _shader("br_tread.gdshader")
			t.set_shader_parameter("rust_a", _tex(RUST_A))
			t.set_shader_parameter("grime", _tex(GRIME))
			t.set_shader_parameter("world_scale", world_scale)
			m = t
		VOID: # what's behind the missing ceiling and inside the drains
			var v := StandardMaterial3D.new()
			v.albedo_color = Color(0.012, 0.011, 0.01)
			v.roughness = 1.0
			m = v
		RUBBER:
			m = _plain(Color(0.07, 0.065, 0.06), 0.9)
		GLASS: # airlock portholes: smoked, smeared glass
			var g := StandardMaterial3D.new()
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.albedo_color = Color(0.1, 0.12, 0.11, 0.22)
			g.roughness = 0.12
			g.metallic_specular = 0.9
			g.albedo_texture = _tex(GRIME)
			g.uv1_scale = Vector3(0.6, 0.6, 1.0)
			m = g
		BELLOWS: # gangway bellows: dusty black rubber canvas (vertex colour darkens the fold valleys)
			var bl := _plain(Color(0.2, 0.19, 0.17), 0.88)
			bl.cull_mode = BaseMaterial3D.CULL_DISABLED
			m = bl
		SIGN_GREEN:
			m = _lamp(Color(0.35, 2.6, 0.75))
		LAMP_RED:
			m = _lamp(Color(2.6, 0.32, 0.55))
		LAMP_GREEN:
			m = _lamp(Color(0.4, 2.4, 0.7))
		LAMP_AMBER:
			m = _lamp(Color(2.4, 1.4, 0.3))
		_:
			m = Kit.mat(id)
	_cache[id] = m
	return m

## Fluorescent troffer lens. `energy` 0 = dead. Faulty panels get their own copy (see backrooms_car_1.gd).
static func panel_light(energy: float, size: Vector2) -> ShaderMaterial:
	var m := _shader("br_panel_light.gdshader")
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("panel", size)
	return m

static func paper() -> ShaderMaterial:
	return _shader("br_paper.gdshader")

static func smoke() -> ShaderMaterial:
	return _shader("br_smoke.gdshader")

static func tendril() -> ShaderMaterial:
	return _shader("br_tendril.gdshader")
