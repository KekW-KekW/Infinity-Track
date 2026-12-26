extends "res://scripts/car_base.gd"
## Undead Asylum Car (asylum_car_1). A ruined prison courtyard under a pale, ash-flecked sky (scripts/asylum_courtyard.gd):
## worn flagstones, drum-column arcades with barred cells behind them, torches and clay urns, rubble and a fallen column; at the
## north end three steps climb to a terrace with two great columns and braziers before the riveted iron double door, the EXIT.
## Stairs at both sides rise to balconies where crossbowmen keep watch.
## Enemies (scripts/asylum_undead.gd, Mixamo characters):
##   enemy_asylum_hollow   : shackled prisoners that shamble in and claw after a clear wind-up.
##   enemy_undead_knight   : black-plated knights with great swords; slow, steady, heavy telegraphed cleaves, hard to flinch.
##                           Their hits also drain extra OVER CHARGE (undead_knight_overcharge_drain).
##   enemy_asylum_crossbow : marksmen on the balconies and in the cell doorways; an ember sight-line tracks you, LOCKS and flares,
##                           then the bolt flies down that lane. Sprint or roll out of it, or slash the bolt aside.
## Every hit that lands drains OVER CHARGE (asylum_stamina_drain). Each kill bursts asylum_chip_reward_min..max Data Chips.
## Clear every undead to unseal the door; the count shows on the HUD and on the door itself.
## The clay urns and jars shatter under the Laser Light Blade (scripts/asylum_pot.gd; scenery only, no loot): see "Clay Pots".

const Court := preload("res://scripts/asylum_courtyard.gd")
const Undead := preload("res://scripts/asylum_undead.gd")
const DemonEvent := preload("res://scripts/asylum_demon_event.gd")
const AsylumGfx := preload("res://scripts/graphics_kit/asylum_gfx.gd")
const SIGN_FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf"

## Spots in hall metres (x, z); y comes from the floor. Crossbow spots carry their facing (yaw) too.
const HOLLOW_SPOTS := [Vector2(-4.0, 9.5), Vector2(5.0, 3.5), Vector2(-6.0, -2.5), Vector2(2.5, -9.0), Vector2(-11.8, 6.0), Vector2(11.8, -4.0)]
const KNIGHT_SPOTS := [Vector2(-2.6, -16.4), Vector2(3.2, -6.0), Vector2(0.5, 4.0), Vector2(-4.5, -10.5)]
## Balconies first (x, y, z, yaw), then cell doorways.
const CROSSBOW_SPOTS := [
	Vector4(-7.7, Court.BAL_Y, -21.9, 0.0), Vector4(7.7, Court.BAL_Y, -21.9, 0.0),
	Vector4(-14.5, Court.GAL_Y, 0.75, PI * 0.5), Vector4(14.5, Court.GAL_Y, 9.25, -PI * 0.5),
	Vector4(14.5, Court.GAL_Y, -7.75, -PI * 0.5), Vector4(-14.5, Court.GAL_Y, 17.75, PI * 0.5),
]

@export_group("Undead Asylum")
## Size of the whole courtyard (and the spots in it).
@export_range(0.8, 1.5, 0.01) var asylum_car_scale: float = 1.0
@export_range(0, 6) var asylum_hollow_count: int = 4
## Hit points of an Asylum Hollow (blade_damage 1.0 per slash; Fire blade vs Earth = x1.5).
@export var asylum_enemy_hp: float = 4.0
## Hollow walk speed.
@export var asylum_move_speed: float = 2.2
## Wind-up (seconds) before a Hollow's claw lands.
@export var hollow_telegraph_time: float = 0.9
@export_range(0, 4) var undead_knight_count: int = 2
@export var undead_knight_hp: float = 12.0
@export var undead_knight_speed: float = 1.5
## Wind-up (seconds) of a knight's cleave: the blade glows ember while it rises.
@export var undead_knight_telegraph_time: float = 1.15
@export var undead_knight_damage: float = 22.0
## Extra OVER CHARGE a knight's landed hit drains, on top of asylum_stamina_drain.
@export var undead_knight_overcharge_drain: float = 22.0
@export_range(0, 6) var crossbow_enemy_count: int = 3
@export var crossbow_enemy_hp: float = 3.0
## Seconds between a crossbowman's shots (aim + lock + reload).
@export var crossbow_fire_interval: float = 3.4
@export var crossbow_bolt_speed: float = 15.0
@export var crossbow_bolt_damage: float = 12.0
## How long the sight-line tracks you, then how long it holds LOCKED (your dodge window) before the bolt flies.
@export var crossbow_aim_time: float = 1.15
@export var crossbow_lock_time: float = 0.5
## Data Chips burst from each defeated undead.
@export_range(0, 20) var asylum_chip_reward_min: int = 1
@export_range(0, 20) var asylum_chip_reward_max: int = 3
## OVER CHARGE drained from Space Nomad whenever an asylum enemy lands a hit.
@export var asylum_stamina_drain: float = 28.0
@export_enum("Fire", "Water", "Earth") var hollow_element: String = "Earth"
@export_enum("Fire", "Water", "Earth") var knight_element: String = "Fire"
@export_enum("Fire", "Water", "Earth") var crossbow_element: String = "Water"

@export_group("Undead Asylum - Clay Pots")
## The clay urns and jars break when a Laser Light Blade swing reaches them (no loot: they are scenery).
@export var pots_breakable: bool = true
## Slashes it takes to break one (1 = the first hit; more make it rock on each earlier hit).
@export_range(1, 5) var pot_hits_to_break: int = 1
## Extra reach (m) of a swing against pots, on top of blade_reach and the pot's own radius.
@export var pot_reach_bonus: float = 0.0
## Curved clay pieces a whole pot bursts into (a pot that is already broken makes about half).
@export_range(4, 24) var pot_shard_count: int = 12
## How hard the pieces fly (m/s); they also kick away from the blade.
@export var pot_shard_speed: float = 3.2
## Pull on the flying pieces (m/s^2).
@export var pot_shard_gravity: float = 13.0
## Pieces of each pot that stay on the floor for good; the rest sink away after pot_shard_linger_time seconds.
@export_range(0, 24) var pot_shards_kept: int = 5
@export var pot_shard_linger_time: float = 8.0
## Puffs in the clay-dust cloud (0 = none).
@export_range(0, 80) var pot_dust_amount: int = 26
## Volume of the shatter (SFX bus). 1 = normal.
@export_range(0.0, 2.0, 0.01) var pot_break_volume: float = 0.9

@export_group("Undead Asylum - Return Visit")
## True only in the return-visit car, scenes/asylum_return_car_1.tscn (RunManager.asylum_return_boss_scene): the hall is
## empty in the rain, the UNDEAD DEMON drops in from the roofline, and at half health he breaks the floor and the fight
## falls into the cells below (scripts/asylum_demon_event.gd; the groups below tune it).
## scenes/asylum_car_1.tscn (false) is always the normal arena. Load either scene on its own to test it.
@export var asylum_completed: bool = false
## Unused since the Dec 21 rework (the floor now breaks at demon_phase2_hp_threshold); kept so the scene file still loads clean.
@export var floor_collapse_trigger_distance: float = 19.0
## How far below the courtyard the floor of the cells lies.
@export_range(6.0, 12.0, 0.1) var canal_depth: float = 8.0
@export var undead_demon_max_hp: float = 60.0
## Size of the demon (1.0 = about 4.4 m to the top of his head).
@export_range(0.7, 1.3, 0.01) var undead_demon_scale: float = 1.0
## Damage of his heaviest blow (the greataxe cleave); the sweep, lunge, shockwave and roar deal set fractions of it.
@export var undead_demon_damage: float = 24.0
## Data Chip jackpot when he falls.
@export_range(0, 60) var demon_boss_chip_reward_min: int = 15
@export_range(0, 60) var demon_boss_chip_reward_max: int = 25
## Totems (relics) the Undead Demon drops into the Relics Slot when he falls.
@export_range(0, 4) var demon_boss_relic_drop_count: int = 1

@export_group("Undead Asylum - Return Visit: Floor Collapse")
## Seconds he holds the greataxe overhead charging it while the floor rumbles (shake, dust, stone chips, cracks), before the blow that drops it.
@export_range(0.3, 8.0, 0.1) var floor_rumble_duration: float = 2.6
## While the floor rumbles, Space Nomad can't step (or roll) back off the breaking section.
@export var prevent_escape_during_rumble: bool = true
## Seconds the fall into the canal vault lasts (Space Nomad's gravity is eased for the drop). 0 = a normal fall.
@export_range(0.0, 5.0, 0.1) var fall_watch_duration: float = 2.0
## Camera pull-back while falling (1.0 = none).
@export_range(1.0, 2.5, 0.05) var fall_camera_pullback: float = 1.6

@export_group("Undead Asylum - Return Visit: Undead Demon")
## Degrees per second he turns to keep facing Space Nomad while closing in and through every wind-up, until the attack commits.
@export_range(30.0, 720.0, 5.0) var demon_tracking_turn_rate: float = 180.0
## Draw floor markers (circle / wedge / lane) where his attacks will land. Off = read his pose, wings, axe and roar.
@export var show_attack_destination_indicators: bool = false
## Use flight clips ("fly" / "hover" / "dive") when the demon's clip library has them; otherwise the battle cry and the leap and
## fall of his "land" clip.
@export var auto_bind_best_available_animations: bool = true
## SKY DIVE (phase 2, in the cells): at or below this fraction of his max HP he flies up the shaft out of reach (once per fight).
@export_range(0.05, 0.95, 0.01) var demon_dive_hp_threshold: float = 0.25
## Seconds he stays up in the sky before diving: the time Space Nomad has to reach an open cell.
@export_range(2.0, 30.0, 0.5) var demon_sky_duration: float = 6.0
## Flat damage of the dive slam to Space Nomad anywhere outside an open cell at impact (not scaled by elements).
@export_range(0, 200) var demon_dive_slam_damage: int = 60
## Share of the slam damage taken when jumping / airborne at impact (1 = a jump does not save you; only a cell does).
@export_range(0.0, 1.0, 0.05) var demon_dive_airborne_damage_scale: float = 1.0
## Reach of the slam in metres. 0 = the whole floor of the cells.
@export_range(0.0, 30.0, 0.5) var demon_dive_slam_radius: float = 0.0
## Dive speed in metres per second (slower = the screen brightens for longer on his way down).
@export_range(8.0, 60.0, 1.0) var demon_dive_speed: float = 16.0
## Seconds at the end of the sky time he spends lining up over Space Nomad before he commits to the dive.
@export_range(0.2, 3.0, 0.1) var demon_dive_track_time: float = 0.8

@export_group("Undead Asylum - Return Visit: Entrance")
## Play the entrance cutscene (off = he just drops in; the landing still cracks the floor, breaks the pots and shuts the gate).
@export var demon_intro_cinematic_enabled: bool = true
## How far up the walk from the entry landing Space Nomad gets before it starts.
@export_range(1.0, 20.0, 0.5) var intro_trigger_distance: float = 5.0
## Seconds of quiet first: grit trickling down, the pots rattling.
@export_range(0.4, 8.0, 0.1) var intro_quiet_time: float = 3.0
## Seconds the winged shadow takes to cross the flagstones.
@export_range(0.3, 5.0, 0.1) var intro_shadow_time: float = 1.8
## Height he drops from (metres above the courtyard floor).
@export_range(8.0, 40.0, 0.5) var intro_drop_height: float = 20.0
## How far in front of Space Nomad he lands.
@export_range(4.0, 14.0, 0.5) var intro_land_distance: float = 7.0
## Seconds the name card stays up.
@export_range(1.0, 8.0, 0.1) var intro_name_hold: float = 3.4
## Every clay pot within this many metres of the landing shatters.
@export_range(0.0, 40.0, 0.5) var pot_shatter_radius: float = 9.0
@export var demon_intro_title: String = "UNDEAD DEMON"
@export var demon_intro_subtitle: String = "LAST WARDEN OF THE ASYLUM"
## Height of the black cutscene bars (pixels).
@export_range(0.0, 200.0, 1.0) var cutscene_letterbox_height: float = 86.0
## Rain over the courtyard (and down the shaft once the floor is open).
@export var rain_enabled: bool = true
@export_range(100, 6000, 50) var rain_amount: int = 1500
@export_range(0.0, 2.0, 0.05) var rain_volume: float = 0.5

@export_group("Undead Asylum - Return Visit: Pillars (Phase 1)")
## Free-standing stone pillars in the courtyard: a WINGED LUNGE that runs into one smashes it and stuns him.
@export var pillars_enabled: bool = true
@export_range(0, 4) var pillar_count: int = 4
@export_range(3.0, 8.0, 0.1) var pillar_height: float = 5.4
@export_range(0.35, 0.9, 0.01) var pillar_radius: float = 0.55
## Seconds he is stunned (circling yellow stars) after running into a pillar.
@export_range(0.5, 10.0, 0.1) var pillar_stun_time: float = 4.0
## Share of his max HP the collision costs him.
@export_range(0.0, 0.3, 0.01) var pillar_hit_damage_fraction: float = 0.04

@export_group("Undead Asylum - Return Visit: Cells (Phase 2)")
## Fraction of his max HP where he breaks the courtyard floor and the fight drops to the cells.
@export_range(0.1, 0.9, 0.01) var demon_phase2_hp_threshold: float = 0.5
## Play the floor-break cutscene (off = the floor goes at once).
@export var floor_break_cinematic_enabled: bool = true
## Blade damage the torn-off cell grille soaks up before it breaks (blade_damage is 1.0 per slash).
@export_range(0.0, 40.0, 0.5) var grille_shield_hits: float = 8.0
## Half-angle (degrees) in front of him the grille covers: hits from outside it reach him.
@export_range(20.0, 120.0, 1.0) var grille_shield_block_half_angle: float = 70.0
## Size of the carried grille against the one on the cell.
@export_range(0.4, 1.2, 0.01) var grille_shield_scale: float = 0.8
## How bright (0..1 of full white) the screen gets by the moment the sky dive lands.
@export_range(0.0, 1.0, 0.01) var dive_flash_max: float = 0.85
## Seconds the white-out takes to clear after the impact.
@export_range(0.2, 5.0, 0.1) var dive_flash_fade_time: float = 1.5
## The dive brings down the vault round the shaft.
@export var dive_breaks_vault: bool = true
## Vault stones that fall when it does.
@export_range(0, 120) var dive_rubble_count: int = 46

@export_group("Graphics Pass")
## Graphics Pass (scripts/graphics_kit/asylum_gfx.gd): visual-only extras. Off = the car looks exactly as before.
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0, 2) var particle_quality: int = 2
@export_range(0.0, 3.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0.0, 3.0, 0.05) var foliage_density: float = 1.0
@export_range(0.0, 2.0, 0.05) var foliage_wind_strength: float = 0.4
@export_range(0.0, 3.0, 0.05) var volumetric_fog_scale: float = 1.0
@export_range(0.0, 1.5, 0.05) var god_ray_strength: float = 0.6
@export_range(0.0, 1.0, 0.05) var color_grade_strength: float = 0.7
@export_range(0.0, 2.0, 0.05) var glow_intensity: float = 0.6
@export_range(0.0, 4.0, 0.05) var glow_hdr_threshold: float = 1.1
@export_range(0.0, 1.0, 0.05) var bloom_cap_on_telegraphs: float = 0.4
@export var enemy_pbr_enabled: bool = true
@export_range(0.0, 1.0, 0.05) var enemy_rim_strength: float = 0.5
@export_range(0.0, 1.0, 0.05) var enemy_sss_strength: float = 0.3
@export_range(0.0, 3.0, 0.05) var enemy_emissive_scale: float = 1.3
@export_range(0.0, 2.0, 0.05) var enemy_particle_amount: float = 0.5
## Height scale of the decorative noise-displaced layers (ash drifts); the physics floor stays flat.
@export_range(0.0, 1.0, 0.05) var displace_strength: float = 0.35
@export var procedural_seed: int = 1337

var court: Court
var hall: Node3D
var _torch_base: Array[float] = []
var _sign_font: Font
## Return visit only (see asylum_completed): the collapse + Undead Demon event.
var demon_event: DemonEvent
var _return_visit: bool = false

func _init() -> void:
	car_element = "Fire"
	car_display_name = "ENTERING: UNDEAD ASYLUM"

func _init_theme() -> void:
	_return_visit = asylum_completed # set by the scene: asylum_return_car_1.tscn = return visit, asylum_car_1.tscn = normal arena
	if _return_visit:
		car_display_name = "ENTERING: UNDEAD ASYLUM — DEPTHS"
	car_title = "ASYLUM"
	accent = Color(2.3, 0.8, 0.28)
	hit_text_color = Color(1.0, 0.5, 0.2)
	has_ceiling = false

func _start_prompt() -> String:
	if _return_visit:
		return "THE ASYLUM IS SILENT // WALK ON"
	return "WATCH THE WIND-UP // DODGE THE LOCKED SIGHT-LINE // YOUR OVER CHARGE IS THE TARGET"

func _counter_text() -> String:
	if _return_visit:
		if demon_event == null or demon_event.phase == DemonEvent.Phase.QUIET:
			return "THE HALL IS EMPTY"
		return _helper("EXIT SEALED // DEFEAT THE UNDEAD DEMON", "EXIT SEALED")
	return "EXIT SEALED // UNDEAD LEFT %d" % _mobs_left()

## In-world signs (the door's EXIT and its count) use the plain sign font; the 2D banner and HUD keep the project font.
func _add_label3d(parent: Node, text: String, pos: Vector3, col: Color, size: int, pixel: float) -> Label3D:
	var l: Label3D = super(parent, text, pos, col, size, pixel)
	if _sign_font == null and ResourceLoader.exists(SIGN_FONT_PATH):
		_sign_font = load(SIGN_FONT_PATH) as Font
	if _sign_font != null:
		l.font = _sign_font
	return l

# ---------------------------------------------------------------- environment

## Pale overcast sky over the open courtyard, cold daylight from high to the south-west, torchlight doing the rest.
func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.46, 0.5, 0.56)
	sky_mat.sky_horizon_color = Color(0.74, 0.76, 0.79)
	sky_mat.ground_horizon_color = Color(0.5, 0.5, 0.5)
	sky_mat.ground_bottom_color = Color(0.16, 0.15, 0.15)
	sky_mat.sun_angle_max = 8.0
	sky_mat.sky_energy_multiplier = 0.9
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42
	env.ambient_light_sky_contribution = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.8
	env.fog_enabled = true
	env.fog_light_color = Color(0.58, 0.6, 0.64)
	env.fog_density = 0.0042
	env.fog_sky_affect = 0.2
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.82
	env.adjustment_contrast = 1.06
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.name = "Daylight"
	key.rotation_degrees = Vector3(-56.0, 32.0, 0.0)
	key.light_color = Color(0.8, 0.85, 0.95)
	key.light_energy = 0.75
	key.shadow_enabled = true
	key.shadow_blur = 1.8
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.directional_shadow_max_distance = 60.0
	add_child(key)

# ---------------------------------------------------------------- world

func _build_world() -> void:
	hall = Node3D.new()
	hall.name = "Courtyard"
	hall.scale = Vector3.ONE * asylum_car_scale
	world_root.add_child(hall)
	court = Court.new()
	if _return_visit:
		demon_event = DemonEvent.new()
		demon_event.name = "UndeadDemonEvent"
		demon_event.depth = canal_depth
		demon_event.trigger_distance = floor_collapse_trigger_distance
		demon_event.demon_max_hp = undead_demon_max_hp
		demon_event.demon_scale = undead_demon_scale
		demon_event.demon_damage = undead_demon_damage
		demon_event.chip_min = demon_boss_chip_reward_min
		demon_event.chip_max = demon_boss_chip_reward_max
		demon_event.rumble_duration = floor_rumble_duration
		demon_event.prevent_escape = prevent_escape_during_rumble
		demon_event.fall_watch_duration = fall_watch_duration
		demon_event.fall_camera_pullback = fall_camera_pullback
		demon_event.boss_settings = {
			"tracking_turn_rate": demon_tracking_turn_rate,
			"show_attack_indicators": show_attack_destination_indicators,
			"auto_bind_best_available_animations": auto_bind_best_available_animations,
			"relic_drop_count": demon_boss_relic_drop_count,
			"dive_hp_threshold": demon_dive_hp_threshold,
			"sky_duration": demon_sky_duration,
			"dive_slam_damage": float(demon_dive_slam_damage),
			"dive_airborne_damage_scale": demon_dive_airborne_damage_scale,
			"dive_slam_radius": demon_dive_slam_radius,
			"dive_speed": demon_dive_speed,
			"dive_track_time": demon_dive_track_time,
			"phase2_hp_threshold": demon_phase2_hp_threshold,
			"pillar_stun_time": pillar_stun_time,
			"pillar_hit_damage_fraction": pillar_hit_damage_fraction,
			"shield_max_hp": grille_shield_hits,
			"shield_block_half_angle": grille_shield_block_half_angle,
			"shield_scale": grille_shield_scale,
		}
		for key in DemonEvent.Cinematics.TUNABLES:
			demon_event.cinematic_settings[key] = get(key)
		demon_event.prepare_courtyard(court)
	court.build(self, hall)
	for pot in court.pots:
		pot.set("hits_to_break", pot_hits_to_break)
		pot.set("shard_count", pot_shard_count)
		pot.set("shard_speed", pot_shard_speed)
		pot.set("shard_gravity", pot_shard_gravity)
		pot.set("shards_kept", pot_shards_kept)
		pot.set("shard_linger_time", pot_shard_linger_time)
		pot.set("dust_amount", pot_dust_amount)
		pot.set("break_volume", pot_break_volume)
	if demon_event != null:
		add_child(demon_event)
		demon_event.build_below(self, hall)
	for l in court.torches:
		_torch_base.append(l.light_energy)

func _hv(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, y, z) * asylum_car_scale

## Floor height under (x, z), car space.
func ground_at(x: float, z: float) -> float:
	var s := asylum_car_scale
	return court.ground(x / s, z / s) * s

## Nearest spot a walking enemy may stand on, car space.
func keep_enemy_in(p: Vector3, radius: float) -> Vector3:
	var s := asylum_car_scale
	var q: Vector3 = court.keep_in(p / s, radius / s) * s
	return Vector3(q.x, p.y, q.z)

## The EXIT is the iron double door at the north end: the trigger sits in the passage behind it, the blocker in the doorway.
func _build_exit() -> void:
	if _return_visit:
		_build_canal_exit()
		return
	var s := asylum_car_scale
	var ex := Node3D.new()
	ex.name = "ExitPortal"
	ex.position = _hv(0.0, Court.TER_Y, Court.Z_N + 0.42)
	add_child(ex)
	var title := _add_label3d(ex, "EXIT", Vector3(0.0, (Court.DOOR_RECT + 0.42) * s, 0.0), accent, 112, 0.0058 * s)
	title.outline_modulate = Color(0.12, 0.03, 0.0)
	title.outline_size = 14
	exit_sub_label = _add_label3d(ex, "", Vector3(0.0, 2.45 * s, 0.05), Color(1.6, 0.62, 0.24), 64, 0.0052 * s)
	exit_sub_label.outline_modulate = Color(0.08, 0.02, 0.0)
	exit_sub_label.outline_size = 10
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = _hv(0.0, Court.TER_Y + 1.9, Court.Z_N - 1.5)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(3.4, 3.6, 1.8) * s
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(Court.DOOR_HW * 2.0 + 0.2, 5.0, 0.5) * s
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = _hv(0.0, Court.TER_Y + 2.5, Court.Z_N + 0.2)
	add_child(exit_blocker)

func _update_counter() -> void:
	super._update_counter()
	if exit_sub_label != null:
		if _return_visit:
			exit_sub_label.text = "SEALED\nTHE DEMON LIVES" if exit_locked else "THE WAY\nIS OPEN"
			return
		if exit_locked:
			var n := _mobs_left()
			exit_sub_label.text = "SEALED\n%d UNDEAD REMAIN" % n if n != 1 else "SEALED\n1 UNDEAD REMAINS"
		else:
			exit_sub_label.text = "THE WAY\nIS OPEN"

## The leaves swing inward onto the lit passage.
func _unlock_exit() -> void:
	if not exit_locked:
		return
	super._unlock_exit()
	if _return_visit:
		_set_prompt("THE PORTCULLIS IS UP // CLIMB OUT")
		if demon_event != null:
			demon_event.open_gate()
		return
	_set_prompt("THE IRON DOOR IS OPEN // WALK THROUGH")
	if court == null:
		return
	var tw := create_tween().set_parallel(true)
	for leaf in court.door_leaves:
		var open_to := PI * 0.46 * (1.0 if leaf.name.ends_with("L") else -1.0)
		tw.tween_property(leaf, "rotation:y", open_to, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if court.exit_light != null:
		tw.tween_property(court.exit_light, "light_energy", 2.4, 2.0)
	if court.exit_glow != null:
		var m := court.exit_glow.material_override as StandardMaterial3D
		if m != null:
			tw.tween_property(m, "albedo_color", Color(0.38, 0.41, 0.46), 2.2)

## Return visit: the EXIT is the portcullis at the north end of the canal vault (it rises when the demon falls); the courtyard's
## iron door stays shut.
func _build_canal_exit() -> void:
	var s := asylum_car_scale
	var sealed := StaticBody3D.new()
	sealed.name = "SealedDoor"
	var scs := CollisionShape3D.new()
	var sshape := BoxShape3D.new()
	sshape.size = Vector3(Court.DOOR_HW * 2.0 + 0.2, 5.0, 0.5) * s
	scs.shape = sshape
	sealed.add_child(scs)
	sealed.position = _hv(0.0, Court.TER_Y + 2.5, Court.Z_N + 0.2)
	add_child(sealed)
	var gate := demon_event.gate_pos()
	var ex := Node3D.new()
	ex.name = "ExitPortal"
	ex.position = gate + Vector3(0.0, 0.0, 0.7 * s)
	add_child(ex)
	var title := _add_label3d(ex, "EXIT", Vector3(0.0, 6.45 * s, 0.0), accent, 112, 0.0058 * s)
	title.outline_modulate = Color(0.12, 0.03, 0.0)
	title.outline_size = 14
	exit_sub_label = _add_label3d(ex, "", Vector3(0.0, 2.45 * s, 0.0), Color(1.6, 0.62, 0.24), 64, 0.0052 * s)
	exit_sub_label.outline_modulate = Color(0.08, 0.02, 0.0)
	exit_sub_label.outline_size = 10
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = demon_event.exit_trigger_pos()
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(3.6, 3.6, 1.8) * s
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	exit_blocker.name = "ExitBlocker"
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(4.6, 5.4, 0.5) * s
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = gate + Vector3(0.0, 2.7 * s, 0.0)
	add_child(exit_blocker)

## Return visit: the EXIT waits for the Undead Demon (there are no other enemies).
func _try_unlock() -> void:
	if _return_visit:
		if demon_event != null and demon_event.boss_defeated:
			_unlock_exit()
		return
	super._try_unlock()

## Leaving the normal arena after clearing it marks it done for the rest of the run, so the Asylum comes back only as its
## return-visit boss car (asylum_return_car_1).
func _complete_car() -> void:
	if not _return_visit:
		var rm := get_node_or_null("/root/RunManager")
		if rm != null and rm.get("asylum_completed") != null:
			rm.set("asylum_completed", true)
	super._complete_car()

func _enemy_bounds() -> Rect2:
	var s := asylum_car_scale
	return Rect2(-Court.GAL_X * s, Court.Z_N * s, Court.GAL_X * 2.0 * s, (Court.Z_S - Court.Z_N) * s)

func _hidden_chest_pos() -> Vector3:
	return _hv(-7.6, 0.0, 15.6)

func _spawn_hidden_chest() -> void:
	var s := asylum_car_scale
	var hx := (Court.CX - 1.2) * s
	HiddenChest.spawn(self, _hidden_chest_pos(), PI * 0.5, Rect2(-hx, (Court.TER_Z0 + 1.0) * s, hx * 2.0, (18.0 - Court.TER_Z0 - 1.0) * s))

# ---------------------------------------------------------------- enemies

## Graphics Pass (visual only): return-visit atmosphere + Undead Demon look. See scripts/graphics_pass/asylum_return_graphics.gd.
func _attach_graphics_pass_return() -> void:
	var gp := Node.new()
	gp.name = "GraphicsPass"
	gp.set_script(load("res://scripts/graphics_pass/asylum_return_graphics.gd"))
	add_child(gp)

func _post_build() -> void:
	var s := asylum_car_scale
	if player != null:
		player.global_position = _hv(0.0, Court.LAND_Y + 0.05, 22.4)
	if _return_visit:
		_attach_graphics_pass_return()
		return # the hall is empty: nothing left alive up here
	var ground_c := Callable(self, "ground_at")
	var keep_c := Callable(self, "keep_enemy_in")
	var common := {
		"chip_reward_min": asylum_chip_reward_min,
		"chip_reward_max": asylum_chip_reward_max,
		"ground": ground_c,
		"keep_in": keep_c,
		"bounds": _enemy_bounds(),
	}
	for i in clampi(asylum_hollow_count, 0, HOLLOW_SPOTS.size()):
		var sp: Vector2 = HOLLOW_SPOTS[i] * s
		var props := common.duplicate()
		props.merge({
			"kind": Undead.Kind.HOLLOW,
			"hp": asylum_enemy_hp,
			"move_speed": asylum_move_speed,
			"telegraph_time": hollow_telegraph_time,
			"strike_range": 1.7 * s,
			"recover_time": 1.0,
			"aggro_range": 13.0 * s,
			"contact_damage": 10.0,
			"enemy_element": hollow_element,
		})
		_spawn_enemy(Undead, props, Vector3(sp.x, ground_at(sp.x, sp.y), sp.y), randf() * TAU, "enemy_asylum_hollow")
	for i in clampi(undead_knight_count, 0, KNIGHT_SPOTS.size()):
		var sp: Vector2 = KNIGHT_SPOTS[i] * s
		var props := common.duplicate()
		props.merge({
			"kind": Undead.Kind.KNIGHT,
			"hp": undead_knight_hp,
			"move_speed": undead_knight_speed,
			"telegraph_time": undead_knight_telegraph_time,
			"strike_range": 2.5 * s,
			"recover_time": 1.3,
			"aggro_range": 16.0 * s,
			"contact_damage": undead_knight_damage,
			"overcharge_drain": undead_knight_overcharge_drain,
			"enemy_element": knight_element,
		})
		_spawn_enemy(Undead, props, Vector3(sp.x, ground_at(sp.x, sp.y), sp.y), 0.0, "enemy_undead_knight")
	for i in clampi(crossbow_enemy_count, 0, CROSSBOW_SPOTS.size()):
		var sp: Vector4 = CROSSBOW_SPOTS[i]
		var pos := _hv(sp.x, sp.y, sp.z)
		var props := common.duplicate()
		props.merge({
			"kind": Undead.Kind.CROSSBOW,
			"hp": crossbow_enemy_hp,
			"move_speed": 1.4 * s,
			"fire_interval": crossbow_fire_interval,
			"bolt_speed": crossbow_bolt_speed,
			"bolt_damage": crossbow_bolt_damage,
			"aim_time": crossbow_aim_time,
			"lock_time": crossbow_lock_time,
			"aggro_range": 30.0 * s,
			"strafe_range": (1.2 if sp.y > 1.0 else 0.9) * s,
			"home": pos,
			"enemy_element": crossbow_element,
		})
		_spawn_enemy(Undead, props, pos, sp.w, "enemy_asylum_crossbow")
	AsylumGfx.apply(self) # Graphics Pass (visual only)

## Every landed hit drains OVER CHARGE; a knight's blow drains more on top.
func _after_player_hit(source: Node3D) -> void:
	var extra := 0.0
	if source != null and is_instance_valid(source):
		var d = source.get("overcharge_drain")
		if d != null:
			extra = float(d)
	PlayerOvercharge.drain(asylum_stamina_drain + extra)

# ---------------------------------------------------------------- clay pots

## The blade's swing also breaks the clay pots it reaches (same reach, arc and wall check as against enemies). The pots are
## not blade targets, so the hit marker for a pot-only swing is shown here.
func _resolve_slash_hits() -> void:
	var pot_hit := _slash_pots()
	super()
	if pot_hit and hit_label != null and hit_label.modulate.a < 0.99:
		BladeSfx.play_hit_marker(self)
		if hit_tween != null and hit_tween.is_valid():
			hit_tween.kill()
		Elements.sync_hit_marker(hit_label)
		hit_label.modulate.a = 1.0
		hit_tween = create_tween()
		hit_tween.tween_property(hit_label, "modulate:a", 0.0, 0.3).set_delay(0.1)

func _slash_pots() -> bool:
	if not pots_breakable or court == null or player == null or not is_inside_tree():
		return false
	var facing: Vector3 = player.call("get_facing_direction")
	var origin := player.global_position + Vector3(0.0, 1.0, 0.0)
	var cos_limit := cos(deg_to_rad(SLASH_HALF_ANGLE_DEG))
	var any := false
	for pot in court.pots:
		if not is_instance_valid(pot) or not bool(pot.get("alive")):
			continue
		var to: Vector3 = (pot.call("get_hit_center") as Vector3) - origin
		if absf(to.y) > 1.8:
			continue
		var flat := Vector3(to.x, 0.0, to.z)
		var dist := flat.length()
		if dist - float(pot.get("radius")) * asylum_car_scale > blade_reach + pot_reach_bonus:
			continue
		if dist > 0.9 and flat.normalized().dot(facing) < cos_limit:
			continue
		if BladeWall.blocked(self, player, origin, pot): # a wall (or another pot) in the way
			continue
		pot.call("hit", flat.normalized() if dist > 0.01 else facing)
		any = true
	return any

# ---------------------------------------------------------------- per frame

func _process_car(_delta: float) -> void:
	if demon_event != null:
		demon_event.process_event(_delta)
	if court == null:
		return
	for i in court.torches.size():
		var l := court.torches[i]
		if is_instance_valid(l):
			l.light_energy = _torch_base[i] * (0.86 + 0.1 * sin(pulse_time * 8.3 + i * 1.7) + 0.06 * sin(pulse_time * 21.0 + i * 2.9))
