extends "res://scripts/car_base.gd"
## Pirate Map / Multi-Island Car (island_car_1). Element: Water.
## An open cyber-pirate archipelago: Wreck Beach, the Corsair Camp and Treasure Cove, joined by rope-and-plank bridges over a clear lagoon.
## Space Nomad sails in on the moored galleon (pirate_ship.gd) and fights Mixamo-animated pirates and techno crabs on the deck and islands;
## a Lagoon Serpent lurks in every channel. All are Water element (Fire > Earth, Earth > Water, Water > Fire). Clearing the lagoon summons
## the cyborg Pirate Captain on the ship; EXIT (the temple gate on the last island) unlocks when he dies.
## Scenery is built by pirate_world.gd / pirate_terrain.gd / pirate_flora.gd / pirate_props.gd from the textures in assets/pirate/.
## Main dials: the "Pirate Map" group below. Optional model files (front +Z, feet at y=0) still override the built-in looks:
## res://assets/enemies/tide_crab.glb, lagoon_serpent.glb, pirate_captain.glb, assets/props/pirate_ship.glb

const PirateShipScript := preload("res://scripts/pirate_ship.gd")
const PirateBossScript := preload("res://scripts/pirate_boss.gd")
## Pirate Boss Moveset exports pushed into pirate_boss.gd by name.
const PIRATE_MOVESET_VARS := ["auto_bind_best_available_animations", "show_attack_destination_indicators", "pirate_tracking_turn_rate", "track_lock_lead", "pirate_flurry_swings_per_set", "pirate_flurry_repeat_count", "pirate_flurry_swing_interval", "pirate_flurry_cycle_pause", "pirate_flurry_reach", "pirate_flurry_hit_fraction", "pirate_flurry_advance_speed", "pirate_rage_hp_threshold", "pirate_rage_recovery_multiplier", "pirate_arc_speed", "pirate_arc_range", "pirate_arc_fraction", "harpoon_speed", "harpoon_range", "harpoon_reel_speed", "harpoon_fraction", "slam_leap_air_time", "slam_impact_radius", "shockwave_speed", "canister_flight_time", "hazard_radius", "hazard_time", "hazard_tick", "hazard_fraction"]
const CheatState := preload("res://scripts/cheats.gd")
const GKit := preload("res://scripts/graphics_kit/graphics_kit.gd")
const IslandEnemyScript := preload("res://scripts/island_enemy.gd")
const CrewScript := preload("res://scripts/pirate_crew_enemy.gd")
const World := preload("res://scripts/pirate_world.gd")
const PirateCinematics := preload("res://scripts/pirate_boss_cinematics.gd")

@export_group("Pirate Map")
## Optional BlendSwap key for the asset fetcher (scripts/tools/blendswap_fetch.gd). Leave it EMPTY here: the fetcher also reads the
## BLENDSWAP_API_KEY environment variable and "Local Config/blendswap.env" next to the project folder, so the key never lands in a scene
## or script. The game itself never goes online.
@export var blendswap_api_key: String = ""
## Size of the whole playspace: islands, channels, bridges (1.0 = 72 m islands).
@export_range(0.5, 2.0, 0.05) var pirate_map_scale: float = 1.0
## Height of the sea surface (m). The beaches slope through it; ground level on the islands is 0.
@export_range(-0.5, 0.1, 0.01) var water_level_height: float = -0.12
## Pirates + techno crabs, shared out over the islands and the ship's deck (Lagoon Serpents and the boss come on top).
@export_range(4, 60) var enemy_spawn_count: int = 18
## Hit points of the cyborg Pirate Captain. He appears on the ship after the lagoon is cleared; EXIT stays locked until he dies.
@export var boss_hp: float = 45.0
## Old single payout; unused since Dec 15 (see pirate_boss_chip_reward_min / max under Pirate Boss Moveset).
@export_range(0, 500) var boss_chip_reward: int = 40
@export_group("Islands")
## Number of distinct islands along the car (3 or more).
@export_range(3, 5) var island_count: int = 3
## Share of enemy_spawn_count that are techno crabs; the rest are pirates.
@export_range(0.0, 1.0, 0.05) var crab_share: float = 0.35
## Share of enemy_spawn_count posted on the ship's deck.
@export_range(0.0, 0.5, 0.05) var deck_crew_share: float = 0.2
## Hits a Tide Crab takes (blade_damage 1.0 per slash).
@export var enemy_hp: float = 3.0
@export var serpent_hp_multiplier: float = 1.5
@export var crab_move_speed: float = 2.8
@export_group("Pirate Crew")
## Hits a pirate takes (blade_damage 1.0 per slash).
@export var pirate_hp: float = 4.0
@export var pirate_move_speed: float = 3.6
## Damage of a cutlass / axe hit, before the element multiplier, as a multiple of a normal enemy hit.
@export var pirate_damage_fraction: float = 1.0
## Damage and speed (m/s) of a gunner's slow plasma shot; the glowing muzzle telegraphs it.
@export var pirate_shot_damage: float = 9.0
@export var pirate_shot_speed: float = 9.0
@export_group("Pirate Ship")
## Moored cyberpunk pirate galleon (pirate_ship_1) in the first channel. 1.0 = about 16 m long; 0 hides it (and the deck spawn).
@export_range(0.0, 6.0, 0.05) var pirate_ship_3d_scale: float = 3.0
## Where Space Nomad spawns, in ship-local metres (multiplied by pirate_ship_3d_scale): x = port/starboard, y = deck height, z = bow(-)/stern(+).
@export var ship_spawn_offset: Vector3 = Vector3(0.7, 1.6, 1.3)
@export_group("Intro Cutscene")
## Plays the galleon-sails-in mini cutscene when the car starts (skip with Jump / Enter / Escape).
@export var intro_cutscene_enabled: bool = true
## Total length in seconds (sailing + camera shots + blend back to the player camera).
@export_range(4.0, 30.0, 0.5) var intro_cutscene_duration: float = 13.0
@export_group("Pirate Boss")
@export_enum("Fire", "Water", "Earth") var pirate_boss_element: String = "Water"
## Cutlass Charge dash speed (m/s).
@export var pirate_boss_charge_speed: float = 15.0
## Radius (m) of the Deck Slam shockwave and its ground telegraph.
@export var pirate_slam_radius: float = 5.0
## Telegraph speed-up shared with the other bosses (1.5 = telegraphs are 1.5x shorter).
@export var charge_speed_multiplier: float = 1.5
@export var pirate_boss_charge_time: float = 1.0
## Each boss hit deals this fraction of max health (before the element multiplier).
@export_range(0.01, 1.0, 0.01) var pirate_boss_attack_damage_fraction: float = 0.2
@export var pirate_boss_3d_scale: float = 2.6
@export_group("Pirate Boss Moveset")
## Bind the captain's Mixamo clips (stance, slash in/out/down, aim, shoot, leap, run) to each state by name.
@export var auto_bind_best_available_animations: bool = true
## Floor lines / circles showing where his attacks go. Off = read his stance, blade gleam, eye and sound.
@export var show_attack_destination_indicators: bool = false
## Degrees per second he turns to follow Space Nomad before each attack.
@export_range(30.0, 900.0, 5.0) var pirate_tracking_turn_rate: float = 280.0
## Seconds before an attack starts when he stops turning (0 = tracks right up to it).
@export_range(0.0, 0.6, 0.01) var track_lock_lead: float = 0.1
## Cutlass Flurry: quick swings per set.
@export_range(1, 10) var pirate_flurry_swings_per_set: int = 5
## Cutlass Flurry: sets per flurry.
@export_range(1, 6) var pirate_flurry_repeat_count: int = 3
## Seconds per swing.
@export_range(0.1, 0.8, 0.01) var pirate_flurry_swing_interval: float = 0.22
## Pause between sets while he re-tracks Space Nomad.
@export_range(0.1, 2.0, 0.05) var pirate_flurry_cycle_pause: float = 0.45
## Reach of a flurry swing (m).
@export_range(1.0, 6.0, 0.1) var pirate_flurry_reach: float = 2.7
## Damage of one flurry swing, as a fraction of a full boss hit.
@export_range(0.05, 1.0, 0.05) var pirate_flurry_hit_fraction: float = 0.25
## m/s he presses forward while swinging.
@export_range(0.0, 8.0, 0.1) var pirate_flurry_advance_speed: float = 2.6
## Below this health fraction: faster recovery and an energy arc on the last swing of each set.
@export_range(0.05, 1.0, 0.05) var pirate_rage_hp_threshold: float = 0.5
## Recovery time multiplier in rage.
@export_range(0.2, 1.0, 0.05) var pirate_rage_recovery_multiplier: float = 0.75
## Rage energy arc speed (m/s).
@export_range(4.0, 40.0, 0.5) var pirate_arc_speed: float = 14.0
## Rage energy arc range (m).
@export_range(3.0, 40.0, 0.5) var pirate_arc_range: float = 13.0
## Rage energy arc damage, as a fraction of a full boss hit.
@export_range(0.05, 2.0, 0.05) var pirate_arc_fraction: float = 0.5
## Harpoon flight speed (m/s).
@export_range(6.0, 60.0, 1.0) var harpoon_speed: float = 24.0
## Harpoon range (m).
@export_range(5.0, 40.0, 0.5) var harpoon_range: float = 20.0
## How fast a caught Space Nomad is reeled in (m/s).
@export_range(2.0, 30.0, 0.5) var harpoon_reel_speed: float = 10.0
## Harpoon hit damage (the follow-up cutlass strike is a full hit).
@export_range(0.0, 1.0, 0.05) var harpoon_fraction: float = 0.25
## Peg-Leg Slam: seconds in the air; the landing follows Space Nomad until just before touchdown.
@export_range(0.3, 2.0, 0.05) var slam_leap_air_time: float = 0.75
## Peg-Leg Slam direct impact radius (m). The shockwave ring then runs out to 2.2 x pirate_slam_radius.
@export_range(1.0, 6.0, 0.1) var slam_impact_radius: float = 2.6
## Shockwave ring speed (m/s). Roll through it.
@export_range(3.0, 30.0, 0.5) var shockwave_speed: float = 10.0
## Hazard Toss: canister flight time; it leads Space Nomad's movement.
@export_range(0.3, 2.5, 0.05) var canister_flight_time: float = 0.9
## Plasma pool radius (m).
@export_range(0.5, 6.0, 0.1) var hazard_radius: float = 2.6
## Seconds the plasma pool burns.
@export_range(0.5, 15.0, 0.5) var hazard_time: float = 5.0
## Seconds between plasma pool hits.
@export_range(0.2, 3.0, 0.05) var hazard_tick: float = 0.6
## Plasma pool hit damage, as a fraction of a full boss hit.
@export_range(0.0, 1.0, 0.05) var hazard_fraction: float = 0.25
## Relics of the Cyborg Pirate Captain's set dropped on defeat (relics_live.gd; goes to the Relics Slot on pickup).
@export_range(0, 5) var pirate_boss_relic_drop_count: int = 1
## Data Chips paid out when he dies (random between min and max). Replaces boss_chip_reward.
@export_range(0, 500) var pirate_boss_chip_reward_min: int = 35
@export_range(0, 500) var pirate_boss_chip_reward_max: int = 45
@export_group("Boss Cinematics")
## When the Captain spawns, Space Nomad is put at the fight start in the Corsair Camp clearing (fight_start_distance from its centre).
@export var teleport_player_to_fight: bool = true
@export var fight_start_distance: float = 8.0
## Entrance cutscene: he bellows on the deck, leaps the channel, lands and roars under a name card. Skip: Space / Enter / Escape.
@export var boss_intro_cinematic_enabled: bool = true
@export var boss_intro_deck_time: float = 2.8
@export var boss_intro_landing_hold: float = 4.2
@export var boss_intro_title: String = "CYBORG PIRATE CAPTAIN"
@export var boss_intro_subtitle: String = "SCOURGE OF THE NEON LAGOON"
@export_range(40.0, 160.0, 1.0) var cutscene_letterbox_height: float = 86.0
@export_group("Wave Barrier")
## During the boss fight a ring of high waves stands off the fight island's shore. Entering it throws Space Nomad back to the
## beach and costs wave_barrier_damage HP. wave_barrier_offset = how far past the shoreline you can wade (m).
@export var wave_barrier_enabled: bool = true
@export var wave_barrier_damage: float = 5.0
@export var wave_barrier_offset: float = 1.5
@export var wave_barrier_height: float = 6.5
@export var wave_barrier_push_time: float = 0.55
## Wave wall / surge opacity (1 = solid) and murkiness (0 = clear teal, 1 = dark grey-green).
@export_range(0.3, 1.0, 0.01) var wave_opacity: float = 0.97
@export_range(0.0, 1.0, 0.01) var wave_murk: float = 0.8
## Breaking waves: while the barrier stands, swells roll out of the wave wall and crash on the fight island's beach (looks and
## sound only: no damage, no push). Interval = seconds between breakers somewhere round the island, height = crest (m), speed =
## roll-in (m/s), arc = width of one breaker (degrees of shoreline), wash reach = how far the foam runs up the sand (m).
@export var crashing_waves_enabled: bool = true
@export_range(0.2, 8.0, 0.1) var crashing_wave_interval: float = 1.0
@export_range(1.0, 8.0, 0.1) var crashing_wave_height: float = 4.0
@export_range(1.0, 10.0, 0.1) var crashing_wave_speed: float = 3.8
@export_range(15.0, 120.0, 1.0) var crashing_wave_arc_degrees: float = 56.0
@export_range(1.0, 12.0, 0.1) var crashing_wave_wash_reach: float = 6.0
@export_range(-40.0, 6.0, 0.5) var crashing_wave_volume_db: float = -12.0
## Swept away: a wave that catches Space Nomad (a breaker coming down on the beach, or a tide surge) carries them, riding in it,
## to the far side of the boss arena. Rolling through the wave dodges it. Speed = the run a breaker sends across the island (m/s;
## a surge keeps surge_speed), arena fraction = how far past the arena's centre they are set down (share of its half width),
## wave height / ride height (m), release speed = how fast they are let go (m/s). Off = breakers pass harmlessly, surges only shove.
@export var wave_carry_enabled: bool = true
@export_range(4.0, 30.0, 0.5) var wave_carry_speed: float = 13.0
@export_range(0.1, 1.0, 0.01) var wave_carry_arena_fraction: float = 0.85
@export_range(0.8, 5.0, 0.1) var wave_carry_wave_height: float = 2.8
@export_range(0.0, 3.0, 0.05) var wave_carry_ride_height: float = 0.9
@export_range(0.0, 15.0, 0.5) var wave_carry_release_speed: float = 5.0
@export_group("Tide Phase")
## Phase 2 at pirate_rage_hp_threshold: broadside cutscene, shells leave burning ground, then sea surges cross the clearing.
@export var tide_phase_enabled: bool = true
@export var tide_cutscene_duration: float = 5.6
@export var tide_banner: String = "BROADSIDE // THE TIDE TURNS"
@export_range(1, 12) var broadside_shell_count: int = 5
@export var fire_patch_radius: float = 2.2
@export var fire_patch_lifetime: float = 14.0
## Burn damage per fire_tick seconds while standing in a fire (fraction of max HP).
@export_range(0.0, 0.5, 0.01) var fire_damage_fraction: float = 0.04
@export var fire_tick: float = 0.6
## Seconds between sea surges (0 = none). A surge carries you off (see wave_carry_enabled; with that off it shoves at
## surge_push_speed) unless you jump it or roll through; it douses fires.
@export var surge_interval: float = 7.0
@export var surge_speed: float = 10.0
@export var surge_push_speed: float = 13.0
@export var surge_height: float = 1.5
@export var surge_warn_time: float = 1.4
## Lit powder kegs each surge carries in; they blow keg_fuse_time after grounding (keg_damage_fraction of max HP in keg_blast_radius).
@export_range(0, 6) var surge_keg_count: int = 2
@export var keg_fuse_time: float = 2.4
@export var keg_blast_radius: float = 3.2
@export_range(0.0, 0.5, 0.01) var keg_damage_fraction: float = 0.1
@export_group("Crab Bubbles")
## Seconds between a Tide Crab's bubble shots (0 = crabs never shoot).
@export var crab_bubble_interval: float = 4.0
@export var crab_bubble_damage: float = 8.0
## Slow projectile speed (m/s); the telegraph gives you time to sidestep or slash.
@export var crab_bubble_speed: float = 3.6
@export var crab_bubble_range: float = 11.0
## Seconds the crab flashes and lifts its claws before firing.
@export var crab_bubble_telegraph: float = 0.8
@export_group("Lagoon Serpent")
## Distance at which a Lagoon Serpent notices you and rises.
@export var serpent_range: float = 7.0
## Element tag of the lagoon enemies (Fire / Water / Earth).
@export_enum("Fire", "Water", "Earth") var island_enemy_element: String = "Water"
@export_group("Exit Light")
## Colour of the curtain of light that fills the temple arch once EXIT unlocks (its middle burns toward white).
@export var exit_light_color: Color = Color(0.35, 1.0, 0.95)
## How bright the curtain glows (also scales the light it throws on the stairs).
@export_range(0.5, 8.0, 0.1) var exit_light_brightness: float = 2.6
## Seconds the light takes to pour up the arch from the floor when EXIT unlocks.
@export_range(0.2, 6.0, 0.1) var exit_light_fade_in: float = 1.8

@export_group("Graphics Pass")
## Visual-only graphics pass (graphics_kit.gd): grade, soft shadows + SSAO, PBR detail, sea glints, crew / crab / serpent / captain PBR + rim.
@export var graphics_pass_enabled: bool = true
## 0 off, 1 low, 2 medium, 3 high.
@export_range(0, 3) var graphics_quality_tier: int = 2
@export_range(0.0, 1.0, 0.05) var color_grade_strength: float = 0.7
@export_range(0.0, 1.0, 0.05) var bloom_cap_on_telegraphs: float = 0.4
@export_range(0.0, 2.0, 0.05) var emissive_fake_light_strength: float = 0.5
@export_range(0.0, 3.0, 0.05) var ambient_particle_amount: float = 1.0
@export_range(0, 2) var particle_quality: int = 2
@export_range(0.0, 1.0, 0.05) var enemy_rim_strength: float = 0.5
@export_range(0.0, 1.0, 0.05) var enemy_sss_strength: float = 0.3
@export_range(0.0, 3.0, 0.05) var enemy_emissive_scale: float = 1.3
@export_range(0.0, 2.0, 0.05) var enemy_particle_amount: float = 0.5
@export_group("Performance")
## 3D resolution in this car (1.0 = full screen resolution). Below 1 the 3D view is drawn smaller and sharpened back up with AMD FSR, so
## the GPU shades fewer pixels; the HUD and text stay at full resolution. Restored when the car is left.
@export_range(0.5, 1.0, 0.05) var render_scale_3d: float = 1.0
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

# Old names of the dials above, kept so anything that still sets them keeps working.
var island_car_scale_multiplier: float:
	get: return pirate_map_scale * 4.0
	set(v): pirate_map_scale = v / 4.0
var pirate_boss_max_hp: float:
	get: return boss_hp
	set(v): boss_hp = v
var pirate_boss_chip_reward: int:
	get: return boss_chip_reward
	set(v): boss_chip_reward = v

## Built at runtime: each {"center": Vector3, "radius": float, "seed": int}.
var world: World
var islands: Array = []
var boss: Node3D
var boss_spawned: bool = false
var cinematics: Node3D
var boss_bar_box: Control
var boss_bar_fill: ColorRect
var boss_bar_trail: ColorRect
var _ship_pos: Vector3 = Vector3.INF
var _ship: Node3D
var _gang_group: Node3D
var _intro_active: bool = false
var _intro_t: float = 0.0
var _intro_cam: Camera3D
var _intro_wake: CPUParticles3D
var _intro_shot3: Transform3D = Transform3D.IDENTITY
## The gangplank rests on the hull's rim (ship units from the keel line) and just inside the bridge's edge (metres from its centre line),
## so neither end leaves a lip across the walkway.
const GANG_HEAD := 2.72
const GANG_FOOT := 1.95
## Highest ground (m) the island enemies walk on.
const ENEMY_CLIMB := 1.5
const INTRO_START_X := -110.0
const SONG_PATH := "res://songs/The Perimeter Breach.mp3"
var _song: AudioStreamPlayer
var _song_fading: bool = false
var channels: Array = [] # each {"z": float, "half": float}
var _hw: float = 52.0
var _z_max: float = 50.0
var _z_min: float = -450.0
var _exit_pos: Vector3 = Vector3.ZERO
## Stone ruin sites: each {"island": int, "base": Vector3, "sc": float, "broken": bool, "wall": Vector3 or null}.
var _ruin_sites: Array = []

func _init() -> void:
	car_element = "Water"
	car_display_name = "MULTI-ISLAND CAR"

func _init_theme() -> void:
	car_title = "LAGOON"
	accent = Color(0.3, 1.9, 1.8)
	ambient_energy = 1.0
	wall_color = Color(0.45, 0.4, 0.38)
	floor_color = Color(0.1, 0.5, 0.6)
	hit_text_color = Color(0.7, 1.0, 1.0)
	has_ceiling = false

## The Mixamo cast loads on other threads while the scenery is built; keeping it referenced also means no hitch when the captain appears.
const CAST := ["res://assets/pirate/crew/pirate.res", "res://assets/pirate/crew/survivor.res", "res://assets/pirate/crew/brute.res", "res://assets/pirate/crew/ganfaul.res",
	"res://animations/mixamo/pirates/pirate.fbx", "res://animations/mixamo/pirates/survivor.fbx", "res://animations/mixamo/pirates/brute.fbx", "res://animations/mixamo/pirates/ganfaul.fbx"]
var _cast: Array = []

func _build_environment() -> void:
	for path: String in CAST:
		if ResourceLoader.exists(path):
			ResourceLoader.load_threaded_request(path)
	super._build_environment()
	var env: Environment
	var sun: DirectionalLight3D
	for c in get_children():
		if c is WorldEnvironment:
			env = (c as WorldEnvironment).environment
		elif c is DirectionalLight3D:
			sun = c
	World.dress_environment(env, sun)
	var gc := GKit.cfg(self)
	GKit.apply_world(self, gc, env, sun, {"brightness": 1.0, "contrast": 1.05, "saturation": 1.08,
		"shadow": Color(0.84, 0.96, 1.08), "high": Color(1.07, 1.0, 0.9), "glow_cap": 6.0})

func _start_prompt() -> String:
	if _intro_active:
		return ""
	return "CLEAR THE DECK // CROSS THE ISLANDS // WATCH THE CHANNELS"

func _counter_text() -> String:
	if boss_spawned:
		return _helper(CheatState.display_name("DEFEAT PIRATE BOSS TO LEAVE"), "EXIT LOCKED")
	return "EXIT LOCKED // THREATS LEFT %d | ISLANDS %d" % [_mobs_left(), islands.size()]

# ---------------------------------------------------------------- layout

func _compute_islands() -> void:
	islands.clear()
	channels.clear()
	var m := island_car_scale_multiplier
	var n := maxi(island_count, 3)
	var r := 9.0 * m
	var ch_w := 15.0 * m
	var spacing := r * 2.0 + ch_w
	_hw = 13.0 * m
	for i in n:
		var cx := 0.0 if (i == 0 or i == n - 1) else (-3.0 * m if i % 2 == 1 else 3.0 * m)
		islands.append({"center": Vector3(cx, 0.0, -float(i) * spacing), "radius": r, "seed": 100 + i * 17})
	_z_max = r + 4.0 * m
	_z_min = -float(n - 1) * spacing - r - 4.0 * m
	for i in n - 1:
		var a: Dictionary = islands[i]
		var b: Dictionary = islands[i + 1]
		var za: float = (a["center"] as Vector3).z - float(a["radius"])
		var zb: float = (b["center"] as Vector3).z + float(b["radius"])
		channels.append({"z": (za + zb) * 0.5, "half": maxf((za - zb) * 0.5, 0.5)})
	var last: Dictionary = islands[n - 1]
	var lc: Vector3 = last["center"]
	_exit_pos = Vector3(lc.x, 0.0, lc.z - float(last["radius"]) * 0.5)

# ---------------------------------------------------------------- world

func _build_world() -> void:
	_compute_islands()
	_compute_ruin_sites()
	_build_bounds()
	world = World.new()
	var bridges: Array = []
	for i in channels.size():
		var a: Dictionary = islands[i]
		var b: Dictionary = islands[i + 1]
		var bx := _bridge_x(i)
		bridges.append({"a": Vector3(bx, 0.0, (a["center"] as Vector3).z - float(a["radius"]) * 0.7), "b": Vector3(bx, 0.0, (b["center"] as Vector3).z + float(b["radius"]) * 0.7)})
	var arena := _arena()
	var cfg := {
		"islands": islands, "channels": channels, "half_w": _hw, "z_min": _z_min, "z_max": _z_max, "water_y": water_level_height,
		"bridges": bridges, "ruins": _ruin_sites, "chest": _hidden_chest_pos(), "exit": _exit_pos,
		"arena": {"center": arena["center"], "r": (arena["bounds"] as Rect2).size.x * 0.5, "island": 1},
	}
	var berth := _ship_berth()
	if berth != Vector3.INF:
		cfg["berth"] = {"p": Vector2(berth.x, berth.z), "half": Vector2(3.6, 9.5) * pirate_ship_3d_scale}
	world.build(world_root, cfg)
	for i in bridges.size():
		var line := World.bridge_line(bridges[i]["a"], bridges[i]["b"])
		var gap: Array = []
		if i == 0 and berth != Vector3.INF:
			var s := absf((bridges[0]["a"] as Vector3).z - (berth.z - 2.0 * pirate_ship_3d_scale))
			gap = [-1.0, s - 1.7, s + 1.7]
		world.walkway(world_root, line, 4.2, 11 + i, "Bridge%d" % (i + 1), true, gap)
	for st: Dictionary in _ruin_sites:
		world.ruin(st["base"], st["sc"], st["broken"], st["wall"])
	_build_pirate_ship()

func _bridge_x(i: int) -> float:
	return ((islands[i] as Dictionary)["center"] as Vector3).x * 0.5 + ((islands[i + 1] as Dictionary)["center"] as Vector3).x * 0.5

func _build_bounds() -> void:
	# Invisible edge of the lagoon (open sea beyond, but you can't wade out).
	var zc := (_z_max + _z_min) * 0.5
	var zlen := _z_max - _z_min
	var specs := [
		[Vector3(_hw + 1.0, 20.0, zc), Vector3(2.0, 40.0, zlen + 4.0)],
		[Vector3(-_hw - 1.0, 20.0, zc), Vector3(2.0, 40.0, zlen + 4.0)],
		[Vector3(0.0, 20.0, _z_max + 1.0), Vector3(_hw * 2.0 + 4.0, 40.0, 2.0)],
		[Vector3(0.0, 20.0, _z_min - 1.0), Vector3(_hw * 2.0 + 4.0, 40.0, 2.0)],
	]
	for sp in specs:
		var sb := StaticBody3D.new()
		sb.position = sp[0]
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = sp[1]
		cs.shape = bs
		sb.add_child(cs)
		sb.name = "LagoonBoundary"
		world_root.add_child(sb)

func _compute_ruin_sites() -> void:
	_ruin_sites.clear()
	var m := island_car_scale_multiplier
	_ruin_sites.append({"island": islands.size() - 1, "base": _exit_pos + Vector3(0.0, 0.0, -2.5), "sc": 0.9 + m * 0.15, "broken": false, "wall": null})
	for i in range(1, islands.size() - 1):
		var d: Dictionary = islands[i]
		var c: Vector3 = d["center"]
		var r: float = d["radius"]
		_ruin_sites.append({"island": i, "base": c + Vector3(r * 0.35, 0.0, -r * 0.35), "sc": 0.8, "broken": true,
			"wall": c + Vector3(r * 0.35 + 10.0, 2.0, -r * 0.35 - 3.0)})

# ---------------------------------------------------------------- pirate ship + gangplank

func _ship_deck_y() -> float:
	return water_level_height + 1.5 * pirate_ship_3d_scale # = pirate_ship.gd DECK_Y; the waist rim is flush with it

## Mooring point beside the first bridge (INF when there is no ship).
func _ship_berth() -> Vector3:
	if pirate_ship_3d_scale <= 0.01 or channels.is_empty():
		return Vector3.INF
	var xs := _bridge_x(0) - GANG_FOOT - (_ship_deck_y() - World.BRIDGE_RISE) / 0.5 # gangplank at a ~27 degree slope
	return Vector3(xs - GANG_HEAD * pirate_ship_3d_scale - 0.12, water_level_height, float((channels[0] as Dictionary)["z"]))

## Moors the galleon in open water of the first channel beside the first plank bridge, bow toward the exit, and spawns the player on its deck.
func _build_pirate_ship() -> void:
	var berth := _ship_berth()
	if berth == Vector3.INF:
		return
	var s := pirate_ship_3d_scale
	var ship := PirateShipScript.new() as StaticBody3D
	ship.position = berth
	ship.scale = Vector3.ONE * s
	_ship_pos = berth
	_ship = ship
	world_root.add_child(ship)
	player_start = berth + ship_spawn_offset * s + Vector3(0.0, 0.05, 0.0)
	# Gangplank under its own node so the intro cutscene can hide it and drop it in.
	_gang_group = Node3D.new()
	_gang_group.name = "GangplankGroup"
	world_root.add_child(_gang_group)
	var gz := berth.z - 2.0 * s
	var xs := berth.x + GANG_HEAD * s + 0.12
	var xe := _bridge_x(0) - GANG_FOOT
	var deck := _ship_deck_y()
	world.walkway(_gang_group, PackedVector3Array([Vector3(xs - 0.5, deck - 0.018, gz), Vector3(xs, deck + 0.016, gz), Vector3(xe, World.BRIDGE_RISE - 0.02, gz)]), 3.2, 31, "Gangplank", false)

# ---------------------------------------------------------------- exit

## The whole temple arch on the last island is the exit: once the captain is dead, a curtain of light fills the arch and walking into it
## leaves the car. No separate gate or blocker; the sign hangs under the keystone. Sizes follow World.ruin() (pillars 2.6*sc wide at +-8*sc,
## landing at y 1.6, arch blocks on an 8*sc x 6.4*sc half-ellipse centred 0.8*sc above the pillars).
var _exit_light: Node3D
var _exit_light_mat: ShaderMaterial
var _exit_light_omni: OmniLight3D
var _exit_light_motes: CPUParticles3D

const EXIT_LIGHT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(0.35, 1.0, 0.95);
uniform float energy = 2.6;
uniform float reveal = 0.0; // 0 = dark, 1 = the whole arch is lit

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV;      // x across the arch, y floor (0) to keystone (1)
	float e = UV2.x;   // 0 in the middle, 1 at the stone
	float rays = noise(vec2(uv.x * 16.0 + TIME * 0.12, uv.y * 1.4 - TIME * 0.22)) * 0.6
		+ noise(vec2(uv.x * 43.0 - TIME * 0.27, uv.y * 2.6 - TIME * 0.55)) * 0.4;
	float bands = 0.5 + 0.5 * sin(uv.y * 24.0 - TIME * 2.2 + rays * 5.0);
	float core = 1.0 - smoothstep(0.0, 1.0, e);
	float rim = smoothstep(0.78, 0.95, e) * (1.0 - smoothstep(0.95, 1.0, e));
	float front = reveal * 1.2 - 0.1;
	float shown = 1.0 - smoothstep(front - 0.1, front, uv.y);
	float crest = smoothstep(front - 0.07, front - 0.01, uv.y) * (1.0 - smoothstep(front - 0.01, front + 0.01, uv.y)) * (1.0 - step(0.999, reveal));
	float i = (0.3 + 0.7 * core) * (0.55 + 0.45 * rays) * (0.82 + 0.18 * bands) + rim * 0.9;
	vec3 col = mix(tint, vec3(1.0), core * core * 0.75) * i * shown + tint * crest * 1.5;
	ALBEDO = col * energy * min(reveal * 4.0, 1.0);
	ALPHA = 1.0;
}
"""

## Curtain of light filling the arch opening, hidden until EXIT unlocks. It stands in the middle of the stone's depth and runs a little into
## the pillars, the arch blocks and the landing, so its edge is never seen.
func _build_exit_light(base: Vector3, sc: float) -> void:
	_exit_light = Node3D.new()
	_exit_light.name = "ExitLight"
	_exit_light.position = Vector3(base.x, 0.0, base.z)
	_exit_light.visible = false
	add_child(_exit_light)
	var rx := 7.0 * sc
	var yc := 9.0 * sc + 0.8 * sc
	var ry := 5.8 * sc
	var y0 := 1.5
	var ymax := yc + ry
	var cols := 48
	var rows := 28
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in cols + 1:
		var x := lerpf(-rx, rx, float(c) / cols)
		var top := yc + ry * sqrt(maxf(0.0, 1.0 - (x / rx) * (x / rx)))
		for r in rows + 1:
			var y := lerpf(y0, top, float(r) / rows)
			var e := absf(x) / rx
			if y > yc:
				e = sqrt((x / rx) * (x / rx) + ((y - yc) / ry) * ((y - yc) / ry))
			st.set_uv(Vector2(x / (rx * 2.0) + 0.5, (y - y0) / (ymax - y0)))
			st.set_uv2(Vector2(clampf(e, 0.0, 1.0), 0.0))
			st.set_normal(Vector3.BACK)
			st.add_vertex(Vector3(x, y, 0.0))
	for c in cols:
		for r in rows:
			var a := c * (rows + 1) + r
			var b := a + rows + 1
			st.add_index(a)
			st.add_index(b)
			st.add_index(a + 1)
			st.add_index(a + 1)
			st.add_index(b)
			st.add_index(b + 1)
	var sh := Shader.new()
	sh.code = EXIT_LIGHT_SHADER
	_exit_light_mat = ShaderMaterial.new()
	_exit_light_mat.shader = sh
	_exit_light_mat.set_shader_parameter("tint", exit_light_color)
	_exit_light_mat.set_shader_parameter("energy", exit_light_brightness)
	_exit_light_mat.set_shader_parameter("reveal", 0.0)
	var mi := MeshInstance3D.new()
	mi.name = "LightCurtain"
	mi.mesh = st.commit()
	mi.material_override = _exit_light_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_exit_light.add_child(mi)
	# Glow it throws onto the landing, stairs and pillars.
	_exit_light_omni = OmniLight3D.new()
	_exit_light_omni.name = "LightGlow"
	_exit_light_omni.light_color = exit_light_color
	_exit_light_omni.light_energy = 0.0
	_exit_light_omni.omni_range = 16.0 * sc
	_exit_light_omni.omni_attenuation = 1.4
	_exit_light_omni.shadow_enabled = false
	_exit_light_omni.position = Vector3(0.0, 5.0 * sc, 1.6 * sc)
	_exit_light.add_child(_exit_light_omni)
	# Motes of light drifting up through the curtain.
	_exit_light_motes = CPUParticles3D.new()
	_exit_light_motes.name = "LightMotes"
	_exit_light_motes.emitting = false
	_exit_light_motes.amount = 90
	_exit_light_motes.lifetime = 3.5
	_exit_light_motes.position = Vector3(0.0, y0 + 0.4, 0.0)
	_exit_light_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_exit_light_motes.emission_box_extents = Vector3(rx * 0.85, 0.3, 0.6)
	_exit_light_motes.direction = Vector3.UP
	_exit_light_motes.spread = 12.0
	_exit_light_motes.gravity = Vector3(0.0, 0.6, 0.0)
	_exit_light_motes.initial_velocity_min = 1.2
	_exit_light_motes.initial_velocity_max = 2.6
	_exit_light_motes.scale_amount_min = 0.6
	_exit_light_motes.scale_amount_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.add_point(0.75, Color(1, 1, 1, 0.8))
	_exit_light_motes.color_ramp = fade
	var mote := QuadMesh.new()
	mote.size = Vector2(0.14, 0.14) * sc
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mm.vertex_color_use_as_albedo = true
	mm.albedo_color = Color(exit_light_color.r * 2.0 + 0.6, exit_light_color.g * 2.0 + 0.6, exit_light_color.b * 2.0 + 0.6)
	mm.albedo_texture = _mote_texture()
	mm.disable_receive_shadows = true
	mote.material = mm
	_exit_light_motes.mesh = mote
	_exit_light_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_exit_light.add_child(_exit_light_motes)

## Soft round dot for the motes.
func _mote_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 32
	t.height = 32
	return t

## Pours the light up the arch from the floor.
func _reveal_exit_light() -> void:
	if _exit_light == null:
		return
	_exit_light.visible = true
	_exit_light_motes.emitting = true
	var tw := create_tween().set_parallel(true)
	tw.tween_method(func(v: float) -> void: _exit_light_mat.set_shader_parameter("reveal", v), 0.0, 1.0, exit_light_fade_in).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_exit_light_omni, "light_energy", exit_light_brightness * 1.6, exit_light_fade_in)

func _build_exit() -> void:
	if _ruin_sites.is_empty():
		super._build_exit()
		return
	var site: Dictionary = _ruin_sites[0]
	var base: Vector3 = site["base"]
	var sc: float = site["sc"]
	var opening := (8.0 * sc - 1.3 * sc) * 2.0 - 0.3
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	# Thin slab on the curtain's plane: it fires as the player steps into the light, not a metre short of it.
	tshape.size = Vector3(opening, 7.0 * sc, 0.9)
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	exit_trigger.position = Vector3(base.x, 1.1 + tshape.size.y * 0.5, base.z)
	add_child(exit_trigger)
	_build_exit_light(base, sc)
	var sign_root := Node3D.new()
	sign_root.name = "ExitArchSign"
	sign_root.position = Vector3(base.x, 0.0, base.z + 1.5 * sc)
	add_child(sign_root)
	var apex := 9.0 * sc + 0.8 * sc + 8.0 * sc * 0.8 - 1.2 * sc
	var title := _add_label3d(sign_root, "EXIT", Vector3(0.0, apex - 1.7 * sc, 0.0), accent, 124, 0.02 * sc)
	title.outline_modulate = accent * 0.25
	title.outline_size = 14
	exit_sub_label = _add_label3d(sign_root, "LOCKED", Vector3(0.0, apex - 3.5 * sc, 0.0), accent, 44, 0.024 * sc)
	exit_sub_label.outline_size = 8
	# The sign hangs in front of the light curtain: draw it after the curtain so the light does not wash it out.
	for l: Label3D in [title, exit_sub_label]:
		l.render_priority = 2
		l.outline_render_priority = 1

func _unlock_exit() -> void:
	var was_locked := exit_locked
	super._unlock_exit()
	if not _ruin_sites.is_empty():
		_set_prompt("WALK INTO THE LIGHT UNDER THE TEMPLE ARCH")
		if was_locked:
			_reveal_exit_light()

# ---------------------------------------------------------------- enemies

## The scene's player has a flat-bottomed cylinder, which catches on triangle seams of sculpted ground. Same size, rounded ends, this car only.
func _round_player_feet() -> void:
	for c in player.get_children() if player != null else []:
		var col := c as CollisionShape3D
		if col != null and col.shape is CylinderShape3D:
			var cap := CapsuleShape3D.new()
			cap.radius = (col.shape as CylinderShape3D).radius
			cap.height = (col.shape as CylinderShape3D).height
			col.shape = cap

func _post_build() -> void:
	_round_player_feet()
	_build_boss_bar()
	_start_song()
	_intro_setup()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for path: String in CAST:
		if ResourceLoader.exists(path):
			_cast.append(ResourceLoader.load_threaded_get(path))
	_spawn_lagoon_crews(rng)
	_spawn_serpents()
	_apply_graphics_pass()

# ---------------------------------------------------------------- Graphics Pass (visual only)

func _apply_graphics_pass() -> void:
	var c := GKit.cfg(self)
	if not GKit.enabled(c):
		return
	GKit.dress_meshes(self, c, world_root, PackedStringArray(["LagoonWater", "Sea", "Horizon", "Sky"]), 60)
	GKit.cap_shadowed_lights(c, self)
	if player != null:
		GKit.ambient_particles(player, c, {"name": "GPSunMotes", "amount": 130, "extents": Vector3(14.0, 4.0, 14.0), "size": 0.05, "lifetime": 10.0,
			"color": Color(1.0, 0.92, 0.75, 0.3), "velocity": Vector3(0.04, 0.03, 0.02), "turbulence": 0.5, "range": 45.0})
		GKit.ambient_particles(player, c, {"name": "GPSeaSpray", "amount": 60, "extents": Vector3(16.0, 1.2, 16.0), "size": 0.07, "lifetime": 5.0,
			"color": Color(0.85, 1.0, 1.0, 0.25), "velocity": Vector3(0.1, 0.12, 0.0), "turbulence": 0.7, "range": 35.0})
	for e: Node3D in enemies:
		if e == null or not is_instance_valid(e):
			continue
		var nm := String(e.name)
		if nm.begins_with("enemy_tide_crab"):
			GKit.apply_enemy_look(e, c, "enemy_cyber", Color(0.3, 1.0, 0.95), {"kind": "bubbles", "color": Color(0.7, 1.0, 1.0), "height": 0.6, "amount": 0.6})
		elif nm.begins_with("enemy_lagoon_serpent"):
			GKit.apply_enemy_look(e, c, "enemy_slime", Color(0.3, 1.0, 0.9), {"kind": "drips", "color": Color(0.6, 1.0, 1.0), "height": 1.0})
		else:
			GKit.apply_enemy_look(e, c, "enemy_cloth", Color(1.0, 0.75, 0.45))

func _apply_boss_graphics() -> void:
	var c := GKit.cfg(self)
	if boss != null and GKit.enabled(c):
		GKit.apply_enemy_look(boss, c, "enemy_cyber", Color(0.3, 0.95, 1.0), {"kind": "sparks", "color": Color(0.5, 1.0, 1.0), "height": 2.2})

func _crew_props(role: int, look: int, pose: StringName) -> Dictionary:
	return {
		"role": role,
		"look": 2 if role == CrewScript.Role.AXE else look % 2, # axes go to the big man, blades and pistols to the other two
		"wears_hat": look % 2 == 0,
		"pose": pose,
		"hp": pirate_hp * (1.5 if role == CrewScript.Role.AXE else 1.0),
		"move_speed": pirate_move_speed * (0.88 if role == CrewScript.Role.AXE else 1.0),
		"contact_damage": 10.0 * pirate_damage_fraction,
		"shot_damage": pirate_shot_damage,
		"shot_speed": pirate_shot_speed,
		"enemy_element": island_enemy_element,
	}

## Shares enemy_spawn_count out: some pirates on the galleon's deck, the rest with the crabs over the islands (the first island is quieter).
func _spawn_lagoon_crews(rng: RandomNumberGenerator) -> void:
	var total := maxi(enemy_spawn_count, 1)
	var deck_n := int(round(total * deck_crew_share)) if _ship != null else 0
	var crab_n := mini(int(round(total * crab_share)), total - deck_n)
	var n := islands.size()
	var weights: Array[float] = []
	var sum := 0.0
	for i in n:
		weights.append(0.7 if i == 0 else 1.0)
		sum += weights[i]
	var made := 0 # runs over all pirates, so looks and weapons alternate
	# Boarding party on the ship: ship-space spots clear of the player's starting point.
	var spots := [[Vector3(-0.9, 0, -3.6), 0.4, &"drunk"], [Vector3(1.0, 0, -4.3), -0.5, &"laugh"], [Vector3(0.95, 0, 6.2), 2.6, &"idle"], [Vector3(-0.5, 0, -5.2), 0.1, &"aim"], [Vector3(-1.2, 0, 4.9), 2.9, &"drunk"], [Vector3(1.4, 0, -3.0), -0.6, &"idle"]]
	for k in deck_n:
		var sp: Array = spots[k % spots.size()]
		var at: Vector3 = sp[0] + Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3)) * float(k / spots.size())
		at.y = PirateShipScript.local_height(at.x, at.z)
		var props := _crew_props(made % 3 if k != 3 else CrewScript.Role.GUNNER, made, sp[2])
		props["aggro_range"] = 9.5
		props["ground"] = Callable(_ship, "deck_height")
		props["keep_in"] = Callable(_ship, "keep_on_deck")
		props["route"] = Callable(_ship, "route")
		props["ride"] = _ship
		props["ride_pos"] = at
		props["ride_yaw"] = sp[1]
		_spawn_enemy(CrewScript, props, _ship_pos + at * pirate_ship_3d_scale, sp[1], "enemy_pirate")
		made += 1
	var land := total - deck_n
	var given := 0
	var crabs_given := 0
	var acc := 0.0
	for i in n:
		acc += weights[i] / sum
		var here := int(round(land * acc)) - given
		var crabs_here := clampi(int(round(crab_n * acc)) - crabs_given, 0, here)
		given += here
		crabs_given += crabs_here
		for k in crabs_here:
			_spawn_crab(i, rng)
		var posts: Array = world.posts.filter(func(q: Dictionary) -> bool: return int(q["island"]) == i)
		for k in here - crabs_here:
			var pos: Vector3
			var yaw := rng.randf() * TAU
			var pose: StringName = [&"idle", &"drunk", &"laugh"][rng.randi() % 3]
			var seat := k < posts.size()
			if seat:
				pos = posts[k]["pos"]
				yaw = posts[k]["yaw"]
				pose = posts[k]["pose"]
			else:
				pos = _land_spot(i, rng, 0.2, 0.62)
			var role := made % 3
			if pose == &"aim":
				role = CrewScript.Role.GUNNER
			elif pose == &"sit":
				role = CrewScript.Role.CUTLASS
			var props := _crew_props(role, made, pose)
			props["ground"] = Callable(world.terrain, "ground")
			props["keep_in"] = _keep_on_island.bind(i)
			props["obstacles"] = world.obstacles
			_spawn_enemy(CrewScript, props, pos, yaw, "enemy_pirate")
			made += 1

func _spawn_crab(i: int, rng: RandomNumberGenerator) -> void:
	var c: Vector3 = (islands[i] as Dictionary)["center"]
	var half: float = float((islands[i] as Dictionary)["radius"]) * 0.8
	var props := {
		"kind": IslandEnemyScript.Kind.CRAB,
		"hp": enemy_hp,
		"move_speed": crab_move_speed,
		"bubble_interval": crab_bubble_interval,
		"bubble_damage": crab_bubble_damage,
		"bubble_speed": crab_bubble_speed,
		"bubble_range": crab_bubble_range,
		"bubble_telegraph": crab_bubble_telegraph,
		"enemy_element": island_enemy_element,
		"bounds": Rect2(c.x - half, c.z - half, half * 2.0, half * 2.0),
		"ground": Callable(world.terrain, "ground"),
		"keep_in": _keep_on_island.bind(i),
		"obstacles": world.obstacles,
	}
	_spawn_enemy(IslandEnemyScript, props, _land_spot(i, rng, 0.45, 0.8), rng.randf() * TAU, "enemy_tide_crab")

## Open ground on island i between two fractions of its radius: dry, level, clear of props and of the EXIT.
func _land_spot(i: int, rng: RandomNumberGenerator, r0: float, r1: float) -> Vector3:
	var c: Vector3 = (islands[i] as Dictionary)["center"]
	var r: float = (islands[i] as Dictionary)["radius"]
	var best := Vector3(c.x, world.terrain.ground(c.x, c.z), c.z)
	for attempt in 60:
		var a := rng.randf() * TAU
		var d := r * rng.randf_range(r0, r1)
		var p := Vector3(c.x + cos(a) * d, 0.0, c.z + sin(a) * d)
		p.y = world.terrain.ground(p.x, p.z)
		if p.y < water_level_height + 0.12 or p.y > ENEMY_CLIMB or absf(world.terrain.ground(p.x + 1.0, p.z) - p.y) > 0.5 or absf(world.terrain.ground(p.x, p.z + 1.0) - p.y) > 0.5:
			continue
		if Vector2(p.x - _exit_pos.x, p.z - _exit_pos.z).length() < 10.0:
			continue
		var clear := true
		for o: Vector3 in world.obstacles:
			if Vector2(p.x - o.x, p.z - o.y).length() < o.z + 1.3:
				clear = false
				break
		for e: Node3D in enemies:
			if is_instance_valid(e) and Vector2(p.x - e.position.x, p.z - e.position.z).length() < 4.0:
				clear = false
		if clear:
			return p
	return best

## Nearest dry spot on island i: enemies stop at the waterline.
func _keep_on_island(pos: Vector3, i: int) -> Vector3:
	var c: Vector3 = (islands[i] as Dictionary)["center"]
	var v := Vector2(pos.x - c.x, pos.z - c.z)
	v = v.limit_length(float((islands[i] as Dictionary)["radius"]) * 0.88)
	for step in 12:
		if world.terrain.ground(c.x + v.x, c.z + v.y) > water_level_height + 0.03:
			break
		v *= 0.985
	# Not up the crags either: from there they could shoot down at a player whose blade can't reach them.
	if world.terrain.ground(c.x + v.x, c.z + v.y) > ENEMY_CLIMB:
		for d: Dictionary in world.terrain.hills:
			var away := Vector2(c.x, c.z) + v - (d["p"] as Vector2)
			if away.length() > float(d["r"]) * 1.35:
				continue
			away = away.normalized() if away.length() > 0.01 else Vector2.RIGHT
			for step in 24:
				if world.terrain.ground(c.x + v.x, c.z + v.y) <= ENEMY_CLIMB:
					break
				v += away * 0.25
	return Vector3(c.x + v.x, pos.y, c.z + v.y)

func _spawn_serpents() -> void:
	for i in channels.size():
		var ch: Dictionary = channels[i]
		var half_z: float = float(ch["half"]) + 0.6
		var x0 := -(_hw - 0.9)
		if i == 0 and _ship != null:
			x0 = _bridge_x(0) + 2.6 # the galleon fills the other side of the bridge
		var props := {
			"kind": IslandEnemyScript.Kind.SERPENT,
			"hp": enemy_hp * serpent_hp_multiplier,
			"serpent_range": serpent_range,
			"move_speed": 3.2,
			"enemy_element": island_enemy_element,
			"bounds": Rect2(x0, float(ch["z"]) - half_z, (_hw - 0.9) - x0, half_z * 2.0),
		}
		_spawn_enemy(IslandEnemyScript, props, Vector3(_hw * 0.3 if i % 2 == 0 else -_hw * 0.3, water_level_height - 0.33, float(ch["z"])), 0.0, "enemy_lagoon_serpent")

## Hidden chest sits on the last island, off to the side of the EXIT.
func _hidden_chest_pos() -> Vector3:
	if islands.is_empty():
		return super._hidden_chest_pos()
	var c: Vector3 = (islands[islands.size() - 1] as Dictionary)["center"]
	var r: float = (islands[islands.size() - 1] as Dictionary)["radius"]
	return Vector3(c.x - r * 0.65, 0.0, c.z - r * 0.15)

func _spawn_hidden_chest() -> void:
	HiddenChest.spawn(self, _hidden_chest_pos(), 0.6, Rect2(-_hw + 1.5, _z_min + 1.5, (_hw - 1.5) * 2.0, (_z_max - 1.5) - (_z_min + 1.5)))

## Hidden chests use the lagoon bed's sand material.
func _hidden_chest_material() -> Material:
	return _std(Color(0.78, 0.7, 0.5), 0.9, 0.0)

# ---------------------------------------------------------------- Pirate Boss

## The lagoon being cleared summons the captain instead of unlocking EXIT; EXIT unlocks only when he dies.
func _try_unlock() -> void:
	if exit_locked and not boss_spawned and mobs_total > 0 and mobs_defeated >= mobs_total:
		_spawn_pirate_boss()

func _arena() -> Dictionary:
	var c: Vector3 = (islands[1] as Dictionary)["center"] if islands.size() > 1 else Vector3(0.0, 0.0, -150.0)
	var r: float = (islands[1] as Dictionary)["radius"] if islands.size() > 1 else 30.0
	var half := r * 0.45
	var ac := c + Vector3(0.0, 0.0, r * 0.36)
	return {"center": ac, "bounds": Rect2(ac.x - half, ac.z - half, half * 2.0, half * 2.0)}

func _spawn_pirate_boss() -> void:
	boss_spawned = true
	var arena := _arena()
	var center: Vector3 = arena["center"]
	boss = PirateBossScript.new()
	boss.name = "boss_pirate_captain"
	boss.set("player", player)
	boss.set("enemy_element", pirate_boss_element)
	boss.set("max_hp", boss_hp)
	boss.set("charge_time", pirate_boss_charge_time / maxf(charge_speed_multiplier, 0.1))
	boss.set("charge_speed", pirate_boss_charge_speed)
	boss.set("slam_radius", pirate_slam_radius)
	boss.set("model_scale", pirate_boss_3d_scale)
	boss.set("bounds", arena["bounds"])
	boss.set("arena_start", center)
	for k: String in PIRATE_MOVESET_VARS:
		boss.set(k, get(k))
	boss.set("relic_drop_count", pirate_boss_relic_drop_count)
	if _ship_pos != Vector3.INF:
		boss.set("deck_start", _ship_pos + Vector3(0.0, 1.5 * pirate_ship_3d_scale + 0.05, -2.6 * pirate_ship_3d_scale))
	else:
		boss.set("deck_start", center)
	add_child(boss)
	_apply_boss_graphics()
	boss.connect("defeated", _on_boss_defeated)
	boss.connect("hit_player", _on_boss_hit_player)
	boss.connect("hp_changed", _on_boss_hp_changed)
	boss.connect("attack_started", _on_boss_attack_started)
	# Entrance cutscene, teleport to the fight start, wave barrier and tide phase (pirate_boss_cinematics.gd).
	if cinematics != null and is_instance_valid(cinematics):
		cinematics.queue_free()
	cinematics = PirateCinematics.new()
	cinematics.name = "PirateCinematics"
	for v: String in PirateCinematics.TUNABLES:
		cinematics.set(v, get(v))
	add_child(cinematics)
	cinematics.call("setup", self)
	cinematics.call("start_intro")
	BossMusic.play()
	if boss_bar_box != null:
		create_tween().tween_property(boss_bar_box, "modulate:a", 1.0, 0.8)
	_set_prompt(CheatState.display_name("DEFEAT PIRATE BOSS TO LEAVE"))
	_show_banner(CheatState.display_name("CYBORG PIRATE CAPTAIN") + " BOARDS")
	_update_counter()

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
		_set_prompt("%s // DODGE: ROLL OR SHIFT-SPRINT" % attack_name)

func _on_boss_hit_player(_src: Node3D, fraction: float) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead or boss == null:
		return
	# Boss element vs the player's weapon element (Water > Fire = 1.5x, etc.).
	var mult := Elements.get_multiplier(pirate_boss_element, Elements.starting_weapon_element)
	var dmg := PlayerHealth.max_health * pirate_boss_attack_damage_fraction * fraction * mult
	if not PlayerHealth.damage(dmg):
		return
	_show_banner("HIT // -%d HP" % int(round(dmg)))
	var away := player.global_position - boss.global_position
	away.y = 0.0
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * 7.0
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

func _on_boss_defeated(b: Node3D) -> void:
	BossMusic.stop()
	_show_banner(CheatState.display_name("CYBORG PIRATE CAPTAIN") + " DEFEATED")
	if boss_bar_box != null:
		boss_bar_box.visible = false
	var lo := maxi(mini(pirate_boss_chip_reward_min, pirate_boss_chip_reward_max), 0)
	var hi := maxi(pirate_boss_chip_reward_min, pirate_boss_chip_reward_max)
	_spawn_chip_burst(b.global_position + Vector3(0.0, 1.0, 0.0), randi_range(lo, hi))
	boss_spawned = false
	_unlock_exit()

func _build_boss_bar() -> void:
	boss_bar_box = Control.new()
	boss_bar_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_bar_box.offset_left = -240.0
	boss_bar_box.offset_right = 240.0
	boss_bar_box.offset_top = 106.0
	boss_bar_box.offset_bottom = 180.0
	boss_bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.modulate.a = 0.0
	hud.add_child(boss_bar_box)
	var name_l := Label.new()
	name_l.text = CheatState.display_name("CYBORG PIRATE CAPTAIN")
	name_l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	name_l.offset_bottom = 38.0
	_style_label(name_l, 30, Color(0.6, 1.0, 1.0), Color(0.15, 0.02, 0.2))
	boss_bar_box.add_child(name_l)
	var frame := ColorRect.new()
	frame.color = Color(0.3, 0.9, 1.0, 0.9)
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_top = 42.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.add_child(frame)
	var back := ColorRect.new()
	back.color = Color(0.04, 0.02, 0.08, 0.95)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.offset_top = 45.0
	back.offset_left = 3.0
	back.offset_right = -3.0
	back.offset_bottom = -3.0
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.add_child(back)
	boss_bar_trail = ColorRect.new()
	boss_bar_trail.color = Color(1.0, 0.95, 0.9, 0.9)
	boss_bar_trail.anchor_right = 1.0
	boss_bar_trail.anchor_bottom = 1.0
	boss_bar_trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(boss_bar_trail)
	boss_bar_fill = ColorRect.new()
	boss_bar_fill.color = Color(0.9, 0.25, 0.85)
	boss_bar_fill.anchor_right = 1.0
	boss_bar_fill.anchor_bottom = 1.0
	boss_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(boss_bar_fill)


# ---------------------------------------------------------------- intro cutscene

## Galleon sails into its dock along the channel (the straight line behind it runs over the start island), turning to its final heading;
## the player rides the deck with controls disabled while a cutscene camera shows the figurehead, the hull, then the whole ship.
func _intro_setup() -> void:
	if not intro_cutscene_enabled or _ship == null or player == null:
		return
	_intro_active = true # also after a TP Room teleport: the arrival always plays
	_intro_t = 0.0
	player.call("set_controls_enabled", false, false)
	if _gang_group != null:
		_gang_group.visible = false
		_gang_group.process_mode = Node.PROCESS_MODE_DISABLED
	_intro_cam = Camera3D.new()
	_intro_cam.name = "IntroCamera"
	_intro_cam.far = 4000.0
	_intro_cam.fov = 62.0
	add_child(_intro_cam)
	_intro_cam.current = true
	_intro_wake = CPUParticles3D.new()
	_intro_wake.name = "BowWake"
	_intro_wake.amount = 90
	_intro_wake.lifetime = 1.8
	_intro_wake.local_coords = false
	_intro_wake.position = Vector3(0.0, -0.15, -8.2)
	_intro_wake.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_intro_wake.emission_box_extents = Vector3(1.4, 0.05, 0.6)
	_intro_wake.direction = Vector3(0.0, 1.0, -0.4)
	_intro_wake.spread = 55.0
	_intro_wake.initial_velocity_min = 2.0
	_intro_wake.initial_velocity_max = 5.5
	_intro_wake.gravity = Vector3(0.0, -9.0, 0.0)
	var wm := StandardMaterial3D.new()
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wm.albedo_color = Color(0.9, 1.0, 1.0, 0.7)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var wsp := SphereMesh.new()
	wsp.radius = 0.16
	wsp.height = 0.32
	wsp.radial_segments = 6
	wsp.rings = 3
	wsp.material = wm
	_intro_wake.mesh = wsp
	_ship.add_child(_intro_wake)
	_intro_apply(0.0)

func _ship_xf() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _ship.rotation.y), _ship.position)

func _lookat_xf(from: Vector3, to: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(to - from, Vector3.UP), from)

func _intro_apply(t: float) -> void:
	var d := intro_cutscene_duration
	var sc := pirate_ship_3d_scale
	var u := clampf(t / (d * 0.85), 0.0, 1.0)
	var e := 1.0 - pow(1.0 - u, 2.4)
	var fade := 1.0 - e
	_ship.position = _ship_pos + Vector3(INTRO_START_X * fade, 0.0, 0.0)
	_ship.rotation = Vector3(sin(t * 0.9 + 1.0) * 0.015 * fade, -PI * 0.5 * (1.0 - smoothstep(0.2, 0.97, e)), sin(t * 1.3) * 0.025 * fade)
	if _intro_wake != null:
		_intro_wake.emitting = e < 0.97
	var xf := _ship_xf()
	player.global_position = _ship.global_transform * (ship_spawn_offset + Vector3(0.0, 0.05 / sc, 0.0))
	player.velocity = Vector3.ZERO
	var t1 := d * 0.27
	var t2 := d * 0.58
	var t3 := d * 0.87
	var cam_xf: Transform3D
	if t < t1:
		var k := smoothstep(0.0, 1.0, t / t1)
		var from_l := Vector3(2.6, 0.9, -15.5).lerp(Vector3(1.4, 1.5, -12.6), k)
		cam_xf = _lookat_xf(xf * (from_l * sc), xf * (Vector3(0.0, 1.9, -9.0) * sc))
	elif t < t2:
		var k2 := smoothstep(0.0, 1.0, (t - t1) / (t2 - t1))
		var from2 := Vector3(8.5, 2.2, -12.0).lerp(Vector3(10.0, 4.0, 3.0), k2)
		var to2 := Vector3(0.0, 2.2, -7.0).lerp(Vector3(0.0, 2.6, 1.0), k2)
		cam_xf = _lookat_xf(xf * (from2 * sc), xf * (to2 * sc))
	else:
		var drift := clampf((t - t2) / (d - t2), 0.0, 1.0)
		cam_xf = _lookat_xf(_ship_pos + Vector3(80.0 - drift * 6.0, 20.0 - drift * 3.0, 14.0), _ship_pos + Vector3(-2.0, 8.0, -2.0))
		_intro_shot3 = cam_xf
		if t > t3:
			var pcam := player.get("player_camera") as Camera3D
			if pcam != null:
				var k3 := smoothstep(0.0, 1.0, (t - t3) / (d - t3))
				cam_xf = _intro_shot3.interpolate_with(pcam.global_transform, k3)
	_intro_cam.global_transform = cam_xf

func _intro_finish() -> void:
	_intro_active = false
	_ship.position = _ship_pos
	_ship.rotation = Vector3.ZERO
	player.global_position = player_start
	player.velocity = Vector3.ZERO
	if _intro_wake != null:
		_intro_wake.emitting = false
	var pcam := player.get("player_camera") as Camera3D
	if pcam != null:
		pcam.current = true
	if _intro_cam != null:
		_intro_cam.queue_free()
		_intro_cam = null
	if _gang_group != null:
		_gang_group.visible = true
		_gang_group.position.y = 6.0
		var tw := create_tween()
		tw.tween_property(_gang_group, "position:y", 0.0, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func() -> void: _gang_group.process_mode = Node.PROCESS_MODE_INHERIT)
	player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	_set_prompt(_start_prompt())

func _process_car(delta: float) -> void:
	if not _intro_active:
		return
	_intro_t += delta
	var skip := Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("ui_cancel")
	if InputMap.has_action("jump") and Input.is_action_just_pressed("jump"):
		skip = true
	if skip or _intro_t >= intro_cutscene_duration:
		_intro_finish()
	else:
		_intro_apply(_intro_t)


# ---------------------------------------------------------------- level song

## "The Perimeter Breach" loops on the Music bus (same volume slider as the other tracks), fades in with the ship's arrival,
## pauses while the boss theme (BossMusic) plays, resumes after the boss dies and fades out when the car is left.
func _load_song() -> AudioStreamMP3:
	var mp3: AudioStreamMP3 = null
	if ResourceLoader.exists(SONG_PATH):
		var res := load(SONG_PATH) as AudioStreamMP3
		if res != null:
			mp3 = res.duplicate() as AudioStreamMP3
	if mp3 == null:
		var raw := FileAccess.get_file_as_bytes(SONG_PATH)
		if raw.size() > 0:
			mp3 = AudioStreamMP3.new()
			mp3.data = raw
	if mp3 != null:
		mp3.loop = true
	return mp3

func _start_song() -> void:
	var st := _load_song()
	if st == null:
		push_warning("IslandCar1: could not load " + SONG_PATH)
		return
	_song = AudioStreamPlayer.new()
	_song.name = "LevelSong"
	_song.stream = st
	_song.bus = &"Music" if AudioServer.get_bus_index("Music") != -1 else &"Master"
	_song.volume_db = -40.0
	add_child(_song)
	_song.play(preload("res://scripts/car_ambient_music.gd").room_start(st)) # room songs start ROOM_MUSIC_START_AT s in
	create_tween().tween_property(_song, "volume_db", 0.0, 2.5)

## Performance: an enemy further than this (m) from Space Nomad casts no sun shadow. Far off it is a few pixels in the coarsest shadow
## split, but every crab and pirate was still drawn again into each of the four splits.
const ENEMY_SHADOW_RANGE := 40.0
var _shadow_tick: int = 0
var _shadow_meshes: Dictionary = {} # enemy -> [shadow on?, Array of its GeometryInstance3D]

func _far_enemy_shadows() -> void:
	_shadow_tick += 1
	if _shadow_tick % 10 != 0 or player == null:
		return
	var pp := player.global_position
	for e in enemies:
		if not is_instance_valid(e):
			_shadow_meshes.erase(e)
			continue
		var ep: Vector3 = (e as Node3D).global_position
		var near := Vector2(ep.x - pp.x, ep.z - pp.z).length() < ENEMY_SHADOW_RANGE
		if not _shadow_meshes.has(e):
			var list: Array = []
			for g in (e as Node3D).find_children("*", "GeometryInstance3D", true, false):
				if (g as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					list.append(g)
			_shadow_meshes[e] = [true, list]
		var rec: Array = _shadow_meshes[e]
		if bool(rec[0]) == near:
			continue
		rec[0] = near
		for g in rec[1]:
			if is_instance_valid(g):
				(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _process(delta: float) -> void:
	super._process(delta)
	_far_enemy_shadows()
	if _song == null or _song_fading:
		return
	if is_exiting or PlayerHealth.is_dead:
		_song_fading = true
		var tw := create_tween()
		tw.tween_property(_song, "volume_db", -60.0, 1.2)
		tw.tween_callback(_song.stop)
		return
	_song.stream_paused = BossMusic.is_playing()
