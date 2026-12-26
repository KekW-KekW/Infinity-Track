extends RefCounted
## Code posing for Mixamo skeletons (mixamorig bones), used by the Black Knight's throne pose (knight_boss.gd) and the praying
## peasants of the Black Knight Hall (praying_peasant_npc.gd). No clip is needed: a pose is a set of directions, one per bone, that
## the bone should point along (towards its child joint), given in the character's own space: +Y up, +Z the way the character faces,
## +X the character's LEFT. solve() turns those into local bone rotations from a base pose (the rest pose, or a frame of a clip),
## parent before child, so every bone that is not named simply follows its parent (fingers ride on the hand, and so on).
## Pointing uses the shortest arc from the base direction, so limbs keep their natural twist from the base pose.

const MixamoModel := preload("res://scripts/mixamo_model.gd")

## The joint each posable bone points at.
const AIM_CHILD := {
	"Hips": "Spine", "Spine": "Spine1", "Spine1": "Spine2", "Spine2": "Neck", "Neck": "Head", "Head": "HeadTop_End",
	"LeftShoulder": "LeftArm", "LeftArm": "LeftForeArm", "LeftForeArm": "LeftHand", "LeftHand": "LeftHandMiddle1",
	"RightShoulder": "RightArm", "RightArm": "RightForeArm", "RightForeArm": "RightHand", "RightHand": "RightHandMiddle1",
	"LeftUpLeg": "LeftLeg", "LeftLeg": "LeftFoot", "LeftFoot": "LeftToeBase", "LeftToeBase": "LeftToe_End",
	"RightUpLeg": "RightLeg", "RightLeg": "RightFoot", "RightFoot": "RightToeBase", "RightToeBase": "RightToe_End",
}

## Everything solve() needs about one skeleton, gathered once.
class Rig:
	var skel: Skeleton3D
	var count: int = 0
	var parent: PackedInt32Array = PackedInt32Array()
	var order: PackedInt32Array = PackedInt32Array() # parents before children
	var base_rot: Array[Quaternion] = []
	var base_pos: PackedVector3Array = PackedVector3Array()
	var aim: Dictionary = {} # short name -> [bone, child bone]
	var to_skel: Basis = Basis.IDENTITY # character space -> skeleton space (directions)
	var hips: int = -1
	var ground_y: float = 0.0 # lowest rest joint (toe tips), skeleton space
	var height: float = 1.0 # rest height of the joints, skeleton units

## Reads the skeleton. `model_root` is the imported character's root (the space whose +Z the character faces).
## With use_current, the base pose is the skeleton's current pose (e.g. a paused clip frame), otherwise the rest pose.
static func make_rig(skel: Skeleton3D, model_root: Node3D, use_current: bool = false) -> Rig:
	var r := Rig.new()
	r.skel = skel
	r.count = skel.get_bone_count()
	r.parent.resize(r.count)
	r.base_pos.resize(r.count)
	r.base_rot.resize(r.count)
	for i in r.count:
		r.parent[i] = skel.get_bone_parent(i)
		if use_current:
			r.base_rot[i] = skel.get_bone_pose_rotation(i)
			r.base_pos[i] = skel.get_bone_pose_position(i)
		else:
			var rest := skel.get_bone_rest(i)
			r.base_rot[i] = rest.basis.get_rotation_quaternion()
			r.base_pos[i] = rest.origin
	var seen := PackedByteArray()
	seen.resize(r.count)
	for i in r.count:
		_add_order(r, i, seen)
	for short: String in AIM_CHILD:
		var b := MixamoModel.bone(skel, short)
		var c := MixamoModel.bone(skel, String(AIM_CHILD[short]))
		if b >= 0 and c >= 0:
			r.aim[short] = [b, c]
	r.hips = MixamoModel.bone(skel, "Hips")
	var xf := MixamoModel.relative(skel, model_root)
	r.to_skel = xf.basis.orthonormalized().inverse()
	var lo := INF
	var hi := -INF
	for i in r.count:
		var y := skel.get_bone_global_rest(i).origin.y
		lo = minf(lo, y)
		hi = maxf(hi, y)
	r.ground_y = lo
	r.height = maxf(hi - lo, 0.001)
	return r

static func _add_order(r: Rig, i: int, seen: PackedByteArray) -> void:
	if seen[i] == 1:
		return
	var p := r.parent[i]
	if p >= 0:
		_add_order(r, p, seen)
	seen[i] = 1
	r.order.append(i)

## Solves a pose. `dirs`: short bone name -> Vector3 direction (character space). `hips_offset`: added to the hips position
## (character space, skeleton units). Returns the skeleton-space global transform of every bone (index -> Transform3D) after
## writing the local rotations (and the hips position) into the skeleton, scaled by `weight` (0 = base pose, 1 = full pose).
static func apply(r: Rig, dirs: Dictionary, hips_offset: Vector3 = Vector3.ZERO, weight: float = 1.0) -> Array[Transform3D]:
	var g: Array[Transform3D] = []
	g.resize(r.count)
	var target_by_bone := {}
	for short: String in dirs:
		if r.aim.has(short):
			var pair: Array = r.aim[short]
			target_by_bone[int(pair[0])] = [int(pair[1]), (r.to_skel * (dirs[short] as Vector3)).normalized()]
	var w := clampf(weight, 0.0, 1.0)
	for i in r.order:
		var p := r.parent[i]
		var pg := g[p] if p >= 0 else Transform3D.IDENTITY
		var pos := r.base_pos[i]
		if i == r.hips:
			pos += (r.to_skel * hips_offset) * w if p < 0 else Vector3.ZERO
		var basis := pg.basis * Basis(r.base_rot[i])
		if target_by_bone.has(i):
			var row: Array = target_by_bone[i]
			var child_local := r.base_pos[int(row[0])]
			if child_local.length_squared() > 1.0e-10:
				var cur := (basis * child_local).normalized()
				var want: Vector3 = row[1]
				if cur.dot(want) < 0.99999:
					var q := Quaternion(cur, want) if cur.dot(want) > -0.9999 else Quaternion(basis.x.normalized(), PI)
					if w < 1.0:
						q = Quaternion.IDENTITY.slerp(q, w)
					basis = Basis(q) * basis
		var gi := Transform3D(basis, pg * pos)
		g[i] = gi
		var local_b := pg.basis.inverse() * basis
		r.skel.set_bone_pose_rotation(i, local_b.get_rotation_quaternion())
		if i == r.hips:
			r.skel.set_bone_pose_position(i, pos)
	return g

## Mixes two direction sets (missing keys keep the other set's value). t = 0 -> a, 1 -> b.
static func mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for key: String in a:
		var va: Vector3 = a[key]
		out[key] = va.lerp(b[key] as Vector3, t).normalized() if b.has(key) else va
	for key: String in b:
		if not out.has(key):
			out[key] = b[key]
	return out

## Turns the listed directions about the character's X axis (positive = towards +Z: a deeper bow) by `angle` radians.
static func bow(dirs: Dictionary, names: Array, angle: float) -> void:
	var q := Basis(Vector3.RIGHT, angle)
	for n: String in names:
		if dirs.has(n):
			dirs[n] = q * (dirs[n] as Vector3)

## Mirror of a direction set for the other side (left <-> right names, x flipped).
static func mirrored(dirs: Dictionary) -> Dictionary:
	var out := {}
	for key: String in dirs:
		var v: Vector3 = dirs[key]
		var k2 := key
		if key.begins_with("Left"):
			k2 = "Right" + key.substr(4)
		elif key.begins_with("Right"):
			k2 = "Left" + key.substr(5)
		out[k2] = Vector3(-v.x, v.y, v.z)
	return out
