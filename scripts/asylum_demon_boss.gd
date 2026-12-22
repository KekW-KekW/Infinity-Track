extends Node3D
## UNDEAD DEMON: hidden boss of the Undead Asylum (asylum_car_1), met only on a return visit after the asylum has been cleared.
## The courtyard floor gives way under Space Nomad (asylum_demon_event.gd); the demon then drops through the broken vault into the
## canal below, lands on the fallen slabs with a shockwave, roars, and fights with attacks read from his body alone (no floor
## markers unless show_attack_indicators is on). He keeps turning to track Space Nomad (tracking_turn_rate) right up to the moment
## each attack commits:
##   GREATAXE CLEAVE  the axe rises high and blazes, then chops down in front of him; a ring of stone and grit runs out over
##                    the floor                                                                   -> step out, then jump or roll the ring
##   WINGED LUNGE     wings spread with a battle cry, then he hurls himself at Space Nomad on beating wings -> sprint or roll aside
##   SWEEP / ROAR     up close: a wide flat sweep of the axe, or, when Space Nomad keeps hacking at him, a roar that blasts
##                    everything near him away                                                    -> back off, don't stand and spam
##   SKY DIVE         once, at dive_hp_threshold of his HP: he leaps and beats his way up out of the shaft for sky_duration
##                    seconds (out of reach), tracks Space Nomad from above, then dives down onto them and slams the floor:
##                    dive_slam_damage to anyone on the ground at impact, nothing to someone in the air -> jump as he lands
## Dec 21 rework (asylum_demon_event.gd stages it): the fight has two floors.
##   Phase 1, the courtyard (fight_phase 1): he drops in from the roofline. A WINGED LUNGE that runs into one of the standing
##     stone pillars (pillars) smashes it and leaves him stunned (circling yellow stars) for pillar_stun_time. His HP stops at
##     phase2_hp_threshold: there he stands (State.HELD), emits half_health and the event has him break the floor.
##   Phase 2, the cells below (fight_phase 2): he tears a cell grille off (queue_rip -> rip_grab -> take_shield) and carries it:
##     blade hits from his front (shield_block_half_angle) land on the grille until shield_max_hp of them break it; hits from
##     the flank or behind reach him. The SKY DIVE happens here, at dive_hp_threshold: dive_closeness() tells the event how near
##     he is (the screen brightens with it), dive_landed fires at impact and the slam is skipped when dive_safe_check says
##     Space Nomad is sheltering in a cell.
## Contract like the other bosses: joins "blade_target" (alive / get_hit_center() / take_hit()), emits defeated and hp_changed; the
## car pushes the tunables in before add_child and deals the damage sent with hit_player. The *_boss.gd name makes RunManager show
## CONDUCTOR SLAIN when he dies.
## Looks: Mixamo "Brute" (clips built by scripts/tools/build_asylum_demon.gd) stripped of hair and trinkets, re-skinned in ash-grey
## cracked hide with ember in the cracks (assets/asylum/demon/demon_skin.gdshader), with curled horns, tusks, ragged bat wings,
## a spined back and tail, broken asylum shackles on both wrists and his own rusted greataxe. All of that is built here in code.

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D, damage: float)
signal hp_changed(hp: float, max_hp: float)
signal attack_started(attack_name: String)
signal landed
signal shake(strength: float)
## The sky-dive slam: a flat amount (dive_slam_damage), not scaled by elements.
signal slam_hit_player(source: Node3D, damage: float)
## Feet meet the floor at the end of a drop (the entrance and the fall into the cells).
signal touched_down
## Phase 1 is over: he is standing still (State.HELD) and waits for the event's floor-break cutscene.
signal half_health
## A lunge ran into pillar `index` of `pillars`.
signal pillar_smashed(index: int)
## The moment his hand closes on the cell grille (the event hands it over with take_shield()).
signal rip_grab
signal shield_changed(hp: float, max_hp: float)
signal shield_broken
## The sky dive has hit the floor at `at` (car space).
signal dive_landed(at: Vector3)

enum State { WAITING, DROP, LAND, ROAR, CHASE, CLEAVE, LUNGE_WINDUP, LUNGE, SWEEP, BLAST, RECOVER, DEAD, SKY_LAUNCH, SKY_HOLD, SKY_DIVE, SKY_LAND,
	HELD, STUN, RIP_WALK, RIP }

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const Kit := preload("res://scripts/pirate_kit.gd")
const M := preload("res://scripts/asylum_materials.gd")
const CLIPS := "res://assets/asylum/demon/demon_clips.res"
const DIR := "res://assets/asylum/demon/"
const BASE_HEIGHT := 4.4 ## metres tall at undead_demon_scale 1
const HEALTH_BAR_NAME := "EnemyHealthBar" ## small floating bar from enemy_health_bars.gd; he has the big one on top instead
const EMBER := Color(2.4, 0.62, 0.16)
const GRAVITY := 24.0

# Clip moments (seconds into the clip), read off the retargeted clips.
const LAND_AIR := 1.1      # "land": falling, arms up
const LAND_TOUCH := 1.55   # feet meet the slabs
const LAND_HIT := 1.75     # fist on the floor
const LAND_END := 2.7
const CLEAVE_TOP := 0.8    # "jump_slam": axe high overhead
const CLEAVE_HIT := 1.15   # axe bites the floor
const CLEAVE_END := 2.05
const SWEEP_BACK := 0.6    # "sweep": axe drawn back
const SWEEP_HIT := 0.95
const SWEEP_END := 2.0
const ROAR_FROM := 0.6     # "roar"
const ROAR_PEAK := 1.5
const ROAR_END := 3.4
const BLAST_END := 2.7
const WALK_REF := 3.1      # metres per second the walk clip covers at scale 1
const RUN_REF := 5.6

const CLEAVE_RADIUS := 1.8
const WAVE_SPEED := 8.5
const WAVE_REACH := 11.0
const WAVE_HEIGHT := 0.75
const SWEEP_RANGE := 3.5
const SWEEP_HALF_ANGLE := 80.0
const LUNGE_HALF_WIDTH := 1.6
const BLAST_RADIUS := 4.3
const BLAST_PUSH := 14.0
const ATTACK_PAUSE := 1.3
const RECOVER_TIME := 0.95
## Blade hits landed within SPAM_WINDOW seconds that make him answer with the roar.
const SPAM_HITS := 5
const SPAM_WINDOW := 3.0
const SKY_WINDUP := 0.75     # battle cry and wing beats before he leaves the floor
const SKY_LEAP_FROM := 0.45  # "land" clip: the crouch and leap, up to LAND_AIR (arms up, airborne)
const SKY_RISE_TIME := 2.2   # from the floor up out of the shaft
const SKY_CIRCLE := 2.2      # radius of his slow circling high above the shaft

var player: Node3D
var enemy_element: String = "Fire"
var max_hp: float = 60.0
var hp: float = 60.0
var alive: bool = false
var boss_scale: float = 1.0
## Solid body for enemy_body.gd (it reads these instead of measuring, so the wings and axe don't make him a wall).
var body_radius: float = 0.95
var body_height: float = BASE_HEIGHT
## Base damage of a landed blow; each attack scales it (cleave 1.0, lunge 0.9, sweep 0.8, ring 0.55, roar 0.35).
var damage: float = 24.0
var move_speed: float = 2.6
var cleave_windup: float = 1.1
var lunge_windup: float = 1.25
var lunge_speed: float = 15.0
var sweep_windup: float = 0.75
## Floor he fights on (car space): x, z rectangle, height, and round obstacles [Vector3 centre, radius].
var bounds: Rect2 = Rect2(-8.0, -19.0, 16.0, 30.0)
var floor_y: float = 0.0
var obstacles: Array = []
## Degrees per second he turns to keep facing Space Nomad while closing in and during every wind-up, right up until it commits.
var tracking_turn_rate: float = 180.0
## Draw the old floor markers (circle / wedge / lane) where an attack will land. Off: read his pose, wings, axe and voice.
var show_attack_indicators: bool = false
## Totems dropped on his defeat (read by the Relics autoload, relics_live.gd).
var relic_drop_count: int = 1

# ---------------------------------------------------------------- boss_effect_telegraphs (Dec 16)
## Elden Ring-style diegetic telegraphs (scripts/boss_effect_telegraphs.gd): falling rubble, dark demonic aura, wing updrafts on the sky ascent, heavy air pressure before the dive slam.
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
@export var telegraph_timing_multipliers: Dictionary = {"GREATAXE CLEAVE": 1.0, "WINGED LUNGE": 1.0, "DEMON SWEEP": 0.88, "DEMON ROAR": 1.14, "SKY DIVE": 1.06}
## The deliberately charged moves and how much longer their wind-up is than before (x windup_charge_duration_multiplier).
@export var charged_windup_moves: Dictionary = {"GREATAXE CLEAVE": 1.4, "WINGED LUNGE": 1.15}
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
var _fx_dive_cued: bool = false
var _pose_pitch: float = 0.0
var _pose_yaw: float = 0.0
var _pose_roll: float = 0.0
var _pose_dip: float = 0.0

func _set_demon_tint(col: Color) -> void:
	if _eye_light != null:
		_eye_light.light_color = col
	for m in _axe_mats:
		m.emission = col

func _reset_windup_pose() -> void:
	_pose_pitch = 0.0
	_pose_yaw = 0.0
	_pose_roll = 0.0
	_pose_dip = 0.0

func _cleave_wind() -> float:
	return cleave_windup * _tele_k("GREATAXE CLEAVE")

func _lunge_wind() -> float:
	return lunge_windup * _tele_k("WINGED LUNGE")

func _sweep_wind() -> float:
	return sweep_windup * _tele_k("DEMON SWEEP")

func _roar_wind() -> float:
	return (ROAR_PEAK - ROAR_FROM - 0.25) * _tele_k("DEMON ROAR")

func _sky_wind() -> float:
	return SKY_WINDUP * _tele_k("SKY DIVE")

## His local (arena-space) direction turned into a world direction.
func _wdir(v: Vector3) -> Vector3:
	var par := get_parent() as Node3D
	var w := par.global_basis * v if par != null else v
	w.y = 0.0
	return w.normalized() if w.length_squared() > 0.0001 else Vector3.FORWARD

## Called as each attack winds up: distinct glow color, weapon/body cue and sound per move; never an outline on the floor.
func _telegraph_attack(a: String) -> void:
	if _fx == null:
		return
	var feet := _local_to_world(Vector3(position.x, floor_y, position.z))
	var f := _wdir(_forward())
	match a:
		"GREATAXE CLEAVE": # CHARGED: hellfire-orange sparks streaming up the raised axe + heavy iron scrape
			var w := _cleave_wind() + (CLEAVE_HIT - CLEAVE_TOP)
			_set_demon_tint(_fx.theme_light("demon"))
			if _axe_tip != null:
				_fx.charge(_axe_tip, Vector3.ZERO, w, "demon", 0.95)
				_fx.limb_arc_sparks(_axe_tip, Vector3.ZERO, Vector3(0.0, 1.0, -0.25), w, "demon", 1.45)
			_fx.windup_sfx(feet, "metallic_scrape", 0.72, -2.5)
		"WINGED LUNGE": # CHARGED: abyss-violet chest halo + wing updraft + forward lane gale + pneumatic gale hiss
			var w2 := _lunge_wind()
			_set_demon_tint(_fx.theme_light("abyss"))
			_fx.updraft(feet, 1.8 * _k(), w2, "abyss")
			_fx.halo_flare(self, Vector3(0.0, body_height * 0.58, 0.25 * _k()), w2, "abyss", 1.25 * _k(), 9.0)
			_fx.lane_gust(feet + Vector3(0.0, 0.2, 0.0), _wdir(_lunge_dir), 14.0, LUNGE_HALF_WIDTH * _k(), w2, "abyss")
			_fx.windup_sfx(feet, "hydraulic_hiss", 0.78, -2.5)
		"DEMON SWEEP": # blood-crimson axe edge glint + wide lateral gale + feral snarl
			var w3 := _sweep_wind() + (SWEEP_HIT - SWEEP_BACK)
			_set_demon_tint(_fx.theme_light("crimson"))
			_fx.sweep_air(feet, f, 1.0, SWEEP_RANGE * _k(), SWEEP_HALF_ANGLE * 2.0, w3, "crimson", 1.2 * _k())
			if _axe_tip != null:
				_fx.edge_glint(_axe_tip, Vector3.ZERO, w3, "crimson", 1.35)
			_fx.windup_sfx(feet, "feral_snarl", 1.12, -2.5)
		"DEMON ROAR": # blinding solar-gold chest vortex dragging air inward + cavernous bellow inhale
			var w4 := _roar_wind()
			_set_demon_tint(_fx.theme_light("solar_gold"))
			_fx.vortex_pull(self, Vector3(0.0, body_height * 0.65, 0.2 * _k()), w4, "solar_gold", 2.8 * _k())
			_fx.windup_sfx(feet, "bellow_inhale", 0.68, -2.0)
## Use better clips when the clip library has them (a "fly"/"hover"/"dive" clip baked into demon_clips.res); otherwise the
## built-in fallbacks (battle cry, the leap and fall of the "land" clip).
var auto_bind_best_available_animations: bool = true
## --- SKY DIVE (once per fight) ---
## Fraction of max HP at or below which he takes to the sky.
var dive_hp_threshold: float = 0.5
## Seconds from leaving the floor until the dive commits.
var sky_duration: float = 10.0
## Flat damage of the dive slam to Space Nomad when they are on the ground at impact.
var dive_slam_damage: float = 50.0
## Damage share when Space Nomad is airborne (jumping) at impact: 0 = a well-timed jump takes nothing.
var dive_airborne_damage_scale: float = 0.0
## Reach of the slam (metres, scaled by his size). 0 = the whole canal floor: only a jump (or a roll's i-frames) beats it.
var dive_slam_radius: float = 0.0
## Space Nomad counts as airborne when off the floor and at least this high above it.
var dive_jump_clear_height: float = 0.2
## Seconds at the end of the sky time he spends lining up over Space Nomad before diving.
var dive_track_time: float = 0.8
## Dive speed (metres per second).
var dive_speed: float = 24.0
## Car-space x/z of the shaft he leaves and comes back through, and the height just under the broken courtyard floor.
var sky_hole: Rect2 = Rect2(-4.0, -6.0, 8.0, 12.0)
var sky_ceiling_y: float = -0.5
## How high above the courtyard floor he circles while in the sky.
var sky_height: float = 14.0

## --- two-floor fight (Dec 21) ---
## 1 = the courtyard (pillars, HP stops at phase2_hp_threshold), 2 = the cells below (grille shield, sky dive).
var fight_phase: int = 2
## Fraction of max HP where phase 1 ends.
var phase2_hp_threshold: float = 0.5
## Standing stone pillars of the courtyard: {"pos": Vector3 (car space), "r": radius, "alive": bool}.
var pillars: Array = []
## Seconds he is stunned after running into a pillar, and the share of his max HP the collision costs him.
var pillar_stun_time: float = 4.0
var pillar_hit_damage_fraction: float = 0.04
## Blade hits (in damage points) the grille shield takes before it breaks, and the half-angle in front of him that it covers.
var shield_max_hp: float = 8.0
var shield_block_half_angle: float = 70.0
## Size of the carried grille against the one on the cell.
var shield_scale: float = 0.8
## Asked at the dive's impact: true = Space Nomad is sheltered (in a cell) and the slam does nothing.
var dive_safe_check: Callable
## Enraged (from half health on): the ember in his hide never dies down and his eyes burn brighter.
var enraged: bool = false
var enraged_glow: float = 0.38
var shield_hp: float = 0.0
var _phase_pending: bool = false
var _phase_fired: bool = false
var _stun_time: float = 0.0
var _stun_stars: Node3D
var _all_obs: Array = []
var _shield: Node3D
var _shield_hand: int = -1
var _shield_t: float = 0.0
var _rip_pending: bool = false
var _rip_stand := Vector3.ZERO
var _rip_look := Vector3.ZERO
var _dive_from_y: float = 1.0

var state: int = State.WAITING
var _sky_pending: bool = false
var _sky_done: bool = false
var _sky_t: float = 0.0
var _sky_from := Vector3.ZERO
var _sky_path: Array[Vector3] = []
var _sky_beat: float = 0.0
var _clip_fly: String = ""
var _clip_dive: String = ""
var attack_name: String = ""

var _t: float = 0.0
var _time: float = 0.0
var _pause: float = 1.0
var _hit_done: bool = false
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _fall_v: float = 0.0
var _lunge_dir := Vector3.FORWARD
var _lunge_left: float = 0.0
var _recent_hits: Array[float] = []
var _rig: Node3D
var _inst: Node3D
var _skel: Skeleton3D
var _anim: AnimationPlayer
var _skin: MeshInstance3D
var _hides: Array[MeshInstance3D] = [] # skin and tail: glow, flash and char together
var _axe_mats: Array[StandardMaterial3D] = []
var _axe_tip: Node3D
var _head: int = -1
var _wings: Array[Node3D] = []
var _tail: Node3D
var _spread: float = 0.35
var _spread_to: float = 0.35
var _flap: float = 0.0
var _flap_amp: float = 0.0
var _glow: float = 0.0
var _glow_to: float = 0.0
var _eye_light: OmniLight3D
var _flash_tween: Tween
var _mark: MeshInstance3D
var _mark_mat: ShaderMaterial
var _waves: Array[Dictionary] = []
var _voice: AudioStreamPlayer3D
var _thud: AudioStreamPlayer3D
static var _snd: Dictionary = {}
static var _soft: GradientTexture2D
static var _crack_tex: NoiseTexture2D

func _ready() -> void:
	add_to_group("blade_target")
	preload("res://scripts/enemy_body.gd").register(self, {"pinned": true})
	hp = max_hp
	body_radius = 0.95 * boss_scale
	body_height = BASE_HEIGHT * boss_scale
	position.y += 60.0 # out of the way until he drops in
	child_entered_tree.connect(_hide_small_health_bar)
	_build_model()
	_mark_mat = ShaderMaterial.new()
	_mark_mat.shader = load(DIR + "demon_mark.gdshader")
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	_mark = _flat_mesh(pm, _mark_mat)
	_mark.visible = false
	_voice = _make_audio()
	_thud = _make_audio()
	_make_sounds()
	if show_exact_target_markers:
		show_attack_indicators = true
	_make_fx("demon")
	visible = false
	set_process(false)

func _hide_small_health_bar(n: Node) -> void:
	if String(n.name).begins_with(HEALTH_BAR_NAME):
		(n as Node3D).visible = false

func _k() -> float:
	return boss_scale

# ---------------------------------------------------------------- model

func _build_model() -> void:
	M.register()
	_rig = Node3D.new()
	_rig.name = "DemonRig"
	add_child(_rig)
	var lib := load(CLIPS) as AnimationLibrary
	_inst = (load(String(lib.get_meta("model"))) as PackedScene).instantiate() as Node3D
	_rig.add_child(MixamoModel.fit(_inst, BASE_HEIGHT * boss_scale))
	for old in _inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	_anim = AnimationPlayer.new()
	_inst.add_child(_anim)
	_anim.add_animation_library(&"", lib)
	_anim.playback_default_blend_time = 0.2
	_skel = MixamoModel.skeleton_of(_inst)
	_head = MixamoModel.bone(_skel, "Head")
	var eyes_at: Array[Vector3] = []
	for mi: MeshInstance3D in _inst.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name).to_lower()
		mi.extra_cull_margin = 3.0 * boss_scale
		if n.contains("eyes") and not n.contains("lash"):
			var bb := mi.get_aabb()
			var xf := _rig_xf(mi)
			for sx: float in [0.25, 0.75]:
				eyes_at.append(xf * (bb.position + Vector3(bb.size.x * sx, bb.size.y * 0.5, bb.size.z)))
			mi.visible = false
		elif n.contains("hair") or n.contains("moustache") or n.contains("earring") or n.contains("lash"):
			mi.visible = false
		elif n.contains("body"):
			_skin = mi
			_hides.append(mi)
			_dress_skin(mi)
		elif n.contains("axe"):
			_dress_axe(mi)
		elif n.contains("bottom"):
			_tint_surfaces(mi, Color(0.2, 0.16, 0.13), 0.95, 0.0)
		elif n.contains("shoe"):
			_tint_surfaces(mi, Color(0.13, 0.12, 0.12), 0.7, 0.35)
	_eyes(eyes_at)
	_horns()
	_wing_pair()
	_spines()
	_tail_build()
	_shackles()
	_bind_clips()
	_play("idle")

## auto_bind_best_available_animations: look for flight clips in the library (by name) and use them for the sky dive;
## the fallbacks are the battle cry and the leap / fall of the "land" clip, which every library build has.
func _bind_clips() -> void:
	_clip_fly = ""
	_clip_dive = ""
	if not auto_bind_best_available_animations:
		return
	var names: Array[String] = []
	for n in _anim.get_animation_list():
		names.append(String(n).to_lower())
	for want: String in ["fly", "flying", "hover", "fly_idle", "flap"]:
		if names.has(want):
			_clip_fly = want
			break
	for want: String in ["dive", "fly_dive", "swoop", "dive_attack"]:
		if names.has(want):
			_clip_dive = want
			break

## Transform from a node of the character into rig space (metres, rest pose).
func _rig_xf(n: Node3D) -> Transform3D:
	var holder := _inst.get_parent() as Node3D
	return holder.transform * MixamoModel.relative(n, _inst)

func _bone_rest(bone_name: String) -> Transform3D:
	var b := MixamoModel.bone(_skel, bone_name)
	if b < 0:
		return Transform3D.IDENTITY
	return _rig_xf(_skel) * _skel.get_bone_global_rest(b)

## A node that follows `bone_name`, placed at rig-space `at` (rest pose) with rig-aligned axes; children are in metres.
func _on_bone(bone_name: String, at: Vector3) -> Node3D:
	var b := MixamoModel.bone(_skel, bone_name)
	var attach := BoneAttachment3D.new()
	attach.bone_name = _skel.get_bone_name(maxi(b, 0))
	_skel.add_child(attach)
	attach.bone_idx = maxi(b, 0)
	var anchor := Node3D.new()
	anchor.transform = _bone_rest(bone_name).affine_inverse() * Transform3D(Basis.IDENTITY, at)
	attach.add_child(anchor)
	return anchor

func _mesh_on(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.extra_cull_margin = 2.0
	parent.add_child(mi)
	return mi

static func crack_texture() -> NoiseTexture2D:
	if _crack_tex == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		n.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
		n.frequency = 0.012
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
		_crack_tex = NoiseTexture2D.new()
		_crack_tex.width = 512
		_crack_tex.height = 512
		_crack_tex.seamless = true
		_crack_tex.noise = n
	return _crack_tex

func _dress_skin(mi: MeshInstance3D) -> void:
	for s in mi.mesh.get_surface_count():
		var src := mi.get_active_material(s) as StandardMaterial3D
		if s == 0:
			var m := ShaderMaterial.new()
			m.shader = load(DIR + "demon_skin.gdshader")
			if src != null and src.albedo_texture != null:
				m.set_shader_parameter("skin_tex", src.albedo_texture)
			m.set_shader_parameter("crack_tex", crack_texture())
			mi.set_surface_override_material(s, m)
		else:
			var d := StandardMaterial3D.new()
			d.albedo_color = Color(0.08, 0.04, 0.03)
			d.roughness = 0.4
			mi.set_surface_override_material(s, d)

## His own battle axe, rust-eaten and black along the edge; an empty node at the far end of the head marks where it strikes.
func _dress_axe(mi: MeshInstance3D) -> void:
	for s in mi.mesh.get_surface_count():
		var src := mi.get_active_material(s) as StandardMaterial3D
		var m := (src.duplicate() as StandardMaterial3D) if src != null else StandardMaterial3D.new()
		m.albedo_color = Color(0.66, 0.44, 0.31)
		m.roughness = 0.74
		m.metallic = 0.55
		m.emission_enabled = true
		m.emission = EMBER
		m.emission_energy_multiplier = 0.0
		mi.set_surface_override_material(s, m)
		_axe_mats.append(m)
	# Head = the end of the axe farthest from the hand.
	var bb := mi.get_aabb()
	var xf := _rig_xf(mi)
	var hand := _bone_rest("RightHand").origin
	var long_axis := 0
	for a in 3:
		if bb.size[a] > bb.size[long_axis]:
			long_axis = a
	var c := bb.get_center()
	var e0 := c
	var e1 := c
	e0[long_axis] = bb.position[long_axis]
	e1[long_axis] = bb.end[long_axis]
	var p0 := xf * e0
	var p1 := xf * e1
	_axe_tip = _on_bone("RightHand", p0 if p0.distance_to(hand) > p1.distance_to(hand) else p1)

func _tint_surfaces(mi: MeshInstance3D, col: Color, rough: float, metal: float) -> void:
	for s in mi.mesh.get_surface_count():
		var src := mi.get_active_material(s) as StandardMaterial3D
		var m := (src.duplicate() as StandardMaterial3D) if src != null else StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = rough
		m.metallic = metal
		mi.set_surface_override_material(s, m)

func _eyes(at: Array[Vector3]) -> void:
	var u := _k()
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.albedo_color = Color(2.8, 0.75, 0.2)
	var sm := SphereMesh.new()
	sm.radius = 0.032 * u
	sm.height = 0.04 * u
	sm.radial_segments = 10
	sm.rings = 5
	sm.material = em
	if at.is_empty():
		var h := _bone_rest("Head").origin
		at = [h + Vector3(0.08, 0.12, 0.2) * u, h + Vector3(-0.08, 0.12, 0.2) * u]
	for p in at:
		_mesh_on(_on_bone("Head", p), sm)
	_eye_light = OmniLight3D.new()
	_eye_light.light_color = Color(1.0, 0.45, 0.15)
	_eye_light.light_energy = 0.9
	_eye_light.omni_range = 2.6 * u
	_on_bone("Head", (at[0] + at[1]) * 0.5 + Vector3(0, 0, 0.25 * u)).add_child(_eye_light)

## Curled, ridged horns from the brow, sweeping out, back and up to forward-hooked points; two lower tusks.
func _horns() -> void:
	var u := _k()
	var head := _bone_rest("Head").origin
	var top := _bone_rest("HeadTop_End").origin
	var hh := maxf(top.y - head.y, 0.3 * u)
	var hm := StandardMaterial3D.new()
	hm.vertex_color_use_as_albedo = true
	hm.albedo_color = Color(0.2, 0.17, 0.15)
	hm.roughness = 0.42
	hm.rim_enabled = true
	hm.rim = 0.25
	Kit._mats[&"demon_horn"] = hm
	var k := Kit.new()
	for s: float in [-1.0, 1.0]:
		var b := Vector3(s * 0.34 * hh, head.y + 0.72 * hh, head.z + 0.18 * hh)
		var path := PackedVector3Array([b, b + Vector3(s * 0.22, 0.07, -0.07) * u, b + Vector3(s * 0.42, 0.24, -0.13) * u,
			b + Vector3(s * 0.52, 0.48, -0.06) * u, b + Vector3(s * 0.46, 0.69, 0.1) * u, b + Vector3(s * 0.32, 0.79, 0.25) * u])
		var pts := Kit.smooth(path, 6)
		k.tint = Color(1, 1, 1)
		k.tube(&"demon_horn", pts, 0.085 * u, 0.008 * u, 10)
		# Growth ridges, fading toward the tip.
		for i in range(2, pts.size() - 6, 2):
			var f := float(i) / pts.size()
			var dir := (pts[i + 1] - pts[i - 1]).normalized()
			k.tint = Color(0.8, 0.77, 0.74)
			k.ring(&"demon_horn", pts[i], dir, lerpf(0.082, 0.02, f) * u, 0.005 * u * (1.0 - f), 12, 4)
		# Tusk from the jaw, curving up past the cheek.
		var jaw := Vector3(s * 0.22 * hh, head.y - 0.05 * hh, head.z + 0.42 * hh)
		k.tint = Color(1.6, 1.5, 1.3)
		k.tube(&"demon_horn", Kit.smooth(PackedVector3Array([jaw, jaw + Vector3(s * 0.05, 0.1, 0.07) * u, jaw + Vector3(s * 0.1, 0.24, 0.06) * u]), 4), 0.04 * u, 0.004 * u, 8)
	k.tint = Color(1, 1, 1)
	var mi := _mesh_on(_on_bone("Head", Vector3.ZERO), k.one_mesh())
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

## Ragged bat wings on the upper back. Each hangs from a pivot the boss turns to fold, spread and beat them.
func _wing_pair() -> void:
	var u := _k()
	var sp := _bone_rest("Spine2").origin
	var mem := StandardMaterial3D.new()
	mem.albedo_color = Color(0.3, 0.12, 0.09)
	mem.albedo_texture = crack_texture()
	mem.uv1_scale = Vector3(0.6, 0.6, 1.0)
	mem.roughness = 0.82
	mem.cull_mode = BaseMaterial3D.CULL_DISABLED
	mem.backlight_enabled = true
	mem.backlight = Color(0.55, 0.12, 0.05)
	mem.rim_enabled = true
	mem.rim = 0.3
	var bone_m := StandardMaterial3D.new()
	bone_m.vertex_color_use_as_albedo = true
	bone_m.albedo_color = Color(0.26, 0.23, 0.22)
	bone_m.roughness = 0.6
	Kit._mats[&"demon_wingbone"] = bone_m
	for s: float in [-1.0, 1.0]:
		var anchor := _on_bone("Spine2", Vector3(s * 0.3 * u, sp.y + 0.32 * u, sp.z - 0.3 * u))
		var pivot := Node3D.new()
		pivot.name = "Wing%s" % ("L" if s > 0 else "R")
		pivot.set_meta("side", s)
		anchor.add_child(pivot)
		_wings.append(pivot)
		var S := Vector3.ZERO
		var E := Vector3(s * 0.95, 0.75, -0.45) * u
		var W := Vector3(s * 1.9, 1.45, -0.55) * u
		var tips := [Vector3(s * 3.35, 0.95, -0.75) * u, Vector3(s * 3.05, -0.2, -0.8) * u, Vector3(s * 2.35, -1.05, -0.7) * u, Vector3(s * 1.4, -1.5, -0.55) * u]
		var B := Vector3(s * 0.12, -1.3, -0.1) * u
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var edge := tips.duplicate()
		edge.append(B)
		for i in edge.size() - 1:
			var a: Vector3 = edge[i]
			var b: Vector3 = edge[i + 1]
			var ctrl := ((a + b) * 0.5).lerp(W if i < edge.size() - 2 else E, 0.24)
			var fan_from := W if i < edge.size() - 2 else E
			var prev := a
			for q in range(1, 7):
				var f := q / 6.0
				var p := a * (1.0 - f) * (1.0 - f) + ctrl * 2.0 * (1.0 - f) * f + b * f * f
				p += Vector3(0, 0, -0.12 * u) * sin(f * PI) # membrane billows back a little
				_tri(st, fan_from, prev, p, u)
				prev = p
		_tri(st, E, W, tips[3], u)
		_tri(st, S, E, B, u)
		st.generate_normals()
		var mm := st.commit()
		var wmi := _mesh_on(pivot, mm)
		wmi.material_override = mem
		wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# Arm bones, finger struts and the thumb claw.
		var k := Kit.new()
		k.tint = Color(1, 1, 1)
		k.tube(&"demon_wingbone", Kit.smooth(PackedVector3Array([S, E, W]), 5), 0.1 * u, 0.055 * u, 8)
		for t: Vector3 in tips:
			k.tube(&"demon_wingbone", PackedVector3Array([W, W.lerp(t, 0.5) + Vector3(0, 0.05, -0.04) * u, t]), 0.05 * u, 0.012 * u, 6)
		k.ball(&"demon_wingbone", W, Vector3.ONE * 0.08 * u, 8, 5)
		k.tint = Color(1.4, 1.35, 1.25)
		k.tube(&"demon_horn", Kit.smooth(PackedVector3Array([W, W + Vector3(s * 0.05, 0.22, 0.05) * u, W + Vector3(s * 0.02, 0.32, 0.18) * u]), 3), 0.035 * u, 0.004 * u, 6)
		_mesh_on(pivot, k.one_mesh())
	_pose_wings()

func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, u: float) -> void:
	for p in [a, b, c]:
		st.set_uv(Vector2(p.x, p.y) / maxf(u, 0.01))
		st.add_vertex(p)

func _pose_wings() -> void:
	for w in _wings:
		var s := float(w.get_meta("side"))
		var fold := 1.0 - _spread
		w.rotation = Vector3(0.25 * fold, s * -1.0 * fold, s * (lerpf(-0.45, 0.12, _spread) + _flap))
		w.scale = Vector3(lerpf(0.62, 1.0, _spread), 1.0, 1.0)

## Spines down the back and over the shoulders and forearms.
func _spines() -> void:
	var u := _k()
	var spine_m := &"demon_horn"
	for bn: String in ["Spine", "Spine1", "Spine2", "Neck"]:
		var r := _bone_rest(bn).origin
		var k := Kit.new()
		k.tint = Color(0.9, 0.86, 0.82)
		for e: float in [-1.0, 1.0]:
			var base := r + Vector3(e * 0.11 * u, 0.0, -0.24 * u)
			k.cyl(spine_m, base, base + Vector3(e * 0.06, 0.16, -0.3) * u, 0.055 * u, 0.0, 7, true)
		var mid := r + Vector3(0, 0.08 * u, -0.27 * u)
		k.cyl(spine_m, mid, mid + Vector3(0, 0.2, -0.36) * u, 0.06 * u, 0.0, 7, true)
		_mesh_on(_on_bone(bn, Vector3.ZERO), k.one_mesh())
	for side in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		var sh := _bone_rest(side + "Arm").origin
		var k := Kit.new()
		k.tint = Color(0.9, 0.86, 0.82)
		for i in 3:
			var base := sh + Vector3(s * (0.05 + i * 0.12), 0.16, -0.04 * i) * u
			k.cyl(spine_m, base, base + Vector3(s * 0.08, 0.26 - i * 0.05, -0.1) * u, 0.05 * u, 0.0, 7, true)
		_mesh_on(_on_bone(side + "Arm", Vector3.ZERO), k.one_mesh())
		var fa := _bone_rest(side + "ForeArm").origin
		var hand := _bone_rest(side + "Hand").origin
		var k2 := Kit.new()
		k2.tint = Color(0.9, 0.86, 0.82)
		for i in 3:
			var base := fa.lerp(hand, 0.25 + i * 0.22) + Vector3(0, -0.02, -0.07) * u
			k2.cyl(spine_m, base, base + Vector3(s * 0.06, 0.02, -0.2) * u, 0.035 * u, 0.0, 6, true)
		_mesh_on(_on_bone(side + "ForeArm", Vector3.ZERO), k2.one_mesh())

## A long tail with a row of spines, swaying from the hips.
func _tail_build() -> void:
	var u := _k()
	var hips := _bone_rest("Hips").origin
	var anchor := _on_bone("Hips", hips + Vector3(0, -0.05, -0.28) * u)
	_tail = Node3D.new()
	anchor.add_child(_tail)
	var path := Kit.smooth(PackedVector3Array([Vector3.ZERO, Vector3(0.0, -0.35, -0.8) * u, Vector3(0.18, -1.2, -1.45) * u,
		Vector3(0.42, -1.85, -1.75) * u, Vector3(0.75, -2.08, -1.55) * u, Vector3(0.95, -2.1, -1.15) * u]), 6)
	var k := Kit.new()
	var tail_m := StandardMaterial3D.new()
	tail_m.vertex_color_use_as_albedo = true
	tail_m.albedo_color = Color(0.3, 0.29, 0.3)
	tail_m.roughness = 0.85
	Kit._mats[&"demon_tail"] = tail_m
	k.tint = Color(1, 1, 1)
	k.tube(&"demon_tail", path, 0.16 * u, 0.02 * u, 10)
	for i in range(2, path.size() - 3, 3):
		var f := float(i) / path.size()
		var dir := (path[i + 1] - path[i - 1]).normalized()
		var up := dir.cross(Vector3.RIGHT).normalized()
		if up.y < 0.0:
			up = -up
		k.tint = Color(0.9, 0.86, 0.82)
		k.cyl(&"demon_horn", path[i], path[i] + (up * 0.22 - dir * 0.1) * u * (1.0 - f * 0.7), 0.05 * u * (1.0 - f * 0.6), 0.0, 6, true)
	var mi := _mesh_on(_tail, k.one_mesh())
	var tm := ShaderMaterial.new()
	tm.shader = load(DIR + "demon_skin.gdshader")
	tm.set_shader_parameter("crack_tex", crack_texture())
	tm.set_shader_parameter("crack_scale", 1.3)
	tm.set_shader_parameter("hide", Vector3(0.3, 0.29, 0.3))
	tm.set_shader_parameter("hide_dark", Vector3(0.12, 0.115, 0.12))
	mi.set_surface_override_material(0, tm)
	_hides.append(mi)

## Iron cuffs from the asylum still locked on his wrists, each trailing a broken length of chain.
func _shackles() -> void:
	var u := _k()
	for side in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		var fa := _bone_rest(side + "ForeArm").origin
		var hand := _bone_rest(side + "Hand").origin
		var at := fa.lerp(hand, 0.82)
		var axis := (hand - fa).normalized()
		var k := Kit.new()
		k.tint = Color(0.5, 0.45, 0.42)
		k.ring(M.IRON, at, axis, 0.14 * u, 0.04 * u, 16, 6)
		k.ring(M.IRON, at + axis * 0.07 * u, axis, 0.135 * u, 0.025 * u, 16, 5)
		k.ring(M.IRON, at + Vector3(0, -0.16, 0) * u, Vector3(0, 0, 1), 0.05 * u, 0.016 * u, 10, 4)
		k.chain(at + Vector3(0, -0.2, 0) * u, at + Vector3(s * 0.12, -1.05, 0.1) * u, 0.0, 0.085 * u, M.IRON)
		k.tint = Color(1, 1, 1)
		_mesh_on(_on_bone(side + "Hand", Vector3.ZERO), k.one_mesh())

# ---------------------------------------------------------------- helpers

## Effect mesh that stays put in the world while he moves.
func _flat_mesh(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

func _player_ok() -> bool:
	return player != null and is_instance_valid(player) and bool(player.get("controls_enabled"))

func _flat_to_player() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3(0.0, 0.0, 1000.0)
	var p := player.global_position - global_position
	p.y = 0.0
	return p

func _flat_gap(at: Vector3) -> float:
	return Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length()

func _player_low(extra: float = 0.0) -> bool:
	return player.global_position.y < floor_y + 2.2 + extra

func _forward() -> Vector3:
	return Vector3(sin(rotation.y), 0.0, cos(rotation.y))

func _angle_to(dir: Vector3) -> float:
	return wrapf(atan2(dir.x, dir.z) - rotation.y, -PI, PI)

func _face(dir: Vector3, delta: float, degrees_per_s: float) -> void:
	if dir.length_squared() > 0.0001:
		var m := deg_to_rad(degrees_per_s) * delta
		rotation.y += clampf(_angle_to(dir), -m, m)

func _play(clip: String, from_second: float = 0.0, blend: float = 0.2) -> void:
	_anim.speed_scale = 1.0
	_anim.play(StringName(clip), maxf(blend, animation_blend_min))
	_anim.seek(from_second, false)

func _keep(clip: String, speed: float) -> void:
	if _anim.current_animation != clip:
		_anim.play(StringName(clip), 0.25)
	_anim.speed_scale = speed

func _clip_t() -> float:
	return _anim.current_animation_position if _anim.current_animation != "" else 1.0e6

func _enter(s: int) -> void:
	state = s
	_t = 0.0

func _tick(delta: float, per_second: float) -> bool:
	return int(_t * per_second) != int((_t - delta) * per_second)

func _bone_pos(b: int) -> Vector3:
	return (_skel.global_transform * _skel.get_bone_global_pose(b)).origin

## Keeps a spot on the canal floor: inside the walls and out of the rubble.
func _on_floor(p: Vector3) -> Vector3:
	var obs: Array = obstacles if state == State.LUNGE else _all_obs # a lunge runs straight into the pillars
	for pass_n in 2:
		for o: Array in obs:
			var d := p - (o[0] as Vector3)
			d.y = 0.0
			var r := float(o[1]) + 0.5 * _k()
			if d.length() < r:
				p += (d.normalized() if d.length() > 0.01 else Vector3.RIGHT) * (r - d.length())
		p.x = clampf(p.x, bounds.position.x, bounds.end.x)
		p.z = clampf(p.z, bounds.position.y, bounds.end.y)
	p.y = floor_y
	return p

func _steer(to: Vector3) -> Vector3:
	var dir := to.normalized()
	for o: Array in _all_obs:
		var d := (o[0] as Vector3) - position
		d.y = 0.0
		var r := float(o[1]) + 0.6 * _k()
		var along := d.dot(dir)
		if along <= 0.0 or along > to.length() or d.length() > r + 2.5:
			continue
		if (d - dir * along).length() < r:
			var tangent := Vector3(-d.z, 0.0, d.x).normalized()
			if tangent.dot(dir) < 0.0:
				tangent = -tangent
			return (tangent + dir * 0.15).normalized()
	return dir

func _lane_clear(dir: Vector3, length: float) -> bool:
	for o: Array in obstacles:
		var d := (o[0] as Vector3) - position
		d.y = 0.0
		var along := clampf(d.dot(dir), 0.0, length)
		if (d - dir * along).length() < float(o[1]) + 0.45 * _k():
			return false
	return true

# ---------------------------------------------------------------- entrance

## Falls from `from` (car space, high above the shaft) onto `to` on the canal floor.
func drop_in(from: Vector3, to: Vector3) -> void:
	if state != State.WAITING and state != State.HELD:
		return
	visible = true
	alive = true
	set_process(true)
	_rebuild_obs()
	_mark.visible = false
	_reset_windup_pose()
	_to = _on_floor(to)
	_from = from
	position = from
	_fall_v = 0.0
	if player != null and is_instance_valid(player):
		var d := player.global_position - _to
		rotation.y = atan2(d.x, d.z)
	_spread_to = 1.0
	_enter(State.DROP)
	_play("land", LAND_AIR, 0.0)
	var fall_time := sqrt(2.0 * maxf(from.y - _to.y, 0.5) / GRAVITY)
	_anim.speed_scale = (LAND_TOUCH - LAND_AIR) / maxf(fall_time, 0.1)
	_say("roar", 2.0)
	hp_changed.emit(hp, max_hp)

func _update_drop(delta: float) -> void:
	_fall_v += GRAVITY * delta
	var y := position.y - _fall_v * delta
	var total := maxf(_from.y - _to.y, 0.01)
	var f := clampf((_from.y - y) / total, 0.0, 1.0)
	position = Vector3(lerpf(_from.x, _to.x, f), y, lerpf(_from.z, _to.z, f))
	_flap_amp = 0.25
	if y > _to.y:
		return
	position = _to
	_anim.speed_scale = 1.0
	_impact("slam")
	shake.emit(1.0)
	touched_down.emit()
	_dust(position, 160, 2.6 * _k(), 7.5)
	_rocks(position, 40, 9.0)
	_start_wave(position, false)
	if _player_ok() and _flat_gap(position) < 2.6 * _k() and _player_low():
		hit_player.emit(self, damage * 0.5)
	_flap_amp = 0.0
	_enter(State.LAND)

func _update_land(_delta: float) -> void:
	if _clip_t() >= LAND_END:
		landed.emit()
		_enter(State.ROAR)
		_play("roar", ROAR_FROM, 0.3)
		_hit_done = false

func _update_roar(delta: float) -> void:
	_face(_flat_to_player(), delta, 90.0)
	var t := _clip_t()
	_spread_to = 1.0
	if not _hit_done and t >= ROAR_PEAK:
		_hit_done = true
		_say("roar", 6.0)
		_glow_to = 1.0
		_dust(position + _forward() * 1.2 * _k(), 50, 1.6 * _k(), 3.5)
	if _hit_done and t < ROAR_END - 0.4:
		shake.emit(0.4)
		_flap_amp = 0.18
	if t >= ROAR_END:
		_glow_to = 0.0
		_flap_amp = 0.0
		_spread_to = 0.35
		_pause = 0.6
		_enter(State.CHASE)

# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	_time += delta
	_update_waves(delta)
	_glow = lerpf(_glow, maxf(_glow_to, enraged_glow if enraged and alive else 0.0), clampf(6.0 * delta, 0.0, 1.0))
	for h in _hides:
		h.set_instance_shader_parameter("glow", _glow)
	for m in _axe_mats:
		m.emission_energy_multiplier = _glow * 0.35
	if _eye_light != null:
		_eye_light.light_energy = 0.9 + 1.6 * _glow
	_spread = lerpf(_spread, _spread_to, clampf(4.0 * delta, 0.0, 1.0))
	_flap = sin(_time * 9.0) * _flap_amp + sin(_time * 1.3) * 0.03
	_pose_wings()
	if _tail != null:
		_tail.rotation = Vector3(0.06 * sin(_time * 1.1), 0.22 * sin(_time * 0.9), 0.0)
	if _rig != null:
		var pk := clampf(delta * 9.0, 0.0, 1.0)
		_rig.rotation.x = lerpf(_rig.rotation.x, _pose_pitch, pk)
		_rig.rotation.y = lerpf(_rig.rotation.y, _pose_yaw, pk)
		_rig.rotation.z = lerpf(_rig.rotation.z, _pose_roll, pk)
		_rig.position.y = lerpf(_rig.position.y, -_pose_dip, pk)
	_update_shield(delta)
	if not alive:
		return
	_t += delta
	_pause -= delta
	if _phase_pending and (state == State.CHASE or state == State.RECOVER or state == State.STUN):
		_phase_pending = false
		_hide_stars()
		hold()
		half_health.emit()
	elif _rip_pending and (state == State.CHASE or state == State.RECOVER):
		_rip_pending = false
		_mark.visible = false
		attack_name = "RIP"
		_enter(State.RIP_WALK)
	elif _sky_pending and (state == State.CHASE or state == State.RECOVER):
		_start_sky()
	match state:
		State.HELD:
			pass
		State.STUN:
			_update_stun(delta)
		State.RIP_WALK:
			_update_rip_walk(delta)
		State.RIP:
			_update_rip(delta)
		State.SKY_LAUNCH:
			_update_sky_launch(delta)
		State.SKY_HOLD:
			_update_sky_hold(delta)
		State.SKY_DIVE:
			_update_sky_dive(delta)
		State.SKY_LAND:
			_flap_amp = maxf(_flap_amp - delta, 0.0)
			if _clip_t() >= LAND_END:
				_recover()
		State.DROP:
			_update_drop(delta)
		State.LAND:
			_update_land(delta)
		State.ROAR:
			_update_roar(delta)
		State.CHASE:
			_update_chase(delta)
		State.CLEAVE:
			_update_cleave(delta)
		State.LUNGE_WINDUP:
			_update_lunge_windup(delta)
		State.LUNGE:
			_update_lunge(delta)
		State.SWEEP:
			_update_sweep(delta)
		State.BLAST:
			_update_blast(delta)
		State.RECOVER:
			_keep("idle", 1.3)
			_face(_flat_to_player(), delta, 55.0)
			if _spammed():
				_start_attack("DEMON ROAR")
			elif _t >= RECOVER_TIME:
				_pause = ATTACK_PAUSE
				_enter(State.CHASE)

func _update_chase(delta: float) -> void:
	if not _player_ok():
		_keep("idle", 1.0)
		return
	var to := _flat_to_player()
	var dist := to.length()
	# Off his floor (after the grille, or shoved by a pillar): he walks back onto it instead of snapping there.
	var home := _on_floor(position)
	var back := Vector3(home.x - position.x, 0.0, home.z - position.z)
	if back.length() > 0.4:
		_face(back, delta, 260.0)
		position += back.normalized() * minf(move_speed * 1.8 * delta, back.length())
		position.y = floor_y
		_keep("walk", clampf(move_speed * 1.8 / (WALK_REF * _k()), 0.45, 2.2))
		return
	if _spammed():
		_start_attack("DEMON ROAR")
		return
	if _pause <= 0.0 and absf(rad_to_deg(_angle_to(to))) < 40.0:
		_start_attack(_pick_attack(dist))
		return
	if dist < 2.2 * _k():
		_keep("idle", 1.2)
		_face(to, delta, maxf(120.0, tracking_turn_rate))
		return
	var running := dist > 11.0
	var speed := move_speed * (1.8 if running else 1.0)
	var dir := _steer(to)
	if _pause <= 0.0:
		dir = to.normalized()
	_face(dir, delta, maxf(150.0, tracking_turn_rate))
	position = _on_floor(position + dir * speed * delta)
	_keep("run" if running else "walk", clampf(speed / ((RUN_REF if running else WALK_REF) * _k()), 0.45, 2.2))

## Blade hits landed in the last SPAM_WINDOW seconds while he is close: he answers with the roar.
func _spammed() -> bool:
	while not _recent_hits.is_empty() and _time - _recent_hits[0] > SPAM_WINDOW:
		_recent_hits.pop_front()
	return _recent_hits.size() >= SPAM_HITS and _player_ok() and _flat_to_player().length() < BLAST_RADIUS * _k()

func _pick_attack(dist: float) -> String:
	var fits: Array[String] = []
	if dist < SWEEP_RANGE * _k():
		fits = ["DEMON SWEEP", "GREATAXE CLEAVE", "DEMON SWEEP"]
	elif dist < 8.0 * _k():
		fits = ["GREATAXE CLEAVE", "WINGED LUNGE"]
	else:
		fits = ["WINGED LUNGE"]
	if not _lane_clear(_flat_to_player().normalized(), minf(dist + 1.0, 18.0)):
		fits.erase("WINGED LUNGE")
	if fits.is_empty():
		fits = ["GREATAXE CLEAVE"]
	if fits.size() > 1:
		fits.erase(attack_name)
	return fits.pick_random()

func _start_attack(a: String) -> void:
	attack_name = a
	_hit_done = false
	_glow_to = 1.0
	match a:
		"GREATAXE CLEAVE":
			_enter(State.CLEAVE)
			_play("jump_slam", 0.0, 0.15)
			_spread_to = 0.12 # wings folded tight back so the overhead axe silhouette reads clearly
			_flap_amp = 0.0
			_show_circle(_cleave_point(), CLEAVE_RADIUS * _k(), 180.0)
		"WINGED LUNGE":
			_enter(State.LUNGE_WINDUP)
			_play("battlecry", 0.2, 0.2)
			_spread_to = 1.0
			_aim_lunge()
		"DEMON SWEEP":
			_enter(State.SWEEP)
			_play("sweep", 0.0, 0.15)
			_spread_to = 0.55
			_flap_amp = 0.08
			_show_circle(position, SWEEP_RANGE * _k(), SWEEP_HALF_ANGLE)
		"DEMON ROAR":
			_recent_hits.clear()
			_enter(State.BLAST)
			_play("roar", ROAR_FROM + 0.25, 0.15)
			_spread_to = 1.0
			_flap_amp = 0.12
			_show_circle(position, BLAST_RADIUS * _k(), 180.0)
	_telegraph_attack(a)
	attack_started.emit(a)

func _recover() -> void:
	_mark.visible = false
	_reset_windup_pose()
	_set_demon_tint(Color(1.0, 0.45, 0.15))
	_glow_to = 0.0
	_flap_amp = 0.0
	_spread_to = 0.35
	_enter(State.RECOVER)

# ---------------------------------------------------------------- floor markers

func _show_circle(at: Vector3, radius: float, half_deg: float) -> void:
	_mark_mat.set_shader_parameter("shape", 0)
	_mark_mat.set_shader_parameter("half_angle", deg_to_rad(half_deg) if half_deg < 179.0 else 4.0)
	_mark_mat.set_shader_parameter("fill", 0.0)
	_mark.global_rotation = Vector3(0.0, global_rotation.y, 0.0)
	_mark.scale = Vector3(radius, 1.0, radius)
	_mark.global_position = Vector3(at.x, global_position.y + 0.06, at.z) if at != position else Vector3(global_position.x, global_position.y + 0.06, global_position.z)
	_mark.visible = false

func _fill(v: float) -> void:
	_mark_mat.set_shader_parameter("fill", clampf(v, 0.0, 1.0))

func _cleave_point() -> Vector3:
	return position + _forward() * 2.7 * _k()

# ---------------------------------------------------------------- GREATAXE CLEAVE

func _update_cleave(delta: float) -> void:
	var t := _clip_t()
	_anim.speed_scale = CLEAVE_TOP / maxf(_cleave_wind(), 0.2) if t < CLEAVE_TOP else 1.0
	if _hit_done:
		if t >= CLEAVE_END:
			_recover()
		return
	var uc := clampf(t / maxf(CLEAVE_TOP, 0.01), 0.0, 1.0) if t < CLEAVE_TOP else 0.0
	_pose_pitch = -0.22 * uc
	_pose_yaw = -0.16 * uc
	_pose_roll = 0.08 * uc
	_pose_dip = 0.0
	_fill(_t / (_cleave_wind() + (CLEAVE_HIT - CLEAVE_TOP)))
	if t < CLEAVE_TOP * 0.85:
		_face(_flat_to_player(), delta, tracking_turn_rate)
	var at := _cleave_point()
	_mark.global_rotation = Vector3(0.0, global_rotation.y, 0.0)
	_mark.global_position = _local_to_world(Vector3(at.x, position.y, at.z)) + Vector3(0, 0.06, 0)
	if t >= CLEAVE_HIT:
		_hit_done = true
		_mark.visible = false
		_reset_windup_pose()
		var hit := at
		if _axe_tip != null:
			var tip := (get_parent() as Node3D).to_local(_axe_tip.global_position) if get_parent() is Node3D else _axe_tip.global_position
			if Vector2(tip.x - position.x, tip.z - position.z).length() > 1.0 * _k():
				hit = Vector3(tip.x, floor_y, tip.z)
		_impact("slam")
		shake.emit(0.9)
		_dust(hit, 110, 1.4 * _k(), 6.5)
		_rocks(hit, 30, 8.5)
		_sfx_accent("debris", hit, 4.0)
		var hit_w := _local_to_world(at) # damage where the circle was marked; the dust follows the real axe head
		var struck := _player_ok() and Vector2(player.global_position.x - hit_w.x, player.global_position.z - hit_w.z).length() <= CLEAVE_RADIUS * _k() and _player_low()
		if struck:
			hit_player.emit(self, damage)
		_start_wave(at, not struck) # one blow per cleave: the ring can't hit someone the axe just hit

func _local_to_world(p: Vector3) -> Vector3:
	var par := get_parent() as Node3D
	return par.to_global(p) if par != null else p

func _start_wave(at: Vector3, hurts: bool) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load(DIR + "demon_wave.gdshader")
	var cm := CylinderMesh.new()
	cm.top_radius = 1.04
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 72
	cm.cap_top = false
	cm.cap_bottom = false
	var ring := _flat_mesh(cm, mat)
	var w_at := _local_to_world(Vector3(at.x, floor_y, at.z))
	ring.global_position = w_at + Vector3(0, WAVE_HEIGHT * 0.7, 0)
	_waves.append({"node": ring, "mat": mat, "r": 0.5 * _k(), "hit": not hurts, "at": w_at})

func _update_waves(delta: float) -> void:
	for i in range(_waves.size() - 1, -1, -1):
		var w := _waves[i]
		var r := float(w.r) + WAVE_SPEED * delta
		w.r = r
		var node: MeshInstance3D = w.node
		node.scale = Vector3(r, WAVE_HEIGHT * 1.4, r)
		(w.mat as ShaderMaterial).set_shader_parameter("strength", clampf((WAVE_REACH - r) / 3.0, 0.0, 1.0))
		var at: Vector3 = w.at
		if not w.hit and alive and _player_ok() and absf(Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length() - r) < 0.5:
			var grounded := player is CharacterBody3D and (player as CharacterBody3D).is_on_floor()
			if grounded or player.global_position.y < at.y + 0.3:
				w.hit = true
				hit_player.emit(self, damage * 0.55)
		if r >= WAVE_REACH:
			node.queue_free()
			_waves.remove_at(i)

# ---------------------------------------------------------------- WINGED LUNGE

func _aim_lunge() -> void:
	var to := _flat_to_player()
	_lunge_dir = to.normalized() if to.length() > 0.1 else _forward()
	var want := clampf(to.length() + 5.0, 9.0, 24.0)
	_lunge_left = 0.5
	while _lunge_left < want:
		var p := position + _lunge_dir * (_lunge_left + 0.25)
		if not bounds.has_point(Vector2(p.x, p.z)):
			break
		_lunge_left += 0.25
	var length := _lunge_left + LUNGE_HALF_WIDTH
	var mid := position + _lunge_dir * length * 0.5
	_mark_mat.set_shader_parameter("shape", 1)
	_mark_mat.set_shader_parameter("lane_length", length)
	_mark_mat.set_shader_parameter("fill", 0.0)
	var yaw_w := atan2(_lunge_dir.x, _lunge_dir.z) + (get_parent() as Node3D).global_rotation.y
	_mark.global_rotation = Vector3(0.0, yaw_w, 0.0)
	_mark.scale = Vector3(LUNGE_HALF_WIDTH * _k(), 1.0, length * 0.5)
	_mark.global_position = _local_to_world(Vector3(mid.x, floor_y, mid.z)) + Vector3(0, 0.06, 0)
	_mark.visible = false

func _update_lunge_windup(delta: float) -> void:
	var lw := _lunge_wind()
	var ul := clampf(_t / maxf(lw, 0.01), 0.0, 1.0)
	_pose_pitch = 0.24 * ul
	_pose_yaw = 0.0
	_pose_roll = 0.0
	_pose_dip = 0.20 * ul
	_fill(_t / lw)
	shake.emit(0.15)
	_flap_amp = 0.38
	if _t < lw * 0.8: # tracks almost to the moment he commits
		_face(_flat_to_player(), delta, maxf(200.0, tracking_turn_rate))
		_aim_lunge()
	else:
		_face(_lunge_dir, delta, 300.0)
	if _t >= lw:
		_mark.visible = false
		_reset_windup_pose()
		_hit_done = false
		_enter(State.LUNGE)
		_say("roar", 3.0)
		_impact("whoosh")

func _update_lunge(delta: float) -> void:
	_keep("run", 2.4)
	_face(_lunge_dir, delta, 500.0)
	_flap_amp = 0.55
	var step := minf(lunge_speed * delta, _lunge_left)
	position = _on_floor(position + _lunge_dir * step)
	position.y = floor_y + 0.35 * _k() * sin(clampf(_t * 2.0, 0.0, 1.0) * PI) # half-borne on the wingbeats
	_lunge_left -= step
	if fight_phase == 1:
		for i in pillars.size():
			var pl: Dictionary = pillars[i]
			if not bool(pl.alive):
				continue
			var pd := (pl.pos as Vector3) - position
			pd.y = 0.0
			if pd.length() < float(pl.r) + 0.95 * _k():
				_hit_pillar(i)
				return
	if _tick(delta, 10.0):
		_dust(Vector3(position.x, floor_y, position.z), 14, 1.0 * _k(), 3.5)
		shake.emit(0.3)
	if not _hit_done and _player_ok() and _flat_to_player().length() < (LUNGE_HALF_WIDTH + 0.3) * _k() and _player_low(0.6):
		_hit_done = true
		hit_player.emit(self, damage * 0.9)
	if _lunge_left <= 0.01:
		position.y = floor_y
		_impact("slam")
		_dust(position + _forward() * 0.6 * _k(), 60, 1.6 * _k(), 5.5)
		shake.emit(0.5)
		_recover()

# ---------------------------------------------------------------- DEMON SWEEP

func _update_sweep(delta: float) -> void:
	var t := _clip_t()
	_anim.speed_scale = SWEEP_BACK / maxf(_sweep_wind(), 0.2) if t < SWEEP_BACK else 1.0
	if _hit_done:
		if t >= SWEEP_END:
			_recover()
		return
	var usw := clampf(t / maxf(SWEEP_BACK, 0.01), 0.0, 1.0) if t < SWEEP_BACK else 0.0
	_pose_pitch = 0.08 * usw
	_pose_yaw = -0.38 * usw
	_pose_roll = 0.14 * usw
	_pose_dip = 0.10 * usw
	_fill(_t / (_sweep_wind() + SWEEP_HIT - SWEEP_BACK))
	if t < SWEEP_BACK:
		_face(_flat_to_player(), delta, tracking_turn_rate)
		_mark.global_rotation = Vector3(0.0, global_rotation.y, 0.0)
		_mark.global_position = Vector3(global_position.x, global_position.y + 0.06, global_position.z)
	if t >= SWEEP_HIT:
		_hit_done = true
		_mark.visible = false
		_reset_windup_pose()
		_impact("whoosh")
		var to := _flat_to_player()
		var in_arc := to.length() < 1.2 * _k() or absf(rad_to_deg(_angle_to(to))) <= SWEEP_HALF_ANGLE
		if _player_ok() and to.length() <= SWEEP_RANGE * _k() and in_arc and _player_low():
			hit_player.emit(self, damage * 0.8)
		_dust(position + _forward() * 1.6 * _k() + Vector3(0.0, 0.6, 0.0), 30, 1.8 * _k(), 4.5)

# ---------------------------------------------------------------- DEMON ROAR (pushback)

func _update_blast(delta: float) -> void:
	var t := _clip_t()
	_anim.speed_scale = (1.0 / maxf(_tele_k("DEMON ROAR"), 0.2)) if not _hit_done else 1.0
	_face(_flat_to_player(), delta, 60.0)
	if not _hit_done:
		var ur := clampf((t - ROAR_FROM - 0.25) / maxf(ROAR_PEAK - ROAR_FROM - 0.25, 0.05), 0.0, 1.0)
		_pose_pitch = -0.26 * ur
		_pose_yaw = 0.0
		_pose_roll = 0.0
		_pose_dip = -0.04 * ur
		_fill(ur)
		_mark.global_position = Vector3(global_position.x, global_position.y + 0.06, global_position.z)
		if t >= ROAR_PEAK:
			_hit_done = true
			_mark.visible = false
			_reset_windup_pose()
			_say("roar", 7.0)
			shake.emit(0.8)
			_flap_amp = 0.6
			_dust(position, 140, BLAST_RADIUS * 0.6 * _k(), 9.0)
			var to := _flat_to_player()
			if _player_ok() and to.length() <= BLAST_RADIUS * _k() and _player_low(0.8):
				var away := to.normalized() if to.length() > 0.05 else _forward()
				var cb := player as CharacterBody3D
				if cb != null:
					var par := get_parent() as Node3D
					var w_away := (par.global_basis * away).normalized() if par != null else away
					cb.velocity += w_away * BLAST_PUSH + Vector3(0.0, 4.0, 0.0)
				hit_player.emit(self, damage * 0.35)
		return
	if t < ROAR_PEAK + 0.9:
		shake.emit(0.3)
	if t >= BLAST_END:
		_recover()

# ---------------------------------------------------------------- SKY DIVE (once, at dive_hp_threshold)

func _hole_clamp(p: Vector3, margin: float) -> Vector3:
	var r := sky_hole.grow(-margin)
	return Vector3(clampf(p.x, r.position.x, r.end.x), p.y, clampf(p.z, r.position.y, r.end.y))

func _start_sky() -> void:
	_sky_pending = false
	_sky_done = true
	_mark.visible = false
	attack_name = "SKY DIVE"
	_enter(State.SKY_LAUNCH)
	_sky_t = 0.0
	_sky_beat = 0.0
	_play("battlecry", 0.2, 0.2)
	_say("roar", 6.0)
	_glow_to = 1.0
	_spread_to = 1.0
	_sky_from = position
	# Up through the broken vault: glide in under the shaft, then straight up out of it.
	var under := _hole_clamp(position, 1.2 * _k())
	under.y = sky_ceiling_y - 1.2 * _k()
	_sky_path = [under, Vector3(sky_hole.get_center().x, sky_ceiling_y + sky_height, sky_hole.get_center().y)]
	if _fx != null: # neon-magenta body pulse + wing updrafts + deep launch rumble
		_fx_dive_cued = false
		_set_demon_tint(_fx.theme_light("magenta"))
		var feet := _local_to_world(Vector3(position.x, floor_y, position.z))
		_fx.updraft(feet, 2.4 * _k(), _sky_wind() + SKY_RISE_TIME * 0.6, "magenta")
		_fx.body_aura_pulse(self, body_height * 0.55, _sky_wind(), "magenta", 4)
		_fx.charge(self, Vector3(0.0, body_height * 0.55, 0.0), sky_duration, "magenta", 1.8 * _k())
		_fx.falling_debris(_local_to_world(Vector3(sky_hole.get_center().x, floor_y, sky_hole.get_center().y)), 2.5, 7.0, sky_duration, "magenta")
		_fx.windup_sfx(feet, "sub_rumble", 0.74, -2.0)
	attack_started.emit("SKY DIVE")

func _update_sky_launch(delta: float) -> void:
	var sw := _sky_wind()
	if _t < sw:
		var usk := clampf(_t / maxf(sw, 0.01), 0.0, 1.0)
		_pose_pitch = 0.22 * usk
		_pose_dip = 0.26 * usk
		_face(_flat_to_player(), delta, tracking_turn_rate)
		_flap_amp = lerpf(0.2, 0.75, usk)
		if _tick(delta, 3.0):
			_impact("whoosh")
			_dust(Vector3(position.x, floor_y, position.z), 30, 1.6 * _k(), 3.0)
			shake.emit(0.25)
		return
	if _sky_t == 0.0: # leaves the floor
		_reset_windup_pose()
		if _clip_fly != "":
			_play(_clip_fly, 0.0, 0.2)
		else:
			_play("land", SKY_LEAP_FROM, 0.15)
		_dust(Vector3(position.x, floor_y, position.z), 120, 2.2 * _k(), 7.0)
		_rocks(Vector3(position.x, floor_y, position.z), 18, 6.0)
		_impact("slam")
		shake.emit(0.7)
	_sky_t += delta
	if _clip_fly == "" and _clip_t() >= LAND_AIR:
		_anim.speed_scale = 0.0 # arms up, airborne: held while he flies
	_flap_amp = 0.75
	_wingbeat(delta)
	var u := clampf(_sky_t / SKY_RISE_TIME, 0.0, 1.0)
	var a := _sky_path[0]
	var b := _sky_path[1]
	if u < 0.45: # glide in under the shaft
		position = _sky_from.lerp(a, smoothstep(0.0, 1.0, u / 0.45))
	else: # and up out of it
		position = a.lerp(b, smoothstep(0.0, 1.0, (u - 0.45) / 0.55))
	_face(_flat_to_player(), delta, tracking_turn_rate)
	if u >= 1.0:
		_enter(State.SKY_HOLD)

## High above the shaft: circles slowly on beating wings, roaring now and then; grit and dust sift down the shaft.
func _update_sky_hold(delta: float) -> void:
	_sky_t += delta
	_flap_amp = 0.6
	_wingbeat(delta)
	var c := Vector3(sky_hole.get_center().x, sky_ceiling_y + sky_height, sky_hole.get_center().y)
	var left := sky_duration - _sky_t
	if left > dive_track_time:
		var ang := _time * 0.7
		var want := c + Vector3(cos(ang), 0.15 * sin(_time * 1.9), sin(ang)) * SKY_CIRCLE * _k()
		position = position.lerp(want, clampf(2.0 * delta, 0.0, 1.0))
		_face(_flat_to_player(), delta, tracking_turn_rate * 0.6)
		if _tick(delta, 0.4):
			_say("growl", -2.0)
			shake.emit(0.2)
			_dust(_hole_clamp(Vector3(player.global_position.x if _player_ok() else c.x, floor_y, player.global_position.z if _player_ok() else c.z), 0.5), 24, 1.4, 1.2)
		return
	# Lining up: over Space Nomad (as far as the shaft allows), facing them, until the dive commits.
	if not _fx_dive_cued and _fx != null and _player_ok():
		# heavy air pressure + overhead magenta dive halo + piercing lock-on shriek before he plunges
		_fx_dive_cued = true
		var pf := player.global_position
		_fx.air_pressure(Vector3(pf.x, _local_to_world(Vector3(0.0, floor_y, 0.0)).y, pf.z), 3.0 * _k(), maxf(left, 0.1) + 0.6, "magenta")
		_fx.halo_flare(self, Vector3(0.0, body_height * 0.5, 0.3 * _k()), maxf(left, 0.15), "magenta", 1.6 * _k(), 11.0)
		_fx.windup_sfx(global_position, "whine_rise", 0.76, -1.5)
	var over := _hole_clamp(player.global_position if _player_ok() else c, 1.0 * _k())
	over.y = c.y - 2.0 * _k()
	position = position.lerp(over, clampf(5.0 * delta, 0.0, 1.0))
	_face(_flat_to_player(), delta, maxf(tracking_turn_rate, 240.0))
	_spread_to = 1.0
	if left <= 0.0:
		_start_dive()

func _start_dive() -> void:
	var target := _on_floor(player.global_position if _player_ok() else Vector3(sky_hole.get_center().x, floor_y, sky_hole.get_center().y))
	var entry := _hole_clamp(target, 1.2 * _k())
	entry.y = sky_ceiling_y - 1.0 * _k()
	_sky_path = [position, entry, target]
	_dive_from_y = position.y
	var length := position.distance_to(entry) + entry.distance_to(target)
	_enter(State.SKY_DIVE)
	_sky_t = 0.0
	_say("roar", 8.0)
	_impact("whoosh")
	_spread_to = 0.55 # wings half-folded for the dive
	_flap_amp = 0.2
	if _clip_dive != "":
		_play(_clip_dive, 0.0, 0.1)
		_anim.speed_scale = _anim.current_animation_length / maxf(length / dive_speed, 0.1) if _anim.current_animation_length > 0.0 else 1.0
	else:
		_play("land", LAND_AIR, 0.1)
		_anim.speed_scale = (LAND_TOUCH - LAND_AIR) / maxf(length / dive_speed, 0.1)

func _update_sky_dive(delta: float) -> void:
	var step := dive_speed * delta
	while step > 0.0 and _sky_path.size() > 1:
		var to := _sky_path[1] - position
		if to.length() <= step:
			position = _sky_path[1]
			step -= to.length()
			_sky_path.remove_at(0)
		else:
			position += to.normalized() * step
			step = 0.0
	var flat := _sky_path[-1] - position
	flat.y = 0.0
	_face(flat, delta, 360.0)
	if _tick(delta, 8.0):
		_impact("whoosh")
	if _sky_path.size() <= 1:
		_dive_impact()

func _dive_impact() -> void:
	position.y = floor_y
	_anim.speed_scale = 1.0
	if _clip_dive != "":
		_play("land", LAND_TOUCH, 0.1)
	_impact("slam")
	_say("roar", 6.0)
	shake.emit(1.0)
	_dust(position, 180, 3.0 * _k(), 8.5)
	_rocks(position, 50, 10.0)
	_sfx_accent("debris", position, 8.0)
	_start_wave(position, false) # the shockwave itself; the damage is the slam below
	dive_landed.emit(position)
	var sheltered := dive_safe_check.is_valid() and bool(dive_safe_check.call())
	if _player_ok() and not sheltered:
		var cb := player as CharacterBody3D
		var airborne := cb != null and not cb.is_on_floor() and player.global_position.y > floor_y + dive_jump_clear_height
		var in_reach := dive_slam_radius <= 0.0 or _flat_to_player().length() <= dive_slam_radius * _k()
		var dmg := dive_slam_damage * (dive_airborne_damage_scale if airborne else 1.0)
		if in_reach and dmg > 0.0:
			slam_hit_player.emit(self, dmg)
	_spread_to = 1.0
	_flap_amp = 0.3
	_enter(State.SKY_LAND)

## 0..1: how near the sky dive is to landing (rises slowly while he circles, fast as he comes down). 0 outside the dive.
func dive_closeness() -> float:
	match state:
		State.SKY_HOLD:
			return 0.4 * clampf(_sky_t / maxf(sky_duration, 0.1), 0.0, 1.0)
		State.SKY_DIVE:
			return 0.4 + 0.6 * clampf(1.0 - (position.y - floor_y) / maxf(_dive_from_y - floor_y, 0.1), 0.0, 1.0)
	return 0.0

func in_sky() -> bool:
	return state == State.SKY_LAUNCH or state == State.SKY_HOLD or state == State.SKY_DIVE

# ---------------------------------------------------------------- two-floor fight: arena, hold, pillars, stun, grille shield

## Moves the fight to another floor (car space): where he may walk, its height, what he goes round, and the shaft above it.
func set_arena(b: Rect2, y: float, obs: Array, hole: Rect2, ceiling_y: float) -> void:
	bounds = b
	floor_y = y
	obstacles = obs
	sky_hole = hole
	sky_ceiling_y = ceiling_y
	_rebuild_obs()

func _rebuild_obs() -> void:
	_all_obs = obstacles.duplicate()
	if fight_phase == 1:
		for pl: Dictionary in pillars:
			if bool(pl.alive):
				_all_obs.append([pl.pos, float(pl.r)])

## Stands still and takes no hits until release() / drop_in() (the event's cutscenes).
func hold() -> void:
	_mark.visible = false
	_reset_windup_pose()
	if _fx != null:
		_fx.stop_all()
	_set_demon_tint(Color(1.0, 0.45, 0.15))
	_glow_to = 0.0
	_flap_amp = 0.0
	_spread_to = 0.35
	position.y = floor_y
	_enter(State.HELD)
	_keep("idle", 1.0)

func hold_play(clip: String, from_second: float = 0.0, blend: float = 0.25) -> void:
	if state == State.HELD:
		_play(clip, from_second, blend)

## Walks (HELD) toward `to` on his floor; true once he is there. Call every frame.
func hold_walk(to: Vector3, delta: float, speed_mult: float = 1.6) -> bool:
	if state != State.HELD:
		return true
	var d := Vector3(to.x - position.x, 0.0, to.z - position.z)
	if d.length() < 0.3:
		return true
	_face(d, delta, 300.0)
	var sp := move_speed * speed_mult
	position += d.normalized() * minf(sp * delta, d.length())
	position.y = floor_y
	_keep("walk", clampf(sp / (WALK_REF * _k()), 0.45, 2.2))
	return false

func hold_face(dir: Vector3, delta: float) -> void:
	if state == State.HELD:
		_face(Vector3(dir.x, 0.0, dir.z), delta, 240.0)

func hold_clip_time() -> float:
	return _clip_t()

func hold_anim_speed(v: float) -> void:
	if state == State.HELD:
		_anim.speed_scale = v

## Half health: he rears up and roars, wings thrown wide, the cracks in his hide blazing. Enraged from here on.
func hold_enrage() -> void:
	if state != State.HELD:
		return
	enraged = true
	_play("roar", ROAR_FROM, 0.25)
	_say("roar", 8.0)
	_glow_to = 1.0
	_spread_to = 1.0
	_flap_amp = 0.2
	if _fx != null:
		_set_demon_tint(_fx.theme_light("crimson"))
		_fx.body_aura_pulse(self, body_height * 0.55, 1.6, "crimson", 5)
		_fx.windup_sfx(_local_to_world(Vector3(position.x, floor_y, position.z)), "bellow_inhale", 0.68, 0.0)

## The roar breaks: a ring of grit and embers blown out from him.
func hold_roar_burst() -> void:
	shake.emit(0.8)
	_say("roar", 8.0)
	_dust(position, 140, 1.8 * _k(), 9.0)
	_embers(position + Vector3(0.0, 1.6 * _k(), 0.0), 90)
	_start_wave(position, false)

## Wing-borne rush (HELD) to `to`, the way his lunge moves; true once he is there. Call every frame.
func hold_dash(to: Vector3, delta: float, speed: float = 16.0) -> bool:
	if state != State.HELD:
		return true
	var d := Vector3(to.x - position.x, 0.0, to.z - position.z)
	if d.length() < 0.35:
		position.y = floor_y
		_flap_amp = 0.0
		return true
	_face(d, delta, 540.0)
	_keep("run", 2.4)
	_flap_amp = 0.55
	_spread_to = 1.0
	position += d.normalized() * minf(speed * delta, d.length())
	position.y = floor_y + 0.4 * _k()
	if _tick(delta, 10.0):
		_dust(Vector3(position.x, floor_y, position.z), 14, 1.0 * _k(), 3.5)
	return false

## The greataxe goes up and takes fire for `duration` seconds (sparks streaming up the blade), before the floor-breaking blow.
func hold_charge_axe(duration: float) -> void:
	if state != State.HELD:
		return
	_play("jump_slam", 0.0, 0.2)
	_glow_to = 1.0
	_spread_to = 0.12
	_flap_amp = 0.0
	if _fx != null and _axe_tip != null:
		_set_demon_tint(_fx.theme_light("demon"))
		_fx.charge(_axe_tip, Vector3.ZERO, duration, "demon", 1.7)
		_fx.limb_arc_sparks(_axe_tip, Vector3.ZERO, Vector3(0.0, 1.0, -0.25), duration, "demon", 2.2)
		_fx.windup_sfx(_local_to_world(Vector3(position.x, floor_y, position.z)), "metallic_scrape", 0.72, 0.0)

func axe_tip_position() -> Vector3:
	return _axe_tip.global_position if _axe_tip != null else global_position + Vector3(0.0, body_height, 0.0)

## The blow lands: stone and embers thrown up round the axe head.
func hold_slam_burst() -> void:
	_impact("slam")
	_say("roar", 6.0)
	shake.emit(1.0)
	var at := position + _forward() * 2.4 * _k()
	_dust(at, 200, 2.4 * _k(), 10.0)
	_rocks(at, 60, 12.0)
	_embers(at + Vector3(0.0, 0.5, 0.0), 120)
	_start_wave(at, false)

func release() -> void:
	if state != State.HELD:
		return
	_pause = 0.9
	_enter(State.CHASE)

## The cells: from here on the grille shield and the sky dive are live.
func begin_phase2() -> void:
	fight_phase = 2
	_rebuild_obs()

func _hit_pillar(i: int) -> void:
	var pl: Dictionary = pillars[i]
	pl.alive = false
	_rebuild_obs()
	position.y = floor_y
	_impact("slam")
	_say("growl", 4.0)
	shake.emit(0.9)
	var at := pl.pos as Vector3
	_dust(Vector3(at.x, floor_y + 1.0, at.z), 120, 1.6 * _k(), 6.5)
	_rocks(Vector3(at.x, floor_y + 1.4, at.z), 36, 8.0)
	pillar_smashed.emit(i)
	if pillar_hit_damage_fraction > 0.0:
		var stop_at := max_hp * clampf(phase2_hp_threshold, 0.0, 1.0)
		hp = maxf(hp - max_hp * pillar_hit_damage_fraction, stop_at)
		hp_changed.emit(hp, max_hp)
		if hp <= stop_at and not _phase_fired:
			_phase_fired = true
			_phase_pending = true
	# Thrown back off the stone.
	position = _on_floor(position - _lunge_dir * 0.8 * _k())
	stun(pillar_stun_time)

## Dazed: slumped and swaying under circling yellow stars, every hit lands. False when he can't be stunned right now.
func stun(duration: float) -> bool:
	if not alive or duration <= 0.0 or state == State.WAITING or state == State.DROP or state == State.LAND or state == State.HELD \
			or state == State.DEAD or in_sky() or state == State.SKY_LAND:
		return false
	_mark.visible = false
	_reset_windup_pose()
	if _fx != null:
		_fx.stop_all()
	_set_demon_tint(Color(1.0, 0.45, 0.15))
	_glow_to = 0.0
	_flap_amp = 0.0
	_spread_to = 0.15
	position.y = floor_y
	_stun_time = duration
	_enter(State.STUN)
	_play("idle", 0.0, 0.3)
	_anim.speed_scale = 0.45
	if _stun_stars == null:
		_build_stun_stars()
	if _stun_stars != null:
		_stun_stars.visible = true
	return true

func _update_stun(delta: float) -> void:
	_stun_time -= delta
	_pose_pitch = 0.3 + 0.05 * sin(_time * 2.3)
	_pose_roll = 0.1 * sin(_time * 1.7)
	_pose_dip = 0.3 * _k()
	if _stun_stars != null:
		_stun_stars.rotation.y += delta * 3.2
		_stun_stars.position.y = body_height * 0.93 + 0.08 * sin(_time * 3.0)
	if _stun_time <= 0.0:
		_hide_stars()
		_recover()

func _hide_stars() -> void:
	if _stun_stars != null:
		_stun_stars.visible = false

## The Hivemind car's stun stars (hivemind_enemy.gd), sized for him and circling his horns.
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
	_stun_stars.position = Vector3(0.0, body_height * 0.93, 0.35 * _k())
	_stun_stars.visible = false
	add_child(_stun_stars)
	for i in 5:
		var a := TAU * float(i) / 5.0
		var star := MeshInstance3D.new()
		star.mesh = mesh
		star.material_override = hive.get("_star_mat") as Material
		star.position = Vector3(cos(a), 0.1 * sin(a * 2.0), sin(a)) * 1.25 * _k()
		star.rotation.y = -a + PI * 0.5
		star.scale = Vector3.ONE * 2.6 * _k()
		star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_stun_stars.add_child(star)

## After his next move he walks to `stand` (car space, may be off his usual floor), turns to `look` and tears the grille off.
func queue_rip(stand: Vector3, look: Vector3) -> void:
	_rip_stand = stand
	_rip_look = look
	_rip_pending = true

func _update_rip_walk(delta: float) -> void:
	var d := Vector3(_rip_stand.x - position.x, 0.0, _rip_stand.z - position.z)
	if d.length() < 0.35 or _t > 7.0:
		_enter(State.RIP)
		_hit_done = false
		_play("sweep", 0.0, 0.2)
		_glow_to = 1.0
		_spread_to = 0.7
		return
	_face(d, delta, 320.0)
	var sp := move_speed * 2.0
	position += d.normalized() * minf(sp * delta, d.length())
	position.y = floor_y
	_keep("run", clampf(sp / (RUN_REF * _k()), 0.45, 2.2))

func _update_rip(delta: float) -> void:
	var t := _clip_t()
	if not _hit_done:
		_face(Vector3(_rip_look.x - position.x, 0.0, _rip_look.z - position.z), delta, 320.0)
		if t >= SWEEP_HIT:
			_hit_done = true
			_impact("slam")
			_say("roar", 5.0)
			shake.emit(0.7)
			_sfx_accent("chain", position, 6.0)
			_dust(Vector3(_rip_look.x, floor_y + 1.2, _rip_look.z), 60, 1.2, 4.0)
			rip_grab.emit()
		return
	if t >= SWEEP_END:
		_recover()

## The event hands him the torn-off grille (any Node3D): from now on it is his shield.
func take_shield(node: Node3D) -> void:
	if node == null or not alive:
		return
	if _shield != null and is_instance_valid(_shield):
		_shield.queue_free()
	var xf := node.global_transform
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	_rig.add_child(node)
	node.global_transform = xf
	_shield = node
	_shield_t = 0.0
	_shield_hand = MixamoModel.bone(_skel, "LeftHand")
	shield_hp = shield_max_hp
	shield_changed.emit(shield_hp, shield_max_hp)

## Carried upright on his left arm, across his front: it follows the hand but stays square to where he faces.
func _update_shield(delta: float) -> void:
	if _shield == null or not is_instance_valid(_shield):
		return
	_shield_t = minf(_shield_t + delta * 1.6, 1.0)
	var u := _k()
	var want := Vector3(0.55, 0.5, 1.15) * u
	if _shield_hand >= 0:
		var hand := _rig.to_local(_bone_pos(_shield_hand))
		want = Vector3(clampf(hand.x, 0.2 * u, 1.1 * u) + 0.15 * u, clampf(hand.y - 1.6 * u, 0.15 * u, 1.2 * u), maxf(hand.z, 0.5 * u) + 0.55 * u)
	if not alive:
		want = Vector3(1.2 * u, 0.1, 0.9 * u)
	# The grille's hinge is its origin and its bars run along local -z: turned to lie across his front, a little open to his left.
	var b := Basis(Vector3.UP, PI * 0.5 + 0.22).scaled(Vector3.ONE * shield_scale * u)
	var target := Transform3D(b, want + b * Vector3(0.0, 0.0, 1.5))
	_shield.transform = _shield.transform.interpolate_with(target, clampf((4.0 + 10.0 * _shield_t) * delta, 0.0, 1.0))

func _shield_blocks() -> bool:
	if shield_hp <= 0.0 or _shield == null or state == State.STUN or state == State.RIP or state == State.RIP_WALK:
		return false
	if player == null or not is_instance_valid(player):
		return false
	return absf(rad_to_deg(_angle_to(_flat_to_player()))) <= shield_block_half_angle

func _shield_take(dmg: float) -> void:
	shield_hp = maxf(shield_hp - dmg, 0.0)
	_recent_hits.append(_time)
	_sfx_accent("chain", position, 3.0)
	_impact("whoosh")
	var p := _particles(26, 0.45, Color(2.6, 2.1, 1.2, 1.0), 0.07)
	p.direction = Vector3.UP
	p.spread = 85.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0.0, -12.0, 0.0)
	p.top_level = true
	add_child(p)
	p.global_position = get_hit_center() + Vector3(0.0, 0.5, 0.0)
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)
	if _shield != null and is_instance_valid(_shield): # the grille jolts under the blow
		_shield.position += Vector3(randf_range(-0.12, 0.12), randf_range(-0.05, 0.1), -0.25) * _k()
	shield_changed.emit(shield_hp, shield_max_hp)
	if shield_hp <= 0.0:
		_break_shield()
		if alive and (state == State.CHASE or state == State.RECOVER):
			_say("growl", 5.0)
			_recover()

func _break_shield() -> void:
	shield_hp = 0.0
	if _shield != null and is_instance_valid(_shield):
		var at := _shield.global_position + Vector3(0.0, 1.4 * _k(), 0.0)
		_shield.queue_free()
		var local := (get_parent() as Node3D).to_local(at) if get_parent() != null else at
		_rocks(local, 30, 9.0)
		_embers(local, 40)
		_sfx_accent("chain", position, 8.0)
		_sfx_accent("debris", position, 2.0)
		shake.emit(0.6)
	_shield = null
	shield_broken.emit()

func _wingbeat(delta: float) -> void:
	_sky_beat += delta
	if _sky_beat >= 0.7:
		_sky_beat = 0.0
		_impact("whoosh")

# ---------------------------------------------------------------- effects

static func _soft_dot() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
	return _soft

func _particles(n: int, life: float, col: Color, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = n
	p.lifetime = life
	p.local_coords = false
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.2
	p.damping_min = 1.5
	p.damping_max = 3.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g := Gradient.new()
	g.colors = PackedColorArray([col, Color(col.r, col.g, col.b, 0.0)])
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot()
	q.material = m
	p.mesh = q
	return p

## `at` in car space (floor level).
func _launch(p: CPUParticles3D, at: Vector3) -> void:
	p.top_level = true
	add_child(p)
	p.global_position = _local_to_world(at)
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.5).timeout.connect(p.queue_free)

## Stone dust rolling out low over the floor, grit flying out of it.
func _dust(at: Vector3, n: int, radius: float, speed: float) -> void:
	for grit: bool in [false, true]:
		var p := _particles(n if grit else maxi(n / 3, 3), 1.0 if grit else 1.8, Color(0.62, 0.56, 0.5, 0.9) if grit else Color(0.5, 0.47, 0.44, 0.42), 0.09 if grit else 1.7)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_radius = radius
		p.emission_ring_inner_radius = radius * 0.2
		p.emission_ring_height = 0.1
		p.direction = Vector3.UP
		p.spread = 60.0 if grit else 88.0
		p.initial_velocity_min = speed * 0.35
		p.initial_velocity_max = speed if grit else speed * 0.45
		p.gravity = Vector3(0.0, -9.0 if grit else 0.2, 0.0)
		_launch(p, Vector3(at.x, floor_y + 0.15, at.z))

func _rocks(at: Vector3, n: int, speed: float) -> void:
	var p := _particles(n, 1.2, Color.WHITE, 1.0)
	var b := BoxMesh.new()
	b.size = Vector3(0.22, 0.16, 0.18) * _k()
	var m := M.get_mat(M.ASHLAR)
	b.material = m
	p.mesh = b
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0.0, -18.0, 0.0)
	p.damping_min = 0.0
	p.damping_max = 0.0
	p.angle_max = 360.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.6
	p.color_ramp = null
	_launch(p, Vector3(at.x, floor_y + 0.2, at.z))

func _embers(at: Vector3, n: int) -> void:
	var p := _particles(n, 2.2, Color(2.4, 0.7, 0.2, 1.0), 0.1)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.2 * _k()
	p.direction = Vector3.UP
	p.spread = 30.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0.0, 0.8, 0.0)
	_launch(p, at)

# ---------------------------------------------------------------- sound

func _make_audio() -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.unit_size = 18.0
	a.max_distance = 110.0
	a.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	a.position.y = 3.0 * boss_scale
	add_child(a)
	return a

## Synthesised voice: f0 -> f1 over `dur` s; noise = breath and grit, rasp = throat, wail = slow pitch swing.
static func _tone(f0: float, f1: float, dur: float, noise: float, rasp: float, wail: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	var low := 0.0
	for i in n:
		var u := float(i) / n
		ph += TAU * lerpf(f0, f1, u) * (1.0 + wail * sin(u * PI) + 0.05 * sin(u * dur * 29.0)) / rate
		low = lerpf(low, randf() * 2.0 - 1.0, 0.12)
		var env := minf(u * 10.0, 1.0) * pow(1.0 - u, 0.8)
		var v := (sin(ph) + 0.65 * sin(ph * 1.51) + 0.4 * sin(ph * 2.03)) * (1.0 - rasp * 0.45 * (1.0 + sin(ph * 0.21))) * 0.4 + low * noise * 1.8
		data.encode_s16(i * 2, int(clampf(tanh(v * 1.8) * env, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

func _make_sounds() -> void:
	if not _snd.is_empty() or DisplayServer.get_name() == "headless":
		return
	_snd = {
		"roar": _tone(96.0, 48.0, 2.4, 0.7, 1.0, 0.25), "growl": _tone(62.0, 74.0, 0.8, 0.45, 1.0, 0.0),
		"slam": _tone(58.0, 22.0, 1.1, 1.0, 0.1, 0.0), "whoosh": _tone(150.0, 52.0, 0.4, 1.0, 0.0, 0.0),
	}

func _emit_sound(a: AudioStreamPlayer3D, what: String, db: float) -> void:
	if _snd.is_empty():
		return
	a.stream = _snd[what]
	a.volume_db = db
	a.pitch_scale = randf_range(0.93, 1.05)
	a.play()

func _say(what: String, db: float) -> void:
	_emit_sound(_voice, what, db)

func _impact(what: String) -> void:
	_emit_sound(_thud, what, 5.0 if what == "slam" else -1.0)

## Room sounds from the shared SFX manager (stone debris, echoes) where it has them.
func _sfx_accent(name: String, at: Vector3, db: float) -> void:
	var mgr := get_node_or_null("/root/RoomCharacterSfxManager")
	if mgr != null and mgr.has_method("play_accent"):
		mgr.call("play_accent", name, _local_to_world(at), db)

# ---------------------------------------------------------------- damage

## He is far bigger than Space Nomad: blades connect with the side of him nearest the player, at blade height.
func get_hit_center() -> Vector3:
	var to := _flat_to_player()
	var par := get_parent() as Node3D
	var w_to := (par.global_basis * to) if par != null else to
	return global_position + w_to.normalized() * minf(0.75 * _k(), w_to.length()) + Vector3(0.0, 1.2, 0.0)

func take_hit(dmg: float) -> void:
	if not alive or state == State.DROP or state == State.LAND or state == State.WAITING or state == State.HELD:
		return
	if state == State.SKY_LAUNCH and _t >= SKY_WINDUP or state == State.SKY_HOLD or state == State.SKY_DIVE:
		return # out of reach
	if _shield_blocks():
		_shield_take(dmg)
		return
	if fight_phase == 1:
		# The courtyard half of the fight ends at phase2_hp_threshold: he can't be worn down past it up here.
		var stop_at := max_hp * clampf(phase2_hp_threshold, 0.0, 1.0)
		hp = maxf(hp - dmg, stop_at)
		if hp <= stop_at and not _phase_fired:
			_phase_fired = true
			_phase_pending = true
	else:
		hp = maxf(hp - dmg, 0.0)
	if fight_phase == 2 and not _sky_done and hp > 0.0 and hp <= max_hp * dive_hp_threshold:
		_sky_pending = true
	hp_changed.emit(hp, max_hp)
	_recent_hits.append(_time)
	var p := _particles(18, 0.6, Color(2.2, 0.8, 0.3, 1.0), 0.1)
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0.0, -7.0, 0.0)
	p.top_level = true
	add_child(p)
	p.global_position = get_hit_center()
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(_set_flash, 0.8, 0.0, 0.2)
	if hp <= 0.0:
		_die()

func _set_flash(v: float) -> void:
	for h in _hides:
		h.set_instance_shader_parameter("flash", v)
	for m in _axe_mats:
		m.emission = EMBER.lerp(Color(1.0, 0.9, 0.8), v)

func _set_char(v: float) -> void:
	for h in _hides:
		h.set_instance_shader_parameter("charred", v)

## Falls backward onto the slabs, the ember in his cracks flares and dies, and he sinks into the canal floor in a drift of sparks.
func _die() -> void:
	alive = false
	state = State.DEAD
	remove_from_group("blade_target")
	_mark.visible = false
	if _fx != null:
		_fx.stop_all()
	_hide_stars()
	_reset_windup_pose()
	if _shield != null:
		_break_shield()
	_glow_to = 1.0
	_spread_to = 0.0
	_flap_amp = 0.0
	position.y = floor_y
	for w in _waves:
		(w.node as Node).queue_free()
	_waves.clear()
	_play("die")
	_say("roar", 5.0)
	shake.emit(0.6)
	defeated.emit(self)
	var tw := create_tween()
	tw.tween_interval(2.25)
	tw.tween_callback(_impact.bind("slam"))
	tw.tween_callback(shake.emit.bind(0.85))
	tw.tween_callback(_dust.bind(position + _forward() * -2.2 * _k(), 120, 1.6 * _k(), 5.0))
	tw.tween_interval(0.8)
	tw.tween_callback(func() -> void: _glow_to = 0.0)
	tw.tween_method(_set_char, 0.0, 1.0, 1.4)
	tw.tween_callback(_embers.bind(position + _forward() * -2.0 * _k() + Vector3(0, 0.6, 0), 120))
	tw.tween_property(self, "position:y", floor_y - 1.6 * _k(), 2.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)

func _exit_tree() -> void:
	for w in _waves:
		if is_instance_valid(w.node):
			(w.node as Node).queue_free()
	_waves.clear()
