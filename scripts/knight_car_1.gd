extends Node3D
## Knight Boss Car (knight_car_1), element EARTH: the BLACK KNIGHT HALL, a ruined gothic cathedral inside a train car, built in code
## by knight_cathedral.gd from the two reference pictures (throne-room view and top-down plan): vaulted nave with wooden pews,
## side aisles behind clustered piers, stained-glass lancets (several smashed, a whiteout blizzard outside), hanging chains,
## flickering candelabras, the altar and lectern, the pipe organ, and the stepped dais with the Black Knight's throne.
## THE BLACK KNIGHT (knight_boss.gd, tagged Earth) waits seated on the throne with his greatsword planted beside him and rises when
## Space Nomad comes within black_knight_wake_distance or strikes him. Moveset (see knight_boss.gd): up from the throne he throws
## the sword away and fights bare-handed (Haymaker, Knee Rush, Spinning Backfist, Ground-Pound Tremor, Shoulder Tackle); at
## half_hp_throne_threshold the summon cutscene (cutscene camera on him, letterboxed, player held still) calls the sword back up
## through violet spell circles and he opens with the Sword Dash, then fights with Greatsword Overhead Cleave, Shadow-Wave Sweep,
## Lunging Strike and the Sword Dash. He tracks Space Nomad until just before
## each blow and draws no floor markers. Each hit deals boss_attack_damage_fraction x the move's fraction of the player's max
## health, multiplied by Elements (Earth > Water), and shoves by the boss's last_hit_knockback.
## Weapons strong against Earth deal 1.5x through Elements.blade_hit. Defeating him hides the boss bar, drops
## knight_boss_chip_reward_min..max Data Chips, knight_boss_relic_drop_count Black Knight totems (relics_live.gd reads the boss's
## relic_drop_count) and opens the EXIT door (north-west corner room, beside the altar).
## praying_peasant_count peasants (praying_peasant_npc.gd) kneel in the hall: they cower once the fight starts, flinch at his blows
## and look up when he falls; they are scenery with collision and never touch the fight, the chips or the EXIT.
## Room-entry banner "ENTERING: BLACK KNIGHT HALL" comes from the Elements autoload (registered here at runtime). Boss music:
## BossMusic.play() when he rises, stop() on defeat. One hidden chest (hidden_chest.gd). Same Laser Light Blade as the other cars;
## the scene keeps its TrainCarWobble node.

const CheatState := preload("res://scripts/cheats.gd")
const BladeSfx := preload("res://scripts/blade_sfx.gd")
const BladeWall := preload("res://scripts/blade_wall.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")
const HealthHUDScript := preload("res://scripts/health_hud.gd")
const DataChips := preload("res://scripts/data_chips.gd")
const BossScript := preload("res://scripts/knight_boss.gd")
const HiddenChest := preload("res://scripts/hidden_chest.gd")
const GPKnight := preload("res://scripts/graphics_kit/gp_knight.gd")
const Cathedral := preload("res://scripts/knight_cathedral.gd")
const Peasant := preload("res://scripts/praying_peasant_npc.gd")
const Cinematics := preload("res://scripts/knight_car_cinematics.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"
const BANNER_KEY := "knight_car_1"
const BANNER_TEXT := "ENTERING: BLACK KNIGHT HALL"
const SLASH_HALF_ANGLE_DEG := 70.0
## Car exports pushed into knight_boss.gd under the same names.
const BOSS_MOVESET_VARS := ["knight_tracking_turn_rate", "show_attack_destination_indicators", "auto_bind_best_available_animations",
	"unarmed_melee_move_count", "toss_distance", "half_hp_throne_threshold", "two_health_bars", "kneel_clip_fraction", "kneel_clip_speed", "kneel_hold_time", "second_bar_refill_time", "sword_dash_speed", "sword_dash_distance",
	"sword_dash_damage", "cleave_damage", "sweep_damage", "shadow_wave_damage", "lunge_damage", "hook_damage", "knee_damage",
	"backfist_damage", "pound_damage", "tremor_damage", "tackle_damage", "heavy_knockback", "tackle_knockback", "lunge_speed",
	"tackle_distance", "shadow_wave_reach", "tremor_radius", "hit_stop_time", "summon_sink_time", "summon_clip_speed"]

enum Phase { THRONE, RISING, FIGHT, CLEARED }

@export_group("Helper Text")
## Objective / hint lines at the bottom of the screen. Off = hidden; only prompts marked necessary (_set_key_prompt)
## still show. The ATTACK HINTS cheat also turns them back on.
@export var show_helper_prompts: bool = false
@export_group("Black Knight Hall")
## Scales the whole cathedral (floor plan and height). The throne is sized to the knight, not to this.
@export_range(0.6, 1.6, 0.01) var knight_arena_scale: float = 1.0
## How many peasants kneel praying in the hall (up to 6 places).
@export_range(0, 6, 1) var praying_peasant_count: int = 3
@export_group("Black Knight")
@export var knight_boss_max_hp: float = 40.0
## His standing height in metres (the throne is built to fit).
@export_range(2.0, 6.0, 0.05) var knight_scale: float = 3.4
## Multiplies how fast his attacks come: wind-ups and the pauses between attacks get shorter above 1, longer below.
@export_range(0.4, 2.5, 0.05) var black_knight_attack_speed: float = 1.0
## He rises from the throne when the player comes this close (metres), or as soon as he is struck.
@export var black_knight_wake_distance: float = 11.0
@export_enum("Fire", "Water", "Earth") var knight_boss_element: String = "Earth"
## Reach of his sword blows from where he stands, in metres.
@export var knight_sweep_radius: float = 4.6
## Fraction of the player's max health dealt by one boss attack (before the element multiplier).
@export_range(0.01, 1.0, 0.01) var boss_attack_damage_fraction: float = 0.2
@export var boss_move_speed: float = 3.0
@export_group("Black Knight Moveset")
## Degrees per second he turns to face Space Nomad before each move (he stops 0.1 s before the blow lands).
@export_range(60.0, 1440.0, 10.0) var knight_tracking_turn_rate: float = 420.0
## Seconds before the blow at which he stops tracking and commits.
@export_range(0.0, 0.5, 0.01) var knight_track_lock_lead: float = 0.1
## Debug only: draw the old floor wedges / lanes before his attacks. Off = no destination or trajectory markers.
@export var show_attack_destination_indicators: bool = false
## Use the best clip found for every move (the Dec 15 Mixamo set); off = plain fallback clips.
@export var auto_bind_best_available_animations: bool = true
## How many bare-handed moves he uses before the sword comes back (1-5: Haymaker, Knee Rush, Backfist, Ground-Pound, Tackle).
@export_range(1, 5, 1) var unarmed_melee_move_count: int = 5
## How far out to the side of the dais he throws the greatsword when he stands up (metres).
@export var toss_distance: float = 7.0
## Health fraction that triggers the summon cutscene (the sword comes back to him, then he opens with the Sword Dash).
@export_range(0.05, 0.95, 0.01) var half_hp_throne_threshold: float = 0.5
## Two health bars (half_hp_throne_threshold is only used when this is off): the first empties, he kneels, phase 2 starts and the bar refills.
@export var two_health_bars: bool = true
@export_range(0.05, 1.0, 0.05) var kneel_clip_fraction: float = 0.4
@export_range(0.2, 2.0, 0.05) var kneel_clip_speed: float = 0.9
@export var kneel_hold_time: float = 3.0
@export var second_bar_refill_time: float = 2.0
## Hold Space Nomad still, letterbox the picture and show the cutscene camera during the summon cutscene.
@export var half_hp_cutscene_locks_player: bool = true
## Cutscene camera: distance from the knight and height above the floor (metres).
@export var cutscene_camera_distance: float = 9.0
@export var cutscene_camera_height: float = 3.2
@export var sword_dash_speed: float = 24.0
@export var sword_dash_distance: float = 15.0
## Damage fraction of the Sword Dash (x boss_attack_damage_fraction of max health).
@export var sword_dash_damage: float = 1.2
@export var cleave_damage: float = 1.25
@export var sweep_damage: float = 0.9
@export var shadow_wave_damage: float = 0.6
@export var lunge_damage: float = 1.1
@export var hook_damage: float = 0.95
@export var knee_damage: float = 0.8
@export var backfist_damage: float = 0.75
@export var pound_damage: float = 1.0
@export var tremor_damage: float = 0.55
@export var tackle_damage: float = 0.85
## Knockback speed of his heavy hits and of the Shoulder Tackle shove.
@export var heavy_knockback: float = 12.0
@export var tackle_knockback: float = 18.0
@export var lunge_speed: float = 18.0
@export var tackle_distance: float = 9.0
@export var shadow_wave_reach: float = 14.0
@export var tremor_radius: float = 6.5
## Freeze-frame on each of his impacts (seconds).
@export_range(0.0, 0.3, 0.01) var hit_stop_time: float = 0.08
## Seconds the sword takes to sink through the floor, and playback speed of his stoop-and-draw clip, in the summon cutscene.
@export var summon_sink_time: float = 0.9
@export var summon_clip_speed: float = 1.2
@export_group("Cinematics")
## Master switch for knight_car_cinematics.gd (dark entrance, candle reveal, phase-2 windows and chandeliers).
@export var knight_cinematics_enabled: bool = true
## The dark-hall entrance cutscene. Off = the hall is lit and he wakes when you walk up, as before.
@export var knight_intro_cinematic_enabled: bool = true
@export var intro_start_delay: float = 0.9
## Seconds before the first beat of candles, and between the four beats.
@export var candle_first_delay: float = 1.3
@export var candle_interval: float = 0.9
## Seconds the camera stays on the seated knight before he wakes.
@export var reveal_hold_time: float = 1.8
## Seconds he holds the bare-handed fighting stance under his name card before the fight starts.
@export var intro_stance_time: float = 2.6
@export_range(0.0, 1.0, 0.01) var dark_ambient_energy: float = 0.1
## Moonlight through the windows while the hall is dark (share of its normal strength).
@export_range(0.0, 1.0, 0.01) var dark_window_light: float = 0.12
@export var cinematic_bar_height: float = 86.0
@export var cinematic_skippable: bool = true
@export_group("Chandelier Phase")
## Phase 2: after taking the sword back he raises it and drives it into the floor.
@export var phase2_plunge_enabled: bool = true
@export var plunge_raise_hold: float = 0.9
## Seconds he stays down on the buried sword while the windows go and the first chandelier falls.
@export var plunge_hold_time: float = 3.8
## Seconds for the shattering to travel from the nearest window to the furthest.
@export var window_blow_duration: float = 1.3
@export_range(0.3, 1.0, 0.01) var window_broken_amount: float = 0.85
## Share of the hall's candles the gust puts out.
@export_range(0.0, 1.0, 0.05) var gust_snuff_fraction: float = 0.5
@export var chandelier_height: float = 7.4
@export var chandelier_radius: float = 1.25
@export var chandelier_light_energy: float = 2.4
## Seconds after the sword goes in before the first chandelier is cut loose (inside the cutscene).
@export var chandelier_first_drop_delay: float = 1.9
## Seconds between the chandeliers that fall during the fight, and how long each one groans and sways first.
@export var chandelier_drop_interval: float = 9.0
@export var chandelier_warning_time: float = 1.6
@export var chandelier_impact_radius: float = 2.3
## Share of max health a falling chandelier takes, and the fire per tick.
@export_range(0.0, 1.0, 0.01) var chandelier_impact_damage: float = 0.2
@export var wreck_collision_radius: float = 0.9
@export var wreck_burn_radius: float = 1.7
@export_range(0.0, 0.5, 0.01) var wreck_burn_damage: float = 0.04
@export var wreck_burn_tick: float = 0.6
@export_group("Red Hair")
## How firmly the red hair-plume holds its swept-back shape (0 = limp, 1 = stiff).
@export_range(0.0, 1.0, 0.01) var red_hair_flow_stiffness: float = 0.35
## How quickly its swinging dies down (0 = swings on and on, 1 = dead still).
@export_range(0.0, 1.0, 0.01) var red_hair_flow_damping: float = 0.12
## How far the hair lags behind his movement (0 = glued to the helm, 1 = natural, above 1 = exaggerated whip on lunges).
@export_range(0.0, 2.0, 0.01) var red_hair_movement_influence: float = 1.0
@export_group("Rewards")
## Black Knight totems (relics) dropped on defeat, picked up into the Relics Slot.
@export_range(0, 3) var knight_boss_relic_drop_count: int = 1
@export var knight_boss_chip_reward_min: int = 15
@export var knight_boss_chip_reward_max: int = 25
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
@export_group("Flow")
@export var hub_scene_path: String = "res://scenes/hub.tscn"
## Next car scene (name or res:// path). Empty or missing = return to the station after the area is complete.
@export var next_level_scene: String = ""
@export var exit_transition_delay: float = 0.65

var player: CharacterBody3D
var project_font: Font
var arc_shader: Shader
var hall: Cathedral
var boss: Node3D
var peasants: Array[Node3D] = []
var cinematics: Node
var phase: int = Phase.THRONE
var exit_locked: bool = true
var is_exiting: bool = false
var next_slash_time_msec: int = 0
var combo_index: int = 0
var exit_trigger: Area3D
var exit_blocker: StaticBody3D
var exit_sub_label: Label3D
var hud: CanvasLayer
var prompt_label: Label
var banner_label: Label
var hit_label: Label
var entry_flash: ColorRect
var boss_bar_fill: ColorRect
var boss_bar_trail: ColorRect
var boss_bar_box: Control
var letterbox_top: ColorRect
var letterbox_bottom: ColorRect
var cutscene_cam: Camera3D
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

var complete_label: Label
var hit_tween: Tween
var banner_tween: Tween
var bar_tween: Tween
var _shake: float = 0.0
var _time: float = 0.0

func _ready() -> void:
	BladeSfx.configure(slash_sound_volume, hit_marker_volume, slash_pitch_variation)
	player = get_node_or_null("Player") as CharacterBody3D
	if ResourceLoader.exists(FONT_PATH):
		project_font = load(FONT_PATH) as Font
	arc_shader = _make_arc_shader()
	_register_banner()
	hall = Cathedral.new()
	hall.build(self, knight_arena_scale, knight_scale)
	_build_exit()
	_build_hud()
	var health_hud: CanvasLayer = HealthHUDScript.new()
	health_hud.name = "HealthHUD"
	add_child(health_hud)
	if player != null:
		player.global_position = hall.player_start
		player.set("jump_enabled", true)
		if player.has_method("set_controls_enabled"):
			player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	_spawn_boss()
	_spawn_peasants()
	GPKnight.apply(self) # Graphics Pass (visual only)
	_spawn_cinematics()
	_warm_up_slash_arc()
	var chest_at := hall.hidden_chest_area.get_center()
	HiddenChest.spawn(self, Vector3(chest_at.x, 0.0, chest_at.y), 0.6, hall.hidden_chest_area) # one hidden chest, random spot
	_set_prompt("APPROACH THE THRONE")
	entry_flash.color = Color(0.03, 0.02, 0.05, 1.0)
	create_tween().tween_property(entry_flash, "color:a", 0.0, 0.9)

## Room-entry banner text for this car, read by the Elements autoload a moment after the scene starts.
func _register_banner() -> void:
	var el := get_node_or_null("/root/Elements")
	if el == null:
		return
	var names = el.get("car_names")
	if names is Dictionary:
		names[BANNER_KEY] = BANNER_TEXT

# ---------------------------------------------------------------- EXIT

func _make_label3d(text: String, size: int, pixel: float, col: Color, outline: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = col
	l.outline_modulate = outline
	l.outline_size = 14
	if project_font != null:
		l.font = project_font
	add_child(l)
	return l

## The hall builds the door itself (two iron-bound leaves in the north-west corner room); this adds the sign, the trigger
## behind it and the blocker that keeps it shut until the knight is down.
func _build_exit() -> void:
	var s := knight_arena_scale
	var c: Vector3 = hall.exit_center
	var title := _make_label3d("EXIT", 124, 0.0062 * s, Color(1.9, 0.6, 1.7), Color(0.35, 0.15, 0.6))
	title.position = hall.exit_label_pos
	exit_sub_label = _make_label3d("LOCKED // BOSS", 44, 0.0042 * s, Color(0.32, 1.85, 2.25), Color(0.05, 0.2, 0.3))
	exit_sub_label.outline_size = 8
	exit_sub_label.position = hall.exit_label_pos - Vector3(0.0, 0.62 * s, 0.0)
	exit_trigger = Area3D.new()
	exit_trigger.position = c + Vector3(0.0, 1.9 * s, -1.9 * s)
	var tcs := CollisionShape3D.new()
	var tshape := BoxShape3D.new()
	tshape.size = Vector3(2.6, 3.8, 2.4) * s
	tcs.shape = tshape
	exit_trigger.add_child(tcs)
	add_child(exit_trigger)
	exit_blocker = StaticBody3D.new()
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(2.9, 5.0, 0.5) * s
	bcs.shape = bshape
	exit_blocker.add_child(bcs)
	exit_blocker.position = c + Vector3(0.0, 2.5 * s, 0.15 * s)
	add_child(exit_blocker)

func _unlock_exit() -> void:
	exit_locked = false
	if exit_blocker != null:
		exit_blocker.queue_free()
		exit_blocker = null
	# The seal burns off and both leaves swing inward.
	if hall.exit_seal_mat != null:
		create_tween().tween_property(hall.exit_seal_mat, "albedo_color", Color(0.4, 2.2, 1.2), 0.5)
	for d: Node3D in hall.exit_doors:
		var sd := 1.0 if String(d.name).ends_with("R") else -1.0
		var tw := create_tween()
		tw.tween_interval(0.35)
		tw.tween_property(d, "rotation:y", -sd * 1.9, 1.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if hall.exit_light != null:
		hall.exit_light.light_color = Color(0.4, 1.0, 0.75)
		create_tween().tween_property(hall.exit_light, "light_energy", 2.4, 1.2)
	if exit_sub_label != null:
		exit_sub_label.text = "NEXT CAR" if _resolve_next_level_path() != "" else "RETURN TO STATION"
	_set_prompt("WALK INTO THE EXIT")
	_show_banner("EXIT UNLOCKED")

# ---------------------------------------------------------------- boss

func _spawn_boss() -> void:
	boss = BossScript.new()
	boss.name = "enemy_black_knight"
	boss.set("player", player)
	boss.set("enemy_element", knight_boss_element)
	boss.set("max_hp", knight_boss_max_hp)
	boss.set("model_scale", knight_scale)
	boss.set("move_speed", boss_move_speed)
	boss.set("attack_speed", black_knight_attack_speed)
	for v: String in BOSS_MOVESET_VARS:
		boss.set(v, get(v))
	boss.set("track_lock_lead", knight_track_lock_lead)
	boss.set("relic_drop_count", knight_boss_relic_drop_count)
	boss.set("melee_radius", knight_sweep_radius)
	boss.set("hair_stiffness", red_hair_flow_stiffness)
	boss.set("hair_damping", red_hair_flow_damping)
	boss.set("hair_movement_influence", red_hair_movement_influence)
	boss.set("bounds", hall.boss_bounds)
	boss.set("obstacles", hall.obstacles)
	boss.set("obstacle_rects", hall.obstacle_rects)
	boss.set("descend_to", hall.descend_to)
	boss.set("sword_plant", hall.sword_plant)
	boss.set("intro_stance_time", intro_stance_time if knight_cinematics_enabled and knight_intro_cinematic_enabled else 0.0)
	boss.set("phase2_plunge_enabled", phase2_plunge_enabled and knight_cinematics_enabled)
	boss.set("plunge_raise_hold", plunge_raise_hold)
	boss.set("plunge_hold_time", plunge_hold_time)
	boss.transform = hall.throne_xf
	boss.connect("defeated", _on_boss_defeated)
	boss.connect("hit_player", _on_boss_hit_player)
	boss.connect("hp_changed", _on_boss_hp_changed)
	boss.connect("attack_started", _on_boss_attack_started)
	boss.connect("shake", _on_boss_shake)
	boss.connect("engaged", _on_boss_engaged)
	boss.connect("awakened", _on_boss_awakened)
	boss.connect("phase_changed", _on_boss_phase_changed)
	boss.connect("cutscene_started", _on_boss_cutscene_started)
	boss.connect("cutscene_finished", _on_boss_cutscene_finished)
	add_child(boss)

## Dark entrance, candle reveal and the phase-2 windows and chandeliers (knight_car_cinematics.gd).
func _spawn_cinematics() -> void:
	if not knight_cinematics_enabled or boss == null:
		return
	cinematics = Cinematics.new()
	cinematics.name = "KnightCinematics"
	for v: String in Cinematics.TUNABLES:
		cinematics.set(v, get(v))
	cinematics.set("intro_enabled", knight_intro_cinematic_enabled)
	cinematics.call("setup", self, hall, boss, player)
	add_child(cinematics)

func _on_boss_engaged() -> void:
	phase = Phase.RISING
	BossMusic.play()
	_show_banner(CheatState.display_name("THE BLACK KNIGHT") + " RISES")
	_set_prompt("GET CLEAR OF THE THRONE")
	boss_bar_box.visible = true
	create_tween().tween_property(boss_bar_box, "modulate:a", 1.0, 0.8)
	for p in peasants:
		p.call("set_mood", Peasant.Mood.COWER)
		p.call("flinch", 1.0)

func _on_boss_awakened() -> void:
	phase = Phase.FIGHT
	_set_prompt("LEFT CLICK TO SLASH // DEFEAT " + CheatState.display_name("THE BLACK KNIGHT"))

## He throws the sword away / summons it back.
func _on_boss_phase_changed(phase_name: String) -> void:
	if phase_name == "unarmed":
		_show_banner(CheatState.display_name("THE BLACK KNIGHT") + " CASTS ASIDE HIS BLADE")
	else:
		_show_banner(CheatState.display_name("THE BLACK KNIGHT") + " RECLAIMS HIS BLADE")

## knight_half_hp_cutscene: bars slide in, Space Nomad is held still and a camera frames the knight while he calls the sword.
func _on_boss_cutscene_started() -> void:
	if not half_hp_cutscene_locks_player:
		return
	if cinematics != null and bool(cinematics.call("phase2_started")):
		return
	_set_letterbox(true)
	if player != null and player.has_method("set_controls_enabled") and not PlayerHealth.is_dead:
		player.call("set_controls_enabled", false, false)
	_start_cutscene_camera()

func _on_boss_cutscene_finished() -> void:
	if not half_hp_cutscene_locks_player:
		return
	if cinematics != null and bool(cinematics.call("phase2_finished")):
		return
	_set_letterbox(false)
	_end_cutscene_camera()
	if player != null and player.has_method("set_controls_enabled") and not PlayerHealth.is_dead and not is_exiting:
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")

## Swings a camera in from the player's view to a low three-quarter shot of the knight, on Space Nomad's side of him.
func _start_cutscene_camera() -> void:
	if boss == null or not is_instance_valid(boss):
		return
	var pcam := player.get("player_camera") as Camera3D if player != null else null
	cutscene_cam = Camera3D.new()
	cutscene_cam.name = "KnightCutsceneCam"
	cutscene_cam.fov = 55.0
	add_child(cutscene_cam)
	if pcam != null:
		cutscene_cam.global_transform = pcam.global_transform
		cutscene_cam.fov = pcam.fov
	cutscene_cam.make_current()
	var tw := create_tween().set_parallel(true)
	tw.tween_method(_frame_knight, 0.0, 1.0, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(cutscene_cam, "fov", 50.0, 0.9)

## Places the cutscene camera between where it started (u = 0) and its shot of the knight (u = 1); _process keeps it on him.
func _frame_knight(u: float) -> void:
	if cutscene_cam == null or boss == null or not is_instance_valid(boss):
		return
	var shot := _knight_shot()
	if not cutscene_cam.has_meta("from"):
		cutscene_cam.set_meta("from", cutscene_cam.global_transform)
	var from: Transform3D = cutscene_cam.get_meta("from")
	cutscene_cam.global_transform = from.interpolate_with(shot, u)
	cutscene_cam.set_meta("u", u)

func _knight_shot(push: float = 0.0) -> Transform3D:
	var bp := boss.global_position
	var to_p := player.global_position - bp if player != null else Vector3.FORWARD
	to_p.y = 0.0
	var dir := to_p.normalized() if to_p.length() > 0.1 else Vector3(sin(boss.rotation.y), 0.0, cos(boss.rotation.y))
	dir = dir.rotated(Vector3.UP, deg_to_rad(28.0))
	var eye := bp + dir * maxf(cutscene_camera_distance - push, 3.0) + Vector3(0.0, cutscene_camera_height, 0.0)
	var look := bp + Vector3(0.0, knight_scale * 0.42, 0.0)
	return Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)

func _end_cutscene_camera() -> void:
	if cutscene_cam == null:
		return
	var pcam := player.get("player_camera") as Camera3D if player != null else null
	if pcam != null:
		pcam.make_current()
	cutscene_cam.queue_free()
	cutscene_cam = null

func _set_letterbox(on: bool) -> void:
	if letterbox_top == null:
		return
	var h := 86.0 if on else 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(letterbox_top, "offset_bottom", h, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(letterbox_bottom, "offset_top", -h, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _on_boss_hp_changed(hp: float, max_hp: float) -> void:
	var f := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	if boss_bar_fill != null:
		# The bar itself slides to the new value quickly; the pale trail behind it follows a moment later.
		if bar_tween != null and bar_tween.is_valid():
			bar_tween.kill()
		bar_tween = create_tween()
		bar_tween.tween_property(boss_bar_fill, "anchor_right", f, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if boss_bar_trail != null:
		var tw := create_tween()
		tw.tween_interval(0.25)
		tw.tween_property(boss_bar_trail, "anchor_right", f, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _on_boss_attack_started(attack_name: String) -> void:
	if CheatState.show_attack_hints(): # boss attack captions: tutorial only unless the ATTACK HINTS cheat is on
		_set_prompt("%s // ROLL, JUMP OR GET CLEAR" % attack_name)

## His blows shake the picture and make the peasants start.
func _on_boss_shake(strength: float) -> void:
	_shake = maxf(_shake, clampf(strength, 0.0, 1.0))
	if strength >= 0.4:
		for p in peasants:
			p.call("flinch", strength)

func _on_boss_hit_player(_src: Node3D, fraction: float) -> void:
	if is_exiting or player == null or PlayerHealth.is_dead:
		return
	# Earth attacks deal the element multiplier against the player's element (Earth > Water = 1.5x).
	var mult := Elements.get_multiplier(knight_boss_element, Elements.starting_weapon_element)
	var dmg := PlayerHealth.max_health * boss_attack_damage_fraction * fraction * mult
	if not PlayerHealth.damage(dmg):
		return # rolling i-frames
	_show_banner("HIT // -%d HP" % int(round(dmg)))
	_shake = maxf(_shake, 0.3)
	var away := player.global_position - boss.global_position
	away.y = 0.0
	var shove := float(boss.get("last_hit_knockback")) if boss.get("last_hit_knockback") != null else 7.0
	if away.length_squared() > 0.0001:
		player.velocity += away.normalized() * shove
	if not PlayerHealth.is_dead and player.has_method("play_action_clip"):
		player.call("play_action_clip", &"hit_chest", 1.0)

func _on_boss_defeated(b: Node3D) -> void:
	phase = Phase.CLEARED
	BossMusic.stop()
	_show_banner(CheatState.display_name("BLACK KNIGHT") + " DEFEATED")
	if boss_bar_box != null:
		boss_bar_box.visible = false
	_spawn_chip_reward(b.global_position + Vector3(0.0, 1.0, 0.0))
	_unlock_exit()
	for p in peasants:
		p.call("set_mood", Peasant.Mood.RELIEF)
	if hall.throne_glow != null:
		create_tween().tween_property(hall.throne_glow, "light_energy", 0.5, 3.0)

func _spawn_chip_reward(origin: Vector3) -> void:
	var lo := mini(knight_boss_chip_reward_min, knight_boss_chip_reward_max)
	var hi := maxi(knight_boss_chip_reward_min, knight_boss_chip_reward_max)
	var count := randi_range(lo, hi)
	var chip_script: Script = load(DataChips.PICKUP_SCRIPT_PATH) # once per burst, not once per chip
	for i in count:
		var chip := Node3D.new()
		chip.set_script(chip_script)
		chip.set("magnet_radius", DataChips.chip_magnet_radius)
		chip.set("is_magenta", i % 2 == 1)
		add_child(chip)
		var ang := randf() * TAU
		chip.global_position = origin + Vector3(cos(ang) * 0.3, 0.1, sin(ang) * 0.3)
		chip.set("burst_velocity", Vector3(cos(ang) * randf_range(1.2, 3.8), randf_range(2.4, 4.6), sin(ang) * randf_range(1.2, 3.8)))

# ---------------------------------------------------------------- peasants

func _spawn_peasants() -> void:
	var folk := "res://animations/mixamo/casino/%s.fbx"
	var looks := [
		{"model": folk % "Martha", "headscarf": false, "tint": Color(0.8, 0.72, 0.66), "tunic": Color(0.42, 0.33, 0.23), "hood": Color(0.33, 0.27, 0.2), "under": Color(0.27, 0.22, 0.17), "height": 1.62, "breath": 4.2},
		{"model": folk % "Louise", "headscarf": true, "tint": Color(0.78, 0.72, 0.7), "tunic": Color(0.36, 0.33, 0.29), "hood": Color(0.47, 0.41, 0.32), "under": Color(0.24, 0.23, 0.21), "height": 1.58, "breath": 3.6},
		{"model": folk % "Leonard", "headscarf": false, "tint": Color(0.76, 0.68, 0.6), "tunic": Color(0.34, 0.27, 0.19), "hood": Color(0.24, 0.21, 0.17), "under": Color(0.2, 0.17, 0.13), "height": 1.74, "breath": 5.0},
	]
	var obstacles: Array = boss.get("obstacles")
	for i in mini(praying_peasant_count, hall.peasant_spots.size()):
		var spot: Array = hall.peasant_spots[i]
		var look: Dictionary = looks[int(spot[2]) % looks.size()]
		var p := Node3D.new()
		p.set_script(Peasant)
		p.name = "praying_peasant_npc_%d" % (i + 1)
		p.set("model_path", look["model"])
		p.set("headscarf", look["headscarf"])
		p.set("under_color", look["under"])
		p.set("tint", look["tint"])
		p.set("tunic_color", look["tunic"])
		p.set("hood_color", look["hood"])
		p.set("height", look["height"])
		p.set("breath_period", look["breath"])
		p.set("seed_value", i + 1)
		p.position = spot[0]
		p.rotation.y = float(spot[1])
		add_child(p)
		peasants.append(p)
		# The knight walks round them rather than through them.
		var at: Vector3 = spot[0]
		obstacles.append([Vector2(at.x, at.z), 0.7])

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
	hud.name = "KnightHUD"
	hud.layer = 6
	add_child(hud)
	entry_flash = ColorRect.new()
	entry_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	entry_flash.color = Color(0, 0, 0, 0)
	entry_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(entry_flash)
	# Cinema bars for the half-health throne cutscene (zero height until it starts).
	letterbox_top = ColorRect.new()
	letterbox_top.color = Color(0.0, 0.0, 0.0, 1.0)
	letterbox_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	letterbox_top.offset_bottom = 0.0
	letterbox_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(letterbox_top)
	letterbox_bottom = ColorRect.new()
	letterbox_bottom.color = Color(0.0, 0.0, 0.0, 1.0)
	letterbox_bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	letterbox_bottom.offset_top = 0.0
	letterbox_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(letterbox_bottom)
	# Boss bar: wide, top centre, clear of the top-right AGE / DATA CHIPS counters. Hidden until he rises.
	boss_bar_box = Control.new()
	boss_bar_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_bar_box.offset_left = -340.0
	boss_bar_box.offset_right = 340.0
	boss_bar_box.offset_top = 22.0
	boss_bar_box.offset_bottom = 98.0
	boss_bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.modulate.a = 0.0
	boss_bar_box.visible = false
	hud.add_child(boss_bar_box)
	var name_l := Label.new()
	name_l.text = CheatState.display_name("BLACK KNIGHT")
	name_l.set_anchors_preset(Control.PRESET_TOP_WIDE)
	name_l.offset_bottom = 38.0
	_style_label(name_l, 32, Color(0.95, 0.86, 1.0), Color(0.2, 0.04, 0.3))
	boss_bar_box.add_child(name_l)
	var frame := ColorRect.new()
	frame.color = Color(0.62, 0.4, 0.9, 0.95)
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_top = 42.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.add_child(frame)
	var back := ColorRect.new()
	back.color = Color(0.05, 0.02, 0.07, 0.95)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.offset_top = 45.0
	back.offset_left = 3.0
	back.offset_right = -3.0
	back.offset_bottom = -3.0
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_box.add_child(back)
	boss_bar_trail = ColorRect.new()
	boss_bar_trail.color = Color(1.0, 0.9, 0.95, 0.9)
	boss_bar_trail.anchor_right = 1.0
	boss_bar_trail.anchor_bottom = 1.0
	boss_bar_trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(boss_bar_trail)
	boss_bar_fill = ColorRect.new()
	boss_bar_fill.color = Color(0.78, 0.1, 0.16)
	boss_bar_fill.anchor_right = 1.0
	boss_bar_fill.anchor_bottom = 1.0
	boss_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(boss_bar_fill)
	prompt_label = _make_label(-230.0, -170.0, 26, Color(0.92, 0.8, 1.0), Color(0.12, 0.04, 0.18), Control.PRESET_CENTER_BOTTOM)
	banner_label = _make_label(-180.0, -120.0, 38, Color(1.0, 0.88, 0.95), Color(0.28, 0.05, 0.2), Control.PRESET_CENTER)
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

# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	_time += delta
	if hall != null:
		hall.update(delta)
	if cutscene_cam != null and float(cutscene_cam.get_meta("u", 0.0)) >= 1.0 and boss != null and is_instance_valid(boss):
		# Hold the shot on him and push in slowly while he summons the sword.
		var push := float(cutscene_cam.get_meta("push", 0.0)) + delta * 0.35
		cutscene_cam.set_meta("push", push)
		cutscene_cam.global_transform = _knight_shot(push)
	_update_shake(delta)
	if player == null or is_exiting or PlayerHealth.is_dead:
		return
	if phase == Phase.THRONE and boss != null and is_instance_valid(boss):
		var gap := player.global_position - boss.global_position
		gap.y = 0.0
		if gap.length() <= black_knight_wake_distance and (cinematics == null or not bool(cinematics.get("holds_wake"))):
			boss.call("wake")
	if not exit_locked and exit_trigger != null and exit_trigger.overlaps_body(player):
		_complete_car()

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

# ---------------------------------------------------------------- exit flow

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

## Performance: the slash arc's shader used to compile on the first swing (a visible hitch). One tiny arc is drawn for two frames
## behind the entry flash while the room loads, then freed. Looks and timing of real slashes are unchanged.
func _warm_up_slash_arc() -> void:
	if arc_shader == null or player == null:
		return
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.05, 0.05)
	var mat := ShaderMaterial.new()
	mat.shader = arc_shader
	mat.set_shader_parameter("tint", Elements.slash_tint())
	qm.material = mat
	mi.mesh = qm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = player.global_position + Vector3(0.0, 1.0, -0.6)
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(mi):
		mi.queue_free()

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
