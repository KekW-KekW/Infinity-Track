extends RefCounted
## Helpers for enemies that wear a Mixamo character (zombie_enemy.gd, mannequin_enemy.gd).
## Height and footing come from the skeleton, because skinned mesh bounds are unreliable across FBX files.

static func skeleton_of(root: Node) -> Skeleton3D:
	var found := root.find_children("*", "Skeleton3D", true, false)
	return found[0] if not found.is_empty() else null

## Bone index by Mixamo name, ignoring the "mixamorig:" / "mixamorig1_" style prefix.
static func bone(skel: Skeleton3D, short_name: String) -> int:
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		if n == short_name or n.ends_with(":" + short_name) or (n.begins_with("mixamorig") and n.ends_with("_" + short_name)):
			return i
	return -1

## Transform of `n` relative to `top` (works outside the scene tree).
static func relative(n: Node, top: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur := n
	while cur != null and cur != top:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

## Wraps the character in a holder scaled to `height` metres with its feet at y=0.
static func fit(inst: Node3D, height: float) -> Node3D:
	var skel := skeleton_of(inst)
	var xf := relative(skel, inst)
	var lo := INF
	var hi := -INF
	for i in skel.get_bone_count():
		var y := (xf * skel.get_bone_global_rest(i)).origin.y
		lo = minf(lo, y)
		hi = maxf(hi, y)
	if bone(skel, "HeadTop_End") < 0:
		hi += (hi - lo) * 0.07
	var s := height / maxf(hi - lo, 0.001)
	var holder := Node3D.new()
	holder.scale = Vector3.ONE * s
	holder.position.y = -lo * s
	holder.add_child(inst)
	return holder

## Gives this instance its own copies of the materials so it can flash on its own; returns them.
static func own_materials(inst: Node) -> Array[StandardMaterial3D]:
	var out: Array[StandardMaterial3D] = []
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s) as StandardMaterial3D
			if m == null:
				continue
			var copy := m.duplicate() as StandardMaterial3D
			mi.set_surface_override_material(s, copy)
			out.append(copy)
	return out

## Attack telegraph: tints the whole body, `v` from 0 (off) to 1.
static func glow(mats: Array[StandardMaterial3D], color: Color, v: float) -> void:
	for m in mats:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = v
