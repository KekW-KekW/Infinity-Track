extends Node3D
## ABOMINABLE SNOWMAN: boss of the Broken Car (broken_car_1). Waits unseen until the car calls summon(), then runs down the train in
## the snow outside, leaps in through the torn wall, lands and roars. After that he chases Space Nomad with four attacks:
##   FROST SLAM      both fists rise overhead white with frost, then hammer the deck; a freezing ring runs out   -> jump it or roll through it
##   ICE BOULDERS    scoops snow off the deck into a boulder, heaves it up and hurls it overhand, twice          -> keep moving / roll
##   HOWLING CHARGE  hunched, chest-out howl with breath steaming, then barrels straight through                  -> roll sideways
##   CLAW SWIPE      wide claw swing up close                                                                     -> roll clear or step back
## Dec 15 overhaul: he tracks / faces Space Nomad through every wind-up and only locks his aim track_lock_lead seconds (0.1) before the
## blow, throw or charge, so strafing alone does not bait him into empty space. Nothing is drawn on the deck before an attack
## (show_attack_destination_indicators = false): the tells are his stance, fists or boulder going up, frost gathering on his hands and
## fur, his breath and his voice. The ring, boulders and snow are the attacks themselves. Impacts have hit-stop, shake and Chill.
## Contract like the other bosses: joins "blade_target" (alive / get_hit_center() / take_hit()), emits defeated and hp_changed. The car
## pushes the tunables in before add_child and deals the damage sent with hit_player (knockback and Chill from last_hit_*).
## relic_drop_count is read by relics_live.gd when he dies (totems on screen).
## Looks: res://assets/enemies/abominable/ (built by scripts/tools/build_abominable_snowman.gd). Clips: yeti_clips.res, built by
## scripts/tools/build_abominable_moves.gd from Mixamo clips exported on the Mutant rig (Overhead Two-Hand Attack, Pick Up And Throw,
## Zombie Scream) plus the Mutant's own run / leap / roar / swipe / dying.

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D, damage: float)
signal hp_changed(hp: float, max_hp: float)
signal attack_started(attack_name: String)
signal landed
signal shake(strength: float)

enum State { WAITING, RUN_UP, LEAP_IN, ROAR, CHASE, SLAM, BOULDERS, HOWL, CHARGE, SWIPE, RECOVER, DEAD }

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const MODEL := "res://animations/mixamo/mutant/Mutant.fbx"
const SKIN_TEX := "res://animations/mixamo/mutant/Mutant_0.png"
const GLOW_MASK := "res://assets/enemies/mutant/mutant_crystals.png"
const DIR := "res://assets/enemies/abominable/"
const CLIPS := DIR + "yeti_clips.res"
const BASE_HEIGHT := 1.75 ## height in metres at abominable_scale 1
const FUR_SHELLS := 26
const HEALTH_BAR_NAME := "EnemyHealthBar" ## small floating bar from enemy_health_bars.gd; this boss has the big one on top instead

## Clip seconds of each blow (yeti_clips.res). slam: fists highest at SLAM_TOP, on the deck at SLAM_HIT.
const SLAM_TOP := 1.3
const SLAM_HIT := 1.66
const SLAM_END := 2.7
## throw: hands on the deck (boulder forms) at THROW_SCOOP, boulder up at THROW_LIFT, released overhand at THROW_AT.
const THROW_SCOOP := 0.85
const THROW_LIFT := 1.9
const THROW_AT := 2.42
const THROW_END := 3.4
const THROW_AGAIN_FROM := 0.45 ## second throw starts the clip here (already bending for the next scoop)
## howl: deepest, loudest part of the scream between these seconds.
const HOWL_FROM := 0.9
const HOWL_TO := 1.9
## swipe (Mutant Swiping): claw whips through at SWIPE_HIT.
const SWIPE_HIT := 1.28
const SWIPE_END := 2.2
const OUTSIDE_X := 18.3
const RUN_UP_LENGTH := 19.0
const OUTSIDE_Y := -1.6

var player: Node3D
var enemy_element: String = "Frozen"
## Chilled by Frozen blades, never frozen solid (Elements checks this, same as the Lord of Snow).
var freeze_immune: bool = true
var max_hp: float = 45.0
var hp: float = 45.0
var alive: bool = false
var boss_scale: float = 2.3
var move_speed: float = 3.0
var slam_damage: float = 20.0
var boulder_damage: float = 16.0
var charge_damage: float = 18.0
var swipe_damage: float = 16.0
## Totems (relics) relics_live.gd drops when he dies.
var relic_drop_count: int = 1

# ---- moveset tunables (the car pushes its "Abominable Snowman Moveset" exports in by name, see broken_car_1.gd BOSS_MOVESET_VARS)
## Scales every wind-up and recovery (1.3 = 30% faster).
var snowman_attack_speed_multiplier: float = 1.0
## Degrees per second he turns to keep facing Space Nomad while winding up.
var snowman_tracking_turn_rate: float = 360.0
## He stops tracking this many seconds before each blow / throw / charge (0.1 = right before).
var track_lock_lead: float = 0.1
## Off: no ground rings, lanes, wedges or landing circles before an attack.
var show_attack_destination_indicators: bool = false
## Seconds from the start of each move until it lands (before snowman_attack_speed_multiplier).
var slam_windup: float = 1.2
var throw_windup: float = 1.55
var howl_time: float = 1.25
var swipe_windup: float = 0.8

# ---------------------------------------------------------------- boss_effect_telegraphs (Dec 16)
## Elden Ring-style diegetic telegraphs (scripts/boss_effect_telegraphs.gd): swirling snow/wind gusts, frost-rimed arm wind-ups, snow/ice debris on slams, boulders, howling charge, claw swipes.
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
@export var telegraph_timing_multipliers: Dictionary = {"FROST SLAM": 1.0, "ICE BOULDERS": 1.08, "HOWLING CHARGE": 1.0, "CLAW SWIPE": 0.86}
## The deliberately charged moves and how much longer their wind-up is than before (x windup_charge_duration_multiplier).
@export var charged_windup_moves: Dictionary = {"FROST SLAM": 1.35, "HOWLING CHARGE": 1.25}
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

var _pose_pitch: float = 0.0
var _pose_yaw: float = 0.0
var _pose_roll: float = 0.0
var _pose_dip: float = 0.0
var _swipe_dir: float = 1.0

func _set_yeti_tint(col: Color) -> void:
	if _glow != null:
		_glow.light_color = col

func _reset_windup_pose() -> void:
	_pose_pitch = 0.0
	_pose_yaw = 0.0
	_pose_roll = 0.0
	_pose_dip = 0.0

func _howl_time() -> float:
	return howl_time * _tele_k("HOWLING CHARGE")

## Called as each attack winds up: distinct frost color, body/claw cue and sound per move; no rings or lanes on the deck.
func _telegraph_attack(a: String) -> void:
	if _fx == null:
		return
	var k := _k()
	var f := _forward()
	match a:
		"FROST SLAM": # CHARGED: deep glacial ice-violet body pulse + overhead fist charge + sub-bass rumble
			var w := slam_windup * _tele_k(a) / _speed()
			_set_yeti_tint(_fx.theme_light("ice_violet"))
			_fx.charge(self, Vector3(0.0, 1.9 * k, 0.3 * k), w, "ice_violet", 1.15 * k)
			_fx.body_aura_pulse(self, 1.15 * k, w, "ice_violet", 4)
			_fx.windup_sfx(global_position, "sub_rumble", 0.78, -2.0)
		"HOWLING CHARGE": # CHARGED: roaring blizzard-white jaw vortex + deck gale + cavernous bellow inhale
			var w2 := _howl_time() / _speed()
			_set_yeti_tint(_fx.theme_light("blizzard"))
			_fx.vortex_pull(self, Vector3(0.0, 1.45 * k, 0.35 * k), w2, "blizzard", 2.6 * k)
			_fx.lane_gust(global_position, f, 16.0, 1.6 * k, w2, "blizzard")
			_fx.windup_sfx(global_position, "bellow_inhale", 0.76, -2.0)
		"CLAW SWIPE": # arctic sea-teal claw sparks + lateral snow gale + feral predator snarl
			var w3 := swipe_windup * _tele_k(a) / _speed()
			_swipe_dir = 1.0 if randf() < 0.5 else -1.0
			_set_yeti_tint(_fx.theme_light("sea"))
			_fx.limb_arc_sparks(self, Vector3(0.45 * _swipe_dir * k, 1.2 * k, 0.1 * k), Vector3(0.7 * _swipe_dir, 0.4, -0.4), w3, "sea", 1.1 * k)
			_fx.sweep_air(global_position, f, _swipe_dir, swipe_reach, swipe_half_angle * 2.0, w3, "sea", 1.2 * k)
			_fx.windup_sfx(global_position, "feral_snarl", 1.12, -2.5)

## Each boulder: electric plasma-cyan crystal halo between his scooping hands + crystalline chime.
func _telegraph_throw(windup: float) -> void:
	if _fx == null:
		return
	var k := _k()
	var dur := windup / _speed()
	_set_yeti_tint(_fx.theme_light("plasma_cyan"))
	_fx.halo_flare(self, Vector3(0.0, 1.25 * k, 0.45 * k), dur, "plasma_cyan", 1.05 * k, 9.5)
	_fx.updraft(global_position + _forward() * 0.6 * k, 0.75 * k, minf(dur, 0.9), "plasma_cyan")
	_fx.windup_sfx(global_position, "frost_chime", 0.95 if _throws_left >= maxi(boulder_count, 1) - 1 else 1.18, -2.5)
## Seconds he waits between attacks, and stands after one.
var attack_pause: float = 1.1
var recover_time: float = 0.6
## Freeze-frame on every heavy impact (seconds).
var hit_stop_time: float = 0.08
## Knockback speed of his hits on Space Nomad (charge and slam use heavy).
var heavy_knockback: float = 11.0
var light_knockback: float = 7.0
## Chill stacks put on Space Nomad by the frosty hits (slam, ring, boulders); 0 = none.
var frost_chill_stacks: int = 1
## Frost Slam: radius of the blow itself, then the freezing ring: speed, reach and height (only being in the air or rolling clears it).
var slam_radius: float = 3.1
var ring_speed: float = 9.5
var ring_reach: float = 14.0
var ring_height: float = 0.7
## Ice Boulders: throws per attack, flight time, blast radius, and how far ahead of a running player he leads (seconds of velocity).
var boulder_count: int = 2
var boulder_flight: float = 0.9
var boulder_blast: float = 2.0
var boulder_lead_time: float = 0.3
## Howling Charge: speed (m/s), hit half-width, how far past the player he runs (metres).
var charge_speed: float = 15.0
var charge_half_width: float = 1.7
var charge_overrun: float = 4.5
## Claw Swipe: reach (metres) and half-angle of the swing (degrees).
var swipe_reach: float = 4.3
var swipe_half_angle: float = 80.0
## Set on every hit sent with hit_player: the car uses them for knockback and Chill.
var last_hit_knockback: float = 7.0
var last_hit_chill: int = 0
## Deck area he stays inside (x, z rectangle) and round obstacles on it: [Vector3 centre, radius].
var bounds: Rect2 = Rect2(-10.4, -64.0, 20.8, 78.0)
var obstacles: Array = []
## Where he lands when he comes in.
var landing_spot: Vector3 = Vector3(5.0, 0.0, -39.0)

var state: int = State.WAITING
var attack_name: String = ""

var _t: float = 0.0
var _pause: float = 1.0
var _hit_done: bool = false
var _throws_left: int = 0
var _windup: float = 1.0
var _wind_speed: float = 1.0 ## clip speed until the blow lands
var _hit_at: float = 1.0     ## clip second the current blow lands
var _locked: bool = false    ## aim locked for the current blow
var _stop_left: float = 0.0  ## hit-stop left (seconds)
var _throw_goal := Vector3.ZERO
var _fist_frost: Array[CPUParticles3D] = []
var _from := Vector3.ZERO
var _charge_dir := Vector3.FORWARD
var _charge_left: float = 0.0
var _rig: Node3D
var _mesh: MeshInstance3D
var _skel: Skeleton3D
var _hand_l: int = -1
var _hand_r: int = -1
var _head: int = -1
var _anim: AnimationPlayer
var _glow: OmniLight3D
var _frost: float = 0.0
var _frost_to: float = 0.0
var _flash_tween: Tween
var _mark: MeshInstance3D
var _mark_mat: ShaderMaterial
var _held: MeshInstance3D
var _boulders: Array[Dictionary] = []
var _waves: Array[Dictionary] = []
var _breath: CPUParticles3D
var _voice: AudioStreamPlayer3D
var _thud: AudioStreamPlayer3D
static var _snd: Dictionary = {}
static var _boulder_mesh: ArrayMesh
static var _soft: GradientTexture2D

func _ready() -> void:
	add_to_group("blade_target")
	# Body collision (enemy_body.gd): a solid, unpushable body sized from the model; minions slide round it.
	preload("res://scripts/enemy_body.gd").register(self, {"pinned": true})
	hp = max_hp
	child_entered_tree.connect(_hide_small_health_bar)
	_build_model()
	_mark_mat = ShaderMaterial.new()
	_mark_mat.shader = load(DIR + "frost_mark.gdshader")
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	_mark = _flat_mesh(pm, _mark_mat)
	_mark.visible = false
	_voice = _make_audio()
	_thud = _make_audio()
	_make_sounds()
	_rock_mesh()
	if show_exact_target_markers:
		show_attack_destination_indicators = true
	_make_fx("frost")
	visible = false
	set_process(false)

func _hide_small_health_bar(n: Node) -> void:
	if String(n.name).begins_with(HEALTH_BAR_NAME):
		(n as Node3D).visible = false

# ---------------------------------------------------------------- model

func _build_model() -> void:
	_rig = Node3D.new()
	add_child(_rig)
	var inst := (load(MODEL) as PackedScene).instantiate() as Node3D
	_rig.add_child(MixamoModel.fit(inst, BASE_HEIGHT * boss_scale))
	for old in inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	_anim = AnimationPlayer.new()
	inst.add_child(_anim)
	_anim.add_animation_library(&"", load(CLIPS) as AnimationLibrary)
	if not _anim.has_animation(&"breathe"): # older yeti_clips.res (slam only): the Mutant's library fills in the rest
		var lib := _anim.get_animation_library(&"")
		var mut := load("res://assets/enemies/mutant/mutant_clips.res") as AnimationLibrary
		for n in mut.get_animation_list():
			if not lib.has_animation(n):
				lib.add_animation(n, mut.get_animation(n))
	_skel = MixamoModel.skeleton_of(inst)
	_hand_l = MixamoModel.bone(_skel, "LeftHand")
	_hand_r = MixamoModel.bone(_skel, "RightHand")
	_head = MixamoModel.bone(_skel, "Head")
	_mesh = inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_mesh.mesh = load(DIR + "yeti_body.res")
	_mesh.extra_cull_margin = 4.0
	var skin := ShaderMaterial.new()
	skin.shader = load(DIR + "yeti_skin.gdshader")
	skin.set_shader_parameter("skin_tex", load(SKIN_TEX))
	skin.set_shader_parameter("crystal_mask", load(GLOW_MASK))
	var fur := load(DIR + "yeti_fur.gdshader") as Shader
	var last: Material = skin
	for k in FUR_SHELLS:
		var m := ShaderMaterial.new()
		m.shader = fur
		m.set_shader_parameter("shell", float(k + 1) / FUR_SHELLS)
		last.next_pass = m
		last = m
	_mesh.set_surface_override_material(0, skin)
	var horn := StandardMaterial3D.new()
	horn.albedo_color = Color(0.1, 0.12, 0.16)
	horn.roughness = 0.5
	_mesh.set_surface_override_material(1, horn)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.45, 0.85, 1.0)
	_glow.light_energy = 0.0
	_glow.omni_range = 3.5 * boss_scale
	_glow.position = Vector3(0.0, 0.9 * boss_scale, 0.6 * boss_scale)
	add_child(_glow)
	# Breath cloud blown out with every howl.
	_breath = _particles(90, 0.9, Color(0.9, 0.97, 1.0, 0.15), 0.8, false)
	_breath.direction = Vector3(0.0, -0.05, 1.0)
	_breath.spread = 16.0
	_breath.initial_velocity_min = 7.0
	_breath.initial_velocity_max = 13.0
	_breath.gravity = Vector3(0.0, 0.4, 0.0)
	add_child(_breath)
	# Frost smoking off both fists while he winds up (his tell instead of a floor marker).
	for k in 2:
		var f := _particles(46, 0.7, Color(0.82, 0.95, 1.0, 0.55), 0.55, false)
		f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		f.emission_sphere_radius = 0.18 * _k()
		f.direction = Vector3.UP
		f.spread = 180.0
		f.initial_velocity_min = 0.3
		f.initial_velocity_max = 1.4
		f.gravity = Vector3(0.0, -1.2, 0.0)
		f.top_level = true
		add_child(f)
		_fist_frost.append(f)

## Effect mesh that stays put in the world while he moves.
func _flat_mesh(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

# ---------------------------------------------------------------- helpers

func _k() -> float:
	return boss_scale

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

func _forward() -> Vector3:
	return Vector3(sin(rotation.y), 0.0, cos(rotation.y))

func _angle_to(dir: Vector3) -> float:
	return wrapf(atan2(dir.x, dir.z) - rotation.y, -PI, PI)

func _face(dir: Vector3, delta: float, degrees_per_s: float) -> void:
	if dir.length_squared() > 0.0001:
		var m := deg_to_rad(degrees_per_s) * delta
		rotation.y += clampf(_angle_to(dir), -m, m)

## Clean fallbacks when a clip is missing from the library (e.g. an older yeti_clips.res).
const CLIP_FALLBACK := {"slam": "slam_leap", "throw": "slam_leap", "howl": "roar", "slam_leap": "leap"}

func _play(clip: String, from_second: float = 0.0, blend: float = 0.2) -> void:
	while not _anim.has_animation(StringName(clip)) and CLIP_FALLBACK.has(clip):
		clip = CLIP_FALLBACK[clip]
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

## True once every 1/`per_second` while the current state runs.
func _tick(delta: float, per_second: float) -> bool:
	return int(_t * per_second) != int((_t - delta) * per_second)

func _bone_pos(b: int) -> Vector3:
	return (_skel.global_transform * _skel.get_bone_global_pose(b)).origin

## Keeps a spot on the deck: inside the walls, short of the torn edge, and out of the solid debris.
func _on_deck(p: Vector3) -> Vector3:
	for pass_n in 2:
		for o: Array in obstacles:
			var d := p - (o[0] as Vector3)
			d.y = 0.0
			var r := float(o[1]) + 0.45 * _k()
			if d.length() < r:
				p += (d.normalized() if d.length() > 0.01 else Vector3.RIGHT) * (r - d.length())
		p.x = clampf(p.x, bounds.position.x, bounds.end.x)
		p.z = clampf(p.z, bounds.position.y, bounds.end.y)
	p.y = 0.0
	return p

## Straight at the player, or around the debris in between.
func _steer(to: Vector3) -> Vector3:
	var dir := to.normalized()
	for o: Array in obstacles:
		var d := (o[0] as Vector3) - position
		d.y = 0.0
		var r := float(o[1]) + 0.55 * _k()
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
		if (d - dir * along).length() < float(o[1]) + 0.4 * _k():
			return false
	return true

# ---------------------------------------------------------------- entrance

func summon() -> void:
	if state != State.WAITING:
		return
	visible = true
	alive = true
	set_process(true)
	landing_spot = _on_deck(landing_spot)
	position = Vector3(OUTSIDE_X, OUTSIDE_Y, landing_spot.z + RUN_UP_LENGTH)
	rotation.y = PI
	_enter(State.RUN_UP)
	_play("run", 0.0, 0.0)
	_say("howl", 2.0)
	hp_changed.emit(hp, max_hp)

## Overtakes the train in the snow outside.
func _update_run_up(delta: float) -> void:
	var u := clampf(_t / 1.9, 0.0, 1.0)
	_keep("run", 1.9)
	position.z = lerpf(landing_spot.z + RUN_UP_LENGTH, landing_spot.z + 3.0, u)
	shake.emit(0.12 + 0.25 * u)
	if _tick(delta, 7.0):
		_snow_burst(position, 10, 0.6, 3.0)
	if u >= 1.0:
		_from = position
		_enter(State.LEAP_IN)
		_play("leap", 0.0, 0.15)
		_say("roar", 2.0)

func _update_leap_in(delta: float) -> void:
	var u := clampf(inverse_lerp(0.42, 1.5, _clip_t()), 0.0, 1.0)
	position = _from.lerp(landing_spot, u)
	position.y = lerpf(_from.y, 0.0, smoothstep(0.0, 0.5, u))
	_face(landing_spot - _from, delta, 260.0)
	if u < 1.0:
		return
	position = landing_spot
	_impact("slam")
	shake.emit(1.0)
	_snow_burst(position, 150, 2.2, 9.0)
	_ice_chunks(position, 34)
	_leave_snow(position, 1.5 * _k(), 14.0)
	landed.emit()
	_enter(State.ROAR)
	_hit_done = false

func _update_roar(delta: float) -> void:
	_face(_flat_to_player(), delta, 120.0)
	if not _hit_done:
		if _t > 0.75:
			_hit_done = true
			_play("roar", 0.4, 0.3)
		return
	var t := _clip_t()
	if t > 1.05 and t < 2.9:
		if not _breath.emitting:
			_say("roar", 5.0)
			_breath.emitting = true
			_frost_to = 1.0
		shake.emit(0.45)
	elif t >= 2.9:
		_breath.emitting = false
		_frost_to = 0.0
		if t >= 3.5:
			_pause = 0.8
			_enter(State.CHASE)

# ---------------------------------------------------------------- main loop

func _process(delta: float) -> void:
	_update_waves(delta)
	_update_boulders(delta)
	_frost = lerpf(_frost, _frost_to, clampf(6.0 * delta, 0.0, 1.0))
	_mesh.set_instance_shader_parameter("frost", _frost)
	_glow.light_energy = 1.4 * _frost
	if _rig != null:
		var pk := clampf(delta * 9.5, 0.0, 1.0)
		_rig.rotation.x = lerpf(_rig.rotation.x, _pose_pitch, pk)
		_rig.rotation.y = lerpf(_rig.rotation.y, _pose_yaw, pk)
		_rig.rotation.z = lerpf(_rig.rotation.z, _pose_roll, pk)
		_rig.position.y = lerpf(_rig.position.y, -_pose_dip, pk)
	_breath.global_position = _bone_pos(_head) + _forward() * 0.2 * _k()
	for k in _fist_frost.size():
		_fist_frost[k].global_position = _bone_pos(_hand_l if k == 0 else _hand_r)
	if not alive:
		return
	# Hit-stop: the whole body holds for a moment on a heavy impact.
	if _stop_left > 0.0:
		_stop_left -= delta
		_anim.speed_scale = 0.0
		if _stop_left <= 0.0:
			_anim.speed_scale = 1.05
		return
	_t += delta
	_pause -= delta
	match state:
		State.RUN_UP:
			_update_run_up(delta)
		State.LEAP_IN:
			_update_leap_in(delta)
		State.ROAR:
			_update_roar(delta)
		State.CHASE:
			_update_chase(delta)
		State.SLAM:
			_update_slam(delta)
		State.BOULDERS:
			_update_throw(delta)
		State.HOWL:
			_update_howl(delta)
		State.CHARGE:
			_update_charge(delta)
		State.SWIPE:
			_update_swipe(delta)
		State.RECOVER:
			_keep("breathe", 1.4)
			_track(delta, 0.35)
			if _t >= recover_time / _speed():
				_pause = attack_pause / _speed()
				_enter(State.CHASE)

func _speed() -> float:
	return maxf(snowman_attack_speed_multiplier, 0.1)

## Turns to keep facing Space Nomad at the tracking rate (scaled by `factor`).
func _track(delta: float, factor: float = 1.0) -> void:
	var to := _flat_to_player()
	if to.length_squared() < 0.0001:
		return
	rotation.y = rotate_toward(rotation.y, atan2(to.x, to.z), deg_to_rad(snowman_tracking_turn_rate) * factor * delta)

## Starts a blow: `clip` from `from_second`, sped so the blow lands at clip second `hit_at` after `windup` real seconds.
func _begin_blow(clip: String, hit_at: float, windup: float, from_second: float = 0.0) -> void:
	_play(clip, from_second, 0.15)
	_hit_at = hit_at
	_wind_speed = clampf((hit_at - from_second) / maxf(windup / _speed(), track_lock_lead + 0.15), 0.3, 4.0)
	_anim.speed_scale = _wind_speed
	_locked = false
	_hit_done = false

## Every frame of a wind-up: keeps the clip speed and tracks the player until track_lock_lead seconds before the blow.
## Returns the real seconds left until it lands.
func _windup_tick(delta: float) -> float:
	_anim.speed_scale = _wind_speed
	var left := (_hit_at - _clip_t()) / _wind_speed
	if not _locked and left > track_lock_lead:
		_track(delta)
	else:
		_locked = true
	return left

func _hit_stop() -> void:
	if hit_stop_time > 0.0:
		_stop_left = hit_stop_time

func _send_hit(damage: float, knockback: float, chill: int) -> void:
	last_hit_knockback = knockback
	last_hit_chill = chill
	hit_player.emit(self, damage)

func _fists_frost(on: bool) -> void:
	for f in _fist_frost:
		f.emitting = on

func _update_chase(delta: float) -> void:
	if not _player_ok():
		_keep("breathe", 1.0)
		return
	var to := _flat_to_player()
	var dist := to.length()
	if _pause <= 0.0 and absf(rad_to_deg(_angle_to(to))) < 45.0:
		_start_attack(_pick_attack(dist))
		return
	if dist < 1.3 * _k():
		_keep("breathe", 1.3)
		_track(delta, 0.5)
		return
	var running := dist > 9.0
	var speed := move_speed * (2.0 if running else 1.0)
	var dir := _steer(to)
	if _pause <= 0.0:
		dir = to.normalized() # time to strike: square up to the player
	_face(dir, delta, 200.0)
	position = _on_deck(position + dir * speed * delta)
	# Feet match the deck: the walk clip covers 1.22 m/s and the run 2.2 m/s at normal size.
	_keep("run" if running else "walk", clampf(speed / ((2.2 if running else 1.22) * _k()), 0.5, 2.2))

## Any attack that fits the distance, never the same one twice in a row.
func _pick_attack(dist: float) -> String:
	var fits: Array[String] = []
	if dist < swipe_reach + 0.4:
		fits = ["FROST SLAM", "CLAW SWIPE", "HOWLING CHARGE"]
	elif dist < 10.0:
		fits = ["FROST SLAM", "ICE BOULDERS", "HOWLING CHARGE"]
	elif dist < 18.0:
		fits = ["ICE BOULDERS", "HOWLING CHARGE"]
	else:
		fits = ["ICE BOULDERS"] # out of charging range
	if not _lane_clear(_flat_to_player().normalized(), minf(dist + 1.0, 16.0)):
		fits.erase("HOWLING CHARGE")
	if fits.size() > 1:
		fits.erase(attack_name)
	return fits.pick_random()

func _start_attack(a: String) -> void:
	attack_name = a
	_hit_done = false
	_locked = false
	_frost_to = 1.0
	match a:
		"FROST SLAM":
			_enter(State.SLAM)
			_begin_blow("slam", SLAM_HIT, slam_windup * _tele_k(a))
		"ICE BOULDERS":
			_throws_left = maxi(boulder_count, 1)
			_enter(State.BOULDERS)
			_next_throw(true)
		"HOWLING CHARGE":
			_enter(State.HOWL)
			_play("howl", 0.3, 0.2)
			_wind_speed = clampf((HOWL_TO - 0.3) / maxf(_howl_time() / _speed(), 0.3), 0.4, 3.0)
			_say("howl", 4.0)
			_charge_dir = _forward()
		"CLAW SWIPE":
			_enter(State.SWIPE)
			_begin_blow("swipe", SWIPE_HIT, swipe_windup * _tele_k(a))
			_fists_frost(true)
	_telegraph_attack(a)
	attack_started.emit(a)

func _recover() -> void:
	_mark.visible = false
	_reset_windup_pose()
	_set_yeti_tint(Color(0.45, 0.85, 1.0))
	_breath.emitting = false
	_fists_frost(false)
	_frost_to = 0.0
	_anim.speed_scale = 1.0
	_enter(State.RECOVER)

# ---------------------------------------------------------------- deck markers (only with show_attack_destination_indicators)

func _show_circle(at: Vector3, radius: float, half_deg: float) -> void:
	_mark_mat.set_shader_parameter("shape", 0)
	_mark_mat.set_shader_parameter("half_angle", deg_to_rad(half_deg) if half_deg < 179.0 else 4.0)
	_mark_mat.set_shader_parameter("fill", 0.0)
	_mark.global_rotation = Vector3(0.0, rotation.y, 0.0)
	_mark.scale = Vector3(radius, 1.0, radius)
	_mark.global_position = Vector3(at.x, 0.07, at.z)
	_mark.visible = false

func _fill(v: float) -> void:
	_mark_mat.set_shader_parameter("fill", clampf(v, 0.0, 1.0))

# ---------------------------------------------------------------- FROST SLAM

## Where his fists meet the deck.
func _fists_on_deck() -> Vector3:
	var p := (_bone_pos(_hand_l) + _bone_pos(_hand_r)) * 0.5
	var flat := p - global_position
	flat.y = 0.0
	if flat.length() < 0.4 * _k(): # fists still beside him: use the spot in front
		p = global_position + _forward() * 0.6 * _k()
	return Vector3(p.x, 0.0, p.z)

func _update_slam(delta: float) -> void:
	var t := _clip_t()
	if _hit_done:
		if t >= SLAM_END:
			_recover()
		return
	var left := _windup_tick(delta)
	var us := clampf(t / maxf(SLAM_TOP, 0.01), 0.0, 1.0) if t < SLAM_HIT else 0.0
	_pose_pitch = -0.22 * us
	_pose_yaw = 0.0
	_pose_roll = 0.0
	_pose_dip = -0.04 * us
	# Tell: frost smokes off the fists as they rise, his fur frosts over.
	if t > SLAM_TOP * 0.45 and not _fist_frost[0].emitting:
		_fists_frost(true)
	if t >= SLAM_HIT:
		_hit_done = true
		_mark.visible = false
		_reset_windup_pose()
		_fists_frost(false)
		_anim.speed_scale = 1.0
		var at := _fists_on_deck()
		_impact("slam")
		shake.emit(0.9)
		_hit_stop()
		_snow_burst(at, 90, 1.2 * _k(), 7.0)
		_ice_chunks(at, 28)
		_leave_snow(at, 1.0 * _k(), 8.0)
		_start_wave(at)

func _start_wave(at: Vector3) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load(DIR + "frost_wave.gdshader")
	var cm := CylinderMesh.new()
	cm.top_radius = 1.04
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 72
	cm.cap_top = false
	cm.cap_bottom = false
	var ring := _flat_mesh(cm, mat)
	ring.global_position = Vector3(at.x, ring_height * 0.7, at.z)
	# The blow itself hits everything close to the fists, then the ring runs on.
	var w := {"node": ring, "mat": mat, "r": 0.4 * _k(), "hit": false, "frost": 0.0}
	_waves.append(w)
	if _player_ok() and _flat_gap(at) <= slam_radius and player.global_position.y < 1.0:
		w.hit = true
		_send_hit(slam_damage, heavy_knockback, frost_chill_stacks)

func _update_waves(delta: float) -> void:
	for i in range(_waves.size() - 1, -1, -1):
		var w := _waves[i]
		var r := float(w.r) + ring_speed * delta
		w.r = r
		var node: MeshInstance3D = w.node
		node.scale = Vector3(r, ring_height * 1.4, r)
		(w.mat as ShaderMaterial).set_shader_parameter("strength", clampf((ring_reach - r) / 3.0, 0.0, 1.0))
		# Frost crusts the deck behind the ring as it runs.
		w.frost = float(w.frost) + delta
		if w.frost > 0.12 and r < ring_reach - 1.0:
			w.frost = 0.0
			var a := randf() * TAU
			_snow_burst(node.global_position + Vector3(cos(a), 0.0, sin(a)) * r - Vector3(0.0, ring_height * 0.7, 0.0), 8, 0.4, 2.0)
		if not w.hit and alive and _player_ok() and absf(_flat_gap(node.global_position) - r) < 0.45:
			# Standing on a crate is no jump: only being in the air clears the ring.
			var grounded := player is CharacterBody3D and (player as CharacterBody3D).is_on_floor()
			if grounded or player.global_position.y < 0.3:
				w.hit = true
				_send_hit(slam_damage, light_knockback, frost_chill_stacks)
		if r >= ring_reach:
			node.queue_free()
			_waves.remove_at(i)

# ---------------------------------------------------------------- ICE BOULDERS

func _next_throw(first: bool) -> void:
	_throws_left -= 1
	_t = 0.0
	var tw := throw_windup * _tele_k("ICE BOULDERS") * (1.0 if first else 0.75)
	_begin_blow("throw", THROW_AT, tw, 0.0 if first else THROW_AGAIN_FROM)
	_telegraph_throw(tw)
	_throw_goal = _aim_goal()
	_held = MeshInstance3D.new()
	_held.mesh = _rock_mesh()
	_held.top_level = true
	add_child(_held)
	_held.rotation = Vector3(randf() * TAU, randf() * TAU, 0.0)
	_held.scale = Vector3.ONE * 0.01

## Where the boulder is going: Space Nomad, a little ahead of a running player.
func _aim_goal() -> Vector3:
	var goal := position + _forward() * 8.0
	if player != null and is_instance_valid(player):
		goal = player.global_position
		if player is CharacterBody3D:
			var v := (player as CharacterBody3D).velocity
			goal += Vector3(v.x, 0.0, v.z) * boulder_lead_time
	return Vector3(clampf(goal.x, bounds.position.x - 1.5, bounds.end.x + 1.2), 0.0, clampf(goal.z, bounds.position.y, bounds.end.y + 2.0))

func _update_throw(delta: float) -> void:
	var t := _clip_t()
	if _hit_done:
		if t < THROW_END:
			return
		if _throws_left > 0 and _player_ok():
			_next_throw(false)
		else:
			_recover()
		return
	_windup_tick(delta)
	if not _locked:
		_throw_goal = _aim_goal() # aim follows him until the lock, then it is fixed
	# The boulder packs together in his hands as he scoops the deck, rides up with them, then sits in the throwing hand.
	var grow := clampf(inverse_lerp(THROW_SCOOP - 0.35, THROW_SCOOP + 0.4, t), 0.01, 1.0)
	var one_hand := smoothstep(THROW_LIFT - 0.1, THROW_LIFT + 0.3, t)
	_pose_pitch = lerpf(0.24 * grow, -0.16, one_hand)
	_pose_yaw = -0.32 * one_hand
	_pose_roll = 0.10 * one_hand
	_pose_dip = 0.22 * (1.0 - one_hand) * grow
	var mid := (_bone_pos(_hand_l) + _bone_pos(_hand_r)) * 0.5
	var hold := mid.lerp(_bone_pos(_hand_r), one_hand)
	_held.scale = Vector3.ONE * grow
	_held.global_position = hold + (_forward() * 0.25 + Vector3.UP * 0.1) * grow + Vector3.UP * 0.45 * one_hand
	if t > THROW_SCOOP - 0.35 and grow < 1.0 and _tick(delta, 16.0):
		_snow_burst(Vector3(mid.x, 0.0, mid.z), 6, 0.5, 2.5)
		_frost_to = 1.0
	if t >= THROW_AT:
		_hit_done = true
		_reset_windup_pose()
		_anim.speed_scale = 1.0
		_throw()

func _throw() -> void:
	_impact("whoosh")
	_say("growl", 2.0)
	var goal := _throw_goal
	var ring: MeshInstance3D = null
	var mat: ShaderMaterial = null
	# A trail of snow streams off the boulder in flight.
	var trail := _particles(40, 0.6, Color(0.92, 0.97, 1.0, 0.5), 0.5, false)
	trail.initial_velocity_max = 0.6
	trail.gravity = Vector3(0.0, -2.0, 0.0)
	_held.add_child(trail)
	trail.emitting = true
	_boulders.append({"node": _held, "ring": ring, "mat": mat, "from": _held.global_position, "to": goal, "t": 0.0,
		"spin": Vector3(randf_range(4.0, 8.0), randf_range(-3.0, 3.0), 0.0)})
	_held = null

func _update_boulders(delta: float) -> void:
	for i in range(_boulders.size() - 1, -1, -1):
		var b := _boulders[i]
		b.t = float(b.t) + delta
		var u := clampf(float(b.t) / maxf(boulder_flight, 0.2), 0.0, 1.0)
		var node: MeshInstance3D = b.node
		var p := (b.from as Vector3).lerp((b.to as Vector3) + Vector3(0.0, 0.5, 0.0), u)
		p.y += 4.0 * u * (1.0 - u)
		node.global_position = p
		node.rotation += (b.spin as Vector3) * delta
		if b.mat != null:
			(b.mat as ShaderMaterial).set_shader_parameter("fill", u)
		if u < 1.0:
			continue
		var at: Vector3 = b.to
		node.queue_free()
		if b.ring != null:
			(b.ring as Node).queue_free()
		_boulders.remove_at(i)
		_impact_at(at)
		_snow_burst(at, 70, boulder_blast * 0.7, 7.0)
		_ice_chunks(at, 22)
		_leave_snow(at, boulder_blast * 0.8, 7.0)
		if alive and _player_ok():
			shake.emit(clampf(0.75 - _flat_gap(at) * 0.05, 0.15, 0.7))
			if _flat_gap(at) <= boulder_blast and player.global_position.y < 2.2:
				_send_hit(boulder_damage, light_knockback, frost_chill_stacks)

## Lumpy snow boulder with blue ice showing through, about 0.75 m in radius.
static func _rock_mesh() -> ArrayMesh:
	if _boulder_mesh != null:
		return _boulder_mesh
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 40
	ball.rings = 22
	var arr := ball.get_mesh_arrays()
	var big := FastNoiseLite.new()
	big.seed = 7
	big.frequency = 0.75
	var small := FastNoiseLite.new()
	small.seed = 11
	small.frequency = 2.6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i: int in arr[Mesh.ARRAY_INDEX]:
		var d := vs[i].normalized()
		var lump := big.get_noise_3dv(d * 1.4)
		var fine := small.get_noise_3dv(d)
		st.set_smooth_group(0)
		st.set_color(Color(0.36, 0.62, 0.86).lerp(Color(0.95, 0.98, 1.0), smoothstep(-0.2, 0.08, lump + fine * 0.5)))
		st.add_vertex(d * 0.75 * (1.0 + lump * 0.5 + fine * 0.16))
	st.generate_normals()
	st.index()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.75
	m.rim_enabled = true
	m.rim = 0.4
	st.set_material(m)
	_boulder_mesh = st.commit()
	return _boulder_mesh

# ---------------------------------------------------------------- HOWLING CHARGE

## Locks the charge: straight at where Space Nomad stands now, on past them until the deck ends.
func _aim_charge() -> void:
	var to := _flat_to_player()
	_charge_dir = to.normalized() if to.length() > 0.1 else _forward()
	var want := clampf(to.length() + charge_overrun, 9.0, 22.0)
	_charge_left = 0.5
	while _charge_left < want:
		var p := position + _charge_dir * (_charge_left + 0.25)
		if not bounds.has_point(Vector2(p.x, p.z)):
			break
		_charge_left += 0.25
	_mark.visible = false

func _update_howl(delta: float) -> void:
	_anim.speed_scale = _wind_speed
	var t := _clip_t()
	var total_h := maxf(_howl_time() / _speed(), 0.01)
	var left := total_h - _t
	var uh := clampf(_t / total_h, 0.0, 1.0)
	_pose_pitch = lerpf(-0.24, 0.26, smoothstep(0.45, 1.0, uh))
	_pose_yaw = 0.0
	_pose_roll = 0.06 * sin(_t * 22.0) * uh
	_pose_dip = lerpf(-0.04, 0.20, smoothstep(0.45, 1.0, uh))
	# Tell: he throws his chest open and screams, then drops his head to charge.
	if t >= HOWL_FROM and t <= HOWL_TO + 0.2:
		if not _breath.emitting:
			_breath.emitting = true
		shake.emit(0.25)
	if not _locked and left > track_lock_lead:
		_track(delta, 1.2)
	elif not _locked:
		_locked = true
		_aim_charge()
	if left <= 0.0:
		_breath.emitting = false
		_mark.visible = false
		_reset_windup_pose()
		_hit_done = false
		rotation.y = atan2(_charge_dir.x, _charge_dir.z)
		_enter(State.CHARGE)
		_say("roar", 2.0)

func _update_charge(delta: float) -> void:
	_keep("run", 2.6)
	_face(_charge_dir, delta, 500.0)
	var step := minf(charge_speed * delta, _charge_left)
	position = _on_deck(position + _charge_dir * step)
	_charge_left -= step
	if _tick(delta, 9.0):
		_snow_burst(position, 14, 0.9, 4.0)
		shake.emit(0.3)
	if not _hit_done and _player_ok() and _flat_to_player().length() < charge_half_width + 0.2 and player.global_position.y < 2.4:
		_hit_done = true
		_send_hit(charge_damage, heavy_knockback, 0)
		_hit_stop()
	if _charge_left <= 0.01:
		_impact("slam")
		_snow_burst(position + _forward() * 0.5 * _k(), 50, 1.4, 6.0)
		shake.emit(0.45)
		_recover()

# ---------------------------------------------------------------- CLAW SWIPE

func _update_swipe(delta: float) -> void:
	var t := _clip_t()
	if _hit_done:
		if t >= SWIPE_END:
			_recover()
		return
	var left := _windup_tick(delta)
	var usw := clampf(1.0 - left / maxf(swipe_windup * _tele_k("CLAW SWIPE") / _speed(), 0.01), 0.0, 1.0)
	_pose_pitch = 0.08 * usw
	_pose_yaw = 0.38 * _swipe_dir * usw
	_pose_roll = -0.14 * _swipe_dir * usw
	_pose_dip = 0.12 * usw
	if t >= SWIPE_HIT:
		_hit_done = true
		_mark.visible = false
		_reset_windup_pose()
		_fists_frost(false)
		_anim.speed_scale = 1.0
		_impact("whoosh")
		var to := _flat_to_player()
		var in_arc := to.length() < 1.0 or absf(rad_to_deg(_angle_to(to))) <= swipe_half_angle
		if _player_ok() and to.length() <= swipe_reach and in_arc and player.global_position.y < 2.4:
			_send_hit(swipe_damage, light_knockback * 1.2, 0)
			_hit_stop()
		_snow_burst(position + _forward() * 1.1 * _k() + Vector3(0.0, 0.9, 0.0), 26, 1.4, 5.0)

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

func _particles(n: int, life: float, col: Color, size: float, burst: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = burst
	p.explosiveness = 0.95 if burst else 0.0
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

func _launch(p: CPUParticles3D, at: Vector3) -> void:
	p.top_level = true
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.5).timeout.connect(p.queue_free)

## A drifting cloud with bright flakes flying out of it.
func _snow_burst(at: Vector3, n: int, radius: float, speed: float) -> void:
	for flakes: bool in [false, true]:
		var p := _particles(n if flakes else maxi(n / 3, 3), 1.1 if flakes else 1.4, Color(1.0, 1.0, 1.0, 0.95) if flakes else Color(0.86, 0.93, 1.0, 0.4), 0.13 if flakes else 1.5, true)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_radius = radius
		p.emission_ring_inner_radius = radius * 0.2
		p.emission_ring_height = 0.1
		p.direction = Vector3.UP
		p.spread = 65.0 if flakes else 85.0
		p.initial_velocity_min = speed * 0.35
		p.initial_velocity_max = speed if flakes else speed * 0.5
		p.gravity = Vector3(0.0, -9.0 if flakes else 0.3, 0.0)
		_launch(p, at + Vector3(0.0, 0.2, 0.0))

func _ice_chunks(at: Vector3, n: int) -> void:
	var p := _particles(n, 1.1, Color.WHITE, 1.0, true)
	var b := PrismMesh.new()
	b.size = Vector3(0.22, 0.3, 0.18)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.84, 1.0)
	m.roughness = 0.15
	m.emission_enabled = true
	m.emission = Color(0.2, 0.5, 0.7)
	m.emission_energy_multiplier = 0.4
	b.material = m
	p.mesh = b
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 8.5
	p.gravity = Vector3(0.0, -16.0, 0.0)
	p.damping_min = 0.0
	p.damping_max = 0.0
	p.angle_max = 360.0
	_launch(p, at + Vector3(0.0, 0.2, 0.0))

## Patch of snow left on the deck; shrinks away after `life` seconds (0 = stays).
func _leave_snow(at: Vector3, radius: float, life: float) -> void:
	var host := get_parent() as Node3D
	if host == null:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.95, 1.0)
	mat.roughness = 0.95
	var pile := Node3D.new()
	host.add_child(pile)
	pile.global_position = Vector3(at.x, 0.0, at.z)
	for i in 6:
		var mi := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = radius * randf_range(0.3, 0.55)
		s.height = s.radius * 0.3
		mi.mesh = s
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := TAU * i / 6.0 + randf()
		mi.position = Vector3(cos(a), 0.0, sin(a)) * radius * randf_range(0.2, 0.7)
		pile.add_child(mi)
	pile.scale = Vector3(0.3, 0.3, 0.3)
	var tw := pile.create_tween()
	tw.tween_property(pile, "scale", Vector3.ONE, 0.25).set_ease(Tween.EASE_OUT)
	if life > 0.0:
		tw.tween_interval(life)
		tw.tween_property(pile, "scale", Vector3(0.8, 0.01, 0.8), 2.0)
		tw.tween_callback(pile.queue_free)

# ---------------------------------------------------------------- sound (synthesised)

func _make_audio() -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.unit_size = 18.0
	a.max_distance = 110.0
	a.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") != -1 else &"Master"
	a.position.y = boss_scale
	add_child(a)
	return a

## f0 -> f1 over `dur` seconds; noise = breath / rubble, rasp = throat, wail = slow pitch swing of a howl.
static func _tone(f0: float, f1: float, dur: float, noise: float, rasp: float, wail: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	var low := 0.0
	for i in n:
		var u := float(i) / n
		ph += TAU * lerpf(f0, f1, u) * (1.0 + wail * sin(u * PI) + 0.05 * sin(u * dur * 31.0)) / rate
		low = lerpf(low, randf() * 2.0 - 1.0, 0.14)
		var env := minf(u * 12.0, 1.0) * pow(1.0 - u, 0.8)
		var v := (sin(ph) + 0.6 * sin(ph * 2.02) + 0.35 * sin(ph * 2.97)) * (1.0 - rasp * 0.4 * (1.0 + sin(ph * 0.25))) * 0.4 + low * noise * 1.7
		data.encode_s16(i * 2, int(clampf(tanh(v * 1.6) * env, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

func _make_sounds() -> void:
	if not _snd.is_empty() or DisplayServer.get_name() == "headless":
		return
	_snd = {
		"roar": _tone(140.0, 66.0, 2.2, 0.6, 0.9, 0.3), "howl": _tone(210.0, 180.0, 1.9, 0.5, 0.35, 0.9),
		"growl": _tone(88.0, 104.0, 0.7, 0.4, 0.9, 0.0), "slam": _tone(72.0, 26.0, 1.0, 1.0, 0.1, 0.0),
		"whoosh": _tone(170.0, 60.0, 0.35, 1.0, 0.0, 0.0),
	}

func _emit_sound(a: AudioStreamPlayer3D, what: String, db: float) -> void:
	if _snd.is_empty():
		return
	a.stream = _snd[what]
	a.volume_db = db - 6.0 # mix pass 2026-12-14: 6 dB trim (roars clipped up close)
	a.pitch_scale = randf_range(0.94, 1.06)
	a.play()

func _say(what: String, db: float) -> void:
	_emit_sound(_voice, what, db)

func _impact(what: String) -> void:
	_emit_sound(_thud, what, 4.0 if what == "slam" else -2.0)

func _impact_at(at: Vector3) -> void:
	var a := _make_audio()
	a.top_level = true
	a.global_position = at
	_emit_sound(a, "slam", 0.0)
	get_tree().create_timer(1.4).timeout.connect(a.queue_free)

# ---------------------------------------------------------------- damage

## He is far wider and taller than a crawler: blades connect with the side of him nearest the player, at sword height.
func get_hit_center() -> Vector3:
	var to := _flat_to_player()
	return global_position + to.normalized() * minf(0.42 * _k(), to.length()) + Vector3(0.0, 1.2, 0.0)

func take_hit(damage: float) -> void:
	if not alive or state == State.RUN_UP or state == State.LEAP_IN:
		return
	hp = maxf(hp - damage, 0.0)
	hp_changed.emit(hp, max_hp)
	var p := _particles(16, 0.6, Color(1.0, 1.0, 1.0, 0.95), 0.12, true)
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0.0, -7.0, 0.0)
	_launch(p, get_hit_center())
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(_set_look.bind("flash"), 0.7, 0.0, 0.22)
	if hp <= 0.0:
		_die()

func _set_look(v: float, what: String) -> void:
	_mesh.set_instance_shader_parameter(what, v)

## Topples over backwards, then crumbles into the snow he came from.
func _die() -> void:
	alive = false
	state = State.DEAD
	remove_from_group("blade_target")
	_mark.visible = false
	if _fx != null:
		_fx.stop_all()
	_breath.emitting = false
	_fists_frost(false)
	_stop_left = 0.0
	_frost_to = 0.0
	if _held != null:
		_held.queue_free()
		_held = null
	for b in _boulders:
		(b.node as Node).queue_free()
		if b.ring != null:
			(b.ring as Node).queue_free()
	_boulders.clear()
	for w in _waves:
		(w.node as Node).queue_free()
	_waves.clear()
	_play("dying")
	_say("howl", 4.0)
	shake.emit(0.5)
	defeated.emit(self)
	var tw := create_tween()
	tw.tween_interval(2.3)
	tw.tween_callback(_impact.bind("slam"))
	tw.tween_callback(shake.emit.bind(0.8))
	tw.tween_callback(_snow_burst.bind(position, 80, 1.2 * _k(), 5.0))
	tw.tween_interval(1.2)
	tw.tween_callback(_leave_snow.bind(position, 1.15 * _k(), 0.0))
	tw.tween_callback(_snow_burst.bind(position, 120, 1.1 * _k(), 4.0))
	tw.tween_method(_set_look.bind("melt"), 0.0, 1.0, 1.6)
	tw.tween_callback(_rig.hide)
	tw.tween_interval(1.5)
	tw.tween_callback(queue_free)
