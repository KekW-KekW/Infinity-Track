extends SceneTree
## Builds the Zombie Car animation libraries. Run again after adding or changing a file in res://animations/mixamo/
## (import first):
##   godot --headless --path . --import
##   godot --headless --path . --script res://scripts/tools/build_zombie_models.gd
## For each Mixamo zombie character: "run" is the Mixamo Running clip; "idle" and "attack" are the zombie clips of the
## Universal Animation Library 2, so the attack still has a visible wind-up. All retargeted onto that character.

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const UAL2 := "D:/Anti Project/Asset Packs/Universal Animation Library 2[Standard]/Unreal-Godot/UAL2_Standard.glb"
const MIXAMO_DIR := "res://animations/mixamo/"
const OUT := "res://assets/enemies/zombie/"
## Order matters: zombie_enemy.gd refers to these by index.
const CHARACTERS := ["zombiegirl", "yaku", "copzombie", "warzombie"]

## Mixamo bone -> Universal Animation Library bone.
const UAL_NAMES := {
	"Hips": "pelvis", "Spine": "spine_01", "Spine1": "spine_02", "Spine2": "spine_03", "Neck": "neck_01", "Head": "Head",
	"LeftShoulder": "clavicle_l", "LeftArm": "upperarm_l", "LeftForeArm": "lowerarm_l", "LeftHand": "hand_l",
	"RightShoulder": "clavicle_r", "RightArm": "upperarm_r", "RightForeArm": "lowerarm_r", "RightHand": "hand_r",
	"LeftUpLeg": "thigh_l", "LeftLeg": "calf_l", "LeftFoot": "foot_l", "LeftToeBase": "ball_l",
	"RightUpLeg": "thigh_r", "RightLeg": "calf_r", "RightFoot": "foot_r", "RightToeBase": "ball_r",
}

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var running := _find_file("running")
	if running == "":
		printerr("missing: Running.fbx in ", MIXAMO_DIR)
		quit(1)
		return
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(UAL2, st) != OK:
		printerr("cannot read ", UAL2)
		quit(1)
		return
	var ual := doc.generate_scene(st)
	var run_scene: Node = (load(running) as PackedScene).instantiate()
	var failed := 0
	for i in CHARACTERS.size():
		var path := _find_file(CHARACTERS[i])
		if path == "":
			printerr("missing: ", CHARACTERS[i], " in ", MIXAMO_DIR)
			failed += 1
			continue
		_build(i, path, run_scene, ual)
	run_scene.free()
	ual.free()
	quit(failed)

func _find_file(key: String) -> String:
	for f in DirAccess.get_files_at(MIXAMO_DIR):
		if f.get_extension().to_lower() == "fbx" and f.to_lower().contains(key):
			return MIXAMO_DIR + f
	return ""

func _rel(n: Node3D, top: Node) -> Transform3D:
	return MixamoModel.relative(n, top)

func _build(index: int, path: String, run_scene: Node, ual: Node) -> void:
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	var skel := MixamoModel.skeleton_of(inst)
	var run_skel := MixamoModel.skeleton_of(run_scene)
	var ual_skel := MixamoModel.skeleton_of(ual)

	var run_map := {}
	var ual_map := {}
	for short_name: String in UAL_NAMES:
		var t := MixamoModel.bone(skel, short_name)
		if t < 0:
			continue
		var r := MixamoModel.bone(run_skel, short_name)
		if r >= 0:
			run_map[skel.get_bone_name(t)] = run_skel.get_bone_name(r)
		ual_map[skel.get_bone_name(t)] = UAL_NAMES[short_name]
	var hips := skel.get_bone_name(MixamoModel.bone(skel, "Hips"))
	var track_root := String(inst.get_path_to(skel)) + ":"

	var run_player: AnimationPlayer = run_scene.find_children("*", "AnimationPlayer", true, false)[0]
	var longest: StringName = &""
	for n in run_player.get_animation_list():
		if longest == &"" or run_player.get_animation(n).length > run_player.get_animation(longest).length:
			longest = n

	var lib := AnimationLibrary.new()
	var run := _retarget(skel, inst, run_scene, run_skel, run_player.get_animation(longest), run_map, hips, track_root)
	run.loop_mode = Animation.LOOP_LINEAR
	lib.add_animation(&"run", run)
	var idle := _retarget(skel, inst, ual, ual_skel, _clip(ual, "Zombie_Idle_Loop"), ual_map, hips, track_root)
	idle.loop_mode = Animation.LOOP_LINEAR
	lib.add_animation(&"idle", idle)
	var attack := _retarget(skel, inst, ual, ual_skel, _clip(ual, "Zombie_Scratch"), ual_map, hips, track_root)
	lib.add_animation(&"attack", attack)
	lib.set_meta("model", path)
	lib.set_meta("attack_hit_time", _hit_time(skel, attack))
	var err := ResourceSaver.save(lib, OUT + "zombie_%d.res" % index, ResourceSaver.FLAG_COMPRESS)
	print(path.get_file(), ": saved ", err, ", ", run_map.size(), " run bones, ", ual_map.size(), " zombie-clip bones, attack hit at ", lib.get_meta("attack_hit_time"))
	inst.free()

func _clip(scene: Node, clip: String) -> Animation:
	var ap: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	for n in ap.get_animation_list():
		if String(n).ends_with(clip):
			return ap.get_animation(n)
	assert(false, "clip missing: " + clip)
	return null

# ---------------------------------------------------------------- animation retargeting

## Global transforms of every bone for one pose, in scene-root space.
func _globals(skel: Skeleton3D, base: Transform3D, locals: Array) -> Array:
	var out := []
	out.resize(skel.get_bone_count())
	for i in skel.get_bone_count():
		var par := skel.get_bone_parent(i)
		out[i] = (out[par] if par >= 0 else base) * (locals[i] as Transform3D)
	return out

## Copies each mapped bone's rotation away from the source rest (T-pose) onto the target, plus the hip movement.
func _retarget(tgt: Skeleton3D, tgt_scene: Node, src_scene: Node, src: Skeleton3D, anim: Animation, map: Dictionary, hips: String, track_root: String) -> Animation:
	var src_base := _rel(src, src_scene)
	var tgt_base := _rel(tgt, tgt_scene)
	var src_rest := []
	for i in src.get_bone_count():
		src_rest.append(src.get_bone_rest(i))
	var tgt_rest := []
	for i in tgt.get_bone_count():
		tgt_rest.append(tgt.get_bone_rest(i))
	var src_g_rest := _globals(src, src_base, src_rest)
	var tgt_g_rest := _globals(tgt, tgt_base, tgt_rest)

	var out := Animation.new()
	out.length = anim.length
	var rot_track := {}
	for i in tgt.get_bone_count():
		if map.has(tgt.get_bone_name(i)) and src.find_bone(map[tgt.get_bone_name(i)]) >= 0:
			var tr := out.add_track(Animation.TYPE_ROTATION_3D)
			out.track_set_path(tr, track_root + tgt.get_bone_name(i))
			rot_track[i] = tr
	var hip := tgt.find_bone(hips)
	var src_hip := src.find_bone(map[hips])
	var pos_track := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(pos_track, track_root + hips)
	# Hip height above the lowest toe, so differently sized rigs keep their feet on the floor.
	var ratio: float = _hip_height(tgt_g_rest, hip) / maxf(_hip_height(src_g_rest, src_hip), 0.001)

	var frames := maxi(int(round(anim.length * 30.0)), 1)
	var hip_pos: Array[Vector3] = []
	var parent_rot_of_hip: Array[Transform3D] = []
	for f in frames + 1:
		var t := anim.length * f / float(frames)
		var locals := src_rest.duplicate()
		for tr in anim.get_track_count():
			var path := anim.track_get_path(tr)
			if path.get_subname_count() == 0:
				continue
			var b := src.find_bone(String(path.get_subname(0)))
			if b < 0:
				continue
			var x: Transform3D = locals[b]
			if anim.track_get_type(tr) == Animation.TYPE_ROTATION_3D:
				x.basis = Basis(anim.rotation_track_interpolate(tr, t)).scaled_local(x.basis.get_scale())
			elif anim.track_get_type(tr) == Animation.TYPE_POSITION_3D:
				x.origin = anim.position_track_interpolate(tr, t)
			locals[b] = x
		var src_g := _globals(src, src_base, locals)
		var tgt_g := []
		tgt_g.resize(tgt.get_bone_count())
		for i in tgt.get_bone_count():
			var par := tgt.get_bone_parent(i)
			var parent_g: Transform3D = tgt_g[par] if par >= 0 else tgt_base
			var g: Transform3D = parent_g * (tgt_rest[i] as Transform3D)
			if rot_track.has(i):
				var s := src.find_bone(map[tgt.get_bone_name(i)])
				var delta: Quaternion = (src_g[s] as Transform3D).basis.get_rotation_quaternion() * (src_g_rest[s] as Transform3D).basis.get_rotation_quaternion().inverse()
				var want := (delta * (tgt_g_rest[i] as Transform3D).basis.get_rotation_quaternion()).normalized()
				var local_q := (parent_g.basis.get_rotation_quaternion().inverse() * want).normalized()
				g.basis = parent_g.basis * Basis(local_q)
				out.rotation_track_insert_key(rot_track[i], t, local_q)
			if i == hip:
				var moved: Vector3 = (src_g[src_hip] as Transform3D).origin - (src_g_rest[src_hip] as Transform3D).origin
				var want_pos: Vector3 = (tgt_g_rest[hip] as Transform3D).origin + moved * ratio
				hip_pos.append(want_pos)
				parent_rot_of_hip.append(parent_g)
				g.origin = want_pos
			tgt_g[i] = g
	# Keep the clip in place: the game moves the zombie, not the animation.
	var drift := hip_pos[frames] - hip_pos[0]
	var mean := Vector3.ZERO
	for f in frames + 1:
		hip_pos[f] -= drift * (f / float(frames))
		mean += hip_pos[f]
	mean /= float(frames + 1)
	var rest_o: Vector3 = (tgt_g_rest[hip] as Transform3D).origin
	for f in frames + 1:
		var p := hip_pos[f] + Vector3(rest_o.x - mean.x, 0.0, rest_o.z - mean.z)
		out.position_track_insert_key(pos_track, anim.length * f / float(frames), parent_rot_of_hip[f].affine_inverse() * p)
	return out

func _hip_height(globals: Array, hip: int) -> float:
	var lowest := INF
	for g: Transform3D in globals:
		lowest = minf(lowest, g.origin.y)
	return (globals[hip] as Transform3D).origin.y - lowest

## Moment in the attack clip where a hand reaches furthest forward.
func _hit_time(skel: Skeleton3D, anim: Animation) -> float:
	var best_t := anim.length * 0.4
	var best_z := -INF
	for f in 61:
		var t := anim.length * f / 60.0
		var locals := []
		for i in skel.get_bone_count():
			locals.append(skel.get_bone_rest(i))
		for tr in anim.get_track_count():
			var b := skel.find_bone(String(anim.track_get_path(tr).get_subname(0)))
			var x: Transform3D = locals[b]
			if anim.track_get_type(tr) == Animation.TYPE_ROTATION_3D:
				x.basis = Basis(anim.rotation_track_interpolate(tr, t))
			else:
				x.origin = anim.position_track_interpolate(tr, t)
			locals[b] = x
		var g := _globals(skel, _rel(skel, skel.owner), locals)
		for hn in ["LeftHand", "RightHand"]:
			var z: float = (g[MixamoModel.bone(skel, hn)] as Transform3D).origin.z
			if z > best_z:
				best_z = z
				best_t = t
	return best_t
