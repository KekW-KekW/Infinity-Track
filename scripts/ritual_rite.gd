extends Node3D
## The rite of the Ritual Room (ritual_car_1): what happens after the player says yes.
##
## The chosen creature climbs the dais and gets on the platform, four chains of red light bind it, and Space Nomad has
## to take it apart with the sacrificial cleaver: one click, one cut (tail, wings or gill frills, arms, legs, the head
## last). Every cut really cuts the creature's meshes (ritual_cut_plan.gd + ritual_gore.gd), throws blood, soaks the
## body, stains the room and the camera glass, and the creature screams (ritual_audio.gd) until the last one.
##
## The cleaver lands where the cut is: the path of the blade through each attack clip is worked out from the clip itself
## on Space Nomad's skeleton (_build_swing), and the stance for a cut is placed so that the blade passes through the cut
## point at the moment the mesh is cut (_plan).
##
## ritual_car_1.gd owns the room, the offer and the reward. It calls begin() and waits for `finished`.

const Chamber := preload("res://scripts/ritual_chamber_builder.gd")
const Props := preload("res://scripts/ritual_chamber_props.gd")
const CutPlan := preload("res://scripts/ritual_cut_plan.gd")
const Gore := preload("res://scripts/ritual_gore.gd")
const RitualAudio := preload("res://scripts/ritual_audio.gd")
const HoldPoses := preload("res://scripts/weapon_hold_poses.gd")
const Creature := preload("res://scripts/wildgrass_creature.gd")
const SH := "res://assets/ritual_car/shaders/"

## The body lies still and the idol has been paid: the room may give the reward.
signal finished(kind: String)
signal cut_made(index: int, total: int)

@export_group("Butcher")
## Size of the cleaver in Space Nomad's hand (the same number the game's own weapons use).
@export var cleaver_hand_scale: float = 1.4
## Attack clips, by file name in animations/item_anims. The overhead chop takes limbs and legs; the level slash takes
## the head when the neck is high enough for it, otherwise the chop does.
@export var chop_clip: String = "melee_downward"
@export var chop_speed: float = 1.5
@export var head_slash_clip: String = "melee_horizontal"
@export var head_slash_speed: float = 1.5
## The point of the blade that has to meet the cut, on the cleaver model (blade along +Y, edge toward -X).
@export var blade_point: Vector3 = Vector3(-0.08, 0.5, 0.0)
## How near the middle of the creature Space Nomad may stand (metres).
@export var stance_min_clear: float = 0.95
## How far from the middle of the platform Space Nomad may stand (its rim is at 2.3).
@export var stance_max_radius: float = 2.15
@export var move_speed: float = 3.6
## Seconds the room is left to the scream before the next cut can be made.
@export var after_cut_pause: float = 1.15
@export_group("Creature")
@export var creature_scale: float = 1.3
## Tint of the creature's own (unlit) shader in this room.
@export var creature_tint: Color = Color(0.96, 0.72, 0.68)
@export var hop_length: float = 1.5
@export var hop_time: float = 0.36
## The two cameras of the walk to the platform, each as metres to the side of the altar, height above the floor it
## stands on and metres south of the altar. The first stands on the steps and looks back down the hall as the
## creature leaves the others; the second stands low at the foot of the steps and watches it climb to the platform
## under the idol. Both stand on the side the creature does not come from and turn to keep it in view.
@export var approach_camera: Vector3 = Vector3(0.9, 1.0, 4.8)
@export var climb_camera: Vector3 = Vector3(1.7, 0.85, 7.7)
## How hard it throws itself about when it is cut (radians).
@export var thrash_angle: float = 0.16
@export_group("Rite Camera")
@export var camera_fov: float = 58.0
## The camera rides a circle round the platform, inside the ring of pylons.
@export var camera_radius: float = 2.7
@export var camera_height: float = 1.55
@export var camera_ease: float = 3.2
@export var camera_shake: float = 0.085
@export_group("Blood")
@export var burst_drops: int = 150
@export var jet_seconds: float = 2.8
@export var jet_rate: float = 300.0
@export var jet_speed: float = 4.6
@export var head_fountain_seconds: float = 4.5
@export var spray_rays: int = 12
@export_group("Sound")
@export var scream_db: float = 0.0
@export var chop_db: float = -3.0
@export var blood_db: float = -7.0

var car: Node3D
var hall: Chamber
var gore: Gore
var audio: RitualAudio
var player: CharacterBody3D
var creature: Node3D
var pals: Array = []
var active: bool = false
var kind: String = ""
var steps: Array[Dictionary] = []
var cuts_done: int = 0

var _c: Vector3 = Chamber.ALTAR + Vector3(0.0, Chamber.PLAT_TOP, 0.0)
var _rng := RandomNumberGenerator.new()
var _t: float = 0.0
var _awaiting: bool = false
var _clicked: bool = false
var _whimper_at: float = 0.0

# player
var _visual: Node3D
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _mount: Node3D
var _hand_bone: int = -1
var _cleaver: Node3D
var _own_weapon: Node3D
var _holds: Node
var _prev_hold_id: String = ""
var _prev_hold_model: Variant = null
var _made_holds: bool = false
var _chop: Swing
var _slash: Swing
var _walk: Dictionary = {}
var _stance_phi: float = 0.0

# creature
var _rig: Node3D
var _soak: Gore.Soak
var _lean := Vector2.ZERO # x = forward tilt, y = tilt to its left
var _lean_to := Vector2.ZERO
var _drop: float = 0.0
var _drop_to: float = 0.0
var _thrash: float = 0.0
var _thrash_seed: float = 0.0
var _dead: bool = false
var _slump: float = 0.0
var _slump_to: float = 0.0
var _slump_axis := Vector3.RIGHT
var _slump_angle: float = 1.4
var _slump_lift: float = 0.0
var _on_platform: bool = false

# camera
var _cam: Camera3D
var _cam_on: bool = false
var _cam_free: bool = true
var _cam_theta: float = 0.0
var _cam_theta_to: float = 0.0
var _cam_h: float = 1.55
var _cam_h_to: float = 1.55
var _cam_r: float = 2.7
var _cam_look := Vector3.ZERO
var _cam_look_to := Vector3.ZERO
var _climb_look := Vector3.ZERO
var _cam_pos := Vector3.ZERO
var _shake: float = 0.0
var _punch: float = 0.0
var _prev_camera: Camera3D

# chains, trail, essence
var _chains: Array = []
var _chain_reach: float = 0.0
var _chain_fade: float = 1.0
var _chain_strain: float = 0.0
var _chain_sag: float = 0.14
var _trail: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _trail_pts: Array = []
var _trail_on: bool = false
var _streams: Array = []
var _stream_mat: ShaderMaterial
var _voice: AudioStreamPlayer
var _last_drop_msec: int = 0

# ---------------------------------------------------------------------------------------------------- the blade's path

## Where the cleaver's blade travels during one attack clip, in Space Nomad's own space (x to the left hand, y up,
## z the way the body faces).
class Swing:
	var clip: StringName = &""
	var speed: float = 1.0
	var length: float = 0.0
	var times := PackedFloat32Array()
	var pts := PackedVector3Array()
	var lo: int = 0
	var hi: int = 0
	var peak: int = 0

	## The moment the blade passes height `h`, nearest the fastest part of the stroke.
	## Returns {t, p (where the blade is), v (how it is moving, at clip speed 1), err (height missed by, 0 = met)}.
	func solve(h: float) -> Dictionary:
		var best := -1
		var best_f := 0.0
		var best_d := 1.0e9
		for i in range(lo, hi):
			var y0 := pts[i].y - h
			var y1 := pts[i + 1].y - h
			if y0 * y1 > 0.0:
				continue
			var f := 0.0 if is_equal_approx(y0, y1) else y0 / (y0 - y1)
			var d := absf(float(i) + f - float(peak))
			if d < best_d:
				best_d = d
				best = i
				best_f = f
		var err := 0.0
		if best < 0: # the stroke never comes to that height: take where it comes nearest
			best_f = 0.0
			for i in range(lo, hi + 1):
				var e := absf(pts[i].y - h)
				if best < 0 or e < err:
					err = e
					best = i
		var i0 := clampi(best, 0, pts.size() - 2)
		var f0 := best_f if best == i0 else 1.0
		var dt := maxf(times[i0 + 1] - times[i0], 0.0001)
		return {"t": lerpf(times[i0], times[i0 + 1], f0), "p": pts[i0].lerp(pts[i0 + 1], f0), "v": (pts[i0 + 1] - pts[i0]) / dt, "err": err}

## Reads a baked attack clip and follows the hand bone through it, without playing it.
func _build_swing(file: String, speed: float) -> Swing:
	var path := "res://animations/item_anims/%s.res" % file
	if _anim == null or _skel == null or _hand_bone < 0 or not ResourceLoader.exists(path):
		return null
	var anim := load(path) as Animation
	if anim == null:
		return null
	if not _anim.has_animation_library(&"ritual"):
		_anim.add_animation_library(&"ritual", AnimationLibrary.new())
	var lib := _anim.get_animation_library(&"ritual")
	if not lib.has_animation(StringName(file)):
		lib.add_animation(StringName(file), anim)
	var sw := Swing.new()
	sw.clip = StringName("ritual/" + file)
	sw.speed = maxf(speed, 0.05)
	sw.length = anim.length
	# the bones from the root to the hand, and the tracks that move them
	var chain: Array[int] = []
	var b := _hand_bone
	while b >= 0:
		chain.push_front(b)
		b = _skel.get_bone_parent(b)
	var rot_track := {}
	var pos_track := {}
	for t in anim.get_track_count():
		var bone := _skel.find_bone(String(anim.track_get_path(t).get_concatenated_subnames()))
		if bone < 0:
			continue
		match anim.track_get_type(t):
			Animation.TYPE_ROTATION_3D: rot_track[bone] = t
			Animation.TYPE_POSITION_3D: pos_track[bone] = t
	var to_body := _visual.global_transform.affine_inverse() * _skel.global_transform
	var local := _mount.transform * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * cleaver_hand_scale), Vector3.ZERO)
	var n := int(anim.length * 60.0) + 1
	for i in n:
		var t := minf(float(i) / 60.0, anim.length)
		var xf := Transform3D.IDENTITY
		for bone in chain:
			var rest := _skel.get_bone_rest(bone)
			var p := rest.origin
			var q := rest.basis.get_rotation_quaternion()
			if rot_track.has(bone):
				q = anim.rotation_track_interpolate(rot_track[bone], t)
			if pos_track.has(bone):
				p = anim.position_track_interpolate(pos_track[bone], t)
			xf = xf * Transform3D(Basis(q).scaled(rest.basis.get_scale()), p)
		sw.times.append(t)
		sw.pts.append(to_body * xf * local * blade_point)
	# the stroke: the run of samples round the fastest one where the blade is still moving fast
	var fastest := 0.0
	for i in range(1, n):
		var v := sw.pts[i].distance_to(sw.pts[i - 1])
		if v > fastest:
			fastest = v
			sw.peak = i
	sw.lo = sw.peak
	sw.hi = sw.peak
	while sw.lo > 1 and sw.pts[sw.lo - 1].distance_to(sw.pts[sw.lo - 2]) > fastest * 0.3:
		sw.lo -= 1
	while sw.hi < n - 1 and sw.pts[sw.hi + 1].distance_to(sw.pts[sw.hi]) > fastest * 0.3:
		sw.hi += 1
	sw.lo = maxi(sw.lo - 1, 0)
	return sw

# ---------------------------------------------------------------------------------------------------- set-up

func setup(the_car: Node3D, the_hall: Chamber, the_gore: Gore, the_audio: RitualAudio) -> void:
	car = the_car
	hall = the_hall
	gore = the_gore
	audio = the_audio
	player = car.get("player") as CharacterBody3D
	_rng.seed = 7331
	_cam = Camera3D.new()
	_cam.name = "RiteCamera"
	_cam.fov = camera_fov
	_cam.near = 0.06
	_cam.far = 220.0
	add_child(_cam)
	_voice = AudioStreamPlayer.new()
	_voice.name = "CreatureVoice"
	_voice.bus = _bus()
	add_child(_voice)
	_trail_mesh = ImmediateMesh.new()
	_trail = MeshInstance3D.new()
	_trail.name = "BladeTrail"
	_trail.mesh = _trail_mesh
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	tm.vertex_color_use_as_albedo = true
	tm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_trail.material_override = tm
	add_child(_trail)
	_stream_mat = ShaderMaterial.new()
	_stream_mat.shader = load(SH + "essence_stream.gdshader")
	gore.chunk_landed.connect(_on_chunk_landed)

func _bus() -> StringName:
	return &"SFX" if AudioServer.get_bus_index("SFX") != -1 else &"Master"

func _sfx(sound: String, db: float = 0.0, pitch_spread: float = 0.06) -> void:
	var s := audio.stream(sound) if audio != null else null
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = _bus()
	p.volume_db = db
	p.pitch_scale = 1.0 + _rng.randf_range(-pitch_spread, pitch_spread)
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func _say(sound: String, db: float = 0.0) -> void:
	var s := audio.stream(sound) if audio != null else null
	if s == null:
		return
	_voice.stream = s
	_voice.volume_db = db
	_voice.pitch_scale = 1.0 + _rng.randf_range(-0.03, 0.03)
	_voice.play()

func _on_chunk_landed(_pos: Vector3, speed: float) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_drop_msec < 90:
		return
	_last_drop_msec = now
	_sfx("drop_%d" % _rng.randi_range(0, 2), blood_db + clampf(speed * 1.5 - 8.0, -10.0, 3.0), 0.12)

func _wait(seconds: float) -> void:
	if seconds > 0.0:
		await create_tween().tween_interval(seconds).finished

func _fade(alpha: float, seconds: float) -> void:
	var rect := car.get("entry_flash") as ColorRect
	if rect == null:
		return
	var tw := create_tween()
	tw.tween_property(rect, "color", Color(0.02, 0.0, 0.0, alpha), seconds)
	await tw.finished

static func _dir(theta: float) -> Vector3:
	return Vector3(sin(theta), 0.0, cos(theta)) # 0 = south (the nave), a quarter turn = east

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

# ---------------------------------------------------------------------------------------------------- the rite

## The slash button, passed on by the car while the rite runs.
func press() -> void:
	if _awaiting:
		_clicked = true

func is_waiting() -> bool:
	return _awaiting

## Starts the rite on `the_creature` (one of the car's creatures; `others` stay where they are and watch).
func begin(the_creature: Node3D, others: Array) -> void:
	if active or the_creature == null:
		return
	active = true
	creature = the_creature
	pals = others
	kind = str(creature.get("kind"))
	_rig = creature.get("rig") as Node3D
	steps = CutPlan.steps_for(creature)
	cuts_done = 0
	_run()

func _run() -> void:
	player.call("set_controls_enabled", false, false)
	gore.ensure_ready()
	audio.build_voice(kind, steps.size(), 4000 + _rng.randi_range(0, 900))
	await _fade(1.0, 0.25)
	# what the dark hides: Space Nomad has taken the cleaver from the lectern and stands by it
	_arm_player()
	if hall.blade_rest != null:
		hall.blade_rest.visible = false
	var lectern := Chamber.ALTAR + Vector3(-3.5, Chamber.DAIS_TOP, 1.1)
	_place_player(lectern + Vector3(0.3, 0.02, 0.95), _flat(_c - lectern - Vector3(0.3, 0.0, 0.95)))
	var hud := car.get("health_hud") as CanvasLayer
	if hud != null:
		hud.visible = false
	_take_camera()
	# a camera on the steps looks back down the hall and watches it leave the others
	_climb_look = Vector3(0.0, 0.55 * float(creature.call("height")), 0.0)
	var side := -1.0 if creature.global_position.x >= 0.0 else 1.0
	_cam_cut_free(_step_eye(Vector3(approach_camera.x * side, approach_camera.y, approach_camera.z)), creature.global_position + _climb_look)
	hall.power_target = 0.14
	_fade(0.0, 0.4)
	await _ascend()
	await _bind()
	# onto the platform
	var plan := _plan(steps[0], NAN)
	_place_player(plan["stance"], plan["facing"])
	_stance_phi = atan2(plan["stance"].x - _c.x, plan["stance"].z - _c.z)
	_cam_cut_circle(plan["theta"], plan["cam_h"], plan["look"])
	gore.spatter_on(_visual)
	if _cleaver != null:
		gore.spatter_on(_cleaver)
	for i in steps.size():
		var step := steps[i]
		if i > 0:
			plan = _plan(step, _cam_theta_to)
			await _go_to(plan)
		_prompt(str(step["prompt"]))
		await _click()
		_prompt("")
		await _strike(i, step, plan)
		cut_made.emit(i, steps.size())
		if str(step["kind"]) != "head":
			await _wait(after_cut_pause)
	await _aftermath()
	finished.emit(kind)

## Hands the room back: the player's own weapon, camera and controls. Called by the car once the reward is given.
func release() -> void:
	_disarm_player()
	gore.screen_clear()
	var hud := car.get("health_hud") as CanvasLayer
	if hud != null:
		hud.visible = true
	_give_camera_back()
	if is_instance_valid(player):
		player.call("_play_clip", player.get("idle_anim"))
		player.call("set_controls_enabled", true, DisplayServer.get_name() != "headless")
	active = false

func _prompt(text: String) -> void:
	if text == "":
		car.call("_set_key_prompt", "")
		return
	var click := "RIGHT CLICK" if (Engine.has_meta("infinity_train_control_scheme") and str(Engine.get_meta("infinity_train_control_scheme")) == "click") else "LEFT CLICK"
	car.call("_set_key_prompt", "%s: %s" % [click, text])

func _click() -> void:
	_clicked = false
	_awaiting = true
	_whimper_at = _t + _rng.randf_range(1.6, 2.6)
	while not _clicked:
		await get_tree().process_frame
		if _t >= _whimper_at and not _dead:
			_whimper_at = _t + _rng.randf_range(2.4, 3.8)
			var w := "whimper_%d" % _rng.randi_range(0, 3)
			_say(w if audio.stream(w) != null else "whimper_0", scream_db - 3.0)
			_thrash = maxf(_thrash, 0.25)
	_awaiting = false

# ---------------------------------------------------------------------------------------------------- Space Nomad

func _arm_player() -> void:
	_visual = player.get("visual") as Node3D
	_anim = player.get("anim_player") as AnimationPlayer
	_mount = player.get("weapon_grip_mount") as Node3D
	_skel = _visual.find_child("Skeleton3D", true, false) as Skeleton3D if _visual != null else null
	if _mount == null or _skel == null:
		return
	var att := _mount.get_parent() as BoneAttachment3D
	_hand_bone = _skel.find_bone(att.bone_name) if att != null else -1
	_own_weapon = player.get("equipped_weapon_visual") as Node3D
	if _own_weapon != null:
		_own_weapon.visible = false
	_cleaver = Props.build_cleaver()
	_cleaver.scale = Vector3.ONE * cleaver_hand_scale
	_mount.add_child(_cleaver)
	_mount.visible = true
	# the game's own one-handed blade stance holds it
	_holds = player.get("_archetype_holds") as Node
	if _holds == null:
		_holds = HoldPoses.new()
		_holds.name = "WeaponHoldPoses"
		player.add_child(_holds)
		_holds.call("setup", player)
		player.set("_archetype_holds", _holds)
		_made_holds = true
	_prev_hold_id = str(_holds.get("weapon_id"))
	_prev_hold_model = _holds.get("_held")
	_holds.call("set_weapon", "cleaver", _cleaver)
	_chop = _build_swing(chop_clip, chop_speed)
	_slash = _build_swing(head_slash_clip, head_slash_speed)
	if _chop == null:
		_chop = _slash
	gore.exclude(player.get_rid())

func _disarm_player() -> void:
	if _holds != null and is_instance_valid(_holds):
		var model: Node3D = _prev_hold_model as Node3D if (_prev_hold_model != null and is_instance_valid(_prev_hold_model)) else null
		_holds.call("set_weapon", _prev_hold_id if model != null else "", model)
	if _cleaver != null and is_instance_valid(_cleaver):
		# left standing in the platform by the body
		var at := _c + _dir(_stance_phi + 0.75) * 1.05
		_cleaver.get_parent().remove_child(_cleaver)
		add_child(_cleaver)
		_cleaver.scale = Vector3.ONE
		_cleaver.global_transform = Transform3D(Basis(Vector3.UP, _stance_phi + 0.9) * Basis(Vector3.RIGHT, PI - 0.3), at + Vector3(0.0, 0.52, 0.0))
	if _own_weapon != null and is_instance_valid(_own_weapon):
		_own_weapon.visible = true
	if is_instance_valid(player):
		player.call("_set_weapon_visible", true)

func _place_player(pos: Vector3, facing: Vector3) -> void:
	player.global_position = pos
	player.velocity = Vector3.ZERO
	if _visual != null:
		_visual.rotation = Vector3(0.0, atan2(facing.x, facing.z), 0.0)
	player.call("_play_clip", player.get("idle_anim"))

## Runs round the creature to the next stance while the camera goes to its next place.
func _go_to(plan: Dictionary) -> void:
	var to: Vector3 = plan["stance"]
	var from := player.global_position
	var turn := absf(angle_difference(_cam_theta_to, float(plan["theta"])))
	if _cam_free or turn > deg_to_rad(80.0):
		_cam_cut_circle(plan["theta"], plan["cam_h"], plan["look"])
	else:
		_cam_theta_to = plan["theta"]
		_cam_h_to = plan["cam_h"]
		_cam_look_to = plan["look"]
	var r0 := _flat(from - _c).length()
	var r1 := _flat(to - _c).length()
	var p0 := atan2(from.x - _c.x, from.z - _c.z)
	var p1 := p0 + angle_difference(p0, atan2(to.x - _c.x, to.z - _c.z))
	var arc := absf(p1 - p0) * (r0 + r1) * 0.5 + absf(r1 - r0)
	if arc > 0.3:
		_walk = {"r0": r0, "r1": r1, "p0": p0, "p1": p1, "t": 0.0, "dur": maxf(arc / maxf(move_speed, 0.5), 0.28),
			"bulge": maxf(stance_max_radius - 0.1 - maxf(r0, r1), 0.0) * clampf(absf(p1 - p0), 0.0, 1.0)}
		player.call("_play_clip", player.get("sprint_anim"))
		while not _walk.is_empty():
			await get_tree().process_frame
	_place_player(to, plan["facing"])
	_stance_phi = atan2(to.x - _c.x, to.z - _c.z)
	await _wait(0.12)

func _step_walk(delta: float) -> void:
	if _walk.is_empty():
		return
	var t: float = minf(float(_walk["t"]) + delta / float(_walk["dur"]), 1.0)
	_walk["t"] = t
	var u := smoothstep(0.0, 1.0, t)
	var r := lerpf(_walk["r0"], _walk["r1"], u) + float(_walk["bulge"]) * sin(PI * u)
	var phi := lerpf(_walk["p0"], _walk["p1"], u)
	var pos := _c + _dir(phi) * r + Vector3(0.0, 0.02, 0.0)
	var step := pos - player.global_position
	player.global_position = pos
	if _flat(step).length() > 0.0005 and _visual != null:
		_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(step.x, step.z), minf(delta * 14.0, 1.0))
	if t >= 1.0:
		_walk = {}

# ---------------------------------------------------------------------------------------------------- where to stand

## Works out one cut: the clip, the moment in it, where Space Nomad stands and faces so the blade meets the cut, and
## where the camera sits. `prev_theta` = the camera's place for the cut before (NAN for the first).
func _plan(step: Dictionary, prev_theta: float) -> Dictionary:
	var target: Vector3 = _rig.global_transform * CutPlan.target_of(creature, step)
	var pieces := CutPlan.pieces_for(creature, step)
	var normal := Vector3.UP
	if not pieces.is_empty():
		var part := (pieces[0] as Dictionary)["part"] as Node3D
		normal = (part.global_transform.basis * ((pieces[0] as Dictionary)["plane"] as Plane).normal).normalized()
	var th := _flat(target)
	var ch := _flat(_c)
	var out := th - ch
	var out_n := out.normalized() if out.length() > 0.12 else Vector3.ZERO
	var step_kind := str(step["kind"])
	# the ways Space Nomad may face
	var facings: Array[Vector3] = []
	var nh := _flat(normal)
	if step_kind == "head":
		for deg: float in [70.0, -70.0, 95.0, -95.0, 120.0, -120.0, 45.0, -45.0]:
			facings.append(-_dir(deg_to_rad(deg)))
	elif step_kind == "limb" and nh.length() > 0.4:
		# across the limb, from either side
		var side := nh.normalized().cross(Vector3.UP)
		for deg: float in [0.0, 20.0, -20.0]:
			facings.append(side.rotated(Vector3.UP, deg_to_rad(deg)))
			facings.append(-side.rotated(Vector3.UP, deg_to_rad(deg)))
	else:
		# a leg, or a limb that hangs straight down: from outside, facing in
		var o := out_n if out_n != Vector3.ZERO else Vector3(float(step.get("side", 1)), 0.0, 0.35).normalized()
		for deg: float in [0.0, 30.0, -30.0, 55.0, -55.0]:
			facings.append(-o.rotated(Vector3.UP, deg_to_rad(deg)))
	var swings: Array[Swing] = []
	if step_kind == "head" and _slash != null:
		swings.append(_slash)
	if _chop != null:
		swings.append(_chop)
	if swings.is_empty(): # no attack clip on this rig: a plain downward stroke, so the rite can still be finished
		var plain := Swing.new()
		plain.times = PackedFloat32Array([0.0, 0.3])
		plain.pts = PackedVector3Array([Vector3(-0.3, 1.9, 0.5), Vector3(0.1, 0.3, 1.1)])
		plain.hi = 1
		plain.peak = 1
		swings.append(plain)
	var h := target.y - _c.y
	var best := {}
	var best_score := -1.0e9
	for relax in 2:
		for si in swings.size():
			var sw := swings[si]
			var sol := sw.solve(h)
			var miss := float(sol["err"])
			if miss > 0.12 and si < swings.size() - 1:
				continue # this stroke does not come down to it; the next one does
			var p: Vector3 = sol["p"]
			for f: Vector3 in facings:
				var turned := Basis(Vector3.UP, atan2(f.x, f.z))
				var stance := th - turned * Vector3(p.x, 0.0, p.z)
				var r := (stance - ch).length()
				if r > stance_max_radius + 0.12 * float(relax) or r < stance_min_clear - 0.25 * float(relax):
					continue
				# the arm must not reach through the body
				var seg := th - stance
				var u := clampf((ch - stance).dot(seg) / maxf(seg.length_squared(), 0.0001), 0.0, 1.0)
				if relax == 0 and out.length() > 0.2 and (stance + seg * u - ch).length() < 0.3 * creature_scale:
					continue
				var cam := _camera_for(th, stance, prev_theta, f)
				var score: float = float(cam[1]) - miss * 6.0 - float(si) * 0.4
				if out_n != Vector3.ZERO:
					score += 0.5 * (stance - th).normalized().dot(out_n)
				if score > best_score:
					best_score = score
					best = {"swing": sw, "sol": sol, "stance": Vector3(stance.x, _c.y + 0.02, stance.z), "facing": f, "theta": cam[0], "target": target, "normal": normal}
		if not best.is_empty():
			break
	if best.is_empty(): # nothing fits (should not happen): stand outside the cut and face it
		var o2 := out_n if out_n != Vector3.ZERO else _dir(0.6)
		var sw2: Swing = swings[swings.size() - 1]
		var sol2 := sw2.solve(h)
		var st := ch + o2 * clampf(out.length() + (sol2["p"] as Vector3).z, stance_min_clear, stance_max_radius)
		var cam2 := _camera_for(th, st, prev_theta, -o2)
		best = {"swing": sw2, "sol": sol2, "stance": Vector3(st.x, _c.y + 0.02, st.z), "facing": -o2, "theta": cam2[0], "target": target, "normal": normal}
	var mid := (_flat(best["stance"]) + ch) * 0.5
	var look := th.lerp(mid, 0.45)
	look.y = _c.y + clampf(0.5 + 0.4 * h, 0.55, 1.2)
	best["look"] = look
	best["cam_h"] = camera_height - (0.25 if h < 0.5 else 0.0)
	return best

## The best place on the camera's circle for a cut at `th` made from `stance`, facing `facing`. Returns [angle, score].
func _camera_for(th: Vector3, stance: Vector3, prev_theta: float, facing: Vector3) -> Array:
	var ch := _flat(_c)
	var toward_player := (stance - th).normalized()
	var blade_side := Vector3(-facing.z, 0.0, facing.x).normalized() # Space Nomad's right, where the cleaver is
	var out := th - ch
	var look := th.lerp((stance + ch) * 0.5, 0.45)
	var best_theta := 0.0
	var best := -1.0e9
	for i in 60:
		var theta := TAU * float(i) / 60.0
		var pos := ch + _dir(theta) * camera_radius
		var d := (pos - look).normalized()
		var score := 0.0
		var behind := d.dot(toward_player)
		if behind > 0.3: # Space Nomad's back would hide the cut
			score -= (behind - 0.3) * 9.0
		score += (1.0 - absf(behind)) * 1.0
		score += d.dot(blade_side) * 0.8 # the blade arm toward the lens, not behind the body
		if out.length() > 0.12: # the cut on the camera's side of the body
			score += clampf(d.dot(out.normalized()), -1.0, 0.75) * 1.6
		score += d.z * 0.9 # the idol behind it all
		var near_player := (pos - stance).length()
		if near_player < 1.5:
			score -= (1.5 - near_player) * 4.0
		var near_cut := (pos - th).length()
		if near_cut < 1.7:
			score -= (1.7 - near_cut) * 3.0
		# a binding chain would cross the lens next to a pylon
		var off := absf(angle_difference(fposmod(theta, PI * 0.5), PI * 0.25))
		if off < deg_to_rad(13.0):
			score -= 1.5
		if not is_nan(prev_theta):
			score -= absf(angle_difference(theta, prev_theta)) * 0.12
		if score > best:
			best = score
			best_theta = theta
	return [best_theta, best]

# ---------------------------------------------------------------------------------------------------- the cut

func _strike(index: int, step: Dictionary, plan: Dictionary) -> void:
	var sw: Swing = plan["swing"]
	var sol: Dictionary = plan["sol"]
	var hit_at: float = sol["t"]
	var is_head := str(step["kind"]) == "head"
	var dur := float(player.call("play_action_clip", sw.clip, sw.speed))
	if dur <= 0.0: # no clip on this rig: the cut still happens
		await _wait(0.3)
	else:
		_trail_on = true
		creature.call("crouch", 0.2) # it sees it coming
		var guard := 0.0
		while _anim.current_animation == sw.clip and _anim.current_animation_position < hit_at and guard < 4.0:
			await get_tree().process_frame
			guard += get_process_delta_time()
	var swing_dir := (Basis(Vector3.UP, _visual.rotation.y) * (sol["v"] as Vector3)).normalized() if _visual != null else Vector3.DOWN
	if swing_dir.length() < 0.5:
		swing_dir = Vector3.DOWN
	_impact(index, step, plan, swing_dir)
	if is_head:
		return
	await _wait(0.16)
	_trail_on = false
	await _wait(0.36)
	if _anim != null and _anim.current_animation == sw.clip:
		player.call("_play_clip", player.get("idle_anim"))

func _impact(index: int, step: Dictionary, plan: Dictionary, swing_dir: Vector3) -> void:
	var total := steps.size()
	var is_head := str(step["kind"]) == "head"
	var is_leg := str(step["kind"]) == "leg"
	var progress := float(index + 1) / float(total)
	var res: Dictionary = gore.sever(creature, CutPlan.pieces_for(creature, step), str(step["id"]).capitalize().replace(" ", ""))
	var pos: Vector3 = res.get("pos", plan["target"])
	var normal: Vector3 = res.get("normal", plan["normal"])
	var radius: float = res.get("radius", 0.1)
	var flat_swing := _flat(swing_dir)
	var away := _flat(normal)
	if away.length() < 0.3:
		away = _flat(pos - _c)
	away = away.normalized() if away.length() > 0.05 else _dir(_rng.randf() * TAU)
	var size := clampf(radius / 0.12, 0.7, 1.7)
	# the part comes away
	if res.has("chunk"):
		var chunk: Gore.Chunk = res["chunk"]
		var vel := flat_swing * 1.5 + normal * 2.0 + Vector3(0.0, 2.6, 0.0)
		if is_leg:
			vel = away * 1.9 + flat_swing * 0.8 + Vector3(0.0, 1.3, 0.0)
		elif is_head:
			vel = flat_swing * 2.7 + _dir(_cam_theta) * 0.9 + Vector3(0.0, 3.4, 0.0)
		vel += Vector3(_rng.randf_range(-0.4, 0.4), 0.0, _rng.randf_range(-0.4, 0.4))
		if not is_head: # across the picture, not into the lens
			var lens := _flat(_cam.global_position - pos).normalized()
			var at_lens := vel.dot(lens)
			if at_lens > 0.0:
				var across := lens.cross(Vector3.UP)
				vel += -lens * at_lens * 0.85 + across * at_lens * (0.7 if across.dot(vel) >= 0.0 else -0.7)
		gore.launch(chunk, vel, _rng.randf_range(6.0, 10.0) * (1.0 if _rng.randf() < 0.5 else -1.0))
		var cs := gore.soak(chunk.node, chunk.node, creature_tint)
		gore.add_wound(cs, pos, radius * 1.2 + 0.02, 0.0, 0.01)
		cs.spatter_to = 0.3
	# blood
	var spray_dir := (swing_dir * 0.8 + normal * 0.7 + Vector3(0.0, 0.25, 0.0)).normalized()
	gore.burst(pos, spray_dir, int(float(burst_drops) * size), Vector2(2.4, 7.6), 36.0, 1.0)
	gore.burst(pos, (normal + Vector3(0.0, 0.5, 0.0)).normalized(), int(float(burst_drops) * 0.45 * size), Vector2(1.0, 4.2), 62.0, 1.15)
	gore.puff(pos, spray_dir)
	gore.spray(pos, spray_dir, spray_rays, 38.0, 9.5)
	gore.spray(pos, (away + Vector3(0.0, 0.1, 0.0)).normalized(), spray_rays / 2, 55.0, 7.0)
	var rig_inv := _rig.global_transform.affine_inverse()
	var jet_dir := (rig_inv.basis * (normal if not is_leg else (away + Vector3(0.0, -0.4, 0.0)))).normalized()
	if is_head:
		gore.jet(_rig, rig_inv * pos, jet_dir, head_fountain_seconds, jet_rate * 1.7, jet_speed * 1.45, 13.0, 12.0)
	else:
		gore.jet(_rig, rig_inv * pos, jet_dir, jet_seconds, jet_rate * size, jet_speed, 9.0, 9.0)
	gore.add_wound(_soak, pos, radius * 1.25 + 0.03, _rng.randf_range(0.45, 0.95), radius * _rng.randf_range(0.7, 1.2))
	_soak.spatter_to = minf(0.2 + 0.6 * progress, 0.8)
	gore.pool(Vector3(_c.x + away.x * 0.45, _c.y, _c.z + away.z * 0.45), 0.45 + 0.12 * float(index))
	var rim := atan2(away.x, away.z)
	gore.rim_drip(rim + _rng.randf_range(-0.3, 0.3))
	gore.rim_drip(rim + _rng.randf_range(-0.9, 0.9))
	gore.butcher_amount(0.25 + 0.75 * progress)
	var to_cam := (_cam.global_position - pos).normalized()
	gore.screen_hit(0.55 + maxf(spray_dir.dot(to_cam), 0.0) * 1.1 + (0.6 if is_head else 0.0))
	hall.set_blood(progress * 0.85)
	hall.power_target = 0.14 + 0.62 * progress
	hall.bpm = 46.0 + 62.0 * progress
	# sound
	var inside: Array = CutPlan.inside(kind)
	_sfx(("chop_bone_%d" if float(inside[0]) > 0.5 else "chop_flesh_%d") % _rng.randi_range(0, 2), chop_db)
	_sfx("squelch_%d" % _rng.randi_range(0, 2), blood_db)
	_sfx("spurt_%d" % _rng.randi_range(0, 1), blood_db - 1.0)
	# the creature
	creature.call("flinch", Color(1.0, 0.12, 0.08))
	_thrash = 1.0
	_thrash_seed = _rng.randf() * 20.0
	_chain_strain = 1.0
	_shake = 1.0
	_punch = 1.0
	_drop_nonflesh(step)
	_forget_lost_wobbles()
	for pal in pals:
		if is_instance_valid(pal):
			(pal as Node3D).call("crouch", 0.12)
	cuts_done = index + 1
	if is_head:
		_dead = true
		_say("death", scream_db)
		return
	_say("scream_%d" % mini(index, maxi(total - 2, 0)), scream_db)
	if is_leg:
		if bool(step.get("last_leg", false)):
			_lean_to = Vector2(0.03, 0.0)
			_drop_to = CutPlan.leg_drop(kind) * creature_scale
			if _drop_to > 0.01:
				_land_on_stumps()
		else:
			var side := float(step.get("side", 0))
			_lean_to = Vector2(0.14 * float(step.get("front", 0)), -side * 0.2)

## The body comes down on what is left of its legs.
func _land_on_stumps() -> void:
	await _wait(0.2)
	_sfx("thud", chop_db + 2.0)
	_shake = maxf(_shake, 0.7)
	for i in 10:
		var a := TAU * float(i) / 10.0 + _rng.randf() * 0.4
		gore.burst(_c + _dir(a) * 0.3 + Vector3(0.0, 0.05, 0.0), (_dir(a) + Vector3(0.0, 0.35, 0.0)).normalized(), 7, Vector2(1.5, 4.0), 30.0, 1.1)
	gore.pool(_c, 1.0)

## Things it wore or carried that are not part of it: they fall when what held them is gone.
func _drop_nonflesh(step: Dictionary) -> void:
	var parts: Dictionary = creature.get("parts")
	if str(step.get("part", "")).begins_with("Arm") and parts.has("Snack"):
		var snack := parts["Snack"] as Node3D
		if snack != null and is_instance_valid(snack) and creature.is_ancestor_of(snack):
			var ch := gore.loose_part(creature, snack, "Snack")
			if ch != null:
				gore.launch(ch, Vector3(_rng.randf_range(-0.5, 0.5), 1.6, 1.3), 5.0, false)

## The creature's own idle sway keeps turning the parts it was built with. Parts that now lie on the floor are let go.
func _forget_lost_wobbles() -> void:
	var wob: Array = creature.get("_wob")
	for i in range(wob.size() - 1, -1, -1):
		var n := (wob[i] as Array)[0] as Node
		if n == null or not is_instance_valid(n) or not creature.is_ancestor_of(n):
			wob.remove_at(i)

# ---------------------------------------------------------------------------------------------------- getting on the platform

## Where a camera given as (east of the altar, height above its step, south of the altar) stands.
func _step_eye(v: Vector3) -> Vector3:
	var x := _c.x + v.x
	var z := _c.z + v.z
	return Vector3(x, Chamber.ground_y(x, z) + v.y, z)

## The creature leaves the others and climbs to the platform by itself.
func _ascend() -> void:
	creature.call("set_ambient", creature_tint)
	var from := creature.global_position
	var sgn := 1.0 if from.x >= 0.0 else -1.0
	var foot := Vector3(sgn * minf(absf(from.x), 0.9), 0.0, _c.z + float(Chamber.DAIS[0][0]) + 0.9)
	var path: Array[Vector3] = [from]
	var foot_at := -1
	if from.z > foot.z + 0.5:
		if absf(from.x) > 2.6 and from.z > foot.z + 1.5:
			# out of its wing into the middle of the hall, round the back of whoever stands between
			path.append(Vector3(sgn * 2.3, 0.0, from.z + (1.1 if absf(from.x) > 5.6 else 0.0)))
		path.append(foot)
		foot_at = path.size() - 1
	else: # it was already at the steps
		_cam_cut_free(_step_eye(Vector3(climb_camera.x * -sgn, climb_camera.y, climb_camera.z)), from + _climb_look)
	path.append_array([Vector3(0.0, 0.0, _c.z + 4.9), Vector3(0.0, 0.0, _c.z + 1.6), Vector3(0.0, 0.0, _c.z)])
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var hops := maxi(int(ceil(_flat(b - a).length() / maxf(hop_length, 0.3))), 1)
		for hp in hops:
			var p0 := a.lerp(b, float(hp) / float(hops))
			var p1 := a.lerp(b, float(hp + 1) / float(hops))
			p0.y = Chamber.ground_y(p0.x, p0.z)
			p1.y = Chamber.ground_y(p1.x, p1.z)
			var d := _flat(p1 - p0)
			var yaw := atan2(d.x, d.z)
			creature.call("hop", 0.3 + 0.5 * maxf(p1.y - p0.y, 0.0), hop_time)
			var tw := create_tween()
			tw.set_parallel(true)
			var step_to := func(u: float) -> void:
				creature.global_position = p0.lerp(p1, smoothstep(0.15, 0.85, u))
				_cam_look_to = p0.lerp(p1, u) + _climb_look # (not the hop itself: the camera does not bob)
			tw.tween_method(step_to, 0.0, 1.0, hop_time)
			tw.tween_method(func(u: float) -> void: creature.rotation.y = lerp_angle(creature.rotation.y, yaw, u), 0.0, 1.0, hop_time * 0.6)
			await tw.finished
		if i == foot_at: # at the foot of the steps: the second camera takes over for the climb
			_cam_cut_free(_step_eye(Vector3(climb_camera.x * -sgn, climb_camera.y, climb_camera.z)), creature.global_position + _climb_look)
	creature.global_position = _c
	var turn := create_tween()
	turn.tween_method(func(u: float) -> void: creature.rotation.y = lerp_angle(creature.rotation.y, 0.0, u), 0.0, 1.0, 0.35)
	await turn.finished
	creature.rotation.y = 0.0
	_on_platform = true

## Four chains of red light fly from the pylons and take hold of it.
func _bind() -> void:
	_cam_cut_circle(deg_to_rad(9.0), camera_height - 0.1, _c + Vector3(0.0, 0.5 * float(creature.call("height")), 0.0))
	var inside: Array = CutPlan.inside(kind)
	gore.set_flesh(creature, inside[0], inside[1], creature_tint)
	_soak = gore.soak(creature, _rig, creature_tint)
	await _wait(0.35)
	_build_chains()
	_sfx("bind", -2.0)
	var tw := create_tween()
	tw.tween_property(self, "_chain_reach", 1.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	_sfx("bind", 0.0, 0.2)
	_chain_strain = 1.0
	_chain_sag = 0.02
	_shake = 0.6
	_thrash = 0.8
	creature.call("flinch", Color(1.0, 0.25, 0.2))
	creature.call("set_charge", true)
	creature.set("_blink_at", 1.0e9) # it does not close its eyes again
	var eyes := (creature.get("parts") as Dictionary).get("Eyes") as Node3D
	if eyes != null:
		eyes.scale = Vector3(1.2, 1.0, 1.2)
	_say("whimper_0", scream_db - 2.0)
	hall.power_target = 0.2
	hall.bpm = 52.0
	# what floats round it goes out
	var parts: Dictionary = creature.get("parts")
	for extra: String in ["Bubbles", "Wisps"]:
		var n := parts.get(extra) as Node3D
		if n != null:
			var out := create_tween()
			out.tween_property(n, "scale", n.scale * 1.35, 0.12)
			out.tween_property(n, "scale", Vector3.ONE * 0.01, 0.3)
			out.tween_callback(n.hide)
	for pal in pals:
		if is_instance_valid(pal):
			(pal as Node3D).call("set_charge", true)
			(pal as Node3D).call("flinch", Color(1.0, 0.4, 0.3))
	await _wait(1.1)

# ---------------------------------------------------------------------------------------------------- chains

func _build_chains() -> void:
	var link := TorusMesh.new()
	link.inner_radius = 0.03
	link.outer_radius = 0.055
	link.rings = 14
	link.ring_segments = 6
	var h := float(Creature.info(kind)["height"])
	var holds: Array[Vector3] = [Vector3(0.17, h * 0.52, 0.12), Vector3(0.17, h * 0.52, -0.12), Vector3(-0.17, h * 0.52, -0.12), Vector3(-0.17, h * 0.52, 0.12)]
	for i in hall.post_tops.size():
		var from: Vector3 = hall.post_tops[i]
		# each pylon takes the corner of the body nearest to it
		var hold := holds[0]
		var best := 1.0e9
		for hd in holds:
			var d := (creature.global_transform * hd).distance_to(from)
			if d < best:
				best = d
				hold = hd
		var count := clampi(int(ceil(best / 0.125)), 8, 44)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = link
		mm.instance_count = count
		for k in count:
			mm.set_instance_custom_data(k, Color((float(k) + 0.5) / float(count), 0.0, 0.0, 0.0))
		var node := MultiMeshInstance3D.new()
		node.name = "BindingChain%d" % i
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-8.0, -1.0, -8.0) + Chamber.ALTAR, Vector3(16.0, 8.0, 16.0))
		var mat := ShaderMaterial.new()
		mat.shader = load(SH + "spectral_chain.gdshader")
		node.material_override = mat
		add_child(node)
		_chains.append({"mm": mm, "mat": mat, "from": from, "hold": hold, "seed": _rng.randf() * 10.0})
	_step_chains()

func _step_chains() -> void:
	if _chains.is_empty() or not is_instance_valid(creature):
		return
	for c: Dictionary in _chains:
		var mm := c["mm"] as MultiMesh
		var mat := c["mat"] as ShaderMaterial
		mat.set_shader_parameter("reach", _chain_reach)
		mat.set_shader_parameter("fade", _chain_fade)
		mat.set_shader_parameter("strain", _chain_strain)
		var a: Vector3 = c["from"]
		var b: Vector3 = creature.global_transform * (c["hold"] as Vector3)
		var along := (b - a)
		var side := along.cross(Vector3.UP).normalized()
		var count := mm.instance_count
		var sd: float = c["seed"]
		var prev := a
		for k in count + 1:
			var u := float(k) / float(count)
			var p := a + along * u
			p.y -= _chain_sag * 4.0 * u * (1.0 - u)
			p += side * sin(u * 9.0 + _t * 31.0 + sd) * 0.022 * _chain_strain * sin(PI * u)
			if k > 0:
				var z := (p - prev).normalized()
				var x := z.cross(Vector3.UP).normalized()
				var y := z.cross(x)
				var b3 := Basis(x, y, z * 1.7) if k % 2 == 0 else Basis(y, -x, z * 1.7)
				mm.set_instance_transform(k - 1, Transform3D(b3, (p + prev) * 0.5))
			prev = p

# ---------------------------------------------------------------------------------------------------- camera

func _take_camera() -> void:
	if _cam_on:
		return
	_prev_camera = get_viewport().get_camera_3d()
	_cam.make_current()
	_cam_on = true

func _give_camera_back() -> void:
	if not _cam_on:
		return
	_cam_on = false
	var pc := player.get("player_camera") as Camera3D if is_instance_valid(player) else null
	if pc != null:
		pc.make_current()
	elif _prev_camera != null and is_instance_valid(_prev_camera):
		_prev_camera.make_current()

func _cam_cut_free(pos: Vector3, look: Vector3) -> void:
	_cam_free = true
	_cam_pos = pos
	_cam_look = look
	_cam_look_to = look

func _cam_cut_circle(theta: float, height: float, look: Vector3) -> void:
	_cam_free = false
	_cam_theta = theta
	_cam_theta_to = theta
	_cam_h = height
	_cam_h_to = height
	_cam_look = look
	_cam_look_to = look

func _step_camera(delta: float) -> void:
	if not _cam_on:
		return
	var k := 1.0 - exp(-camera_ease * delta)
	_cam_look = _cam_look.lerp(_cam_look_to, k)
	if not _cam_free:
		_cam_theta = lerp_angle(_cam_theta, _cam_theta_to, k)
		_cam_h = lerpf(_cam_h, _cam_h_to, k)
		_cam_pos = _flat(_c) + _dir(_cam_theta) * _cam_r + Vector3(0.0, _c.y + _cam_h, 0.0)
	_shake = maxf(_shake - delta * 3.2, 0.0)
	_punch = maxf(_punch - delta * 5.0, 0.0)
	var s := _shake * _shake * camera_shake
	var jolt := Vector3(sin(_t * 71.0), sin(_t * 83.0 + 1.3), sin(_t * 59.0 + 2.1)) * s
	_cam.global_position = _cam_pos + jolt
	_cam.look_at(_cam_look + jolt * 0.4, Vector3.UP)
	_cam.fov = camera_fov - 3.5 * _punch

# ---------------------------------------------------------------------------------------------------- after the last cut

func _aftermath() -> void:
	_prompt("")
	hall.set_blood(1.05)
	hall.power_target = 0.8
	hall.bpm = 120.0
	# the chains let go; what is left stands a moment, then goes down
	_chain_sag = 0.3
	var let_go := create_tween()
	let_go.tween_interval(0.5)
	let_go.tween_property(self, "_chain_fade", 0.0, 1.1)
	creature.call("set_charge", false)
	var still := create_tween()
	still.tween_property(creature, "idle_sway", 0.0, 0.7)
	still.tween_callback(_go_still)
	for i in 6:
		gore.rim_drip(TAU * float(i) / 6.0 + _rng.randf() * 0.5)
	gore.pool(_c, 1.7)
	await _wait(0.45)
	_trail_on = false
	await _wait(0.75)
	if _anim != null and String(_anim.current_animation).begins_with("ritual/"):
		player.call("_play_clip", player.get("idle_anim"))
	_begin_slump()
	await _wait(1.9)
	for c: Dictionary in _chains:
		((c["mm"] as MultiMesh)).visible_instance_count = 0
	# the idol drinks
	_cam_cut_free(_c + Vector3(0.4, 1.0, 5.5), Vector3(0.0, 6.7, hall.heart_pos.z))
	gore.screen_clear()
	for i in 9:
		var from := _c + Vector3(_rng.randf_range(-0.9, 0.9), _rng.randf_range(0.1, 0.7), _rng.randf_range(-0.7, 0.7))
		_stream(from, hall.heart_pos, 1.5 + 0.1 * float(i), _rng.randf_range(0.09, 0.15), 0.12 * float(i))
	await _wait(1.9)
	hall.power_target = 1.0
	_shake = 0.8
	_sfx("boon", 0.0, 0.0)
	await _wait(1.4)
	# and pays: one stream comes back for the butcher
	var chest := player.global_position + Vector3(0.0, 1.25, 0.0)
	var front := _flat(chest - _c).normalized() if _flat(chest - _c).length() > 0.2 else _dir(0.0)
	var seat := chest + front * 2.6
	for turn: float in [0.5, -0.5, 0.95, -0.95, 0.0, 1.4, -1.4]:
		seat = chest + front.rotated(Vector3.UP, turn) * 2.6
		if _clear_view(seat, chest):
			break
	_cam_cut_free(seat + Vector3(0.0, -0.2, 0.0), chest + Vector3(0.0, 0.15, 0.0))
	if _visual != null:
		var face := _flat(_cam_pos - chest)
		_visual.rotation.y = atan2(face.x, face.z)
	_stream(hall.heart_pos, chest, 1.1, 0.17, 0.0)
	await _wait(1.05)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.16, 0.08)
	glow.light_energy = 0.0
	glow.omni_range = 5.0
	add_child(glow)
	glow.global_position = chest + front * 0.5
	var flare := create_tween()
	flare.tween_property(glow, "light_energy", 9.0, 0.12)
	flare.tween_property(glow, "light_energy", 0.0, 1.3)
	flare.tween_callback(glow.queue_free)
	_shake = 0.5
	hall.power_target = 0.55
	hall.bpm = 64.0
	await _wait(0.9)

## Its own idle animation stops for good, and the eyes in the head that lies on the floor fall half shut.
func _go_still() -> void:
	if not is_instance_valid(creature):
		return
	creature.set("animate", false)
	var eyes := (creature.get("parts") as Dictionary).get("Eyes") as Node3D
	if eyes != null and is_instance_valid(eyes):
		eyes.scale = Vector3(1.0, 0.14, 1.0)

## True when no pylon (or the lectern) stands between two points or right next to the first.
func _clear_view(from: Vector3, to: Vector3) -> bool:
	var posts: Array[Vector3] = [Chamber.ALTAR + Vector3(-3.5, 0.0, 1.1)]
	for i in 4:
		posts.append(Chamber.ALTAR + _dir(PI * 0.25 + PI * 0.5 * float(i)) * Chamber.POST_R)
	var a := _flat(from)
	var seg := _flat(to) - a
	for post in posts:
		var q := _flat(post)
		var u := clampf((q - a).dot(seg) / maxf(seg.length_squared(), 0.0001), 0.0, 1.0)
		if (a + seg * u - q).length() < 0.75:
			return false
	return true

## How the headless body goes down: tall ones fall on their front, the rest roll onto their side, soft ones sag.
func _begin_slump() -> void:
	var h := float(Creature.info(kind)["height"])
	var soft := float(CutPlan.inside(kind)[1]) > 0.5
	if soft or h < 1.06:
		_slump_axis = Vector3(0.3, 0.0, 1.0).normalized()
		_slump_angle = 0.42
		_slump_lift = 0.0
		var sag := create_tween()
		sag.tween_property(_rig, "scale", Vector3(1.14, 0.78, 1.14), 1.1).set_trans(Tween.TRANS_SINE)
	elif h >= 1.25:
		_slump_axis = Vector3.RIGHT
		_slump_angle = 1.42
		_slump_lift = 0.2 * creature_scale + _drop_to * 0.9
	else:
		_slump_axis = Vector3(0.25, 0.0, 1.0).normalized() * (1.0 if _rng.randf() < 0.5 else -1.0)
		_slump_angle = 1.3
		_slump_lift = 0.18 * creature_scale + _drop_to * 0.9
	_slump_to = 1.0

## A ribbon of light from `from` to `to`.
func _stream(from: Vector3, to: Vector3, seconds: float, width: float, delay: float) -> void:
	var mesh := ImmediateMesh.new()
	var node := MeshInstance3D.new()
	node.name = "Essence"
	node.mesh = mesh
	node.material_override = _stream_mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var mid := from.lerp(to, 0.45) + Vector3(_rng.randf_range(-2.4, 2.4), _rng.randf_range(1.0, 3.2), 0.0)
	_streams.append({"node": node, "mesh": mesh, "a": from, "b": mid, "c": to, "t": -delay, "dur": seconds, "w": width, "roll": _rng.randf() * TAU})

func _step_streams(delta: float) -> void:
	for i in range(_streams.size() - 1, -1, -1):
		var s: Dictionary = _streams[i]
		var t: float = float(s["t"]) + delta
		s["t"] = t
		var mesh := s["mesh"] as ImmediateMesh
		mesh.clear_surfaces()
		if t < 0.0:
			continue
		var head := t / float(s["dur"]) * 1.4
		if head >= 1.4:
			(s["node"] as Node).queue_free()
			_streams.remove_at(i)
			continue
		var tail := maxf(head - 0.4, 0.0)
		var top := minf(head, 1.0)
		if top - tail < 0.01:
			continue
		var a: Vector3 = s["a"]
		var b: Vector3 = s["b"]
		var c: Vector3 = s["c"]
		var segs := 26
		var sides := 5
		var rings: Array = []
		for k in segs + 1:
			var f := float(k) / float(segs)
			var u := lerpf(tail, top, f)
			var p := a.lerp(b, u).lerp(b.lerp(c, u), u)
			var u2 := minf(u + 0.01, 1.0)
			var tangent := (a.lerp(b, u2).lerp(b.lerp(c, u2), u2) - p)
			tangent = tangent.normalized() if tangent.length() > 0.00001 else (c - a).normalized()
			var x := tangent.cross(Vector3.UP)
			x = x.normalized() if x.length() > 0.01 else Vector3.RIGHT
			var y := tangent.cross(x)
			var w := float(s["w"]) * (0.35 + 0.65 * sin(PI * f)) * (1.0 + 0.3 * sin(f * 14.0 + _t * 9.0 + float(s["roll"])))
			var ring := PackedVector3Array()
			for j in sides:
				var ang := TAU * float(j) / float(sides) + float(s["roll"]) + f * 3.0
				ring.append(p + (x * cos(ang) + y * sin(ang)) * w)
			rings.append([p, ring, f])
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in segs:
			var r0: Array = rings[k]
			var r1: Array = rings[k + 1]
			for j in sides:
				var j2 := (j + 1) % sides
				var quad := [[r0, j], [r1, j], [r1, j2], [r0, j], [r1, j2], [r0, j2]]
				for q: Array in quad:
					var ring_row: Array = q[0]
					var pt: Vector3 = (ring_row[1] as PackedVector3Array)[q[1]]
					mesh.surface_set_normal((pt - (ring_row[0] as Vector3)).normalized())
					mesh.surface_set_uv(Vector2(ring_row[2], float(q[1]) / float(sides)))
					mesh.surface_set_color(Color(1, 1, 1, 1))
					mesh.surface_add_vertex(pt)
		mesh.surface_end()

# ---------------------------------------------------------------------------------------------------- frame

func _step_creature(delta: float) -> void:
	if not _on_platform or not is_instance_valid(creature):
		return
	_lean = _lean.lerp(_lean_to, 1.0 - exp(-7.0 * delta))
	_drop = move_toward(_drop, _drop_to, delta * 2.6)
	_thrash = maxf(_thrash - delta * (1.1 if not _dead else 2.4), 0.0)
	var was := _slump
	_slump = move_toward(_slump, _slump_to, delta * 1.15)
	if was < 0.8 and _slump >= 0.8: # what is left of it meets the stone
		_sfx("thud", chop_db)
		_shake = maxf(_shake, 0.6)
		var lying := _c + _slump_axis.cross(Vector3.UP) * (-0.5 if _slump_angle > 1.0 else 0.0)
		gore.burst(lying + Vector3(0.0, 0.1, 0.0), Vector3.UP, 30, Vector2(1.0, 3.6), 75.0, 1.2)
	var amp := thrash_angle * _thrash * _thrash
	var tx := sin(_t * 23.0 + _thrash_seed) * amp
	var tz := sin(_t * 19.0 + _thrash_seed * 1.7) * amp
	# it tips slowly, falls fast, and bounces once where it lands
	var fall := minf(pow(_slump / 0.8, 2.2), 1.0)
	var settle := _slump_angle * (fall - 0.06 * sin(clampf((_slump - 0.8) / 0.2, 0.0, 1.0) * PI))
	var b := Basis(Vector3.RIGHT, _lean.x + tx) * Basis(Vector3(0, 0, 1), _lean.y + tz)
	if _slump > 0.0:
		b = Basis(_slump_axis, settle) * b
	creature.global_transform = Transform3D(b.scaled(Vector3.ONE * creature_scale), _c + Vector3(0.0, -_drop + _slump_lift * fall, 0.0))

func _step_trail() -> void:
	if _cleaver == null or not is_instance_valid(_cleaver) or not _cleaver.is_inside_tree():
		return
	var now := _t
	if _trail_on:
		var xf := _cleaver.global_transform
		_trail_pts.append([xf * Vector3(-0.115, 0.27, 0.0), xf * Vector3(-0.085, 0.725, 0.0), now])
	while not _trail_pts.is_empty() and now - float((_trail_pts[0] as Array)[2]) > 0.15:
		_trail_pts.pop_front()
	_trail_mesh.clear_surfaces()
	if _trail_pts.size() < 2:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for row: Array in _trail_pts:
		var age := clampf((now - float(row[2])) / 0.15, 0.0, 1.0)
		var a := pow(1.0 - age, 1.6)
		_trail_mesh.surface_set_color(Color(1.0, 0.06, 0.03) * (0.5 * a))
		_trail_mesh.surface_add_vertex(row[0])
		_trail_mesh.surface_set_color(Color(1.0, 0.32, 0.14) * (1.5 * a))
		_trail_mesh.surface_add_vertex(row[1])
	_trail_mesh.surface_end()

func _process(delta: float) -> void:
	_t += delta
	if not active:
		return
	_chain_strain = maxf(_chain_strain - delta * 1.4, 0.0)
	_step_walk(delta)
	_step_creature(delta)
	_step_chains()
	_step_trail()
	_step_streams(delta)
	_step_camera(delta)
