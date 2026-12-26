extends Node3D
## CYBORG PIRATE CAPTAIN (boss_pirate_captain): Water-element (configurable) cyber-corsair captain of the pirate galleon in island_car_1.
## Looks: Mixamo's Ganfaul with Mixamo combat clips (assets/pirate/crew/ganfaul.res), dressed by hand with a gold-laced tricorn, a magenta
## cyber-eye, an energy cutlass and a six-barrel plasma cannon over his left forearm. Without those files the older code-built captain is used.
## He appears on the ship's deck, leaps down to the arena island, then fights with (Dec 15 rework):
##   CUTLASS FLURRY  signature: blade gleam + stance, then pirate_flurry_repeat_count sets of pirate_flurry_swings_per_set quick
##                   swings, pressing forward; between sets he re-tracks Space Nomad and closes the gap. In rage the last swing of
##                   every set throws a magenta energy arc.
##   BROADSIDE       arm cannon fires a fan of plasma balls across the lanes (sidestep, dash or roll between them).
##   HARPOON PULL    arm-cannon harpoon on a cable; if it catches Space Nomad it reels him in into a cutlass strike. Roll to dodge it.
##   PEG-LEG SLAM    leaps at Space Nomad (re-aims in the air), stomps: impact + a shockwave ring that runs out (roll through it).
##   HAZARD TOSS     lobs a plasma canister ahead of Space Nomad; it bursts into a burning plasma pool for a few seconds.
## No floor markers show where attacks go (show_attack_destination_indicators): read his stance, blade glow, eye and sound.
## He tracks Space Nomad (pirate_tracking_turn_rate) until track_lock_lead seconds before each attack, and never uses the
## same move twice in a row. Under pirate_rage_hp_threshold he recovers faster and adds the energy arcs.
## Joins "blade_target" (alive / get_hit_center() / take_hit()) so the laser blade hits him through Elements.blade_hit.
## Skipped by enemy_health_bars.gd (the car shows a top-of-screen boss bar). The car pushes the tunables in BEFORE add_child.
## relics_live.gd drops relic_drop_count relics of his set when he dies.
## Optional model: assets/enemies/pirate_captain.glb replaces the placeholder visual (normalised to model_scale x 1.9 m).

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D, damage_fraction: float)
signal hp_changed(hp: float, max_hp: float)
signal attack_started(attack_name: String)
## Dec 20 cinematics: fired once as he drops under pirate_rage_hp_threshold (pirate_boss_cinematics.gd runs the broadside cutscene).
signal rage_started

enum State { INTRO, LEAP, PACE, TELEGRAPH, ACT, RECOVER, DEAD }
enum Atk { FLURRY, BROADSIDE, HARPOON, SLAM, CANISTER }

const MODEL_PATH := "res://assets/enemies/pirate_captain.glb"
const CYAN := Color(0.3, 1.9, 2.3)
const MAGENTA := Color(2.1, 0.4, 1.8)
const Tex := preload("res://scripts/island_textures.gd")
const MixamoModel := preload("res://scripts/mixamo_model.gd")
const Crew := preload("res://scripts/pirate_crew_enemy.gd")
const Kit := preload("res://scripts/pirate_kit.gd")
const Props := preload("res://scripts/pirate_props.gd")
const CREW_PATH := "res://assets/pirate/crew/ganfaul.res"
const BODY_HEIGHT := 1.9
const WARN := Color(2.2, 0.5, 0.25)
const ATK_NAMES := ["CUTLASS FLURRY", "BROADSIDE", "HARPOON PULL", "PEG-LEG SLAM", "HAZARD TOSS"]

var player: Node3D
var enemy_element: String = "Water"
var max_hp: float = 45.0
var hp: float = 45.0
var alive: bool = true
var move_speed: float = 3.2
## Base wind-up (s) of every attack (the car divides it by charge_speed_multiplier).
var charge_time: float = 1.0
var charge_speed: float = 15.0 ## gap-closing dash speed between flurry sets (m/s)
var charge_length: float = 15.0
var slam_radius: float = 5.0 ## how far the peg-leg shockwave ring runs (x 2) and the base for the impact radius
var broadside_lanes: int = 5
var broadside_arc_deg: float = 64.0
var ball_speed: float = 9.5
var ball_fraction: float = 0.5
var model_scale: float = 2.2
var recover_time: float = 1.4
var intro_time: float = 2.2
var leap_time: float = 1.6
var bounds: Rect2 = Rect2(-8.0, -40.0, 16.0, 24.0)
## Where he waits on the ship's deck during the intro, and the arena spot he leaps down to.
var deck_start: Vector3 = Vector3.ZERO
var arena_start: Vector3 = Vector3.ZERO
# --- Dec 15 moveset (pushed in by island_car_1.gd, see its "Pirate Boss Moveset" exports)
var auto_bind_best_available_animations: bool = true
var show_attack_destination_indicators: bool = false
var pirate_tracking_turn_rate: float = 280.0 ## degrees per second he turns to follow Space Nomad
var track_lock_lead: float = 0.1 ## seconds before an attack starts when he stops turning
var pirate_flurry_swings_per_set: int = 5
var pirate_flurry_repeat_count: int = 3
var pirate_flurry_swing_interval: float = 0.22
var pirate_flurry_cycle_pause: float = 0.45
var pirate_flurry_reach: float = 2.7
var pirate_flurry_hit_fraction: float = 0.25 ## damage of one flurry swing (fraction of a full boss hit)
var pirate_flurry_advance_speed: float = 2.6 ## m/s he presses forward while swinging
var pirate_rage_hp_threshold: float = 0.5
var pirate_rage_recovery_multiplier: float = 0.75
var pirate_arc_speed: float = 14.0
var pirate_arc_range: float = 13.0
var pirate_arc_fraction: float = 0.5
var harpoon_speed: float = 24.0
var harpoon_range: float = 20.0
var harpoon_reel_speed: float = 10.0
var harpoon_fraction: float = 0.25
var slam_leap_air_time: float = 0.75
var slam_impact_radius: float = 2.6
var shockwave_speed: float = 10.0
var canister_flight_time: float = 0.9
var hazard_radius: float = 2.6
var hazard_time: float = 5.0
var hazard_tick: float = 0.6
var hazard_fraction: float = 0.25
var relic_drop_count: int = 1 ## read by relics_live.gd when he dies

# ---------------------------------------------------------------- boss_effect_telegraphs (Dec 16)
## Elden Ring-style diegetic telegraphs (scripts/boss_effect_telegraphs.gd): sea spray, cutlass air-glints, cannon smoke/spark build-up, deck-spray + hook motion.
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
@export var telegraph_timing_multipliers: Dictionary = {"FLURRY": 0.88, "BROADSIDE": 1.0, "HARPOON": 0.95, "SLAM": 1.0, "CANISTER": 0.82}
## The deliberately charged moves and how much longer their wind-up is than before (x windup_charge_duration_multiplier).
@export var charged_windup_moves: Dictionary = {"BROADSIDE": 1.6, "SLAM": 1.45}
## Keeps feet / knees / fists out of the floor during every clip (scripts/boss_ground_guard.gd).
@export var ground_guard_enabled: bool = true
## Most a cross-fade is stretched for a clip played faster than normal (1 = never stretched).
@export var fast_clip_blend_stretch_max: float = 2.5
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

const ATK_KEYS := ["FLURRY", "BROADSIDE", "HARPOON", "SLAM", "CANISTER"]
var _captain_light: OmniLight3D
var _pose_pitch: float = 0.0
var _pose_yaw: float = 0.0
var _pose_roll: float = 0.0
var _pose_dip: float = 0.0
var _flurry_dir: float = 1.0

func _set_pirate_tint(col: Color) -> void:
	if _eye_mat != null:
		_eye_mat.emission = col
	if _blade_mat != null:
		_blade_mat.emission = col
	if _captain_light != null:
		_captain_light.light_color = col

func _reset_windup_pose() -> void:
	_pose_pitch = 0.0
	_pose_yaw = 0.0
	_pose_roll = 0.0
	_pose_dip = 0.0

## Called once when a wind-up starts: distinct neon color, weapon/body cue, pose and sound per move; zero floor markers.
func _telegraph_attack() -> void:
	if _fx == null:
		return
	var tt := _tele_time()
	var s := model_scale / 2.2
	var hand_l := Vector3(-0.55, 1.5, 0.5) * s
	var hand_r := Vector3(0.55, 1.5, 0.4) * s
	var f := _lock_dir
	match _atk:
		Atk.FLURRY: # neon-magenta cutlass sparks + whistling lateral gale + sharp cutlass ring
			_flurry_dir = 1.0 if randf() < 0.5 else -1.0
			_set_pirate_tint(Color(1.0, 0.18, 0.9))
			_fx.edge_glint(self, hand_r + Vector3(0.0, 0.25, 0.25) * s, tt, "magenta", 1.3)
			_fx.limb_arc_sparks(self, hand_r, Vector3(0.6, 0.7, -0.3), tt, "magenta", 1.1)
			_fx.sweep_air(global_position, f, _flurry_dir, pirate_flurry_reach * 1.2, 120.0, tt, "magenta", 1.3)
			_fx.windup_sfx(global_position, "metallic_scrape", 1.26, -3.0)
		Atk.BROADSIDE: # CHARGED: solar-gold cannon intake vortex + wide salt-air blast + deep furnace inhale
			_set_pirate_tint(_fx.theme_light("solar_gold"))
			var at: Node3D = _muzzle if _muzzle != null and is_instance_valid(_muzzle) else self
			_fx.vortex_pull(at, Vector3.ZERO if at == _muzzle else hand_l, tt, "solar_gold", 1.9)
			_fx.lane_gust(global_position + Vector3(0.0, 0.2, 0.0), f, 18.0, 2.5, tt, "solar_gold")
			_fx.windup_sfx(global_position, "bellow_inhale", 0.84, -2.5)
		Atk.HARPOON: # electric plasma-cyan sniper lock-on star halo + tight lane current + capacitor whine
			_set_pirate_tint(_fx.theme_light("plasma_cyan"))
			var at_h: Node3D = _muzzle if _muzzle != null and is_instance_valid(_muzzle) else self
			_fx.halo_flare(at_h, Vector3.ZERO if at_h == _muzzle else hand_l, tt, "plasma_cyan", 1.1, 12.0)
			_fx.lane_gust(global_position + Vector3(0.0, 0.3, 0.0), f, harpoon_range * 0.8, 1.0, tt, "plasma_cyan")
			_fx.windup_sfx(global_position, "whine_rise", 1.52, -3.0)
		Atk.SLAM: # CHARGED: abyssal sea-teal body pulse + peg-leg spray updraft + deck-shaking rumble
			_set_pirate_tint(_fx.theme_light("sea"))
			_fx.updraft(global_position, 1.6, tt, "sea")
			_fx.body_aura_pulse(self, 1.5 * s, tt, "sea", 4)
			_fx.windup_sfx(global_position, "sub_rumble", 0.90, -2.5)
		Atk.CANISTER: # toxic venom-lime fuse halo on raised right hand + sizzling powder fuse
			_set_pirate_tint(_fx.theme_light("venom"))
			_fx.halo_flare(self, hand_r + Vector3(0.0, 0.35, 0.0) * s, tt, "venom", 0.9, 10.0)
			_fx.charge(self, hand_r, tt, "venom", 0.55)
			_fx.windup_sfx(global_position, "fuse_sizzle", 1.22, -2.5)

var state: int = State.INTRO
## True while a car cutscene poses him: he holds `cinematic_clip` and his state machine waits.
var cinematic_hold: bool = false
var cinematic_clip: StringName = &"cry"
var _t: float = 0.0
var _time: float = 0.0
var _atk: int = Atk.FLURRY
var _last_atk: int = -1
var _pace_time: float = 1.5
var _strafe: float = 1.0
var _lock_dir: Vector3 = Vector3.FORWARD
var _lock_target: Vector3 = Vector3.ZERO
var _from: Vector3 = Vector3.ZERO
var _traveled: float = 0.0
var _hit_done: bool = false
var _fired: bool = false
var _phase: int = 0
var _set: int = 0
var _swing: int = 0
var _swing_t: float = 0.0
var _raged: bool = false
var _rig: Node3D
var _arm_r: Node3D
var _arm_l: Node3D
var _mats: Array = []
var _eye_mat: StandardMaterial3D
var _blade_mat: StandardMaterial3D
var _flash_tween: Tween
var _tele: Array[MeshInstance3D] = []
var _tele_mat: StandardMaterial3D
var _balls: Array = []
var _arcs: Array = [] ## {node, pos, dir, dist, hit}
var _waves: Array = [] ## {node, at, r, hit}
var _pools: Array = [] ## {node, fx, mat, at, t, tick}
var _cans: Array = [] ## {node, from, to, t}
var _harpoon: Dictionary = {} ## {node, cable, pos, dir, dist, latched, back}
var _anim: AnimationPlayer
var _lib: AnimationLibrary
var _skel: Skeleton3D
var _clip: StringName = &""
var _muzzle: Node3D
var _aim: float = 0.0 # 0..1: how far the cannon arm is raised toward the target

func _ready() -> void:
	add_to_group("blade_target")
	# Body collision (enemy_body.gd): a solid, unpushable body sized from the model; minions slide round it.
	preload("res://scripts/enemy_body.gd").register(self, {"pinned": true})
	hp = max_hp
	position = deck_start
	_rig = Node3D.new()
	_rig.scale = Vector3.ONE * model_scale
	add_child(_rig)
	var used := false
	if ResourceLoader.exists(MODEL_PATH):
		var ps := load(MODEL_PATH) as PackedScene
		if ps != null:
			_rig.add_child(ps.instantiate())
			used = true
	if not used and not _build_captain():
		_build_placeholder()
	_tele_mat = StandardMaterial3D.new()
	_tele_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tele_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tele_mat.albedo_color = Color(WARN.r, WARN.g, WARN.b, 0.35)
	_tele_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_make_fx("sea")
	hp_changed.emit(hp, max_hp)

func _m(col: Color, rough: float = 0.6, metal: float = 0.1, emis: Color = Color(0, 0, 0), energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = energy
	_mats.append({"mat": m, "color": emis, "energy": energy})
	return m

func _b(parent: Node3D, size: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _s(parent: Node3D, r: float, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _tm(tex: Texture2D, tint: Color, rough: float, metal: float, tri_scale: float, emis: Color = Color(0, 0, 0), energy: float = 0.0) -> StandardMaterial3D:
	var m := _m(tint, rough, metal, emis, energy)
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * tri_scale
	return m

func _e(parent: Node3D, radii: Vector3, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := _s(parent, 1.0, mat, pos)
	mi.scale = radii
	return mi

func _c(parent: Node3D, radius: float, height: float, mat: Material, pos: Vector3, top: float = -1.0) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius if top < 0.0 else top
	cm.height = height
	cm.radial_segments = 12
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _tube_between(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r
	cm.top_radius = r
	cm.height = a.distance_to(b)
	cm.radial_segments = 6
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dir := (b - a).normalized()
	var bas := Basis(Quaternion(Vector3.UP, dir)) if dir.dot(Vector3.UP) > -0.999 else Basis(Vector3.RIGHT, PI)
	mi.transform = Transform3D(bas, (a + b) * 0.5)
	parent.add_child(mi)
	return mi

func _torus(parent: Node3D, inner: float, outer: float, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 20
	tm.ring_segments = 8
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

# ---------------------------------------------------------------- Mixamo captain

func _build_captain() -> bool:
	if not ResourceLoader.exists(CREW_PATH):
		return false
	_lib = load(CREW_PATH) as AnimationLibrary
	var inst := (load(String(_lib.get_meta("model"))) as PackedScene).instantiate() as Node3D
	_rig.add_child(MixamoModel.fit(inst, BODY_HEIGHT))
	for old in inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	_skel = MixamoModel.skeleton_of(inst)
	for m in MixamoModel.own_materials(inst):
		_mats.append({"mat": m, "color": Color(0, 0, 0), "energy": 0.0})
	_anim = AnimationPlayer.new()
	inst.add_child(_anim)
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL # stepped in _process, so the cannon arm can be aimed after it
	_anim.add_animation_library(&"", _lib)
	_anim.playback_default_blend_time = 0.2
	# Stand-ins: the attack code poses these "arms"; the clips do the visible work.
	_arm_l = Node3D.new()
	_arm_r = Node3D.new()
	_rig.add_child(_arm_l)
	_rig.add_child(_arm_r)
	_dress_captain(inst)
	_play(&"cry", 1.25)
	return true

func _dress_captain(inst: Node3D) -> void:
	Crew.hat(inst, Crew.gear_mesh("hat_captain", func(k: Kit) -> void:
		Props.tricorn(k, 0.135, Color(0.07, 0.055, 0.06), &"gold")
		Props.skull(k, Vector3(0, 0.075, 0.142), Basis.IDENTITY, 0.24, &"neon_magenta")), 0.10)
	# Energy cutlass: glowing blade material of its own, so the charge telegraph can flare it.
	var sword := Crew.hang(inst, "RightHand", Crew.gear_mesh("cutlass_captain", func(k: Kit) -> void: Props.cutlass(k, 1.02, &"neon_magenta", 0.07)), Crew.fist(-1.0)) as MeshInstance3D
	_blade_mat = _m(Color(0.2, 0.03, 0.2), 0.3, 0.2, Color(1.0, 0.18, 0.9), 2.4)
	if sword != null:
		for s in sword.mesh.get_surface_count():
			var m := sword.mesh.surface_get_material(s)
			if m == Kit.mat(&"neon_magenta"):
				sword.set_surface_override_material(s, _blade_mat)
	# Cyber-eye: brass monocle ring, steel temple plate, live lens.
	_eye_mat = _m(Color(0.1, 0.02, 0.1), 0.3, 0.2, Color(1.0, 0.18, 0.9), 2.5)
	var eye := Crew.hang(inst, "Head", Crew.gear_mesh("captain_eye", func(k: Kit) -> void:
		k.ring(&"brass", Vector3.ZERO, Vector3.BACK, 0.026, 0.006, 18, 6)
		k.cyl(&"steel", Vector3(0, 0, -0.02), Vector3(0, 0, 0.004), 0.027, 0.024, 16)
		k.box(&"steel", Vector3(0.045, 0.0, -0.035), Vector3(0.05, 0.018, 0.012), Basis(Vector3.UP, 0.75), 0, 0.003)
		k.tube(&"neon_magenta", Kit.smooth(PackedVector3Array([Vector3(0.062, -0.01, -0.055), Vector3(0.072, -0.06, -0.075), Vector3(0.05, -0.11, -0.085)])), 0.004, 0.004, 5)), Transform3D(Basis.IDENTITY, Vector3(0.032, 0.075, 0.115)))
	if eye != null:
		var lens := _s(eye, 0.018, _eye_mat, Vector3(0, 0, 0.004))
		lens.scale.z = 0.5
	# Plasma cannon strapped over the left forearm, muzzle past the knuckles.
	var gun := Crew.hang(inst, "LeftForeArm", Crew.gear_mesh("captain_cannon", _cannon_arm), Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3(0.02, 0, 0)))
	if gun != null:
		_muzzle = Node3D.new()
		_muzzle.position = Vector3(0, 0, 0.62)
		gun.add_child(_muzzle)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.45, 1.0)
	l.light_energy = 0.8
	l.omni_range = 5.0
	l.position = Vector3(0.0, 1.5, 0.7)
	_rig.add_child(l)
	_captain_light = l

## Barrels run along +Z from the elbow.
static func _cannon_arm(k: Kit) -> void:
	var fwd := Basis(Vector3.RIGHT, PI * 0.5)
	k.lathe(&"iron", Vector3(0, 0, 0.02), PackedVector2Array([Vector2(0.075, 0.0), Vector2(0.098, 0.015), Vector2(0.098, 0.20), Vector2(0.112, 0.21), Vector2(0.112, 0.245), Vector2(0.092, 0.26), Vector2(0.06, 0.26)]), 20, fwd)
	for z: float in [0.07, 0.19]:
		k.lathe(&"brass", Vector3(0, 0, z), PackedVector2Array([Vector2(0.098, 0.0), Vector2(0.106, 0.004), Vector2(0.106, 0.022), Vector2(0.098, 0.026)]), 20, fwd, 2.0, false)
	for i in 6:
		var a := TAU * i / 6.0
		var o := Vector3(cos(a), sin(a), 0) * 0.056
		k.lathe(&"iron", o + Vector3(0, 0, 0.26), PackedVector2Array([Vector2(0.021, 0.0), Vector2(0.019, 0.28), Vector2(0.026, 0.29), Vector2(0.026, 0.33), Vector2(0.015, 0.33), Vector2(0.015, 0.25), Vector2(0.0, 0.25)]), 10, fwd)
		k.ring(&"neon_cyan" if i % 2 == 0 else &"neon_magenta", o + Vector3(0, 0, 0.592), Vector3.BACK, 0.019, 0.004, 10, 4)
		k.ball(&"brass", Vector3(cos(a), sin(a), 0) * 0.107 + Vector3(0, 0, 0.247), Vector3.ONE * 0.008, 6, 4)
	for z: float in [0.36, 0.47]:
		k.ring(&"neon_cyan", Vector3(0, 0, z), Vector3.BACK, 0.084, 0.007, 24, 5)
		k.lathe(&"steel", Vector3(0, 0, z + 0.015), PackedVector2Array([Vector2(0.03, 0.0), Vector2(0.083, 0.0), Vector2(0.083, 0.014), Vector2(0.03, 0.014)]), 20, fwd, 2.0, false)
	k.box(&"brass", Vector3(0, 0.115, 0.13), Vector3(0.06, 0.05, 0.14), Basis.IDENTITY, 2, 0.008) # breech block and sight
	k.box(&"iron", Vector3(0, 0.150, 0.18), Vector3(0.012, 0.035, 0.012), Basis.IDENTITY, 1, 0.002)
	for sg: float in [-1.0, 1.0]:
		k.tube(&"neon_magenta" if sg > 0.0 else &"iron", Kit.smooth(PackedVector3Array([Vector3(sg * 0.10, 0.03, 0.22), Vector3(sg * 0.135, 0.05, 0.10), Vector3(sg * 0.12, 0.04, -0.02), Vector3(sg * 0.07, 0.02, -0.07)])), 0.009, 0.009, 6)

func _play(clip: StringName, speed: float = 1.0, restart: bool = false) -> void:
	if _anim == null:
		return
	if _clip != clip or restart:
		var same := _clip == clip
		# a cross-fade runs on the clip's clock: stretch it for a sped-up clip so it still lasts on screen
		_anim.play(clip, animation_blend_min * clampf(speed, 1.0, fast_clip_blend_stretch_max))
		if restart and same: # a new clip already starts at 0 and cross-fades in; only a repeat of the same clip is rewound
			_anim.seek(0.0)
		_clip = clip
	_anim.speed_scale = speed

func _strike_of(clip: StringName) -> float:
	return float(_lib.get_animation(clip).get_meta("strike", 0.8)) if _lib != null else 0.8

## First clip of `names` that Ganfaul's library has (auto_bind_best_available_animations), else the first name.
func _pick(names: Array) -> StringName:
	if _lib != null and auto_bind_best_available_animations:
		for n in names:
			if _lib.has_animation(StringName(n)):
				return StringName(n)
	return StringName(names[0])

## Picks the clip for what the captain is doing, steps it, then points the cannon arm while he aims (broadside / harpoon).
func _animate(delta: float) -> void:
	if _anim == null:
		return
	match state:
		State.INTRO:
			_play(&"cry", 1.25)
		State.LEAP:
			_play(&"leap", _strike_of(&"leap") / maxf(leap_time, 0.1))
		State.PACE:
			_play(_pick(["walk", "run"]), move_speed / (1.3 * model_scale) * 1.2)
		State.TELEGRAPH:
			match _atk:
				Atk.FLURRY: # stance: blade drawn back, holds at the top of the wind-up
					var c := _pick(["slash_wide", "combo", "slash_in"])
					_play(c, _strike_of(c) * 0.62 / _tele_time())
				Atk.BROADSIDE:
					_play(_pick(["aim", "idle"]), 0.75)
				Atk.HARPOON:
					_play(_pick(["aim", "idle"]), 1.35)
				Atk.SLAM:
					_play(&"leap", _strike_of(&"leap") * 0.42 / _tele_time())
				Atk.CANISTER: # overhand lob wind-up
					var c := _pick(["slash_down", "slash_wide"])
					_play(c, _strike_of(c) * 0.55 / _tele_time())
		State.ACT:
			match _atk:
				Atk.SLAM:
					_play(&"leap", _strike_of(&"leap") * 0.58 / maxf(slam_leap_air_time, 0.1))
				Atk.BROADSIDE, Atk.CANISTER:
					if _clip != &"shoot" and _atk == Atk.BROADSIDE:
						_play(_pick(["shoot", "aim"]), 1.4, true)
		State.RECOVER:
			if _atk == Atk.SLAM:
				_anim.speed_scale = 1.0
			if not _anim.is_playing():
				_play(&"idle")
	_anim.advance(delta)
	var aiming := (_atk == Atk.BROADSIDE or _atk == Atk.HARPOON) and (state == State.TELEGRAPH or state == State.ACT or (state == State.RECOVER and _t < 0.5))
	_aim = move_toward(_aim, 1.0 if aiming else 0.0, delta * 3.5)
	if _aim > 0.0 and _skel != null:
		var pitch_y := -0.14 if _atk == Atk.BROADSIDE else 0.08
		var yaw_arm := 0.30 if _atk == Atk.BROADSIDE else 0.06
		var dir := Vector3(sin(rotation.y), pitch_y, cos(rotation.y)).normalized()
		_point_bone("LeftArm", dir.rotated(Vector3.UP, yaw_arm), _aim)
		_point_bone("LeftForeArm", dir, _aim)
		_point_bone("LeftHand", dir, _aim)

## Turns a bone so it runs along `dir` (world space); Mixamo bones point down their own +Y.
func _point_bone(bone_name: String, dir: Vector3, w: float) -> void:
	var b := MixamoModel.bone(_skel, bone_name)
	if b < 0:
		return
	var parent := _skel.get_bone_global_pose(_skel.get_bone_parent(b)).basis.orthonormalized()
	var to_local := (_skel.global_basis.orthonormalized() * parent).inverse()
	var cur := Basis(_skel.get_bone_pose_rotation(b))
	var target := Basis(Quaternion(cur.y.normalized(), (to_local * dir).normalized())) * cur
	_skel.set_bone_pose_rotation(b, cur.get_rotation_quaternion().slerp(target.get_rotation_quaternion(), smoothstep(0.0, 1.0, w)))

# ---------------------------------------------------------------- code-built captain (fallback)

func _build_placeholder() -> void:
	# Cyborg pirate captain (reference art): bearded, tricorn hat with upturned brim, magenta cyber-eye monocle, long tattered brown coat
	# over rusted cybernetic armour, glowing magenta energy cutlass (right hand), multi-barrel plasma cannon arm (left), mechanical peg-leg.
	var cy_c := Color(0.15, 0.75, 1.0)
	var mg_c := Color(1.0, 0.18, 0.9)
	var coat := _tm(Tex.cloth(95, Color(0.3, 0.24, 0.14), 0.7), Color(1, 1, 1), 0.9, 0.0, 1.4)
	var coat_dark := _tm(Tex.cloth(94, Color(0.2, 0.15, 0.09), 0.8), Color(1, 1, 1), 0.95, 0.0, 1.4)
	var metal := _tm(Tex.rust_metal(96, Color(0.42, 0.45, 0.48), Color(0.5, 0.28, 0.14), Color(0.25, 0.5, 0.45), 0.4, 0.3, 3), Color(1, 1, 1), 0.55, 0.8, 1.3)
	var rust := _tm(Tex.rust_metal(97, Color(0.45, 0.35, 0.3), Color(0.55, 0.3, 0.14), Color(0.25, 0.5, 0.42), 0.85, 0.2, 2), Color(1, 1, 1), 0.7, 0.55, 1.6)
	var leather := _tm(Tex.cloth(98, Color(0.34, 0.2, 0.1), 0.8), Color(1, 1, 1), 0.85, 0.0, 1.5)
	var gold := _m(Color(0.78, 0.58, 0.2), 0.35, 0.8)
	var skin := _m(Color(0.62, 0.45, 0.36), 0.8)
	var hair := _m(Color(0.17, 0.11, 0.07), 0.95)
	var felt := _tm(Tex.cloth(99, Color(0.26, 0.22, 0.16), 0.9), Color(1, 1, 1), 0.95, 0.0, 1.5)
	var wood := _tm(Tex.wood(100, Color(0.42, 0.27, 0.14), 4), Color(1, 1, 1), 0.85, 0.0, 1.5)
	var sash := _m(Color(0.5, 0.1, 0.1), 0.9)
	var neon := _m(Color(0.02, 0.08, 0.1), 0.4, 0.2, cy_c, 1.5)
	var neon_m := _m(Color(0.08, 0.02, 0.08), 0.4, 0.2, mg_c, 1.5)
	_eye_mat = _m(Color(0.1, 0.02, 0.1), 0.3, 0.2, mg_c, 1.8)
	# --- Legs: right = armoured mech leg + boot; left = knee joint + wooden peg-leg with brass bands.
	_c(_rig, 0.11, 0.5, metal, Vector3(0.17, 0.66, 0.0), 0.09)
	_s(_rig, 0.095, rust, Vector3(0.17, 0.42, 0.03))
	_c(_rig, 0.085, 0.4, metal, Vector3(0.17, 0.2, 0.0), 0.06)
	_e(_rig, Vector3(0.11, 0.07, 0.19), rust, Vector3(0.17, 0.05, 0.07))
	_b(_rig, Vector3(0.17, 0.03, 0.12), neon_m, Vector3(0.17, 0.1, 0.13))
	_tube_between(_rig, Vector3(0.1, 0.8, 0.09), Vector3(0.1, 0.18, 0.08), 0.016, neon)
	_c(_rig, 0.11, 0.5, metal, Vector3(-0.17, 0.66, 0.0), 0.09)
	_s(_rig, 0.09, rust, Vector3(-0.17, 0.42, 0.03))
	_c(_rig, 0.07, 0.44, wood, Vector3(-0.17, 0.2, 0.0), 0.03) # peg-leg
	_c(_rig, 0.078, 0.05, gold, Vector3(-0.17, 0.33, 0.0))
	_c(_rig, 0.06, 0.04, gold, Vector3(-0.17, 0.2, 0.0))
	_c(_rig, 0.045, 0.04, rust, Vector3(-0.17, 0.02, 0.0))
	_tube_between(_rig, Vector3(-0.1, 0.8, 0.09), Vector3(-0.12, 0.4, 0.08), 0.016, neon_m)
	# --- Pelvis + belt + torso (overlapping plates).
	_e(_rig, Vector3(0.27, 0.17, 0.2), metal, Vector3(0.0, 0.88, 0.0))
	_c(_rig, 0.3, 0.12, leather, Vector3(0.0, 0.8, 0.0)).scale.z = 0.72
	_b(_rig, Vector3(0.14, 0.12, 0.04), gold, Vector3(0.0, 0.8, 0.22))
	_b(_rig, Vector3(0.08, 0.07, 0.05), metal, Vector3(0.0, 0.8, 0.235))
	_e(_rig, Vector3(0.3, 0.26, 0.21), metal, Vector3(0.0, 1.02, 0.0))
	_e(_rig, Vector3(0.4, 0.34, 0.26), metal, Vector3(0.0, 1.3, 0.0))
	for k in 4:
		var pl := _e(_rig, Vector3(0.3 - k * 0.025, 0.05, 0.07), rust if k % 2 == 1 else metal, Vector3(0.0, 1.5 - k * 0.15, 0.2 - k * 0.012))
		pl.rotation.x = -0.4
	_torus(_rig, 0.05, 0.085, neon, Vector3(0.13, 1.3, 0.27), Vector3(PI * 0.5, 0, 0)).scale = Vector3(1, 1, 0.6)
	_s(_rig, 0.045, neon, Vector3(0.13, 1.3, 0.275))
	_b(_rig, Vector3(0.035, 0.18, 0.03), neon_m, Vector3(-0.1, 1.1, 0.255))
	_c(_rig, 0.075, 0.2, metal, Vector3(0.0, 1.62, -0.01), 0.065) # neck
	_torus(_rig, 0.07, 0.11, gold, Vector3(0.0, 1.55, 0.0), Vector3(0, 0, 0)) # gorget ring
	# Cross-strap, hip pouch, red sash.
	_b(_rig, Vector3(0.07, 0.7, 0.03), leather, Vector3(0.05, 1.2, 0.255)).rotation.z = -0.65
	_b(_rig, Vector3(0.12, 0.18, 0.07), leather, Vector3(0.3, 0.76, 0.12))
	_e(_rig, Vector3(0.09, 0.2, 0.05), sash, Vector3(-0.2, 0.62, 0.22))
	# --- Long tattered coat: front tails (open), flared back skirt, ragged hem, standing collar, gold trim + buttons.
	var skirt := _c(_rig, 0.62, 1.0, coat, Vector3(0.0, 0.7, -0.17), 0.34)
	skirt.scale.z = 0.3
	for k in 11:
		var tx := -0.5 + k * 0.1
		var th := 0.18 + 0.14 * absf(sin(k * 2.7))
		var tooth := _c(_rig, 0.0, th, coat_dark, Vector3(tx * 1.05, 0.2 - th * 0.5 + 0.03, -0.17), 0.075)
		tooth.scale.z = 0.3
	_b(_rig, Vector3(0.9, 0.025, 0.05), neon_m, Vector3(0.0, 0.24, -0.34))
	for sx in [-1.0, 1.0]:
		var s: float = sx
		var tail := _c(_rig, 0.16, 0.98, coat, Vector3(s * 0.34, 0.68, 0.06), 0.11)
		tail.scale.z = 0.3
		tail.rotation.z = -s * 0.12
		tail.rotation.x = 0.05
		for k in 3:
			var th2 := 0.14 + 0.08 * float(k % 2)
			var t2 := _c(_rig, 0.0, th2, coat_dark, Vector3(s * (0.4 + (k - 1) * 0.0) + (k - 1) * 0.07 * s, 0.16 - th2 * 0.5 + 0.02, 0.07), 0.06)
			t2.scale.z = 0.3
		_b(_rig, Vector3(0.03, 0.95, 0.03), gold, Vector3(s * 0.25, 0.69, 0.115)).rotation.z = -s * 0.12
		var lap := _e(_rig, Vector3(0.065, 0.2, 0.03), coat, Vector3(s * 0.22, 1.4, 0.25))
		lap.rotation.z = s * 0.45
		for k in 4:
			_s(_rig, 0.022, gold, Vector3(s * 0.28 + s * 0.012 * k, 1.0 - k * 0.2, 0.115))
		var wing := _e(_rig, Vector3(0.09, 0.13, 0.02), coat, Vector3(s * 0.15, 1.68, -0.13)) # standing collar
		wing.rotation.z = s * 0.35
		wing.rotation.x = -0.25
	# Backpack canister + cables.
	_c(_rig, 0.1, 0.36, metal, Vector3(-0.22, 1.35, -0.34))
	_c(_rig, 0.108, 0.04, neon, Vector3(-0.22, 1.36, -0.34))
	_tube_between(_rig, Vector3(-0.2, 1.52, -0.32), Vector3(-0.06, 1.7, -0.08), 0.018, neon_m)
	_tube_between(_rig, Vector3(0.1, 1.5, -0.3), Vector3(0.05, 1.7, -0.06), 0.018, neon)
	# --- Arms (pivots keep the _arm_r / _arm_l contract: attack code rotates them about X).
	for sx in [-1.0, 1.0]:
		var s: float = sx
		var arm := Node3D.new()
		arm.position = Vector3(0.5 * s, 1.5, 0.0)
		_rig.add_child(arm)
		if s < 0.0:
			_e(arm, Vector3(0.2, 0.12, 0.2), rust, Vector3(-0.02, 0.07, 0.0)) # layered pauldron
			_e(arm, Vector3(0.23, 0.08, 0.23), metal, Vector3(-0.03, 0.01, 0.0))
			_torus(arm, 0.04, 0.07, neon, Vector3(-0.15, 0.1, 0.0), Vector3(0, 0, PI * 0.5 - 0.3))
			_c(arm, 0.12, 0.5, rust, Vector3(0.0, -0.3, 0.0), 0.1)
			_s(arm, 0.12, metal, Vector3(0.0, -0.58, 0.0))
			_arm_l = arm
		else:
			_e(arm, Vector3(0.15, 0.1, 0.16), metal, Vector3(0.02, 0.07, 0.0))
			_e(arm, Vector3(0.18, 0.06, 0.18), rust, Vector3(0.03, 0.02, 0.0))
			_c(arm, 0.085, 0.38, metal, Vector3(0.0, -0.22, 0.0), 0.07)
			_torus(arm, 0.06, 0.1, neon_m, Vector3(0.0, -0.1, 0.0))
			_s(arm, 0.07, rust, Vector3(0.0, -0.44, 0.0))
			_arm_r = arm
	# Right hand: red cuff, proper hand (palm + 4 fingers + thumb) gripping a gold-guard energy cutlass.
	_c(_arm_r, 0.085, 0.1, sash, Vector3(0.0, -0.52, 0.0))
	_b(_arm_r, Vector3(0.1, 0.1, 0.06), metal, Vector3(0.0, -0.63, 0.04)) # palm
	for k in 4:
		_b(_arm_r, Vector3(0.022, 0.025, 0.07), metal, Vector3(-0.036 + k * 0.024, -0.63, 0.1)).rotation.x = 0.0
		_b(_arm_r, Vector3(0.022, 0.07, 0.025), metal, Vector3(-0.036 + k * 0.024, -0.665, 0.125))
	_b(_arm_r, Vector3(0.025, 0.025, 0.08), metal, Vector3(0.06, -0.62, 0.06)).rotation.y = 0.4 # thumb
	_c(_arm_r, 0.026, 0.3, leather, Vector3(0.0, -0.63, 0.1)).rotation.x = PI * 0.5 # grip along Z
	_s(_arm_r, 0.04, gold, Vector3(0.0, -0.63, -0.06)) # pommel
	_b(_arm_r, Vector3(0.04, 0.2, 0.04), gold, Vector3(0.0, -0.63, 0.27)) # quillon
	_b(_arm_r, Vector3(0.2, 0.04, 0.04), gold, Vector3(0.0, -0.63, 0.27))
	_torus(_arm_r, 0.05, 0.08, gold, Vector3(-0.04, -0.63, 0.16), Vector3(0, PI * 0.5, 0)) # basket guard
	_blade_mat = _m(Color(0.2, 0.03, 0.2), 0.3, 0.2, mg_c, 1.6)
	var core_mat := _m(Color(1.0, 0.85, 1.0), 0.3, 0.0, Color(1.0, 0.7, 1.0), 1.4)
	var pts := [Vector3(0, -0.63, 0.3), Vector3(0, -0.63, 0.75), Vector3(0, -0.66, 1.2), Vector3(0, -0.74, 1.62), Vector3(0, -0.88, 1.95)]
	var wd := [0.1, 0.11, 0.1, 0.075, 0.02]
	for k in 4:
		_tube_between(_arm_r, pts[k], pts[k + 1], 0.5 * wd[k], _blade_mat).scale.x = 0.35
		_tube_between(_arm_r, pts[k], pts[k + 1], 0.012, core_mat)
	# --- Left arm: heavy multi-barrel plasma / scrap cannon with glowing coils.
	_c(_arm_l, 0.15, 0.62, rust, Vector3(0.0, -0.62, 0.34), 0.17).rotation.x = PI * 0.5
	for k in 3:
		_torus(_arm_l, 0.15, 0.2, neon_m if k != 1 else neon, Vector3(0.0, -0.62, 0.16 + k * 0.15), Vector3(PI * 0.5, 0, 0))
	for k in 6:
		var ang := TAU * k / 6.0
		var bar := _c(_arm_l, 0.04, 0.6, metal, Vector3(cos(ang) * 0.1, -0.62 + sin(ang) * 0.1, 0.65))
		bar.rotation.x = PI * 0.5
		_c(_arm_l, 0.048, 0.04, neon if k % 2 == 0 else neon_m, Vector3(cos(ang) * 0.1, -0.62 + sin(ang) * 0.1, 0.96)).rotation.x = PI * 0.5
	_c(_arm_l, 0.07, 0.3, rust, Vector3(0.0, -0.62, 0.68)).rotation.x = PI * 0.5
	_s(_arm_l, 0.06, _m(Color(0.0, 0.1, 0.12), 0.3, 0.2, cy_c, 1.8), Vector3(0.0, -0.62, 0.98))
	_tube_between(_arm_l, Vector3(0.1, -0.2, 0.0), Vector3(0.1, -0.55, 0.22), 0.022, neon_m)
	_b(_arm_l, Vector3(0.1, 0.16, 0.2), metal, Vector3(0.0, -0.45, 0.05)) # ammo feed housing
	# --- Head: bearded face, glowing magenta cyber-eye monocle, braided beard with cables, tricorn with upturned brim.
	_s(_rig, 0.17, skin, Vector3(0.0, 1.8, 0.0))
	_e(_rig, Vector3(0.18, 0.035, 0.07), hair, Vector3(0.0, 1.86, 0.14)) # brow ridge
	_e(_rig, Vector3(0.15, 0.17, 0.12), hair, Vector3(0.0, 1.67, 0.09)) # beard
	_c(_rig, 0.02, 0.2, hair, Vector3(-0.06, 1.52, 0.12), 0.03)
	_c(_rig, 0.02, 0.2, hair, Vector3(0.06, 1.52, 0.12), 0.03)
	for sx in [-1.0, 1.0]:
		var mo := _e(_rig, Vector3(0.08, 0.03, 0.04), hair, Vector3(sx * 0.06, 1.74, 0.17))
		mo.rotation.z = -sx * 0.3
	_e(_rig, Vector3(0.028, 0.045, 0.05), skin, Vector3(0.0, 1.79, 0.18)) # nose
	_s(_rig, 0.05, _eye_mat, Vector3(0.07, 1.83, 0.15)) # magenta cyber-eye
	_torus(_rig, 0.045, 0.07, metal, Vector3(0.07, 1.83, 0.16), Vector3(PI * 0.5, 0, 0)) # monocle ring
	_b(_rig, Vector3(0.18, 0.015, 0.015), metal, Vector3(0.15, 1.84, 0.08)).rotation.y = 0.6 # arm to ear
	_s(_rig, 0.028, _m(Color(0.04, 0.04, 0.05), 0.4), Vector3(-0.07, 1.83, 0.15)) # other eye
	_e(_rig, Vector3(0.05, 0.1, 0.03), metal, Vector3(0.17, 1.76, 0.03)) # temple plate
	_tube_between(_rig, Vector3(0.15, 1.76, 0.02), Vector3(0.12, 1.55, -0.05), 0.012, neon_m)
	_c(_rig, 0.18, 0.025, sash, Vector3(0.0, 1.9, 0.0)) # head strap
	# Tricorn: tapered crown, flat brim, three upturned corners, gold trim, glowing skull badge.
	_c(_rig, 0.19, 0.2, felt, Vector3(0.0, 2.02, 0.0), 0.15)
	_c(_rig, 0.3, 0.025, felt, Vector3(0.0, 1.93, 0.0))
	for k in 3:
		var pv := Node3D.new()
		pv.rotation.y = TAU * k / 3.0 + PI
		pv.position = Vector3(0.0, 1.94, 0.0)
		_rig.add_child(pv)
		var brim := _e(pv, Vector3(0.26, 0.022, 0.17), felt, Vector3(0.0, 0.05, 0.22))
		brim.rotation.x = -0.45
		_e(pv, Vector3(0.28, 0.012, 0.02), gold, Vector3(0.0, 0.06, 0.34)).rotation.x = -0.45
	_b(_rig, Vector3(0.05, 0.05, 0.02), neon_m, Vector3(0.0, 2.0, 0.185)) # glowing badge
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.45, 1.0)
	l.light_energy = 0.8
	l.omni_range = 5.0
	l.position = Vector3(0.0, 1.6, 0.6)
	_rig.add_child(l)
	_captain_light = l

# ---------------------------------------------------------------- helpers

func _ppos() -> Vector3:
	return player.global_position if player != null and is_instance_valid(player) else Vector3(1.0e6, 0.0, 1.0e6)

func _flat_to_player() -> Vector3:
	var d := _ppos() - global_position
	d.y = 0.0
	return d

func _targetable() -> bool:
	return player != null and is_instance_valid(player) and bool(player.get("controls_enabled"))

func _face(dir: Vector3, speed: float, delta: float) -> void:
	if dir.length_squared() > 0.0001:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(speed * delta, 0.0, 1.0))

func _clamp_field() -> void:
	position = _in_arena(position)

## The arena is the round clearing inside `bounds`.
func _in_arena(p: Vector3) -> Vector3:
	var c := bounds.get_center()
	var v := (Vector2(p.x, p.z) - c) / (bounds.size * 0.5)
	if v.length() > 1.0:
		v = v.normalized()
	return Vector3(c.x + v.x * bounds.size.x * 0.5, p.y, c.y + v.y * bounds.size.y * 0.5)

func get_hit_center() -> Vector3:
	return global_position + Vector3(0.0, 1.6, 0.0)

func _tele_time() -> float:
	return _tele_time_base() * _tele_k(ATK_KEYS[_atk])

func _tele_time_base() -> float:
	match _atk:
		Atk.BROADSIDE:
			return charge_time * 1.2
		Atk.SLAM:
			return charge_time * 1.1
		Atk.HARPOON:
			return charge_time * 0.9
		Atk.CANISTER:
			return charge_time * 0.8
	return charge_time

func _attack_name() -> String:
	return ATK_NAMES[_atk]

func _forward() -> Vector3:
	return Vector3(sin(rotation.y), 0.0, cos(rotation.y))

func _turn_to(dir: Vector3, delta: float, deg_per_s: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var a := wrapf(atan2(dir.x, dir.z) - rotation.y, -PI, PI)
	var m := deg_to_rad(deg_per_s) * delta
	rotation.y += clampf(a, -m, m)

func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _player_vel() -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.ZERO
	var v = player.get("velocity")
	return Vector3(v.x, 0.0, v.z) if v is Vector3 else Vector3.ZERO

## Rolling or off the ground: dodges the shockwave ring and the harpoon.
func _dodging() -> bool:
	return bool(player.get("is_rolling")) or _ppos().y > global_position.y + 0.7

func _hurt(fraction: float) -> void:
	if _targetable():
		hit_player.emit(self, fraction)

func _unshaded(col: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	return m

func _world(n: Node3D) -> Node3D:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(n)
	return n

# ---------------------------------------------------------------- update

func _process(delta: float) -> void:
	_update_balls(delta)
	_update_hazards(delta)
	if not alive:
		if _anim != null:
			_anim.advance(delta)
		return
	_time += delta
	_t += delta
	if _rig != null and state in [State.PACE, State.TELEGRAPH, State.ACT, State.RECOVER]:
		var pk := clampf(delta * 10.0, 0.0, 1.0)
		_rig.rotation.x = lerpf(_rig.rotation.x, _pose_pitch, pk)
		_rig.rotation.y = lerpf(_rig.rotation.y, _pose_yaw, pk)
		_rig.rotation.z = lerpf(_rig.rotation.z, _pose_roll, pk)
		_rig.position.y = lerpf(_rig.position.y, -_pose_dip, pk)
	if cinematic_hold:
		if _anim != null:
			_play(cinematic_clip if _lib != null and _lib.has_animation(cinematic_clip) else &"idle", 1.0)
			_anim.advance(delta)
		return
	_think(delta)
	_animate(delta)

func _think(delta: float) -> void:
	match state:
		State.INTRO:
			_face(_flat_to_player(), 3.0, delta)
			_arm_r.rotation.x = -0.5 + sin(_time * 3.0) * 0.1 if _arm_r != null else 0.0
			if _t >= intro_time:
				_from = position
				state = State.LEAP
				_t = 0.0
		State.LEAP:
			var k := clampf(_t / leap_time, 0.0, 1.0)
			var flat := _from.lerp(arena_start, k)
			position = Vector3(flat.x, lerpf(_from.y, arena_start.y, k) + sin(k * PI) * minf(3.5 + _from.distance_to(arena_start) * 0.16, 12.0), flat.z)
			_face(arena_start - _from, 10.0, delta)
			if k >= 1.0:
				position.y = arena_start.y
				_shockwave_fx(position, slam_radius * 0.6)
				state = State.PACE
				_t = 0.0
				_pace_time = 1.2
		State.PACE:
			_update_pace(delta)
		State.TELEGRAPH:
			_update_telegraph(delta)
		State.ACT:
			_update_act(delta)
		State.RECOVER:
			_turn_to(_flat_to_player(), delta, pirate_tracking_turn_rate * 0.5)
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -0.2, clampf(6.0 * delta, 0.0, 1.0)) if _arm_r != null else 0.0
			if _t >= recover_time * (pirate_rage_recovery_multiplier if _raged else 1.0):
				state = State.PACE
				_t = 0.0
				_pace_time = randf_range(0.6, 1.1) if _raged else randf_range(0.9, 1.5)

## Range-weighted pick that never repeats the last move.
func _pick_attack(dist: float) -> int:
	var pool: Array = [Atk.FLURRY, Atk.BROADSIDE, Atk.HARPOON, Atk.SLAM, Atk.CANISTER]
	if dist < 6.0:
		pool.append_array([Atk.FLURRY, Atk.FLURRY, Atk.SLAM])
	else:
		pool.append_array([Atk.HARPOON, Atk.BROADSIDE, Atk.CANISTER])
	pool = pool.filter(func(a): return a != _last_atk)
	return pool[randi() % pool.size()]

func _update_pace(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	_turn_to(to_p, delta, pirate_tracking_turn_rate)
	if _arm_r != null:
		_arm_r.rotation.x = -0.3 + sin(_time * 4.0) * 0.1
	if _targetable() and dist > 0.1:
		var dir := to_p.normalized()
		var tangent := Vector3(-dir.z, 0.0, dir.x) * _strafe
		var radial := dir * clampf((dist - 5.0) * 0.4, -1.0, 1.0)
		position += (tangent * 0.7 + radial).normalized() * move_speed * delta
		_clamp_field()
	if _t >= _pace_time and _targetable():
		_atk = _pick_attack(dist)
		_last_atk = _atk
		_strafe = 1.0 if randf() < 0.5 else -1.0
		state = State.TELEGRAPH
		_t = 0.0
		_hit_done = false
		_fired = false
		_traveled = 0.0
		_phase = 0
		_lock_dir = to_p.normalized() if dist > 0.01 else _forward()
		_lock_target = _ppos()
		_lock_target.y = global_position.y
		_make_tele()
		_telegraph_attack()
		attack_started.emit(_attack_name())

func _update_telegraph(delta: float) -> void:
	var tt := _tele_time()
	var to_p := _flat_to_player()
	var k := clampf(_t / tt, 0.0, 1.0)
	# tracks Space Nomad, then commits just before the attack
	if _t < tt - track_lock_lead:
		_turn_to(to_p, delta, pirate_tracking_turn_rate)
		_lock_target = _ppos()
		_lock_target.y = global_position.y
	_lock_dir = _forward()
	_tele_mat.albedo_color.a = 0.2 + 0.35 * absf(sin(_t * 14.0)) * (0.5 + k)
	_update_tele_shapes()
	match _atk:
		Atk.FLURRY: # duelist side-stance, cutlass shoulder cocked back
			_pose_pitch = 0.10 * k
			_pose_yaw = -0.36 * k
			_pose_roll = 0.10 * k
			_pose_dip = 0.06 * k
		Atk.BROADSIDE: # braced wide cannon stance, leaning back against the recoil
			_pose_pitch = -0.16 * k
			_pose_yaw = 0.28 * k
			_pose_roll = -0.08 * k
			_pose_dip = 0.10 * k
		Atk.HARPOON: # upright sniper lock, monocle aligned down the harpoon barrel
			_pose_pitch = 0.08 * k
			_pose_yaw = 0.12 * k
			_pose_roll = 0.04 * k
			_pose_dip = 0.0
		Atk.SLAM: # deep compressed peg-leg squat before leaping
			_pose_pitch = 0.22 * k
			_pose_yaw = 0.0
			_pose_roll = -0.10 * k
			_pose_dip = 0.24 * k
		Atk.CANISTER: # tilted grenadier overhand lob wind-back
			_pose_pitch = -0.18 * k
			_pose_yaw = -0.28 * k
			_pose_roll = -0.14 * k
			_pose_dip = 0.08 * k
	if _eye_mat != null:
		_eye_mat.emission_energy_multiplier = 2.5 + 5.0 * absf(sin(_t * 22.0))
	if _blade_mat != null and (_atk == Atk.FLURRY or _atk == Atk.HARPOON):
		_blade_mat.emission_energy_multiplier = 2.4 + 7.0 * k # blade gleam
	if _arm_r != null:
		var r_goal := -2.3
		match _atk:
			Atk.BROADSIDE:
				r_goal = -0.6
			Atk.HARPOON:
				r_goal = -1.1
			Atk.CANISTER:
				r_goal = -2.7
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, r_goal, clampf(10.0 * delta, 0.0, 1.0))
	if _t >= tt:
		state = State.ACT
		_t = 0.0
		_from = position
		_set = 0
		_swing = 0
		_swing_t = 0.0
		_reset_windup_pose()
		_set_pirate_tint(Color(1.0, 0.18, 0.9))
		if _captain_light != null:
			_captain_light.light_color = Color(1.0, 0.45, 1.0)
		if _eye_mat != null:
			_eye_mat.emission_energy_multiplier = 2.5
		if _atk == Atk.FLURRY:
			_start_swing()
		elif _blade_mat != null:
			_blade_mat.emission_energy_multiplier = 2.4

func _update_act(delta: float) -> void:
	match _atk:
		Atk.FLURRY:
			_act_flurry(delta)
		Atk.BROADSIDE:
			if not _fired:
				_fired = true
				_fire_volley()
			if _t >= 0.45:
				_end_attack()
		Atk.HARPOON:
			_act_harpoon(delta)
		Atk.SLAM:
			_act_slam(delta)
		Atk.CANISTER:
			if not _fired and _t >= 0.15:
				_fired = true
				_throw_canister()
			if _t >= 0.5:
				_end_attack()

func _end_attack() -> void:
	_clear_tele()
	_reset_windup_pose()
	_set_pirate_tint(Color(1.0, 0.18, 0.9))
	if _captain_light != null:
		_captain_light.light_color = Color(1.0, 0.45, 1.0)
	if _blade_mat != null:
		_blade_mat.emission_energy_multiplier = 2.4
	state = State.RECOVER
	_t = 0.0

# ---------------------------------------------------------------- CUTLASS FLURRY

func _start_swing() -> void:
	_hit_done = false
	_swing_t = 0.0
	var c := _pick(["slash_in", "slash_out"] if _swing % 2 == 0 else ["slash_out", "slash_in"])
	if _anim != null:
		# the strike of the clip lands 60% into the swing interval
		_play(c, _strike_of(c) / maxf(pirate_flurry_swing_interval * 0.6, 0.05), true)
	if _blade_mat != null:
		_blade_mat.emission_energy_multiplier = 7.0
	if _arm_r != null:
		_arm_r.rotation.x = -2.2 if _swing % 2 == 0 else -0.4

func _act_flurry(delta: float) -> void:
	if _phase == 0: # swinging a set
		_swing_t += delta
		var to_p := _flat_to_player()
		_turn_to(to_p, delta, pirate_tracking_turn_rate * 0.25) # small corrections only inside a set
		if to_p.length() > pirate_flurry_reach * 0.6:
			position += _forward() * pirate_flurry_advance_speed * delta
			_clamp_field()
		if _arm_r != null:
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, 0.4 if _swing % 2 == 0 else -2.2, clampf(14.0 * delta, 0.0, 1.0))
		if not _hit_done and _swing_t >= pirate_flurry_swing_interval * 0.6:
			_hit_done = true
			if _targetable():
				var ang := absf(wrapf(atan2(to_p.x, to_p.z) - rotation.y, -PI, PI))
				if to_p.length() < pirate_flurry_reach and ang < deg_to_rad(75.0) and _ppos().y < global_position.y + 1.8:
					_hurt(pirate_flurry_hit_fraction)
			if _raged and _swing == pirate_flurry_swings_per_set - 1:
				_spawn_arc()
		if _swing_t >= pirate_flurry_swing_interval:
			_swing += 1
			if _swing < pirate_flurry_swings_per_set:
				_start_swing()
			else:
				_set += 1
				if _set >= pirate_flurry_repeat_count:
					_end_attack()
				else:
					_phase = 1
					_t = 0.0
					_play(_pick(["idle"]))
					if _blade_mat != null:
						_blade_mat.emission_energy_multiplier = 3.0
	else: # brief re-track between sets, closing the gap if Space Nomad backed off
		var to_p := _flat_to_player()
		if _t < pirate_flurry_cycle_pause - track_lock_lead:
			_turn_to(to_p, delta, pirate_tracking_turn_rate * 1.5)
		if to_p.length() > pirate_flurry_reach:
			position += _forward() * minf(charge_speed, to_p.length() / maxf(pirate_flurry_cycle_pause, 0.1)) * delta
			_clamp_field()
			_play(_pick(["run_armed", "run"]), 1.6)
		if _blade_mat != null:
			_blade_mat.emission_energy_multiplier = 3.0 + 5.0 * clampf(_t / pirate_flurry_cycle_pause, 0.0, 1.0)
		if _t >= pirate_flurry_cycle_pause:
			_phase = 0
			_swing = 0
			_start_swing()

func _spawn_arc() -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.15
	tm.outer_radius = 1.35
	tm.rings = 32
	mi.mesh = tm
	mi.material_override = _unshaded(MAGENTA, 0.9)
	_world(mi)
	var dir := _forward()
	var pos := global_position + Vector3(0.0, 1.1, 0.0) + dir * 1.2
	mi.global_transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)).scaled(Vector3(1.0, 0.25, 0.55)), pos)
	_arcs.append({"node": mi, "pos": pos, "dir": dir, "dist": 0.0, "hit": false})

# ---------------------------------------------------------------- HARPOON PULL

func _act_harpoon(delta: float) -> void:
	match _phase:
		0: # fire the harpoon where Space Nomad is heading
			var from := _muzzle.global_position if _muzzle != null else global_position + Vector3(0.0, 1.3, 0.0) + _lock_dir * 0.8
			var aim := _ppos() + _player_vel() * 0.25 + Vector3(0.0, 0.9, 0.0)
			var dir := (aim - from).normalized()
			_harpoon = {"node": _make_harpoon(), "cable": _make_cable(), "pos": from, "dir": dir, "dist": 0.0, "latched": false, "back": false}
			if _anim != null:
				_play(_pick(["shoot", "aim"]), 1.4, true)
			_phase = 1
			_t = 0.0
		1: # flying
			var pos: Vector3 = _harpoon.pos
			pos += (_harpoon.dir as Vector3) * harpoon_speed * delta
			_harpoon.pos = pos
			_harpoon.dist = float(_harpoon.dist) + harpoon_speed * delta
			if _targetable() and not _dodging() and pos.distance_to(_ppos() + Vector3(0.0, 0.9, 0.0)) < 1.0:
				_harpoon.latched = true
				_hurt(harpoon_fraction)
				_phase = 2
				_t = 0.0
			elif float(_harpoon.dist) >= harpoon_range:
				_phase = 3
				_t = 0.0
		2: # reel Space Nomad in
			var to := global_position - _ppos()
			to.y = 0.0
			_harpoon.pos = _ppos() + Vector3(0.0, 0.9, 0.0)
			if player is CharacterBody3D and to.length() > 2.2:
				(player as CharacterBody3D).move_and_collide(to.normalized() * harpoon_reel_speed * delta)
			_turn_to(-to, delta, pirate_tracking_turn_rate)
			if to.length() <= 2.4 or _t > 0.8:
				_free_harpoon()
				var c := _pick(["slash_down", "slash_wide"])
				if _anim != null:
					_play(c, _strike_of(c) / 0.3, true)
				if _blade_mat != null:
					_blade_mat.emission_energy_multiplier = 7.0
				_phase = 4
				_t = 0.0
		3: # missed: reel the empty line back
			var home := _muzzle.global_position if _muzzle != null else global_position + Vector3(0.0, 1.3, 0.0)
			var pos: Vector3 = _harpoon.pos
			pos = pos.move_toward(home, harpoon_speed * 1.3 * delta)
			_harpoon.pos = pos
			if pos.distance_to(home) < 0.6:
				_free_harpoon()
				_end_attack()
		4: # the follow-up cutlass strike
			if not _hit_done and _t >= 0.3:
				_hit_done = true
				var to_p := _flat_to_player()
				if to_p.length() < pirate_flurry_reach + 0.4 and _ppos().y < global_position.y + 1.8:
					_hurt(1.0)
			if _t >= 0.6:
				_end_attack()
	if not _harpoon.is_empty():
		_update_harpoon_visual()

func _make_harpoon() -> Node3D:
	var root := Node3D.new()
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.45, 0.47, 0.5)
	steel.metallic = 0.9
	steel.roughness = 0.3
	var shaft := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.035
	cm.bottom_radius = 0.035
	cm.height = 1.1
	shaft.mesh = cm
	shaft.material_override = steel
	shaft.rotation.x = PI * 0.5
	root.add_child(shaft)
	var tip := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.0
	pm.bottom_radius = 0.11
	pm.height = 0.3
	tip.mesh = pm
	tip.material_override = _unshaded(CYAN, 0.95)
	tip.rotation.x = PI * 0.5
	tip.position = Vector3(0.0, 0.0, 0.68)
	root.add_child(tip)
	for s in [-1.0, 1.0]:
		var barb := MeshInstance3D.new()
		var bm := PrismMesh.new()
		bm.size = Vector3(0.18, 0.22, 0.03)
		barb.mesh = bm
		barb.material_override = steel
		barb.position = Vector3(s * 0.08, 0.0, 0.48)
		barb.rotation = Vector3(-PI * 0.5, 0.0, s * 0.6)
		root.add_child(barb)
	return _world(root)

func _make_cable() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.018
	cm.bottom_radius = 0.018
	cm.height = 1.0
	mi.mesh = cm
	mi.material_override = _unshaded(Color(0.4, 1.2, 1.6), 0.8)
	return _world(mi) as MeshInstance3D

func _update_harpoon_visual() -> void:
	var node: Node3D = _harpoon.node
	var cable: MeshInstance3D = _harpoon.cable
	var pos: Vector3 = _harpoon.pos
	var from := _muzzle.global_position if _muzzle != null else global_position + Vector3(0.0, 1.3, 0.0)
	var d := pos - from
	if is_instance_valid(node) and d.length() > 0.05:
		node.look_at_from_position(pos, pos + d, Vector3.UP)
		node.rotate_object_local(Vector3.UP, PI)
	if is_instance_valid(cable) and d.length() > 0.05:
		var mid := from + d * 0.5
		cable.look_at_from_position(mid, pos, Vector3.UP)
		cable.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		cable.scale = Vector3(1.0, d.length(), 1.0)

func _free_harpoon() -> void:
	for k in ["node", "cable"]:
		if _harpoon.has(k) and is_instance_valid(_harpoon[k]):
			(_harpoon[k] as Node).queue_free()
	_harpoon = {}

# ---------------------------------------------------------------- PEG-LEG SLAM

func _act_slam(delta: float) -> void:
	var k := clampf(_t / maxf(slam_leap_air_time, 0.1), 0.0, 1.0)
	if _t < slam_leap_air_time - 0.15: # the landing keeps following Space Nomad
		_lock_target = _in_arena(Vector3(_ppos().x, _from.y, _ppos().z))
	var flat := _from.lerp(_lock_target, smoothstep(0.0, 1.0, k))
	position = Vector3(flat.x, _from.y + sin(k * PI) * 3.0, flat.z)
	var d := _lock_target - _from
	if d.length_squared() > 0.01:
		_face(d, 12.0, delta)
	if _arm_r != null:
		_arm_r.rotation.x = lerpf(-2.3, 0.6, k)
	if k >= 1.0:
		position.y = _from.y
		var direct := _targetable() and _flat_dist(_ppos(), global_position) <= slam_impact_radius and _ppos().y < global_position.y + 1.1
		if direct:
			_hurt(1.0)
		_shockwave_fx(global_position, slam_impact_radius)
		_spawn_wave(global_position, direct)
		_end_attack()

func _spawn_wave(at: Vector3, already_hit: bool) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.86
	tm.outer_radius = 1.0
	tm.rings = 48
	ring.mesh = tm
	ring.material_override = _unshaded(CYAN, 0.9)
	_world(ring)
	ring.global_position = at + Vector3(0.0, 0.12, 0.0)
	_waves.append({"node": ring, "at": at, "r": 0.5, "hit": already_hit})

# ---------------------------------------------------------------- HAZARD TOSS

func _throw_canister() -> void:
	var root := Node3D.new()
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.28, 0.3, 0.32)
	steel.metallic = 0.85
	steel.roughness = 0.35
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.2
	cm.bottom_radius = 0.2
	cm.height = 0.55
	body.mesh = cm
	body.material_override = steel
	root.add_child(body)
	for y in [-0.22, 0.0, 0.22]:
		var band := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.19
		tm.outer_radius = 0.235
		band.mesh = tm
		band.material_override = _m(Color(0.7, 0.52, 0.18), 0.35, 0.8) if y != 0.0 else _m(Color(0.1, 0.02, 0.1), 0.3, 0.2, Color(1.0, 0.18, 0.9), 4.0)
		band.position.y = y
		root.add_child(band)
	var cap := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	cap.mesh = sm
	cap.material_override = _unshaded(MAGENTA, 0.95)
	cap.position.y = 0.32
	root.add_child(cap)
	_world(root)
	var from := global_position + Vector3(0.0, 2.0, 0.0) + _forward() * 0.6
	var to := _in_arena(_ppos() + _player_vel() * canister_flight_time * 0.8)
	to.y = global_position.y
	root.global_position = from
	_cans.append({"node": root, "from": from, "to": to, "t": 0.0})

func _spawn_pool(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = hazard_radius
	cm.bottom_radius = hazard_radius * 1.05
	cm.height = 0.04
	cm.radial_segments = 40
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.02, 0.1)
	m.roughness = 0.2
	m.emission_enabled = true
	m.emission = Color(1.0, 0.18, 0.9)
	m.emission_energy_multiplier = 2.5
	mi.material_override = m
	_world(mi)
	mi.global_position = at + Vector3(0.0, 0.03, 0.0)
	var fx := CPUParticles3D.new()
	fx.amount = 60
	fx.lifetime = 0.9
	fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	fx.emission_ring_axis = Vector3.UP
	fx.emission_ring_radius = hazard_radius * 0.9
	fx.emission_ring_inner_radius = 0.0
	fx.emission_ring_height = 0.05
	fx.direction = Vector3.UP
	fx.spread = 15.0
	fx.initial_velocity_min = 0.8
	fx.initial_velocity_max = 2.2
	fx.gravity = Vector3(0.0, 0.8, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.16, 0.16)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pm.albedo_color = MAGENTA
	qm.material = pm
	fx.mesh = qm
	_world(fx)
	fx.global_position = at + Vector3(0.0, 0.05, 0.0)
	fx.emitting = true
	_pools.append({"node": mi, "fx": fx, "mat": m, "at": at, "t": 0.0, "tick": 0.0})

# ---------------------------------------------------------------- hazards that outlive the attack

func _update_hazards(delta: float) -> void:
	var live := alive and _targetable()
	for w: Dictionary in _waves.duplicate():
		var r: float = float(w.r) + shockwave_speed * delta
		w.r = r
		var maxr := slam_radius * 2.2
		var ring: MeshInstance3D = w.node
		if is_instance_valid(ring):
			ring.scale = Vector3(r, 0.5, r)
			(ring.material_override as StandardMaterial3D).albedo_color.a = 0.9 * (1.0 - r / maxr)
		if live and not bool(w.hit):
			var pd := _flat_dist(_ppos(), w.at)
			if absf(pd - r) < 0.6 and not _dodging():
				w.hit = true
				_hurt(1.0)
		if r >= maxr:
			if is_instance_valid(ring):
				ring.queue_free()
			_waves.erase(w)
	for a: Dictionary in _arcs.duplicate():
		var step := pirate_arc_speed * delta
		var pos: Vector3 = (a.pos as Vector3) + (a.dir as Vector3) * step
		a.pos = pos
		a.dist = float(a.dist) + step
		var node: Node3D = a.node
		if is_instance_valid(node):
			node.global_position = pos
		if live and not bool(a.hit):
			var rel := _ppos() - pos
			var along := rel.x * (a.dir as Vector3).x + rel.z * (a.dir as Vector3).z
			var side := Vector2(rel.x - (a.dir as Vector3).x * along, rel.z - (a.dir as Vector3).z * along).length()
			if absf(along) < 0.6 and side < 1.4 and _ppos().y < pos.y + 0.6:
				a.hit = true
				_hurt(pirate_arc_fraction)
		if float(a.dist) >= pirate_arc_range:
			if is_instance_valid(node):
				node.queue_free()
			_arcs.erase(a)
	for c: Dictionary in _cans.duplicate():
		c.t = float(c.t) + delta
		var u := clampf(float(c.t) / maxf(canister_flight_time, 0.1), 0.0, 1.0)
		var node: Node3D = c.node
		var a: Vector3 = c.from
		var b: Vector3 = c.to
		if is_instance_valid(node):
			node.global_position = a.lerp(b, u) + Vector3(0.0, sin(u * PI) * 4.0, 0.0)
			node.rotation += Vector3(6.0, 0.0, 3.0) * delta
		if u >= 1.0:
			if is_instance_valid(node):
				node.queue_free()
			_shockwave_fx(b, hazard_radius * 0.8)
			if alive:
				_spawn_pool(b)
			_cans.erase(c)
	for p: Dictionary in _pools.duplicate():
		p.t = float(p.t) + delta
		p.tick = float(p.tick) - delta
		var left := hazard_time - float(p.t)
		(p.mat as StandardMaterial3D).emission_energy_multiplier = 2.5 * clampf(left, 0.0, 1.0) * (0.85 + 0.15 * sin(float(p.t) * 9.0))
		if live and float(p.tick) <= 0.0 and _flat_dist(_ppos(), p.at) < hazard_radius and _ppos().y < (p.at as Vector3).y + 0.5:
			p.tick = hazard_tick
			_hurt(hazard_fraction)
		if left <= 0.0:
			for k in ["node", "fx"]:
				if is_instance_valid(p[k]):
					(p[k] as Node).queue_free()
			_pools.erase(p)

func _clear_hazards() -> void:
	for list in [_waves, _arcs, _cans, _pools]:
		for e: Dictionary in list:
			for k in ["node", "fx"]:
				if e.has(k) and is_instance_valid(e[k]):
					(e[k] as Node).queue_free()
		list.clear()
	if not _harpoon.is_empty():
		_free_harpoon()

# ---------------------------------------------------------------- telegraph visuals (off unless show_attack_destination_indicators)

func _clear_tele() -> void:
	for m in _tele:
		if is_instance_valid(m):
			m.queue_free()
	_tele.clear()

func _make_tele() -> void:
	_clear_tele()

func _flat_mesh(parent: Node, mesh: BoxMesh, size: Vector3) -> MeshInstance3D:
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _tele_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _lane_dir(i: int, n: int) -> Vector3:
	var a := 0.0 if n <= 1 else lerpf(-broadside_arc_deg * 0.5, broadside_arc_deg * 0.5, float(i) / float(n - 1))
	return _lock_dir.rotated(Vector3.UP, deg_to_rad(a))

func _update_tele_shapes() -> void:
	if _tele.is_empty():
		return
	var y := global_position.y + 0.06
	match _atk:
		Atk.FLURRY, Atk.HARPOON:
			if is_instance_valid(_tele[0]):
				var len := (_tele[0].mesh as BoxMesh).size.z
				var c := global_position + _lock_dir * (len * 0.5)
				_tele[0].global_position = Vector3(c.x, y, c.z)
				_tele[0].rotation.y = atan2(_lock_dir.x, _lock_dir.z)
		Atk.BROADSIDE:
			for i in _tele.size():
				if not is_instance_valid(_tele[i]):
					continue
				var d := _lane_dir(i, _tele.size())
				var c := global_position + d * 11.0
				_tele[i].global_position = Vector3(c.x, y, c.z)
				_tele[i].rotation.y = atan2(d.x, d.z)
		Atk.SLAM, Atk.CANISTER:
			if is_instance_valid(_tele[0]):
				_tele[0].global_position = Vector3(_lock_target.x, y, _lock_target.z)

# ---------------------------------------------------------------- cannonballs / shockwave

func _fire_volley() -> void:
	var n := maxi(broadside_lanes, 1)
	for i in n:
		var d := _lane_dir(i, n)
		var col := MAGENTA if i % 2 == 0 else CYAN
		var ball := _plasma_ball(col)
		get_parent().add_child(ball)
		var from := _muzzle.global_position if _muzzle != null and i == n / 2 else global_position + Vector3(0.0, 1.2, 0.0) + d * 1.4
		ball.global_position = Vector3(from.x, global_position.y + 1.2, from.z)
		_balls.append({"node": ball, "vel": d * ball_speed, "age": 0.0})

## White-hot core in a coloured shell, with its own light and a short ember tail.
func _plasma_ball(col: Color) -> MeshInstance3D:
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.4
	ball.mesh = sm
	var core := StandardMaterial3D.new()
	core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.albedo_color = Color(2.4, 2.2, 2.4)
	ball.material_override = core
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shell := MeshInstance3D.new()
	var sh := SphereMesh.new()
	sh.radius = 0.34
	sh.height = 0.68
	shell.mesh = sh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(col.r, col.g, col.b, 0.5)
	shell.material_override = m
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.add_child(shell)
	var l := OmniLight3D.new()
	l.light_color = Color(col.r, col.g, col.b) / maxf(maxf(col.r, col.g), col.b)
	l.light_energy = 1.4
	l.omni_range = 3.5
	ball.add_child(l)
	var p := CPUParticles3D.new()
	p.amount = 18
	p.lifetime = 0.45
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.15
	p.gravity = Vector3.ZERO
	p.spread = 180.0
	p.initial_velocity_max = 0.5
	p.scale_amount_min = 0.3
	var qm := QuadMesh.new()
	qm.size = Vector2(0.12, 0.12)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pm.albedo_color = col
	qm.material = pm
	p.mesh = qm
	ball.add_child(p)
	return ball

func _update_balls(delta: float) -> void:
	for i in range(_balls.size() - 1, -1, -1):
		var b: Dictionary = _balls[i]
		var n: MeshInstance3D = b["node"]
		if not is_instance_valid(n):
			_balls.remove_at(i)
			continue
		b["age"] = float(b["age"]) + delta
		n.global_position += (b["vel"] as Vector3) * delta
		var hit := false
		if _targetable():
			hit = n.global_position.distance_to(_ppos() + Vector3(0.0, 0.9, 0.0)) < 0.85
		if hit and alive:
			hit_player.emit(self, ball_fraction)
		if hit or float(b["age"]) > 3.2:
			n.queue_free()
			_balls.remove_at(i)

func _shockwave_fx(center: Vector3, radius: float) -> void:
	if get_parent() == null:
		return
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.25
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.6)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(mi)
	mi.global_position = Vector3(center.x, center.y + 0.15, center.z)
	mi.scale = Vector3(0.3, 1.0, 0.3)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 1.0, radius), 0.4)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.4)
	tw.chain().tween_callback(mi.queue_free)

# ---------------------------------------------------------------- damage

func take_hit(damage: float) -> void:
	if not alive or state == State.INTRO or state == State.LEAP:
		return
	DataChips.note_hit(self)
	hp = maxf(hp - damage, 0.0)
	hp_changed.emit(hp, max_hp)
	_flash()
	_sparks(false)
	if hp <= 0.0:
		_die()
	elif not _raged and hp <= max_hp * pirate_rage_hp_threshold:
		_raged = true # faster recovery + energy arcs on the last swing of each flurry set
		rage_started.emit()
		if _eye_mat != null:
			_eye_mat.emission_energy_multiplier = 6.0
		_shockwave_fx(global_position, 2.5)

const DataChips := preload("res://scripts/data_chips.gd")

## Cutscene hooks (pirate_boss_cinematics.gd): stop the current move, clear his hazards and hold `clip`; cinematic_end resumes the fight.
func cinematic_begin(clip: StringName = &"cry") -> void:
	if not alive:
		return
	cinematic_hold = true
	cinematic_clip = clip
	_clear_tele()
	_reset_windup_pose()
	if _fx != null:
		_fx.stop_all()
	_clear_hazards()
	for b in _balls:
		if is_instance_valid(b["node"]):
			(b["node"] as Node).queue_free()
	_balls.clear()
	if state == State.TELEGRAPH or state == State.ACT:
		_end_attack()

func cinematic_end() -> void:
	if not cinematic_hold:
		return
	cinematic_hold = false
	if alive and state != State.INTRO and state != State.LEAP:
		state = State.PACE
		_t = 0.0
		_pace_time = 1.0

func _flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_method(_apply_flash, 1.0, 0.0, 0.2)

func _apply_flash(v: float) -> void:
	for e in _mats:
		var m := e["mat"] as StandardMaterial3D
		var base_c: Color = e["color"]
		var base_e: float = e["energy"]
		m.emission_enabled = true
		m.emission = base_c.lerp(Color(1, 1, 1), v)
		m.emission_energy_multiplier = base_e + v * 3.0

func _sparks(big: bool) -> void:
	if get_parent() == null:
		return
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 80 if big else 16
	p.lifetime = 0.8
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 8.0 if big else 4.0
	p.gravity = Vector3(0.0, -8.0, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.1, 0.1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = MAGENTA if big else CYAN
	qm.material = mat
	p.mesh = qm
	get_parent().add_child(p)
	p.global_position = get_hit_center()
	p.emitting = true
	get_tree().create_timer(1.4).timeout.connect(p.queue_free)

func _die() -> void:
	alive = false
	state = State.DEAD
	remove_from_group("blade_target")
	_clear_tele()
	if _fx != null:
		_fx.stop_all()
	_clear_hazards()
	for b in _balls:
		if is_instance_valid(b["node"]):
			(b["node"] as Node).queue_free()
	_balls.clear()
	_sparks(true)
	_shockwave_fx(global_position, slam_radius * 0.8)
	defeated.emit(self)
	var tw := create_tween()
	if _anim != null:
		_play(&"die_big", 1.1, true)
		tw.tween_interval(_lib.get_animation(&"die_big").length / 1.1 + 1.4)
		tw.tween_property(_rig, "position:y", -2.2, 1.6).set_ease(Tween.EASE_IN)
		tw.tween_callback(queue_free)
		return
	tw.tween_property(self, "rotation:z", 1.2, 0.6)
	tw.parallel().tween_property(self, "scale", Vector3.ONE * 0.05, 1.0).set_delay(0.3)
	tw.tween_callback(queue_free)
