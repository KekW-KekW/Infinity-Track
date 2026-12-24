extends "res://scripts/car_enemy_base.gd"
## Murderous Mannequin (enemy_ikea_mannequin) for ikea_car_1: a smooth-jointed white display mannequin (the Mixamo "Mannequin"
## character; a code-built articulated dummy is the fallback when the file is missing) posed among the showroom furniture --
## sitting on a sofa, standing beside a bed, reaching for a shelf, frozen mid-stride.
## "Don't blink" rules:
##   - Watched (_is_watched: inside Space Nomad's camera cone of `fov_angle`, in front of Space Nomad, and not hidden behind a wall,
##     rack or furniture) it is frozen completely still, attack included.
##   - Once Space Nomad has come within `aggro_range` (or struck it) it is awake for good. Whenever it is NOT watched it sprints at
##     base_speed x unseen_speed_multiplier along the showroom's walkable grid (ikea_nav.gd, pushed in as `nav`) with a clatter of
##     joint clacks, telegraphs (arm up, red glow) and strikes for `strike_damage`.
## Defeated mannequins burst into chip_reward_min..chip_reward_max Data Chips (plus the usual potion chance). Element: Earth.
## Every tunable is pushed in by the car before add_child.

enum State { STALK, TELEGRAPH, STRIKE, RECOVER }

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const MODEL := "res://animations/mixamo/Mannequin.fbx"
const SFX_BUS := &"SFX"
const IkeaNav := preload("res://scripts/ikea_nav.gd")
const PlayerHealth := preload("res://scripts/player_health.gd")

## Wakes up once the player is closer than this (metres). After that it never goes back to sleep.
var aggro_range: float = 14.0
## Walking speed (m/s); it only ever moves unseen, at base_speed x unseen_speed_multiplier.
var base_speed: float = 5.2
var unseen_speed_multiplier: float = 3.0
## Full angle (degrees) of the camera cone that counts as "looking at it".
var fov_angle: float = 110.0
var attack_cooldown: float = 1.1
## Damage of one strike.
var strike_damage: float = 14.0
## Chance (0..1) that an attack is a two-armed GRAB instead of the single-arm strike.
var grab_chance: float = 1.0
## A grab lands when Space Nomad is within this many metres in front of it.
var grab_range: float = 2.4
## A successful grab deals this fraction of Space Nomad's total (max) HP. Armor overshield soaks it before HP.
var grab_hp_fraction: float = 0.4
## Data Chips burst out on defeat (inclusive range).
var chip_reward_min: int = 1
var chip_reward_max: int = 3
## Display pose: "stand" (arm pose pose_index), "sit", "stride" or "reach".
var pose_kind: String = "stand"
var pose_index: int = 0
## Seat height (metres) for pose_kind "sit".
var sit_height: float = 0.45
## Uniform size multiplier pushed in by the car (mannequin_scale).
var model_scale: float = 1.0
## Walkable grid (ikea_nav.gd); null = straight-line chase clamped to `bounds`.
var nav: IkeaNav = null
## Loudness of the joint-clack footsteps (dB).
var clack_volume_db: float = -2.0
## Joint-clack / running sound. Off: mannequins now blink forward silently.
var clack_enabled: bool = false
## While unseen and awake it does not run: it teleports this far toward Space Nomad (metres; 3.048 = 10 ft) ...
var teleport_distance: float = 3.048
## ... once every this many seconds.
var teleport_interval: float = 0.6
var _tp_t: float = 0.0

var state: int = State.STALK
## `aggroed` (true once the player came into range or struck it; never resets) is inherited from car_enemy_base.gd.
var _struck: bool = false
var _grabbing: bool = false
var _stride: float = 0.0
var _arm_r: Node3D
var _arm_l: Node3D
var _elbow_r: Node3D
var _elbow_l: Node3D
var _leg_r: Node3D
var _leg_l: Node3D
var _knee_r: Node3D
var _knee_l: Node3D
var _head: Node3D
var _head_mat: StandardMaterial3D
var _visor_mat: StandardMaterial3D
var _joint_mat: StandardMaterial3D
var _skel: Skeleton3D
var _skel_rot: Quaternion
var _body_mats: Array[StandardMaterial3D] = []
var _glowing: bool = false
var _seated: bool = false
var _sit_drop: float = 0.0
var _path := PackedVector2Array()
var _path_i: int = 0
var _repath_t: float = 0.0
var _los_t: float = 0.0
var _direct: bool = false
var _clack: AudioStreamPlayer3D
var _last_step_sign: float = 1.0
var _frozen_watch: bool = false

static var _clack_stream: AudioStreamWAV

const POSES := [
	[-0.2, 0.2], # [right arm x, left arm x]
	[-1.4, 0.3],
	[0.4, -1.2],
	[-0.9, -0.9],
]

func _ready() -> void:
	model_height = 1.8
	contact_damage = strike_damage
	spark_color = Color(1.6, 1.4, 0.8)
	_hit_offset = Vector3(0.0, 1.0, 0.0)
	super._ready()
	scale = Vector3.ONE * maxf(model_scale, 0.1)
	_apply_pose()
	_clack = AudioStreamPlayer3D.new()
	_clack.stream = _clack_sound()
	_clack.bus = SFX_BUS if AudioServer.get_bus_index(SFX_BUS) != -1 else &"Master"
	_clack.volume_db = clack_volume_db
	_clack.unit_size = 6.0
	_clack.max_distance = 40.0
	_clack.max_polyphony = 3
	_clack.position = Vector3(0.0, 0.3, 0.0)
	add_child(_clack)

## Short hollow "clack" of a plastic joint knocking (two clicks), made once and shared by every mannequin.
static func _clack_sound() -> AudioStreamWAV:
	if _clack_stream != null:
		return _clack_stream
	var rate := 22050
	var n := int(rate * 0.12)
	var data := PackedByteArray()
	data.resize(n * 2)
	var seed_v := 1234567
	for i in n:
		var t := float(i) / float(rate)
		seed_v = (seed_v * 1103515245 + 12345) & 0x7fffffff
		var noise := float(seed_v % 2000) / 1000.0 - 1.0
		var v := 0.0
		for c in [[0.0, 1.0], [0.032, 0.55]]:
			var t0: float = c[0]
			var amp: float = c[1]
			if t >= t0:
				var tt := t - t0
				v += amp * (noise * exp(-tt * 900.0) * 0.8 + sin(TAU * 1750.0 * tt) * exp(-tt * 160.0) * 0.6 + sin(TAU * 540.0 * tt) * exp(-tt * 70.0) * 0.45)
		var s := clampi(int(clampf(v * 0.55, -1.0, 1.0) * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, s)
	_clack_stream = AudioStreamWAV.new()
	_clack_stream.format = AudioStreamWAV.FORMAT_16_BITS
	_clack_stream.mix_rate = rate
	_clack_stream.stereo = false
	_clack_stream.data = data
	return _clack_stream

func _attach_model() -> bool:
	if not ResourceLoader.exists(MODEL):
		return false
	var inst := (load(MODEL) as PackedScene).instantiate() as Node3D
	_rig.add_child(MixamoModel.fit(inst, model_height))
	_skel = MixamoModel.skeleton_of(inst)
	_skel_rot = MixamoModel.relative(_skel, inst).basis.get_rotation_quaternion()
	for old in inst.find_children("*", "AnimationPlayer", true, false):
		old.free()
	_body_mats = MixamoModel.own_materials(inst)
	for m in _body_mats:
		_flash_entries.append({"mat": m, "color": Color(0, 0, 0), "energy": 0.0})
	# Stand-in pivots and materials: the behaviour code poses these, _drive_bones() copies them to the skeleton.
	var pivots: Array[Node3D] = []
	for i in 9:
		var p := Node3D.new()
		_rig.add_child(p)
		pivots.append(p)
	_arm_r = pivots[0]
	_arm_l = pivots[1]
	_elbow_r = pivots[2]
	_elbow_l = pivots[3]
	_leg_r = pivots[4]
	_leg_l = pivots[5]
	_knee_r = pivots[6]
	_knee_l = pivots[7]
	_head = pivots[8]
	_head_mat = StandardMaterial3D.new()
	_visor_mat = StandardMaterial3D.new()
	return true

## Sets a bone to its rest pose turned by `turn`, both expressed in model space.
func _turn_bone(bone_name: String, turn: Quaternion) -> void:
	var i := MixamoModel.bone(_skel, bone_name)
	if i < 0:
		return
	var want := _skel_rot.inverse() * turn * _skel_rot * _skel.get_bone_global_rest(i).basis.get_rotation_quaternion()
	var parent := _skel.get_bone_parent(i)
	if parent >= 0:
		want = _skel.get_bone_global_pose(parent).basis.get_rotation_quaternion().inverse() * want
	_skel.set_bone_pose_rotation(i, want.normalized())

func _drive_bones() -> void:
	# The "_r" pivots are the +X side, which on a character facing +Z is its own left.
	for side in [["Left", _arm_r, _elbow_r, _leg_r, _knee_r, 1.0], ["Right", _arm_l, _elbow_l, _leg_l, _knee_l, -1.0]]:
		var prefix: String = side[0]
		var arm: Node3D = side[1]
		var elbow: Node3D = side[2]
		var leg: Node3D = side[3]
		var knee: Node3D = side[4]
		# Lower the arm from the T-pose first, then swing it.
		var shoulder := MixamoModel.bone(_skel, prefix + "Arm")
		var hand := MixamoModel.bone(_skel, prefix + "Hand")
		if shoulder >= 0 and hand >= 0:
			var along: Vector3 = _skel_rot * (_skel.get_bone_global_rest(hand).origin - _skel.get_bone_global_rest(shoulder).origin)
			var down := Quaternion(along.normalized(), Vector3(0.1 * float(side[5]), -1.0, 0.0).normalized())
			_turn_bone(prefix + "Arm", Quaternion(Vector3.RIGHT, arm.rotation.x) * down)
			_turn_bone(prefix + "ForeArm", Quaternion(Vector3.RIGHT, arm.rotation.x + elbow.rotation.x) * down)
		_turn_bone(prefix + "UpLeg", Quaternion(Vector3.RIGHT, leg.rotation.x))
		_turn_bone(prefix + "Leg", Quaternion(Vector3.RIGHT, leg.rotation.x + knee.rotation.x))
	_turn_bone("Head", Quaternion(Vector3.UP, _head.rotation.y) * Quaternion(Vector3.RIGHT, _head.rotation.x))

func _process(delta: float) -> void:
	super._process(delta)
	if _skel == null or not alive:
		return
	_drive_bones()
	var telegraphing := state == State.TELEGRAPH
	if telegraphing or _glowing:
		MixamoModel.glow(_body_mats, Color(1.0, 0.15, 0.08), _head_mat.emission_energy_multiplier * 0.03 if telegraphing else 0.0)
		_glowing = telegraphing

func _tapered(parent: Node3D, r_bottom: float, r_top: float, h: float, mat: Material, pos: Vector3) -> MeshInstance3D:
	return _cyl(parent, r_bottom, h, mat, pos, r_top)

func _build_placeholder() -> void:
	var skin := _mat(Color(0.93, 0.92, 0.9), 0.28, 0.0)
	var skin_dark := _mat(Color(0.8, 0.79, 0.77), 0.35, 0.0)
	_joint_mat = _mat(Color(0.7, 0.69, 0.67), 0.3, 0.1, Color(2.0, 0.15, 0.1), 0.0)
	_head_mat = _mat(Color(0.94, 0.93, 0.91), 0.25, 0.0, Color(2.0, 0.4, 0.2), 0.0)
	_visor_mat = _mat(Color(0.85, 0.84, 0.82), 0.3, 0.0, Color(2.4, 0.12, 0.08), 0.0)
	# --- pelvis, abdomen, waist ring, chest, shoulder bar.
	var pelvis := _sphere(_rig, 0.165, skin, Vector3(0.0, 0.98, 0.0))
	pelvis.scale = Vector3(1.15, 0.8, 0.85)
	_tapered(_rig, 0.12, 0.13, 0.2, skin, Vector3(0.0, 1.12, 0.0))
	_cyl(_rig, 0.14, 0.03, _joint_mat, Vector3(0.0, 1.22, 0.0))
	var chest := _tapered(_rig, 0.135, 0.18, 0.32, skin, Vector3(0.0, 1.39, 0.0))
	chest.scale = Vector3(1.0, 1.0, 0.72)
	_box(_rig, Vector3(0.38, 0.07, 0.17), skin_dark, Vector3(0.0, 1.52, 0.0))
	# --- neck + head (a faceless egg; a faint brow ridge that glows red when it attacks).
	_cyl(_rig, 0.045, 0.1, skin, Vector3(0.0, 1.6, 0.0))
	_sphere(_rig, 0.05, _joint_mat, Vector3(0.0, 1.57, 0.0))
	_head = Node3D.new()
	_head.position = Vector3(0.0, 1.72, 0.0)
	_rig.add_child(_head)
	var skull := _sphere(_head, 0.1, _head_mat, Vector3.ZERO)
	skull.scale = Vector3(0.92, 1.28, 1.0)
	_box(_head, Vector3(0.1, 0.014, 0.03), _visor_mat, Vector3(0.0, 0.02, 0.092))
	# --- arms: shoulder -> upper arm -> elbow -> forearm -> hand with fingers.
	for side in [-1.0, 1.0]:
		var s: float = side
		var arm := Node3D.new()
		arm.position = Vector3(0.26 * s, 1.48, 0.0)
		_rig.add_child(arm)
		_sphere(arm, 0.058, _joint_mat, Vector3.ZERO)
		_tapered(arm, 0.042, 0.052, 0.28, skin, Vector3(0.0, -0.15, 0.0))
		var elbow := Node3D.new()
		elbow.position = Vector3(0.0, -0.3, 0.0)
		arm.add_child(elbow)
		_sphere(elbow, 0.046, _joint_mat, Vector3.ZERO)
		_tapered(elbow, 0.032, 0.042, 0.26, skin, Vector3(0.0, -0.14, 0.0))
		var wrist := Node3D.new()
		wrist.position = Vector3(0.0, -0.28, 0.0)
		elbow.add_child(wrist)
		_sphere(wrist, 0.032, _joint_mat, Vector3.ZERO)
		_box(wrist, Vector3(0.065, 0.085, 0.032), skin, Vector3(0.0, -0.065, 0.0))
		for f in 4:
			_box(wrist, Vector3(0.012, 0.06, 0.014), skin_dark, Vector3(-0.024 + f * 0.016, -0.13, 0.0))
		_box(wrist, Vector3(0.014, 0.05, 0.016), skin_dark, Vector3(0.042 * -s, -0.08, 0.012)).rotation.z = 0.5 * s
		if s < 0.0:
			_arm_l = arm
			_elbow_l = elbow
		else:
			_arm_r = arm
			_elbow_r = elbow
	# --- legs: hip -> thigh -> knee -> shin -> ankle -> foot.
	for side2 in [-1.0, 1.0]:
		var s2: float = side2
		var leg := Node3D.new()
		leg.position = Vector3(0.1 * s2, 0.93, 0.0)
		_rig.add_child(leg)
		_sphere(leg, 0.07, _joint_mat, Vector3.ZERO)
		_tapered(leg, 0.058, 0.085, 0.42, skin, Vector3(0.0, -0.22, 0.0))
		var knee := Node3D.new()
		knee.position = Vector3(0.0, -0.43, 0.0)
		leg.add_child(knee)
		_sphere(knee, 0.056, _joint_mat, Vector3.ZERO)
		_tapered(knee, 0.04, 0.058, 0.4, skin, Vector3(0.0, -0.21, 0.0))
		_sphere(knee, 0.044, _joint_mat, Vector3(0.0, -0.42, 0.0))
		_box(knee, Vector3(0.095, 0.05, 0.25), skin_dark, Vector3(0.0, -0.48, 0.06))
		if s2 < 0.0:
			_leg_l = leg
			_knee_l = knee
		else:
			_leg_r = leg
			_knee_r = knee

## The display pose it holds until it wakes (and returns to after a player respawn).
func _apply_pose() -> void:
	if _arm_r == null:
		return
	var p: Array = POSES[pose_index % POSES.size()]
	_arm_r.rotation.x = float(p[0])
	_arm_l.rotation.x = float(p[1])
	_elbow_r.rotation.x = -0.25
	_elbow_l.rotation.x = -0.25
	_leg_r.rotation.x = 0.0
	_leg_l.rotation.x = 0.0
	_knee_r.rotation.x = 0.0
	_knee_l.rotation.x = 0.0
	_head.rotation = Vector3.ZERO
	_seated = false
	_sit_drop = 0.0
	match pose_kind:
		"sit":
			# Thighs forward along the seat, shins down, forearms resting on the knees, head tipped toward the aisle.
			_seated = true
			_leg_r.rotation.x = -1.45
			_leg_l.rotation.x = -1.4
			_knee_r.rotation.x = 1.5
			_knee_l.rotation.x = 1.35
			_arm_r.rotation.x = -0.55
			_arm_l.rotation.x = -0.45
			_elbow_r.rotation.x = -0.7
			_elbow_l.rotation.x = -0.8
			_head.rotation = Vector3(0.2, 0.35, 0.0)
			# Hips (about 0.52 of the height) come down to the seat cushion.
			_sit_drop = sit_height / maxf(model_scale, 0.1) - model_height * 0.52 + 0.03
		"stride":
			_leg_r.rotation.x = -0.5
			_leg_l.rotation.x = 0.42
			_knee_l.rotation.x = 0.55
			_knee_r.rotation.x = 0.08
			_arm_r.rotation.x = 0.45
			_arm_l.rotation.x = -0.55
			_elbow_r.rotation.x = -0.35
			_elbow_l.rotation.x = -0.6
			_head.rotation = Vector3(0.12, -0.45, 0.0)
		"reach":
			_arm_r.rotation.x = -1.95
			_elbow_r.rotation.x = -0.25
			_arm_l.rotation.x = -0.15
			_head.rotation = Vector3(-0.28, 0.1, 0.0)
		_:
			_head.rotation = Vector3(0.08, 0.25 * float(pose_index % 3 - 1), 0.0)
	_rig.position.y = _sit_drop

func _set_visor(energy: float) -> void:
	if _visor_mat != null:
		_visor_mat.emission_enabled = energy > 0.0
		_visor_mat.emission_energy_multiplier = energy

func _walk_cycle() -> void:
	if _leg_r == null:
		return
	var w := sin(_stride)
	_leg_r.rotation.x = w * 0.75
	_leg_l.rotation.x = -w * 0.75
	_knee_r.rotation.x = maxf(0.0, -w) * 1.0
	_knee_l.rotation.x = maxf(0.0, w) * 1.0
	_arm_r.rotation.x = -0.6 - w * 0.6
	_arm_l.rotation.x = -0.6 + w * 0.6
	_elbow_r.rotation.x = -0.8
	_elbow_l.rotation.x = -0.8
	# one clack per footfall
	var sg := signf(w)
	if sg != 0.0 and sg != _last_step_sign:
		_last_step_sign = sg
		if clack_enabled and _clack != null and _clack.is_inside_tree():
			_clack.pitch_scale = randf_range(0.82, 1.22)
			_clack.play()

func _on_hit() -> void:
	aggroed = true # a struck mannequin never plays dead again

## True while Space Nomad is looking at this mannequin: it is inside the camera's view cone, not behind Space Nomad's back (the camera
## trails behind, so it can see things Space Nomad is not facing), and some part of it is not hidden behind a wall, rack or furniture.
func _is_watched() -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null or player == null or not is_instance_valid(player):
		return false
	var look := -cam.global_basis.z
	if _flat_to_player().dot(Vector3(look.x, 0.0, look.z)) > 0.0:
		return false
	var cos_limit := cos(deg_to_rad(clampf(fov_angle, 1.0, 360.0) * 0.5))
	var eye := cam.global_position
	var side := cam.global_basis.x * 0.3 * model_scale
	var tall := model_height * model_scale * (0.72 if _seated else 1.0)
	var up := Vector3.UP * tall
	var space := get_world_3d().direct_space_state
	for p: Vector3 in [up * 0.92, up * 0.7 + side, up * 0.7 - side, up * 0.45, up * 0.15]:
		var at := global_position + p
		if (at - eye).normalized().dot(look) < cos_limit:
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, at)
		if player is CollisionObject3D:
			q.exclude = [(player as CollisionObject3D).get_rid()]
		if space.intersect_ray(q).is_empty():
			return true
	return false

## Body collision (enemy_body.gd): a frozen or still-posed mannequin is solid but cannot be shoved while watched.
func _body_pinned() -> bool:
	return _frozen_watch or not aggroed

## Keeps it inside the hall and out of walls and furniture after any move or shove.
func _clamp_field() -> void:
	super._clamp_field()
	if nav == null or _seated:
		return
	var c := nav.cell_of(position)
	if nav.is_free(c):
		return
	var f := nav.nearest_free(c, 4)
	if f.x >= 0:
		var to := nav.center_of(f)
		var p := Vector2(position.x, position.z).move_toward(to, 0.2)
		position.x = p.x
		position.z = p.y

## Moves up to `dist_budget` metres toward the player: straight when the way is open, otherwise along the grid path. The open-line
## check runs 10x a second and the path is re-planned 4x a second (corners it can already see past are skipped then).
func _chase(dist_budget: float, delta: float) -> void:
	var goal := _player_pos()
	if nav == null:
		var d := goal - global_position
		d.y = 0.0
		position += d.normalized() * minf(dist_budget, maxf(d.length() - 1.2, 0.0))
		_face(d, 10.0, delta)
		_clamp_field()
		return
	_los_t -= delta
	if _los_t <= 0.0:
		_los_t = 0.1
		_direct = nav.line_clear(position, goal)
	var target := Vector2(goal.x, goal.z)
	var here := Vector2(position.x, position.z)
	if not _direct:
		_repath_t -= delta
		if _repath_t <= 0.0 or _path_i >= _path.size():
			_repath_t = 0.25
			_path = nav.path(position, goal)
			_path_i = 1 if _path.size() > 1 else 0
			while _path_i + 1 < _path.size() and _path_i < 12 and nav.line_clear(position, Vector3(_path[_path_i + 1].x, 0.0, _path[_path_i + 1].y)):
				_path_i += 1
		if _path_i < _path.size():
			target = _path[_path_i]
	var to := target - here
	var stop := 1.2 if _direct else 0.0
	var step := minf(dist_budget, maxf(to.length() - stop, 0.0))
	if to.length() > 0.001:
		var mv := to.normalized() * step
		position.x += mv.x
		position.z += mv.y
		_face(Vector3(to.x, 0.0, to.y), 10.0, delta)
	if not _direct and _path_i < _path.size() and to.length() < 0.35:
		_path_i += 1
	_clamp_field()

func _update_enemy(delta: float) -> void:
	_frozen_watch = _is_watched()
	if _frozen_watch:
		# Frozen solid: hold every clock except the cooldown between swings.
		_time -= delta
		if state != State.RECOVER:
			_t -= delta
		if not aggroed and _targetable() and _flat_to_player().length() <= aggro_range:
			aggroed = true
		return
	var to_p := _flat_to_player()
	var dist := to_p.length()
	match state:
		State.STALK:
			if not aggroed:
				if _targetable() and dist <= aggro_range:
					aggroed = true
				else:
					return # perfectly still on display until you come close
			if not _targetable():
				return
			if _seated or _rig.position.y < -0.01:
				# springs up off the sofa
				_seated = false
				_rig.position.y = minf(_rig.position.y + delta * 3.0, 0.0)
			if _head != null:
				_head.rotation.x = lerpf(_head.rotation.x, 0.0, clampf(10.0 * delta, 0.0, 1.0))
				_head.rotation.y = lerp_angle(_head.rotation.y, 0.0, clampf(10.0 * delta, 0.0, 1.0))
			# Blinks forward in fixed hops instead of running (no stride animation, no footstep sound).
			_tp_t -= delta
			if _tp_t <= 0.0:
				_tp_t = teleport_interval
				_chase(teleport_distance, delta)
			_set_visor(0.6 + 0.5 * sin(_time * 6.0))
			if _flat_to_player().length() <= 1.9:
				state = State.TELEGRAPH
				_t = 0.0
				_grabbing = randf() < grab_chance
		State.TELEGRAPH:
			_face(to_p, 10.0, delta)
			if _grabbing:
				# Both arms reach out wide to seize Space Nomad.
				_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -1.6, clampf(12.0 * delta, 0.0, 1.0))
				_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -1.6, clampf(12.0 * delta, 0.0, 1.0))
				_elbow_r.rotation.x = lerpf(_elbow_r.rotation.x, -0.1, clampf(12.0 * delta, 0.0, 1.0))
				_elbow_l.rotation.x = lerpf(_elbow_l.rotation.x, -0.1, clampf(12.0 * delta, 0.0, 1.0))
			else:
				_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -2.6, clampf(12.0 * delta, 0.0, 1.0))
				_elbow_r.rotation.x = lerpf(_elbow_r.rotation.x, -0.2, clampf(12.0 * delta, 0.0, 1.0))
			_head_mat.emission_enabled = true
			_head_mat.emission_energy_multiplier = 0.5 + 4.0 * absf(sin(_t * 26.0))
			_set_visor(5.0)
			if _t >= 0.4:
				state = State.STRIKE
				_t = 0.0
				_struck = false
				_head_mat.emission_energy_multiplier = 0.0
		State.STRIKE:
			if _grabbing:
				_arm_r.rotation.x = -1.5
				_arm_l.rotation.x = -1.5
			else:
				_arm_r.rotation.x = 0.4
			_elbow_r.rotation.x = -0.1
			if not _struck and _t >= 0.06:
				_struck = true
				if _grabbing:
					# Grab: lands only if Space Nomad is close and in front (a dodge roll's i-frames make it miss);
					# PlayerHealth.damage() drains the armor overshield first, then HP.
					var gfwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
					var gnow := _flat_to_player()
					if _targetable() and gnow.length() <= grab_range and (gnow.length() < 1.2 or gnow.normalized().dot(gfwd) > 0.3) and _player_pos().y < 1.8:
						PlayerHealth.damage(PlayerHealth.max_health * grab_hp_fraction)
				else:
					var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
					var now := _flat_to_player()
					if _targetable() and now.length() <= 2.6 and (now.length() < 1.2 or now.normalized().dot(fwd) > 0.3) and _player_pos().y < 1.8:
						contact_damage = strike_damage
						hit_player.emit(self)
			if _t >= 0.25:
				state = State.RECOVER
				_t = 0.0
		State.RECOVER:
			_set_visor(0.6)
			if _t >= attack_cooldown:
				state = State.STALK
				_t = 0.0

## Its own chip burst (chip_reward_min..max), then the shared death: DataChips skips its roll because the chips are already out.
func _die() -> void:
	if alive and is_inside_tree() and chip_reward_max > 0 and not has_meta(&"_chips_dropped"):
		set_meta(&"_chips_dropped", true)
		var lo := mini(chip_reward_min, chip_reward_max)
		var hi := maxi(chip_reward_min, chip_reward_max)
		var count := randi_range(maxi(lo, 0), maxi(hi, 0))
		var origin := get_hit_center()
		var parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
		for i in count:
			var chip := Node3D.new()
			chip.set_script(load(DataChips.PICKUP_SCRIPT_PATH))
			chip.set("magnet_radius", DataChips.chip_magnet_radius)
			chip.set("is_magenta", i % 2 == 1)
			parent.add_child(chip)
			var ang := randf() * TAU
			chip.global_position = origin + Vector3(cos(ang) * 0.25, 0.1, sin(ang) * 0.25)
			chip.set("burst_velocity", Vector3(cos(ang) * randf_range(1.2, 2.4), randf_range(2.2, 3.6), sin(ang) * randf_range(1.2, 2.4)))
		DataChips._maybe_drop_potion(parent, origin)
	super._die()

func reset_to_idle() -> void:
	super.reset_to_idle()
	state = State.STALK
	_path = PackedVector2Array()
	if not aggroed:
		_apply_pose()
