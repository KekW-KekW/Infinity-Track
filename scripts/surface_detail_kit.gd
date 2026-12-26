extends Resource
## Surface Detail Kit: ONE shared material / lighting helper for the Horse Race car (horse_car_1) and the Go-Kart car (kart_car_1).
## Visual pass only: it never touches collision, physics layers, race rules, steering or payouts.
##
## Usage (a car does this once, before it builds materials):
##   const DetailKit := preload("res://scripts/surface_detail_kit.gd")
##   var _kit = DetailKit.new()
##   _kit.configure_from(self)                  # copies every exported value below from the car that owns the same names
##   _kit.tune_environment(env, sun)            # ACES, glow, SSAO, soft PSSM shadows
##   _kit.apply_pbr_detail(material, "rail_wood")   # noise albedo + normal + roughness + AO + rim + SSS from a preset
##
## The ten layers: 1 noise albedo, 2 noise normal map, 3 noise roughness, 4 per-material AO (+ SSAO in tune_environment),
## 5 soft directional shadows (tune_environment), 6 subsurface scattering (Forward+ only, rim fallback elsewhere),
## 7 caustics (caustics_material()), 8 fresnel rim, 9 emissive bloom (emission_scale() + tune_environment glow),
## 10 ACES filmic tone mapping (tune_environment).
##
## Noise is sampled triplanar in OBJECT space on purpose: merged static meshes in these cars carry no UVs, and object space
## moves with the car's wobble, so the detail never swims or shears.
##
## Notes on what StandardMaterial3D cannot do: its rim has no exponent and no free colour (rim_tint only blends toward the
## albedo), so rim_power drives the fresnel in the cars' own shaders (water, flags, kart gloss), and "cool / warm" rim comes
## from the albedo-tinted rim of the metal / paint it sits on.

const CONFIG_KEYS: PackedStringArray = [
	"surface_detail_enabled", "detail_quality_tier", "noise_scale", "noise_octaves", "noise_seed", "albedo_variation_strength",
	"normal_bump_strength", "roughness_base", "roughness_variation", "kart_paint_roughness", "ao_texture_strength", "ssao_enabled",
	"ssao_radius", "ssao_intensity", "sun_shadow_enabled", "shadow_max_distance", "shadow_blur", "sun_angular_distance",
	"shadow_split_count", "caustics_enabled", "caustics_speed", "caustics_strength", "caustics_scale", "rim_enabled", "rim_power",
	"rim_strength", "emission_energy_scale", "glow_enabled", "glow_intensity", "glow_bloom", "glow_hdr_threshold",
	"tonemap_aces_enabled", "tonemap_exposure", "tonemap_white", "sss_enabled", "sss_strength", "sss_transmittance_boost",
	"horse_coat_dapple_strength", "track_rut_depth", "kart_scuff_amount", "aces_sun_compensation",
]

@export_group("Quality")
## Master switch. Off = every call below returns the material / environment untouched.
@export var surface_detail_enabled: bool = true
## 0 = off, 1 = low (albedo + roughness + rim only, 2 shadow splits, no SSAO / SSS / caustics), 2 = high (everything).
@export_range(0, 2) var detail_quality_tier: int = 2
@export_group("Noise")
@export var noise_scale: float = 1.0
@export_range(1, 6) var noise_octaves: int = 4
@export var noise_seed: int = 1337
@export_range(0.0, 1.0, 0.01) var albedo_variation_strength: float = 0.25
@export var normal_bump_strength: float = 1.0
@export_range(0.0, 1.0, 0.01) var roughness_base: float = 0.6
@export_range(0.0, 1.0, 0.01) var roughness_variation: float = 0.25
@export_range(0.0, 1.0, 0.01) var kart_paint_roughness: float = 0.3
@export_group("Ambient Occlusion")
@export_range(0.0, 1.0, 0.01) var ao_texture_strength: float = 0.6
@export var ssao_enabled: bool = true
@export var ssao_radius: float = 1.2
@export var ssao_intensity: float = 1.5
@export_group("Shadows")
@export var sun_shadow_enabled: bool = true
@export var shadow_max_distance: float = 80.0
@export var shadow_blur: float = 1.5
@export var sun_angular_distance: float = 0.6
@export_range(1, 4) var shadow_split_count: int = 4
@export_group("Caustics")
@export var caustics_enabled: bool = true
@export var caustics_speed: float = 0.15
@export var caustics_strength: float = 0.5
@export var caustics_scale: float = 1.0
@export_group("Rim")
@export var rim_enabled: bool = true
@export var rim_power: float = 3.0
@export_range(0.0, 1.0, 0.01) var rim_strength: float = 0.6
@export_group("Emission & Glow")
@export var emission_energy_scale: float = 1.5
@export var glow_enabled: bool = true
@export var glow_intensity: float = 0.8
@export var glow_bloom: float = 0.15
@export var glow_hdr_threshold: float = 1.0
@export_group("Tone Mapping")
@export var tonemap_aces_enabled: bool = true
## Multiplier on the car's own exposure (1.0 = keep the exposure the car already had).
@export var tonemap_exposure: float = 1.0
@export var tonemap_white: float = 6.0
## ACES is a little darker than Filmic: the sun energy is multiplied by this when ACES was switched on by this kit (1.0 = off).
@export var aces_sun_compensation: float = 1.0
@export_group("Subsurface")
@export var sss_enabled: bool = true
@export_range(0.0, 1.0, 0.01) var sss_strength: float = 0.35
@export_range(0.0, 1.0, 0.01) var sss_transmittance_boost: float = 0.25
@export_group("Per-surface")
@export_range(0.0, 1.0, 0.01) var horse_coat_dapple_strength: float = 0.3
@export_range(0.0, 1.0, 0.01) var track_rut_depth: float = 0.6
@export_range(0.0, 1.0, 0.01) var kart_scuff_amount: float = 0.4

## Per-surface recipes. Every field is optional (see _preset()).
##  freq / type / size : the noise (type simplex | cellular | perlin | value; size = texture width x height, stretched = grain)
##  uv      : triplanar tiles per metre (before noise_scale)
##  alb     : multiplier on albedo_variation_strength (dapple = true uses horse_coat_dapple_strength instead)
##  chip    : 0..1 paint-chip contrast (sharp dark flecks where the paint has come off)
##  bump    : multiplier on normal_bump_strength          rough : fixed roughness, -1 = keep the material's, -2 = roughness_base,
##  rvar    : multiplier on roughness_variation            -3 = kart_paint_roughness
##  ao      : multiplier on ao_texture_strength            rim / rim_tint : fresnel strength multiplier / blend toward albedo
##  sss     : multiplier on sss_strength (0 = none)        sss_col / skin : transmittance tint / skin mode
const PRESETS := {
	"dirt_track": {"freq": 0.035, "type": "simplex", "uv": 0.35, "alb": 1.5, "bump": 1.8, "rough": 0.93, "rvar": 0.6, "ao": 1.0, "rim": 0.0, "sss": 0.0},
	"grass_infield": {"freq": 0.06, "type": "cellular", "uv": 0.5, "alb": 1.3, "bump": 1.2, "rough": 0.9, "rvar": 0.4, "ao": 0.9, "rim": 0.25, "rim_tint": 0.8, "sss": 0.5, "sss_col": Color(0.55, 0.85, 0.3)},
	"rail_wood": {"freq": 0.02, "type": "simplex", "size": Vector2i(256, 48), "uv": 1.4, "alb": 1.0, "chip": 0.55, "bump": 1.5, "rough": -1.0, "rvar": 0.8, "ao": 1.0, "rim": 0.8, "rim_tint": 0.2, "sss": 0.0},
	"rail_painted_metal": {"freq": 0.03, "type": "simplex", "uv": 0.9, "alb": 0.8, "chip": 0.35, "bump": 0.9, "rough": -1.0, "rvar": 0.9, "ao": 1.0, "rim": 0.8, "rim_tint": 0.4, "sss": 0.0},
	"kart_body_paint": {"freq": 0.05, "type": "perlin", "uv": 1.2, "alb": 0.5, "chip": 0.25, "bump": 0.5, "rough": -3.0, "rvar": 1.0, "ao": 0.8, "rim": 1.0, "rim_tint": 0.7, "sss": 0.0},
	"kart_rubber_tire": {"freq": 0.09, "type": "cellular", "size": Vector2i(128, 256), "uv": 2.2, "alb": 0.6, "bump": 2.2, "rough": -1.0, "rvar": 1.2, "ao": 1.0, "rim": 0.3, "rim_tint": 0.2, "sss": 0.0},
	"kart_visor": {"freq": 0.03, "type": "simplex", "uv": 1.0, "alb": 0.0, "bump": 0.0, "rough": -1.0, "rvar": 0.2, "ao": 0.0, "rim": 1.0, "rim_tint": 0.5, "sss": 0.6, "sss_col": Color(0.4, 0.7, 1.0)},
	"horse_coat": {"freq": 0.07, "type": "cellular", "uv": 1.8, "dapple": true, "bump": 0.8, "rough": -1.0, "rvar": 1.0, "ao": 1.0, "rim": 1.0, "rim_tint": 0.4, "sss": 0.0},
	"leather_tack": {"freq": 0.12, "type": "cellular", "uv": 3.0, "alb": 0.9, "bump": 2.0, "rough": -1.0, "rvar": 0.7, "ao": 1.0, "rim": 0.4, "rim_tint": 0.3, "sss": 0.0},
	"rider_cloth": {"freq": 0.25, "type": "value", "uv": 5.0, "alb": 0.7, "bump": 1.4, "rough": -1.0, "rvar": 0.4, "ao": 0.7, "rim": 0.8, "rim_tint": 0.5, "sss": 0.7, "sss_col": Color(1.0, 0.7, 0.6)},
	"rider_skin": {"freq": 0.08, "type": "simplex", "uv": 3.0, "alb": 0.4, "bump": 0.4, "rough": 0.55, "rvar": 0.3, "ao": 0.6, "rim": 1.0, "rim_tint": 0.6, "sss": 1.0, "sss_col": Color(1.0, 0.45, 0.35), "skin": true},
	"grandstand_concrete": {"freq": 0.03, "type": "simplex", "uv": 0.25, "alb": 1.2, "bump": 1.3, "rough": -2.0, "rvar": 0.8, "ao": 1.0, "rim": 0.0, "sss": 0.0},
	"banner_fabric": {"freq": 0.3, "type": "value", "uv": 4.0, "alb": 0.5, "bump": 1.0, "rough": 0.85, "rvar": 0.3, "ao": 0.5, "rim": 0.9, "rim_tint": 0.6, "sss": 1.0, "sss_col": Color(1.0, 0.8, 0.6)},
}

static var _tex_cache: Dictionary = {}
static var _shader_cache: Dictionary = {}

const CAUSTIC_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D noise_a : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_b : repeat_enable, filter_linear_mipmap;
uniform float speed = 0.15;
uniform float strength = 0.5;
uniform float scale = 1.0;
uniform vec3 tint : source_color = vec3(0.7, 0.95, 1.0);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz * 0.2 * scale;
	float t = TIME * speed;
	float a = texture(noise_a, p + vec2(t, t * 0.6)).r;
	float b = texture(noise_b, p * 1.37 + vec2(-t * 0.8, t * 0.5)).r;
	// cellular F2-F1 is ~0 on cell borders: min-blend the two layers, then invert so the borders glow as a caustic net
	float c = smoothstep(0.62, 0.95, 1.0 - min(a, b));
	ALBEDO = tint * c * c * strength * 2.2;
}
"""

# ---------------------------------------------------------------- public: setup

## Copies every exported value this kit knows by name from `src` (a car) when `src` has a property of the same name.
func configure_from(src: Object) -> void:
	if src == null:
		return
	var names: Dictionary = {}
	for pr: Dictionary in src.get_property_list():
		names[pr["name"]] = true
	for k: String in CONFIG_KEYS:
		if names.has(k):
			set(k, src.get(k))

func active() -> bool:
	return surface_detail_enabled and detail_quality_tier > 0

## True when the project renders with Forward+ (subsurface scattering and SSAO exist only there).
static func forward_plus() -> bool:
	return str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "forward_plus")) == "forward_plus"

## Multiplier for emissive energies (lamps, LED signs, glow lines). 1.0 when the kit is off.
func emission_scale() -> float:
	return emission_energy_scale if active() else 1.0

# ---------------------------------------------------------------- public: noise

static func _type_of(name: String) -> int:
	match name:
		"cellular": return FastNoiseLite.TYPE_CELLULAR
		"perlin": return FastNoiseLite.TYPE_PERLIN
		"value": return FastNoiseLite.TYPE_VALUE
	return FastNoiseLite.TYPE_SIMPLEX_SMOOTH

## Seamless multi-octave noise texture, cached. type = FastNoiseLite.TYPE_*. lo..hi is the grey ramp (so a texture used as
## albedo / roughness / AO can be a gentle multiplier, never a black hole). chip > 0 adds sharp dark flecks (paint chips).
static func make_noise_texture(seed_: int, frequency: float, octaves: int, type: int = FastNoiseLite.TYPE_SIMPLEX_SMOOTH, size: Vector2i = Vector2i(256, 256), as_normal: bool = false, bump: float = 3.0, lo: float = 0.0, hi: float = 1.0, chip: float = 0.0) -> NoiseTexture2D:
	var key := "%d|%.4f|%d|%d|%s|%s|%.2f|%.3f|%.3f|%.2f" % [seed_, frequency, octaves, type, str(size), str(as_normal), bump, lo, hi, chip]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var n := FastNoiseLite.new()
	n.noise_type = type
	n.seed = seed_
	n.frequency = frequency
	n.fractal_octaves = octaves
	if type == FastNoiseLite.TYPE_CELLULAR:
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var t := NoiseTexture2D.new()
	t.width = size.x
	t.height = size.y
	t.seamless = true
	t.noise = n
	if as_normal:
		t.as_normal_map = true
		t.bump_strength = bump
	else:
		var g := Gradient.new()
		if chip > 0.0:
			var dark := lerpf(lo, 0.0, clampf(chip, 0.0, 1.0))
			var mid := lerpf(hi, lo, 0.35)
			var a := 0.30 + 0.1 * clampf(chip, 0.0, 1.0)
			g.set_color(0, Color(dark, dark, dark))
			g.set_color(1, Color(hi, hi, hi))
			g.add_point(a, Color(dark, dark, dark))
			g.add_point(a + 0.08, Color(mid, mid, mid))
			g.add_point(0.75, Color(hi, hi, hi))
		else:
			g.set_color(0, Color(lo, lo, lo))
			g.set_color(1, Color(hi, hi, hi))
		t.color_ramp = g
	_tex_cache[key] = t
	return t

# ---------------------------------------------------------------- public: materials

func _preset(name: String) -> Dictionary:
	var base: Dictionary = {"freq": 0.04, "type": "simplex", "size": Vector2i(256, 256), "uv": 1.0, "alb": 1.0, "dapple": false, "chip": 0.0, "bump": 1.0, "rough": -1.0, "rvar": 1.0, "ao": 1.0, "rim": 0.5, "rim_tint": 0.4, "sss": 0.0, "sss_col": Color(1.0, 0.8, 0.7), "skin": false}
	var src: Dictionary = PRESETS.get(name, PRESETS["rail_painted_metal"])
	base.merge(src, true)
	return base

## Fills a StandardMaterial3D with all the layers its preset asks for. Safe to call twice (a material is only dressed once).
## ShaderMaterials are returned untouched (the cars' own shaders carry their detail). Returns the same material.
func apply_pbr_detail(mat: Material, preset: String, overrides: Dictionary = {}) -> Material:
	if mat == null or not active() or not (mat is StandardMaterial3D):
		return mat
	var m := mat as StandardMaterial3D
	if m.has_meta("sdk_done"):
		return m
	m.set_meta("sdk_done", true)
	var p := _preset(preset)
	p.merge(overrides, true)
	var high := detail_quality_tier >= 2
	var size: Vector2i = p["size"]
	if not high:
		size = Vector2i(maxi(int(size.x * 0.5), 32), maxi(int(size.y * 0.5), 32))
	var type := _type_of(str(p["type"]))
	var freq: float = p["freq"]
	var sd := noise_seed
	var ptex := m.albedo_texture != null
	# ---- 1. albedo variation (triplanar in object space when the mesh has no usable UVs)
	if not ptex:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = false
		m.uv1_scale = Vector3.ONE * noise_scale * float(p["uv"])
		var amt := horse_coat_dapple_strength if bool(p["dapple"]) else albedo_variation_strength * float(p["alb"])
		amt = clampf(amt, 0.0, 0.9)
		if amt > 0.001 or float(p["chip"]) > 0.0:
			m.albedo_texture = make_noise_texture(sd, freq, noise_octaves, type, size, false, 3.0, 1.0 - amt, 1.0, float(p["chip"]) * (1.0 if high else 0.5))
	# ---- 2. normal map from the same noise
	if high and float(p["bump"]) > 0.0 and m.normal_texture == null:
		m.normal_enabled = true
		m.normal_texture = make_noise_texture(sd + 11, freq * 1.7, noise_octaves, type, size, true, 3.0)
		m.normal_scale = clampf(normal_bump_strength * float(p["bump"]), 0.0, 8.0)
	# ---- 3. roughness map
	var rv := clampf(roughness_variation * float(p["rvar"]), 0.0, 0.6)
	var r: float = p["rough"]
	var base_r := m.roughness
	if r >= 0.0:
		base_r = r
	elif r <= -2.5:
		base_r = kart_paint_roughness
	elif r <= -1.5:
		base_r = roughness_base
	if m.roughness_texture == null and rv > 0.001:
		m.roughness_texture = make_noise_texture(sd + 23, freq * 0.8, noise_octaves, type, size, false, 3.0, 1.0 - rv * 2.0, 1.0)
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.roughness = clampf(base_r * (1.0 + rv), 0.02, 1.0)
	else:
		m.roughness = clampf(base_r, 0.02, 1.0)
	# ---- 4. ambient occlusion (cavities); SSAO is switched on in tune_environment()
	var ao := clampf(ao_texture_strength * float(p["ao"]), 0.0, 1.0)
	if high and ao > 0.001 and not m.ao_enabled:
		m.ao_enabled = true
		m.ao_texture = make_noise_texture(sd + 37, freq * 2.3, noise_octaves, FastNoiseLite.TYPE_CELLULAR, size, false, 3.0, 0.3, 1.0)
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.ao_light_affect = ao
	# ---- 8. fresnel rim
	if rim_enabled and float(p["rim"]) > 0.0:
		m.rim_enabled = true
		m.rim = clampf(maxf(m.rim, rim_strength * float(p["rim"])), 0.0, 1.0)
		m.rim_tint = float(p["rim_tint"])
	# ---- 6. subsurface scattering (Forward+), rim / transmittance-like fallback elsewhere
	var sss := sss_strength * float(p["sss"])
	if sss_enabled and sss > 0.001:
		if forward_plus() and high:
			m.subsurf_scatter_enabled = true
			m.subsurf_scatter_strength = clampf(sss, 0.0, 1.0)
			m.subsurf_scatter_skin_mode = bool(p["skin"])
			m.subsurf_scatter_texture = make_noise_texture(sd + 53, freq, noise_octaves, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, size, false, 3.0, 0.45, 1.0)
			m.subsurf_scatter_transmittance_enabled = true
			m.subsurf_scatter_transmittance_color = p["sss_col"]
			m.subsurf_scatter_transmittance_depth = 0.12
			m.subsurf_scatter_transmittance_boost = clampf(sss_transmittance_boost, 0.0, 1.0)
		else:
			m.rim_enabled = true
			m.rim = clampf(maxf(m.rim, sss * 1.6), 0.0, 1.0)
			m.rim_tint = 0.6
	# ---- 9. emissive bloom
	boost_emission(m)
	return m

## Multiplies an emissive StandardMaterial3D's energy by emission_energy_scale (once).
func boost_emission(m: BaseMaterial3D) -> void:
	if m == null or not active() or not m.emission_enabled or m.has_meta("sdk_emit"):
		return
	m.set_meta("sdk_emit", true)
	m.emission_energy_multiplier *= emission_energy_scale

## The animated caustic pattern (two scrolling cellular-noise layers, min-blended), additive and unshaded. Use it as
## `next_pass` of the bed / bank material, or as the material of a slightly raised copy of the surface. null when off.
func caustics_material() -> ShaderMaterial:
	if not active() or not caustics_enabled or detail_quality_tier < 2:
		return null
	if not _shader_cache.has("caustic"):
		var sh := Shader.new()
		sh.code = CAUSTIC_SHADER
		_shader_cache["caustic"] = sh
	var sm := ShaderMaterial.new()
	sm.shader = _shader_cache["caustic"]
	sm.set_shader_parameter("noise_a", make_noise_texture(noise_seed + 71, 0.02, 2, FastNoiseLite.TYPE_CELLULAR, Vector2i(256, 256), false, 3.0, 0.0, 1.0))
	sm.set_shader_parameter("noise_b", make_noise_texture(noise_seed + 72, 0.026, 2, FastNoiseLite.TYPE_CELLULAR, Vector2i(256, 256), false, 3.0, 0.0, 1.0))
	sm.set_shader_parameter("speed", caustics_speed)
	sm.set_shader_parameter("strength", caustics_strength)
	sm.set_shader_parameter("scale", caustics_scale)
	sm.render_priority = 1
	return sm

# ---------------------------------------------------------------- public: world

## ACES tone mapping, glow (only HDR emissives bloom), SSAO and soft PSSM sun shadows. `sun` may be null.
## tonemap_exposure multiplies whatever exposure the environment already has, so the car's own grading is kept.
func tune_environment(env: Environment, sun: DirectionalLight3D) -> void:
	if not active():
		return
	var high := detail_quality_tier >= 2
	if env != null:
		if tonemap_aces_enabled:
			var was_aces := env.tonemap_mode == Environment.TONE_MAPPER_ACES
			env.tonemap_mode = Environment.TONE_MAPPER_ACES
			if not env.has_meta("sdk_exposure"):
				env.set_meta("sdk_exposure", env.tonemap_exposure)
			env.tonemap_exposure = float(env.get_meta("sdk_exposure")) * tonemap_exposure
			env.tonemap_white = tonemap_white
			if sun != null and not was_aces and not sun.has_meta("sdk_energy"):
				sun.set_meta("sdk_energy", sun.light_energy)
				sun.light_energy *= aces_sun_compensation
		env.glow_enabled = glow_enabled
		if glow_enabled:
			env.glow_intensity = glow_intensity
			env.glow_bloom = glow_bloom
			env.glow_hdr_threshold = glow_hdr_threshold
		env.ssao_enabled = ssao_enabled and high and forward_plus()
		if env.ssao_enabled:
			env.ssao_radius = ssao_radius
			env.ssao_intensity = ssao_intensity
	if sun != null and sun_shadow_enabled:
		sun.shadow_enabled = true
		var splits := shadow_split_count if high else mini(shadow_split_count, 2)
		match splits:
			1: sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			2, 3: sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			_: sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = shadow_max_distance
		sun.directional_shadow_blend_splits = true
		sun.directional_shadow_fade_start = 0.8
		sun.shadow_blur = shadow_blur
		sun.light_angular_distance = sun_angular_distance
		sun.shadow_bias = 0.04
		sun.shadow_normal_bias = 1.2
