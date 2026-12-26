extends RefCounted
## Geometry kit for the Conductor boss car (conductor_shed.gd builds the train shed with it, conductor_boss.gd the locomotive).
## Batches hand-built geometry into one mesh per material: chamfered / bevelled plates, I-beams, tubes, cones, torus rings,
## domes and prisms, all with correct outward normals, so a whole truss bay or the engine's boiler costs a handful of draw calls.
## Usage: var kit := Kit.new(); kit.push(xf); kit.box(mat, ...); kit.pop(); kit.commit(parent).
## Colliders go on one StaticBody3D per kit (collide_under, then solid_box / solid_cyl), separate from the visual detail.

var _tools: Dictionary = {}
var _order: Array = []
var _no_shadow: Dictionary = {}
var _cur: Transform3D = Transform3D.IDENTITY
var _stack: Array[Transform3D] = []
var _body: StaticBody3D
var _body_parent: Node3D

# ---------------------------------------------------------------- batching

func _st(mat: Material) -> SurfaceTool:
	if not _tools.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[mat] = st
		_order.append(mat)
	return _tools[mat]

## Geometry added after push(xf) is placed in xf's space (nested pushes compose).
func push(xf: Transform3D) -> void:
	_stack.append(_cur)
	_cur = _cur * xf

func pop() -> void:
	if not _stack.is_empty():
		_cur = _stack.pop_back()

## Marks a material whose batch never casts shadows (glass, energy, lamps).
func no_shadow(mat: Material) -> void:
	_no_shadow[mat] = true

## Flat triangle; winding is fixed so the face points along `hint`.
func tri(mat: Material, a: Vector3, b: Vector3, c: Vector3, hint: Vector3) -> void:
	a = _cur * a
	b = _cur * b
	c = _cur * c
	hint = _cur.basis * hint
	var n := (c - a).cross(b - a)
	if n.dot(hint) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	if n.length_squared() < 1.0e-14:
		return
	n = n.normalized()
	var st := _st(mat)
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)

func quad(mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3) -> void:
	tri(mat, a, b, c, hint)
	tri(mat, a, c, d, hint)

## Convex polygon as a fan around its centroid.
func fan(mat: Material, pts: PackedVector3Array, hint: Vector3) -> void:
	var c := Vector3.ZERO
	for p in pts:
		c += p
	c /= float(pts.size())
	for i in pts.size():
		tri(mat, c, pts[i], pts[(i + 1) % pts.size()], hint)

## Smooth-shaded triangle (per-vertex normals), winding fixed from the normals.
func _tri_n(st: SurfaceTool, a: Vector3, na: Vector3, b: Vector3, nb: Vector3, c: Vector3, nc: Vector3) -> void:
	a = _cur * a
	b = _cur * b
	c = _cur * c
	na = (_cur.basis * na).normalized()
	nb = (_cur.basis * nb).normalized()
	nc = (_cur.basis * nc).normalized()
	var n := (c - a).cross(b - a)
	if n.dot(na + nb + nc) < 0.0:
		var t := b
		b = c
		c = t
		var tn := nb
		nb = nc
		nc = tn
	st.set_normal(na)
	st.add_vertex(a)
	st.set_normal(nb)
	st.add_vertex(b)
	st.set_normal(nc)
	st.add_vertex(c)

## Turns everything batched so far into MeshInstance3D children of a new node under `parent`.
func commit(parent: Node3D, node_name: String = "Geo", shadows: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	parent.add_child(root)
	for mat in _order:
		var st: SurfaceTool = _tools[mat]
		var mesh := st.commit()
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		mesh.surface_set_material(0, mat)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var cast := shadows and not _no_shadow.has(mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	_tools.clear()
	_order.clear()
	return root

# ---------------------------------------------------------------- colliders

## Colliders made after this call become shapes of one StaticBody3D under `parent`.
func collide_under(parent: Node3D, body_name: String = "Colliders") -> StaticBody3D:
	_body_parent = parent
	_body = StaticBody3D.new()
	_body.name = body_name
	parent.add_child(_body)
	return _body

func _add_shape(shape: Shape3D, xf: Transform3D) -> void:
	if _body == null:
		return
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = _cur * xf
	_body.add_child(cs)

func solid_box(center: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var s := BoxShape3D.new()
	s.size = size
	_add_shape(s, Transform3D(basis, center))

func solid_cyl(center: Vector3, radius: float, height: float) -> void:
	var s := CylinderShape3D.new()
	s.radius = radius
	s.height = height
	_add_shape(s, Transform3D(Basis.IDENTITY, center))

# ---------------------------------------------------------------- profiles

## Rectangle outline (centred), optionally with chamfered corners.
static func rect(w: float, h: float, ch: float = 0.0) -> PackedVector2Array:
	var x := w * 0.5
	var y := h * 0.5
	if ch <= 0.0:
		return PackedVector2Array([Vector2(-x, -y), Vector2(x, -y), Vector2(x, y), Vector2(-x, y)])
	ch = minf(ch, minf(x, y) * 0.9)
	return PackedVector2Array([Vector2(-x + ch, -y), Vector2(x - ch, -y), Vector2(x, -y + ch), Vector2(x, y - ch),
		Vector2(x - ch, y), Vector2(-x + ch, y), Vector2(-x, y - ch), Vector2(-x, -y + ch)])

static func ngon(r: float, sides: int, phase: float = 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		var a := phase + TAU * float(i) / float(sides)
		out.append(Vector2(cos(a), sin(a)) * r)
	return out

static func shifted(pts: PackedVector2Array, off: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p + off)
	return out

## Frame whose +Z runs from a to b (x = side, y = "up" side of the section).
static func frame(a: Vector3, b: Vector3, up: Vector3 = Vector3.UP) -> Transform3D:
	var z := (b - a).normalized()
	if absf(z.dot(up)) > 0.985:
		up = Vector3.RIGHT
	var x := up.cross(z).normalized()
	var y := z.cross(x)
	return Transform3D(Basis(x, y, z), a)

## Upright frame: profile (x, y) maps to world (x, z) and the extrusion runs up +Y from `base`.
static func upright(base: Vector3, yaw: float = 0.0) -> Transform3D:
	var b := Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0))
	return Transform3D(Basis(Vector3.UP, yaw) * b, base)

# ---------------------------------------------------------------- primitives

## Extrudes a convex outline (local XY of `xf`) from z0 to z1. `pts1` (same count) gives a different end outline (taper / bevel).
func prism(mat: Material, pts: PackedVector2Array, xf: Transform3D, z0: float, z1: float, caps: bool = true, pts1: PackedVector2Array = PackedVector2Array()) -> void:
	var n := pts.size()
	var top := pts1 if pts1.size() == n else pts
	var c0 := Vector2.ZERO
	var c1 := Vector2.ZERO
	for i in n:
		c0 += pts[i]
		c1 += top[i]
	c0 /= float(n)
	c1 /= float(n)
	var mid := xf * Vector3((c0.x + c1.x) * 0.5, (c0.y + c1.y) * 0.5, (z0 + z1) * 0.5)
	var r0 := PackedVector3Array()
	var r1 := PackedVector3Array()
	for i in n:
		r0.append(xf * Vector3(pts[i].x, pts[i].y, z0))
		r1.append(xf * Vector3(top[i].x, top[i].y, z1))
	for i in n:
		var j := (i + 1) % n
		var fc := (r0[i] + r0[j] + r1[i] + r1[j]) * 0.25
		var axis := (xf.basis.z).normalized()
		var out := fc - mid
		out -= axis * out.dot(axis) * 0.999
		quad(mat, r0[i], r0[j], r1[j], r1[i], out)
	if caps:
		fan(mat, r0, xf.basis.z * (z0 - z1))
		fan(mat, r1, xf.basis.z * (z1 - z0))

## Box with the four edges along `axis` (0 = X, 1 = Y, 2 = Z) chamfered by `ch`.
func box(mat: Material, center: Vector3, size: Vector3, ch: float = 0.0, basis: Basis = Basis.IDENTITY, axis: int = 2) -> void:
	var pre := Basis.IDENTITY
	var prof: PackedVector2Array
	var length := size.z
	if axis == 1:
		pre = Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0))
		prof = rect(size.x, size.z, ch)
		length = size.y
	elif axis == 0:
		pre = Basis(Vector3(0.0, 0.0, 1.0), Vector3(0.0, 1.0, 0.0), Vector3(1.0, 0.0, 0.0))
		prof = rect(size.z, size.y, ch)
		length = size.x
	else:
		prof = rect(size.x, size.y, ch)
	prism(mat, prof, Transform3D(basis * pre, center), -length * 0.5, length * 0.5)

## Box with every edge bevelled (plates, crates, housings).
func bevel_box(mat: Material, center: Vector3, size: Vector3, ch: float, basis: Basis = Basis.IDENTITY) -> void:
	ch = minf(ch, minf(size.x, minf(size.y, size.z)) * 0.45)
	var xf := Transform3D(basis, center)
	var outer := rect(size.x, size.y, ch)
	var inner := rect(size.x - ch * 2.0, size.y - ch * 2.0, ch * 0.4)
	var hz := size.z * 0.5
	prism(mat, outer, xf, -hz + ch, hz - ch, false)
	prism(mat, inner, xf, -hz, -hz + ch, false, outer)
	prism(mat, outer, xf, hz - ch, hz, false, inner)
	var c0 := PackedVector3Array()
	var c1 := PackedVector3Array()
	for p in inner:
		c0.append(xf * Vector3(p.x, p.y, -hz))
		c1.append(xf * Vector3(p.x, p.y, hz))
	fan(mat, c0, -xf.basis.z)
	fan(mat, c1, xf.basis.z)

## Chamfered bar from a to b. For a vertical bar w runs along world Z and h along world X unless `up` says otherwise.
func beam(mat: Material, a: Vector3, b: Vector3, w: float, h: float, ch: float = 0.0, up: Vector3 = Vector3.UP) -> void:
	prism(mat, rect(w, h, ch), frame(a, b, up), 0.0, a.distance_to(b))

## I-section girder from a to b: flange width w, depth h, plate thickness t.
func ibeam(mat: Material, a: Vector3, b: Vector3, w: float, h: float, t: float, up: Vector3 = Vector3.UP) -> void:
	var xf := frame(a, b, up)
	var length := a.distance_to(b)
	prism(mat, rect(t, h - t * 2.0), xf, 0.0, length)
	prism(mat, shifted(rect(w, t), Vector2(0.0, h * 0.5 - t * 0.5)), xf, 0.0, length)
	prism(mat, shifted(rect(w, t), Vector2(0.0, -h * 0.5 + t * 0.5)), xf, 0.0, length)

## Round tube / cone from a (radius r0) to b (radius r1), smooth shaded.
func tube(mat: Material, a: Vector3, b: Vector3, r0: float, r1: float = -1.0, sides: int = 10, caps: bool = true) -> void:
	if r1 < 0.0:
		r1 = r0
	var xf := frame(a, b)
	var length := a.distance_to(b)
	if length < 0.0001:
		return
	var k := (r0 - r1) / length
	var st := _st(mat)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), sin(a0), 0.0)
		var d1 := Vector3(cos(a1), sin(a1), 0.0)
		var n0 := xf.basis * (d0 + Vector3(0.0, 0.0, k))
		var n1 := xf.basis * (d1 + Vector3(0.0, 0.0, k))
		var p00 := xf * (d0 * r0)
		var p10 := xf * (d1 * r0)
		var p01 := xf * (d0 * r1 + Vector3(0.0, 0.0, length))
		var p11 := xf * (d1 * r1 + Vector3(0.0, 0.0, length))
		_tri_n(st, p00, n0, p10, n1, p11, n1)
		_tri_n(st, p00, n0, p11, n1, p01, n0)
		if caps:
			if r0 > 0.0005:
				tri(mat, xf.origin, p00, p10, -xf.basis.z)
			if r1 > 0.0005:
				tri(mat, xf * Vector3(0.0, 0.0, length), p01, p11, xf.basis.z)

## Torus (or arc of one) around xf's local Y axis.
func ring(mat: Material, xf: Transform3D, radius: float, thick: float, seg: int = 24, sides: int = 8, arc0: float = 0.0, arc1: float = TAU) -> void:
	var st := _st(mat)
	for i in seg:
		var u0 := lerpf(arc0, arc1, float(i) / float(seg))
		var u1 := lerpf(arc0, arc1, float(i + 1) / float(seg))
		for j in sides:
			var v0 := TAU * float(j) / float(sides)
			var v1 := TAU * float(j + 1) / float(sides)
			var n00 := _torus_n(u0, v0)
			var n10 := _torus_n(u1, v0)
			var n01 := _torus_n(u0, v1)
			var n11 := _torus_n(u1, v1)
			var c0 := Vector3(cos(u0), 0.0, sin(u0)) * radius
			var c1 := Vector3(cos(u1), 0.0, sin(u1)) * radius
			var b := xf.basis
			_tri_n(st, xf * (c0 + n00 * thick), b * n00, xf * (c1 + n10 * thick), b * n10, xf * (c1 + n11 * thick), b * n11)
			_tri_n(st, xf * (c0 + n00 * thick), b * n00, xf * (c1 + n11 * thick), b * n11, xf * (c0 + n01 * thick), b * n01)

static func _torus_n(u: float, v: float) -> Vector3:
	return Vector3(cos(u) * cos(v), sin(v), sin(u) * cos(v))

## Sphere / ellipsoid (lat0..lat1 in -1..1 selects a band, e.g. 0..1 for a dome), smooth shaded.
func ball(mat: Material, center: Vector3, radius: float, seg: int = 12, rings: int = 8, scl: Vector3 = Vector3.ONE, lat0: float = -1.0, lat1: float = 1.0) -> void:
	var st := _st(mat)
	for j in rings:
		var t0 := lerpf(lat0, lat1, float(j) / float(rings)) * PI * 0.5
		var t1 := lerpf(lat0, lat1, float(j + 1) / float(rings)) * PI * 0.5
		for i in seg:
			var u0 := TAU * float(i) / float(seg)
			var u1 := TAU * float(i + 1) / float(seg)
			var d00 := Vector3(cos(u0) * cos(t0), sin(t0), sin(u0) * cos(t0))
			var d10 := Vector3(cos(u1) * cos(t0), sin(t0), sin(u1) * cos(t0))
			var d01 := Vector3(cos(u0) * cos(t1), sin(t1), sin(u0) * cos(t1))
			var d11 := Vector3(cos(u1) * cos(t1), sin(t1), sin(u1) * cos(t1))
			if (d00 - d10).length_squared() > 1.0e-10:
				_tri_n(st, center + d00 * radius * scl, d00 / scl, center + d10 * radius * scl, d10 / scl, center + d11 * radius * scl, d11 / scl)
			if (d01 - d11).length_squared() > 1.0e-10:
				_tri_n(st, center + d00 * radius * scl, d00 / scl, center + d11 * radius * scl, d11 / scl, center + d01 * radius * scl, d01 / scl)

## Upright prism of an (x, z) outline between y0 and y1 above `base`.
func yprism(mat: Material, pts: PackedVector2Array, base: Vector3, y0: float, y1: float, pts1: PackedVector2Array = PackedVector2Array(), yaw: float = 0.0) -> void:
	prism(mat, pts, upright(base, yaw), y0, y1, true, pts1)

## Hex-head bolt.
func bolt(mat: Material, at: Vector3, r: float = 0.045, up: Vector3 = Vector3.UP) -> void:
	prism(mat, ngon(r, 6), frame(at, at + up), 0.0, r * 0.9)

## Round disc (flat cap) facing `normal`.
func disc(mat: Material, center: Vector3, normal: Vector3, r: float, sides: int = 16) -> void:
	var xf := frame(center, center + normal)
	var pts := PackedVector3Array()
	for i in sides:
		var a := TAU * float(i) / float(sides)
		pts.append(xf * Vector3(cos(a) * r, sin(a) * r, 0.0))
	fan(mat, pts, normal)

## Smooth tube through a list of points (pipes, cables, neon conduits).
func pipe(mat: Material, pts: PackedVector3Array, r: float, sides: int = 8) -> void:
	for i in pts.size() - 1:
		tube(mat, pts[i], pts[i + 1], r, r, sides, i == 0 or i == pts.size() - 2)
		if i > 0:
			ball(mat, pts[i], r, sides, 4)

## Sagging cable from a to b (a parabola with `sag` metres of droop).
func cable(mat: Material, a: Vector3, b: Vector3, sag: float, r: float = 0.03, seg: int = 10) -> void:
	var pts := PackedVector3Array()
	for i in seg + 1:
		var u := float(i) / float(seg)
		pts.append(a.lerp(b, u) - Vector3(0.0, sag * 4.0 * u * (1.0 - u), 0.0))
	for i in seg:
		tube(mat, pts[i], pts[i + 1], r, r, 5, false)
