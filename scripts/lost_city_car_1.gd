extends "res://scripts/car_base.gd"
## LOST CITY: a ruined avenue with the train line running down the middle, built after the owner's two pictures (top-down
## blueprint and street view). Replaces the Zombie Car. Zombies wait between the wrecks, under the broken overpass, in the side
## streets and at the gate; the Mutant holds the far end. The gate opens once every zombie and the Mutant are down.
## Geometry: lost_city_builder.gd (layout) + lost_city_buildings / _vehicles / _props / _meshes.gd, materials in
## lost_city_materials.gd. Zombies: lost_city_zombie.gd (the Zombie Car's Mixamo zombies). Boss: mutant_boss.gd.

const Builder := preload("res://scripts/lost_city_builder.gd")
const Mats := preload("res://scripts/lost_city_materials.gd")
const SHADERS := "res://assets/lost_city/shaders/"
const INK_LAYER := 1 << 19
const ZombieScript := preload("res://scripts/lost_city_zombie.gd")
const BossScript := preload("res://scripts/mutant_boss.gd")
const Nav := preload("res://scripts/lost_city_nav.gd")
const GPLostCity := preload("res://scripts/graphics_kit/gp_lost_city.gd")
const Phase2 := preload("res://scripts/mutant_phase2.gd")
const RUNNER_HP := 0.6
const BRUTE_HP := 4.0
## Share of the player's max health a full-strength Mutant hit takes (the other bosses use the same).
const BOSS_DAMAGE := 0.2
const BOSS_SPOT := Vector3(0.0, 0.0, -89.5)
## [x, z, kind (0 shambler, 1 runner, 2 brute), group]. The first 8 are the old Zombie Car's crowd.
const BASE_ZOMBIES := [
	[0.6, -13.0, 0, 2], [-8.6, -7.0, 0, 0], [8.2, -15.0, 0, 3], [-12.6, -27.0, 0, 5], [0.8, -44.5, 0, 7],
	[-1.8, -19.5, 1, 2], [9.2, -28.6, 1, 4], [-6.8, -29.5, 2, 5],
]
## The extra crowd, ordered so that a smaller extra_zombie_count still leaves them spread over the whole city.
const EXTRA_ZOMBIES := [
	[-17.4, -7.2, 0, 1], [12.8, -27.8, 0, 4], [-5.2, -56.5, 0, 9], [17.5, -82.6, 0, 12], [-9.6, -43.2, 0, 6], [7.2, -62.5, 2, 10],
	[-9.8, -5.0, 0, 0], [10.4, -19.6, 0, 3], [-12.2, -46.6, 0, 6], [-16.8, -82.4, 0, 11], [1.8, -49.6, 1, 7], [5.2, -86.8, 0, 13],
	[1.8, -16.6, 0, 2], [-11.8, -31.4, 0, 5], [14.0, -46.8, 0, 8], [-9.2, -60.4, 0, 9], [10.2, -70.4, 0, 10], [-6.2, -87.6, 0, 13],
	[-19.2, -8.4, 0, 1], [7.4, -34.6, 0, 4], [-18.2, -44.8, 0, 6], [4.2, -58.4, 0, 9], [19.0, -81.2, 1, 12], [-9.4, -91.4, 0, 13],
	[12.6, -12.4, 1, 3], [18.4, -43.2, 0, 8], [-11.4, -66.2, 1, 9], [-6.0, -73.0, 0, 10], [9.4, -92.2, 2, 13], [-18.8, -80.8, 0, 11],
]

@export_group("Lost City")
## Size of the whole city (streets, buildings, wrecks, distances). 1 = the blueprint at real-world size.
@export_range(0.6, 2.0, 0.05) var lost_city_scale: float = 1.0
## Thickness of the haze down the avenue.
@export_range(0.0, 0.05, 0.0005) var lost_city_fog_density: float = 0.0022
@export_group("Zombies")
## Zombies on top of the old Zombie Car's 8.
@export_range(0, 60) var extra_zombie_count: int = 30
## Walk speed of a normal zombie in m/s (runners 2.4x, brutes 0.7x).
@export var lost_city_zombie_speed: float = 1.7
## Hit points of a normal zombie (runners 0.6x, brutes 4x).
@export var lost_city_zombie_hp: float = 3.0
@export_group("Mutant Boss")
## The Mutant's hit points.
@export var mutant_boss_max_hp: float = 45.0
## Size compared with a normal zombie (1.75 m): 2.2 = just under 4 m tall.
@export_range(1.0, 4.0, 0.05) var mutant_boss_scale: float = 2.2
## Walking speed in m/s; he runs at twice this.
@export var mutant_base_speed: float = 2.6
## Seconds between his attacks (divided by the speed boost below half health).
@export var mutant_attack_cooldown: float = 1.4
## Share of his HP at which he flexes, roars and speeds up (0.5 = half health).
@export_range(0.05, 0.95, 0.05) var mutant_half_hp_threshold: float = 0.5
## How much faster everything he does gets below that: walk, turning, wind-ups, blows, cooldowns.
@export_range(1.0, 2.5, 0.05) var mutant_low_hp_speed_multiplier: float = 1.35
## Degrees per second he turns to keep facing Space Nomad during a wind-up (until 0.1 s before the blow lands).
@export_range(30.0, 720.0, 5.0) var mutant_tracking_turn_rate: float = 260.0
## Seconds before each blow lands that he stops tracking (and a Skyfall stops steering its landing).
@export_range(0.0, 0.5, 0.01) var mutant_track_lock_lead: float = 0.1
## Metres the Stomp shockwave ring runs out to. Roll or jump it as it passes.
@export_range(3.0, 30.0, 0.5) var stomp_shockwave_radius: float = 11.5
## Debug: show the old floor wedges / landing circles before his attacks. Off = no destination indicators.
@export var show_attack_destination_indicators: bool = false
## Use the best clips in his library (Grab And Slam, Hard Floor Stomp, Overhead Smash); off = the older stand-in clips.
@export var auto_bind_best_available_animations: bool = true
## Boss totems he drops when he falls.
@export_range(0, 5) var mutant_boss_relic_drop_count: int = 1
## Data Chips that burst out of him when he falls (random between min and max).
@export_range(0, 200) var mutant_boss_chip_reward_min: int = 22
@export_range(0, 200) var mutant_boss_chip_reward_max: int = 30
@export_subgroup("Grab & Ground Slam")
## How close (in metres) the player has to be for him to grab them.
@export_range(1.5, 8.0, 0.1) var mutant_grab_range: float = 3.4
## Seconds he holds the player up before the slam.
@export_range(0.1, 4.0, 0.05) var mutant_grab_hold_duration: float = 0.9
## Hit points the slam takes (before armour and elements, like his other attacks).
@export_range(0.0, 200.0, 1.0) var mutant_slam_damage: float = 30.0
## Seconds before he may try another grab, whether it caught anyone or not.
@export_range(2.0, 60.0, 0.5) var mutant_slam_cooldown: float = 9.0

@export_group("Mutant Phase 2")
## At half health he tears out the street lamp beside him and fights with it, and the broken main floods the street
## (mutant_phase2.gd). Off = the old flex-and-speed-up enrage, and the lamp stays part of the street.
@export var mutant_phase2_enabled: bool = true
## How much further and harder his punches, swipes and smashes land with the lamp post in his hand.
@export_range(1.0, 2.5, 0.05) var lamp_reach_multiplier: float = 1.45
@export_range(1.0, 2.5, 0.05) var lamp_damage_multiplier: float = 1.15
## The flood: how far the water spreads (metres), how long it takes, and where its centre sits from the lamp's foot.
@export var flood_radius: float = 7.0
@export var flood_grow_time: float = 7.0
@export var flood_offset: Vector3 = Vector3(3.2, 0.0, 0.0)
## The live cable: seconds to the first pulse, between pulses, of warning arcs before each, and that the water stays live.
@export var shock_first_delay: float = 4.0
@export var shock_interval: float = 5.0
@export var shock_warning_time: float = 1.3
@export var shock_duration: float = 0.5
## Share of max health a pulse takes from anyone standing in the water (jumping clears it).
@export_range(0.0, 1.0, 0.01) var shock_damage: float = 0.12
## How the lamp post sits in his right fist, and its length.
@export var lamp_grip_rotation_degrees: Vector3 = Vector3(0.0, 0.0, 90.0)
@export var lamp_grip_offset: Vector3 = Vector3.ZERO
@export var held_lamp_height: float = 4.6
## Size of the lamp post in his hands (1 = real street-lamp size).
@export var held_lamp_scale: float = 1.7
## Brightness of the shorting lamp head while he swings it. 0 = dead lamp.
@export var held_lamp_spark_energy: float = 3.2
@export var phase2_bar_height: float = 86.0

@export_group("Collision")
## Floor props this small or smaller (metres, about the length of the player's foot) get no collision, so the player's flat-bottomed
## collider cannot snag on them: anything standing on the road or pavement whose top is at most this high, or whose footprint is at
## most this wide. They are still drawn, and zombies stop walking round them. Raise it to walk through bigger clutter (0.4 adds the
## lamp posts and dead trees, 0.65 the barrels and the low rubble heaps); walls, wrecks and barriers stay solid at any setting.
## 0 = keep every collision.
@export_range(0.0, 1.0, 0.01) var small_prop_no_collision_size: float = 0.3

@export_group("Performance")
## 3D resolution in this car (1.0 = full screen resolution). Below 1 the 3D view is drawn smaller and sharpened back up with AMD FSR, so
## the GPU shades fewer pixels; the HUD and text stay at full resolution. Restored when the car is left.
@export_range(0.5, 1.0, 0.05) var render_scale_3d: float = 0.85
var _prev_scale_3d: float = 1.0
var _prev_scale_mode: Viewport.Scaling3DMode = Viewport.SCALING_3D_MODE_BILINEAR

func _enter_tree() -> void:
	var vp := get_viewport()
	_prev_scale_3d = vp.scaling_3d_scale
	_prev_scale_mode = vp.scaling_3d_mode
	if render_scale_3d < 0.999:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		vp.scaling_3d_scale = render_scale_3d

func _exit_tree() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_scale = _prev_scale_3d
		vp.scaling_3d_mode = _prev_scale_mode

@export_group("Graphics Pass")
## Master switch for the Graphics Pass look (grade, light shafts, puddles, scatter, enemy materials). Visual only.
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3, 1) var graphics_quality_tier: int = 2
## Height of the decorative noise-displaced heaps (scales their few-cm height).
@export var displace_strength: float = 0.35
@export_range(1, 6, 1) var displace_octaves: int = 4
@export var procedural_seed: int = 1337
@export var procedural_detail_density: float = 1.0
@export var foliage_density: float = 1.0
@export var foliage_wind_strength: float = 0.4
@export var god_ray_strength: float = 0.6
@export var color_grade_strength: float = 0.7
@export var emissive_fake_light_strength: float = 0.5
@export_range(0, 2, 1) var particle_quality: int = 2
@export var ambient_particle_amount: float = 1.0
@export var enemy_pbr_enabled: bool = true
@export var enemy_rim_strength: float = 0.5
@export var enemy_sss_strength: float = 0.3
@export var enemy_emissive_scale: float = 1.3
@export var enemy_particle_amount: float = 0.5

var city: Node3D
var gate_leaf: Node3D
var gate_light: OmniLight3D
var _solids: Array[Dictionary] = []
var _flames: Array[Dictionary] = []
var _flick: Array[Dictionary] = []
var _mats: Dictionary = {}
var boss: Node3D
var mutant_phase2: Node3D
var _boss_lamp: Dictionary = {}
var boss_bar: Control
var _boss_fill: ColorRect
var _boss_trail: ColorRect
var _boss_flash: ColorRect
var _boss_hp_f: float = 1.0
var _pack: Array[Node3D] = []
var _shake_tween: Tween

func _init() -> void:
	car_display_name = "ENTERING: LOST CITY"
	car_element = "Earth"
	player_start = Vector3(0.0, 0.1, 9.5)

func _init_theme() -> void:
	car_title = "LOST CITY"
	accent = Color(1.0, 0.45, 0.12)
	has_ceiling = false
	fog_density = lost_city_fog_density
	player_start = Vector3(player_start.x, player_start.y, player_start.z * lost_city_scale)

func _start_prompt() -> String:
	return "FOLLOW THE RAILS TO THE GATE"

# ---------------------------------------------------------------- world

## Performance: the zombie and Mutant models (FBX) and the street trees load on worker threads while the city is built, instead of one
## after another when the first of each is spawned; kept referenced here so spawning reuses them.
var _preloaded: Array = []

func _preload_paths() -> PackedStringArray:
	var out := PackedStringArray([BossScript.MODEL, BossScript.CLIPS, "res://assets/lost_city/trees/DeadTree_3.fbx", "res://assets/lost_city/trees/DeadTree_6.fbx"])
	for look in 4:
		var lib_path := "res://assets/enemies/zombie/zombie_%d.res" % look
		if ResourceLoader.exists(lib_path):
			var lib := load(lib_path) as AnimationLibrary
			if lib != null and lib.has_meta("model"):
				out.append(String(lib.get_meta("model")))
	return out

func _build_environment() -> void:
	for path in _preload_paths():
		if ResourceLoader.exists(path):
			ResourceLoader.load_threaded_request(path)
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load(SHADERS + "sky.gdshader")
	sky_mat.set_shader_parameter("clouds", Mats.tex("clouds"))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.52, 0.6, 0.68)
	env.ambient_light_sky_contribution = 0.4
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.3
	env.tonemap_white = 2.2
	env.fog_enabled = lost_city_fog_density > 0.0
	env.fog_light_color = Color(0.285, 0.275, 0.215)
	env.fog_aerial_perspective = 0.35
	env.fog_density = lost_city_fog_density
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.02
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.6
	env.ssao_light_affect = 0.15
	env.ssr_enabled = true
	env.ssr_max_steps = 72
	env.ssr_fade_out = 1.2
	env.glow_enabled = true
	env.glow_intensity = 0.75
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.05
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# Weak sun breaking through behind the left-hand blocks: long shadows over the street with bands of light between buildings.
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-41.0, -128.0, 0.0)
	key.light_color = Color(1.0, 0.82, 0.55)
	key.light_energy = 2.0
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 90.0
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	key.shadow_bias = 0.06
	add_child(key)

func _build_world() -> void:
	var bld: Builder = Builder.new()
	bld.loose_boss_lamp = mutant_phase2_enabled
	bld.build()
	_boss_lamp = bld.boss_lamp
	_mats = Mats.build()
	city = Node3D.new()
	city.name = "City"
	city.scale = Vector3.ONE * lost_city_scale
	world_root.add_child(city)
	for a: String in bld.m.areas:
		var mi := MeshInstance3D.new()
		mi.name = a
		mi.mesh = bld.m.commit(a, _mats)
		# Performance: the flat road surface (paint, manholes, drains a few cm high) was drawn into all four sun shadow splits for nothing.
		if a in bld.backdrop or a == "road":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if a == "gate_leaf":
			gate_leaf = mi
		city.add_child(mi)
	_solids = bld.solids
	_build_lights(bld)
	for f: Dictionary in bld.fires:
		_add_fire(f.pos, f.size, f.smoke)
	_add_trees()
	_drop_small_floor_solids()
	_build_collision()
	_add_probes()
	_add_ink()

## Takes the collision off floor props no bigger than small_prop_no_collision_size (see the export). Only the collision box goes:
## the props are drawn from separate meshes, and the zombies' path grid is cut from the same list, so they stop avoiding them too.
func _drop_small_floor_solids() -> void:
	if small_prop_no_collision_size <= 0.0:
		return
	var kept: Array[Dictionary] = []
	for s: Dictionary in _solids:
		if not _is_small_floor_prop(s):
			kept.append(s)
	_solids = kept

func _is_small_floor_prop(s: Dictionary) -> bool:
	var xf: Transform3D = s.xf
	var size: Vector3 = s.size
	var half_h := (absf(xf.basis.x.y) * size.x + absf(xf.basis.y.y) * size.y + absf(xf.basis.z.y) * size.z) * 0.5
	var floor_y := Builder.ground_y(xf.origin.x, xf.origin.z)
	var bottom := xf.origin.y - half_h
	var limit := small_prop_no_collision_size / lost_city_scale
	# Ground, pavement and kerb slopes reach a metre below the floor; car roofs and other raised boxes start above it. Neither is a
	# floor prop. (Props on the pavement may start at road level, a kerb's height lower.)
	if bottom < floor_y - 0.3 or bottom > floor_y + limit:
		return false
	var low := xf.origin.y + half_h - floor_y <= limit + 0.001
	var narrow := maxf(size.x, size.z) <= limit + 0.001
	return low or narrow

func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "CityCollision"
	for s: Dictionary in _solids:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = (s.size as Vector3) * lost_city_scale
		cs.shape = sh
		var xf: Transform3D = s.xf
		cs.transform = Transform3D(xf.basis, xf.origin * lost_city_scale)
		body.add_child(cs)
	world_root.add_child(body)

func _build_lights(bld: Builder) -> void:
	for l: Dictionary in bld.b.lights:
		var o := _add_light(city, l.pos, l.color, l.energy, l.range)
		o.omni_attenuation = 1.4
		o.light_specular = 0.4
		o.distance_fade_enabled = true
		o.distance_fade_begin = 55.0
		if l.flicker:
			_flick.append({"light": o, "e": float(l.energy), "seed": randf() * 10.0, "neon": true})
	for p: Vector3 in bld.lamps:
		var s := SpotLight3D.new()
		s.light_color = Color(1.0, 0.74, 0.42)
		s.light_energy = 7.0
		s.spot_range = 9.5
		s.spot_angle = 52.0
		s.spot_attenuation = 0.8
		s.position = p
		s.rotation_degrees.x = -90.0
		s.distance_fade_enabled = true
		s.distance_fade_begin = 60.0
		city.add_child(s)

## Flames (painted cards), sparks, smoke and a flickering light.
func _add_fire(pos: Vector3, size: float, smoke: float) -> void:
	var root := Node3D.new()
	root.position = pos
	city.add_child(root)
	for k in 5:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 1.0)
		q.center_offset = Vector3(0, 0.5, 0)
		mi.mesh = q
		var sm := ShaderMaterial.new()
		sm.shader = load(SHADERS + "flame.gdshader")
		sm.set_shader_parameter("grime", Mats.tex("grime"))
		sm.set_shader_parameter("seed", randf() * 10.0)
		sm.set_shader_parameter("energy", 1.25)
		mi.material_override = sm
		var a := TAU * k / 5.0
		var r := 0.0 if k == 0 else size * 0.3
		mi.position = Vector3(cos(a) * r, 0.0, sin(a) * r)
		var h := size * (1.5 if k == 0 else randf_range(0.75, 1.15))
		mi.scale = Vector3(h * 0.85, h, h * 0.85)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 1.0
		root.add_child(mi)
	var l := _add_light(root, Vector3(0, size * 0.75, 0), Color(1.0, 0.45, 0.12), 2.6 * size, 5.0 + size * 4.5)
	l.omni_attenuation = 1.3
	l.shadow_enabled = size > 2.0
	_flick.append({"light": l, "e": l.light_energy, "seed": randf() * 10.0, "neon": false})
	root.add_child(_particles(int(16 + 14 * size), 1.7, "spark", size))
	if smoke > 0.0:
		root.add_child(_particles(int(18 + 12 * smoke), 6.5, "smoke", size * smoke))

func _particles(n: int, life: float, kind: String, size: float) -> GPUParticles3D:
	var g := GPUParticles3D.new()
	g.amount = n
	g.lifetime = life
	g.preprocess = life
	g.local_coords = false
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.visibility_aabb = AABB(Vector3(-8, -1, -8), Vector3(16, 22, 16))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = size * 0.35
	pm.direction = Vector3(0.25, 1.0, 0.1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	var q := QuadMesh.new()
	var ramp := Gradient.new()
	if kind == "smoke":
		g.position.y = size * 0.9
		pm.spread = 12.0
		pm.initial_velocity_min = 1.3
		pm.initial_velocity_max = 2.1
		pm.gravity = Vector3(0.28, 0.05, 0.1)
		pm.angle_min = 0.0
		pm.angle_max = 360.0
		pm.angular_velocity_min = -14.0
		pm.angular_velocity_max = 14.0
		pm.scale_min = 0.8
		pm.scale_max = 1.3
		var cv := Curve.new()
		cv.add_point(Vector2(0.0, 0.35))
		cv.add_point(Vector2(1.0, 1.0))
		cv.bake()
		var ct := CurveTexture.new()
		ct.curve = cv
		pm.scale_curve = ct
		ramp.offsets = PackedFloat32Array([0.0, 0.12, 0.5, 1.0])
		ramp.colors = PackedColorArray([Color(0.22, 0.1, 0.04, 0.0), Color(0.07, 0.055, 0.045, 0.62), Color(0.06, 0.055, 0.05, 0.4), Color(0.1, 0.095, 0.08, 0.0)])
		mat.albedo_texture = Mats.tex("smoke")
		q.size = Vector2.ONE * (2.0 + size * 1.5)
		mat.proximity_fade_enabled = true
		mat.proximity_fade_distance = 0.6
	else:
		g.position.y = size * 0.4
		pm.spread = 22.0
		pm.initial_velocity_min = 1.4
		pm.initial_velocity_max = 3.4
		pm.gravity = Vector3(0.5, 0.6, 0.2)
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 1.6
		pm.turbulence_noise_scale = 3.0
		pm.scale_min = 0.4
		pm.scale_max = 1.0
		ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		ramp.colors = PackedColorArray([Color(1.0, 0.8, 0.35), Color(1.0, 0.4, 0.06), Color(0.6, 0.08, 0.0, 0.0)])
		mat.emission_enabled = true
		mat.albedo_color = Color(2.2, 2.0, 1.8)
		q.size = Vector2(0.032, 0.032)
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	g.process_material = pm
	q.material = mat
	g.draw_pass_1 = q
	return g

## Dead street trees (the project's nature pack) breaking up through the pavement.
func _add_trees() -> void:
	var bark := StandardMaterial3D.new()
	bark.albedo_texture = load("res://assets/lost_city/trees/Tree_Bark.jpg")
	bark.albedo_color = Color(0.5, 0.46, 0.4)
	bark.roughness = 1.0
	for q: Array in [["DeadTree_3", 13.2, 3.6, 0.95, 0.4], ["DeadTree_6", -13.4, -13.4, 0.8, 2.1], ["DeadTree_6", 13.4, -24.6, 0.75, 4.0], ["DeadTree_6", -12.9, -53.6, 0.85, 1.0], ["DeadTree_6", 13.3, -73.4, 0.8, 5.2], ["DeadTree_6", -12.4, -90.0, 0.8, 3.0]]:
		var t := (load("res://assets/lost_city/trees/%s.fbx" % q[0]) as PackedScene).instantiate() as Node3D
		var holder := Node3D.new()
		holder.position = Vector3(q[1], Builder.CURB_H - 0.1, q[2])
		holder.rotation.y = q[4]
		holder.scale = Vector3.ONE * float(q[3])
		holder.add_child(t)
		for mi: MeshInstance3D in t.find_children("*", "MeshInstance3D", true, false):
			mi.material_override = bark
		city.add_child(holder)
		var trunk := {"xf": Transform3D(Basis.IDENTITY, Vector3(q[1], 1.5, q[2])), "size": Vector3(0.4, 3.0, 0.4), "zombies": true}
		_solids.append(trunk)

## Rendered once at load, so puddles and wet road reflect the street even where screen-space reflections run out.
func _add_probes() -> void:
	for z: float in [4.0, -22.0, -64.0, -86.0]:
		var rp := ReflectionProbe.new()
		rp.update_mode = ReflectionProbe.UPDATE_ONCE
		rp.size = Vector3(29.0, 26.0, 34.0) * lost_city_scale
		rp.position = Vector3(0.0, 12.0, z) * lost_city_scale
		rp.origin_offset = Vector3(0.0, -10.2, 0.0) * lost_city_scale
		rp.box_projection = true
		rp.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		rp.max_distance = 220.0
		rp.cull_mask = 0xFFFFF & ~INK_LAYER
		rp.intensity = 0.9
		world_root.add_child(rp)

func _add_ink() -> void:
	if player == null:
		return
	var cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	if cam == null:
		return
	var q := MeshInstance3D.new()
	q.name = "InkOutline"
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	q.mesh = qm
	var sm := ShaderMaterial.new()
	sm.shader = load(SHADERS + "ink.gdshader")
	sm.render_priority = -100
	q.material_override = sm
	q.layers = INK_LAYER
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position.z = -1.0
	cam.add_child(q)

# ---------------------------------------------------------------- gate

func _build_exit() -> void:
	var s := lost_city_scale
	var ex := Node3D.new()
	ex.name = "ExitGate"
	ex.position = Vector3(0.0, 0.0, Builder.GATE_Z * s)
	ex.scale = Vector3.ONE * s
	add_child(ex)
	var title := _add_label3d(ex, "EXIT", Vector3(0.0, 5.58, 0.56), Color(2.2, 0.5, 0.14), 124, 0.0056)
	title.outline_modulate = Color(0.25, 0.04, 0.0)
	title.outline_size = 12
	exit_sub_label = _add_label3d(ex, "LOCKED", Vector3(0.0, 5.07, 0.56), Color(1.6, 0.7, 0.3), 44, 0.0042)
	exit_sub_label.outline_size = 6
	gate_light = _add_light(ex, Vector3(0.0, 4.6, 2.2), Color(1.0, 0.42, 0.16), 1.6, 8.0)
	gate_leaf.position = Vector3(0.0, 0.0, Builder.GATE_Z - 0.02)
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = Vector3(0.0, 1.9, Builder.GATE_Z - 2.2) * s
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(5.0, 3.8, 2.4) * s
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(5.0, 5.0, 0.6) * s
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, 2.5, Builder.GATE_Z) * s
	add_child(exit_blocker)
	# Nobody wanders off beyond the checkpoint.
	var back := StaticBody3D.new()
	var kcs := CollisionShape3D.new()
	var kshape := BoxShape3D.new()
	kshape.size = Vector3(30.0, 6.0, 1.0) * s
	kcs.shape = kshape
	back.add_child(kcs)
	back.position = Vector3(0.0, 3.0, Builder.GATE_Z - 8.0) * s
	add_child(back)

func _unlock_exit() -> void:
	if not exit_locked:
		return
	super._unlock_exit()
	_set_prompt("THE GATE IS OPEN")
	gate_light.light_color = Color(0.2, 1.0, 0.75)
	exit_sub_label.modulate = Color(0.4, 2.0, 1.5)
	var tw := create_tween()
	tw.tween_property(gate_leaf, "position:x", 4.5, 1.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)

# ---------------------------------------------------------------- zombies and the Mutant

func _counter_text() -> String:
	return "GATE LOCKED // THREATS LEFT %d" % _mobs_left()

func _post_build() -> void:
	for path in _preload_paths():
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_preloaded.append(ResourceLoader.load_threaded_get(path))
	var s := lost_city_scale
	var nav: Nav = Nav.new()
	nav.build(_solids, s, 0.42)
	var rows: Array = BASE_ZOMBIES.duplicate()
	for i in extra_zombie_count:
		if i < EXTRA_ZOMBIES.size():
			rows.append(EXTRA_ZOMBIES[i])
		else: # more than the street plan holds: double up beside the others
			var q: Array = EXTRA_ZOMBIES[i % EXTRA_ZOMBIES.size()]
			rows.append([q[0] + randf_range(-2.0, 2.0), q[1] + randf_range(-2.0, 2.0), 0, q[3]])
	var names := ["enemy_zombie_shambler", "enemy_zombie_runner", "enemy_zombie_brute"]
	var count := [0, 0, 0]
	for r: Array in rows:
		var kind: int = r[2]
		var pos := nav.nearest_free(Vector3(r[0], 0.0, r[1]) * s)
		pos.y = nav.ground(pos)
		var props := {
			"kind": kind,
			"hp": maxf(lost_city_zombie_hp * [1.0, RUNNER_HP, BRUTE_HP][kind], 1.0),
			"move_speed": lost_city_zombie_speed * randf_range(0.9, 1.12),
			"enemy_element": car_element,
			"nav": nav,
			"pack": _pack,
			"group_id": int(r[3]),
		}
		_pack.append(_spawn_enemy(ZombieScript, props, pos, randf() * TAU, "%s_%d" % [names[kind], count[kind]]))
		count[kind] += 1
	_spawn_boss()
	_build_boss_bar()
	GPLostCity.apply(self) # Graphics Pass (visual only)

func _spawn_boss() -> void:
	var nav: Nav = Nav.new()
	nav.build(_solids, lost_city_scale, 0.4 * mutant_boss_scale)
	boss = BossScript.new()
	boss.name = "boss_mutant_zombie"
	boss.set("player", player)
	boss.set("nav", nav)
	boss.set("enemy_element", car_element)
	boss.set("max_hp", mutant_boss_max_hp)
	boss.set("boss_scale", mutant_boss_scale)
	boss.set("move_speed", mutant_base_speed)
	boss.set("attack_cooldown", mutant_attack_cooldown)
	boss.set("half_hp_threshold", mutant_half_hp_threshold)
	boss.set("low_hp_speed_multiplier", mutant_low_hp_speed_multiplier)
	boss.set("tracking_turn_rate", mutant_tracking_turn_rate)
	boss.set("track_lock_lead", mutant_track_lock_lead)
	boss.set("stomp_shockwave_radius", stomp_shockwave_radius)
	boss.set("show_attack_destination_indicators", show_attack_destination_indicators)
	boss.set("auto_bind_best_available_animations", auto_bind_best_available_animations)
	boss.set("relic_drop_count", mutant_boss_relic_drop_count)
	boss.set("grab_range", mutant_grab_range)
	boss.set("grab_hold_duration", mutant_grab_hold_duration)
	boss.set("slam_cooldown", mutant_slam_cooldown)
	var player_nav: Nav = Nav.new()
	player_nav.build(_solids, lost_city_scale, 0.45)
	boss.set("player_nav", player_nav)
	boss.position = nav.nearest_free(BOSS_SPOT * lost_city_scale)
	add_child(boss)
	mobs_total += 1
	boss.connect("defeated", _on_boss_defeated)
	boss.connect("hit_player", _on_boss_hit_player)
	boss.connect("hp_changed", _on_boss_hp_changed)
	boss.connect("attack_started", _on_boss_attack_started)
	boss.connect("woke_up", _on_boss_woke)
	boss.connect("grabbed", _on_boss_grabbed)
	boss.connect("slammed", _on_boss_slammed)
	boss.connect("impact", _on_boss_impact)
	if mutant_phase2_enabled and not _boss_lamp.is_empty():
		boss.set("lamp_reach_multiplier", lamp_reach_multiplier)
		boss.set("lamp_damage_multiplier", lamp_damage_multiplier)
		mutant_phase2 = Phase2.new()
		mutant_phase2.name = "MutantPhase2"
		for v: String in Phase2.TUNABLES:
			mutant_phase2.set(v, get(v))
		mutant_phase2.call("setup", self, boss, player, city, _mats, _boss_lamp)
		add_child(mutant_phase2)

## Once the street is down to the last few, they and the Mutant stop waiting to be found.
func _on_enemy_defeated(e: Node3D) -> void:
	super._on_enemy_defeated(e)
	_pack.erase(e)
	if _pack.size() <= 4:
		for z in _pack:
			z.call("wake", randf_range(0.2, 1.5))
	if _pack.is_empty() and boss != null and is_instance_valid(boss):
		boss.call("wake")

func _on_boss_woke() -> void:
	BossMusic.play()
	create_tween().tween_property(boss_bar, "modulate:a", 1.0, 0.6)
	create_tween().tween_property(counter_label, "position:y", 78.0, 0.5)
	_set_prompt("DEFEAT THE MUTANT TO OPEN THE GATE")
	_show_banner("THE MUTANT IS AWAKE")

func _on_boss_attack_started(attack: String) -> void:
	if preload("res://scripts/cheats.gd").show_attack_hints(): # boss attack captions: tutorial only unless the ATTACK HINTS cheat is on
		_set_prompt("ENRAGED" if attack == "ENRAGED" else ("STOMP // JUMP THE SHOCKWAVE" if attack == "STOMP" else "%s // ROLL CLEAR" % attack))

func _on_boss_hp_changed(hp: float, max_hp: float) -> void:
	if boss_bar == null:
		return
	var f := clampf(hp / maxf(max_hp, 0.01), 0.0, 1.0)
	_boss_fill.anchor_right = f
	if f < _boss_hp_f:
		_boss_flash.color.a = 0.85
		create_tween().tween_property(_boss_flash, "color:a", 0.0, 0.22)
	_boss_hp_f = f
	var tw := create_tween()
	tw.tween_interval(0.25)
	tw.tween_property(_boss_trail, "anchor_right", f, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _on_boss_hit_player(_src: Node3D, fraction: float) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	var mult := Elements.get_multiplier(car_element, Elements.starting_weapon_element)
	var dmg := PlayerHealth.max_health * BOSS_DAMAGE * fraction * mult
	if not PlayerHealth.damage(dmg):
		return
	_show_banner("HIT // -%d HP" % int(round(dmg)))
	var away := player.global_position - boss.global_position
	away.y = 0.0
	if away.length_squared() > 0.0001:
		var kb := 8.0
		if boss.get("last_hit_knockback") != null:
			kb = float(boss.get("last_hit_knockback"))
		player.velocity += away.normalized() * kb
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

## Landings, stomps and smashes jolt the camera.
func _on_boss_impact(strength: float, seconds: float) -> void:
	_shake(strength, seconds)

func _on_boss_grabbed(_src: Node3D) -> void:
	_set_prompt("GRABBED")
	_shake(0.05, 0.25)

func _on_boss_slammed(_src: Node3D) -> void:
	_shake(0.34, 0.75)
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	var dmg := mutant_slam_damage * Elements.get_multiplier(car_element, Elements.starting_weapon_element)
	if PlayerHealth.damage(dmg):
		_show_banner("SLAMMED // -%d HP" % int(round(dmg)))
	_set_prompt("" if PlayerHealth.is_dead else "HE IS OPEN // STRIKE NOW")

## Shakes only the camera's lens offset, so it adds to the train wobble instead of fighting it.
func _shake(strength: float, seconds: float) -> void:
	var cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D if player != null else null
	if cam == null:
		return
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_tween = create_tween()
	_shake_tween.tween_method(func(left: float) -> void:
		var t := Time.get_ticks_msec() * 0.001
		cam.h_offset = sin(t * 61.0) * strength * left * left
		cam.v_offset = sin(t * 47.0 + 1.3) * strength * left * left, 1.0, 0.0, seconds)

func _on_boss_defeated(b: Node3D) -> void:
	BossMusic.stop()
	mobs_defeated += 1
	_show_banner("THE MUTANT IS DOWN")
	_set_prompt("" if _mobs_left() == 0 else "CLEAR THE STREET TO OPEN THE GATE")
	var lo := maxi(mini(mutant_boss_chip_reward_min, mutant_boss_chip_reward_max), 0)
	_spawn_chip_burst(b.global_position + Vector3(0.0, 1.2, 0.0), randi_range(lo, maxi(mutant_boss_chip_reward_max, lo)))
	var tw := create_tween()
	tw.tween_interval(0.8)
	tw.tween_property(boss_bar, "modulate:a", 0.0, 0.6)
	create_tween().tween_property(counter_label, "position:y", 40.0, 0.5).set_delay(1.4)
	_update_counter()
	_try_unlock()

func _build_boss_bar() -> void:
	boss_bar = Control.new()
	boss_bar.name = "BossBar"
	boss_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_bar.offset_left = -300.0
	boss_bar.offset_right = 300.0
	boss_bar.offset_top = 12.0
	boss_bar.offset_bottom = 74.0
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar.modulate.a = 0.0
	hud.add_child(boss_bar)
	var title := Label.new()
	title.text = "THE MUTANT"
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_bottom = 34.0
	_style_label(title, 28, Color(0.55, 1.0, 1.0), Color(0.03, 0.1, 0.12))
	boss_bar.add_child(title)
	var frame := _bar_rect(boss_bar, Color(0.02, 0.03, 0.035, 0.95))
	frame.offset_top = 37.0
	var rim := _bar_rect(frame, Color(0.62, 0.3, 0.12))
	rim.offset_left = 2.0
	rim.offset_right = -2.0
	rim.offset_top = 2.0
	rim.offset_bottom = -2.0
	var back := _bar_rect(rim, Color(0.05, 0.045, 0.04))
	back.offset_left = 2.0
	back.offset_right = -2.0
	back.offset_top = 2.0
	back.offset_bottom = -2.0
	_boss_trail = _bar_rect(back, Color(1.0, 0.9, 0.72))
	_boss_fill = _bar_rect(back, Color(0.1, 0.72, 0.8))
	var shine := _bar_rect(_boss_fill, Color(0.55, 1.0, 1.0, 0.45))
	shine.anchor_bottom = 0.35
	_boss_flash = _bar_rect(back, Color(1.0, 1.0, 1.0, 0.0))
	for k in range(1, 4): # quarter marks
		var tick := _bar_rect(back, Color(0.02, 0.03, 0.035, 0.8))
		tick.anchor_left = k * 0.25
		tick.anchor_right = k * 0.25
		tick.offset_left = -1.0
		tick.offset_right = 1.0

func _bar_rect(parent: Control, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r

## Anywhere on the street short of the Mutant.
func _hidden_chest_pos() -> Vector3:
	return Vector3(-12.6, Builder.CURB_H, -22.5) * lost_city_scale

func _spawn_hidden_chest() -> void:
	var s := lost_city_scale
	HiddenChest.spawn(self, _hidden_chest_pos(), 0.6, Rect2(-13.6 * s, -78.0 * s, 27.2 * s, 80.0 * s))

func _hidden_chest_material() -> Material:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/lost_city/tex/asphalt_a.png")
	m.normal_enabled = true
	m.normal_texture = load("res://assets/lost_city/tex/asphalt_n.png")
	m.uv1_triplanar = true
	m.roughness = 0.9
	return m

# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	_flicker()
	super._process(delta)

func _flicker() -> void:
	for f: Dictionary in _flick:
		var t: float = pulse_time + float(f.seed)
		var l: OmniLight3D = f.light
		if f.neon:
			l.light_energy = float(f.e) * (0.15 if fmod(t * 0.13, 1.0) > 0.55 and sin(t * 41.0) > -0.2 else 1.0)
		else:
			l.light_energy = float(f.e) * (0.82 + 0.13 * sin(t * 9.0) + 0.1 * sin(t * 23.0 + 1.0) + 0.06 * sin(t * 41.0))
