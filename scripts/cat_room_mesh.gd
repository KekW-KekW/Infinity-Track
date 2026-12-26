extends RefCounted
## Cat Tree Car (cat_car_1) mesh helpers: lathes (bowls, beds, posts, caps), rounded-rect sweeps (litter tray, platform edges),
## puffy pillows, panels with a cut-out door (condos), sagging rope / plank curves. All return ArrayMesh surface arrays; every
## triangle is wound to face along its supplied normal (Godot front faces are clockwise as seen by the viewer).
## UVs are in metres so the textile / sisal / carpet shaders keep one scale everywhere.

## Lathe round the Y axis. `prof` = (radius, y) points in order; `sides` round. UV.x = metres round, UV.y = metres along profile.
## COLOR.r carries the largest radius (the sisal shader uses it for the helix).
static func lathe(prof: PackedVector2Array, sides: int, xf: Transform3D = Transform3D.IDENTITY, smooth_profile: bool = true) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var m := prof.size()
	var along := PackedFloat32Array([0.0])
	var rmax := 0.0
	for k in m:
		rmax = maxf(rmax, prof[k].x)
		if k > 0:
			along.append(along[k - 1] + prof[k].distance_to(prof[k - 1]))
	var rings: Array = []
	var nrings: Array = []
	for k in m:
		var d := (prof[mini(k + 1, m - 1)] - prof[maxi(k - 1, 0)])
		var n2 := Vector2(d.y, -d.x).normalized() # outward for a profile going up the outside
		var ring := PackedVector3Array()
		var nring := PackedVector3Array()
		for j in sides + 1:
			var a := TAU * float(j) / sides
			var ca := cos(a)
			var sa := sin(a)
			ring.append(Vector3(prof[k].x * ca, prof[k].y, prof[k].x * sa))
			nring.append(Vector3(n2.x * ca, n2.y, n2.x * sa).normalized())
		rings.append(ring)
		nrings.append(nring)
	var col := Color(rmax, 0.0, 0.0, 1.0)
	for k in m - 1:
		for j in sides:
			var a0: Vector3 = rings[k][j]
			var a1: Vector3 = rings[k][j + 1]
			var b0: Vector3 = rings[k + 1][j]
			var b1: Vector3 = rings[k + 1][j + 1]
			var na0: Vector3 = nrings[k][j]
			var na1: Vector3 = nrings[k][j + 1]
			var nb0: Vector3 = nrings[k + 1][j]
			var nb1: Vector3 = nrings[k + 1][j + 1]
			if not smooth_profile:
				var fn := ((b0 - a0).cross(a1 - a0)).normalized()
				if fn.dot(na0 + nb1) < 0.0:
					fn = -fn
				na0 = fn
				na1 = fn
				nb0 = fn
				nb1 = fn
			var ua0 := Vector2(prof[k].x * TAU * j / sides, along[k])
			var ua1 := Vector2(prof[k].x * TAU * (j + 1) / sides, along[k])
			var ub0 := Vector2(prof[k + 1].x * TAU * j / sides, along[k + 1])
			var ub1 := Vector2(prof[k + 1].x * TAU * (j + 1) / sides, along[k + 1])
			tri(st, xf, [a0, a1, b1], [na0, na1, nb1], [ua0, ua1, ub1], col)
			tri(st, xf, [a0, b1, b0], [na0, nb1, nb0], [ua0, ub1, ub0], col)
	return st.commit_to_arrays()

## One triangle, wound so it faces along the average of its normals.
static func tri(st: SurfaceTool, xf: Transform3D, p: Array, n: Array, uv: Array, col: Color) -> void:
	var p0: Vector3 = xf * (p[0] as Vector3)
	var p1: Vector3 = xf * (p[1] as Vector3)
	var p2: Vector3 = xf * (p[2] as Vector3)
	var b := xf.basis
	var n0: Vector3 = (b * (n[0] as Vector3)).normalized()
	var n1: Vector3 = (b * (n[1] as Vector3)).normalized()
	var n2: Vector3 = (b * (n[2] as Vector3)).normalized()
	var order := [0, 2, 1]
	if (p1 - p0).cross(p2 - p0).dot(n0 + n1 + n2) < 0.0:
		order = [0, 1, 2]
	var ps := [p0, p1, p2]
	var ns := [n0, n1, n2]
	for i in order:
		st.set_normal(ns[i])
		st.set_uv(uv[i])
		st.set_color(col)
		st.add_vertex(ps[i])

## Closed loop round a rounded rectangle (x/z plane, centred), `r` corner radius, `seg` steps per corner.
static func rounded_rect(w: float, d: float, r: float, seg: int = 5, y: float = 0.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	var hx := w * 0.5 - r
	var hz := d * 0.5 - r
	var corners := [Vector2(hx, hz), Vector2(-hx, hz), Vector2(-hx, -hz), Vector2(hx, -hz)]
	for c in 4:
		var cc: Vector2 = corners[c]
		for s in seg + 1:
			var a := PI * 0.5 * c + PI * 0.5 * float(s) / seg
			out.append(Vector3(cc.x + cos(a) * r, y, cc.y + sin(a) * r))
	out.append(out[0])
	return out

## Sweeps a 2D profile (x = outward from the loop, y = up) round a closed loop on the x/z plane. Normals from the profile.
static func loop_sweep(loop: PackedVector3Array, prof: PackedVector2Array, xf: Transform3D = Transform3D.IDENTITY) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := loop.size()
	var m := prof.size()
	var cen := Vector3.ZERO
	for i in n - 1:
		cen += loop[i]
	cen /= float(n - 1)
	var outs: Array = []
	var dist := PackedFloat32Array([0.0])
	for i in n:
		var tg := (loop[(i + 1) % (n - 1)] - loop[(i - 1 + n - 1) % (n - 1)]) if i < n - 1 else (loop[1] - loop[n - 2])
		var o := Vector3(tg.z, 0.0, -tg.x).normalized()
		if o.dot(loop[i] - cen) < 0.0:
			o = -o
		outs.append(o)
		if i > 0:
			dist.append(dist[i - 1] + loop[i].distance_to(loop[i - 1]))
	var pl := PackedFloat32Array([0.0])
	for k in range(1, m):
		pl.append(pl[k - 1] + prof[k].distance_to(prof[k - 1]))
	for i in n - 1:
		for k in m - 1:
			var q := []
			var qn := []
			var qu := []
			for c in [[i, k], [i + 1, k], [i + 1, k + 1], [i, k + 1]]:
				var ii: int = c[0]
				var kk: int = c[1]
				var o: Vector3 = outs[ii]
				var pr := prof[kk]
				q.append(loop[ii] + o * pr.x + Vector3.UP * pr.y)
				var d := prof[mini(kk + 1, m - 1)] - prof[maxi(kk - 1, 0)]
				var n2 := Vector2(d.y, -d.x).normalized()
				qn.append((o * n2.x + Vector3.UP * n2.y).normalized())
				qu.append(Vector2(dist[ii], pl[kk]))
			tri(st, xf, [q[0], q[1], q[2]], [qn[0], qn[1], qn[2]], [qu[0], qu[1], qu[2]], Color(1, 1, 1, 1))
			tri(st, xf, [q[0], q[2], q[3]], [qn[0], qn[2], qn[3]], [qu[0], qu[2], qu[3]], Color(1, 1, 1, 1))
	return st.commit_to_arrays()

## Flat cap filling a closed loop (fan from its centre), facing up (or down).
static func loop_cap(loop: PackedVector3Array, up: bool, xf: Transform3D = Transform3D.IDENTITY) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cen := Vector3.ZERO
	for i in loop.size() - 1:
		cen += loop[i]
	cen /= float(loop.size() - 1)
	var nn := Vector3.UP if up else Vector3.DOWN
	for i in loop.size() - 1:
		var a := loop[i]
		var b := loop[i + 1]
		tri(st, xf, [cen, a, b], [nn, nn, nn], [Vector2(cen.x, cen.z), Vector2(a.x, a.z), Vector2(b.x, b.z)], Color(1, 1, 1, 1))
	return st.commit_to_arrays()

## Puffy square pillow / cushion, centred, footprint w x d, thickness h. `tuft` dents the centre (button tufting).
static func pillow(w: float, d: float, h: float, seg: int = 14, tuft: float = 0.0, xf: Transform3D = Transform3D.IDENTITY) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := []
	for side in [1.0, -1.0]:
		var grid: Array = []
		for j in seg + 1:
			var row := []
			for i in seg + 1:
				var u := -1.0 + 2.0 * float(i) / seg
				var v := -1.0 + 2.0 * float(j) / seg
				var e := (1.0 - pow(absf(u), 6.0)) * (1.0 - pow(absf(v), 6.0))
				var bulge := pow(maxf(e, 0.0), 0.45)
				var dent := tuft * exp(-(u * u + v * v) * 18.0)
				var pinch := 1.0 - 0.06 * (1.0 - e)
				row.append(Vector3(u * w * 0.5 * pinch, side * (h * 0.5 * bulge - dent * h), v * d * 0.5 * pinch))
			grid.append(row)
		pts.append(grid)
	for g in 2:
		var grid: Array = pts[g]
		var sgn := 1.0 if g == 0 else -1.0
		for j in seg:
			for i in seg:
				var a: Vector3 = grid[j][i]
				var b: Vector3 = grid[j][i + 1]
				var c: Vector3 = grid[j + 1][i + 1]
				var dd: Vector3 = grid[j + 1][i]
				var na := _grid_n(grid, i, j, sgn)
				var nb := _grid_n(grid, i + 1, j, sgn)
				var nc := _grid_n(grid, i + 1, j + 1, sgn)
				var nd := _grid_n(grid, i, j + 1, sgn)
				tri(st, xf, [a, b, c], [na, nb, nc], [Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)], Color(1, 1, 1, 1))
				tri(st, xf, [a, c, dd], [na, nc, nd], [Vector2(a.x, a.z), Vector2(c.x, c.z), Vector2(dd.x, dd.z)], Color(1, 1, 1, 1))
	return st.commit_to_arrays()

static func _grid_n(grid: Array, i: int, j: int, sgn: float) -> Vector3:
	var n := grid.size() - 1
	var px: Vector3 = grid[j][mini(i + 1, n)] - grid[j][maxi(i - 1, 0)]
	var pz: Vector3 = grid[mini(j + 1, n)][i] - grid[maxi(j - 1, 0)][i]
	var nn := pz.cross(px).normalized()
	if nn.y * sgn < 0.0:
		nn = -nn
	var p: Vector3 = grid[j][i]
	# edge vertices lean outward so the seam rounds off
	var out := Vector3(p.x, 0.0, p.z).normalized()
	var edge := maxf(absf(float(i) / n * 2.0 - 1.0), absf(float(j) / n * 2.0 - 1.0))
	return (nn + out * pow(edge, 6.0) * 1.5).normalized()

## Square panel (w x h, in the x/y plane, facing +z, `thick` deep, centred) with a star-shaped hole (points round its own
## centre `hc`, counter-clockwise). Front, back, and the hole's inner tunnel.
static func panel_with_hole(w: float, h: float, thick: float, hole: PackedVector2Array, hc: Vector2, xf: Transform3D = Transform3D.IDENTITY) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := hole.size()
	var outer := PackedVector2Array()
	for k in n:
		var dir := (hole[k] - hc).normalized()
		outer.append(_ray_rect(hc, dir, w * 0.5, h * 0.5))
	for face in [1.0, -1.0]:
		var z: float = face * thick * 0.5
		var nn := Vector3(0.0, 0.0, face)
		for k in n:
			var k2 := (k + 1) % n
			var a := Vector3(hole[k].x, hole[k].y, z)
			var b := Vector3(hole[k2].x, hole[k2].y, z)
			var c := Vector3(outer[k2].x, outer[k2].y, z)
			var d := Vector3(outer[k].x, outer[k].y, z)
			tri(st, xf, [a, b, c], [nn, nn, nn], [Vector2(a.x, a.y), Vector2(b.x, b.y), Vector2(c.x, c.y)], Color(1, 1, 1, 1))
			tri(st, xf, [a, c, d], [nn, nn, nn], [Vector2(a.x, a.y), Vector2(c.x, c.y), Vector2(d.x, d.y)], Color(1, 1, 1, 1))
			# rectangle corners missed by the radial fan
			for cn in [Vector2(w * 0.5, h * 0.5), Vector2(-w * 0.5, h * 0.5), Vector2(-w * 0.5, -h * 0.5), Vector2(w * 0.5, -h * 0.5)]:
				var a0 := atan2(outer[k].y - hc.y, outer[k].x - hc.x)
				var a1 := atan2(outer[k2].y - hc.y, outer[k2].x - hc.x)
				var ac := atan2(cn.y - hc.y, cn.x - hc.x)
				if _ang_between(ac, a0, a1):
					var cc := Vector3(cn.x, cn.y, z)
					tri(st, xf, [d, c, cc], [nn, nn, nn], [Vector2(d.x, d.y), Vector2(c.x, c.y), Vector2(cc.x, cc.y)], Color(1, 1, 1, 1))
	# inner tunnel of the hole
	for k in n:
		var k2 := (k + 1) % n
		var e := hole[k2] - hole[k]
		var inward := Vector3(e.y, -e.x, 0.0).normalized()
		var mid := (hole[k] + hole[k2]) * 0.5
		if Vector2(inward.x, inward.y).dot(hc - mid) < 0.0:
			inward = -inward
		var a := Vector3(hole[k].x, hole[k].y, thick * 0.5)
		var b := Vector3(hole[k2].x, hole[k2].y, thick * 0.5)
		var c := Vector3(hole[k2].x, hole[k2].y, -thick * 0.5)
		var d := Vector3(hole[k].x, hole[k].y, -thick * 0.5)
		tri(st, xf, [a, b, c], [inward, inward, inward], [Vector2(0, 0), Vector2(e.length(), 0), Vector2(e.length(), thick)], Color(1, 1, 1, 1))
		tri(st, xf, [a, c, d], [inward, inward, inward], [Vector2(0, 0), Vector2(e.length(), thick), Vector2(0, thick)], Color(1, 1, 1, 1))
	return st.commit_to_arrays()

static func _ang_between(a: float, a0: float, a1: float) -> bool:
	var span := wrapf(a1 - a0, 0.0, TAU)
	var off := wrapf(a - a0, 0.0, TAU)
	return off > 0.0 and off < span and span < PI

static func _ray_rect(o: Vector2, dir: Vector2, hx: float, hy: float) -> Vector2:
	var t := INF
	if absf(dir.x) > 1e-5:
		t = minf(t, ((hx if dir.x > 0.0 else -hx) - o.x) / dir.x)
	if absf(dir.y) > 1e-5:
		t = minf(t, ((hy if dir.y > 0.0 else -hy) - o.y) / dir.y)
	return o + dir * t

## Arched doorway outline (flat bottom lip at y0, straight sides, round top), counter-clockwise, for panel_with_hole.
static func arch(cx: float, y0: float, half_w: float, side_h: float, seg: int = 10) -> PackedVector2Array:
	var p := PackedVector2Array()
	p.append(Vector2(cx - half_w, y0))
	p.append(Vector2(cx + half_w, y0))
	for s in seg + 1:
		var a := PI * float(s) / seg
		p.append(Vector2(cx + cos(a) * half_w, y0 + side_h + sin(a) * half_w))
	return _round_poly(p)

static func circle_hole(c: Vector2, r: float, seg: int = 20) -> PackedVector2Array:
	var p := PackedVector2Array()
	for s in seg:
		var a := TAU * float(s) / seg
		p.append(c + Vector2(cos(a), sin(a)) * r)
	return p

static func _round_poly(p: PackedVector2Array) -> PackedVector2Array:
	return p

## Points of a rope hanging between a and b with `sag` metres of dip at the middle.
static func catenary(a: Vector3, b: Vector3, sag: float, steps: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in steps + 1:
		var t := float(i) / steps
		out.append(a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t))
	return out

## Commits arrays to (a new or given) ArrayMesh with a material.
static func commit(arrays: Array, mat: Material, into: ArrayMesh = null) -> ArrayMesh:
	var m := into if into != null else ArrayMesh.new()
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null or (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		return m
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(m.get_surface_count() - 1, mat)
	return m
