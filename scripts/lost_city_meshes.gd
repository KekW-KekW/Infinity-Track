extends RefCounted
## Mesh kit for the Lost City car: collects hand-placed detail geometry (chamfered boxes, broken slabs, lathed parts, tubes,
## torn panels, corrugated sheets, foliage cards) into one mesh per area, with one surface per material.
## Points are given counter-clockwise as seen from outside, in the space of `xf`.

class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

var areas: Dictionary = {}
var rng := RandomNumberGenerator.new()
var col := Color.WHITE
var xf := Transform3D.IDENTITY
var _stack: Array[Transform3D] = []
var _flip := false
var _s: Surf
var _area := "main"
var _mat := "concrete"

func _init(seed_v: int = 1) -> void:
	rng.seed = seed_v
	_pick()

func _pick() -> void:
	if not areas.has(_area):
		areas[_area] = {}
	var d: Dictionary = areas[_area]
	if not d.has(_mat):
		d[_mat] = Surf.new()
	_s = d[_mat]

func area(name: String) -> void:
	_area = name
	_pick()

func use(mat: String, color: Color = Color.WHITE) -> void:
	_mat = mat
	col = color
	_pick()

func push(t: Transform3D) -> void:
	_stack.append(xf)
	xf = xf * t
	_flip = xf.basis.determinant() < 0.0

func push_abs(t: Transform3D) -> void:
	_stack.append(xf)
	xf = t
	_flip = xf.basis.determinant() < 0.0

func pop() -> void:
	xf = _stack.pop_back()
	_flip = xf.basis.determinant() < 0.0

func at(pos: Vector3, yaw: float = 0.0, pitch: float = 0.0, roll: float = 0.0, s: float = 1.0) -> void:
	push(Transform3D(Basis.from_euler(Vector3(pitch, yaw, roll)).scaled(Vector3.ONE * s), pos))

func rf(a: float, b: float) -> float:
	return rng.randf_range(a, b)

func chance(p: float) -> bool:
	return rng.randf() < p

static func shade(c: Color, f: float) -> Color:
	return Color(minf(c.r * f, 1.0), minf(c.g * f, 1.0), minf(c.b * f, 1.0), c.a)

# ---------------------------------------------------------------- faces

func quad_c(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	var s := _s
	var k := s.v.size()
	var pa := xf * a
	var pb := xf * b
	var pc := xf * c
	var pd := xf * d
	var nn := (pc - pa).cross(pd - pb)
	if _flip:
		nn = -nn
	nn = nn.normalized()
	s.v.append(pa); s.v.append(pb); s.v.append(pc); s.v.append(pd)
	s.n.append(nn); s.n.append(nn); s.n.append(nn); s.n.append(nn)
	s.u.append(ua); s.u.append(ub); s.u.append(uc); s.u.append(ud)
	s.c.append(ca); s.c.append(cb); s.c.append(cc); s.c.append(cd)
	if _flip:
		s.i.append(k); s.i.append(k + 1); s.i.append(k + 2); s.i.append(k); s.i.append(k + 2); s.i.append(k + 3)
	else:
		s.i.append(k); s.i.append(k + 2); s.i.append(k + 1); s.i.append(k); s.i.append(k + 3); s.i.append(k + 2)

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	quad_c(a, b, c, d, col, col, col, col, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))

func quad_uv(a: Vector3, b: Vector3, c: Vector3, d: Vector3, r: Rect2) -> void:
	quad_c(a, b, c, d, col, col, col, col, Vector2(r.position.x, r.end.y), r.end, Vector2(r.end.x, r.position.y), r.position)

## Colour fades from the first edge (a-b) to the second (d-c): used for rooms that fall into darkness.
func quad_fade(a: Vector3, b: Vector3, c: Vector3, d: Vector3, near: Color, far: Color) -> void:
	quad_c(a, b, c, d, near, near, far, far, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))

func tri(a: Vector3, b: Vector3, c: Vector3) -> void:
	var s := _s
	var k := s.v.size()
	var pa := xf * a
	var pb := xf * b
	var pc := xf * c
	var nn := (pb - pa).cross(pc - pa).normalized()
	if _flip:
		nn = -nn
	for p: Vector3 in [pa, pb, pc]:
		s.v.append(p)
		s.n.append(nn)
		s.c.append(col)
		s.u.append(Vector2(p.x, p.y))
	if _flip:
		s.i.append(k); s.i.append(k + 1); s.i.append(k + 2)
	else:
		s.i.append(k); s.i.append(k + 2); s.i.append(k + 1)

# ---------------------------------------------------------------- boxes

## Box by centre and size. `b` > 0 chamfers every edge so it catches light (and ink) like a cast block.
func box(ctr: Vector3, size: Vector3, b: float = 0.0) -> void:
	var h := size * 0.5
	if b <= 0.0:
		_box_faces(ctr, h, Vector3.ZERO)
		return
	b = minf(b, minf(h.x, minf(h.y, h.z)) * 0.8)
	_box_faces(ctr, h, Vector3(b, b, b))
	for s1: float in [-1.0, 1.0]:
		for s2: float in [-1.0, 1.0]:
			_q4(ctr, Vector3(-h.x + b, s1 * h.y, s2 * (h.z - b)), Vector3(-h.x + b, s1 * (h.y - b), s2 * h.z), Vector3(h.x - b, s1 * (h.y - b), s2 * h.z), Vector3(h.x - b, s1 * h.y, s2 * (h.z - b)))
			_q4(ctr, Vector3(s1 * h.x, -h.y + b, s2 * (h.z - b)), Vector3(s1 * h.x, h.y - b, s2 * (h.z - b)), Vector3(s1 * (h.x - b), h.y - b, s2 * h.z), Vector3(s1 * (h.x - b), -h.y + b, s2 * h.z))
			_q4(ctr, Vector3(s1 * h.x, s2 * (h.y - b), -h.z + b), Vector3(s1 * (h.x - b), s2 * h.y, -h.z + b), Vector3(s1 * (h.x - b), s2 * h.y, h.z - b), Vector3(s1 * h.x, s2 * (h.y - b), h.z - b))
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var a1 := Vector3(sx * h.x, sy * (h.y - b), sz * (h.z - b))
				var a2 := Vector3(sx * (h.x - b), sy * h.y, sz * (h.z - b))
				var a3 := Vector3(sx * (h.x - b), sy * (h.y - b), sz * h.z)
				if (a2 - a1).cross(a3 - a1).dot(a1 + a2 + a3) > 0.0:
					tri(ctr + a1, ctr + a2, ctr + a3)
				else:
					tri(ctr + a1, ctr + a3, ctr + a2)

## Quad around a convex body centred on `o`, turned to face outwards.
func _q4(o: Vector3, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	if (c - a).cross(d - b).dot(a + b + c + d) > 0.0:
		quad(o + a, o + b, o + c, o + d)
	else:
		quad(o + a, o + d, o + c, o + b)

func _box_faces(o: Vector3, h: Vector3, b: Vector3) -> void:
	var x := h.x - b.x
	var y := h.y - b.y
	var z := h.z - b.z
	quad(o + Vector3(h.x, -y, z), o + Vector3(h.x, -y, -z), o + Vector3(h.x, y, -z), o + Vector3(h.x, y, z))
	quad(o + Vector3(-h.x, -y, -z), o + Vector3(-h.x, -y, z), o + Vector3(-h.x, y, z), o + Vector3(-h.x, y, -z))
	quad(o + Vector3(-x, h.y, z), o + Vector3(x, h.y, z), o + Vector3(x, h.y, -z), o + Vector3(-x, h.y, -z))
	quad(o + Vector3(-x, -h.y, -z), o + Vector3(x, -h.y, -z), o + Vector3(x, -h.y, z), o + Vector3(-x, -h.y, z))
	quad(o + Vector3(-x, -y, h.z), o + Vector3(x, -y, h.z), o + Vector3(x, y, h.z), o + Vector3(-x, y, h.z))
	quad(o + Vector3(x, -y, -h.z), o + Vector3(-x, -y, -h.z), o + Vector3(-x, y, -h.z), o + Vector3(x, y, -h.z))

func box_mm(a: Vector3, b: Vector3, bev: float = 0.0) -> void:
	box((a + b) * 0.5, (b - a).abs(), bev)

## Bar between two points with a rectangular section.
func beam(a: Vector3, b: Vector3, w: float, h: float, bev: float = 0.0) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.001:
		return
	var up := Vector3.UP if absf(d.normalized().y) < 0.98 else Vector3.RIGHT
	push(Transform3D(Basis.looking_at(d, up), (a + b) * 0.5))
	box(Vector3.ZERO, Vector3(w, h, l), bev)
	pop()

# ---------------------------------------------------------------- polygons

## Extrudes a 2D outline (local XY, any winding) from z0 to z1. `bev` chamfers the z1 rim.
func prism(outline: PackedVector2Array, z0: float, z1: float, bev: float = 0.0, side_col: Color = Color(-1, 0, 0)) -> void:
	var pts := outline
	if not _is_ccw(pts):
		pts = pts.duplicate()
		pts.reverse()
	var ids := Geometry2D.triangulate_polygon(pts)
	if ids.is_empty():
		return
	var top := pts
	if bev > 0.0:
		top = _inset(pts, bev)
	var face := col
	for k in range(0, ids.size(), 3):
		var a := ids[k]
		var b := ids[k + 1]
		var c := ids[k + 2]
		if (pts[b] - pts[a]).cross(pts[c] - pts[a]) < 0.0:
			var t := b
			b = c
			c = t
		tri(Vector3(top[a].x, top[a].y, z1), Vector3(top[b].x, top[b].y, z1), Vector3(top[c].x, top[c].y, z1))
		tri(Vector3(pts[a].x, pts[a].y, z0), Vector3(pts[c].x, pts[c].y, z0), Vector3(pts[b].x, pts[b].y, z0))
	if side_col.r >= 0.0:
		col = side_col
	var n := pts.size()
	for k in n:
		var p := pts[k]
		var q := pts[(k + 1) % n]
		quad(Vector3(p.x, p.y, z0), Vector3(q.x, q.y, z0), Vector3(q.x, q.y, z1 - bev), Vector3(p.x, p.y, z1 - bev))
		if bev > 0.0:
			var p2 := top[k]
			var q2 := top[(k + 1) % n]
			quad(Vector3(p.x, p.y, z1 - bev), Vector3(q.x, q.y, z1 - bev), Vector3(q2.x, q2.y, z1), Vector3(p2.x, p2.y, z1))
	col = face

static func _is_ccw(p: PackedVector2Array) -> bool:
	var a := 0.0
	for k in p.size():
		a += p[k].cross(p[(k + 1) % p.size()])
	return a > 0.0

static func _inset(p: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := p.size()
	for k in n:
		var e1 := (p[k] - p[(k + n - 1) % n]).normalized()
		var e2 := (p[(k + 1) % n] - p[k]).normalized()
		var n1 := Vector2(-e1.y, e1.x)
		var n2 := Vector2(-e2.y, e2.x)
		var m := n1 + n2
		if m.length() < 0.2:
			m = n1
		out.append(p[k] + m.normalized() * d)
	return out

## Irregular outline around the origin.
func blob(rx: float, ry: float, n: int, rough: float = 0.28) -> PackedVector2Array:
	var out := PackedVector2Array()
	var off := rf(0.0, TAU)
	for k in n:
		var a := off + TAU * (float(k) + rf(-0.28, 0.28)) / float(n)
		var r := rf(1.0 - rough, 1.0)
		out.append(Vector2(cos(a) * rx * r, sin(a) * ry * r))
	return out

## Broken concrete slab lying flat (local Y up), rough sides, sometimes with bent rebar sticking out.
func slab(pos: Vector3, rx: float, rz: float, thick: float, yaw: float, pitch: float, roll: float, rebar: bool = false) -> void:
	at(pos, yaw, pitch, roll)
	var o := blob(rx, rz, rng.randi_range(6, 9))
	push(Transform3D(Basis(Vector3.RIGHT, Vector3.BACK * -1.0, Vector3.UP), Vector3.ZERO))
	prism(o, -thick * 0.5, thick * 0.5, minf(0.05, thick * 0.25), shade(col, 0.78))
	pop()
	if rebar:
		var keep := col
		var km := _mat
		for k in rng.randi_range(2, 5):
			var p := o[rng.randi() % o.size()] * 0.85
			var dir := Vector3(p.x, 0.0, -p.y).normalized()
			rebar_rod(Vector3(p.x, rf(-0.2, 0.2) * thick, -p.y), dir, rf(0.35, 0.9))
		use(km, keep)
	pop()

## Angular lump of rubble.
func rock(pos: Vector3, size: Vector3) -> void:
	at(pos, rf(0, TAU), rf(-0.5, 0.5), rf(-0.5, 0.5))
	var h := size * 0.5
	var t := rf(0.45, 0.8)
	var n := rng.randi_range(5, 7)
	var lo := blob(h.x, h.z, n, 0.3)
	var hi := PackedVector2Array()
	var sh := Vector2(rf(-0.2, 0.2) * h.x, rf(-0.2, 0.2) * h.z)
	for p in lo:
		hi.append(p * rf(t - 0.15, t + 0.1) + sh)
	var ly := PackedFloat32Array()
	var hy := PackedFloat32Array()
	for k in n:
		ly.append(-h.y * rf(0.1, 0.6))
		hy.append(h.y * rf(0.55, 1.0))
	var ct := Vector3(sh.x, h.y * rf(0.8, 1.0), sh.y)
	var cb := Vector3(0, -h.y, 0)
	for k in n:
		var m := (k + 1) % n
		var a := Vector3(lo[k].x, ly[k], lo[k].y)
		var b := Vector3(lo[m].x, ly[m], lo[m].y)
		var c := Vector3(hi[m].x, hy[m], hi[m].y)
		var d := Vector3(hi[k].x, hy[k], hi[k].y)
		tri(a, c, b)
		tri(a, d, c)
		tri(d, ct, c)
		tri(a, b, cb)
	pop()

## Wall panel (local XY, facing +Z) whose chosen sides are torn: l, r, b, t.
func torn(u0: float, v0: float, u1: float, v1: float, z0: float, z1: float, l: bool, r: bool, b: bool, t: bool, depth: float = 0.3, side: Color = Color(-1, 0, 0)) -> void:
	var w := u1 - u0
	var h := v1 - v0
	var dx := minf(w * 0.45, depth)
	var dy := minf(h * 0.45, depth)
	var p := PackedVector2Array()
	p.append(Vector2(u0 + (rf(0, dx) if l else 0.0), v0 + (rf(0, dy) if b else 0.0)))
	if b:
		_teeth(p, Vector2(u0, v0), Vector2(u1, v0), Vector2(0, 1), dy)
	p.append(Vector2(u1 - (rf(0, dx) if r else 0.0), v0 + (rf(0, dy) if b else 0.0)))
	if r:
		_teeth(p, Vector2(u1, v0), Vector2(u1, v1), Vector2(-1, 0), dx)
	p.append(Vector2(u1 - (rf(0, dx) if r else 0.0), v1 - (rf(0, dy) if t else 0.0)))
	if t:
		_teeth(p, Vector2(u1, v1), Vector2(u0, v1), Vector2(0, -1), dy)
	p.append(Vector2(u0 + (rf(0, dx) if l else 0.0), v1 - (rf(0, dy) if t else 0.0)))
	if l:
		_teeth(p, Vector2(u0, v1), Vector2(u0, v0), Vector2(1, 0), dx)
	prism(p, z0, z1, 0.0, side if side.r >= 0.0 else shade(col, 0.8))

func _teeth(p: PackedVector2Array, a: Vector2, b: Vector2, inw: Vector2, d: float) -> void:
	var n := clampi(int(a.distance_to(b) / 0.3), 1, 9)
	for k in n:
		p.append(a.lerp(b, (float(k) + 0.5 + rf(-0.3, 0.3)) / float(n)) + inw * rf(0.0, d))

# ---------------------------------------------------------------- round things

func tube(pts: PackedVector3Array, r0: float, r1: float = -1.0, sides: int = 6, caps: bool = true) -> void:
	if r1 < 0.0:
		r1 = r0
	var n := pts.size()
	if n < 2:
		return
	var s := _s
	var base := s.v.size()
	var prev := Vector3.ZERO
	var run := 0.0
	for k in n:
		var t := (pts[mini(k + 1, n - 1)] - pts[maxi(k - 1, 0)]).normalized()
		var up := prev
		if k == 0:
			up = Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT
		var bn := t.cross(up)
		if bn.length_squared() < 1e-5:
			bn = t.cross(Vector3(0.3, 0.5, 0.8))
		bn = bn.normalized()
		var nn := bn.cross(t).normalized()
		prev = nn
		if k > 0:
			run += pts[k].distance_to(pts[k - 1])
		var r := lerpf(r0, r1, float(k) / float(n - 1))
		for j in sides + 1:
			var a := TAU * float(j) / float(sides)
			var d := nn * cos(a) + bn * sin(a)
			s.v.append(xf * (pts[k] + d * r))
			s.n.append((xf.basis * d).normalized())
			s.u.append(Vector2(float(j) / float(sides) * TAU * r0, run))
			s.c.append(col)
	var w := sides + 1
	for k in n - 1:
		for j in sides:
			var a := base + k * w + j
			var order := [a, a + w, a + 1, a + 1, a + w, a + w + 1]
			if _flip:
				order = [a, a + 1, a + w, a + 1, a + w + 1, a + w]
			for o: int in order:
				s.i.append(o)
	if caps:
		for e in 2:
			var k := 0 if e == 0 else n - 1
			var t := (pts[1] - pts[0]).normalized() if e == 0 else (pts[n - 1] - pts[n - 2]).normalized()
			var ring := PackedVector3Array()
			var inv := xf.affine_inverse()
			for j in sides:
				ring.append(inv * s.v[base + k * w + j])
			for j in range(1, sides - 1):
				var nrm := (ring[j] - ring[0]).cross(ring[j + 1] - ring[0])
				if nrm.dot(t if e == 1 else -t) > 0.0:
					tri(ring[0], ring[j], ring[j + 1])
				else:
					tri(ring[0], ring[j + 1], ring[j])

## Surface of revolution about local Y. Profile = (radius, y) from bottom to top, outside surface.
func lathe(prof: PackedVector2Array, sides: int = 14, smooth: bool = false) -> void:
	var s := _s
	var run := 0.0
	for k in prof.size() - 1:
		var p := prof[k]
		var q := prof[k + 1]
		var d := (q - p)
		if d.length() < 1e-5:
			continue
		var n2 := Vector2(d.y, -d.x).normalized()
		var na := n2
		var nb := n2
		if smooth:
			if k > 0:
				var e := (p - prof[k - 1]).normalized()
				na = (n2 + Vector2(e.y, -e.x)).normalized()
			if k < prof.size() - 2:
				var e := (prof[k + 2] - q).normalized()
				nb = (n2 + Vector2(e.y, -e.x)).normalized()
		var base := s.v.size()
		for j in sides + 1:
			var a := TAU * float(j) / float(sides)
			var ca := cos(a)
			var sa := sin(a)
			s.v.append(xf * Vector3(ca * p.x, p.y, sa * p.x))
			s.v.append(xf * Vector3(ca * q.x, q.y, sa * q.x))
			s.n.append((xf.basis * Vector3(ca * na.x, na.y, sa * na.x)).normalized())
			s.n.append((xf.basis * Vector3(ca * nb.x, nb.y, sa * nb.x)).normalized())
			var uu := float(j) / float(sides) * TAU * maxf(p.x, q.x)
			s.u.append(Vector2(uu, run))
			s.u.append(Vector2(uu, run + d.length()))
			s.c.append(col)
			s.c.append(col)
		for j in sides:
			var a := base + j * 2
			var order := [a, a + 2, a + 1, a + 1, a + 2, a + 3]
			if _flip:
				order = [a, a + 1, a + 2, a + 1, a + 3, a + 2]
			for o: int in order:
				s.i.append(o)
		run += d.length()

func cyl(pos: Vector3, r: float, h: float, sides: int = 12, r_top: float = -1.0, bev: float = 0.0) -> void:
	var t := r if r_top < 0.0 else r_top
	push(Transform3D(Basis.IDENTITY, pos))
	if bev > 0.0:
		lathe(PackedVector2Array([Vector2(0, 0), Vector2(r - bev, 0), Vector2(r, bev), Vector2(t, h - bev), Vector2(t - bev, h), Vector2(0, h)]), sides)
	else:
		lathe(PackedVector2Array([Vector2(0, 0), Vector2(r, 0), Vector2(t, h), Vector2(0, h)]), sides)
	pop()

# ---------------------------------------------------------------- smooth patches

## Smooth (nu+1) x (nv+1) sheet of points, row major by u. Outside is (dP/du x dP/dv).
func patch(pts: PackedVector3Array, nu: int, nv: int, uv_scale: Vector2 = Vector2.ONE, flip: bool = false, cols: PackedColorArray = PackedColorArray()) -> void:
	var s := _s
	var base := s.v.size()
	var w := nv + 1
	var f := flip != _flip
	for i in nu + 1:
		for j in w:
			var p := pts[i * w + j]
			var du := pts[mini(i + 1, nu) * w + j] - pts[maxi(i - 1, 0) * w + j]
			var dv := pts[i * w + mini(j + 1, nv)] - pts[i * w + maxi(j - 1, 0)]
			var nn := du.cross(dv)
			if nn.length_squared() < 1e-12:
				var i2 := clampi(i, 1, nu - 1) if nu > 1 else i
				var j2 := clampi(j, 1, nv - 1) if nv > 1 else j
				du = pts[mini(i2 + 1, nu) * w + j2] - pts[maxi(i2 - 1, 0) * w + j2]
				dv = pts[i2 * w + mini(j2 + 1, nv)] - pts[i2 * w + maxi(j2 - 1, 0)]
				nn = du.cross(dv)
			nn = (xf.basis * nn.normalized()).normalized()
			if flip:
				nn = -nn
			s.v.append(xf * p)
			s.n.append(nn)
			s.u.append(Vector2(float(i) / float(nu) * uv_scale.x, float(j) / float(nv) * uv_scale.y))
			s.c.append(cols[i * w + j] if not cols.is_empty() else col)
	for i in nu:
		for j in nv:
			var a := base + i * w + j
			var order := [a, a + w + 1, a + w, a, a + 1, a + w + 1]
			if f:
				order = [a, a + w, a + w + 1, a, a + w + 1, a + 1]
			for o: int in order:
				s.i.append(o)

# ---------------------------------------------------------------- ruin details

func rebar_rod(from: Vector3, dir: Vector3, length: float, droop: float = 0.35) -> void:
	use("metal", Color(0.42, 0.24, 0.15, 1.0))
	var pts := PackedVector3Array([from])
	var d := dir.normalized()
	var p := from
	for k in 4:
		d = (d + Vector3(rf(-0.22, 0.22), rf(-0.22, 0.22) - droop * 0.35, rf(-0.22, 0.22))).normalized()
		p += d * length * 0.25
		pts.append(p)
	tube(pts, 0.016, 0.014, 4, false)

## Sagging cable between two points.
func cable(a: Vector3, b: Vector3, sag: float, r: float = 0.025, n: int = 12, color: Color = Color(0.025, 0.024, 0.022)) -> void:
	use("rubber", color)
	var pts := PackedVector3Array()
	for k in n + 1:
		var t := float(k) / float(n)
		pts.append(a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0))
	tube(pts, r, r, 4, false)

## Dented corrugated sheet in local XY facing +Z, centred; ridges run along Y.
func sheet(w: float, h: float, color: Color, bend: float = 0.06, deep: bool = true) -> void:
	use("sheet", color)
	var waves := int(w / 0.13)
	var nu := waves * 4 if deep else 4
	var nv := 4
	var pts := PackedVector3Array()
	var k1 := rf(-1, 1) * bend
	var k2 := rf(-1, 1) * bend
	var k3 := rf(0, TAU)
	var torn_i := rf(0.0, 1.0)
	for i in nu + 1:
		var u := float(i) / float(nu)
		for j in nv + 1:
			var v := float(j) / float(nv)
			var z := k1 * sin(u * PI) * 1.6 + k2 * (v * 2.0 - 1.0) * (u * 2.0 - 1.0) * 1.6 + bend * 0.5 * sin(v * 5.0 + k3)
			if deep:
				z += 0.016 * sin(u * waves * TAU)
			var edge := 0.0
			if j == 0 or j == nv:
				edge = 0.05 * sin(u * 9.0 + k3) * (1.0 if absf(u - torn_i) < 0.25 else 0.3)
			pts.append(Vector3((u - 0.5) * w, (v - 0.5) * h + edge, z))
	# V runs across the ridges in the texture, so feed metres straight in.
	patch(pts, nu, nv, Vector2(w, h))

## Alpha card facing +Z in local space.
func card(w: float, h: float, r: Rect2, sway_top: bool = false) -> void:
	var a := col
	var b := col
	a.a = 1.0 if not sway_top else 0.0
	b.a = 0.0 if not sway_top else 1.0
	quad_c(Vector3(-w * 0.5, 0, 0), Vector3(w * 0.5, 0, 0), Vector3(w * 0.5, h, 0), Vector3(-w * 0.5, h, 0), a, a, b, b, Vector2(r.position.x, r.end.y), r.end, Vector2(r.end.x, r.position.y), r.position)

func grass(pos: Vector3, size: float = 0.5, color: Color = Color(1, 1, 1)) -> void:
	use("grass", color)
	var yaw := rf(0, PI)
	for k in 3:
		at(pos + Vector3(0, -0.03, 0), yaw + PI * float(k) / 3.0, rf(-0.12, 0.12))
		card(size * rf(1.1, 1.6), size * rf(0.8, 1.2), Rect2(0, 0, 1, 1), true)
		pop()

# ---------------------------------------------------------------- output

func commit(area_name: String, mats: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var d: Dictionary = areas.get(area_name, {})
	for key: String in d:
		var s: Surf = d[key]
		if s.v.is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = s.v
		arr[Mesh.ARRAY_NORMAL] = s.n
		arr[Mesh.ARRAY_TEX_UV] = s.u
		arr[Mesh.ARRAY_COLOR] = s.c
		arr[Mesh.ARRAY_INDEX] = s.i
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats.get(key))
	return mesh

func tri_count() -> int:
	var t := 0
	for a: String in areas:
		for m: String in areas[a]:
			t += (areas[a][m] as Surf).i.size() / 3
	return t
