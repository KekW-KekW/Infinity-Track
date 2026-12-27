extends Node3D
## Frost Boss Car (frost_car_1), element FROZEN: the throne hall of the LORD OF SNOW (frost_throne_room.gd builds it: vaulted
## ribbed ceiling, arched frosted windows with the snowy village rolling past, icicles, banners, ice pillars, the cyan / magenta
## summoning circle, cryo tubes, and his crystalline ice throne on a raised dais). Active train_car_wobble (node in the scene).
## Flow (replaces the old 3-wave survival):
##   1. He sleeps on the throne like a statue (frost breath, ice glints): cannot be hurt, no health bar.
##   2. Walking into the hall wakes his guard: small_minion_count frost thralls and big_minion_count Wardens (frost_throne_minion.gd,
##      the Mixamo zombies sealed in ice) claw up out of the circle. Laser Light Blade, Over Charge, the element 1.5x rule and the
##      1-3 Data Chip drops all work on them as on every other car enemy.
##   3. When the last one falls he wakes (frost_boss.gd): the ice bursts off, the car shakes, he rises, walks down the dais and roars;
##      then the wide LORD OF SNOW bar appears top centre. Dec 15 moveset (frost_boss.gd): cleave, 360 sweep, slam + shockwave,
##      spike burst, permafrost pillars, frost nova, ice-skate lunge; no floor markers; each hit Chills and Slows.
##   4. At 0 HP: the bar goes, CONDUCTOR SLAIN (RunManager, for any *_boss.gd), frost_boss_chip_reward_min..max Data Chips,
##   Dec 20 cinematics (frost_car_cinematics.gd, groups "Cinematics" + "Blizzard Phase"): letterboxed entrance cutscene as he
##      wakes, and at half health he slams the halberd, the windows shatter and a blizzard blows through: ceiling icicles
##      drop (glint + creak first) and leave slowing frost patches. His moves, damage and rewards are unchanged.
##      frost_boss_relic_drop_count Lord of Snow totems (relics_live.gd), a Rare or
##      better Rime Dagger (luck scaled, see _drop_dagger) and EXIT unlocks.

const CheatState := preload("res://scripts/cheats.gd")
const BladeSfx := preload("res://scripts/blade_sfx.gd")
const BladeWall := preload("res://scripts/blade_wall.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const HealthHUDScript := preload("res://scripts/health_hud.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const PlayerOvercharge := preload("res://scripts/player_overcharge.gd")
const BossScript := preload("res://scripts/frost_boss.gd")
const MinionScript := preload("res://scripts/frost_throne_minion.gd")
const RoomScript := preload("res://scripts/frost_throne_room.gd")
const TownScript := preload("res://scripts/frost_town_passby.gd")
const Kit := preload("res://scripts/lost_city_meshes.gd")
const Mats := preload("res://scripts/broken_car_materials.gd")
const ItemRarity := preload("res://scripts/item_rarity.gd")
const ItemPickup := preload("res://scripts/item_pickup.gd")
const FrozenLook := preload("res://scripts/frozen_look.gd")
const FrostCinematics := preload("res://scripts/frost_car_cinematics.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"
const DAGGER_ICON := "res://assets/items/rime_dagger.png"

const CORRIDOR_HALF_WIDTH := 8.0
const Z_MIN := -27.7
const Z_MAX := 17.6
## Middle of the exit bulkhead wall (its doors slide into it).
const EXIT_Z := -23.8
const SLASH_HALF_ANGLE_DEG := 70.0
const CYAN := Color(0.22, 1.95, 2.35)
const MAGENTA := Color(2.35, 0.32, 1.85)

enum Phase { SLEEPING, GUARD, WAKING, BOSS, CLEARED }
## Moveset exports pushed into frost_boss.gd under the same name.
const BOSS_MOVESET_VARS: PackedStringArray = ["frost_attack_speed_multiplier", "frost_tracking_turn_rate",
	"show_attack_destination_indicators", "spear_length", "auto_bind_best_available_animations", "cleave_windup", "sweep_windup", "slam_windup",
	"spike_windup", "pillar_windup", "nova_windup", "lunge_windup", "hit_stop_time", "heavy_knockback", "shockwave_radius",
	"shockwave_speed", "ice_spike_count", "ice_spike_volleys", "ice_spike_spread_deg", "ice_spike_speed", "pillar_lines",
	"pillar_count", "pillar_spacing", "pillar_fan_deg", "pillar_stagger", "pillar_radius", "pillar_height", "pillar_linger",
	"nova_radius", "skate_distance", "skate_time", "cleave_damage", "sweep_damage", "slam_damage", "shockwave_damage",
	"spike_damage", "pillar_damage", "nova_damage", "lunge_damage"]
## zombie_enemy.gd kinds.
const KIND_SHAMBLER := 0
const KIND_RUNNER := 1
const KIND_BRUTE := 2

@export_group("Helper Text")
## Objective / hint lines at the bottom of the screen. Off = hidden; only prompts marked necessary (_set_key_prompt)
## still show. The ATTACK HINTS cheat also turns them back on.
@export var show_helper_prompts: bool = false
@export_group("Lord of Snow")
## Frost thralls guarding the sleeping Lord of Snow.
@export_range(0, 12) var small_minion_count: int = 4
## Wardens: bigger, tougher, harder-hitting thralls.
@export_range(0, 4) var big_minion_count: int = 1
## 5% ice finale (frost_boss.gd): pushed into the boss under the same names.
const FINALE_VARS: PackedStringArray = ["finale_enabled", "finale_hp_fraction", "finale_clip", "finale_clip_speed", "finale_hold_fraction",
	"finale_look_up_pitch", "finale_roar_time", "finale_glow_time", "finale_glow_energy", "finale_impale_time", "finale_radius",
	"finale_damage", "finale_spike_count", "finale_spike_height", "finale_spike_linger", "finale_color"]
@export_group("Ice Finale")
## His health stops at this share of max (0.05 = 5%); he turns invulnerable and plays the finale, then dies.
@export var finale_enabled: bool = true
@export_range(0.01, 0.5, 0.01) var finale_hp_fraction: float = 0.05
## Boss clip that raises his arms (held while he roars).
@export var finale_clip: String = "nova"
@export_range(0.2, 2.0, 0.05) var finale_clip_speed: float = 0.7
## Share of that clip at which the raised-arms pose is held.
@export_range(0.05, 1.0, 0.05) var finale_hold_fraction: float = 0.5
## Body tilt while looking up, radians (negative = back).
@export_range(-1.0, 0.0, 0.01) var finale_look_up_pitch: float = -0.38
@export var finale_roar_time: float = 5.0
@export var finale_glow_time: float = 3.5
@export var finale_glow_energy: float = 14.0
@export var finale_impale_time: float = 0.45
## Burst radius in metres (4.572 = 15 ft).
@export var finale_radius: float = 4.572
## Flat HP taken by a player inside the radius.
@export var finale_damage: float = 40.0
@export var finale_spike_count: int = 26
@export var finale_spike_height: float = 3.6
@export var finale_spike_linger: float = 2.2
@export var finale_color: Color = Color(0.35, 0.75, 1.0)
@export_group("")
## Lord of Snow max health (Dec 15: was lord_of_snow_max_hp).
@export var frost_throne_max_hp: float = 60.0
## Height of the Lord of Snow in metres (the throne is sized to him).
@export var lord_of_snow_scale: float = 4.2
## Reach of his halberd cleave / sweep areas in metres.
@export var melee_aoe_radius: float = 5.5
## Ground slam: the blast under his landing is 0.42 x this (metres).
@export var slam_aoe_radius: float = 7.5
## Seconds the Chilled + Slow from each of his hits lasts (refreshed by each hit).
@export var chill_slow_duration: float = 3.0
## Player movement speed multiplier while Chilled + Slowed by him (0.5 = half speed).
@export_range(0.1, 1.0, 0.05) var chilled_slow_multiplier: float = 0.5
@export_enum("Fire", "Water", "Earth", "Frozen") var frost_boss_element: String = "Frozen"
## Fraction of the player's max health removed by a full-strength hit (before the element multiplier).
@export_range(0.01, 1.0, 0.01) var boss_attack_damage_fraction: float = 0.2
## Over Charge (stamina) costs are multiplied by this while chilled.
@export var frost_stamina_cost_multiplier: float = 1.5
## Chill stacks added to Space Nomad by each hit (stacks reach Elements.freeze_threshold = freeze).
@export_range(0, 10) var frost_chill_stacks_per_hit: int = 1
## Light-blue screen flash when the player is chilled.
@export var frost_flash_color: Color = Color(0.6, 0.9, 1.0, 0.6)
@export var boss_move_speed: float = 2.8
## His double-bladed ice spear, tip to tip, in metres (at lord_of_snow_scale 4.2; scales with him).
@export var spear_length: float = 5.6
@export_group("Lord of Snow Moveset")
## Scales every wind-up, glide and recovery (1.3 = 30% faster, 0.8 = slower).
@export_range(0.3, 3.0, 0.05) var frost_attack_speed_multiplier: float = 1.0
## Degrees per second he turns to face Space Nomad while tracking.
@export var frost_tracking_turn_rate: float = 420.0
## He stops tracking this many seconds before each blow lands (0.1 = right before the swing).
@export_range(0.0, 1.0, 0.01) var frost_track_lock_lead: float = 0.1
## Off: no floor rings, wedges or lines before an attack (only his stance, frost build-up and sound give it away).
@export var show_attack_destination_indicators: bool = false
## On: each move uses the best clip found in his library (Mixamo Power Slash, 360 sweep, casting, ...); off: plain fallbacks.
@export var auto_bind_best_available_animations: bool = true
@export var cleave_windup: float = 0.75
@export var sweep_windup: float = 0.8
@export var slam_windup: float = 0.95
@export var spike_windup: float = 0.7
@export var pillar_windup: float = 0.8
@export var nova_windup: float = 0.6
@export var lunge_windup: float = 0.45
## Seconds he stands between blows (random in this range) and after a blow.
@export var boss_pace_time_min: float = 0.3
@export var boss_pace_time_max: float = 0.7
@export var boss_recover_time: float = 0.5
## Freeze-frame on every impact for weight (seconds).
@export_range(0.0, 0.3, 0.01) var hit_stop_time: float = 0.09
## Knockback speed of his heavy hits (cleave, slam, lunge).
@export var heavy_knockback: float = 11.0
## Ground Slam: how far the shockwave ring travels (metres) and how fast.
@export var shockwave_radius: float = 10.0
@export var shockwave_speed: float = 13.0
## Glacial Spike Burst: shards per volley, volleys, fan width (degrees), shard speed.
@export_range(1, 24) var ice_spike_count: int = 7
@export_range(1, 5) var ice_spike_volleys: int = 2
@export var ice_spike_spread_deg: float = 54.0
@export var ice_spike_speed: float = 22.0
## Permafrost Pillars: lines, pillars per line, gap, fan (degrees), delay between pillars, size, seconds they stand.
@export_range(1, 7) var pillar_lines: int = 3
@export_range(1, 16) var pillar_count: int = 7
@export var pillar_spacing: float = 1.7
@export var pillar_fan_deg: float = 24.0
@export var pillar_stagger: float = 0.06
@export var pillar_radius: float = 1.1
@export var pillar_height: float = 3.2
@export var pillar_linger: float = 1.2
## Frost Nova Pulse radius (metres).
@export var nova_radius: float = 4.8
## Ice-Skate Lunge: longest glide (metres) and its duration.
@export var skate_distance: float = 10.0
@export var skate_time: float = 0.5
## Damage of each move as a fraction of a full-strength hit (boss_attack_damage_fraction).
@export var cleave_damage: float = 1.15
@export var sweep_damage: float = 0.9
@export var slam_damage: float = 1.3
@export var shockwave_damage: float = 0.75
@export var spike_damage: float = 0.45
@export var pillar_damage: float = 0.8
@export var nova_damage: float = 0.85
@export var lunge_damage: float = 1.0
@export_group("Guard")
@export var small_minion_hp: float = 3.0
@export var big_minion_hp: float = 10.0
@export var minion_move_speed: float = 1.9
## Contact damage multiplier of the Wardens against a normal brute.
@export var big_minion_damage_multiplier: float = 1.3
@export_range(0, 10) var minion_chill_stacks_per_hit: int = 1
@export_group("Rewards")
## Data Chips burst out of him on defeat (random in this range).
@export var frost_boss_chip_reward_min: int = 25
@export var frost_boss_chip_reward_max: int = 40
## Totems (relics) from the Lord of Snow set dropped on defeat (relics_live.gd reads the boss's relic_drop_count).
@export_range(0, 3) var frost_boss_relic_drop_count: int = 1
## Rime Dagger drop chances, checked Legendary first, then Epic, then Rare. Each cleared Boss Car adds +5% to all three.
@export_range(0.0, 1.0, 0.01) var dagger_rare_chance: float = 0.30
@export_range(0.0, 1.0, 0.01) var dagger_epic_chance: float = 0.10
@export_range(0.0, 1.0, 0.01) var dagger_legendary_chance: float = 0.05
## When no tier rolls: true = a Rare dagger anyway, false = the normal boss item reward instead.
@export var guarantee_dagger_drop: bool = true
@export_group("Laser Light Blade")
@export var blade_attack_cooldown: float = 0.65 # Dec 16: tier 1 speed (was 0.45)
@export var blade_damage: float = 1.0
@export var blade_reach: float = 2.4
@export var blade_hit_delay: float = 0.14
@export_range(0.0, 2.0, 0.01) var slash_sound_volume: float = 0.8
@export_range(0.0, 2.0, 0.01) var hit_marker_volume: float = 0.9
@export_range(0.0, 0.5, 0.01) var slash_pitch_variation: float = 0.12
@export var blade_anim_speed: float = 1.0
@export var blade_anim_names: PackedStringArray = PackedStringArray(["sword_regular_a", "sword_regular_b"])
@export_group("Town Pass-By")
## Chance (0..1) that a snowy rundown village rolls past outside the windows at each check (about every 7 s). 0 = never.
@export_range(0.0, 1.0, 0.05) var town_passby_chance: float = 0.5
## How fast the village scrolls past the car in m/s.
@export var town_passby_speed: float = 14.0
## Gap in metres between the car wall and the nearest edge of the village.
@export var town_distance_from_track: float = 8.0
## Uniform size multiplier of the whole village.
@export var town_scale: float = 1.0
## 0..1: how thickly snow lies on roofs, roads, fences, trees and drifts.
@export_range(0.0, 1.0, 0.05) var town_snow_accumulation: float = 0.7
## Broken-car style outside scenery (poles, wires, drifts, pine forest, mountains) rushing past the windows.
@export var outside_scenery: bool = true
## How fast that scenery rushes past (m/s). Broken car uses 34.
@export var outside_scroll_speed: float = 34.0
## Amount of trees/drifts in the outside scenery.
@export_range(0.0, 2.0, 0.1) var outside_scenery_density: float = 1.0
@export_group("Cinematics")
## Entrance cutscene when the last guard falls: push in on the frozen throne, he rises, walks down the dais, roars; name card.
## Skip with Space / Enter / Escape. Off = he wakes in normal play as before.
@export var intro_cinematic_enabled: bool = true
## Seconds the camera pushes in on the sealed throne before the ice cracks.
@export var intro_wake_delay: float = 2.2
## Safety cap in seconds (the cutscene normally ends when his roar does).
@export var intro_max_duration: float = 16.0
@export var intro_title: String = "THE LORD OF SNOW"
@export var intro_subtitle: String = "SOVEREIGN OF THE FROZEN THRONE"
@export_range(40.0, 160.0, 1.0) var cutscene_letterbox_height: float = 86.0
## Rimed braziers by the dais and gate and icicle clusters under the vault ribs.
@export var hall_dressing_enabled: bool = true
@export var brazier_light_energy: float = 1.6
@export_group("Blizzard Phase")
## Phase 2: at phase2_health_fraction of his health he slams the halberd, the windows shatter and the blizzard blows in.
@export var phase2_enabled: bool = true
@export_range(0.05, 0.95, 0.05) var phase2_health_fraction: float = 0.5
@export var phase2_cutscene_duration: float = 5.4
@export var phase2_banner: String = "THE BLIZZARD BREAKS IN"
@export var blizzard_fog_density: float = 0.03
@export_range(50, 2000) var blizzard_snow_amount: int = 700
@export var blizzard_wind_speed: float = 13.0
@export var blizzard_wind_volume_db: float = -13.0
## Ceiling icicles: every icicle_interval seconds icicle_volley of them form (one near Space Nomad), glint and creak for
## icicle_warn_time, then drop. A hit costs icicle_damage_fraction of max HP and Chills; rolling dodges it.
@export var icicle_hazards_enabled: bool = true
@export var icicle_interval: float = 2.8
@export_range(1, 6) var icicle_volley: int = 2
@export var icicle_warn_time: float = 1.15
@export var icicle_fall_time: float = 0.42
@export var icicle_radius: float = 1.35
@export_range(0.0, 0.5, 0.01) var icicle_damage_fraction: float = 0.08
@export_range(0, 10) var icicle_chill_stacks: int = 1
## Frost patches left where an icicle lands (and three that creep in from the windward wall): standing in one slows.
@export var frost_patches_enabled: bool = true
@export var frost_patch_radius: float = 2.1
@export var frost_patch_lifetime: float = 10.0
@export_range(1, 20) var frost_patch_max: int = 6
@export_range(0.1, 1.0, 0.05) var frost_patch_slow_multiplier: float = 0.6
@export_group("Graphics Pass")
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
@export var enemy_pbr_enabled: bool = true
@export var enemy_rim_strength: float = 0.4
@export var enemy_sss_strength: float = 0.3
@export var enemy_emissive_scale: float = 1.2
@export var enemy_particle_amount: float = 0.4
@export var volumetric_fog_scale: float = 1.0
@export var god_ray_strength: float = 0.6
@export var color_grade_strength: float = 0.7
@export var ambient_particle_amount: float = 1.0
@export var particle_quality: int = 2
@export var foliage_density: float = 1.0
@export var emissive_fake_light_strength: float = 0.5
@export var bloom_cap_on_telegraphs: float = 0.4
@export var gp_volumetric_fog_density: float = 0.012
@export var gp_ice_scatter_count: int = 220
@export_group("Flow")
@export var hub_scene_path: String = "res://scenes/hub.tscn"
## Car entered from the unlocked EXIT (RunManager overrides this). Empty returns to the hub station.
@export var next_level_scene: String = ""
@export var exit_transition_delay: float = 0.65
@export var player_start: Vector3 = Vector3(0.0, 0.05, 14.0)

var player: CharacterBody3D
var project_font: Font
var arc_shader: Shader
var room: Node3D
var boss: Node3D
var phase: int = Phase.SLEEPING
var minions: Array[Node3D] = []
var minions_alive: int = 0
var exit_locked: bool = true
var is_exiting: bool = false
var next_slash_time_msec: int = 0
var combo_index: int = 0
var exit_trigger: Area3D
var exit_blocker: StaticBody3D
var exit_sub_label: Label3D
var exit_doors: Array[Node3D] = []
var hud: CanvasLayer
var prompt_label: Label
var banner_label: Label
var hit_label: Label
var entry_flash: ColorRect
var chill_flash: ColorRect
var boss_bar_fill: ColorRect
var boss_bar_trail: ColorRect
var boss_bar_box: Control
var complete_label: Label
var hit_tween: Tween
var banner_tween: Tween
var _wake_timer: float = -1.0
var _shake: float = 0.0
var _time: float = 0.0
var _pack: Array[Node3D] = []
var cinematics: Node3D

func _ready() -> void:
	BladeSfx.configure(slash_sound_volume, hit_marker_volume, slash_pitch_variation)
	player = get_node_or_null("Player") as CharacterBody3D
	if ResourceLoader.exists(FONT_PATH):
		project_font = load(FONT_PATH) as Font
	arc_shader = _make_arc_shader()
	_build_room()
	_build_town_passby()
	_build_exit()
	_build_hud()
	var health_hud: CanvasLayer = HealthHUDScript.new()
	health_hud.name = "HealthHUD"
	add_child(health_hud)
	if player != null:
		player.global_position = player_start
		player.set("jump_enabled", true)
		if player.has_method("set_controls_enabled"):
			player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	Elements.car_elements["frost_car_1"] = frost_boss_element
	_spawn_boss()
	_spawn_guard()
	_setup_cinematics()
	_graphics_pass()
	_warm_up_slash_arc()
	_set_prompt("LEFT CLICK TO SLASH // " + CheatState.display_name("THE LORD OF SNOW") + " SLEEPS")
	entry_flash.color = Color(0.02, 0.05, 0.08, 1.0)
	create_tween().tween_property(entry_flash, "color:a", 0.0, 0.8)

# ---------------------------------------------------------------- world

func _build_room() -> void:
	room = RoomScript.new()
	room.name = "ThroneHall"
	room.set("half_width", CORRIDOR_HALF_WIDTH)
	room.set("z_min", Z_MIN)
	room.set("z_max", Z_MAX)
	room.set("exit_z", EXIT_Z)
	room.set("throne_scale", lord_of_snow_scale)
	add_child(room)
	room.call("build")

## Occasional snowy rundown village scrolling past outside the windows (frost_town_passby.gd does the work).
func _build_town_passby() -> void:
	if town_passby_chance <= 0.0:
		return
	var town := Node3D.new()
	town.set_script(TownScript)
	town.set("passby_chance", town_passby_chance)
	town.set("passby_speed", town_passby_speed)
	town.set("distance_from_track", town_distance_from_track)
	town.set("town_scale", town_scale)
	town.set("snow_accumulation", town_snow_accumulation)
	town.set("scenery_enabled", outside_scenery)
	town.set("scenery_speed", outside_scroll_speed)
	town.set("scenery_density", outside_scenery_density)
	town.set("track_half_width", CORRIDOR_HALF_WIDTH + 0.5)
	town.set("z_min", Z_MIN)
	town.set("z_max", Z_MAX)
	room.add_child(town)
	_tame_outdoor_snow(town)

## The pass-by's outside snow drifts sideways toward the track; in this wide hall that blew square flakes through the
## walls. Here it drifts away from the car instead, with round flakes.
func _tame_outdoor_snow(town: Node) -> void:
	for p: CPUParticles3D in town.find_children("*", "CPUParticles3D", true, false):
		if p.get_parent() == null or p.get_parent().name != "TrackSideSnow":
			continue
		var side := signf(p.position.x)
		p.gravity = Vector3(side * absf(p.gravity.x), p.gravity.y, p.gravity.z)
		var qm := p.mesh as QuadMesh
		var sm := qm.material as StandardMaterial3D if qm != null else null
		if sm != null:
			sm = sm.duplicate()
			sm.albedo_texture = FrozenLook.puff_texture()
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			qm = qm.duplicate()
			qm.material = sm
			p.mesh = qm

## Bounds the boss and his guard keep to, and round things they walk around (pillars, dais, cryo tubes, the gate wings).
func _field(margin: float) -> Rect2:
	return Rect2(-CORRIDOR_HALF_WIDTH + margin, EXIT_Z + 0.6 + margin, (CORRIDOR_HALF_WIDTH - margin) * 2.0, Z_MAX - margin - (EXIT_Z + 0.6 + margin))

func _obstacles() -> Array:
	var out: Array = (room.get("obstacles") as Array).duplicate()
	for s: float in [-1.0, 1.0]:
		var x := 3.6
		while x < CORRIDOR_HALF_WIDTH:
			out.append([Vector2(s * x, RoomScript.GATE_Z), 0.45])
			x += 0.8
	return out

# ---------------------------------------------------------------- exit

func _build_exit() -> void:
	var ex := Node3D.new()
	ex.name = "ExitBulkhead"
	ex.position = Vector3(0.0, 0.0, EXIT_Z)
	add_child(ex)
	var mats := {
		"door": Mats.frosted("paint", {"scale": 0.7, "rust_amount": 0.06, "pen_amount": 0.45, "snow": 0.3, "frost": 0.35, "metal": 0.6}),
		"neon": Mats.glow(Color(1.0, 0.22, 0.85), 2.2),
		"ice": Mats.ice({"glow": 0.2}),
	}
	for sx: float in [-1.0, 1.0]: # two bulkhead door halves that slide into the wall when unlocked
		var m := Kit.new(11 + int(sx))
		m.use("door", Color(0.5, 0.6, 0.72))
		m.box(Vector3.ZERO, Vector3(1.9, 3.9, 0.3), 0.03)
		m.use("door", Color(0.38, 0.46, 0.56))
		for y: float in [-1.2, 0.0, 1.2]:
			m.box(Vector3(0.0, y, 0.17), Vector3(1.6, 0.12, 0.06), 0.015)
		m.box(Vector3(sx * 0.8, 0.0, 0.17), Vector3(0.1, 3.6, 0.06), 0.015)
		m.use("neon")
		m.box(Vector3(-sx * 0.88, 0.0, 0.16), Vector3(0.06, 3.5, 0.04))
		m.use("ice")
		m.box(Vector3(0.0, -1.9, 0.12), Vector3(1.85, 0.12, 0.12), 0.03)
		var half := MeshInstance3D.new()
		half.mesh = m.commit("main", mats)
		half.position = Vector3(sx * 0.95, 1.95, 0.0)
		ex.add_child(half)
		exit_doors.append(half)
	var title := Label3D.new()
	title.position = Vector3(0.0, 4.95, 0.52)
	title.pixel_size = 0.0062
	title.modulate = Color(1.9, 0.6, 1.7)
	title.outline_modulate = Color(0.35, 0.15, 0.6)
	title.text = "EXIT"
	title.font_size = 124
	title.outline_size = 14
	if project_font != null:
		title.font = project_font
	ex.add_child(title)
	exit_sub_label = Label3D.new()
	exit_sub_label.position = Vector3(0.0, 4.35, 0.55)
	exit_sub_label.pixel_size = 0.0042
	exit_sub_label.modulate = Color(0.32, 1.85, 2.25)
	exit_sub_label.text = "LOCKED // THE KING SLEEPS"
	exit_sub_label.font_size = 44
	if project_font != null:
		exit_sub_label.font = project_font
	ex.add_child(exit_sub_label)
	exit_trigger = Area3D.new()
	exit_trigger.position = Vector3(0.0, 1.9, EXIT_Z - 1.1)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(3.6, 3.8, 2.0)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(3.8, 3.9, 0.6)
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, 1.95, EXIT_Z)
	add_child(exit_blocker)

func _unlock_exit() -> void:
	exit_locked = false
	if exit_blocker != null:
		exit_blocker.queue_free()
		exit_blocker = null
	for i in exit_doors.size():
		var d := exit_doors[i]
		var dir := -1.0 if d.position.x < 0.0 else 1.0
		create_tween().tween_property(d, "position:x", d.position.x + dir * 1.8, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if exit_sub_label != null:
		exit_sub_label.text = "NEXT CAR" if _resolve_next_level_path() != "" else "RETURN TO STATION"
	_set_prompt("WALK INTO THE EXIT")
	_show_banner("EXIT UNLOCKED")

# ---------------------------------------------------------------- the guard

func _spawn_guard() -> void:
	var c: Vector2 = room.get("rune_center")
	var r: float = room.get("rune_radius")
	var names := ["enemy_frost_thrall", "enemy_frost_stalker", "enemy_frost_warden"]
	var total := small_minion_count + big_minion_count
	for i in total:
		var big := i >= small_minion_count
		var pos: Vector3
		if not big:
			var a := TAU * float(i) / float(maxi(small_minion_count, 1)) + PI * 0.25
			pos = Vector3(c.x + cos(a) * r * 0.66, 0.0, c.y + sin(a) * r * 0.66)
		else:
			var j := i - small_minion_count
			var a := TAU * float(j) / float(maxi(big_minion_count, 1))
			var rr := 0.0 if big_minion_count == 1 else r * 0.3
			pos = Vector3(c.x + cos(a) * rr, 0.0, c.y + sin(a) * rr)
		var kind := KIND_BRUTE if big else (KIND_RUNNER if i % 2 == 1 else KIND_SHAMBLER)
		var e: Node3D = MinionScript.new()
		e.name = "%s_%d" % [names[kind], i]
		e.set("kind", kind)
		e.set("big", big)
		e.set("player", player)
		e.set("enemy_element", frost_boss_element)
		e.set("hp", big_minion_hp if big else small_minion_hp)
		e.set("move_speed", minion_move_speed * randf_range(0.92, 1.1))
		e.set("bounds", _field(0.7))
		e.set("obstacles", _obstacles())
		e.set("pack", _pack)
		e.set("group_id", i)
		e.set("wake_range", 200.0)
		e.set("emerge_delay", 1.0e6) # waits under the ice until the player walks into the hall
		e.position = pos
		e.rotation.y = 0.0 # all face the gate
		add_child(e)
		if big:
			e.set("contact_damage", float(e.get("contact_damage")) * big_minion_damage_multiplier)
		e.connect("defeated", _on_minion_defeated)
		e.connect("hit_player", _on_minion_hit_player)
		_pack.append(e)
		minions.append(e)
	minions_alive = total

func _raise_guard() -> void:
	phase = Phase.GUARD
	if minions_alive <= 0:
		_wake_timer = 0.8
		return
	var order := minions.duplicate()
	for k in order.size():
		var e := order[k] as Node3D
		if is_instance_valid(e):
			e.set("emerge_delay", 0.15 + 0.35 * float(k) + (0.5 if bool(e.get("big")) else 0.0))
	_add_shake(0.35)
	_show_banner("HIS GUARD RISES")
	exit_sub_label.text = "LOCKED // DEFEAT HIS GUARD" if _helpers_on() else "LOCKED"
	_update_guard_prompt()

func _update_guard_prompt() -> void:
	_set_prompt("DEFEAT HIS GUARD // %d LEFT" % minions_alive)

func _on_minion_defeated(_e: Node3D) -> void:
	minions_alive = maxi(minions_alive - 1, 0)
	if phase != Phase.GUARD:
		return
	_update_guard_prompt()
	if minions_alive == 0:
		_wake_timer = 1.4
		_set_prompt("THE THRONE STIRS...")

## Same rules as the other cars' enemies (car_base.gd), plus the Cryo car's Chill on hit.
func _on_minion_hit_player(source: Node3D) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	var dmg := float(source.get("contact_damage"))
	if not PlayerHealth.damage(dmg):
		return
	_show_banner("HIT // -%d HP" % int(dmg))
	var away := player.global_position - source.global_position
	away.y = 0.0
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * 5.0
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)
	if minion_chill_stacks_per_hit > 0:
		Elements.chill_player(player, minion_chill_stacks_per_hit)

# ---------------------------------------------------------------- the Lord of Snow

func _spawn_boss() -> void:
	boss = BossScript.new()
	boss.name = "enemy_lord_of_snow"
	boss.set("player", player)
	boss.set("enemy_element", frost_boss_element)
	boss.set("max_hp", frost_throne_max_hp)
	boss.set("model_scale", lord_of_snow_scale)
	boss.set("melee_aoe_radius", melee_aoe_radius)
	boss.set("slam_aoe_radius", slam_aoe_radius)
	boss.set("move_speed", boss_move_speed)
	boss.set("track_lock_lead", frost_track_lock_lead)
	boss.set("pace_time_min", boss_pace_time_min)
	boss.set("pace_time_max", boss_pace_time_max)
	boss.set("recover_time", boss_recover_time)
	boss.set("relic_drop_count", frost_boss_relic_drop_count)
	for v: String in BOSS_MOVESET_VARS:
		boss.set(v, get(v))
	for v: String in FINALE_VARS:
		boss.set(v, get(v))
	boss.set("bounds", _field(1.6))
	boss.set("obstacles", _obstacles())
	boss.set("descend_to", room.get("descend_to"))
	boss.set("halberd_rest", room.get("halberd_rest"))
	boss.transform = room.get("throne_xf")
	# Connected before RunManager sees him (add_child), so the dagger rolls with the luck of the bosses cleared before this one.
	boss.connect("defeated", _on_boss_defeated)
	add_child(boss)
	# The Rime Dagger replaces the generic boss item for him.
	var rm := get_node_or_null("/root/RunManager")
	if rm != null and boss.is_connected("defeated", Callable(rm, "_drop_boss_reward")):
		boss.disconnect("defeated", Callable(rm, "_drop_boss_reward"))
	boss.connect("hit_player", _on_boss_hit_player)
	boss.connect("finale_burst", _on_boss_finale_burst)
	boss.connect("hp_changed", _on_boss_hp_changed)
	boss.connect("attack_started", _on_boss_attack_started)
	boss.connect("shake", _add_shake)
	boss.connect("awakened", _on_boss_awakened)

func _wake_boss() -> void:
	phase = Phase.WAKING
	if exit_locked:
		exit_sub_label.text = "LOCKED // THE KING WAKES"
	_show_banner(CheatState.display_name("THE LORD OF SNOW") + " AWAKENS")
	_set_prompt("GET CLEAR OF THE THRONE")
	BossMusic.play()
	var lead := float(cinematics.call("start_intro")) if cinematics != null else 0.0
	if lead > 0.0:
		# The cutscene camera pushes in on the sealed throne first, then the ice cracks.
		get_tree().create_timer(lead).timeout.connect(func() -> void:
			if boss != null and is_instance_valid(boss):
				boss.call("wake"))
	else:
		boss.call("wake")
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: room.call("set_awake", v), 0.0, 1.0, 4.0).set_trans(Tween.TRANS_SINE)

## Entrance + blizzard phase live in frost_car_cinematics.gd; its tunables are this car's exports of the same name.
func _setup_cinematics() -> void:
	boss.set("phase2_threshold", phase2_health_fraction)
	cinematics = FrostCinematics.new()
	cinematics.name = "FrostCinematics"
	for v: String in FrostCinematics.TUNABLES:
		cinematics.set(v, get(v))
	add_child(cinematics)
	cinematics.call("setup", self)

func _on_boss_awakened() -> void:
	phase = Phase.BOSS
	boss_bar_box.visible = true
	create_tween().tween_property(boss_bar_box, "modulate:a", 1.0, 0.8)
	_set_prompt("LEFT CLICK TO SLASH // DEFEAT " + CheatState.display_name("THE LORD OF SNOW"))
	if exit_locked:
		exit_sub_label.text = "LOCKED // BOSS"

func _on_boss_hp_changed(hp: float, max_hp: float) -> void:
	var f := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	if boss_bar_fill != null:
		boss_bar_fill.anchor_right = f
	if boss_bar_trail != null:
		var tw := create_tween()
		tw.tween_interval(0.25)
		tw.tween_property(boss_bar_trail, "anchor_right", f, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _on_boss_attack_started(attack_name: String) -> void:
	if CheatState.show_attack_hints(): # boss attack captions: tutorial only unless the ATTACK HINTS cheat is on
		_set_prompt("%s // ROLL, JUMP OR GET CLEAR" % attack_name)

## Every hit of his is an area: damage, then Chilled (chill stacks + Over Charge costs up) and Slowed for chill_slow_duration (chilled_slow_multiplier).
func _on_boss_hit_player(_src: Node3D, fraction: float) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	var mult := Elements.get_multiplier(frost_boss_element, Elements.starting_weapon_element)
	var dmg := PlayerHealth.max_health * boss_attack_damage_fraction * fraction * mult
	if not PlayerHealth.damage(dmg):
		return # rolling i-frames
	_show_banner("HIT // -%d HP // CHILLED + SLOWED" % int(round(dmg)))
	if player.has_method("apply_slow"):
		player.call("apply_slow", chilled_slow_multiplier, chill_slow_duration)
	PlayerOvercharge.apply_drain_multiplier(frost_stamina_cost_multiplier, chill_slow_duration)
	if frost_chill_stacks_per_hit > 0:
		Elements.chill_player(player, frost_chill_stacks_per_hit)
	if chill_flash != null:
		chill_flash.color = frost_flash_color
		create_tween().tween_property(chill_flash, "color:a", 0.0, 0.6)
	_add_shake(0.3)
	var away := player.global_position - boss.global_position
	away.y = 0.0
	var kb := 7.0
	if boss.get("last_hit_knockback") != null:
		kb = float(boss.get("last_hit_knockback"))
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * kb
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

## His self-impaling ice burst: flat finale_damage to a player inside the radius.
func _on_boss_finale_burst(center: Vector3, radius: float, damage: float) -> void:
	_add_shake(0.8)
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	var off := player.global_position - center
	off.y = 0.0
	if off.length() > radius:
		return
	if not PlayerHealth.damage(damage):
		return # rolling i-frames
	_show_banner("ICE BURST // -%d HP" % int(round(damage)))
	if player.has_method("apply_slow"):
		player.call("apply_slow", chilled_slow_multiplier, chill_slow_duration)
	if frost_chill_stacks_per_hit > 0:
		Elements.chill_player(player, frost_chill_stacks_per_hit)
	if chill_flash != null:
		chill_flash.color = frost_flash_color
		create_tween().tween_property(chill_flash, "color:a", 0.0, 0.6)
	if off.length_squared() > 0.0001:
		player.velocity += off.normalized() * 9.0
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

func _on_boss_defeated(b: Node3D) -> void:
	phase = Phase.CLEARED
	BossMusic.stop()
	_show_banner(CheatState.display_name("LORD OF SNOW") + " DEFEATED")
	if boss_bar_box != null:
		boss_bar_box.visible = false
	_spawn_chip_reward(b.global_position + Vector3(0.0, 1.0, 0.0))
	_drop_dagger(b)
	_unlock_exit()
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: room.call("set_awake", v), 1.0, 0.25, 3.0)

func _spawn_chip_reward(origin: Vector3) -> void:
	var lo := mini(frost_boss_chip_reward_min, frost_boss_chip_reward_max)
	var hi := maxi(frost_boss_chip_reward_min, frost_boss_chip_reward_max)
	var count := randi_range(lo, hi)
	for i in count:
		var chip := Node3D.new()
		chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
		chip.set("magnet_radius", DataChips.chip_magnet_radius)
		chip.set("is_magenta", i % 2 == 1)
		add_child(chip)
		var ang := randf() * TAU
		chip.global_position = origin + Vector3(cos(ang) * 0.3, 0.1, sin(ang) * 0.3)
		chip.set("burst_velocity", Vector3(cos(ang) * randf_range(1.2, 3.8), randf_range(2.4, 4.6), sin(ang) * randf_range(1.2, 3.8)))

# ---------------------------------------------------------------- Rime Dagger

## Tier of the dagger: Legendary is checked first, then Epic, then Rare, each with its chance plus the run's Boss Car luck
## (ItemRarity.boss_luck_bonus: +5% per Boss Car cleared before this one). Nothing rolled: Rare when guarantee_dagger_drop,
## else -1. The Lucky cheat decides the tier as for every other drop (never below Rare).
func roll_dagger_tier() -> int:
	if CheatState.cheat_lucky:
		var lucky := ItemRarity._roll_lucky()
		if lucky >= 0:
			return maxi(lucky, 2)
	var luck := ItemRarity.boss_luck_bonus
	for q: Array in [[4, dagger_legendary_chance], [3, dagger_epic_chance], [2, dagger_rare_chance]]:
		if randf() < clampf(float(q[1]) + luck, 0.0, 1.0):
			return int(q[0])
	return 2 if guarantee_dagger_drop else -1

## Weapon item for the inventory / loadout (same shape as ShopManager's weapons): Frozen element, the rarity's bonus effects,
## and the Rare+ max-age bonus is applied by the inventory when it is picked up (RunManager.apply_item_age_bonus).
func make_dagger_item(tier: int) -> Dictionary:
	var item := {
		"id": "weapon_rime_dagger_%d_%d" % [Time.get_ticks_msec(), randi() % 1000],
		"name": "Rime Dagger",
		"element": "Frozen",
		"description": "Carved from the Lord of Snow's crown of ice. Frozen deals x1.5 to Earth, chills foes, and shatters frozen targets.",
		"type": "weapon",
		"model_path": "res://assets/weapons/laser_light_blade.glb",
		"icon_path": DAGGER_ICON if ResourceLoader.exists(DAGGER_ICON) else "res://assets/weapons/laser_light_blade.jpg",
		"category": "RIGHT HAND // FROZEN",
		"rarity": tier,
	}
	var stats := {}
	var keys: Array = ItemRarity.EFFECT_KEYS.duplicate()
	keys.shuffle()
	for i in mini(tier, keys.size()):
		var k: String = keys[i]
		stats[k] = (ItemRarity.EFFECT_VALUES[k] as Array)[tier]
	item["stats"] = stats
	return item

func _drop_dagger(b: Node3D) -> void:
	if PlayerHealth.is_dead:
		return
	var tier := roll_dagger_tier()
	if tier < 0:
		var rm := get_node_or_null("/root/RunManager")
		if rm != null:
			rm.call("_drop_boss_reward", b)
		return
	var item := make_dagger_item(tier)
	var pos := b.global_position
	pos.y = 0.1
	ItemPickup.spawn(self, pos, item)
	var notice := "BOSS REWARD // %s %s" % [ItemRarity.name_of(tier).to_upper(), CheatState.display_name("RIME DAGGER")]
	get_tree().create_timer(2.2).timeout.connect(_show_reward_notice.bind(notice, ItemRarity.color_of(tier)))

## The defeat banner first, then the dagger in its rarity colour.
func _show_reward_notice(text: String, col: Color) -> void:
	if not is_instance_valid(banner_label):
		return
	banner_label.add_theme_color_override("font_color", col.lightened(0.2))
	_show_banner(text)
	get_tree().create_timer(2.1).timeout.connect(_reset_banner_color)

func _reset_banner_color() -> void:
	if is_instance_valid(banner_label):
		banner_label.add_theme_color_override("font_color", Color(0.75, 0.9, 1.0))

# ---------------------------------------------------------------- camera shake

func _add_shake(strength: float) -> void:
	_shake = maxf(_shake, clampf(strength, 0.0, 1.0))

## Shifts only the picture (lens offset), so it adds to the train's own wobble and never moves the player.
func _update_shake(delta: float) -> void:
	if player == null:
		return
	var cam := player.get("player_camera") as Camera3D
	if cam == null or (_shake <= 0.0 and cam.h_offset == 0.0 and cam.v_offset == 0.0):
		return
	_shake = maxf(_shake - delta * 1.7, 0.0)
	var s := _shake * _shake * 0.3
	if bool(player.get("inventory_open")):
		s = 0.0
	cam.h_offset = s * (sin(_time * 61.0) + 0.6 * sin(_time * 97.0 + 1.3))
	cam.v_offset = s * (sin(_time * 73.0 + 0.7) + 0.6 * sin(_time * 113.0))

# ---------------------------------------------------------------- HUD

func _style_label(l: Label, size: int, col: Color, outline: Color) -> void:
	if project_font != null:
		l.add_theme_font_override("font", project_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _make_label(top: float, bottom: float, size: int, col: Color, outline: Color, preset: int) -> Label:
	var l := Label.new()
	l.set_anchors_preset(preset)
	l.offset_left = -520.0
	l.offset_right = 520.0
	l.offset_top = top
	l.offset_bottom = bottom
	_style_label(l, size, col, outline)
	hud.add_child(l)
	return l

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "FrostHUD"
	hud.layer = 6
	add_child(hud)
	entry_flash = ColorRect.new()
	entry_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	entry_flash.color = Color(0, 0, 0, 0)
	entry_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(entry_flash)
	chill_flash = ColorRect.new()
	chill_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	chill_flash.color = Color(0.6, 0.9, 1.0, 0.0)
	chill_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(chill_flash)
	_build_boss_bar()
	prompt_label = _make_label(-230.0, -170.0, 26, Color(0.5, 0.95, 1.0), Color(0.04, 0.06, 0.12), Control.PRESET_CENTER_BOTTOM)
	banner_label = _make_label(-180.0, -120.0, 38, Color(0.75, 0.9, 1.0), Color(0.05, 0.1, 0.25), Control.PRESET_CENTER)
	banner_label.modulate.a = 0.0
	hit_label = _make_label(-80.0, -30.0, 34, Color(1.0, 0.85, 0.4), Color(0.2, 0.05, 0.0), Control.PRESET_CENTER)
	hit_label.text = "HIT"
	hit_label.offset_left = -100.0
	hit_label.offset_right = 100.0
	hit_label.modulate.a = 0.0
	complete_label = _make_label(-36.0, 36.0, 34, Color(0.9, 1.0, 0.95), Color(0.24, 0.94, 1.0), Control.PRESET_CENTER)
	complete_label.text = "AREA COMPLETE // RETURNING TO STATION" if _resolve_next_level_path() == "" else "AREA COMPLETE // NEXT CAR"
	complete_label.visible = false

## Wide bar top centre, clear of the top-right AGE / DATA CHIPS counters: the name over a frost-rimmed frame with a deep red
## fill and a pale trail. Hidden until he wakes.
func _build_boss_bar() -> void:
	boss_bar_box = Control.new()
	boss_bar_box.name = "LordOfSnowBar"
	boss_bar_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_bar_box.offset_left = -370.0
	boss_bar_box.offset_right = 370.0
	boss_bar_box.offset_top = 12.0
	boss_bar_box.offset_bottom = 86.0
	boss_bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.modulate.a = 0.0
	boss_bar_box.visible = false
	hud.add_child(boss_bar_box)
	var name_l := Label.new()
	name_l.text = CheatState.display_name("LORD OF SNOW")
	name_l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	name_l.offset_bottom = 40.0
	_style_label(name_l, 32, Color(0.82, 0.96, 1.0), Color(0.03, 0.12, 0.28))
	boss_bar_box.add_child(name_l)
	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_top = 44.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.04, 0.08, 0.92)
	sb.border_color = Color(0.55, 0.92, 1.0, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(3)
	sb.shadow_color = Color(0.2, 0.7, 1.0, 0.35)
	sb.shadow_size = 6
	frame.add_theme_stylebox_override("panel", sb)
	boss_bar_box.add_child(frame)
	var back := Control.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.offset_left = 4.0
	back.offset_top = 4.0
	back.offset_right = -4.0
	back.offset_bottom = -4.0
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(back)
	boss_bar_trail = ColorRect.new()
	boss_bar_trail.color = Color(0.92, 0.97, 1.0, 0.85)
	boss_bar_trail.anchor_right = 1.0
	boss_bar_trail.anchor_bottom = 1.0
	boss_bar_trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(boss_bar_trail)
	boss_bar_fill = ColorRect.new()
	boss_bar_fill.color = Color(0.74, 0.07, 0.13)
	boss_bar_fill.anchor_right = 1.0
	boss_bar_fill.anchor_bottom = 1.0
	boss_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(boss_bar_fill)
	var shine := ColorRect.new()
	shine.color = Color(1.0, 0.55, 0.55, 0.28)
	shine.anchor_right = 1.0
	shine.anchor_bottom = 0.4
	shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_fill.add_child(shine)
	for k in 3: # frost notches at the quarters
		var n := ColorRect.new()
		n.color = Color(0.55, 0.92, 1.0, 0.55)
		n.anchor_left = 0.25 * float(k + 1)
		n.anchor_right = 0.25 * float(k + 1)
		n.anchor_bottom = 1.0
		n.offset_right = 2.0
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_child(n)

## Helper / objective prompt: hidden unless show_helper_prompts (or the ATTACK HINTS cheat) is on.
func _set_prompt(text: String) -> void:
	_set_key_prompt(text if _helpers_on() else "")

## A prompt the player truly needs: always shown.
func _set_key_prompt(text: String) -> void:
	if prompt_label != null:
		prompt_label.text = text

func _helpers_on() -> bool:
	return show_helper_prompts or preload("res://scripts/cheats.gd").cheat_attack_hints

func _show_banner(text: String) -> void:
	banner_label.text = text
	if banner_tween != null and banner_tween.is_valid():
		banner_tween.kill()
	banner_label.modulate.a = 1.0
	banner_tween = create_tween()
	banner_tween.tween_interval(1.6)
	banner_tween.tween_property(banner_label, "modulate:a", 0.0, 0.5)

# ---------------------------------------------------------------- flow

func _process(delta: float) -> void:
	_time += delta
	_update_shake(delta)
	if player != null and not PlayerHealth.is_dead and not is_exiting:
		if phase == Phase.SLEEPING and player.global_position.z < RoomScript.GATE_Z - 0.4:
			_raise_guard()
		if _wake_timer > 0.0:
			_wake_timer -= delta
			if _wake_timer <= 0.0:
				_wake_boss()
	if player == null or is_exiting or exit_locked or PlayerHealth.is_dead:
		return
	if exit_trigger != null and exit_trigger.overlaps_body(player):
		_complete_car()

func _complete_car() -> void:
	is_exiting = true
	complete_label.visible = false  # AREA COMPLETE text removed
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	if _resolve_next_level_path() == "":
		Engine.set_meta("infinity_train_return_to_hub", true)
	entry_flash.color = Color(0.84, 0.96, 1.0, 0.0)
	var tw := create_tween()
	tw.tween_property(entry_flash, "color:a", 1.0, maxf(exit_transition_delay, 0.15))
	tw.tween_callback(_go_next)

func _resolve_next_level_path() -> String:
	var n := next_level_scene.strip_edges()
	if n == "":
		return ""
	if not n.begins_with("res://"):
		n = "res://scenes/%s%s" % [n, "" if n.ends_with(".tscn") else ".tscn"]
	return n if ResourceLoader.exists(n) else ""

func _go_next() -> void:
	var p := _resolve_next_level_path()
	if p != "":
		SkyrimLoadingViewer.change_scene(p) # 3D loading viewer while the next car loads
	else:
		_return_to_hub_station()

func _return_to_hub_station() -> void:
	if hub_scene_path != "" and ResourceLoader.exists(hub_scene_path):
		get_tree().change_scene_to_file(hub_scene_path)

# ---------------------------------------------------------------- Laser Light Blade

func _make_arc_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform float progress = 0.0;
uniform float dir = 1.0;
uniform vec3 tint = vec3(1.0, 0.55, 0.28);
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.x, -p.y);
	float head = dir * mix(-1.45, 1.45, progress);
	float t = (head - a) * dir;
	float mask = step(0.0, t) * (1.0 - smoothstep(0.0, 1.2, t));
	float ring = smoothstep(0.52, 0.64, r) * (1.0 - smoothstep(0.84, 0.97, r));
	float alpha = ring * mask * (1.0 - progress * progress);
	ALBEDO = tint * 2.6; // blend_mix keeps the element color readable on bright floors too
	ALPHA = clamp(alpha, 0.0, 1.0);
}
"""
	return sh

func _unhandled_input(event: InputEvent) -> void:
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	var slash_button := MOUSE_BUTTON_RIGHT if click_scheme else MOUSE_BUTTON_LEFT
	if event is InputEventMouseButton and event.pressed and event.button_index == slash_button:
		_try_slash()

func _try_slash() -> void:
	if cinematics != null and bool(cinematics.get("active")):
		return # no blade during a cutscene
	if preload("res://scripts/weapon_archetype_combat.gd").intercept(self): # archetype weapons (weapon_archetypes_manager.gd) fight their own way
		return
	if player == null or is_exiting:
		return
	if not bool(player.get("controls_enabled")) or bool(player.get("is_sitting")) or bool(player.get("inventory_open")):
		return
	if str(player.get("equipped_weapon_id")) == "":
		return
	var click_scheme := Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click"
	if DisplayServer.get_name() != "headless" and not click_scheme and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var now := Time.get_ticks_msec()
	if now < next_slash_time_msec:
		return
	next_slash_time_msec = now + int(maxf(blade_attack_cooldown * Elements.attack_cooldown_mult(), 0.05) * 1000.0)
	player.call("face_camera_forward")
	var spd := maxf(blade_anim_speed, 0.05)
	if blade_anim_names.size() > 0:
		player.call("play_action_clip", StringName(blade_anim_names[combo_index % blade_anim_names.size()]), spd)
	combo_index += 1
	BladeSfx.play_slash(self)
	_spawn_slash_arc(float(player.get("slash_direction")))
	get_tree().create_timer(maxf(blade_hit_delay, 0.0) / spd).timeout.connect(_resolve_slash_hits)

## Hits every blade target in the arc. The sleeping Lord of Snow is skipped (his ice turns the blade), and big targets count their
## own hit_radius so his armour can be reached from outside his feet.
func _resolve_slash_hits() -> void:
	if player == null or not is_inside_tree():
		return
	var facing: Vector3 = player.call("get_facing_direction")
	var origin := player.global_position + Vector3(0.0, 1.0, 0.0)
	var cos_limit := cos(deg_to_rad(SLASH_HALF_ANGLE_DEG))
	var hit_any := false
	for n in get_tree().get_nodes_in_group("blade_target"):
		var t := n as Node3D
		if t == null or not bool(t.get("alive")):
			continue
		if t.has_method("is_dormant") and bool(t.call("is_dormant")):
			continue
		var to: Vector3 = (t.call("get_hit_center") as Vector3) - origin
		if absf(to.y) > 1.8:
			continue
		var flat := Vector3(to.x, 0.0, to.z)
		var dist := flat.length()
		var rad := 0.4
		if t.get("hit_radius") != null:
			rad = maxf(float(t.get("hit_radius")), 0.4)
		if dist - rad > blade_reach:
			continue
		if dist > 0.9 + rad and flat.normalized().dot(facing) < cos_limit:
			continue
		if BladeWall.blocked(self, player, origin, t): # a wall between you and it: the blade cannot reach
			continue
		Elements.blade_hit(t, blade_damage)
		hit_any = true
	if not hit_any and BladeWall.try_bounce(self, player, origin, facing, blade_reach): # swung into a wall: it bounces off
		next_slash_time_msec = maxi(next_slash_time_msec, Time.get_ticks_msec() + int(BladeWall.bounce_lockout * 1000.0))
	if hit_any:
		BladeSfx.play_hit_marker(self)
		if hit_tween != null and hit_tween.is_valid():
			hit_tween.kill()
		Elements.sync_hit_marker(hit_label)
		hit_label.modulate.a = 1.0
		hit_tween = create_tween()
		hit_tween.tween_property(hit_label, "modulate:a", 0.0, 0.3).set_delay(0.1)

func _spawn_slash_arc(dir_sign: float) -> void:
	var facing: Vector3 = player.call("get_facing_direction")
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.global_position = player.global_position + Vector3(0.0, 1.0, 0.0) + facing * 0.35
	pivot.rotation.y = atan2(-facing.x, -facing.z)
	pivot.rotation.z = float(player.call("get_slash_arc_roll"))
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(4.4, 4.4)
	var mat := ShaderMaterial.new()
	mat.shader = arc_shader
	mat.set_shader_parameter("dir", dir_sign)
	mat.set_shader_parameter("tint", Elements.slash_tint())
	mat.set_shader_parameter("progress", 0.0)
	qm.material = mat
	mi.mesh = qm
	mi.rotation.x = -PI * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("progress", v), 0.0, 1.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN) # keeps pace with the blade
	tw.tween_callback(pivot.queue_free)

## First-use stutter: draws the slash-arc shader once, tiny and out of sight, so it is compiled before the first swing.
func _warm_up_slash_arc() -> void:
	if arc_shader == null or player == null:
		return
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = arc_shader
	mat.set_shader_parameter("dir", 1.0)
	mat.set_shader_parameter("tint", Color(1, 1, 1, 1))
	mat.set_shader_parameter("progress", 0.5)
	qm.material = mat
	mi.mesh = qm
	mi.scale = Vector3.ONE * 0.001
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = player.global_position + Vector3(0.0, 1.0, 0.0)
	get_tree().create_timer(0.3).timeout.connect(mi.queue_free)

# ---------------------------------------------------------------- graphics pass (visual only)

func _graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c) or room == null:
		return
	var we := room.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we == null:
		for n in room.find_children("*", "WorldEnvironment", false, false):
			we = n as WorldEnvironment
			break
	var env: Environment = we.environment if we != null else null
	var moon := room.get_node_or_null("Moon") as DirectionalLight3D
	if env != null:
		if SDKForward() and gp_volumetric_fog_density > 0.0:
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = gp_volumetric_fog_density
			env.volumetric_fog_albedo = Color(0.7, 0.84, 1.0)
			env.volumetric_fog_anisotropy = 0.55
			env.volumetric_fog_length = 40.0
			if moon != null:
				moon.light_volumetric_fog_energy = 1.0
		# Cold teal frost grade: cyan shadows, pale highlights; bloom capped so the magenta / cyan cues stay crisp.
		GKit.apply_world(self, c, env, moon, {"brightness": 1.03, "contrast": 1.06, "saturation": 1.05,
			"shadow": Color(0.86, 0.98, 1.1), "high": Color(1.0, 1.02, 1.05), "god_ray": 1.6, "glow_cap": 6.0})
		env.fog_density = minf(env.fog_density, 0.011)
	GKit.cap_shadowed_lights(c, room)
	# Frost motes drifting in the hall; thin so the boss and every attack cue stay readable.
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPFrostMotes", "amount": 140, "extents": Vector3(9, 3.5, 10), "lifetime": 8.0,
			"color": Color(0.8, 0.93, 1.0, 0.35), "size": 0.035, "velocity": Vector3(0.0, -0.05, 0.0), "range": 40.0})
	# Hall glows that actually light the floor and ice: rune circle, throne, gate.
	var rc: Vector2 = room.get("rune_center")
	GKit.fake_glow(room, c, Vector3(rc.x, 0.5, rc.y), Color(0.3, 0.9, 1.0), 0.6, 6.0, 0.25)
	GKit.fake_glow(room, c, (room.get("throne_xf") as Transform3D) * Vector3(0.0, 2.4, 1.0), Color(1.0, 0.35, 0.9), 0.5, 6.0, 0.2)
	# Ice crystal scatter on the decorative floor (clear of the rune circle, the dais, the pillars and the exit).
	var mesh := FrozenLook.crystals(0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.7, 0.92, 1.0)
	mat.roughness = 0.12
	mat.emission_enabled = true
	mat.emission = Color(0.2, 0.7, 1.0)
	mat.emission_energy_multiplier = 0.5
	var obs := _obstacles()
	var keep_clear := func(p: Vector3) -> bool:
		if p.z < EXIT_Z + 2.0 or absf(p.x) > CORRIDOR_HALF_WIDTH - 0.5:
			return false
		if Vector2(p.x, p.z).distance_to(rc) < float(room.get("rune_radius")) + 1.0:
			return false
		for o in obs:
			if Vector2(p.x, p.z).distance_to(o[0]) < float(o[1]) + 1.2:
				return false
		return absf(p.x) > 5.0 or p.z > 6.0
	GKit.scatter(room, c, mesh, mat, Rect2(-CORRIDOR_HALF_WIDTH + 0.5, EXIT_Z + 2.0, CORRIDOR_HALF_WIDTH * 2.0 - 1.0, Z_MAX - EXIT_Z - 3.0),
		gp_ice_scatter_count, 4242, 6.0, 12.0, Vector2(0.08, 0.22), keep_clear, false, 0.12)
	# Enemies: frozen flesh / armor look with a cyan rim.
	var rim := Color(0.45, 0.9, 1.0)
	for m in minions:
		if is_instance_valid(m):
			GKit.apply_enemy_look(m, c, "enemy_flesh", rim, {"kind": "steam", "color": Color(0.8, 0.95, 1.0)})
	if boss != null:
		GKit.apply_enemy_look(boss, c, "enemy_armor", rim, {"kind": "steam", "color": Color(0.8, 0.95, 1.0)})

func SDKForward() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"
