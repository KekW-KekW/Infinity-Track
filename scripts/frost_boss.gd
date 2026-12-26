extends Node3D
## LORD OF SNOW: Frozen-element boss of frost_car_1, a towering king in frost-plate armour (the Mixamo "Paladin J Nordstrom" knight,
## no horns) with a fur mantle, an ice crown, a navy cape and a double-bladed ice spear (an ice halberd until Dec 15), asleep on his ice throne until his guard is beaten.
##   DORMANT  - slumped on the throne like a statue sealed in ice: frost breath, ice glints, cannot be hurt, no health bar.
##   wake()   - the ice cracks off, he grips his halberd, stands, walks down the dais and roars (awakened fires: show the bar).
## Dec 15 overhaul (snappier, heavier, no floor markers). He turns to face Space Nomad at frost_tracking_turn_rate right up to
## track_lock_lead seconds before each blow, then commits. Nothing is drawn on the floor before an attack
## (show_attack_destination_indicators = false): the tells are his stance, the frost gathering on the halberd, the armour glow and
## the charge sound. Every blow lands with hit-stop, camera shake, ice bursts and frost scars, and every hit Chills + Slows (the car).
##   HALBERD CLEAVE       - Mixamo "Great Sword Power Slash": heavy wedge in front, big knockback.
##   FROST SWEEP          - "Standing Melee Attack 360 Low": full-circle low sweep (jump or roll it).
##   GROUND SLAM          - "Great Sword Jump Attack": leaps at Space Nomad (landing re-aims until the lock), blast + shockwave ring.
##   GLACIAL SPIKE BURST  - "Great Sword Casting": volleys of ice shards fanned at Space Nomad.
##   PERMAFROST PILLARS   - "Standing 2H Magic Area Attack 01": lines of jagged ice pillars erupt out of the floor towards him.
##   FROST NOVA PULSE     - "Standing 2H Magic Area Attack 02": close-range frost blast all round (punishes hugging him).
##   ICE-SKATE LUNGE      - "Great Sword Slide Attack": glides across the ice and strikes at the end of the glide.
## No move twice in a row; close / mid / far range each have their own picks.
## Joins "blade_target" (alive / get_hit_center() / take_hit()) so the Laser Light Blade hits him through Elements.blade_hit.
## The car pushes every tunable in before add_child and applies damage, Chilled and Slow when hit_player fires.
## Clips: assets/enemies/lord_of_snow/lord_of_snow_clips.res (built by scripts/tools/build_lord_of_snow.gd).

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D, damage_fraction: float)
signal hp_changed(hp: float, max_hp: float)
signal attack_started(attack_name: String)
signal shake(strength: float)
signal awakened
## Dec 20 cinematics: fired once when his health first drops to phase2_threshold (frost_car_cinematics.gd runs the cutscene).
signal half_health

enum State { DORMANT, WAKING, RISING, DESCEND, ROAR, PACE, WINDUP, GLIDE, STRIKE, RECOVER, DEAD }
enum Atk { CLEAVE, SWEEP, SLAM, SPIKES, PILLARS, NOVA, LUNGE }

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const Look := preload("res://scripts/frozen_look.gd")
const Mats := preload("res://scripts/broken_car_materials.gd")
const Kit := preload("res://scripts/lost_city_meshes.gd")
const CLIPS_PATH := "res://assets/enemies/lord_of_snow/lord_of_snow_clips.res"
const MARK_SHADER := "res://assets/enemies/abominable/frost_mark.gdshader"
const WAVE_SHADER := "res://assets/enemies/abominable/frost_wave.gdshader"
const FUR_SHADER := "res://assets/enemies/abominable/yeti_fur.gdshader"
const ARMOR_SHADER := "res://assets/frost_throne/lord_armor.gdshader"
const CLOTH_SHADER := "res://assets/frost_throne/banner.gdshader"
const FUR_SHELLS := 8
const ICE := Color(0.6, 1.7, 2.4)
## Halberd in the right hand: offset (model units, hand space) and rotation (degrees) that line the shaft up with the grip.
const GRIP_OFFSET := Vector3(0.0, 0.08, 0.02)
const GRIP_ROT := Vector3(0.0, 0.0, 90.0)
const ATK_NAMES := ["HALBERD CLEAVE", "FROST SWEEP", "GROUND SLAM", "GLACIAL SPIKE BURST", "PERMAFROST PILLARS", "FROST NOVA PULSE", "ICE-SKATE LUNGE"]
## Best clip first; the last one is the plain fallback (used alone when auto_bind_best_available_animations is off).
const ROLE_WANTS := {
	Atk.CLEAVE: ["cleave", "sweep_alt"],
	Atk.SWEEP: ["sweep", "sweep_alt"],
	Atk.SLAM: ["slam"],
	Atk.SPIKES: ["cast", "nova", "sweep_alt"],
	Atk.PILLARS: ["ground_cast", "slam"],
	Atk.NOVA: ["nova", "roar"],
	Atk.LUNGE: ["slide", "cleave", "sweep_alt"],
}

var player: Node3D
var enemy_element: String = "Frozen"
## Frozen: takes Chill visuals but is never frozen solid / shattered by Elements.
var freeze_immune: bool = true
var max_hp: float = 60.0
var hp: float = 60.0
var alive: bool = true
## Asleep on the throne: the blade glances off, the car hides the boss bar.
var dormant: bool = true
## Body radius for the car's blade reach check.
var hit_radius: float = 1.2
var move_speed: float = 2.8
## Standing height in metres.
var model_scale: float = 4.2
var melee_aoe_radius: float = 5.5
var slam_aoe_radius: float = 7.5
var cleave_half_angle_deg: float = 60.0
var sweep_half_angle_deg: float = 180.0
## Longest leap of the Ground Slam (metres).
var slam_leap_max: float = 9.0
## Walkable area (x, z) and solid round things to walk around: [Vector2 centre, radius].
var bounds: Rect2 = Rect2(-4.0, -22.0, 10.5, 32.0)
var obstacles: Array = []
## The foot of the throne dais he walks down to when he wakes (y = 0 there).
var descend_to: Vector3 = Vector3.ZERO
## Where his halberd stands planted while he sleeps (world).
var halberd_rest: Transform3D = Transform3D.IDENTITY
## Length of his double-bladed ice spear tip to tip, in metres at model_scale 4.2 (scales with him).
var spear_length: float = 5.6
## Where along the shaft the hand holds it (metres from the bottom tip): the middle of the spear.
var _grip_at: float = 2.8

# ---------------------------------------------------------------- Dec 15 moveset tunables (pushed in by frost_car_1.gd)
## Scales every wind-up, glide and recovery (1.3 = 30% faster).
var frost_attack_speed_multiplier: float = 1.0
## Degrees per second he turns to face Space Nomad while tracking.
var frost_tracking_turn_rate: float = 420.0
## He stops tracking this many seconds before a blow lands (0.1 = locks in right before the swing).
var track_lock_lead: float = 0.1
var show_attack_destination_indicators: bool = false
var auto_bind_best_available_animations: bool = true

# ---------------------------------------------------------------- boss_effect_telegraphs (Dec 16)
## Elden Ring-style diegetic telegraphs (scripts/boss_effect_telegraphs.gd): frost mist, swirling ice crystals and freezing floor crust on cleaves, sweeps, shockwaves and ice moves.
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
@export var telegraph_timing_multipliers: Dictionary = {"CLEAVE": 1.06, "SWEEP": 0.9, "SLAM": 1.0, "SPIKES": 0.85, "PILLARS": 1.15, "NOVA": 1.0, "LUNGE": 0.92}
## The deliberately charged moves and how much longer their wind-up is than before (x windup_charge_duration_multiplier).
@export var charged_windup_moves: Dictionary = {"SLAM": 1.5, "NOVA": 1.7}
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
const ATK_KEYS := ["CLEAVE", "SWEEP", "SLAM", "SPIKES", "PILLARS", "NOVA", "LUNGE"]
var _pose_pitch: float = 0.0
var _pose_yaw: float = 0.0
var _pose_roll: float = 0.0
var _pose_dip: float = 0.0
var _base_holder_y: float = 0.0
var _sweep_dir: float = 1.0

func _set_frost_tint(col: Color) -> void:
	if _glow != null:
		_glow.light_color = col
	if _eye_mat != null:
		_eye_mat.albedo_color = Color(col.r * 2.2, col.g * 2.2, col.b * 2.4)
	if _gather != null and _gather.mesh != null and _gather.mesh.material is StandardMaterial3D:
		(_gather.mesh.material as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.85)

func _reset_windup_pose() -> void:
	_pose_pitch = 0.0
	_pose_yaw = 0.0
	_pose_roll = 0.0
	_pose_dip = 0.0

## Called as a wind-up starts: distinct color, weapon/body cue, pose and sound per move; no floor outline.
func _telegraph_attack(a: int) -> void:
	if _fx == null:
		return
	var w := _windup + _glide
	var f := _lock_dir
	var blade: Node3D = _gather if _gather != null and is_instance_valid(_gather) else self
	match a:
		Atk.CLEAVE: # icy sky-blue overhead sparks streaming up the spear blade + heavy steel scrape
			_set_frost_tint(_fx.theme_light("frost"))
			_fx.limb_arc_sparks(blade, Vector3.ZERO, Vector3(0.0, 1.0, -0.3), w, "frost", 1.35)
			_fx.sweep_air(global_position, f, 1.0, melee_aoe_radius, cleave_half_angle_deg * 2.0, w, "frost", 1.6)
			_fx.windup_sfx(global_position, "metallic_scrape", 0.88, -3.0)
		Atk.SWEEP: # electric plasma-cyan glint + lateral gale on the coiled flank + rising blade whine
			_sweep_dir = 1.0 if randf() < 0.5 else -1.0
			_set_frost_tint(_fx.theme_light("plasma_cyan"))
			_fx.edge_glint(blade, Vector3.ZERO, w, "plasma_cyan", 1.5)
			_fx.sweep_air(global_position, f, _sweep_dir, melee_aoe_radius * 1.05, sweep_half_angle_deg * 2.0, w, "plasma_cyan", 1.0)
			_fx.windup_sfx(global_position, "whine_rise", 1.24, -3.5)
		Atk.SLAM: # CHARGED: deep ice-violet pulsing body aura + overhead blade charge + glacial rumble
			_set_frost_tint(_fx.theme_light("ice_violet"))
			_fx.charge(blade, Vector3.ZERO, w, "ice_violet", 1.4)
			_fx.body_aura_pulse(self, model_scale * 0.65, w, "ice_violet", 4)
			_fx.windup_sfx(global_position, "sub_rumble", 0.82, -2.5)
		Atk.SPIKES: # diamond-white blizzard star-halo on the spear tip + crystalline chime
			_set_frost_tint(_fx.theme_light("blizzard"))
			_fx.halo_flare(blade, Vector3.ZERO, w, "blizzard", 1.15, 10.5)
			_fx.lane_gust(global_position, f, 14.0, 3.0, w, "blizzard")
			_fx.windup_sfx(global_position, "frost_chime", 1.28, -3.0)
		Atk.PILLARS: # abyssal sea-teal sparks grounding down the shaft + low tectonic crackle
			_set_frost_tint(_fx.theme_light("sea"))
			_fx.limb_arc_sparks(blade, Vector3.ZERO, Vector3(0.0, -1.0, 0.35), w, "sea", 1.3)
			_fx.lane_gust(global_position, f, pillar_spacing * pillar_count * 0.9, 2.4, w, "sea")
			_fx.windup_sfx(global_position, "sub_rumble", 1.16, -3.0)
		Atk.NOVA: # CHARGED: aurora-magenta chest vortex drawing frost inward + cavernous inhale
			_set_frost_tint(_fx.theme_light("magenta"))
			_fx.vortex_pull(self, Vector3(0.0, model_scale * 0.6, 0.0), w, "magenta", 2.8)
			_fx.body_aura_pulse(self, model_scale * 0.6, w, "magenta", 5)
			_fx.windup_sfx(global_position, "bellow_inhale", 0.84, -2.5)
		Atk.LUNGE: # golden rune-flare on his chest + pressurized skate hiss
			_set_frost_tint(_fx.theme_light("solar_gold"))
			_fx.halo_flare(self, Vector3(0.0, model_scale * 0.52, 0.35), _windup, "solar_gold", 1.0, 9.0)
			_fx.lane_gust(global_position, f, 10.0, 1.4, w, "solar_gold")
			_fx.windup_sfx(global_position, "hydraulic_hiss", 1.18, -3.0)

## Seconds of each wind-up at multiplier 1.
var cleave_windup: float = 0.75
var sweep_windup: float = 0.8
var slam_windup: float = 0.95
var spike_windup: float = 0.7
var pillar_windup: float = 0.8
var nova_windup: float = 0.6
var lunge_windup: float = 0.45
## Seconds he stands between blows (randomised between min and max) and after each blow.
var pace_time_min: float = 0.3
var pace_time_max: float = 0.7
var recover_time: float = 0.5
## Freeze-frame on each impact (seconds) for weight.
var hit_stop_time: float = 0.09
## Knockback speed given to Space Nomad by a heavy hit (the car adds it).
var heavy_knockback: float = 11.0
var shockwave_radius: float = 10.0
var shockwave_speed: float = 13.0
var ice_spike_count: int = 7
var ice_spike_volleys: int = 2
var ice_spike_spread_deg: float = 54.0
var ice_spike_speed: float = 22.0
var pillar_lines: int = 3
var pillar_count: int = 7
var pillar_spacing: float = 1.7
var pillar_fan_deg: float = 24.0
var pillar_stagger: float = 0.06
var pillar_radius: float = 1.1
var pillar_height: float = 3.2
var pillar_linger: float = 1.2
var nova_radius: float = 4.8
var skate_distance: float = 10.0
var skate_time: float = 0.5
## Damage fraction of each move (x the car's boss_attack_damage_fraction of max health).
var cleave_damage: float = 1.15
var sweep_damage: float = 0.9
var slam_damage: float = 1.3
var shockwave_damage: float = 0.75
var spike_damage: float = 0.45
var pillar_damage: float = 0.8
var nova_damage: float = 0.85
var lunge_damage: float = 1.0
## Totems (relics) dropped on defeat, read by relics_live.gd _on_boss_defeated.
var relic_drop_count: int = 1
## Knockback the car applies for the hit that just landed (set before hit_player fires).
var last_hit_knockback: float = 7.0

var state: int = State.DORMANT
## Share of max HP at which half_health fires (once).
var phase2_threshold: float = 0.5
## True while a car cutscene poses him: his own state machine waits (no moves, no hazards).
var cinematic_hold: bool = false
var _half_done: bool = false

# ---------------------------------------------------------------- 5% ice finale
## His health cannot drop below finale_hp_fraction. Reaching it makes him invulnerable and starts the finale: he looks up, arms raised,
## roars finale_roar_time seconds, glows brighter and brighter blue for finale_glow_time, then impales himself; ice erupts in finale_radius
## and the car deals finale_damage to a player inside it. He dies afterwards (normal defeat: relic, reward, EXIT).
signal finale_started
signal finale_burst(center: Vector3, radius: float, damage: float)
var finale_enabled: bool = true
var finale_hp_fraction: float = 0.05
## Clip that raises his arms (held at finale_hold_fraction of its length while he roars).
var finale_clip: String = "nova"
var finale_clip_speed: float = 0.7
var finale_hold_fraction: float = 0.5
## Head/body tilt back while looking up (radians, negative = back).
var finale_look_up_pitch: float = -0.38
var finale_roar_time: float = 5.0
var finale_glow_time: float = 3.5
var finale_glow_energy: float = 14.0
var finale_impale_time: float = 0.45
## 15 ft in metres.
var finale_radius: float = 4.572
var finale_damage: float = 40.0
var finale_spike_count: int = 26
var finale_spike_height: float = 3.6
var finale_spike_linger: float = 2.2
var finale_color: Color = Color(0.35, 0.75, 1.0)
var _finale_state: int = 0
var _finale_glow_k: float = 0.0
var _t: float = 0.0
var _atk: int = Atk.CLEAVE
var _last_atk: int = -1
var _lock_dir: Vector3 = Vector3.FORWARD
var _locked: bool = false
var _windup: float = 1.0
var _glide: float = 0.0
var _leap_from: Vector3
var _leap_to: Vector3
var _hit_done: bool = false
var _pace_time: float = 1.0
var _start_y: float = 0.0
var _rise_from: Vector3
var _stop_left: float = 0.0
var _resume_speed: float = 1.0
var _role_clips: Dictionary = {}
var _cur_clip: StringName = &"idle"
var _gather: CPUParticles3D
var _shards: Array = []
var _pillars: Array = []
var _pending: Array = []
var _volleys_left: int = 0
var _volley_t: float = 0.0
var _trail_t: float = 0.0

var _lib: AnimationLibrary
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _holder: Node3D
var _k: float = 1.0 # metres per model unit
var _armor: ShaderMaterial
var _fur_mats: Array[ShaderMaterial] = []
var _halberd: Node3D
var _hand: BoneAttachment3D
var _head: BoneAttachment3D
var _breath: CPUParticles3D
var _mist: CPUParticles3D
var _sleep_ice: Array[Node3D] = []
var _eye_mat: StandardMaterial3D
var _glow: OmniLight3D
var _mark: MeshInstance3D
var _mark_mat: ShaderMaterial
var _waves: Array = []
var _flash_tween: Tween
var _voice: AudioStreamPlayer3D
var _impact: AudioStreamPlayer3D
static var _snd: Dictionary = {}
static var _shard_mesh: ArrayMesh
static var _pillar_meshes: Array[ArrayMesh] = []

func _ready() -> void:
	add_to_group("blade_target")
	# Body collision (enemy_body.gd): a solid, unpushable body sized from the model; minions slide round it.
	preload("res://scripts/enemy_body.gd").register(self, {"pinned": true})
	hp = max_hp
	_build_model()
	_bind_clips()
	_build_gather()
	_mark_mat = ShaderMaterial.new()
	_mark_mat.shader = load(MARK_SHADER)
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
	_glow.light_color = Color(0.5, 0.85, 1.0)
	_glow.light_energy = 0.6
	_glow.omni_range = 7.0
	_glow.position = Vector3(0.0, model_scale * 0.6, 0.6)
	add_child(_glow)
	_voice = AudioStreamPlayer3D.new()
	_voice.unit_size = 18.0
	_voice.max_distance = 80.0
	add_child(_voice)
	_impact = AudioStreamPlayer3D.new()
	_impact.unit_size = 22.0
	_impact.max_distance = 90.0
	add_child(_impact)
	_make_sounds()
	_start_y = position.y
	_make_fx("frost")
	_enter_dormant()
	hp_changed.emit(hp, max_hp)

# ---------------------------------------------------------------- model

func _build_model() -> void:
	_lib = load(CLIPS_PATH) as AnimationLibrary
	var inst := (load(String(_lib.get_meta("model"))) as PackedScene).instantiate() as Node3D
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
	_armor.shader = load(ARMOR_SHADER)
	_armor.set_shader_parameter("grime", Mats.tex("grime"))
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		mi.material_overlay = _armor
	_head = _attach("Head")
	_hand = _attach("RightHand")
	var chest := _attach("Spine2")
	_build_visor(_head)
	_build_crown(_head)
	_build_mantle(chest)
	_build_halberd()

## A bone attachment whose child `content` is in world metres, facing the bone's own axes.
func _attach(bone_short: String) -> BoneAttachment3D:
	var b := MixamoModel.bone(_skel, bone_short)
	var at := BoneAttachment3D.new()
	at.bone_name = _skel.get_bone_name(b)
	_skel.add_child(at)
	var content := Node3D.new()
	content.name = "content"
	at.add_child(content)
	# Scale is fixed up once the attachment knows its global transform.
	content.scale = Vector3.ONE / maxf(_world_scale(), 0.0001)
	return at

func _world_scale() -> float:
	# skeleton -> holder chain is built but not in the tree yet; read the static transforms.
	var xf := MixamoModel.relative(_skel, _holder) # skeleton inside the model
	return _holder.scale.y * xf.basis.get_scale().y

func _content(at: BoneAttachment3D) -> Node3D:
	return at.get_node("content") as Node3D

func _mesh_node(parent: Node3D, mesh: Mesh, xf: Transform3D = Transform3D.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	parent.add_child(mi)
	return mi

## Two cold eyes behind the visor slit.
func _build_visor(head: BoneAttachment3D) -> void:
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_mat.albedo_color = Color(0.5, 1.6, 2.4)
	var s := SphereMesh.new()
	s.radius = 0.035 * _k
	s.height = 0.03 * _k
	for x in [-0.035, 0.035]:
		var e := _mesh_node(_content(head), s, Transform3D(Basis.IDENTITY, Vector3(x * _k, 0.1 * _k, 0.1 * _k)))
		e.material_override = _eye_mat
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_breath = Look.breath(_content(head), Vector3(0.0, 0.06 * _k, 0.16 * _k))
	_breath.scale_amount_max = 2.6
	_breath.scale_amount_min = 1.2

## Crown of ice spikes rising round the top of the helm (no horns).
func _build_crown(head: BoneAttachment3D) -> void:
	var m := Kit.new(77)
	m.use("ice")
	var top := 0.2 * _k
	var ring_r := 0.105 * _k
	m.cyl(Vector3(0.0, top - 0.02 * _k, 0.0), ring_r * 1.08, 0.045 * _k, 16, ring_r * 1.02, 0.008 * _k)
	for i in 9:
		var a := TAU * float(i) / 9.0
		var front := cos(a) # +z = face
		var h := (0.11 + 0.13 * maxf(front, 0.0) + 0.04 * float(i % 2)) * _k
		var r := (0.028 + 0.01 * maxf(front, 0.0)) * _k
		m.push(Transform3D(Basis(Vector3(cos(a + PI * 0.5), 0.0, -sin(a + PI * 0.5)), -0.18), Vector3(sin(a) * ring_r, top, cos(a) * ring_r)))
		m.lathe(PackedVector2Array([Vector2(r, 0.0), Vector2(r * 0.85, h * 0.35), Vector2(r * 0.45, h * 0.75), Vector2(0.0, h)]), 5)
		m.pop()
	var crown := _mesh_node(_content(head), m.commit("main", {"ice": Mats.ice({"glow": 0.9})}))
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Fur mantle over the shoulders (shell fur, like the Abominable Snowman's coat) and a frosted navy cape down the back.
func _build_mantle(chest: BoneAttachment3D) -> void:
	var m := Kit.new(5)
	m.use("fur")
	var y0 := 0.13 * _k
	# A stole that hugs the neck and drapes down over the shoulder plates (shoulders sit at about 0.17 k out).
	m.push(Transform3D(Basis.from_scale(Vector3(1.2, 1.0, 0.85)), Vector3(0.0, y0, -0.016 * _k)))
	var prof := PackedVector2Array()
	for q in [Vector2(0.072, 0.03), Vector2(0.095, -0.012), Vector2(0.15, -0.035), Vector2(0.195, -0.07), Vector2(0.21, -0.045), Vector2(0.18, 0.012), Vector2(0.125, 0.055), Vector2(0.085, 0.07), Vector2(0.072, 0.03)]:
		prof.append(q * _k)
	m.lathe(prof, 28, true)
	m.pop()
	var base := m.commit("main", {})
	var fur_mesh := _with_rest(base)
	var shader := load(FUR_SHADER) as Shader
	var under := StandardMaterial3D.new()
	under.albedo_color = Color(0.36, 0.42, 0.5)
	under.roughness = 1.0
	_mesh_node(_content(chest), fur_mesh).material_override = under
	for k in FUR_SHELLS:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("shell", float(k + 1) / FUR_SHELLS)
		mat.set_shader_parameter("fur_length", 0.05 * _k)
		mat.set_shader_parameter("density", 70.0)
		_fur_mats.append(mat)
		var shell := _mesh_node(_content(chest), fur_mesh)
		shell.material_override = mat
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Cape: a heavy sheet from under the mantle at the back, falling to the calves.
	var c := Kit.new(6)
	c.use("cloth")
	var nu := 8
	var nv := 10
	var pts := PackedVector3Array()
	var w := 0.42 * _k
	var length := 1.05 * _k
	for i in nu + 1:
		var u := float(i) / nu
		for j in nv + 1:
			var v := float(j) / nv
			var x := (u - 0.5) * lerpf(w, w * 1.35, v)
			# Wraps round the back at the top, hangs in loose folds lower down.
			var curl := -cos((u - 0.5) * PI) * lerpf(0.13, 0.07, v) * _k
			var folds := sin(u * TAU * 2.5) * 0.03 * _k * smoothstep(0.1, 0.8, v)
			pts.append(Vector3(x, y0 + 0.05 * _k - v * length, -0.1 * _k - v * 0.14 * _k + curl + folds))
	c.patch(pts, nu, nv, Vector2.ONE, true)
	var cloth := ShaderMaterial.new()
	cloth.shader = load(CLOTH_SHADER)
	cloth.set_shader_parameter("grime", Mats.tex("grime"))
	cloth.set_shader_parameter("cloth", Color(0.09, 0.13, 0.22))
	cloth.set_shader_parameter("sway", 0.35)
	cloth.set_shader_parameter("seed", 3.0)
	cloth.set_shader_parameter("crest_on", false)
	_mesh_node(_content(chest), c.commit("main", {"cloth": cloth}))

## Kit mesh -> mesh with the rest position in CUSTOM0 and full fur length in COLOR.r (what yeti_fur.gdshader reads).
func _with_rest(base: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in base.get_surface_count():
		var arr := base.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var rest := PackedFloat32Array()
		var cols := PackedColorArray()
		for v in verts:
			var q := v / _k * 2.2
			rest.append_array([q.x, q.y, q.z, 0.0])
			cols.append(Color(1, 1, 1, 1))
		arr[Mesh.ARRAY_CUSTOM0] = rest
		arr[Mesh.ARRAY_COLOR] = cols
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return out

## Double-bladed ice spear (Dec 15, replaces the halberd): dark steel shaft with cyan rune bands, a leather grip in the middle
## where his hand holds it, and a long leaf-shaped ice blade with a glowing fuller and swept guard lugs at each end.
## Local +Y up the shaft, butt end at y = 0 before the grip offset; while he sleeps it stands planted beside the throne.
## (The node keeps the name Halberd so nothing else changes.)
func _build_halberd() -> void:
	var L := spear_length * model_scale / 4.2
	_grip_at = L * 0.5
	var blade_len := minf(1.45 * model_scale / 4.2, L * 0.3)
	var m := Kit.new(9)
	m.use("metal", Color(0.16, 0.2, 0.26))
	m.cyl(Vector3(0.0, blade_len - 0.05, 0.0), 0.05, L - blade_len * 2.0 + 0.1, 8)
	m.use("leather", Color(0.18, 0.12, 0.09))
	for k in 10:
		m.cyl(Vector3(0.0, _grip_at - 0.55 + k * 0.11, 0.0), 0.062, 0.08, 8, 0.058)
	m.use("rune")
	for y in [_grip_at - 0.85, _grip_at + 0.75, blade_len + 0.35, L - blade_len - 0.42]:
		m.cyl(Vector3(0.0, y, 0.0), 0.07, 0.06, 10)
	# One blade head per end: the top one as built, the bottom one turned end over end.
	for head in [Transform3D(Basis.IDENTITY, Vector3(0.0, L - blade_len, 0.0)), Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0.0, blade_len, 0.0))]:
		m.push(head)
		_spear_head(m, blade_len)
		m.pop()
	var rune := StandardMaterial3D.new()
	rune.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rune.albedo_color = Color(0.4, 1.5, 2.3)
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.metallic = 0.85
	metal.roughness = 0.32
	var leather := StandardMaterial3D.new()
	leather.vertex_color_use_as_albedo = true
	leather.roughness = 0.8
	_halberd = Node3D.new()
	_halberd.name = "Halberd"
	var mesh := _mesh_node(_halberd, m.commit("main", {"metal": metal, "leather": leather, "rune": rune, "ice": Mats.ice({"glow": 1.1})}))
	mesh.position.y = -_grip_at
	add_child(_halberd)
	_halberd.top_level = true

## One spear head from y = 0 (socket) to y = len (tip): socket collar, swept guard lugs, leaf blade, glowing fuller.
func _spear_head(m: Kit, blen: float) -> void:
	m.use("metal", Color(0.3, 0.36, 0.44))
	m.cyl(Vector3(0.0, -0.1, 0.0), 0.085, 0.32, 8, 0.065, 0.02) # socket
	m.cyl(Vector3(0.0, 0.18, 0.0), 0.1, 0.06, 10) # collar
	# Guard lugs swept back towards the grip, both sides (outline in the blade plane, extruded thin).
	var flat := Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))
	for s in [-1.0, 1.0]:
		var lug := PackedVector2Array([Vector2(0.05 * s, 0.24), Vector2(0.3 * s, 0.16), Vector2(0.42 * s, -0.06), Vector2(0.24 * s, 0.1), Vector2(0.05 * s, 0.12)])
		if s < 0.0:
			lug.reverse()
		m.push(Transform3D(flat, Vector3(0.02, 0.0, 0.0)))
		m.prism(lug, 0.0, 0.04, 0.008)
		m.pop()
	# Leaf blade: widest a third of the way up, long taper to a needle tip.
	var w := 0.2 * blen / 1.45
	var prof := [[0.0, 0.07], [0.12, 0.6], [0.3, 1.0], [0.55, 0.78], [0.8, 0.4], [1.0, 0.0]]
	var out := PackedVector2Array()
	for q: Array in prof:
		out.append(Vector2(w * float(q[1]), 0.2 + (blen - 0.2) * float(q[0])))
	for i in range(prof.size() - 2, -1, -1):
		var q: Array = prof[i]
		out.append(Vector2(-w * float(q[1]), 0.2 + (blen - 0.2) * float(q[0])))
	m.use("ice")
	m.push(Transform3D(flat, Vector3(0.03, 0.0, 0.0)))
	m.prism(out, 0.0, 0.06, 0.014)
	m.pop()
	# Fuller: a narrow glowing rune line down the middle of the blade, proud of both faces.
	var fuller := PackedVector2Array()
	for q: Array in [[0.04, 0.12], [0.6, 0.1], [0.82, 0.0]]:
		fuller.append(Vector2(w * float(q[1]), 0.2 + (blen - 0.2) * float(q[0])))
	for q: Array in [[0.6, 0.1], [0.04, 0.12]]:
		fuller.append(Vector2(-w * float(q[1]), 0.2 + (blen - 0.2) * float(q[0])))
	m.use("rune")
	m.push(Transform3D(flat, Vector3(0.04, 0.0, 0.0)))
	m.prism(fuller, 0.0, 0.08, 0.0)
	m.pop()

## Frost gathering on the halberd head during every wind-up (the tell, instead of floor markers).
func _build_gather() -> void:
	_gather = CPUParticles3D.new()
	_gather.emitting = false
	_gather.amount = 40
	_gather.lifetime = 0.45
	_gather.local_coords = false
	_gather.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	_gather.emission_sphere_radius = 0.9
	_gather.direction = Vector3.ZERO
	_gather.spread = 180.0
	_gather.gravity = Vector3.ZERO
	_gather.radial_accel_min = -9.0
	_gather.radial_accel_max = -6.0
	_gather.scale_amount_min = 0.3
	_gather.scale_amount_max = 0.8
	_gather.color_ramp = Look.fade(0.7)
	var q := QuadMesh.new()
	q.size = Vector2(0.35, 0.35)
	q.material = Look.puff_material(Color(0.7, 0.95, 1.0))
	_gather.mesh = q
	_gather.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halberd.add_child(_gather)
	var L := spear_length * model_scale / 4.2
	_gather.position = Vector3(0.0, L - _grip_at - 0.75, 0.0)

func _plant_halberd() -> void:
	if _halberd.get_parent() != self:
		_halberd.reparent(self)
	_halberd.top_level = true
	_halberd.global_transform = halberd_rest.translated_local(Vector3(0.0, _grip_at, 0.0))

func _grip_halberd(blend: float) -> void:
	var hand := _content(_hand)
	if _halberd.get_parent() != hand:
		_halberd.reparent(hand, true)
		_halberd.top_level = false
	var target := Transform3D(Basis.from_euler(GRIP_ROT * PI / 180.0), GRIP_OFFSET * _k)
	if blend <= 0.0:
		_halberd.transform = target
		return
	var tw := create_tween()
	tw.tween_property(_halberd, "transform", target, blend).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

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

func _play(clip: StringName, speed: float = 1.0, blend: float = -1.0) -> void:
	_cur_clip = clip
	_anim.play(clip, blend if blend < 0.0 else maxf(blend, animation_blend_min))
	_anim.speed_scale = speed

func _clip(clip: StringName) -> Animation:
	return _lib.get_animation(clip)

func _clip_meta(clip: StringName, key: String, fallback: Variant) -> Variant:
	var a := _clip(clip)
	return a.get_meta(key, fallback) if a != null else fallback

## Metres per second the walk clip covers at normal speed.
func _walk_rate() -> float:
	var tr: Array = _clip_meta(&"walk", "travel", [0.0, 1.0, 1.2])
	return float(tr[2]) * _k / maxf(_clip(&"walk").length, 0.1)

func _keep_in_bounds() -> void:
	for o: Array in obstacles:
		var c: Vector2 = o[0]
		var need := float(o[1]) + hit_radius * 0.8
		var d := Vector2(position.x - c.x, position.z - c.y)
		if d.length() < need:
			var n := d.normalized() if d.length() > 0.01 else Vector2.RIGHT
			position.x = c.x + n.x * need
			position.z = c.y + n.y * need
	position.x = clampf(position.x, bounds.position.x, bounds.end.x)
	position.z = clampf(position.z, bounds.position.y, bounds.end.y)

func _set_charge(v: float) -> void:
	_armor.set_shader_parameter("charge", v)
	_glow.light_energy = 0.6 + v * 2.2

# ---------------------------------------------------------------- sleep / wake

func _enter_dormant() -> void:
	state = State.DORMANT
	dormant = true
	_armor.set_shader_parameter("statue", 1.0)
	_armor.set_shader_parameter("rune_glow", 0.0)
	_eye_mat.albedo_color = Color(0.25, 0.5, 0.7)
	_play(&"throne", 1.0, 0.0)
	_anim.seek(2.1, true)
	_anim.pause()
	_slump(true)
	_plant_halberd()
	_mist = Look.mist(self, Vector3(0.0, model_scale * 0.35, 0.0), model_scale * 0.22, 30)
	# Rime crystals grown over him while he slept: they burst off when he wakes.
	for q: Array in [["LeftArm", Vector3(0, 0.05, 0), Vector3(-0.3, 0, 0.6), 0.22], ["RightArm", Vector3(0, 0.05, 0), Vector3(-0.3, 0, -0.6), 0.2], ["LeftUpLeg", Vector3(0, 0.25, 0.08), Vector3(1.3, 0, 0.2), 0.16], ["RightUpLeg", Vector3(0, 0.3, 0.08), Vector3(1.3, 0, -0.3), 0.18], ["Head", Vector3(0, 0.12, -0.08), Vector3(-0.9, 0, 0), 0.14]]:
		var b := MixamoModel.bone(_skel, q[0])
		if b < 0:
			continue
		var at := BoneAttachment3D.new()
		at.bone_name = _skel.get_bone_name(b)
		_skel.add_child(at)
		var holder := Node3D.new()
		holder.scale = Vector3.ONE / maxf(_world_scale(), 0.0001)
		at.add_child(holder)
		Look.add_crystals(holder, (q[1] as Vector3) * _k, q[2], float(q[3]) * _k, _sleep_ice.size())
		_sleep_ice.append(at)

## Head bowed and shoulders sunk: the clip is paused, so these overrides stay until the next clip plays.
func _slump(on: bool) -> void:
	for q: Array in [["Head", Vector3(0.42, 0.0, 0.08)], ["Neck", Vector3(0.22, 0.0, 0.0)], ["Spine2", Vector3(0.12, 0.0, 0.0)]]:
		var b := MixamoModel.bone(_skel, q[0])
		if b < 0:
			continue
		var cur := _skel.get_bone_pose_rotation(b)
		if on:
			_skel.set_bone_pose_rotation(b, cur * Quaternion.from_euler(q[1]))

func is_dormant() -> bool:
	return dormant

## Starts the awakening: ice cracks off (shake), he grips the halberd and rises.
func wake() -> void:
	if state != State.DORMANT or not alive:
		return
	state = State.WAKING
	_t = 0.0
	_sfx("crack", -2.0)
	shake.emit(0.35)

func _update_waking(delta: float) -> void:
	# 1.2 s: the ice seal cracks and thaws, his eyes light up, then he moves.
	var u := clampf(_t / 1.2, 0.0, 1.0)
	_armor.set_shader_parameter("statue", 1.0 - u * u)
	_armor.set_shader_parameter("rune_glow", u)
	_eye_mat.albedo_color = Color(0.25, 0.5, 0.7).lerp(Color(0.6, 1.9, 2.6), u)
	_glow.light_energy = 0.6 + 2.0 * u
	if fmod(_t, 0.3) < delta:
		Look.burst(get_parent(), get_hit_center() + Vector3(randf_range(-1, 1), randf_range(-1.2, 1.2), randf_range(-1, 1)), false)
	if _t >= 1.2:
		for at in _sleep_ice:
			Look.burst(get_parent(), at.global_position, true)
			at.queue_free()
		_sleep_ice.clear()
		Look.burst(get_parent(), get_hit_center(), true)
		shake.emit(0.7)
		_sfx("crack", 2.0)
		if _mist != null:
			_mist.emitting = false
		state = State.RISING
		_t = 0.0
		_rise_from = position
		_play(&"rise", 0.85, 0.35)
		_grip_halberd(0.45)

func _update_rising(_delta: float) -> void:
	var tr: Array = _clip_meta(&"rise", "travel", [0.8, 1.9, 0.44])
	var pos := _anim.current_animation_position
	var u := clampf(inverse_lerp(float(tr[0]), float(tr[1]), pos), 0.0, 1.0)
	position = _rise_from + _facing() * float(tr[2]) * _k * u
	if not _anim.is_playing() or pos >= _clip(&"rise").length - 0.05:
		state = State.DESCEND
		_t = 0.0
		_rise_from = position
		_play(&"walk", 0.8, 0.3)

## Walks down the dais steps to its foot, then roars.
func _update_descend(delta: float) -> void:
	var to := descend_to - _rise_from
	to.y = 0.0
	var dist := to.length()
	var speed := _walk_rate() * 0.8
	var u := clampf(_t * speed / maxf(dist, 0.01), 0.0, 1.0)
	position = _rise_from + to * u
	position.y = lerpf(_rise_from.y, descend_to.y, smoothstep(0.0, 1.0, u))
	_face(to, delta, 4.0)
	if u >= 1.0:
		state = State.ROAR
		_t = 0.0
		dormant = false
		_play(&"roar", 1.0, 0.3)
		_sfx("roar", 4.0)
		shake.emit(1.0)
		Look.burst(get_parent(), global_position + Vector3(0.0, 0.5, 0.0), true)
		_frost_ring(global_position, slam_aoe_radius * 0.9, false)
		awakened.emit()

# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	_update_waves(delta)
	_update_shards(delta)
	_update_pillars(delta)
	if not alive:
		return
	if _stop_left > 0.0:
		# Hit-stop: the whole body holds the impact pose for a beat.
		_stop_left -= delta
		if _stop_left <= 0.0:
			_anim.speed_scale = _resume_speed
		return
	_t += delta
	if _holder != null:
		var pk := clampf(delta * 9.5, 0.0, 1.0)
		_holder.rotation.x = lerpf(_holder.rotation.x, _pose_pitch, pk)
		_holder.rotation.y = lerpf(_holder.rotation.y, _pose_yaw, pk)
		_holder.rotation.z = lerpf(_holder.rotation.z, _pose_roll, pk)
		_holder.position.y = lerpf(_holder.position.y, _base_holder_y - _pose_dip, pk)
	if cinematic_hold:
		return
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
			_track(delta, 0.5)
			if _t > 0.9 and _t < 1.6:
				shake.emit(0.25)
			if _t >= _clip(&"roar").length * 0.92:
				_enter_pace()
		State.PACE:
			_update_pace(delta)
		State.WINDUP, State.GLIDE, State.STRIKE:
			_update_attack(delta)
		State.RECOVER:
			_track(delta, 0.6)
			if _t >= recover_time / _speed():
				_enter_pace()

func _speed() -> float:
	return maxf(frost_attack_speed_multiplier, 0.1)

## Turns to face Space Nomad at the tracking rate (scaled by `factor`).
func _track(delta: float, factor: float = 1.0) -> void:
	var to := _flat_to_player()
	if to.length_squared() < 0.0001:
		return
	var want := atan2(to.x, to.z)
	rotation.y = rotate_toward(rotation.y, want, deg_to_rad(frost_tracking_turn_rate) * factor * delta)

func _enter_pace() -> void:
	state = State.PACE
	_t = 0.0
	_pace_time = randf_range(pace_time_min, maxf(pace_time_min, pace_time_max)) / _speed()
	if _mark != null:
		_mark.visible = false
	_reset_windup_pose()
	_set_frost_tint(Color(0.5, 0.85, 1.0))
	_set_charge(0.0)
	_gather.emitting = false
	_play(&"idle", 1.0, 0.2)

func _update_pace(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	_track(delta)
	var want := melee_aoe_radius * 0.55
	if _player_ok() and dist > want:
		position += to_p.normalized() * move_speed * delta
		_keep_in_bounds()
		if _cur_clip != &"walk":
			_play(&"walk", move_speed / maxf(_walk_rate(), 0.1), 0.2)
	elif _cur_clip != &"idle":
		_play(&"idle", 1.0, 0.25)
	if _player_ok() and _t >= _pace_time:
		_begin_attack(_choose(dist))

## Close: halberd work and the nova. Mid: lunge, slam, pillars, spikes. Far: spikes, lunge, pillars, slam. Never the same twice.
func _choose(dist: float) -> int:
	var w := {}
	if dist <= melee_aoe_radius * 0.9:
		w = {Atk.CLEAVE: 3.0, Atk.SWEEP: 3.0, Atk.SLAM: 1.0, Atk.PILLARS: 1.0}
		if dist <= nova_radius:
			w[Atk.NOVA] = 2.5
	elif dist <= melee_aoe_radius * 2.2:
		w = {Atk.LUNGE: 3.0, Atk.SLAM: 2.0, Atk.PILLARS: 2.0, Atk.SPIKES: 2.0}
		if dist <= melee_aoe_radius * 1.2:
			w[Atk.CLEAVE] = 1.0
	else:
		w = {Atk.SPIKES: 3.0, Atk.LUNGE: 3.0, Atk.PILLARS: 2.0, Atk.SLAM: 2.0}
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

# ---------------------------------------------------------------- clips

func _bind_clips() -> void:
	_role_clips.clear()
	for role: int in ROLE_WANTS:
		var wants: Array = ROLE_WANTS[role]
		var pick: StringName = &""
		if auto_bind_best_available_animations:
			for wname: String in wants:
				if _lib.has_animation(StringName(wname)):
					pick = StringName(wname)
					break
		else:
			for i in range(wants.size() - 1, -1, -1):
				if _lib.has_animation(StringName(wants[i])):
					pick = StringName(wants[i])
					break
		if pick == &"":
			# Older clip library: the first-generation three still cover every move.
			for wname: String in ["cleave", "sweep", "slam", "idle"]:
				if _lib.has_animation(StringName(wname)):
					pick = StringName(wname)
					break
		_role_clips[role] = pick

func _role_clip(a: int) -> StringName:
	return _role_clips.get(a, &"idle")

func _hit_of(clip: StringName) -> float:
	var a := _clip(clip)
	if a == null:
		return 0.5
	return float(a.get_meta("hit", a.length * 0.45))

# ---------------------------------------------------------------- attacks

func _begin_attack(a: int) -> void:
	_atk = a
	_last_atk = a
	state = State.WINDUP
	_t = 0.0
	_hit_done = false
	_locked = false
	_volleys_left = 0
	var to_p := _flat_to_player()
	_lock_dir = to_p.normalized() if to_p.length_squared() > 0.01 else _facing()
	var base: float = [cleave_windup, sweep_windup, slam_windup, spike_windup, pillar_windup, nova_windup, lunge_windup][a] * _tele_k(ATK_KEYS[a])
	_windup = maxf(base / _speed(), track_lock_lead + 0.12)
	_glide = maxf(skate_time / _speed(), 0.15) if a == Atk.LUNGE else 0.0
	var clip := _role_clip(a)
	var hit := _hit_of(clip)
	if a == Atk.LUNGE and _clip_has_travel(clip):
		# Crouch into the push-off during the wind-up; the glide plays the slide itself.
		var tr: Array = _clip_meta(clip, "travel", [0.1, hit, 1.0])
		_start_clip(clip, float(tr[0]), _windup)
	else:
		_start_clip(clip, hit, _windup + _glide)
	_leap_from = global_position
	_leap_to = global_position
	if a == Atk.SLAM:
		_aim_leap()
	_gather.emitting = true
	attack_started.emit(ATK_NAMES[a])
	_telegraph_attack(a)

## Plays `clip` so that it reaches clip time `reach` exactly `seconds` from now: never faster than 1.6x or slower than 0.55x;
## when it would have to be faster, it starts part-way in instead (long spell clips keep their weight).
func _start_clip(clip: StringName, reach: float, seconds: float) -> void:
	var s := clampf(reach / maxf(seconds, 0.05), 0.55, 1.6)
	var from := maxf(reach - s * seconds, 0.0)
	_cur_clip = clip
	_anim.play(clip, maxf(0.12, animation_blend_min))
	_anim.seek(from, true)
	_anim.speed_scale = s

func _clip_has_travel(clip: StringName) -> bool:
	return (_clip_meta(clip, "travel", []) as Array).size() == 3

func _show_mark(at: Vector3, radius: float, half_deg: float) -> void:
	_mark_mat.set_shader_parameter("shape", 0)
	_mark_mat.set_shader_parameter("half_angle", deg_to_rad(half_deg) if half_deg < 179.0 else 4.0)
	_mark_mat.set_shader_parameter("fill", 0.0)
	_mark.global_rotation = Vector3(0.0, rotation.y, 0.0)
	_mark.scale = Vector3(radius, 1.0, radius)
	_mark.global_position = Vector3(at.x, 0.07, at.z)
	_mark.visible = true

## Landing spot of the Ground Slam: just short of Space Nomad, at most slam_leap_max away, inside the hall.
func _aim_leap() -> void:
	var to_p := _flat_to_player()
	var reach := clampf(to_p.length() - 1.4, 0.0, slam_leap_max)
	var dir := to_p.normalized() if to_p.length_squared() > 0.01 else _facing()
	var land := _leap_from + dir * reach
	land.x = clampf(land.x, bounds.position.x, bounds.end.x)
	land.z = clampf(land.z, bounds.position.y, bounds.end.y)
	land.y = _leap_from.y
	_leap_to = land

func _update_attack(delta: float) -> void:
	var clip := _cur_clip
	if state == State.WINDUP:
		var left := _windup + _glide - _t
		if _atk == Atk.LUNGE:
			left = _windup - _t
		if not _locked and left > track_lock_lead:
			_track(delta)
			var to_p := _flat_to_player()
			if to_p.length_squared() > 0.01:
				_lock_dir = to_p.normalized()
			if _atk == Atk.SLAM:
				_aim_leap()
		elif not _locked:
			_locked = true
			_lock_dir = _facing()
		var u := clampf(_t / maxf(_windup, 0.01), 0.0, 1.0)
		_set_charge(u * u)
		match _atk:
			Atk.CLEAVE: # tall backward arch, spear drawn high overhead
				_pose_pitch = -0.18 * u
				_pose_yaw = -0.16 * u
				_pose_roll = 0.07 * u
				_pose_dip = 0.0
			Atk.SWEEP: # deep lateral torso coil to the sweeping flank
				_pose_pitch = 0.06 * u
				_pose_yaw = 0.36 * _sweep_dir * u
				_pose_roll = -0.12 * _sweep_dir * u
				_pose_dip = 0.09 * u
			Atk.SLAM: # spring-loaded crouch early, then high overhead arch mid-leap
				_pose_pitch = lerpf(0.18, -0.16, u)
				_pose_yaw = 0.0
				_pose_roll = 0.0
				_pose_dip = 0.22 * (1.0 - u)
			Atk.SPIKES: # forward fencing thrust lean, right shoulder cocked back
				_pose_pitch = 0.20 * u
				_pose_yaw = -0.24 * u
				_pose_roll = 0.08 * u
				_pose_dip = 0.06 * u
			Atk.PILLARS: # heavy haft-driving crouch, tilted over the shaft
				_pose_pitch = 0.24 * u
				_pose_yaw = 0.14 * u
				_pose_roll = -0.14 * u
				_pose_dip = 0.18 * u
			Atk.NOVA: # chest thrown open skyward, slight levitation lift
				_pose_pitch = -0.26 * u
				_pose_yaw = 0.0
				_pose_roll = 0.06 * sin(_t * 18.0) * u
				_pose_dip = -0.06 * u
			Atk.LUNGE: # low speed-skater coil before push-off
				_pose_pitch = 0.28 * u
				_pose_yaw = 0.24 * u
				_pose_roll = 0.14 * u
				_pose_dip = 0.24 * u
		if _atk == Atk.SLAM:
			_move_leap(clip)
		if _t >= _windup:
			if _atk == Atk.LUNGE:
				_begin_glide()
			else:
				_do_strike()
	elif state == State.GLIDE:
		var g := clampf((_t - _windup) / maxf(_glide, 0.01), 0.0, 1.0)
		var p := _leap_from.lerp(_leap_to, 1.0 - pow(1.0 - g, 2.2))
		position.x = p.x
		position.z = p.z
		_keep_in_bounds()
		_trail_t -= delta
		if _trail_t <= 0.0:
			_trail_t = 0.05
			Look.burst(get_parent(), global_position + Vector3(0.0, 0.15, 0.0), false)
		# Body contact during the glide hurts too.
		if not _hit_done and _player_ok() and _flat_to_player().length() < hit_radius + 0.8:
			_hit_done = true
			_hit(lunge_damage * 0.7, heavy_knockback)
		if g >= 1.0:
			_do_strike()
	elif state == State.STRIKE:
		_update_volleys(delta)
		var a := _clip(clip)
		var end := a.length - 0.05 if a != null else 0.0
		var follow := 0.75 if _atk in [Atk.SPIKES, Atk.NOVA, Atk.PILLARS] else 0.6
		if _volleys_left <= 0 and (not _anim.is_playing() or _anim.current_animation_position >= minf(end, _hit_of(clip) + follow)):
			state = State.RECOVER
			_t = 0.0
			_play(&"idle", 1.0, 0.3)

func _move_leap(clip: StringName) -> void:
	var tr: Array = _clip_meta(clip, "travel", [0.13, 1.67, 4.0])
	var hit := _hit_of(clip)
	var lu := clampf(inverse_lerp(float(tr[0]), minf(float(tr[1]), hit), _anim.current_animation_position), 0.0, 1.0)
	var p := _leap_from.lerp(_leap_to, smoothstep(0.0, 1.0, lu))
	position.x = p.x
	position.z = p.z
	_keep_in_bounds()

func _begin_glide() -> void:
	state = State.GLIDE
	_locked = true
	_pose_pitch = 0.16
	_pose_yaw = 0.0
	_pose_roll = 0.0
	_pose_dip = 0.10
	_leap_from = global_position
	var to_p := _flat_to_player()
	var reach := clampf(to_p.length() + 1.5, 3.0, skate_distance)
	var dest := _leap_from + _lock_dir * reach
	dest.x = clampf(dest.x, bounds.position.x, bounds.end.x)
	dest.z = clampf(dest.z, bounds.position.y, bounds.end.y)
	_leap_to = dest
	var clip := _cur_clip
	var hit := _hit_of(clip)
	if _clip_has_travel(clip):
		var tr: Array = _clip_meta(clip, "travel", [0.1, hit, 1.0])
		_anim.speed_scale = clampf((hit - float(tr[0])) / maxf(_glide, 0.05), 0.5, 3.0)
	_sfx("skate", 0.0, 1.0)

func _do_strike() -> void:
	state = State.STRIKE
	_locked = true
	if _mark != null:
		_mark.visible = false
	_reset_windup_pose()
	_set_frost_tint(Color(0.5, 0.85, 1.0))
	_set_charge(0.0)
	_gather.emitting = false
	_strike()
	# Hit-stop, then a slightly quick follow-through.
	_resume_speed = 1.1
	_anim.speed_scale = 0.0
	_stop_left = hit_stop_time

func _strike() -> void:
	var fwd := _facing()
	match _atk:
		Atk.CLEAVE:
			_sfx_impact("hit", 2.0, 0.85)
			shake.emit(0.75)
			_swing_fx(melee_aoe_radius, cleave_half_angle_deg)
			for i in 4:
				_scar(global_position + fwd * (1.6 + i * 1.1), 0.55 + 0.15 * i)
			if _in_wedge(melee_aoe_radius, cleave_half_angle_deg, fwd) and player.global_position.y < 2.4:
				_hit(cleave_damage, heavy_knockback)
		Atk.SWEEP:
			_sfx_impact("hit", 0.0, 1.1)
			shake.emit(0.55)
			_swing_fx(melee_aoe_radius * 1.05, sweep_half_angle_deg)
			# Low sweep: a jump clears it.
			if _in_wedge(melee_aoe_radius * 1.05, sweep_half_angle_deg, fwd) and player.global_position.y < 0.9:
				_hit(sweep_damage, heavy_knockback * 0.8)
		Atk.SLAM:
			_sfx_impact("hit", 4.0, 0.7)
			_sfx("crack", 0.0, 0.8)
			shake.emit(1.0)
			var at := global_position + fwd * 1.0
			Look.burst(get_parent(), at + Vector3(0.0, 0.3, 0.0), true)
			for i in 6:
				var ang := TAU * i / 6.0
				_scar(at + Vector3(cos(ang), 0.0, sin(ang)) * 1.4, 0.8)
			_frost_ring(at, shockwave_radius, true)
			if _player_ok() and _flat_gap(at) <= slam_aoe_radius * 0.42 and player.global_position.y < 1.2:
				_hit(slam_damage, heavy_knockback)
		Atk.SPIKES:
			_sfx_impact("spike", 0.0, 1.0)
			shake.emit(0.35)
			_volleys_left = maxi(ice_spike_volleys, 1)
			_volley_t = 0.0
		Atk.PILLARS:
			_sfx_impact("hit", 0.0, 0.6)
			_sfx("crack", -2.0, 0.6)
			shake.emit(0.6)
			Look.burst(get_parent(), global_position + fwd * 1.2 + Vector3(0.0, 0.2, 0.0), true)
			_queue_pillars(fwd)
		Atk.NOVA:
			_sfx_impact("nova", 3.0, 1.0)
			shake.emit(0.7)
			_frost_ring(global_position, nova_radius, false, 26.0)
			for i in 10:
				var ang := TAU * i / 10.0
				Look.burst(get_parent(), global_position + Vector3(cos(ang), 0.0, sin(ang)) * nova_radius * 0.6 + Vector3(0.0, 0.6, 0.0), i % 2 == 0)
				_scar(global_position + Vector3(cos(ang), 0.0, sin(ang)) * nova_radius * 0.75, 0.5)
			if _player_ok() and _flat_to_player().length() <= nova_radius:
				_hit(nova_damage, heavy_knockback * 0.9)
		Atk.LUNGE:
			_sfx_impact("hit", 2.0, 0.95)
			shake.emit(0.7)
			_swing_fx(4.2, 70.0)
			_scar(global_position + fwd * 2.0, 0.9)
			if not _hit_done and _in_wedge(4.2, 70.0, fwd) and player.global_position.y < 2.0:
				_hit_done = true
				_hit(lunge_damage, heavy_knockback)

## Sends the hit to the car (damage, Chilled + Slow, knockback, stagger clip).
func _hit(fraction: float, knockback: float) -> void:
	last_hit_knockback = knockback
	hit_player.emit(self, fraction)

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
	return d < 1.4 or half_deg >= 179.0 or to.normalized().dot(fwd) >= cos(deg_to_rad(half_deg))

## Ice spray along the arc the halberd just cut (a fading fan only with the indicators switch on).
func _swing_fx(radius: float, half_deg: float) -> void:
	var steps := 5 if half_deg < 90.0 else 11
	for i in steps:
		var a := rotation.y + deg_to_rad(lerpf(-half_deg, half_deg, float(i) / float(steps - 1)))
		var p := global_position + Vector3(sin(a), 0.0, cos(a)) * radius * 0.7 + Vector3(0.0, 0.4, 0.0)
		Look.burst(get_parent(), p, i == steps / 2)

## Frost scar: a clump of ice crystals that punches up out of the deck where a blow landed, then melts away.
func _scar(at: Vector3, size: float) -> void:
	var host := Node3D.new()
	host.top_level = true
	add_child(host)
	host.global_position = Vector3(at.x, 0.02, at.z)
	host.rotation.y = randf() * TAU
	Look.add_crystals(host, Vector3.ZERO, Vector3(randf_range(-0.2, 0.2), 0.0, randf_range(-0.2, 0.2)), size, randi() % 3)
	host.scale = Vector3(1.0, 0.05, 1.0)
	var tw := host.create_tween()
	tw.tween_property(host, "scale", Vector3.ONE, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.1)
	tw.tween_property(host, "scale", Vector3(1.0, 0.02, 1.0), 0.5).set_ease(Tween.EASE_IN)
	tw.tween_callback(host.queue_free)

# ---------------------------------------------------------------- glacial spike burst

static func _shard() -> ArrayMesh:
	if _shard_mesh == null:
		var m := Kit.new(41)
		m.use("ice")
		# Long faceted shard, tip towards -Z (so look_at aims it).
		m.push(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.0, 0.55)))
		m.lathe(PackedVector2Array([Vector2(0.0, -0.1), Vector2(0.11, 0.08), Vector2(0.14, 0.42), Vector2(0.08, 0.85), Vector2(0.0, 1.25)]), 6)
		m.pop()
		for s in [-1.0, 1.0]:
			m.push(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5).rotated(Vector3.UP, 0.35 * s), Vector3(0.09 * s, 0.0, 0.3)))
			m.lathe(PackedVector2Array([Vector2(0.0, -0.05), Vector2(0.05, 0.05), Vector2(0.04, 0.3), Vector2(0.0, 0.5)]), 5)
			m.pop()
		_shard_mesh = m.commit("main", {"ice": Mats.ice({"glow": 1.4})})
	return _shard_mesh

func _update_volleys(delta: float) -> void:
	if _volleys_left <= 0:
		return
	_volley_t -= delta
	if _volley_t > 0.0:
		return
	_volley_t = 0.2
	var odd := (maxi(ice_spike_volleys, 1) - _volleys_left) % 2 == 1
	_volleys_left -= 1
	_fire_volley(odd)

## One fan of ice_spike_count shards round the locked aim; every second volley is offset half a gap to close the holes.
func _fire_volley(offset: bool) -> void:
	var n := maxi(ice_spike_count, 1)
	var spread := deg_to_rad(ice_spike_spread_deg)
	var base := atan2(_lock_dir.x, _lock_dir.z)
	var from := global_position + _lock_dir * 1.6 + Vector3(0.0, model_scale * 0.5, 0.0)
	var target_y := 1.0
	_sfx("spike", -3.0, randf_range(0.9, 1.1))
	for i in n:
		var u := 0.5 if n == 1 else float(i) / float(n - 1)
		if offset and n > 1:
			u = clampf(u + 0.5 / float(n - 1), 0.0, 1.0) if i < n - 1 else 0.0
		var ang := base + (u - 0.5) * spread
		var flat := Vector3(sin(ang), 0.0, cos(ang))
		var dist := maxf(_flat_to_player().length(), 4.0)
		var vel := (flat * dist + Vector3(0.0, target_y - from.y, 0.0)).normalized() * ice_spike_speed
		var mi := MeshInstance3D.new()
		mi.mesh = _shard()
		mi.top_level = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.global_position = from + flat * 0.3
		mi.look_at(mi.global_position + vel, Vector3.UP)
		var trail := CPUParticles3D.new()
		trail.amount = 10
		trail.lifetime = 0.35
		trail.local_coords = false
		trail.spread = 12.0
		trail.direction = Vector3(0, 0, 1)
		trail.initial_velocity_min = 0.2
		trail.initial_velocity_max = 0.8
		trail.gravity = Vector3.ZERO
		trail.scale_amount_min = 0.4
		trail.scale_amount_max = 0.9
		trail.color_ramp = Look.fade(0.5)
		var q := QuadMesh.new()
		q.size = Vector2(0.5, 0.5)
		q.material = Look.puff_material(Color(0.75, 0.93, 1.0))
		trail.mesh = q
		mi.add_child(trail)
		_shards.append({"node": mi, "vel": vel, "life": 2.2, "hit": false})

func _update_shards(delta: float) -> void:
	for i in range(_shards.size() - 1, -1, -1):
		var s: Dictionary = _shards[i]
		var node: MeshInstance3D = s["node"]
		if not is_instance_valid(node):
			_shards.remove_at(i)
			continue
		var vel: Vector3 = s["vel"]
		node.global_position += vel * delta
		s["life"] = float(s["life"]) - delta
		var p := node.global_position
		var dead := float(s["life"]) <= 0.0 or p.y <= 0.05 or p.x < bounds.position.x - 4.0 or p.x > bounds.end.x + 4.0 \
				or p.z < bounds.position.y - 6.0 or p.z > bounds.end.y + 6.0
		if alive and not bool(s["hit"]) and player != null and is_instance_valid(player) and _player_ok():
			var pc := player.global_position + Vector3(0.0, 0.9, 0.0)
			if Vector2(pc.x - p.x, pc.z - p.z).length() < 0.75 and absf(pc.y - p.y) < 1.2:
				s["hit"] = true
				dead = true
				if not _hit_done: # one shard hit per burst
					_hit_done = true
					_hit(spike_damage, 4.0)
		if dead:
			Look.burst(get_parent(), p, false)
			node.queue_free()
			_shards.remove_at(i)

# ---------------------------------------------------------------- permafrost pillars

static func _pillar(kind: int) -> ArrayMesh:
	if _pillar_meshes.is_empty():
		for k in 3:
			var m := Kit.new(90 + k)
			m.use("ice")
			# A tall jagged main spike with leaning shards round its foot (1 unit tall, grows along +Y).
			m.lathe(PackedVector2Array([Vector2(0.34, -0.15), Vector2(0.4, 0.1), Vector2(0.3, 0.45), Vector2(0.16, 0.8), Vector2(0.0, 1.0)]), 6)
			for j in 4 + k:
				var a: float = TAU * j / float(4 + k) + m.rf(-0.3, 0.3)
				var h := m.rf(0.35, 0.7)
				m.push(Transform3D(Basis(Vector3(cos(a), 0.0, sin(a)), m.rf(0.3, 0.6)), Vector3(sin(a) * 0.22, 0.0, -cos(a) * 0.22)))
				m.lathe(PackedVector2Array([Vector2(0.14, -0.1), Vector2(0.16, h * 0.3), Vector2(0.08, h * 0.75), Vector2(0.0, h)]), 5)
				m.pop()
			_pillar_meshes.append(m.commit("main", {"ice": Mats.ice({"glow": 0.8})}))
	return _pillar_meshes[posmod(kind, 3)]

## Lines of pillars fanned round the locked direction, erupting one after another outwards from his feet.
func _queue_pillars(fwd: Vector3) -> void:
	var lines := maxi(pillar_lines, 1)
	var base := atan2(fwd.x, fwd.z)
	for l in lines:
		var off := 0.0 if lines == 1 else lerpf(-pillar_fan_deg, pillar_fan_deg, float(l) / float(lines - 1))
		var ang := base + deg_to_rad(off)
		var dir := Vector3(sin(ang), 0.0, cos(ang))
		for k in maxi(pillar_count, 1):
			var at := global_position + dir * (1.8 + k * pillar_spacing)
			if at.x < bounds.position.x - 1.0 or at.x > bounds.end.x + 1.0 or at.z < bounds.position.y - 1.0 or at.z > bounds.end.y + 1.0:
				break
			_pending.append({"t": k * pillar_stagger, "pos": Vector3(at.x, 0.0, at.z)})

func _update_pillars(delta: float) -> void:
	for i in range(_pending.size() - 1, -1, -1):
		var q: Dictionary = _pending[i]
		q["t"] = float(q["t"]) - delta
		if float(q["t"]) <= 0.0:
			_pending.remove_at(i)
			if alive:
				_erupt(q["pos"])

func _erupt(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _pillar(randi() % 3)
	mi.top_level = true
	add_child(mi)
	var h := pillar_height * randf_range(0.8, 1.15)
	var w := pillar_radius * randf_range(0.9, 1.2)
	mi.global_position = at
	mi.rotation = Vector3(randf_range(-0.12, 0.12), randf() * TAU, randf_range(-0.12, 0.12))
	mi.scale = Vector3(w, 0.05, w)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(w, h, w), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(pillar_linger, 0.1))
	tw.tween_property(mi, "scale", Vector3(w * 0.7, 0.02, w * 0.7), 0.35).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	Look.burst(get_parent(), at + Vector3(0.0, 0.3, 0.0), randf() < 0.35)
	if randf() < 0.4:
		_sfx("crack", -8.0, randf_range(1.1, 1.5))
	if _player_ok() and not _hit_done and _flat_gap(at) < pillar_radius + 0.35 and player.global_position.y < h * 0.6:
		_hit_done = true
		_hit(pillar_damage, 6.0)

# ---------------------------------------------------------------- shockwave rings

## Expanding ring of snow; `harmful` rings hit a grounded player as they pass (jump or roll to clear them).
func _frost_ring(at: Vector3, reach: float, harmful: bool, speed: float = -1.0) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load(WAVE_SHADER)
	var cm := CylinderMesh.new()
	cm.top_radius = 1.04
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 72
	cm.cap_top = false
	cm.cap_bottom = false
	var ring := MeshInstance3D.new()
	ring.mesh = cm
	ring.material_override = mat
	ring.top_level = true
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = Vector3(at.x, 0.45, at.z)
	_waves.append({"node": ring, "mat": mat, "r": 0.6, "reach": reach, "hit": not harmful,
			"speed": shockwave_speed if speed <= 0.0 else speed, "puff": 0.0})

func _update_waves(delta: float) -> void:
	for i in range(_waves.size() - 1, -1, -1):
		var w: Dictionary = _waves[i]
		var node: MeshInstance3D = w["node"]
		var reach := float(w["reach"])
		var r := float(w["r"]) + float(w["speed"]) * delta
		w["r"] = r
		node.scale = Vector3(r, 0.9, r)
		(w["mat"] as ShaderMaterial).set_shader_parameter("strength", clampf((reach - r) / 2.5, 0.0, 1.0))
		# Snow kicked up along the front of the wave.
		w["puff"] = float(w["puff"]) - delta
		if float(w["puff"]) <= 0.0 and r > 1.5:
			w["puff"] = 0.12
			var ang := randf() * TAU
			Look.burst(get_parent(), node.global_position + Vector3(cos(ang) * r, -0.3, sin(ang) * r), false)
		if not bool(w["hit"]) and alive and _player_ok() and absf(_flat_gap(node.global_position) - r) < 0.55:
			var grounded := player is CharacterBody3D and (player as CharacterBody3D).is_on_floor()
			if (grounded or player.global_position.y < 0.35) and not bool(player.get("is_rolling")):
				w["hit"] = true
				_hit(shockwave_damage, 6.0)
		if r >= reach:
			node.queue_free()
			_waves.remove_at(i)

# ---------------------------------------------------------------- damage

func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, model_scale * (0.33 if state <= State.RISING else 0.5), 0.0)

func take_hit(damage: float) -> void:
	if not alive:
		return
	if dormant:
		# The ice seal turns the blade: a spray of frost and no damage.
		Look.burst(get_parent(), get_hit_center(), false)
		return
	if _finale_state != 0:
		# Invulnerable through the finale: a spray of frost and no damage.
		Look.burst(get_parent(), get_hit_center(), false)
		return
	var floor_hp := max_hp * finale_hp_fraction if finale_enabled else 0.0
	hp = maxf(hp - damage, floor_hp)
	hp_changed.emit(hp, max_hp)
	_flash()
	Look.burst(get_parent(), get_hit_center(), false)
	if hp > 0.0 and not _half_done and hp <= max_hp * phase2_threshold:
		_half_done = true
		half_health.emit()
	if floor_hp > 0.0 and hp <= floor_hp + 0.0001:
		_start_finale()
	elif hp <= 0.0:
		_die()

func _start_finale() -> void:
	_finale_state = 1
	remove_from_group("blade_target")
	finale_started.emit()
	var clip := StringName(finale_clip)
	cinematic_begin(clip, finale_clip_speed)
	_pose_pitch = finale_look_up_pitch
	_set_frost_tint(finale_color)
	var raise_t := 0.6
	if _lib != null and _lib.has_animation(clip):
		raise_t = _clip(clip).length * clampf(finale_hold_fraction, 0.05, 1.0) / maxf(finale_clip_speed, 0.05)
	var tw := create_tween()
	# 1) arms go up, then hold while he roars
	tw.tween_interval(raise_t)
	tw.tween_callback(func() -> void:
		if _anim != null:
			_anim.speed_scale = 0.0
		_sfx("roar", 2.0, 0.8))
	var roar_beats := maxi(int(finale_roar_time / 1.2), 1)
	for i in roar_beats:
		tw.tween_callback(func() -> void:
			shake.emit(0.35)
			_sfx("roar", 0.0, randf_range(0.75, 0.9)))
		tw.tween_interval(finale_roar_time / float(roar_beats))
	# 2) glow brighter and brighter blue
	tw.tween_callback(func() -> void:
		if _fx != null:
			_fx.body_aura_pulse(self, model_scale * 0.7, finale_glow_time, "ice_violet", 8)
			_fx.vortex_pull(self, Vector3(0.0, model_scale * 0.6, 0.0), finale_glow_time, "ice_violet", 3.0)
			_fx.windup_sfx(global_position, "whine_rise", 0.8, -1.0))
	tw.tween_method(_finale_glow, 0.0, 1.0, finale_glow_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# 3) impales himself, then the burst
	tw.tween_callback(func() -> void:
		if _anim != null:
			_anim.speed_scale = 1.0
		_pose_pitch = 0.5
		_pose_dip = 0.5)
	tw.tween_interval(maxf(finale_impale_time, 0.05))
	tw.tween_callback(_finale_burst)
	tw.tween_interval(0.5)
	tw.tween_callback(func() -> void:
		_finale_state = 2
		_reset_windup_pose()
		hp = 0.0
		hp_changed.emit(hp, max_hp)
		_die())

func _finale_glow(v: float) -> void:
	_finale_glow_k = v
	_set_charge(v)
	if _glow != null:
		_glow.light_color = finale_color
		_glow.light_energy = 0.6 + v * finale_glow_energy
		_glow.omni_range = 7.0 + v * 8.0
	if _eye_mat != null:
		_eye_mat.albedo_color = Color(finale_color.r * (2.0 + v * 4.0), finale_color.g * (2.0 + v * 4.0), finale_color.b * (2.2 + v * 4.0))
	_armor.set_shader_parameter("flash", v * 0.55)
	if v > 0.4 and randf() < 0.25:
		shake.emit(0.15 + v * 0.3)

func _finale_burst() -> void:
	shake.emit(1.0)
	_sfx("crack", 6.0, 0.7)
	_sfx_impact("hit", 4.0, 0.6)
	_armor.set_shader_parameter("flash", 1.0)
	var tf := create_tween()
	tf.tween_method(func(f: float) -> void: _armor.set_shader_parameter("flash", f), 1.0, 0.0, 0.8)
	if _glow != null:
		_glow.light_energy = 0.6 + finale_glow_energy * 1.6
	_set_charge(0.0)
	var origin := Vector3(global_position.x, 0.0, global_position.z)
	_frost_ring(origin, finale_radius * 1.6, false, 14.0)
	_frost_ring(origin, finale_radius * 1.0, false, 8.0)
	for i in 8:
		Look.burst(get_parent(), origin + Vector3(randf_range(-1.0, 1.0), randf_range(0.2, 2.2), randf_range(-1.0, 1.0)), i % 2 == 0)
	# Ice spikes fill the circle: a ring at the edge, inner rings, and a tall cluster round him.
	for i in finale_spike_count:
		var u := float(i) / float(maxi(finale_spike_count, 1))
		var ang := u * TAU * 3.0 + randf() * 0.3
		var rr := finale_radius * (0.25 + 0.75 * fmod(u * 3.0, 1.0))
		_finale_spike(origin + Vector3(sin(ang) * rr, 0.0, cos(ang) * rr), 0.6 + (1.0 - rr / finale_radius) * 0.7, u * 0.35)
	for i in 10:
		var a2 := TAU * i / 10.0
		_finale_spike(origin + Vector3(sin(a2), 0.0, cos(a2)) * finale_radius, 0.8, 0.05)
	finale_burst.emit(origin, finale_radius, finale_damage)

func _finale_spike(at: Vector3, size: float, delay: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _pillar(randi() % 3)
	mi.top_level = true
	add_child(mi)
	var h := finale_spike_height * size * randf_range(0.8, 1.2)
	var w := pillar_radius * size * randf_range(0.9, 1.2)
	mi.global_position = at
	mi.rotation = Vector3(randf_range(-0.2, 0.2), randf() * TAU, randf_range(-0.2, 0.2))
	mi.scale = Vector3(w, 0.05, w)
	var tw := mi.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(mi, "scale", Vector3(w, h, w), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(finale_spike_linger)
	tw.tween_property(mi, "scale", Vector3(w * 0.7, 0.02, w * 0.7), 0.5).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)

func _flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(func(v: float) -> void: _armor.set_shader_parameter("flash", v), 1.0, 0.0, 0.22)

func _clear_hazards() -> void:
	for w: Dictionary in _waves:
		(w["node"] as Node).queue_free()
	_waves.clear()
	for s: Dictionary in _shards:
		if is_instance_valid(s["node"]):
			(s["node"] as Node).queue_free()
	_shards.clear()
	_pending.clear()
	_volleys_left = 0

func _die() -> void:
	alive = false
	state = State.DEAD
	_stop_left = 0.0
	remove_from_group("blade_target")
	if _mark != null:
		_mark.visible = false
	if _fx != null:
		_fx.stop_all()
	_set_charge(0.0)
	_gather.emitting = false
	_clear_hazards()
	defeated.emit(self)
	_anim.speed_scale = 1.0
	_play(&"death", 1.0, 0.2)
	_sfx("roar", 0.0)
	shake.emit(0.8)
	# He freezes solid as he falls, then shatters.
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: _armor.set_shader_parameter("statue", v), 0.0, 1.0, 1.6)
	tw.parallel().tween_property(_eye_mat, "albedo_color", Color(0.1, 0.2, 0.3), 1.4)
	tw.tween_callback(_shatter)
	tw.tween_property(_holder, "scale", _holder.scale * 0.02, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_halberd, "scale", Vector3.ONE * 0.02, 0.3)
	tw.tween_interval(1.2)
	tw.tween_callback(queue_free)

func _shatter() -> void:
	shake.emit(0.8)
	_sfx("crack", 3.0)
	var origin := global_position + Vector3(0.0, 1.0, 0.0)
	for i in 7:
		Look.burst(get_parent(), origin + Vector3(randf_range(-1.2, 1.2), randf_range(0.0, 1.6), randf_range(-1.2, 1.2)), true)
	for i in 26:
		var frag := MeshInstance3D.new()
		frag.mesh = Look.crystals(i % 3)
		frag.top_level = true
		frag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(frag)
		frag.global_position = origin
		frag.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		frag.scale = Vector3.ONE * randf_range(0.25, 0.6)
		var v := Vector3(randf_range(-1.0, 1.0), randf_range(0.3, 1.2), randf_range(-1.0, 1.0)).normalized() * randf_range(2.5, 6.0)
		var land := origin + v * 0.7
		var ft := frag.create_tween()
		ft.tween_property(frag, "global_position", Vector3(land.x, maxf(origin.y + v.y * 0.4, 1.0), land.z), 0.35).set_ease(Tween.EASE_OUT)
		ft.tween_property(frag, "global_position:y", 0.12, 0.35).set_ease(Tween.EASE_IN)
		ft.tween_property(frag, "scale", Vector3.ZERO, 0.6).set_delay(0.9)
		ft.tween_callback(frag.queue_free)

## Called by the car after a player respawn so nothing is mid-swing.
## Cutscene hooks (frost_car_cinematics.gd). cinematic_begin stops whatever he was doing, clears his hazards and plays `clip`;
## cinematic_play swaps the clip; cinematic_end hands him back to the fight. Returns the clip's hit moment in seconds.
func cinematic_begin(clip: StringName, speed: float = 1.0) -> float:
	if not alive or _finale_state == 1:
		return 0.0
	cinematic_hold = true
	_stop_left = 0.0
	_clear_hazards()
	if _fx != null:
		_fx.stop_all()
	if _mark != null:
		_mark.visible = false
	_reset_windup_pose()
	_set_charge(0.0)
	_gather.emitting = false
	return cinematic_play(clip, speed)

func cinematic_play(clip: StringName, speed: float = 1.0) -> float:
	if not alive or _lib == null or not _lib.has_animation(clip):
		return 0.5
	_play(clip, speed, 0.3)
	return _hit_of(clip) / maxf(speed, 0.05)

func cinematic_end() -> void:
	if not cinematic_hold or _finale_state == 1:
		return
	cinematic_hold = false
	if alive and not dormant:
		_enter_pace()

func reset_to_idle() -> void:
	if alive and not dormant and _finale_state != 1:
		_stop_left = 0.0
		_anim.speed_scale = 1.0
		_clear_hazards()
		if _fx != null:
			_fx.stop_all()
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
		var growl := 1.0 + grit * sin(phase * 0.13) * sin(TAU * 31.0 * i / rate)
		var v := (sin(phase) * 0.55 * growl + sin(phase * 2.01) * 0.2 + lp * noise) * env
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

func _make_sounds() -> void:
	if not _snd.is_empty():
		return
	_snd["charge"] = _tone(160.0, 420.0, 0.9, 0.6)
	_snd["hit"] = _tone(140.0, 32.0, 0.75, 2.6, 0.4)
	_snd["roar"] = _tone(95.0, 62.0, 2.4, 1.6, 0.9)
	_snd["crack"] = _tone(900.0, 200.0, 0.5, 3.0)
	_snd["spike"] = _tone(1400.0, 500.0, 0.35, 2.2)
	_snd["nova"] = _tone(70.0, 220.0, 0.9, 2.8, 0.6)
	_snd["skate"] = _tone(260.0, 180.0, 0.6, 3.4)

func _sfx(key: String, db: float, pitch: float = 1.0) -> void:
	_play_on(_voice, key, db, pitch)

## Impacts get their own voice so they never cut the wind-up cue.
func _sfx_impact(key: String, db: float, pitch: float = 1.0) -> void:
	_play_on(_impact, key, db, pitch)

func _play_on(p: AudioStreamPlayer3D, key: String, db: float, pitch: float) -> void:
	if p == null or DisplayServer.get_name() == "headless" or not _snd.has(key):
		return
	p.stream = _snd[key]
	p.volume_db = db - 6.0 # mix pass 2026-12-14: 6 dB trim (roars clipped up close)
	p.pitch_scale = pitch
	p.play()
