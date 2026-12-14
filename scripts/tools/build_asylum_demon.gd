extends SceneTree
## Builds the Undead Demon's clip library (asylum_demon_boss.gd, the hidden boss under the Undead Asylum on a return visit).
## Run again after changing a clip:
##   godot --headless --path . --import
##   godot --headless --path . --script res://scripts/tools/build_asylum_demon.gd
## Body: Mixamo "Brute" (res://animations/mixamo/asylum/Brute.fbx, copied from D:\Anti Project\Asset Packs\mixamo). The game strips his
## hair, moustache and earrings, re-skins him as ash-grey cracked hide and adds horns, wings, spines and shackles in code.
## Clips: the Mixamo downloads in Asset Packs\mixamo, retargeted onto the Brute and baked in place (the game does the travelling),
## the same way scripts/tools/build_asylum_models.gd builds the asylum crew. Strike clips carry meta "strike" = the moment the
## axe hand moves fastest. Output: res://assets/asylum/demon/demon_clips.res (meta "model" = the body scene).

const MixamoModel := preload("res://scripts/mixamo_model.gd")
const CLIP_DIR := "D:/Anti Project/Asset Packs/mixamo/"
const OUT := "res://assets/asylum/demon/"
const BODY := "res://animations/mixamo/asylum/Brute.fbx"
enum Root { LOOP, STRIKE, FALL }
const CLIPS := {
	"idle": ["Mutant Breathing Idle", Root.LOOP],
	"walk": ["Mutant Walking", Root.LOOP],
	"run": ["Mutant Run", Root.LOOP],
	"overhead": ["Standing Melee Attack Downward", Root.STRIKE],
	"jump_slam": ["Great Sword Jump Attack", Root.STRIKE],
	"sweep": ["Standing Melee Attack Horizontal", Root.STRIKE],
	"slash": ["Great Sword Slash", Root.STRIKE],
	"roar": ["Mutant Roaring", Root.STRIKE],
	"battlecry": ["Standing Taunt Battlecry", Root.STRIKE],
	"flex": ["Mutant Flexing Muscles", Root.STRIKE],
	"swipe": ["Mutant Swiping", Root.STRIKE],
	"land": ["Mutant Jump Attack", Root.STRIKE],
	"hit": ["Standing React Large Gut", Root.STRIKE],
	"die": ["Mutant Dying", Root.FALL],
}

var _names: Array[String] = []

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_names.assign(["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head"])
	for side in ["Left", "Right"]:
		for part in ["Shoulder", "Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase"]:
			_names.append(side + part)
		for finger in ["Thumb", "Index", "Middle", "Ring", "Pinky"]:
			for k in 3:
				_names.append("%sHand%s%d" % [side, finger, k + 1])
	var failed := 0
	var body := (load(BODY) as PackedScene).instantiate()
	var lib := AnimationLibrary.new()
	lib.set_meta("model", BODY)
	for key: String in CLIPS:
		var row: Array = CLIPS[key]
		var doc := FBXDocument.new()
		var st := FBXState.new()
		if doc.append_from_file(CLIP_DIR + String(row[0]) + ".fbx", st) != OK:
			printerr("cannot read ", row[0])
			failed += 1
			continue
		var scene := doc.generate_scene(st)
		var src := MixamoModel.skeleton_of(scene)
		var anim := _longest(scene)
		if src == null or anim == null:
			printerr("no skeleton / animation in ", row[0])
			scene.free()
			failed += 1
			continue
		var a := _retarget(body, scene, src, anim, int(row[1]))
		a.loop_mode = Animation.LOOP_LINEAR if int(row[1]) == Root.LOOP else Animation.LOOP_NONE
		lib.add_animation(StringName(key), a)
		print("%-10s %.2f s  %d tracks  strike %.2f" % [key, a.length, a.get_track_count(), float(a.get_meta("strike"))])
		scene.free()
	_grip_axe(lib)
	if ResourceSaver.save(lib, OUT + "demon_clips.res", ResourceSaver.FLAG_COMPRESS) != OK:
		failed += 1
	body.free()
	quit(failed)

## The Mutant clips carry no finger keys, so his axe hand would hang open round the haft. Give every clip that lacks them the right
## hand's closed grip from the first frame of the weapon clip "overhead".
func _grip_axe(lib: AnimationLibrary) -> void:
	if not lib.has_animation(&"overhead"):
		return
	var grip := lib.get_animation(&"overhead")
	var fingers := {}
	for tr in grip.get_track_count():
		var path := String(grip.track_get_path(tr))
		if grip.track_get_type(tr) == Animation.TYPE_ROTATION_3D and path.contains("RightHand") and not path.ends_with("RightHand"):
			fingers[path] = grip.rotation_track_interpolate(tr, 0.0)
	for n in lib.get_animation_list():
		var a := lib.get_animation(n)
		for path: String in fingers:
			if a.find_track(NodePath(path), Animation.TYPE_ROTATION_3D) >= 0:
				continue
			var tr := a.add_track(Animation.TYPE_ROTATION_3D)
			a.track_set_path(tr, NodePath(path))
			a.rotation_track_insert_key(tr, 0.0, fingers[path])
			a.rotation_track_insert_key(tr, a.length, fingers[path])

func _longest(scene: Node) -> Animation:
	var out: Animation = null
	for p: AnimationPlayer in scene.find_children("*", "AnimationPlayer", true, false):
		for n in p.get_animation_list():
			var a := p.get_animation(n)
			if out == null or a.length > out.length:
				out = a
	return out

func _globals(skel: Skeleton3D, base: Transform3D, locals: Array) -> Array:
	var out := []
	out.resize(skel.get_bone_count())
	for i in skel.get_bone_count():
		var par := skel.get_bone_parent(i)
		out[i] = (out[par] if par >= 0 else base) * (locals[i] as Transform3D)
	return out

func _hip_height(globals: Array, hip: int) -> float:
	var lowest := INF
	for g: Transform3D in globals:
		lowest = minf(lowest, g.origin.y)
	return (globals[hip] as Transform3D).origin.y - lowest

## Copies each bone's rotation away from the source rest (T-pose) onto the target, plus the scaled hip movement.
func _retarget(body: Node, src_scene: Node, src: Skeleton3D, anim: Animation, root: int) -> Animation:
	var tgt := MixamoModel.skeleton_of(body)
	var track_root := String(body.get_path_to(tgt)) + ":"
	var src_base := MixamoModel.relative(src, src_scene)
	var tgt_base := MixamoModel.relative(tgt, body)
	var pair := {} # target bone -> source bone
	for n in _names:
		var t := MixamoModel.bone(tgt, n)
		var s := MixamoModel.bone(src, n)
		if t >= 0 and s >= 0:
			pair[t] = s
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
	for t: int in pair:
		var tr := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tr, track_root + tgt.get_bone_name(t))
		rot_track[t] = tr
	var hip := MixamoModel.bone(tgt, "Hips")
	var src_hip := MixamoModel.bone(src, "Hips")
	var rh := MixamoModel.bone(tgt, "RightHand")
	var pos_track := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(pos_track, track_root + tgt.get_bone_name(hip))
	var ratio: float = _hip_height(tgt_g_rest, hip) / maxf(_hip_height(src_g_rest, src_hip), 0.001)
	var frames := maxi(int(round(anim.length * 30.0)), 1)
	var hip_pos: Array[Vector3] = []
	var parents: Array[Transform3D] = []
	var hand: Array[Vector3] = []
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
				var s: int = pair[i]
				var delta: Quaternion = (src_g[s] as Transform3D).basis.get_rotation_quaternion() * (src_g_rest[s] as Transform3D).basis.get_rotation_quaternion().inverse()
				var want := (delta * (tgt_g_rest[i] as Transform3D).basis.get_rotation_quaternion()).normalized()
				var local_q := (parent_g.basis.get_rotation_quaternion().inverse() * want).normalized()
				g.basis = parent_g.basis * Basis(local_q)
				out.rotation_track_insert_key(rot_track[i], t, local_q)
			if i == hip:
				var moved: Vector3 = (src_g[src_hip] as Transform3D).origin - (src_g_rest[src_hip] as Transform3D).origin
				var want_pos: Vector3 = (tgt_g_rest[hip] as Transform3D).origin + moved * ratio
				hip_pos.append(want_pos)
				parents.append(parent_g)
				g.origin = want_pos
			tgt_g[i] = g
		hand.append((tgt_g[rh] as Transform3D).origin - (tgt_g[hip] as Transform3D).origin)
	# Hips stay over the feet: loops and strikes lose their travel, falls only lose their starting offset.
	var drift := Vector3.ZERO if root == Root.FALL else hip_pos[frames] - hip_pos[0]
	drift.y = 0.0
	var mean := Vector3.ZERO
	for f in frames + 1:
		hip_pos[f] -= drift * (f / float(frames))
		mean += hip_pos[f]
	mean = hip_pos[0] if root == Root.FALL else mean / float(frames + 1)
	var rest_o: Vector3 = (tgt_g_rest[hip] as Transform3D).origin
	for f in frames + 1:
		var p := hip_pos[f] + Vector3(rest_o.x - mean.x, 0.0, rest_o.z - mean.z)
		out.position_track_insert_key(pos_track, anim.length * f / float(frames), parents[f].affine_inverse() * p)
	# "strike" = the moment the sword hand moves fastest, so the game can land the hit on it.
	var best := 0.0
	var at := 0.4 * anim.length
	for f in range(2, frames - 1):
		var v := hand[f + 1].distance_to(hand[f - 1])
		if v > best:
			best = v
			at = anim.length * f / float(frames)
	out.set_meta("strike", at)
	return out
