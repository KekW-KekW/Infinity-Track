extends Node3D
## RED SPACEMAN / SURGE: Fire boss of reactor_car_1. Dec 15 overhaul: he tracks Space Nomad through every move and has
## answers to circle-strafing and kiting. Each move has a readable telegraph (0.5-2.0 s) and the AI never repeats the
## same move twice in a row (the 3x Bull-Rush and the 3x Rage Slam are single moves with built-in chains).
##   BULL-RUSH x3       hunches, then three sprints; before each one he re-acquires Space Nomad and steers mid-dash.
##   CLEAVER SLAM       walks in while the impact zone fills, slams: impact + a ground shockwave ring that runs out (roll it).
##   RAGE (<= rage_hp_threshold): crimson fire aura, faster wind-ups and recovery, and at once 3 leaping slams that each
##                      re-aim at Space Nomad in the air and fire a shockwave. In rage his slams stay 3-slam chains.
##   SNAP-TRACK LASER   0.5 s chest charge that tracks Space Nomad until the instant it fires a fast beam.
##   OVERCHARGED BEAM   2.0 s glowing chest channel (slow tracking), then a massive beam for 2x damage.
##   METEOR DROP        backpack-thruster jump, leads Space Nomad's movement, crashes down; leaves a burning floor patch.
##   SAW BOOMERANG      hurls his superheated scrap-saw through Space Nomad's lane; it comes back to where he stands now.
##   SLAG FAN           five molten globs land ahead of Space Nomad; each erupts as a fire geyser after a 0.8 s warning.
##   FEINT COUNTER      after rapid blade hits: steam burst, jet-dash back, quick chest pulse at Space Nomad's old spot.
##   VENT VACUUM        chest vents pull Space Nomad in for 1.5 s, then the hot ring round him bursts (roll through it).
##   CROSS-BEAM (rage)  two chest lasers in a V scissor inward onto Space Nomad: roll across one, or get up to his chest.
## Animations: Surge.glb's own Mixamo clips (idle, walk, jog, sprint enter/loop/exit, sword b/c, pistol aim/shoot, jump
## start/loop/land, death) are bound by role (auto_bind_best_available_animations); a missing clip falls back to the
## nearest name match and to procedural lean/hunch/lift motion.
## Joins "blade_target" (alive / get_hit_center() / take_hit()). The car pushes every tunable in before add_child and
## applies hit_player as boss_attack_damage_fraction x hit_damage_multiplier of the player's max health.

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D)
signal hp_changed(hp: float, max_hp: float)
signal attack_started(attack_name: String)
## Emitted once when he drops into Rage (the car plays its phase-2 hall change if rage_cinematic is on).
signal rage_started

enum State { INTRO, PACE, MOVE, RECOVER, DEAD }

const FALLBACK_MODEL := "res://assets/spaceman_3d/spaceman_combat.glb"
const MODEL_DIR := "res://assets/enemies/"
const RED := Color(2.6, 0.2, 0.2)
const CYAN := Color(0.3, 2.0, 2.4)
const HEAT := Color(2.8, 0.9, 0.2)
const CRIMSON := Color(2.4, 0.08, 0.1)
const BEAM_LEN := 40.0
## Role -> clip names to look for, best first (exact name, then "contains").
const CLIP_WANTS := {
	"idle": ["idle"],
	"walk": ["walk_loop", "walk"],
	"jog": ["jog_fwd_loop", "jog", "run"],
	"sprint": ["sprint_loop", "sprint"],
	"sprint_enter": ["sprint_enter"],
	"sprint_exit": ["sprint_exit"],
	"slash_a": ["sword_regular_b", "sword_regular_a", "sword_attack", "sword"],
	"slash_b": ["sword_regular_c", "sword_regular_a", "sword"],
	"aim": ["pistol_aim_neutral", "pistol_idle", "aim"],
	"shoot": ["pistol_shoot", "shoot"],
	"jump_start": ["jump_start", "jump"],
	"jump_air": ["jump_loop", "jump_idle", "jump"],
	"jump_land": ["jump_land", "land"],
	"death": ["death", "die"],
}
const MOVE_LABELS := {
	"RUSH": "BULL-RUSH x3", "SLAM": "CLEAVER SLAM", "RAGE_SLAMS": "RAGE // TRIPLE SLAM", "LASER_QUICK": "SNAP-TRACK LASER",
	"LASER_HEAVY": "OVERCHARGED CORE BEAM", "METEOR": "METEOR DROP", "SAW": "SAW BOOMERANG", "SLAG": "MOLTEN SLAG FAN",
	"FEINT": "THRUSTER FEINT", "VACUUM": "REACTOR VENT VACUUM", "CROSSBEAM": "TWIN CROSS-BEAM",
}

# ---------------------------------------------------------------- pushed in by reactor_car_1.gd before add_child
var player: Node3D
var max_hp: float = 40.0
var hp: float = 40.0
var alive: bool = true
var move_speed: float = 3.2
var charge_time: float = 1.3 ## base wind-up of the rush and the slam
var rush_speed: float = 17.0
var cleaver_aoe_radius: float = 5.5 ## kept for the car's export; the slam now uses slam_impact_radius + the shockwave
var laser_beam_duration: float = 1.2 ## seconds the overcharged beam burns
var model_scale: float = 2.7
var model_yaw_deg: float = 0.0
var recover_time: float = 1.3
var intro_time: float = 2.5
var bounds_x: float = 5.7
var bounds_z_min: float = -24.0
var bounds_z_max: float = 16.5
var auto_bind_best_available_animations: bool = true
var boss_tracking_turn_rate: float = 300.0 ## degrees per second he turns toward Space Nomad while tracking
var bull_rush_chain_count: int = 3
var bull_rush_retrack_delay: float = 0.35 ## pause between dashes while he re-acquires Space Nomad
var bull_rush_overshoot: float = 3.0 ## metres each dash runs past where Space Nomad stood
var bull_rush_steer: float = 40.0 ## degrees per second a dash bends toward Space Nomad
var slam_impact_radius: float = 2.6
var shockwave_max_radius: float = 12.0
var shockwave_speed: float = 11.0
var rage_hp_threshold: float = 0.5
var rage_slam_chain_count: int = 3
var rage_recovery_multiplier: float = 0.55
var rage_windup_multiplier: float = 0.8
var rage_slams_always_chain: bool = true
var leap_air_time: float = 0.7
var leap_max_distance: float = 12.0
var quick_laser_charge_time: float = 0.5
var quick_laser_beam_time: float = 0.3
var heavy_laser_charge_time: float = 2.0
var heavy_laser_damage_multiplier: float = 2.0
var heavy_laser_track_rate: float = 0.0 ## degrees per second it still turns in the last track_lock_lead before the overcharged beam fires
var torso_laser_offset: Vector3 = Vector3(0.0, 0.62, 0.2) ## emitter on his chest, as fractions of his height (side, up, forward)
var meteor_air_time: float = 1.1
var meteor_lead: float = 1.0 ## 0..1: how much of Space Nomad's velocity the meteor drop leads
var burn_patch_radius: float = 2.4
var burn_patch_time: float = 4.0
var burn_tick: float = 0.7
var burn_damage_multiplier: float = 0.35
var saw_speed: float = 16.0
var saw_max_distance: float = 18.0
var saw_return_speed: float = 13.0
var slag_glob_count: int = 5
var slag_warning_time: float = 0.8
var slag_spread: float = 2.2
var slag_geyser_radius: float = 1.2
var feint_hits: int = 3 ## blade hits ...
var feint_window: float = 1.4 ## ... inside this many seconds trigger the feint
var feint_cooldown: float = 6.0
var feint_dash_distance: float = 6.0
var pulse_speed: float = 32.0
var vacuum_time: float = 1.5
var vacuum_pull_speed: float = 5.0
var vacuum_range: float = 14.0
var vacuum_heat_radius: float = 3.2
var crossbeam_start_angle: float = 38.0
var crossbeam_sweep_time: float = 1.3
var crossbeam_safe_range: float = 2.2 ## standing this close to his chest is inside the V's point: safe
## Floor lines / landing circles that show where an attack will go. Off: read his pose, glow and sound instead.
var show_attack_indicators: bool = false
## Seconds before an attack starts when he stops turning to follow Space Nomad (0 = tracks right up to it).
var track_lock_lead: float = 0.1


# ---------------------------------------------------------------- boss_effect_telegraphs (Dec 16)
## Elden Ring-style diegetic telegraphs (scripts/boss_effect_telegraphs.gd): thruster heat/sparks, scorched air shimmer, molten ember build-up, weapon/torso charge glow.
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
@export var telegraph_timing_multipliers: Dictionary = {"RUSH": 0.85, "SLAM": 1.0, "RAGE_SLAMS": 1.06, "LASER_QUICK": 0.88, "LASER_HEAVY": 1.15, "METEOR": 1.12, "SAW": 0.94, "SLAG": 1.05, "VACUUM": 1.2, "CROSSBEAM": 1.15}
## The deliberately charged moves and how much longer their wind-up is than before (x windup_charge_duration_multiplier).
@export var charged_windup_moves: Dictionary = {"SLAM": 1.5, "LASER_HEAVY": 1.25}
## Keeps feet / knees / fists out of the floor during every clip (scripts/boss_ground_guard.gd).
@export var ground_guard_enabled: bool = true
## Most a cross-fade is stretched for a clip played faster than normal (1 = never stretched).
@export var fast_clip_blend_stretch_max: float = 2.5
## Holds his body on his own spot during clips that carry root motion (the sword swings), see _lock_root_drift.
@export var lock_clip_root_drift: bool = true
## How far (x his hip height) a clip's hips may sit or travel off-centre before they are pinned.
@export var clip_root_drift_tolerance: float = 0.6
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

func _chest_local() -> Vector3:
	return Vector3(0.0, 0.62 * model_scale, 0.2 * model_scale)

## Called when a move's wind-up starts: distinct pose, color, body/weapon cue and audio tell per move. Never a floor line or landing disc.
func _telegraph_move(m: String) -> void:
	if _fx == null:
		return
	var f := _forward()
	var to_p := _flat_to_player()
	var s := model_scale
	match m:
		"RUSH": # flame-orange thruster flare + sparks jetting backward, low sprinter crouch
			var w := _wind(charge_time)
			_set_tint(_fx.theme_light("fire"))
			_fx.limb_arc_sparks(self, Vector3(0.0, 0.55 * s, -0.22 * s), -f + Vector3(0.0, 0.25, 0.0), w, "fire", 1.15)
			_fx.lane_gust(global_position, f, clampf(to_p.length() + bull_rush_overshoot, 6.0, 30.0), 1.6, w, "fire")
			_fx.windup_sfx(global_position, "hydraulic_hiss", 0.92, -3.0)
		"SLAM": # CHARGED: solar-gold cleaver arm raised high with upward arc sparks, torso twisted back
			var w2 := _wind(charge_time)
			_set_tint(_fx.theme_light("solar_gold"))
			_fx.charge(self, Vector3(-0.35 * s, 0.95 * s, 0.1 * s), w2, "solar_gold", 1.15)
			_fx.limb_arc_sparks(self, Vector3(-0.35 * s, 0.95 * s, 0.1 * s), Vector3(-0.2, 1.0, -0.2), w2, "solar_gold", 1.25)
			_fx.windup_sfx(global_position, "metallic_scrape", 0.82, -3.0)
		"RAGE_SLAMS": # blood-crimson 3-beat pulsing body aura + feral snarl before each chained leap
			var wr := _wind(0.35)
			_set_tint(_fx.theme_light("crimson"))
			_fx.body_aura_pulse(self, 1.3 * s, wr, "crimson", 3)
			_fx.updraft(global_position, 1.2, wr, "crimson")
			_fx.windup_sfx(global_position, "feral_snarl", 1.08, -3.0)
		"LASER_QUICK": # electric plasma-cyan spinning star lock-on flare on chest + sharp whine
			var wq := quick_laser_charge_time * _tele_k(m)
			_set_tint(_fx.theme_light("plasma_cyan"))
			_fx.halo_flare(self, _chest_local(), wq, "plasma_cyan", 0.85, 11.0)
			_fx.windup_sfx(global_position, "whine_rise", 1.48, -3.5)
		"LASER_HEAVY": # CHARGED: blinding white-gold chest vortex + slow halo + deep bellow inhale
			var c := heavy_laser_charge_time * _tele_k(m)
			_set_tint(_fx.theme_light("solar_gold"))
			_fx.vortex_pull(self, _chest_local(), c, "solar_gold", 2.4)
			_fx.halo_flare(self, _chest_local(), c, "solar_gold", 1.35, 5.5)
			_fx.lane_gust(global_position + Vector3(0.0, 0.5, 0.0), f, 20.0, 1.8, c, "solar_gold")
			_fx.windup_sfx(global_position, "bellow_inhale", 0.78, -2.5)
		"METEOR": # molten amber thruster updraft + accelerating body pulse + sub-bass rumble
			var w3 := _wind(0.6)
			_set_tint(_fx.theme_light("amber"))
			_fx.updraft(global_position, 1.5, w3 + 0.35, "amber")
			_fx.body_aura_pulse(self, 1.4 * s, w3, "amber", 4)
			_fx.windup_sfx(global_position, "sub_rumble", 0.86, -2.5)
		"SAW": # hot neon-magenta spinning saw sparks off his right flank + high metallic shriek
			var ws := _wind(0.7)
			_set_tint(_fx.theme_light("magenta"))
			_fx.edge_glint(self, Vector3(0.35 * s, 0.62 * s, 0.0), ws, "magenta", 0.95)
			_fx.limb_arc_sparks(self, Vector3(0.35 * s, 0.62 * s, 0.0), Vector3(0.8, 0.35, -0.3), ws, "magenta", 1.1)
			_fx.windup_sfx(global_position, "metallic_scrape", 1.35, -3.0)
		"SLAG": # toxic venom-orange/lime bubbling chest flare + fuse sizzle before lobbing slag fan
			var wsl := _wind(0.6)
			_set_tint(_fx.theme_light("venom"))
			_fx.charge(self, _chest_local(), wsl, "venom", 0.95)
			_fx.halo_flare(self, _chest_local(), wsl, "venom", 0.9, 6.5)
			_fx.windup_sfx(global_position, "fuse_sizzle", 0.95, -3.0)
		"FEINT": # pressurized white-steam vent burst + sharp valve hiss
			_set_tint(_fx.theme_light("steam"))
			_fx.updraft(global_position, 1.0, 0.25, "steam")
			_fx.windup_sfx(global_position, "hydraulic_hiss", 1.45, -3.0)
		"VACUUM": # dark abyss-violet implosion vortex dragging air into his torso + cavernous inhale
			var w4 := _wind(0.5)
			_set_tint(_fx.theme_light("abyss"))
			_fx.vortex_pull(self, Vector3(0.0, 0.55 * s, 0.0), w4 + vacuum_time * 0.5, "abyss", 3.1)
			_fx.windup_sfx(global_position, "bellow_inhale", 0.62, -2.5)
		"CROSSBEAM": # twin ice-violet flank halos + twin inward sweep currents + dual-harmonic whine
			var w5 := _wind(0.8)
			_set_tint(_fx.theme_light("ice_violet"))
			_fx.halo_flare(self, _chest_local() + Vector3(-0.24 * s, 0.0, 0.0), w5, "ice_violet", 0.95, 9.5)
			_fx.halo_flare(self, _chest_local() + Vector3(0.24 * s, 0.0, 0.0), w5, "ice_violet", 0.95, -9.5)
			_fx.sweep_air(global_position, f, 1.0, 9.0, crossbeam_start_angle * 2.0, w5, "ice_violet", 1.2)
			_fx.sweep_air(global_position, f, -1.0, 9.0, crossbeam_start_angle * 2.0, w5, "ice_violet", 1.2)
			_fx.windup_sfx(global_position, "whine_rise", 0.92, -2.5)

## Read by the car when hit_player fires (2.0 for the overcharged beam, less for burning floor ticks).
var hit_damage_multiplier: float = 1.0

# ---------------------------------------------------------------- state
var state: int = State.INTRO
var _t: float = 0.0
var _pace_time: float = 1.2
var _recover: float = 1.0
var _move: String = ""
var _last_move: String = ""
var _phase: int = 0
var _chain_left: int = 0
var _hit_done: bool = false
var _lock_dir: Vector3 = Vector3.FORWARD
var _lock_target: Vector3 = Vector3.ZERO
var _from: Vector3 = Vector3.ZERO
var _len: float = 0.0
var _strafe: float = 1.0
var _raged: bool = false
## Pushed by reactor_car_1.gd. True = entering Rage pauses him (no instant slam chain) until the car calls cinematic_end().
var rage_cinematic: bool = false
## True while a car cutscene runs: he stands still (hazards keep updating) and starts no move.
var cinematic_hold: bool = false
var _rage_pending: bool = false
var _hit_times: Array[float] = []
var _feint_ready_at: float = 0.0
var _feint_pending: bool = false
var _cross_center: Vector3 = Vector3.FORWARD

var _model: Node3D
var _anim: AnimationPlayer
var _clips: Dictionary = {}
var _mats: Array = []
var _emis_floor: float = 0.0
var _hit_height: float = 2.0
var _lean: float = 0.0
var _hunch: float = 0.0
var _roll_pose: float = 0.0
var _yaw_pose: float = 0.0
var _base_model_yaw: float = 0.0
var _glow: OmniLight3D
var _core: OmniLight3D
var _flash_tween: Tween
var _tele: MeshInstance3D
var _tele2: MeshInstance3D
var _disc: MeshInstance3D
var _tele_mat: StandardMaterial3D
var _beam: MeshInstance3D
var _beam2: MeshInstance3D
var _sparks: CPUParticles3D
var _steam: CPUParticles3D
var _aura: CPUParticles3D
var _heat_fx: CPUParticles3D
var _hand_saw: Node3D
var _audio: AudioStreamPlayer3D
var _tones: Dictionary = {}
var _waves: Array = [] ## {node, at, r, hit}
var _projs: Array = [] ## {kind, node, pos, vel, ...}
var _patches: Array = [] ## {node, fx, at, t, tick}
var _geysers: Array = [] ## {mark, col, fx, at, t, hit}

func _find_model_path() -> String:
	var d := DirAccess.open(MODEL_DIR)
	if d != null:
		for f in d.get_files():
			var lower := f.to_lower()
			if (lower.begins_with("surge") or lower.begins_with("redspaceman")) and (lower.ends_with(".glb") or lower.ends_with(".gltf")):
				return MODEL_DIR + f
	return FALLBACK_MODEL

func _ready() -> void:
	add_to_group("blade_target")
	# Body collision (enemy_body.gd): a solid, unpushable body sized from the model; minions slide round it.
	preload("res://scripts/enemy_body.gd").register(self, {"pinned": true})
	hp = max_hp
	var path := _find_model_path()
	var ps := load(path) as PackedScene
	if ps != null:
		_model = ps.instantiate() as Node3D
	if _model == null:
		_model = Node3D.new()
	var holder := Node3D.new()
	add_child(holder)
	if path == FALLBACK_MODEL:
		_model.scale = Vector3.ONE * model_scale
		holder.add_child(_model)
	else:
		# Custom boss model (surge / redspaceman): normalize to model_scale metres tall, feet on the floor, centred.
		var acc: Array = []
		_collect_bounds(_model, Transform3D.IDENTITY, acc)
		holder.add_child(_model)
		if not acc.is_empty():
			var bb: AABB = acc[0]
			var k := model_scale / maxf(bb.size.y, 0.001)
			_model.scale = Vector3.ONE * k
			var c := bb.get_center()
			_model.position = -Vector3(c.x, bb.position.y, c.z) * k
		holder.rotation.y = deg_to_rad(model_yaw_deg)
	_model = holder
	_base_model_yaw = _model.rotation.y
	_prep(_model, path == FALLBACK_MODEL) # tint only the fallback; custom models keep their own colours
	_hit_height = 0.95 * model_scale
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_bind_clips()
	_build_props()
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.15, 0.15)
	_glow.light_energy = 0.0
	_glow.omni_range = 8.0
	_glow.position = Vector3(0.0, 1.6 * model_scale, 0.0)
	add_child(_glow)
	_core = OmniLight3D.new()
	_core.light_color = Color(1.0, 0.55, 0.2)
	_core.light_energy = 0.0
	_core.omni_range = 6.0
	add_child(_core)
	_audio = AudioStreamPlayer3D.new()
	_audio.unit_size = 14.0
	_audio.max_distance = 60.0
	add_child(_audio)
	_play("idle")
	if show_exact_target_markers:
		show_attack_indicators = true
	_make_fx("fire")
	hp_changed.emit(hp, max_hp)

## Binds Surge's clips to roles: exact names first, then the first clip whose name contains the wanted word.
func _bind_clips() -> void:
	_clips.clear()
	if _anim == null:
		return
	var names: Array[String] = []
	for n in _anim.get_animation_list():
		names.append(String(n))
	for role: String in CLIP_WANTS:
		var found := ""
		if auto_bind_best_available_animations:
			for want: String in CLIP_WANTS[role]:
				for n in names:
					if n.to_lower() == want:
						found = n
						break
				if found != "":
					break
		if found == "":
			var key: String = (CLIP_WANTS[role] as Array).back()
			for n in names:
				if key in n.to_lower():
					found = n
					break
		if found != "":
			_clips[role] = StringName(found)
	for role in ["idle", "walk", "jog", "sprint", "aim", "jump_air"]:
		if _clips.has(role):
			_anim.get_animation(_clips[role]).loop_mode = Animation.LOOP_LINEAR
	if lock_clip_root_drift:
		_lock_root_drift()

## Some of Surge's clips (the sword swings) carry root motion: the hips sit, or walk, metres away from where the boss
## really stands. That threw his body off its spot for the length of the swing and, with the lean, through the floor,
## then snapped it back. This pins the hips' sideways / forward travel to the idle stance; the up-and-down part of
## every clip is kept. A clip that only starts off-centre keeps its own sway; one that walks away is held on the spot.
func _lock_root_drift() -> void:
	var skel := _model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null or _anim == null:
		return
	var seen := {}
	for role: String in _clips:
		var clip: StringName = _clips[role]
		if seen.has(clip):
			continue
		seen[clip] = true
		var a := _anim.get_animation(clip)
		for t in a.get_track_count():
			if a.track_get_type(t) != Animation.TYPE_POSITION_3D or a.track_get_key_count(t) == 0:
				continue
			var bone := skel.find_bone(str(a.track_get_path(t)).get_slice(":", 1))
			if bone < 0 or skel.get_bone_parent(bone) >= 0:
				continue # only the root bone carries the body
			var rest := skel.get_bone_rest(bone).origin
			var tol := maxf(absf(rest.y), 0.05) * clip_root_drift_tolerance
			var first: Vector3 = a.track_get_key_value(t, 0)
			var off := Vector2(first.x - rest.x, first.z - rest.z)
			var travel := 0.0
			for k in a.track_get_key_count(t):
				var v: Vector3 = a.track_get_key_value(t, k)
				travel = maxf(travel, Vector2(v.x - first.x, v.z - first.z).length())
			if off.length() <= tol and travel <= tol:
				continue
			for k in a.track_get_key_count(t):
				var v: Vector3 = a.track_get_key_value(t, k)
				if travel > tol:
					v.x = rest.x
					v.z = rest.z
				else:
					v.x -= off.x
					v.z -= off.y
				a.track_set_key_value(t, k, v)

func _prep(node: Node, tint: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
				if src == null:
					continue
				var m := src.duplicate() as StandardMaterial3D
				if tint:
					m.albedo_color = Color(1.0, 0.18, 0.15)
				m.emission_enabled = true
				m.emission = Color(0.9, 0.05, 0.05)
				m.emission_energy_multiplier = 0.0
				_mats.append(m)
				mi.set_surface_override_material(i, m)
	for c in node.get_children():
		_prep(c, tint)

func _collect_bounds(node: Node, xf: Transform3D, acc: Array) -> void:
	var cur := xf
	if node is Node3D:
		cur = xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var bb: AABB = cur * (node as MeshInstance3D).get_aabb()
		if acc.is_empty():
			acc.append(bb)
		else:
			acc[0] = (acc[0] as AABB).merge(bb)
	for c in node.get_children():
		_collect_bounds(c, cur, acc)

func _emis_mat(col: Color, energy: float = 1.2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.08, 0.07, 0.07)
	m.metallic = 0.85
	m.roughness = 0.3
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m

func _unshaded(col: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	return m

func _top(mi: Node3D) -> Node3D:
	mi.top_level = true
	if mi is GeometryInstance3D:
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _particles(amount: int, life: float, col: Color, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.vertex_color_use_as_albedo = true
	qm.material = sm
	p.mesh = qm
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(col.r * 0.6, col.g * 0.2, col.b * 0.2, 0.0))
	p.color_ramp = g
	return p

## The superheated scrap-saw: a toothed steel disc with a glowing hub, used in his hand and as the thrown boomerang.
func _make_saw() -> Node3D:
	var s := model_scale / 2.7
	var root := Node3D.new()
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.62 * s
	cm.bottom_radius = 0.62 * s
	cm.height = 0.05 * s
	cm.radial_segments = 32
	disc.mesh = cm
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.32, 0.3, 0.3)
	steel.metallic = 0.95
	steel.roughness = 0.28
	steel.emission_enabled = true
	steel.emission = Color(1.0, 0.25, 0.05)
	steel.emission_energy_multiplier = 0.5
	disc.material_override = steel
	root.add_child(disc)
	var hot := _emis_mat(HEAT, 3.0)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42 * s
	tm.outer_radius = 0.5 * s
	ring.mesh = tm
	ring.material_override = hot
	root.add_child(ring)
	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.16 * s
	hm.bottom_radius = 0.16 * s
	hm.height = 0.14 * s
	hub.mesh = hm
	hub.material_override = _emis_mat(CRIMSON, 2.5)
	root.add_child(hub)
	var tooth_mesh := PrismMesh.new()
	tooth_mesh.size = Vector3(0.16, 0.2, 0.05) * s
	for k in 18:
		var a := TAU * k / 18.0
		var t := MeshInstance3D.new()
		t.mesh = tooth_mesh
		t.material_override = steel
		t.transform = Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.FORWARD, -0.35), Vector3(sin(a), 0.0, cos(a)) * 0.7 * s)
		root.add_child(t)
	return root

func _build_props() -> void:
	_tele_mat = _unshaded(RED, 0.4)
	_tele = _top(MeshInstance3D.new()) as MeshInstance3D
	_tele.visible = false
	_tele2 = _top(MeshInstance3D.new()) as MeshInstance3D
	_tele2.visible = false
	_tele2.material_override = _tele_mat
	_disc = _top(MeshInstance3D.new()) as MeshInstance3D
	_disc.visible = false
	var dm := CylinderMesh.new()
	dm.top_radius = 1.0
	dm.bottom_radius = 1.0
	dm.height = 0.03
	dm.radial_segments = 48
	_disc.mesh = dm
	_disc.material_override = _unshaded(RED, 0.35)
	_beam = _top(MeshInstance3D.new()) as MeshInstance3D
	_beam.visible = false
	_beam2 = _top(MeshInstance3D.new()) as MeshInstance3D
	_beam2.visible = false
	var s := model_scale
	_sparks = _particles(70, 0.5, Color(2.4, 0.7, 0.4), 0.1)
	_sparks.direction = Vector3(0.0, -0.4, -1.0)
	_sparks.spread = 40.0
	_sparks.initial_velocity_min = 3.0
	_sparks.initial_velocity_max = 8.0
	_sparks.gravity = Vector3(0.0, -4.0, 0.0)
	_sparks.position = Vector3(0.0, 0.62 * s, -0.18 * s) # backpack thrusters
	add_child(_sparks)
	_steam = _particles(90, 0.9, Color(1.6, 1.5, 1.45, 0.7), 0.5)
	_steam.one_shot = true
	_steam.explosiveness = 0.85
	_steam.direction = Vector3.UP
	_steam.spread = 70.0
	_steam.initial_velocity_min = 2.0
	_steam.initial_velocity_max = 6.0
	_steam.gravity = Vector3(0.0, 1.5, 0.0)
	_steam.position = Vector3(0.0, 0.6 * s, 0.0)
	add_child(_steam)
	_aura = _particles(110, 0.9, Color(2.6, 0.6, 0.1), 0.35)
	_aura.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_aura.emission_sphere_radius = 0.28 * s
	_aura.direction = Vector3.UP
	_aura.spread = 25.0
	_aura.initial_velocity_min = 1.0
	_aura.initial_velocity_max = 2.6
	_aura.gravity = Vector3(0.0, 2.0, 0.0)
	_aura.scale_amount_min = 0.6
	_aura.scale_amount_max = 1.4
	_aura.position = Vector3(0.0, 0.5 * s, 0.0)
	add_child(_aura)
	_heat_fx = _particles(80, 0.7, Color(2.8, 1.1, 0.3), 0.14)
	_heat_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_heat_fx.emission_sphere_radius = 0.12 * s
	_heat_fx.spread = 180.0
	_heat_fx.initial_velocity_min = 0.6
	_heat_fx.initial_velocity_max = 2.2
	_heat_fx.gravity = Vector3.ZERO
	add_child(_heat_fx)
	_hand_saw = _make_saw()
	_hand_saw.visible = false
	add_child(_hand_saw)

# ---------------------------------------------------------------- helpers

func _play(role: String, speed: float = 1.0, restart: bool = false) -> void:
	if _anim == null or not _clips.has(role):
		return
	var clip: StringName = _clips[role]
	if restart or _anim.current_animation != clip:
		var same := _anim.current_animation == clip
		# a cross-fade runs on the clip's clock: stretch it for a sped-up clip so it still lasts animation_blend_min on screen
		_anim.play(clip, maxf(0.15, animation_blend_min) * clampf(speed, 1.0, fast_clip_blend_stretch_max), speed)
		if restart and same: # a new clip already starts at 0 and cross-fades in; only a repeat of the same clip is rewound
			_anim.seek(0.0, true)
	_anim.speed_scale = 1.0

func _player_ok() -> bool:
	return player != null and is_instance_valid(player) and bool(player.get("controls_enabled"))

func _flat_to_player() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.ZERO
	var p := player.global_position - global_position
	p.y = 0.0
	return p

func _player_vel() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.ZERO
	var v = player.get("velocity")
	return Vector3(v.x, 0.0, v.z) if v is Vector3 else Vector3.ZERO

## Rolling or off the floor: dodges shockwave rings, the vent burst and the cross-beams.
func _dodging() -> bool:
	return bool(player.get("is_rolling")) or player.global_position.y > 0.7

func _turn_to(dir: Vector3, delta: float, deg_per_s: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var a := wrapf(atan2(dir.x, dir.z) - rotation.y, -PI, PI)
	var m := deg_to_rad(deg_per_s) * delta
	rotation.y += clampf(a, -m, m)

func _face_now(dir: Vector3) -> void:
	if dir.length_squared() > 0.0001:
		rotation.y = atan2(dir.x, dir.z)

func _forward() -> Vector3:
	return Vector3(sin(rotation.y), 0.0, cos(rotation.y))

func _rotate_flat(v: Vector3, toward: Vector3, max_rad: float) -> Vector3:
	var a := atan2(v.x, v.z)
	var d := clampf(wrapf(atan2(toward.x, toward.z) - a, -PI, PI), -max_rad, max_rad)
	return Vector3(sin(a + d), 0.0, cos(a + d))

func _set_tint(col: Color) -> void:
	for m in _mats:
		(m as StandardMaterial3D).emission = col
	if _glow != null:
		_glow.light_color = col

func _set_emission(e: float) -> void:
	var v := maxf(e, _emis_floor)
	for m in _mats:
		(m as StandardMaterial3D).emission_energy_multiplier = v
	if _glow != null:
		_glow.light_energy = v * 0.8

func _clamp_pos() -> void:
	position.x = clampf(position.x, -bounds_x, bounds_x)
	position.z = clampf(position.z, bounds_z_min, bounds_z_max)

func _clamp_point(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, -bounds_x, bounds_x), 0.0, clampf(p.z, bounds_z_min, bounds_z_max))

func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _muzzle(dir: Vector3) -> Vector3:
	var side := Vector3(dir.z, 0.0, -dir.x)
	return global_position + Vector3(0.0, torso_laser_offset.y * model_scale, 0.0) + dir * torso_laser_offset.z * model_scale + side * torso_laser_offset.x * model_scale

func _hurt(mult: float) -> void:
	if not _player_ok():
		return
	hit_damage_multiplier = mult
	hit_player.emit(self)

func _wind(base: float) -> float:
	return base * (rage_windup_multiplier if _raged else 1.0) * _tele_k(_move)

func _make_tone(f0: float, f1: float, dur: float, noise: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var u := float(i) / float(n)
		phase += TAU * lerpf(f0, f1, u * u) / rate
		var env := minf(u * 8.0, 1.0) * (1.0 - u * 0.3)
		var v := (sin(phase) * 0.6 + sin(phase * 2.0) * 0.2 + (randf() - 0.5) * noise) * env * 0.5
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

## kind: "charge", "fire", "heavy" (long rising channel), "boom" (impact), "hiss" (steam)
func _sfx(kind: String) -> void:
	if _audio == null or DisplayServer.get_name() == "headless":
		return
	if _tones.is_empty():
		_tones = {
			"charge": _make_tone(110.0, 760.0, 0.9, 0.25), "fire": _make_tone(420.0, 60.0, 0.5, 0.6),
			"heavy": _make_tone(60.0, 900.0, 2.0, 0.35), "boom": _make_tone(140.0, 30.0, 0.6, 0.9),
			"hiss": _make_tone(900.0, 500.0, 0.5, 1.6),
		}
	_audio.stream = _tones.get(kind, _tones["charge"])
	_audio.volume_db = 2.0
	_audio.play()

func _line_tele(mi: MeshInstance3D, from: Vector3, dir: Vector3, length: float, width: float, col: Color) -> void:
	var pm := mi.mesh as PlaneMesh
	if pm == null:
		pm = PlaneMesh.new()
		mi.mesh = pm
	pm.size = Vector2(width, length)
	if mi.material_override == null:
		mi.material_override = _unshaded(col, 0.35)
	(mi.material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, (mi.material_override as StandardMaterial3D).albedo_color.a)
	mi.global_transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), Vector3(from.x, 0.05, from.z) + dir * length * 0.5)
	mi.visible = false

func _disc_tele(at: Vector3, r: float, col: Color, alpha: float) -> void:
	_disc.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(r, 1.0, r)), Vector3(at.x, 0.04, at.z))
	(_disc.material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, alpha)
	_disc.visible = false

func _beam_mesh(mi: MeshInstance3D, from: Vector3, dir: Vector3, radius: float, col: Color, alpha: float) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = BEAM_LEN
	cm.radial_segments = 20
	mi.mesh = cm
	mi.material_override = _unshaded(col, alpha)
	_aim_beam(mi, from, dir)
	mi.visible = true

func _aim_beam(mi: MeshInstance3D, from: Vector3, dir: Vector3) -> void:
	var mid := from + dir * BEAM_LEN * 0.5
	mi.look_at_from_position(mid, mid + dir, Vector3.UP)
	mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)

## Flat beam test: Space Nomad within half_w of the line from `from` along dir, between min_along and BEAM_LEN.
func _in_beam(from: Vector3, dir: Vector3, half_w: float, min_along: float = 0.0) -> bool:
	var rel := player.global_position - from
	var along := rel.x * dir.x + rel.z * dir.z
	if along < min_along or along > BEAM_LEN:
		return false
	var perp := Vector2(rel.x - dir.x * along, rel.z - dir.z * along).length()
	return perp < half_w and player.global_position.y < from.y + 0.6

func _lean_update(delta: float) -> void:
	var k := clampf(delta * 10.0, 0.0, 1.0)
	_model.rotation.x = lerpf(_model.rotation.x, _lean, k)
	_model.rotation.y = lerpf(_model.rotation.y, _base_model_yaw + _yaw_pose, k)
	_model.rotation.z = lerpf(_model.rotation.z, _roll_pose, k)
	_model.position.y = lerpf(_model.position.y, -_hunch, k)

# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	_update_hazards(delta)
	if _raged:
		var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.009)
		_glow.light_energy = maxf(_glow.light_energy, 2.2 * pulse)
	if not alive:
		return
	if cinematic_hold:
		return
	_t += delta
	_lean_update(delta)
	var to_p := _flat_to_player()
	match state:
		State.INTRO:
			_turn_to(to_p, delta, boss_tracking_turn_rate)
			if _t >= intro_time:
				_enter_pace()
		State.PACE:
			_pace(delta, to_p)
		State.MOVE:
			_run_move(delta)
		State.RECOVER:
			_turn_to(to_p, delta, boss_tracking_turn_rate * 0.5)
			if _t >= _recover:
				_enter_pace()
	if state == State.PACE or state == State.RECOVER:
		if _rage_pending:
			_rage_pending = false
			_start_move("RAGE_SLAMS")
		elif _feint_pending:
			_feint_pending = false
			_start_move("FEINT")

func _pace(delta: float, to_p: Vector3) -> void:
	_turn_to(to_p, delta, boss_tracking_turn_rate)
	var dist := to_p.length()
	var dir := Vector3.ZERO
	if dist > 8.0:
		dir = to_p.normalized()
	elif dist < 4.0:
		dir = -to_p.normalized() * 0.5
	dir += to_p.normalized().cross(Vector3.UP) * _strafe * 0.6
	if dir.length_squared() > 0.001:
		position += dir.normalized() * move_speed * delta
		_clamp_pos()
		_play("jog" if dist > 8.0 else "walk")
	else:
		_play("idle")
	if _t >= _pace_time and _player_ok():
		_start_move(_pick_move(dist))

func _enter_pace() -> void:
	state = State.PACE
	_t = 0.0
	_pace_time = randf_range(0.5, 1.0) if _raged else randf_range(0.8, 1.5)
	_strafe = 1.0 if randf() < 0.5 else -1.0
	_clear_tele()
	_set_tint(Color(1.0, 0.15, 0.15))
	_set_emission(0.0)
	_lean = 0.0
	_hunch = 0.0
	_roll_pose = 0.0
	_yaw_pose = 0.0
	_play("idle")

func _enter_recover(scale_k: float = 1.0) -> void:
	state = State.RECOVER
	_t = 0.0
	_recover = recover_time * scale_k * (rage_recovery_multiplier if _raged else 1.0)
	_clear_tele()
	_set_tint(Color(1.0, 0.15, 0.15))
	_set_emission(0.0)
	_lean = 0.0
	_hunch = 0.0
	_roll_pose = 0.0
	_yaw_pose = 0.0
	_play("idle")

func _clear_tele() -> void:
	_tele.visible = false
	_tele2.visible = false
	_disc.visible = false
	_beam.visible = false
	_beam2.visible = false
	_sparks.emitting = false
	_heat_fx.emitting = false
	_hand_saw.visible = false
	_core.light_energy = 0.0

## Weighted pick by range; never the same move twice in a row.
func _pick_move(dist: float) -> String:
	var pool: Array = ["RUSH", "LASER_QUICK", "SAW", "SLAG", "METEOR"]
	if dist < 7.0:
		pool.append_array(["SLAM", "SLAM", "VACUUM"])
	else:
		pool.append_array(["RUSH", "LASER_HEAVY", "VACUUM", "METEOR"])
	if _raged:
		pool.append_array(["CROSSBEAM", "CROSSBEAM"])
	pool = pool.filter(func(m): return m != _last_move and not (m == "SLAM" and _last_move == "RAGE_SLAMS"))
	var pick: String = pool[randi() % pool.size()]
	if pick == "SLAM" and _raged and rage_slams_always_chain:
		pick = "RAGE_SLAMS"
	return pick

func _start_move(m: String) -> void:
	_clear_tele()
	if _fx != null:
		_fx.stop_all() # a feint can cut a wind-up short: drop its half-built cues
	state = State.MOVE
	_move = m
	_last_move = m
	_phase = 0
	_t = 0.0
	_hit_done = false
	_lean = 0.0
	_hunch = 0.0
	_roll_pose = 0.0
	_yaw_pose = 0.0
	attack_started.emit(MOVE_LABELS.get(m, m))
	if m == "LASER_HEAVY":
		_sfx("heavy")
	elif m == "FEINT":
		_sfx("hiss")
	match m:
		"RUSH":
			_chain_left = maxi(bull_rush_chain_count, 1)
			_sparks.emitting = true
		"RAGE_SLAMS":
			_chain_left = maxi(rage_slam_chain_count, 1)
		"CROSSBEAM":
			var tp := _flat_to_player()
			_cross_center = tp.normalized() if tp.length_squared() > 0.001 else _forward()
	_telegraph_move(m)

func _next_phase() -> void:
	_phase += 1
	_t = 0.0

func _run_move(delta: float) -> void:
	match _move:
		"RUSH": _move_rush(delta)
		"SLAM": _move_slam(delta)
		"RAGE_SLAMS": _move_rage_slams(delta)
		"LASER_QUICK": _move_laser(delta, false)
		"LASER_HEAVY": _move_laser(delta, true)
		"METEOR": _move_meteor(delta)
		"SAW": _move_saw(delta)
		"SLAG": _move_slag(delta)
		"FEINT": _move_feint(delta)
		"VACUUM": _move_vacuum(delta)
		"CROSSBEAM": _move_crossbeam(delta)
		_: _enter_recover()

# ---------------------------------------------------------------- BULL-RUSH x3

func _rush_aim(delta: float, rate: float) -> void:
	var to_p := _flat_to_player()
	if to_p.length_squared() > 0.001:
		_turn_to(to_p, delta, rate)
	_lock_dir = _forward()
	var len := clampf(to_p.length() + bull_rush_overshoot, 6.0, 40.0)
	_line_tele(_tele, global_position, _lock_dir, len, 2.2, RED)
	var fl := 0.6 + 0.4 * sin(_t * 30.0)
	(_tele.material_override as StandardMaterial3D).albedo_color.a = 0.2 + 0.3 * fl

func _rush_go() -> void:
	_tele.visible = false
	_hit_done = false
	var to_p := _flat_to_player()
	_lock_dir = _forward()
	_from = global_position
	_len = clampf(to_p.length() + bull_rush_overshoot, 6.0, 40.0)
	_sfx("fire")
	_play("sprint", 1.6)
	_lean = 0.35
	_hunch = 0.0
	_roll_pose = 0.0
	_yaw_pose = 0.0

func _move_rush(delta: float) -> void:
	match _phase:
		0: # wind-up: deep forward sprinter crouch, shoulder dipped, thrusters spark
			_hunch = 0.28
			_lean = 0.30
			_roll_pose = 0.12
			_yaw_pose = -0.18
			_set_emission(1.2 * clampf(_t / _wind(charge_time), 0.0, 1.0))
			_play("sprint_enter" if _clips.has("sprint_enter") else "idle")
			_rush_aim(delta, boss_tracking_turn_rate if _t < _wind(charge_time) - track_lock_lead else 0.0)
			if _t >= _wind(charge_time):
				_rush_go()
				_next_phase()
		1: # dash, bending toward Space Nomad while he is still ahead
			var to_p := _flat_to_player()
			if to_p.length() > 1.0 and to_p.normalized().dot(_lock_dir) > 0.2:
				_lock_dir = _rotate_flat(_lock_dir, to_p, deg_to_rad(bull_rush_steer) * delta)
				_face_now(_lock_dir)
			var before := position + _lock_dir * rush_speed * delta
			position = before
			_clamp_pos()
			var hit_wall := before.distance_squared_to(position) > 0.0001
			if not _hit_done and _player_ok() and to_p.length() < 1.6 and player.global_position.y < 2.2:
				_hit_done = true
				_hurt(1.0)
			if hit_wall or _flat_dist(global_position, _from) >= _len or _t > 2.5:
				_chain_left -= 1
				_lean = 0.0
				if _chain_left > 0:
					_play("sprint_exit" if _clips.has("sprint_exit") else "idle", 1.4, true)
					_next_phase()
				else:
					_enter_recover()
		2: # skid, re-acquire Space Nomad, go again
			_hunch = 0.2
			_rush_aim(delta, boss_tracking_turn_rate * 2.0 if _t < bull_rush_retrack_delay - track_lock_lead * 0.5 else 0.0)
			if _t >= bull_rush_retrack_delay:
				_rush_go()
				_phase = 1

# ---------------------------------------------------------------- CLEAVER SLAM + shockwave

func _impact(at: Vector3) -> void:
	_sfx("boom")
	var direct := _player_ok() and _flat_dist(player.global_position, at) < slam_impact_radius and player.global_position.y < 1.6
	if direct:
		_hurt(1.0)
	_spawn_wave(at)
	if direct:
		_waves.back().hit = true # one hit per slam: the ring doesn't hit again whoever the impact caught
	_burst(at, 40, HEAT, 0.18, 7.0)

func _spawn_wave(at: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.86
	tm.outer_radius = 1.0
	tm.rings = 48
	ring.mesh = tm
	ring.material_override = _unshaded(Color(2.8, 0.7, 0.15), 0.9)
	_top(ring)
	ring.global_position = Vector3(at.x, 0.12, at.z)
	_waves.append({"node": ring, "at": Vector3(at.x, 0.0, at.z), "r": 0.5, "hit": false})

func _move_slam(delta: float) -> void:
	match _phase:
		0: # walk in on Space Nomad while the impact zone fills, cleaver arm up
			var w := _wind(charge_time)
			var u := clampf(_t / w, 0.0, 1.0)
			var to_p := _flat_to_player()
			if _t < w - track_lock_lead:
				_turn_to(to_p, delta, boss_tracking_turn_rate)
			if to_p.length() > slam_impact_radius * 0.7:
				position += _forward() * move_speed * 1.5 * delta
				_clamp_pos()
				_play("jog")
			else:
				_play("idle")
			_lean = -0.22 * u
			_yaw_pose = 0.34 * u
			_roll_pose = -0.14 * u
			_set_emission(1.3 * u)
			_disc_tele(global_position + _forward() * 0.6, slam_impact_radius * maxf(u, 0.15), RED, 0.15 + 0.3 * u)
			if _t >= w:
				_play("slash_a", 1.4, true)
				_lean = 0.3
				_yaw_pose = 0.0
				_roll_pose = 0.0
				_next_phase()
		1: # the swing lands
			if _t >= 0.18 and not _hit_done:
				_hit_done = true
				_disc.visible = false
				_impact(global_position + _forward() * 0.6)
			if _t >= 0.55:
				_enter_recover()

# ---------------------------------------------------------------- RAGE: 3 leaping tracking slams

func _leap_target() -> Vector3:
	var p := player.global_position if _player_ok() else global_position + _forward() * 4.0
	var d := Vector3(p.x - _from.x, 0.0, p.z - _from.z)
	return _clamp_point(_from + d.limit_length(leap_max_distance))

func _move_rage_slams(delta: float) -> void:
	match _phase:
		0: # crouch, face, mark the landing
			_play("jump_start", 1.3, _t <= delta)
			_turn_to(_flat_to_player(), delta, boss_tracking_turn_rate * 1.5)
			_hunch = 0.34
			_lean = 0.18
			_roll_pose = 0.10 * sin(_t * 26.0)
			_from = global_position
			_lock_target = _leap_target()
			_disc_tele(_lock_target, slam_impact_radius, CRIMSON, 0.35)
			_set_emission(1.5)
			if _t >= _wind(0.35):
				_hunch = 0.0
				_roll_pose = 0.0
				_sfx("fire")
				_next_phase()
		1: # airborne: the landing spot keeps following Space Nomad until just before touchdown
			_play("jump_air")
			if _t < leap_air_time - 0.15:
				_lock_target = _leap_target()
			_disc_tele(_lock_target, slam_impact_radius, CRIMSON, 0.3 + 0.3 * sin(_t * 25.0))
			var u := clampf(_t / leap_air_time, 0.0, 1.0)
			var p := _from.lerp(_lock_target, smoothstep(0.0, 1.0, u))
			position = Vector3(p.x, sin(u * PI) * 2.6, p.z)
			_face_now(_lock_target - _from)
			_lean = 0.3
			if u >= 1.0:
				position = Vector3(_lock_target.x, 0.0, _lock_target.z)
				_disc.visible = false
				_play("slash_a", 1.6, true)
				_impact(global_position + _forward() * 0.5)
				_chain_left -= 1
				_next_phase()
		2: # brief recovery between slams
			_lean = 0.15
			if _t >= 0.32:
				_lean = 0.0
				if _chain_left > 0:
					_phase = 0
					_t = 0.0
					_telegraph_move("RAGE_SLAMS")
				else:
					_enter_recover()

# ---------------------------------------------------------------- MEGA-LASER (snap-track / overcharged)

func _move_laser(delta: float, heavy: bool) -> void:
	var charge := (heavy_laser_charge_time if heavy else quick_laser_charge_time) * _tele_k(_move)
	match _phase:
		0:
			_play("aim")
			var to_p := _flat_to_player()
			if heavy:
				_turn_to(to_p, delta, heavy_laser_track_rate if _t >= charge - track_lock_lead else boss_tracking_turn_rate)
			else:
				_face_now(to_p) # snap-track until the instant it fires
			_lock_dir = _forward()
			var u := clampf(_t / charge, 0.0, 1.0)
			var from := _muzzle(_lock_dir)
			_core.global_position = from
			_core.light_energy = (1.5 + 5.0 * u) if heavy else (1.0 + 2.0 * u)
			_core.light_color = Color(1.0, 0.72 + 0.22 * u, 0.25 + 0.35 * u) if heavy else Color(0.2, 0.95, 1.0)
			_heat_fx.position = to_local(from)
			_heat_fx.emitting = true
			_set_emission((0.6 + 2.0 * u) if heavy else 1.2 * u)
			_line_tele(_tele, global_position, _lock_dir, BEAM_LEN, (0.4 + 2.4 * u) if heavy else (0.25 + 0.5 * u), CYAN if not heavy else HEAT)
			if heavy:
				_hunch = 0.18 * u
				_lean = -0.24 * u
				_yaw_pose = 0.0
			else:
				_hunch = 0.05 * u
				_lean = 0.14 * u
				_yaw_pose = -0.14 * u
			if _t >= charge:
				_tele.visible = false
				_heat_fx.emitting = false
				_hit_done = false
				_sfx("fire")
				_play("shoot", 1.0, true)
				_beam_mesh(_beam, _muzzle(_lock_dir), _lock_dir, 1.15 if heavy else 0.4, Color(2.6, 1.2, 0.5) if heavy else Color(0.8, 1.6, 2.4), 0.9)
				_lean = 0.0
				_hunch = 0.0
				_yaw_pose = 0.0
				_next_phase()
		1:
			var dur := laser_beam_duration if heavy else quick_laser_beam_time
			var from := _muzzle(_lock_dir)
			if not _hit_done and _player_ok() and _in_beam(from, _lock_dir, 1.6 if heavy else 0.85):
				_hit_done = true
				_hurt(heavy_laser_damage_multiplier if heavy else 1.0)
			var fade := 1.0 - clampf((_t - dur * 0.7) / maxf(dur * 0.3, 0.01), 0.0, 1.0)
			(_beam.material_override as StandardMaterial3D).albedo_color.a = 0.9 * fade
			_core.light_energy = 4.0 * fade
			if _t >= dur:
				_enter_recover(1.2 if heavy else 0.8)

# ---------------------------------------------------------------- METEOR DROP

func _move_meteor(delta: float) -> void:
	match _phase:
		0: # crouch, thrusters roar downward
			_play("jump_start", 1.0, _t <= delta)
			_turn_to(_flat_to_player(), delta, boss_tracking_turn_rate if _t < _wind(0.6) - track_lock_lead else 0.0)
			_hunch = 0.36
			_lean = 0.22
			_sparks.direction = Vector3(0.0, -1.0, -0.2)
			_sparks.emitting = true
			_set_emission(1.4 * clampf(_t / _wind(0.6), 0.0, 1.0))
			if _t >= _wind(0.6):
				_hunch = 0.0
				_lean = -0.18
				_from = global_position
				_sfx("fire")
				_next_phase()
		1: # blast off
			_play("jump_air")
			var u := clampf(_t / 0.35, 0.0, 1.0)
			position.y = lerpf(0.0, 7.0, smoothstep(0.0, 1.0, u))
			if u >= 1.0:
				_from = Vector3(global_position.x, 0.0, global_position.z)
				_next_phase()
		2: # hang, lead Space Nomad's movement, fall on the marked spot
			var left := maxf(meteor_air_time - _t, 0.0)
			if left > 0.3 and _player_ok():
				var lead := player.global_position + _player_vel() * left * clampf(meteor_lead, 0.0, 1.0)
				_lock_target = _clamp_point(lead)
			_disc_tele(_lock_target, slam_impact_radius * 1.1, HEAT, 0.3 + 0.25 * sin(_t * 22.0))
			var u := clampf(_t / meteor_air_time, 0.0, 1.0)
			var p := _from.lerp(_lock_target, smoothstep(0.0, 1.0, u))
			position = Vector3(p.x, 7.0 * (1.0 - u * u), p.z)
			_face_now(_lock_target - _from)
			_lean = 0.4 * u
			if u >= 1.0:
				position = Vector3(_lock_target.x, 0.0, _lock_target.z)
				_sparks.emitting = false
				_sparks.direction = Vector3(0.0, -0.4, -1.0)
				_disc.visible = false
				_play("jump_land", 1.0, true)
				_impact(global_position)
				_spawn_patch(global_position)
				_next_phase()
		3:
			_lean = 0.0
			if _t >= 0.5:
				_enter_recover()

func _spawn_patch(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = burn_patch_radius
	cm.bottom_radius = burn_patch_radius * 1.05
	cm.height = 0.04
	cm.radial_segments = 40
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.08, 0.03, 0.02)
	m.roughness = 0.9
	m.emission_enabled = true
	m.emission = Color(1.0, 0.35, 0.05)
	m.emission_energy_multiplier = 2.5
	mi.material_override = m
	_top(mi)
	mi.global_position = Vector3(at.x, 0.03, at.z)
	var fx := _particles(70, 1.0, Color(2.8, 0.9, 0.15), 0.22)
	fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	fx.emission_ring_axis = Vector3.UP
	fx.emission_ring_radius = burn_patch_radius * 0.9
	fx.emission_ring_inner_radius = 0.0
	fx.emission_ring_height = 0.05
	fx.direction = Vector3.UP
	fx.spread = 15.0
	fx.initial_velocity_min = 1.0
	fx.initial_velocity_max = 2.5
	fx.gravity = Vector3(0.0, 1.0, 0.0)
	_top(fx)
	fx.global_position = Vector3(at.x, 0.05, at.z)
	fx.emitting = true
	_patches.append({"node": mi, "fx": fx, "mat": m, "at": Vector3(at.x, 0.0, at.z), "t": 0.0, "tick": 0.0})

# ---------------------------------------------------------------- SAW BOOMERANG

func _move_saw(delta: float) -> void:
	match _phase:
		0: # draw the saw, it spins up and glows
			var w := _wind(0.7)
			var u := clampf(_t / w, 0.0, 1.0)
			_play("idle")
			_turn_to(_flat_to_player(), delta, boss_tracking_turn_rate if _t < w - track_lock_lead else 0.0)
			_hand_saw.visible = true
			_hand_saw.position = Vector3(0.35 * model_scale, 0.62 * model_scale, -0.1 * model_scale)
			_hand_saw.rotation = Vector3(PI * 0.5, 0.0, _t * 30.0 * u)
			_lean = -0.16 * u
			_yaw_pose = -0.38 * u
			_roll_pose = 0.16 * u
			_set_emission(1.2 * u)
			if _t >= w:
				_play("slash_b", 1.5, true)
				_lean = 0.25
				_yaw_pose = 0.2
				_roll_pose = 0.0
				_next_phase()
		1: # release toward where Space Nomad is heading
			if _t >= 0.12 and not _hit_done:
				_hit_done = true
				_hand_saw.visible = false
				var aim := player.global_position + _player_vel() * 0.45 if _player_ok() else global_position + _forward() * 8.0
				var d := Vector3(aim.x - global_position.x, 0.0, aim.z - global_position.z)
				var dir := d.normalized() if d.length_squared() > 0.01 else _forward()
				var saw := _make_saw()
				_top(saw)
				var start := global_position + Vector3(0.0, 1.1, 0.0) + dir * 1.2
				saw.global_position = start
				_projs.append({"kind": "saw", "node": saw, "pos": start, "dir": dir, "dist": 0.0, "back": false, "hit": false})
				_sfx("fire")
			if _t >= 0.45:
				_enter_recover(0.7)

# ---------------------------------------------------------------- MOLTEN SLAG FAN

func _move_slag(delta: float) -> void:
	match _phase:
		0:
			var w := _wind(0.6)
			var u := clampf(_t / w, 0.0, 1.0)
			_play("aim")
			_turn_to(_flat_to_player(), delta, boss_tracking_turn_rate if _t < w - track_lock_lead else 0.0)
			var from := _muzzle(_forward())
			_core.global_position = from
			_core.light_color = Color(0.62, 1.0, 0.22)
			_core.light_energy = 1.0 + 3.0 * u
			_lean = 0.22 * u
			_hunch = 0.14 * u
			_roll_pose = 0.08 * sin(_t * 22.0) * u
			_heat_fx.position = to_local(from)
			_heat_fx.emitting = true
			_set_emission(1.2 * u)
			if _t >= w:
				_heat_fx.emitting = false
				_lean = -0.1
				_hunch = 0.0
				_roll_pose = 0.0
				_play("shoot", 1.0, true)
				_sfx("fire")
				_fire_slag()
				_next_phase()
		1:
			if _t >= 0.5:
				_enter_recover(0.8)

func _fire_slag() -> void:
	var p := player.global_position if _player_ok() else global_position + _forward() * 8.0
	var ahead := p + _player_vel() * 0.7
	var to := Vector3(ahead.x - global_position.x, 0.0, ahead.z - global_position.z)
	var fwd := to.normalized() if to.length_squared() > 0.01 else _forward()
	var side := Vector3(fwd.z, 0.0, -fwd.x)
	var n := maxi(slag_glob_count, 1)
	var from := _muzzle(fwd)
	for i in n:
		var k := float(i) - float(n - 1) * 0.5
		var spot := _clamp_point(ahead + side * k * slag_spread + fwd * (1.2 - absf(k) * 0.6))
		var glob := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.22
		sm.height = 0.4
		glob.mesh = sm
		glob.material_override = _emis_mat(HEAT, 3.5)
		_top(glob)
		glob.global_position = from
		_projs.append({"kind": "glob", "node": glob, "from": from, "to": spot, "t": 0.0, "dur": 0.45 + 0.05 * absf(k)})

func _spawn_geyser(at: Vector3) -> void:
	var mark := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = slag_geyser_radius
	cm.bottom_radius = slag_geyser_radius
	cm.height = 0.03
	cm.radial_segments = 32
	mark.mesh = cm
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.1, 0.04, 0.02)
	mm.emission_enabled = true
	mm.emission = Color(1.0, 0.3, 0.05)
	mm.emission_energy_multiplier = 1.0
	mark.material_override = mm
	_top(mark)
	mark.global_position = Vector3(at.x, 0.035, at.z)
	_geysers.append({"mark": mark, "mat": mm, "col": null, "fx": null, "at": at, "t": 0.0, "hit": false})

# ---------------------------------------------------------------- FEINT COUNTER

func _move_feint(delta: float) -> void:
	match _phase:
		0: # steam vent burst, remember where Space Nomad stands
			if _t <= delta:
				_steam.restart()
				_steam.emitting = true
				_sfx("hiss")
				_lock_target = player.global_position if _player_ok() else global_position + _forward() * 4.0
				_play("jump_start", 1.4, true)
			if _t >= 0.18:
				var away := global_position - _lock_target
				away.y = 0.0
				_lock_dir = away.normalized() if away.length_squared() > 0.01 else -_forward()
				_from = global_position
				_sparks.direction = Vector3(0.0, -0.2, 1.0)
				_sparks.emitting = true
				_next_phase()
		1: # jet-dash backward
			var u := clampf(_t / 0.3, 0.0, 1.0)
			var p := _from + _lock_dir * feint_dash_distance * smoothstep(0.0, 1.0, u)
			position = Vector3(p.x, sin(u * PI) * 0.6, p.z)
			_clamp_pos()
			_face_now(-_lock_dir)
			_lean = -0.3
			if u >= 1.0:
				position.y = 0.0
				_sparks.emitting = false
				_sparks.direction = Vector3(0.0, -0.4, -1.0)
				_lean = 0.0
				_play("aim")
				_next_phase()
		2: # quick chest pulse at the old spot
			var d := Vector3(_lock_target.x - global_position.x, 0.0, _lock_target.z - global_position.z)
			if d.length_squared() > 0.01:
				_face_now(d)
			var from := _muzzle(_forward())
			_core.global_position = from
			_core.light_energy = 3.0
			if _t >= 0.2:
				_play("shoot", 1.0, true)
				_sfx("fire")
				var orb := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = 0.32
				sm.height = 0.64
				orb.mesh = sm
				orb.material_override = _unshaded(Color(2.6, 1.4, 0.6), 0.95)
				_top(orb)
				orb.global_position = from
				var aim := Vector3(_lock_target.x, from.y - 0.4, _lock_target.z) - from
				_projs.append({"kind": "pulse", "node": orb, "pos": from, "vel": aim.normalized() * pulse_speed, "life": 1.5})
				_enter_recover(0.6)

# ---------------------------------------------------------------- VENT VACUUM

func _move_vacuum(delta: float) -> void:
	match _phase:
		0: # vents open, heat ring glows
			var w := _wind(0.5)
			var u := clampf(_t / w, 0.0, 1.0)
			_play("aim")
			_turn_to(_flat_to_player(), delta, boss_tracking_turn_rate if _t < w - track_lock_lead else 0.0)
			_lean = -0.28 * u
			_hunch = -0.06 * u
			_disc_tele(global_position, vacuum_heat_radius, HEAT, 0.15 + 0.25 * u)
			_core.global_position = _muzzle(_forward())
			_core.light_color = Color(0.58, 0.28, 1.0)
			_core.light_energy = 2.2 * u
			_set_emission(1.1 * u)
			if _t >= w:
				_heat_fx.position = to_local(_muzzle(_forward()))
				_heat_fx.emitting = true
				_next_phase()
		1: # pull Space Nomad in; sprinting (Over Charge) out-runs it
			_turn_to(_flat_to_player(), delta, boss_tracking_turn_rate)
			var u := clampf(_t / vacuum_time, 0.0, 1.0)
			_disc_tele(global_position, vacuum_heat_radius, HEAT, 0.3 + 0.35 * u + 0.1 * sin(_t * 30.0))
			_core.light_energy = 2.0 + 4.0 * u
			_set_emission(0.8 + 1.5 * u)
			if _player_ok() and player is CharacterBody3D:
				var to := global_position - player.global_position
				to.y = 0.0
				var dist := to.length()
				if dist < vacuum_range and dist > 1.4:
					(player as CharacterBody3D).move_and_collide(to.normalized() * vacuum_pull_speed * (1.0 - 0.4 * dist / vacuum_range) * delta)
			if _t >= vacuum_time:
				_heat_fx.emitting = false
				_sfx("boom")
				_burst(global_position, 60, HEAT, 0.2, 9.0)
				if _player_ok() and _flat_to_player().length() < vacuum_heat_radius and not _dodging():
					_hurt(1.0)
				_disc.visible = false
				_enter_recover(1.4) # long recovery: the punish window for a timed roll inward

# ---------------------------------------------------------------- TWIN CROSS-BEAM (rage)

func _cross_dirs(spread_deg: float) -> Array:
	var a := atan2(_cross_center.x, _cross_center.z)
	var s := deg_to_rad(spread_deg)
	return [Vector3(sin(a - s), 0.0, cos(a - s)), Vector3(sin(a + s), 0.0, cos(a + s))]

func _move_crossbeam(delta: float) -> void:
	var tp := _flat_to_player()
	if tp.length_squared() > 0.001:
		var rate := (boss_tracking_turn_rate if _t < _wind(0.8) - track_lock_lead else 0.0) if _phase == 0 else 30.0
		_cross_center = _rotate_flat(_cross_center, tp, deg_to_rad(rate) * delta)
	_face_now(_cross_center)
	match _phase:
		0:
			_play("aim")
			var w := _wind(0.8)
			var u_cb := clampf(_t / w, 0.0, 1.0)
			var dirs := _cross_dirs(crossbeam_start_angle)
			var org := _muzzle(_cross_center)
			_line_tele(_tele, org, dirs[0], BEAM_LEN, 0.5, CRIMSON)
			_line_tele(_tele2, org, dirs[1], BEAM_LEN, 0.5, CRIMSON)
			_core.global_position = org
			_core.light_color = Color(0.75, 0.45, 1.0)
			_core.light_energy = 2.0 + 3.0 * u_cb
			_hunch = 0.16 * u_cb
			_lean = -0.14 * u_cb
			_roll_pose = 0.07 * sin(_t * 18.0) * u_cb
			_set_emission(1.4 * u_cb)
			if _t >= w:
				_tele.visible = false
				_tele2.visible = false
				_hunch = 0.0
				_lean = 0.08
				_roll_pose = 0.0
				_sfx("fire")
				_play("shoot", 0.6, true)
				_beam_mesh(_beam, org, dirs[0], 0.35, Color(2.6, 0.25, 0.2), 0.9)
				_beam_mesh(_beam2, org, dirs[1], 0.35, Color(2.6, 0.25, 0.2), 0.9)
				_next_phase()
		1: # the V scissors shut on Space Nomad
			var u := clampf(_t / crossbeam_sweep_time, 0.0, 1.0)
			var dirs := _cross_dirs(lerpf(crossbeam_start_angle, 2.0, smoothstep(0.0, 1.0, u)))
			var org := _muzzle(_cross_center)
			_aim_beam(_beam, org, dirs[0])
			_aim_beam(_beam2, org, dirs[1])
			if not _hit_done and _player_ok() and not _dodging():
				for d: Vector3 in dirs:
					if _in_beam(org, d, 0.75, crossbeam_safe_range):
						_hit_done = true
						_hurt(1.0)
						break
			if u >= 1.0:
				_enter_recover()

# ---------------------------------------------------------------- hazards (keep running while he paces)

func _burst(at: Vector3, n: int, col: Color, size: float, speed: float) -> void:
	if not is_inside_tree():
		return
	var p := _particles(n, 0.8, col, size)
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, -9.0, 0.0)
	get_parent().add_child(p)
	p.global_position = at + Vector3(0.0, 0.2, 0.0)
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)

func _update_hazards(delta: float) -> void:
	var live := alive and _player_ok()
	# shockwave rings
	for w: Dictionary in _waves.duplicate():
		var r: float = float(w.r) + shockwave_speed * delta
		w.r = r
		var ring: MeshInstance3D = w.node
		if is_instance_valid(ring):
			ring.scale = Vector3(r, 0.5, r)
			(ring.material_override as StandardMaterial3D).albedo_color.a = 0.9 * (1.0 - r / shockwave_max_radius)
		if live and not bool(w.hit):
			var pd := _flat_dist(player.global_position, w.at)
			if absf(pd - r) < 0.6 and pd > slam_impact_radius * 0.6 and not _dodging():
				w.hit = true
				_hurt(1.0)
		if r >= shockwave_max_radius:
			if is_instance_valid(ring):
				ring.queue_free()
			_waves.erase(w)
	# projectiles
	for p: Dictionary in _projs.duplicate():
		var node: Node3D = p.node
		var done := false
		match String(p.kind):
			"saw":
				var dir: Vector3 = p.dir
				var pos: Vector3 = p.pos
				if not bool(p.back):
					pos += dir * saw_speed * delta
					p.dist = float(p.dist) + saw_speed * delta
					var cl := _clamp_point(pos)
					if float(p.dist) >= saw_max_distance or absf(cl.x - pos.x) > 0.6 or absf(cl.z - pos.z) > 0.6:
						p.back = true
						p.hit = false
				else:
					var home := global_position + Vector3(0.0, 1.1, 0.0)
					var to := Vector3(home.x - pos.x, 0.0, home.z - pos.z)
					dir = _rotate_flat(dir, to, deg_to_rad(240.0) * delta)
					pos += dir * saw_return_speed * delta
					if to.length() < 1.2 or not alive:
						done = true
				pos.y = 1.1
				p.pos = pos
				p.dir = dir
				if is_instance_valid(node):
					node.global_position = pos
					node.rotation = Vector3(0.12, node.rotation.y + 22.0 * delta, 0.0)
				if live and not bool(p.hit) and _flat_dist(player.global_position, pos) < 1.15 and player.global_position.y < 1.9:
					p.hit = true
					_hurt(1.0)
			"pulse":
				var pos: Vector3 = p.pos
				pos += (p.vel as Vector3) * delta
				p.pos = pos
				p.life = float(p.life) - delta
				if is_instance_valid(node):
					node.global_position = pos
				if live and player.global_position.distance_to(pos + Vector3(0.0, -0.6, 0.0)) < 1.1:
					_hurt(1.0)
					done = true
				if float(p.life) <= 0.0 or pos.y < 0.0:
					done = true
			"glob":
				p.t = float(p.t) + delta
				var u := clampf(float(p.t) / float(p.dur), 0.0, 1.0)
				var a: Vector3 = p.from
				var b: Vector3 = p.to
				if is_instance_valid(node):
					node.global_position = a.lerp(b, u) + Vector3(0.0, sin(u * PI) * 3.0, 0.0)
				if u >= 1.0:
					_spawn_geyser(b)
					done = true
		if done:
			if is_instance_valid(node):
				node.queue_free()
			_projs.erase(p)
	# slag geysers: 0.8 s warning, then the eruption
	for g: Dictionary in _geysers.duplicate():
		g.t = float(g.t) + delta
		var t: float = g.t
		var at: Vector3 = g.at
		if t < slag_warning_time:
			(g.mat as StandardMaterial3D).emission_energy_multiplier = 1.0 + 4.0 * (t / slag_warning_time) * (0.6 + 0.4 * sin(t * 40.0))
		elif g.col == null:
			var col := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = slag_geyser_radius * 0.55
			cm.bottom_radius = slag_geyser_radius * 0.9
			cm.height = 4.5
			col.mesh = cm
			col.material_override = _unshaded(Color(2.8, 0.8, 0.12), 0.85)
			_top(col)
			col.global_position = Vector3(at.x, 2.25, at.z)
			g.col = col
			_burst(at, 30, HEAT, 0.2, 10.0)
			if live and _flat_dist(player.global_position, at) < slag_geyser_radius + 0.3:
				_hurt(1.0)
		elif t > slag_warning_time + 0.55:
			for k in ["mark", "col"]:
				if g[k] != null and is_instance_valid(g[k]):
					(g[k] as Node).queue_free()
			_geysers.erase(g)
	# burning floor patches
	for b: Dictionary in _patches.duplicate():
		b.t = float(b.t) + delta
		b.tick = float(b.tick) - delta
		var left := burn_patch_time - float(b.t)
		(b.mat as StandardMaterial3D).emission_energy_multiplier = 2.5 * clampf(left / 1.0, 0.0, 1.0)
		if live and float(b.tick) <= 0.0 and _flat_dist(player.global_position, b.at) < burn_patch_radius and player.global_position.y < 0.5:
			b.tick = burn_tick
			_hurt(burn_damage_multiplier)
		if left <= 0.0:
			for k in ["node", "fx"]:
				if is_instance_valid(b[k]):
					(b[k] as Node).queue_free()
			_patches.erase(b)

# ---------------------------------------------------------------- damage

func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, _hit_height, 0.0)

func take_hit(damage: float) -> void:
	if not alive:
		return
	hp = maxf(hp - damage, 0.0)
	hp_changed.emit(hp, max_hp)
	_flash()
	if hp <= 0.0:
		_die()
		return
	if not _raged and hp <= max_hp * rage_hp_threshold:
		_enter_rage()
	# rapid blade hits -> feint counter
	var now := Time.get_ticks_msec() / 1000.0
	_hit_times.append(now)
	_hit_times = _hit_times.filter(func(x): return now - x <= feint_window)
	if _hit_times.size() >= feint_hits and now >= _feint_ready_at:
		_hit_times.clear()
		_feint_ready_at = now + feint_cooldown
		if state == State.MOVE and _phase == 0 and _move != "RAGE_SLAMS" and _move != "FEINT":
			_start_move("FEINT") # interrupts a wind-up
		else:
			_feint_pending = true

func _enter_rage() -> void:
	_raged = true
	_rage_pending = true
	_emis_floor = 0.6
	for m in _mats:
		(m as StandardMaterial3D).emission = Color(1.0, 0.12, 0.04)
	_glow.light_color = Color(1.0, 0.1, 0.05)
	_glow.omni_range = 10.0
	_aura.emitting = true
	_steam.restart()
	_steam.emitting = true
	_sfx("boom")
	_set_emission(1.5)
	if rage_cinematic:
		# phase-2 cutscene: drop the current move, stand and roar; the rage slam chain starts when cinematic_end() runs
		cinematic_begin("idle")
		rage_started.emit()
		return
	# a wind-up in progress gives way to the rage chain at once
	if state == State.MOVE and _phase == 0 and _move != "RAGE_SLAMS":
		_rage_pending = false
		_start_move("RAGE_SLAMS")

## Car cutscenes: freeze his behaviour (hazards still update), drop any move in progress and play a clip role.
func cinematic_begin(clip_role: String = "idle") -> void:
	if not alive:
		return
	cinematic_hold = true
	if state == State.MOVE:
		_enter_pace()
	_clear_tele()
	_play(clip_role)

## Plays a clip role during a cutscene (e.g. "walk" while he steps out of the steam).
func cinematic_play(clip_role: String, speed: float = 1.0) -> void:
	_play(clip_role, speed)

## Releases him. start_after is how long (s) he still waits before his first move (fresh fight only).
func cinematic_end(start_after: float = 0.6) -> void:
	cinematic_hold = false
	if state == State.INTRO:
		_t = maxf(intro_time - start_after, 0.0)
	_play("idle")

func _flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	var back := 0.0 if state != State.MOVE else 1.2
	_flash_tween = create_tween()
	_flash_tween.tween_method(_set_emission, 1.5, back, 0.2)

func _die() -> void:
	alive = false
	state = State.DEAD
	remove_from_group("blade_target")
	_clear_tele()
	if _fx != null:
		_fx.stop_all()
	_aura.emitting = false
	position.y = 0.0
	_play("death", 1.0, true)
	for w: Dictionary in _waves:
		if is_instance_valid(w.node):
			(w.node as Node).queue_free()
	_waves.clear()
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 160
	p.lifetime = 1.2
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 11.0
	p.gravity = Vector3(0.0, -6.0, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.18, 0.18)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.albedo_color = Color(2.4, 0.6, 1.6)
	qm.material = sm
	p.mesh = qm
	get_parent().add_child(p)
	p.global_position = get_hit_center()
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)
	defeated.emit(self)
	var tw := create_tween()
	tw.tween_method(_set_emission, 2.0, 3.0, 0.5)
	tw.parallel().tween_property(self, "scale", Vector3(1.1, 0.02, 1.1), 0.9).set_delay(0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
