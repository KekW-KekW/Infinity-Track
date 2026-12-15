extends RefCounted
## Puts the blade back the right way round in Space Nomad's slash clips.
## The slash clips built into assets/spaceman_3d/spaceman_combat.glb (sword_regular_a/b/c, sword_attack) came with the right
## forearm and hand rolled up to ~180 degrees away from the motion they were made from (Quaternius Universal Animation Library
## Sword_Regular_A/B/C and Sword_Attack). The arm still swings the right way, but the fist turns over, so the blade held in it
## points down and back out of the bottom of the fist mid-swing.
## animations/blade_grip_fix/<clip>.tres holds corrected RightForeArm + RightHand rotation keys for each clip, re-derived from
## the source motion (the forearm takes the roll, so the wrist stays close to how it was). apply() swaps them into the clips on
## the model's AnimationPlayer; every other bone and the clip timing are left as they were.
## The .glb is not touched: the swap happens in memory when the player sets up its animations (player.gd _setup_animations).

const FIXED_META := &"blade_grip_fixed"

## Swaps the corrected tracks into each named clip that has a fix file in fix_dir. Safe to call more than once (the model's
## clips are shared by every car that loads it, so a clip already fixed is skipped). Returns how many clips are fixed.
static func apply(anim_player: AnimationPlayer, fix_dir: String, clip_names: PackedStringArray) -> int:
	if anim_player == null:
		return 0
	var fixed := 0
	for clip_name in clip_names:
		var path := "%s/%s.tres" % [fix_dir.trim_suffix("/"), clip_name]
		if not anim_player.has_animation(clip_name) or not ResourceLoader.exists(path):
			continue
		var clip := anim_player.get_animation(clip_name)
		if clip == null:
			continue
		if clip.has_meta(FIXED_META):
			fixed += 1
			continue
		var fix := load(path) as Animation
		if fix == null:
			continue
		var skeleton_node := _skeleton_node_path(clip)
		if skeleton_node == "":
			continue
		for ft in fix.get_track_count():
			if fix.track_get_type(ft) != Animation.TYPE_ROTATION_3D:
				continue
			var bone := String(fix.track_get_path(ft).get_concatenated_subnames())
			var bone_key := _bone_key(bone)
			# Turn off the clip's own track for this bone (imported tracks can be compressed, so they are not edited in place).
			for ct in clip.get_track_count():
				if clip.track_get_type(ct) == Animation.TYPE_ROTATION_3D and _bone_key(String(clip.track_get_path(ct).get_concatenated_subnames())) == bone_key:
					bone = String(clip.track_get_path(ct).get_concatenated_subnames()) # use the clip's own spelling of the bone
					clip.track_set_enabled(ct, false)
			var nt := clip.add_track(Animation.TYPE_ROTATION_3D)
			clip.track_set_path(nt, NodePath("%s:%s" % [skeleton_node, bone]))
			clip.track_set_interpolation_type(nt, Animation.INTERPOLATION_LINEAR)
			for k in fix.track_get_key_count(ft):
				clip.rotation_track_insert_key(nt, fix.track_get_key_time(ft, k), fix.track_get_key_value(ft, k))
		clip.set_meta(FIXED_META, true)
		fixed += 1
	return fixed

## Bone name without the rig prefix ("mixamorig_RightHand", "mixamorig:RightHand" -> "righthand").
static func _bone_key(bone: String) -> String:
	var low := bone.to_lower().replace(":", "_")
	return low.substr(low.find("_") + 1) if low.begins_with("mixamorig") else low

## The node part of the clip's bone track paths (e.g. "OurRig/Skeleton3D"), so the new tracks point at the same skeleton.
static func _skeleton_node_path(clip: Animation) -> String:
	for ct in clip.get_track_count():
		var p := clip.track_get_path(ct)
		if p.get_subname_count() > 0:
			return String(p).get_slice(":", 0)
	return ""
