extends Node3D
## CAPTAIN DREADNOUGHT (boss_pirate_captain): Water-element (configurable) cyber-corsair captain of the pirate galleon in island_car_1.
## Looks: Mixamo's Ganfaul with Mixamo combat clips (assets/pirate/crew/ganfaul.res), dressed by hand with a gold-laced tricorn, a magenta
## cyber-eye, an energy cutlass and a six-barrel plasma cannon over his left forearm. Without those files the older code-built captain is used.
## He appears on the ship's deck, leaps down to the arena island, then cycles three TELEGRAPHED attacks:
##   1. CUTLASS CHARGE - lock-on bar on the deck, glint, then a rapid dash along the bar (roll or sidestep).
##   2. BROADSIDE      - fan of firing lanes, then a volley of slow-ish cannonballs along each lane (roll / sprint between lanes).
##   3. DECK SLAM      - leaps at your position, a ring marks the impact, shockwave on landing (jump it or stay outside the ring).
## Joins "blade_target" (alive / get_hit_center() / take_hit()) so the laser blade hits him through Elements.blade_hit.
## Skipped by enemy_health_bars.gd (the car shows a top-of-screen boss bar). The car pushes the tunables in BEFORE add_child.
## Optional model: assets/enemies/pirate_captain.glb replaces the placeholder visual (normalised to model_scale x 1.9 m).

signal defeated(enemy: Node3D)
signal hit_player(source: Node3D, damage_fraction: float)
signal hp_changed(hp: float, max_hp: float)
signal attack_started(attack_name: String)

enum State { INTRO, LEAP, PACE, TELEGRAPH, ACT, RECOVER, DEAD }
enum Atk { CHARGE, BROADSIDE, SLAM }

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

var player: Node3D
var enemy_element: String = "Water"
var max_hp: float = 45.0
var hp: float = 45.0
var alive: bool = true
var move_speed: float = 3.2
## Telegraph time (s) of the Cutlass Charge; the other attacks scale off it. The car divides by charge_speed_multiplier.
var charge_time: float = 1.0
var charge_speed: float = 15.0
var charge_length: float = 15.0
var slam_radius: float = 5.0
var broadside_lanes: int = 5
var broadside_arc_deg: float = 64.0
var ball_speed: float = 9.5
var ball_fraction: float = 0.5
var model_scale: float = 2.2
var recover_time: float = 1.4
var intro_time: float = 2.2
var leap_time: float = 1.6
var bounds: Rect2 = Rect2(-8.0, -40.0, 16.0, 24.0)
## Where he stands for his intro (the ship's deck) and the spot he leaps down to. Same point = no leap.
var deck_start: Vector3 = Vector3.ZERO
var arena_start: Vector3 = Vector3.ZERO

var state: int = State.INTRO
var _t: float = 0.0
var _time: float = 0.0
var _next_atk: int = Atk.CHARGE
var _atk: int = Atk.CHARGE
var _pace_time: float = 1.5
var _strafe: float = 1.0
var _lock_dir: Vector3 = Vector3.FORWARD
var _lock_target: Vector3 = Vector3.ZERO
var _from: Vector3 = Vector3.ZERO
var _traveled: float = 0.0
var _hit_done: bool = false
var _fired: bool = false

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
		_anim.play(clip)
		if restart:
			_anim.seek(0.0)
		_clip = clip
	_anim.speed_scale = speed

func _strike_of(clip: StringName) -> float:
	return float(_lib.get_animation(clip).get_meta("strike", 0.8)) if _lib != null else 0.8

## Picks the clip for what the captain is doing, steps it, then points the cannon arm while he lines up a broadside.
func _animate(delta: float) -> void:
	if _anim == null:
		return
	match state:
		State.INTRO:
			_play(&"cry", 1.25)
		State.LEAP:
			_play(&"leap", _strike_of(&"leap") / maxf(leap_time, 0.1))
		State.PACE:
			_play(&"walk", move_speed / (1.3 * model_scale) * 1.2)
		State.TELEGRAPH:
			match _atk:
				Atk.CHARGE:
					_play(&"slash_wide", _strike_of(&"slash_wide") * 0.62 / _tele_time()) # winds up, then holds
				Atk.BROADSIDE:
					_play(&"idle")
				Atk.SLAM:
					_play(&"leap", _strike_of(&"leap") * 0.42 / _tele_time())
		State.ACT:
			match _atk:
				Atk.CHARGE:
					_play(&"run_armed", 1.9)
				Atk.SLAM:
					_play(&"leap", _strike_of(&"leap") * 0.58 / 0.6)
		State.RECOVER:
			if _atk == Atk.CHARGE and _clip == &"run_armed":
				_play(&"slash_out", 1.3)
				_anim.seek(_strike_of(&"slash_out") * 0.6)
			elif _atk == Atk.SLAM:
				_anim.speed_scale = 1.0
			if not _anim.is_playing():
				_play(&"idle")
	_anim.advance(delta)
	var want := 1.0 if _atk == Atk.BROADSIDE and (state == State.TELEGRAPH or state == State.ACT or (state == State.RECOVER and _t < 0.5)) else 0.0
	_aim = move_toward(_aim, want, delta * 3.5)
	if _aim > 0.0:
		var dir := Vector3(sin(rotation.y), -0.06, cos(rotation.y)).normalized()
		_point_bone("LeftArm", dir.rotated(Vector3.UP, 0.18), _aim)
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
	match _atk:
		Atk.BROADSIDE:
			return charge_time * 1.2
		Atk.SLAM:
			return charge_time * 1.1
	return charge_time

func _attack_name() -> String:
	return ["CUTLASS CHARGE", "BROADSIDE", "DECK SLAM"][_atk]

# ---------------------------------------------------------------- update

func _process(delta: float) -> void:
	_update_balls(delta)
	if not alive:
		if _anim != null:
			_anim.advance(delta)
		return
	_time += delta
	_t += delta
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
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -0.2, clampf(6.0 * delta, 0.0, 1.0)) if _arm_r != null else 0.0
			if _t >= recover_time:
				state = State.PACE
				_t = 0.0
				_pace_time = randf_range(1.0, 1.7)

func _update_pace(delta: float) -> void:
	var to_p := _flat_to_player()
	var dist := to_p.length()
	_face(to_p, 5.0, delta)
	if _arm_r != null:
		_arm_r.rotation.x = -0.3 + sin(_time * 4.0) * 0.1
	if _targetable() and dist > 0.1:
		var dir := to_p.normalized()
		var tangent := Vector3(-dir.z, 0.0, dir.x) * _strafe
		var radial := dir * clampf((dist - 5.5) * 0.4, -1.0, 1.0)
		position += (tangent * 0.7 + radial).normalized() * move_speed * delta
		_clamp_field()
	if _t >= _pace_time and _targetable():
		_atk = _next_atk
		_next_atk = (_next_atk + 1) % 3
		_strafe = 1.0 if randf() < 0.5 else -1.0
		state = State.TELEGRAPH
		_t = 0.0
		_hit_done = false
		_fired = false
		_traveled = 0.0
		_lock_dir = to_p.normalized() if dist > 0.01 else Vector3(sin(rotation.y), 0.0, cos(rotation.y))
		_lock_target = _ppos()
		_lock_target.y = global_position.y
		_make_tele()
		attack_started.emit(_attack_name())

func _update_telegraph(delta: float) -> void:
	var tt := _tele_time()
	var to_p := _flat_to_player()
	var k := clampf(_t / tt, 0.0, 1.0)
	if k < 0.65 and to_p.length() > 0.05: # tracks you, then commits
		_lock_dir = to_p.normalized()
		if _atk == Atk.SLAM:
			_lock_target = _ppos()
			_lock_target.y = global_position.y
	_face(_lock_dir, 12.0, delta)
	_tele_mat.albedo_color.a = 0.2 + 0.35 * absf(sin(_t * 14.0)) * (0.5 + k)
	_update_tele_shapes()
	if _eye_mat != null:
		_eye_mat.emission_energy_multiplier = 2.5 + 5.0 * absf(sin(_t * 22.0))
	if _blade_mat != null and _atk == Atk.CHARGE:
		_blade_mat.emission_energy_multiplier = 2.4 + 6.0 * k # glint
	if _arm_r != null:
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -2.3 if _atk != Atk.BROADSIDE else -1.3, clampf(10.0 * delta, 0.0, 1.0))
	if _t >= tt:
		state = State.ACT
		_t = 0.0
		_from = position
		if _eye_mat != null:
			_eye_mat.emission_energy_multiplier = 2.5
		if _blade_mat != null:
			_blade_mat.emission_energy_multiplier = 2.4

func _update_act(delta: float) -> void:
	match _atk:
		Atk.CHARGE:
			var step := charge_speed * delta
			position += _lock_dir * step
			_clamp_field()
			_traveled += step
			if _arm_r != null:
				_arm_r.rotation.x = -1.4
			if not _hit_done and _targetable() and _flat_to_player().length() < 1.9 and _ppos().y < global_position.y + 1.6:
				_hit_done = true
				hit_player.emit(self, 1.0)
			if _traveled >= charge_length or _t > 1.5:
				_end_attack()
		Atk.BROADSIDE:
			if not _fired:
				_fired = true
				_fire_volley()
			if _t >= 0.45:
				_end_attack()
		Atk.SLAM:
			var k := clampf(_t / 0.6, 0.0, 1.0)
			var tgt := _in_arena(_lock_target)
			var flat := _from.lerp(tgt, k)
			position = Vector3(flat.x, _from.y + sin(k * PI) * 3.0, flat.z)
			if _arm_r != null:
				_arm_r.rotation.x = lerpf(-2.3, 0.6, k)
			if k >= 1.0:
				position.y = _from.y
				var d := Vector2(_ppos().x - global_position.x, _ppos().z - global_position.z).length()
				if _targetable() and d <= slam_radius and _ppos().y < global_position.y + 1.1:
					hit_player.emit(self, 1.0)
				_shockwave_fx(global_position, slam_radius)
				_end_attack()

func _end_attack() -> void:
	_clear_tele()
	state = State.RECOVER
	_t = 0.0

# ---------------------------------------------------------------- telegraph visuals

func _clear_tele() -> void:
	for m in _tele:
		if is_instance_valid(m):
			m.queue_free()
	_tele.clear()

func _make_tele() -> void:
	_clear_tele()
	var scene_root := get_parent()
	match _atk:
		Atk.CHARGE:
			_tele.append(_flat_mesh(scene_root, BoxMesh.new(), Vector3(1.6, 0.04, charge_length)))
		Atk.BROADSIDE:
			for i in maxi(broadside_lanes, 1):
				_tele.append(_flat_mesh(scene_root, BoxMesh.new(), Vector3(0.45, 0.04, 22.0)))
		Atk.SLAM:
			var cm := CylinderMesh.new()
			cm.top_radius = slam_radius
			cm.bottom_radius = slam_radius
			cm.height = 0.04
			var mi := MeshInstance3D.new()
			mi.mesh = cm
			mi.material_override = _tele_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			scene_root.add_child(mi)
			_tele.append(mi)
	_update_tele_shapes()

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
	var y := global_position.y + 0.06
	match _atk:
		Atk.CHARGE:
			if _tele.size() > 0 and is_instance_valid(_tele[0]):
				var c := global_position + _lock_dir * (charge_length * 0.5)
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
		Atk.SLAM:
			if _tele.size() > 0 and is_instance_valid(_tele[0]):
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

const DataChips := preload("res://scripts/data_chips.gd")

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
