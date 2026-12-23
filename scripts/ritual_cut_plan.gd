extends RefCounted
## What the butcher cuts, in what order, and where the blade passes: one list of steps per Wildgrass creature.
##
##   var steps := CutPlan.steps_for(creature)          [{id, prompt, kind ("limb" / "leg" / "head"), part, side, ...}]
##   var pieces := CutPlan.pieces_for(creature, step)  what ritual_gore.sever() takes, built from the creature as it is now
##
## Limbs are separate parts: the blade passes a short way out from the joint, across the limb. Legs are modelled into the
## body mesh, so a leg is the group of body pieces a rule picks, cut by a fixed plane. The head comes off along a neck plane
## that also takes whatever the body has above it near the neck.

const Slicer := preload("res://scripts/ritual_slicer.gd")

## Share of a limb's length left on the body as a stump.
const STUMP := 0.24

## Legs: which pieces of the body mesh form a leg on side sx (+1 / -1), and the cut. A piece belongs to the leg when its
## middle is at least min_x out to that side (and passes the other limits); p / n = the cut plane for the +X side (mirrored
## for -X), n pointing at the half that comes off. drop = how far the body sinks once both legs are gone.
const LEGS := {
	"cindrake": {"min_x": 0.1, "max_y": 0.62, "p": Vector3(0, 0.36, 0), "n": Vector3(0, -1, 0), "drop": 0.3},
	"rimewing": {"min_x": 0.1, "max_y": 0.7, "p": Vector3(0, 0.42, 0), "n": Vector3(0, -1, 0), "drop": 0.36},
	"sootfist": {"min_x": 0.1, "max_y": 0.45, "p": Vector3(0, 0.24, 0), "n": Vector3(0, -1, 0), "drop": 0.2},
	"tidewyrm": {"min_x": 0.12, "max_y": 0.36, "min_z": 0.0, "p": Vector3(0, 0.12, 0.2), "n": Vector3(0, -0.35, 1), "drop": 0.0},
	"cragback": {"min_x": 0.15, "max_y": 0.52, "p": Vector3(0, 0.28, 0), "n": Vector3(0, -1, 0), "drop": 0.24},
	"gloopcap": {"min_x": 0.2, "min_z": 0.36, "max_y": 0.25, "min_h": 0.1, "p": Vector3(0, 0, 0.33), "n": Vector3(0, 0, 1), "drop": 0.0},
	"jelliback": {"min_x": 0.2, "max_y": 0.12, "min_z": 0.1, "p": Vector3(0.22, 0, 0.1), "n": Vector3(1, 0, 0.3), "drop": 0.0},
	"nibbloaf": {"min_x": 0.2, "min_z": 0.3, "max_y": 0.25, "p": Vector3(0, 0, 0.27), "n": Vector3(0, 0, 1), "drop": 0.0},
	"chillump": {"min_x": 0.05, "max_y": 0.12, "min_z": 0.2, "p": Vector3(0, 0, 0.16), "n": Vector3(0, 0, 1), "drop": 0.0},
	"wispaw": {"min_x": 0.1, "max_y": 0.6, "p": Vector3(0, 0.3, 0), "n": Vector3(0, -1, 0), "drop": 0.26, "four": true},
}

## Neck: point and direction of the cut in the creature's own space (n points at the head), and how far from the point
## body and head pieces are still cut through (pieces further off stay whole on their side).
const NECK := {
	"cindrake": {"p": Vector3(0, 1.1, 0.09), "n": Vector3(0, 1, 0), "reach": 0.24},
	"tidewyrm": {"p": Vector3(0, 0.68, 0.08), "n": Vector3(0, 1, 0.15), "reach": 0.5},
	"cragback": {"p": Vector3(0, 0.72, 0.36), "n": Vector3(0, 0.2, 1), "reach": 0.36},
	"rimewing": {"p": Vector3(0, 1.1, 0.16), "n": Vector3(0, 1, 0.1), "reach": 0.24},
	"gloopcap": {"p": Vector3(0, 0.5, 0.05), "n": Vector3(0, 1, 0), "reach": 0.7},
	"sootfist": {"p": Vector3(0, 0.86, 0.05), "n": Vector3(0, 1, 0), "reach": 0.32},
	"jelliback": {"p": Vector3(0, 0.6, 0.12), "n": Vector3(0, 0.75, 0.66), "reach": 0.3},
	"nibbloaf": {"p": Vector3(0, 0.72, 0.06), "n": Vector3(0, 1, 0), "reach": 0.42},
	"chillump": {"p": Vector3(0, 0.6, 0.03), "n": Vector3(0, 1, 0), "reach": 0.46},
	"wispaw": {"p": Vector3(0, 0.7, 0.36), "n": Vector3(0, 0.45, 0.9), "reach": 0.32},
}

## Pieces of the head are cut through only this close to the neck point; whiskers, snouts and ears hanging lower leave whole.
const HEAD_REACH := 0.2

## What is inside: bone (0..1) and jelly (0..1).
const INSIDE := {
	"cindrake": [1.0, 0.0], "tidewyrm": [0.9, 0.0], "cragback": [1.0, 0.0], "rimewing": [1.0, 0.0], "gloopcap": [0.0, 1.0],
	"sootfist": [1.0, 0.0], "jelliback": [0.6, 0.35], "nibbloaf": [1.0, 0.0], "chillump": [0.0, 0.8], "wispaw": [1.0, 0.0],
}

## Limbs in the order they come off, with the words of the prompt.
const LIMBS := [
	["Tail", "SEVER THE TAIL", 0],
	["WingL", "SEVER A WING", -1], ["WingR", "SEVER THE OTHER WING", 1],
	["GillL", "SEVER A GILL FRILL", -1], ["GillR", "SEVER THE OTHER GILL FRILL", 1],
	["ArmL", "SEVER AN ARM", -1], ["ArmR", "SEVER THE OTHER ARM", 1],
]

static func inside(kind: String) -> Array:
	return INSIDE.get(kind, [1.0, 0.0])

## The steps of the rite for this creature.
static func steps_for(creature: Node3D) -> Array[Dictionary]:
	var kind := str(creature.get("kind"))
	var parts: Dictionary = creature.get("parts")
	var out: Array[Dictionary] = []
	for l: Array in LIMBS:
		if parts.has(l[0]):
			out.append({"id": str(l[0]).to_lower(), "prompt": l[1], "kind": "limb", "part": l[0], "side": l[2]})
	var rule: Dictionary = LEGS.get(kind, {})
	if not rule.is_empty():
		if bool(rule.get("four", false)):
			out.append({"id": "leg_fl", "prompt": "SEVER A FORELEG", "kind": "leg", "side": -1, "front": 1})
			out.append({"id": "leg_fr", "prompt": "SEVER THE OTHER FORELEG", "kind": "leg", "side": 1, "front": 1})
			out.append({"id": "leg_hl", "prompt": "SEVER A HIND LEG", "kind": "leg", "side": -1, "front": -1})
			out.append({"id": "leg_hr", "prompt": "SEVER THE LAST LEG", "kind": "leg", "side": 1, "front": -1, "last_leg": true})
		else:
			out.append({"id": "leg_l", "prompt": "SEVER A LEG", "kind": "leg", "side": -1, "front": 0})
			out.append({"id": "leg_r", "prompt": "SEVER THE OTHER LEG", "kind": "leg", "side": 1, "front": 0, "last_leg": true})
	out.append({"id": "head", "prompt": "TAKE THE HEAD", "kind": "head", "side": 0})
	return out

## How far the body sinks when its last leg is gone (in the creature's own units).
static func leg_drop(kind: String) -> float:
	return float((LEGS.get(kind, {}) as Dictionary).get("drop", 0.0))

## Where a step's cut happens, in the creature's rig space (for the butcher's stance and the camera) before it is made.
static func target_of(creature: Node3D, step: Dictionary) -> Vector3:
	var kind := str(creature.get("kind"))
	var parts: Dictionary = creature.get("parts")
	var rig := creature.get("rig") as Node3D
	match str(step["kind"]):
		"limb":
			var part := parts.get(step["part"]) as MeshInstance3D
			if part == null:
				return Vector3(0, 0.5, 0)
			var pl := _limb_plane(part)
			return rig.global_transform.affine_inverse() * (part.global_transform * (pl.normal * pl.d))
		"leg":
			var rule: Dictionary = LEGS[kind]
			var sx := float(step["side"])
			var isl := _leg_islands(parts["Body"] as MeshInstance3D, rule, sx, int(step.get("front", 0)))
			var mid := Vector3.ZERO
			var n := 0
			for s: Dictionary in isl:
				mid += (s["bb"] as AABB).get_center()
				n += 1
			if n == 0:
				return Vector3(0.2 * sx, 0.2, 0.1)
			mid /= float(n)
			var plane := _leg_plane(rule, sx)
			return mid - plane.normal * plane.distance_to(mid)
		_:
			return (NECK.get(kind, {"p": Vector3(0, 0.8, 0)}) as Dictionary)["p"]

## The pieces to hand to ritual_gore.sever() for a step, from the creature's meshes as they are now.
static func pieces_for(creature: Node3D, step: Dictionary) -> Array:
	var kind := str(creature.get("kind"))
	var parts: Dictionary = creature.get("parts")
	match str(step["kind"]):
		"limb":
			var part := parts.get(step["part"]) as MeshInstance3D
			if part == null or part.mesh == null:
				return []
			return [{"part": part, "plane": _limb_plane(part), "children": true}]
		"leg":
			var body := parts["Body"] as MeshInstance3D
			var rule: Dictionary = LEGS[kind]
			var sx := float(step["side"])
			var arr := body.mesh.surface_get_arrays(0)
			var chosen := _leg_islands(body, rule, sx, int(step.get("front", 0)))
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var mask := PackedByteArray()
			mask.resize(v.size())
			mask.fill(0)
			for s: Dictionary in chosen:
				for i in (s["verts"] as PackedInt32Array):
					mask[i] = 1
			return [{"part": body, "plane": _leg_plane(rule, sx), "mask": mask, "children": false}]
		_:
			return _head_pieces(creature, kind, parts)

## Across the limb, a stump's length out from its joint. The limb's own mesh is modelled round its joint (the origin).
static func _limb_plane(part: MeshInstance3D) -> Plane:
	var v: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var mid := Vector3.ZERO
	for p in v:
		mid += p
	mid /= float(maxi(v.size(), 1))
	var axis := mid.normalized() if mid.length() > 0.01 else Vector3.DOWN
	var lo := INF
	var hi := -INF
	for p in v:
		var d := p.dot(axis)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	return Plane(axis, lerpf(maxf(lo, 0.0), hi, STUMP))

static func _leg_plane(rule: Dictionary, sx: float) -> Plane:
	var p: Vector3 = rule["p"]
	var n: Vector3 = rule["n"]
	p.x *= sx
	n.x *= sx
	n = n.normalized()
	return Plane(n, n.dot(p))

static func _leg_islands(body: MeshInstance3D, rule: Dictionary, sx: float, front: int) -> Array:
	var out := []
	if body == null or body.mesh == null:
		return out
	for s: Dictionary in Slicer.islands(body.mesh.surface_get_arrays(0)):
		var bb: AABB = s["bb"]
		var cen: Vector3 = s["cen"]
		if cen.x * sx < float(rule["min_x"]):
			continue
		if bb.end.y > float(rule.get("max_y", 99.0)):
			continue
		if rule.has("min_z") and cen.z < float(rule["min_z"]):
			continue
		if rule.has("min_h") and bb.size.y < float(rule["min_h"]):
			continue
		if front != 0 and cen.z * float(front) < 0.0:
			continue
		out.append(s)
	return out

static func _plane_in(part: Node3D, rig: Node3D, p: Vector3, n: Vector3) -> Plane:
	# rig space -> the part's own space
	var to_part := part.global_transform.affine_inverse() * rig.global_transform
	var lp := to_part * p
	var ln := (to_part.basis.inverse().transposed() * n).normalized()
	return Plane(ln, ln.dot(lp))

## Mask of the pieces of `part` the neck plane goes through: those with something on `near_side` of the plane close to the
## neck. near_side +1: pieces reaching past the plane near the neck (the body's top); -1: pieces dipping below it there
## (the root of the head).
static func _neck_mask(part: MeshInstance3D, plane: Plane, at: Vector3, reach: float, near_side: float) -> PackedByteArray:
	var arr := part.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var mask := PackedByteArray()
	mask.resize(v.size())
	mask.fill(0)
	for s: Dictionary in Slicer.islands(arr):
		var mid := Vector3.ZERO
		var n := 0
		for i in (s["verts"] as PackedInt32Array):
			if plane.distance_to(v[i]) * near_side > 0.0:
				mid += v[i]
				n += 1
		if n == 0:
			continue
		mid /= float(n)
		if mid.distance_to(at) <= reach:
			for i in (s["verts"] as PackedInt32Array):
				mask[i] = 1
	return mask

static func _head_pieces(creature: Node3D, kind: String, parts: Dictionary) -> Array:
	var rig := creature.get("rig") as Node3D
	var rule: Dictionary = NECK.get(kind, {"p": Vector3(0, 0.8, 0), "n": Vector3.UP, "reach": 0.3})
	var p: Vector3 = rule["p"]
	var n: Vector3 = (rule["n"] as Vector3).normalized()
	var reach: float = rule["reach"]
	var out := []
	var head := parts.get("Head") as MeshInstance3D
	if head != null and head.mesh != null and head.visible:
		var hp := _plane_in(head, rig, p, n)
		var at := head.global_transform.affine_inverse() * (rig.global_transform * p)
		var sc := head.global_transform.basis.get_scale().x / maxf(rig.global_transform.basis.get_scale().x, 0.0001)
		# pieces of the head away from the neck (snout, ears, horns) leave whole, even where they hang below the cut
		out.append({"part": head, "plane": hp, "mask": _neck_mask(head, hp, at, minf(reach, HEAD_REACH) / sc, -1.0), "loose_rest": true, "children": true})
	var body := parts.get("Body") as MeshInstance3D
	if body != null and body.mesh != null:
		var bp := _plane_in(body, rig, p, n)
		var at2 := body.global_transform.affine_inverse() * (rig.global_transform * p)
		out.append({"part": body, "plane": bp, "mask": _neck_mask(body, bp, at2, reach, 1.0), "children": head == null})
	# whatever else sits on the head end (a mushroom cap) leaves with it, whole
	for extra: String in ["Cap"]:
		var e := parts.get(extra) as MeshInstance3D
		if e != null and e.mesh != null and e.visible:
			out.append({"part": e, "plane": Plane(Vector3.UP, -100.0), "children": true})
	return out
