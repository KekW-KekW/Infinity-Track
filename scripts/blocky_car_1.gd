extends "res://scripts/car_base.gd"
## Blocky Car (blocky_car_1): a sealed, two-tier voxel car. Everything is built in code from 1 m blocks with generated pixel
## textures (blocky_textures.gd, blocky_voxels.gd); no licensed names, textures, mobs or items. Element: Earth.
##   Upper level, the Hamlet (blocky_layout.gd): a farming village under the train's riveted roof: terraced earth banks along both
##   walls, plank and plaster cottages with stepped roofs, a smithy with two glowing furnaces, the cobbled plaza with its well and
##   market stalls, fenced wheat and carrot plots, an animal pen, a stream with footbridges and, at the far end, the breach: a broad
##   stair dropping through the floor.
##   Lower level, the Underkeep (blocky_underkeep.gd): stone-brick halls with barred cells, a chasm with plank bridges, a library and a
##   store room, and the portal hall: a stepped altar under a rune gate (blocky_portal.gd) that is the EXIT.
## Mobs (blocky_mob.gd): Hamlet farmhands (enemy_blocky_villager), Slab Sentinels guarding the plaza and the breach
## (enemy_blocky_golem), Blink Shades in the Underkeep (enemy_blocky_enderman), Brick Mites (enemy_blocky_mite) and the car's
## Cube Drones (enemy_cube_drone). The portal stays sealed until every mob on both levels is down; its pylons light as they fall.
## Each kill bursts blocky_chip_reward_min..max Data Chips (Cube Drones add drone_bonus_chips).

const Layout := preload("res://scripts/blocky_layout.gd")
const Mob := preload("res://scripts/blocky_mob.gd")
const Portal := preload("res://scripts/blocky_portal.gd")
const Critter := preload("res://scripts/blocky_critter.gd")
const DroneScript := preload("res://scripts/cube_drone_enemy.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const SIGN_FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf"

## Spots in hall metres. Farmhands (x, z) on the village floor (y 0).
const VILLAGER_SPOTS := [Vector2(-3.5, 1.5), Vector2(3.5, -1.5), Vector2(-3.5, -13.5), Vector2(2.5, -23.5), Vector2(-3.5, -31.5),
	Vector2(1.5, -35.5), Vector2(-8.5, 1.5), Vector2(5.5, 4.5), Vector2(-8.5, -23.5), Vector2(0.5, -9.5)]
## Sentinels (x, y, z, yaw): the plaza, then the top of the breach stair.
const GOLEM_SPOTS := [Vector4(-0.5, 0.0, -23.5, 0.0), Vector4(-0.5, 0.0, -38.5, 0.0)]
## Shades (x, y, z): the two ledges over the portal hall, beside the altar, the stair landing, the corridor, the cell block.
const SHADE_SPOTS := [Vector3(-11.0, -6.0, -16.5), Vector3(10.5, -6.0, -11.5), Vector3(3.5, -9.0, -20.5), Vector3(6.5, -9.0, -46.5),
	Vector3(0.5, -9.0, -28.5), Vector3(-0.5, -9.0, 9.5)]
## Mites (x, y, z).
const MITE_SPOTS := [Vector3(-6.5, -9.0, -49.5), Vector3(6.5, -9.0, -43.5), Vector3(-8.5, -9.0, -29.5), Vector3(6.5, -9.0, -29.5),
	Vector3(0.5, -9.0, 12.5), Vector3(-3.5, -9.0, -22.5), Vector3(8.5, -9.0, -20.5), Vector3(-6.5, -9.0, 6.0)]
## Cube Drones (x, z) over the village road.
const DRONE_SPOTS := [Vector2(1.5, 3.5), Vector2(-2.0, -9.0), Vector2(2.0, 8.5), Vector2(-1.5, -2.0), Vector2(3.0, -9.5), Vector2(-3.0, 9.0)]

@export_group("Blocky Car")
## Size of the whole car (both levels and every spot in it).
@export_range(0.8, 1.5, 0.01) var blocky_car_scale: float = 1.0
## On: earth and stone banks line both side walls of the Hamlet. Off: the bare train hull shows (both levels stay sealed).
@export var seal_walls_with_blocks: bool = true
## Hamlet farmhands (hostile townsfolk with pitchforks, axes, sickles and hoes).
@export_range(0, 10) var villager_mob_count: int = 6
@export var villager_mob_hp: float = 4.0
@export var villager_move_speed: float = 2.4
@export var villager_damage: float = 10.0
## Wind-up (seconds) before a farmhand's thrust or chop lands.
@export var villager_telegraph_time: float = 0.75
## Slab Sentinels: one guards the plaza, one the breach stair.
@export_range(0, 2) var golem_mob_count: int = 2
@export var golem_mob_hp: float = 30.0
@export var golem_slam_damage: float = 24.0
## Radius (metres) of the slam's shockwave; the ring on the ground shows it during the wind-up.
@export var golem_slam_radius: float = 3.0
## Speed (m/s) the slam throws Space Nomad back.
@export var golem_knockback: float = 13.0
@export var golem_telegraph_time: float = 1.1
@export var golem_move_speed: float = 1.5
## Blink Shades in the Underkeep (blink beside you, rake, blink away).
@export_range(0, 6) var enderman_mob_count: int = 4
@export var enderman_mob_hp: float = 7.0
## Seconds between a Shade's blinks.
@export var enderman_teleport_cooldown: float = 3.5
@export var enderman_damage: float = 12.0
@export var enderman_move_speed: float = 2.6
## Brick Mites (small stone beetles) in the Underkeep.
@export_range(0, 8) var mite_mob_count: int = 4
@export var mite_mob_hp: float = 1.5
@export var mite_damage: float = 7.0
## Data Chips burst from each defeated mob.
@export_range(0, 20) var blocky_chip_reward_min: int = 1
@export_range(0, 20) var blocky_chip_reward_max: int = 3
@export_enum("Fire", "Water", "Earth") var villager_element: String = "Earth"
@export_enum("Fire", "Water", "Earth") var golem_element: String = "Earth"
@export_enum("Fire", "Water", "Earth") var enderman_element: String = "Water"
@export_enum("Fire", "Water", "Earth") var mite_element: String = "Fire"
@export_group("Cube Drones")
@export var drone_move_speed: float = 2.6
@export_range(0, 6) var drone_count: int = 2
## Hits a Cube Drone takes (blade_damage 1.0 per slash).
@export var drone_hp: float = 2.0
@export_enum("Fire", "Water", "Earth") var drone_element: String = "Earth"
## Extra Data Chips a Cube Drone drops on top of blocky_chip_reward_min..max.
@export var drone_bonus_chips: int = 0
## Data Chips resting on the terrace tops and the watchtower.
@export var hill_chips: int = 1

@export_group("Graphics Pass")
## Master switch and quality tier (0 off, 1 low, 2 medium, 3 high) for the Graphics Pass on this car (graphics_kit.gd). Visual only.
@export var graphics_pass_enabled: bool = true
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 1.0, 0.01) var color_grade_strength: float = 0.7
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
@export_range(0.0, 2.0, 0.05) var foliage_density: float = 1.0
@export_range(0.0, 1.0, 0.01) var foliage_wind_strength: float = 0.4
@export_range(0.0, 2.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0.0, 1.0, 0.01) var enemy_rim_strength: float = 0.5
## Strength of the lantern light shafts (volumetric fog density multiplier, Forward+ only).
@export_range(0.0, 3.0, 0.05) var volumetric_fog_scale: float = 1.0

var layout: Layout
var hall: Node3D
var portal: Portal
var _env: Environment
var _portal_back_label: Label3D
var _sign_font: Font
var _lights: Array[OmniLight3D] = []
var _light_base: Array[float] = []
## 0 = village, 1 = underkeep, 2 = near the breach (always on).
var _light_zone: Array[int] = []
var _forge: Array[OmniLight3D] = []
var _forge_base: Array[float] = []
var _light_check: float = 0.0
var _counter_check: float = 0.0
var _under_f: float = 0.0
var _env_f_applied: float = -1.0

func _init() -> void:
	car_element = "Earth"
	car_display_name = "ENTERING: BLOCKY CAR"

func _init_theme() -> void:
	car_title = "BLOCKY CAR"
	accent = Color(0.5, 2.0, 0.9)
	hit_text_color = Color(1.0, 0.85, 0.4)
	has_ceiling = false

func _start_prompt() -> String:
	return "CLEAR THE HAMLET AND THE UNDERKEEP // THE RUNE PORTAL WAKES WHEN EVERY MOB IS DOWN"

func _counter_text() -> String:
	var lv := _mobs_by_level()
	# Starts with "EXIT" so car_base._exit_text_tick hides it and only flashes it when the player nears the locked portal.
	return "EXIT LOCKED // PORTAL SEALED // MOBS LEFT %d  (HAMLET %d · UNDERKEEP %d)" % [_mobs_left(), lv.x, lv.y]

## In-world signs and the portal count use the plain sign font; the 2D banner and HUD keep the project font.
func _add_label3d(parent: Node, text: String, pos: Vector3, col: Color, size: int, pixel: float) -> Label3D:
	var l: Label3D = super(parent, text, pos, col, size, pixel)
	if _sign_font == null and ResourceLoader.exists(SIGN_FONT_PATH):
		_sign_font = load(SIGN_FONT_PATH) as Font
	if _sign_font != null:
		l.font = _sign_font
	return l

# ---------------------------------------------------------------- environment

## Indoors on both levels: lamplight and a warm haze in the Hamlet, cold torchlit gloom in the Underkeep (_process_car blends them).
func _build_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.03, 0.035, 0.05)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.62, 0.56, 0.46)
	_env.ambient_light_energy = 0.55
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 1.05
	_env.ssao_enabled = true
	_env.ssao_radius = 1.2
	_env.ssao_intensity = 1.6
	_env.glow_enabled = true
	_env.glow_intensity = 0.7
	_env.glow_bloom = 0.05
	_env.glow_hdr_threshold = 1.0
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.46, 0.41, 0.34)
	_env.fog_density = 0.012
	_env.fog_sky_affect = 0.0
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.06
	_env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

# ---------------------------------------------------------------- world

func _build_world() -> void:
	var s := blocky_car_scale
	hall = Node3D.new()
	hall.name = "BlockyHall"
	hall.scale = Vector3.ONE * s
	world_root.add_child(hall)
	layout = Layout.new()
	layout.build(hall, seal_walls_with_blocks)
	_collect_lights()
	_build_signs()
	_build_smoke()
	for i in layout.critter_spots.size():
		var c: Node3D = Critter.new()
		c.set("kind", i % 2)
		c.set("area", layout.pen_rect)
		c.position = layout.critter_spots[i]
		c.rotation.y = randf() * TAU
		c.name = "PenAnimal%d" % i
		hall.add_child(c)

func _hv(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, y, z) * blocky_car_scale

## Floor height (car space) under (x, z) near height y_ref (car space).
func ground_at(x: float, z: float, y_ref: float) -> float:
	var s := blocky_car_scale
	var g: float = layout.v.ground(x / s, z / s, y_ref / s, 0.65)
	return y_ref if g < -1.0e8 else g * s

func _collect_lights() -> void:
	var all: Array[OmniLight3D] = []
	_gather_lights(hall, all)
	for l in all:
		if layout.forge_lights.has(l):
			continue
		var p := hall.to_local(l.global_position)
		var zone := 1 if p.y < -2.0 else 0
		if p.z < -37.0 and p.z > -54.0 and absf(p.x) < 7.0:
			zone = 2
		_lights.append(l)
		_light_base.append(l.light_energy)
		_light_zone.append(zone)
	_forge = layout.forge_lights
	for l in _forge:
		_forge_base.append(l.light_energy)

func _gather_lights(n: Node, out: Array[OmniLight3D]) -> void:
	for c in n.get_children():
		if c is OmniLight3D:
			out.append(c as OmniLight3D)
		_gather_lights(c, out)

## A plank signpost at each sign spot, the text on both faces.
func _build_signs() -> void:
	var wood := _std(Color(0.42, 0.29, 0.17), 0.9, 0.0)
	var wood_d := _std(Color(0.3, 0.2, 0.12), 0.9, 0.0)
	for sp in layout.sign_spots:
		var pos: Vector3 = sp[0]
		var text: String = sp[1]
		var post := Node3D.new()
		post.position = pos
		hall.add_child(post)
		_add_box(post, Vector3(0.0, 0.85, 0.0), Vector3(0.14, 1.7, 0.14), wood_d, true)
		_add_box(post, Vector3(0.0, 1.55, 0.0), Vector3(1.9, 0.74, 0.09), wood, false)
		for side in [1.0, -1.0]:
			var l := _add_label3d(post, text, Vector3(0.0, 1.55, 0.055 * side), Color(0.16, 0.1, 0.05), 48, 0.0042)
			l.outline_size = 0
			l.rotation.y = 0.0 if side > 0.0 else PI
			l.double_sided = false

## Slow chimney smoke from the cottages (not the smithy stack, which vents straight into the roof grate).
func _build_smoke() -> void:
	for p in layout.smoke_spots:
		if p.y > 8.6:
			continue
		var cp := CPUParticles3D.new()
		cp.amount = 10
		cp.lifetime = 3.2
		cp.position = p
		cp.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		cp.emission_box_extents = Vector3(0.15, 0.05, 0.15)
		cp.direction = Vector3(0.15, 1.0, 0.0)
		cp.spread = 12.0
		cp.gravity = Vector3(0.05, 0.12, 0.0)
		cp.initial_velocity_min = 0.25
		cp.initial_velocity_max = 0.45
		cp.scale_amount_min = 0.8
		cp.scale_amount_max = 1.4
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 0.5))
		curve.add_point(Vector2(1.0, 1.6))
		cp.scale_amount_curve = curve
		var grad := Gradient.new()
		grad.set_color(0, Color(0.55, 0.53, 0.5, 0.55))
		grad.set_color(1, Color(0.55, 0.53, 0.5, 0.0))
		cp.color_ramp = grad
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * 0.32
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.roughness = 1.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.material = m
		cp.mesh = bm
		hall.add_child(cp)

# ---------------------------------------------------------------- exit: the rune portal

func _build_exit() -> void:
	var s := blocky_car_scale
	var pc := layout.portal_center
	portal = Portal.new()
	portal.name = "RunePortal"
	portal.position = pc
	portal.pylon_spots = layout.pylon_spots
	hall.add_child(portal)
	portal.build()
	var labels: Array[Label3D] = []
	for side in [1.0, -1.0]:
		var l := _add_label3d(hall, "", pc + Vector3(0.0, 1.35, 0.24 * side), Color(1.6, 1.25, 2.3), 60, 0.0045)
		l.rotation.y = 0.0 if side > 0.0 else PI
		l.outline_modulate = Color(0.05, 0.01, 0.09)
		l.outline_size = 14
		l.double_sided = false
		l.render_priority = 3
		l.outline_render_priority = 2
		labels.append(l)
	exit_sub_label = labels[0]
	_portal_back_label = labels[1]
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = pc * s
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(2.4, 3.8, 0.8) * s
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(3.0, 4.5, 0.3) * s
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = pc * s
	add_child(exit_blocker)

func _update_counter() -> void:
	super._update_counter()
	if exit_sub_label == null:
		return
	var txt := ""
	if exit_locked:
		var n := _mobs_left()
		txt = "PORTAL SEALED\n%d MOBS REMAIN" % n if n != 1 else "PORTAL SEALED\n1 MOB REMAINS"
	else:
		txt = "PORTAL OPEN\nSTEP THROUGH"
	exit_sub_label.text = txt
	if _portal_back_label != null:
		_portal_back_label.text = txt

func _unlock_exit() -> void:
	if not exit_locked:
		return
	super._unlock_exit()
	_set_prompt("THE RUNE PORTAL IS OPEN // STEP THROUGH IT")
	_show_banner("PORTAL OPEN // EXIT UNLOCKED")
	for l in [exit_sub_label, _portal_back_label]:
		if l != null:
			(l as Label3D).modulate = Color(0.6, 2.0, 1.9)
	if portal != null:
		portal.open()

func _enemy_bounds() -> Rect2:
	var s := blocky_car_scale
	return Rect2(-12.0 * s, -55.0 * s, 24.0 * s, 70.0 * s)

func _hidden_chest_pos() -> Vector3:
	return _hv(-9.5, 0.0, -27.5)

func _spawn_hidden_chest() -> void:
	var s := blocky_car_scale
	HiddenChest.spawn(self, _hidden_chest_pos(), 0.6, Rect2(-10.5 * s, -37.0 * s, 21.0 * s, 47.0 * s))

# ---------------------------------------------------------------- mobs

func _mob_props(kind: int) -> Dictionary:
	return {
		"kind": kind,
		"world": layout.v,
		"world_scale": blocky_car_scale,
		"chip_reward_min": blocky_chip_reward_min,
		"chip_reward_max": blocky_chip_reward_max,
		"bounds": _enemy_bounds(),
	}

func _post_build() -> void:
	var s := blocky_car_scale
	if player != null:
		player.global_position = _hv(0.0, 0.05, 14.0)
	for i in clampi(villager_mob_count, 0, VILLAGER_SPOTS.size()):
		var sp: Vector2 = VILLAGER_SPOTS[i]
		var props := _mob_props(Mob.Kind.FARMHAND)
		props.merge({
			"hp": villager_mob_hp,
			"move_speed": villager_move_speed,
			"telegraph_time": villager_telegraph_time,
			"strike_range": 1.75 * s,
			"recover_time": 0.9,
			"aggro_range": 10.0 * s,
			"contact_damage": villager_damage,
			"enemy_element": villager_element,
			"variant": i,
		})
		var pos := Vector3(sp.x * s, 0.0, sp.y * s)
		pos.y = ground_at(pos.x, pos.z, 0.0)
		props["home"] = pos
		_name_mob(_spawn_enemy(Mob, props, pos, randf() * TAU, "enemy_blocky_villager"), "enemy_blocky_villager", i)
	for i in clampi(golem_mob_count, 0, GOLEM_SPOTS.size()):
		var g: Vector4 = GOLEM_SPOTS[i]
		var props := _mob_props(Mob.Kind.SENTINEL)
		var pos := _hv(g.x, g.y, g.z)
		pos.y = ground_at(pos.x, pos.z, pos.y)
		props.merge({
			"hp": golem_mob_hp,
			"move_speed": golem_move_speed,
			"telegraph_time": golem_telegraph_time,
			"strike_range": 2.4 * s,
			"recover_time": 1.3,
			"aggro_range": 9.0 * s,
			"leash_range": 8.0 * s,
			"contact_damage": golem_slam_damage,
			"slam_radius": golem_slam_radius * s,
			"knockback": golem_knockback,
			"enemy_element": golem_element,
			"variant": i,
			"home": pos,
		})
		_name_mob(_spawn_enemy(Mob, props, pos, g.w, "enemy_blocky_golem"), "enemy_blocky_golem", i)
	for i in clampi(enderman_mob_count, 0, SHADE_SPOTS.size()):
		var sp3: Vector3 = SHADE_SPOTS[i]
		var props := _mob_props(Mob.Kind.SHADE)
		var pos := sp3 * s
		pos.y = ground_at(pos.x, pos.z, pos.y)
		props.merge({
			"hp": enderman_mob_hp,
			"move_speed": enderman_move_speed,
			"telegraph_time": 0.55,
			"strike_range": 1.9 * s,
			"recover_time": 0.95,
			"aggro_range": 12.0 * s,
			"teleport_cooldown": enderman_teleport_cooldown,
			"contact_damage": enderman_damage,
			"enemy_element": enderman_element,
			"variant": i,
			"home": pos,
		})
		_name_mob(_spawn_enemy(Mob, props, pos, randf() * TAU, "enemy_blocky_enderman"), "enemy_blocky_enderman", i)
	for i in clampi(mite_mob_count, 0, MITE_SPOTS.size()):
		var sp4: Vector3 = MITE_SPOTS[i]
		var props := _mob_props(Mob.Kind.MITE)
		var pos := sp4 * s
		pos.y = ground_at(pos.x, pos.z, pos.y)
		props.merge({
			"hp": mite_mob_hp,
			"move_speed": 3.4,
			"strike_range": 0.95 * s,
			"aggro_range": 8.0 * s,
			"contact_damage": mite_damage,
			"enemy_element": mite_element,
			"variant": i,
			"home": pos,
		})
		_name_mob(_spawn_enemy(Mob, props, pos, randf() * TAU, "enemy_blocky_mite"), "enemy_blocky_mite", i)
	var road := Rect2(-4.5 * s, -10.0 * s, 9.0 * s, 20.0 * s)
	for i in clampi(drone_count, 0, DRONE_SPOTS.size()):
		var d: Vector2 = DRONE_SPOTS[i]
		var props := {
			"hp": drone_hp,
			"move_speed": drone_move_speed,
			"enemy_element": drone_element,
			"bounds": road,
			"hover_height": 0.9,
		}
		var e := _spawn_enemy(DroneScript, props, Vector3(d.x * s, 0.0, d.y * s), 0.0, "enemy_cube_drone")
		_name_mob(e, "enemy_cube_drone", i)
		e.set_meta(&"_chips_dropped", true) # the car bursts their chips (blocky_chip_reward + drone_bonus_chips)
		e.set_meta(&"blocky_drone", true)
	# Data Chips on the terrace tops and the watchtower.
	if hill_chips > 0:
		var spots := layout.chip_spots
		for k in mini(spots.size(), 8):
			var tp: Vector3 = spots[k]
			for j in hill_chips:
				var chip := Node3D.new()
				chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
				chip.set("magnet_radius", DataChips.chip_magnet_radius)
				chip.set("is_magenta", j % 2 == 1)
				chip.position = (tp + Vector3((j - (hill_chips - 1) * 0.5) * 0.5, 0.0, 0.0)) * s
				add_child(chip)
	_graphics_pass.call_deferred()
	if mobs_total == 0:
		_unlock_exit.call_deferred()

## Readable node names: enemy_blocky_villager, enemy_blocky_villager2, ...
func _name_mob(e: Node, base: String, i: int) -> void:
	if e != null:
		e.name = base if i == 0 else "%s%d" % [base, i + 1]

func _mobs_by_level() -> Vector2i:
	var above := 0
	var below := 0
	var split := -3.5 * blocky_car_scale
	for e in enemies:
		if not is_instance_valid(e) or not bool(e.get("alive")):
			continue
		if e.global_position.y > split:
			above += 1
		else:
			below += 1
	return Vector2i(above, below)

func _on_enemy_defeated(e: Node3D) -> void:
	if is_instance_valid(e) and e.has_meta(&"blocky_drone"):
		var lo := mini(blocky_chip_reward_min, blocky_chip_reward_max)
		var hi := maxi(blocky_chip_reward_min, blocky_chip_reward_max)
		var n := randi_range(maxi(lo, 0), maxi(hi, 0)) + maxi(drone_bonus_chips, 0)
		var origin := e.global_position + Vector3(0.0, 1.0, 0.0)
		if n > 0:
			_spawn_chip_burst(origin, n)
		DataChips._maybe_drop_potion(self, origin)
	super._on_enemy_defeated(e)
	if portal != null and mobs_total > 0:
		portal.set_progress(float(mobs_defeated) / float(mobs_total))

## A Sentinel's slam throws Space Nomad back (the base hit already pushed 5 m/s).
func _after_player_hit(source: Node3D) -> void:
	if source == null or not is_instance_valid(source) or player == null:
		return
	var kb = source.get("knockback")
	if kb == null or float(kb) <= 0.0:
		return
	var away := player.global_position - source.global_position
	away.y = 0.0
	if away.length_squared() < 0.0001:
		away = Vector3(sin(source.rotation.y), 0.0, cos(source.rotation.y))
	player.velocity += away.normalized() * float(kb)
	player.velocity.y = maxf(player.velocity.y, 4.2)

# ---------------------------------------------------------------- per frame

func _process_car(delta: float) -> void:
	if layout == null or player == null:
		return
	var s := blocky_car_scale
	var py := player.global_position.y / s
	# 0 in the Hamlet, 1 in the Underkeep, blended down the breach stair.
	var target_f := clampf((-py - 1.5) / 4.5, 0.0, 1.0)
	_under_f = move_toward(_under_f, target_f, delta * 1.5)
	var f := _under_f
	if _env != null and not is_equal_approx(f, _env_f_applied):
		_env_f_applied = f
		_env.ambient_light_color = Color(0.62, 0.56, 0.46).lerp(Color(0.36, 0.4, 0.55), f)
		_env.ambient_light_energy = lerpf(0.55, 0.3, f)
		_env.fog_light_color = Color(0.46, 0.41, 0.34).lerp(Color(0.07, 0.08, 0.11), f)
		_env.fog_density = lerpf(0.012, 0.028, f)
	# Lights of the other level go dark (they would only leak through the floor); the breach keeps both.
	_light_check -= delta
	var refresh := _light_check <= 0.0
	if refresh:
		_light_check = 0.25
	var show_village := py > -6.5
	var show_under := py < -1.0
	for i in _lights.size():
		var l := _lights[i]
		if not is_instance_valid(l):
			continue
		if refresh:
			var z := _light_zone[i]
			l.visible = z == 2 or (z == 0 and show_village) or (z == 1 and show_under)
		if l.visible:
			var fl := 0.88 + 0.08 * sin(pulse_time * 7.9 + i * 1.7) + 0.04 * sin(pulse_time * 19.0 + i * 2.3)
			l.light_energy = _light_base[i] * fl
	for i in _forge.size():
		if is_instance_valid(_forge[i]):
			_forge[i].visible = show_village
			_forge[i].light_energy = _forge_base[i] * (0.82 + 0.13 * sin(pulse_time * 11.0 + i) + 0.07 * sin(pulse_time * 27.0 + i * 3.0))
	for i in layout.lantern_pivots.size():
		var p := layout.lantern_pivots[i]
		if is_instance_valid(p):
			p.rotation.z = sin(pulse_time * 0.9 + i * 1.3) * 0.05
			p.rotation.x = sin(pulse_time * 0.7 + i * 2.1) * 0.035
	_counter_check -= delta
	if _counter_check <= 0.0:
		_counter_check = 0.5
		_update_counter()

# ---------------------------------------------------------------- graphics pass (visual only)

## Warm lamplit Hamlet / cold Underkeep look: amber-teal grade, thin lantern light shafts, drifting dust, forge embers, blocky
## grass patches on the earth banks, and PBR + rim + accents on every mob. The pixel textures of the blocks are left untouched
## on purpose (a normal map would blur the voxel look); depth comes from light, shadow, fog and particles.
func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or not is_inside_tree() or hall == null:
		return
	var sun: DirectionalLight3D = null
	for ch in get_children():
		if ch is DirectionalLight3D:
			sun = ch
	if _env != null and GKit.SDK.forward_plus() and int(c["graphics_quality_tier"]) >= 2:
		_env.volumetric_fog_enabled = true
		_env.volumetric_fog_density = 0.012
		_env.volumetric_fog_albedo = Color(0.85, 0.78, 0.66)
		_env.volumetric_fog_length = 40.0
		_env.volumetric_fog_anisotropy = 0.4
	GKit.apply_world(self, c, _env, sun, {
		"brightness": 1.03, "contrast": 1.07, "saturation": 1.1, "shadow": Color(0.9, 0.97, 1.04), "high": Color(1.07, 1.0, 0.88),
		"glow_cap": 8.0, "fog_mul": 1.0, "god_ray": 1.4})
	GKit.cap_shadowed_lights(c, self)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPDust", "amount": 120, "extents": Vector3(9, 3.0, 9), "size": 0.06, "lifetime": 8.0,
			"color": Color(1.0, 0.92, 0.72, 0.28), "velocity": Vector3(0.04, 0.02, 0.0), "turbulence": 0.4})
	for l in layout.forge_lights:
		if is_instance_valid(l):
			var sp := GKit.ambient_particles(hall, c, {"name": "GPForgeSparks", "amount": 28, "extents": Vector3(0.5, 0.3, 0.5), "size": 0.05,
				"lifetime": 2.6, "color": Color(1.0, 0.55, 0.15, 0.9), "velocity": Vector3(0.0, 0.5, 0.0), "turbulence": 0.6, "range": 25.0})
			if sp != null:
				sp.position = hall.to_local(l.global_position) + Vector3(0, 0.6, 0)
	# mobs: materials are mutated in place by the kit (hit flashes keep working); shared enemy base scripts are untouched
	for e in enemies:
		if not is_instance_valid(e):
			continue
		var n := String(e.name)
		if n.contains("golem"):
			GKit.apply_enemy_look(e, c, "stone", Color(0.6, 1.0, 0.6), {"kind": "sparks", "color": Color(0.7, 0.9, 0.6, 0.5), "height": 1.2, "amount": 0.6})
		elif n.contains("enderman"):
			GKit.apply_enemy_look(e, c, "enemy_cyber", Color(0.75, 0.4, 1.0), {"kind": "spores", "color": Color(0.7, 0.35, 1.0, 0.7), "height": 1.2})
		elif n.contains("mite"):
			GKit.apply_enemy_look(e, c, "enemy_armor", Color(1.0, 0.6, 0.3), {"kind": "embers", "color": Color(1.0, 0.5, 0.2, 0.6), "height": 0.3, "amount": 0.5})
		elif n.contains("drone"):
			GKit.apply_enemy_look(e, c, "enemy_cyber", Color(0.5, 1.0, 0.8))
		else:
			GKit.apply_enemy_look(e, c, "enemy_cloth", Color(1.0, 0.85, 0.55))
	# blocky grass tufts on the earth banks (real floor raycast, never on the road or the breach)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree() or hall == null:
		return
	var nz := FastNoiseLite.new()
	nz.seed = int(c.get("procedural_seed", 1337))
	nz.frequency = 0.12
	var accept := func(lp: Vector3) -> bool:
		return lp.y > -0.4 and absf(lp.x) > 5.2 and lp.z > -37.0 and nz.get_noise_2d(lp.x, lp.z) > -0.05
	var seed_ := int(c["procedural_seed"])
	GKit.scatter(hall, c, GKit.grass_mesh(seed_, 6, 0.38, 0.11), GKit.sway_material(c, Color(0.08, 0.26, 0.07), Color(0.4, 0.62, 0.2)),
		Rect2(-14.0, -37.0, 28.0, 52.0), 700, seed_ + 1, 6.0, 12.0, Vector2(0.7, 1.3), accept)
