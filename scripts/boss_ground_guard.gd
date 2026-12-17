extends Node
## boss_ground_guard (Dec 16): keeps a boss's body out of the floor and takes the pops out of its animation.
##
## Added as a child of a boss (see each boss's _make_fx). Every frame, after the AnimationPlayer has posed the
## skeleton, it measures the lowest bone against where the soles sit in the rest pose. When a clip (deep crouch,
## overhead smash, landing, slowed wind-up) pushes a foot or knee under the floor, the skeleton is raised by
## exactly that much, at once, so the foot simply stops on the floor; the lift eases back out so it never snaps.
## It only ever moves the Skeleton3D node, never the boss itself, so hit boxes, tracking and attack reach are
## unchanged.
##
## Bones do not all count the same (so a fist planted on the floor, or a coat tail, never floats the whole body):
##   feet / toes / knees   lift the body by whatever they need (up to max_lift_fraction)
##   arms, spine, head     lift it by upper_body_lift_fraction at most (a dive onto the forearms stays on the floor)
##   hands and fingers     lift it by hand_lift_fraction at most (grabs, scoops and pick-ups reach into the ground)
##   ignore_bone_words     never count (cloth, capes, tails, weapons)
## It also sets a floor under the AnimationPlayer's default blend time.

@export var ground_guard_enabled: bool = true
## Extra clearance kept between the lowest bone and the floor (metres, before boss scale).
@export var ground_clearance: float = 0.0
## How fast the lift follows a sinking limb (per second). 0 = at once: the foot stops dead on the floor.
@export var rise_speed: float = 0.0
## How fast the body settles back down once the limb is clear (per second; lower = softer).
@export var settle_speed: float = 7.0
## Largest lift, as a fraction of the rig's rest height (stops lying-down clips from floating).
@export_range(0.0, 0.6, 0.01) var max_lift_fraction: float = 0.3
## Most that arms, spine and head may lift the body (fraction of rest height).
@export_range(0.0, 0.3, 0.005) var upper_body_lift_fraction: float = 0.08
## Most that hands and fingers may lift the body (fraction of rest height). 0 = hands never lift it.
@export_range(0.0, 0.3, 0.005) var hand_lift_fraction: float = 0.03
## A knee joint sits inside the leg: keep it this far above the floor (fraction of rest height).
@export_range(0.0, 0.1, 0.005) var knee_radius_fraction: float = 0.02
## An ankle may drop to this share of its rest height before the heel counts as in the floor.
@export_range(0.0, 1.0, 0.05) var ankle_floor_share: float = 0.5
## Bones whose name holds one of these words never lift the body.
@export var ignore_bone_words: PackedStringArray = PackedStringArray(["skirt", "cloth", "cape", "coat", "tail", "hair", "wing", "weapon", "sword", "axe", "prop"])
## How fast a change of air_scale is taken up while he is in the air (per second); on the floor it is taken at once.
@export var air_scale_ease: float = 6.0
## Clips whose hips start away from the middle of the rig (root motion left in the file) are moved back onto the boss's
## own spot, so the body does not jump metres off it for the length of that clip and snap back afterwards.
@export var recenter_clip_roots: bool = true
## How far off-centre (x the hips' rest height) a clip may start before it is moved back.
@export var clip_root_offset_tolerance: float = 0.3
## Default cross-fade (seconds) given to the boss's AnimationPlayer when its own is shorter.
@export var default_blend_time: float = 0.25

## 1 = a clip keeps its own jump height. A boss lowers it while it plays a jump clip faster than it was made for
## (0.3 = feet rise to 30% of the clip's height), so a short hop does not rocket to the full height of the leap.
var air_scale: float = 1.0

var boss: Node3D
var _skel: Skeleton3D
var _rest_min: float = 0.0
var _rest_h: float = 1.0
var _lift: float = 0.0
var _drop: float = 0.0
var _air_k: float = 1.0
var _air_prev: float = 0.0
var _applied := Vector3.ZERO
var _ready_done: bool = false
var _cap: PackedFloat32Array = PackedFloat32Array() ## per bone: most lift it may ask for (metres)
var _clr: PackedFloat32Array = PackedFloat32Array() ## per bone: clearance it keeps above the rest sole height
var _leg: PackedByteArray = PackedByteArray() ## per bone: 1 = foot / toe / leg bone
## Largest lift applied so far (metres, boss space): read by capture / test tools.
var max_lift_seen: float = 0.0

func _ready() -> void:
	boss = get_parent() as Node3D
	process_priority = 1000 # after the boss script and its AnimationPlayer
	_bind.call_deferred()

func _bind() -> void:
	if boss == null:
		return
	var best := 0
	for n in boss.find_children("*", "Skeleton3D", true, false):
		var s := n as Skeleton3D
		if s.get_bone_count() > best:
			best = s.get_bone_count()
			_skel = s
	for n in boss.find_children("*", "AnimationPlayer", true, false):
		var ap := n as AnimationPlayer
		if ap.playback_default_blend_time < default_blend_time:
			ap.playback_default_blend_time = default_blend_time
	if _skel == null:
		return
	# Sole height and body height in the rest pose, measured along the boss's up axis.
	var lo := INF
	var hi := -INF
	var xf := boss.global_transform.affine_inverse() * _skel.global_transform
	var rest_y := PackedFloat32Array()
	for i in _skel.get_bone_count():
		var y := (xf * _skel.get_bone_global_rest(i).origin).y
		rest_y.append(y)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	_rest_min = lo
	_rest_h = maxf(hi - lo, 0.1)
	_classify(rest_y)
	if recenter_clip_roots:
		_recenter_clips()
	_ready_done = true

## Shifts the root bone's track of any clip that starts off-centre back over the rig's middle (sideways / forward only:
## the height, the sway and any travel inside the clip are kept). Only what is in memory changes, never a file.
func _recenter_clips() -> void:
	for n in boss.find_children("*", "AnimationPlayer", true, false):
		var ap := n as AnimationPlayer
		for an in ap.get_animation_list():
			var a := ap.get_animation(an)
			for t in a.get_track_count():
				if a.track_get_type(t) != Animation.TYPE_POSITION_3D or a.track_get_key_count(t) == 0:
					continue
				var bone := _skel.find_bone(str(a.track_get_path(t)).get_slice(":", 1))
				if bone < 0 or _skel.get_bone_parent(bone) >= 0:
					continue
				var rest := _skel.get_bone_rest(bone).origin
				var first: Vector3 = a.track_get_key_value(t, 0)
				var off := Vector3(first.x - rest.x, 0.0, first.z - rest.z)
				if off.length() <= maxf(absf(rest.y), 0.05) * clip_root_offset_tolerance:
					continue
				for k in a.track_get_key_count(t):
					a.track_set_key_value(t, k, (a.track_get_key_value(t, k) as Vector3) - off)

## Sorts the bones into feet / knees, upper body, hands and ignored (see the header).
func _classify(rest_y: PackedFloat32Array) -> void:
	var n := _skel.get_bone_count()
	_cap.resize(n)
	_clr.resize(n)
	_leg.resize(n)
	var legs := 0
	for i in n:
		var bn := _skel.get_bone_name(i).to_lower()
		var cap := _rest_h * max_lift_fraction
		var clr := 0.0
		var leg := 0
		var skip := false
		for w in ignore_bone_words:
			if w != "" and bn.contains(w):
				skip = true
				break
		if skip:
			cap = 0.0
		elif bn.contains("toe"):
			leg = 1
		elif bn.contains("foot") or bn.contains("ankle"):
			leg = 1
			clr = (rest_y[i] - _rest_min) * ankle_floor_share
		elif bn.contains("leg") or bn.contains("knee") or bn.contains("shin") or bn.contains("calf") or bn.contains("thigh"):
			leg = 1
			if not (bn.contains("upleg") or bn.contains("thigh")):
				clr = _rest_h * knee_radius_fraction
		elif bn.contains("hand") or bn.contains("finger") or bn.contains("thumb"):
			cap = _rest_h * hand_lift_fraction
		else:
			cap = _rest_h * upper_body_lift_fraction
		_cap[i] = cap
		_clr[i] = clr
		_leg[i] = leg
		legs += leg
	if legs == 0:
		# A rig with no leg names to go by: every bone that is not ignored counts in full, as a foot would.
		for i in n:
			if _cap[i] > 0.0:
				_cap[i] = _rest_h * max_lift_fraction
				_leg[i] = 1

func _skip() -> bool:
	if not ground_guard_enabled or boss == null or _skel == null or not is_instance_valid(_skel):
		return true
	if boss.get("alive") == false: # death clips and sink-away tweens go through the floor on purpose
		return true
	if boss.get("dormant") == true: # seated / sleeping poses are placed by hand
		return true
	return not boss.visible

func _process(delta: float) -> void:
	if not _ready_done:
		return
	# take our own offset off first, so we always measure the animation's true pose
	_skel.position -= _applied
	_applied = Vector3.ZERO
	var want := 0.0
	var air := 0.0
	if not _skip():
		var xf := boss.global_transform.affine_inverse() * _skel.global_transform
		var base := _rest_min + ground_clearance
		var leg_lo := INF
		for i in _skel.get_bone_count():
			var cap := _cap[i]
			if cap <= 0.0:
				continue
			var y := (xf * _skel.get_bone_global_pose(i).origin).y
			want = maxf(want, minf(base + _clr[i] - y, cap))
			if _leg[i] == 1:
				leg_lo = minf(leg_lo, y - _clr[i])
		want = clampf(want, 0.0, _rest_h * max_lift_fraction)
		if leg_lo < INF:
			air = maxf(leg_lo - base, 0.0)
	if want > _lift and rise_speed <= 0.0:
		_lift = want
	else:
		_lift = lerpf(_lift, want, clampf((rise_speed if want > _lift else settle_speed) * delta, 0.0, 1.0))
	if _lift < 0.0005:
		_lift = 0.0
	max_lift_seen = maxf(max_lift_seen, _lift)
	# jump height: feet that are off the floor are brought down towards it by (1 - air_scale)
	var k_to := clampf(air_scale, 0.0, 1.0)
	_air_k = k_to if _air_prev < _rest_h * 0.02 else move_toward(_air_k, k_to, air_scale_ease * delta)
	_air_prev = air
	_drop = air * (1.0 - _air_k)
	var off := _lift - _drop
	if absf(off) < 0.0005:
		return
	var par := _skel.get_parent() as Node3D
	var up := boss.global_basis.y.normalized() * off * boss.global_basis.y.length()
	_applied = par.global_basis.inverse() * up if par != null else up
	_skel.position += _applied
