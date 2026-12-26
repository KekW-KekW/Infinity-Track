extends SceneTree
## Bakes the seated clips the saloon patrons (saloon_patron.gd, Western Car) play onto Space Nomad's rig
## (spaceman_combat.glb), the same way build_item_animations.gd bakes the weapon / item clips. Nothing in the game loads
## this tool; run it by hand after changing a source:
##   godot --headless --path . --import
##   godot --headless --path . --script res://scripts/tools/build_saloon_patron_animations.gd
## Sources are read from SOURCE_DIR. They are NOT shipped with the baked clips; to re-bake, copy them there first from
##   D:\Anti Project\Asset Packs\mixamo\<clip>.fbx   -> SOURCE_DIR/mixamo/
## Output: one small Animation per clip in OUT_DIR (track paths already point at Space Nomad's skeleton), each with meta
## "source", "source_clip" and "pack".
## Retarget: both rigs (Mixamo, Space Nomad) rest in the same T-pose, so each bone's change from its rest pose is copied in
## model space onto the matching Space Nomad bone. Hips height is scaled to Space Nomad's leg length.

const TARGET := "res://assets/spaceman_3d/spaceman_combat.glb"
const SOURCE_DIR := "res://animations/saloon_patron/_sources"
const OUT_DIR := "res://animations/saloon_patron"
const FPS := 30.0
const UAL1 := SOURCE_DIR + "/UAL1_Standard.glb"
const UAL2 := SOURCE_DIR + "/UAL2_Standard.glb"
const MIXAMO := SOURCE_DIR + "/mixamo/"

## out name, source file, clip inside it ("" = the file's longest clip), optional: "from"/"to" trim (s), "mirror" (swap
## left and right), "keep_travel" (leave the hips' forward travel in), "turn_deg" (the clip's body turn about the up axis,
## taken out so the baked clip faces forward), "hips_y" (move the clip so its first frame's hips sit at this height),
## "legs_from" (take the hips and legs from an earlier job's clip, stretched to this clip's length).
const JOBS: Array[Dictionary] = [
	{"out": "sitting_idle", "src": MIXAMO + "Sitting Idle.fbx", "clip": "", "hips_y": SEAT_HIPS_Y},
	# The Mixamo clip walks to a seat, turns round, sits, pulls out a drink, drinks and tosses it away. Only the seated
	# part with the drink in hand is kept, turned back to face forward. Its seat is lower than the other clips' seats, so
	# the hips and legs are taken from Sitting Idle: every clip then fits the same seat with the boots on the floor.
	{"out": "sitting_drinking", "src": MIXAMO + "Sitting Drinking.fbx", "clip": "", "from": 5.75, "to": 12.0, "turn_deg": 172.0, "legs_from": "sitting_idle"},
	{"out": "sitting_talking", "src": MIXAMO + "Sitting Talking.fbx", "clip": "", "to": 12.0, "hips_y": SEAT_HIPS_Y},
	{"out": "sitting_laughing", "src": MIXAMO + "Sitting Laughing.fbx", "clip": "", "hips_y": SEAT_HIPS_Y},
	# Getting up when the fight starts (patrons that turn hostile). Starts on the same seat height as the seated clips.
	{"out": "sit_to_stand", "src": MIXAMO + "Sit To Stand.fbx", "clip": "", "hips_y": SEAT_HIPS_Y},
]
## Seated hips height every clip is moved to, in Space Nomad's rig units (Sitting Idle's own height).
const SEAT_HIPS_Y := 0.276
const LOWER_BODY := ["Hips", "LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase", "RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"]

## Quaternius UAL (Unreal style) bone -> Mixamo short name.
const UE_TO_MIXAMO := {
	"pelvis": "Hips", "spine_01": "Spine", "spine_02": "Spine1", "spine_03": "Spine2", "neck_01": "Neck", "Head": "Head",
	"clavicle_l": "LeftShoulder", "upperarm_l": "LeftArm", "lowerarm_l": "LeftForeArm", "hand_l": "LeftHand",
	"clavicle_r": "RightShoulder", "upperarm_r": "RightArm", "lowerarm_r": "RightForeArm", "hand_r": "RightHand",
	"thigh_l": "LeftUpLeg", "calf_l": "LeftLeg", "foot_l": "LeftFoot", "ball_l": "LeftToeBase",
	"thigh_r": "RightUpLeg", "calf_r": "RightLeg", "foot_r": "RightFoot", "ball_r": "RightToeBase",
	"thumb_01_l": "LeftHandThumb1", "thumb_02_l": "LeftHandThumb2", "thumb_03_l": "LeftHandThumb3",
	"index_01_l": "LeftHandIndex1", "index_02_l": "LeftHandIndex2", "index_03_l": "LeftHandIndex3",
	"middle_01_l": "LeftHandMiddle1", "middle_02_l": "LeftHandMiddle2", "middle_03_l": "LeftHandMiddle3",
	"ring_01_l": "LeftHandRing1", "ring_02_l": "LeftHandRing2", "ring_03_l": "LeftHandRing3",
	"pinky_01_l": "LeftHandPinky1", "pinky_02_l": "LeftHandPinky2", "pinky_03_l": "LeftHandPinky3",
	"thumb_01_r": "RightHandThumb1", "thumb_02_r": "RightHandThumb2", "thumb_03_r": "RightHandThumb3",
	"index_01_r": "RightHandIndex1", "index_02_r": "RightHandIndex2", "index_03_r": "RightHandIndex3",
	"middle_01_r": "RightHandMiddle1", "middle_02_r": "RightHandMiddle2", "middle_03_r": "RightHandMiddle3",
	"ring_01_r": "RightHandRing1", "ring_02_r": "RightHandRing2", "ring_03_r": "RightHandRing3",
	"pinky_01_r": "RightHandPinky1", "pinky_02_r": "RightHandPinky2", "pinky_03_r": "RightHandPinky3",
}

func _init() -> void:
	var target_scene := load(TARGET) as PackedScene
	if target_scene == null:
		push_error("build_saloon_patron_animations: missing " + TARGET)
		quit(1)
		return
	var dst_scene: Node = target_scene.instantiate()
	var ds := dst_scene.find_child("Skeleton3D", true, false) as Skeleton3D
	var skel_path := String(dst_scene.get_path_to(ds))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var cache := {}
	var baked := {}
	var made := 0
	for job in JOBS:
		var src_path := String(job["src"])
		if not cache.has(src_path):
			var ps: PackedScene = load(src_path) as PackedScene if ResourceLoader.exists(src_path) else null
			cache[src_path] = ps.instantiate() if ps != null else null
		var src_scene: Node = cache[src_path]
		if src_scene == null:
			print("patron anims: SKIP ", job["out"], " (source missing: ", src_path, ")")
			continue
		var anim := _bake(job, src_scene, ds, skel_path)
		if anim == null:
			print("patron anims: SKIP ", job["out"], " (clip not found: ", job["clip"], ")")
			continue
		if job.has("legs_from") and baked.has(job["legs_from"]):
			_borrow_lower_body(anim, baked[job["legs_from"]], ds, skel_path)
		if job.has("hips_y"):
			_set_hips_height(anim, ds, skel_path, float(job["hips_y"]))
		baked[job["out"]] = anim
		var out_path := "%s/%s.res" % [OUT_DIR, job["out"]]
		var err := ResourceSaver.save(anim, out_path, ResourceSaver.FLAG_COMPRESS)
		print("patron anims: ", "saved " if err == OK else "FAILED ", out_path, " len=", snappedf(anim.length, 0.01))
		made += 1 if err == OK else 0
	print("patron anims: ", made, " / ", JOBS.size(), " clips baked")
	for k in cache:
		if cache[k] != null:
			(cache[k] as Node).free()
	dst_scene.free()
	quit(0)

func _bake(job: Dictionary, src_scene: Node, ds: Skeleton3D, skel_path: String) -> Animation:
	var ss := src_scene.find_child("Skeleton3D", true, false) as Skeleton3D
	var sap := src_scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ss == null or sap == null:
		return null
	var src: Animation = null
	var want := String(job.get("clip", ""))
	var src_name := want
	if want == "":
		for n in sap.get_animation_list():
			var a := sap.get_animation(n)
			if src == null or a.length > src.length:
				src = a
				src_name = String(n)
	elif sap.has_animation(want):
		src = sap.get_animation(want)
	if src == null:
		return null
	var mirror := bool(job.get("mirror", false))

	var map := {} # target bone -> source bone
	for i in ds.get_bone_count():
		var short := _short(ds.get_bone_name(i))
		if mirror:
			short = _other_side(short)
		var j := _find_source(ss, short)
		if j >= 0:
			map[i] = j
	var rot_track := {}
	var pos_track := {}
	for t in src.get_track_count():
		var j := ss.find_bone(String(src.track_get_path(t).get_concatenated_subnames()))
		if j < 0:
			continue
		if src.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			rot_track[j] = t
		elif src.track_get_type(t) == Animation.TYPE_POSITION_3D:
			pos_track[j] = t

	var s_hips := _find_source(ss, "Hips")
	var d_hips := _find(ds, "Hips")
	var hip_scale := ds.get_bone_global_rest(d_hips).origin.y / maxf(ss.get_bone_global_rest(s_hips).origin.y, 0.001)
	var t0 := float(job.get("from", 0.0))
	var t1 := minf(float(job.get("to", src.length)), src.length)
	var out := Animation.new()
	out.length = maxf(t1 - t0, 0.05)
	out.loop_mode = src.loop_mode
	var out_rot := {}
	for i in ds.get_bone_count():
		var tr := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tr, NodePath("%s:%s" % [skel_path, ds.get_bone_name(i)]))
		out_rot[i] = tr
	var out_pos := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(out_pos, NodePath("%s:%s" % [skel_path, ds.get_bone_name(d_hips)]))

	var s_hips_rest := ss.get_bone_global_rest(s_hips).origin
	var hips_start := _hips_at(src, ss, s_hips, pos_track, t0)
	var hips_end := _hips_at(src, ss, s_hips, pos_track, t1)
	var keep_travel := bool(job.get("keep_travel", false))
	var unturn := Quaternion(Vector3.UP, -deg_to_rad(float(job.get("turn_deg", 0.0))))
	var frames := int(ceil(out.length * FPS))
	for f in frames + 1:
		var tt := minf(t0 + f / FPS, t1)
		var key_t := tt - t0
		var s_glob: Array[Quaternion] = []
		s_glob.resize(ss.get_bone_count())
		for j in ss.get_bone_count():
			var lq: Quaternion = src.rotation_track_interpolate(rot_track[j], tt) if rot_track.has(j) else ss.get_bone_rest(j).basis.get_rotation_quaternion()
			var p := ss.get_bone_parent(j)
			s_glob[j] = (s_glob[p] * lq) if p >= 0 else lq
		var d_glob: Array[Quaternion] = []
		d_glob.resize(ds.get_bone_count())
		for i in ds.get_bone_count():
			var p := ds.get_bone_parent(i)
			var g: Quaternion
			if map.has(i):
				var j: int = map[i]
				var delta := unturn * s_glob[j] * ss.get_bone_global_rest(j).basis.get_rotation_quaternion().inverse()
				if mirror:
					delta = Quaternion(delta.x, -delta.y, -delta.z, delta.w)
				g = delta * ds.get_bone_global_rest(i).basis.get_rotation_quaternion()
			else:
				var lr := ds.get_bone_rest(i).basis.get_rotation_quaternion()
				g = (d_glob[p] * lr) if p >= 0 else lr
			d_glob[i] = g
			var local := (d_glob[p].inverse() * g) if p >= 0 else g
			out.rotation_track_insert_key(out_rot[i], key_t, local.normalized())
		# Hips: offset from the source rest, scaled to Space Nomad; net travel on the ground plane removed.
		var sp := _hips_at(src, ss, s_hips, pos_track, tt)
		var off := sp - s_hips_rest
		if not keep_travel:
			var u := key_t / maxf(out.length, 0.001)
			var travel := (hips_end - hips_start) * u + (hips_start - s_hips_rest)
			off.x -= travel.x
			off.z -= travel.z
		off = unturn * off
		if mirror:
			off.x = -off.x
		out.position_track_insert_key(out_pos, key_t, ds.get_bone_global_rest(d_hips).origin + off * hip_scale)

	out.set_meta("source", String(job["src"]).get_file())
	# Mixamo files hold one clip, always called "mixamo_com": the file name says what it is.
	out.set_meta("source_clip", String(job["src"]).get_file().get_basename() if src_name.begins_with("mixamo") else src_name)
	out.set_meta("pack", "Mixamo" if String(job["src"]).contains("/mixamo/") else "Quaternius Universal Animation Library")
	out.set_meta("mirrored", mirror)
	return out

## Replaces `dst`'s hips and leg tracks with `donor`'s, stretched to `dst`'s length.
func _borrow_lower_body(dst: Animation, donor: Animation, ds: Skeleton3D, skel_path: String) -> void:
	var frames := int(ceil(dst.length * FPS))
	for short: String in LOWER_BODY:
		var path := NodePath("%s:%s" % [skel_path, ds.get_bone_name(_find(ds, short))])
		for type: int in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D]:
			var td := dst.find_track(path, type)
			var ts := donor.find_track(path, type)
			if td < 0 or ts < 0:
				continue
			for k in range(dst.track_get_key_count(td) - 1, -1, -1):
				dst.track_remove_key(td, k)
			for f in frames + 1:
				var t := minf(f / FPS, dst.length)
				var st := t / maxf(dst.length, 0.001) * donor.length
				if type == Animation.TYPE_ROTATION_3D:
					dst.rotation_track_insert_key(td, t, donor.rotation_track_interpolate(ts, st))
				else:
					dst.position_track_insert_key(td, t, donor.position_track_interpolate(ts, st))

## Moves the whole clip up or down so its first frame's hips sit at height `y`.
func _set_hips_height(anim: Animation, ds: Skeleton3D, skel_path: String, y: float) -> void:
	var tr := anim.find_track(NodePath("%s:%s" % [skel_path, ds.get_bone_name(_find(ds, "Hips"))]), Animation.TYPE_POSITION_3D)
	if tr < 0 or anim.track_get_key_count(tr) == 0:
		return
	var shift := y - (anim.track_get_key_value(tr, 0) as Vector3).y
	for k in anim.track_get_key_count(tr):
		var v: Vector3 = anim.track_get_key_value(tr, k)
		anim.track_set_key_value(tr, k, v + Vector3(0.0, shift, 0.0))

## Hips position in skeleton space (the hips' parents are followed, so a moving "root" bone is included).
func _hips_at(src: Animation, ss: Skeleton3D, hips: int, pos_track: Dictionary, t: float) -> Vector3:
	var chain: Array[int] = []
	var b := hips
	while b >= 0:
		chain.push_front(b)
		b = ss.get_bone_parent(b)
	var xf := Transform3D.IDENTITY
	for j in chain:
		var rest := ss.get_bone_rest(j)
		var pos: Vector3 = src.position_track_interpolate(pos_track[j], t) if pos_track.has(j) else rest.origin
		xf = xf * Transform3D(rest.basis, pos)
	return xf.origin

static func _other_side(short: String) -> String:
	if short.begins_with("Left"):
		return "Right" + short.substr(4)
	if short.begins_with("Right"):
		return "Left" + short.substr(5)
	return short

static func _short(n: String) -> String:
	var k := n.find(":")
	if k >= 0:
		return n.substr(k + 1)
	k = n.find("_")
	return n.substr(k + 1) if n.begins_with("mixamorig") and k >= 0 else n

static func _find(sk: Skeleton3D, short_name: String) -> int:
	for i in sk.get_bone_count():
		if _short(sk.get_bone_name(i)) == short_name:
			return i
	return -1

## Source bone for a Mixamo short name: a Mixamo rig by name, a UAL rig through UE_TO_MIXAMO.
static func _find_source(sk: Skeleton3D, short_name: String) -> int:
	var i := _find(sk, short_name)
	if i >= 0 and sk.get_bone_name(i).begins_with("mixamorig"):
		return i
	for ue: String in UE_TO_MIXAMO:
		if UE_TO_MIXAMO[ue] == short_name:
			var j := sk.find_bone(ue)
			if j >= 0:
				return j
	return i
