extends SceneTree
## Bakes the weapon / item clips that item_animation_matcher.gd binds onto Space Nomad (spaceman_combat.glb's rig), the same
## way build_nomad_roll.gd bakes the dodge roll. Nothing in the game loads this tool; run it by hand after changing a source:
##   godot --headless --path . --import
##   godot --headless --path . --script res://scripts/tools/build_item_animations.gd
## Sources are read from SOURCE_DIR. They are NOT shipped with the baked clips; to re-bake, copy them there first from
##   D:\Anti Project\Asset Packs\Universal Animation Library[Standard]\Unreal-Godot\UAL1_Standard.glb
##   D:\Anti Project\Asset Packs\Universal Animation Library 2[Standard]\Unreal-Godot\UAL2_Standard.glb
##   D:\Anti Project\Asset Packs\mixamo\<clip>.fbx   -> SOURCE_DIR/mixamo/
## Output: one small Animation per clip in OUT_DIR (track paths already point at Space Nomad's skeleton), each with meta
## "source", "source_clip" and "pack", which the matcher prints in its audit report.
## Retarget: all three rigs (Quaternius UAL, Mixamo, Space Nomad) rest in the same T-pose, so each bone's change from its
## rest pose is copied in model space onto the matching Space Nomad bone. Hips height is scaled to Space Nomad's leg length
## and the clip's net forward travel is removed (the player controller moves the body, not the clip).

const TARGET := "res://assets/spaceman_3d/spaceman_combat.glb"
const SOURCE_DIR := "res://animations/item_anims/_sources"
const OUT_DIR := "res://animations/item_anims"
const FPS := 30.0
const UAL1 := SOURCE_DIR + "/UAL1_Standard.glb"
const UAL2 := SOURCE_DIR + "/UAL2_Standard.glb"
const MIXAMO := SOURCE_DIR + "/mixamo/"

## out name, source file, clip inside it ("" = the file's longest clip), optional: "from"/"to" trim (s), "mirror" (swap
## left and right, used to move a right-handed motion to the free hand), "keep_travel" (leave the hips' forward travel in).
const JOBS: Array[Dictionary] = [
	{"out": "pistol_shoot", "src": UAL1, "clip": "Pistol_Shoot"},
	{"out": "pistol_reload", "src": UAL1, "clip": "Pistol_Reload"},
	{"out": "pistol_idle", "src": UAL1, "clip": "Pistol_Idle"},
	{"out": "punch_cross", "src": UAL1, "clip": "Punch_Cross"},
	{"out": "spell_shoot", "src": UAL1, "clip": "Spell_Simple_Shoot"},
	{"out": "interact", "src": UAL1, "clip": "Interact"},
	{"out": "pickup", "src": UAL1, "clip": "PickUp_Table"},
	{"out": "consume", "src": UAL2, "clip": "Consume"},
	{"out": "consume_left", "src": UAL2, "clip": "Consume", "mirror": true},
	{"out": "overhand_throw", "src": UAL2, "clip": "OverhandThrow"},
	{"out": "sword_dash", "src": UAL2, "clip": "Sword_Dash"},
	{"out": "sword_heavy_combo", "src": UAL2, "clip": "Sword_Heavy_Combo"},
	{"out": "melee_hook", "src": UAL2, "clip": "Melee_Hook"},
	{"out": "claw_scratch", "src": UAL2, "clip": "Zombie_Scratch"},
	{"out": "chop", "src": UAL2, "clip": "TreeChopping"},
	{"out": "scatter_low", "src": UAL2, "clip": "Farm_PlantSeed"},
	{"out": "shield_dash", "src": UAL2, "clip": "Shield_Dash"},
	{"out": "great_sword_slash", "src": MIXAMO + "Great Sword Slash.fbx", "clip": ""},
	{"out": "great_sword_jump_attack", "src": MIXAMO + "Great Sword Jump Attack.fbx", "clip": ""},
	{"out": "melee_horizontal", "src": MIXAMO + "Standing Melee Attack Horizontal.fbx", "clip": ""},
	{"out": "melee_downward", "src": MIXAMO + "Standing Melee Attack Downward.fbx", "clip": ""},
	{"out": "sword_inward_slash", "src": MIXAMO + "Stable Sword Inward Slash.fbx", "clip": ""},
	{"out": "sword_outward_slash", "src": MIXAMO + "Stable Sword Outward Slash.fbx", "clip": ""},
	{"out": "one_hand_sword_combo", "src": MIXAMO + "One Hand Sword Combo.fbx", "clip": ""},
	{"out": "rifle_fire", "src": MIXAMO + "Firing Rifle.fbx", "clip": ""},
	{"out": "rifle_aim_idle", "src": MIXAMO + "Rifle Aiming Idle.fbx", "clip": ""},
	{"out": "magic_2h_cast", "src": MIXAMO + "Standing 2H Magic Attack 03.fbx", "clip": ""},
]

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
		push_error("build_item_animations: missing " + TARGET)
		quit(1)
		return
	var dst_scene: Node = target_scene.instantiate()
	var ds := dst_scene.find_child("Skeleton3D", true, false) as Skeleton3D
	var skel_path := String(dst_scene.get_path_to(ds))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var cache := {}
	var made := 0
	for job in JOBS:
		var src_path := String(job["src"])
		if not cache.has(src_path):
			var ps: PackedScene = load(src_path) as PackedScene if ResourceLoader.exists(src_path) else null
			cache[src_path] = ps.instantiate() if ps != null else null
		var src_scene: Node = cache[src_path]
		if src_scene == null:
			print("item anims: SKIP ", job["out"], " (source missing: ", src_path, ")")
			continue
		var anim := _bake(job, src_scene, ds, skel_path)
		if anim == null:
			print("item anims: SKIP ", job["out"], " (clip not found: ", job["clip"], ")")
			continue
		var out_path := "%s/%s.res" % [OUT_DIR, job["out"]]
		var err := ResourceSaver.save(anim, out_path, ResourceSaver.FLAG_COMPRESS)
		print("item anims: ", "saved " if err == OK else "FAILED ", out_path, " len=", snappedf(anim.length, 0.01))
		made += 1 if err == OK else 0
	print("item anims: ", made, " / ", JOBS.size(), " clips baked")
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
				var delta := s_glob[j] * ss.get_bone_global_rest(j).basis.get_rotation_quaternion().inverse()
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
		if mirror:
			off.x = -off.x
		out.position_track_insert_key(out_pos, key_t, ds.get_bone_global_rest(d_hips).origin + off * hip_scale)

	out.set_meta("source", String(job["src"]).get_file())
	# Mixamo files hold one clip, always called "mixamo_com": the file name says what it is.
	out.set_meta("source_clip", String(job["src"]).get_file().get_basename() if src_name.begins_with("mixamo") else src_name)
	out.set_meta("pack", "Mixamo" if String(job["src"]).contains("/mixamo/") else "Quaternius Universal Animation Library")
	out.set_meta("mirrored", mirror)
	return out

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
