extends Node3D
## Woods Car robot animals: bear, coyote, rabbit and deer, each a machine built in code from armour plates over a dark
## frame, with joint discs, pistons, cables and glow lines, painted like the real animal (two coats per kind).
## Every limb is its own node, so the animals are articulated: legs are placed by a small two-bone solver each frame,
## which gives a walk, trot, gallop or hop that matches the speed the animal really moves at, plus poses the behaviour
## script (woods_animal.gd) blends in: rearing, crouching, a raised paw, an open jaw, a lowered head, flat ears.
## Front is +Z, feet at y = 0. Call setup(kind, variant) once, then advance(delta) every frame.
## antlers() is shared with the Hunting Totem trophy in woods_car_1.gd.

const PLATING := "res://assets/woods_car/shaders/woods_plating.gdshader"
const KINDS: Array[String] = ["bear", "coyote", "rabbit", "deer"]

## Surface kinds, stored in the alpha of each vertex's paint colour (see the shader).
const PAINT := 1.0
const METAL := 0.75
const RUBBER := 0.5
const GLOW := 0.2

const FRAME := Color(0.115, 0.12, 0.135, METAL)
const STEEL := Color(0.42, 0.43, 0.46, METAL)
const CABLE := Color(0.05, 0.05, 0.06, RUBBER)

## Two coats per kind, named after the animal they are painted like.
const COATS := {
	"bear": [
		{"name": "GRIZZLY", "coat": Color(0.43, 0.31, 0.21), "back": Color(0.6, 0.49, 0.35), "pale": Color(0.74, 0.62, 0.46), "dark": Color(0.23, 0.16, 0.11),
			"nose": Color(0.05, 0.045, 0.045), "claw": Color(0.16, 0.14, 0.12), "glow": Color(1.0, 0.6, 0.14)},
		{"name": "BLACK BEAR", "coat": Color(0.105, 0.105, 0.115), "back": Color(0.17, 0.17, 0.18), "pale": Color(0.62, 0.49, 0.34), "dark": Color(0.055, 0.055, 0.06),
			"nose": Color(0.03, 0.03, 0.03), "claw": Color(0.34, 0.31, 0.26), "glow": Color(1.0, 0.72, 0.2)},
	],
	"coyote": [
		{"name": "COYOTE", "coat": Color(0.67, 0.59, 0.47), "back": Color(0.43, 0.41, 0.38), "pale": Color(0.91, 0.88, 0.8), "dark": Color(0.63, 0.44, 0.28),
			"nose": Color(0.05, 0.045, 0.045), "claw": Color(0.1, 0.09, 0.08), "glow": Color(0.3, 0.9, 1.0)},
		{"name": "GREY COYOTE", "coat": Color(0.58, 0.575, 0.55), "back": Color(0.33, 0.33, 0.335), "pale": Color(0.9, 0.89, 0.86), "dark": Color(0.5, 0.43, 0.35),
			"nose": Color(0.05, 0.045, 0.045), "claw": Color(0.1, 0.09, 0.08), "glow": Color(0.35, 0.8, 1.0)},
	],
	"rabbit": [
		{"name": "COTTONTAIL", "coat": Color(0.6, 0.52, 0.42), "back": Color(0.46, 0.4, 0.32), "pale": Color(0.95, 0.94, 0.9), "dark": Color(0.67, 0.5, 0.34),
			"nose": Color(0.85, 0.55, 0.58), "claw": Color(0.2, 0.17, 0.15), "glow": Color(1.0, 0.45, 0.72)},
		{"name": "SNOWSHOE HARE", "coat": Color(0.92, 0.92, 0.9), "back": Color(0.82, 0.83, 0.84), "pale": Color(0.98, 0.98, 0.97), "dark": Color(0.1, 0.1, 0.11),
			"nose": Color(0.85, 0.58, 0.62), "claw": Color(0.25, 0.23, 0.22), "glow": Color(1.0, 0.5, 0.8)},
	],
	"deer": [
		{"name": "WHITETAIL BUCK", "coat": Color(0.67, 0.49, 0.32), "back": Color(0.54, 0.38, 0.24), "pale": Color(0.95, 0.94, 0.9), "dark": Color(0.33, 0.25, 0.18),
			"nose": Color(0.05, 0.045, 0.045), "claw": Color(0.09, 0.08, 0.075), "glow": Color(0.35, 1.0, 0.72), "bone": Color(0.84, 0.78, 0.64)},
		{"name": "MULE DEER", "coat": Color(0.57, 0.53, 0.48), "back": Color(0.43, 0.4, 0.36), "pale": Color(0.94, 0.93, 0.9), "dark": Color(0.2, 0.18, 0.17),
			"nose": Color(0.05, 0.045, 0.045), "claw": Color(0.09, 0.08, 0.075), "glow": Color(0.4, 1.0, 0.85), "bone": Color(0.78, 0.74, 0.64)},
	],
}

## Size facts the behaviour script needs: shoulder height, body length, body radius, where a hit lands.
const SIZES := {
	"bear": {"height": 1.75, "length": 3.0, "radius": 0.95, "center": Vector3(0, 0.95, 0.2)},
	"coyote": {"height": 1.1, "length": 1.8, "radius": 0.5, "center": Vector3(0, 0.6, 0.1)},
	"rabbit": {"height": 1.05, "length": 1.0, "radius": 0.36, "center": Vector3(0, 0.38, 0.05)},
	"deer": {"height": 2.3, "length": 2.1, "radius": 0.62, "center": Vector3(0, 1.05, 0.1)},
}

## Gait tables: phase offset of each leg (front left, front right, hind left, hind right), share of the cycle a foot
## spends on the ground, how high it lifts, how far the body bobs and rocks.
const GAITS := {
	"walk": {"off": [0.0, 0.5, 0.75, 0.25], "duty": 0.62, "lift": 0.5, "bob": 0.012, "rock": 0.0, "air": 0.0},
	"trot": {"off": [0.0, 0.5, 0.5, 0.0], "duty": 0.5, "lift": 0.7, "bob": 0.03, "rock": 0.0, "air": 0.0},
	"gallop": {"off": [0.08, 0.0, 0.58, 0.5], "duty": 0.36, "lift": 1.0, "bob": 0.05, "rock": 0.16, "air": 0.25},
	"hop": {"off": [0.04, 0.0, 0.5, 0.5], "duty": 0.42, "lift": 1.0, "bob": 0.02, "rock": 0.24, "air": 1.0},
}

# ---------------------------------------------------------------- geometry toolkit

## Hard-surface mesh builder: flat-shaded facets for plates and frames, smooth shading for cables and lenses.
class Mech:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()

	func _push(p: Vector3, nn: Vector3, col: Color, wear: float) -> void:
		v.append(p)
		n.append(nn)
		c.append(col)
		uv.append(Vector2(wear, 0.0))

	## Flat triangle whose front faces along `dir`.
	func tri_dir(a: Vector3, b: Vector3, d: Vector3, col: Color, dir: Vector3, wear: float = 0.0) -> void:
		var nn := (b - a).cross(d - a)
		if nn.length_squared() < 1.0e-14:
			return
		nn = nn.normalized()
		if nn.dot(dir) < 0.0:
			nn = -nn
			var t := b
			b = d
			d = t
		_push(a, nn, col, wear)
		_push(d, nn, col, wear)
		_push(b, nn, col, wear)

	## Flat triangle facing away from the point `inside`.
	func tri(a: Vector3, b: Vector3, d: Vector3, col: Color, inside: Vector3, wear: float = 0.0) -> void:
		tri_dir(a, b, d, col, (a + b + d) / 3.0 - inside, wear)

	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color, inside: Vector3, wear: float = 0.0) -> void:
		tri(a, b, d, col, inside, wear)
		tri(a, d, e, col, inside, wear)

	func quad_dir(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color, dir: Vector3, wear: float = 0.0) -> void:
		tri_dir(a, b, d, col, dir, wear)
		tri_dir(a, d, e, col, dir, wear)

	## Smooth triangle (own normal per corner), front facing along the corner normals.
	func tri_s(a: Vector3, na: Vector3, b: Vector3, nb: Vector3, d: Vector3, nd: Vector3, col: Color) -> void:
		var g := (b - a).cross(d - a)
		if g.length_squared() < 1.0e-14:
			return
		if g.dot(na + nb + nd) < 0.0:
			_push(a, na, col, 0.0)
			_push(b, nb, col, 0.0)
			_push(d, nd, col, 0.0)
		else:
			_push(a, na, col, 0.0)
			_push(d, nd, col, 0.0)
			_push(b, nb, col, 0.0)

	## A plate cut from the flat outline `pts` (local XY of `xf`), `depth` thick along local +Z, with a bevelled,
	## paint-worn front edge.
	func prism(pts: PackedVector2Array, xf: Transform3D, depth: float, bevel: float, col: Color, back: bool = false) -> void:
		var cnt := pts.size()
		if cnt < 3:
			return
		var cen := Vector2.ZERO
		for p in pts:
			cen += p
		cen /= float(cnt)
		var inside := xf * Vector3(cen.x, cen.y, depth * 0.5)
		var b_ring: Array[Vector3] = []
		var m_ring: Array[Vector3] = []
		var t_ring: Array[Vector3] = []
		for p in pts:
			var to_c := cen - p
			var ins := p + (to_c.normalized() * minf(bevel, to_c.length() * 0.6) if to_c.length() > 0.0001 else Vector2.ZERO)
			b_ring.append(xf * Vector3(p.x, p.y, 0.0))
			m_ring.append(xf * Vector3(p.x, p.y, maxf(depth - bevel, depth * 0.35)))
			t_ring.append(xf * Vector3(ins.x, ins.y, depth))
		var top_c := xf * Vector3(cen.x, cen.y, depth)
		var side := Color(col.r * 0.78, col.g * 0.78, col.b * 0.78, col.a)
		for i in cnt:
			var j := (i + 1) % cnt
			tri(top_c, t_ring[i], t_ring[j], col, inside)
			quad(m_ring[i], m_ring[j], t_ring[j], t_ring[i], col, inside, 1.0)
			quad(b_ring[i], b_ring[j], m_ring[j], m_ring[i], side, inside)
			if back:
				tri(xf * Vector3(cen.x, cen.y, 0.0), b_ring[i], b_ring[j], side, inside)

	## Chamfered block: `size` along the axes of `xf`, centred on its origin.
	func block(xf: Transform3D, size: Vector3, bevel: float, col: Color) -> void:
		var hx := size.x * 0.5
		var hy := size.y * 0.5
		var k := minf(bevel, minf(hx, hy) * 0.6)
		var o := PackedVector2Array([Vector2(-hx + k, -hy), Vector2(hx - k, -hy), Vector2(hx, -hy + k), Vector2(hx, hy - k),
			Vector2(hx - k, hy), Vector2(-hx + k, hy), Vector2(-hx, hy - k), Vector2(-hx, -hy + k)])
		prism(o, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, -size.z * 0.5)), size.z, bevel, col, true)

	## Cylinder or cone from `a` to `b`. Smooth sides, flat caps.
	func cyl(a: Vector3, b: Vector3, ra: float, rb: float, col: Color, sides: int = 10, caps: bool = true) -> void:
		var ax := b - a
		if ax.length() < 1.0e-6:
			return
		var t := ax.normalized()
		var x := t.cross(Vector3.UP if absf(t.y) < 0.95 else Vector3.RIGHT).normalized()
		var y := t.cross(x)
		var mid := (a + b) * 0.5
		for i in sides:
			var a0 := TAU * float(i) / float(sides)
			var a1 := TAU * float(i + 1) / float(sides)
			var d0 := x * cos(a0) + y * sin(a0)
			var d1 := x * cos(a1) + y * sin(a1)
			var p00 := a + d0 * ra
			var p01 := a + d1 * ra
			var p10 := b + d0 * rb
			var p11 := b + d1 * rb
			tri_s(p00, d0, p01, d1, p11, d1, col)
			tri_s(p00, d0, p11, d1, p10, d0, col)
			if caps:
				if ra > 0.0005:
					tri(a, p00, p01, col, mid)
				if rb > 0.0005:
					tri(b, p10, p11, col, mid)

	## Smooth tube through `pts` (a cable, a horn). Ends are closed when their radius is not zero.
	func tube(pts: Array, radii: Array, col: Color, sides: int = 6) -> void:
		if pts.size() < 2:
			return
		var rings: Array = []
		var prev_x := Vector3.ZERO
		for i in pts.size():
			var p: Vector3 = pts[i]
			var t: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
			var x := prev_x - t * prev_x.dot(t) if prev_x != Vector3.ZERO else t.cross(Vector3.UP if absf(t.y) < 0.95 else Vector3.RIGHT)
			x = x.normalized()
			prev_x = x
			var y := t.cross(x)
			var ring: Array = []
			for s in sides:
				var a := TAU * float(s) / float(sides)
				var d := x * cos(a) + y * sin(a)
				ring.append([p + d * float(radii[i]), d])
			rings.append(ring)
		for i in pts.size() - 1:
			for s in sides:
				var s1 := (s + 1) % sides
				var a0: Array = rings[i][s]
				var a1: Array = rings[i][s1]
				var b0: Array = rings[i + 1][s]
				var b1: Array = rings[i + 1][s1]
				tri_s(a0[0], a0[1], a1[0], a1[1], b1[0], b1[1], col)
				tri_s(a0[0], a0[1], b1[0], b1[1], b0[0], b0[1], col)
		for e in [0, pts.size() - 1]:
			if float(radii[e]) > 0.0005:
				var cp: Vector3 = pts[e]
				var other: Vector3 = pts[1] if e == 0 else pts[pts.size() - 2]
				for s in sides:
					tri(cp, rings[e][s][0], rings[e][(s + 1) % sides][0], col, other)

	## Smooth ellipsoid (a lens, a nose, a rivet head).
	func ball(center: Vector3, r: Vector3, col: Color, segs: int = 10, rings_n: int = 6, basis: Basis = Basis.IDENTITY) -> void:
		var grid: Array = []
		for i in rings_n + 1:
			var la := PI * float(i) / float(rings_n)
			var row: Array = []
			for j in segs + 1:
				var lo := TAU * float(j) / float(segs)
				var d := Vector3(sin(la) * cos(lo), cos(la), sin(la) * sin(lo))
				var nn := (basis * Vector3(d.x / maxf(r.x, 0.0001), d.y / maxf(r.y, 0.0001), d.z / maxf(r.z, 0.0001))).normalized()
				row.append([center + basis * (d * r), nn])
			grid.append(row)
		for i in rings_n:
			for j in segs:
				var a: Array = grid[i][j]
				var b: Array = grid[i][j + 1]
				var d2: Array = grid[i + 1][j + 1]
				var e: Array = grid[i + 1][j]
				tri_s(a[0], a[1], b[0], b[1], d2[0], d2[1], col)
				tri_s(a[0], a[1], d2[0], d2[1], e[0], e[1], col)

	## Joint disc on the axis `axis`: a steel drum, a hub cap, a glow ring and a ring of bolt heads.
	func joint(center: Vector3, axis: Vector3, r: float, half: float, rim: Color, glow: Color, bolts: int = 6) -> void:
		var t := axis.normalized()
		cyl(center - t * half, center + t * half, r, r, rim, 14)
		cyl(center + t * half, center + t * (half + r * 0.16), r * 0.62, r * 0.5, Color(rim.r * 0.6, rim.g * 0.6, rim.b * 0.6, rim.a), 12)
		cyl(center - t * half, center - t * (half + r * 0.16), r * 0.62, r * 0.5, Color(rim.r * 0.6, rim.g * 0.6, rim.b * 0.6, rim.a), 12)
		var x := t.cross(Vector3.UP if absf(t.y) < 0.95 else Vector3.RIGHT).normalized()
		var y := t.cross(x)
		for sgn in [-1.0, 1.0]:
			var face: Vector3 = center + t * (half + 0.002) * sgn
			var pts: Array = []
			var rr: Array = []
			for i in 15:
				var a := TAU * float(i) / 14.0
				pts.append(face + (x * cos(a) + y * sin(a)) * r * 0.8)
				rr.append(r * 0.07)
			tube(pts, rr, glow, 5)
			for i in bolts:
				var a := TAU * (float(i) + 0.5) / float(bolts)
				var bp: Vector3 = face + (x * cos(a) + y * sin(a)) * r * 0.36
				cyl(bp, bp + t * sgn * r * 0.2, r * 0.09, r * 0.07, STEEL, 6)

	## Hydraulic ram from `a` to `b`: a fat barrel, a thin bright rod, a collar at each end.
	func piston(a: Vector3, b: Vector3, r: float, col: Color) -> void:
		var mid := a.lerp(b, 0.58)
		cyl(a, mid, r, r, col, 8)
		cyl(mid, mid.lerp(b, 0.08), r * 1.25, r * 1.25, STEEL, 8)
		cyl(mid, b, r * 0.45, r * 0.45, Color(0.72, 0.74, 0.78, METAL), 6)
		ball(a, Vector3.ONE * r * 1.3, STEEL, 8, 5)
		ball(b, Vector3.ONE * r * 1.1, STEEL, 8, 5)

	## Curved armour plate lying on the surface `f` (Callable(u, v) -> [point, normal]) over u0..u1, v0..v1. `lift` is
	## the gap to the surface, `thick` the plate itself; `lift1` (if >= 0) is the gap at the u1 end, so a plate can ramp.
	func shell(f: Callable, u0: float, u1: float, v0: float, v1: float, nu: int, nv: int, lift: float, thick: float, col: Color, lift1: float = -1.0, edge: float = 0.1) -> void:
		var l1 := lift if lift1 < 0.0 else lift1
		var du := (u1 - u0) * edge
		var dv := (v1 - v0) * edge
		var top: Array = []
		var nor: Array = []
		for i in nu + 1:
			var fu := float(i) / float(nu)
			var trow: Array = []
			var nrow: Array = []
			for j in nv + 1:
				var s: Array = f.call(lerpf(u0 + du, u1 - du, fu), lerpf(v0 + dv, v1 - dv, float(j) / float(nv)))
				trow.append((s[0] as Vector3) + (s[1] as Vector3) * (lerpf(lift, l1, fu) + thick))
				nrow.append(s[1])
			top.append(trow)
			nor.append(nrow)
		for i in nu:
			for j in nv:
				var dir: Vector3 = (nor[i][j] as Vector3) + (nor[i + 1][j + 1] as Vector3)
				quad_dir(top[i][j], top[i + 1][j], top[i + 1][j + 1], top[i][j + 1], col, dir)
		var ms: Array = f.call((u0 + u1) * 0.5, (v0 + v1) * 0.5)
		var inside: Vector3 = (ms[0] as Vector3) + (ms[1] as Vector3) * ((lift + l1) * 0.5 + thick * 0.5)
		var per: Array = [] # [i, j] round the border
		for i in nu + 1:
			per.append([i, 0])
		for j in range(1, nv + 1):
			per.append([nu, j])
		for i in range(nu - 1, -1, -1):
			per.append([i, nv])
		for j in range(nv - 1, 0, -1):
			per.append([0, j])
		var rim: Array[Vector3] = []
		var base: Array[Vector3] = []
		var tops: Array[Vector3] = []
		var dirs: Array[Vector3] = []
		for ij in per:
			var fu := float(ij[0]) / float(nu)
			var s: Array = f.call(lerpf(u0, u1, fu), lerpf(v0, v1, float(ij[1]) / float(nv)))
			var lf := lerpf(lift, l1, fu)
			rim.append((s[0] as Vector3) + (s[1] as Vector3) * (lf + thick * 0.5))
			base.append((s[0] as Vector3) - (s[1] as Vector3) * 0.006)
			tops.append(top[ij[0]][ij[1]])
			dirs.append(s[1])
		var side := Color(col.r * 0.72, col.g * 0.72, col.b * 0.72, col.a)
		for k in per.size():
			var k1 := (k + 1) % per.size()
			quad_dir(tops[k], tops[k1], rim[k1], rim[k], col, dirs[k] + dirs[k1], 1.0)
			quad(rim[k], rim[k1], base[k1], base[k], side, inside)

	## Thin raised ribbon across the surface `f` from (ua, va) to (ub, vb): a glow line or a seam.
	func strip(f: Callable, ua: float, va: float, ub: float, vb: float, width: float, lift: float, col: Color, steps: int = 6) -> void:
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		var prev_n := Vector3.ZERO
		for i in steps + 1:
			var k := float(i) / float(steps)
			var s: Array = f.call(lerpf(ua, ub, k), lerpf(va, vb, k))
			var s2: Array = f.call(lerpf(ua, ub, minf(k + 0.02, 1.0)), lerpf(va, vb, minf(k + 0.02, 1.0)))
			var s0: Array = f.call(lerpf(ua, ub, maxf(k - 0.02, 0.0)), lerpf(va, vb, maxf(k - 0.02, 0.0)))
			var nn: Vector3 = s[1]
			var along: Vector3 = ((s2[0] as Vector3) - (s0[0] as Vector3)).normalized()
			var across := along.cross(nn).normalized() * width * 0.5
			var p: Vector3 = (s[0] as Vector3) + nn * lift
			if i > 0:
				quad_dir(prev_l, prev_r, p + across, p - across, col, prev_n + nn)
			prev_l = p - across
			prev_r = p + across
			prev_n = nn

	## The faceted skin of a whole loft: the dark frame under the plates.
	func skin(l: Loft, col: Color, nu: int, sides: int, cap0: bool = true, cap1: bool = true) -> void:
		var f := l.at
		for i in nu:
			for j in sides:
				var u0 := float(i) / float(nu)
				var u1 := float(i + 1) / float(nu)
				var v0 := TAU * float(j) / float(sides)
				var v1 := TAU * float(j + 1) / float(sides)
				var a: Array = f.call(u0, v0)
				var b: Array = f.call(u1, v0)
				var d: Array = f.call(u1, v1)
				var e: Array = f.call(u0, v1)
				quad_dir(a[0], b[0], d[0], e[0], col, (a[1] as Vector3) + (d[1] as Vector3))
		for e2 in [0, 1]:
			if (e2 == 0 and not cap0) or (e2 == 1 and not cap1):
				continue
			var uu := float(e2)
			var cen := l.center(uu)
			var other := l.center(1.0 - uu)
			for j in sides:
				var a: Array = f.call(uu, TAU * float(j) / float(sides))
				var b: Array = f.call(uu, TAU * float(j + 1) / float(sides))
				tri(cen, a[0], b[0], col, other)

	func mesh(pivot: Vector3 = Vector3.ZERO) -> ArrayMesh:
		var out := ArrayMesh.new()
		surface(out, pivot)
		return out

	## Adds everything built so far to `out` as one more surface (nothing is added while the builder is empty).
	func surface(out: ArrayMesh, pivot: Vector3 = Vector3.ZERO, material: Material = null) -> void:
		if v.is_empty():
			return
		var vv := v
		if pivot != Vector3.ZERO:
			vv = PackedVector3Array()
			vv.resize(v.size())
			for i in v.size():
				vv[i] = v[i] - pivot
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = vv
		arr[Mesh.ARRAY_NORMAL] = n
		# The paint goes in a custom channel, not the vertex colour, so that no renderer colour-converts it.
		var cu := PackedFloat32Array()
		cu.resize(c.size() * 4)
		for i in c.size():
			cu[i * 4] = c[i].r
			cu[i * 4 + 1] = c[i].g
			cu[i * 4 + 2] = c[i].b
			cu[i * 4 + 3] = c[i].a
		arr[Mesh.ARRAY_CUSTOM0] = cu
		arr[Mesh.ARRAY_TEX_UV] = uv
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		if material != null:
			out.surface_set_material(out.get_surface_count() - 1, material)

## A body or limb form: a spine of points with a half width and half height at each, and a squareness for the cross
## section (2 = ellipse, higher = boxier). at(u, v): u 0..1 along the spine, v radians round it (0 = the up side,
## PI/2 = the +X side for a spine that runs forward, the front for a limb that hangs down).
class Loft:
	var pts: Array = []
	var hw: Array = []
	var hh: Array = []
	var sq: float = 2.6

	func _init(p: Array = [], w: Array = [], h: Array = [], squareness: float = 2.6) -> void:
		pts = p
		hw = w
		hh = h
		sq = squareness

	func _f(arr: Array, u: float) -> float:
		var x := clampf(u, 0.0, 1.0) * float(arr.size() - 1)
		var i := mini(int(floor(x)), arr.size() - 2)
		var k := x - float(i)
		k = k * k * (3.0 - 2.0 * k)
		return lerpf(float(arr[i]), float(arr[i + 1]), k)

	func center(u: float) -> Vector3:
		var x := clampf(u, 0.0, 1.0) * float(pts.size() - 1)
		var i := mini(int(floor(x)), pts.size() - 2)
		var k := x - float(i)
		var p0: Vector3 = pts[maxi(i - 1, 0)]
		var p1: Vector3 = pts[i]
		var p2: Vector3 = pts[i + 1]
		var p3: Vector3 = pts[mini(i + 2, pts.size() - 1)]
		return 0.5 * ((2.0 * p1) + (p2 - p0) * k + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * k * k + (3.0 * p1 - p0 - 3.0 * p2 + p3) * k * k * k)

	func at(u: float, vang: float) -> Array:
		var cen := center(u)
		var t := (center(minf(u + 0.01, 1.0)) - center(maxf(u - 0.01, 0.0))).normalized()
		var xa := Vector3.RIGHT
		var ya := t.cross(xa).normalized()
		var sv := sin(vang)
		var cv := cos(vang)
		var e := 2.0 / sq
		var sx := signf(sv) * pow(absf(sv), e)
		var sy := signf(cv) * pow(absf(cv), e)
		var w := _f(hw, u)
		var h := _f(hh, u)
		var nx := signf(sx) * pow(absf(sx), sq - 1.0) / maxf(w, 0.0001)
		var ny := signf(sy) * pow(absf(sy), sq - 1.0) / maxf(h, 0.0001)
		var nn := (xa * nx + ya * ny)
		nn = nn.normalized() if nn.length_squared() > 1.0e-12 else ya
		return [cen + xa * w * sx + ya * h * sy, nn]

# ---------------------------------------------------------------- state

@export var glow_light_energy: float = 0.7

var kind: String = "bear"
var variant: int = 0
var coat: Dictionary = {}
var mat: ShaderMaterial
var body: Node3D
var neck: Node3D
var head: Node3D
var jaw: Node3D
var ears: Array[Node3D] = []
var tail: Array[Node3D] = []
var legs: Array = []
var light: OmniLight3D

## Where the behaviour script wants the animal: each is eased toward, so set them freely every frame.
## rear 0..1 up on the hind legs, crouch 0..1, head_pitch -1 (nose to the ground) .. 1 (high), head_yaw radians,
## jaw 0..1 open, paw_l / paw_r 0..1 front paw raised, reach metres the raised paw goes forward, ears -1 flat .. 1 up,
## tail -1 tucked .. 1 high, lean radians of body roll.
var pose: Dictionary = {"rear": 0.0, "crouch": 0.0, "head_pitch": 0.0, "head_yaw": 0.0, "jaw": 0.0, "paw_l": 0.0, "paw_r": 0.0, "reach": 0.0,
	"ears": 0.5, "tail": 0.0, "lean": 0.0}
## How fast each pose value is followed (per second).
var pose_rate: float = 9.0
var gait: String = "walk"
## Ground speed in m/s; the legs cycle to match it.
var speed: float = 0.0
var cycle: float = 0.0
var t: float = 0.0
var dead: bool = false

var _cur: Dictionary = {}
var _pivots: Dictionary = {}
var _spec: Dictionary = {}
var _move: float = 0.0
var _dead_t: float = 0.0
var _dead_side: float = 1.0
var _twitch_at: float = 1.5
var _twitch: float = 0.0
var _power: float = 1.0

func _c(col: Color, cls: float = PAINT) -> Color:
	return Color(col.r, col.g, col.b, cls)

func _g() -> Color:
	return _c(coat["glow"], GLOW)

static func size_of(kind_id: String) -> Dictionary:
	return SIZES.get(kind_id, SIZES["bear"])

static func coat_name(kind_id: String, variant_id: int) -> String:
	var list: Array = COATS.get(kind_id, COATS["bear"])
	return str((list[variant_id % list.size()] as Dictionary)["name"])

func setup(kind_id: String, variant_id: int = 0) -> void:
	kind = kind_id if COATS.has(kind_id) else "bear"
	variant = variant_id
	var list: Array = COATS[kind]
	coat = list[variant % list.size()]
	mat = ShaderMaterial.new()
	mat.shader = load(PLATING) as Shader
	_cur = pose.duplicate()
	call("_build_" + kind)
	light = OmniLight3D.new()
	light.light_color = coat["glow"]
	light.light_energy = glow_light_energy
	light.omni_range = maxf(float(SIZES[kind]["length"]) * 1.6, 2.0)
	light.shadow_enabled = false
	light.position = SIZES[kind]["center"]
	add_child(light)
	advance(0.0)

func _pivot_of(node: Node3D) -> Vector3:
	return _pivots.get(node, Vector3.ZERO)

func _part(nm: String, m: Mech, pivot: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m.mesh(pivot)
	mi.material_override = mat
	parent.add_child(mi)
	mi.position = pivot - _pivot_of(parent)
	_pivots[mi] = pivot
	return mi

func _group(nm: String, pivot: Vector3, parent: Node3D) -> Node3D:
	var g := Node3D.new()
	g.name = nm
	parent.add_child(g)
	g.position = pivot - _pivot_of(parent)
	_pivots[g] = pivot
	return g

# ---------------------------------------------------------------- shared builders

## Rows of plates along a body loft. `rows` holds [u0, u1, v0 deg, v1 deg, colour, lift, thick, mirror]; a mirrored
## plate is laid on both flanks.
func _plates(m: Mech, l: Loft, rows: Array) -> void:
	for r in rows:
		var v0 := deg_to_rad(float(r[2]))
		var v1 := deg_to_rad(float(r[3]))
		var nv := maxi(int(ceil(absf(v1 - v0) / 0.4)), 2)
		var nu := maxi(int(ceil(absf(float(r[1]) - float(r[0])) * 14.0)), 2)
		m.shell(l.at, r[0], r[1], v0, v1, nu, nv, r[5], r[6], r[4])
		if r.size() > 7 and bool(r[7]):
			m.shell(l.at, r[0], r[1], -v1, -v0, nu, nv, r[5], r[6], r[4])

## Overlapping bands down the back, from u0 to u1: each band ramps up toward its rear edge like a roof tile.
func _bands(m: Mech, l: Loft, u0: float, u1: float, count: int, half_deg: float, col_a: Color, col_b: Color, lift: float, thick: float, glow_gaps: bool = true) -> void:
	var span := (u1 - u0) / float(count)
	var hv := deg_to_rad(half_deg)
	for k in count:
		var a := u0 + span * k
		var b := a + span * 0.9
		m.shell(l.at, b, a, -hv, hv, 2, 5, lift, thick, col_a if k % 2 == 0 else col_b, lift + thick * 0.9)
		if glow_gaps and k > 0:
			m.strip(l.at, a - span * 0.05, -hv * 0.8, a - span * 0.05, hv * 0.8, span * 0.05, 0.004, _g(), 8)

## One leg: three nodes hanging from `hip`, each modelled straight down from its own joint, the front toward +Z.
## sp: L [upper, lower, foot], w [half width, half depth] x3, bend (1 knee forward, -1 knee back), foot "paw" / "hoof" /
## "long", rest (foot spot relative to the hip: x out, z forward), phi3 (lean of the foot segment at rest, radians),
## col / col2 (upper and lower paint), toes, claw length.
func _leg(nm: String, front: bool, side: float, hip: Vector3, sp: Dictionary) -> void:
	var ls: Array = sp["L"]
	var ws: Array = sp["w"]
	var col: Color = _c(sp["col"])
	var col2: Color = _c(sp.get("col2", sp["col"]))
	var out := side * PI * 0.5
	# upper
	var m := Mech.new()
	var up := Loft.new([hip, hip + Vector3(0, -float(ls[0]) * 0.5, 0), hip + Vector3(0, -float(ls[0]), 0)],
		[float(ws[0]), float(ws[0]) * 0.92, float(ws[0]) * 0.66], [float(ws[1]), float(ws[1]) * 0.9, float(ws[1]) * 0.62], 3.0)
	m.skin(up, FRAME, 4, 8)
	m.shell(up.at, 0.04, 0.86, out - 1.25, out + 1.25, 4, 4, 0.012, float(ws[0]) * 0.2, col)
	m.shell(up.at, 0.1, 0.8, out + PI - 0.75, out + PI + 0.75, 3, 2, 0.008, float(ws[0]) * 0.12, _c(sp["col"].darkened(0.2)))
	m.strip(up.at, 0.2, out - 0.55, 0.75, out - 0.25, float(ws[0]) * 0.16, 0.012 + float(ws[0]) * 0.2 + 0.004, _g(), 5)
	m.joint(hip + Vector3(side * float(ws[0]) * 0.55, 0, 0), Vector3(side, 0, 0), float(ws[1]) * 0.78, float(ws[0]) * 0.62, STEEL, _g())
	var back_sgn := -float(sp["bend"])
	m.piston(hip + Vector3(-side * float(ws[0]) * 0.2, -float(ls[0]) * 0.12, back_sgn * float(ws[1]) * 0.95),
		hip + Vector3(-side * float(ws[0]) * 0.2, -float(ls[0]) * 0.9, back_sgn * float(ws[1]) * 0.7), float(ws[0]) * 0.2, STEEL)
	var hip_n := _part(nm + "Upper", m, hip, body)
	# lower
	var knee := hip + Vector3(0, -float(ls[0]), 0)
	m = Mech.new()
	var lo := Loft.new([knee, knee + Vector3(0, -float(ls[1]) * 0.5, 0), knee + Vector3(0, -float(ls[1]), 0)],
		[float(ws[2]), float(ws[2]) * 0.85, float(ws[2]) * 0.7], [float(ws[3]), float(ws[3]) * 0.82, float(ws[3]) * 0.66], 3.0)
	m.skin(lo, FRAME, 4, 8)
	m.shell(lo.at, 0.14, 0.92, -1.9, 1.9, 4, 5, 0.01, float(ws[2]) * 0.22, col2)
	m.joint(knee, Vector3(side, 0, 0), float(ws[3]) * 0.95, float(ws[2]) * 0.95, STEEL, _g(), 5)
	m.tube([knee + Vector3(-side * float(ws[2]) * 0.5, -float(ls[1]) * 0.08, -float(ws[3]) * 0.9), knee + Vector3(-side * float(ws[2]) * 0.7, -float(ls[1]) * 0.5, -float(ws[3]) * 1.15),
		knee + Vector3(-side * float(ws[2]) * 0.4, -float(ls[1]) * 0.93, -float(ws[3]) * 0.75)], [float(ws[2]) * 0.16, float(ws[2]) * 0.16, float(ws[2]) * 0.16], CABLE, 6)
	var knee_n := _part(nm + "Lower", m, knee, hip_n)
	# foot segment
	var ankle := knee + Vector3(0, -float(ls[1]), 0)
	m = Mech.new()
	var l3 := float(ls[2])
	var fw := float(ws[4])
	var fd := float(ws[5])
	var claw: Color = _c(coat["claw"], METAL)
	var foot := str(sp.get("foot", "paw"))
	m.joint(ankle, Vector3(side, 0, 0), fd * 1.05, fw * 0.95, STEEL, _g(), 4)
	if foot == "long": # a hare's hind foot: one long sprung sole
		var sole := Loft.new([ankle, ankle + Vector3(0, -l3 * 0.5, 0), ankle + Vector3(0, -l3, 0)], [fw, fw * 1.05, fw * 0.9], [fd, fd * 0.8, fd * 0.6], 3.2)
		m.skin(sole, FRAME, 3, 8)
		m.shell(sole.at, 0.12, 0.95, -1.2, 1.2, 3, 3, 0.006, fd * 0.3, col2)
		for k in 3:
			var tx := (k - 1) * fw * 0.6
			m.cyl(ankle + Vector3(tx, -l3 * 0.98, fd * 0.2), ankle + Vector3(tx, -l3 - fd * 1.1, fd * 0.5), fd * 0.34, 0.0, claw, 6)
		var coil: Array = [] # the spring behind the heel, as on the sketch
		var cr: Array = []
		for k in 25:
			var a := TAU * 3.0 * k / 24.0
			coil.append(ankle + Vector3(cos(a) * fw * 0.5, -l3 * 0.12 - l3 * 0.5 * k / 24.0, -fd * 1.5 + sin(a) * fw * 0.5))
			cr.append(fw * 0.11)
		m.tube(coil, cr, STEEL, 5)
	else:
		var shank := Loft.new([ankle, ankle + Vector3(0, -l3 * 0.55, 0), ankle + Vector3(0, -l3, 0)], [fw * 0.8, fw * 0.74, fw * 0.9], [fd * 0.8, fd * 0.74, fd * 0.9], 3.0)
		m.skin(shank, FRAME, 3, 8, true, false)
		m.shell(shank.at, 0.12, 0.84, -1.1, 1.1, 2, 3, 0.006, fw * 0.2, col2)
		var base := ankle + Vector3(0, -l3, 0)
		if foot == "hoof":
			for sx in [-1.0, 1.0]: # two cloven toes
				var o := PackedVector2Array([Vector2(-fd * 0.9, 0.0), Vector2(fd * 1.5, 0.0), Vector2(fd * 1.1, fw * 1.25), Vector2(-fd * 0.5, fw * 1.5)])
				m.prism(o, Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), base + Vector3(sx * fw * 0.52 + fw * 0.42, -fw * 1.3, 0.0)), fw * 0.84, fw * 0.14, claw, true)
			m.cyl(base + Vector3(0, fw * 0.5, 0), base + Vector3(0, fw * 0.25, 0), fw * 1.25, fw * 1.15, _c(sp.get("cuff", coat["pale"])), 8)
		else:
			var toes := int(sp.get("toes", 4))
			var pad := float(sp.get("pad", 1.0))
			var pw := fw * 1.35 * pad
			var plen := fd * 2.1 * pad
			var ph := fd * 0.85
			m.block(Transform3D(Basis.IDENTITY, base + Vector3(0, ph * 0.5 - ph * 0.9, plen * 0.22)), Vector3(pw * 2.0, ph, plen), ph * 0.25, col2)
			m.shell(Loft.new([base + Vector3(0, -ph * 0.4, -plen * 0.25), base + Vector3(0, -ph * 0.4, plen * 0.7)], [pw, pw * 0.9], [ph * 0.55, ph * 0.4], 3.0).at,
				0.1, 0.95, -1.1, 1.1, 2, 3, 0.004, ph * 0.22, col)
			var cl := float(sp.get("claw", 0.5)) * fd
			for k in toes:
				var tx := (float(k) - float(toes - 1) * 0.5) * pw * 2.0 / float(toes) * 0.92
				var tip := base + Vector3(tx, -ph * 0.55, plen * 0.72)
				m.ball(tip + Vector3(0, ph * 0.1, -plen * 0.06), Vector3(pw / float(toes) * 0.8, ph * 0.5, plen * 0.2), col2, 8, 5)
				m.tube([tip + Vector3(0, ph * 0.12, 0.0), tip + Vector3(0, ph * 0.02, cl * 0.6), tip + Vector3(0, -ph * 0.38, cl)], [pw / float(toes) * 0.42, pw / float(toes) * 0.3, 0.0], claw, 6)
	var ankle_n := _part(nm + "Foot", m, ankle, knee_n)
	var rest: Vector3 = sp.get("rest", Vector3.ZERO)
	legs.append({"hip": hip_n, "knee": knee_n, "ankle": ankle_n, "L1": float(ls[0]), "L2": float(ls[1]), "L3": l3, "bend": float(sp["bend"]),
		"hip_pos": hip, "rest": Vector3(hip.x + side * rest.x, 0.0, hip.z + rest.z), "front": front, "side": side, "phi3": float(sp.get("phi3", 0.0)),
		"sole": (fd * 0.7 if foot == "long" else (fw * 1.3 if foot == "hoof" else fd * 0.765)), "stride": float(sp.get("stride", 1.0))})

## A pair of antlers growing from `base` (the left one; the right is mirrored), `s` metres tall. Returns nothing: the
## geometry goes into `m`. Beam and tines are bone-coloured metal; a glowing cable winds up each beam and every tine
## ends in a lit tip.
static func antlers(m: Mech, base: Vector3, spread: float, s: float, bone: Color, glow: Color, tines: int = 4) -> void:
	for side in [-1.0, 1.0]:
		var b: Vector3 = base + Vector3(side * spread, 0, 0)
		# the main beam sweeps out and back, then curls up, in and forward (the lyre shape of a buck's rack)
		var beam: Array = [b, b + Vector3(side * 0.13, 0.2, -0.09) * s, b + Vector3(side * 0.36, 0.4, -0.16) * s, b + Vector3(side * 0.55, 0.64, -0.08) * s,
			b + Vector3(side * 0.6, 0.88, 0.1) * s, b + Vector3(side * 0.5, 1.06, 0.26) * s, b + Vector3(side * 0.34, 1.15, 0.36) * s]
		m.tube(beam, [0.07 * s, 0.064 * s, 0.057 * s, 0.049 * s, 0.04 * s, 0.03 * s, 0.0], bone, 7)
		m.cyl(b - Vector3(0, 0.02 * s, 0), b + Vector3(0, 0.04 * s, 0), 0.095 * s, 0.082 * s, Color(STEEL.r, STEEL.g, STEEL.b, METAL), 9) # the burr
		for k in tines:
			var u := 0.16 + 0.68 * float(k) / float(maxi(tines - 1, 1))
			var x := u * float(beam.size() - 1)
			var i := mini(int(x), beam.size() - 2)
			var root: Vector3 = (beam[i] as Vector3).lerp(beam[i + 1], x - float(i))
			var len := (0.4 - 0.055 * k) * s
			var dir := Vector3(side * (-0.06 - 0.1 * k), 0.92, 0.36 - 0.08 * k).normalized() # tines stand up off the beam, leaning in
			if k == 0: # the brow tine points forward
				dir = Vector3(side * -0.18, 0.55, 0.82).normalized()
				len = 0.3 * s
			var tip := root + dir * len
			m.tube([root, root + dir * len * 0.5 + Vector3(side * 0.02 * s, 0.0, 0.015 * s), tip], [0.044 * s, 0.031 * s, 0.0], bone, 6)
			m.ball(tip, Vector3.ONE * 0.02 * s, Color(glow.r, glow.g, glow.b, GLOW), 6, 4)
		var coil: Array = [] # the lit cable wound round the beam
		var cr: Array = []
		for k in 33:
			var u := float(k) / 32.0 * 0.86
			var x := u * float(beam.size() - 1)
			var i := mini(int(x), beam.size() - 2)
			var p: Vector3 = (beam[i] as Vector3).lerp(beam[i + 1], x - float(i))
			var a := u * TAU * 3.5
			var rr := lerpf(0.082, 0.046, u) * s
			coil.append(p + Vector3(cos(a) * rr, 0.0, sin(a) * rr))
			cr.append(0.011 * s)
		m.tube(coil, cr, Color(glow.r, glow.g, glow.b, GLOW), 4)

func _bolts(m: Mech, l: Loft, spots: Array, lift: float, r: float) -> void:
	for s in spots:
		for sgn: float in [-1.0, 1.0]:
			var q: Array = l.at(float(s[0]), sgn * deg_to_rad(float(s[1])))
			var p: Vector3 = (q[0] as Vector3) + (q[1] as Vector3) * lift
			m.cyl(p, p + (q[1] as Vector3) * r * 0.7, r, r * 0.8, STEEL, 6)

func _cable(m: Mech, l: Loft, u0: float, u1: float, vdeg: float, lift: float, r: float, sag: float = 0.0) -> void:
	for sgn: float in [-1.0, 1.0]:
		var pts: Array = []
		var rr: Array = []
		for i in 9:
			var k := float(i) / 8.0
			var q: Array = l.at(lerpf(u0, u1, k), sgn * deg_to_rad(vdeg))
			pts.append((q[0] as Vector3) + (q[1] as Vector3) * (lift + sin(k * PI) * sag))
			rr.append(r)
		m.tube(pts, rr, CABLE, 6)

## The torso: frame skin, overlapping back bands, the plate rows of the kind, a glow line down each flank, belly
## cables, bolt heads and cooling slots.
func _torso(l: Loft, o: Dictionary) -> void:
	var m := Mech.new()
	m.skin(l, FRAME, 16, 12)
	var bd: Array = o["bands"] # u0, u1, count, half angle, lift, thick
	_bands(m, l, bd[0], bd[1], bd[2], bd[3], _c(coat["back"]), _c((coat["back"] as Color).darkened(0.16)), bd[4], bd[5])
	_plates(m, l, o["rows"])
	var gl: Array = o["glow"] # u0, u1, angle, width, lift
	for sgn: float in [-1.0, 1.0]:
		m.strip(l.at, gl[0], sgn * deg_to_rad(float(gl[2])), gl[1], sgn * deg_to_rad(float(gl[2])), gl[3], gl[4], _g(), 12)
	var cb: Array = o["cable"] # u0, u1, angle, lift, radius
	_cable(m, l, cb[0], cb[1], cb[2], cb[3], cb[4], float(cb[4]) * 0.8)
	_bolts(m, l, o.get("bolts", []), float(bd[4]) + float(bd[5]) * 0.9, float(o.get("bolt", 0.012)))
	if o.has("vents"):
		var vt: Array = o["vents"] # u, step, angle from, angle to, lift
		for k in 3:
			for sgn: float in [-1.0, 1.0]:
				var u := float(vt[0]) + float(vt[1]) * k
				m.strip(l.at, u, sgn * deg_to_rad(float(vt[2])), u + float(vt[1]) * 0.5, sgn * deg_to_rad(float(vt[3])), float(vt[1]) * 0.3 * (l.pts[0] as Vector3).distance_to(l.pts[l.pts.size() - 1]), vt[4], FRAME, 3)
	# vertebra studs between the back bands
	var span := (float(bd[1]) - float(bd[0])) / float(bd[2])
	for k in int(bd[2]):
		var q: Array = l.at(float(bd[0]) + span * (k + 0.55), 0.0)
		var p: Vector3 = (q[0] as Vector3) + (q[1] as Vector3) * (float(bd[4]) + float(bd[5]) * 1.3)
		var sr := float(bd[5]) * 0.55
		m.cyl(p, p + (q[1] as Vector3) * sr, sr * 1.3, sr, STEEL, 6)
	_part("Torso", m, _pivot_of(body), body)

## Neck: frame, a stack of collar rings and throat plates with a glow seam between rings, and two throat cables.
## The points run from the body to the head.
func _neck(pts: Array, hw: Array, hh: Array, rings: int, col_top: Color, col_throat: Color, lift: float, thick: float, pale_rings: int = 99, col_low: Color = Color.BLACK) -> void:
	var l := Loft.new(pts, hw, hh, 2.4)
	neck = _group("Neck", pts[0], body)
	var m := Mech.new()
	m.skin(l, FRAME, 6, 10, false, false)
	var span := 0.94 / float(rings)
	for k in rings:
		var a := 0.03 + span * k
		var b := a + span * 0.86
		m.shell(l.at, b, a, deg_to_rad(-116.0), deg_to_rad(116.0), 2, 7, lift, thick, _c(col_top if k % 2 == 0 else col_top.darkened(0.12)), lift + thick * 0.7)
		m.shell(l.at, a, b, deg_to_rad(126.0), deg_to_rad(234.0), 2, 4, lift * 0.8, thick * 0.8, _c(col_throat if k >= rings - pale_rings else col_low))
		if k > 0:
			m.strip(l.at, a - span * 0.07, -1.9, a - span * 0.07, 1.9, span * 0.07 * (pts[0] as Vector3).distance_to(pts[pts.size() - 1]), 0.004, _g(), 8)
	_cable(m, l, 0.02, 0.98, 121.0, lift + thick * 0.4, thick * 0.55)
	_part("NeckMesh", m, pts[0], neck)

## Head: skull and muzzle plates, lit eyes in dark sockets with a glow line running back from each, a nose, teeth and
## a hinged lower jaw. o: base, pts / hw / hh (from the back of the skull to the nose), rows, eye [u, angle, radius,
## lift], nose (radii), nose_off, jaw [u hinge, u end, drop, width share, depth], teeth, fangs, chin.
func _head(o: Dictionary) -> Loft:
	var base: Vector3 = o["base"]
	head = _group("Head", base, neck)
	var l := Loft.new(o["pts"], o["hw"], o["hh"], float(o.get("sq", 2.8)))
	var m := Mech.new()
	m.skin(l, FRAME, 12, 10)
	_plates(m, l, o["rows"])
	var ey: Array = o["eye"]
	var er := float(ey[2])
	for sgn: float in [-1.0, 1.0]:
		var q: Array = l.at(ey[0], sgn * deg_to_rad(float(ey[1])))
		var nn: Vector3 = q[1]
		var p: Vector3 = (q[0] as Vector3) + nn * float(ey[3])
		if o.has("eye_ring"):
			m.cyl(p - nn * 0.004, p + nn * er * 0.25, er * 2.3, er * 2.0, _c(o["eye_ring"]), 12)
		m.cyl(p - nn * 0.01, p + nn * er * 0.6, er * 1.7, er * 1.3, Color(0.03, 0.03, 0.035, METAL), 12)
		m.ball(p + nn * er * 0.55, Vector3.ONE * er, _g(), 10, 6)
		m.strip(l.at, float(ey[0]) - 0.07, sgn * deg_to_rad(float(ey[1]) + 6.0), maxf(float(ey[0]) - 0.36, 0.03), sgn * deg_to_rad(float(ey[1]) + 16.0), er * 0.7, float(ey[3]) + 0.006, _g(), 5)
	var tip := l.center(1.0)
	var nr: Vector3 = o["nose"]
	m.ball(tip + (o.get("nose_off", Vector3.ZERO) as Vector3), nr, _c(coat["nose"], RUBBER), 10, 6)
	var teeth := int(o.get("teeth", 0))
	var tooth := Color(0.86, 0.86, 0.82, METAL)
	var th := float(o.get("tooth", 0.02))
	for k in teeth:
		for sgn: float in [-1.0, 1.0]:
			var u := lerpf(0.66, 0.95, float(k) / float(maxi(teeth - 1, 1)))
			var q: Array = l.at(u, sgn * deg_to_rad(148.0))
			var p: Vector3 = q[0]
			var big := 1.9 if (k == teeth - 2 and bool(o.get("fangs", false))) else 1.0
			m.cyl(p, p + Vector3(0, -th * big, 0), th * 0.36 * sqrt(big), 0.0, tooth, 6)
	if bool(o.get("incisors", false)):
		for sgn: float in [-1.0, 1.0]:
			m.block(Transform3D(Basis.IDENTITY, tip + Vector3(sgn * nr.x * 0.42, -nr.y * 1.9, -nr.z * 0.3)), Vector3(nr.x * 0.7, nr.y * 1.7, nr.z * 0.5), 0.003, Color(0.93, 0.92, 0.86, PAINT))
	_part("Skull", m, base, head)
	# lower jaw
	var jw: Array = o["jaw"]
	var hinge := l.center(jw[0]) + Vector3(0, -l._f(l.hh, jw[0]) * 0.6, 0)
	var jend := l.center(jw[1]) + Vector3(0, -l._f(l.hh, jw[1]) * 0.95 - float(jw[2]), 0)
	var jd := float(jw[4])
	var jl := Loft.new([hinge, hinge.lerp(jend, 0.5) + Vector3(0, -float(jw[2]) * 0.8, 0), jend],
		[l._f(l.hw, jw[0]) * float(jw[3]), l._f(l.hw, (float(jw[0]) + float(jw[1])) * 0.5) * float(jw[3]), l._f(l.hw, jw[1]) * float(jw[3])], [jd, jd * 0.9, jd * 0.6], 3.0)
	var mj := Mech.new()
	mj.skin(jl, FRAME, 5, 8)
	mj.shell(jl.at, 0.08, 0.97, deg_to_rad(96.0), deg_to_rad(264.0), 3, 6, 0.004, jd * 0.4, _c(o["chin"]))
	mj.joint(hinge, Vector3.RIGHT, jd * 0.8, l._f(l.hw, jw[0]) * float(jw[3]) * 1.04, STEEL, _g(), 4)
	for k in teeth:
		for sgn: float in [-1.0, 1.0]:
			var q: Array = jl.at(lerpf(0.5, 0.94, float(k) / float(maxi(teeth - 1, 1))), sgn * deg_to_rad(40.0))
			var p: Vector3 = q[0]
			var big := 1.6 if (k == teeth - 1 and bool(o.get("fangs", false))) else 1.0
			mj.cyl(p, p + Vector3(0, th * 0.85 * big, 0), th * 0.32 * sqrt(big), 0.0, tooth, 6)
	jaw = _part("Jaw", mj, hinge, head)
	return l

## One ear, hinged at `root`: `up` is the way it points, `face` the way its hollow looks. `shape` is the outline as
## shares of the half width `w` and the height `h`.
func _ear(root: Vector3, up: Vector3, face: Vector3, w: float, h: float, shape: Array, col_out: Color, col_in: Color, line: bool, tip: Color = Color(0, 0, 0, 0)) -> void:
	var y := up.normalized()
	var z := (face - y * face.dot(y)).normalized()
	var x := y.cross(z)
	var xf := Transform3D(Basis(x, y, z), root - z * w * 0.12)
	var o := PackedVector2Array()
	var oi := PackedVector2Array()
	var ot := PackedVector2Array()
	for p: Vector2 in shape:
		o.append(Vector2(p.x * w, p.y * h))
		oi.append(Vector2(p.x * w * 0.6, (0.14 + p.y * 0.74) * h))
		if p.y >= 0.6:
			ot.append(Vector2(p.x * w * 1.04, p.y * h * 1.01))
	var m := Mech.new()
	m.prism(o, xf, w * 0.26, w * 0.09, _c(col_out), true)
	m.prism(oi, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, w * 0.26)), w * 0.05, w * 0.03, _c(col_in))
	if tip.a > 0.0 and ot.size() >= 3:
		m.prism(ot, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, -w * 0.02)), w * 0.3, w * 0.09, _c(tip), true)
	if line:
		m.block(xf * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, w * 0.32)), Vector3(w * 0.16, h * 0.6, w * 0.04), 0.002, _g())
	m.cyl(root - x * w * 0.7, root + x * w * 0.7, w * 0.3, w * 0.3, STEEL, 8)
	ears.append(_part("Ear", m, root, head))

## A tail of jointed segments from `start` along `dir`. radii has one more entry than there are segments; tops and
## unders are the paint of each segment's upper and lower plates.
func _tail_chain(start: Vector3, dir: Vector3, seg: float, radii: Array, tops: Array, unders: Array) -> void:
	var d := dir.normalized()
	var parent: Node3D = body
	for k in radii.size() - 1:
		var a := start + d * seg * k
		var b := a + d * seg
		var l := Loft.new([a, a.lerp(b, 0.5), b], [float(radii[k]), (float(radii[k]) + float(radii[k + 1])) * 0.52, float(radii[k + 1])],
			[float(radii[k]), (float(radii[k]) + float(radii[k + 1])) * 0.52, float(radii[k + 1])], 2.2)
		var m := Mech.new()
		m.skin(l, FRAME, 3, 8)
		# the loft runs backward, so its "up side" (angle 0) is the underside of the tail
		m.shell(l.at, 0.06, 0.96, deg_to_rad(70.0), deg_to_rad(290.0), 2, 6, 0.004, float(radii[k]) * 0.3, _c(tops[k]))
		m.shell(l.at, 0.08, 0.94, deg_to_rad(-62.0), deg_to_rad(62.0), 2, 4, 0.003, float(radii[k]) * 0.24, _c(unders[k]))
		m.strip(l.at, 0.02, 1.3, 0.02, 5.0, seg * 0.07, float(radii[k]) * 0.34, _g(), 8)
		var n := _part("Tail%d" % k, m, a, parent)
		tail.append(n)
		parent = n

# ---------------------------------------------------------------- the four animals

const EAR_ROUND := [Vector2(-1.0, 0.0), Vector2(-1.05, 0.5), Vector2(-0.72, 0.9), Vector2(0.0, 1.06), Vector2(0.72, 0.9), Vector2(1.05, 0.5), Vector2(1.0, 0.0)]
const EAR_TRI := [Vector2(-1.0, 0.0), Vector2(-0.9, 0.42), Vector2(-0.3, 0.9), Vector2(0.0, 1.0), Vector2(0.3, 0.9), Vector2(0.9, 0.42), Vector2(1.0, 0.0)]
const EAR_LEAF := [Vector2(-0.5, 0.0), Vector2(-0.95, 0.28), Vector2(-1.0, 0.58), Vector2(-0.62, 0.88), Vector2(0.0, 1.0), Vector2(0.62, 0.88), Vector2(1.0, 0.58), Vector2(0.95, 0.28), Vector2(0.5, 0.0)]

func _build_bear() -> void:
	var cc: Color = coat["coat"]
	var dk: Color = coat["dark"]
	var pl: Color = coat["pale"]
	var l := Loft.new([Vector3(0, 0.96, -1.2), Vector3(0, 1.04, -1.0), Vector3(0, 1.1, -0.62), Vector3(0, 1.13, -0.1), Vector3(0, 1.22, 0.42), Vector3(0, 1.12, 0.86)],
		[0.2, 0.42, 0.54, 0.56, 0.58, 0.4], [0.2, 0.38, 0.47, 0.48, 0.53, 0.38], 2.7)
	body = _group("Body", Vector3(0, 0.98, -0.66), self)
	_torso(l, {
		"bands": [0.05, 0.96, 9, 45.0, 0.02, 0.042],
		"rows": [
			[0.09, 0.5, 49, 134, _c(cc), 0.02, 0.04, true],
			[0.52, 0.7, 49, 97, _c(cc), 0.02, 0.036, true],
			[0.52, 0.7, 101, 140, _c(dk), 0.018, 0.03, true],
			[0.72, 0.97, 49, 136, _c(cc), 0.02, 0.04, true],
			[0.16, 0.93, 146, 179, _c(dk), 0.012, 0.028, true],
		],
		"glow": [0.5, 0.72, 99.0, 0.03, 0.03],
		"cable": [0.2, 0.9, 143.0, 0.022, 0.024],
		"bolts": [[0.12, 56], [0.47, 56], [0.12, 128], [0.47, 128], [0.54, 55], [0.68, 55], [0.75, 56], [0.94, 56], [0.94, 130]],
		"bolt": 0.018,
		"vents": [0.555, 0.038, 60, 90, 0.06],
	})
	_neck([Vector3(0, 1.12, 0.76), Vector3(0, 1.07, 0.98), Vector3(0, 1.03, 1.16)], [0.38, 0.32, 0.275], [0.37, 0.31, 0.265], 3, coat["back"], dk, 0.016, 0.036)
	_head({
		"base": Vector3(0, 1.03, 1.14),
		"pts": [Vector3(0, 1.05, 1.08), Vector3(0, 1.08, 1.27), Vector3(0, 1.03, 1.46), Vector3(0, 0.97, 1.63), Vector3(0, 0.95, 1.75)],
		"hw": [0.24, 0.3, 0.25, 0.15, 0.118], "hh": [0.22, 0.26, 0.2, 0.125, 0.095], "sq": 2.6,
		"rows": [
			[0.05, 0.5, -54, 54, _c(cc), 0.014, 0.03, false],
			[0.08, 0.52, 60, 152, _c(cc), 0.014, 0.03, true],
			[0.34, 0.52, 26, 60, _c(dk), 0.04, 0.03, true],
			[0.56, 0.95, -62, 62, _c(pl), 0.01, 0.022, false],
			[0.57, 0.93, 68, 138, _c(pl), 0.01, 0.022, true],
		],
		"eye": [0.47, 60.0, 0.03, 0.04],
		"nose": Vector3(0.075, 0.052, 0.05), "nose_off": Vector3(0, 0.025, 0.012),
		"jaw": [0.3, 0.97, 0.02, 0.82, 0.07], "teeth": 6, "fangs": true, "tooth": 0.045, "chin": dk,
	})
	for sgn: float in [-1.0, 1.0]:
		_ear(Vector3(sgn * 0.2, 1.3, 1.22), Vector3(sgn * 0.4, 1.0, -0.12), Vector3(sgn * 0.15, 0.1, 1.0), 0.095, 0.13, EAR_ROUND, cc, dk, false)
	_tail_chain(Vector3(0, 1.08, -1.2), Vector3(0, -0.45, -1.0), 0.17, [0.08, 0.05], [cc], [dk])
	var hind := {"L": [0.48, 0.42, 0.14], "w": [0.2, 0.25, 0.15, 0.175, 0.16, 0.15], "bend": 1.0, "foot": "paw", "toes": 5, "claw": 1.25, "pad": 1.15,
		"col": cc, "col2": dk, "rest": Vector3(0, 0, 0.02)}
	var fore := {"L": [0.5, 0.46, 0.14], "w": [0.2, 0.235, 0.155, 0.175, 0.16, 0.15], "bend": -1.0, "foot": "paw", "toes": 5, "claw": 1.5, "pad": 1.15,
		"col": cc, "col2": dk, "rest": Vector3(0, 0, 0.04)}
	_leg("FL", true, 1.0, Vector3(0.47, 1.04, 0.46), fore)
	_leg("FR", true, -1.0, Vector3(-0.47, 1.04, 0.46), fore)
	_leg("HL", false, 1.0, Vector3(0.44, 0.98, -0.66), hind)
	_leg("HR", false, -1.0, Vector3(-0.44, 0.98, -0.66), hind)
	_spec = {"leg": 1.0, "stride": [0.5, 1.15], "top": 7.0, "fmax": 2.6, "lift": 0.24, "hop": 0.1, "crouch_drop": 0.3, "crouch_pitch": 0.0, "rear_angle": 1.05,
		"rear_drop": 0.1, "neck_down": 0.5, "neck_up": 0.45, "jaw_open": 0.62, "lie": 0.56, "tail_up": 0.3, "tail_swish": 0.05, "ear_flat": 0.8}

func _build_coyote() -> void:
	var cc: Color = coat["coat"]
	var dk: Color = coat["dark"]
	var pl: Color = coat["pale"]
	var l := Loft.new([Vector3(0, 0.7, -0.6), Vector3(0, 0.69, -0.48), Vector3(0, 0.68, -0.28), Vector3(0, 0.7, -0.02), Vector3(0, 0.64, 0.3), Vector3(0, 0.68, 0.5)],
		[0.05, 0.11, 0.15, 0.125, 0.165, 0.11], [0.05, 0.11, 0.135, 0.11, 0.175, 0.12], 2.5)
	body = _group("Body", Vector3(0, 0.64, -0.28), self)
	_torso(l, {
		"bands": [0.07, 0.97, 9, 46.0, 0.008, 0.016],
		"rows": [
			[0.12, 0.5, 50, 136, _c(cc), 0.008, 0.015, true],
			[0.52, 0.68, 50, 99, _c(cc), 0.008, 0.014, true],
			[0.52, 0.68, 103, 141, _c(pl), 0.007, 0.012, true],
			[0.7, 0.97, 50, 124, _c(cc), 0.008, 0.015, true],
			[0.7, 0.97, 128, 179, _c(pl), 0.007, 0.013, true],
			[0.2, 0.68, 146, 179, _c(pl), 0.006, 0.011, true],
		],
		"glow": [0.5, 0.7, 101.0, 0.012, 0.012],
		"cable": [0.22, 0.68, 143.5, 0.008, 0.009],
		"bolts": [[0.15, 57], [0.47, 57], [0.15, 130], [0.54, 56], [0.66, 56], [0.73, 57], [0.94, 57]],
		"bolt": 0.007,
		"vents": [0.55, 0.035, 60, 92, 0.024],
	})
	_neck([Vector3(0, 0.7, 0.44), Vector3(0, 0.79, 0.56), Vector3(0, 0.87, 0.66)], [0.115, 0.095, 0.082], [0.135, 0.105, 0.088], 3, coat["back"], pl, 0.006, 0.014, 2, cc)
	_head({
		"base": Vector3(0, 0.87, 0.65),
		"pts": [Vector3(0, 0.88, 0.6), Vector3(0, 0.9, 0.72), Vector3(0, 0.88, 0.84), Vector3(0, 0.845, 0.97), Vector3(0, 0.835, 1.06)],
		"hw": [0.085, 0.112, 0.085, 0.045, 0.034], "hh": [0.085, 0.1, 0.075, 0.042, 0.032], "sq": 2.5,
		"rows": [
			[0.05, 0.5, -54, 54, _c(cc), 0.006, 0.012, false],
			[0.08, 0.52, 60, 152, _c(pl), 0.006, 0.012, true],
			[0.36, 0.52, 28, 58, _c(coat["back"]), 0.016, 0.01, true],
			[0.55, 0.95, -60, 60, _c(dk), 0.004, 0.009, false],
			[0.56, 0.93, 66, 138, _c(pl), 0.004, 0.009, true],
		],
		"eye": [0.47, 58.0, 0.014, 0.017],
		"nose": Vector3(0.024, 0.02, 0.02), "nose_off": Vector3(0, 0.008, 0.006),
		"jaw": [0.32, 0.97, 0.008, 0.8, 0.028], "teeth": 7, "fangs": true, "tooth": 0.018, "chin": pl,
	})
	for sgn: float in [-1.0, 1.0]:
		_ear(Vector3(sgn * 0.066, 0.985, 0.7), Vector3(sgn * 0.28, 1.0, -0.06), Vector3(sgn * 0.45, 0.0, 1.0), 0.05, 0.17, EAR_TRI, dk, pl, true)
	_tail_chain(Vector3(0, 0.72, -0.6), Vector3(0, -0.66, -0.75), 0.17, [0.045, 0.078, 0.072, 0.02], [cc, cc, Color(0.06, 0.055, 0.05)], [pl, pl, Color(0.06, 0.055, 0.05)])
	var hind := {"L": [0.25, 0.26, 0.2], "w": [0.055, 0.09, 0.034, 0.046, 0.038, 0.05], "bend": 1.0, "foot": "paw", "toes": 4, "claw": 0.7,
		"col": cc, "col2": dk, "rest": Vector3(0, 0, -0.03)}
	var fore := {"L": [0.22, 0.3, 0.1], "w": [0.055, 0.08, 0.034, 0.044, 0.038, 0.05], "bend": -1.0, "foot": "paw", "toes": 4, "claw": 0.7,
		"col": cc, "col2": dk, "rest": Vector3(0, 0, 0.0)}
	_leg("FL", true, 1.0, Vector3(0.15, 0.6, 0.3), fore)
	_leg("FR", true, -1.0, Vector3(-0.15, 0.6, 0.3), fore)
	_leg("HL", false, 1.0, Vector3(0.135, 0.64, -0.28), hind)
	_leg("HR", false, -1.0, Vector3(-0.135, 0.64, -0.28), hind)
	_spec = {"leg": 0.62, "stride": [0.3, 0.74], "top": 8.5, "fmax": 3.6, "lift": 0.15, "hop": 0.08, "crouch_drop": 0.17, "crouch_pitch": 0.1, "rear_angle": 0.5,
		"rear_drop": 0.04, "neck_down": 0.95, "neck_up": 0.5, "jaw_open": 0.62, "lie": 0.17, "tail_up": 0.9, "tail_swish": 0.16, "ear_flat": 1.2}

func _build_rabbit() -> void:
	var cc: Color = coat["coat"]
	var dk: Color = coat["dark"]
	var pl: Color = coat["pale"]
	var pink: Color = coat["nose"]
	var l := Loft.new([Vector3(0, 0.3, -0.4), Vector3(0, 0.36, -0.3), Vector3(0, 0.43, -0.12), Vector3(0, 0.4, 0.12), Vector3(0, 0.37, 0.3)],
		[0.08, 0.17, 0.22, 0.19, 0.13], [0.08, 0.18, 0.24, 0.2, 0.14], 2.3)
	body = _group("Body", Vector3(0, 0.36, -0.14), self)
	_torso(l, {
		"bands": [0.07, 0.96, 7, 58.0, 0.008, 0.016],
		"rows": [
			[0.14, 0.52, 64, 130, _c(cc), 0.008, 0.015, true],
			[0.55, 0.93, 64, 128, _c(cc), 0.008, 0.015, true],
			[0.12, 0.95, 137, 179, _c(pl), 0.006, 0.012, true],
		],
		"glow": [0.14, 0.93, 133.0, 0.012, 0.01],
		"cable": [0.5, 0.95, 61.0, 0.01, 0.008],
		"bolts": [[0.58, 70], [0.9, 70], [0.58, 122], [0.9, 122]],
		"bolt": 0.007,
	})
	_neck([Vector3(0, 0.42, 0.26), Vector3(0, 0.48, 0.32), Vector3(0, 0.53, 0.37)], [0.12, 0.1, 0.09], [0.12, 0.1, 0.09], 2, dk, pl, 0.006, 0.013)
	_head({
		"base": Vector3(0, 0.53, 0.36),
		"pts": [Vector3(0, 0.55, 0.31), Vector3(0, 0.58, 0.42), Vector3(0, 0.55, 0.54), Vector3(0, 0.51, 0.62), Vector3(0, 0.5, 0.665)],
		"hw": [0.1, 0.125, 0.1, 0.055, 0.04], "hh": [0.1, 0.12, 0.09, 0.05, 0.036], "sq": 2.3,
		"rows": [
			[0.05, 0.56, -56, 56, _c(coat["back"]), 0.006, 0.012, false],
			[0.08, 0.56, 62, 152, _c(cc), 0.006, 0.012, true],
			[0.6, 0.95, -64, 64, _c(cc), 0.004, 0.009, false],
			[0.6, 0.93, 70, 140, _c(pl), 0.004, 0.009, true],
		],
		"eye": [0.44, 74.0, 0.027, 0.018],
		"nose": Vector3(0.02, 0.016, 0.015), "nose_off": Vector3(0, 0.012, 0.004),
		"jaw": [0.4, 0.95, 0.004, 0.74, 0.024], "teeth": 0, "incisors": true, "chin": pl,
	})
	# whiskers: three sprung wires a side
	var wm := Mech.new()
	for sgn: float in [-1.0, 1.0]:
		for k in 3:
			var root := Vector3(sgn * 0.045, 0.5 + 0.012 * k, 0.63)
			var end := root + Vector3(sgn * 0.17, -0.03 + 0.04 * k, 0.02 - 0.03 * k)
			wm.tube([root, root.lerp(end, 0.5) + Vector3(0, 0.012, 0), end], [0.0028, 0.002, 0.0], Color(0.75, 0.76, 0.8, METAL), 4)
	_part("Whiskers", wm, Vector3(0, 0.53, 0.36), head)
	var tipc := dk if variant % 2 == 1 else Color(0, 0, 0, 0)
	for sgn: float in [-1.0, 1.0]:
		_ear(Vector3(sgn * 0.058, 0.688, 0.385), Vector3(sgn * 0.14, 1.0, -0.2), Vector3(sgn * 0.55, 0.0, 1.0), 0.052, 0.37, EAR_LEAF, cc, pink, true, tipc)
	# the tail: a white puff with a spray of lit fibres
	var tm := Mech.new()
	var troot := Vector3(0, 0.36, -0.42)
	tm.ball(troot + Vector3(0, 0.03, -0.06), Vector3(0.095, 0.09, 0.09), _c(pl), 10, 7)
	tm.cyl(troot, troot + Vector3(0, 0.01, -0.03), 0.05, 0.05, STEEL, 8)
	for k in 18:
		var a := k * 2.399963
		var up := 0.12 + 0.75 * fposmod(k * 0.618, 1.0)
		var d := Vector3(cos(a) * (1.0 - up * 0.6), 0.35 + up * 0.8, -0.9 + sin(a) * 0.5).normalized()
		var p0 := troot + Vector3(0, 0.03, -0.06) + d * 0.08
		var p1 := p0 + d * (0.07 + 0.05 * fposmod(k * 0.37, 1.0))
		tm.tube([p0, p0.lerp(p1, 0.5) + Vector3(0, 0.006, 0), p1], [0.004, 0.003, 0.002], Color(0.8, 0.8, 0.84, RUBBER), 4)
		tm.ball(p1, Vector3.ONE * 0.007, _g(), 5, 3)
	tail.append(_part("Tail0", tm, troot, body))
	var hind := {"L": [0.22, 0.22, 0.26], "w": [0.062, 0.11, 0.036, 0.05, 0.04, 0.036], "bend": 1.0, "foot": "long", "phi3": -1.42,
		"col": cc, "col2": pl, "rest": Vector3(0, 0, 0.21)}
	var fore := {"L": [0.13, 0.14, 0.04], "w": [0.04, 0.05, 0.028, 0.034, 0.032, 0.04], "bend": -1.0, "foot": "paw", "toes": 4, "claw": 0.5,
		"col": cc, "col2": pl, "rest": Vector3(0, 0, 0.02)}
	_leg("FL", true, 1.0, Vector3(0.12, 0.3, 0.24), fore)
	_leg("FR", true, -1.0, Vector3(-0.12, 0.3, 0.24), fore)
	_leg("HL", false, 1.0, Vector3(0.2, 0.36, -0.14), hind)
	_leg("HR", false, -1.0, Vector3(-0.2, 0.36, -0.14), hind)
	_spec = {"leg": 0.34, "stride": [0.22, 0.5], "top": 10.0, "fmax": 4.2, "lift": 0.1, "hop": 0.24, "crouch_drop": 0.07, "crouch_pitch": 0.0, "rear_angle": 0.95,
		"rear_drop": 0.0, "neck_down": 0.5, "neck_up": 0.35, "jaw_open": 0.3, "lie": 0.2, "tail_up": 0.5, "tail_swish": 0.0, "ear_flat": 1.5}

func _build_deer() -> void:
	var cc: Color = coat["coat"]
	var dk: Color = coat["dark"]
	var pl: Color = coat["pale"]
	var l := Loft.new([Vector3(0, 1.06, -0.82), Vector3(0, 1.07, -0.68), Vector3(0, 1.06, -0.44), Vector3(0, 1.05, -0.04), Vector3(0, 1.0, 0.36), Vector3(0, 1.05, 0.6)],
		[0.06, 0.15, 0.2, 0.19, 0.21, 0.13], [0.07, 0.16, 0.2, 0.18, 0.23, 0.15], 2.4)
	body = _group("Body", Vector3(0, 1.0, -0.44), self)
	_torso(l, {
		"bands": [0.2, 0.97, 8, 46.0, 0.008, 0.017],
		"rows": [
			[0.03, 0.19, 30, 179, _c(pl), 0.008, 0.015, true],
			[0.21, 0.5, 50, 136, _c(cc), 0.008, 0.016, true],
			[0.52, 0.7, 50, 99, _c(cc), 0.008, 0.015, true],
			[0.52, 0.7, 103, 141, _c(cc.lightened(0.14)), 0.007, 0.013, true],
			[0.72, 0.97, 50, 128, _c(cc), 0.008, 0.016, true],
			[0.72, 0.97, 132, 179, _c(pl), 0.007, 0.013, true],
			[0.22, 0.7, 146, 179, _c(pl), 0.006, 0.012, true],
		],
		"glow": [0.5, 0.72, 101.0, 0.014, 0.012],
		"cable": [0.24, 0.7, 143.5, 0.008, 0.01],
		"bolts": [[0.24, 57], [0.47, 57], [0.24, 130], [0.54, 56], [0.68, 56], [0.75, 57], [0.94, 57]],
		"bolt": 0.008,
		"vents": [0.55, 0.035, 60, 92, 0.025],
	})
	_neck([Vector3(0, 1.04, 0.5), Vector3(0, 1.32, 0.68), Vector3(0, 1.58, 0.8)], [0.14, 0.1, 0.085], [0.17, 0.115, 0.09], 6, cc, pl, 0.006, 0.014, 2, cc.lightened(0.16))
	var hl := _head({
		"base": Vector3(0, 1.6, 0.8),
		"pts": [Vector3(0, 1.62, 0.75), Vector3(0, 1.65, 0.89), Vector3(0, 1.61, 1.03), Vector3(0, 1.555, 1.17), Vector3(0, 1.53, 1.27)],
		"hw": [0.085, 0.1, 0.08, 0.05, 0.042], "hh": [0.085, 0.1, 0.075, 0.05, 0.04], "sq": 2.5,
		"rows": [
			[0.05, 0.5, -54, 54, _c(cc), 0.006, 0.012, false],
			[0.08, 0.52, 60, 152, _c(cc), 0.006, 0.012, true],
			[0.55, 0.9, -60, 60, _c(coat["back"]), 0.004, 0.009, false],
			[0.56, 0.9, 66, 140, _c(pl), 0.004, 0.009, true],
		],
		"eye": [0.45, 72.0, 0.02, 0.018], "eye_ring": pl,
		"nose": Vector3(0.036, 0.03, 0.026), "nose_off": Vector3(0, 0.006, 0.004),
		"jaw": [0.34, 0.95, 0.006, 0.76, 0.026], "teeth": 0, "chin": pl,
	})
	var am := Mech.new()
	var bone: Color = coat.get("bone", Color(0.86, 0.78, 0.6))
	antlers(am, Vector3(0, 1.735, 0.86), 0.06, 0.62 if variant % 2 == 0 else 0.54, Color(bone.r, bone.g, bone.b, PAINT), coat["glow"], 4 if variant % 2 == 0 else 3)
	_part("Antlers", am, Vector3(0, 1.6, 0.8), head)
	for sgn: float in [-1.0, 1.0]:
		_ear(Vector3(sgn * 0.095, 1.7, 0.8), Vector3(sgn * 1.0, 0.5, -0.2), Vector3(sgn * 0.1, 0.25, 1.0), 0.055, 0.2, EAR_LEAF, cc, pl, false)
	_tail_chain(Vector3(0, 1.13, -0.82), Vector3(0, -0.85, -0.52), 0.2, [0.05, 0.03], [dk], [pl])
	var hind := {"L": [0.34, 0.4, 0.36], "w": [0.06, 0.11, 0.034, 0.046, 0.034, 0.04], "bend": 1.0, "foot": "hoof", "col": cc, "col2": dk, "cuff": pl,
		"rest": Vector3(0, 0, -0.05)}
	var fore := {"L": [0.3, 0.36, 0.28], "w": [0.06, 0.095, 0.034, 0.044, 0.034, 0.04], "bend": -1.0, "foot": "hoof", "col": cc, "col2": dk, "cuff": pl,
		"rest": Vector3(0, 0, 0.0)}
	_leg("FL", true, 1.0, Vector3(0.18, 0.92, 0.38), fore)
	_leg("FR", true, -1.0, Vector3(-0.18, 0.92, 0.38), fore)
	_leg("HL", false, 1.0, Vector3(0.17, 1.0, -0.44), hind)
	_leg("HR", false, -1.0, Vector3(-0.17, 1.0, -0.44), hind)
	_spec = {"leg": 0.95, "stride": [0.5, 1.2], "top": 11.0, "fmax": 3.0, "lift": 0.2, "hop": 0.2, "crouch_drop": 0.25, "crouch_pitch": 0.0, "rear_angle": 0.45,
		"rear_drop": 0.03, "neck_down": 1.55, "neck_up": 0.22, "jaw_open": 0.25, "lie": 0.22, "tail_up": 2.3, "tail_swish": 0.25, "ear_flat": 1.0}

# ---------------------------------------------------------------- animation

## Set when nothing else calls advance(): a husk left on the ground runs its own power-down, then goes still.
var self_driven: bool = false

func _process(delta: float) -> void:
	if not self_driven:
		return
	advance(delta)
	if dead and _dead_t > 8.0:
		mat.set_shader_parameter("power", 0.0)
		if light != null:
			light.visible = false
		set_process(false)

func set_flash(v: float) -> void:
	if mat != null:
		mat.set_shader_parameter("flash", v)

## Extra glow on the lines and eyes while an attack winds up (0..1).
func set_pulse(v: float) -> void:
	if mat != null:
		mat.set_shader_parameter("pulse", v)

## A quick dip when hit.
func flinch() -> void:
	_twitch = 1.0

## The machine shuts down: the legs give way, it rolls onto its side and the lights die.
func power_down(side: float = 1.0) -> void:
	if dead:
		return
	dead = true
	_dead_t = 0.0
	_dead_side = side

func advance(delta: float) -> void:
	if body == null:
		return
	t += delta
	if dead:
		_advance_dead(delta)
		return
	var k := 1.0 - exp(-pose_rate * delta)
	for key in pose:
		_cur[key] = lerpf(float(_cur[key]), float(pose[key]), k)
	_twitch = maxf(_twitch - delta * 5.0, 0.0)
	_move = move_toward(_move, 1.0 if speed > 0.08 else 0.0, delta * 6.0)
	var g: Dictionary = GAITS.get(gait, GAITS["walk"])
	var duty := float(g["duty"])
	var st: Array = _spec["stride"]
	var stride := lerpf(float(st[0]), float(st[1]), clampf(speed / float(_spec["top"]), 0.0, 1.0))
	if speed > 0.08:
		cycle = fposmod(cycle + delta * minf(duty * speed / maxf(stride, 0.05), float(_spec["fmax"])), 1.0)
	var leg_len := float(_spec["leg"])
	var rear := float(_cur["rear"])
	var crouch := clampf(float(_cur["crouch"]) + _twitch * 0.35, 0.0, 1.2)
	var bob := sin(cycle * TAU * 2.0) * float(g["bob"]) * leg_len * _move
	var air := float(g["air"]) * _move * float(_spec["hop"]) * (0.5 + 0.5 * cos(TAU * (cycle - 0.97)))
	var rock := float(g["rock"]) * _move * sin(TAU * (cycle - 0.5))
	var breathe := sin(t * 1.7) * 0.006 * leg_len
	var pivot := _pivot_of(body)
	body.position = pivot + Vector3(0, bob + air + breathe - crouch * float(_spec["crouch_drop"]) - rear * float(_spec["rear_drop"]), 0)
	var pitch := -rear * float(_spec["rear_angle"]) - rock + crouch * float(_spec["crouch_pitch"])
	body.rotation = Vector3(pitch, 0.0, float(_cur["lean"]) + sin(cycle * TAU) * 0.025 * _move)
	# neck and head
	var hp := float(_cur["head_pitch"])
	var nk := (-hp * float(_spec["neck_up"]) if hp > 0.0 else -hp * float(_spec["neck_down"])) + rear * float(_spec["rear_angle"]) * 0.45
	var yaw := float(_cur["head_yaw"])
	neck.rotation = Vector3(nk + sin(cycle * TAU * 2.0 + 0.6) * 0.03 * _move, yaw * 0.5, 0.0)
	head.rotation = Vector3((nk * -0.55 if hp < 0.0 else nk * 0.2) + rear * float(_spec["rear_angle"]) * 0.35 + sin(t * 0.9) * 0.015, yaw * 0.5, sin(t * 0.63) * 0.02)
	if jaw != null:
		jaw.rotation.x = float(_cur["jaw"]) * float(_spec["jaw_open"])
	# ears: follow the pose, and flick now and then
	if t > _twitch_at:
		_twitch_at = t + 1.2 + fposmod(t * 7.31, 2.6)
	var flick := maxf(0.0, 1.0 - (_twitch_at - t) * 4.0) if _twitch_at - t < 0.25 else 0.0
	for i in ears.size():
		var e := float(_cur["ears"])
		ears[i].rotation.x = -(1.0 - e) * 0.5 * float(_spec["ear_flat"]) + (flick * 0.25 if i == int(fposmod(_twitch_at * 3.0, 2.0)) else 0.0)
	# tail
	var tp := float(_cur["tail"])
	for i in tail.size():
		var amt := (tp * float(_spec["tail_up"]) if tp > 0.0 else tp * 0.5) / float(tail.size())
		tail[i].rotation = Vector3(amt + sin(cycle * TAU * 2.0 + i * 0.7) * 0.05 * _move, 0.0, sin(t * 2.3 + i * 0.9) * float(_spec["tail_swish"]) * (0.4 + 0.6 * _move))
	# legs
	var offs: Array = g["off"]
	var bt := body.transform
	for i in legs.size():
		var lg: Dictionary = legs[i]
		var hip_m: Vector3 = bt * ((lg["hip_pos"] as Vector3) - pivot)
		var phase := fposmod(cycle + float(offs[i]), 1.0)
		var fz := 0.0
		var fy := 0.0
		var swing := 0.0
		if phase < duty:
			fz = lerpf(0.5, -0.5, phase / duty) * stride
		else:
			var s := (phase - duty) / (1.0 - duty)
			fz = lerpf(-0.5, 0.5, s * s * (3.0 - 2.0 * s)) * stride
			swing = sin(PI * s)
			fy = swing * float(g["lift"]) * float(_spec["lift"])
		var rest: Vector3 = lg["rest"]
		var target := Vector3(hip_m.x, fy * _move, rest.z + fz * _move)
		var a3 := float(lg["phi3"]) + swing * 0.55 * _move
		if bool(lg["front"]):
			var paw := float(_cur["paw_l"]) if float(lg["side"]) > 0.0 else float(_cur["paw_r"])
			var raise := clampf(maxf(rear * 1.3, paw), 0.0, 1.0)
			if raise > 0.001:
				var hang: Vector3 = bt * ((lg["hip_pos"] as Vector3) - pivot + Vector3(0, -leg_len * 0.62, leg_len * 0.3))
				var high: Vector3 = bt * ((lg["hip_pos"] as Vector3) - pivot + Vector3(0, -leg_len * 0.18, leg_len * 0.62 + float(_cur["reach"])))
				target = target.lerp(hang.lerp(high, paw), raise)
				a3 = lerpf(a3, -0.5 - paw * 0.5, raise)
		elif float(lg["phi3"]) < -0.5:
			a3 = float(lg["phi3"]) + swing * 1.1 * _move + rear * 0.0
		var l1 := float(lg["L1"])
		var l2 := float(lg["L2"])
		var l3 := float(lg["L3"])
		var az := target.z + l3 * sin(a3)
		var ay := target.y + float(lg["sole"]) + l3 * cos(a3)
		var dz := az - hip_m.z
		var dy := ay - hip_m.y
		var d := clampf(sqrt(dz * dz + dy * dy), absf(l1 - l2) + 0.002, l1 + l2 - 0.002)
		var th := atan2(-dz, -dy)
		var al := acos(clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0))
		var a1 := th - float(lg["bend"]) * al
		var kz := hip_m.z - l1 * sin(a1)
		var ky := hip_m.y - l1 * cos(a1)
		var a2 := atan2(-(az - kz), -(ay - ky))
		(lg["hip"] as Node3D).rotation = Vector3(a1 - pitch, 0.0, -body.rotation.z)
		(lg["knee"] as Node3D).rotation.x = a2 - a1
		(lg["ankle"] as Node3D).rotation.x = a3 - a2

func _advance_dead(delta: float) -> void:
	_dead_t += delta
	var k := clampf(_dead_t / 1.15, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	var fall := clampf((_dead_t - 0.25) / 0.9, 0.0, 1.0)
	fall = fall * fall
	var pivot := _pivot_of(body)
	var lie := float(_spec["lie"])
	body.position = body.position.lerp(Vector3(_dead_side * lie * 0.4, lie, pivot.z), clampf(delta * (2.0 + 9.0 * fall), 0.0, 1.0))
	body.rotation.x = lerp_angle(body.rotation.x, 0.0, clampf(delta * 5.0, 0.0, 1.0))
	body.rotation.z = lerp_angle(body.rotation.z, -_dead_side * 1.45, clampf(delta * (1.0 + 8.0 * fall), 0.0, 1.0))
	neck.rotation.x = lerp_angle(neck.rotation.x, 0.35, clampf(delta * 4.0, 0.0, 1.0))
	neck.rotation.z = lerp_angle(neck.rotation.z, _dead_side * 0.5, clampf(delta * 4.0, 0.0, 1.0))
	if jaw != null:
		jaw.rotation.x = lerp_angle(jaw.rotation.x, float(_spec["jaw_open"]) * 0.6, clampf(delta * 3.0, 0.0, 1.0))
	for i in legs.size():
		var lg: Dictionary = legs[i]
		var b := float(lg["bend"])
		var hip := lg["hip"] as Node3D
		hip.rotation.x = lerp_angle(hip.rotation.x, -b * 0.55 + (0.15 if i % 2 == 0 else -0.1), clampf(delta * 5.0, 0.0, 1.0))
		hip.rotation.z = lerp_angle(hip.rotation.z, 0.0, clampf(delta * 5.0, 0.0, 1.0))
		(lg["knee"] as Node3D).rotation.x = lerp_angle((lg["knee"] as Node3D).rotation.x, b * 0.95, clampf(delta * 5.0, 0.0, 1.0))
		(lg["ankle"] as Node3D).rotation.x = lerp_angle((lg["ankle"] as Node3D).rotation.x, -b * 0.3 + float(lg["phi3"]) * 0.5, clampf(delta * 5.0, 0.0, 1.0))
	for i in ears.size():
		ears[i].rotation.x = lerp_angle(ears[i].rotation.x, -0.6, clampf(delta * 3.0, 0.0, 1.0))
	# the lights stutter and go out
	var flick := 1.0 if fposmod(_dead_t * 17.0 + sin(_dead_t * 53.0), 1.0) > 0.45 else 0.25
	_power = maxf(0.0, (1.0 - e) * flick)
	if _dead_t > 2.6:
		_power = 0.04 if fposmod(_dead_t, 3.7) < 0.08 else 0.0
	mat.set_shader_parameter("power", _power)
	mat.set_shader_parameter("pulse", 0.0)
	if light != null:
		light.light_energy = glow_light_energy * _power
