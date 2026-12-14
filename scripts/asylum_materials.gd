extends RefCounted
## Materials of the Undead Asylum car (asylum_car_1). The PBR sets in res://assets/asylum/tex/ are baked by
## scripts/tools/bake_asylum_textures.gd. register() also files them in the pirate geometry kit's shared material table under
## asylum ids, so the courtyard is modelled with that kit (bevelled blocks, lathes, chains) without changing it.
## Every material multiplies its texture by the kit's vertex colour, which the builder uses to vary each block / slab / urn.

const Kit := preload("res://scripts/pirate_kit.gd")
const TEX := "res://assets/asylum/tex/"
const FLAME_SHADER := "res://assets/asylum/shaders/flame.gdshader"

static var _cache: Dictionary = {}

## Ids used by the courtyard builder.
const ASHLAR := &"asy_ashlar"
const SLAB := &"asy_slab"
const RUBBLE := &"asy_rubble"
const CLAY := &"asy_clay"
const CLAY_IN := &"asy_clay_in"
const IRON := &"asy_iron"
const WOOD := &"asy_wood"
const SOOT := &"asy_soot"
const BONE := &"asy_bone"
const ROPE := &"asy_rope"
const SKYLIGHT := &"asy_skylight"
const DIRT := &"asy_dirt"

static func register() -> void:
	for id: StringName in [ASHLAR, SLAB, RUBBLE, CLAY, CLAY_IN, IRON, WOOD, SOOT, BONE, ROPE, SKYLIGHT, DIRT]:
		Kit._mats[id] = get_mat(id)

static func get_mat(id: StringName) -> Material:
	if _cache.has(id):
		return _cache[id]
	var m: Material
	match id:
		ASHLAR:
			m = _pbr("ashlar", 0.5, Color(0.92, 0.91, 0.9), 1.0)
		SLAB:
			m = _pbr("ashlar", 0.42, Color(0.74, 0.73, 0.72), 1.15)
		RUBBLE:
			m = _pbr("rubble", 0.42, Color(0.95, 0.94, 0.93), 1.3)
		CLAY:
			m = _pbr("clay", 1.4, Color(1, 1, 1), 0.8)
		CLAY_IN:
			var c := _pbr("clay", 1.4, Color(0.25, 0.17, 0.13), 0.8)
			c.cull_mode = BaseMaterial3D.CULL_FRONT # inside of a broken jar
			m = c
		IRON:
			var i := Kit.mat(&"iron").duplicate() as StandardMaterial3D
			i.albedo_color = Color(0.62, 0.6, 0.6)
			m = i
		WOOD:
			var w := Kit.mat(&"timber").duplicate() as StandardMaterial3D
			w.albedo_color = Color(0.42, 0.36, 0.32)
			m = w
		SOOT:
			m = _flat(Color(0.03, 0.028, 0.026), 0.95, 0.0)
		BONE:
			m = _flat(Color(0.62, 0.58, 0.49), 0.75, 0.0)
		ROPE:
			m = Kit.mat(&"rope")
		DIRT:
			var d := _pbr("rubble", 0.9, Color(0.32, 0.3, 0.28), 0.6)
			m = d
		SKYLIGHT:
			var s := StandardMaterial3D.new()
			s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			s.albedo_color = Color(1.25, 1.3, 1.4)
			s.vertex_color_use_as_albedo = true
			m = s
	_cache[id] = m
	return m

static func _pbr(set_name: String, uv: float, col: Color, normal_k: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.albedo_texture = load(TEX + set_name + "_a.png")
	m.normal_enabled = true
	m.normal_texture = load(TEX + set_name + "_n.png")
	m.normal_scale = normal_k
	var r: Texture2D = load(TEX + set_name + "_r.png")
	m.roughness_texture = r
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.roughness = 1.0
	m.ao_enabled = true
	m.ao_texture = r
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.ao_light_affect = 0.6
	m.uv1_scale = Vector3(uv, uv, 1.0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

static func _flat(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

## Flickering fire card (billboarded around Y in the shader). One material per flame so each burns out of step.
static func flame(seed_v: float, energy: float = 1.0) -> ShaderMaterial:
	if not _cache.has(&"flame_noise"):
		var n := FastNoiseLite.new()
		n.frequency = 0.02
		n.fractal_octaves = 3
		var t := NoiseTexture2D.new()
		t.width = 128
		t.height = 128
		t.seamless = true
		t.noise = n
		_cache[&"flame_noise"] = t
	var sm := ShaderMaterial.new()
	sm.shader = load(FLAME_SHADER)
	sm.set_shader_parameter("noise_tex", _cache[&"flame_noise"])
	sm.set_shader_parameter("seed", seed_v)
	sm.set_shader_parameter("energy", energy)
	return sm
