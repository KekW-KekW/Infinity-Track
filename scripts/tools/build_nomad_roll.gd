extends SceneTree
## Builds Space Nomad's dodge-roll clip from a Mixamo roll download (retargeted onto spaceman_combat.glb's rig). Run again after
## changing the source file or the trim (import first):
##   godot --headless --path . --import
##   godot --headless --path . --script res://scripts/tools/build_nomad_roll.gd
## Writes animations/mixamo/space_nomad/nomad_roll.res, which player.gd loads as "nomad/roll" when it exists.
## Retarget: both rigs stand in a T-pose, so each bone's world-space change from its rest pose is copied from the Mixamo rig
## to the Space Nomad rig. The hips' forward travel is removed (the roll's velocity in player.gd moves the body); their height
## is scaled to Space Nomad's leg length. Source: Mixamo "Run To Rolling" (a tucked shoulder roll), lead-in run and run-out trimmed.

const SRC := "res://animations/mixamo/space_nomad/Run To Rolling.fbx"
const TARGET := "res://assets/spaceman_3d/spaceman_combat.glb"
const OUT := "res://animations/mixamo/space_nomad/nomad_roll.res"
const FPS := 60.0
## Seconds of the source clip to keep (lead-in / settle trimmed). END < 0 keeps the rest of the clip.
const TRIM_START := 0.35
const TRIM_END := 2.0
## Seconds after TRIM_START where the tumble is over and the get-up starts. player.gd times this point to the end of the dodge
## (roll_duration) and blends the rest into walking. < 0 = whole clip.
const ROLL_END := 0.95
## The Mixamo shoulder roll comes up turned about 90 degrees to the side. Between these two times (after TRIM_START) the whole
## pose is turned back so Space Nomad gets up facing the way he rolled (no swivel when it blends into running). Both < 0 = off.
const FACE_FIX_FROM := 0.6
const FACE_FIX_TO := 0.85

func _init() -> void:
	var src_scene: Node = (load(SRC) as PackedScene).instantiate()
	var dst_scene: Node = (load(TARGET) as PackedScene).instantiate()
	var ss := src_scene.find_child("Skeleton3D", true, false) as Skeleton3D
	var ds := dst_scene.find_child("Skeleton3D", true, false) as Skeleton3D
	var sap := src_scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var src: Animation = null
	for n in sap.get_animation_list():
		var a := sap.get_animation(n)
		if src == null or a.length > src.length:
			src = a
	var skel_path := String(dst_scene.get_path_to(ds))

	# Source bone -> target bone by Mixamo short name ("mixamorig1_Hips" / "mixamorig:Hips" -> "Hips").
	var map := {} # target index -> source index
	for i in ds.get_bone_count():
		var j := _find(ss, _short(ds.get_bone_name(i)))
		if j >= 0:
			map[i] = j
	# Source tracks per bone.
	var rot_track := {}
	var pos_track := {}
	for t in src.get_track_count():
		var bn := String(src.track_get_path(t).get_concatenated_subnames())
		var j := ss.find_bone(bn)
		if j < 0:
			continue
		if src.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			rot_track[j] = t
		elif src.track_get_type(t) == Animation.TYPE_POSITION_3D:
			pos_track[j] = t

	var s_hips := _find(ss, "Hips")
	var d_hips := _find(ds, "Hips")
	var hip_scale := ds.get_bone_global_rest(d_hips).origin.y / maxf(ss.get_bone_global_rest(s_hips).origin.y, 0.001)
	var t0 := TRIM_START
	var t1 := src.length if TRIM_END < 0.0 else minf(TRIM_END, src.length)
	var out := Animation.new()
	out.length = t1 - t0
	out.loop_mode = Animation.LOOP_NONE
	var out_rot := {}
	for i in ds.get_bone_count():
		var tr := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tr, NodePath("%s:%s" % [skel_path, ds.get_bone_name(i)]))
		out_rot[i] = tr
	var out_pos := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(out_pos, NodePath("%s:%s" % [skel_path, ds.get_bone_name(d_hips)]))

	var s_hips_start: Vector3 = src.position_track_interpolate(pos_track[s_hips], t0) if pos_track.has(s_hips) else ss.get_bone_rest(s_hips).origin
	var s_hips_end: Vector3 = src.position_track_interpolate(pos_track[s_hips], t1) if pos_track.has(s_hips) else s_hips_start
	var frames := int(ceil(out.length * FPS))
	var base_yaw := 0.0
	for f in frames + 1:
		var tt := minf(t0 + f / FPS, t1)
		var key_t := tt - t0
		# Source global rotations at this time.
		var s_glob: Array[Quaternion] = []
		s_glob.resize(ss.get_bone_count())
		for j in ss.get_bone_count():
			var lq: Quaternion = src.rotation_track_interpolate(rot_track[j], tt) if rot_track.has(j) else ss.get_bone_rest(j).basis.get_rotation_quaternion()
			var p := ss.get_bone_parent(j)
			s_glob[j] = (s_glob[p] * lq) if p >= 0 else lq
		# Facing fix: the hips' side axis stays level through a forward tumble, so its heading is the body's heading.
		var side := Basis(s_glob[s_hips] * ss.get_bone_global_rest(s_hips).basis.get_rotation_quaternion().inverse()).x
		var yaw := atan2(-side.z, side.x)
		if f == 0:
			base_yaw = yaw
		var fix_w := 0.0
		if FACE_FIX_FROM >= 0.0 and FACE_FIX_TO > FACE_FIX_FROM:
			fix_w = smoothstep(FACE_FIX_FROM, FACE_FIX_TO, key_t)
		var face_fix := Quaternion(Vector3.UP, -wrapf(yaw - base_yaw, -PI, PI) * fix_w)
		# Target global rotations: same world-space change from rest as the source bone.
		var d_glob: Array[Quaternion] = []
		d_glob.resize(ds.get_bone_count())
		for i in ds.get_bone_count():
			var p := ds.get_bone_parent(i)
			var g: Quaternion
			if map.has(i):
				var j: int = map[i]
				var s_rest := ss.get_bone_global_rest(j).basis.get_rotation_quaternion()
				var d_rest := ds.get_bone_global_rest(i).basis.get_rotation_quaternion()
				g = face_fix * s_glob[j] * s_rest.inverse() * d_rest
			else:
				var lr := ds.get_bone_rest(i).basis.get_rotation_quaternion()
				g = (d_glob[p] * lr) if p >= 0 else lr
			d_glob[i] = g
			var local := (d_glob[p].inverse() * g) if p >= 0 else g
			out.rotation_track_insert_key(out_rot[i], key_t, local.normalized())
		# Hips: keep height (scaled) and sideways sway; drop all forward travel ("in place"), like Mixamo's In Place option.
		var sp: Vector3 = src.position_track_interpolate(pos_track[s_hips], tt) if pos_track.has(s_hips) else s_hips_start
		var u := key_t / maxf(out.length, 0.001)
		var travel := s_hips_start.lerp(s_hips_end, u)
		var hp := face_fix * (Vector3(sp.x - travel.x, sp.y, 0.0) * hip_scale)
		hp.x += ds.get_bone_rest(d_hips).origin.x
		hp.z += ds.get_bone_rest(d_hips).origin.z
		out.position_track_insert_key(out_pos, key_t, hp)

	out.set_meta("source", SRC)
	out.set_meta("roll_end", out.length if ROLL_END < 0.0 else minf(ROLL_END, out.length))
	out.set_meta("source_travel_m", (s_hips_end - s_hips_start).length() * hip_scale)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	var err := ResourceSaver.save(out, OUT)
	print("nomad roll: ", "saved " if err == OK else "FAILED ", OUT, " len=", out.length, " bones mapped=", map.size(), "/", ds.get_bone_count(),
		" source travel (scaled) m=", out.get_meta("source_travel_m"))
	src_scene.free()
	dst_scene.free()
	quit(0 if err == OK else 1)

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
