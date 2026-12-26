extends Node3D
## THE CONDUCTOR // CINDERMAW, ENGINE 13: Fire-element boss of conductor_car_1. An original possessed steam locomotive:
## soot-black boiler with tarnished brass bands, oxblood cab, a cast bone-iron skull bolted over the smokebox (burning red eyes,
## a hinged jaw full of teeth with the furnace roaring behind it), a spark-arrestor stack on fire, two torn boiler breaches,
## six spider legs it walks on (two-bone IK, tripod gait, sparks at every footfall) and two hydraulic claw arms.
## It sleeps on the centre track until the player comes close (or hits it), then cycles five attacks. Dec 15 rework: NO floor
## rings, cones or lanes show where an attack lands (show_attack_destination_indicators = false); read the raised claw, the
## rearing leg, the dropping jaw, the folding legs, the glow and the sound instead. It keeps turning toward Space Nomad at
## cindermaw_tracking_turn_rate (and the claw / foot keep following them) until track_lock_lead seconds before each strike.
##   1. CLAW SLAM      - a claw rears up over Space Nomad, follows them, then hammers down (sparks, scorch, stagger).
##   2. FURNACE BREATH - the jaw drops and the furnace roars, then a slow-turning stream of fire (get behind it / out of it).
##   3. LEG STOMP      - the nearest leg rears up, stabs down in a burst of sparks and sends a shockwave ring out along
##                       the floor out to leg_stomp_shockwave_radius (jump or roll the wave; the ring is the attack itself).
##   4. RAIL CHARGE    - whistles, scuttles onto the track nearest Space Nomad (re-aligning until the lock), folds its legs
##                       and thunders down the rails.
##   5. LEG SHOT       - leg_shot_stun_cycle: one front leg rears, aims and is fired at Space Nomad like a spear; the engine
##                       collapses onto its missing corner, STUNNED (dazed ember ring, open punish window), and the leg flies
##                       back and snaps on. Launch -> fall/stun -> return -> fighting again all inside leg_shot_cycle_duration.
## Under cindermaw_enrage_hp_threshold it overheats (red-hot plates, ember storm, stack fire): everything runs
## cindermaw_enrage_speed_multiplier faster, a second claw / stomp follows, and it often chains straight into a follow-up.
## Animations: the engine is a hand-built IK rig (no skeleton), so no humanoid Mixamo / asset-pack clip fits it; every move
## is keyed in code. auto_bind_best_available_animations adds the anticipation / overshoot / settle layer to those keys.
## relics_live.gd drops relic_drop_count totems of the Cindermaw set when it dies.
## Joins "blade_target" (alive / get_hit_center() / take_hit()); get_hit_center() is the nearest point of the hull, a foot or
## a grounded claw to the player, so the blade lands wherever you reach it. Its solid hull is a child body, which
## scripts/blade_wall.gd skips because it belongs to a blade target. The car pushes the tunables in before add_child and
## applies damage when hit_player fires. Everything is built in code with conductor_kit.gd / conductor_materials.gd.

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D, damage_fraction: float)
signal hp_changed(hp: float, max_hp: float)
signal attack_started(attack_name: String, dodge_tip: String)
signal awakened()
signal enraged()
## Dec 20 cinematics (conductor_cinematics.gd): fired once at the enrage threshold when rage_cinematic is on; the car's
## boiler-rupture cutscene then calls cinematic_end(), which overheats it (enraged) and resumes the fight.
signal rage_started()

const Kit := preload("res://scripts/conductor_kit.gd")
const Mats := preload("res://scripts/conductor_materials.gd")
const FONT_PATH := "res://fonts/frosty_ui.tres"

enum State { SLEEP, INTRO, PACE, WINDUP, ACT, RECOVER, DEAD, STUN }
enum Atk { CLAW, BREATH, STOMP, CHARGE, LEGSHOT }
enum Hz { WAVE, SCORCH }

const ATTACK_NAMES: PackedStringArray = ["CLAW SLAM", "FURNACE BREATH", "LEG STOMP", "RAIL CHARGE", "LEG SHOT"]
const DODGE_TIPS: PackedStringArray = ["MOVE WHEN THE CLAW STOPS FOLLOWING YOU", "GET BEHIND THE FURNACE", "ROLL OR JUMP THE SHOCKWAVE", "GET OFF ITS TRACK", "SIDESTEP THE LEG, THEN PUNISH"]
const CYCLE: Array[int] = [Atk.CLAW, Atk.BREATH, Atk.LEGSHOT, Atk.CLAW, Atk.STOMP, Atk.CHARGE, Atk.CLAW, Atk.LEGSHOT]

# Engine proportions (metres at model_scale 1, nose toward +Z, rails at y = 0).
const BOILER_Y := 3.15
const BOILER_R := 1.3
const HALF_W := 1.7
const NOSE_Z := 5.7
const TAIL_Z := -4.9
const LEG_A := 3.3
const LEG_B := 3.9
const ARM_A := 3.0
const ARM_B := 3.0
const HIP: Array[Vector3] = [Vector3(-1.7, 2.1, 2.4), Vector3(1.7, 2.1, 2.4), Vector3(-1.7, 2.1, 0.2), Vector3(1.7, 2.1, 0.2), Vector3(-1.7, 2.1, -2.2), Vector3(1.7, 2.1, -2.2)]
const HOME: Array[Vector3] = [Vector3(-4.7, 0.0, 4.5), Vector3(4.7, 0.0, 4.5), Vector3(-5.4, 0.0, 0.2), Vector3(5.4, 0.0, 0.2), Vector3(-4.7, 0.0, -4.1), Vector3(4.7, 0.0, -4.1)]
const TUCK: Array[Vector3] = [Vector3(-2.7, 1.5, 3.3), Vector3(2.7, 1.5, 3.3), Vector3(-2.9, 1.5, 0.2), Vector3(2.9, 1.5, 0.2), Vector3(-2.7, 1.5, -3.1), Vector3(2.7, 1.5, -3.1)]
const SHOULDER: Array[Vector3] = [Vector3(-1.15, 4.1, 3.0), Vector3(1.15, 4.1, 3.0)]
const HAND_IDLE: Array[Vector3] = [Vector3(-3.5, 3.3, 6.2), Vector3(3.5, 3.3, 6.2)]
const HAND_SLEEP: Array[Vector3] = [Vector3(-2.6, 0.9, 5.4), Vector3(2.6, 0.9, 5.4)]
const MOUTH := Vector3(0.0, 2.2, 4.9)

# ---------------------------------------------------------------- set by the car before add_child

var player: Node3D
var enemy_element: String = "Fire"
var max_hp: float = 40.0
var hp: float = 40.0
var alive: bool = true
var model_scale: float = 1.0
var engine_number: String = "13"
var engine_name: String = "CINDERMAW"
## Walking speed in m/s (Elements slows this while chilled).
var move_speed: float = 2.6
var turn_speed: float = 1.4
var wake_distance: float = 22.0
var preferred_distance: float = 9.0
## Base wind-up of every attack in seconds (each attack scales it a little).
var windup_time: float = 1.15
var pace_time_min: float = 1.0
var pace_time_max: float = 1.9
var recover_time: float = 1.1
var enrage_hp_fraction: float = 0.5
var enrage_windup_multiplier: float = 0.8
var claw_radius: float = 2.6
var stomp_radius: float = 2.4
var stomp_wave_radius: float = 8.0
var stomp_wave_speed: float = 9.0
var breath_range: float = 12.0
var breath_half_angle_deg: float = 20.0
var breath_duration: float = 2.0
var breath_turn_speed: float = 0.55
var breath_tick: float = 0.4
var charge_speed: float = 22.0
var charge_lane_half_width: float = 2.3
## Track centre lines (x) the charge can use.
var lanes: Array[float] = [-5.5, 0.0, 5.5]
var bounds_x: float = 5.5
var bounds_z_min: float = -22.0
var bounds_z_max: float = 8.0
## Arena floor (x, z) the death drop point must stay inside.
var arena_rect: Rect2 = Rect2(-9.0, -27.0, 18.0, 42.0)
## Floor (x, z) the feet and claws must stay inside, so no leg ever pokes through a wall.
var limb_rect: Rect2 = Rect2(-10.2, -29.2, 20.4, 46.4)
## Damage of each hit as a fraction of one main attack.
var claw_fraction: float = 1.0
var stomp_fraction: float = 1.0
var wave_fraction: float = 0.6
var breath_fraction: float = 0.35
var charge_fraction: float = 1.25
var light_shadows: bool = true
var sound_volume_db: float = 0.0

# ---------------------------------------------------------------- Dec 15 moveset dials (pushed by conductor_car_1.gd)

## Floor rings / cones / lanes showing where an attack lands. Off = read the engine's pose, glow and sound.
var show_attack_destination_indicators: bool = false

# ---------------------------------------------------------------- boss_effect_telegraphs (Dec 16)
## Elden Ring-style diegetic telegraphs (scripts/boss_effect_telegraphs.gd): boiler heat/smoke surges, rail sparks, claw/leg/joint tension (incl. the 3.0 s Leg Shot fall/stun/leg-return cycle).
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
@export var telegraph_timing_multipliers: Dictionary = {"CLAW": 0.94, "BREATH": 1.0, "STOMP": 0.86, "CHARGE": 1.0, "LEGSHOT": 1.08}
## The deliberately charged moves and how much longer their wind-up is than before (x windup_charge_duration_multiplier).
@export var charged_windup_moves: Dictionary = {"BREATH": 1.3, "CHARGE": 1.25}
## Keeps feet / knees / fists out of the floor during every clip (scripts/boss_ground_guard.gd).
@export var ground_guard_enabled: bool = true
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
const ATK_KEYS := ["CLAW", "BREATH", "STOMP", "CHARGE", "LEGSHOT"]
var _fx_return_cued: bool = false

func _set_engine_tint(mouth_col: Color, eye_col: Color) -> void:
	if _mouth_light != null:
		_mouth_light.light_color = mouth_col
	if _eye_light != null:
		_eye_light.light_color = eye_col
	if _eye_mat != null:
		_eye_mat.albedo_color = eye_col
		_eye_mat.emission = eye_col

## Called as each wind-up starts. Distinct color, body/limb cue and sound per move; zero floor markers.
func _telegraph_attack(atk: int) -> void:
	if _fx == null:
		return
	var s := maxf(model_scale, 0.1)
	var gy := global_position.y
	match atk:
		Atk.CLAW: # molten amber sparks jetting off the raised claw + heavy metallic girder scrape
			var c_amber: Color = _fx.theme_light("amber")
			_set_engine_tint(c_amber, c_amber)
			var claw_node: Node3D = _hands[_arm] if _arm >= 0 and _arm < _hands.size() else _body
			_fx.limb_arc_sparks(claw_node, Vector3.ZERO, Vector3(0.0, 1.0, -0.3), _windup(), "amber", 1.35 / s)
			_fx.edge_glint(claw_node, Vector3(0.0, 0.0, 0.4), _windup(), "amber", 1.1 / s)
			_fx.windup_sfx(global_position, "metallic_scrape", 0.78, -2.5)
		Atk.STOMP: # crimson boiler pulse + hip piston charge + deep sub-bass piston rumble
			var c_crim: Color = _fx.theme_light("crimson")
			_set_engine_tint(c_crim, c_crim)
			_fx.charge(_body, HIP[_leg] if _leg >= 0 and _leg < 6 else MOUTH, _windup(), "crimson", 0.9 / s)
			_fx.body_aura_pulse(_body, 2.4, _windup(), "crimson", 3)
			_fx.windup_sfx(global_position, "sub_rumble", 0.95, -2.0)
		Atk.BREATH: # CHARGED: solar-gold furnace vortex inhaling air into the open jaw + roaring bellow inhale
			var c_gold: Color = _fx.theme_light("solar_gold")
			_set_engine_tint(c_gold, c_gold)
			_fx.vortex_pull(_body, MOUTH + Vector3(0.0, 0.0, 0.5), _windup(), "solar_gold", 2.8 / s)
			_fx.sweep_air(global_position, _forward(), 1.0, breath_range, breath_half_angle_deg * 2.0, _windup(), "solar_gold", 1.2 * s)
			_fx.windup_sfx(global_position, "bellow_inhale", 0.72, -2.0)
		Atk.CHARGE: # CHARGED: white-blue blizzard pressure halo on smokebox + rail steam gale + valve hiss
			var c_bliz: Color = _fx.theme_light("blizzard")
			_set_engine_tint(c_bliz, c_bliz)
			_fx.halo_flare(_body, MOUTH + Vector3(0.0, 0.25, 0.65), _windup(), "blizzard", 1.35 / s, 8.5)
			_fx.lane_gust(Vector3(_charge_lane, gy, global_position.z), Vector3(0.0, 0.0, _charge_dir), 20.0, charge_lane_half_width, _windup(), "steam")
			_fx.windup_sfx(global_position, "hydraulic_hiss", 0.85, -2.5)
		Atk.LEGSHOT: # electric plasma-cyan hip socket overload halo + rising capacitor whine
			_fx_return_cued = false
			var c_cyan: Color = _fx.theme_light("plasma_cyan")
			_set_engine_tint(c_cyan, c_cyan)
			_fx.halo_flare(_body, HIP[_shot_leg], _leg_launch_time(), "plasma_cyan", 1.15 / s, 11.5)
			_fx.lane_gust(_body.to_global(HIP[_shot_leg]), _shot_aim, 14.0, 1.0, _leg_launch_time(), "plasma_cyan")
			_fx.windup_sfx(global_position, "whine_rise", 1.18, -2.5)
## Anticipation, overshoot and settle on top of the keyed IK moves (off = plain straight poses).
var auto_bind_best_available_animations: bool = true
## Degrees per second it turns (and the claw / foot follow) toward Space Nomad while lining up an attack.
var cindermaw_tracking_turn_rate: float = 220.0
## Seconds before a strike when it stops following Space Nomad (0 = tracks right up to the hit).
var track_lock_lead: float = 0.1
## Overheated (enraged) speed-up: wind-ups, pacing and recovery divide by it, walking multiplies by it.
var cindermaw_enrage_speed_multiplier: float = 1.3
## Chance an overheated attack is chained straight into a follow-up attack with no recovery.
var enrage_followup_chance: float = 0.5
## How fast it scuttles sideways to stay on Space Nomad's track while lining up the Rail Charge (m/s).
var rail_charge_align_speed: float = 12.0
## Knockback (m/s) a Claw Slam / Leg Shot hit throws Space Nomad back with (the car reads last_hit_knockback).
var claw_stagger_knockback: float = 13.0
## leg_shot_stun_cycle: whole launch -> fall/stun -> leg return -> fighting again, in seconds.
var leg_shot_cycle_duration: float = 3.0
## Share of the cycle spent rearing, tracking and firing the leg (0.27 of 3.0 s = 0.8 s).
var leg_shot_launch_ratio: float = 0.27
## Share of the cycle spent collapsed and stunned before the leg starts flying home (0.46 of 3.0 s = 1.4 s).
## The rest of the cycle (0.8 s) is the leg flying back, snapping on and the engine heaving itself up.
var leg_stun_duration_ratio: float = 0.46
var leg_projectile_speed: float = 32.0
var leg_projectile_range: float = 24.0
## How close the flying leg must pass to Space Nomad to hit (m).
var leg_projectile_hit_radius: float = 0.95
## Damage of the leg hit as a fraction of a main attack.
var leg_shot_damage: float = 1.0
## Totems of the Cindermaw set relics_live.gd drops on defeat.
var relic_drop_count: int = 1
## Set just before hit_player fires: knockback the car should apply for that hit (0 = the car's default).
var last_hit_knockback: float = 0.0

# ---------------------------------------------------------------- state

var state: int = State.SLEEP
## Cutscene hooks (Dec 20). cinematic_hold: the state machine waits while the car's cutscene poses it (tucked on its wheels,
## roaring, wheel sparks). rage_cinematic: the enrage waits for the car's rupture cutscene.
var cinematic_hold: bool = false
var cinematic_tucked: bool = false
var cinematic_roar: bool = false
var cinematic_sparks: bool = false
var rage_cinematic: bool = false
var _rage_pending: bool = false
var _rage_cut: bool = false
var _stun_time: float = 0.0
var _stun_stars: Node3D
var is_enraged: bool = false
var _t: float = 0.0
var _atk: int = Atk.CLAW
var _cycle_i: int = 0
var _pace_time: float = 1.5
var _wind: float = 1.0
var _strafe: float = 1.0
var _hit_done: bool = false
var _chain_left: int = 0
var _arm: int = 0
var _leg: int = 0
var _target: Vector3 = Vector3.ZERO
var _impact_done: bool = false
var _charge_dir: float = 1.0
var _charge_lane: float = 0.0
var _charge_v: float = 0.0
var _breath_cd: float = 0.0
var _clock: float = 0.0
var _dead_t: float = 0.0
var _dead_pop: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO
var _vel: Vector3 = Vector3.ZERO
var _awake: float = 0.0 ## 0 asleep .. 1 awake: eyes, fire, ride height
var _ride: float = 0.0
var _tuck: float = 1.0
var _jaw_open: float = 0.05
var _jaw_target: float = 0.05
var _fire_power: float = 0.4
var _wheel_ang: float = 0.0
var _followup_done: bool = false
var _impact_kick: float = 0.0 ## body dip after a heavy impact (decays)
# Leg shot.
var _shot_leg: int = 0
var _leg_gone: Array[bool] = [false, false, false, false, false, false]
var _shot_aim: Vector3 = Vector3.FORWARD
var _leg_proj: Node3D
var _proj_phase: int = 0 ## 0 none, 1 flying out, 2 stuck, 3 flying home
var _proj_travel: float = 0.0
var _proj_hit: bool = false
var _proj_from: Transform3D
var _daze: float = 0.0
var _slump_roll: float = 0.0
var _slump_pitch: float = 0.0
var _heat: float = 0.0 ## 0..1 enrage heat shimmer
var _daze_ring: Node3D
var _p_socket: CPUParticles3D
var _p_socket_steam: CPUParticles3D
var _p_embers: CPUParticles3D
var _socket_light: OmniLight3D

var _rig: Node3D
var _body: Node3D
var _jaw: Node3D
var _hull: AnimatableBody3D
var _hull_shapes: Array[CollisionShape3D] = []
var _wheels: Array[Node3D] = []
var _rods: Array[Node3D] = []
var _leg_up: Array[Node3D] = []
var _leg_lo: Array[Node3D] = []
var _foot_w: Array[Vector3] = []
var _step_from: Array[Vector3] = []
var _step_to: Array[Vector3] = []
var _step_t: Array[float] = []
var _leg_hold: Array[bool] = []
var _arm_up: Array[Node3D] = []
var _arm_lo: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _fingers: Array = [] ## per hand: Array[Node3D]
var _hand_l: Array[Vector3] = [] ## current hand position, rig space
var _hand_goal: Array[Vector3] = []
var _grip: Array[float] = [0.3, 0.3]
var _grip_goal: Array[float] = [0.3, 0.3]

var M: Dictionary = {}
var _glow_mats: Array[ShaderMaterial] = []
var _fire_mat: ShaderMaterial
var _eye_mat: StandardMaterial3D
var _flash_tween: Tween
var _mouth_light: OmniLight3D
var _eye_light: OmniLight3D
var _breach_light: OmniLight3D
var _stack_light: OmniLight3D
var _p_stack_fire: CPUParticles3D
var _p_stack_smoke: CPUParticles3D
var _p_rage_fire: CPUParticles3D
var _p_breath: CPUParticles3D
var _p_breach: Array[CPUParticles3D] = []
var _p_wheel: Array[CPUParticles3D] = []
var _p_steam: Array[CPUParticles3D] = []
var _tele: MeshInstance3D
var _tele_ring: ShaderMaterial
var _tele_lane: ShaderMaterial
var _hazards: Array = []
var _audio: AudioStreamPlayer3D
static var _snd: Dictionary = {}

func _ready() -> void:
	add_to_group("blade_target")
	hp = max_hp
	scale = Vector3.ONE * maxf(model_scale, 0.1)
	_make_materials()
	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)
	_body = Node3D.new()
	_body.name = "Engine"
	_rig.add_child(_body)
	_build_body()
	_build_face()
	_build_wheels()
	_build_legs()
	_build_arms()
	_build_hull()
	_build_fx()
	# Enemy-to-enemy body (enemy_body.gd): solid and unpushable.
	preload("res://scripts/enemy_body.gd").register(self, {"pinned": true, "radius": 2.6 * model_scale, "height": 5.0 * model_scale})
	_last_pos = global_position
	for i in 6:
		_foot_w.append(_rig.to_global(TUCK[i]))
		_step_from.append(Vector3.ZERO)
		_step_to.append(Vector3.ZERO)
		_step_t.append(-1.0)
		_leg_hold.append(false)
	for i in 2:
		_hand_l.append(HAND_SLEEP[i])
		_hand_goal.append(HAND_SLEEP[i])
	_apply_awake()
	_pose(0.0)
	if show_exact_target_markers:
		show_attack_destination_indicators = true
	_make_fx("steam")
	hp_changed.emit(hp, max_hp)

# ---------------------------------------------------------------- materials

func _make_materials() -> void:
	M = {
		"black": Mats.steel(Color(0.04, 0.04, 0.045), 0.3, 0.0, 0.8, 0.34),
		"plate": Mats.steel(Color(0.055, 0.055, 0.06), 0.4, 1.1, 0.75, 0.4),
		"red": Mats.steel(Color(0.33, 0.022, 0.026), 0.36, 1.3, 0.55, 0.4),
		"brass": Mats.steel(Color(0.4, 0.27, 0.1), 0.3, 0.0, 0.92, 0.34),
		"iron": Mats.steel(Color(0.13, 0.125, 0.125), 0.42, 0.0, 0.8, 0.42),
		"bone": Mats.bone(),
		"tooth": Mats.bone(Color(0.74, 0.68, 0.52)),
		"steel": Mats.plain(Color(0.6, 0.58, 0.55), 0.26, 0.95),
		"dark": Mats.plain(Color(0.012, 0.01, 0.01), 0.8, 0.2),
		"cyan": Mats.lamp(Color(0.2, 0.95, 1.0), 3.0),
		"magenta": Mats.lamp(Color(1.0, 0.2, 0.75), 3.0),
		"hot": Mats.lamp(Color(1.0, 0.42, 0.08), 2.6),
		"window": Mats.lamp(Color(1.0, 0.5, 0.15), 1.1),
	}
	_fire_mat = Mats.fire(0.5)
	_eye_mat = Mats.lamp(Color(1.0, 0.1, 0.04), 0.0)
	M["fire"] = _fire_mat
	M["eye"] = _eye_mat
	for k in ["black", "plate", "red", "brass", "iron", "bone", "tooth"]:
		_glow_mats.append(M[k])

func _kit() -> RefCounted:
	var k: RefCounted = Kit.new()
	for name in ["cyan", "magenta", "hot", "window", "fire", "eye"]:
		k.call("no_shadow", M[name])
	return k

## Point on the boiler shell: `deg` up from horizontal on `side` (+1 = +X), at z, `lift` metres off the plates.
func _shell(side: float, deg: float, z: float, lift: float = 0.0) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(side * cos(a) * (BOILER_R + lift), BOILER_Y + sin(a) * (BOILER_R + lift), z)

# ---------------------------------------------------------------- engine body

func _build_body() -> void:
	var k = _kit()
	var zb := Basis(Vector3.RIGHT, PI * 0.5) # ring axis along Z
	# Frame, running boards, buffer beam.
	k.box(M["plate"], Vector3(0.0, 1.22, -0.2), Vector3(2.3, 0.75, 8.6), 0.06)
	for s in [-1.0, 1.0]:
		var side: float = s
		k.box(M["black"], Vector3(side * 1.52, 1.66, -0.1), Vector3(0.5, 0.09, 8.6), 0.02)
		k.box(M["brass"], Vector3(side * 1.76, 1.66, -0.1), Vector3(0.035, 0.11, 8.6))
		# Splashers over the drivers.
		for wz in [-1.5, 0.3, 2.1]:
			var zc: float = wz
			k.ring(M["black"], Transform3D(Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5), Vector3(side * 1.36, 0.82, zc)), 0.92, 0.1, 12, 4, PI, TAU)
			k.ring(M["brass"], Transform3D(Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5), Vector3(side * 1.47, 0.82, zc)), 0.93, 0.03, 12, 4, PI, TAU)
		# Steam chest and cylinder with its cover studs and piston rod guide.
		k.bevel_box(M["black"], Vector3(side * 1.42, 1.38, 3.45), Vector3(0.7, 0.36, 1.25), 0.05)
		k.tube(M["black"], Vector3(side * 1.5, 0.95, 2.85), Vector3(side * 1.5, 0.95, 4.05), 0.43, -1.0, 16)
		k.tube(M["brass"], Vector3(side * 1.5, 0.95, 4.05), Vector3(side * 1.5, 0.95, 4.12), 0.36, 0.3, 16)
		k.ring(M["brass"], Transform3D(zb, Vector3(side * 1.5, 0.95, 2.9)), 0.435, 0.03, 16, 4)
		for b in 8:
			var ba := TAU * float(b) / 8.0
			k.bolt(M["steel"], Vector3(side * 1.5 + cos(ba) * 0.36, 0.95 + sin(ba) * 0.36, 4.06), 0.03, Vector3(0.0, 0.0, 1.0))
		k.tube(M["steel"], Vector3(side * 1.5, 0.95, 2.85), Vector3(side * 1.5, 0.95, 1.9), 0.05, -1.0, 8)
		k.box(M["iron"], Vector3(side * 1.5, 1.14, 2.3), Vector3(0.1, 0.06, 1.2))
		# Leg and steam pipes, handrail with stanchions.
		k.pipe(M["brass"], PackedVector3Array([_shell(side, 62.0, 1.1, 0.02), _shell(side, 25.0, 1.1, 0.1), Vector3(side * 1.52, 2.0, 1.6), Vector3(side * 1.52, 1.6, 3.3)]), 0.07, 8)
		k.tube(M["steel"], _shell(side, 38.0, -1.7, 0.16), _shell(side, 38.0, 3.2, 0.16), 0.03, -1.0, 6)
		for hz in [-1.4, -0.2, 1.0, 2.2, 3.1]:
			var zz: float = hz
			k.tube(M["brass"], _shell(side, 38.0, zz, 0.0), _shell(side, 38.0, zz, 0.16), 0.022, -1.0, 5)
		# Leg sockets on the frame.
		for i in 3:
			var hp3: Vector3 = HIP[i * 2 + (1 if side > 0.0 else 0)]
			k.bevel_box(M["iron"], hp3 - Vector3(side * 0.22, 0.2, 0.0), Vector3(0.5, 0.9, 0.9), 0.06)
			k.tube(M["brass"], hp3 - Vector3(0.0, 0.0, 0.4), hp3 + Vector3(0.0, 0.0, 0.4), 0.2, -1.0, 10)
		# Neon conduits clipped to the boiler (cyan high, magenta low).
		_conduit(k, M["cyan"], side, [Vector2(22.0, 3.25), Vector2(22.0, 2.3), Vector2(58.0, 2.3), Vector2(58.0, 1.0), Vector2(30.0, 1.0), Vector2(30.0, -0.7), Vector2(48.0, -0.7), Vector2(48.0, -1.7)])
		_conduit(k, M["magenta"], side, [Vector2(-18.0, 3.2), Vector2(-18.0, 1.5), Vector2(6.0, 1.5), Vector2(6.0, 0.3), Vector2(-26.0, 0.3), Vector2(-26.0, -1.6)])
	k.bevel_box(M["red"], Vector3(0.0, 1.15, 4.34), Vector3(3.4, 0.5, 0.3), 0.04)
	for s in [-1.0, 1.0]:
		k.tube(M["iron"], Vector3(s * 1.15, 1.15, 4.48), Vector3(s * 1.15, 1.15, 4.84), 0.09, -1.0, 10)
		k.tube(M["steel"], Vector3(s * 1.15, 1.15, 4.84), Vector3(s * 1.15, 1.15, 4.9), 0.24, 0.22, 14)
		k.bevel_box(M["iron"], Vector3(s * 1.5, 1.62, 4.36), Vector3(0.3, 0.42, 0.3), 0.05) # lamp irons
		k.disc(M["hot"], Vector3(s * 1.5, 1.66, 4.52), Vector3(0.0, 0.0, 1.0), 0.11, 10)
	k.pipe(M["iron"], PackedVector3Array([Vector3(0.0, 1.1, 4.48), Vector3(0.0, 1.1, 4.8), Vector3(0.0, 0.92, 4.9), Vector3(0.0, 1.0, 5.02)]), 0.045, 6) # coupling hook
	# Cowcatcher: a wedge of slats under the buffer beam.
	var slats := 11
	for i in slats:
		var u := float(i) / float(slats - 1) * 2.0 - 1.0
		var top := Vector3(u * 1.55, 0.92, 4.46)
		var bot := Vector3(u * 1.62, 0.16, NOSE_Z - absf(u) * 0.95)
		k.beam(M["iron"], top, bot, 0.07, 0.11, 0.015, Vector3(0.0, 0.0, 1.0))
	for s in [-1.0, 1.0]:
		k.beam(M["red"], Vector3(0.0, 0.16, NOSE_Z + 0.03), Vector3(s * 1.7, 0.16, NOSE_Z - 0.95), 0.14, 0.12, 0.02)
		k.beam(M["iron"], Vector3(0.0, 0.55, NOSE_Z - 0.48), Vector3(s * 1.62, 0.55, 4.92), 0.06, 0.06)
	# Boiler, smokebox, bands.
	k.tube(M["black"], Vector3(0.0, BOILER_Y, -1.85), Vector3(0.0, BOILER_Y, 3.3), BOILER_R, -1.0, 28, false)
	k.tube(M["plate"], Vector3(0.0, BOILER_Y, 3.3), Vector3(0.0, BOILER_Y, 4.12), BOILER_R + 0.07, -1.0, 28)
	k.bevel_box(M["plate"], Vector3(0.0, 1.85, 3.6), Vector3(1.9, 0.75, 0.95), 0.08) # smokebox saddle
	for bz in [-1.3, -0.3, 0.75, 1.8, 2.75]:
		k.ring(M["brass"], Transform3D(zb, Vector3(0.0, BOILER_Y, bz)), BOILER_R + 0.012, 0.035, 28, 4)
	k.ring(M["iron"], Transform3D(zb, Vector3(0.0, BOILER_Y, 3.32)), BOILER_R + 0.075, 0.05, 28, 4)
	for b in 20:
		var ra := TAU * float(b) / 20.0
		k.bolt(M["steel"], Vector3(cos(ra) * (BOILER_R - 0.04), BOILER_Y + sin(ra) * (BOILER_R - 0.04), 4.12), 0.04, Vector3(0.0, 0.0, 1.0))
	# Spark-arrestor stack, steam dome, sand dome, twin blow-off pipes, whistle.
	var top_y := BOILER_Y + BOILER_R
	k.tube(M["black"], Vector3(0.0, top_y - 0.2, 2.75), Vector3(0.0, top_y + 0.12, 2.75), 0.6, 0.44, 16)
	k.tube(M["black"], Vector3(0.0, top_y + 0.12, 2.75), Vector3(0.0, top_y + 1.25, 2.75), 0.42, 0.4, 16, false)
	k.tube(M["black"], Vector3(0.0, top_y + 1.25, 2.75), Vector3(0.0, top_y + 1.85, 2.75), 0.4, 0.82, 16, false)
	k.tube(M["black"], Vector3(0.0, top_y + 1.85, 2.75), Vector3(0.0, top_y + 2.12, 2.75), 0.82, 0.6, 16, false)
	k.ring(M["brass"], Transform3D(Basis.IDENTITY, Vector3(0.0, top_y + 1.85, 2.75)), 0.82, 0.045, 18, 5)
	k.ring(M["brass"], Transform3D(Basis.IDENTITY, Vector3(0.0, top_y + 2.12, 2.75)), 0.6, 0.04, 18, 5)
	k.ring(M["brass"], Transform3D(Basis.IDENTITY, Vector3(0.0, top_y + 1.24, 2.75)), 0.41, 0.03, 16, 4)
	k.disc(M["fire"], Vector3(0.0, top_y + 2.05, 2.75), Vector3.UP, 0.58, 14)
	k.tube(M["brass"], Vector3(0.0, top_y - 0.15, 1.1), Vector3(0.0, top_y + 0.38, 1.1), 0.52, 0.5, 16)
	k.ball(M["brass"], Vector3(0.0, top_y + 0.38, 1.1), 0.5, 16, 5, Vector3(1.0, 0.8, 1.0), 0.0, 1.0)
	k.tube(M["brass"], Vector3(0.0, top_y + 0.75, 1.1), Vector3(0.0, top_y + 0.95, 1.1), 0.05, 0.02, 6)
	k.tube(M["black"], Vector3(0.0, top_y - 0.15, -0.35), Vector3(0.0, top_y + 0.25, -0.35), 0.42, 0.38, 14)
	k.ball(M["black"], Vector3(0.0, top_y + 0.25, -0.35), 0.38, 14, 4, Vector3(1.0, 0.6, 1.0), 0.0, 1.0)
	for s in [-1.0, 1.0]:
		k.tube(M["iron"], Vector3(s * 0.36, top_y - 0.1, -1.2), Vector3(s * 0.36, top_y + 0.95, -1.2), 0.13, 0.12, 10, false)
		k.ring(M["brass"], Transform3D(Basis.IDENTITY, Vector3(s * 0.36, top_y + 0.95, -1.2)), 0.125, 0.025, 10, 4)
		k.disc(M["fire"], Vector3(s * 0.36, top_y + 0.92, -1.2), Vector3.UP, 0.11, 8)
	k.tube(M["brass"], Vector3(0.45, top_y - 0.05, 0.3), Vector3(0.45, top_y + 0.42, 0.3), 0.05, 0.07, 8)
	# Torn boiler breaches: the fire shows through, plates peel outward.
	_breach(k, 1.0, 14.0, 1.55, 0.78)
	_breach(k, -1.0, 34.0, 0.25, 0.55)
	# Cab: oxblood plate, arched roof, glowing windows, bunker and coal.
	k.bevel_box(M["red"], Vector3(0.0, 3.05, -3.1), Vector3(3.3, 2.9, 2.6), 0.05)
	k.box(M["brass"], Vector3(0.0, 1.66, -3.1), Vector3(3.34, 0.07, 2.64))
	var roof := PackedVector2Array([Vector2(-1.85, 0.0), Vector2(1.85, 0.0), Vector2(1.85, 0.1), Vector2(1.3, 0.34), Vector2(0.5, 0.48), Vector2(-0.5, 0.48), Vector2(-1.3, 0.34), Vector2(-1.85, 0.1)])
	k.prism(M["black"], roof, Transform3D(Basis.IDENTITY, Vector3(0.0, 4.5, 0.0)), -4.65, -1.6)
	for s in [-1.0, 1.0]:
		var side2: float = s
		for wz in [-3.7, -2.5]:
			var wzz: float = wz
			k.bevel_box(M["brass"], Vector3(side2 * 1.655, 3.75, wzz), Vector3(0.03, 0.95, 0.85), 0.01)
			k.box(M["window"], Vector3(side2 * 1.672, 3.75, wzz), Vector3(0.012, 0.8, 0.7))
			k.box(M["black"], Vector3(side2 * 1.68, 3.75, wzz), Vector3(0.012, 0.8, 0.04))
		k.ring(M["brass"], Transform3D(zb, Vector3(side2 * 1.12, 4.0, -1.79)), 0.3, 0.04, 16, 4)
		k.disc(M["window"], Vector3(side2 * 1.12, 4.0, -1.79), Vector3(0.0, 0.0, 1.0), 0.29, 14)
		k.bevel_box(M["brass"], Vector3(side2 * 1.66, 2.75, -3.1), Vector3(0.025, 0.3, 1.5), 0.008) # nameplate
		k.tube(M["steel"], Vector3(side2 * 1.7, 1.8, -1.9), Vector3(side2 * 1.7, 3.3, -1.9), 0.025, -1.0, 6) # cab handrail
	k.bevel_box(M["red"], Vector3(0.0, 2.45, -4.62), Vector3(3.1, 1.7, 0.6), 0.05)
	k.ball(M["dark"], Vector3(0.0, 3.25, -4.6), 1.2, 10, 4, Vector3(1.15, 0.4, 0.26), 0.0, 1.0)
	k.bevel_box(M["red"], Vector3(0.0, 1.15, -4.74), Vector3(3.3, 0.5, 0.28), 0.04)
	k.tube(M["brass"], Vector3(-0.6, 4.95, -2.1), Vector3(-0.6, 5.3, -2.1), 0.05, 0.065, 8) # whistle
	k.ball(M["brass"], Vector3(-0.6, 5.3, -2.1), 0.065, 8, 4)
	k.commit(_body, "Hull")
	_plates()

func _conduit(k, mat: Material, side: float, pts: Array) -> void:
	var out := PackedVector3Array()
	for i in pts.size():
		var p: Vector2 = pts[i]
		if i > 0:
			var q: Vector2 = pts[i - 1]
			var steps := int(absf(p.x - q.x) / 9.0)
			for n in range(1, steps):
				var u := float(n) / float(steps)
				out.append(_shell(side, lerpf(q.x, p.x, u), lerpf(q.y, p.y, u), 0.05))
		out.append(_shell(side, p.x, p.y, 0.05))
	k.pipe(mat, out, 0.028, 5)

func _breach(k, side: float, deg: float, z: float, r: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(deg * 7.0) + 3
	var n := 11
	var rim: Array[Vector3] = []
	var rim_deg: Array[float] = []
	var rim_z: Array[float] = []
	for i in n:
		var a := TAU * float(i) / float(n)
		var rr := r * rng.randf_range(0.7, 1.15)
		var d := deg + rad_to_deg(sin(a) * rr / BOILER_R)
		var zz := z + cos(a) * rr * 1.15
		rim.append(_shell(side, d, zz, 0.03))
		rim_deg.append(d)
		rim_z.append(zz)
	var c := _shell(side, deg, z, 0.035)
	var out := (c - Vector3(0.0, BOILER_Y, z)).normalized()
	for i in n:
		var j := (i + 1) % n
		k.tri(M["fire"], c, rim[i], rim[j], out)
		# Peeled plate: lifts off the shell away from the hole.
		var md := lerpf(rim_deg[i], rim_deg[j], 0.5)
		var mz := lerpf(rim_z[i], rim_z[j], 0.5)
		var tip := _shell(side, deg + (md - deg) * 1.45, z + (mz - z) * 1.45, rng.randf_range(0.18, 0.5))
		k.tri(M["black"], rim[i], rim[j], tip, out)
		k.tri(M["iron"], rim[i], rim[j], tip, -out)

## Painted numerals and the brass nameplate lettering (project font).
func _plates() -> void:
	var font: Font = load(FONT_PATH) as Font if ResourceLoader.exists(FONT_PATH) else null
	for s in [-1.0, 1.0]:
		var side: float = s
		var num := _label(engine_number, font, 150, 0.0062, Color(0.86, 0.78, 0.6))
		num.position = Vector3(side * 1.668, 2.2, -3.1)
		num.rotation.y = side * PI * 0.5
		_body.add_child(num)
		var nm := _label(engine_name, font, 44, 0.0046, Color(0.1, 0.05, 0.03))
		nm.position = Vector3(side * 1.676, 2.75, -3.1)
		nm.rotation.y = side * PI * 0.5
		nm.outline_size = 0
		_body.add_child(nm)
	var rear := _label("No." + engine_number, font, 90, 0.006, Color(0.86, 0.78, 0.6))
	rear.position = Vector3(0.0, 2.5, -4.93)
	rear.rotation.y = PI
	_body.add_child(rear)

func _label(text: String, font: Font, size: int, px: float, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 10
	l.outline_modulate = Color(0.05, 0.02, 0.02)
	l.shaded = true
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	if font != null:
		l.font = font
	return l

# ---------------------------------------------------------------- skull face and jaw

func _build_face() -> void:
	var k = _kit()
	var cy := BOILER_Y + 0.4
	var zf := 4.15
	# Cranium, brow, cheeks, upper jaw.
	k.ball(M["bone"], Vector3(0.0, cy, zf), 1.2, 22, 14, Vector3(1.05, 0.92, 0.6))
	for s in [-1.0, 1.0]:
		var side: float = s
		k.bevel_box(M["bone"], Vector3(side * 0.5, cy + 0.28, zf + 0.69), Vector3(0.8, 0.2, 0.3), 0.06, Basis(Vector3(0.0, 0.0, 1.0), side * 0.32) * Basis(Vector3.RIGHT, 0.25))
		k.ball(M["bone"], Vector3(side * 0.86, cy - 0.62, zf + 0.34), 0.42, 10, 6, Vector3(0.8, 0.6, 0.75))
		# Eye socket: iron ring, black hollow, burning eye.
		var ec := Vector3(side * 0.48, cy - 0.04, zf + 0.62)
		k.ring(M["iron"], Transform3D(Basis(Vector3.RIGHT, PI * 0.5), ec + Vector3(0.0, 0.0, 0.06)), 0.31, 0.065, 16, 6)
		k.ball(M["dark"], ec, 0.3, 12, 6, Vector3(1.0, 1.0, 0.45))
		k.ball(M["eye"], ec + Vector3(0.0, 0.0, 0.08), 0.19, 12, 8, Vector3(1.0, 1.0, 0.55))
		for b in 6:
			var ba := TAU * float(b) / 6.0
			k.bolt(M["steel"], ec + Vector3(cos(ba) * 0.31, sin(ba) * 0.31, 0.11), 0.025, Vector3(0.0, 0.0, 1.0))
		# Riveted crack staples across the skull plates.
		k.beam(M["iron"], Vector3(side * 0.2, cy + 0.72, zf + 0.5), Vector3(side * 0.62, cy + 0.6, zf + 0.5), 0.05, 0.04)
	k.ball(M["dark"], Vector3(0.0, cy - 0.52, zf + 0.62), 0.2, 8, 6, Vector3(0.75, 1.15, 0.4)) # nose cavity
	k.beam(M["bone"], Vector3(0.0, cy - 0.34, zf + 0.72), Vector3(0.0, cy - 0.68, zf + 0.72), 0.04, 0.06)
	k.bevel_box(M["bone"], Vector3(0.0, cy - 1.02, zf + 0.42), Vector3(1.55, 0.36, 0.62), 0.1)
	# Upper teeth (the canines are longer).
	var teeth := 9
	for i in teeth:
		var u := float(i) / float(teeth - 1) * 2.0 - 1.0
		var tx := u * 0.66
		var canine := i == 1 or i == teeth - 2
		var tz := zf + 0.68 - absf(u) * 0.12
		k.tube(M["tooth"], Vector3(tx, cy - 1.16, tz), Vector3(tx, cy - (1.72 if canine else 1.5), tz + 0.03), 0.095 if canine else 0.08, 0.0, 6)
	# The furnace behind the teeth.
	k.quad(M["fire"], Vector3(-0.8, cy - 2.15, zf + 0.12), Vector3(0.8, cy - 2.15, zf + 0.12), Vector3(0.8, cy - 1.05, zf + 0.12), Vector3(-0.8, cy - 1.05, zf + 0.12), Vector3(0.0, 0.0, 1.0))
	k.commit(_body, "Skull")
	# Lower jaw on its hinge.
	_jaw = Node3D.new()
	_jaw.name = "Jaw"
	_jaw.position = Vector3(0.0, cy - 0.9, zf + 0.05)
	_body.add_child(_jaw)
	var j = _kit()
	for s in [-1.0, 1.0]:
		var side2: float = s
		j.tube(M["iron"], Vector3(side2 * 0.84, 0.0, 0.0), Vector3(side2 * 0.96, 0.0, 0.0), 0.14, -1.0, 10)
		j.beam(M["bone"], Vector3(side2 * 0.82, 0.0, 0.02), Vector3(side2 * 0.74, -0.86, 0.3), 0.2, 0.14, 0.03)
		j.beam(M["bone"], Vector3(side2 * 0.74, -0.86, 0.3), Vector3(side2 * 0.3, -1.0, 0.72), 0.2, 0.26, 0.04)
	j.bevel_box(M["bone"], Vector3(0.0, -1.0, 0.66), Vector3(0.95, 0.3, 0.3), 0.08)
	var low := 8
	for i in low:
		var u2 := (float(i) + 0.5) / float(low) * 2.0 - 1.0
		var lx := u2 * 0.62
		var lz := 0.72 - absf(u2) * 0.14
		j.tube(M["tooth"], Vector3(lx, -0.9, lz), Vector3(lx, -0.56, lz + 0.02), 0.075, 0.0, 6)
	j.quad(M["fire"], Vector3(-0.7, -1.0, 0.05), Vector3(0.7, -1.0, 0.05), Vector3(0.7, -0.92, 0.62), Vector3(-0.7, -0.92, 0.62), Vector3.UP) # glowing tongue of coals
	j.commit(_jaw, "JawGeo")

# ---------------------------------------------------------------- wheels and rods

func _build_wheels() -> void:
	var spots := [[-1.5, 0.8], [0.3, 0.8], [2.1, 0.8], [3.75, 0.45], [-3.5, 0.5]]
	for s in [-1.0, 1.0]:
		var side: float = s
		for sp in spots:
			var r: float = sp[1]
			var w := Node3D.new()
			w.position = Vector3(side * 1.22, r, float(sp[0]))
			_body.add_child(w)
			var k = _kit()
			var xb := Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5)
			k.ring(M["steel"], Transform3D(xb, Vector3.ZERO), r - 0.05, 0.055, 22, 6)
			k.ring(M["red"], Transform3D(xb, Vector3.ZERO), r - 0.14, 0.05, 20, 5)
			k.tube(M["red"], Vector3(-0.1, 0.0, 0.0), Vector3(0.1, 0.0, 0.0), r * 0.26, -1.0, 12)
			var spokes := 10 if r > 0.6 else 7
			for i in spokes:
				var a := TAU * float(i) / float(spokes)
				k.beam(M["red"], Vector3(0.0, cos(a) * r * 0.22, sin(a) * r * 0.22), Vector3(0.0, cos(a) * (r - 0.14), sin(a) * (r - 0.14)), 0.06, 0.07, 0.01, Vector3(1.0, 0.0, 0.0))
			if r > 0.6: # counterweight and crank pin
				k.ring(M["red"], Transform3D(xb, Vector3(side * 0.02, 0.0, 0.0)), r * 0.55, 0.14, 8, 4, PI * 0.1, PI * 0.9)
				k.tube(M["steel"], Vector3(0.0, -r * 0.5, 0.0), Vector3(side * 0.3, -r * 0.5, 0.0), 0.07, -1.0, 8)
			k.commit(w, "WheelGeo")
			_wheels.append(w)
		# Coupling rod and main rod ride the crank pins.
		var rod := Node3D.new()
		rod.position = Vector3(side * 1.47, 0.8, 0.3)
		_body.add_child(rod)
		var rk = _kit()
		rk.box(M["steel"], Vector3(0.0, 0.0, 0.0), Vector3(0.06, 0.13, 3.9), 0.02)
		for jz in [-1.8, 0.0, 1.8]:
			rk.tube(M["steel"], Vector3(-0.05, 0.0, float(jz)), Vector3(0.05, 0.0, float(jz)), 0.12, -1.0, 10)
		rk.box(M["steel"], Vector3(side * 0.07, 0.04, 0.85), Vector3(0.05, 0.1, 2.0), 0.02)
		rk.commit(rod, "RodGeo")
		_rods.append(rod)

# ---------------------------------------------------------------- legs and arms

func _girder(k, a_mat: Material, length: float, w0: float, h0: float, w1: float, h1: float) -> void:
	k.prism(a_mat, Kit.rect(w0, h0, 0.05), Transform3D.IDENTITY, 0.0, length, true, Kit.rect(w1, h1, 0.04))
	var ribs := int(length / 0.55)
	for i in range(1, ribs):
		var u := float(i) / float(ribs)
		k.box(M["plate"], Vector3(0.0, 0.0, length * u), Vector3(lerpf(w0, w1, u) + 0.05, lerpf(h0, h1, u) + 0.05, 0.07), 0.02)

func _build_legs() -> void:
	# One upper and one lower segment are built, then shared by all six legs. Each runs along its local +Z; +Y is the
	# outside of the bend (where the hydraulic ram sits).
	var up_t := Node3D.new()
	var k = _kit()
	k.tube(M["iron"], Vector3(-0.27, 0.0, 0.0), Vector3(0.27, 0.0, 0.0), 0.3, -1.0, 14)
	k.tube(M["brass"], Vector3(-0.3, 0.0, 0.0), Vector3(0.3, 0.0, 0.0), 0.16, -1.0, 10)
	_girder(k, M["iron"], LEG_A, 0.36, 0.5, 0.28, 0.36)
	k.tube(M["black"], Vector3(0.0, 0.34, 0.35), Vector3(0.0, 0.3, LEG_A * 0.55), 0.11, -1.0, 10)
	k.tube(M["steel"], Vector3(0.0, 0.3, LEG_A * 0.55), Vector3(0.0, 0.24, LEG_A - 0.35), 0.055, -1.0, 8)
	for s in [-1.0, 1.0]:
		k.box(M["cyan"], Vector3(s * 0.185, 0.0, LEG_A * 0.5), Vector3(0.012, 0.05, LEG_A - 1.3))
		k.cable(M["dark"], Vector3(s * 0.2, -0.2, 0.3), Vector3(s * 0.16, -0.16, LEG_A - 0.3), 0.18, 0.03, 8)
	k.tube(M["iron"], Vector3(-0.24, 0.0, LEG_A), Vector3(0.24, 0.0, LEG_A), 0.26, -1.0, 14)
	k.tube(M["brass"], Vector3(-0.27, 0.0, LEG_A), Vector3(0.27, 0.0, LEG_A), 0.13, -1.0, 10)
	k.commit(up_t, "LegUpper")
	var lo_t := Node3D.new()
	var k2 = _kit()
	var shin := LEG_B * 0.72
	_girder(k2, M["iron"], shin, 0.3, 0.4, 0.2, 0.24)
	k2.bevel_box(M["red"], Vector3(0.0, 0.25, shin * 0.42), Vector3(0.42, 0.12, shin * 0.62), 0.05) # armour plate
	k2.tube(M["steel"], Vector3(0.0, -0.22, 0.3), Vector3(0.0, -0.14, shin - 0.2), 0.045, -1.0, 6)
	k2.ring(M["brass"], Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, shin)), 0.19, 0.05, 12, 5)
	k2.tube(M["steel"], Vector3(0.0, 0.0, shin), Vector3(0.0, 0.0, LEG_B - 0.5), 0.17, 0.09, 4)
	k2.tube(M["hot"], Vector3(0.0, 0.0, LEG_B - 0.5), Vector3(0.0, 0.0, LEG_B), 0.09, 0.0, 4)
	k2.commit(lo_t, "LegLower")
	for i in 6:
		var u_node := up_t if i == 0 else up_t.duplicate() as Node3D
		var l_node := lo_t if i == 0 else lo_t.duplicate() as Node3D
		_rig.add_child(u_node)
		_rig.add_child(l_node)
		_leg_up.append(u_node)
		_leg_lo.append(l_node)

func _build_arms() -> void:
	var k0 = _kit()
	for i in 2: # shoulder turrets on the smokebox
		var sp: Vector3 = SHOULDER[i]
		k0.tube(M["iron"], sp - Vector3(0.0, 0.55, 0.0), sp + Vector3(0.0, 0.05, 0.0), 0.42, 0.34, 12)
		k0.ring(M["brass"], Transform3D(Basis.IDENTITY, sp - Vector3(0.0, 0.1, 0.0)), 0.38, 0.04, 12, 4)
	k0.commit(_body, "Shoulders")
	for i in 2:
		var up := Node3D.new()
		var k = _kit()
		k.ball(M["iron"], Vector3.ZERO, 0.36, 12, 8)
		_girder(k, M["iron"], ARM_A, 0.3, 0.38, 0.24, 0.3)
		for s in [-1.0, 1.0]:
			k.tube(M["black"], Vector3(s * 0.22, 0.2, 0.3), Vector3(s * 0.2, 0.18, ARM_A * 0.5), 0.07, -1.0, 8)
			k.tube(M["steel"], Vector3(s * 0.2, 0.18, ARM_A * 0.5), Vector3(s * 0.16, 0.14, ARM_A - 0.3), 0.035, -1.0, 6)
			k.box(M["cyan"], Vector3(s * 0.158, -0.02, ARM_A * 0.5), Vector3(0.012, 0.04, ARM_A - 1.2))
		k.tube(M["iron"], Vector3(-0.22, 0.0, ARM_A), Vector3(0.22, 0.0, ARM_A), 0.24, -1.0, 12)
		k.tube(M["brass"], Vector3(-0.25, 0.0, ARM_A), Vector3(0.25, 0.0, ARM_A), 0.12, -1.0, 10)
		k.commit(up, "ArmUpper")
		var lo := Node3D.new()
		var k2 = _kit()
		_girder(k2, M["iron"], ARM_B - 0.25, 0.26, 0.32, 0.2, 0.24)
		k2.bevel_box(M["red"], Vector3(0.0, 0.2, ARM_B * 0.4), Vector3(0.34, 0.1, ARM_B * 0.5), 0.04)
		k2.box(M["magenta"], Vector3(0.0, 0.255, ARM_B * 0.4), Vector3(0.05, 0.012, ARM_B * 0.42))
		k2.cable(M["dark"], Vector3(0.12, -0.16, 0.2), Vector3(0.1, -0.12, ARM_B - 0.4), 0.2, 0.03, 8)
		k2.commit(lo, "ArmLower")
		# Claw: wrist block, knuckle ring and four hooked fingers that open and clench.
		var hand := Node3D.new()
		var k3 = _kit()
		k3.prism(M["iron"], Kit.ngon(0.3, 8), Transform3D.IDENTITY, -0.25, 0.3)
		k3.ring(M["brass"], Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, 0.3)), 0.3, 0.05, 14, 5)
		k3.ball(M["hot"], Vector3(0.0, 0.0, 0.3), 0.14, 8, 6, Vector3(1.0, 1.0, 0.5))
		k3.commit(hand, "Palm")
		var fl: Array[Node3D] = []
		for f in 4:
			var ang := TAU * float(f) / 4.0 + PI * 0.25
			var fn := Node3D.new()
			# Finger frame: +Y points away from the palm axis, +Z along the forearm.
			var out := Vector3(cos(ang), sin(ang), 0.0)
			fn.transform = Transform3D(Basis(out.cross(Vector3(0.0, 0.0, 1.0)).normalized(), out, Vector3(0.0, 0.0, 1.0)), out * 0.26 + Vector3(0.0, 0.0, 0.28))
			var holder := Node3D.new()
			fn.add_child(holder)
			var kf = _kit()
			kf.tube(M["brass"], Vector3(-0.1, 0.0, 0.0), Vector3(0.1, 0.0, 0.0), 0.1, -1.0, 8)
			kf.beam(M["iron"], Vector3.ZERO, Vector3(0.0, 0.34, 0.62), 0.15, 0.17, 0.03)
			kf.tube(M["brass"], Vector3(-0.09, 0.34, 0.62), Vector3(0.09, 0.34, 0.62), 0.09, -1.0, 8)
			kf.beam(M["iron"], Vector3(0.0, 0.34, 0.62), Vector3(0.0, 0.2, 1.22), 0.12, 0.14, 0.025)
			kf.tube(M["steel"], Vector3(0.0, 0.2, 1.22), Vector3(0.0, -0.06, 1.6), 0.075, 0.035, 4)
			kf.tube(M["hot"], Vector3(0.0, -0.06, 1.6), Vector3(0.0, -0.2, 1.78), 0.035, 0.0, 4)
			kf.commit(holder, "Finger")
			hand.add_child(fn)
			fl.append(holder)
		_rig.add_child(up)
		_rig.add_child(lo)
		_rig.add_child(hand)
		_arm_up.append(up)
		_arm_lo.append(lo)
		_hands.append(hand)
		_fingers.append(fl)

## Solid hull the player cannot walk through. A child of this blade target, so the blade treats it as the boss, not a wall.
func _build_hull() -> void:
	_hull = AnimatableBody3D.new()
	_hull.name = "HullBody"
	_hull.sync_to_physics = false
	_rig.add_child(_hull)
	for d in [[Vector3(0.0, 2.3, -0.3), Vector3(3.3, 4.2, 9.0)], [Vector3(0.0, 0.9, 4.85), Vector3(3.0, 1.6, 1.5)]]:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = d[1]
		cs.shape = sh
		cs.position = d[0]
		_hull.add_child(cs)
		_hull_shapes.append(cs)

# ---------------------------------------------------------------- lights, particles, telegraph, sound

func _light(parent: Node3D, pos: Vector3, col: Color, rng: float, shadows: bool = false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 0.0
	l.omni_range = rng * model_scale
	l.omni_attenuation = 1.4
	l.shadow_enabled = shadows
	l.light_volumetric_fog_energy = 0.35 # keeps the haze from turning the whole shed orange
	l.position = pos
	parent.add_child(l)
	return l

func _ramp(cols: Array) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, cols[0])
	g.set_color(1, cols[cols.size() - 1])
	for i in range(1, cols.size() - 1):
		g.add_point(float(i) / float(cols.size() - 1), cols[i])
	return g

func _curve(a: float, b: float, c: float) -> Curve:
	var cv := Curve.new()
	cv.add_point(Vector2(0.0, a))
	cv.add_point(Vector2(0.5, b))
	cv.add_point(Vector2(1.0, c))
	return cv

func _emitter(parent: Node3D, pos: Vector3, amount: int, life: float, dir: Vector3, spread: float, v0: float, v1: float, size: float, ramp: Gradient, additive: bool, grav: Vector3 = Vector3.ZERO, grow: Curve = null, streak: bool = false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = v0
	p.initial_velocity_max = v1
	p.gravity = grav
	p.color_ramp = ramp
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	if grow != null:
		p.scale_amount_curve = grow
	var qm := QuadMesh.new()
	qm.size = Vector2(size * 0.18, size) if streak else Vector2(size, size)
	qm.material = Mats.sprite(additive, streak)
	p.mesh = qm
	if streak:
		p.particle_flag_align_y = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = pos
	parent.add_child(p)
	return p

func _build_fx() -> void:
	var top_y := BOILER_Y + BOILER_R
	var fire_ramp := _ramp([Color(1.0, 0.9, 0.55, 0.9), Color(1.0, 0.45, 0.08, 0.8), Color(0.7, 0.1, 0.02, 0.0)])
	var breath_ramp := _ramp([Color(2.4, 1.7, 0.7, 0.9), Color(2.0, 0.75, 0.12, 0.75), Color(1.1, 0.16, 0.02, 0.45), Color(0.25, 0.03, 0.0, 0.0)])
	var smoke_ramp := _ramp([Color(0.25, 0.12, 0.06, 0.0), Color(0.07, 0.065, 0.06, 0.55), Color(0.05, 0.05, 0.05, 0.0)])
	var steam_ramp := _ramp([Color(0.9, 0.9, 0.92, 0.0), Color(0.85, 0.85, 0.88, 0.3), Color(0.8, 0.8, 0.85, 0.0)])
	var spark_ramp := _ramp([Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.55, 0.12, 1.0), Color(0.9, 0.2, 0.02, 0.0)])
	_p_stack_fire = _emitter(_body, Vector3(0.0, top_y + 2.1, 2.75), 34, 0.7, Vector3.UP, 14.0, 1.6, 3.4, 0.75, fire_ramp, true, Vector3(0.0, 1.5, 0.0), _curve(0.6, 1.0, 0.2))
	_p_rage_fire = _emitter(_body, Vector3(0.0, top_y + 2.1, 2.75), 40, 0.9, Vector3.UP, 20.0, 3.0, 6.0, 1.1, fire_ramp, true, Vector3(0.0, 2.0, 0.0), _curve(0.6, 1.0, 0.15))
	_p_rage_fire.emitting = false
	_p_stack_smoke = _emitter(_body, Vector3(0.0, top_y + 2.4, 2.75), 46, 3.6, Vector3(0.0, 1.0, -0.25), 12.0, 1.6, 2.6, 1.9, smoke_ramp, false, Vector3(0.0, 0.5, 0.0), _curve(0.4, 1.0, 1.7))
	for s in [-1.0, 1.0]:
		_emitter(_body, Vector3(s * 0.36, top_y + 0.98, -1.2), 10, 0.45, Vector3.UP, 12.0, 1.0, 2.0, 0.3, fire_ramp, true, Vector3.ZERO, _curve(0.7, 1.0, 0.2))
	_p_breach.append(_emitter(_body, _shell(1.0, 14.0, 1.55, 0.1), 26, 0.6, Vector3(0.8, 0.7, 0.0), 30.0, 0.8, 2.2, 0.6, fire_ramp, true, Vector3(0.0, 3.0, 0.0), _curve(0.7, 1.0, 0.1)))
	_p_breach.append(_emitter(_body, _shell(-1.0, 34.0, 0.25, 0.1), 16, 0.55, Vector3(-0.7, 0.8, 0.0), 30.0, 0.7, 1.8, 0.45, fire_ramp, true, Vector3(0.0, 3.0, 0.0), _curve(0.7, 1.0, 0.1)))
	for s in [-1.0, 1.0]:
		var st := _emitter(_body, Vector3(s * 1.95, 0.9, 3.9), 16, 1.2, Vector3(s, 0.15, 0.3), 16.0, 1.5, 3.2, 1.0, steam_ramp, false, Vector3(0.0, 0.8, 0.0), _curve(0.3, 1.0, 1.8))
		_p_steam.append(st)
		var ws := _emitter(_body, Vector3(s * 1.22, 0.06, -1.0), 40, 0.45, Vector3(0.0, 0.5, -1.0), 28.0, 4.0, 11.0, 0.3, spark_ramp, true, Vector3(0.0, -14.0, 0.0), null, true)
		ws.emitting = false
		_p_wheel.append(ws)
	_p_breath = _emitter(_body, MOUTH + Vector3(0.0, 0.1, 0.1), 240, 0.8, Vector3(0.0, -0.1, 1.0), breath_half_angle_deg * 0.8, breath_range / 0.9, breath_range / 0.62, 1.25, breath_ramp, true, Vector3(0.0, 1.2, 0.0), _curve(0.3, 1.0, 1.6))
	_p_breath.emitting = false
	_mouth_light = _light(_body, MOUTH + Vector3(0.0, 0.0, 0.7), Color(1.0, 0.45, 0.12), 11.0, light_shadows)
	_eye_light = _light(_body, Vector3(0.0, BOILER_Y + 0.4, 5.4), Color(1.0, 0.1, 0.05), 5.0)
	_breach_light = _light(_body, _shell(1.0, 14.0, 1.55, 0.7), Color(1.0, 0.4, 0.1), 6.0)
	_stack_light = _light(_body, Vector3(0.0, top_y + 2.7, 2.75), Color(1.0, 0.5, 0.15), 8.0)
	_tele_ring = Mats.tele_ring(Color(1.0, 0.36, 0.08))
	_tele_lane = Mats.tele_lane(Color(1.0, 0.28, 0.06))
	_tele = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	_tele.mesh = pm
	_tele.top_level = true
	_tele.visible = false
	_tele.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tele)
	_audio = AudioStreamPlayer3D.new()
	_audio.unit_size = 22.0
	_audio.max_distance = 90.0
	_audio.position = Vector3(0.0, 3.0, 3.0)
	_rig.add_child(_audio)
	# Open leg socket after a Leg Shot: a spray of sparks and a jet of steam from the torn hip, lit from inside.
	_p_socket = _emitter(_body, HIP[0], 44, 0.5, Vector3(-1.0, 0.4, 0.2), 38.0, 3.0, 8.0, 0.26, spark_ramp, true, Vector3(0.0, -12.0, 0.0), null, true)
	_p_socket.emitting = false
	_p_socket_steam = _emitter(_body, HIP[0], 22, 1.1, Vector3(-1.0, 0.6, 0.0), 22.0, 2.0, 4.0, 1.1, steam_ramp, false, Vector3(0.0, 1.2, 0.0), _curve(0.3, 1.0, 1.9))
	_p_socket_steam.emitting = false
	_socket_light = _light(_body, HIP[0], Color(1.0, 0.42, 0.1), 5.0)
	# Overheat: embers boil off the whole boiler while enraged.
	var ember_ramp := _ramp([Color(1.0, 0.85, 0.4, 0.0), Color(1.0, 0.45, 0.08, 1.0), Color(0.8, 0.12, 0.02, 0.0)])
	_p_embers = _emitter(_body, Vector3(0.0, BOILER_Y, 0.6), 70, 1.6, Vector3.UP, 60.0, 0.6, 2.2, 0.16, ember_ramp, true, Vector3(0.0, 1.6, 0.0), _curve(1.0, 0.8, 0.0))
	_p_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_p_embers.emission_box_extents = Vector3(1.6, 1.4, 4.2)
	_p_embers.emitting = false
	_build_daze_ring(spark_ramp)
	_build_stun_stars()

## Stunned cue: a ring of white-hot rivets and sparks circling over the skull.
func _build_daze_ring(spark_ramp: Gradient) -> void:
	_daze_ring = Node3D.new()
	_daze_ring.name = "DazeRing"
	_daze_ring.position = Vector3(0.0, BOILER_Y + 1.85, 4.35)
	_daze_ring.visible = false
	_body.add_child(_daze_ring)
	var k = _kit()
	for i in 6:
		var a := TAU * float(i) / 6.0
		var p := Vector3(cos(a) * 0.95, sin(a * 2.0) * 0.08, sin(a) * 0.95)
		k.ball(M["hot"], p, 0.11, 10, 6)
		k.ring(M["brass"], Transform3D(Basis(Vector3.UP, a), p), 0.15, 0.025, 10, 4)
	k.ring(M["hot"], Transform3D.IDENTITY, 0.95, 0.012, 32, 3)
	k.commit(_daze_ring, "DazeRivets")
	for s in [-1.0, 1.0]:
		var e := _emitter(_daze_ring, Vector3(s * 0.95, 0.0, 0.0), 26, 0.4, Vector3.UP, 30.0, 0.2, 0.8, 0.14, spark_ramp, true, Vector3(0.0, -2.0, 0.0), null, true)
		e.emitting = true
	var dl := OmniLight3D.new()
	dl.light_color = Color(1.0, 0.6, 0.25)
	dl.light_energy = 1.6
	dl.omni_range = 3.5 * model_scale
	_daze_ring.add_child(dl)

## Circling yellow stun stars (the Hivemind car's star mesh), sized for the engine and shown whenever it is dazed.
func _build_stun_stars() -> void:
	var hive: Script = load("res://scripts/hivemind_enemy.gd") if ResourceLoader.exists("res://scripts/hivemind_enemy.gd") else null
	if hive == null:
		return
	if hive.get("_star_mesh") == null:
		hive.call("_make_star")
	var mesh := hive.get("_star_mesh") as Mesh
	if mesh == null:
		return
	_stun_stars = Node3D.new()
	_stun_stars.name = "StunStars"
	_stun_stars.position = Vector3(0.0, BOILER_Y + 3.0, 4.2)
	_stun_stars.visible = false
	_body.add_child(_stun_stars)
	for i in 5:
		var a := TAU * float(i) / 5.0
		var star := MeshInstance3D.new()
		star.mesh = mesh
		star.material_override = hive.get("_star_mat") as Material
		star.position = Vector3(cos(a) * 1.5, sin(a * 2.0) * 0.12, sin(a) * 1.5)
		star.rotation.y = -a + PI * 0.5
		star.scale = Vector3.ONE * 3.2
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stun_stars.add_child(star)

func _burst(pos: Vector3, amount: int, speed: float, sparks: bool = true) -> void:
	var ramp := _ramp([Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.5, 0.1, 1.0), Color(0.8, 0.15, 0.02, 0.0)]) if sparks \
		else _ramp([Color(0.5, 0.45, 0.4, 0.0), Color(0.35, 0.32, 0.3, 0.5), Color(0.3, 0.28, 0.27, 0.0)])
	var p := _emitter(self, Vector3.ZERO, amount, 0.7 if sparks else 1.4, Vector3.UP, 75.0, speed * 0.3, speed, 0.34 if sparks else 1.6, ramp, sparks,
		Vector3(0.0, -13.0, 0.0) if sparks else Vector3(0.0, 0.6, 0.0), null if sparks else _curve(0.4, 1.0, 1.6), sparks)
	p.top_level = true
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(2.2).timeout.connect(p.queue_free)

func _flash_light(pos: Vector3, energy: float, rng: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.6, 0.25)
	l.light_energy = energy
	l.omni_range = rng
	l.top_level = true
	add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.3)
	tw.tween_callback(l.queue_free)

func _make_tone(f0: float, f1: float, dur: float, noise: float, harm: float = 0.15) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f0 + f1 * 3.0)
	for i in n:
		var u := float(i) / float(n)
		phase += TAU * lerpf(f0, f1, u * u) / rate
		var env := minf(u * 10.0, 1.0) * pow(1.0 - u, 0.6)
		var v := (sin(phase) * 0.55 + sin(phase * 1.5) * harm + sin(phase * 2.02) * harm + rng.randf_range(-0.5, 0.5) * noise) * env * 0.6
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

func _sfx(kind: String) -> void:
	if _audio == null or DisplayServer.get_name() == "headless":
		return
	if _snd.is_empty():
		_snd["whistle"] = _make_tone(620.0, 900.0, 1.5, 0.12, 0.35) # shrieking steam whistle
		_snd["hiss"] = _make_tone(900.0, 120.0, 0.7, 1.0, 0.0)
		_snd["slam"] = _make_tone(110.0, 38.0, 0.55, 0.7, 0.3)
		_snd["roar"] = _make_tone(70.0, 150.0, 1.6, 0.8, 0.4)
	_audio.stream = _snd[kind]
	_audio.volume_db = sound_volume_db + (4.0 if kind == "slam" else 0.0)
	_audio.pitch_scale = randf_range(0.94, 1.06)
	_audio.play()

# ---------------------------------------------------------------- helpers

func _player_ok() -> bool:
	return player != null and is_instance_valid(player) and bool(player.get("controls_enabled"))

func _flat_to_player() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.ZERO
	var p := player.global_position - global_position
	p.y = 0.0
	return p

func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _forward() -> Vector3:
	return Vector3(sin(rotation.y), 0.0, cos(rotation.y))

func _turn_to(dir: Vector3, delta: float, speed: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var want := atan2(dir.x, dir.z)
	var diff := wrapf(want - rotation.y, -PI, PI)
	rotation.y += clampf(diff, -speed * delta, speed * delta)

func _clamp_pos() -> void:
	position.x = clampf(position.x, -bounds_x, bounds_x)
	position.z = clampf(position.z, bounds_z_min, bounds_z_max)

func _windup() -> float:
	return maxf(windup_time * _wind * _tele_k(ATK_KEYS[_atk]) / _rage_speed(), 0.2)

func _set_glow(v: float) -> void:
	for m in _glow_mats:
		m.set_shader_parameter("glow", maxf(v, 0.0))

## Eyes, furnace and smoke follow _awake (0 asleep, 1 awake) and the enrage state.
func _apply_awake() -> void:
	var hot := 1.35 if is_enraged else 1.0
	var dazed := 1.0 - _daze * (0.55 + 0.45 * signf(sin(_clock * 17.0))) * 0.8 # stunned: the eyes gutter
	_eye_mat.emission_energy_multiplier = 6.5 * _awake * hot * dazed
	_fire_mat.set_shader_parameter("power", _fire_power)
	if _p_stack_fire != null:
		_p_stack_fire.emitting = _awake > 0.5
		_p_rage_fire.emitting = _awake > 0.5 and is_enraged and alive
		_p_embers.emitting = _awake > 0.5 and is_enraged and alive
		for p in _p_breach:
			p.emitting = _awake > 0.5
		for p in _p_steam:
			p.emitting = _awake > 0.5 and alive

# ---------------------------------------------------------------- rig pose (IK)

func _aim(node: Node3D, from: Vector3, to: Vector3, up: Vector3) -> void:
	var z := to - from
	if z.length_squared() < 0.000001:
		return
	z = z.normalized()
	var x := up.cross(z)
	if x.length_squared() < 0.0001:
		x = Vector3.RIGHT.cross(z)
	x = x.normalized()
	node.transform = Transform3D(Basis(x, z.cross(x), z), from)

## Two-bone IK in rig space: returns the joint and the reachable end point.
func _solve(root: Vector3, target: Vector3, a: float, b: float, pole: Vector3) -> Array[Vector3]:
	var d := target - root
	var raw := d.length()
	var dir := d / raw if raw > 0.001 else Vector3.DOWN
	var dist := clampf(raw, absf(a - b) + 0.05, a + b - 0.02)
	var cos_a := clampf((a * a + dist * dist - b * b) / (2.0 * a * dist), -1.0, 1.0)
	var perp := pole - dir * pole.dot(dir)
	if perp.length_squared() < 0.0001:
		perp = Vector3.UP - dir * dir.y
	perp = perp.normalized()
	return [root + dir * (a * cos_a) + perp * (a * sqrt(maxf(1.0 - cos_a * cos_a, 0.0))), root + dir * dist]

func _pose(delta: float) -> void:
	var bob := sin(_clock * 2.1) * 0.05 * _awake
	_body.position = Vector3(0.0, _ride + bob - _impact_kick * 0.22, 0.0)
	_body.rotation.x = sin(_clock * 1.3) * 0.012 * _awake + _slump_pitch + _impact_kick * 0.035
	if alive:
		_body.rotation.z = sin(_clock * 0.9) * 0.014 * _awake + _slump_roll + sin(_clock * 9.0) * 0.012 * _daze
	_jaw_open = lerpf(_jaw_open, _jaw_target + (sin(_clock * 5.0) * 0.03 * _awake if alive else 0.0), clampf(9.0 * delta, 0.0, 1.0)) if delta > 0.0 else _jaw_target
	_jaw.rotation.x = _jaw_open
	# Wheels and rods.
	for w in _wheels:
		w.rotation.x = _wheel_ang
	for i in _rods.size():
		_rods[i].position.y = 0.8 - cos(_wheel_ang) * 0.4
		_rods[i].position.z = 0.3 - sin(_wheel_ang) * 0.4
	# Legs.
	var bx := _body.transform
	for i in 6:
		_leg_up[i].visible = not _leg_gone[i]
		_leg_lo[i].visible = not _leg_gone[i]
		if _leg_gone[i]:
			continue
		var side := -1.0 if i % 2 == 0 else 1.0
		var hip := bx * HIP[i]
		var foot := _rig.to_local(_foot_w[i])
		foot = foot.lerp(TUCK[i] + Vector3(0.0, _ride, 0.0), _tuck)
		var pole := Vector3(side * 0.55, 1.0, 0.0)
		var sol := _solve(hip, foot, LEG_A, LEG_B, pole)
		var outv := Vector3(side, 0.3, 0.0)
		_aim(_leg_up[i], hip, sol[0], pole)
		_aim(_leg_lo[i], sol[0], sol[1], outv + Vector3(0.0, 0.6, 0.0))
	# Arms and claws.
	for i in 2:
		var side2 := -1.0 if i == 0 else 1.0
		_hand_l[i] = _hand_l[i].lerp(_hand_goal[i], clampf(7.0 * delta, 0.0, 1.0)) if delta > 0.0 else _hand_goal[i]
		_grip[i] = lerpf(_grip[i], _grip_goal[i], clampf(10.0 * delta, 0.0, 1.0)) if delta > 0.0 else _grip_goal[i]
		var sh := bx * SHOULDER[i]
		var sway := Vector3(sin(_clock * 1.1 + float(i) * 2.0) * 0.2, cos(_clock * 0.8 + float(i)) * 0.22, 0.0) * _awake if alive and state != State.ACT else Vector3.ZERO
		var pole2 := Vector3(side2 * 0.9, 1.0, -0.2)
		var sol2 := _solve(sh, _hand_l[i] + sway, ARM_A, ARM_B, pole2)
		_aim(_arm_up[i], sh, sol2[0], pole2)
		_aim(_arm_lo[i], sol2[0], sol2[1], pole2)
		# The claw hangs off the wrist, pointing mostly down (or straight at a slam target).
		var fwd := (sol2[1] - sol2[0]).normalized()
		var point := (fwd * 0.45 + Vector3(0.0, -1.0, 0.25)).normalized()
		_aim(_hands[i], sol2[1] - point * 0.05, sol2[1] + point, Vector3(0.0, 0.0, 1.0))
		for f in (_fingers[i] as Array):
			(f as Node3D).rotation.x = lerpf(0.75, -0.25, _grip[i]) * -1.0

func _hand_world(i: int) -> Vector3:
	return _rig.to_global(_hand_l[i])

# ---------------------------------------------------------------- gait

func _update_gait(delta: float) -> void:
	if _tuck > 0.6:
		for i in 6:
			_foot_w[i] = _clamp_limb(_rig.to_global(HOME[i]))
			_step_t[i] = -1.0
		return
	var lead := _vel * 0.22
	var busy := [false, false] # tripod A = legs 0, 3, 4; tripod B = legs 1, 2, 5
	for i in 6:
		if _step_t[i] >= 0.0:
			busy[_tripod(i)] = true
	for i in 6:
		if _leg_hold[i]:
			continue
		var home := _clamp_limb(_rig.to_global(HOME[i]))
		home.y = global_position.y
		if _step_t[i] >= 0.0:
			_step_t[i] += delta / 0.2
			var u := minf(_step_t[i], 1.0)
			var e := u * u * (3.0 - 2.0 * u)
			_foot_w[i] = _step_from[i].lerp(_step_to[i], e) + Vector3(0.0, sin(u * PI) * 0.9 * model_scale, 0.0)
			if u >= 1.0:
				_step_t[i] = -1.0
				_foot_w[i] = _step_to[i]
				_footfall(_foot_w[i])
		elif not busy[1 - _tripod(i)] and _flat_dist(_foot_w[i], home + lead) > 1.15 * model_scale:
			_step_from[i] = _foot_w[i]
			_step_to[i] = _clamp_limb(home + lead)
			_step_t[i] = 0.0
			busy[_tripod(i)] = true

func _clamp_limb(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, limb_rect.position.x, limb_rect.end.x), p.y, clampf(p.z, limb_rect.position.y, limb_rect.end.y))

func _tripod(i: int) -> int:
	return 0 if (i == 0 or i == 3 or i == 4) else 1

func _footfall(at: Vector3) -> void:
	_burst(at + Vector3(0.0, 0.08, 0.0), 10, 4.5)

# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	_clock += delta
	_update_hazards(delta)
	_vel = (global_position - _last_pos) / maxf(delta, 0.0001)
	_last_pos = global_position
	if not alive:
		_update_dead(delta)
		_pose(delta)
		return
	_t += delta
	_impact_kick = move_toward(_impact_kick, 0.0, delta * 3.2)
	if _stun_stars != null: # standing rule: anything stunned shows the Hivemind car's circling yellow stars
		_stun_stars.visible = _daze > 0.05
		_stun_stars.rotate_y(delta * 3.4)
	if _daze_ring != null:
		_daze_ring.visible = _daze > 0.05
		_daze_ring.rotate_y(delta * 4.2)
		_daze_ring.scale = Vector3.ONE * clampf(_daze * 1.25, 0.01, 1.0)
	# Overheated plates glow and pulse red-hot (attack wind-ups and hit flashes drive the glow above this floor).
	_heat = move_toward(_heat, 1.0 if is_enraged else 0.0, delta * 0.8)
	if _heat > 0.0 and state != State.WINDUP and (_flash_tween == null or not _flash_tween.is_valid()):
		_set_glow(_heat * (0.1 + 0.06 * sin(_clock * 5.5)))
	var flick := 0.85 + 0.15 * sin(_clock * 23.0) * sin(_clock * 7.3)
	_mouth_light.light_energy = (0.6 + 0.75 * _fire_power) * flick
	_eye_light.light_energy = 2.2 * _awake
	_breach_light.light_energy = 2.4 * _awake * flick * (1.5 if is_enraged else 1.0)
	_stack_light.light_energy = 2.0 * _awake * flick
	_wheel_ang += delta * (_charge_v / 0.8 if state == State.ACT and _atk == Atk.CHARGE else 1.6 * _awake)
	var to_p := _flat_to_player()
	if cinematic_hold:
		_update_cinematic(delta)
		_apply_awake()
		_update_gait(delta)
		_pose(delta)
		return
	if _rage_pending and not ((state == State.WINDUP or state == State.ACT) and _atk == Atk.LEGSHOT):
		_rage_pending = false
		_rage_cut = true
		_abort_attack()
		cinematic_begin(false)
		rage_started.emit()
		return
	if not (state == State.ACT and _atk == Atk.LEGSHOT) and state != State.WINDUP and state != State.STUN:
		var k := clampf(6.0 * delta, 0.0, 1.0)
		_slump_pitch = lerpf(_slump_pitch, 0.0, k)
		_slump_roll = lerpf(_slump_roll, 0.0, k)
		_daze = move_toward(_daze, 0.0, delta * 3.0)
	match state:
		State.SLEEP:
			_fire_power = 0.45 + 0.1 * sin(_clock * 1.7)
			if _player_ok() and to_p.length() < wake_distance:
				_wake()
		State.INTRO:
			_update_intro(delta)
		State.PACE:
			_update_pace(delta, to_p)
		State.WINDUP:
			_update_windup(delta, to_p)
		State.ACT:
			_update_act(delta, to_p)
		State.RECOVER:
			_tuck = move_toward(_tuck, 0.0, delta * 2.5)
			_ride = move_toward(_ride, 0.45, delta * 1.2)
			_jaw_target = 0.16
			_fire_power = lerpf(_fire_power, 2.0, clampf(3.0 * delta, 0.0, 1.0))
			if _t >= recover_time / _rage_speed():
				_enter_pace()
		State.STUN:
			_update_stun(delta)
	_apply_awake()
	_update_gait(delta)
	_pose(delta)

# ---------------------------------------------------------------- cutscene hooks and stun (Dec 20)

## The car's cutscene takes over: the state machine waits. tucked = legs folded, riding the rails on its wheels.
func cinematic_begin(tucked: bool = false) -> void:
	cinematic_hold = true
	cinematic_tucked = tucked
	cinematic_roar = false
	cinematic_sparks = false
	if tucked:
		_tuck = 1.0
		_ride = 0.0

func _update_cinematic(delta: float) -> void:
	_awake = move_toward(_awake, 1.0, delta * 3.0)
	_tuck = move_toward(_tuck, 1.0 if cinematic_tucked else 0.0, delta * 1.5)
	_ride = move_toward(_ride, 0.0 if cinematic_tucked else 0.45, delta * 0.8)
	_jaw_target = 0.74 if cinematic_roar else 0.14
	_fire_power = lerpf(_fire_power, 4.6 if cinematic_roar else 2.3, clampf(4.0 * delta, 0.0, 1.0))
	_wheel_ang += delta * _vel.length() / 0.8
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_hand_goal[i] = Vector3(side * 4.6, 5.2, 4.2) if cinematic_roar else (HAND_SLEEP[i] if cinematic_tucked else HAND_IDLE[i])
		_grip_goal[i] = 0.0 if cinematic_roar else 0.3
	for p in _p_wheel:
		p.direction = global_basis * Vector3(0.0, 0.5, 1.0)
		p.emitting = cinematic_sparks

## The cutscene is over (or was skipped): on its legs, awake and fighting. After the rupture cutscene it overheats here.
func cinematic_end() -> void:
	if not cinematic_hold:
		return
	cinematic_hold = false
	cinematic_roar = false
	cinematic_sparks = false
	for p in _p_wheel:
		p.emitting = false
	if not alive:
		return
	_awake = 1.0
	_tuck = 0.0
	_ride = 0.45
	_hit_done = false
	if _rage_cut:
		_rage_cut = false
		_enter_rage()
	_enter_pace()

func _enter_rage() -> void:
	if is_enraged:
		return
	is_enraged = true
	_sfx("whistle")
	for s in [1.0, -1.0]:
		_burst(_body.to_global(_shell(s, 20.0, 1.0, 0.4)), 50, 9.0)
	enraged.emit()

## Drops whatever move is running (not the Leg Shot cycle, which has its own collapse) so a stun or cutscene can take over.
func _abort_attack() -> void:
	var charging := state == State.ACT and _atk == Atk.CHARGE
	_tele.visible = false
	_set_glow(0.0)
	_p_breath.emitting = false
	for p in _p_wheel:
		p.emitting = false
	if _fx != null:
		_fx.stop_all()
	_chain_left = 0
	_charge_v = 0.0
	_impact_done = false
	if charging:
		_eject_player()
	_set_hull(true)
	for i in 6:
		_leg_hold[i] = false
	for i in 2:
		_hand_goal[i] = HAND_IDLE[i]
		_grip_goal[i] = 0.3

## Environment stun (steam valve blast, coal hopper): it sags dazed under circling stars for `duration` seconds, then fights
## on. Returns false when it cannot be stunned right now (asleep, dead, in a cutscene, or already collapsed by a Leg Shot).
func stun(duration: float) -> bool:
	if not alive or cinematic_hold or state == State.SLEEP or state == State.INTRO or duration <= 0.0:
		return false
	if (state == State.WINDUP or state == State.ACT) and _atk == Atk.LEGSHOT:
		return false
	if state == State.STUN:
		_stun_time = maxf(_stun_time, _t + duration)
		return true
	_abort_attack()
	state = State.STUN
	_t = 0.0
	_stun_time = duration
	_sfx("hiss")
	return true

func _update_stun(delta: float) -> void:
	var d := minf(clampf(_t / 0.3, 0.0, 1.0), clampf((_stun_time - _t) / 0.45, 0.0, 1.0))
	_tuck = move_toward(_tuck, 0.0, delta * 2.5)
	_ride = lerpf(0.45, 0.02, d)
	_slump_pitch = 0.08 * d
	_slump_roll = 0.05 * d * sin(_clock * 2.3)
	_daze = d
	_jaw_target = lerpf(0.16, 0.6, d)
	_fire_power = lerpf(_fire_power, lerpf(2.0, 0.8, d), clampf(4.0 * delta, 0.0, 1.0))
	for a in 2:
		var sa := -1.0 if a == 0 else 1.0
		_hand_goal[a] = HAND_IDLE[a].lerp(Vector3(sa * 2.9, 0.55, 6.0), d)
		_grip_goal[a] = lerpf(0.3, 0.0, d)
	if _t >= _stun_time:
		_daze = 0.0
		_slump_pitch = 0.0
		_slump_roll = 0.0
		_enter_pace()

func _wake() -> void:
	if state != State.SLEEP:
		return
	state = State.INTRO
	_t = 0.0
	_sfx("whistle")
	awakened.emit()

## Eyes ignite, it heaves itself up onto its legs, throws the claws wide and roars fire.
func _update_intro(delta: float) -> void:
	_awake = clampf(_t / 0.9, 0.0, 1.0)
	_tuck = clampf(1.0 - (_t - 0.5) / 0.9, 0.0, 1.0)
	_ride = lerpf(0.0, 0.45, clampf((_t - 0.8) / 1.0, 0.0, 1.0))
	var roar := _t > 1.5
	_jaw_target = 0.72 if roar else 0.1
	_fire_power = lerpf(_fire_power, 4.5 if roar else 1.6, clampf(4.0 * delta, 0.0, 1.0))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_hand_goal[i] = Vector3(side * 4.6, 5.2, 4.2) if roar else HAND_IDLE[i]
		_grip_goal[i] = 0.0 if roar else 0.3
	if roar and not _hit_done:
		_hit_done = true
		_sfx("roar")
		_burst(_body.to_global(MOUTH + Vector3(0.0, 0.0, 0.8)), 70, 12.0)
	if _t >= 2.9:
		_hit_done = false
		_enter_pace()

func _enter_pace() -> void:
	state = State.PACE
	_t = 0.0
	_pace_time = randf_range(pace_time_min, pace_time_max) / _rage_speed()
	_strafe = 1.0 if randf() < 0.5 else -1.0
	_tele.visible = false
	_set_engine_tint(Color(1.0, 0.45, 0.12), Color(1.0, 0.1, 0.04))
	_jaw_target = 0.16
	_followup_done = false
	_set_hull(true)
	for i in 6:
		_leg_hold[i] = false
	for i in 2:
		_hand_goal[i] = HAND_IDLE[i]
		_grip_goal[i] = 0.3

func _update_pace(delta: float, to_p: Vector3) -> void:
	_tuck = move_toward(_tuck, 0.0, delta * 2.5)
	_ride = move_toward(_ride, 0.45, delta * 1.2)
	_fire_power = lerpf(_fire_power, 2.0 if not is_enraged else 2.8, clampf(3.0 * delta, 0.0, 1.0))
	_turn_to(to_p, delta, turn_speed)
	var dist := to_p.length()
	var dir := Vector3.ZERO
	if dist > preferred_distance + 1.5:
		dir = to_p.normalized()
	elif dist < preferred_distance - 3.0:
		dir = -to_p.normalized() * 0.6
	if dist > 0.5:
		dir += to_p.normalized().cross(Vector3.UP) * _strafe * 0.35
	if dir.length_squared() > 0.001:
		position += dir.normalized() * move_speed * _rage_speed() * delta
		_clamp_pos()
	if _t >= _pace_time and _player_ok():
		_begin_attack(_choose(to_p), false)

func _choose(to_p: Vector3) -> int:
	var dist := to_p.length()
	var ang := absf(wrapf(atan2(to_p.x, to_p.z) - rotation.y, -PI, PI))
	var a: int = CYCLE[_cycle_i % CYCLE.size()]
	_cycle_i += 1
	if dist < 5.6 * model_scale or (ang > 1.7 and dist < 9.0 * model_scale):
		return Atk.STOMP
	if a == Atk.STOMP:
		a = Atk.CLAW
	if a == Atk.CLAW and (dist > 10.5 * model_scale or ang > 1.0):
		a = Atk.BREATH if ang <= 1.0 else Atk.CHARGE
	if a == Atk.BREATH and (dist > breath_range * 0.95 or ang > 1.2):
		a = Atk.CHARGE
	if a == Atk.LEGSHOT and (dist < 5.0 * model_scale or dist > leg_projectile_range * 0.85 or ang > 1.3):
		a = Atk.BREATH if (dist <= breath_range * 0.95 and ang <= 1.2) else Atk.CHARGE
	if a == Atk.CHARGE and dist < 7.0 * model_scale and ang < 1.0:
		a = Atk.CLAW
	if a == _atk and _cycle_i > 1 and a != Atk.CLAW: # never the same big move twice in a row
		a = Atk.LEGSHOT if (a != Atk.LEGSHOT and dist >= 5.0 * model_scale and ang <= 1.3) else Atk.CLAW
	return a

func _rage_speed() -> float:
	return maxf(cindermaw_enrage_speed_multiplier, 0.1) if is_enraged else 1.0

## Turns toward `dir` at `deg_per_s` degrees per second.
func _track(dir: Vector3, delta: float, deg_per_s: float) -> void:
	_turn_to(dir, delta, deg_to_rad(deg_per_s))

## True while the wind-up should still follow Space Nomad (until track_lock_lead before the strike).
func _tracking(total: float) -> bool:
	return _t < total - track_lock_lead

# ---------------------------------------------------------------- attacks

func _begin_attack(atk: int, chained: bool) -> void:
	_atk = atk
	state = State.WINDUP
	_t = 0.0
	_hit_done = false
	_impact_done = false
	var to_p := _flat_to_player()
	var ppos := player.global_position if _player_ok() else global_position + _forward() * 8.0
	if not chained:
		_chain_left = 1 if is_enraged and (atk == Atk.CLAW or atk == Atk.STOMP) else 0
		attack_started.emit(ATTACK_NAMES[atk], DODGE_TIPS[atk])
	match atk:
		Atk.LEGSHOT:
			_wind = 1.0
			_chain_left = 0
			var lp2 := _rig.to_local(ppos)
			_shot_leg = 1 if lp2.x > 0.0 else 0 # front leg on Space Nomad's side
			_leg_hold[_shot_leg] = true
			_step_t[_shot_leg] = -1.0
			_shot_aim = _leg_aim(ppos)
		Atk.CLAW:
			_wind = 1.0 if not chained else 0.6
			var lp := _rig.to_local(ppos)
			_arm = (1 - _arm) if chained else (1 if lp.x > 0.0 else 0)
			_grip_goal[_arm] = 0.0
			_show_ring(claw_radius, PI)
		Atk.STOMP:
			_wind = 0.95 if not chained else 0.6
			var best := -1
			var bd := 1.0e9
			for i in 6:
				var d := _flat_dist(_rig.to_global(HOME[i]), ppos)
				if d < bd and not (chained and i == _leg):
					bd = d
					best = i
			_leg = best
			_leg_hold[_leg] = true
			_step_t[_leg] = -1.0
			_show_ring(stomp_radius, PI)
		Atk.BREATH:
			_wind = 1.25
			_show_ring(breath_range, deg_to_rad(breath_half_angle_deg))
		Atk.CHARGE:
			_wind = 1.7
			_pick_lane(ppos, true)
			_show_lane()
			_sfx("whistle")
	_track_target(ppos, to_p)
	_telegraph_attack(atk)

## Rail Charge: the track nearest Space Nomad, and (when `pick_dir`) which way down it they are.
func _pick_lane(ppos: Vector3, pick_dir: bool) -> void:
	_charge_lane = lanes[0] if not lanes.is_empty() else position.x
	for lx in lanes:
		if absf(lx - ppos.x) < absf(_charge_lane - ppos.x):
			_charge_lane = lx
	if pick_dir:
		_charge_dir = 1.0 if ppos.z >= global_position.z else -1.0
		if absf(ppos.z - global_position.z) < 3.0:
			_charge_dir = 1.0 if (bounds_z_max - position.z) > (position.z - bounds_z_min) else -1.0

## Leg Shot aim: flat direction from the firing hip to Space Nomad's chest, with the drop that line needs.
func _leg_aim(ppos: Vector3) -> Vector3:
	var hip := _body.to_global(HIP[_shot_leg])
	var d := (ppos + Vector3(0.0, 1.0, 0.0)) - hip
	if d.length_squared() < 0.01:
		return _forward()
	return d.normalized()

func _show_ring(radius: float, half_angle: float) -> void:
	_tele.material_override = _tele_ring
	_tele_ring.set_shader_parameter("half_angle", half_angle)
	_tele_ring.set_shader_parameter("fill", 0.0)
	_tele_ring.set_shader_parameter("fade", 1.0)
	_tele.scale = Vector3(radius, 1.0, radius)
	_tele.visible = false

func _show_lane() -> void:
	var length := (bounds_z_max - bounds_z_min) + 2.0 * NOSE_Z * model_scale + 2.0
	_tele.material_override = _tele_lane
	_tele_lane.set_shader_parameter("fill", 0.0)
	_tele_lane.set_shader_parameter("fade", 1.0)
	_tele_lane.set_shader_parameter("lane_length", length)
	_tele_lane.set_shader_parameter("dir", -_charge_dir)
	_tele.scale = Vector3(charge_lane_half_width, 1.0, length * 0.5)
	_tele.global_transform = Transform3D(Basis.IDENTITY.scaled(_tele.scale), Vector3(_charge_lane, global_position.y + 0.05, (bounds_z_min + bounds_z_max) * 0.5))
	_tele.visible = false

## Claw and stomp targets follow the player for the first part of the wind-up, clamped to what the limb can reach.
func _track_target(ppos: Vector3, _to_p: Vector3) -> void:
	match _atk:
		Atk.CLAW:
			var lp := _rig.to_local(ppos)
			var side := -1.0 if _arm == 0 else 1.0
			var sh: Vector3 = SHOULDER[_arm]
			lp.y = 0.0
			lp.z = maxf(lp.z, 3.2)
			lp.x = clampf(lp.x, -5.5, 5.5) if side * lp.x > -1.5 else -side * 1.5
			var flat := Vector2(lp.x - sh.x, lp.z - sh.z)
			if flat.length() > 4.3:
				flat = flat.normalized() * 4.3
			_target = _rig.to_global(Vector3(sh.x + flat.x, 0.0, sh.z + flat.y))
		Atk.STOMP:
			var home := _rig.to_global(HOME[_leg])
			var off := Vector3(ppos.x - home.x, 0.0, ppos.z - home.z)
			if off.length() > 2.6 * model_scale:
				off = off.normalized() * 2.6 * model_scale
			var cand := _rig.to_local(home + off)
			var side2 := -1.0 if _leg % 2 == 0 else 1.0
			if side2 * cand.x < 2.6: # never under its own hull
				cand.x = side2 * 2.6
			cand.y = 0.0
			_target = _rig.to_global(cand)
	_target = _clamp_limb(_target)
	_target.y = global_position.y

func _update_windup(delta: float, to_p: Vector3) -> void:
	var total := _leg_launch_time() if _atk == Atk.LEGSHOT else _windup()
	var u := clampf(_t / total, 0.0, 1.0)
	var ppos := player.global_position if _player_ok() else _target
	var tracking := _tracking(total) and _player_ok()
	var rate := cindermaw_tracking_turn_rate
	var anim := auto_bind_best_available_animations
	_set_glow(0.25 * u * (0.6 + 0.4 * sin(_t * 26.0)) + _heat * 0.1)
	match _atk:
		Atk.CLAW:
			# The claw rears over Space Nomad and keeps following them until the lock, then hangs a beat and drops.
			if tracking:
				_track(to_p, delta, rate * 0.6)
				_track_target(ppos, to_p)
			_tele.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(claw_radius, 1.0, claw_radius)), _target + Vector3(0.0, 0.05, 0.0))
			_tele_ring.set_shader_parameter("fill", u)
			var above := _rig.to_local(_target)
			var sh: Vector3 = SHOULDER[_arm]
			var cock := smoothstep(0.7, 1.0, u) * 0.7 if anim else 0.0 # last heave upward before the drop
			var arm_side := -1.0 if _arm == 0 else 1.0
			_hand_goal[_arm] = Vector3(lerpf(sh.x, above.x, 0.7), 6.6 + cock + 0.4 * sin(_t * 30.0) * u, lerpf(sh.z, above.z, 0.6) - cock * 0.6)
			_grip_goal[_arm] = 0.0
			_hand_goal[1 - _arm] = HAND_IDLE[1 - _arm] + Vector3(-arm_side * 0.6 * u, -0.4 * u, -0.8 * u)
			_grip_goal[1 - _arm] = 0.9
			_jaw_target = 0.32
			_slump_pitch = lerpf(_slump_pitch, -0.06 * u, clampf(8.0 * delta, 0.0, 1.0))
			_slump_roll = lerpf(_slump_roll, -arm_side * 0.08 * u, clampf(8.0 * delta, 0.0, 1.0))
		Atk.STOMP:
			if tracking:
				_track(to_p, delta, rate * 0.5)
				_track_target(ppos, to_p)
			_tele.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(stomp_radius, 1.0, stomp_radius)), _target + Vector3(0.0, 0.05, 0.0))
			_tele_ring.set_shader_parameter("fill", u)
			var home := _rig.to_global(HOME[_leg])
			var leg_side := -1.0 if _leg % 2 == 0 else 1.0
			var lift := 3.6 + (smoothstep(0.75, 1.0, u) * 0.8 if anim else 0.0)
			var raised := home.lerp(_target, 0.6) + Vector3(0.0, (lift + 0.25 * sin(_t * 32.0) * u) * model_scale * minf(u * 3.0, 1.0), 0.0)
			_foot_w[_leg] = _foot_w[_leg].lerp(raised, clampf(10.0 * delta, 0.0, 1.0))
			_jaw_target = 0.05 # clenched teeth while shifting weight over supporting legs
			_slump_roll = lerpf(_slump_roll, -leg_side * 0.11 * u, clampf(8.0 * delta, 0.0, 1.0))
			_slump_pitch = lerpf(_slump_pitch, 0.05 * u, clampf(8.0 * delta, 0.0, 1.0))
		Atk.BREATH:
			# The furnace swings onto Space Nomad until the lock; the stream itself then turns slowly (breath_turn_speed).
			if tracking:
				_track(to_p, delta, rate)
			_jaw_target = lerpf(0.2, 0.92, u)
			_fire_power = lerpf(_fire_power, 2.0 + 4.0 * u, clampf(6.0 * delta, 0.0, 1.0))
			_slump_pitch = lerpf(_slump_pitch, (-0.11 * smoothstep(0.25, 1.0, u)) if anim else 0.0, clampf(6.0 * delta, 0.0, 1.0)) # rears back wide to draw breath
			_slump_roll = lerpf(_slump_roll, 0.0, clampf(6.0 * delta, 0.0, 1.0))
			for i in 2:
				var b_side := -1.0 if i == 0 else 1.0
				_hand_goal[i] = HAND_IDLE[i].lerp(Vector3(b_side * 4.4, 4.9, 3.8), u)
				_grip_goal[i] = 0.0
			_place_cone()
			_tele_ring.set_shader_parameter("fill", u)
		Atk.CHARGE:
			# Scuttles to stay on Space Nomad's track until the lock, squares up, folds its legs and settles onto the rails.
			if tracking:
				var was := _charge_lane
				_pick_lane(ppos, u < 0.5)
				if absf(_charge_lane - position.x) / maxf(rail_charge_align_speed, 0.1) > total - _t: # can't get there in time
					_charge_lane = was
			position.x = move_toward(position.x, _charge_lane, rail_charge_align_speed * delta)
			_turn_to(Vector3(0.0, 0.0, _charge_dir), delta, 3.2)
			_tuck = clampf((u - 0.45) / 0.35, 0.0, 1.0)
			_ride = lerpf(0.45, 0.0, clampf((u - 0.55) / 0.35, 0.0, 1.0))
			_jaw_target = 0.5
			_slump_pitch = lerpf(_slump_pitch, 0.08 * u, clampf(6.0 * delta, 0.0, 1.0))
			_fire_power = lerpf(_fire_power, 2.0 + 3.0 * u, clampf(6.0 * delta, 0.0, 1.0))
			_tele_lane.set_shader_parameter("fill", u)
			for i in 2:
				_hand_goal[i] = Vector3((-1.0 if i == 0 else 1.0) * 2.4, 3.4, 5.6)
				_grip_goal[i] = 1.0
		Atk.LEGSHOT:
			_update_leg_windup(delta, u, ppos, to_p, tracking)
	if _t >= total:
		_start_act()

## Leg Shot, 0 .. launch: the front leg rears up and coils back, tracking Space Nomad, then thrusts out along the aim.
func _update_leg_windup(delta: float, u: float, ppos: Vector3, to_p: Vector3, tracking: bool) -> void:
	if tracking:
		_track(to_p, delta, cindermaw_tracking_turn_rate)
		_shot_aim = _leg_aim(ppos)
	var hip := _body.to_global(HIP[_shot_leg])
	var side := -1.0 if _shot_leg % 2 == 0 else 1.0
	var flat := Vector3(_shot_aim.x, 0.0, _shot_aim.z).normalized()
	var out := _rig.global_basis * Vector3(side, 0.0, 0.0)
	var s := model_scale
	var thrust := smoothstep(0.78, 0.97, u) if auto_bind_best_available_animations else _step_f(u, 0.85)
	var coil := hip + Vector3(0.0, 2.7 * s, 0.0) - flat * 1.3 * s + out.normalized() * 1.2 * s
	var aimed := hip + _shot_aim * (LEG_A + LEG_B - 0.08) * s
	var goal := coil.lerp(aimed, thrust)
	_foot_w[_shot_leg] = _foot_w[_shot_leg].lerp(goal, clampf((34.0 if thrust > 0.0 else 9.0) * delta, 0.0, 1.0))
	_slump_pitch = lerpf(_slump_pitch, -0.07 * (1.0 - thrust) * minf(u * 3.0, 1.0) + 0.03 * thrust, clampf(8.0 * delta, 0.0, 1.0))
	_slump_roll = lerpf(_slump_roll, side * 0.03 * (1.0 - thrust), clampf(6.0 * delta, 0.0, 1.0))
	_jaw_target = 0.42
	_fire_power = lerpf(_fire_power, 2.0 + 2.5 * u, clampf(6.0 * delta, 0.0, 1.0))
	# The hip piston bleeds steam while it builds pressure.
	_p_socket_steam.position = HIP[_shot_leg]
	_p_socket_steam.direction = Vector3(side, 0.5, 0.0)
	_p_socket_steam.emitting = u > 0.2
	for i in 2:
		_hand_goal[i] = HAND_IDLE[i] + Vector3(0.0, 0.5 * u, -0.6 * u)
		_grip_goal[i] = 0.8

func _step_f(u: float, edge: float) -> float:
	return 1.0 if u >= edge else 0.0

func _leg_launch_time() -> float:
	return maxf(leg_shot_cycle_duration, 0.6) * clampf(leg_shot_launch_ratio * _tele_k("LEGSHOT"), 0.05, 0.6)

func _leg_stun_end() -> float:
	var d := maxf(leg_shot_cycle_duration, 0.6)
	return minf(_leg_launch_time() + d * clampf(leg_stun_duration_ratio, 0.05, 0.8), d * 0.92)

func _place_cone() -> void:
	var m := _body.to_global(Vector3(MOUTH.x, 0.0, MOUTH.z))
	m.y = global_position.y + 0.05
	_tele.global_transform = Transform3D(Basis(Vector3.UP, rotation.y).scaled(Vector3(breath_range, 1.0, breath_range)), m)

func _start_act() -> void:
	state = State.ACT
	_t = 0.0
	_hit_done = false
	_impact_done = false
	_set_engine_tint(Color(1.0, 0.45, 0.12), Color(1.0, 0.1, 0.04))
	_set_glow(0.0)
	match _atk:
		Atk.BREATH:
			_p_breath.emitting = true
			_breath_cd = 0.12
			_sfx("roar")
		Atk.CHARGE:
			_charge_v = 0.0
			rotation.y = 0.0 if _charge_dir > 0.0 else PI
			position.x = _charge_lane
			_set_hull(false)
			for p in _p_wheel:
				p.emitting = true
			_sfx("hiss")
		Atk.LEGSHOT:
			_launch_leg()

func _update_act(delta: float, to_p: Vector3) -> void:
	match _atk:
		Atk.LEGSHOT:
			_update_leg_cycle(delta)
		Atk.CLAW:
			var u := clampf(_t / 0.13, 0.0, 1.0)
			_hand_goal[_arm] = _rig.to_local(_target) + Vector3(0.0, 0.55, 0.0)
			_hand_l[_arm] = _hand_l[_arm].lerp(_hand_goal[_arm], clampf(u * u * 1.2, 0.0, 1.0))
			if u >= 1.0 and not _impact_done:
				_impact_done = true
				_grip_goal[_arm] = 1.0
				_impact(_target, claw_radius, claw_fraction, claw_stagger_knockback)
				_impact_kick = 1.0 # the whole engine lurches down into the blow
				_burst(_target + Vector3(0.0, 0.2, 0.0), 30, 7.0, false)
				_tele.visible = false
			if _t >= 0.75:
				_end_attack()
		Atk.STOMP:
			var u2 := clampf(_t / 0.1, 0.0, 1.0)
			_foot_w[_leg] = _foot_w[_leg].lerp(_target, clampf(u2 * u2 * 1.3, 0.0, 1.0))
			if u2 >= 1.0 and not _impact_done:
				_impact_done = true
				_foot_w[_leg] = _target
				_impact(_target, stomp_radius, stomp_fraction)
				_spawn_wave(_target)
				_tele.visible = false
			if _t >= 0.55:
				_leg_hold[_leg] = false
				_end_attack()
		Atk.BREATH:
			_turn_to(to_p, delta, breath_turn_speed)
			_jaw_target = 0.85
			_fire_power = 6.0
			_place_cone()
			_tele_ring.set_shader_parameter("fill", 1.0)
			_tele_ring.set_shader_parameter("fade", 0.45)
			_p_breath.direction = _body.global_basis * Vector3(0.0, -0.12, 1.0)
			_breath_cd -= delta
			if _breath_cd <= 0.0 and _player_ok() and _in_cone(player.global_position):
				_breath_cd = breath_tick
				hit_player.emit(self, breath_fraction)
			if _t >= breath_duration:
				_p_breath.emitting = false
				_end_attack()
		Atk.CHARGE:
			_tuck = 1.0
			_ride = 0.0
			_jaw_target = 0.55
			var end_z := bounds_z_max if _charge_dir > 0.0 else bounds_z_min
			var left := absf(end_z - position.z)
			var braking := left < 5.0
			_charge_v = move_toward(_charge_v, charge_speed * (0.25 if braking else 1.0), (60.0 if braking else 45.0) * delta)
			position.z = move_toward(position.z, end_z, _charge_v * delta)
			_tele_lane.set_shader_parameter("fade", 0.6)
			for p in _p_wheel:
				p.direction = global_basis * Vector3(0.0, 0.5, -1.0)
			if not _hit_done and _player_ok():
				var lp := _rig.to_local(player.global_position)
				if absf(lp.x) < 2.15 and lp.z > TAIL_Z and lp.z < NOSE_Z + 0.6 and lp.y < 2.6:
					_hit_done = true
					_emit_hit(charge_fraction, claw_stagger_knockback * 1.15)
					_eject_player()
			if left < 0.05:
				for p in _p_wheel:
					p.emitting = false
				_burst(_rig.to_global(Vector3(0.0, 0.3, NOSE_Z * 0.6)), 60, 9.0)
				_sfx("slam")
				_tele.visible = false
				_eject_player()
				_set_hull(true)
				_chain_left = 0
				_end_attack(0.6)

# ---------------------------------------------------------------- leg_shot_stun_cycle

## Basis whose +Z runs along `dir`, rolled `roll` radians about it.
func _basis_z(dir: Vector3, roll: float = 0.0) -> Basis:
	var z := dir.normalized()
	var up := Vector3.UP if absf(z.y) < 0.98 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	return Basis(x, z.cross(x), z).rotated(z, roll)

## The leg leaves the hip like a spear: the IK leg hides, a copy of it flies along the locked aim, and the engine drops.
func _launch_leg() -> void:
	var i := _shot_leg
	var hip := _body.to_global(HIP[i])
	_leg_gone[i] = true
	_leg_hold[i] = true
	_leg_proj = Node3D.new()
	_leg_proj.name = "LaunchedLeg"
	_leg_proj.top_level = true
	add_child(_leg_proj)
	var up := _leg_up[i].duplicate() as Node3D
	var lo := _leg_lo[i].duplicate() as Node3D
	up.transform = Transform3D.IDENTITY
	lo.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, LEG_A))
	up.visible = true
	lo.visible = true
	_leg_proj.add_child(up)
	_leg_proj.add_child(lo)
	# Torn hip end: a white-hot ball joint trailing snapped hoses.
	var k = _kit()
	k.ball(M["hot"], Vector3.ZERO, 0.3, 12, 8)
	k.ring(M["brass"], Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, 0.12)), 0.33, 0.06, 14, 5)
	for c in 3:
		var a := TAU * float(c) / 3.0 + 0.4
		k.cable(M["dark"], Vector3(cos(a) * 0.2, sin(a) * 0.2, 0.15), Vector3(cos(a) * 0.45, sin(a) * 0.45, -0.7), 0.12, 0.035, 6)
	k.commit(_leg_proj, "TornJoint")
	var fire_ramp := _ramp([Color(1.0, 0.9, 0.55, 0.9), Color(1.0, 0.45, 0.08, 0.8), Color(0.7, 0.1, 0.02, 0.0)])
	var trail := _emitter(_leg_proj, Vector3.ZERO, 60, 0.45, Vector3(0.0, 0.0, -1.0), 20.0, 0.5, 2.0, 0.7, fire_ramp, true, Vector3(0.0, 1.0, 0.0), _curve(0.8, 1.0, 0.1))
	trail.name = "Trail"
	var pl := OmniLight3D.new()
	pl.light_color = Color(1.0, 0.45, 0.12)
	pl.light_energy = 2.2
	pl.omni_range = 5.0 * model_scale
	_leg_proj.add_child(pl)
	_leg_proj.global_transform = Transform3D(_basis_z(_shot_aim).scaled(Vector3.ONE * model_scale), hip)
	_proj_from = _leg_proj.global_transform
	_proj_phase = 1
	_proj_travel = 0.0
	_proj_hit = false
	# Recoil: the engine lurches, the socket spits sparks and steam, the whistle shrieks.
	if _fx != null: # it is about to collapse: boiler smoke surges and the floor under it shakes loose grit
		_fx.ground_tremor(global_position, 3.0 * model_scale, 0.35, "steam", global_position.y)
		_fx.updraft(global_position, 2.2 * model_scale, maxf(_leg_stun_end() - _leg_launch_time(), 0.2), "steam")
	_sfx("whistle")
	_burst(hip, 60, 10.0)
	_flash_light(hip, 5.0, 7.0)
	_p_socket.position = HIP[i]
	_p_socket.direction = Vector3(-1.0 if i % 2 == 0 else 1.0, 0.4, 0.3)
	_p_socket.emitting = true
	_p_socket_steam.emitting = true
	_socket_light.position = HIP[i]
	for n in 6:
		_leg_hold[n] = true
		_step_t[n] = -1.0
	for a in 2:
		_grip_goal[a] = 0.0

## Launch -> fall and stun -> leg flies home and snaps on -> fighting again, all by leg_shot_cycle_duration.
func _update_leg_cycle(delta: float) -> void:
	var launch := _leg_launch_time()
	var stun_end := _leg_stun_end() - launch
	var cycle_end := maxf(leg_shot_cycle_duration, 0.6) - launch
	var ret := cycle_end - stun_end
	var arrive := stun_end + ret * 0.68 # leg snaps on here; the rest is the engine heaving itself up
	var side := -1.0 if _shot_leg % 2 == 0 else 1.0
	var down := clampf(_t / 0.28, 0.0, 1.0) if _t < arrive else 1.0 - clampf((_t - arrive) / maxf(cycle_end - arrive, 0.05), 0.0, 1.0)
	var drop := down
	if auto_bind_best_available_animations and _t < 0.6: # hits the floor, bounces once, settles
		drop = down + sin(clampf((_t - 0.28) / 0.32, 0.0, 1.0) * PI) * -0.18
	# Collapse onto the missing corner: that side and the nose sag, the other feet skid out, the claws drop.
	_ride = lerpf(0.45, -0.14, drop)
	_slump_roll = -side * 0.17 * drop
	_slump_pitch = 0.09 * drop
	_daze = clampf(_t / 0.35, 0.0, 1.0) if _t < arrive else down
	_jaw_target = lerpf(0.16, 0.6, down)
	_fire_power = lerpf(_fire_power, lerpf(2.0, 0.9, down), clampf(4.0 * delta, 0.0, 1.0))
	_socket_light.light_energy = 2.6 * (1.0 if _leg_gone[_shot_leg] else 0.0) * (0.8 + 0.2 * sin(_clock * 31.0))
	for n in 6:
		if _leg_gone[n]:
			continue
		var home := _clamp_limb(_rig.to_global(HOME[n] * Vector3(1.0 + 0.14 * down, 1.0, 1.0 + 0.08 * down)))
		_foot_w[n] = _foot_w[n].lerp(Vector3(home.x, global_position.y, home.z), clampf(9.0 * delta, 0.0, 1.0))
	for a in 2:
		var sa := -1.0 if a == 0 else 1.0
		_hand_goal[a] = HAND_IDLE[a].lerp(Vector3(sa * 2.9, 0.55, 6.0), down)
		_grip_goal[a] = lerpf(0.3, 0.0, down)
	_update_leg_proj(delta, stun_end, arrive)
	if not _fx_return_cued and _t >= stun_end and _fx != null:
		# the leg is on its way home: the empty socket strains and glows, joint tension builds before it snaps on
		_fx_return_cued = true
		_fx.charge(_body, HIP[_shot_leg], maxf(arrive - stun_end, 0.1), "steam", 0.8 / maxf(model_scale, 0.1))
	if _t >= cycle_end - delta * 0.5: # back on its feet and fighting by leg_shot_cycle_duration
		_finish_leg_cycle()

func _update_leg_proj(delta: float, stun_end: float, arrive: float) -> void:
	if _leg_proj == null or not is_instance_valid(_leg_proj):
		return
	var s := model_scale
	var length := (LEG_A + LEG_B) * s
	var trail := _leg_proj.get_node_or_null("Trail") as CPUParticles3D
	if _proj_phase == 1:
		_proj_travel += leg_projectile_speed * delta
		var roll := _proj_travel * 1.4
		var tail := _proj_from.origin + _shot_aim * _proj_travel
		var tip := tail + _shot_aim * length
		_leg_proj.global_transform = Transform3D(_basis_z(_shot_aim, roll).scaled(Vector3.ONE * s), tail)
		if not _proj_hit and _player_ok():
			var chest := player.global_position + Vector3(0.0, 1.0, 0.0)
			var closest := Geometry3D.get_closest_point_to_segment(chest, tail, tip)
			if closest.distance_to(chest) < leg_projectile_hit_radius + 0.25 * s:
				_proj_hit = true
				_emit_hit(leg_shot_damage, claw_stagger_knockback)
				_burst(closest, 40, 9.0)
		var floor_y := global_position.y
		var out_of_room := not limb_rect.has_point(Vector2(tip.x, tip.z))
		if tip.y <= floor_y + 0.1 or out_of_room or _proj_travel >= leg_projectile_range:
			# Spears into the floor (or a wall) and sticks there, quivering.
			if tip.y < floor_y - 0.3:
				var back := (floor_y - 0.3 - tip.y) / minf(_shot_aim.y, -0.05)
				tail += _shot_aim * back
				tip += _shot_aim * back
				_leg_proj.global_position = tail
			_proj_phase = 2
			_proj_from = _leg_proj.global_transform
			var at := Vector3(tip.x, floor_y, tip.z)
			_burst(at + Vector3(0.0, 0.15, 0.0), 70, 11.0)
			_burst(at + Vector3(0.0, 0.3, 0.0), 10, 2.0, false)
			_flash_light(at + Vector3(0.0, 0.6, 0.0), 5.0, 6.0)
			_spawn_scorch(at, 1.1 * s)
			_sfx("slam")
			if trail != null:
				trail.emitting = false
	if _proj_phase == 2:
		var q := sin(_clock * 46.0) * 0.012 * maxf(1.0 - _t / 1.4, 0.0)
		_leg_proj.global_transform = Transform3D(_proj_from.basis.rotated(_proj_from.basis.x.normalized(), q), _proj_from.origin)
	if _t >= stun_end and _proj_phase != 3:
		# Recalled: wrenches itself free and flies home to the socket.
		_proj_phase = 3
		_proj_from = _leg_proj.global_transform
		_sfx("hiss")
		_burst(_proj_from.origin + _proj_from.basis.z.normalized() * length, 30, 7.0)
		if trail != null:
			trail.emitting = true
	if _proj_phase == 3:
		var w := clampf((_t - stun_end) / maxf(arrive - stun_end, 0.05), 0.0, 1.0)
		var e := w * w * (3.0 - 2.0 * w) if auto_bind_best_available_animations else w
		var hip := _body.to_global(HIP[_shot_leg])
		var rest_dir := (_clamp_limb(_rig.to_global(HOME[_shot_leg])) - hip).normalized()
		var pos := _proj_from.origin.lerp(hip, e) + Vector3(0.0, sin(w * PI) * 1.6 * s, 0.0)
		var qa := _proj_from.basis.orthonormalized().get_rotation_quaternion()
		var qb := _basis_z(rest_dir).get_rotation_quaternion()
		_leg_proj.global_transform = Transform3D(Basis(qa.slerp(qb, e)).scaled(Vector3.ONE * s), pos)
		if w >= 1.0:
			_reattach_leg()

## The leg slams home: sparks, a clang, the IK leg reappears where the flying copy was.
func _reattach_leg() -> void:
	if _leg_proj != null and is_instance_valid(_leg_proj):
		var tip := _leg_proj.global_transform * Vector3(0.0, 0.0, LEG_A + LEG_B)
		_foot_w[_shot_leg] = tip
		_leg_proj.queue_free()
	_leg_proj = null
	_proj_phase = 0
	_leg_gone[_shot_leg] = false
	var hip := _body.to_global(HIP[_shot_leg])
	_burst(hip, 50, 8.0)
	_flash_light(hip, 4.0, 6.0)
	_sfx("slam")
	_p_socket.emitting = false
	_p_socket_steam.emitting = false

func _finish_leg_cycle() -> void:
	if _leg_gone[_shot_leg]:
		_reattach_leg()
	_daze = 0.0
	_slump_roll = 0.0
	_slump_pitch = 0.0
	_ride = 0.45
	_socket_light.light_energy = 0.0
	_enter_pace()

func _end_attack(extra_recover: float = 0.0) -> void:
	_tele.visible = false
	_set_glow(0.0)
	if _chain_left > 0 and _player_ok():
		_chain_left -= 1
		_hand_goal[_arm] = HAND_IDLE[_arm]
		_grip_goal[_arm] = 0.3
		_begin_attack(_atk, true)
		return
	if is_enraged and _atk != Atk.CHARGE and not _followup_done and _player_ok() and randf() < enrage_followup_chance:
		# Overheated pressure: straight into another attack with no breather.
		_followup_done = true
		for i in 2:
			_hand_goal[i] = HAND_IDLE[i]
			_grip_goal[i] = 0.3
		for i in 6:
			_leg_hold[i] = false
		_begin_attack(_choose(_flat_to_player()), false)
		return
	state = State.RECOVER
	_t = -extra_recover
	for i in 2:
		_hand_goal[i] = HAND_IDLE[i]
		_grip_goal[i] = 0.3

func _in_cone(p: Vector3) -> bool:
	var m := _body.to_global(Vector3(MOUTH.x, 0.0, MOUTH.z))
	var d := Vector3(p.x - m.x, 0.0, p.z - m.z)
	if d.length() > breath_range or p.y - global_position.y > 2.6:
		return false
	if d.length() < 0.6:
		return true
	return d.normalized().dot(_forward()) > cos(deg_to_rad(breath_half_angle_deg))

## A claw or a foot hits the floor: sparks, dust, a flash, a scorch mark, and damage inside `radius`.
func _impact(at: Vector3, radius: float, fraction: float, knockback: float = 0.0) -> void:
	_sfx("slam")
	_burst(at + Vector3(0.0, 0.15, 0.0), 90, 13.0)
	_burst(at + Vector3(0.0, 0.3, 0.0), 14, 2.5, false)
	_flash_light(at + Vector3(0.0, 0.8, 0.0), 6.0, radius * 3.0)
	_spawn_scorch(at, radius * 0.9)
	if _player_ok() and _flat_dist(player.global_position, at) < radius and player.global_position.y - at.y < 1.7:
		_emit_hit(fraction, knockback)

## Damage Space Nomad: `knockback` (m/s) tells the car how hard to throw them (0 = its default shove).
func _emit_hit(fraction: float, knockback: float = 0.0) -> void:
	last_hit_knockback = knockback
	hit_player.emit(self, fraction)
	last_hit_knockback = 0.0

func _plane(mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	mi.mesh = pm
	mi.material_override = mat
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _spawn_scorch(at: Vector3, radius: float) -> void:
	var mat := Mats.scorch()
	var mi := _plane(mat)
	mi.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(radius, 1.0, radius)), at + Vector3(0.0, 0.02, 0.0))
	_hazards.append({"kind": Hz.SCORCH, "node": mi, "mat": mat, "life": 9.0, "max": 9.0})

func _spawn_wave(at: Vector3) -> void:
	var mat := Mats.tele_ring(Color(1.0, 0.55, 0.15))
	mat.set_shader_parameter("fill", 0.0)
	var mi := _plane(mat)
	mi.global_position = at + Vector3(0.0, 0.08, 0.0)
	_hazards.append({"kind": Hz.WAVE, "node": mi, "mat": mat, "r": stomp_radius * 0.6, "hit": false, "at": at})

func _update_hazards(delta: float) -> void:
	var i := _hazards.size() - 1
	while i >= 0:
		var h: Dictionary = _hazards[i]
		var node := h["node"] as Node3D
		var remove := node == null or not is_instance_valid(node)
		if not remove:
			var mat := h["mat"] as ShaderMaterial
			match int(h["kind"]):
				Hz.SCORCH:
					h["life"] = float(h["life"]) - delta
					var f := clampf(float(h["life"]) / float(h["max"]), 0.0, 1.0)
					mat.set_shader_parameter("heat", clampf(f * 2.5 - 1.5, 0.0, 1.0))
					mat.set_shader_parameter("fade", minf(f * 4.0, 1.0))
					remove = float(h["life"]) <= 0.0
				Hz.WAVE:
					var r := float(h["r"]) + stomp_wave_speed * delta
					h["r"] = r
					node.scale = Vector3(r, 1.0, r)
					var k := clampf(1.0 - (r - stomp_radius * 0.6) / maxf(stomp_wave_radius - stomp_radius * 0.6, 0.1), 0.0, 1.0)
					mat.set_shader_parameter("fade", k)
					var at: Vector3 = h["at"]
					if alive and not bool(h["hit"]) and _player_ok() and absf(_flat_dist(player.global_position, at) - r) < 0.7 and player.global_position.y - at.y < 0.7:
						h["hit"] = true
						hit_player.emit(self, wave_fraction)
					remove = r >= stomp_wave_radius
		if remove:
			if node != null and is_instance_valid(node):
				node.queue_free()
			_hazards.remove_at(i)
		i -= 1

func _set_hull(on: bool) -> void:
	for cs in _hull_shapes:
		cs.set_deferred("disabled", not on)

## Slides the player out sideways if they ended up inside the hull (after a charge, before the hull turns solid again).
func _eject_player() -> void:
	if player == null or not is_instance_valid(player):
		return
	var lp := _rig.to_local(player.global_position)
	if absf(lp.x) < 2.2 and lp.z > TAIL_Z - 0.4 and lp.z < NOSE_Z + 0.4:
		var side := 1.0 if lp.x >= 0.0 else -1.0
		var out := _rig.to_global(Vector3(side * 2.4, lp.y, lp.z))
		if absf(out.x) > arena_rect.end.x - 0.6: # no room on that side: use the other
			out = _rig.to_global(Vector3(-side * 2.4, lp.y, lp.z))
		player.global_position = Vector3(out.x, player.global_position.y, out.z)

# ---------------------------------------------------------------- damage

## The nearest point of the engine to the player (hull side, a planted foot or a grounded claw), at the player's chest height.
func get_hit_center() -> Vector3:
	var p := player.global_position if (player != null and is_instance_valid(player)) else global_position
	var y := p.y + 1.0
	if _rig == null:
		return Vector3(global_position.x, y, global_position.z)
	var lp := _rig.to_local(p)
	var q := _rig.to_global(Vector3(clampf(lp.x, -HALF_W, HALF_W), 0.0, clampf(lp.z, TAIL_Z, NOSE_Z - 0.4)))
	var best := Vector3(q.x, y, q.z)
	var bd := _flat_dist(best, p)
	if _tuck < 0.5:
		for fi in _foot_w.size():
			if _leg_gone[fi]:
				continue
			var f := _foot_w[fi]
			var d := _flat_dist(f, p) - 0.3 * model_scale
			if d < bd and f.y - global_position.y < 1.5 * model_scale:
				bd = d
				best = Vector3(f.x, y, f.z)
	for i in _hand_l.size():
		var hw := _hand_world(i)
		var d2 := _flat_dist(hw, p) - 0.5 * model_scale
		if d2 < bd and hw.y - global_position.y < 1.6 * model_scale:
			bd = d2
			best = Vector3(hw.x, y, hw.z)
	return best

func take_hit(damage: float) -> void:
	if not alive or cinematic_hold:
		return
	if state == State.SLEEP:
		_wake()
	hp = maxf(hp - damage, 0.0)
	hp_changed.emit(hp, max_hp)
	_flash()
	_burst(get_hit_center(), 8, 5.0)
	if hp <= 0.0:
		_die()
	elif not is_enraged and not _rage_pending and hp <= max_hp * enrage_hp_fraction:
		if rage_cinematic:
			_rage_pending = true # _process hands over to the car's rupture cutscene as soon as no Leg Shot is mid-cycle
		else:
			_enter_rage()

func _flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(_set_glow, 1.1, 0.0, 0.22)

## Picks a free floor spot beside the wreck (in front of the nose if it is inside the arena, else a flank) and re-anchors this
## node there without moving the model, so the chip payout and RunManager's boss reward land where the player can reach them.
func _reanchor() -> void:
	var inner := arena_rect.grow(-1.2)
	var player_l := _rig.to_local(player.global_position) if (player != null and is_instance_valid(player)) else Vector3(0.0, 0.0, 9.0)
	var cands: Array[Vector3] = [Vector3(0.0, 0.0, NOSE_Z + 1.6), Vector3(3.4, 0.0, 0.0), Vector3(-3.4, 0.0, 0.0), Vector3(0.0, 0.0, TAIL_Z - 1.6)]
	var best := Vector3(0.0, 0.0, NOSE_Z + 1.6)
	var bd := 1.0e9
	for c in cands:
		var w := _rig.to_global(c)
		if not inner.has_point(Vector2(w.x, w.z)):
			continue
		var d := c.distance_to(player_l)
		if d < bd:
			bd = d
			best = c
	var world := _rig.to_global(best)
	var keep := _rig.global_transform
	global_position = Vector3(world.x, global_position.y, world.z)
	_rig.global_transform = keep

func _die() -> void:
	alive = false
	state = State.DEAD
	remove_from_group("blade_target")
	_tele.visible = false
	if _fx != null:
		_fx.stop_all()
	_p_breath.emitting = false
	for p in _p_wheel:
		p.emitting = false
	for p in _p_steam:
		p.emitting = false
	for h in _hazards:
		if int(h["kind"]) == Hz.WAVE and is_instance_valid(h["node"]):
			(h["node"] as Node3D).queue_free()
	_set_glow(0.0)
	_set_hull(true)
	_tuck = 0.0
	# Killed mid Leg Shot: the leg drops where it is and the socket goes dark.
	if _leg_proj != null and is_instance_valid(_leg_proj):
		_leg_proj.queue_free()
	_leg_proj = null
	_proj_phase = 0
	for i in 6:
		_leg_gone[i] = false
	_daze = 0.0
	_slump_roll = 0.0
	_slump_pitch = 0.0
	_p_socket.emitting = false
	_p_socket_steam.emitting = false
	_p_embers.emitting = false
	_socket_light.light_energy = 0.0
	_daze_ring.visible = false
	if _stun_stars != null:
		_stun_stars.visible = false
	_rage_pending = false
	_sfx("roar")
	_reanchor()
	_last_pos = global_position
	defeated.emit(self)

## The fire goes out of it: explosions along the boiler, the eyes gutter, the legs give way and it settles onto the rails.
func _update_dead(delta: float) -> void:
	_dead_t += delta
	_dead_pop -= delta
	if _dead_t < 2.2 and _dead_pop <= 0.0:
		_dead_pop = randf_range(0.16, 0.3)
		var at := _body.to_global(Vector3(randf_range(-1.3, 1.3), randf_range(2.2, 4.6), randf_range(-3.5, 3.6)))
		_burst(at, 46, 11.0)
		_burst(at, 6, 2.0, false)
		_flash_light(at, 5.0, 9.0)
	var u := clampf(_dead_t / 2.4, 0.0, 1.0)
	_ride = lerpf(_ride, -0.02, clampf(2.2 * delta, 0.0, 1.0))
	_body.rotation.z = lerpf(_body.rotation.z, 0.075, clampf(1.5 * delta, 0.0, 1.0))
	_jaw_target = 0.6
	_awake = maxf(1.0 - u, 0.0) * (0.5 + 0.5 * signf(sin(_dead_t * 31.0)))
	_fire_power = lerpf(_fire_power, 0.28, clampf(1.2 * delta, 0.0, 1.0))
	_eye_mat.emission_energy_multiplier = 6.0 * _awake
	_fire_mat.set_shader_parameter("power", _fire_power)
	_mouth_light.light_energy = 0.5 + _fire_power * 0.6
	_eye_light.light_energy = 1.5 * _awake
	_breach_light.light_energy = lerpf(_breach_light.light_energy, 0.5, clampf(delta, 0.0, 1.0))
	_stack_light.light_energy = lerpf(_stack_light.light_energy, 0.0, clampf(delta, 0.0, 1.0))
	_p_stack_fire.emitting = false
	_p_rage_fire.emitting = false
	_p_breach[1].emitting = false
	for i in 6: # feet skid outward as the hull drops between them
		var home := _clamp_limb(_rig.to_global(HOME[i] * Vector3(1.22, 1.0, 1.1)))
		_foot_w[i] = _foot_w[i].lerp(Vector3(home.x, global_position.y, home.z), clampf(1.6 * delta, 0.0, 1.0))
	for i in 2:
		_hand_goal[i] = Vector3((-1.0 if i == 0 else 1.0) * 3.3, 0.7, 6.4)
		_grip_goal[i] = 0.0
	if _dead_t > 6.0:
		set_process(false)
