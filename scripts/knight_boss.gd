extends Node3D
## The Black Knight: boss of the Black Knight Hall (knight_car_1, user name knight_boss_1), element Earth. He waits seated on his
## throne exactly as in the reference picture (left forearm along the armrest, right hand closed round the grip of his greatsword,
## which stands upright beside the throne with its point on the dais), then rises once Space Nomad comes close or strikes him,
## walks down the steps and fights.
##   Look     : the Mixamo knight (Paladin J Nordstrom) under a black-plate overlay with pulsing violet veins (knight_armor.gdshader),
##              iron spikes on helm and shoulders, burning violet eyes, a torn crimson cape, drifting dark wisps, and a long red
##              hair-plume simulated as spring chains.
## Dec 15 overhaul. Before every move he turns to face Space Nomad at knight_tracking_turn_rate right up to track_lock_lead
## (0.1 s) before the blow, then commits. Nothing is drawn on the floor (show_attack_destination_indicators = false): the tells
## are his stance, the armour veins charging, the charge sound and, for the backfist, a dark glint on the gauntlet.
##   SWORD TOSS (start)   the moment he is up from the throne he looks down on Space Nomad and throws the greatsword away
##                        ("Throw"): it spins out over the hall and sticks in the floor beside the dais. He comes down the
##                        steps bare-handed and fights with the first unarmed_melee_move_count of:
##                        GAUNTLET HAYMAKER ("Right Hook"), KNEE RUSH ("Flying Knee Punch Combo", step-in), SPINNING BACKFIST
##                        ("Standing Melee Attack Backhand", wide, dark glint), GROUND-POUND TREMOR ("Mutant Jump Attack" + a
##                        short tremor ring), SHOULDER TACKLE ("Defender" running tackle, big shove).
##   HALF HEALTH          knight_half_hp_cutscene(): at half_hp_throne_threshold the camera goes to him, he raises a hand
##                        ("Standing 1H Cast Spell 01"), the sword sinks through a violet spell circle where it stands and
##                        rises out of a second circle at his feet; he stoops and draws it up ("Unarmed Grab Torch From
##                        Floor") and opens with the SWORD DASH ("Great Sword High Spin Attack": dashes at sword_dash_speed,
##                        ends in a spinning cut). He cannot be hurt during the cutscene.
##   ARMED (after)        GREATSWORD OVERHEAD CLEAVE ("Great Sword Downward Slash": narrow, long, heavy; sidestep or roll),
##                        SHADOW-WAVE SWEEP ("Standing Melee Attack 360 Low" + a crescent of shadow racing down the lane:
##                        jump or roll it), LUNGING STRIKE ("Great Sword Slide Attack": charges down the locked lane), SWORD DASH.
## Every blow lands with hit-stop and camera shake; no move comes twice in a row; close / mid / far range have their own picks.
## The car owns damage numbers, the boss bar and rewards; this script only reports through its signals (last_hit_knockback says
## how hard the hit that just landed shoves). relics_live.gd drops relic_drop_count Black Knight totems when he dies.
## run_manager.gd and enemy_health_bars.gd know this script by its file name. Clips: assets/enemies/black_knight/
## black_knight_clips.res (scripts/tools/build_black_knight.gd); falls back to the Lord of Snow set if it is missing.

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D, damage_fraction: float)
signal hp_changed(hp: float, max_hp: float)
signal attack_started(attack_name: String)
signal shake(strength: float)
## He has noticed the player and is getting up (the car starts the music and shows the bar).
signal engaged
## He has reached the floor and the fight is on.
signal awakened
## "unarmed" when he throws the sword down, "armed" when he takes it up again on the throne.
signal phase_changed(phase_name: String)
## The half-health throne cutscene begins / ends (the car letterboxes the picture in between).
signal cutscene_started
signal cutscene_finished
## Phase 2: the point of the summoned greatsword has just been driven into the floor at `at` (the car blows the windows in).
signal sword_plunged(at: Vector3)

enum State { DORMANT, WAKING, RISING, DESCEND, ROAR, PACE, WINDUP, MOVE, STRIKE, RECOVER, TOSS, CUTSCENE, DEAD }
enum Atk { CLEAVE, SWEEP, LUNGE, DASH, HOOK, KNEE, BACKFIST, POUND, TACKLE }

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const Pose := preload("res://scripts/mixamo_pose.gd")
const Mats := preload("res://scripts/broken_car_materials.gd")
const Kit := preload("res://scripts/lost_city_meshes.gd")
const CLIPS_PATH := "res://assets/enemies/black_knight/black_knight_clips.res"
const FALLBACK_CLIPS_PATH := "res://assets/enemies/lord_of_snow/lord_of_snow_clips.res"
const DIR := "res://assets/knight_hall/"
const CLOTH_SHADER := "res://assets/frost_throne/banner.gdshader"
const VIOLET := Color(1.5, 0.45, 2.8)
## Sword in the gripping hand (hand-bone space, model units / degrees): the same grip the greatsword clips were tuned with.
const GRIP_OFFSET := Vector3(0.0, 0.08, 0.02)
const GRIP_ROT := Vector3(0.0, 0.0, 90.0)
const HAIR_STRANDS := 12
const HAIR_POINTS := 16
## The plume is simulated in fixed steps of this many seconds.
const HAIR_STEP := 1.0 / 60.0
## Pull of the rest-curve spring (1/s^2 per unit of red_hair_flow_stiffness weight).
const HAIR_SPRING := 1800.0
const ATK_NAMES := ["GREATSWORD OVERHEAD CLEAVE", "SHADOW-WAVE SWEEP", "LUNGING STRIKE", "SWORD DASH", "GAUNTLET HAYMAKER", "KNEE RUSH", "SPINNING BACKFIST", "GROUND-POUND TREMOR", "SHOULDER TACKLE"]
## The bare-handed moves in order; unarmed_melee_move_count takes the first N.
const UNARMED_MOVES := [Atk.HOOK, Atk.KNEE, Atk.BACKFIST, Atk.POUND, Atk.TACKLE]
## Best clip first; the last one is the plain fallback (used alone when auto_bind_best_available_animations is off).
const ROLE_WANTS := {
	Atk.CLEAVE: ["cleave", "cleave_alt"],
	Atk.SWEEP: ["sweep", "sweep_alt"],
	Atk.LUNGE: ["lunge", "slam"],
	Atk.DASH: ["dash", "lunge", "cleave_alt"],
	Atk.HOOK: ["hook", "backfist"],
	Atk.KNEE: ["knee", "hook"],
	Atk.BACKFIST: ["backfist", "hook"],
	Atk.POUND: ["pound", "hook"],
	Atk.TACKLE: ["tackle", "knee"],
}

# ---------------------------------------------------------------- set by the car before add_child
var player: Node3D
var enemy_element: String = "Earth"
var max_hp: float = 60.0
var hp: float = 60.0
var alive: bool = true
## True until he has come down from the throne; blade hits before that only wake him.
var dormant: bool = true
## Standing height in metres.
var model_scale: float = 3.4
var move_speed: float = 3.0
## Multiplies how fast his attacks come (wind-ups and the pauses between attacks shorten above 1).
var attack_speed: float = 1.0
var melee_radius: float = 4.6
var cleave_half_angle_deg: float = 34.0
var sweep_half_angle_deg: float = 140.0
var lunge_max: float = 11.0
var lunge_half_width: float = 1.7
## Hair-plume springs: how strongly the locks hold their swept-back shape (0 = limp, 1 = stiff), how quickly swinging dies down
## (0 = swings for ever, 1 = dead), and how much of his movement the locks lag behind (0 = glued to the helm, 1 = full inertia,
## above 1 = exaggerated whip).
var hair_stiffness: float = 0.35
var hair_damping: float = 0.12
var hair_movement_influence: float = 1.0

# ---------------------------------------------------------------- Dec 15 moveset tunables (pushed in by knight_car_1.gd)
## Degrees per second he turns to face Space Nomad while tracking before a move.
var knight_tracking_turn_rate: float = 420.0
## He stops tracking this many seconds before the blow lands (0.1 = locks in right before the swing).
var track_lock_lead: float = 0.1
var show_attack_destination_indicators: bool = false
var auto_bind_best_available_animations: bool = true
## How many of the five bare-handed moves he uses (1-5, in UNARMED_MOVES order).
var unarmed_melee_move_count: int = 5
## How far out to the side of the dais he throws the greatsword when he gets up (metres).
var toss_distance: float = 7.0
## Health fraction that starts the sword-summoning cutscene (knight_half_hp_cutscene).
var half_hp_throne_threshold: float = 0.5
## Two health bars: emptying the first one drops him to one knee (he looks dead), then the summon cutscene plays and the bar refills for phase 2.
## Off = the old behaviour (one bar, summon cutscene at half_hp_throne_threshold).
var two_health_bars: bool = true
## Share of the "death" clip played before he is held kneeling (the clip's low point on one knee), and seconds he stays down.
var kneel_clip_fraction: float = 0.4
var kneel_clip_speed: float = 0.9
var kneel_hold_time: float = 3.0
## Seconds the second bar takes to refill once the phase-2 cutscene starts.
var second_bar_refill_time: float = 2.0
var _bar1_down: bool = false
var _hold_t: float = 0.0
var _kneel_held: bool = false
var _kneel_hold_at: float = 0.0
## Seconds of each wind-up at attack_speed 1 (tracking runs until track_lock_lead before the end of it).
var cleave_windup: float = 0.85
var sweep_windup: float = 0.8
var lunge_windup: float = 0.7
var sword_dash_windup: float = 0.55

# ---------------------------------------------------------------- boss_effect_telegraphs (Dec 16)
## Elden Ring-style diegetic telegraphs (scripts/boss_effect_telegraphs.gd): heavy stone-dust tremors, dark shadow air currents, greatsword/gauntlet motion cues, charged Sword Dash opening phase 2.
## No exact landing circles / trajectory lines; 1-2 moves get a deliberate, readable charge wind-up.
const BossEffectTelegraphs := preload("res://scripts/boss_effect_telegraphs.gd")
@export_group("Effect Telegraphs")
@export var telegraph_effects_enabled: bool = true
## Off = no exact target circles, landing bullseyes or trajectory lines (true also turns this boss's old markers back on).
@export var show_exact_target_markers: bool = false
@export_range(0.0, 2.0, 0.05) var telegraph_effect_intensity: float = 1.0
## Stretches ONLY the deliberately charged moves below (1 = as tuned, 1.5 = half again as long to read).
@export var windup_charge_duration_multiplier: float = 1.0
## Per-move wind-up / telegraph timing (x that move's wind-up; 1 = unchanged, <1 snappier, >1 slower).
@export var telegraph_timing_multipliers: Dictionary = {"CLEAVE": 1.0, "SWEEP": 0.94, "LUNGE": 0.9, "DASH": 0.84, "HOOK": 1.04, "KNEE": 0.82, "BACKFIST": 1.1, "POUND": 1.0, "TACKLE": 1.15}
## The deliberately charged moves and how much longer their wind-up is than before (x windup_charge_duration_multiplier).
@export var charged_windup_moves: Dictionary = {"CLEAVE": 1.4, "POUND": 1.5}
## Keeps feet / knees / fists out of the floor during every clip (scripts/boss_ground_guard.gd).
@export var ground_guard_enabled: bool = true
## Ground-Pound: when the leap clip is sped up to fit a short hop, its jump height is cut to (1 / speed) ^ this power
## (0 = always the clip's full height), but never below pound_leap_min_height of it. Timing and reach do not change.
@export var pound_leap_height_power: float = 1.5
@export_range(0.05, 1.0, 0.05) var pound_leap_min_height: float = 0.2
## Shortest cross-fade (seconds) between any two of his animations: higher = smoother, lower = snappier.
@export var animation_blend_min: float = 0.22
var _fx: Node3D
var _ground_guard: Node

func _tele_k(move: String) -> float:
	var k := float(telegraph_timing_multipliers.get(move, 1.0))
	if charged_windup_moves.has(move):
		k *= float(charged_windup_moves[move]) * windup_charge_duration_multiplier
	return maxf(k, 0.05)

func _make_fx(theme: String) -> void:
	_fx = BossEffectTelegraphs.new()
	add_child(_fx)
	_fx.setup(theme, telegraph_effects_enabled, telegraph_effect_intensity, show_exact_target_markers)
	# boss_ground_guard: no limb sinks through the floor, lifts ease in/out, blends never shorter than animation_blend_min
	_ground_guard = preload("res://scripts/boss_ground_guard.gd").new()
	_ground_guard.ground_guard_enabled = ground_guard_enabled
	_ground_guard.default_blend_time = animation_blend_min
	add_child(_ground_guard)
## Seconds of the deliberately charged Sword Dash that opens his 50% HP phase (right after the sword-summon cutscene):
## the blade is drawn back and fills with dark earth/shadow energy, he tracks Space Nomad until track_lock_lead, then lunges.
@export var knight_phase2_sword_dash_charge_time: float = 2.2
## Clip time (fraction of the push-off point) where the charged dash holds its drawn-back pose.
@export_range(0.1, 0.95, 0.05) var knight_phase2_dash_hold_fraction: float = 0.6
const ATK_KEYS := ["CLEAVE", "SWEEP", "LUNGE", "DASH", "HOOK", "KNEE", "BACKFIST", "POUND", "TACKLE"]
var _opening_dash_pending: bool = false
var _charged_dash: bool = false
var _dash_hold_at: float = 0.0
var _pose_pitch: float = 0.0
var _pose_yaw: float = 0.0
var _pose_roll: float = 0.0
var _pose_dip: float = 0.0
var _base_holder_y: float = 0.0
var _sweep_dir: float = 1.0

func _set_knight_tint(col: Color) -> void:
	if _glow != null:
		_glow.light_color = col
	if _eye_light != null:
		_eye_light.light_color = col
	if _eye_mat != null:
		_eye_mat.albedo_color = col * 1.35

func _reset_windup_pose() -> void:
	_pose_pitch = 0.0
	_pose_yaw = 0.0
	_pose_roll = 0.0
	_pose_dip = 0.0

func _sword_mid() -> Vector3:
	return Vector3(0.0, _sword_len * 0.55, 0.0)

func _fist_anchor() -> Node3D:
	return _content(_hand) if _hand != null else self

## Called as each wind-up starts: distinct color, weapon/gauntlet cue, pose and sound per move; never a floor outline.
func _telegraph_attack(a: int) -> void:
	if _fx == null:
		return
	var w := _windup
	var f := _lock_dir
	var sw: Node3D = _sword if _sword != null and _armed else null
	match a:
		Atk.CLEAVE: # CHARGED: abyss-violet sparks pour up the raised greatsword + heavy steel scrape
			_set_knight_tint(_fx.theme_light("abyss"))
			if sw != null:
				_fx.charge(sw, _sword_mid(), w, "abyss", 0.95)
				_fx.limb_arc_sparks(sw, _sword_mid(), Vector3(0.0, 1.0, -0.2), w, "abyss", 1.35)
			_fx.windup_sfx(global_position, "metallic_scrape", 0.76, -2.5)
		Atk.SWEEP: # neon-magenta blade glint + lateral gale on the coiled flank + rising edge whine
			_sweep_dir = 1.0 if randf() < 0.5 else -1.0
			_set_knight_tint(_fx.theme_light("magenta"))
			if sw != null:
				_fx.edge_glint(sw, _sword_mid(), w, "magenta", _sword_len)
			_fx.sweep_air(global_position, f, _sweep_dir, melee_radius, sweep_half_angle_deg * 2.0, w, "magenta", 1.2)
			_fx.windup_sfx(global_position, "whine_rise", 1.16, -3.0)
		Atk.LUNGE: # blood-crimson point-lock star halo on the blade + high steel ring
			_set_knight_tint(_fx.theme_light("crimson"))
			if sw != null:
				_fx.halo_flare(sw, _sword_mid(), w, "crimson", 1.05, 10.5)
			_fx.lane_gust(global_position, f, _move_distance(a, _flat_to_player().length()), 1.2, w, "crimson")
			_fx.windup_sfx(global_position, "metallic_scrape", 1.28, -3.0)
		Atk.DASH: # electric plasma-cyan iai blade sparks (or golden vortex on phase-2 opener)
			if _charged_dash:
				_telegraph_charged_dash()
				return
			_set_knight_tint(_fx.theme_light("plasma_cyan"))
			if sw != null:
				_fx.limb_arc_sparks(sw, _sword_mid(), Vector3(0.0, 1.0, 0.0), w, "plasma_cyan", 1.25)
			_fx.lane_gust(global_position, f, _move_distance(a, _flat_to_player().length()), 1.2, w, "plasma_cyan")
			_fx.windup_sfx(global_position, "hydraulic_hiss", 1.22, -3.0)
		Atk.HOOK: # molten amber sparks knotting round his right gauntlet + low guttural snarl
			_set_knight_tint(_fx.theme_light("amber"))
			_fx.limb_arc_sparks(_fist_anchor(), Vector3.ZERO, Vector3(-0.4, 0.7, -0.5), w, "amber", 0.95)
			_fx.charge(_fist_anchor(), Vector3.ZERO, w, "amber", 0.5)
			_fx.windup_sfx(global_position, "feral_snarl", 0.96, -3.0)
		Atk.KNEE: # sandstone-ochre star flare at knee height + sharp pneumatic rush hiss
			_set_knight_tint(_fx.theme_light("earth"))
			_fx.halo_flare(self, Vector3(0.0, 0.34 * model_scale, 0.25 * model_scale), w, "earth", 0.85, 11.0)
			_fx.lane_gust(global_position, f, 6.0, 0.9, w, "earth")
			_fx.windup_sfx(global_position, "hydraulic_hiss", 1.42, -3.0)
		Atk.BACKFIST: # amethyst ice-violet spinning gauntlet halo + lateral whip current + crystalline chime
			_set_knight_tint(_fx.theme_light("ice_violet"))
			_fx.halo_flare(_fist_anchor(), Vector3.ZERO, w, "ice_violet", 0.9, 12.5)
			_fx.sweep_air(global_position, f, 1.0, melee_radius * 0.8, 160.0, w, "ice_violet", 1.4)
			_fx.windup_sfx(global_position, "frost_chime", 0.92, -3.0)
		Atk.POUND: # CHARGED: emerald-venom vortex + pulsing body aura + falling ceiling grit + sub-bass rumble
			_set_knight_tint(_fx.theme_light("venom"))
			_fx.vortex_pull(self, Vector3(0.0, 0.65 * model_scale, 0.15 * model_scale), w, "venom", 2.2)
			_fx.body_aura_pulse(self, model_scale * 0.6, w, "venom", 4)
			_fx.falling_debris(global_position, tremor_radius * 0.6, 7.0, w, "earth")
			_fx.windup_sfx(global_position, "sub_rumble", 0.78, -2.5)
		Atk.TACKLE: # blazing ember-fire body pulse + forward lane gale + heavy bellow inhale
			_set_knight_tint(_fx.theme_light("fire"))
			_fx.body_aura_pulse(self, model_scale * 0.55, w, "fire", 3)
			_fx.lane_gust(global_position, f, _move_distance(a, _flat_to_player().length()), 1.4, w, "fire")
			_fx.windup_sfx(global_position, "bellow_inhale", 1.06, -3.0)

## The phase-2 opener: a long, readable solar-gold charge before the Sword Dash releases.
func _telegraph_charged_dash() -> void:
	var w := _windup
	_set_knight_tint(_fx.theme_light("solar_gold"))
	if _sword != null:
		_fx.charge(_sword, _sword_mid(), w, "solar_gold", 1.4)
		_fx.halo_flare(_sword, _sword_mid(), w, "solar_gold", 1.35, 7.5)
	_fx.vortex_pull(self, Vector3(0.0, 0.55 * model_scale, 0.0), w, "solar_gold", 2.6)
	_fx.lane_gust(global_position, _lock_dir, sword_dash_distance, 1.6, w, "solar_gold")
	_fx.windup_sfx(global_position, "bellow_inhale", 0.78, -2.0)

## Charged dash pacing: the clip plays into the draw-back, holds there trembling while the charge builds, then
## finishes the push-off at full speed so the lunge lands exactly when the wind-up ends.
func _update_charged_dash_hold() -> void:
	if _anim == null or not _anim.is_playing():
		return
	var left := _windup - _t
	var rest := maxf(_pre - _dash_hold_at, 0.0)
	var want := 1.0
	if left <= rest:
		want = clampf(rest / maxf(left, 0.05), 0.5, 2.0)
	elif _anim.current_animation_position >= _dash_hold_at:
		want = 0.03 # held, drawn back
	else:
		# slow smoothly into the hold over the last part of the draw-back
		want = clampf((_dash_hold_at - _anim.current_animation_position) / maxf(_dash_hold_at * 0.35, 0.01), 0.08, 1.0)
	_anim.speed_scale = lerpf(_anim.speed_scale, want, clampf(14.0 * get_process_delta_time(), 0.0, 1.0))
var hook_windup: float = 0.55
var knee_windup: float = 0.45
var backfist_windup: float = 0.6
var pound_windup: float = 0.75
var tackle_windup: float = 0.6
## Seconds he stands between moves (random between min and max) and after each move.
var pace_time_min: float = 0.35
var pace_time_max: float = 0.8
var recover_time: float = 0.6
## Freeze-frame on each impact (seconds).
var hit_stop_time: float = 0.08
## Knockback speeds given to Space Nomad (the car applies them).
var heavy_knockback: float = 12.0
var tackle_knockback: float = 18.0
## Travel speeds (m/s) and reaches (m) of the moving attacks.
var lunge_speed: float = 18.0
var sword_dash_speed: float = 24.0
var sword_dash_distance: float = 15.0
var knee_step_distance: float = 3.5
var knee_step_speed: float = 16.0
var tackle_distance: float = 9.0
var tackle_speed: float = 15.0
## Shadow-Wave Sweep crescent: how far it rolls, how fast, and its half-width in degrees.
var shadow_wave_reach: float = 14.0
var shadow_wave_speed: float = 11.0
var shadow_wave_arc_deg: float = 70.0
## Ground-Pound tremor ring reach (m).
var tremor_radius: float = 6.5
## Damage of each move as a fraction (x the car's boss_attack_damage_fraction of max health, x Earth element).
var cleave_damage: float = 1.25
var sweep_damage: float = 0.9
var shadow_wave_damage: float = 0.6
var lunge_damage: float = 1.1
var sword_dash_damage: float = 1.2
var hook_damage: float = 0.95
var knee_damage: float = 0.8
var backfist_damage: float = 0.75
var pound_damage: float = 1.0
var tremor_damage: float = 0.55
var tackle_damage: float = 0.85
## Cutscene pacing: seconds the sword takes to sink through the floor, playback speed of the stoop-and-draw clip.
## Entrance: seconds he holds his bare-handed fighting stance at the foot of the dais before the fight starts (0 = the old roar).
var intro_stance_time: float = 0.0
## Phase 2: once the sword is back in his hands he raises it and drives it into the floor (off = straight to the Sword Dash).
var phase2_plunge_enabled: bool = true
## How far into the overhead swing (fraction of the way to its impact) the raised sword is held, and for how long.
var plunge_raise_fraction: float = 0.42
var plunge_raise_hold: float = 0.9
var plunge_swing_speed: float = 1.15
## Seconds he stays down on the buried sword before he tears it free and attacks.
var plunge_hold_time: float = 3.8
var _plunge_stage: int = 0
var summon_sink_time: float = 0.9
var summon_clip_speed: float = 1.2
var toss_clip_speed: float = 1.15
## Totems (relics) dropped on defeat, read by relics_live.gd _on_boss_defeated.
var relic_drop_count: int = 1
## Knockback the car applies for the hit that just landed (set before hit_player fires).
var last_hit_knockback: float = 12.0
## True from the first step of the half-health cutscene to the end of the rise.
var cutscene_active: bool = false
var bounds: Rect2 = Rect2(-10.0, -10.0, 20.0, 28.0)
var obstacles: Array = []
var obstacle_rects: Array[Rect2] = []
var descend_to: Vector3 = Vector3.ZERO
## Where the sword's point rests on the dais while he sits (parent space).
var sword_plant: Vector3 = Vector3.ZERO

var state: int = State.DORMANT
var hit_radius: float = 1.0
var _t: float = 0.0
var _time: float = 0.0
var _atk: int = Atk.CLEAVE
var _last_atk: int = -1
var _atk_speed: float = 1.0
var _lock_dir: Vector3 = Vector3.BACK
var _locked: bool = false
var _hit_done: bool = false
var _windup: float = 1.0
var _pre: float = 0.0
var _move_time: float = 0.3
var _trail_t: float = 0.0
var _stop_left: float = 0.0
var _resume_speed: float = 1.0
var _cur_clip: StringName = &"idle"
var _role_clips: Dictionary = {}
var _leap_from: Vector3
var _leap_to: Vector3
var _pace_time: float = 1.0
## 0 = before the sword summon (thrown away right after he stands up), 2 = after it.
var _phase: int = 0
var _armed: bool = true
var _toss_released: bool = false
var _throne_pos: Vector3
var _throne_rot: float = 0.0
var _toss_target: Vector3
var _sword_ooze: MeshInstance3D
var _circle_from: Node3D
var _circle_to: Node3D
var _sink_from: Transform3D
var _rise_at: Vector3
var _sword_glow: StandardMaterial3D
## Step of the throne cutscene; -1 when no cutscene is running.
var _cut_step: int = -1
var _glint: OmniLight3D
var _glint_mat: StandardMaterial3D
var _glint_spark: MeshInstance3D
var _glint_v: float = 0.0
var _glint_t: float = 0.0
var _voice2: AudioStreamPlayer3D
var _rise_from: Vector3
var _floor_y: float = 0.0

var _lib: AnimationLibrary
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _holder: Node3D
var _k: float = 1.0 # metres per model unit
var _armor: ShaderMaterial
var _sword: Node3D
var _sword_len: float = 2.0
var _sword_gripped: bool = false
var _hand: Node3D
var _head: Node3D
var _chest: Node3D
var _eye_mat: StandardMaterial3D
var _eye_light: OmniLight3D
var _glow: OmniLight3D
var _wisps: CPUParticles3D
var _embers: CPUParticles3D
var _mark: MeshInstance3D
var _mark_mat: ShaderMaterial
var _waves: Array = []
var _flash_tween: Tween
var _voice: AudioStreamPlayer3D
var _rig: Pose.Rig
var _seat_weight: float = 1.0
var _hand_bone: int = -1
# hair
var _hair_mi: MeshInstance3D
var _hair_mesh: ImmediateMesh
var _hair_mat: ShaderMaterial
var _hair_pts: Array[PackedVector3Array] = []
var _hair_prev: Array[PackedVector3Array] = []
var _hair_rest: Array[PackedVector3Array] = [] # head space
var _hair_seg: PackedFloat32Array = PackedFloat32Array()
var _hair_root_prev: Vector3
var _hair_ready: bool = false
var _hair_clock: float = 0.0
static var _snd: Dictionary = {}

func _ready() -> void:
	add_to_group("blade_target")
	hit_radius = 0.3 * model_scale
	# Body collision (enemy_body.gd): a solid, unpushable body; anything else in the hall slides round him.
	preload("res://scripts/enemy_body.gd").register(self, {"pinned": true, "radius": 0.27 * model_scale, "height": model_scale})
	hp = max_hp
	_build_model()
	_mark_mat = ShaderMaterial.new()
	_mark_mat.shader = load(DIR + "knight_mark.gdshader")
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	_mark = MeshInstance3D.new()
	_mark.mesh = pm
	_mark.material_override = _mark_mat
	_mark.top_level = true
	_mark.visible = false
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mark)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.62, 0.3, 1.0)
	_glow.light_energy = 0.35
	_glow.omni_range = 2.0 + model_scale * 1.4
	_glow.position = Vector3(0.0, model_scale * 0.6, 0.5)
	add_child(_glow)
	_voice = AudioStreamPlayer3D.new()
	_voice.unit_size = 18.0
	_voice.max_distance = 90.0
	add_child(_voice)
	_voice2 = AudioStreamPlayer3D.new()
	_voice2.unit_size = 18.0
	_voice2.max_distance = 90.0
	add_child(_voice2)
	_make_sounds()
	_build_wisps()
	_build_glint()
	_bind_clips()
	_floor_y = descend_to.y
	_throne_pos = position
	_throne_rot = rotation.y
	if show_exact_target_markers:
		show_attack_destination_indicators = true
	_make_fx("earth")
	_enter_dormant()
	hp_changed.emit(hp, max_hp)

# ---------------------------------------------------------------- model

func _build_model() -> void:
	var path := CLIPS_PATH if ResourceLoader.exists(CLIPS_PATH) else FALLBACK_CLIPS_PATH
	_lib = load(path) as AnimationLibrary if ResourceLoader.exists(path) else null
	var model_path := String(_lib.get_meta("model", "")) if _lib != null else ""
	if model_path == "" or not ResourceLoader.exists(model_path):
		push_warning("knight_boss: greatsword clip set missing (%s); using a stand-in body" % CLIPS_PATH)
		_lib = null
		_build_stand_in()
	else:
		var inst := (load(model_path) as PackedScene).instantiate() as Node3D
		_k = model_scale / maxf(float(_lib.get_meta("height", 1.8)), 0.01)
		_holder = MixamoModel.fit(inst, model_scale)
		_base_holder_y = _holder.position.y
		add_child(_holder)
		for old in inst.find_children("*", "AnimationPlayer", true, false):
			old.free()
		_anim = AnimationPlayer.new()
		inst.add_child(_anim)
		_anim.add_animation_library(&"", _lib)
		_anim.playback_default_blend_time = 0.25
		_skel = MixamoModel.skeleton_of(inst)
		_armor = ShaderMaterial.new()
		_armor.shader = load(DIR + "knight_armor.gdshader")
		_armor.set_shader_parameter("grime", Mats.tex("grime"))
		for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
			mi.material_overlay = _armor
		_head = _attach("Head")
		_hand = _attach("RightHand")
		_chest = _attach("Spine2")
		_hand_bone = MixamoModel.bone(_skel, "RightHand")
	_build_helm()
	_build_shoulders()
	_build_cape()
	_build_sword()
	_build_hair()

## Used only if the clip set cannot be loaded: a dark armoured figure so the fight still works.
func _build_stand_in() -> void:
	_k = model_scale / 1.8
	_holder = Node3D.new()
	add_child(_holder)
	_armor = ShaderMaterial.new()
	_armor.shader = load(DIR + "knight_armor.gdshader")
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.2 * model_scale
	cap.height = 0.82 * model_scale
	body.mesh = cap
	body.position.y = 0.41 * model_scale
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.05, 0.06)
	dark.metallic = 0.8
	dark.roughness = 0.4
	body.material_override = dark
	body.material_overlay = _armor
	_holder.add_child(body)
	var helm := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.09 * model_scale
	sp.height = 0.2 * model_scale
	helm.mesh = sp
	helm.material_override = dark
	helm.position.y = 0.9 * model_scale
	_holder.add_child(helm)
	for row: Array in [["_head", Vector3(0.0, 0.84, 0.0)], ["_hand", Vector3(-0.25, 0.5, 0.15)], ["_chest", Vector3(0.0, 0.68, 0.0)]]:
		var n := Node3D.new()
		n.position = (row[1] as Vector3) * model_scale
		_holder.add_child(n)
		var content := Node3D.new()
		content.name = "content"
		n.add_child(content)
		set(String(row[0]), n)

## A bone attachment whose child `content` is in world metres, facing the bone's own axes (Y up the bone, Z forward).
func _attach(bone_short: String) -> BoneAttachment3D:
	var b := MixamoModel.bone(_skel, bone_short)
	var at := BoneAttachment3D.new()
	at.bone_name = _skel.get_bone_name(b)
	_skel.add_child(at)
	var content := Node3D.new()
	content.name = "content"
	at.add_child(content)
	content.scale = Vector3.ONE / maxf(_world_scale(), 0.0001)
	return at

func _world_scale() -> float:
	if _skel == null:
		return 1.0
	var xf := MixamoModel.relative(_skel, _holder)
	return _holder.scale.y * xf.basis.get_scale().y

func _content(at: Node3D) -> Node3D:
	return at.get_node("content") as Node3D

func _mesh_node(parent: Node3D, mesh: Mesh, xf: Transform3D = Transform3D.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	parent.add_child(mi)
	return mi

func _steel(col: Color, rough: float = 0.36) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	m.metallic = 0.85
	m.roughness = rough
	return m

## Bright worn steel for the greatsword's blade: less mirror-like than the plate, so it stays steel-grey in the dark hall.
func _blade_steel() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.6, 0.61, 0.67)
	m.metallic = 0.72
	m.roughness = 0.3
	m.metallic_specular = 0.7
	return m

static func _aim(dir: Vector3, at: Vector3) -> Transform3D:
	var d := dir.normalized()
	var b := Basis(Quaternion(Vector3.UP, d)) if absf(d.dot(Vector3.UP)) < 0.9999 else (Basis.IDENTITY if d.y > 0.0 else Basis(Vector3.RIGHT, PI))
	return Transform3D(b, at)

func _spike(m: Kit, at: Vector3, dir: Vector3, r: float, h: float) -> void:
	m.push(_aim(dir, at))
	m.lathe(PackedVector2Array([Vector2(r, 0.0), Vector2(r * 0.8, h * 0.3), Vector2(r * 0.42, h * 0.7), Vector2(0.0, h)]), 6)
	m.pop()

## Burning violet eyes in the visor, two swept-back horn spikes, a ridge of small spikes and the socket the plume grows from.
func _build_helm() -> void:
	var c := _content(_head)
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_mat.albedo_color = VIOLET * 0.6
	var s := SphereMesh.new()
	s.radius = 0.02 * _k
	s.height = 0.022 * _k
	for x: float in [-0.034, 0.034]:
		var e := _mesh_node(c, s, Transform3D(Basis.from_scale(Vector3(1.5, 0.75, 1.0)), Vector3(x * _k, 0.1 * _k, 0.105 * _k)))
		e.material_override = _eye_mat
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_eye_light = OmniLight3D.new()
	_eye_light.light_color = Color(0.7, 0.3, 1.0)
	_eye_light.light_energy = 0.5
	_eye_light.omni_range = 0.9 * _k
	_eye_light.position = Vector3(0.0, 0.1 * _k, 0.2 * _k)
	c.add_child(_eye_light)
	var m := Kit.new(31)
	m.use("steel", Color(0.5, 0.5, 0.56))
	for sx: float in [-1.0, 1.0]:
		# Horn: three tapering sections curving up and back.
		var base := Vector3(sx * 0.1, 0.15, -0.01) * _k
		var d0 := Vector3(sx * 0.85, 0.5, -0.1).normalized()
		var d1 := Vector3(sx * 0.45, 0.85, -0.3).normalized()
		var d2 := Vector3(sx * 0.1, 0.9, -0.45).normalized()
		var p1 := base + d0 * 0.07 * _k
		var p2 := p1 + d1 * 0.08 * _k
		m.tube(PackedVector3Array([base, p1, p2, p2 + d2 * 0.1 * _k]), 0.03 * _k, 0.002 * _k, 6)
		_spike(m, Vector3(sx * 0.085, 0.2, 0.03) * _k, Vector3(sx * 0.5, 1.0, 0.15), 0.014 * _k, 0.07 * _k)
		_spike(m, Vector3(sx * 0.1, 0.06, 0.06) * _k, Vector3(sx * 1.0, -0.1, 0.5), 0.012 * _k, 0.05 * _k)
	# Crest ridge front to back, and the plume socket at the crown.
	for i in 5:
		var z := lerpf(0.09, -0.07, float(i) / 4.0)
		_spike(m, Vector3(0.0, 0.215 - absf(z) * 0.5, z) * _k, Vector3(0.0, 1.0, -0.35 - float(i) * 0.12), 0.013 * _k, (0.05 + 0.012 * i) * _k)
	m.cyl(Vector3(0.0, 0.205, -0.045) * _k, 0.034 * _k, 0.035 * _k, 8, 0.026 * _k)
	_mesh_node(c, m.commit("main", {"steel": _steel(Color(0.12, 0.11, 0.14))}))

## Spiked pauldron crests over both shoulders and a spiked gorget.
func _build_shoulders() -> void:
	var m := Kit.new(41)
	m.use("steel", Color(0.5, 0.5, 0.56))
	for sx: float in [-1.0, 1.0]:
		var sh := Vector3(sx * 0.19, 0.11, -0.01) * _k
		for i in 4:
			var a := lerpf(-0.9, 0.9, float(i) / 3.0)
			var dir := Vector3(sx * (0.55 + 0.25 * cos(a)), 0.85, sin(a) * 0.5)
			var at := sh + Vector3(sx * 0.02 * cos(a), 0.035 * cos(a * 0.7), 0.06 * sin(a)) * _k
			_spike(m, at, dir, 0.022 * _k, (0.11 + 0.05 * cos(a)) * _k)
		# Layered plate under the spikes.
		m.push(_aim(Vector3(sx * 0.6, 0.8, 0.0), sh - Vector3(0.0, 0.02, 0.0) * _k))
		m.lathe(PackedVector2Array([Vector2(0.105 * _k, 0.0), Vector2(0.1 * _k, 0.018 * _k), Vector2(0.07 * _k, 0.05 * _k), Vector2(0.0, 0.066 * _k)]), 10, true)
		m.pop()
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.5
		_spike(m, Vector3(sin(a) * 0.075, 0.165, cos(a) * 0.07 - 0.01) * _k, Vector3(sin(a) * 0.9, 0.55, cos(a) * 0.9), 0.011 * _k, 0.045 * _k)
	_mesh_node(_content(_chest), m.commit("main", {"steel": _steel(Color(0.1, 0.095, 0.12))}))

## Torn crimson cape from the shoulders to the calves.
func _build_cape() -> void:
	var c := Kit.new(6)
	c.use("cloth")
	var nu := 10
	var nv := 12
	var pts := PackedVector3Array()
	var w := 0.44 * _k
	var length := 1.08 * _k
	var y0 := 0.13 * _k
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 19
	var tatter := PackedFloat32Array()
	for i in nu + 1:
		tatter.append(rnd.randf_range(0.0, 0.14) + (0.1 if i % 3 == 1 else 0.0))
	for i in nu + 1:
		var u := float(i) / nu
		for j in nv + 1:
			var v := float(j) / nv
			var x := (u - 0.5) * lerpf(w, w * 1.4, v)
			var curl := -cos((u - 0.5) * PI) * lerpf(0.13, 0.06, v) * _k
			var folds := sin(u * TAU * 2.5 + 0.6) * 0.03 * _k * smoothstep(0.1, 0.8, v)
			var hang := v * length * (1.0 - tatter[i] * smoothstep(0.55, 1.0, v))
			pts.append(Vector3(x, y0 + 0.05 * _k - hang, -0.1 * _k - v * 0.15 * _k + curl + folds))
	c.patch(pts, nu, nv, Vector2.ONE, true)
	var cloth := ShaderMaterial.new()
	cloth.shader = load(CLOTH_SHADER)
	cloth.set_shader_parameter("grime", Mats.tex("grime"))
	cloth.set_shader_parameter("cloth", Color(0.34, 0.025, 0.04))
	cloth.set_shader_parameter("trim", Color(0.12, 0.02, 0.05))
	cloth.set_shader_parameter("sway", 0.45)
	cloth.set_shader_parameter("seed", 7.0)
	cloth.set_shader_parameter("crest_on", false)
	_mesh_node(_content(_chest), c.commit("main", {"cloth": cloth}))

## Greatsword: a broad, fullered blade of dull steel with faint violet runes in the fuller, a spiked crossguard, a wrapped
## two-handed grip and a spiked pommel. Local +Y runs from the grip (origin) up the blade to the point.
func _build_sword() -> void:
	var u := _k
	var blade_l := 1.12 * u
	var m := Kit.new(9)
	# Blade outline in the XY plane (x across, y along), extruded thin along Z.
	m.use("blade", Color(0.78, 0.78, 0.84))
	var hw := 0.066 * u
	var blade := PackedVector2Array([
		Vector2(-hw * 0.6, 0.13 * u), Vector2(-hw * 1.2, 0.19 * u), Vector2(-hw, 0.28 * u), Vector2(-hw * 0.94, blade_l * 0.78),
		Vector2(-hw * 0.62, blade_l * 0.93), Vector2(0.0, blade_l + 0.13 * u),
		Vector2(hw * 0.62, blade_l * 0.93), Vector2(hw * 0.94, blade_l * 0.78), Vector2(hw, 0.28 * u), Vector2(hw * 1.2, 0.19 * u), Vector2(hw * 0.6, 0.13 * u),
	])
	m.prism(blade, -0.012 * u, 0.012 * u, 0.009 * u)
	# Fuller: a dark channel down both faces, with a few runes cut into it.
	m.use("blade", Color(0.46, 0.46, 0.52))
	m.box(Vector3(0.0, 0.2 * u + blade_l * 0.34, 0.0), Vector3(0.022 * u, blade_l * 0.66, 0.0265 * u))
	m.use("edge")
	for i in 6:
		var ry := (0.3 + 0.105 * i) * u
		m.box(Vector3(0.0, ry, 0.0), Vector3(0.012 * u, 0.03 * u, 0.028 * u))
		if i % 2 == 0:
			m.box(Vector3(0.0, ry + 0.02 * u, 0.0), Vector3(0.024 * u, 0.006 * u, 0.028 * u))
	# Crossguard with swept spikes, ricasso collar.
	m.use("steel", Color(0.42, 0.4, 0.46))
	m.box(Vector3(0.0, 0.12 * u, 0.0), Vector3(0.36 * u, 0.042 * u, 0.055 * u), 0.008 * u)
	for sx: float in [-1.0, 1.0]:
		_spike(m, Vector3(sx * 0.18 * u, 0.12 * u, 0.0), Vector3(sx * 1.0, 0.7, 0.0), 0.024 * u, 0.13 * u)
		_spike(m, Vector3(sx * 0.1 * u, 0.135 * u, 0.0), Vector3(sx * 0.35, 1.0, 0.0), 0.016 * u, 0.085 * u)
		_spike(m, Vector3(sx * 0.15 * u, 0.105 * u, 0.0), Vector3(sx * 0.8, -0.7, 0.0), 0.015 * u, 0.06 * u)
	m.cyl(Vector3(0.0, 0.085 * u, 0.0), 0.034 * u, 0.04 * u, 8, 0.03 * u)
	# Grip (two hands long) and pommel.
	m.use("leather", Color(0.2, 0.05, 0.06))
	for i in 9:
		m.cyl(Vector3(0.0, (-0.2 + 0.032 * i) * u, 0.0), 0.024 * u, 0.03 * u, 8, 0.022 * u)
	m.use("steel", Color(0.42, 0.4, 0.46))
	m.cyl(Vector3(0.0, -0.26 * u, 0.0), 0.04 * u, 0.06 * u, 8, 0.03 * u, 0.008 * u)
	_spike(m, Vector3(0.0, -0.26 * u, 0.0), Vector3(0.0, -1.0, 0.0), 0.028 * u, 0.09 * u)
	var edge := StandardMaterial3D.new()
	edge.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	edge.albedo_color = VIOLET * 0.4
	var leather := StandardMaterial3D.new()
	leather.vertex_color_use_as_albedo = true
	leather.roughness = 0.8
	_sword = Node3D.new()
	_sword.name = "Greatsword"
	_mesh_node(_sword, m.commit("main", {"blade": _blade_steel(), "steel": _steel(Color(0.16, 0.15, 0.18), 0.32), "edge": edge, "leather": leather}))
	var gl := OmniLight3D.new()
	gl.light_color = Color(0.65, 0.3, 1.0)
	gl.light_energy = 0.12
	gl.omni_range = 0.8 * u
	gl.position = Vector3(0.0, blade_l * 0.5, 0.0)
	_sword.add_child(gl)
	_sword_len = blade_l + 0.13 * u
	add_child(_sword)
	_sword.top_level = true

func _grip_sword(blend: float) -> void:
	_sword_gripped = true
	var hand := _content(_hand)
	if _sword.get_parent() != hand:
		_sword.reparent(hand, true)
		_sword.top_level = false
	var target := Transform3D(Basis.from_euler(GRIP_ROT * PI / 180.0), GRIP_OFFSET * _k)
	if blend <= 0.0:
		_sword.transform = target
		return
	var tw := create_tween()
	tw.tween_property(_sword, "transform", target, blend).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

# ---------------------------------------------------------------- throne pose

## Character-space directions (+Y up, +Z ahead, +X his left) laid over the seated clip frame: left forearm resting along the
## armrest with the hand hanging over its end, helm level. The right arm is solved every time towards the sword (below).
func _seat_dirs() -> Dictionary:
	return {
		"LeftArm": Vector3(0.42, -0.9, -0.06),
		"LeftForeArm": Vector3(0.04, -0.06, 1.0),
		"LeftHand": Vector3(0.0, -0.5, 0.86),
		"Head": Vector3(0.0, 0.96, 0.26),
	}

## Where the sword's point rests while he sits (world), a hand's breadth into the stone.
func _plant_point() -> Vector3:
	var par := get_parent() as Node3D
	var tip := par.global_transform * sword_plant if par != null else sword_plant
	return tip + Vector3(0.0, -0.1 * _k, 0.0)

## Lays the seated pose over the paused clip (weight 1 = full pose, 0 = the clip's own frame). His right arm reaches for the
## grip of the greatsword, which stands upright on its point beside the throne; the sword then follows that hand.
func _apply_seat(weight: float) -> void:
	if _rig == null or _skel == null:
		if not _sword_gripped:
			_stand_sword(global_transform * (Vector3(-0.3, 0.55, 0.28) * model_scale))
		return
	var dirs := _seat_dirs()
	var g := Pose.apply(_rig, dirs, Vector3.ZERO, weight)
	var arm := MixamoModel.bone(_skel, "RightArm")
	var fore := MixamoModel.bone(_skel, "RightForeArm")
	if arm >= 0 and fore >= 0 and _hand_bone >= 0:
		var sx := _skel.global_transform
		var shoulder := sx * g[arm].origin
		var upper := (sx * g[fore].origin).distance_to(shoulder)
		var lower := (sx * g[_hand_bone].origin).distance_to(sx * g[fore].origin)
		# The grip stands straight above the planted point, leaning in towards him only as far as his reach needs.
		var tip := _plant_point()
		var grip := tip + Vector3(0.0, _sword_len, 0.0)
		var wrist := grip - (grip - shoulder).normalized() * 0.07 * _k
		var to := wrist - shoulder
		var reach := (upper + lower) * 0.985
		if to.length() > reach:
			to = to.normalized() * reach
		var d := maxf(to.length(), 0.001)
		var axis := to / d
		var along := (upper * upper - lower * lower + d * d) / (2.0 * d)
		var out := sqrt(maxf(upper * upper - along * along, 0.0))
		var pole := global_transform.basis * Vector3(-0.55, -0.8, -0.2) # elbow hangs down and out
		pole = pole - axis * pole.dot(axis)
		pole = pole.normalized() if pole.length() > 0.001 else Vector3.DOWN
		var elbow := shoulder + axis * along + pole * out
		var inv := global_transform.basis.orthonormalized().inverse()
		dirs["RightArm"] = inv * (elbow - shoulder).normalized()
		dirs["RightForeArm"] = inv * (shoulder + to - elbow).normalized()
		dirs["RightHand"] = inv * ((shoulder + to - elbow).normalized() + Vector3(0.0, 0.25, 0.0)).normalized()
		g = Pose.apply(_rig, dirs, Vector3.ZERO, weight)
		_curl_fingers("Right", weight, 1.0)
	_curl_fingers("Left", weight, 0.35)
	if not _sword_gripped and _hand_bone >= 0:
		var hand_xf := _skel.global_transform * g[_hand_bone]
		_stand_sword(hand_xf.origin + hand_xf.basis.y.normalized() * 0.07 * _k)

## Closes one hand's fingers (amount 1 = a fist round the grip) over the seated frame. Each joint turns about the axis that, in
## the rest pose, runs across the palm.
func _curl_fingers(side: String, weight: float, amount: float) -> void:
	var across := _rig.to_skel * Vector3(0.0, 0.0, 1.0 if side == "Right" else -1.0)
	for finger: String in ["Index", "Middle", "Ring", "Pinky"]:
		for joint in 3:
			var b := MixamoModel.bone(_skel, "%sHand%s%d" % [side, finger, joint + 1])
			if b < 0:
				continue
			var axis := (_skel.get_bone_global_rest(b).basis.orthonormalized().inverse() * across).normalized()
			var ang: float = [1.05, 1.3, 0.8][joint] * amount * weight
			_skel.set_bone_pose_rotation(b, _rig.base_rot[b] * Quaternion(axis, ang))

## Stands the sword with its grip at `grip`, its blade running down to the planted point.
func _stand_sword(grip: Vector3) -> void:
	var down := _plant_point() - grip
	var y := down.normalized() if down.length() > 0.01 else Vector3.DOWN
	# Flat of the blade towards the hall.
	var face := global_transform.basis.z.normalized()
	var x := face.cross(y)
	x = x.normalized() if x.length() > 0.01 else Vector3.RIGHT
	_sword.global_transform = Transform3D(Basis(x, y, x.cross(y)), grip)

# ---------------------------------------------------------------- hair

## The red plume: HAIR_STRANDS long locks rooted in the socket on the helm's crown, each a chain of HAIR_POINTS points. Every
## lock has a rest curve in head space (rising out of the socket, then streaming away to his right and back in a long S, as in
## the reference picture) that its points are sprung towards; a wave runs down the rest curves like wind down a banner, and
## gravity, draughts and his own movement do the rest.
func _build_hair() -> void:
	var length := 1.65 * _k
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 5
	for s in HAIR_STRANDS:
		var f := float(s) / float(HAIR_STRANDS - 1)
		var fan := (f - 0.5) * 2.0
		var root := Vector3(rnd.randf_range(-0.012, 0.012), 0.232, -0.045 + fan * 0.014) * _k
		var strand_len := length * rnd.randf_range(0.62, 1.05)
		var seg := strand_len / float(HAIR_POINTS - 1)
		var lift := fan * 0.42 + rnd.randf_range(-0.08, 0.08) # locks fan out above and below the main stream
		var back := rnd.randf_range(0.05, 0.5)
		var wave := rnd.randf() * TAU
		var rest := PackedVector3Array()
		var p := root
		rest.append(p)
		for i in range(1, HAIR_POINTS):
			var t := float(i) / float(HAIR_POINTS - 1)
			# Angle from straight up, swinging over towards his right: up, over, dipping, then lifting again at the tip.
			var a := 0.1 + 1.6 * smoothstep(0.05, 0.55, t) + sin(t * PI * 1.5 + wave) * 0.35 * t - lift * (0.3 + 0.9 * t)
			var d := Vector3(-sin(a), cos(a), -back * (0.5 + t))
			p += d.normalized() * seg
			rest.append(p)
		_hair_rest.append(rest)
		_hair_seg.append(seg)
	_hair_mesh = ImmediateMesh.new()
	_hair_mat = ShaderMaterial.new()
	_hair_mat.shader = load(DIR + "red_hair.gdshader")
	_hair_mi = MeshInstance3D.new()
	_hair_mi.name = "RedPlume"
	_hair_mi.mesh = _hair_mesh
	_hair_mi.top_level = true
	_hair_mi.extra_cull_margin = 6.0
	add_child(_hair_mi)

## Rest position of point i of lock s in head space at this moment: the rest curve with the banner wave running down it.
func _hair_target(s: int, i: int) -> Vector3:
	var t := float(i) / float(HAIR_POINTS - 1)
	var ph := _time * 2.6 - t * 5.2 + float(s) * 0.9
	var amp := 0.11 * _k * t * (0.7 + 0.3 * sin(_time * 0.5 + float(s)))
	return _hair_rest[s][i] + Vector3(0.0, sin(ph) * amp, cos(ph * 0.83 + 1.0) * amp * 0.8)

func _hair_reset() -> void:
	var hx := _content(_head).global_transform
	_hair_pts.clear()
	_hair_prev.clear()
	for s in HAIR_STRANDS:
		var pts := PackedVector3Array()
		for i in HAIR_POINTS:
			pts.append(hx * _hair_target(s, i))
		_hair_pts.append(pts)
		_hair_prev.append(pts.duplicate())
	_hair_root_prev = hx.origin
	_hair_ready = true

func _update_hair(delta: float) -> void:
	if _hair_mi == null or not _hair_mi.visible:
		return
	if not _hair_ready:
		_hair_reset()
	var hx := _content(_head).global_transform
	_hair_mi.global_transform = Transform3D.IDENTITY
	var root_move := hx.origin - _hair_root_prev
	_hair_root_prev = hx.origin
	if root_move.length() > 3.0: # teleported (respawn / reset): start again rather than whip across the hall
		_hair_reset()
		root_move = Vector3.ZERO
	# Movement influence below 1 drags the whole plume along with the helm; above 1 throws it back harder than physics would.
	var follow := clampf(1.0 - hair_movement_influence, -1.0, 1.0)
	if follow != 0.0:
		for s in HAIR_STRANDS:
			var moved := _hair_pts[s]
			var moved_prev := _hair_prev[s]
			for i in range(1, HAIR_POINTS):
				moved[i] += root_move * follow
				moved_prev[i] += root_move * follow
			_hair_pts[s] = moved
			_hair_prev[s] = moved_prev
	# Fixed 60 Hz steps, so the plume moves the same at any frame rate.
	_hair_clock = minf(_hair_clock + delta, HAIR_STEP * 6.0)
	while _hair_clock >= HAIR_STEP:
		_hair_clock -= HAIR_STEP
		_hair_step(hx)
	for s in HAIR_STRANDS:
		var pinned := _hair_pts[s]
		pinned[0] = hx * _hair_rest[s][0]
		_hair_pts[s] = pinned
	_draw_hair(hx)

## One 1/60 s step of the plume: each point carries its momentum, is pulled by gravity, the hall's draughts and a spring towards
## its place on the swept-back rest curve (firm at the root, loose at the tips), then is kept off the armour and the floor and
## at a fixed distance from the point before it.
func _hair_step(hx: Transform3D) -> void:
	var h := HAIR_STEP
	var keep := pow(1.0 - clampf(hair_damping, 0.0, 1.0), h * 60.0 * 0.35)
	var stiff := clampf(hair_stiffness, 0.0, 1.0)
	var grav := -3.2
	var breeze := 2.2
	if not alive: # he has fallen: the plume goes limp and drops with him instead of holding its shape in the air
		stiff *= 0.1
		grav = -11.0
		breeze = 0.5
	var chest_c := _content(_chest).global_transform * (Vector3(0.0, 0.02, -0.02) * _k)
	var chest_r := 0.2 * _k
	var head_c := hx * (Vector3(0.0, 0.1, 0.0) * _k)
	var head_r := 0.125 * _k
	var floor_y := minf(global_position.y, _floor_y) + 0.03
	# Draughts through the broken windows: a slow gusting wind plus small flutter, different for every lock.
	var gust := 0.6 + 0.6 * sin(_time * 0.43) * sin(_time * 0.171 + 1.3)
	for s in HAIR_STRANDS:
		var pts := _hair_pts[s]
		var prev := _hair_prev[s]
		var rest := _hair_rest[s]
		var seg := _hair_seg[s]
		pts[0] = hx * rest[0]
		prev[0] = pts[0]
		for i in range(1, HAIR_POINTS):
			var t := float(i) / float(HAIR_POINTS - 1)
			var p := pts[i]
			var vel := (p - prev[i]) * keep
			var wind := Vector3(sin(_time * 1.3 + s * 1.7 + t * 2.0) * 0.9 - 0.35, sin(_time * 2.1 + s) * 0.25, cos(_time * 0.9 + s * 0.6 + t * 3.0) * 0.8 - 0.5) * gust * (0.4 + t)
			# Spring towards the swept-back rest curve: firm at the root, loose at the tips.
			var f := stiff * (0.3 * pow(1.0 - t, 1.4) + 0.07)
			var acc := Vector3(0.0, grav, 0.0) + wind * breeze + (hx * _hair_target(s, i) - p) * (HAIR_SPRING * f)
			prev[i] = p
			p += vel + acc * h * h
			# Keep it off the helm, the back plate and the floor.
			var dh := p - head_c
			if dh.length() < head_r:
				p = head_c + dh.normalized() * head_r
			var dc := p - chest_c
			if dc.length() < chest_r:
				p = chest_c + dc.normalized() * chest_r
			if p.y < floor_y:
				p.y = floor_y
			# Fixed segment length, measured from the point nearer the root.
			var d := p - pts[i - 1]
			var dl := d.length()
			p = pts[i - 1] + (d / dl if dl > 0.0001 else Vector3.DOWN) * seg
			pts[i] = p
		_hair_pts[s] = pts
		_hair_prev[s] = prev

func _draw_hair(hx: Transform3D) -> void:
	_hair_mesh.clear_surfaces()
	_hair_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _hair_mat)
	var ahead := hx.basis.z.normalized()
	for s in HAIR_STRANDS:
		var pts := _hair_pts[s]
		for layer in 2:
			var w0 := (0.07 if layer == 0 else 0.05) * _k
			var twist := 0.0 if layer == 0 else 1.2
			var prev_l := Vector3.ZERO
			var prev_r := Vector3.ZERO
			var prev_n := Vector3.UP
			for i in HAIR_POINTS:
				var t := float(i) / float(HAIR_POINTS - 1)
				var dir := (pts[mini(i + 1, HAIR_POINTS - 1)] - pts[maxi(i - 1, 0)]).normalized()
				# Broad side towards whoever stands before him; the second layer is turned so the lock has body from the side.
				var side := dir.cross(ahead)
				side = side.normalized() if side.length() > 0.05 else dir.cross(Vector3.UP).normalized()
				if twist != 0.0:
					side = side.rotated(dir, twist + t * 0.9 + s)
				var wd := w0 * lerpf(0.45, 1.25, smoothstep(0.0, 0.3, t)) * (1.0 - 0.8 * smoothstep(0.55, 1.0, t))
				var l := pts[i] - side * wd
				var r := pts[i] + side * wd
				var n := side.cross(dir).normalized()
				if i > 0:
					var t0 := float(i - 1) / float(HAIR_POINTS - 1)
					for q: Array in [[prev_l, 0.0, t0, prev_n], [prev_r, 1.0, t0, prev_n], [l, 0.0, t, n], [prev_r, 1.0, t0, prev_n], [r, 1.0, t, n], [l, 0.0, t, n]]:
						_hair_mesh.surface_set_normal(q[3])
						_hair_mesh.surface_set_uv(Vector2(float(q[1]), float(q[2])))
						_hair_mesh.surface_add_vertex(q[0])
				prev_l = l
				prev_r = r
				prev_n = n
	_hair_mesh.surface_end()

# ---------------------------------------------------------------- wisps

func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tx := GradientTexture2D.new()
	tx.gradient = g
	tx.fill = GradientTexture2D.FILL_RADIAL
	tx.fill_from = Vector2(0.5, 0.5)
	tx.fill_to = Vector2(1.0, 0.5)
	tx.width = 48
	tx.height = 48
	return tx

## Dark purple smoke curling off his armour and a few violet sparks.
func _build_wisps() -> void:
	var dot := _soft_dot()
	_wisps = CPUParticles3D.new()
	_wisps.amount = 64
	_wisps.lifetime = 3.2
	_wisps.local_coords = false
	_wisps.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_wisps.emission_box_extents = Vector3(0.3, 0.4, 0.22) * model_scale
	_wisps.direction = Vector3(0, 1, 0)
	_wisps.spread = 35.0
	_wisps.gravity = Vector3(0.15, 0.55, 0.0)
	_wisps.initial_velocity_min = 0.1
	_wisps.initial_velocity_max = 0.5
	_wisps.angle_max = 360.0
	_wisps.scale_amount_min = 0.5
	_wisps.scale_amount_max = 1.3
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.25))
	sc.add_point(Vector2(0.4, 1.0))
	sc.add_point(Vector2(1.0, 0.6))
	_wisps.scale_amount_curve = sc
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.16, 0.04, 0.26, 0.0))
	ramp.add_point(0.25, Color(0.2, 0.07, 0.36, 0.26))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.03, 0.01, 0.05, 0.0))
	_wisps.color_ramp = ramp
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.3 * model_scale
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = dot
	q.material = qm
	_wisps.mesh = q
	_wisps.position = Vector3(0.0, model_scale * 0.42, 0.0)
	_wisps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wisps)
	_embers = CPUParticles3D.new()
	_embers.amount = 18
	_embers.lifetime = 1.8
	_embers.local_coords = false
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_embers.emission_box_extents = Vector3(0.22, 0.4, 0.18) * model_scale
	_embers.direction = Vector3(0, 1, 0)
	_embers.spread = 60.0
	_embers.gravity = Vector3(0, 0.9, 0)
	_embers.initial_velocity_min = 0.2
	_embers.initial_velocity_max = 0.9
	var er := Gradient.new()
	er.set_color(0, Color(1.6, 0.5, 2.8, 1.0))
	er.set_color(1, Color(0.8, 0.2, 1.6, 0.0))
	_embers.color_ramp = er
	var eq := QuadMesh.new()
	eq.size = Vector2.ONE * 0.022 * model_scale
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	em.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	em.vertex_color_use_as_albedo = true
	em.albedo_texture = dot
	eq.material = em
	_embers.mesh = eq
	_embers.position = _wisps.position
	_embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_embers)

## A puff of shadow where a blow lands or the blade bites.
func _burst(at: Vector3, big: bool) -> void:
	var par := get_parent()
	if par == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 34 if big else 14
	p.lifetime = 0.9 if big else 0.5
	p.direction = Vector3.UP
	p.spread = 180.0 if not big else 75.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 6.5 if big else 3.5
	p.gravity = Vector3(0, -4.0, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.5, 0.5, 2.6, 1.0))
	ramp.set_color(1, Color(0.12, 0.03, 0.22, 0.0))
	p.color_ramp = ramp
	p.mesh = _embers.mesh.duplicate()
	(p.mesh as QuadMesh).size = Vector2.ONE * (0.11 if big else 0.07) * model_scale / 3.4
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	par.add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.3).timeout.connect(p.queue_free)

# ---------------------------------------------------------------- helpers

func _player_ok() -> bool:
	return player != null and is_instance_valid(player) and bool(player.get("controls_enabled"))

func _flat_to_player() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.ZERO
	var p := player.global_position - global_position
	p.y = 0.0
	return p

func _facing() -> Vector3:
	return Vector3(sin(rotation.y), 0.0, cos(rotation.y))

func _face(dir: Vector3, delta: float, speed: float = 5.0) -> void:
	if dir.length_squared() > 0.0001:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(speed * delta, 0.0, 1.0))

## Turns towards Space Nomad at knight_tracking_turn_rate degrees per second (the pre-attack tracking).
func _track(delta: float) -> void:
	var to := _flat_to_player()
	if to.length_squared() < 0.0001:
		return
	var want := atan2(to.x, to.z)
	var diff := wrapf(want - rotation.y, -PI, PI)
	var step := deg_to_rad(knight_tracking_turn_rate) * delta
	rotation.y += clampf(diff, -step, step)

func _speed() -> float:
	return maxf(attack_speed, 0.2)

func _play(clip: StringName, speed: float = 1.0, blend: float = -1.0) -> void:
	_atk_speed = speed
	if _anim == null or not _anim.has_animation(clip):
		return
	_anim.play(clip, blend if blend < 0.0 else maxf(blend, animation_blend_min))
	_anim.speed_scale = speed

func _clip(clip: StringName) -> Animation:
	return _lib.get_animation(clip) if _lib != null and _lib.has_animation(clip) else null

func _clip_len(clip: StringName, fallback: float = 1.6) -> float:
	var a := _clip(clip)
	return a.length if a != null else fallback

func _clip_meta(clip: StringName, key: String, fallback: Variant) -> Variant:
	var a := _clip(clip)
	return a.get_meta(key, fallback) if a != null else fallback

## Seconds into the clip that is playing (his own clock when there is no clip to ask).
func _clip_pos(clip: StringName) -> float:
	if _anim != null and _anim.has_animation(clip) and _anim.current_animation == String(clip):
		return _anim.current_animation_position if _anim.is_playing() else _clip_len(clip)
	return _t * _atk_speed

func _now_playing() -> String:
	return String(_anim.current_animation) if _anim != null else ""

## His stance clip: greatsword guard while armed, a boxer's guard bare-handed.
func _idle_clip() -> StringName:
	return &"idle" if _armed or _clip(&"fist_idle") == null else &"fist_idle"

func _walk_clip() -> StringName:
	return &"walk" if _armed or _clip(&"fist_walk") == null else &"fist_walk"

## Metres per second the walk clip covers at normal speed.
func _walk_rate(clip: StringName = &"walk") -> float:
	var tr: Array = _clip_meta(clip, "travel", [0.0, 1.0, 1.2])
	return float(tr[2]) * _k / maxf(_clip_len(clip, 1.0), 0.1)

func _push_out(p: Vector2, pad: float) -> Vector2:
	for o: Array in obstacles:
		var c: Vector2 = o[0]
		var need := float(o[1]) + pad
		var d := p - c
		if d.length() < need:
			p = c + (d.normalized() if d.length() > 0.01 else Vector2.RIGHT) * need
	for r: Rect2 in obstacle_rects:
		var g := r.grow(pad * 0.6)
		if g.has_point(p):
			# Out through the nearest side.
			var dl := p.x - g.position.x
			var dr := g.end.x - p.x
			var dt := p.y - g.position.y
			var db := g.end.y - p.y
			var m := minf(minf(dl, dr), minf(dt, db))
			if m == dl:
				p.x = g.position.x
			elif m == dr:
				p.x = g.end.x
			elif m == dt:
				p.y = g.position.y
			else:
				p.y = g.end.y
	p.x = clampf(p.x, bounds.position.x, bounds.end.x)
	p.y = clampf(p.y, bounds.position.y, bounds.end.y)
	return p

func _keep_in_bounds() -> void:
	var p := _push_out(Vector2(position.x, position.z), hit_radius * 0.8)
	position.x = p.x
	position.z = p.y

func _set_charge(v: float) -> void:
	_armor.set_shader_parameter("charge", v)
	_glow.light_energy = 0.35 + v * 2.4

# ---------------------------------------------------------------- clips

## Picks the clip for every move: the best one the library has (auto_bind_best_available_animations), else the plain fallback.
func _bind_clips() -> void:
	_role_clips.clear()
	for role: int in ROLE_WANTS:
		var wants: Array = ROLE_WANTS[role]
		var pick: StringName = &""
		var order: Array = wants if auto_bind_best_available_animations else wants.duplicate()
		if not auto_bind_best_available_animations:
			order.reverse()
		for wname: String in order:
			if _clip(StringName(wname)) != null:
				pick = StringName(wname)
				break
		if pick == &"":
			# An older clip library (lord_of_snow_clips.res): its greatsword swings still cover every move.
			for wname: String in ["cleave", "sweep", "slam", "idle"]:
				if _clip(StringName(wname)) != null:
					pick = StringName(wname)
					break
		_role_clips[role] = pick

func _role_clip(a: int) -> StringName:
	return _role_clips.get(a, &"idle")

func _hit_of(clip: StringName) -> float:
	var a := _clip(clip)
	if a == null:
		return 0.6
	return float(a.get_meta("hit", a.length * 0.45))

## Plays `clip` so that it reaches clip time `reach` exactly `seconds` from now: never faster than 1.7x or slower than 0.5x;
## when it would have to be faster it starts part-way in instead (the heavy clips keep their weight).
func _start_clip(clip: StringName, reach: float, seconds: float) -> void:
	_cur_clip = clip
	_atk_speed = 1.0
	if _anim == null or not _anim.has_animation(clip):
		return
	var s := clampf(reach / maxf(seconds, 0.05), 0.5, 1.7)
	var from := maxf(reach - s * seconds, 0.0)
	_anim.play(clip, maxf(0.12, animation_blend_min))
	_anim.seek(from, true)
	_anim.speed_scale = s
	_atk_speed = s

# ---------------------------------------------------------------- throne / wake

func _enter_dormant() -> void:
	state = State.DORMANT
	dormant = true
	_armor.set_shader_parameter("veins", 0.55)
	_play(&"throne", 1.0, 0.0)
	if _anim != null and _anim.has_animation(&"throne"):
		_anim.seek(2.1, true)
		_anim.pause()
	if _skel != null:
		_rig = Pose.make_rig(_skel, _holder, true)
	_seat_weight = 1.0
	_apply_seat(1.0)

func is_dormant() -> bool:
	return dormant

## He notices the player: the veins flare, he closes his hand on the sword and rises.
func wake() -> void:
	if state != State.DORMANT or not alive:
		return
	state = State.WAKING
	_t = 0.0
	_sfx("charge", -3.0)
	shake.emit(0.3)
	engaged.emit()

func _update_waking(_delta: float) -> void:
	# 1.3 s: eyes flare, the head lifts, the resting arm comes off the armrest, then he stands.
	var u := clampf(_t / 1.3, 0.0, 1.0)
	_armor.set_shader_parameter("veins", lerpf(0.55, 1.0, u))
	_armor.set_shader_parameter("charge", sin(u * PI) * 0.8)
	_eye_mat.albedo_color = (VIOLET * 0.6).lerp(VIOLET * 1.5, u)
	_eye_light.light_energy = 0.5 + 1.6 * u
	_glow.light_energy = 0.35 + 1.8 * u
	_seat_weight = 1.0 - smoothstep(0.35, 1.0, u)
	_apply_seat(_seat_weight)
	if _t >= 1.3:
		_burst(get_hit_center(), true)
		shake.emit(0.6)
		_sfx("roar", -2.0)
		_begin_rise(0.9)

func _begin_rise(speed: float) -> void:
	state = State.RISING
	_t = 0.0
	_rise_from = position
	_rig = null
	_play(&"rise", speed, 0.3)
	if not _sword_gripped:
		_grip_sword(0.4)

func _update_rising(_delta: float) -> void:
	var tr: Array = _clip_meta(&"rise", "travel", [0.8, 1.9, 0.44])
	var pos := _clip_pos(&"rise")
	var u := clampf(inverse_lerp(float(tr[0]), float(tr[1]), pos), 0.0, 1.0)
	position = _rise_from + _facing() * float(tr[2]) * _k * u
	if pos >= _clip_len(&"rise", 2.2) - 0.05:
		if _armed and _phase == 0:
			_begin_toss() # up from the throne, he throws the greatsword away: he means to beat you bare-handed
			return
		_begin_descend()

func _begin_descend() -> void:
	state = State.DESCEND
	_t = 0.0
	_rise_from = position
	_play(_walk_clip(), 0.85, 0.3)

## Walks down the dais steps to its foot, then roars.
func _update_descend(delta: float) -> void:
	var to := descend_to - _rise_from
	to.y = 0.0
	var dist := to.length()
	var speed := maxf(_walk_rate(_walk_clip()) * 0.85, 0.6)
	var u := clampf(_t * speed / maxf(dist, 0.01), 0.0, 1.0)
	position = _rise_from + to * u
	position.y = lerpf(_rise_from.y, descend_to.y, smoothstep(0.0, 1.0, u))
	_face(to, delta, 4.0)
	if u >= 1.0:
		state = State.ROAR
		_t = 0.0
		dormant = false
		if _stance_intro():
			_play(&"fist_idle", 1.0, 0.35) # he squares up bare-handed instead of roaring
		else:
			_play(&"roar", 1.0, 0.3)
		_sfx("roar", 4.0)
		shake.emit(1.0)
		_burst(global_position + Vector3(0.0, 0.5, 0.0), true)
		_shadow_wave(global_position, melee_radius * 1.6, 0.0, Vector3.ZERO, 0.0)
		awakened.emit()

# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	_time += delta
	_update_waves(delta)
	if alive:
		# Hit-stop: the clip freezes for a beat on every impact, then follows through.
		if _stop_left > 0.0:
			_stop_left -= delta
			if _anim != null:
				_anim.speed_scale = 0.0
			if _stop_left <= 0.0 and _anim != null:
				_anim.speed_scale = _resume_speed
			_update_hair(delta)
			return
		_t += delta
		if _holder != null and state in [State.PACE, State.WINDUP, State.MOVE, State.STRIKE, State.RECOVER]:
			var pk := clampf(delta * 10.0, 0.0, 1.0)
			_holder.rotation.x = lerpf(_holder.rotation.x, _pose_pitch, pk)
			_holder.rotation.y = lerpf(_holder.rotation.y, _pose_yaw, pk)
			_holder.rotation.z = lerpf(_holder.rotation.z, _pose_roll, pk)
			_holder.position.y = lerpf(_holder.position.y, _base_holder_y - _pose_dip, pk)
		match state:
			State.DORMANT:
				pass
			State.WAKING:
				_update_waking(delta)
			State.RISING:
				_update_rising(delta)
			State.DESCEND:
				_update_descend(delta)
			State.ROAR:
				_face(_flat_to_player(), delta, 2.0)
				if _stance_intro():
					if _t >= intro_stance_time:
						_enter_pace()
				else:
					if _t > 0.9 and _t < 1.6:
						shake.emit(0.25)
					if _t >= _clip_len(&"roar", 2.4) * 0.92:
						_enter_pace()
			State.PACE:
				_update_pace(delta)
			State.WINDUP, State.MOVE, State.STRIKE:
				_update_attack(delta)
			State.RECOVER:
				_face(_flat_to_player(), delta, 2.0)
				if _t >= recover_time / _speed():
					_enter_pace()
			State.TOSS:
				_update_toss(delta)
			State.CUTSCENE:
				_update_cutscene(delta)
		_update_glint(delta)
	_update_hair(delta)

## True when the entrance ends in the held fighting stance (intro_stance_time) instead of the roar.
func _stance_intro() -> bool:
	return intro_stance_time > 0.0 and not _armed and _clip(&"fist_idle") != null

func _enter_pace() -> void:
	if _phase_change_due():
		return
	state = State.PACE
	_t = 0.0
	_pace_time = randf_range(pace_time_min, pace_time_max) / _speed()
	if _mark != null:
		_mark.visible = false
	_reset_windup_pose()
	_set_knight_tint(Color(0.62, 0.3, 1.0))
	_set_charge(0.0)
	_play(_idle_clip(), 1.0, 0.3)

## Starts the sword toss or the half-health throne cutscene when their health threshold has been crossed.
func _phase_change_due() -> bool:
	if not alive:
		return false
	var f := hp / maxf(max_hp, 1.0)
	if _phase < 2 and not _armed and not two_health_bars and f <= half_hp_throne_threshold:
		knight_half_hp_cutscene()
		return true
	return false

func _update_pace(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	_track(delta)
	var want := melee_radius * (0.6 if _armed else 0.45)
	var walk := _walk_clip()
	if _player_ok() and dist > want:
		position += to_p.normalized() * move_speed * (1.0 if _armed else 1.15) * delta
		_keep_in_bounds()
		if _now_playing() != String(walk):
			_play(walk, move_speed / maxf(_walk_rate(walk), 0.1), 0.25)
	elif _now_playing() != String(_idle_clip()):
		_play(_idle_clip(), 1.0, 0.3)
	if not _player_ok() or _t < _pace_time:
		return
	var pick := _pick_attack(dist)
	if pick >= 0:
		_begin_attack(pick)

## The moves he has right now, chosen by range; never the same move twice in a row.
func _pick_attack(dist: float) -> int:
	var w := {}
	if _armed:
		var close := dist <= melee_radius * 0.95
		var mid := dist <= melee_radius * 2.0
		if close:
			w = {Atk.CLEAVE: 3.0, Atk.SWEEP: 3.0, Atk.LUNGE: 0.6}
		elif mid:
			w = {Atk.LUNGE: 3.0, Atk.SWEEP: 1.4, Atk.CLEAVE: 0.4}
		else:
			w = {Atk.LUNGE: 3.0}
		if _phase >= 2:
			w[Atk.DASH] = 1.2 if close else 3.0
	else:
		var allowed: Array = UNARMED_MOVES.slice(0, clampi(unarmed_melee_move_count, 1, UNARMED_MOVES.size()))
		var table := {}
		if dist <= 3.6:
			table = {Atk.HOOK: 3.0, Atk.BACKFIST: 2.6, Atk.KNEE: 2.0, Atk.POUND: 2.2, Atk.TACKLE: 0.5}
		elif dist <= 7.5:
			table = {Atk.KNEE: 3.0, Atk.POUND: 1.6, Atk.TACKLE: 2.4, Atk.HOOK: 0.4}
		else:
			table = {Atk.TACKLE: 3.0, Atk.KNEE: 1.0}
		for k: int in table:
			if allowed.has(k):
				w[k] = table[k]
		if w.is_empty():
			# Too far for the moves left switched on: close in first unless it has dragged on.
			if _t < _pace_time + 1.5:
				return -1
			w[allowed[0]] = 1.0
	if w.size() > 1 and w.has(_last_atk):
		w.erase(_last_atk)
	var total := 0.0
	for k: int in w:
		total += float(w[k])
	var r := randf() * total
	for k: int in w:
		r -= float(w[k])
		if r <= 0.0:
			return k
	return w.keys()[0]

# ---------------------------------------------------------------- attacks

func _is_travel_move(a: int) -> bool:
	return a in [Atk.LUNGE, Atk.DASH, Atk.KNEE, Atk.POUND, Atk.TACKLE]

func _begin_attack(a: int) -> void:
	_atk = a
	_last_atk = a
	if _ground_guard != null:
		_ground_guard.set("air_scale", 1.0)
	state = State.WINDUP
	_t = 0.0
	_hit_done = false
	_locked = false
	var to_p := _flat_to_player()
	_lock_dir = to_p.normalized() if to_p.length_squared() > 0.01 else _facing()
	var base: float = [cleave_windup, sweep_windup, lunge_windup, sword_dash_windup, hook_windup, knee_windup, backfist_windup, pound_windup, tackle_windup][a] * _tele_k(ATK_KEYS[a])
	_windup = maxf(base / _speed(), track_lock_lead + 0.12)
	_charged_dash = a == Atk.DASH and _opening_dash_pending
	_opening_dash_pending = false
	if _charged_dash:
		_windup = maxf(knight_phase2_sword_dash_charge_time * windup_charge_duration_multiplier, _windup)
	var clip := _role_clip(a)
	var hit := _hit_of(clip)
	# Travelling moves crouch into the push-off during the wind-up; the move itself plays the rest of the clip up to the blow.
	_pre = hit
	if _is_travel_move(a):
		var tr: Array = _clip_meta(clip, "travel", [])
		_pre = clampf(float(tr[0]) if tr.size() == 3 else hit * 0.45, 0.0, maxf(hit - 0.08, 0.0))
	_start_clip(clip, _pre, _windup)
	if _charged_dash and _anim != null and _anim.has_animation(clip):
		_dash_hold_at = _pre * knight_phase2_dash_hold_fraction
		_anim.seek(0.0, true)
		_anim.speed_scale = 1.0
	attack_started.emit(ATK_NAMES[a])
	_telegraph_attack(a)
	if a == Atk.BACKFIST:
		_glint_t = _windup # the dark glint gathers on his gauntlet as he winds up

## How far a travelling move carries him (metres), given how far away Space Nomad is.
func _move_distance(a: int, dist: float) -> float:
	match a:
		Atk.LUNGE:
			return clampf(dist + 2.0, 4.0, lunge_max)
		Atk.DASH:
			return clampf(dist + 3.0, 5.0, sword_dash_distance)
		Atk.TACKLE:
			return clampf(dist + 2.5, 3.0, tackle_distance)
		Atk.KNEE:
			return clampf(dist - 0.8, 0.6, knee_step_distance)
		Atk.POUND:
			return clampf(dist - 1.4, 0.0, 3.0)
	return 0.0

func _move_speed_of(a: int) -> float:
	match a:
		Atk.LUNGE:
			return lunge_speed
		Atk.DASH:
			return sword_dash_speed
		Atk.TACKLE:
			return tackle_speed
		Atk.KNEE:
			return knee_step_speed
	return 9.0

func _show_wedge(at: Vector3, radius: float, half_deg: float) -> void:
	_mark_mat.set_shader_parameter("shape", 0)
	_mark_mat.set_shader_parameter("half_angle", deg_to_rad(half_deg) if half_deg < 179.0 else 4.0)
	_mark_mat.set_shader_parameter("fill", 0.0)
	_mark.global_transform = Transform3D(Basis(Vector3.UP, rotation.y).scaled(Vector3(radius, 1.0, radius)), Vector3(at.x, _floor_y + 0.07, at.z))
	_mark.visible = false

## A lane from his feet along the move (disabled: zero floor markers).
func _show_lane(from: Vector3, length: float) -> void:
	_mark_mat.set_shader_parameter("shape", 1)
	_mark_mat.set_shader_parameter("fill", 0.0)
	var mid := from + _facing() * length * 0.5
	_mark.global_transform = Transform3D(Basis(Vector3.UP, rotation.y).scaled(Vector3(lunge_half_width, 1.0, length * 0.5)), Vector3(mid.x, _floor_y + 0.07, mid.z))
	_mark.visible = false

func _update_attack(delta: float) -> void:
	if state == State.WINDUP:
		if _charged_dash:
			_update_charged_dash_hold()
		var left := _windup - _t
		if not _locked and left > track_lock_lead:
			_track(delta)
			var to_p := _flat_to_player()
			if to_p.length_squared() > 0.01:
				_lock_dir = to_p.normalized()
		elif not _locked:
			# Committed: from here the blow goes where he is facing, wherever Space Nomad goes.
			_locked = true
			_lock_dir = _facing()
		var u := clampf(_t / maxf(_windup, 0.01), 0.0, 1.0)
		_set_charge(u * u)
		match _atk:
			Atk.CLEAVE: # tall overhead backward arch
				_pose_pitch = -0.20 * u
				_pose_yaw = -0.18 * u
				_pose_roll = 0.08 * u
				_pose_dip = 0.0
			Atk.SWEEP: # deep lateral torso coil
				_pose_pitch = 0.07 * u
				_pose_yaw = 0.38 * _sweep_dir * u
				_pose_roll = -0.12 * _sweep_dir * u
				_pose_dip = 0.09 * u
			Atk.LUNGE: # fencing forward point-lock
				_pose_pitch = 0.22 * u
				_pose_yaw = -0.24 * u
				_pose_roll = 0.08 * u
				_pose_dip = 0.14 * u
			Atk.DASH: # low coiled iai draw-back
				_pose_pitch = 0.26 * u
				_pose_yaw = 0.34 * u
				_pose_roll = 0.14 * u
				_pose_dip = 0.22 * u
			Atk.HOOK: # boxer right-hook shoulder wind-back
				_pose_pitch = 0.10 * u
				_pose_yaw = -0.36 * u
				_pose_roll = 0.12 * u
				_pose_dip = 0.10 * u
			Atk.KNEE: # sprinter knee-drive coil
				_pose_pitch = 0.24 * u
				_pose_yaw = 0.10 * u
				_pose_roll = -0.10 * u
				_pose_dip = 0.18 * u
			Atk.BACKFIST: # reverse-turned torso look-back
				_pose_pitch = -0.08 * u
				_pose_yaw = 0.44 * u
				_pose_roll = -0.10 * u
				_pose_dip = 0.06 * u
			Atk.POUND: # towering double-fist rear-back
				_pose_pitch = -0.22 * u
				_pose_yaw = 0.0
				_pose_roll = 0.0
				_pose_dip = -0.04 * u
			Atk.TACKLE: # dropped-shoulder bull-charge crouch
				_pose_pitch = 0.30 * u
				_pose_yaw = -0.20 * u
				_pose_roll = 0.18 * u
				_pose_dip = 0.24 * u
		if _t >= _windup:
			if _is_travel_move(_atk):
				_begin_move()
			else:
				_do_strike()
	elif state == State.MOVE:
		var g := clampf((_t - _windup) / maxf(_move_time, 0.01), 0.0, 1.0)
		var e := 1.0 - pow(1.0 - g, 1.8)
		var p := _leap_from.lerp(_leap_to, e)
		position.x = p.x
		position.z = p.z
		position.y = lerpf(_leap_from.y, _floor_y, smoothstep(0.0, 0.6, g))
		_keep_in_bounds()
		_trail_t -= delta
		if _trail_t <= 0.0:
			_trail_t = 0.045
			_burst(global_position + Vector3(0.0, 0.25 + randf() * 0.6, 0.0), false)
		# Body contact on the charging moves hurts too (once per move).
		if _atk in [Atk.LUNGE, Atk.DASH, Atk.TACKLE] and not _hit_done and _player_ok() and _flat_to_player().length() < hit_radius + 0.9 and _player_height() < 2.2:
			_hit_done = true
			match _atk:
				Atk.DASH:
					_hit(sword_dash_damage, heavy_knockback)
				Atk.TACKLE:
					_hit(tackle_damage, tackle_knockback)
				_:
					_hit(lunge_damage * 0.8, heavy_knockback)
		if g >= 1.0:
			_do_strike()
	elif state == State.STRIKE:
		var a := _clip(_cur_clip)
		var end := a.length - 0.05 if a != null else 0.0
		var follow := 0.55 if not _armed else 0.7
		var pos := _anim.current_animation_position if _anim != null and _anim.is_playing() else end
		if _anim == null or not _anim.is_playing() or pos >= minf(end, _hit_of(_cur_clip) + follow) or _t > 2.5:
			state = State.RECOVER
			_t = 0.0
			if _ground_guard != null:
				_ground_guard.set("air_scale", 1.0)
			_play(_idle_clip(), 1.0, 0.3)

func _begin_move() -> void:
	_charged_dash = false
	_reset_windup_pose()
	state = State.MOVE
	_locked = true
	_leap_from = position
	var reach := _move_distance(_atk, _flat_to_player().length())
	var land := _push_out(Vector2(position.x, position.z) + Vector2(_lock_dir.x, _lock_dir.z) * reach, hit_radius * 0.8)
	_leap_to = Vector3(land.x, _floor_y, land.y)
	var dist := Vector2(_leap_to.x - _leap_from.x, _leap_to.z - _leap_from.z).length()
	_move_time = clampf(dist / maxf(_move_speed_of(_atk), 1.0), 0.12, 1.4)
	if _anim != null and _anim.is_playing():
		_anim.speed_scale = clampf((_hit_of(_cur_clip) - _anim.current_animation_position) / _move_time, 0.3, 4.0)
		if _atk == Atk.POUND and _ground_guard != null:
			# a short hop does not rocket to the full height of the leap the clip was made for
			_ground_guard.set("air_scale", clampf(pow(1.0 / maxf(_anim.speed_scale, 1.0), pound_leap_height_power), pound_leap_min_height, 1.0))
	_sfx("dash", 0.0, 1.0 if _armed else 1.3)
	shake.emit(0.2)

func _do_strike() -> void:
	state = State.STRIKE
	_locked = true
	if _mark != null:
		_mark.visible = false
	_reset_windup_pose()
	_set_knight_tint(Color(0.62, 0.3, 1.0))
	_set_charge(0.0)
	_strike()
	_resume_speed = 1.1
	_stop_left = hit_stop_time

func _strike() -> void:
	var fwd := _facing()
	match _atk:
		Atk.CLEAVE:
			# The blade comes down like a falling gate: a narrow, long wedge with a crack of shadow where it bites the stone.
			_sfx("hit", 3.0, 0.8)
			shake.emit(0.85)
			var tip := global_position + fwd * melee_radius * 0.95
			_burst(tip + Vector3(0.0, 0.3, 0.0), true)
			_ooze(tip, 1.6, 2.6)
			_swing_fx(melee_radius * 1.25, cleave_half_angle_deg)
			if _in_wedge(melee_radius * 1.25, cleave_half_angle_deg, fwd) and _player_height() < 2.6:
				_hit(cleave_damage, heavy_knockback)
		Atk.SWEEP:
			_sfx("hit", 0.0, 1.1)
			shake.emit(0.5)
			_swing_fx(melee_radius, sweep_half_angle_deg)
			# A crescent of shadow rolls out across the lane in front of him: jump it or roll through it.
			_shadow_wave(global_position, shadow_wave_reach, shadow_wave_damage, fwd, deg_to_rad(shadow_wave_arc_deg))
			# Waist height: a jump clears the blade itself.
			if _in_wedge(melee_radius, sweep_half_angle_deg, fwd) and _player_height() < 0.9:
				_hit(sweep_damage, heavy_knockback * 0.8)
		Atk.LUNGE:
			_sfx("hit", 2.0, 0.95)
			shake.emit(0.85)
			_burst(global_position + fwd * 1.4 + Vector3(0.0, 0.3, 0.0), true)
			_ooze(global_position + fwd * 1.6, 1.1, 2.0)
			_swing_fx(melee_radius * 0.8, 70.0)
			if not _hit_done and _in_wedge(melee_radius * 0.8, 70.0, fwd) and _player_height() < 2.2:
				_hit_done = true
				_hit(lunge_damage, heavy_knockback)
		Atk.DASH:
			# The dash ends in a full spinning cut.
			_sfx("hit", 3.0, 1.2)
			shake.emit(0.8)
			_swing_fx(3.8, 180.0)
			_shadow_wave(global_position, 5.5, 0.0, Vector3.ZERO, 0.0)
			if not _hit_done and _player_ok() and _flat_to_player().length() < 3.8 and _player_height() < 2.2:
				_hit_done = true
				_hit(sword_dash_damage, heavy_knockback)
		Atk.HOOK:
			_sfx("punch", 2.0, 0.8)
			shake.emit(0.6)
			_burst(_hand_point(), true)
			if _in_wedge(3.4, 60.0, fwd) and _player_height() < 2.4:
				_hit(hook_damage, heavy_knockback)
		Atk.KNEE:
			_sfx("punch", 0.0, 1.15)
			shake.emit(0.45)
			_burst(global_position + fwd * 1.2 + Vector3(0.0, 0.25 * model_scale, 0.0), false)
			if _in_wedge(3.0, 55.0, fwd) and _player_height() < 2.2:
				_hit(knee_damage, heavy_knockback * 0.75)
		Atk.BACKFIST:
			_sfx("punch", 1.0, 1.3)
			shake.emit(0.5)
			_glint_t = 0.0
			for i in 5:
				var a := rotation.y + deg_to_rad(lerpf(-150.0, 150.0, float(i) / 4.0))
				_burst(global_position + Vector3(sin(a), 0.0, cos(a)) * 2.6 + Vector3(0.0, 0.45 * model_scale, 0.0), i == 2)
			if _in_wedge(3.8, 165.0, fwd) and _player_height() < 2.4:
				_hit(backfist_damage, heavy_knockback * 0.85)
		Atk.POUND:
			# Both gauntlets into the flagstones: a short tremor ring runs out over the floor.
			_sfx("hit", 4.0, 0.65)
			_sfx_alt("punch", 0.0, 0.6)
			shake.emit(1.0)
			var at := global_position + fwd * 1.1
			_burst(at + Vector3(0.0, 0.2, 0.0), true)
			_ooze(at, 1.8, 2.8)
			_shadow_wave(at, tremor_radius, tremor_damage, Vector3.ZERO, 0.0)
			if _player_ok() and _flat_gap(at) <= 2.6 and _player_height() < 1.5:
				_hit(pound_damage, heavy_knockback)
		Atk.TACKLE:
			_sfx("punch", 3.0, 0.7)
			shake.emit(0.7)
			_burst(global_position + fwd * 1.0 + Vector3(0.0, 0.4 * model_scale, 0.0), true)
			if not _hit_done and _in_wedge(3.0, 80.0, fwd) and _player_height() < 2.2:
				_hit_done = true
				_hit(tackle_damage, tackle_knockback)

## Sends a hit to the car (damage x Earth element, knockback from last_hit_knockback, stagger clip).
func _hit(fraction: float, knockback: float) -> void:
	last_hit_knockback = knockback
	hit_player.emit(self, fraction)

func _player_height() -> float:
	return player.global_position.y - _floor_y if player != null and is_instance_valid(player) else 0.0

func _flat_gap(at: Vector3) -> float:
	if player == null or not is_instance_valid(player):
		return INF
	return Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length()

func _in_wedge(radius: float, half_deg: float, fwd: Vector3) -> bool:
	if not _player_ok():
		return false
	var to := _flat_to_player()
	var d := to.length()
	if d > radius + 0.35:
		return false
	return d < hit_radius + 0.5 or half_deg >= 179.0 or to.normalized().dot(fwd) >= cos(deg_to_rad(half_deg))

func _hand_point() -> Vector3:
	if _hand != null:
		return _content(_hand).global_position
	return global_position + _facing() * 1.0 + Vector3(0.0, model_scale * 0.5, 0.0)

## Shadow sprays along the arc the blow just cut (plus a fading fan on the floor only with the indicators switch on).
func _swing_fx(radius: float, half_deg: float) -> void:
	var steps := 4 if half_deg < 90.0 else 8
	for i in steps:
		var a := rotation.y + deg_to_rad(lerpf(-half_deg, half_deg, float(i) / float(steps - 1)))
		_burst(global_position + Vector3(sin(a), 0.0, cos(a)) * radius * 0.7 + Vector3(0.0, 0.4, 0.0), false)

## A pool of shadow tar that spreads where a blow bit the stone, then seeps away.
func _ooze(at: Vector3, size: float, life: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load(DIR + "shadow_ooze.gdshader")
	mat.set_shader_parameter("mode", 0)
	mat.set_shader_parameter("seed", randf() * 20.0)
	mat.set_shader_parameter("spread", 0.2)
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(size, 1.0, size)), Vector3(at.x, maxf(at.y, _floor_y) + 0.06, at.z))
	var tw := mi.create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("spread", v), 0.2, 1.0, 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_interval(life)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("spread", v), 1.0, 0.0, 1.2)
	tw.tween_callback(mi.queue_free)

## Band of shadow racing out over the floor from `at` to `reach` metres. damage > 0 hits a grounded player as it passes (jump or
## roll to clear it). arc > 0 makes it a crescent of that half-angle (radians) round `dir` instead of a full ring.
func _shadow_wave(at: Vector3, reach: float, damage: float, dir: Vector3, arc: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load(DIR + "shadow_ooze.gdshader")
	mat.set_shader_parameter("mode", 1)
	mat.set_shader_parameter("seed", randf() * 20.0)
	mat.set_shader_parameter("arc", arc if arc > 0.0 else 4.0)
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	var ring := MeshInstance3D.new()
	ring.mesh = pm
	ring.material_override = mat
	ring.top_level = true
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	var yaw := atan2(dir.x, dir.z) if dir.length_squared() > 0.001 else 0.0
	ring.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, _floor_y + 0.1, at.z))
	_waves.append({"node": ring, "mat": mat, "r": 0.8, "reach": reach, "hit": damage <= 0.0, "dmg": damage, "dir": dir.normalized() if arc > 0.0 else Vector3.ZERO, "arc": arc, "speed": shadow_wave_speed if arc > 0.0 else 9.0})

func _update_waves(delta: float) -> void:
	for i in range(_waves.size() - 1, -1, -1):
		var wv: Dictionary = _waves[i]
		var node: MeshInstance3D = wv["node"]
		var reach := float(wv["reach"])
		var r := float(wv["r"]) + float(wv["speed"]) * delta
		wv["r"] = r
		# The shader's band sits at 0.84 of the plane's half-size.
		node.scale = Vector3(r / 0.84, 1.0, r / 0.84)
		(wv["mat"] as ShaderMaterial).set_shader_parameter("fade", clampf((reach - r) / 2.5, 0.0, 1.0))
		if not bool(wv["hit"]) and alive and _player_ok() and absf(_flat_gap(node.global_position) - r) < 0.6:
			var inside := true
			if float(wv["arc"]) > 0.0:
				var to := player.global_position - node.global_position
				to.y = 0.0
				inside = to.length_squared() < 0.01 or to.normalized().dot(wv["dir"]) >= cos(float(wv["arc"]))
			var grounded := player is CharacterBody3D and (player as CharacterBody3D).is_on_floor()
			if inside and (grounded or _player_height() < 0.35):
				wv["hit"] = true
				_hit(float(wv["dmg"]), heavy_knockback * 0.5)
		if r >= reach:
			node.queue_free()
			_waves.remove_at(i)

func _clear_waves() -> void:
	for wv: Dictionary in _waves:
		(wv["node"] as Node).queue_free()
	_waves.clear()

# ---------------------------------------------------------------- dark glint (Spinning Backfist tell)

func _build_glint() -> void:
	if _hand == null:
		return
	var c := _content(_hand)
	_glint = OmniLight3D.new()
	_glint.light_color = Color(0.7, 0.3, 1.0)
	_glint.light_energy = 0.0
	_glint.omni_range = 1.6
	c.add_child(_glint)
	_glint_mat = StandardMaterial3D.new()
	_glint_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glint_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glint_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glint_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_glint_mat.albedo_texture = _soft_dot()
	_glint_mat.albedo_color = Color(1.4, 0.5, 2.6, 0.0)
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.55
	_glint_spark = MeshInstance3D.new()
	_glint_spark.mesh = q
	_glint_spark.material_override = _glint_mat
	_glint_spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.add_child(_glint_spark)

func _update_glint(delta: float) -> void:
	if _glint == null:
		return
	var on := state == State.WINDUP and _atk == Atk.BACKFIST
	var u := clampf(_t / maxf(_windup, 0.01), 0.0, 1.0) if on else 0.0
	var target := u * u
	_glint_v = move_toward(_glint_v, target, delta * (6.0 if on else 3.0))
	_glint.light_energy = _glint_v * 3.0
	_glint_mat.albedo_color.a = _glint_v * (0.85 + 0.15 * sin(_time * 40.0))
	_glint_spark.scale = Vector3.ONE * (0.6 + _glint_v * 0.8)

# ---------------------------------------------------------------- weapon toss

## Just up from the throne he looks down on Space Nomad and throws the greatsword away: it spins end over end out over the hall
## and buries its point in the flagstones off to one side, where it stands until he calls it back. He comes down the steps
## bare-handed and fights with his fists.
func _begin_toss() -> void:
	state = State.TOSS
	_t = 0.0
	_toss_released = false
	_toss_target = _pick_toss_target()
	var clip: StringName = &"throw" if _clip(&"throw") != null else &"roar"
	_cur_clip = clip
	_play(clip, toss_clip_speed, 0.25)
	_sfx("charge", 0.0, 0.7)
	phase_changed.emit("unarmed")

## Where the sword lands: out to whichever side of the foot of the dais has more room, kept off the pews and pillars.
func _pick_toss_target() -> Vector3:
	var side := Vector3(cos(_throne_rot), 0.0, -sin(_throne_rot)) # his left while he faces the hall
	var ahead := Vector3(sin(_throne_rot), 0.0, cos(_throne_rot))
	var best := descend_to
	var best_room := -1.0
	for sx: float in [-1.0, 1.0]:
		var want := descend_to + side * sx * toss_distance + ahead * 2.0
		var p := _push_out(Vector2(want.x, want.z), 1.2)
		var room := Vector2(p.x - descend_to.x, p.y - descend_to.z).length()
		if room > best_room:
			best_room = room
			best = Vector3(p.x, _floor_y, p.y)
	return best

func _update_toss(delta: float) -> void:
	var release := _hit_of(_cur_clip) if _cur_clip == &"throw" else 0.9
	var pos := _clip_pos(_cur_clip)
	if not _toss_released:
		# He turns his shoulder to the spot and flings the blade away without a second look at it.
		var to := _toss_target - position
		to.y = 0.0
		_face(to, delta, 7.0)
		if pos >= release:
			_toss_released = true
			_throw_sword()
	else:
		_face(_flat_to_player(), delta, 3.0)
		if pos >= _clip_len(_cur_clip, 2.2) - 0.15 or _t > 3.5:
			_armed = false
			_begin_descend()

## The sword standing in the floor: point a hand's breadth into the stone at `tip`, leaning a little away from `from`.
func _stuck_xf(tip: Vector3, from: Vector3) -> Transform3D:
	var away := tip - from
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	var y := (Vector3.DOWN + away * 0.18).normalized() # +Y of the sword runs from the grip to the point
	var x := y.cross(Vector3.UP).normalized()
	var grip := tip - y * _sword_len
	return Transform3D(Basis(x, y, x.cross(y)), grip)

func _throw_sword() -> void:
	var par := get_parent() as Node3D
	if _sword == null or par == null:
		return
	var from := _sword.global_transform
	_sword.reparent(par, true)
	_sword.top_level = true
	_sword.global_transform = from
	_sword_gripped = false
	var tip := _toss_target + Vector3(0.0, -0.12 * _k, 0.0)
	var to := _stuck_xf(tip, global_position)
	var p0 := from.origin
	var p2 := to.origin
	var p1 := (p0 + p2) * 0.5 + Vector3(0.0, maxf(3.0, p0.distance_to(p2) * 0.4), 0.0)
	var b0 := from.basis.get_rotation_quaternion()
	var b2 := to.basis.get_rotation_quaternion()
	var flight := clampf(p0.distance_to(p2) / 15.0, 0.45, 1.0)
	_sfx("dash", 0.0, 0.8)
	var tw := _sword.create_tween()
	tw.tween_method(func(u: float) -> void:
		var e := u * u * (3.0 - 2.0 * u) * 0.35 + u * 0.65
		var a := p0.lerp(p1, e)
		var b := p1.lerp(p2, e)
		var spin := Basis(Vector3.RIGHT, (1.0 - e) * TAU * 2.0)
		_sword.global_transform = Transform3D(Basis(b0.slerp(b2, e)) * spin, a.lerp(b, e)), 0.0, 1.0, flight)
	tw.tween_callback(_sword_landed.bind(to))

func _sword_landed(xf: Transform3D) -> void:
	_sword.global_transform = xf
	shake.emit(0.5)
	_sfx_alt("hit", 2.0, 1.4)
	_burst(_toss_target + Vector3(0.0, 0.25, 0.0), true)
	_sword_ooze = _ooze_keep(_toss_target, 0.9)

## A shadow pool that stays until it is freed (the one under the thrown sword).
func _ooze_keep(at: Vector3, size: float) -> MeshInstance3D:
	_ooze(at, size, 9999.0)
	return get_child(get_child_count() - 1) as MeshInstance3D

# ---------------------------------------------------------------- 50% cutscene: the sword is summoned

## knight_half_hp_cutscene: at half_hp_throne_threshold health he stops, raises a hand and calls the greatsword back. A violet
## spell circle opens under the sword and it sinks through the floor; a second circle opens at his feet and the sword rises out
## of it, hilt first; he stoops, takes it and draws it up out of the stone, and the moment it is in his hands he opens with the
## Sword Dash. He cannot be hurt during the cutscene. The car points a camera at him and letterboxes the picture while
## cutscene_active is on.
func knight_half_hp_cutscene() -> void:
	if not alive or _phase >= 2:
		return
	_phase = 2
	state = State.CUTSCENE
	cutscene_active = true
	_charged_dash = false
	if _fx != null:
		_fx.stop_all()
	_t = 0.0
	_cut_step = 0
	_clear_waves()
	if _mark != null:
		_mark.visible = false
	_set_charge(0.0)
	_glint_t = 0.0
	var to_p := _flat_to_player()
	if to_p.length_squared() > 0.01:
		rotation.y = atan2(to_p.x, to_p.z)
	var clip: StringName = &"summon" if _clip(&"summon") != null else &"roar"
	_play(clip, 1.0, 0.25)
	_sfx("roar", 0.0)
	shake.emit(0.4)
	# Circle under the sword where it stands in the floor.
	var at := _sword.global_transform * Vector3(0.0, _sword_len, 0.0) if _sword != null else global_position
	_circle_from = _spell_circle(Vector3(at.x, _floor_y, at.z), 1.6)
	cutscene_started.emit()

## First bar empty: he sinks to one knee and stays there, so it looks like the end; then phase 2 begins.
func _first_bar_down() -> void:
	_bar1_down = true
	_kneel_held = false
	state = State.CUTSCENE
	cutscene_active = true # untouchable while down
	_cut_step = -2
	_t = 0.0
	if _fx != null:
		_fx.stop_all()
	_clear_waves()
	if _mark != null:
		_mark.visible = false
	_set_charge(0.0)
	var clip: StringName = &"death" if _clip(&"death") != null else &"idle"
	_play(clip, kneel_clip_speed, 0.2)
	_kneel_hold_at = _clip(clip).length * clampf(kneel_clip_fraction, 0.05, 1.0) if _clip(clip) != null else 1.0
	_sfx("roar", -3.0, 0.7)
	shake.emit(0.5)

func _refill_second_bar() -> void:
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		hp = v
		hp_changed.emit(hp, max_hp), 0.0, max_hp, maxf(second_bar_refill_time, 0.05))

func _update_cutscene(delta: float) -> void:
	if _cut_step == -2:
		if not _kneel_held and _clip_pos(&"death") >= _kneel_hold_at:
			_kneel_held = true
			_anim.speed_scale = 0.0
		if _kneel_held:
			_hold_t += delta
			if _hold_t >= kneel_hold_time:
				_hold_t = 0.0
				knight_half_hp_cutscene()
				_refill_second_bar()
		return
	match _cut_step:
		0: # hand raised: at the top of the gesture the sword sinks through its circle
			var clip: StringName = &"summon" if _clip(&"summon") != null else &"roar"
			var peak := _hit_of(clip) if clip == &"summon" else 0.9
			_armor.set_shader_parameter("charge", clampf(_t / maxf(peak, 0.1), 0.0, 1.0) * 0.8)
			if _clip_pos(clip) >= peak:
				_cut_step = 1
				_t = 0.0
				_sink_from = _sword.global_transform
				_sfx_alt("charge", 2.0, 0.55)
				_burst(_sink_from.origin + _sink_from.basis.y * _sword_len * 0.6, true)
				if _sword_ooze != null and is_instance_valid(_sword_ooze):
					_sword_ooze.queue_free()
		1: # the sword phases down into the floor
			var u := clampf(_t / summon_sink_time, 0.0, 1.0)
			var e := u * u
			_sword.global_transform = Transform3D(_sink_from.basis, _sink_from.origin + Vector3(0.0, -(_sword_len + 0.3 * _k) * e, 0.0))
			_set_sword_glow(u)
			if u >= 1.0:
				_sword.visible = false
				_close_circle(_circle_from)
				# The second circle opens where it will come up: under his left hand as he stoops for it.
				_rise_at = _pickup_spot()
				_circle_to = _spell_circle(_rise_at, 1.4)
				_cut_step = 2
				_t = 0.0
				_play(&"pickup" if _clip(&"pickup") != null else &"idle", summon_clip_speed, 0.25)
		2: # it rises hilt first out of the circle at his feet; he stoops and closes his hand on the grip
			var grab := _hit_of(&"pickup") if _clip(&"pickup") != null else 0.6
			var pos := _clip_pos(&"pickup")
			var lead := maxf(grab - 0.15, 0.05)
			var u := clampf(pos / lead, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - u, 2.0)
			_sword.visible = true
			var grip_y := lerpf(_floor_y - 0.4 * _k, _floor_y + 0.3 * _k, e)
			var hand := _left_hand_point()
			var xz := Vector3(_rise_at.x, 0.0, _rise_at.z).lerp(Vector3(hand.x, 0.0, hand.z), smoothstep(0.6, 1.0, u))
			_sword.global_transform = Transform3D(_upright_basis(), Vector3(xz.x, grip_y, xz.z))
			_set_sword_glow(1.0 - u * 0.6)
			if pos >= grab:
				_cut_step = 3
				_t = 0.0
				shake.emit(0.5)
				_sfx("hit", 0.0, 1.5)
				_burst(Vector3(xz.x, _floor_y + 0.3, xz.z), true)
				phase_changed.emit("armed")
		3: # he draws it up out of the stone in his left hand, then swings it into his two-handed guard
			var hand := _left_hand_point()
			_sword.global_transform = Transform3D(_upright_basis(), hand)
			_set_sword_glow(maxf(0.4 - _t, 0.0))
			var pos := _clip_pos(&"pickup")
			if pos >= _clip_len(&"pickup", 3.0) - 0.45 or _t > 2.5:
				_close_circle(_circle_to)
				_set_sword_glow(0.0)
				_grip_sword(0.3)
				_armed = true
				_eye_mat.albedo_color = VIOLET * 2.0
				if phase2_plunge_enabled and _clip(&"cleave") != null:
					_cut_step = 4
					_t = 0.0
					_plunge_stage = 0
					_play(&"cleave", plunge_swing_speed, 0.3)
					_sfx("charge", 0.0, 0.6)
				else:
					_finish_cutscene()
		4: # he heaves the greatsword up over his head, holds it there, then drives it down into the floor
			var hit := _hit_of(&"cleave")
			var pos := _clip_pos(&"cleave")
			if _plunge_stage == 0:
				_armor.set_shader_parameter("charge", clampf(pos / maxf(hit * plunge_raise_fraction, 0.05), 0.0, 1.0))
				_set_sword_glow(clampf(pos / maxf(hit * plunge_raise_fraction, 0.05), 0.0, 1.0) * 0.8)
				if pos >= hit * plunge_raise_fraction:
					_plunge_stage = 1
					_t = 0.0
					if _anim != null:
						_anim.speed_scale = 0.0
					shake.emit(0.3)
			elif _plunge_stage == 1:
				if _t >= plunge_raise_hold:
					_plunge_stage = 2
					if _anim != null:
						_anim.speed_scale = plunge_swing_speed * 1.25
					_sfx("dash", 2.0, 0.7)
			elif pos >= hit or _t > plunge_raise_hold + 3.0:
				if _anim != null:
					_anim.speed_scale = 0.0 # he stays down on the buried blade
				var tip := _sword.global_transform * Vector3(0.0, _sword_len, 0.0) if _sword != null else global_position + _facing() * 2.0
				tip.y = _floor_y
				_set_charge(0.0)
				_set_sword_glow(1.0)
				shake.emit(1.0)
				_sfx("hit", 4.0, 0.7)
				_sfx_alt("roar", 2.0, 0.8)
				_burst(tip + Vector3(0.0, 0.3, 0.0), true)
				_shadow_wave(tip, melee_radius * 2.2, 0.0, Vector3.ZERO, 0.0)
				_ooze(tip, 1.4, plunge_hold_time + 1.5)
				_cut_step = 5
				_t = 0.0
				sword_plunged.emit(tip)
		5: # kneeling on the sword while the hall comes down around him
			_set_sword_glow(maxf(1.0 - _t / maxf(plunge_hold_time, 0.1), 0.0))
			if _t >= plunge_hold_time:
				_set_sword_glow(0.0)
				_finish_cutscene()

## The rise from the summon has finished: the cutscene ends and he opens straight into the Sword Dash.
func _finish_cutscene() -> void:
	_cut_step = -1
	cutscene_active = false
	cutscene_finished.emit()
	_sfx("roar", 2.0)
	_opening_dash_pending = true # the opener is the deliberately charged Sword Dash
	_begin_attack(Atk.DASH)

## World point of his left palm (the stooping pick-up grabs with that hand).
func _left_hand_point() -> Vector3:
	if _skel != null:
		var b := MixamoModel.bone(_skel, "LeftHand")
		if b >= 0:
			return _skel.global_transform * _skel.get_bone_global_pose(b).origin
	return global_position + _facing() * 0.8 + Vector3(0.0, 0.4, 0.0)

## Where the sword comes up: under his left hand at the bottom of the pick-up (from the clip, measured when the set was built).
func _pickup_spot() -> Vector3:
	var side := Vector3(cos(rotation.y), 0.0, -sin(rotation.y)) # his left
	var p := global_position + side * 0.32 * model_scale + _facing() * 0.2 * model_scale
	return Vector3(p.x, _floor_y, p.z)

## Blade straight down (point in the floor), flat towards whoever he faces.
func _upright_basis() -> Basis:
	var y := Vector3.DOWN
	var x := _facing().cross(y).normalized()
	return Basis(x, y, x.cross(y))

## Violet glow over the sword while it phases through the floor (0 = plain steel).
func _set_sword_glow(v: float) -> void:
	if _sword == null:
		return
	if _sword_glow == null:
		_sword_glow = StandardMaterial3D.new()
		_sword_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_sword_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_sword_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_sword_glow.albedo_color = Color(1.2, 0.35, 2.4, 0.0)
	_sword_glow.albedo_color.a = clampf(v, 0.0, 1.0) * 0.75
	for mi: MeshInstance3D in _sword.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = _sword_glow if v > 0.01 else null

## A violet spell circle opening on the floor (rings, runes and a star drawn by spell_circle.gdshader), with its own light and
## motes of light drifting up out of it. Returns the node so the cutscene can close it again.
func _spell_circle(at: Vector3, radius: float) -> Node3D:
	var host := Node3D.new()
	host.top_level = true
	add_child(host)
	host.global_position = Vector3(at.x, _floor_y + 0.05, at.z)
	var mat := ShaderMaterial.new()
	mat.shader = load(DIR + "spell_circle.gdshader")
	mat.set_shader_parameter("grow", 0.0)
	mat.set_shader_parameter("seed", randf() * 10.0)
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	var disc := MeshInstance3D.new()
	disc.name = "Disc"
	disc.mesh = pm
	disc.material_override = mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.scale = Vector3(radius, 1.0, radius)
	host.add_child(disc)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = Color(0.7, 0.3, 1.0)
	light.light_energy = 0.0
	light.omni_range = radius * 3.0
	light.position = Vector3(0.0, 0.6, 0.0)
	host.add_child(light)
	var motes := CPUParticles3D.new()
	motes.name = "Motes"
	motes.amount = 40
	motes.lifetime = 1.4
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	motes.emission_ring_axis = Vector3.UP
	motes.emission_ring_radius = radius * 0.85
	motes.emission_ring_inner_radius = radius * 0.2
	motes.emission_ring_height = 0.05
	motes.direction = Vector3.UP
	motes.spread = 12.0
	motes.gravity = Vector3(0.0, 1.2, 0.0)
	motes.initial_velocity_min = 0.4
	motes.initial_velocity_max = 1.6
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.6, 0.6, 2.8, 1.0))
	ramp.set_color(1, Color(0.5, 0.1, 1.0, 0.0))
	motes.color_ramp = ramp
	motes.mesh = _embers.mesh.duplicate()
	(motes.mesh as QuadMesh).size = Vector2.ONE * 0.06
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(motes)
	var tw := host.create_tween().set_parallel(true)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("grow", v), 0.0, 1.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(light, "light_energy", 2.2, 0.45)
	_sfx_alt("charge", -1.0, 1.6)
	return host

func _close_circle(host: Node3D) -> void:
	if host == null or not is_instance_valid(host):
		return
	var disc := host.get_node("Disc") as MeshInstance3D
	var mat := disc.material_override as ShaderMaterial
	(host.get_node("Motes") as CPUParticles3D).emitting = false
	var tw := host.create_tween().set_parallel(true)
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter("grow", v), 1.0, 0.0, 0.6).set_ease(Tween.EASE_IN)
	tw.tween_property(host.get_node("Light"), "light_energy", 0.0, 0.6)
	tw.chain().tween_callback(host.queue_free)

# ---------------------------------------------------------------- damage

func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, model_scale * (0.36 if state <= State.RISING or state == State.CUTSCENE else 0.5), 0.0)

func take_hit(damage: float) -> void:
	if not alive:
		return
	if dormant:
		# Seated or still coming down the steps: the blow glances off his dark aura, and it certainly gets his attention.
		_burst(get_hit_center(), false)
		_flash()
		wake()
		return
	if cutscene_active:
		_burst(get_hit_center(), false) # the shadow around him turns the blade during the cutscene
		return
	hp = maxf(hp - damage, 0.0)
	hp_changed.emit(hp, max_hp)
	_flash()
	_burst(get_hit_center(), false)
	if hp <= 0.0:
		if two_health_bars and not _bar1_down and _phase < 2:
			_first_bar_down()
			return
		_die()
		return
	# Crossing a threshold between blows turns him straight away; mid-blow he finishes the blow first (RECOVER -> _enter_pace).
	if state in [State.PACE, State.RECOVER, State.WINDUP]:
		if state == State.WINDUP and _locked:
			return # a blow already committed lands first
		_phase_change_due()

func _flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(func(v: float) -> void: _armor.set_shader_parameter("flash", v), 1.0, 0.0, 0.22)

func _die() -> void:
	alive = false
	state = State.DEAD
	cutscene_active = false
	remove_from_group("blade_target")
	if _mark != null:
		_mark.visible = false
	if _fx != null:
		_fx.stop_all()
	_set_charge(0.0)
	_clear_waves()
	defeated.emit(self)
	_play(&"death", 1.0, 0.2)
	_sfx("roar", 0.0)
	shake.emit(0.6)
	if _sword_gripped:
		_drop_sword()
	_wisps.amount = 90
	if _glint != null:
		_glint.light_energy = 0.0
		_glint_mat.albedo_color.a = 0.0
	# He falls, and the dark power holding the armour together burns away into shadow.
	var tw := create_tween()
	tw.tween_interval(1.5)
	tw.tween_method(func(v: float) -> void: _armor.set_shader_parameter("dissolve", v), 0.0, 1.0, 2.2)
	tw.parallel().tween_property(_eye_mat, "albedo_color", Color(0.05, 0.02, 0.08), 1.6)
	tw.parallel().tween_property(_eye_light, "light_energy", 0.0, 1.6)
	tw.parallel().tween_property(_glow, "light_energy", 0.0, 2.2)
	tw.tween_callback(_vanish)
	tw.tween_interval(2.6)
	tw.tween_callback(queue_free)

func _vanish() -> void:
	shake.emit(0.5)
	_sfx("hit", -2.0)
	var origin := global_position + Vector3(0.0, 0.6, 0.0)
	for i in 6:
		_burst(origin + Vector3(randf_range(-1.2, 1.2), randf_range(0.0, 1.2), randf_range(-1.2, 1.2)), true)
	_holder.visible = false
	_hair_mi.visible = false
	_wisps.emitting = false
	_embers.emitting = false

## The greatsword slips from his hand and clatters onto the flagstones, where it stays.
func _drop_sword() -> void:
	var par := get_parent() as Node3D
	if _sword == null or par == null:
		return
	var from := _sword.global_transform
	_sword.reparent(par, true)
	_sword.top_level = false
	_sword.global_transform = from
	var side := Vector3(cos(rotation.y), 0.0, -sin(rotation.y)) * -1.0
	var rest_pos := global_position + side * 1.6 + _facing() * 0.6
	rest_pos.y = _floor_y + 0.04 * _k
	var lying := Transform3D(Basis(Vector3.UP, rotation.y + 0.6) * Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.UP, PI * 0.5), rest_pos)
	var tw := _sword.create_tween()
	tw.tween_property(_sword, "global_transform", lying, 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

## Called by the car after a player respawn so nothing is mid-swing (a cutscene in progress plays on).
func reset_to_idle() -> void:
	if alive and not dormant and state != State.CUTSCENE:
		_enter_pace()

# ---------------------------------------------------------------- sound

func _tone(f0: float, f1: float, dur: float, noise: float, grit: float = 0.0) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var u := float(i) / float(n)
		phase += TAU * lerpf(f0, f1, u) / rate
		var env := minf(u * 10.0, 1.0) * pow(1.0 - u, 0.6)
		lp = lerpf(lp, randf() - 0.5, 0.15)
		var growl := 1.0 + grit * sin(phase * 0.13) * sin(TAU * 27.0 * i / rate)
		var v := (sin(phase) * 0.55 * growl + sin(phase * 1.5) * 0.22 + lp * noise) * env
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav

func _make_sounds() -> void:
	if not _snd.is_empty() or DisplayServer.get_name() == "headless":
		return
	_snd["charge"] = _tone(110.0, 300.0, 0.9, 0.5)
	_snd["hit"] = _tone(120.0, 34.0, 0.65, 2.4)
	_snd["roar"] = _tone(78.0, 50.0, 2.4, 1.5, 0.95)
	# Armoured knuckles on plate: a short, dull thud with a metallic ring.
	_snd["punch"] = _tone(180.0, 60.0, 0.32, 1.8, 0.3)
	# The rush of a charge or a thrown blade: filtered noise rising and falling.
	_snd["dash"] = _tone(60.0, 140.0, 0.55, 3.0)

func _sfx(key: String, db: float, pitch: float = 1.0) -> void:
	if _voice == null or DisplayServer.get_name() == "headless" or not _snd.has(key):
		return
	_voice.stream = _snd[key]
	_voice.volume_db = db - 6.0
	_voice.pitch_scale = pitch
	_voice.play()

## A second voice so an impact can layer on top of another sound.
func _sfx_alt(key: String, db: float, pitch: float = 1.0) -> void:
	if _voice2 == null or DisplayServer.get_name() == "headless" or not _snd.has(key):
		return
	_voice2.stream = _snd[key]
	_voice2.volume_db = db - 6.0
	_voice2.pitch_scale = pitch
	_voice2.play()
