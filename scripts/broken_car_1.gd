extends "res://scripts/car_base.gd"
## Broken Car (broken_car_1). Element: Frozen.
## A wrecked, frozen-over train car rebuilt after the owner's two pictures (top-down plan and street-level view): the middle of the hull is
## torn out on both sides, with rails, a ruined snowed-in city and a collapsed overpass rushing past outside.
##   broken_car_builder.gd    the car itself: hull, frames, torn section, gratings, half walls, cargo, snow and ice (positions off the plan)
##   broken_car_outside.gd    snow fields, parallel tracks, telegraph poles, overpass and ruins sliding by at train_speed
##   broken_car_materials.gd  materials; shaders in assets/broken_car/shaders
##   frozen_drone_enemy.gd, frozen_city_zombie.gd (looks in frozen_look.gd)  the tutorial's drones and the Lost City's zombies, iced over
## Unseen barriers follow the torn edges so nobody falls out. Once every drone and zombie is down (or through the beacon / breach, see
## abominable_summon_mode) the ABOMINABLE SNOWMAN (abominable_snowman_boss.gd) leaps in through the breach. Beating him unlocks EXIT.

const SnowmanScript := preload("res://scripts/abominable_snowman_boss.gd")
const DroneScript := preload("res://scripts/frozen_drone_enemy.gd")
const ZombieScript := preload("res://scripts/frozen_city_zombie.gd")
const Builder := preload("res://scripts/broken_car_builder.gd")
const Outside := preload("res://scripts/broken_car_outside.gd")
const Mats := preload("res://scripts/broken_car_materials.gd")
const Look := preload("res://scripts/frozen_look.gd")
const CheatState := preload("res://scripts/cheats.gd")

## What brings the Abominable Snowman in: the last drone / zombie falling, the frozen distress beacon at the breach (press E),
## or walking up to the breach.
enum SummonMode { AFTER_CLEARING_THREATS, DISTRESS_BEACON, BREACH_THRESHOLD }

const GAP_Z_NEAR := Builder.GAP_A
const GAP_Z_FAR := Builder.GAP_B
const GROUND_Y := -2.8

@export_group("Frozen Enemies")
## Frozen tutorial drones; they drop out of the roof vents and fly in through the breach.
@export_range(0, 8) var frozen_drone_count: int = 4
## Frozen Lost City zombies.
@export_range(0, 8) var frozen_city_zombie_count: int = 3
## How thick the ice on drones and zombies looks (0 = their normal look).
@export_range(0.0, 1.0, 0.05) var frozen_tint_strength: float = 0.75
## Hit points of a drone and of a normal zombie (runners 0.6x, brutes 4x, as in the Lost City).
@export var enemy_hp: float = 3.0
@export var frozen_drone_speed: float = 2.6
## Walk speed of a normal zombie in m/s (runners 2.4x, brutes 0.7x).
@export var frozen_city_zombie_speed: float = 1.7
## From how far (metres) drones and zombies come for Space Nomad.
@export var enemy_aggro_range: float = 18.0
## Element tag of the enemies.
@export_enum("Fire", "Water", "Earth", "Frozen") var broken_enemy_element: String = "Frozen"
@export_group("Abominable Snowman")
@export var abominable_summon_mode: SummonMode = SummonMode.AFTER_CLEARING_THREATS
@export var abominable_max_hp: float = 45.0
## Size compared with a normal enemy (1.75 m): 2.3 = about 4 m tall.
@export_range(1.0, 3.0, 0.05) var abominable_scale: float = 2.3
## Walking speed in m/s; he runs at twice this when far away.
@export var abominable_move_speed: float = 3.0
## HP taken by the Frost Slam and its shockwave.
@export var abominable_slam_damage: float = 20.0
## HP taken by an ice boulder.
@export var abominable_boulder_damage: float = 16.0
## HP taken by the Howling Charge.
@export var abominable_charge_damage: float = 18.0
## HP taken by the close-up Claw Swipe.
@export var abominable_swipe_damage: float = 16.0
## Data Chips he drops (random whole number, min..max).
@export_range(0, 200) var abominable_chip_reward_min: int = 20
@export_range(0, 200) var abominable_chip_reward_max: int = 35
## Totems he drops into the Totem slots when beaten (read by relics_live.gd).
@export_range(0, 4) var abominable_relic_drop_count: int = 1
@export_group("Abominable Snowman Moveset")
## Scales every wind-up and recovery (1.3 = 30% faster, 0.8 = slower).
@export_range(0.3, 3.0, 0.05) var snowman_attack_speed_multiplier: float = 1.0
## Degrees per second he turns to keep facing Space Nomad while winding up.
@export var snowman_tracking_turn_rate: float = 360.0
## He stops tracking this many seconds before each blow / throw / charge (0.1 = right before).
@export_range(0.0, 1.0, 0.01) var track_lock_lead: float = 0.1
## Off: no ground rings, lanes, wedges or landing circles before an attack (only his stance, frost build-up and sound give it away).
@export var show_attack_destination_indicators: bool = false
## Seconds from the start of each move until it lands (before the speed multiplier).
@export var slam_windup: float = 1.2
@export var throw_windup: float = 1.55
@export var howl_time: float = 1.25
@export var swipe_windup: float = 0.8
## Seconds he waits between attacks, and stands after one.
@export var attack_pause: float = 1.1
@export var recover_time: float = 0.6
## Freeze-frame on every heavy impact (seconds).
@export_range(0.0, 0.3, 0.01) var hit_stop_time: float = 0.08
## Knockback speed of his hits (charge and the slam itself use heavy).
@export var heavy_knockback: float = 11.0
@export var light_knockback: float = 7.0
## Chill stacks put on Space Nomad by the slam, its ring and the boulders (0 = none).
@export_range(0, 5) var frost_chill_stacks: int = 1
## Frost Slam: radius of the blow, then the freezing ring's speed, reach and height (jump or roll through it).
@export var slam_radius: float = 3.1
@export var ring_speed: float = 9.5
@export var ring_reach: float = 14.0
@export var ring_height: float = 0.7
## Ice Boulders: throws per attack, flight time, blast radius, lead on a running player (seconds of velocity).
@export_range(1, 5) var boulder_count: int = 2
@export var boulder_flight: float = 0.9
@export var boulder_blast: float = 2.0
@export var boulder_lead_time: float = 0.3
## Howling Charge: speed (m/s), hit half-width, how far past the player he runs.
@export var charge_speed: float = 15.0
@export var charge_half_width: float = 1.7
@export var charge_overrun: float = 4.5
## Claw Swipe: reach (metres) and half-angle of the swing (degrees).
@export var swipe_reach: float = 4.3
@export var swipe_half_angle: float = 80.0
@export_group("Outside")
## How fast the world rushes past the breach (m/s).
@export var train_speed: float = 34.0
## Scales the snow particle counts.
@export_range(0.0, 2.0, 0.05) var snow_amount: float = 1.0
## Thickness of the cold haze hanging in the car (0 = none).
@export_range(0.0, 0.1, 0.001) var frost_haze: float = 0.004
## Brightness of the caged roof lamps.
@export_range(0.0, 4.0, 0.05) var lamp_brightness: float = 1.0
## Strength of the drawn ink outlines (0 = off).
@export_range(0.0, 1.0, 0.05) var ink_outline_strength: float = 0.8
@export_group("Town Pass-By")
## Chance (checked every ~7 s while no village is passing) that the old snowy village rushes past the breach. 0 = never: the pictures
## show the ruined city instead.
@export_range(0.0, 1.0, 0.05) var town_passby_chance: float = 0.0
## Speed of the village along the car (m/s).
@export var town_passby_speed: float = 14.0
## Gap between the car wall and the village (m); keep >= 18 so it sits beyond the parallel tracks.
@export var town_distance_from_track: float = 20.0
@export var town_scale: float = 1.0
@export_range(0.0, 1.0, 0.05) var town_snow_accumulation: float = 0.7
@export_group("Moon")
## Shows the starting station's big orange moon (assets/hub/red_moon.glb) outside. Off: the pictures have a closed storm sky.
@export var show_moon: bool = false
## World position of the moon (visible through the torn wall and roof hole).
@export var moon_position: Vector3 = Vector3(150.0, 75.0, -45.0)
## Uniform scale of the moon model (the station uses 14.5 at ~135 m; this is scaled up for the longer distance).
@export var moon_scale: float = 18.0

## Drones: where each waits (roof vent, or out in the storm) and where it comes to hover.
const DRONE_SPOTS := [
	[Vector3(3.375, 8.0, 2.85), Vector3(2.6, 1.3, 1.6)], [Vector3(-17.0, 4.0, -15.0), Vector3(-4.0, 1.3, -14.0)],
	[Vector3(3.375, 8.0, -38.75), Vector3(2.6, 1.3, -38.0)], [Vector3(-3.2, 8.0, -50.15), Vector3(-2.6, 1.3, -49.4)],
	[Vector3(17.0, 4.5, -23.0), Vector3(3.6, 1.4, -24.6)], [Vector3(3.375, 8.0, -55.85), Vector3(3.4, 1.3, -57.0)],
	[Vector3(-17.0, 5.0, -22.0), Vector3(-3.0, 1.4, -24.0)], [Vector3(-3.2, 8.0, -67.25), Vector3(-3.2, 1.3, -66.0)]]
## Zombies: x, z, kind (0 shambler, 1 runner, 2 brute), as in the Lost City.
const ZOMBIE_SPOTS := [[-5.4, -30.8, 0], [5.8, -36.0, 1], [-3.6, -56.4, 0], [4.6, -62.0, 2], [-7.4, 5.4, 0], [6.4, -50.0, 0], [0.5, -67.0, 1], [-5.6, -42.0, 0]]
const RUNNER_HP := 0.6
const BRUTE_HP := 4.0
## BREACH_THRESHOLD: crossing this z wakes him. DISTRESS_BEACON: where the beacon stands and how close E works.
const BREACH_THRESHOLD_Z := -9.0
const BEACON_SPOT := Vector3(3.4, 0.0, -29.4)
const BEACON_RANGE := 2.6
const CLEAR_SUMMON_DELAY := 1.2
## "Abominable Snowman Moveset" exports, pushed into the boss by name (same names on abominable_snowman_boss.gd).
const BOSS_MOVESET_VARS: PackedStringArray = ["snowman_attack_speed_multiplier", "snowman_tracking_turn_rate", "track_lock_lead",
	"show_attack_destination_indicators", "slam_windup", "throw_windup", "howl_time", "swipe_windup", "attack_pause", "recover_time",
	"hit_stop_time", "heavy_knockback", "light_knockback", "frost_chill_stacks", "slam_radius", "ring_speed", "ring_reach", "ring_height",
	"boulder_count", "boulder_flight", "boulder_blast", "boulder_lead_time", "charge_speed", "charge_half_width", "charge_overrun",
	"swipe_reach", "swipe_half_angle"]

var _cables: Array = []
var _spark_nodes: Array = []
var _lamps: Array[Dictionary] = []
var _gap_light: OmniLight3D
var _flash: float = 0.0
var _rng := RandomNumberGenerator.new()
var _mats: Dictionary = {}
var _bld: Builder
var _outside: Outside
var _drones: Array[Node3D] = []
var _pack: Array[Node3D] = []
var _exit_leaf: MeshInstance3D
var _exit_light: OmniLight3D
var _exit_count: Label3D
var boss: Node3D
var boss_bar: Control
var boss_summoned: bool = false
var boss_defeated: bool = false
var _debris: Array = [] # solid wreckage everyone walks around: [centre, radius]
var _summon_wait: float = CLEAR_SUMMON_DELAY
var _shake: float = 0.0
var _beacon: Node3D
var _beacon_label: Label3D
var _beacon_light: OmniLight3D
var _bar_fill: ColorRect
var _bar_trail: ColorRect
var _bar_flash: ColorRect
var _bar_trail_tween: Tween

func _init() -> void:
	car_element = "Frozen"
	car_display_name = "ENTERING: BROKEN CAR"

func _init_theme() -> void:
	car_title = "BROKEN CAR"
	accent = Color(0.6, 1.6, 2.2)
	hit_text_color = Color(0.75, 0.95, 1.0)

func _start_prompt() -> String:
	match abominable_summon_mode:
		SummonMode.DISTRESS_BEACON:
			return "HULL BREACH // FIND THE DISTRESS BEACON"
		SummonMode.BREACH_THRESHOLD:
			return "HULL BREACH // HEAD FOR THE BREACH"
	return "HULL BREACH // CLEAR THE FROZEN THREATS"

func _counter_text() -> String:
	if boss_summoned or _mobs_left() == 0:
		return _helper("EXIT LOCKED // DEFEAT THE " + CheatState.display_name("ABOMINABLE SNOWMAN"), "EXIT LOCKED")
	return "EXIT LOCKED // THREATS LEFT %d | HULL BREACH" % _mobs_left()

func _update_counter() -> void:
	super._update_counter()
	if _exit_count != null:
		if not exit_locked:
			_exit_count.text = "UNLOCKED"
		elif boss_summoned or _mobs_left() == 0:
			_exit_count.text = _helper("DEFEAT THE SNOWMAN", "LOCKED")
		else:
			_exit_count.text = "THREATS LEFT: %d" % _mobs_left()
	if exit_sub_label != null:
		exit_sub_label.text = "EXIT" if not exit_locked else "EXIT LOCKED"

# ---------------------------------------------------------------- world

func _build_environment() -> void:
	var sky := Sky.new()
	sky.sky_material = Mats.shader("storm_sky", {"clouds": Mats.tex("clouds")})
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.65, 0.66)
	env.ambient_light_energy = 0.42
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.2
	env.tonemap_white = 3.2
	env.ssao_enabled = true
	env.ssao_radius = 1.1
	env.ssao_intensity = 2.4
	env.ssao_light_affect = 0.2
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true # the storm outside: swallows the far city
	env.fog_light_color = Color(0.46, 0.52, 0.575)
	env.fog_density = 0.0036
	env.fog_sky_affect = 0.0
	env.volumetric_fog_enabled = frost_haze > 0.0
	env.volumetric_fog_density = frost_haze
	env.volumetric_fog_albedo = Color(0.82, 0.9, 1.0)
	env.volumetric_fog_length = 48.0
	env.volumetric_fog_anisotropy = 0.4
	env.volumetric_fog_ambient_inject = 0.25
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.15
	env.adjustment_saturation = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new() # flat daylight of the storm, slanting in through the left side of the breach
	key.basis = Basis.looking_at(Vector3(0.72, -0.66, -0.22))
	key.light_color = Color(0.80, 0.89, 1.0)
	key.light_energy = 1.15
	key.light_angular_distance = 3.0
	key.shadow_enabled = true
	key.shadow_blur = 1.6
	key.directional_shadow_max_distance = 75.0
	key.light_volumetric_fog_energy = 0.35
	add_child(key)

func _build_world() -> void:
	_rng.seed = 4242
	_bld = Builder.new()
	_bld.build()
	_debris = _bld.obstacles
	_mats = Mats.car()
	for a: String in _bld.m.areas:
		if a in ["main", "lamp_on", "lamp_off"]:
			continue
		var mi := MeshInstance3D.new()
		mi.name = a.to_pascal_case()
		mi.mesh = _bld.m.commit(a, _mats)
		if a in ["wall_l", "wall_r", "arch_l", "arch_r", "roof", "ends", "floor"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		elif a in ["paint", "snow"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world_root.add_child(mi)
		if a == "exit_leaf":
			_exit_leaf = mi
	_build_collision()
	_build_lights()
	_outside = Outside.new()
	_outside.name = "Outside"
	_outside.speed = train_speed
	_outside.ground_y = GROUND_Y
	world_root.add_child(_outside)
	if show_moon:
		_build_moon(_outside)
	if town_passby_chance > 0.0:
		_build_town_passby(_outside)
	_build_cables()
	_build_snowfall()
	_add_label3d(world_root, "HULL BREACH", Vector3(-12.1, 5.25, GAP_Z_NEAR + 4.0), Color(1.5, 0.62, 0.2), 64, 0.011).rotation.y = PI * 0.5
	_add_ink()
	_bld.m = null

func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Hull"
	var unseen := StaticBody3D.new()
	unseen.name = "GapBarrier"
	for set_: Array in [[body, _bld.solids], [unseen, _bld.barriers]]:
		for d: Dictionary in set_[1]:
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = d.size
			cs.shape = sh
			cs.transform = d.xf
			set_[0].add_child(cs)
	world_root.add_child(body)
	world_root.add_child(unseen)
	var arm := player.get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D if player != null else null
	if arm != null: # the camera may hang out over the breach instead of jumping forward
		arm.add_excluded_object(unseen.get_rid())

## Dangling power cables with sparking ends over the breach.
func _build_cables() -> void:
	for q: Array in [[-2.1, -11.4], [5.6, -13.8], [-2.6, -20.6], [6.0, -23.4], [-1.9, -25.6]]:
		_make_cable(Vector3(q[0], Builder.TOP - 0.1, q[1]), 5, _rng.randf_range(0.5, 0.75), _cables.size())
	for q: Vector3 in [Vector3(-12.6, 3.2, GAP_Z_NEAR - 0.6), Vector3(12.6, 4.8, GAP_Z_FAR + 0.6)]:
		_spark_nodes.append({"p": _make_sparks(q), "next": _rng.randf_range(0.5, 3.5)})

func _make_cable(top: Vector3, segs: int, seg_len: float, idx: int) -> void:
	var rubber := _std(Color(0.05, 0.05, 0.06), 0.6, 0.2)
	var rime := _std(Color(0.8, 0.9, 1.0), 0.4, 0.0)
	var joints: Array = []
	var parent: Node3D = Node3D.new()
	parent.position = top
	world_root.add_child(parent)
	for i in segs:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.035
		cm.bottom_radius = 0.035
		cm.height = seg_len
		mi.mesh = cm
		mi.material_override = rubber
		mi.position = Vector3(0.0, -seg_len * 0.5, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		if i % 2 == 1: # rime on the cable
			_add_cyl(parent, Vector3(0.0, -seg_len * 0.45, 0.0), 0.05, seg_len * 0.6, rime, false, 0.042)
		var nxt := Node3D.new()
		nxt.position = Vector3(0.0, -seg_len, 0.0)
		parent.add_child(nxt)
		joints.append(parent)
		parent = nxt
	_add_sphere(parent, Vector3.ZERO, 0.09, _glow(Color(2.4, 1.4, 0.4), Color(0.8, 0.5, 0.2), 2.5), 1.0)
	var sp := _make_sparks(Vector3.ZERO, parent)
	_spark_nodes.append({"p": sp, "next": _rng.randf_range(0.3, 2.0), "cable": true})
	_cables.append({"joints": joints, "phase": float(idx) * 1.3})

func _make_sparks(pos: Vector3, parent: Node = null) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 20
	p.lifetime = 0.6
	p.direction = Vector3.DOWN
	p.spread = 70.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0.0, -9.0, 0.0)
	p.local_coords = false
	var qm := QuadMesh.new()
	qm.size = Vector2(0.07, 0.07)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(3.0, 1.7, 0.5)
	qm.material = mat
	p.mesh = qm
	p.position = pos
	if parent == null:
		world_root.add_child(p)
	else:
		parent.add_child(p)
	return p

# ---------------------------------------------------------------- optional scenery from before the rebuild

## Snowy village (frost_town_passby.gd, same one as the Frost car) rushing past the breach on the right side.
func _build_town_passby(parent: Node3D) -> void:
	var town := Node3D.new()
	town.set_script(load("res://scripts/frost_town_passby.gd"))
	town.set("passby_chance", town_passby_chance)
	town.set("passby_speed", town_passby_speed)
	town.set("distance_from_track", town_distance_from_track)
	town.set("town_scale", town_scale)
	town.set("snow_accumulation", town_snow_accumulation)
	town.set("track_half_width", CORRIDOR_HALF_WIDTH)
	town.set("z_min", -70.0)
	town.set("z_max", 30.0)
	town.set("outdoors_enabled", false)
	town.set("ground_y", GROUND_Y)
	town.set("fixed_side", 1.0)
	parent.add_child(town)

## Same moon as the starting station: red_moon.glb, unshaded warm orange, ignores fog, does not scroll with the scenery.
func _build_moon(parent: Node3D) -> void:
	var ps := load("res://assets/hub/red_moon.glb") as PackedScene
	if ps == null:
		return
	var moon := ps.instantiate() as Node3D
	moon.name = "OrangeMoon"
	moon.position = moon_position
	moon.scale = Vector3.ONE * moon_scale
	parent.add_child(moon)
	for n in moon.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in mi.mesh.get_surface_count():
			var orig := mi.get_active_material(s)
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.disable_fog = true
			if orig is StandardMaterial3D and (orig as StandardMaterial3D).albedo_texture != null:
				m.albedo_texture = (orig as StandardMaterial3D).albedo_texture
			m.albedo_color = Color(1.22, 0.68, 0.22)
			mi.set_surface_override_material(s, m)

# ---------------------------------------------------------------- weather and light

## Snow and wind: fast streaks outside, gusts of flakes through both sides of the breach and the open roof, haze on the floor.
func _build_snowfall() -> void:
	var gz := (GAP_Z_NEAR + GAP_Z_FAR) * 0.5
	var gl := GAP_Z_NEAR - GAP_Z_FAR
	for s: float in [-1.0, 1.0]:
		var o := _flakes("SnowOutside", 700, Vector3(s * 31.0, 5.0, -38.0), Vector3(17.0, 8.0, 46.0), Vector3(-s * 0.05, -0.16, 1.0), 20.0, 34.0, 2.6, Vector2(0.045, 0.6), 0.75)
		o.process_material.set("gravity", Vector3(0, -1.5, 0))
		var n := _flakes("SnowGust", 300, Vector3(s * 13.2, 3.6, gz), Vector3(0.6, 3.6, gl * 0.46), Vector3(-s * 0.9, -0.12, 0.5), 2.4, 6.5, 4.2, Vector2(0.08, 0.13), 0.95)
		_drift(n.process_material)
	var r := _flakes("SnowRoofHole", 260, Vector3(-6.5, Builder.TOP + 0.8, gz), Vector3(4.6, 0.3, gl * 0.45), Vector3(0.15, -0.9, 0.3), 1.6, 3.6, 4.6, Vector2(0.075, 0.11), 0.95)
	_drift(r.process_material)
	var c := _flakes("SnowInside", 320, Vector3(0.0, 4.0, (Builder.END_A + Builder.END_B) * 0.5), Vector3(12.0, 3.6, 44.0), Vector3(0.2, -0.5, 0.6), 0.15, 0.7, 9.0, Vector2(0.035, 0.05), 0.8)
	_drift(c.process_material)
	if frost_haze > 0.0:
		for q: Array in [[-7.0, gz, 12.0, gl + 8.0, 0.05], [6.0, gz, 12.0, gl + 8.0, 0.04], [0.0, -50.0, 24.0, 44.0, 0.02], [0.0, 8.0, 24.0, 24.0, 0.015]]:
			var v := FogVolume.new()
			v.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
			v.size = Vector3(q[2], 1.5, q[3])
			v.position = Vector3(q[0], 0.35, q[1])
			var fm := FogMaterial.new()
			fm.density = q[4]
			fm.albedo = Color(0.85, 0.93, 1.0)
			fm.edge_fade = 0.6
			fm.height_falloff = 1.4
			v.material = fm
			world_root.add_child(v)

func _drift(pm: ParticleProcessMaterial) -> void:
	pm.gravity = Vector3(0.0, -0.45, 0.25)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.16
	pm.damping_min = 0.2
	pm.damping_max = 0.7

func _flakes(n: String, amount: int, pos: Vector3, ext: Vector3, dir: Vector3, vmin: float, vmax: float, life: float, size: Vector2, alpha: float) -> GPUParticles3D:
	var g := GPUParticles3D.new()
	g.name = n
	g.amount = maxi(int(amount * snow_amount), 1)
	g.emitting = snow_amount > 0.0
	g.visible = snow_amount > 0.0
	g.lifetime = life
	g.preprocess = life
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.position = pos
	g.visibility_aabb = AABB(-ext - Vector3(16, 8, 70), ext * 2.0 + Vector3(32, 16, 140))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = ext
	pm.direction = dir.normalized()
	pm.spread = 7.0
	pm.initial_velocity_min = vmin
	pm.initial_velocity_max = vmax
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	var rt := GradientTexture1D.new()
	rt.gradient = Look.fade(alpha)
	pm.color_ramp = rt
	g.process_material = pm
	var q := QuadMesh.new()
	q.size = size
	var mat := Look.puff_material(Color(1.0, 1.0, 1.0))
	if size.y > size.x * 3.0: # streaks lie along their flight
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		g.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	q.material = mat
	g.draw_pass_1 = q
	world_root.add_child(g)
	return g

func _build_lights() -> void:
	var on := _bld.m.commit("lamp_on", _mats)
	var off := _bld.m.commit("lamp_off", _mats)
	for k in _bld.lamps.size():
		var pos: Vector3 = _bld.lamps[k][0]
		var lit: bool = _bld.lamps[k][1]
		var mi := MeshInstance3D.new()
		mi.mesh = on if lit else off
		mi.position = pos
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world_root.add_child(mi)
		if not lit:
			continue
		var s := SpotLight3D.new()
		s.position = pos + Vector3(0.0, -0.5, 0.0)
		s.rotation.x = -PI * 0.5
		s.light_color = Color(1.0, 0.79, 0.50)
		s.spot_range = 13.0
		s.spot_angle = 66.0
		s.spot_angle_attenuation = 0.7
		s.spot_attenuation = 0.8
		s.light_volumetric_fog_energy = 1.6
		s.shadow_enabled = absf(pos.x) < 2.0
		s.distance_fade_enabled = true
		s.distance_fade_begin = 45.0
		s.distance_fade_shadow = 32.0
		s.distance_fade_length = 10.0
		world_root.add_child(s)
		var o := _add_light(world_root, pos + Vector3(0.0, -1.1, 0.0), Color(1.0, 0.76, 0.46), 1.0, 9.0)
		o.light_volumetric_fog_energy = 0.4
		_lamps.append({"mesh": mi, "spot": s, "omni": o, "seed": k * 7.31, "bad": k in [2, 7, 12]})
	var gz := (GAP_Z_NEAR + GAP_Z_FAR) * 0.5
	for s: float in [-1.0, 1.0]: # daylight bounced off the snow outside
		var l := _add_light(world_root, Vector3(s * 11.5, 3.4, gz), Color(0.72, 0.86, 1.0), 1.5, 17.0)
		l.light_specular = 0.2
	_gap_light = _add_light(world_root, Vector3(-10.0, 5.0, gz), Color(1.0, 0.66, 0.32), 0.0, 15.0)

func _add_ink() -> void:
	var cam := player.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D if player != null else null
	if cam == null or ink_outline_strength <= 0.0:
		return
	var q := MeshInstance3D.new()
	q.name = "InkOutline"
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	q.mesh = qm
	var sm := ShaderMaterial.new()
	sm.shader = load("res://assets/hivemind/shaders/ink_outline.gdshader")
	sm.set_shader_parameter("strength", ink_outline_strength)
	sm.set_shader_parameter("reach", 40.0)
	sm.render_priority = -100
	q.material_override = sm
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position.z = -1.0
	cam.add_child(q)

# ---------------------------------------------------------------- exit bulkhead

func _build_exit() -> void:
	var z := Builder.END_B
	_exit_leaf.position = Vector3(-Builder.DOOR_W, 0.0, z)
	var ex := Node3D.new()
	ex.name = "ExitBulkhead"
	ex.position = Vector3(0.0, 0.0, z)
	add_child(ex)
	exit_sub_label = _add_label3d(ex, "EXIT LOCKED", Vector3(0.0, 6.55, 0.5), Color(2.4, 0.3, 0.2), 96, 0.0075)
	exit_sub_label.outline_modulate = Color(0.12, 0.0, 0.02)
	exit_sub_label.outline_size = 14
	_exit_count = _add_label3d(ex, "", Vector3(0.0, 5.95, 0.5), Color(2.2, 1.4, 0.4), 64, 0.007)
	_exit_count.outline_modulate = Color(0.1, 0.03, 0.0)
	_exit_count.outline_size = 12
	_exit_light = _add_light(ex, Vector3(0.0, 4.2, 2.2), Color(1.0, 0.42, 0.16), 1.6, 8.0)
	for s: float in [-1.0, 1.0]:
		_add_light(ex, Vector3(s * 3.5, 3.4, 1.0), Color(1.0, 0.1, 0.08), 1.3, 4.5).name = "Red%d" % int(s)
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = Vector3(0.0, 1.9, z + 0.6)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(3.5, 3.8, 1.2)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(4.8, 4.4, 0.9)
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, 2.2, z + 0.1)
	add_child(exit_blocker)

func _unlock_exit() -> void:
	if not exit_locked:
		return
	super._unlock_exit()
	_set_prompt("THE EXIT IS OPEN")
	var cyan := Color(0.25, 0.95, 1.0)
	for l: Label3D in [exit_sub_label, _exit_count]:
		l.modulate = Color(0.5, 2.3, 2.5)
		l.outline_modulate = Color(0.0, 0.1, 0.14)
	for n: String in ["doorlight", "doorlamp"]:
		(_mats[n] as StandardMaterial3D).albedo_color = cyan * 2.4
	for l: OmniLight3D in _exit_light.get_parent().find_children("*", "OmniLight3D", true, false):
		l.light_color = cyan
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_exit_light, "light_energy", 4.0, 0.5)
	tw.tween_property(_exit_light, "omni_range", 13.0, 0.5)
	tw.tween_property(_mats["doorglow"], "albedo_color", Color(0.7, 2.6, 2.9), 0.6)
	tw.tween_property(_exit_leaf, "rotation:y", -1.95, 1.8).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

# ---------------------------------------------------------------- per-frame

func _process_car(delta: float) -> void:
	_outside.advance(delta)
	for c in _cables:
		var joints: Array = c["joints"]
		var ph: float = c["phase"]
		for i in joints.size():
			var j: Node3D = joints[i]
			j.rotation = Vector3(0.16 * sin(pulse_time * 1.7 + ph + float(i) * 0.5), 0.0, 0.2 * sin(pulse_time * 1.3 + ph * 1.7 + float(i) * 0.6))
	for s in _spark_nodes:
		s["next"] = float(s["next"]) - delta
		if float(s["next"]) <= 0.0:
			var sp: CPUParticles3D = s["p"]
			sp.restart()
			sp.emitting = true
			s["next"] = randf_range(1.8, 6.0)
			_flash = 1.0
	_flash = maxf(_flash - delta * 5.0, 0.0)
	_gap_light.light_energy = 1.8 * _flash
	for d in _lamps:
		var t: float = pulse_time + d.seed
		var v := 0.95 + 0.05 * sin(t * 12.0)
		if d.bad: # dying lamps: short stutters, then steady for a while
			var phase := fmod(t * 0.17, 1.0)
			if phase > 0.74:
				v = 0.12 if sin(t * 41.0) * sin(t * 17.0) < 0.1 else 1.0
		v *= lamp_brightness
		d.spot.light_energy = 4.2 * v
		d.omni.light_energy = 0.9 * v
		d.mesh.visible = v > 0.0 or lamp_brightness <= 0.0
	_release_drones()
	_process_summon(delta)

# ---------------------------------------------------------------- enemies

## Graphics Pass (visual only): see scripts/graphics_pass/broken_car_graphics.gd.
func _attach_graphics_pass() -> void:
	var gp := Node.new()
	gp.name = "GraphicsPass"
	gp.set_script(load("res://scripts/graphics_pass/broken_car_graphics.gd"))
	add_child(gp)

func _post_build() -> void:
	for i in mini(frozen_drone_count, DRONE_SPOTS.size()):
		var props := {
			"hp": enemy_hp, "aggro_range": enemy_aggro_range, "enemy_element": broken_enemy_element, "move_speed": frozen_drone_speed,
			"tint_strength": frozen_tint_strength, "hatch": DRONE_SPOTS[i][0], "post": DRONE_SPOTS[i][1], "wreckage": _debris,
		}
		_drones.append(_spawn_enemy(DroneScript, props, DRONE_SPOTS[i][0], 0.0, "enemy_frozen_drone_%d" % i))
	var names := ["enemy_zombie_shambler", "enemy_zombie_runner", "enemy_zombie_brute"]
	for i in mini(frozen_city_zombie_count, ZOMBIE_SPOTS.size()):
		var q: Array = ZOMBIE_SPOTS[i]
		var kind: int = q[2]
		var props := {
			"kind": kind, "hp": maxf(enemy_hp * [1.0, RUNNER_HP, BRUTE_HP][kind], 1.0), "enemy_element": broken_enemy_element,
			"move_speed": frozen_city_zombie_speed * randf_range(0.9, 1.12), "tint_strength": frozen_tint_strength, "wreckage": _debris,
			"pack": _pack, "group_id": i, "wake_range": enemy_aggro_range,
		}
		var pos := Builder.keep_on_floor(Vector3(q[0], 0.0, q[1]), 0.5, _debris)
		_pack.append(_spawn_enemy(ZombieScript, props, pos, randf() * TAU, "%s_%d" % [names[kind], i]))
	_prepare_boss()
	if abominable_summon_mode == SummonMode.DISTRESS_BEACON:
		_build_beacon()
	_attach_graphics_pass()

func _hidden_chest_material() -> Material:
	return _mats["floor"]

## The chest picks its own spot on the floor; here it is lifted onto the snow if it landed in a drift.
func _spawn_hidden_chest() -> void:
	super._spawn_hidden_chest()
	var chest := get_node_or_null("HiddenChest") as Node3D
	for k in 8:
		await get_tree().physics_frame
	if is_instance_valid(chest):
		chest.position.y += maxf(_bld.snow_h(chest.position.x, chest.position.z), 0.0)

## If everything else is down, the drones still in their vents come out by themselves, so nobody has to go looking for them.
var _drone_check_t := 0.0 ## performance: the vent check below runs 4x a second, not every frame

func _release_drones() -> void:
	_drone_check_t -= get_process_delta_time()
	if _drone_check_t > 0.0:
		return
	_drone_check_t = 0.25
	if _mobs_left() == 0:
		return
	var waiting: Array[Node3D] = []
	for e in enemies:
		if not is_instance_valid(e) or not bool(e.get("alive")):
			continue
		if e in _drones and int(e.get("state")) == DroneScript.State.STOWED:
			waiting.append(e)
		else:
			return
	for k in waiting.size():
		waiting[k].call("deploy", 0.4 + 0.6 * k)

func _after_player_hit(_source: Node3D) -> void:
	_flash = 1.0

# ---------------------------------------------------------------- Abominable Snowman: summon

## Built with the car (out of sight), so summoning him mid-run does not stall the game.
func _prepare_boss() -> void:
	boss = SnowmanScript.new()
	boss.name = "boss_abominable_snowman"
	boss.set("player", player)
	boss.set("max_hp", abominable_max_hp)
	boss.set("boss_scale", abominable_scale)
	boss.set("move_speed", abominable_move_speed)
	boss.set("slam_damage", abominable_slam_damage)
	boss.set("boulder_damage", abominable_boulder_damage)
	boss.set("charge_damage", abominable_charge_damage)
	boss.set("swipe_damage", abominable_swipe_damage)
	boss.set("relic_drop_count", abominable_relic_drop_count)
	for v: String in BOSS_MOVESET_VARS:
		boss.set(v, get(v))
	# Clear of the walls and the EXIT at any size; the torn edges are part of the obstacles.
	var reach := 1.1 * abominable_scale
	boss.set("bounds", Rect2(-(CORRIDOR_HALF_WIDTH - reach), EXIT_Z + 4.0 + reach, (CORRIDOR_HALF_WIDTH - reach) * 2.0, (Z_MAX - reach) - (EXIT_Z + 4.0 + reach)))
	boss.set("obstacles", _debris)
	boss.position = Vector3(40.0, -30.0, (GAP_Z_NEAR + GAP_Z_FAR) * 0.5)
	add_child(boss)
	boss.connect("defeated", _on_boss_defeated)
	boss.connect("hit_player", _on_boss_hit_player)
	boss.connect("hp_changed", _on_boss_hp_changed)
	boss.connect("attack_started", _on_boss_attack_started)
	boss.connect("landed", _on_boss_landed)
	boss.connect("shake", _add_shake)
	_build_boss_bar()

func _process_summon(delta: float) -> void:
	_update_shake(delta)
	if boss_summoned:
		return
	match abominable_summon_mode:
		SummonMode.AFTER_CLEARING_THREATS:
			if _mobs_left() == 0:
				_summon_wait -= delta
				if _summon_wait <= 0.0:
					summon_abominable_snowman()
		SummonMode.BREACH_THRESHOLD:
			if player.global_position.z <= BREACH_THRESHOLD_Z:
				summon_abominable_snowman()
		SummonMode.DISTRESS_BEACON:
			var near := _near_beacon()
			_beacon_label.visible = near
			_beacon_light.light_energy = 3.0 if fmod(pulse_time, 1.1) < 0.25 else 0.25

func _near_beacon() -> bool:
	if _beacon == null or player == null or not bool(player.get("controls_enabled")):
		return false
	var d := player.global_position - _beacon.global_position
	return Vector2(d.x, d.z).length() <= BEACON_RANGE

func _unhandled_input(event: InputEvent) -> void:
	super._unhandled_input(event)
	if boss_summoned or is_exiting or PlayerHealth.is_dead or abominable_summon_mode != SummonMode.DISTRESS_BEACON:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E and _near_beacon():
		summon_abominable_snowman()

## Emergency beacon frozen into a snow drift beside the breach, lamp still blinking.
func _build_beacon() -> void:
	_beacon = Node3D.new()
	_beacon.name = "DistressBeacon"
	_beacon.position = BEACON_SPOT
	world_root.add_child(_beacon)
	var k := preload("res://scripts/lost_city_meshes.gd").new(88)
	k.use("prop", Color(0.75, 0.36, 0.12, 0.6))
	k.cyl(Vector3(0, 0.05, 0), 0.34, 0.5, 14, 0.3, 0.03)
	k.cyl(Vector3(0, 0.55, 0), 0.24, 0.42, 14, 0.22, 0.03)
	k.use("hull", Color(0.4, 0.42, 0.4, 0.8))
	for y: float in [0.1, 0.5, 0.94]:
		k.cyl(Vector3(0, y, 0), 0.36 if y < 0.6 else 0.26, 0.07, 14, -1.0, 0.015)
	for e: float in [-1.0, 1.0]:
		k.tube(PackedVector3Array([Vector3(e * 0.3, 0.2, 0), Vector3(e * 0.46, 0.5, 0), Vector3(e * 0.42, 0.9, 0), Vector3(e * 0.2, 1.0, 0)]), 0.025, 0.025, 7)
	k.use("lampglow", Color.WHITE)
	k.box(Vector3(0, 0.74, 0.24), Vector3(0.22, 0.14, 0.04), 0.01)
	k.use("doorlight", Color.WHITE)
	k.lathe(PackedVector2Array([Vector2(0.13, 1.0), Vector2(0.14, 1.12), Vector2(0.1, 1.22), Vector2(0.0, 1.26)]), 14, true)
	k.use("ice")
	for e in 9:
		var a := TAU * e / 9.0
		k.tube(PackedVector3Array([Vector3(cos(a) * 0.35, 0.5, sin(a) * 0.35), Vector3(cos(a) * 0.36, 0.3, sin(a) * 0.36), Vector3(cos(a) * 0.37, 0.12 * (e % 3), sin(a) * 0.37)]), 0.04, 0.006, 5, false)
	k.use("snow")
	var pts := PackedVector3Array()
	for r in 7:
		for q in 17:
			var a := TAU * float(q % 16) / 16.0
			var d := r / 6.0 * (1.15 + 0.2 * sin(a * 3.0) + 0.1 * sin(a * 7.0))
			pts.append(Vector3(cos(a) * d, 0.34 * pow(1.0 - r / 6.0, 0.8) - 0.04, sin(a) * d))
	k.patch(pts, 6, 16, Vector2.ONE, true)
	var mi := MeshInstance3D.new()
	mi.mesh = k.commit("main", _mats)
	_beacon.add_child(mi)
	_beacon_light = _add_light(_beacon, Vector3(0.0, 1.5, 0.0), Color(1.0, 0.2, 0.12), 3.0, 8.0)
	_beacon_label = _add_label3d(_beacon, "PRESS E TO SEND DISTRESS CALL", Vector3(0.0, 1.95, 0.0), Color(1.0, 0.85, 0.4), 48, 0.006)
	_beacon_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_beacon_label.no_depth_test = true
	_beacon_label.visible = false

func summon_abominable_snowman() -> void:
	if boss_summoned or boss == null:
		return
	boss_summoned = true
	if _beacon_label != null:
		_beacon_label.visible = false
		_beacon_light.light_energy = 3.0
	# He lands at the end of the breach away from the player: room to see him come, and never on top of anyone.
	var land_z := GAP_Z_FAR + 4.5 if player.global_position.z > (GAP_Z_NEAR + GAP_Z_FAR) * 0.5 else GAP_Z_NEAR - 4.5
	boss.set("landing_spot", Vector3(3.6, 0.0, land_z))
	boss.call("summon")
	BossMusic.play()
	_show_banner(CheatState.display_name("ABOMINABLE SNOWMAN") + " SUMMONED")
	if banner_tween != null and banner_tween.is_valid():
		banner_tween.kill()
	banner_tween = create_tween()
	banner_tween.tween_interval(3.2)
	banner_tween.tween_property(banner_label, "modulate:a", 0.0, 0.6)
	_set_prompt("SOMETHING IS RUNNING BESIDE THE TRAIN")
	_update_counter()

func _on_boss_landed() -> void:
	_set_prompt("LEFT CLICK TO SLASH // DEFEAT THE " + CheatState.display_name("ABOMINABLE SNOWMAN"))
	create_tween().tween_property(boss_bar, "modulate:a", 1.0, 0.5).set_delay(0.3)
	create_tween().tween_property(counter_label, "position:y", 78.0, 0.3)

# ---------------------------------------------------------------- Abominable Snowman: fight

func _on_boss_attack_started(attack: String) -> void:
	var tip := "ROLL CLEAR"
	match attack:
		"FROST SLAM":
			tip = "JUMP THE SHOCKWAVE"
		"ICE BOULDERS":
			tip = "KEEP MOVING"
		"HOWLING CHARGE":
			tip = "ROLL OUT OF HIS WAY"
	if CheatState.show_attack_hints(): # boss attack captions: tutorial only unless the ATTACK HINTS cheat is on
		_set_prompt("%s // %s" % [attack, tip])

func _on_boss_hit_player(src: Node3D, damage: float) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	var dmg := damage * Elements.get_multiplier(str(src.get("enemy_element")), Elements.starting_weapon_element)
	if not PlayerHealth.damage(dmg):
		return
	_show_banner("HIT // -%d HP" % int(round(dmg)))
	var away := player.global_position - src.global_position
	away.y = 0.0
	var kb := 8.0
	if src.get("last_hit_knockback") != null:
		kb = float(src.get("last_hit_knockback"))
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * kb
	# Frost Slam, its ring and the boulders chill Space Nomad (Elements: slows movement and attacks, stacks to a freeze).
	var chill := int(src.get("last_hit_chill")) if src.get("last_hit_chill") != null else 0
	if chill > 0:
		Elements.chill_player(player, chill)
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)
	_add_shake(0.5)
	_after_player_hit(src)

## EXIT waits for the Snowman, not for the last crawler.
func _try_unlock() -> void:
	if boss_defeated:
		_unlock_exit()

func _on_boss_defeated(b: Node3D) -> void:
	boss_defeated = true
	BossMusic.stop()
	var lo := mini(abominable_chip_reward_min, abominable_chip_reward_max)
	var hi := maxi(abominable_chip_reward_min, abominable_chip_reward_max)
	_drop_boss_chips(b.global_position + Vector3(0.0, 1.2, 0.0), randi_range(lo, hi))
	var tw := create_tween()
	tw.tween_interval(0.7) # let the last of the bar drain
	tw.tween_property(boss_bar, "modulate:a", 0.0, 0.5)
	tw.tween_callback(boss_bar.hide)
	create_tween().tween_property(counter_label, "position:y", 40.0, 0.5).set_delay(1.2)
	_try_unlock()
	_show_banner(CheatState.display_name("ABOMINABLE SNOWMAN") + " DEFEATED // EXIT UNLOCKED")

## The whole reward flies to the player from anywhere in the car and counts up in DATA CHIPS.
func _drop_boss_chips(origin: Vector3, count: int) -> void:
	for i in count:
		var chip := Node3D.new()
		chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
		chip.set("magnet_radius", 200.0)
		chip.set("is_magenta", i % 2 == 1)
		var ang := randf() * TAU
		var out := randf_range(1.5, 4.5)
		chip.set("burst_velocity", Vector3(cos(ang) * out, randf_range(2.5, 6.0), sin(ang) * out))
		chip.position = origin + Vector3(cos(ang) * 0.4, 0.1, sin(ang) * 0.4)
		add_child(chip)

# ---------------------------------------------------------------- Abominable Snowman: camera shake

func _add_shake(strength: float) -> void:
	_shake = maxf(_shake, clampf(strength, 0.0, 1.0))

## Shifts only the picture (lens offset), so it adds to the train's own wobble and never moves the player.
func _update_shake(delta: float) -> void:
	var cam := player.get("player_camera") as Camera3D
	if cam == null or (_shake <= 0.0 and cam.h_offset == 0.0 and cam.v_offset == 0.0):
		return
	_shake = maxf(_shake - delta * 1.7, 0.0)
	var s := _shake * _shake * 0.3
	if bool(player.get("inventory_open")):
		s = 0.0
	cam.h_offset = s * (sin(pulse_time * 61.0) + 0.6 * sin(pulse_time * 97.0 + 1.3))
	cam.v_offset = s * (sin(pulse_time * 73.0 + 0.7) + 0.6 * sin(pulse_time * 113.0))

# ---------------------------------------------------------------- Abominable Snowman: health bar

func _build_boss_bar() -> void:
	boss_bar = Control.new()
	boss_bar.name = "BossBar"
	boss_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_bar.offset_left = -310.0
	boss_bar.offset_right = 310.0
	boss_bar.offset_top = 12.0
	boss_bar.offset_bottom = 76.0
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar.modulate.a = 0.0
	hud.add_child(boss_bar)
	var title := Label.new()
	title.text = CheatState.display_name("ABOMINABLE SNOWMAN")
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_bottom = 34.0
	_style_label(title, 28, Color(0.9, 0.98, 1.0), Color(0.05, 0.16, 0.3))
	boss_bar.add_child(title)
	var frame := _bar_rect(boss_bar, Color(0.02, 0.04, 0.08, 0.95), 0.0)
	frame.offset_top = 37.0
	var rim := _bar_rect(frame, Color(0.62, 0.85, 1.0), 2.0)
	var back := _bar_rect(rim, Color(0.04, 0.07, 0.12), 2.0)
	_bar_trail = _bar_rect(back, Color(1.0, 0.72, 0.4), 0.0)
	_bar_fill = _bar_rect(back, Color(0.3, 0.68, 1.0), 0.0)
	_bar_rect(_bar_fill, Color(0.85, 0.97, 1.0, 0.5), 0.0).anchor_bottom = 0.35
	_bar_flash = _bar_rect(back, Color(1.0, 1.0, 1.0, 0.0), 0.0)

func _bar_rect(parent: Control, col: Color, inset: float) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.offset_left = inset
	r.offset_top = inset
	r.offset_right = -inset
	r.offset_bottom = -inset
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r

## The blue part drops at once, the orange part behind it drains after.
func _on_boss_hp_changed(hp: float, max_hp: float) -> void:
	if _bar_fill == null:
		return
	var f := clampf(hp / maxf(max_hp, 0.01), 0.0, 1.0)
	if f < _bar_fill.anchor_right:
		_bar_flash.color.a = 0.8
		create_tween().tween_property(_bar_flash, "color:a", 0.0, 0.22)
	create_tween().tween_property(_bar_fill, "anchor_right", f, 0.08)
	if _bar_trail_tween != null and _bar_trail_tween.is_valid():
		_bar_trail_tween.kill()
	_bar_trail_tween = create_tween()
	_bar_trail_tween.tween_interval(0.2)
	_bar_trail_tween.tween_property(_bar_trail, "anchor_right", f, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
