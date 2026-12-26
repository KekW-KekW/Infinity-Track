extends Node
## Room & Character SFX Controller ("room_character_sfx_manager"), autoload "RoomCharacterSfxManager".
## One central system for game sounds: room ambience beds, room accents, rail clacks, character foley (footsteps, swim
## strokes, jump / land / roll, Over Charge sprint cues, hits, low health, death) and progression cues (Data Chips, chests,
## items, EXIT lock / unlock, room entry). It hooks into what already happens in the game by watching it, so no car,
## player, roll or music script had to change:
##   - Room: the current scene's file name is the profile key (ROOM_PROFILES below; aliases in ROOM_ALIASES). A car without
##     a profile gets DEFAULT_PROFILE (soft train hum + rail clacks when it has a TrainCarWobble node), so nothing breaks.
##   - Character: whichever player body the scene has (scene.player, a child "Player", or any CharacterBody3D with
##     controls_enabled) and whichever character is selected (CharacterRoster). Footstep type, hurt sound and pitch come
##     from CHARACTER_FOLEY or from an optional "sfx" dictionary in the character's roster entry; age (RunManager.age)
##     makes steps slightly heavier and slower.
##   - Rail clacks follow TrainCarWobble's own camera jolts (read only), so you hear the clack when the camera bumps.
## Music is never touched: no Music-bus player is created, stopped or changed here (BossMusic, car_ambient_music.gd,
## the hub intro, "Hotel You Died" and the Pirate Map song all keep running as before). The hub's "ocean sound" stays
## hub.gd's; the Laser Light Blade "knife slash" / "hit marker" stay BladeSfx's (this node only feeds it its volumes).
##
## Buses: two sub-buses are added at start, both sending into "SFX", so the Settings "SFX & OCEAN AMBIENCE" slider and
## MASTER VOLUME still control everything here (Music is untouched):
##   "Ambience" - room beds and accents (per-room low-pass + reverb)      "Foley" - character foley (per-room reverb)
## Progression cues (chips, chests, EXIT) play dry on "SFX".
##
## Sounds: everything has a built-in synthesized version (scripts/sfx_synth.gd, generated on worker threads). Drop a real
## recording into res://sounds/sfx/ to replace any of them; see res://sounds/sfx/README.md for the file names.
##
## API for cars / future content (all null-safe; call through the autoload):
##   RoomCharacterSfxManager.play_cue("exit_unlock")                 2D one-shot by cue name (SfxSynth.CUE_KINDS / custom files)
##   RoomCharacterSfxManager.play_cue_at("chest_open", position)    3D one-shot in the current scene
##   RoomCharacterSfxManager.play_accent("drip", position)          one of SfxSynth.ACCENT_KINDS
##   RoomCharacterSfxManager.register_room_profile("my_car_1", {...})  give a new car its own sound (same keys as ROOM_PROFILES)
##   RoomCharacterSfxManager.set_surface_override("snow") / ("")    force the footstep surface (e.g. inside a snow zone)
##   Set meta "footstep_surface" ("wood", "snow", ...) on any floor collider (or its parent) to tag that floor.
##   Set meta "sfx_room_profile" on a scene root to make it use another room's profile.

const SfxSynth := preload("res://scripts/sfx_synth.gd")
const BladeSfx := preload("res://scripts/blade_sfx.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const PlayerOvercharge := preload("res://scripts/player_overcharge.gd")
const StimPacks := preload("res://scripts/stim_packs.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const CharacterRoster := preload("res://scripts/character_roster.gd")
const WOBBLE_SCRIPT_PATH := "res://scripts/train_car_wobble.gd"

const AMBIENCE_BUS := &"Ambience"
const FOLEY_BUS := &"Foley"
const SFX_BUS := &"SFX"

# ======================================================================================================== tuning

@export_group("Master")
## Room ambience beds, accents and rail clacks.
@export var enable_room_ambience: bool = true
## Footsteps, swim strokes, jump / land / roll, Over Charge cues, hits, low health and death foley for the active character.
@export var enable_dynamic_character_sfx: bool = true
## Seconds the old room's ambience takes to fade out / the new one to fade in.
@export var sfx_crossfade_time: float = 1.6
## Linear level of the room ambience beds (1.0 = full; the Settings SFX slider applies on top).
@export_range(0.0, 2.0, 0.01) var default_room_ambience_volume: float = 0.55
## Linear level of all character foley.
@export_range(0.0, 2.0, 0.01) var character_foley_volume: float = 0.7
## Linear level of the random room accents (drips, chains, chirps...). Multiplied by default_room_ambience_volume.
@export_range(0.0, 2.0, 0.01) var accent_volume: float = 0.8
## Linear level of the Data Chip / chest / item / EXIT / room-entry cues.
@export_range(0.0, 2.0, 0.01) var progression_cue_volume: float = 0.7

@export_group("Footsteps")
## Linear level of footsteps only (on top of character_foley_volume). 0.5 = half as loud as the first version; 0 = silent.
@export_range(0.0, 2.0, 0.01) var footstep_volume: float = 0.5
## Seconds between steps at normal walking speed (scaled with the real speed, so slow starts step slower).
## Distinct synthesized footstep variants built per surface (cycled round-robin), and the +/- pitch spread stepped through.
@export_range(2, 8, 1) var footstep_variants: int = 6
@export_range(0.0, 0.2, 0.005) var footstep_pitch_variation: float = 0.04
@export var footstep_interval_walk: float = 0.42
## Seconds between steps while sprinting on Over Charge.
@export var footstep_interval_sprint: float = 0.3
## Sprint sound effect (the Over Charge spin-up whine when Left Shift sprinting starts, and the slightly louder sprint steps).
## Off: sprinting plays only the normal footsteps, just quicker.
@export var enable_sprint_sfx: bool = false
## 0 = age has no effect; 1 = at death_age steps are 6% lower and 12% slower than at the starting age.
@export_range(0.0, 2.0, 0.05) var age_foley_strength: float = 1.0

@export_group("Swimming")
## While swimming, the hub's ocean sound loops quietly (replaces the old per-stroke swim sound). Played on the "SFX" bus,
## so the Settings "SFX & OCEAN AMBIENCE" slider applies.
@export var swim_ocean_loop_enabled: bool = true
@export_file("*.mp3", "*.ogg") var swim_ocean_sound_path: String = "res://songs/ocean sound.mp3"
## Linear level of the swim loop (1.0 = full; the hub plays the same file at 0.85). Low by default.
@export_range(0.0, 2.0, 0.01) var swim_ocean_loop_volume: float = 0.25
## On: the loop plays only while the player is actually swimming (moving) and fades out when they stop.
## Off: it loops the whole time the player is in the water.
@export var swim_loop_only_while_moving: bool = true
## Speed (m/s) above which the player counts as swimming.
@export_range(0.0, 3.0, 0.05) var swim_min_speed: float = 0.6
## Seconds the loop takes to fade in when swimming starts.
@export_range(0.0, 3.0, 0.01) var swim_loop_fade_in_time: float = 0.4
## Seconds the loop takes to fade out when swimming stops (or the player leaves the water).
@export_range(0.0, 3.0, 0.01) var swim_loop_fade_out_time: float = 0.6

@export_group("Laser Light Blade")
## Fed to BladeSfx (knife slash / hit marker) on every room entry. A car whose own export was changed from the stock
## value keeps its own number.
@export_range(0.0, 2.0, 0.01) var slash_sound_volume: float = 0.8
@export_range(0.0, 2.0, 0.01) var hit_marker_volume: float = 0.9
@export_range(0.0, 0.5, 0.01) var slash_pitch_variation: float = 0.12

@export_group("Train Motion")
## Rail-joint clack level (follows TrainCarWobble's rail_bump_strength).
@export_range(0.0, 2.0, 0.01) var rail_clack_volume: float = 0.5
## Low rail rumble bed in moving cars.
@export_range(0.0, 2.0, 0.01) var rail_rumble_volume: float = 0.5

@export_group("Variation")
## +/- random pitch on every one-shot.
@export_range(0.0, 0.3, 0.01) var pitch_jitter: float = 0.06
## +/- random level (dB) on every one-shot.
@export_range(0.0, 6.0, 0.1) var volume_jitter_db: float = 1.5

@export_group("Low Health")
## Heartbeat under the low-health threshold (PlayerHealth.low_health_threshold).
@export var low_health_heartbeat: bool = true
@export_range(0.0, 2.0, 0.01) var heartbeat_volume: float = 0.8

@export_group("Mix Safety (SFX bus)")
## Compressor + limiter at the end of the "SFX" bus so loud moments (boss roars, explosions, many hits at once) stay in
## line with the music. Music is on its own bus and never goes through them.
@export var sfx_bus_protection: bool = true
## Sound above this level (dBFS) is turned down by sfx_compressor_ratio.
@export_range(-40.0, 0.0, 0.5) var sfx_compressor_threshold_db: float = -12.0
@export_range(1.0, 20.0, 0.1) var sfx_compressor_ratio: float = 2.5
## Nothing on the SFX bus goes above this (dBFS).
@export_range(-12.0, 0.0, 0.1) var sfx_limiter_ceiling_db: float = -3.0

@export_group("Files")
## Folder for optional real recordings that replace the built-in sounds (see README.md in it).
@export var custom_sfx_folder: String = "res://sounds/sfx"
## Worker threads used to build the built-in sounds in the background (room sounds jump the queue).
@export_range(1, 8) var max_background_jobs: int = 2
@export var debug_log: bool = false

# ======================================================================================================== profiles

## Keys: scene file name. Every key is optional (missing ones come from DEFAULT_PROFILE).
##   beds:        [[bed kind (SfxSynth.BED_KINDS), dB], ...]      file_beds: [[res:// path, dB], ...] looping recordings
##   accents:     random 3D one-shots around the player (SfxSynth.ACCENT_KINDS), every accent_every.x..y seconds, at accent_db
##   surface:     default footstep surface (SfxSynth.SURFACES); floors tagged / named otherwise still win
##   rail:        0 = no clacks / rumble, 1 = only with a TrainCarWobble node, 2 = always;  rail_db offsets both
##   reverb:      Vector3(room_size, damping, wet) for the Foley bus (Ambience gets half the wet)
##   lowpass:     Ambience-bus cutoff in Hz (20000 = off); entry_cue: play the airlock cue on entering; footsteps: false = none
const DEFAULT_PROFILE := {
	"name": "Train Car",
	"beds": [["train_hum", -20.0]],
	"file_beds": [],
	"accents": ["metal_creak", "distant_clank"],
	"accent_every": Vector2(9.0, 18.0),
	"accent_db": -8.0,
	"surface": "metal",
	"rail": 1,
	"rail_db": 0.0,
	"reverb": Vector3(0.35, 0.5, 0.1),
	"lowpass": 20000.0,
	"entry_cue": true,
	"footsteps": true,
}

const ROOM_PROFILES := {
	# ---- menus / station
	"hub": {"name": "Hub Station", "beds": [], "accents": [], "surface": "stone", "rail": 0, "entry_cue": false,
		"reverb": Vector3(0.6, 0.4, 0.05)}, # the hub's own "ocean sound" (hub.gd) is its bed
	"character_select": {"name": "Character Select", "beds": [], "accents": [], "rail": 0, "entry_cue": false, "footsteps": false},
	# ---- tutorial
	"level_plane_1": {"name": "Trial Car", "beds": [["machine_hum", -24.0], ["train_hum", -21.0]],
		"accents": ["metal_creak", "flicker_buzz"], "surface": "metal", "reverb": Vector3(0.4, 0.5, 0.1)},
	# ---- regular cars
	"jungle_car_1": {"name": "Biodome Forest", "beds": [["forest_night", -17.0], ["wind", -28.0]],
		"accents": ["chirp", "insect_trill", "rustle", "spore_puff", "drip"], "accent_every": Vector2(3.5, 8.0),
		"surface": "grass", "rail_db": -6.0, "reverb": Vector3(0.55, 0.7, 0.1)},
	"ocean_car_1": {"name": "Flooded Ocean Car", "beds": [["underwater", -14.0]], "file_beds": [["res://songs/ocean sound.mp3", -16.0]],
		"accents": ["bubble", "metal_creak", "bubble"], "accent_every": Vector2(4.0, 9.0), "surface": "water",
		"rail_db": -10.0, "lowpass": 900.0, "reverb": Vector3(0.8, 0.8, 0.22)},
	"shop_car_1": {"name": "Station Shop", "beds": [["room_tone", -26.0], ["clock_tick", -27.0]],
		"accents": ["wood_creak", "coin_chime"], "accent_every": Vector2(10.0, 20.0), "surface": "wood", "reverb": Vector3(0.3, 0.7, 0.08)},
	"treasure_car_1": {"name": "Vault Car", "beds": [["machine_hum", -23.0], ["room_tone", -28.0]],
		"accents": ["latch", "distant_clank", "coin_chime"], "surface": "stone", "reverb": Vector3(0.75, 0.3, 0.2)},
	"casino_car_1": {"name": "Casino Car", "beds": [["crowd_murmur", -23.0], ["neon_hum", -27.0]],
		"accents": ["chip_click", "card_riffle", "coin_chime", "chip_click"], "accent_every": Vector2(2.5, 6.0),
		"surface": "carpet", "reverb": Vector3(0.4, 0.75, 0.08)},
	"ikea_car_1": {"name": "Showroom Car", "beds": [["room_tone", -23.0], ["fluoro_buzz", -32.0]],
		"accents": ["cart_squeak", "joint_click", "distant_steps", "pa_chime"], "accent_every": Vector2(7.0, 15.0),
		"surface": "tile", "reverb": Vector3(0.85, 0.35, 0.18)},
	"asylum_car_1": {"name": "Undead Asylum", "beds": [["wind", -20.0], ["fire_crackle", -25.0]],
		"accents": ["chain", "drip", "stone_echo", "torch_flare", "chain"], "accent_every": Vector2(5.0, 11.0),
		"surface": "stone", "rail_db": -4.0, "reverb": Vector3(0.75, 0.4, 0.2)},
	"mario_car_1": {"name": "Warp-Pipe Car", "beds": [["birds_day", -24.0], ["wind", -30.0]],
		"accents": ["arcade_bloop", "warp_whoosh", "chirp"], "accent_every": Vector2(6.0, 13.0), "surface": "grass",
		"rail_db": -5.0, "reverb": Vector3(0.5, 0.5, 0.05)},
	"cat_car_1": {"name": "Cat Tree Car", "beds": [["room_tone", -28.0], ["clock_tick", -27.0], ["birds_day", -33.0]],
		"accents": ["wood_creak", "chirp"], "accent_every": Vector2(9.0, 18.0), "surface": "wood", "reverb": Vector3(0.35, 0.6, 0.08)},
	"blocky_car_1": {"name": "Blocky Car", "beds": [["wind", -25.0], ["birds_day", -31.0]],
		"accents": ["wood_knock", "drip", "chirp"], "accent_every": Vector2(6.0, 13.0), "surface": "dirt", "reverb": Vector3(0.5, 0.5, 0.1)},
	"red_light_car_1": {"name": "Red Light Car", "beds": [["wind", -24.0], ["birds_day", -33.0]],
		"accents": ["rustle", "chirp"], "accent_every": Vector2(10.0, 20.0), "surface": "sand", "rail_db": -6.0,
		"reverb": Vector3(0.6, 0.5, 0.05)},
	"backrooms_car_1": {"name": "Backrooms Car", "beds": [["fluoro_buzz", -19.0], ["train_hum", -24.0]],
		"accents": ["flicker_buzz", "gangway_clank", "distant_steps"], "accent_every": Vector2(8.0, 16.0),
		"surface": "carpet", "reverb": Vector3(0.45, 0.85, 0.12)},
	"hivemind_car_1": {"name": "Hivemind Car", "beds": [["organic_throb", -18.0], ["machine_hum", -29.0]],
		"accents": ["chitter", "squelch", "drip"], "accent_every": Vector2(4.0, 9.0), "surface": "metal", "reverb": Vector3(0.5, 0.6, 0.15)},
	"lost_city_car_1": {"name": "Lost City", "beds": [["wind", -18.0]],
		"accents": ["debris", "groan", "metal_creak", "distant_clank"], "accent_every": Vector2(6.0, 12.0), "surface": "stone",
		"rail_db": -3.0, "reverb": Vector3(0.9, 0.3, 0.1)},
	"cryo_car_1": {"name": "Cryo Car", "beds": [["machine_hum", -22.0], ["wind_howl", -29.0]],
		"accents": ["hiss", "ice_crack", "metal_creak"], "accent_every": Vector2(6.0, 12.0), "surface": "metal", "reverb": Vector3(0.5, 0.4, 0.14)},
	"broken_car_1": {"name": "Broken Car", "beds": [["wind_howl", -16.0], ["rail_rumble", -18.0]],
		"accents": ["metal_creak", "debris", "ice_crack"], "accent_every": Vector2(5.0, 10.0), "surface": "snow",
		"rail": 2, "rail_db": 4.0, "reverb": Vector3(0.6, 0.4, 0.06)},
	"island_car_1": {"name": "Pirate Map", "beds": [["wind", -30.0]], "file_beds": [["res://songs/ocean sound.mp3", -15.0]],
		"accents": ["wood_creak", "chirp"], "accent_every": Vector2(8.0, 16.0), "surface": "sand", "rail_db": -8.0,
		"reverb": Vector3(0.6, 0.5, 0.04)},
	"kart_car_1": {"name": "Kart Car", "beds": [["crowd_murmur", -31.0], ["wind", -28.0]], "accents": [],
		"surface": "stone", "rail_db": -6.0, "reverb": Vector3(0.6, 0.5, 0.04)},
	"doom_car_1": {"name": "Doom Car", "beds": [["fire_crackle", -22.0], ["reactor_drone", -24.0]],
		"accents": ["steam_burst", "distant_clank", "groan"], "accent_every": Vector2(5.0, 10.0), "surface": "metal", "reverb": Vector3(0.6, 0.4, 0.16)},
	"lava_car_1": {"name": "Lava Car", "beds": [["lava_bubble", -18.0], ["fire_crackle", -26.0]],
		"accents": ["steam_burst", "hiss"], "accent_every": Vector2(5.0, 11.0), "surface": "stone", "reverb": Vector3(0.55, 0.4, 0.12)},
	"gravity_car_1": {"name": "Gravity Car", "beds": [["machine_hum", -26.0], ["room_tone", -26.0]],
		"accents": ["metal_creak", "distant_clank"], "accent_every": Vector2(8.0, 15.0), "surface": "metal", "reverb": Vector3(0.6, 0.3, 0.14)},
	"mirror_car_1": {"name": "Mirror Car", "beds": [["ice_shimmer", -27.0], ["room_tone", -28.0]],
		"accents": ["glass_ting"], "accent_every": Vector2(6.0, 12.0), "surface": "tile", "reverb": Vector3(0.7, 0.2, 0.2)},
	# ---- boss cars
	"reactor_car_1": {"name": "Reactor Boss Car", "beds": [["reactor_drone", -18.0]], "accents": ["hiss", "distant_clank"],
		"accent_every": Vector2(8.0, 14.0), "surface": "metal", "reverb": Vector3(0.5, 0.4, 0.14)},
	"frost_car_1": {"name": "Frost Throne", "beds": [["wind_howl", -21.0], ["ice_shimmer", -28.0]], "accents": ["ice_crack", "glass_ting"],
		"accent_every": Vector2(7.0, 13.0), "surface": "ice", "reverb": Vector3(0.8, 0.3, 0.2)},
	"conductor_car_1": {"name": "Conductor Boss Car", "beds": [["steam_hiss", -22.0], ["fire_crackle", -25.0]],
		"accents": ["steam_burst", "distant_clank"], "accent_every": Vector2(6.0, 12.0), "surface": "metal", "rail_db": 2.0,
		"reverb": Vector3(0.5, 0.4, 0.14)},
	"knight_car_1": {"name": "Knight Boss Car", "beds": [["fire_crackle", -24.0], ["wind", -31.0]],
		"accents": ["chain", "stone_echo", "torch_flare"], "accent_every": Vector2(7.0, 14.0), "surface": "stone", "reverb": Vector3(0.75, 0.4, 0.2)},
}

## Other names for the same rooms (the names used in requests, or the car's theme name) -> real scene file name.
const ROOM_ALIASES := {
	"hub_starting_station": "hub", "main_menu": "hub",
	"squid_car_1": "red_light_car_1", "red_light_green_light_car_1": "red_light_car_1",
	"forest_car_1": "jungle_car_1", "biodome_car_1": "jungle_car_1", "biodome_forest_car_1": "jungle_car_1",
	"vault_car_1": "treasure_car_1",
	"pirate_car_1": "island_car_1", "pirate_map_car_1": "island_car_1",
	"trial_car_1": "level_plane_1", "tutorial_car_1": "level_plane_1",
	"warp_pipe_car_1": "mario_car_1", "showroom_car_1": "ikea_car_1", "cat_tree_car_1": "cat_car_1",
	"undead_asylum_car_1": "asylum_car_1", "asylum_return_car_1": "asylum_car_1", "frost_throne_car_1": "frost_car_1",
}

## Character foley. "foley": footstep / land type (SfxSynth.FOLEY_TYPES); "hurt": hurt cue; "pitch": base foley pitch.
## A character not listed here uses its roster entry's optional "sfx" dictionary, then DEFAULT_CHARACTER_FOLEY.
const CHARACTER_FOLEY := {
	"armored_astronaut": {"foley": "armored", "hurt": "hurt_armored", "pitch": 1.0, "step_db": 0.0},
}
const DEFAULT_CHARACTER_FOLEY := {"foley": "light", "hurt": "hurt_light", "pitch": 1.0, "step_db": 0.0}

## Floor-name words -> surface, used when a floor collider has no "footstep_surface" meta (whole words only).
const SURFACE_WORDS := {
	"snow": "snow", "ice": "ice", "frost": "ice", "frozen": "ice", "water": "water", "puddle": "water", "pool": "water",
	"carpet": "carpet", "rug": "carpet", "mat": "carpet", "grass": "grass", "lawn": "grass", "moss": "grass", "turf": "grass",
	"dirt": "dirt", "mud": "dirt", "soil": "dirt", "earth": "dirt", "sand": "sand", "beach": "sand",
	"wood": "wood", "wooden": "wood", "plank": "wood", "planks": "wood", "deck": "wood", "crate": "wood", "timber": "wood",
	"tile": "tile", "tiles": "tile", "marble": "tile", "glass": "glass", "mirror": "glass",
	"stone": "stone", "rock": "stone", "brick": "stone", "concrete": "stone", "asphalt": "stone", "flagstone": "stone",
	"cobble": "stone", "metal": "metal", "steel": "metal", "iron": "metal", "grate": "metal", "plate": "metal",
}

# ======================================================================================================== state

var _rng := RandomNumberGenerator.new()
var _custom_profiles := {}
## Generated sounds: "type:name" -> Array of AudioStream variants.
var _cache := {}
var _pending := {}
var _jobs: Array = []
var _prewarm_queue: Array = []
var _custom_cache := {}

var _scene: Node
var _room_key := ""
var _profile: Dictionary = {}
var _beds: Array = [] # AudioStreamPlayer
var _bed_wanted: Array = [] # [stream key or "file:path", db]
var _beds_started := true
var _wobble: Node
var _wobble_last_next := 0.0
var _since_rail := 0.0
var _clack_queue: Array = [] # [msec, gain]
var _accent_timer := 6.0
var _entry_timer := -1.0
var _lock_timer := -1.0

var _player: CharacterBody3D
var _player_search := 0.0
var _char_id := ""
var _char_foley: Dictionary = {}
var _surface_override := ""
var _surface_by_collider := {}
var _step_timer := 0.1
var _stroke_timer := 0.2
var _swim_loop: AudioStreamPlayer = null
var _swim_loop_level := 0.0
var _swim_loop_path := ""
var _swim_loop_bad_path := ""
var _was_on_floor := true
var _air_time := 0.0
var _min_air_vy := 0.0
var _was_rolling := false
var _was_sprinting := false
var _sprint_cue_msec := 0
var _was_exhausted := false
var _last_hp := -1.0
var _last_shield := -1.0
var _hurt_msec := 0
var _heartbeat: AudioStreamPlayer
var _dead := false
var _last_chips := 0
var _chip_streak := 0
var _chip_msec := 0
var _last_exit_locked = null
var _last_exiting := false
var _last_chests_resolved := -1
var _watched_chests: Array = []
var _chest_poll := 0.0
var _last_step_variant := {}


# ======================================================================================================== lifecycle

func _ready() -> void:
	_rng.randomize()
	_ensure_buses()
	get_tree().node_added.connect(_on_node_added)
	# Character sounds first (needed in the hub already), then every bed and accent in the background, a few at a time.
	for c in SfxSynth.CUE_KINDS:
		_request("cue", c)
	for s in SfxSynth.SURFACES:
		_request("step", "armored|" + s)
	for b in SfxSynth.BED_KINDS:
		_prewarm_queue.append(["bed", b])
	for a in SfxSynth.ACCENT_KINDS:
		_prewarm_queue.append(["accent", a])


func _exit_tree() -> void:
	for j in _jobs:
		WorkerThreadPool.wait_for_task_completion(int(j["id"]))
	_jobs.clear()


func _process(delta: float) -> void:
	_collect_jobs()
	var scene := get_tree().current_scene
	if scene != _scene:
		if scene == null:
			return
		_enter_room(scene)
	if _scene == null or not is_instance_valid(_scene):
		return
	if not _beds_started:
		_try_start_beds()
	if _player == null or not is_instance_valid(_player):
		_player = null
		_player_search -= delta
		if _player_search <= 0.0:
			_player_search = 0.5
			_find_player()
	_update_death()
	_update_room(delta)
	if enable_dynamic_character_sfx and _player != null and not _dead:
		_update_character(delta)
	else:
		_swim_loop_tick(delta, false)
		if _heartbeat != null:
			_set_heartbeat(0.0)
	_update_progression(delta)


# ======================================================================================================== public API

func register_room_profile(key: String, profile: Dictionary) -> void:
	_custom_profiles[key] = profile.duplicate(true)

func get_current_room_key() -> String:
	return _room_key

func get_current_profile() -> Dictionary:
	return _profile

func set_surface_override(surface: String) -> void:
	_surface_override = surface

func get_current_surface() -> String:
	return _detect_surface()

## 2D one-shot. Built-in names: SfxSynth.CUE_KINDS; any other name only plays if a custom file exists for it.
func play_cue(cue_name: String, volume_db: float = 0.0, pitch: float = 1.0, bus: StringName = SFX_BUS) -> void:
	var st := _pick(_cue_streams(cue_name))
	if st == null:
		return
	_play_2d(st, bus, volume_db + linear_to_db(maxf(progression_cue_volume, 0.0001)), pitch)

## 3D one-shot in the current scene (falls back to 2D when there is no scene).
func play_cue_at(cue_name: String, position: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var st := _pick(_cue_streams(cue_name))
	if st == null:
		return
	_play_3d(st, position, SFX_BUS, volume_db + linear_to_db(maxf(progression_cue_volume, 0.0001)), pitch)

func play_accent(accent_name: String, position: Vector3, volume_db: float = 0.0) -> void:
	var st := _pick(_accent_streams(accent_name))
	if st == null:
		return
	_play_3d(st, position, AMBIENCE_BUS, volume_db + linear_to_db(maxf(default_room_ambience_volume * accent_volume, 0.0001)), 1.0)

## Pushes the blade volumes into BladeSfx now (also done on every room entry).
func apply_blade_tuning() -> void:
	var s: Node = null
	if _scene != null and is_instance_valid(_scene):
		s = _scene
	BladeSfx.configure(
		_car_or_mine(s, "slash_sound_volume", 0.8, slash_sound_volume),
		_car_or_mine(s, "hit_marker_volume", 0.9, hit_marker_volume),
		_car_or_mine(s, "slash_pitch_variation", 0.12, slash_pitch_variation))


# ======================================================================================================== buses

func _ensure_buses() -> void:
	for n in ["Music", "SFX"]: # same as BossMusic does, in case this runs first
		if AudioServer.get_bus_index(n) == -1:
			AudioServer.add_bus()
			var i := AudioServer.get_bus_count() - 1
			AudioServer.set_bus_name(i, n)
			AudioServer.set_bus_send(i, "Master")
	if AudioServer.get_bus_index(AMBIENCE_BUS) == -1:
		AudioServer.add_bus()
		var a := AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(a, AMBIENCE_BUS)
		AudioServer.set_bus_send(a, SFX_BUS)
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(a, lp, 0)
		AudioServer.add_bus_effect(a, _new_reverb(), 1)
		AudioServer.set_bus_effect_enabled(a, 0, false)
	if AudioServer.get_bus_index(FOLEY_BUS) == -1:
		AudioServer.add_bus()
		var f := AudioServer.get_bus_count() - 1
		AudioServer.set_bus_name(f, FOLEY_BUS)
		AudioServer.set_bus_send(f, SFX_BUS)
		AudioServer.add_bus_effect(f, _new_reverb(), 0)
	_ensure_sfx_dynamics()

## Gentle compressor + limiter at the end of the "SFX" bus (every game sound, not Music): stacked hits, boss roars and
## explosions can't jump far above the rest or clip. The bus volume / Settings slider is not touched.
func _ensure_sfx_dynamics() -> void:
	var i := AudioServer.get_bus_index(SFX_BUS)
	if i == -1:
		return
	var comp: AudioEffectCompressor = null
	var lim: AudioEffectHardLimiter = null
	for e in AudioServer.get_bus_effect_count(i):
		var fx := AudioServer.get_bus_effect(i, e)
		if fx is AudioEffectCompressor and fx.resource_name == "SfxMixCompressor":
			comp = fx
		elif fx is AudioEffectHardLimiter and fx.resource_name == "SfxMixLimiter":
			lim = fx
	if comp == null:
		comp = AudioEffectCompressor.new()
		comp.resource_name = "SfxMixCompressor"
		AudioServer.add_bus_effect(i, comp)
	if lim == null:
		lim = AudioEffectHardLimiter.new()
		lim.resource_name = "SfxMixLimiter"
		AudioServer.add_bus_effect(i, lim)
	comp.threshold = sfx_compressor_threshold_db
	comp.ratio = maxf(sfx_compressor_ratio, 1.0)
	comp.attack_us = 15000.0
	comp.release_ms = 250.0
	comp.gain = 0.0
	lim.ceiling_db = sfx_limiter_ceiling_db
	lim.pre_gain_db = 0.0
	for e in AudioServer.get_bus_effect_count(i):
		var fx := AudioServer.get_bus_effect(i, e)
		if fx == comp or fx == lim:
			AudioServer.set_bus_effect_enabled(i, e, sfx_bus_protection)

func _new_reverb() -> AudioEffectReverb:
	var r := AudioEffectReverb.new()
	r.dry = 1.0
	r.wet = 0.1
	r.room_size = 0.4
	r.damping = 0.5
	r.spread = 0.8
	r.hipass = 0.1
	r.predelay_msec = 20.0
	return r

func _apply_bus_profile(p: Dictionary) -> void:
	var rv: Vector3 = p.get("reverb", Vector3(0.35, 0.5, 0.1))
	var a := AudioServer.get_bus_index(AMBIENCE_BUS)
	var f := AudioServer.get_bus_index(FOLEY_BUS)
	if f != -1 and AudioServer.get_bus_effect_count(f) > 0:
		var r := AudioServer.get_bus_effect(f, 0) as AudioEffectReverb
		if r != null:
			r.room_size = clampf(rv.x, 0.0, 1.0)
			r.damping = clampf(rv.y, 0.0, 1.0)
			r.wet = clampf(rv.z, 0.0, 1.0)
		AudioServer.set_bus_effect_enabled(f, 0, rv.z > 0.001)
	if a != -1 and AudioServer.get_bus_effect_count(a) > 1:
		var lp := AudioServer.get_bus_effect(a, 0) as AudioEffectLowPassFilter
		var cutoff: float = p.get("lowpass", 20000.0)
		if lp != null:
			lp.cutoff_hz = clampf(cutoff, 100.0, 20000.0)
		AudioServer.set_bus_effect_enabled(a, 0, cutoff < 18000.0)
		var r2 := AudioServer.get_bus_effect(a, 1) as AudioEffectReverb
		if r2 != null:
			r2.room_size = clampf(rv.x, 0.0, 1.0)
			r2.damping = clampf(rv.y, 0.0, 1.0)
			r2.wet = clampf(rv.z * 0.5, 0.0, 1.0)
		AudioServer.set_bus_effect_enabled(a, 1, rv.z > 0.001)


# ======================================================================================================== sound generation (worker threads)

func _request(type: String, sound_name: String, urgent: bool = true) -> void:
	var key := type + ":" + sound_name
	if _cache.has(key) or _pending.has(key):
		return
	if not urgent:
		_prewarm_queue.append([type, sound_name])
		return
	# The worker only writes job["result"] (a key that already exists); this thread reads it after the task is done.
	var job := {"key": key, "type": type, "name": sound_name, "seed": hash(key), "result": []}
	var id := WorkerThreadPool.add_task(_job_body.bind(job), false, "SFX synth " + key)
	_pending[key] = true
	_jobs.append({"id": id, "job": job})

## Runs on a worker thread: only SfxSynth's static builders, writes only into its own job dictionary.
func _job_body(job: Dictionary) -> void:
	var out: Array = []
	var seed: int = job["seed"]
	var nm: String = job["name"]
	match String(job["type"]):
		"cue":
			out.append(SfxSynth.cue(nm, seed))
		"bed":
			out.append(SfxSynth.bed(nm, seed))
		"accent":
			for v in 3:
				out.append(SfxSynth.accent(nm, seed + v * 977))
		"step":
			var parts := nm.split("|")
			if parts.size() == 2:
				for v in footstep_variants:
					out.append(SfxSynth.footstep(parts[1], parts[0], seed + v * 131))
	job["result"] = out

func _collect_jobs() -> void:
	for i in range(_jobs.size() - 1, -1, -1):
		var id: int = _jobs[i]["id"]
		if not WorkerThreadPool.is_task_completed(id):
			continue
		WorkerThreadPool.wait_for_task_completion(id)
		var j: Dictionary = _jobs[i]["job"]
		var clean: Array = []
		for s in (j["result"] as Array):
			if s != null:
				clean.append(s)
		_cache[j["key"]] = clean
		_pending.erase(j["key"])
		_jobs.remove_at(i)
	while _jobs.size() < max_background_jobs and not _prewarm_queue.is_empty():
		var q: Array = _prewarm_queue.pop_front()
		_request(q[0], q[1], true)

func _built(type: String, sound_name: String) -> Array:
	var key := type + ":" + sound_name
	if _cache.has(key):
		return _cache[key]
	_request(type, sound_name, true)
	return []


# ======================================================================================================== custom recordings

## Real recordings replace built-in sounds. Looked up in: <folder>/rooms/<room key>/, <folder>/characters/<character id>/,
## <folder>/common/  as <name>.ogg / .wav / .mp3 or <name>_1 .. <name>_6 (random variant each time).
func _custom(sound_name: String, room_only: bool = false) -> Array:
	var ck := _room_key + "|" + _char_id + "|" + sound_name + ("|r" if room_only else "")
	if _custom_cache.has(ck):
		return _custom_cache[ck]
	var found: Array = []
	var dirs: Array[String] = [custom_sfx_folder.path_join("rooms").path_join(_room_key)]
	if not room_only:
		dirs.append(custom_sfx_folder.path_join("characters").path_join(_char_id))
		dirs.append(custom_sfx_folder.path_join("common"))
	for d in dirs:
		if not DirAccess.dir_exists_absolute(d):
			continue
		for base in [sound_name, sound_name + "_1", sound_name + "_2", sound_name + "_3", sound_name + "_4", sound_name + "_5", sound_name + "_6"]:
			for ext in [".ogg", ".wav", ".mp3"]:
				var path: String = d.path_join(base + ext)
				if ResourceLoader.exists(path) or FileAccess.file_exists(path):
					var st := _load_audio(path)
					if st != null:
						found.append(st)
		if not found.is_empty():
			break
	_custom_cache[ck] = found
	return found

static func _load_audio(path: String) -> AudioStream:
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is AudioStream:
			return res
	var raw := FileAccess.get_file_as_bytes(path)
	if raw.is_empty():
		return null
	match path.get_extension().to_lower():
		"mp3":
			var mp3 := AudioStreamMP3.new()
			mp3.data = raw
			return mp3
		"ogg":
			return AudioStreamOggVorbis.load_from_buffer(raw)
	return null # .wav needs the editor's import

static func _looping(st: AudioStream) -> AudioStream:
	if st is AudioStreamMP3:
		var m := (st as AudioStreamMP3).duplicate() as AudioStreamMP3
		m.loop = true
		return m
	if st is AudioStreamOggVorbis:
		var o := (st as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		o.loop = true
		return o
	return st

func _cue_streams(cue_name: String) -> Array:
	var c := _custom(cue_name)
	if not c.is_empty():
		return c
	if SfxSynth.CUE_KINDS.has(cue_name):
		return _built("cue", cue_name)
	return []

func _accent_streams(accent_name: String) -> Array:
	var c := _custom("accent_" + accent_name)
	if not c.is_empty():
		return c
	if SfxSynth.ACCENT_KINDS.has(accent_name):
		return _built("accent", accent_name)
	return []

func _pick(arr: Array) -> AudioStream:
	if arr.is_empty():
		return null
	# Round-robin per array (shuffled cycle, no back-to-back repeats) for cues / accents.
	return arr[BladeSfx.next_round_robin(str(arr.hash()) + str(arr.size()), arr.size())] as AudioStream


# ======================================================================================================== playback

func _jit_db() -> float:
	return _rng.randf_range(-volume_jitter_db, volume_jitter_db)

func _jit_pitch() -> float:
	return 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)

func _bus_or_master(bus: StringName) -> StringName:
	return bus if AudioServer.get_bus_index(bus) != -1 else &"Master"

func _play_2d(st: AudioStream, bus: StringName, db: float, pitch: float) -> AudioStreamPlayer:
	if st == null or db < -70.0 or get_child_count() > 48:
		return null
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.bus = _bus_or_master(bus)
	p.volume_db = db + _jit_db()
	p.pitch_scale = clampf(pitch * _jit_pitch(), 0.05, 4.0)
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p

func _play_3d(st: AudioStream, pos: Vector3, bus: StringName, db: float, pitch: float) -> void:
	if st == null or db < -70.0:
		return
	if _scene == null or not is_instance_valid(_scene) or not (_scene is Node3D):
		_play_2d(st, bus, db, pitch)
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = st
	p.bus = _bus_or_master(bus)
	p.volume_db = db + _jit_db()
	p.pitch_scale = clampf(pitch * _jit_pitch(), 0.05, 4.0)
	p.unit_size = 7.0
	p.max_distance = 50.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_scene.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()


# ======================================================================================================== rooms

func _resolve_room_key(scene: Node) -> String:
	if scene.has_meta("sfx_room_profile"):
		return str(scene.get_meta("sfx_room_profile"))
	var key := ""
	if scene.scene_file_path != "":
		key = scene.scene_file_path.get_file().get_basename()
	else:
		key = String(scene.name).to_snake_case()
	key = key.to_lower()
	return str(ROOM_ALIASES.get(key, key))

func _profile_for(key: String) -> Dictionary:
	key = str(ROOM_ALIASES.get(key, key))
	var src: Dictionary = {}
	if _custom_profiles.has(key):
		src = _custom_profiles[key]
	elif ROOM_PROFILES.has(key):
		src = ROOM_PROFILES[key]
	else:
		# Numbered copies use the first car's sound (jungle_car_2 -> jungle_car_1).
		var rx := RegEx.create_from_string("^(.+_car)_\\d+$")
		var m := rx.search(key)
		if m != null and ROOM_PROFILES.has(m.get_string(1) + "_1"):
			src = ROOM_PROFILES[m.get_string(1) + "_1"]
	var out: Dictionary = DEFAULT_PROFILE.duplicate(true)
	out.merge(src.duplicate(true), true)
	return out

func _enter_room(scene: Node) -> void:
	_fade_out_beds(sfx_crossfade_time)
	_scene = scene
	_room_key = _resolve_room_key(scene)
	_profile = _profile_for(_room_key)
	_custom_cache.clear()
	_surface_by_collider.clear()
	_watched_chests = _watched_chests.filter(func(c): return is_instance_valid(c) and c.is_inside_tree())
	_player = null
	_player_search = 0.0
	_wobble = _find_wobble(scene)
	_wobble_last_next = float(_wobble.get("_next_bump_in")) if _wobble != null else 0.0
	_since_rail = 0.0
	_clack_queue.clear()
	_accent_timer = _rng.randf_range(3.0, 7.0)
	_last_exit_locked = null
	_last_exiting = false
	_last_chests_resolved = -1
	_last_chips = DataChips.balance
	_dead = PlayerHealth.is_dead
	_refresh_character()
	_apply_bus_profile(_profile)
	apply_blade_tuning()
	_entry_timer = 0.15 if bool(_profile.get("entry_cue", true)) else -1.0
	_lock_timer = 1.1
	# Which beds this room wants.
	_bed_wanted.clear()
	if enable_room_ambience:
		var custom_bed := _custom("ambience", true)
		if not custom_bed.is_empty():
			_bed_wanted.append(["stream", _looping(custom_bed[0]), -12.0])
		else:
			for b in (_profile.get("beds", []) as Array):
				_bed_wanted.append(["bed", str(b[0]), float(b[1])])
				_request("bed", str(b[0]), true)
		for fb in (_profile.get("file_beds", []) as Array):
			var path := str(fb[0])
			if ResourceLoader.exists(path) or FileAccess.file_exists(path):
				var st := _load_audio(path)
				if st != null:
					_bed_wanted.append(["stream", _looping(st), float(fb[1])])
		if _rail_active() and not _has_bed("rail_rumble"):
			_bed_wanted.append(["bed", "rail_rumble", -20.0 + float(_profile.get("rail_db", 0.0)) + linear_to_db(maxf(rail_rumble_volume, 0.0001)) - linear_to_db(0.5)])
			_request("bed", "rail_rumble", true)
		for a in (_profile.get("accents", []) as Array):
			_request("accent", str(a), true)
	_beds_started = false
	if debug_log:
		print("RoomCharacterSfx: room '%s' (%s), surface %s, rail %s, beds %s" % [_room_key, _profile.get("name", ""), _profile.get("surface", ""), _rail_active(), _bed_wanted.size()])

func _has_bed(kind: String) -> bool:
	for b in (_profile.get("beds", []) as Array):
		if str(b[0]) == kind:
			return true
	return false

func _rail_active() -> bool:
	var mode: int = int(_profile.get("rail", 1))
	return mode == 2 or (mode == 1 and _wobble != null)

func _find_wobble(scene: Node) -> Node:
	for c in scene.get_children():
		var s = c.get_script()
		if s is Script and (s as Script).resource_path == WOBBLE_SCRIPT_PATH:
			return c
	return null

func _try_start_beds() -> void:
	for w in _bed_wanted:
		if w[0] == "bed" and _built("bed", w[1]).is_empty() and _pending.has("bed:" + str(w[1])):
			return # still being built; try again next frame
	_beds_started = true
	if _dead:
		return
	var base := linear_to_db(maxf(default_room_ambience_volume, 0.0001))
	for w in _bed_wanted:
		var st: AudioStream = null
		if w[0] == "bed":
			st = _pick(_built("bed", w[1]))
		else:
			st = w[1]
		if st == null:
			continue
		var p := AudioStreamPlayer.new()
		p.stream = st
		p.bus = _bus_or_master(AMBIENCE_BUS)
		p.volume_db = -60.0
		add_child(p)
		p.finished.connect(p.play) # keeps any stream looping, even an unlooped recording
		var length := st.get_length()
		p.play(_rng.randf_range(0.0, length * 0.9) if length > 1.0 else 0.0)
		var target := base + float(w[2])
		p.create_tween().tween_property(p, "volume_db", target, maxf(sfx_crossfade_time, 0.05)).set_trans(Tween.TRANS_SINE)
		_beds.append(p)

func _fade_out_beds(time: float) -> void:
	for p in _beds:
		if p == null or not is_instance_valid(p):
			continue
		var bp := p as AudioStreamPlayer
		if bp.finished.is_connected(bp.play):
			bp.finished.disconnect(bp.play)
		var tw := bp.create_tween()
		tw.tween_property(bp, "volume_db", -60.0, maxf(time, 0.05)).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(bp.queue_free)
	_beds.clear()

func _update_room(delta: float) -> void:
	if not enable_room_ambience or _dead:
		return
	# Rail clacks, in step with TrainCarWobble's camera jolts.
	if _rail_active():
		_since_rail += delta
		var interval := 2.8
		var strength := 1.0
		var enabled := true
		if _wobble != null and is_instance_valid(_wobble):
			interval = maxf(float(_wobble.get("rail_bump_interval")), 0.2)
			strength = clampf(float(_wobble.get("rail_bump_strength")) / 2.5, 0.0, 2.0)
			enabled = bool(_wobble.get("wobble_enabled"))
			var nb = _wobble.get("_next_bump_in")
			if nb is float:
				if float(nb) > _wobble_last_next + 0.15:
					_queue_clack(strength)
				_wobble_last_next = float(nb)
		# No wobble node (rail = 2), or no jolt for a while (an open inventory stops the camera wobble): keep the rhythm going.
		if enabled and _since_rail > interval * (1.6 if _wobble != null else _rng.randf_range(0.85, 1.15)):
			_queue_clack(strength)
	var now := Time.get_ticks_msec()
	for i in range(_clack_queue.size() - 1, -1, -1):
		var c: Array = _clack_queue[i]
		if now >= int(c[0]):
			_clack_queue.remove_at(i)
			var st := _pick(_cue_streams("rail_clack"))
			var db := linear_to_db(maxf(rail_clack_volume * float(c[1]), 0.0001)) - 11.0 + float(_profile.get("rail_db", 0.0))
			_play_2d(st, AMBIENCE_BUS, db, 1.0)
	# Accents.
	var accents: Array = _profile.get("accents", [])
	if accents.is_empty() or _player == null:
		return
	_accent_timer -= delta
	if _accent_timer > 0.0:
		return
	var every: Vector2 = _profile.get("accent_every", Vector2(8.0, 16.0))
	_accent_timer = _rng.randf_range(every.x, maxf(every.y, every.x))
	var kind := str(accents[_rng.randi_range(0, accents.size() - 1)])
	var ang := _rng.randf_range(0.0, TAU)
	var pos := _player.global_position + Vector3(cos(ang), 0.0, sin(ang)) * _rng.randf_range(4.0, 12.0) + Vector3.UP * _rng.randf_range(0.5, 3.0)
	play_accent(kind, pos, float(_profile.get("accent_db", -8.0)))

func _queue_clack(strength: float) -> void:
	_since_rail = 0.0
	var now := Time.get_ticks_msec()
	_clack_queue.append([now, strength])
	_clack_queue.append([now + 130, strength * 0.8]) # second wheel of the bogie (TrainCarWobble.BUMP_GAP)


# ======================================================================================================== character

func _find_player() -> void:
	if _scene == null:
		return
	var cand = _scene.get("player")
	if cand is CharacterBody3D and is_instance_valid(cand):
		_player = cand
	else:
		var n := _scene.get_node_or_null("Player")
		if n is CharacterBody3D:
			_player = n
		else:
			for c in _scene.get_children():
				if c is CharacterBody3D and "controls_enabled" in c:
					_player = c
					break
	if _player != null:
		_last_hp = PlayerHealth.current_health()
		_last_shield = PlayerHealth.overshield()
		_was_on_floor = true
		_was_rolling = false
		_was_exhausted = PlayerOvercharge.exhausted
		_refresh_character()

func _refresh_character() -> void:
	var prof: Dictionary = CharacterRoster.get_selected_character()
	var id := str(prof.get("id", ""))
	if id == "" and _player != null and _player.has_meta("sfx_character_id"):
		id = str(_player.get_meta("sfx_character_id"))
	if id == "":
		var all := CharacterRoster.get_characters()
		if not all.is_empty():
			id = str(all[0].get("id", ""))
			prof = all[0]
	_char_id = id
	var f: Dictionary = DEFAULT_CHARACTER_FOLEY.duplicate()
	if CHARACTER_FOLEY.has(id):
		f.merge(CHARACTER_FOLEY[id], true)
	var roster_sfx = prof.get("sfx", null)
	if roster_sfx is Dictionary:
		f.merge(roster_sfx, true)
	_char_foley = f
	# Make sure this character's footsteps exist for every surface.
	for s in SfxSynth.SURFACES:
		_request("step", str(f["foley"]) + "|" + s, true)

## 0 at the starting age, 1 at death_age (RunManager).
func _age_t() -> float:
	var rm := get_node_or_null("/root/RunManager")
	if rm == null:
		return 0.0
	var age = rm.get("age")
	var death = rm.get("death_age")
	if not (age is int) or not (death is int) or int(age) <= 0:
		return 0.0
	var start := 20.0
	var prof: Dictionary = CharacterRoster.get_selected_character()
	if prof.has("age"):
		start = float(prof["age"])
	return clampf((float(age) - start) / maxf(float(death) - start, 1.0), 0.0, 1.0) * age_foley_strength

func _foley_db(extra: float = 0.0) -> float:
	return linear_to_db(maxf(character_foley_volume, 0.0001)) + float(_char_foley.get("step_db", 0.0)) + extra

func _foley_pitch() -> float:
	return float(_char_foley.get("pitch", 1.0)) * (1.0 - 0.06 * _age_t())

func _is_swimming() -> bool:
	return _scene != null and _scene.get_node_or_null("OceanSwim") != null

func _update_character(delta: float) -> void:
	if get_tree().paused:
		return
	var p := _player
	var controls := bool(p.get("controls_enabled")) if "controls_enabled" in p else true
	var sitting := bool(p.get("is_sitting")) if "is_sitting" in p else false
	var rolling := bool(p.get("is_rolling")) if "is_rolling" in p else false
	var vel := p.velocity
	var hs := Vector2(vel.x, vel.z).length()
	var on_floor := p.is_on_floor()
	var swimming := _is_swimming()
	var ref_speed: float = float(p.get("move_speed")) if "move_speed" in p else 6.5
	var moving := controls and not sitting and hs > 0.6
	var sprinting := moving and Input.is_physical_key_pressed(KEY_SHIFT) and PlayerOvercharge.can_boost() and not StimPacks.blocks_sprint()

	# ---- Over Charge sprint cues (the sprint-start whine only when enable_sprint_sfx; the Over Charge empty / ready cues always)
	if enable_sprint_sfx and sprinting and not _was_sprinting and Time.get_ticks_msec() - _sprint_cue_msec > 700:
		_sprint_cue_msec = Time.get_ticks_msec()
		_play_foley_cue("sprint_start", -10.0)
	_was_sprinting = sprinting
	var exhausted := PlayerOvercharge.exhausted
	if exhausted != _was_exhausted:
		_play_foley_cue("oc_empty" if exhausted else "oc_ready", -8.0 if exhausted else -12.0)
	_was_exhausted = exhausted

	# ---- roll
	if rolling and not _was_rolling:
		_play_foley_cue("roll_water" if swimming else "roll", -8.0)
	_was_rolling = rolling

	if swimming:
		var speed3 := vel.length()
		var stroking := controls and speed3 > swim_min_speed
		_swim_loop_tick(delta, stroking or not swim_loop_only_while_moving)
		_was_on_floor = true
		return
	_swim_loop_tick(delta, false)

	# ---- jump / land
	if on_floor:
		if not _was_on_floor and _air_time > 0.22:
			var impact := -_min_air_vy
			if impact > 2.0:
				var k := clampf(impact / 9.0, 0.3, 1.0)
				_play_foley_cue("land", linear_to_db(k) - 4.0)
				_play_footstep(_detect_surface(), k * 1.2, 0.9)
				_step_timer = footstep_interval_walk * 0.6
		_air_time = 0.0
		_min_air_vy = 0.0
	else:
		if _was_on_floor and vel.y > 2.0 and controls and not rolling:
			_play_foley_cue("jump", -6.0)
		_air_time += delta
		_min_air_vy = minf(_min_air_vy, vel.y)
	_was_on_floor = on_floor

	# ---- footsteps
	if not bool(_profile.get("footsteps", true)):
		return
	if on_floor and moving and not rolling:
		_step_timer -= delta
		if _step_timer <= 0.0:
			var fast := sprinting or hs > ref_speed * 1.2
			var interval := footstep_interval_sprint if fast else footstep_interval_walk
			interval *= clampf(ref_speed / maxf(hs, 0.1), 0.8, 1.7) if not fast else 1.0
			interval *= 1.0 + 0.12 * _age_t()
			_step_timer = maxf(interval, 0.12)
			# Sprint steps are ordinary footsteps, only quicker; the extra sprint accent is part of enable_sprint_sfx.
			_play_footstep(_detect_surface(), 1.15 if (fast and enable_sprint_sfx) else 1.0, 1.0)
	else:
		_step_timer = 0.12

func _play_footstep(surface: String, vol: float, pitch_mult: float) -> void:
	var arr := _custom("footstep_" + surface)
	if arr.is_empty():
		arr = _custom("footstep")
	if arr.is_empty():
		arr = _built("step", str(_char_foley.get("foley", "light")) + "|" + surface)
	if arr.is_empty():
		arr = _built("step", "armored|" + surface) # the prewarmed set, while this character's builds
	if arr.is_empty():
		return
	# Round-robin: every variant plays once per cycle (shuffled), never the same one twice in a row,
	# and the pitch also steps through a small spread so left/right steps differ.
	var idx := BladeSfx.next_round_robin("step_" + surface, arr.size())
	_last_step_variant[surface] = idx
	var step_pitch := 1.0 + BladeSfx.next_step("step_pitch", 4) * footstep_pitch_variation
	_play_2d(arr[idx], FOLEY_BUS, _foley_db(linear_to_db(maxf(vol * footstep_volume, 0.0001)) - 6.0), _foley_pitch() * pitch_mult * step_pitch)

func _play_foley_cue(cue_name: String, db: float) -> void:
	var st := _pick(_cue_streams(cue_name))
	if st != null:
		_play_2d(st, FOLEY_BUS, _foley_db(db), _foley_pitch())

## Quiet looping ocean sound while swimming: fades toward `want`, pauses (keeping its place) once silent.
func _swim_loop_tick(delta: float, want: bool) -> void:
	want = want and swim_ocean_loop_enabled and swim_ocean_loop_volume > 0.0
	if not want and _swim_loop == null:
		return
	if want and swim_ocean_sound_path != _swim_loop_bad_path and (_swim_loop == null or not is_instance_valid(_swim_loop) or _swim_loop_path != swim_ocean_sound_path):
		if _swim_loop != null and is_instance_valid(_swim_loop):
			_swim_loop.queue_free()
		_swim_loop = null
		_swim_loop_path = swim_ocean_sound_path
		var st := _load_audio(swim_ocean_sound_path)
		if st == null:
			_swim_loop_bad_path = swim_ocean_sound_path
			push_warning("RoomCharacterSfxManager: swim loop sound not found: " + swim_ocean_sound_path)
			return
		_swim_loop = AudioStreamPlayer.new()
		_swim_loop.stream = _looping(st)
		_swim_loop.bus = _bus_or_master(SFX_BUS)
		_swim_loop.volume_db = -80.0
		add_child(_swim_loop)
		_swim_loop.play()
		_swim_loop_level = 0.0
	if _swim_loop == null or not is_instance_valid(_swim_loop):
		_swim_loop = null
		return
	var fade := swim_loop_fade_in_time if want else swim_loop_fade_out_time
	_swim_loop_level = move_toward(_swim_loop_level, 1.0 if want else 0.0, delta / maxf(fade, 0.001))
	if _swim_loop_level <= 0.0:
		_swim_loop.stream_paused = true
		return
	if _swim_loop.stream_paused:
		_swim_loop.stream_paused = false
	if not _swim_loop.playing:
		_swim_loop.play()
	_swim_loop.volume_db = linear_to_db(maxf(swim_ocean_loop_volume * _swim_loop_level, 0.0001))

func _detect_surface() -> String:
	if _surface_override != "":
		return _surface_override
	var fallback := str(_profile.get("surface", "metal"))
	if _player == null:
		return fallback
	for i in _player.get_slide_collision_count():
		var col := _player.get_slide_collision(i)
		if col == null or col.get_normal().y < 0.6:
			continue
		var obj := col.get_collider()
		if obj == null:
			continue
		var id := obj.get_instance_id()
		if not _surface_by_collider.has(id):
			_surface_by_collider[id] = _surface_from_node(obj as Node)
		var s := str(_surface_by_collider[id])
		return s if s != "" else fallback
	return fallback

func _surface_from_node(n: Node) -> String:
	var depth := 0
	while n != null and depth < 4 and n != _scene:
		for key in ["footstep_surface", "sfx_surface"]:
			if n.has_meta(key):
				return str(n.get_meta(key))
		for word in String(n.name).to_snake_case().replace("-", "_").split("_", false):
			var w := word.to_lower().rstrip("0123456789")
			if SURFACE_WORDS.has(w):
				return str(SURFACE_WORDS[w])
		n = n.get_parent()
		depth += 1
	return ""

func _update_death() -> void:
	if PlayerHealth.is_dead and not _dead:
		_dead = true
		_set_heartbeat(0.0)
		if enable_dynamic_character_sfx:
			_play_foley_cue("death", -2.0)
		_fade_out_beds(0.6)
		_clack_queue.clear()
	elif not PlayerHealth.is_dead and _dead:
		_dead = false

func _set_heartbeat(intensity: float) -> void:
	if intensity <= 0.001:
		if _heartbeat != null and is_instance_valid(_heartbeat):
			var hb := _heartbeat
			_heartbeat = null
			var tw := hb.create_tween()
			tw.tween_property(hb, "volume_db", -60.0, 0.6)
			tw.tween_callback(hb.queue_free)
		return
	if _heartbeat == null or not is_instance_valid(_heartbeat):
		var st := _pick(_cue_streams("heartbeat"))
		if st == null:
			return
		_heartbeat = AudioStreamPlayer.new()
		_heartbeat.stream = st
		_heartbeat.bus = _bus_or_master(FOLEY_BUS)
		_heartbeat.volume_db = -40.0
		add_child(_heartbeat)
		_heartbeat.finished.connect(_heartbeat.play)
		_heartbeat.play()
	_heartbeat.volume_db = move_toward(_heartbeat.volume_db, linear_to_db(maxf(heartbeat_volume, 0.0001)) + lerpf(-24.0, -12.0, intensity), 1.5)
	_heartbeat.pitch_scale = lerpf(1.05, 1.75, intensity)


# ======================================================================================================== progression / combat state

func _update_progression(delta: float) -> void:
	if _scene == null or not is_instance_valid(_scene):
		return
	var now := Time.get_ticks_msec()
	# Hits, overshield hits and the low-health heartbeat, for whichever character is playing.
	if _player != null and not _dead and enable_dynamic_character_sfx:
		var hp := PlayerHealth.current_health()
		var sh := PlayerHealth.overshield()
		if _last_hp >= 0.0 and hp < _last_hp - 0.25 and now - _hurt_msec > 120:
			_hurt_msec = now
			var k := clampf((_last_hp - hp) / maxf(PlayerHealth.max_health, 1.0) * 5.0, 0.4, 1.0)
			_play_foley_cue(str(_char_foley.get("hurt", "hurt_light")), linear_to_db(k) - 4.0)
		elif _last_shield >= 0.0 and sh < _last_shield - 0.25 and now - _hurt_msec > 120:
			_hurt_msec = now
			_play_foley_cue("shield_hit", -5.0)
		_last_hp = hp
		_last_shield = sh
		var f := PlayerHealth.fraction()
		var thr := maxf(PlayerHealth.low_health_threshold, 0.001)
		_set_heartbeat(clampf(1.0 - f / thr, 0.0, 1.0) if (low_health_heartbeat and f < thr and not PlayerHealth.is_dead) else 0.0)
	# Data Chips gained (kills, floor chips, lockers, casino / vault payouts): a chime that climbs during a streak.
	var chips := DataChips.balance
	if chips > _last_chips:
		if now - _chip_msec > 45:
			_chip_streak = _chip_streak + 1 if now - _chip_msec < 700 else 0
			_chip_msec = now
			play_cue("chip_gain", -9.0, 1.0 + 0.045 * mini(_chip_streak, 8))
	_last_chips = chips
	# EXIT lock / unlock / leaving, read from the car's own exit_locked / is_exiting.
	var el = _scene.get("exit_locked")
	if el is bool:
		if _last_exit_locked is bool and el != _last_exit_locked and not _dead:
			play_cue("exit_lock" if el else "exit_unlock", -3.0 if el else -2.0)
		_last_exit_locked = el
	if _lock_timer > 0.0:
		_lock_timer -= delta
		if _lock_timer <= 0.0 and el is bool and el and bool(_profile.get("entry_cue", true)):
			play_cue("exit_lock", -9.0) # the far door seals behind you
	var ex = _scene.get("is_exiting")
	if ex is bool:
		if ex and not _last_exiting:
			play_cue("exit_go", -4.0)
			_fade_out_beds(sfx_crossfade_time)
		_last_exiting = ex
	if _entry_timer > 0.0:
		_entry_timer -= delta
		if _entry_timer <= 0.0:
			play_cue("room_enter", -6.0)
	# Chests: hidden chests (opened) and the vault car's chests (chests_resolved).
	var cr = _scene.get("chests_resolved")
	if cr is int:
		if _last_chests_resolved >= 0 and int(cr) > _last_chests_resolved:
			play_cue("chest_open", -4.0)
		_last_chests_resolved = int(cr)
	_chest_poll -= delta
	if _chest_poll <= 0.0 and not _watched_chests.is_empty():
		_chest_poll = 0.1
		for i in range(_watched_chests.size() - 1, -1, -1):
			var c = _watched_chests[i]
			if not is_instance_valid(c):
				_watched_chests.remove_at(i)
			elif bool(c.get("opened")):
				_watched_chests.remove_at(i)
				if c is Node3D:
					play_cue_at("chest_open", (c as Node3D).global_position, 0.0)
				else:
					play_cue("chest_open", -4.0)

func _on_node_added(n: Node) -> void:
	var s = n.get_script()
	if not (s is Script):
		return
	var path := (s as Script).resource_path
	if path.ends_with("/hidden_chest.gd"):
		_watched_chests.append(n)
	elif path.ends_with("/item_pickup.gd"):
		n.tree_exiting.connect(_on_item_exiting.bind(n), CONNECT_ONE_SHOT)

func _on_item_exiting(n: Node) -> void:
	if is_instance_valid(n) and bool(n.get("_collected")):
		play_cue("item_get", -4.0)

func _car_or_mine(scene: Node, prop: String, stock: float, mine: float) -> float:
	if scene == null:
		return mine
	var v = scene.get(prop)
	if (v is float or v is int) and not is_equal_approx(float(v), stock):
		return float(v)
	return mine
