extends RefCounted
## Geometry kit for the Gravity Car (gravity_car_1.gd, gravity_anchor.gd, gravity_enemy.gd).
## Batches hand-built geometry into one mesh per material: chamfered / bevelled plates, I-beams, tubes, cones, torus rings,
## domes and hex prisms, all with correct outward normals, so a whole hull bay or cargo stack costs a handful of draw calls.
## Usage: var kit := Kit.new(); kit.mats = {...}; kit.push(xf); kit.box(...); kit.pop(); kit.commit(parent).
## Colliders go on one StaticBody3D per kit (solid_box / solid_cyl), separate from the visual detail.
## The second half holds the car's set pieces (hull shell, cargo containers, hover pads, catwalk gallery, lift base, exit gate).

## Named materials used by the set pieces (filled by the car from gravity_materials.gd).
var mats: Dictionary = {}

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

# ================================================================ set pieces

## The car shell: hex deck, service curbs with pipe runs, riveted wainscot, glazed walls leaning into a glazed roof, portal
## girders at every `rib_z`, roof purlins, the ceiling graviton rail with its coils, pendant lamps and both end bulkheads.
## Also adds the shell colliders (deck, walls, sloped glazing, roof, ends).
func build_hull(hw: float, z0: float, z1: float, hgt: float, rib_z: Array) -> void:
	var m := mats
	var zc := (z0 + z1) * 0.5
	var length := z1 - z0
	var sy := hgt * 0.6
	var rw := hw * 0.62
	no_shadow(m.glass)
	no_shadow(m.strip)
	no_shadow(m.coil)
	no_shadow(m.lamp_white)
	quad(m.deck, Vector3(-hw, 0.0, z0), Vector3(hw, 0.0, z0), Vector3(hw, 0.0, z1), Vector3(-hw, 0.0, z1), Vector3.UP)
	for side in [-1.0, 1.0]:
		var s: float = side
		# Service curb, lit kick strip, wainscot, sill.
		box(m.hull_dark, Vector3(s * (hw - 0.2), 0.16, zc), Vector3(0.4, 0.32, length), 0.07)
		box(m.strip, Vector3(s * (hw - 0.405), 0.2, zc), Vector3(0.03, 0.07, length))
		box(m.hull, Vector3(s * (hw + 0.03), 0.9, zc), Vector3(0.14, 1.2, length))
		box(m.hull_light, Vector3(s * (hw - 0.05), 1.5, zc), Vector3(0.36, 0.12, length), 0.04)
		tube(m.chrome, Vector3(s * (hw - 0.13), 0.66, z0), Vector3(s * (hw - 0.13), 0.66, z1), 0.07, -1.0, 8, false)
		tube(m.copper, Vector3(s * (hw - 0.11), 0.9, z0), Vector3(s * (hw - 0.11), 0.9, z1), 0.04, -1.0, 6, false)
		tube(m.copper, Vector3(s * (hw - 0.11), 1.02, z0), Vector3(s * (hw - 0.11), 1.02, z1), 0.03, -1.0, 6, false)
		var cz := z1 - 1.5
		while cz > z0:
			box(m.hull_dark, Vector3(s * (hw - 0.1), 0.82, cz), Vector3(0.16, 0.56, 0.12), 0.03)
			cz -= 3.02
		# Eave girder at the spring line with a downlight strip, roof edge purlin, transom.
		box(m.hull, Vector3(s * (hw - 0.05), sy, zc), Vector3(0.42, 0.36, length), 0.08)
		box(m.strip, Vector3(s * (hw - 0.28), sy - 0.13, zc), Vector3(0.04, 0.05, length))
		tube(m.hull_light, Vector3(s * rw, hgt - 0.2, z0), Vector3(s * rw, hgt - 0.2, z1), 0.13, -1.0, 8, false)
		box(m.hull_light, Vector3(s * hw, lerpf(1.56, sy, 0.5), zc), Vector3(0.07, 0.09, length))
		for i in rib_z.size() - 1:
			var za: float = rib_z[i]
			var zb: float = rib_z[i + 1]
			# Glazing: wall pane, sloped clerestory pane.
			quad(m.glass, Vector3(s * hw, 1.56, za), Vector3(s * hw, 1.56, zb), Vector3(s * hw, sy, zb), Vector3(s * hw, sy, za), Vector3(-s, 0.0, 0.0))
			quad(m.glass, Vector3(s * hw, sy, za), Vector3(s * hw, sy, zb), Vector3(s * rw, hgt - 0.1, zb), Vector3(s * rw, hgt - 0.1, za), Vector3(-s, -1.0, 0.0))
			for f in [0.333, 0.667]:
				var mz := lerpf(za, zb, f)
				beam(m.hull_light, Vector3(s * hw, 1.56, mz), Vector3(s * hw, sy, mz), 0.07, 0.1)
				beam(m.hull_light, Vector3(s * hw, sy, mz), Vector3(s * rw, hgt - 0.15, mz), 0.07, 0.1)
			# Louvred vent in the wainscot of every bay.
			var vz := (za + zb) * 0.5
			box(m.hull_dark, Vector3(s * (hw - 0.05), 0.95, vz), Vector3(0.05, 0.62, 1.7), 0.03, Basis.IDENTITY, 0)
			for k in 5:
				box(m.hull_light, Vector3(s * (hw - 0.085), 0.74 + 0.105 * float(k), vz), Vector3(0.05, 0.025, 1.5), 0.0, Basis(Vector3(0.0, 0.0, 1.0), 0.6 * s))
	for i in rib_z.size() - 1:
		var za2: float = rib_z[i]
		var zb2: float = rib_z[i + 1]
		quad(m.glass, Vector3(-rw, hgt - 0.1, za2), Vector3(rw, hgt - 0.1, za2), Vector3(rw, hgt - 0.1, zb2), Vector3(-rw, hgt - 0.1, zb2), Vector3.DOWN)
		for f in [0.333, 0.667]:
			var mz2 := lerpf(za2, zb2, f)
			beam(m.hull_light, Vector3(-rw, hgt - 0.14, mz2), Vector3(rw, hgt - 0.14, mz2), 0.07, 0.1)
	for rz in rib_z:
		var z: float = rz
		for side in [-1.0, 1.0]:
			var s2: float = side
			var cx := s2 * (hw - 0.34)
			ibeam(m.hull, Vector3(cx, 0.0, z), Vector3(cx, sy, z), 0.56, 0.5, 0.07)
			box(m.hull_dark, Vector3(s2 * (hw - 0.42), 0.07, z), Vector3(0.84, 0.14, 0.92), 0.04, Basis.IDENTITY, 1)
			for bx in [-0.3, 0.3]:
				for bz in [-0.36, 0.36]:
					bolt(m.chrome, Vector3(s2 * (hw - 0.42) + bx, 0.14, z + bz))
			bevel_box(m.hull_light, Vector3(cx, sy, z), Vector3(0.74, 0.74, 0.74), 0.09)
			ball(m.strip, Vector3(cx - s2 * 0.38, sy, z), 0.07, 8, 4)
			ibeam(m.hull, Vector3(cx, sy, z), Vector3(s2 * rw, hgt - 0.32, z), 0.5, 0.46, 0.07)
			tube(m.chrome, Vector3(cx - s2 * 0.2, sy - 2.4, z), Vector3(lerpf(cx, s2 * rw, 0.42), lerpf(sy, hgt - 0.32, 0.42) - 0.24, z), 0.055, -1.0, 8)
			bevel_box(m.hull_light, Vector3(s2 * rw, hgt - 0.32, z), Vector3(0.62, 0.62, 0.66), 0.08)
		ibeam(m.hull, Vector3(-rw, hgt - 0.32, z), Vector3(rw, hgt - 0.32, z), 0.5, 0.46, 0.07)
		# Pendant work lamp.
		tube(m.chrome, Vector3(0.0, hgt - 0.9, z), Vector3(0.0, hgt - 1.7, z), 0.035, -1.0, 6)
		tube(m.hull_dark, Vector3(0.0, hgt - 1.7, z), Vector3(0.0, hgt - 2.05, z), 0.12, 0.44, 12, false)
		ball(m.lamp_white, Vector3(0.0, hgt - 2.03, z), 0.3, 12, 4, Vector3(1.0, 0.35, 1.0), -1.0, 0.0)
	# Ceiling graviton rail with field coils.
	box(m.hull_dark, Vector3(0.0, hgt - 0.72, zc), Vector3(0.52, 0.3, length), 0.08)
	for rx in [-0.44, 0.44]:
		tube(m.chrome, Vector3(rx, hgt - 0.86, z0), Vector3(rx, hgt - 0.86, z1), 0.05, -1.0, 6, false)
	var coil_z := z1 - 2.2
	var coil_basis := Basis(Vector3(1.0, 0.0, 0.0), PI * 0.5)
	while coil_z > z0 + 1.0:
		ring(m.coil, Transform3D(coil_basis, Vector3(0.0, hgt - 0.76, coil_z)), 0.6, 0.07, 16, 6)
		ring(m.hull_light, Transform3D(coil_basis, Vector3(0.0, hgt - 0.76, coil_z - 0.16)), 0.6, 0.045, 16, 6)
		ring(m.hull_light, Transform3D(coil_basis, Vector3(0.0, hgt - 0.76, coil_z + 0.16)), 0.6, 0.045, 16, 6)
		coil_z -= 3.02
	# End bulkheads.
	for end in [[z1, -1.0], [z0, 1.0]]:
		var ez: float = end[0]
		var inw: float = end[1]
		var outline := PackedVector3Array([Vector3(-hw, 0.0, ez), Vector3(hw, 0.0, ez), Vector3(hw, sy, ez), Vector3(rw, hgt, ez), Vector3(-rw, hgt, ez), Vector3(-hw, sy, ez)])
		fan(m.hull, outline, Vector3(0.0, 0.0, inw))
		for by in [4.7, sy, hgt - 2.6]:
			var half := hw if by <= sy else lerpf(hw, rw, (by - sy) / (hgt - sy))
			box(m.hull_dark, Vector3(0.0, by, ez + inw * 0.12), Vector3(half * 2.0, 0.3, 0.24), 0.06, Basis.IDENTITY, 0)
		for px in [-8.6, -4.3, 4.3, 8.6]:
			ibeam(m.hull, Vector3(px, 0.0, ez + inw * 0.18), Vector3(px, sy, ez + inw * 0.18), 0.4, 0.34, 0.06, Vector3(0.0, 0.0, 1.0))
		# Field gauge: a coil dial high on the bulkhead.
		var dial := Transform3D(coil_basis, Vector3(0.0, sy + 2.0, ez + inw * 0.16))
		prism(m.hull_dark, ngon(1.5, 24), frame(Vector3(0.0, sy + 2.0, ez + inw * 0.02), Vector3(0.0, sy + 2.0, ez + inw)), 0.0, 0.12)
		ring(m.hull_light, dial, 1.5, 0.13, 28, 8)
		ring(m.coil, dial, 1.05, 0.06, 28, 6)
		ring(m.coil, dial, 0.6, 0.05, 20, 6)
		for k in 8:
			var a := TAU * float(k) / 8.0
			beam(m.hull_light, Vector3(cos(a) * 0.7, sy + 2.0 + sin(a) * 0.7, ez + inw * 0.16), Vector3(cos(a) * 1.4, sy + 2.0 + sin(a) * 1.4, ez + inw * 0.16), 0.06, 0.05)
	# Colliders.
	solid_box(Vector3(0.0, -0.5, zc), Vector3(hw * 2.0 + 2.0, 1.0, length + 2.0))
	solid_box(Vector3(0.0, hgt + 0.3, zc), Vector3(rw * 2.0 + 1.0, 0.6, length))
	solid_box(Vector3(0.0, hgt * 0.5, z1 + 0.5), Vector3(hw * 2.0 + 2.0, hgt, 1.0))
	solid_box(Vector3(0.0, hgt * 0.5, z0 - 0.5), Vector3(hw * 2.0 + 2.0, hgt, 1.0))
	var slope := Vector2(rw - hw, hgt - sy)
	var slope_len := slope.length()
	for side in [-1.0, 1.0]:
		var s3: float = side
		solid_box(Vector3(s3 * (hw + 0.1), hgt * 0.5, zc), Vector3(1.0, hgt, length))
		var nrm := Vector2(slope.y, -slope.x) / slope_len
		var mid := Vector2((hw + rw) * 0.5, (sy + hgt) * 0.5) + nrm * 0.3
		solid_box(Vector3(s3 * mid.x, mid.y, zc), Vector3(0.6, slope_len + 0.6, length), Basis(Vector3(0.0, 0.0, 1.0), s3 * atan2(-slope.x, slope.y)))

## Sealed entrance hatch on the bulkhead at z (facing -Z into the car).
func build_hatch(z: float) -> void:
	var m := mats
	var f := z - 0.2
	bevel_box(m.hull_dark, Vector3(-1.85, 2.0, f), Vector3(0.5, 4.0, 0.4), 0.08)
	bevel_box(m.hull_dark, Vector3(1.85, 2.0, f), Vector3(0.5, 4.0, 0.4), 0.08)
	bevel_box(m.hull_dark, Vector3(0.0, 4.2, f), Vector3(4.2, 0.5, 0.4), 0.08)
	for dx in [-0.8, 0.8]:
		bevel_box(m.hull_light, Vector3(dx, 2.0, f), Vector3(1.56, 3.84, 0.2), 0.06)
		bevel_box(m.hull, Vector3(dx, 2.75, f - 0.08), Vector3(1.1, 1.5, 0.1), 0.05)
		bevel_box(m.hull, Vector3(dx, 1.05, f - 0.08), Vector3(1.1, 1.3, 0.1), 0.05)
	box(m.hazard, Vector3(0.0, 0.26, f - 0.13), Vector3(3.1, 0.36, 0.04))
	var wheel := Transform3D(Basis(Vector3(1.0, 0.0, 0.0), PI * 0.5), Vector3(0.0, 2.05, f - 0.26))
	ring(m.chrome, wheel, 0.44, 0.045, 20, 6)
	ball(m.chrome, Vector3(0.0, 2.05, f - 0.24), 0.11, 8, 6)
	for k in 3:
		var a := TAU * float(k) / 3.0 + 0.5
		tube(m.chrome, Vector3(0.0, 2.05, f - 0.26), Vector3(cos(a) * 0.44, 2.05 + sin(a) * 0.44, f - 0.26), 0.03, -1.0, 6)
	ball(m.strip, Vector3(0.0, 4.2, f - 0.24), 0.12, 8, 6)

## Cargo container standing on y = 0 of the current transform: bevelled body, corner posts, corrugation battens, corner
## castings, lock bars and a status lamp. `solid` adds its collider (top is flat, so it can be stood on).
func container(size: Vector3, body: Material, solid: bool = true) -> void:
	var m := mats
	var w := size.x
	var h := size.y
	var d := size.z
	bevel_box(body, Vector3(0.0, h * 0.5, 0.0), Vector3(w - 0.08, h - 0.04, d - 0.08), 0.05)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var px: float = sx * (w * 0.5 - 0.07)
			var pz: float = sz * (d * 0.5 - 0.07)
			box(m.hull_dark, Vector3(px, h * 0.5, pz), Vector3(0.14, h, 0.14), 0.03, Basis.IDENTITY, 1)
			for cy in [0.11, h - 0.11]:
				bevel_box(m.hull_light, Vector3(px, cy, pz), Vector3(0.2, 0.22, 0.2), 0.04)
	for cy2 in [0.07, h - 0.07]:
		for sz2 in [-1.0, 1.0]:
			box(m.hull_dark, Vector3(0.0, cy2, sz2 * (d * 0.5 - 0.05)), Vector3(w - 0.3, 0.12, 0.1), 0.02, Basis.IDENTITY, 0)
		for sx2 in [-1.0, 1.0]:
			box(m.hull_dark, Vector3(sx2 * (w * 0.5 - 0.05), cy2, 0.0), Vector3(0.1, 0.12, d - 0.3), 0.02)
	var nb := maxi(int((d - 0.5) / 0.34), 1)
	for i in nb:
		var bz := lerpf(-d * 0.5 + 0.32, d * 0.5 - 0.32, (float(i) + 0.5) / float(nb))
		for sx3 in [-1.0, 1.0]:
			box(body, Vector3(sx3 * (w * 0.5 - 0.02), h * 0.5, bz), Vector3(0.07, h - 0.34, 0.15), 0.03, Basis.IDENTITY, 1)
	var nt := maxi(int((w - 0.5) / 0.34), 1)
	for i in nt:
		var bx := lerpf(-w * 0.5 + 0.32, w * 0.5 - 0.32, (float(i) + 0.5) / float(nt))
		box(body, Vector3(bx, h * 0.5, -d * 0.5 + 0.02), Vector3(0.15, h - 0.34, 0.07), 0.03, Basis.IDENTITY, 1)
	# Door end (+Z): lock bars, handles, hazard kick plate, status lamp.
	var fz := d * 0.5 - 0.01
	box(m.hull_dark, Vector3(0.0, h * 0.5, fz), Vector3(0.05, h - 0.3, 0.05))
	for lx in [-0.5, -0.22, 0.22, 0.5]:
		var x: float = lx * (w - 0.5)
		tube(m.chrome, Vector3(x, 0.16, fz + 0.04), Vector3(x, h - 0.16, fz + 0.04), 0.022, -1.0, 6)
		box(m.chrome, Vector3(x + 0.07, minf(1.1, h * 0.5), fz + 0.06), Vector3(0.18, 0.04, 0.03))
	box(m.hazard, Vector3(0.0, 0.24, fz + 0.012), Vector3(w - 0.4, 0.14, 0.02))
	no_shadow(m.strip)
	ball(m.strip, Vector3(w * 0.5 - 0.26, h - 0.3, fz + 0.03), 0.05, 8, 4)
	box(m.strip, Vector3(0.0, h + 0.005, 0.0), Vector3(w * 0.45, 0.02, 0.06))
	if solid:
		solid_box(Vector3(0.0, h * 0.5, 0.0), size)

## Hover pad whose flat top sits at y = 0 of the current transform: bevelled hex deck, lit rim, keel and thruster bell.
func hover_pad(r: float) -> void:
	var m := mats
	no_shadow(m.strip)
	var o := Vector3.ZERO
	yprism(m.hull_light, ngon(r, 6), o, -0.07, 0.0, ngon(r - 0.07, 6))
	yprism(m.hull_light, ngon(r, 6), o, -0.3, -0.07)
	yprism(m.hull_dark, ngon(r * 0.5, 6), o, -0.68, -0.3, ngon(r * 0.96, 6))
	yprism(m.hazard, ngon(r * 0.52, 6), o, 0.0, 0.004, ngon(r * 0.52, 6))
	yprism(m.hull, ngon(r * 0.44, 6), o, 0.0, 0.008, ngon(r * 0.44, 6))
	for k in 6:
		var a := TAU * (float(k) + 0.5) / 6.0
		var dir := Vector3(cos(a), 0.0, sin(a))
		var edge := r * 0.8660254
		box(m.strip, dir * (edge + 0.005) + Vector3(0.0, -0.18, 0.0), Vector3(r * 0.62, 0.05, 0.03), 0.0, Basis(Vector3.UP, PI * 0.5 - a))
		if k % 2 == 0:
			beam(m.hull_dark, dir * r * 0.5 + Vector3(0.0, -0.3, 0.0), dir * r * 0.86 + Vector3(0.0, -0.95, 0.0), 0.05, 0.2, 0.01)
			ball(m.strip, dir * r * 0.86 + Vector3(0.0, -0.97, 0.0), 0.045, 6, 4)
	tube(m.hull_dark, Vector3(0.0, -0.68, 0.0), Vector3(0.0, -1.0, 0.0), r * 0.3, r * 0.2, 12)
	ring(m.chrome, Transform3D(Basis.IDENTITY, Vector3(0.0, -1.0, 0.0)), r * 0.2, 0.03, 14, 6)
	solid_cyl(Vector3(0.0, -0.17, 0.0), r * 0.94, 0.34)

## Wall-hung catwalk gallery: deck slab from x0..x1 / z0..z1 at height y, edge girders, knee braces and a tube railing on the
## open edges (`rail_gap` = [z_from, z_to] left open on the inner edge for stepping on from the lift).
func gallery(x0: float, x1: float, y: float, z0: float, z1: float, wall_side: float, rail_gap: Vector2) -> void:
	var m := mats
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var w := absf(x1 - x0)
	var d := absf(z1 - z0)
	var inner := x1 if wall_side < 0.0 else x0
	var outer := x0 if wall_side < 0.0 else x1
	box(m.grate, Vector3(cx, y - 0.06, cz), Vector3(w, 0.12, d))
	box(m.hull, Vector3(inner, y - 0.18, cz), Vector3(0.16, 0.4, d), 0.04)
	box(m.hull, Vector3(outer, y - 0.18, cz), Vector3(0.16, 0.4, d), 0.04)
	box(m.strip, Vector3(inner - wall_side * 0.09, y - 0.22, cz), Vector3(0.03, 0.06, d - 0.2))
	var bz := minf(z0, z1) + 0.4
	while bz < maxf(z0, z1):
		ibeam(m.hull, Vector3(x0, y - 0.24, bz), Vector3(x1, y - 0.24, bz), 0.16, 0.24, 0.03)
		tube(m.chrome, Vector3(outer, y - 2.2, bz), Vector3(lerpf(outer, inner, 0.8), y - 0.36, bz), 0.05, -1.0, 8)
		bz += 2.3
	solid_box(Vector3(cx, y - 0.15, cz), Vector3(w, 0.3, d))
	# Railing: inner edge (with the gap) and both ends.
	var runs: Array = []
	var za := minf(z0, z1)
	var zb := maxf(z0, z1)
	if rail_gap.y > rail_gap.x:
		runs.append([Vector3(inner, y, za), Vector3(inner, y, rail_gap.x)])
		runs.append([Vector3(inner, y, rail_gap.y), Vector3(inner, y, zb)])
	else:
		runs.append([Vector3(inner, y, za), Vector3(inner, y, zb)])
	runs.append([Vector3(inner, y, za), Vector3(outer, y, za)])
	runs.append([Vector3(inner, y, zb), Vector3(outer, y, zb)])
	for run in runs:
		var a: Vector3 = run[0]
		var b: Vector3 = run[1]
		var run_len := a.distance_to(b)
		if run_len < 0.3:
			continue
		var posts := maxi(int(run_len / 1.3), 1)
		for i in posts + 1:
			var p := a.lerp(b, float(i) / float(posts))
			tube(m.hull_dark, p, p + Vector3(0.0, 1.05, 0.0), 0.035, -1.0, 6)
			ball(m.chrome, p + Vector3(0.0, 1.07, 0.0), 0.05, 6, 4)
		tube(m.chrome, a + Vector3(0.0, 1.05, 0.0), b + Vector3(0.0, 1.05, 0.0), 0.035, -1.0, 6)
		tube(m.hull_dark, a + Vector3(0.0, 0.55, 0.0), b + Vector3(0.0, 0.55, 0.0), 0.022, -1.0, 6)
		var mid := (a + b) * 0.5
		var along := (b - a).normalized()
		solid_box(mid + Vector3(0.0, 0.55, 0.0), Vector3(0.1, 1.1, run_len), Basis.looking_at(along, Vector3.UP))

## Reverse-gravity lift base at the current transform: emitter ring flush with the deck, three field pylons and the receiver
## hoop at `top` hung from three rods.
func lift_base(radius: float, top: float, roof_y: float) -> void:
	var m := mats
	no_shadow(m.coil)
	no_shadow(m.strip)
	yprism(m.hull_dark, ngon(radius + 0.25, 24), Vector3.ZERO, 0.0, 0.012, ngon(radius + 0.25, 24))
	yprism(m.hazard, ngon(radius + 0.02, 24), Vector3.ZERO, 0.012, 0.016, ngon(radius + 0.02, 24))
	yprism(m.hull, ngon(radius - 0.14, 24), Vector3.ZERO, 0.016, 0.02, ngon(radius - 0.14, 24))
	ring(m.coil, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.03, 0.0)), radius - 0.3, 0.035, 28, 6)
	ring(m.coil, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.03, 0.0)), radius * 0.5, 0.03, 24, 6)
	for k in 3:
		var a := TAU * float(k) / 3.0 + PI / 6.0
		var p := Vector3(cos(a), 0.0, sin(a)) * (radius + 0.55)
		yprism(m.hull_dark, ngon(0.3, 6), p, 0.0, 0.22, ngon(0.24, 6))
		tube(m.hull, p + Vector3(0.0, 0.22, 0.0), p + Vector3(0.0, 1.5, 0.0), 0.14, 0.09, 8)
		ring(m.coil, Transform3D(Basis.IDENTITY, p + Vector3(0.0, 0.8, 0.0)), 0.16, 0.03, 12, 6)
		ring(m.coil, Transform3D(Basis.IDENTITY, p + Vector3(0.0, 1.1, 0.0)), 0.14, 0.03, 12, 6)
		ball(m.strip, p + Vector3(0.0, 1.58, 0.0), 0.11, 8, 6)
		solid_cyl(p + Vector3(0.0, 0.8, 0.0), 0.2, 1.6)
		var hp := Vector3(cos(a), 0.0, sin(a)) * (radius + 0.2)
		tube(m.chrome, hp + Vector3(0.0, top, 0.0), hp + Vector3(0.0, roof_y, 0.0), 0.03, -1.0, 6, false)
	ring(m.hull_light, Transform3D(Basis.IDENTITY, Vector3(0.0, top, 0.0)), radius + 0.2, 0.11, 28, 8)
	ring(m.coil, Transform3D(Basis.IDENTITY, Vector3(0.0, top - 0.16, 0.0)), radius + 0.1, 0.04, 28, 6)

## EXIT gate standing at the current transform (opening 3.5 m wide, 4 m tall, facing +Z toward the player): stepped pylons,
## buttress fins, a girder header with a coil and accent jamb lights.
func exit_gate(jamb: Material) -> void:
	var m := mats
	no_shadow(jamb)
	no_shadow(m.coil)
	for side in [-1.0, 1.0]:
		var s: float = side
		bevel_box(m.hull_dark, Vector3(s * 2.25, 0.35, 0.0), Vector3(1.2, 0.7, 1.3), 0.1)
		bevel_box(m.hull, Vector3(s * 2.2, 2.3, 0.0), Vector3(0.86, 3.3, 0.9), 0.1)
		bevel_box(m.hull_light, Vector3(s * 2.2, 4.15, 0.0), Vector3(1.0, 0.5, 1.04), 0.08)
		box(m.hazard, Vector3(s * 2.2, 0.36, 0.66), Vector3(1.0, 0.44, 0.03))
		box(jamb, Vector3(s * 1.76, 2.2, 0.2), Vector3(0.07, 3.5, 0.09))
		box(jamb, Vector3(s * 2.2, 2.3, 0.455), Vector3(0.12, 2.4, 0.03))
		beam(m.hull_dark, Vector3(s * 2.7, 0.7, -0.1), Vector3(s * 3.9, 0.0, -0.1), 0.2, 0.5, 0.05)
		beam(m.hull_dark, Vector3(s * 2.6, 3.9, -0.1), Vector3(s * 3.9, 0.0, -0.1), 0.14, 0.24, 0.04)
		tube(m.copper, Vector3(s * 2.72, 0.7, 0.3), Vector3(s * 2.72, 4.0, 0.3), 0.045, -1.0, 6)
		for by in [1.2, 2.3, 3.4]:
			bolt(m.chrome, Vector3(s * 2.2 + 0.3, by, 0.45), 0.05, Vector3(0.0, 0.0, 1.0))
			bolt(m.chrome, Vector3(s * 2.2 - 0.3, by, 0.45), 0.05, Vector3(0.0, 0.0, 1.0))
	ibeam(m.hull, Vector3(-2.9, 4.62, 0.0), Vector3(2.9, 4.62, 0.0), 0.9, 0.5, 0.08)
	bevel_box(m.hull_dark, Vector3(0.0, 5.3, -0.1), Vector3(4.4, 0.9, 0.3), 0.08)
	var coil_xf := Transform3D(Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5), Vector3(0.0, 4.62, 0.0))
	for cx in [-1.6, -0.8, 0.0, 0.8, 1.6]:
		ring(m.coil, coil_xf.translated(Vector3(cx, 0.0, 0.0)), 0.42, 0.05, 14, 6)
