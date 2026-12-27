extends Node3D
## Conductor Boss Car (conductor_car_1), element FIRE. A ruined engine shed: rusted steel columns and X-braced wall bays, roof
## trusses under a corrugated roof torn open to a smoke-filled sky, three rail tracks, worn hazard paint, an overhead crane,
## leaking steam, spitting cables, caged amber floor beacons and a breached wall (conductor_shed.gd builds it, with real
## collision on every wall, column and solid prop). train_car_wobble stays active; the locked EXIT shed door is at the far end.
## One boss, THE CONDUCTOR // CINDERMAW ENGINE 13 (conductor_boss.gd, tagged Fire): an original possessed steam locomotive with
## a bone-iron skull face, a furnace mouth, burning boiler breaches, six spider legs and two claw arms. It sleeps on the centre
## track until the player comes within boss_wake_distance. Each boss hit deals boss_attack_damage_fraction of the player's max
## health times the attack's own fraction, multiplied by Elements (Fire > Earth: x1.5 while the player's element is Earth).
## Water weapons deal 1.5x to it through Elements.blade_hit. Defeating it hides the boss bar, wrecks it on the rails, drops
## conductor_boss_chip_reward_min..max Data Chips and unlocks EXIT; relics_live.gd drops conductor_boss_relic_drop_count Cindermaw
## totems (Relics Slot on pickup). Room-entry banner comes from the Elements autoload. Dec 15: moveset dials live in the
## "Cindermaw // Engine 13" group (pushed into the boss by name, CINDERMAW_MOVESET_VARS); old dial names still work as aliases.
## Contains one hidden chest (hidden_chest.gd). Same laser light blade as the other cars.
## Dec 20 "runaway engine" fight (conductor_cinematics.gd, child node "ConductorCinematics"): entrance cutscene (dark shed,
## headlamp, whistle, Cindermaw bursts in through the far doors in steam, name card), phase 2 at the enrage threshold (boiler
## rupture cutscene, ridge skylights blow out, ember rain, the turntable starts turning), slashable steam valves that scald and
## stun it, a one-use hanging coal hopper, live side rails with a runaway burning wagon, and burning coal beds. Dials: groups
## "Cinematics", "Rupture Phase", "Steam Valves", "Coal Hopper", "Live Rails", "Coal Beds" (pushed by name, Cinematics.TUNABLES).

const CheatState := preload("res://scripts/cheats.gd")
const BladeSfx := preload("res://scripts/blade_sfx.gd")
const BladeWall := preload("res://scripts/blade_wall.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const HealthHUDScript := preload("res://scripts/health_hud.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const BossScript := preload("res://scripts/conductor_boss.gd")
const HiddenChest := preload("res://scripts/hidden_chest.gd")
const Shed := preload("res://scripts/conductor_shed.gd")
const Kit := preload("res://scripts/conductor_kit.gd")
const Mats := preload("res://scripts/conductor_materials.gd")
const Cinematics := preload("res://scripts/conductor_cinematics.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"
## "Cindermaw // Engine 13" exports pushed into conductor_boss.gd by name.
const CINDERMAW_MOVESET_VARS := ["show_attack_destination_indicators", "auto_bind_best_available_animations", "cindermaw_tracking_turn_rate", "track_lock_lead", "cindermaw_enrage_speed_multiplier", "enrage_followup_chance", "rail_charge_align_speed", "claw_stagger_knockback", "leg_shot_cycle_duration", "leg_shot_launch_ratio", "leg_stun_duration_ratio", "leg_projectile_speed", "leg_projectile_range", "leg_projectile_hit_radius", "leg_shot_damage"]

## Shed footprint: half width, exit end, entry end, eave and ridge heights (metres).
const SHED_HALF_WIDTH := 11.0
const Z_MIN := -30.0
const Z_MAX := 18.0
const EAVE_H := 9.0
const RIDGE_H := 12.6
const DOOR_W := 4.4
const DOOR_H := 4.4
## Plane of the EXIT door is EXIT_Z + 1.2 (kept from the old car's exit maths).
const EXIT_Z := Z_MIN - 1.05
const SLASH_HALF_ANGLE_DEG := 70.0
const CYAN := Color(0.22, 1.95, 2.35)
const MAGENTA := Color(2.35, 0.32, 1.85)
const AMBER := Color(2.4, 1.1, 0.25)

@export_group("Helper Text")
## Objective / hint lines at the bottom of the screen. Off = hidden; only prompts marked necessary (_set_key_prompt)
## still show. The ATTACK HINTS cheat also turns them back on.
@export var show_helper_prompts: bool = false
@export_group("Cindermaw // Engine 13")
@export var cindermaw_max_hp: float = 40.0
## Size multiplier of the whole engine (1.0 = about 10.6 m long, 6.6 m to the top of the stack).
@export_range(0.5, 2.0, 0.05) var cindermaw_scale: float = 1.0
## Below this share of its health the engine overheats (Low-HP Enrage).
@export_range(0.05, 1.0, 0.05) var cindermaw_enrage_hp_threshold: float = 0.5
## Overheated speed-up: wind-ups, pacing and recovery run this many times faster, and it walks this much faster.
@export_range(1.0, 3.0, 0.05) var cindermaw_enrage_speed_multiplier: float = 1.3
## Chance an overheated Claw Slam / Furnace Breath / Leg Stomp chains straight into another attack.
@export_range(0.0, 1.0, 0.05) var enrage_followup_chance: float = 0.5
## Degrees per second it turns (and the claw / foot follow) toward Space Nomad while lining up an attack.
@export_range(30.0, 900.0, 5.0) var cindermaw_tracking_turn_rate: float = 220.0
## Seconds before each strike when it stops following Space Nomad (0 = tracks right up to the hit).
@export_range(0.0, 0.6, 0.01) var track_lock_lead: float = 0.1
## Floor rings / cones / lanes showing where attacks land. Off = read the engine's pose, glow and sound.
@export var show_attack_destination_indicators: bool = false
## Anticipation, overshoot and settle layered on its keyed IK moves (it has no skeleton, so no Mixamo clip fits it).
@export var auto_bind_best_available_animations: bool = true
## Rail Charge top speed in m/s (player sprints at about 10).
@export_range(5.0, 60.0, 0.5) var rail_charge_speed: float = 22.0
## How fast it scuttles sideways to stay on Space Nomad's track while lining up the charge (m/s).
@export_range(2.0, 40.0, 0.5) var rail_charge_align_speed: float = 12.0
## How far the Leg Stomp shockwave ring rolls out (m).
@export_range(2.0, 20.0, 0.5) var leg_stomp_shockwave_radius: float = 8.0
## Knockback (m/s) of a Claw Slam / Leg Shot hit (Rail Charge throws 1.15x this). Other hits shove at 7.
@export_range(0.0, 30.0, 0.5) var claw_stagger_knockback: float = 13.0
@export_subgroup("Leg Shot")
## leg_shot_stun_cycle: launch -> fall and stun -> leg flies home -> fighting again, all inside this many seconds.
@export_range(1.0, 8.0, 0.1) var leg_shot_cycle_duration: float = 3.0
## Share of the cycle spent rearing, tracking and firing the leg (0.27 x 3.0 s = 0.8 s).
@export_range(0.05, 0.6, 0.01) var leg_shot_launch_ratio: float = 0.27
## Share of the cycle it lies stunned before the leg flies back (0.46 x 3.0 s = 1.4 s; the rest is the return).
@export_range(0.05, 0.8, 0.01) var leg_stun_duration_ratio: float = 0.46
@export_range(5.0, 80.0, 1.0) var leg_projectile_speed: float = 32.0
@export_range(5.0, 40.0, 0.5) var leg_projectile_range: float = 24.0
## How close the flying leg must pass to Space Nomad to hit (m).
@export_range(0.3, 3.0, 0.05) var leg_projectile_hit_radius: float = 0.95
## Leg hit damage, as a fraction of a main boss attack.
@export_range(0.0, 3.0, 0.05) var leg_shot_damage: float = 1.0
@export_subgroup("Rewards")
## Cindermaw totems dropped on defeat (relics_live.gd; they go to the Relics Slot on pickup).
@export_range(0, 5) var conductor_boss_relic_drop_count: int = 1
@export_range(0, 500) var conductor_boss_chip_reward_min: int = 15
@export_range(0, 500) var conductor_boss_chip_reward_max: int = 25
@export_group("Boss")
## Name on the boss bar (project font).
@export var boss_title: String = "CINDERMAW // ENGINE 13"
## Painted on the cab sides / cast on the brass nameplate.
@export var boss_engine_number: String = "13"
@export var boss_engine_name: String = "CINDERMAW"
@export_enum("Fire", "Water", "Earth") var conductor_boss_element: String = "Fire"
## The engine wakes when the player is this close (metres), or when it is hit.
@export var boss_wake_distance: float = 22.0
## Walking speed on its legs in m/s.
@export var boss_move_speed: float = 2.6
## Turning speed in radians per second.
@export var boss_turn_speed: float = 1.4
## Distance it tries to keep from the player between attacks.
@export var boss_preferred_distance: float = 9.0
## Fraction of the player's max health removed by a main boss attack (before the attack's own fraction and the element multiplier).
@export_range(0.01, 1.0, 0.01) var boss_attack_damage_fraction: float = 0.2
## Base wind-up of every attack in seconds (the telegraph time).
@export var boss_windup_time: float = 1.15
## Attack wind-up speed multiplier (1.5 = wind-ups take 1/1.5 as long).
@export var charge_speed_multiplier: float = 1.0
## Seconds it paces between attacks (random between the two).
@export var boss_pace_time_min: float = 1.0
@export var boss_pace_time_max: float = 1.9
@export var boss_recover_time: float = 1.1
@export_subgroup("Claw Slam")
@export var claw_slam_radius: float = 2.6
@export var claw_slam_damage: float = 1.0
@export_subgroup("Leg Stomp")
@export var leg_stomp_radius: float = 2.4
@export var leg_stomp_damage: float = 1.0
## Shockwave speed and damage (jump or roll over it; its reach is leg_stomp_shockwave_radius).
@export var leg_stomp_wave_speed: float = 9.0
@export var leg_stomp_wave_damage: float = 0.6
@export_subgroup("Furnace Breath")
@export var furnace_breath_range: float = 12.0
@export var furnace_breath_half_angle_degrees: float = 20.0
@export var furnace_breath_duration: float = 2.0
## How fast the fire stream can follow the player (radians per second).
@export var furnace_breath_turn_speed: float = 0.55
## Damage per tick while standing in the fire, and seconds between ticks.
@export var furnace_breath_damage: float = 0.35
@export var furnace_breath_tick: float = 0.4
@export_subgroup("Rail Charge")
@export var rail_charge_damage: float = 1.25
## Half width of the danger zone along the track.
@export var rail_charge_lane_half_width: float = 2.3
@export_group("Shed")
## Share of the roof sheets that are torn away (0 = intact roof, 0.6 = mostly open sky).
@export_range(0.0, 0.7, 0.01) var roof_hole_fraction: float = 0.34
## Changes which sheets are missing and how the rubble fell.
@export var shed_layout_seed: int = 13
## False = the shed's wall windows and the ridge skylights have no glass at all (open frames), also after the rupture.
@export var window_glass_visible: bool = false
@export var amber_lamp_energy: float = 1.5
@export var amber_lamp_range: float = 7.0
## Overcast daylight falling through the torn roof.
@export var skylight_energy: float = 0.95
@export var light_shaft_strength: float = 0.13
## Thin haze that catches the furnace light (volumetric fog). Turn off on slow machines.
@export var volumetric_haze: bool = true
@export var haze_density: float = 0.008
@export var steam_amount: int = 26
## Seconds between spark showers from the snapped cables (random around this).
@export var spark_interval: float = 2.6
## The furnace in the engine's mouth casts shadows (the legs throw long shadows across the shed).
@export var boss_fire_casts_shadows: bool = true
@export_group("Cinematics")
## Entrance cutscene (skip with Space / Enter / Escape). Off = the engine sleeps on the centre track like before.
@export var boss_intro_cinematic_enabled: bool = true
## Seconds of dark, quiet shed before the headlamp snaps on at the far end.
@export_range(0.2, 6.0, 0.1) var intro_dark_time: float = 1.7
## Seconds from the headlamp (and whistle) to the moment it bursts through the far doors.
@export_range(0.3, 6.0, 0.1) var intro_headlamp_time: float = 1.5
## Seconds it takes to run in on the rails and brake to a stop at boss_start.
@export_range(0.4, 6.0, 0.1) var intro_run_time: float = 1.7
## How far behind boss_start the run begins (metres, outside the far wall).
@export_range(8.0, 60.0, 1.0) var intro_run_start_distance: float = 26.0
## Seconds it stands, unfolds its legs and roars under the name card.
@export_range(1.5, 10.0, 0.1) var intro_name_hold: float = 3.8
@export var boss_intro_title: String = "CINDERMAW"
@export var boss_intro_subtitle: String = "ENGINE 13 // THE RUNAWAY"
## Height of the black cutscene bars (pixels).
@export_range(0.0, 200.0, 1.0) var cutscene_letterbox_height: float = 86.0
## How dark the shed is before the entrance (share of the normal daylight; 0 = pitch black).
@export_range(0.0, 1.0, 0.01) var intro_darkness: float = 0.1
## Brightness of the headlamp on its smokebox (lit from the entrance on; 0 = off).
@export_range(0.0, 20.0, 0.5) var headlamp_energy: float = 5.0
@export_group("Rupture Phase")
## Phase 2 at cindermaw_enrage_hp_threshold: boiler rupture cutscene, skylights blow out, ember rain, turntable.
@export var rupture_phase_enabled: bool = true
@export_range(2.0, 12.0, 0.1) var rupture_cutscene_duration: float = 5.6
@export var rupture_banner: String = "BOILER RUPTURE // THE TURNTABLE TURNS"
## Embers falling through the broken roof in phase 2 (0 = none).
@export_range(0, 400) var ember_rain_amount: int = 140
## Glazed skylights under the roof ridge (they blow out in the rupture).
@export var roof_glass_enabled: bool = true
@export_subgroup("Turntable")
@export var turntable_enabled: bool = true
## Centre of the turntable along the shed (z) and its deck radius (metres).
@export var turntable_center_z: float = -3.0
@export_range(3.0, 7.5, 0.1) var turntable_radius: float = 6.2
## Height of the deck above the shed floor (a ramped skirt leads up to it).
@export_range(0.22, 0.5, 0.01) var turntable_deck_height: float = 0.28
## Turning speed in degrees per second once phase 2 starts.
@export_range(0.0, 90.0, 1.0) var turntable_speed_degrees: float = 16.0
## Seconds between direction changes (0 = it never reverses).
@export_range(0.0, 60.0, 0.5) var turntable_reverse_interval: float = 9.0
## The turning deck carries Space Nomad round with it.
@export var turntable_carries_player: bool = true
@export_group("Steam Valves")
## Slashable steam valves on standpipes along the walls.
@export var steam_valves_enabled: bool = true
## Reach of the steam jet across the shed (metres).
@export_range(4.0, 22.0, 0.5) var valve_jet_length: float = 17.0
## Half width of the jet for putting out coal beds (metres).
@export_range(0.5, 6.0, 0.1) var valve_jet_half_width: float = 2.2
## The engine is caught if its centre is within this distance of the valve's line across the shed (metres).
@export_range(1.0, 10.0, 0.1) var valve_boss_hit_half_width: float = 4.5
## Seconds a valve blows after it is slashed.
@export_range(0.3, 5.0, 0.1) var valve_blast_time: float = 1.4
## Scald damage as a share of the engine's max health.
@export_range(0.0, 0.5, 0.01) var valve_damage_fraction: float = 0.04
## Seconds the engine is stunned (circling yellow stars) by a steam blast.
@export_range(0.0, 8.0, 0.1) var valve_stun_duration: float = 1.8
## Seconds before a used valve builds pressure again.
@export_range(1.0, 60.0, 0.5) var valve_recharge_time: float = 12.0
@export_group("Coal Hopper")
## One-use hanging coal hopper over the centre track (slash its release lever by the left wall).
@export var coal_hopper_enabled: bool = true
## Where it hangs along the shed (z).
@export var hopper_position_z: float = 7.5
## The engine is hit if its centre is within this distance of the spot under the hopper (metres).
@export_range(1.0, 10.0, 0.1) var hopper_hit_radius: float = 4.6
## Damage of a direct hit as a share of the engine's max health.
@export_range(0.0, 1.0, 0.01) var hopper_damage_fraction: float = 0.12
## Seconds the engine lies buried and stunned after a direct hit.
@export_range(0.0, 10.0, 0.1) var hopper_stun_duration: float = 3.2
@export_group("Live Rails")
## Side-track rails glow and crackle, then a runaway burning wagon thunders through on that track.
@export var live_rails_enabled: bool = true
## Seconds between wagons (random around this), before and after the rupture.
@export_range(2.0, 60.0, 0.5) var train_interval: float = 11.0
@export_range(2.0, 60.0, 0.5) var train_interval_phase2: float = 7.5
## Seconds the rails glow before the wagon arrives.
@export_range(0.3, 6.0, 0.1) var live_rail_warn_time: float = 2.0
## Wagon speed in m/s.
@export_range(10.0, 80.0, 1.0) var train_speed: float = 38.0
## Damage of being run down, as a share of Space Nomad's max health.
@export_range(0.0, 1.0, 0.01) var train_damage_fraction: float = 0.3
## Sideways knockback of the hit (m/s).
@export_range(0.0, 30.0, 0.5) var train_knockback: float = 14.0
## Half width of the danger strip along the track (metres).
@export_range(0.5, 3.0, 0.05) var train_lane_half_width: float = 1.5
@export_group("Coal Beds")
## Spilled coal beds that burn until a steam jet puts them out.
@export var coal_beds_enabled: bool = true
@export_range(0.8, 4.0, 0.1) var coal_bed_radius: float = 1.9
## How many of the four beds already burn when the fight starts (the rest catch fire in phase 2).
@export_range(0, 4) var coal_beds_lit_at_start: int = 2
## Burn damage per tick as a share of Space Nomad's max health, and seconds between ticks.
@export_range(0.0, 0.5, 0.01) var coal_burn_damage_fraction: float = 0.04
@export_range(0.1, 3.0, 0.05) var coal_burn_tick: float = 0.6
## Seconds before falling embers relight a doused bed (phase 2 only).
@export_range(1.0, 120.0, 1.0) var coal_bed_relight_time: float = 16.0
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
@export_group("Graphics Pass")
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
@export var enemy_pbr_enabled: bool = true
@export var enemy_rim_strength: float = 0.4
@export var enemy_sss_strength: float = 0.2
@export var enemy_emissive_scale: float = 1.15
@export var enemy_particle_amount: float = 0.4
@export var volumetric_fog_scale: float = 1.0
@export var god_ray_strength: float = 0.6
@export var color_grade_strength: float = 0.7
@export var ambient_particle_amount: float = 1.0
@export var particle_quality: int = 2
@export var foliage_density: float = 1.0
@export var emissive_fake_light_strength: float = 0.5
@export var bloom_cap_on_telegraphs: float = 0.4
@export var gp_rubble_count: int = 260
@export var gp_pbr_materials: int = 60
@export_group("Flow")
@export var hub_scene_path: String = "res://scenes/hub.tscn"
## Car entered from the unlocked EXIT (RunManager overrides this). Empty returns to the hub station.
@export var next_level_scene: String = ""
@export var exit_transition_delay: float = 0.65
@export var player_start: Vector3 = Vector3(0.0, 0.05, 14.0)
## Where the engine sleeps (on the centre track, nose toward the entry).
@export var boss_start: Vector3 = Vector3(0.0, 0.0, -15.0)

# Old names of the dials above, kept so anything that still sets them keeps working.
var conductor_boss_max_hp: float:
	get: return cindermaw_max_hp
	set(v): cindermaw_max_hp = v
var boss_scale: float:
	get: return cindermaw_scale
	set(v): cindermaw_scale = v
var boss_enrage_hp_fraction: float:
	get: return cindermaw_enrage_hp_threshold
	set(v): cindermaw_enrage_hp_threshold = v
var boss_enrage_windup_multiplier: float:
	get: return 1.0 / maxf(cindermaw_enrage_speed_multiplier, 0.01)
	set(v): cindermaw_enrage_speed_multiplier = 1.0 / maxf(v, 0.01)
var leg_stomp_wave_radius: float:
	get: return leg_stomp_shockwave_radius
	set(v): leg_stomp_shockwave_radius = v
var conductor_charge_speed: float:
	get: return rail_charge_speed
	set(v): rail_charge_speed = v
var conductor_boss_chip_min: int:
	get: return conductor_boss_chip_reward_min
	set(v): conductor_boss_chip_reward_min = v
var conductor_boss_chip_max: int:
	get: return conductor_boss_chip_reward_max
	set(v): conductor_boss_chip_reward_max = v

var player: CharacterBody3D
var project_font: Font
var arc_shader: Shader
var boss: Node3D
var shed: RefCounted
var cinematics: Node3D
var exit_locked: bool = true
var is_exiting: bool = false
var next_slash_time_msec: int = 0
var combo_index: int = 0
var exit_trigger: Area3D
var exit_blocker: StaticBody3D
var exit_sub_label: Label3D
var exit_doors: Array[Node3D] = []
var exit_lamps: Array[StandardMaterial3D] = []
var hud: CanvasLayer
var prompt_label: Label
var banner_label: Label
var hit_label: Label
var entry_flash: ColorRect
var boss_bar_fill: Control
var boss_bar_trail: Control
var boss_bar_box: Control
var boss_name_label: Label
var complete_label: Label
var hit_tween: Tween
var banner_tween: Tween
var _floor_lights: Array[OmniLight3D] = []
var _pendants: Array[SpotLight3D] = []
var _sparkers: Array[CPUParticles3D] = []
var _spark_lights: Array[OmniLight3D] = []
var _spark_wait: Array[float] = []
var _fx_clock: float = 0.0

func _ready() -> void:
	BladeSfx.configure(slash_sound_volume, hit_marker_volume, slash_pitch_variation)
	player = get_node_or_null("Player") as CharacterBody3D
	if ResourceLoader.exists(FONT_PATH):
		project_font = load(FONT_PATH) as Font
	arc_shader = _make_arc_shader()
	_build_environment()
	_build_world()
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
	_spawn_boss()
	_setup_cinematics()
	_graphics_pass()
	_warm_up_slash_arc()
	create_tween().tween_property(boss_bar_box, "modulate:a", 1.0, 0.8).set_delay(0.6)
	_set_prompt("LEFT CLICK TO SLASH // DEFEAT " + CheatState.display_name("THE CONDUCTOR"))
	entry_flash.color = Color(0.06, 0.02, 0.01, 1.0)
	create_tween().tween_property(entry_flash, "color:a", 0.0, 0.8)

# ---------------------------------------------------------------- world

func _std(col: Color, rough: float = 0.6, metal: float = 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _build_environment() -> void:
	var sky := Sky.new()
	sky.sky_material = Mats.sky()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.46, 0.55)
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.2
	env.fog_enabled = true
	env.fog_light_color = Color(0.3, 0.3, 0.33)
	env.fog_density = 0.011
	env.fog_sky_affect = 0.25
	if volumetric_haze:
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = haze_density
		env.volumetric_fog_albedo = Color(0.75, 0.75, 0.8)
		env.volumetric_fog_length = 70.0
		env.volumetric_fog_anisotropy = 0.5
		env.volumetric_fog_ambient_inject = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# Overcast daylight raking in through the torn roof.
	var key := DirectionalLight3D.new()
	key.name = "Skylight"
	key.rotation_degrees = Vector3(-62.0, 24.0, 0.0)
	key.light_color = Color(0.78, 0.86, 1.0)
	key.light_energy = skylight_energy
	key.shadow_enabled = true
	key.shadow_blur = 1.4
	key.directional_shadow_max_distance = 70.0
	key.light_volumetric_fog_energy = 1.6
	add_child(key)

func _build_world() -> void:
	var root := Node3D.new()
	root.name = "ConductorCarWorld"
	add_child(root)
	var s: RefCounted = Shed.new()
	s.set("hw", SHED_HALF_WIDTH)
	s.set("z0", Z_MIN)
	s.set("z1", Z_MAX)
	s.set("eave", EAVE_H)
	s.set("ridge", RIDGE_H)
	s.set("door_w", DOOR_W)
	s.set("door_h", DOOR_H)
	s.set("layout_seed", shed_layout_seed)
	s.set("roof_hole_fraction", roof_hole_fraction)
	s.set("window_glass_visible", window_glass_visible)
	s.call("build", root)
	shed = s
	_build_lights(root)
	_build_steam(root)
	_build_sparks(root)
	_build_shafts(root)
	_build_embers(root)
	HiddenChest.spawn(self, Vector3(-8.6, 0.0, -20.5), 0.6, Rect2(-SHED_HALF_WIDTH + 2.6, Z_MIN + 3.0, (SHED_HALF_WIDTH - 2.6) * 2.0, (Z_MAX - 4.0) - (Z_MIN + 3.0))) # one hidden chest, random spot

## Hidden chest camouflage: the shed's concrete.
func _hidden_chest_material() -> Material:
	return (shed.get("M") as Dictionary).get("concrete") as Material if shed != null else null

func _build_lights(root: Node3D) -> void:
	for p in (shed.get("floor_lamps") as Array):
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.55, 0.14)
		l.light_energy = amber_lamp_energy
		l.omni_range = amber_lamp_range
		l.omni_attenuation = 1.3
		l.position = p
		root.add_child(l)
		_floor_lights.append(l)
	for p in (shed.get("pendant_lamps") as Array):
		var sp := SpotLight3D.new()
		sp.light_color = Color(1.0, 0.82, 0.58)
		sp.light_energy = 5.0
		sp.spot_range = 13.0
		sp.spot_angle = 48.0
		sp.spot_attenuation = 1.2
		sp.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		sp.position = p
		sp.light_volumetric_fog_energy = 2.0
		root.add_child(sp)
		_pendants.append(sp)

func _particle_ramp(cols: Array) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, cols[0])
	g.set_color(1, cols[cols.size() - 1])
	for i in range(1, cols.size() - 1):
		g.add_point(float(i) / float(cols.size() - 1), cols[i])
	return g

func _grow_curve(a: float, b: float) -> Curve:
	var cv := Curve.new()
	cv.add_point(Vector2(0.0, a))
	cv.add_point(Vector2(1.0, b))
	return cv

func _build_steam(root: Node3D) -> void:
	var ramp := _particle_ramp([Color(0.85, 0.86, 0.9, 0.0), Color(0.8, 0.82, 0.86, 0.15), Color(0.75, 0.77, 0.82, 0.0)])
	for sp in (shed.get("steam_points") as Array):
		var d: Dictionary = sp
		var k: float = d["strength"]
		var p := CPUParticles3D.new()
		p.amount = maxi(int(float(steam_amount) * k), 4)
		p.lifetime = 3.2
		p.preprocess = 3.0
		p.direction = d["dir"]
		p.spread = 14.0
		p.initial_velocity_min = 1.0 * k
		p.initial_velocity_max = 2.4 * k
		p.gravity = Vector3(0.0, 0.5, 0.0)
		p.color_ramp = ramp
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.4
		p.scale_amount_curve = _grow_curve(0.3, 2.2)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.4, 0.02, 0.6) if (d["dir"] as Vector3).y > 0.9 else Vector3(0.03, 0.03, 0.03)
		var qm := QuadMesh.new()
		qm.size = Vector2(1.3, 1.3)
		qm.material = Mats.sprite(false)
		p.mesh = qm
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.position = d["pos"]
		root.add_child(p)

func _build_sparks(root: Node3D) -> void:
	var ramp := _particle_ramp([Color(1.0, 0.97, 0.8, 1.0), Color(1.0, 0.6, 0.15, 1.0), Color(0.9, 0.2, 0.02, 0.0)])
	for pos in (shed.get("spark_points") as Array):
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.85
		p.amount = 36
		p.lifetime = 1.1
		p.local_coords = false
		p.direction = Vector3(0.0, -0.3, 0.0)
		p.spread = 80.0
		p.initial_velocity_min = 1.0
		p.initial_velocity_max = 5.5
		p.gravity = Vector3(0.0, -9.0, 0.0)
		p.color_ramp = ramp
		p.particle_flag_align_y = true
		var qm := QuadMesh.new()
		qm.size = Vector2(0.035, 0.22)
		qm.material = Mats.sprite(true, true)
		p.mesh = qm
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.position = pos
		root.add_child(p)
		var l := OmniLight3D.new()
		l.light_color = Color(0.75, 0.85, 1.0)
		l.light_energy = 0.0
		l.omni_range = 7.0
		l.position = pos
		root.add_child(l)
		_sparkers.append(p)
		_spark_lights.append(l)
		_spark_wait.append(randf_range(0.5, spark_interval))

## Dusty light shafts under the roof holes, leaning along the skylight.
func _build_shafts(root: Node3D) -> void:
	if light_shaft_strength <= 0.0:
		return
	var holes: Array = shed.get("roof_holes")
	var dir := (Basis.from_euler(Vector3(deg_to_rad(-62.0), deg_to_rad(24.0), 0.0)) * Vector3(0.0, 0.0, -1.0)).normalized()
	var mat := Mats.shaft(Color(0.72, 0.8, 0.95), light_shaft_strength)
	var step := maxi(holes.size() / 9, 1)
	for i in range(0, holes.size(), step):
		var top: Vector3 = holes[i]
		var length := top.y / maxf(-dir.y, 0.2)
		var mid := top + dir * length * 0.5
		for yaw in [0.0, PI * 0.5]:
			var mi := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(2.2, length)
			mi.mesh = qm
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Quad +Y runs back up the shaft, so UV.y = 0 sits at the roof.
			var y := -dir
			var x := Vector3(cos(float(yaw)), 0.0, sin(float(yaw)))
			x = (x - y * x.dot(y)).normalized()
			mi.transform = Transform3D(Basis(x, y, x.cross(y)), mid)
			root.add_child(mi)

## Embers and ash drifting through the whole shed.
func _build_embers(root: Node3D) -> void:
	var zc := (Z_MIN + Z_MAX) * 0.5
	var p := CPUParticles3D.new()
	p.amount = 90
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(SHED_HALF_WIDTH - 1.0, 0.2, (Z_MAX - Z_MIN) * 0.5 - 1.0)
	p.position = Vector3(0.0, 0.4, zc)
	p.direction = Vector3(0.2, 1.0, 0.1)
	p.spread = 25.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.1
	p.gravity = Vector3(0.0, 0.05, 0.0)
	p.color_ramp = _particle_ramp([Color(1.0, 0.6, 0.15, 0.0), Color(1.0, 0.5, 0.1, 0.9), Color(0.8, 0.2, 0.03, 0.0)])
	var qm := QuadMesh.new()
	qm.size = Vector2(0.05, 0.05)
	qm.material = Mats.sprite(true)
	p.mesh = qm
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)

# ---------------------------------------------------------------- exit

func _build_exit() -> void:
	var ex := Node3D.new()
	ex.name = "ExitBulkhead"
	ex.position = Vector3(0.0, 0.0, EXIT_Z + 1.2)
	add_child(ex)
	var M: Dictionary = shed.get("M")
	# Two riveted shed-door leaves that slide apart into the wall when the boss is down.
	for sx in [-1.0, 1.0]:
		var side: float = sx
		var leaf := Node3D.new()
		leaf.position = Vector3(side * DOOR_W * 0.25, 0.0, 0.0)
		ex.add_child(leaf)
		var k: RefCounted = Kit.new()
		var w := DOOR_W * 0.5
		k.call("bevel_box", M["door"], Vector3(0.0, DOOR_H * 0.5, 0.0), Vector3(w - 0.02, DOOR_H, 0.16), 0.03)
		for gy in [0.25, DOOR_H * 0.5, DOOR_H - 0.25]:
			k.call("box", M["frame"], Vector3(0.0, float(gy), 0.1), Vector3(w - 0.1, 0.16, 0.06), 0.02)
		k.call("beam", M["frame"], Vector3(-w * 0.5 + 0.1, 0.35, 0.11), Vector3(w * 0.5 - 0.1, DOOR_H * 0.5 - 0.1, 0.11), 0.1, 0.05, 0.01, Vector3(0.0, 0.0, 1.0))
		k.call("beam", M["frame"], Vector3(-w * 0.5 + 0.1, DOOR_H - 0.35, 0.11), Vector3(w * 0.5 - 0.1, DOOR_H * 0.5 + 0.1, 0.11), 0.1, 0.05, 0.01, Vector3(0.0, 0.0, 1.0))
		k.call("box", M["hazard"], Vector3(-side * (w * 0.5 - 0.16), DOOR_H * 0.5, 0.1), Vector3(0.26, DOOR_H - 0.3, 0.04))
		var strip := _std(Color(0.2, 0.02, 0.01), 0.3, 0.0)
		strip.emission_enabled = true
		strip.emission = Color(1.0, 0.12, 0.05)
		strip.emission_energy_multiplier = 2.2
		k.call("box", strip, Vector3(-side * (w * 0.5 - 0.36), DOOR_H * 0.5, 0.125), Vector3(0.05, DOOR_H - 0.9, 0.02))
		exit_lamps.append(strip)
		k.call("commit", leaf, "LeafGeo")
		exit_doors.append(leaf)
	var title := Label3D.new()
	title.position = Vector3(0.0, DOOR_H + 1.55, 0.3)
	title.pixel_size = 0.0075
	title.modulate = Color(1.9, 0.6, 1.7)
	title.outline_modulate = Color(0.35, 0.15, 0.6)
	title.text = "EXIT"
	title.font_size = 124
	title.outline_size = 14
	if project_font != null:
		title.font = project_font
	ex.add_child(title)
	exit_sub_label = Label3D.new()
	exit_sub_label.position = Vector3(0.0, DOOR_H + 0.86, 0.36)
	exit_sub_label.pixel_size = 0.005
	exit_sub_label.modulate = Color(0.32, 1.85, 2.25)
	exit_sub_label.text = "LOCKED // BOSS"
	exit_sub_label.font_size = 44
	if project_font != null:
		exit_sub_label.font = project_font
	ex.add_child(exit_sub_label)
	exit_trigger = Area3D.new()
	exit_trigger.position = Vector3(0.0, 1.9, EXIT_Z + 0.5)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(DOOR_W - 0.6, 3.8, 1.6)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(DOOR_W + 0.2, DOOR_H, 0.5)
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = Vector3(0.0, DOOR_H * 0.5, EXIT_Z + 1.2)
	add_child(exit_blocker)

func _unlock_exit() -> void:
	exit_locked = false
	if exit_blocker != null:
		exit_blocker.queue_free()
		exit_blocker = null
	for i in exit_doors.size():
		var d := exit_doors[i]
		var dir := -1.0 if d.position.x < 0.0 else 1.0
		create_tween().tween_property(d, "position:x", d.position.x + dir * (DOOR_W * 0.5 - 0.1), 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for m in exit_lamps:
		m.emission = Color(0.2, 1.0, 0.45)
	if exit_sub_label != null:
		exit_sub_label.text = "NEXT CAR" if _resolve_next_level_path() != "" else "RETURN TO STATION"
	_set_prompt("WALK INTO THE EXIT")
	_show_banner("EXIT UNLOCKED")

# ---------------------------------------------------------------- boss

func _spawn_boss() -> void:
	boss = BossScript.new()
	boss.name = "enemy_conductor_engine"
	var body_half := 5.7 * cindermaw_scale
	var settings := {
		"player": player, "enemy_element": conductor_boss_element, "max_hp": cindermaw_max_hp, "model_scale": cindermaw_scale,
		"engine_number": boss_engine_number, "engine_name": boss_engine_name,
		"move_speed": boss_move_speed, "turn_speed": boss_turn_speed, "wake_distance": boss_wake_distance,
		"preferred_distance": boss_preferred_distance,
		"windup_time": boss_windup_time / maxf(charge_speed_multiplier, 0.1),
		"pace_time_min": boss_pace_time_min, "pace_time_max": boss_pace_time_max, "recover_time": boss_recover_time,
		"enrage_hp_fraction": cindermaw_enrage_hp_threshold,
		"claw_radius": claw_slam_radius, "claw_fraction": claw_slam_damage,
		"stomp_radius": leg_stomp_radius, "stomp_fraction": leg_stomp_damage, "stomp_wave_radius": leg_stomp_shockwave_radius,
		"stomp_wave_speed": leg_stomp_wave_speed, "wave_fraction": leg_stomp_wave_damage,
		"breath_range": furnace_breath_range, "breath_half_angle_deg": furnace_breath_half_angle_degrees,
		"breath_duration": furnace_breath_duration, "breath_turn_speed": furnace_breath_turn_speed,
		"breath_fraction": furnace_breath_damage, "breath_tick": furnace_breath_tick,
		"charge_speed": rail_charge_speed, "charge_fraction": rail_charge_damage, "charge_lane_half_width": rail_charge_lane_half_width,
		"bounds_x": 5.5, "bounds_z_min": Z_MIN + 2.2 + body_half, "bounds_z_max": Z_MAX - 4.2 - body_half,
		"arena_rect": Rect2(-SHED_HALF_WIDTH + 1.6, Z_MIN + 1.0, (SHED_HALF_WIDTH - 1.6) * 2.0, (Z_MAX - 2.5) - (Z_MIN + 1.0)),
		"limb_rect": Rect2(-SHED_HALF_WIDTH + 0.8, Z_MIN + 0.8, (SHED_HALF_WIDTH - 0.8) * 2.0, (Z_MAX - Z_MIN) - 1.6),
		"light_shadows": boss_fire_casts_shadows,
	}
	for key in settings:
		boss.set(key, settings[key])
	for k: String in CINDERMAW_MOVESET_VARS:
		boss.set(k, get(k))
	boss.set("relic_drop_count", conductor_boss_relic_drop_count)
	var lanes: Array[float] = []
	lanes.assign(Shed.TRACK_X)
	boss.set("lanes", lanes)
	boss.position = boss_start
	add_child(boss)
	boss.connect("defeated", _on_boss_defeated)
	boss.connect("hit_player", _on_boss_hit_player)
	boss.connect("hp_changed", _on_boss_hp_changed)
	boss.connect("attack_started", _on_boss_attack_started)
	boss.connect("awakened", _on_boss_awakened)
	boss.connect("enraged", _on_boss_enraged)
	BossMusic.play()

## Entrance cutscene, rupture phase and the arena's valves / hopper / live rails / coal beds (conductor_cinematics.gd).
func _setup_cinematics() -> void:
	if boss == null or player == null:
		return
	cinematics = Cinematics.new()
	cinematics.name = "ConductorCinematics"
	for v: String in Cinematics.TUNABLES:
		cinematics.set(v, get(v))
	add_child(cinematics)
	cinematics.call("setup", self, {"hw": SHED_HALF_WIDTH, "z0": Z_MIN, "z1": Z_MAX, "eave": EAVE_H, "ridge": RIDGE_H, "boss_start": boss_start})
	cinematics.call("start_intro")

func _on_boss_hp_changed(hp: float, max_hp: float) -> void:
	var f := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	if boss_bar_fill != null:
		boss_bar_fill.anchor_right = f
	if boss_bar_trail != null:
		var tw := create_tween()
		tw.tween_interval(0.25)
		tw.tween_property(boss_bar_trail, "anchor_right", f, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _on_boss_attack_started(attack_name: String, dodge_tip: String = "") -> void:
	if CheatState.show_attack_hints(): # boss attack captions: tutorial only unless the ATTACK HINTS cheat is on
		_set_prompt("%s // %s" % [attack_name, dodge_tip if dodge_tip != "" else "DODGE: SHIFT-SPRINT OR JUMP"])

func _on_boss_awakened() -> void:
	_show_banner(CheatState.display_name("THE CONDUCTOR") + " AWAKENS")

func _on_boss_enraged() -> void:
	_show_banner("THE BOILER IS OVERHEATING")
	if boss_name_label != null:
		boss_name_label.add_theme_color_override("font_color", Color(1.0, 0.5, 0.3))

func _on_boss_hit_player(_src: Node3D, fraction: float) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	# Fire attacks deal the element multiplier against the player's element (Fire > Earth = 1.5x).
	var mult := Elements.get_multiplier(conductor_boss_element, Elements.starting_weapon_element)
	var dmg := PlayerHealth.max_health * boss_attack_damage_fraction * fraction * mult
	if not PlayerHealth.damage(dmg):
		return
	_show_banner("HIT // -%d HP" % int(round(dmg)))
	var away := player.global_position - (boss.call("get_hit_center") as Vector3)
	away.y = 0.0
	var knock := float(boss.get("last_hit_knockback")) if boss.get("last_hit_knockback") != null else 0.0
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * (knock if knock > 0.0 else 7.0) # Claw Slam / Leg Shot / Rail Charge stagger harder
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

func _on_boss_defeated(b: Node3D) -> void:
	BossMusic.stop()
	_show_banner(CheatState.display_name("THE CONDUCTOR") + " DEFEATED")
	if boss_bar_box != null:
		boss_bar_box.visible = false
	_spawn_chip_reward(b.global_position + Vector3(0.0, 1.0, 0.0))
	_unlock_exit()

func _spawn_chip_reward(origin: Vector3) -> void:
	var lo := maxi(mini(conductor_boss_chip_reward_min, conductor_boss_chip_reward_max), 0)
	var hi := maxi(conductor_boss_chip_reward_min, conductor_boss_chip_reward_max)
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

func _skew_panel(col: Color, border: Color = Color(0, 0, 0, 0), border_w: int = 0) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.skew = Vector2(0.55, 0.0)
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.anti_aliasing = true
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "ConductorHUD"
	hud.layer = 6
	add_child(hud)
	entry_flash = ColorRect.new()
	entry_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	entry_flash.color = Color(0, 0, 0, 0)
	entry_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(entry_flash)
	# Boss bar: wide, top centre, clear of the top-right AGE / DATA CHIPS counters. Slanted red bar in a steel frame with
	# the name above it and a short heat gauge strip below, as in the concept.
	boss_bar_box = Control.new()
	boss_bar_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_bar_box.offset_left = -330.0
	boss_bar_box.offset_right = 330.0
	boss_bar_box.offset_top = 16.0
	boss_bar_box.offset_bottom = 96.0
	boss_bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.modulate.a = 0.0
	hud.add_child(boss_bar_box)
	boss_name_label = Label.new()
	boss_name_label.text = CheatState.display_name(boss_title)
	boss_name_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	boss_name_label.offset_bottom = 36.0
	_style_label(boss_name_label, 26, Color(1.0, 0.93, 0.86), Color(0.2, 0.04, 0.02))
	boss_bar_box.add_child(boss_name_label)
	var frame := _skew_panel(Color(0.05, 0.03, 0.035, 0.92), Color(0.62, 0.66, 0.72, 0.95), 2)
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_top = 40.0
	frame.offset_bottom = -22.0
	boss_bar_box.add_child(frame)
	var back := Control.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.offset_top = 44.0
	back.offset_left = 8.0
	back.offset_right = -8.0
	back.offset_bottom = -26.0
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.add_child(back)
	boss_bar_trail = _skew_panel(Color(1.0, 0.9, 0.75, 0.9))
	boss_bar_trail.anchor_right = 1.0
	boss_bar_trail.anchor_bottom = 1.0
	back.add_child(boss_bar_trail)
	boss_bar_fill = _skew_panel(Color(0.92, 0.13, 0.1))
	boss_bar_fill.anchor_right = 1.0
	boss_bar_fill.anchor_bottom = 1.0
	back.add_child(boss_bar_fill)
	var shine := _skew_panel(Color(1.0, 0.55, 0.45, 0.45))
	shine.anchor_right = 1.0
	shine.anchor_bottom = 0.34
	boss_bar_fill.add_child(shine)
	var gauge := _skew_panel(Color(0.05, 0.03, 0.035, 0.92), Color(0.62, 0.66, 0.72, 0.95), 2)
	gauge.set_anchors_preset(Control.PRESET_FULL_RECT)
	gauge.offset_top = 62.0
	gauge.offset_bottom = -6.0
	gauge.offset_left = 190.0
	gauge.offset_right = -190.0
	boss_bar_box.add_child(gauge)
	var gauge_fill := _skew_panel(Color(1.0, 0.36, 0.3))
	gauge_fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	gauge_fill.offset_top = 3.0
	gauge_fill.offset_bottom = -3.0
	gauge_fill.offset_left = 6.0
	gauge_fill.offset_right = -6.0
	gauge.add_child(gauge_fill)
	prompt_label = _make_label(-230.0, -170.0, 26, Color(1.0, 0.75, 0.4), Color(0.12, 0.05, 0.02), Control.PRESET_CENTER_BOTTOM)
	banner_label = _make_label(-180.0, -120.0, 38, Color(1.0, 0.85, 0.6), Color(0.25, 0.1, 0.05), Control.PRESET_CENTER)
	banner_label.modulate.a = 0.0
	hit_label = _make_label(-80.0, -30.0, 34, Color(1.0, 0.85, 0.4), Color(0.2, 0.05, 0.0), Control.PRESET_CENTER)
	hit_label.text = "HIT"
	hit_label.offset_left = -100.0
	hit_label.offset_right = 100.0
	hit_label.modulate.a = 0.0
	complete_label = _make_label(-36.0, 36.0, 34, Color(0.9, 1.0, 0.95), Color(0.24, 0.94, 1.0), Control.PRESET_CENTER)
	complete_label.text = "AREA COMPLETE // RETURNING TO STATION" if _resolve_next_level_path() == "" else "AREA COMPLETE // NEXT CAR"
	complete_label.visible = false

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

# ---------------------------------------------------------------- exit flow

func _process(delta: float) -> void:
	_update_ambience(delta)
	if player == null or is_exiting or exit_locked or PlayerHealth.is_dead:
		return
	if exit_trigger != null and exit_trigger.overlaps_body(player):
		_complete_car()

## Flickering beacons and pendants, and the snapped cables spitting sparks.
func _update_ambience(delta: float) -> void:
	_fx_clock += delta
	for i in _floor_lights.size():
		_floor_lights[i].light_energy = amber_lamp_energy * (0.82 + 0.18 * sin(_fx_clock * 3.1 + float(i) * 1.7))
	for i in _pendants.size():
		var f := sin(_fx_clock * (11.0 + float(i) * 3.0)) * sin(_fx_clock * 2.3 + float(i))
		_pendants[i].light_energy = 5.0 * (1.0 if f > -0.55 else 0.25)
	for i in _sparkers.size():
		_spark_lights[i].light_energy = move_toward(_spark_lights[i].light_energy, 0.0, delta * 14.0)
		_spark_wait[i] -= delta
		if _spark_wait[i] <= 0.0:
			_spark_wait[i] = maxf(spark_interval, 0.3) * randf_range(0.4, 1.6)
			_sparkers[i].restart()
			_spark_lights[i].light_energy = 3.5

func _complete_car() -> void:
	is_exiting = true
	complete_label.visible = false  # AREA COMPLETE text removed
	if player.has_method("set_controls_enabled"):
		player.call("set_controls_enabled", false, false)
	if _resolve_next_level_path() == "":
		Engine.set_meta("infinity_train_return_to_hub", true)
	entry_flash.color = Color(1.0, 0.9, 0.75, 0.0)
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
	next_slash_time_msec = now + int(maxf(blade_attack_cooldown, 0.05) * 1000.0)
	player.call("face_camera_forward")
	var spd := maxf(blade_anim_speed, 0.05)
	if blade_anim_names.size() > 0:
		player.call("play_action_clip", StringName(blade_anim_names[combo_index % blade_anim_names.size()]), spd)
	combo_index += 1
	BladeSfx.play_slash(self)
	_spawn_slash_arc(float(player.get("slash_direction")))
	get_tree().create_timer(maxf(blade_hit_delay, 0.0) / spd).timeout.connect(_resolve_slash_hits)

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
		var to: Vector3 = (t.call("get_hit_center") as Vector3) - origin
		if absf(to.y) > 1.8:
			continue
		var flat := Vector3(to.x, 0.0, to.z)
		var dist := flat.length()
		if dist - 0.4 > blade_reach:
			continue
		if dist > 0.9 and flat.normalized().dot(facing) < cos_limit:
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
	if not GKit.enabled(c):
		return
	var env: Environment = null
	for n in find_children("*", "WorldEnvironment", false, false):
		env = (n as WorldEnvironment).environment
	var key := get_node_or_null("Skylight") as DirectionalLight3D
	var root := get_node_or_null("ConductorCarWorld") as Node3D
	if env != null:
		# Warm amber hangar grade: ember shadows, pale smoky highlights; bloom capped so telegraph cues stay crisp.
		GKit.apply_world(self, c, env, key, {"brightness": 1.02, "contrast": 1.07, "saturation": 1.06,
			"shadow": Color(1.08, 0.96, 0.86), "high": Color(1.02, 1.0, 0.97), "god_ray": 1.4, "glow_cap": 6.0})
	if root != null:
		GKit.dress_meshes(self, c, root, PackedStringArray(["Boss", "Cinematics"]), gp_pbr_materials)
		GKit.cap_shadowed_lights(c, root)
		# Rust-coloured rubble and slag lumps on the decorative floor, kept clear of the rails, the boss lanes and the exit.
		var mesh := GKit.blob_mesh(77, 0.5, 0.45, 0.55)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.2, 0.17, 0.15)
		mat.roughness = 0.92
		mat.metallic = 0.2
		var lanes: Array = Shed.TRACK_X
		var keep := func(p: Vector3) -> bool:
			if p.z < Z_MIN + 3.5 or p.z > Z_MAX - 2.0:
				return false
			for lx in lanes:
				if absf(p.x - float(lx)) < 1.5:
					return false
			return true
		GKit.scatter(root, c, mesh, mat, Rect2(-SHED_HALF_WIDTH + 1.0, Z_MIN + 3.0, SHED_HALF_WIDTH * 2.0 - 2.0, Z_MAX - Z_MIN - 5.0),
			gp_rubble_count, 1313, 4.0, 10.0, Vector2(0.07, 0.2), keep, false, 0.3)
	# Ash flakes and heat shimmer motes drifting through the shed; low contrast so the boss and its cues read clearly.
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPAshFlakes", "amount": 130, "extents": Vector3(10, 4.5, 11), "lifetime": 9.0,
			"color": Color(0.85, 0.7, 0.55, 0.28), "size": 0.04, "velocity": Vector3(0.1, 0.12, 0.0), "turbulence": 0.4, "range": 40.0})
	# Enemy: weathered iron locomotive with an ember rim and a sparse ember accent.
	if boss != null:
		GKit.apply_enemy_look(boss, c, "enemy_armor", Color(1.0, 0.55, 0.2), {"kind": "embers", "color": Color(1.0, 0.5, 0.15)})
