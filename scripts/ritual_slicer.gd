extends RefCounted
## Mesh cutting for the Ritual Room: splits a triangle mesh along a plane and closes both halves with a cross-section.
##
## Works on the arrays the Wildgrass creatures are built from (vertex, normal, colour, index; one surface). A creature part
## is many overlapping closed shapes (blobs, tubes, fins), so a cut leaves several rings: each ring is closed with its own
## fan of triangles, the largest one flagged as the limb's main section (bone and marrow are drawn there).
##
##   var cut := Slicer.slice(mesh.surface_get_arrays(0), Plane(normal, distance))
##   cut.neg / cut.pos        mesh arrays of the two halves ([] when a half is empty); pos = the side the normal points to
##   cut.cap_neg / cut.cap_pos  cross-section arrays for each half (vertex, normal, colour, uv, uv2)
##   cut.loops                rings of the cut, largest first: {cen, area, radius, col, main}
##
## Cross-section vertex data read by flesh_cap.gdshader: UV.x = 0 at the middle of a ring .. 1 at the skin, UV.y = 1 on a
## main section; UV2 = position on the cut plane in metres; COLOR.rgb = skin colour at the rim, COLOR.a = ring radius / 0.5 m.

## One half of a cut while it is being built.
class Side:
	var sv: PackedVector3Array
	var sn: PackedVector3Array
	var sc: PackedColorArray
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var map: Dictionary = {}

	func _init(src_v: PackedVector3Array, src_n: PackedVector3Array, src_c: PackedColorArray) -> void:
		sv = src_v
		sn = src_n
		sc = src_c

	## Index, in this half, of vertex `i` of the uncut mesh.
	func old(i: int) -> int:
		var j: int = map.get(i, -1)
		if j < 0:
			j = v.size()
			v.append(sv[i])
			n.append(sn[i])
			c.append(sc[i])
			map[i] = j
		return j

	func add(p: Vector3, nr: Vector3, col: Color) -> int:
		v.append(p)
		n.append(nr)
		c.append(col)
		return v.size() - 1

	func tri(a: int, b: int, e: int) -> void:
		ix.append(a)
		ix.append(b)
		ix.append(e)

	func arrays() -> Array:
		if ix.is_empty():
			return []
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = ix
		return arr

static func _find(parent: PackedInt32Array, a: int) -> int:
	while parent[a] != a:
		parent[a] = parent[parent[a]]
		a = parent[a]
	return a

## Connected pieces of a mesh: [{verts: PackedInt32Array, bb: AABB, cen: Vector3}], largest first.
static func islands(arr: Array) -> Array:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var parent := PackedInt32Array()
	parent.resize(v.size())
	for i in v.size():
		parent[i] = i
	for t in range(0, ix.size(), 3):
		var a := _find(parent, ix[t])
		var b := _find(parent, ix[t + 1])
		var e := _find(parent, ix[t + 2])
		parent[b] = a
		parent[e] = a
	var groups := {}
	for i in v.size():
		var r := _find(parent, i)
		if not groups.has(r):
			groups[r] = []
		(groups[r] as Array).append(i)
	var out := []
	for r in groups:
		var ids: Array = groups[r]
		var bb := AABB(v[ids[0]], Vector3.ZERO)
		var cen := Vector3.ZERO
		for i in ids:
			bb = bb.expand(v[i])
			cen += v[i]
		out.append({"verts": PackedInt32Array(ids), "bb": bb, "cen": cen / float(ids.size())})
	out.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return (p["verts"] as PackedInt32Array).size() > (q["verts"] as PackedInt32Array).size())
	return out

## Per-vertex mask (1 = may be cut) of the islands `pick` accepts. pick(island: Dictionary) -> bool.
static func island_mask(arr: Array, isl: Array, pick: Callable) -> PackedByteArray:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var mask := PackedByteArray()
	mask.resize(v.size())
	mask.fill(0)
	for s: Dictionary in isl:
		if bool(pick.call(s)):
			for i in (s["verts"] as PackedInt32Array):
				mask[i] = 1
	return mask

## Cuts `arr` along `plane`. With a mask only the marked vertices' triangles are cut; the rest stays whole on the negative
## half (or, with rest_to_pos, leaves whole with the positive half).
static func slice(arr: Array, plane: Plane, mask: PackedByteArray = PackedByteArray(), rest_to_pos: bool = false) -> Dictionary:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var masked := mask.size() == v.size()
	var d := PackedFloat32Array()
	d.resize(v.size())
	for i in v.size():
		var dist := plane.distance_to(v[i])
		d[i] = dist if absf(dist) > 0.00002 else 0.00002 # a vertex never sits exactly on the plane
	var neg := Side.new(v, n, c)
	var pos := Side.new(v, n, c)
	var seg := PackedVector3Array()
	var seg_col := PackedColorArray()
	for t in range(0, ix.size(), 3):
		var a := ix[t]
		var b := ix[t + 1]
		var e := ix[t + 2]
		if masked and mask[a] == 0:
			var keep := pos if rest_to_pos else neg
			keep.tri(keep.old(a), keep.old(b), keep.old(e))
			continue
		var sa := d[a] > 0.0
		var sb := d[b] > 0.0
		var se := d[e] > 0.0
		if sa == sb and sb == se:
			var whole := pos if sa else neg
			whole.tri(whole.old(a), whole.old(b), whole.old(e))
			continue
		# turn the triangle so that `a` is the corner alone on its side (the winding stays)
		if sb != sa and sb != se:
			var tmp := a
			a = b
			b = e
			e = tmp
		elif se != sa and se != sb:
			var tmp2 := a
			a = e
			e = b
			b = tmp2
		var tb := d[a] / (d[a] - d[b])
		var te := d[a] / (d[a] - d[e])
		var p_b := v[a].lerp(v[b], tb)
		var p_e := v[a].lerp(v[e], te)
		var n_b := n[a].lerp(n[b], tb).normalized()
		var n_e := n[a].lerp(n[e], te).normalized()
		var c_b := c[a].lerp(c[b], tb)
		var c_e := c[a].lerp(c[e], te)
		var lone := pos if d[a] > 0.0 else neg
		var rest := neg if d[a] > 0.0 else pos
		lone.tri(lone.old(a), lone.add(p_b, n_b, c_b), lone.add(p_e, n_e, c_e))
		var r0 := rest.add(p_b, n_b, c_b)
		var r1 := rest.old(b)
		var r2 := rest.old(e)
		var r3 := rest.add(p_e, n_e, c_e)
		rest.tri(r0, r1, r2)
		rest.tri(r0, r2, r3)
		seg.append(p_b)
		seg.append(p_e)
		seg_col.append(c_b)
		seg_col.append(c_e)
	var loops := _loops(seg, seg_col)
	return {
		"neg": neg.arrays(),
		"pos": pos.arrays(),
		"loops": loops,
		"cap_neg": _cap(seg, seg_col, loops, plane, 1.0),
		"cap_pos": _cap(seg, seg_col, loops, plane, -1.0),
	}

## Groups the cut's edge segments into rings (pieces that touch), largest area first.
static func _loops(seg: PackedVector3Array, seg_col: PackedColorArray) -> Array:
	if seg.is_empty():
		return []
	var ids := {}
	var parent := PackedInt32Array()
	var vid := PackedInt32Array()
	vid.resize(seg.size())
	for i in seg.size():
		var key := Vector3i((seg[i] * 8000.0).round())
		var id: int = ids.get(key, -1)
		if id < 0:
			id = parent.size()
			parent.append(id)
			ids[key] = id
		vid[i] = id
	for s in range(0, seg.size(), 2):
		var ra := _find(parent, vid[s])
		var rb := _find(parent, vid[s + 1])
		if ra != rb:
			parent[rb] = ra
	var groups := {}
	for s in range(0, seg.size(), 2):
		var r := _find(parent, vid[s])
		if not groups.has(r):
			groups[r] = []
		(groups[r] as Array).append(s)
	var out := []
	for r in groups:
		var segs: Array = groups[r]
		var cen := Vector3.ZERO
		var total := 0.0
		var col := Color(0, 0, 0, 0)
		for s: int in segs:
			var l := seg[s].distance_to(seg[s + 1])
			cen += (seg[s] + seg[s + 1]) * 0.5 * l
			col += (seg_col[s] + seg_col[s + 1]) * 0.5 * l
			total += l
		if total < 0.0005:
			continue
		cen /= total
		col = col * (1.0 / total)
		var area := 0.0
		var rad := 0.0
		for s: int in segs:
			area += (seg[s] - cen).cross(seg[s + 1] - cen).length() * 0.5
			rad += seg[s].distance_to(cen) + seg[s + 1].distance_to(cen)
		rad /= float(segs.size() * 2)
		out.append({"cen": cen, "area": area, "radius": rad, "col": col, "segs": segs, "main": false})
	out.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return float(p["area"]) > float(q["area"]))
	for i in out.size():
		# the widest ring is the limb itself; another ring nearly as wide (two legs cut at once) counts too
		out[i]["main"] = i == 0 or float(out[i]["area"]) > float(out[0]["area"]) * 0.55
	return out

## Cross-section for one half. facing = +1: faces along the plane normal (the half that stays), -1: the other way.
static func _cap(seg: PackedVector3Array, seg_col: PackedColorArray, loops: Array, plane: Plane, facing: float) -> Array:
	if loops.is_empty():
		return []
	var nrm := plane.normal * facing
	var ux := plane.normal.cross(Vector3.UP if absf(plane.normal.y) < 0.9 else Vector3.RIGHT).normalized()
	var uy := plane.normal.cross(ux)
	var origin := plane.normal * plane.d
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	for k in loops.size():
		var lp: Dictionary = loops[k]
		var off := nrm * (0.0005 + 0.0008 * k) # smaller rings lie on top of the wide one
		var cen: Vector3 = lp["cen"]
		var flag := 1.0 if bool(lp["main"]) else 0.0
		var rad_a := clampf(float(lp["radius"]) / 0.5, 0.02, 1.0)
		var col_c: Color = lp["col"]
		col_c.a = rad_a
		for s: int in (lp["segs"] as Array):
			var p := seg[s]
			var q := seg[s + 1]
			var cp := seg_col[s]
			var cq := seg_col[s + 1]
			var cr := (p - cen).cross(q - cen)
			if cr.length_squared() < 1e-16:
				continue
			if cr.dot(nrm) > 0.0: # front faces are wound clockwise
				var tp := p
				p = q
				q = tp
				var tc := cp
				cp = cq
				cq = tc
			cp.a = rad_a
			cq.a = rad_a
			v.append(cen + off)
			v.append(p + off)
			v.append(q + off)
			n.append(nrm)
			n.append(nrm)
			n.append(nrm)
			c.append(col_c)
			c.append(cp)
			c.append(cq)
			uv.append(Vector2(0.0, flag))
			uv.append(Vector2(1.0, flag))
			uv.append(Vector2(1.0, flag))
			for w: Vector3 in [cen, p, q]:
				uv2.append(Vector2((w - origin).dot(ux), (w - origin).dot(uy)))
	if v.is_empty():
		return []
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	return arr

static func to_mesh(arr: Array) -> ArrayMesh:
	if arr.is_empty():
		return null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Middle of a half's vertices (used as the pivot of a cut-off part).
static func centroid(arr: Array) -> Vector3:
	if arr.is_empty():
		return Vector3.ZERO
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bb := AABB(v[0], Vector3.ZERO)
	for p in v:
		bb = bb.expand(p)
	return bb.get_center()

static func bounds(arr: Array) -> AABB:
	if arr.is_empty():
		return AABB()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bb := AABB(v[0], Vector3.ZERO)
	for p in v:
		bb = bb.expand(p)
	return bb
