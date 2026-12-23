extends RefCounted
## Mesh building blocks of the Kaiju Car (kaiju_car_1): everything in that car is built in code.
##   SkinBuf  one skinned surface under construction (the kaiju's body, its dorsal plates). Every vertex carries two
##            bones, its rest position (CUSTOM0.xyz, so the hide pattern stays glued to the skin while it bends) and
##            paint channels for the shaders.
##   loft()   a closed tube skinned along a chain of bones: Catmull-Rom centre line, separate dorsal / ventral / side
##            radii, a superellipse section, a displacement callback for muscles, brows and scutes.
##   Geo      a static batch (city buildings, props): boxes, bevelled slabs, tubes, cones, lattice members.

# ---------------------------------------------------------------- skinned surfaces

class SkinBuf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var c0 := PackedFloat32Array()
	var bn := PackedInt32Array()
	var bw := PackedFloat32Array()
	var idx := PackedInt32Array()

	func count() -> int:
		return v.size()

	## custom = what goes to CUSTOM0.w (the plates use it for their place along the back).
	func add(p: Vector3, nrm: Vector3, uv_a: Vector2, uv_b: Vector2, c: Color, custom: float, b0: int, b1: int = -1, w1: float = 0.0) -> int:
		var i := v.size()
		v.append(p)
		n.append(nrm)
		uv.append(uv_a)
		uv2.append(uv_b)
		col.append(c)
		c0.append(p.x)
		c0.append(p.y)
		c0.append(p.z)
		c0.append(custom)
		if b1 < 0 or w1 <= 0.001:
			bn.append_array(PackedInt32Array([b0, 0, 0, 0]))
			bw.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
		elif w1 >= 0.999:
			bn.append_array(PackedInt32Array([b1, 0, 0, 0]))
			bw.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
		else:
			bn.append_array(PackedInt32Array([b0, b1, 0, 0]))
			bw.append_array(PackedFloat32Array([1.0 - w1, w1, 0.0, 0.0]))
		return i

	## Triangle that faces along `out` (Godot front faces are clockwise).
	func tri(a: int, b: int, c: int, out: Vector3) -> void:
		var g := (v[b] - v[a]).cross(v[c] - v[a])
		if g.dot(out) > 0.0:
			idx.append(a)
			idx.append(c)
			idx.append(b)
		else:
			idx.append(a)
			idx.append(b)
			idx.append(c)

	func mesh() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_CUSTOM0] = c0
		arr[Mesh.ARRAY_BONES] = bn
		arr[Mesh.ARRAY_WEIGHTS] = bw
		arr[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		return m

## One cross-section of a loft, handed to the shape / paint callbacks.
class Ring:
	var c: Vector3
	var t: Vector3
	var up: Vector3
	var side: Vector3
	var rx: float
	var rd: float
	var rv: float
	var ex: float
	var bone_a: int
	var bone_b: int
	var wb: float
	## Metres along the loft from its first key, and the same as a 0..1 share.
	var s: float
	var f: float
	## Which key span this ring sits in, and how far through it.
	var span: int
	var span_f: float
	## 0 on the body of the loft, up to 1 at the tip of a rounded end.
	var cap: float

static func _cr(p0: Variant, p1: Variant, p2: Variant, p3: Variant, t: float) -> Variant:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3)

static func _cr_tan(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	return 0.5 * ((p2 - p0) + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * 2.0 * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * 3.0 * t2)

## Rings along a chain of keys. A key is {p, rx, rd, rv, bone} with optional ex (superellipse power, 2 = ellipse) and
## up (dorsal hint). `per_span` rings are laid between two keys; the bones blend smoothly from one key to the next.
static func rings_from_keys(keys: Array, per_span: int, up_hint: Vector3, cap_start: float = 0.0, cap_end: float = 0.0, cap_rings: int = 5) -> Array:
	var out: Array = []
	var nk := keys.size()
	var total := 0.0
	var last := Vector3.ZERO
	var prev_up := up_hint
	for k in nk - 1:
		var k0: Dictionary = keys[maxi(k - 1, 0)]
		var k1: Dictionary = keys[k]
		var k2: Dictionary = keys[k + 1]
		var k3: Dictionary = keys[mini(k + 2, nk - 1)]
		var steps := per_span if k < nk - 2 else per_span + 1
		for i in steps:
			var t := float(i) / float(per_span)
			var r := Ring.new()
			r.c = _cr(k0["p"], k1["p"], k2["p"], k3["p"], t)
			r.t = _cr_tan(k0["p"], k1["p"], k2["p"], k3["p"], t).normalized()
			var hint: Vector3 = (k1.get("up", up_hint) as Vector3).lerp(k2.get("up", up_hint) as Vector3, t)
			var u := hint - r.t * hint.dot(r.t)
			if u.length() < 0.05:
				u = prev_up - r.t * prev_up.dot(r.t)
			r.up = u.normalized()
			prev_up = r.up
			r.side = r.up.cross(r.t).normalized()
			r.rx = maxf(float(_cr(float(k0["rx"]), float(k1["rx"]), float(k2["rx"]), float(k3["rx"]), t)), 0.001)
			r.rd = maxf(float(_cr(float(k0["rd"]), float(k1["rd"]), float(k2["rd"]), float(k3["rd"]), t)), 0.001)
			r.rv = maxf(float(_cr(float(k0["rv"]), float(k1["rv"]), float(k2["rv"]), float(k3["rv"]), t)), 0.001)
			r.ex = lerpf(float(k1.get("ex", 2.0)), float(k2.get("ex", 2.0)), t)
			r.bone_a = int(k1["bone"])
			r.bone_b = int(k2["bone"])
			r.wb = t * t * (3.0 - 2.0 * t) if r.bone_a != r.bone_b else 0.0
			if not out.is_empty():
				total += r.c.distance_to(last)
			last = r.c
			r.s = total
			r.span = k
			r.span_f = t
			out.append(r)
	for r: Ring in out:
		r.f = r.s / maxf(total, 0.0001)
	# rounded ends: the section shrinks along a quarter circle
	if cap_end > 0.0:
		var e: Ring = out[out.size() - 1]
		for i in range(1, cap_rings + 1):
			var a := float(i) / float(cap_rings) * PI * 0.5
			out.append(_cap_ring(e, cap_end * sin(a), maxf(cos(a), 0.02), float(i) / float(cap_rings), e.s + cap_end * sin(a)))
	if cap_start > 0.0:
		var b: Ring = out[0]
		for i in range(1, cap_rings + 1):
			var a := float(i) / float(cap_rings) * PI * 0.5
			out.push_front(_cap_ring(b, -cap_start * sin(a), maxf(cos(a), 0.02), float(i) / float(cap_rings), b.s - cap_start * sin(a)))
	return out

static func _cap_ring(src: Ring, along: float, shrink: float, cap: float, s: float) -> Ring:
	var r := Ring.new()
	r.c = src.c + src.t * along
	r.t = src.t
	r.up = src.up
	r.side = src.side
	r.rx = src.rx * shrink
	r.rd = src.rd * shrink
	r.rv = src.rv * shrink
	r.ex = src.ex
	r.bone_a = src.bone_a
	r.bone_b = src.bone_b
	r.wb = src.wb
	r.s = s
	r.f = src.f
	r.span = src.span
	r.span_f = src.span_f
	r.cap = cap
	return r

## Unit offset of a section point: theta 0 = dorsal, PI/2 = the ring's side vector, PI = ventral.
static func section(r: Ring, theta: float) -> Vector3:
	var s := sin(theta)
	var c := cos(theta)
	var e := 2.0 / maxf(r.ex, 0.5)
	var sx := signf(s) * pow(absf(s), e)
	var sy := signf(c) * pow(absf(c), e)
	return r.side * (r.rx * sx) + r.up * ((r.rd if c >= 0.0 else r.rv) * sy)

## Skins `rings` into `buf` with `sides` facets. shape(ring, theta, point) -> metres pushed outward;
## paint(ring, theta) -> [Color, Vector2 uv2]. Either may be an empty Callable. custom fills CUSTOM0.w.
static func loft(buf: SkinBuf, rings: Array, sides: int, shape: Callable, paint: Callable, custom: float = 0.0) -> void:
	var nr := rings.size()
	var pts: Array = []
	for i in nr:
		var r: Ring = rings[i]
		var row := PackedVector3Array()
		row.resize(sides)
		for j in sides:
			var th := TAU * float(j) / float(sides)
			var off := section(r, th)
			var p := r.c + off
			if shape.is_valid():
				var d: float = shape.call(r, th, p)
				if d != 0.0:
					var ln := off.length()
					p += (off / ln if ln > 0.00001 else r.up) * d
			row[j] = p
		pts.append(row)
	var base := buf.count()
	for i in nr:
		var r: Ring = rings[i]
		var row: PackedVector3Array = pts[i]
		var up_row: PackedVector3Array = pts[mini(i + 1, nr - 1)]
		var dn_row: PackedVector3Array = pts[maxi(i - 1, 0)]
		for j in sides + 1:
			var jj := j % sides
			var p := row[jj]
			var du := up_row[jj] - dn_row[jj]
			var dv := row[(jj + 1) % sides] - row[(jj + sides - 1) % sides]
			var nrm := du.cross(dv)
			var radial := p - r.c
			if nrm.length_squared() < 1.0e-12 or radial.length_squared() < 1.0e-8:
				nrm = r.t * (1.0 if i > nr / 2 else -1.0)
			else:
				nrm = nrm.normalized()
				if nrm.dot(radial) < 0.0:
					nrm = -nrm
			var th := TAU * float(j) / float(sides)
			var c := Color(0, 0, 0, 0)
			var u2 := Vector2.ZERO
			if paint.is_valid():
				var pr: Array = paint.call(r, TAU * float(jj) / float(sides))
				c = pr[0]
				u2 = pr[1]
			buf.add(p, nrm, Vector2(r.s, th / TAU), u2, c, custom, r.bone_a, r.bone_b, r.wb)
	var w := sides + 1
	for i in nr - 1:
		for j in sides:
			var a := base + i * w + j
			var b := a + 1
			var c2 := a + w
			var d := c2 + 1
			var out := (buf.n[a] + buf.n[d]).normalized()
			buf.tri(a, c2, b, out)
			buf.tri(b, c2, d, out)

## A cone / spike skinned to one bone (claws, teeth, head spikes). `bend` curls the tip toward `bend_dir`.
static func spike(buf: SkinBuf, base: Vector3, axis: Vector3, length: float, radius: float, bone: int, c: Color, u2: Vector2,
		sides: int = 7, bend_dir: Vector3 = Vector3.ZERO, bend: float = 0.0, flatten: float = 1.0, custom: float = 0.0) -> void:
	axis = axis.normalized()
	var ref := Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var sx := axis.cross(ref).normalized()
	var sy := sx.cross(axis).normalized()
	if bend_dir.length_squared() > 0.0001:
		sy = (bend_dir - axis * bend_dir.dot(axis)).normalized()
		sx = sy.cross(axis).normalized()
	var levels := 5
	var start := buf.count()
	for l in levels + 1:
		var f := float(l) / float(levels)
		var rr := radius * (1.0 - f) * (1.0 - 0.25 * f) + 0.002
		var cen := base + axis * (length * f) + sy * (bend * length * f * f)
		var ax_here := (axis + sy * (2.0 * bend * f)).normalized()
		for j in sides + 1:
			var th := TAU * float(j % sides) / float(sides)
			var dir := sx * cos(th) * flatten + sy * sin(th)
			var p := cen + dir * rr
			var nrm := (dir.normalized() + ax_here * (radius / maxf(length, 0.001))).normalized()
			buf.add(p, nrm, Vector2(f, float(j) / float(sides)), Vector2(u2.x, f), c, custom, bone)
	var w := sides + 1
	for l in levels:
		for j in sides:
			var a := start + l * w + j
			var b := a + 1
			var c2 := a + w
			var d := c2 + 1
			var out := (buf.n[a] + buf.n[d]).normalized()
			buf.tri(a, c2, b, out)
			buf.tri(b, c2, d, out)

## An ellipsoid skinned to one bone (eye sockets, knuckles, nostril bumps).
static func blob(buf: SkinBuf, centre: Vector3, radii: Vector3, basis: Basis, bone: int, c: Color, u2: Vector2, seg: int = 10, rings_n: int = 7, custom: float = 0.0) -> void:
	var start := buf.count()
	for i in rings_n + 1:
		var lat := PI * float(i) / float(rings_n)
		for j in seg + 1:
			var lon := TAU * float(j % seg) / float(seg)
			var d := Vector3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon))
			var p := centre + basis * (d * radii)
			var nrm := (basis * (d / radii)).normalized()
			buf.add(p, nrm, Vector2(float(j) / float(seg), float(i) / float(rings_n)), u2, c, custom, bone)
	var w := seg + 1
	for i in rings_n:
		for j in seg:
			var a := start + i * w + j
			var b := a + 1
			var c2 := a + w
			var d2 := c2 + 1
			var out := (buf.n[a] + buf.n[d2]).normalized()
			buf.tri(a, c2, b, out)
			buf.tri(b, c2, d2, out)

# ---------------------------------------------------------------- static batches

## Static triangles gathered per surface name, turned into one mesh per name at the end. Vertex colour and UV2 are
## free for the shaders (the city shaders read COLOR as tint / kind and UV2 as light data).
class Geo:
	var surf: Dictionary = {}

	func _s(key: String) -> Dictionary:
		if not surf.has(key):
			surf[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(),
				"c": PackedColorArray(), "i": PackedInt32Array()}
		return surf[key]

	func has(key: String) -> bool:
		return surf.has(key) and (surf[key]["v"] as PackedVector3Array).size() > 0

	## Quad a-b-c-d (in order round its edge) facing along `out`. UVs run a=(u0,v0) b=(u1,v0) c=(u1,v1) d=(u0,v1).
	func quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, col: Color, uv0: Vector2 = Vector2.ZERO, uv1: Vector2 = Vector2.ONE, u2: Vector2 = Vector2.ZERO) -> void:
		var s := _s(key)
		var v: PackedVector3Array = s["v"]
		var base := v.size()
		var nrm := (b - a).cross(d - a)
		if nrm.length_squared() < 1.0e-12:
			nrm = out
		nrm = nrm.normalized()
		if nrm.dot(out) < 0.0:
			nrm = -nrm
		v.append(a)
		v.append(b)
		v.append(c)
		v.append(d)
		s["v"] = v
		var n: PackedVector3Array = s["n"]
		for k in 4:
			n.append(nrm)
		s["n"] = n
		var uv: PackedVector2Array = s["uv"]
		uv.append(uv0)
		uv.append(Vector2(uv1.x, uv0.y))
		uv.append(uv1)
		uv.append(Vector2(uv0.x, uv1.y))
		s["uv"] = uv
		var uv2: PackedVector2Array = s["uv2"]
		var cc: PackedColorArray = s["c"]
		for k in 4:
			uv2.append(u2)
			cc.append(col)
		s["uv2"] = uv2
		s["c"] = cc
		var ix: PackedInt32Array = s["i"]
		# clockwise seen from the side the normal points to
		if (b - a).cross(c - a).dot(nrm) > 0.0:
			ix.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
		else:
			ix.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
		s["i"] = ix

	## Free triangle with its own normals.
	func tri(key: String, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color, ua: Vector2 = Vector2.ZERO, ub: Vector2 = Vector2.ZERO, uc: Vector2 = Vector2.ZERO, u2: Vector2 = Vector2.ZERO) -> void:
		var s := _s(key)
		var v: PackedVector3Array = s["v"]
		var base := v.size()
		v.append(a)
		v.append(b)
		v.append(c)
		s["v"] = v
		var n: PackedVector3Array = s["n"]
		n.append(na)
		n.append(nb)
		n.append(nc)
		s["n"] = n
		var uv: PackedVector2Array = s["uv"]
		uv.append(ua)
		uv.append(ub)
		uv.append(uc)
		s["uv"] = uv
		var uv2: PackedVector2Array = s["uv2"]
		var cc: PackedColorArray = s["c"]
		for k in 3:
			uv2.append(u2)
			cc.append(col)
		s["uv2"] = uv2
		s["c"] = cc
		var ix: PackedInt32Array = s["i"]
		if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
			ix.append_array(PackedInt32Array([base, base + 2, base + 1]))
		else:
			ix.append_array(PackedInt32Array([base, base + 1, base + 2]))
		s["i"] = ix

	## Box given by a transform (centre + axes) and full size. `faces` bit mask: 1 +X, 2 -X, 4 +Y, 8 -Y, 16 +Z, 32 -Z.
	## UVs are in metres along each face so the facade and concrete shaders tile at real scale.
	func box(key: String, xf: Transform3D, size: Vector3, col: Color, faces: int = 63, u2: Vector2 = Vector2.ZERO, uv_origin: Vector2 = Vector2.ZERO) -> void:
		var h := size * 0.5
		var ax := xf.basis.x
		var ay := xf.basis.y
		var az := xf.basis.z
		var o := xf.origin
		if faces & 1:
			quad(key, o + ax * h.x - ay * h.y + az * h.z, o + ax * h.x - ay * h.y - az * h.z, o + ax * h.x + ay * h.y - az * h.z, o + ax * h.x + ay * h.y + az * h.z,
				ax, col, uv_origin, uv_origin + Vector2(size.z, size.y), u2)
		if faces & 2:
			quad(key, o - ax * h.x - ay * h.y - az * h.z, o - ax * h.x - ay * h.y + az * h.z, o - ax * h.x + ay * h.y + az * h.z, o - ax * h.x + ay * h.y - az * h.z,
				-ax, col, uv_origin, uv_origin + Vector2(size.z, size.y), u2)
		if faces & 4:
			quad(key, o - ax * h.x + ay * h.y + az * h.z, o + ax * h.x + ay * h.y + az * h.z, o + ax * h.x + ay * h.y - az * h.z, o - ax * h.x + ay * h.y - az * h.z,
				ay, col, uv_origin, uv_origin + Vector2(size.x, size.z), u2)
		if faces & 8:
			quad(key, o - ax * h.x - ay * h.y - az * h.z, o + ax * h.x - ay * h.y - az * h.z, o + ax * h.x - ay * h.y + az * h.z, o - ax * h.x - ay * h.y + az * h.z,
				-ay, col, uv_origin, uv_origin + Vector2(size.x, size.z), u2)
		if faces & 16:
			quad(key, o - ax * h.x - ay * h.y + az * h.z, o + ax * h.x - ay * h.y + az * h.z, o + ax * h.x + ay * h.y + az * h.z, o - ax * h.x + ay * h.y + az * h.z,
				az, col, uv_origin, uv_origin + Vector2(size.x, size.y), u2)
		if faces & 32:
			quad(key, o + ax * h.x - ay * h.y - az * h.z, o - ax * h.x - ay * h.y - az * h.z, o - ax * h.x + ay * h.y - az * h.z, o + ax * h.x + ay * h.y - az * h.z,
				-az, col, uv_origin, uv_origin + Vector2(size.x, size.y), u2)

	## Axis-aligned box from its centre.
	func cube(key: String, centre: Vector3, size: Vector3, col: Color, faces: int = 63, u2: Vector2 = Vector2.ZERO) -> void:
		box(key, Transform3D(Basis.IDENTITY, centre), size, col, faces, u2)

	## Round or tapered member from a to b (pipes, poles, lattice bars, gun barrels). caps: 1 = at a, 2 = at b.
	func tube(key: String, a: Vector3, b: Vector3, ra: float, rb: float, col: Color, sides: int = 8, caps: int = 0, u2: Vector2 = Vector2.ZERO) -> void:
		var axis := b - a
		var ln := axis.length()
		if ln < 0.00001:
			return
		axis /= ln
		var ref := Vector3.UP if absf(axis.y) < 0.92 else Vector3.RIGHT
		var sx := axis.cross(ref).normalized()
		var sy := sx.cross(axis).normalized()
		var slope := (ra - rb) / ln
		for j in sides:
			var t0 := TAU * float(j) / float(sides)
			var t1 := TAU * float(j + 1) / float(sides)
			var d0 := sx * cos(t0) + sy * sin(t0)
			var d1 := sx * cos(t1) + sy * sin(t1)
			var n0 := (d0 + axis * slope).normalized()
			var n1 := (d1 + axis * slope).normalized()
			var u0 := float(j) / float(sides)
			var u1 := float(j + 1) / float(sides)
			tri(key, a + d0 * ra, a + d1 * ra, b + d1 * rb, n0, n1, n1, col, Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, ln), u2)
			tri(key, a + d0 * ra, b + d1 * rb, b + d0 * rb, n0, n1, n0, col, Vector2(u0, 0), Vector2(u1, ln), Vector2(u0, ln), u2)
			if caps & 1 and ra > 0.0005:
				tri(key, a, a + d1 * ra, a + d0 * ra, -axis, -axis, -axis, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, u2)
			if caps & 2 and rb > 0.0005:
				tri(key, b, b + d0 * rb, b + d1 * rb, axis, axis, axis, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, u2)

	## Square steel member from a to b (truss chords, catenary gantries, tower legs).
	func beam(key: String, a: Vector3, b: Vector3, w: float, col: Color, up_hint: Vector3 = Vector3.UP, u2: Vector2 = Vector2.ZERO, d: float = -1.0) -> void:
		var axis := b - a
		var ln := axis.length()
		if ln < 0.00001:
			return
		axis /= ln
		var ref := up_hint if absf(axis.dot(up_hint.normalized())) < 0.95 else Vector3.RIGHT
		var sx := axis.cross(ref).normalized()
		var sy := sx.cross(axis).normalized()
		box(key, Transform3D(Basis(sx, sy, axis), (a + b) * 0.5), Vector3(w, w if d < 0.0 else d, ln), col, 63, u2)

	## Smooth ellipsoid (tank turrets, helicopter noses, lamp globes).
	func ball(key: String, xf: Transform3D, radii: Vector3, col: Color, seg: int = 12, rings_n: int = 8, u2: Vector2 = Vector2.ZERO, lat0: float = 0.0, lat1: float = PI) -> void:
		for i in rings_n:
			var la := lerpf(lat0, lat1, float(i) / float(rings_n))
			var lb := lerpf(lat0, lat1, float(i + 1) / float(rings_n))
			for j in seg:
				var lo0 := TAU * float(j) / float(seg)
				var lo1 := TAU * float(j + 1) / float(seg)
				var d00 := Vector3(sin(la) * cos(lo0), cos(la), sin(la) * sin(lo0))
				var d01 := Vector3(sin(la) * cos(lo1), cos(la), sin(la) * sin(lo1))
				var d10 := Vector3(sin(lb) * cos(lo0), cos(lb), sin(lb) * sin(lo0))
				var d11 := Vector3(sin(lb) * cos(lo1), cos(lb), sin(lb) * sin(lo1))
				var p00 := xf * (d00 * radii)
				var p01 := xf * (d01 * radii)
				var p10 := xf * (d10 * radii)
				var p11 := xf * (d11 * radii)
				var n00 := (xf.basis * (d00 / radii)).normalized()
				var n01 := (xf.basis * (d01 / radii)).normalized()
				var n10 := (xf.basis * (d10 / radii)).normalized()
				var n11 := (xf.basis * (d11 / radii)).normalized()
				if i > 0 or lat0 > 0.001:
					tri(key, p00, p01, p11, n00, n01, n11, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, u2)
				if i < rings_n - 1 or lat1 < PI - 0.001:
					tri(key, p00, p11, p10, n00, n11, n10, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, u2)

	## A solid cut from a flat outline (local XY of xf, counter-clockwise or clockwise), pushed `depth` along local +Z.
	## Used for car bodies, sign brackets, the footbridge stairs. The outline must be convex or star-shaped round its centre.
	func prism(key: String, pts: PackedVector2Array, xf: Transform3D, depth: float, col: Color, u2: Vector2 = Vector2.ZERO, side_col: Color = Color(-1, 0, 0)) -> void:
		var cnt := pts.size()
		if cnt < 3:
			return
		var cen := Vector2.ZERO
		for p in pts:
			cen += p
		cen /= float(cnt)
		var sc := col if side_col.r < 0.0 else side_col
		var c_front := xf * Vector3(cen.x, cen.y, depth)
		var c_back := xf * Vector3(cen.x, cen.y, 0.0)
		var nf := xf.basis.z.normalized()
		for k in cnt:
			var p0 := pts[k]
			var p1 := pts[(k + 1) % cnt]
			var a0 := xf * Vector3(p0.x, p0.y, 0.0)
			var a1 := xf * Vector3(p1.x, p1.y, 0.0)
			var b0 := xf * Vector3(p0.x, p0.y, depth)
			var b1 := xf * Vector3(p1.x, p1.y, depth)
			tri(key, c_front, b0, b1, nf, nf, nf, col, cen, p0, p1, u2)
			tri(key, c_back, a1, a0, -nf, -nf, -nf, col, cen, p1, p0, u2)
			var mid := (p0 + p1) * 0.5 - cen
			var e := p1 - p0
			var on := Vector2(e.y, -e.x)
			if on.dot(mid) < 0.0:
				on = -on
			var wn := (xf.basis * Vector3(on.x, on.y, 0.0)).normalized()
			quad(key, a0, a1, b1, b0, wn, sc, Vector2(0, 0), Vector2(e.length(), depth), u2)

	func meshes() -> Dictionary:
		var out: Dictionary = {}
		for key: String in surf:
			var s: Dictionary = surf[key]
			if (s["v"] as PackedVector3Array).is_empty():
				continue
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = s["v"]
			arr[Mesh.ARRAY_NORMAL] = s["n"]
			arr[Mesh.ARRAY_TEX_UV] = s["uv"]
			arr[Mesh.ARRAY_TEX_UV2] = s["uv2"]
			arr[Mesh.ARRAY_COLOR] = s["c"]
			arr[Mesh.ARRAY_INDEX] = s["i"]
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out[key] = m
		return out

	## One mesh with a surface per name, each with its material from `mats` (surface name -> Material).
	func merged(mats: Dictionary) -> ArrayMesh:
		var m := ArrayMesh.new()
		for key: String in surf:
			var s: Dictionary = surf[key]
			if (s["v"] as PackedVector3Array).is_empty():
				continue
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = s["v"]
			arr[Mesh.ARRAY_NORMAL] = s["n"]
			arr[Mesh.ARRAY_TEX_UV] = s["uv"]
			arr[Mesh.ARRAY_TEX_UV2] = s["uv2"]
			arr[Mesh.ARRAY_COLOR] = s["c"]
			arr[Mesh.ARRAY_INDEX] = s["i"]
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			if mats.has(key):
				m.surface_set_material(m.get_surface_count() - 1, mats[key])
		return m

	## Adds one MeshInstance3D per surface under `parent`. mats: surface name -> Material.
	func build(parent: Node3D, mats: Dictionary, shadows: bool = true, name_prefix: String = "") -> Array:
		var made: Array = []
		var ms := meshes()
		for key: String in ms:
			var mi := MeshInstance3D.new()
			mi.name = "%s%s" % [name_prefix, key.capitalize().replace(" ", "")]
			mi.mesh = ms[key]
			if mats.has(key):
				mi.material_override = mats[key]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)
			made.append(mi)
		return made
