extends RefCounted
## Mesh helpers for the Biodome Forest (jungle_car_1): swept tubes and profiles, chamfered boxes, noise boulders, leaf clumps.
## Everything is built once when the car loads and committed as ArrayMeshes, so no primitive Box/Sphere meshes end up in the scene.

## Sweeps `profile` (points in the local (side, up) plane) along `pts`. `ups` gives the up direction per point (empty = parallel
## transport from world up). `scales` scales the profile per point (empty = 1). Returns arrays for an ArrayMesh surface.
## UV.x runs around the profile (metres), UV.y along the path (metres). COLOR.a = 1 - along/length (0 at the tip) for sway.
static func sweep(pts: PackedVector3Array, profile: PackedVector2Array, ups: PackedVector3Array = PackedVector3Array(), scales: PackedFloat32Array = PackedFloat32Array(), closed: bool = true, col: Color = Color(1, 1, 1, 1), cap_end: bool = false) -> Array:
	var n := pts.size()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	if n < 2 or profile.size() < 2:
		return []
	var total := 0.0
	var along := PackedFloat32Array([0.0])
	for i in range(1, n):
		total += pts[i].distance_to(pts[i - 1])
		along.append(total)
	var up := Vector3.UP
	var prof_len := PackedFloat32Array([0.0])
	var m := profile.size()
	var ring := m + 1 if closed else m
	for k in range(1, ring):
		prof_len.append(prof_len[k - 1] + profile[k % m].distance_to(profile[k - 1]))
	for i in n:
		var t := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		if ups.size() == n:
			up = ups[i]
		up = (up - t * up.dot(t))
		if up.length_squared() < 1e-6:
			up = Vector3.RIGHT if absf(t.x) < 0.9 else Vector3.FORWARD
			up = (up - t * up.dot(t))
		up = up.normalized()
		var side := t.cross(up).normalized()
		var s := scales[i] if scales.size() == n else 1.0
		for k in ring:
			var p := profile[k % m] * s
			verts.append(pts[i] + side * p.x + up * p.y)
			var pn := (profile[(k + 1) % m] - profile[(k - 1 + m) % m]) if closed else (profile[mini(k + 1, m - 1)] - profile[maxi(k - 1, 0)])
			var nrm2 := Vector2(pn.y, -pn.x).normalized()
			norms.append((side * nrm2.x + up * nrm2.y).normalized())
			uvs.append(Vector2(prof_len[k] * s, along[i]))
			var c := col
			c.a = 1.0 - along[i] / maxf(total, 0.001)
			cols.append(c)
	for i in n - 1:
		for k in ring - 1:
			var a := i * ring + k
			var b := a + ring
			idx.append_array([a, a + 1, b, a + 1, b + 1, b]) # Godot front faces wind clockwise
	if cap_end:
		var c0 := verts.size()
		var tip := pts[n - 1]
		var tdir := (pts[n - 1] - pts[n - 2]).normalized()
		verts.append(tip)
		norms.append(tdir)
		uvs.append(Vector2(0.0, total))
		cols.append(Color(col.r, col.g, col.b, 0.0))
		for k in ring - 1:
			var a := (n - 1) * ring + k
			idx.append_array([a, c0, a + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	return arr

## Circle profile (radius 1, scaled by the sweep's per-point scale).
static func circle(sides: int, r: float = 1.0) -> PackedVector2Array:
	var p := PackedVector2Array()
	for k in sides:
		var a := TAU * float(k) / sides
		p.append(Vector2(cos(a), sin(a)) * r)
	return p

## Tapered tube along a path: radius r0 at the start to r1 at the end, with a little knobbly noise.
static func tube(pts: PackedVector3Array, r0: float, r1: float, sides: int = 8, col: Color = Color(1, 1, 1, 1), knob: float = 0.0, seed_v: int = 0) -> Array:
	var sc := PackedFloat32Array()
	var n := pts.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for i in n:
		var t := float(i) / maxf(n - 1, 1)
		sc.append(lerpf(r0, r1, t) * (1.0 + rng.randf_range(-knob, knob)))
	return sweep(pts, circle(sides), PackedVector3Array(), sc, true, col, true)

## Smooth curve through points (Catmull-Rom), `per` samples per segment.
static func smooth(pts: PackedVector3Array, per: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := pts.size()
	if n < 3:
		return pts
	for i in n - 1:
		var p0 := pts[maxi(i - 1, 0)]
		var p1 := pts[i]
		var p2 := pts[i + 1]
		var p3 := pts[mini(i + 2, n - 1)]
		for k in per:
			var t := float(k) / per
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(pts[n - 1])
	return out

## Chamfered box centred on `c` (flat-shaded faces, bevels and corners). UVs are world-scale box projections.
static func chamfer_box(size: Vector3, bevel: float, c: Vector3 = Vector3.ZERO, xf: Transform3D = Transform3D.IDENTITY, col: Color = Color(1, 1, 1, 1)) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size * 0.5
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.95)
	var inner := h - Vector3.ONE * b
	var center := xf * c
	var faces: Array = []
	for axis in 3:
		for sgn in [-1.0, 1.0]:
			faces.append([axis, sgn])
	# main faces
	for f in faces:
		var a: int = f[0]
		var s: float = f[1]
		var u := (a + 1) % 3
		var v := (a + 2) % 3
		var q: Array[Vector3] = []
		for cu in [-1.0, 1.0]:
			for cv in [-1.0, 1.0]:
				var p := Vector3.ZERO
				p[a] = s * h[a]
				p[u] = cu * inner[u]
				p[v] = cv * inner[v]
				q.append(p)
		_quad(st, [q[0], q[1], q[3], q[2]], c, xf, center, col)
	# edge bevels
	for a in 3:
		for c2 in range(a + 1, 3):
			var d := 3 - a - c2
			for sa in [-1.0, 1.0]:
				for sc in [-1.0, 1.0]:
					var q2: Array[Vector3] = []
					for sd in [-1.0, 1.0]:
						var p1 := Vector3.ZERO
						p1[a] = sa * h[a]
						p1[c2] = sc * inner[c2]
						p1[d] = sd * inner[d]
						q2.append(p1)
					for sd in [1.0, -1.0]:
						var p2 := Vector3.ZERO
						p2[a] = sa * inner[a]
						p2[c2] = sc * h[c2]
						p2[d] = sd * inner[d]
						q2.append(p2)
					_quad(st, q2, c, xf, center, col)
	# corners
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var t0 := Vector3(sx * h.x, sy * inner.y, sz * inner.z)
				var t1 := Vector3(sx * inner.x, sy * h.y, sz * inner.z)
				var t2 := Vector3(sx * inner.x, sy * inner.y, sz * h.z)
				_tri(st, t0, t1, t2, c, xf, center, col)
	return st.commit_to_arrays()

static func _uv_of(p: Vector3, n: Vector3) -> Vector2:
	var an := n.abs()
	if an.x > an.y and an.x > an.z:
		return Vector2(p.z, p.y)
	if an.y > an.z:
		return Vector2(p.x, p.z)
	return Vector2(p.x, p.y)

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, off: Vector3, xf: Transform3D, center: Vector3, col: Color) -> void:
	var pa := xf * (a + off)
	var pb := xf * (b + off)
	var pc := xf * (c + off)
	var n := (pb - pa).cross(pc - pa).normalized()
	if n.dot((pa + pb + pc) / 3.0 - center) < 0.0:
		var tmp := pb
		pb = pc
		pc = tmp
		n = -n
	for p in [pa, pc, pb]: # clockwise seen from outside = Godot's front face
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(_uv_of(p, n))
		st.add_vertex(p)

static func _quad(st: SurfaceTool, q: Array, off: Vector3, xf: Transform3D, center: Vector3, col: Color) -> void:
	_tri(st, q[0], q[1], q[2], off, xf, center, col)
	_tri(st, q[0], q[2], q[3], off, xf, center, col)

## Noise boulder: subdivided icosphere pushed around by 3D noise, flattened at the base. COLOR.r carries a per-rock tint.
static func boulder(seed_v: int, radius: Vector3, detail: int = 2, rough: float = 0.28, flat_base: float = 0.35) -> Array:
	var noise := FastNoiseLite.new()
	noise.seed = seed_v
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.1
	noise.fractal_octaves = 4
	var verts: Array[Vector3] = []
	var tris: Array = []
	var t := (1.0 + sqrt(5.0)) / 2.0
	for v in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
			Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		verts.append((v as Vector3).normalized())
	tris = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for d in detail:
		var cache := {}
		var nt: Array = []
		for tri in tris:
			var mids: Array[int] = []
			for e in 3:
				var i0: int = tri[e]
				var i1: int = tri[(e + 1) % 3]
				var key := Vector2i(mini(i0, i1), maxi(i0, i1))
				if not cache.has(key):
					cache[key] = verts.size()
					verts.append((verts[i0] + verts[i1]).normalized())
				mids.append(cache[key])
			nt.append([tri[0], mids[0], mids[2]])
			nt.append([tri[1], mids[1], mids[0]])
			nt.append([tri[2], mids[2], mids[1]])
			nt.append([mids[0], mids[1], mids[2]])
		tris = nt
	var pos := PackedVector3Array()
	for v in verts:
		var nv := noise.get_noise_3dv(v * 1.3) * rough + noise.get_noise_3dv(v * 4.0 + Vector3(9, 3, 1)) * rough * 0.35
		var p := v * (1.0 + nv)
		# blocky facets: pull toward a few planes so it reads as rock, not a blob
		p = p.lerp(Vector3(snappedf(p.x, 0.35), snappedf(p.y, 0.35), snappedf(p.z, 0.35)), 0.18)
		p *= radius
		if p.y < -radius.y * flat_base:
			p.y = lerpf(p.y, -radius.y * flat_base, 0.85)
		pos.append(p)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri in tris:
		for e in [0, 2, 1]: # clockwise from outside = Godot's front face
			var p: Vector3 = pos[tri[e]]
			st.set_uv(Vector2(p.x + p.z, p.y))
			st.set_color(Color(1, 1, 1, 1))
			st.add_vertex(p)
	st.generate_normals()
	return st.commit_to_arrays()

## Clump of leaf cards (two crossed quads each) scattered over an ellipsoid shell. COLOR.rgb = tint, COLOR.a = sway.
static func leaf_clump(rng: RandomNumberGenerator, radius: Vector3, count: int, leaf_size: float, tint: Color, center: Vector3 = Vector3.ZERO) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var d := Vector3(rng.randfn(), rng.randfn() * 0.8 + 0.2, rng.randfn()).normalized()
		var p := center + d * radius * rng.randf_range(0.65, 1.0)
		var nrm := d
		var tang := nrm.cross(Vector3(rng.randf_range(-1, 1), 1.0, rng.randf_range(-1, 1)).normalized()).normalized()
		var bit := nrm.cross(tang)
		var s := leaf_size * rng.randf_range(0.7, 1.3)
		var c := tint * rng.randf_range(0.8, 1.15)
		c.a = 0.6
		_card(st, p, tang * s, bit * s * 1.6, nrm, c)
	return st.commit_to_arrays()

static func _card(st: SurfaceTool, p: Vector3, u: Vector3, v: Vector3, n: Vector3, c: Color) -> void:
	var q := [p - u * 0.5, p + u * 0.5, p + u * 0.5 + v, p - u * 0.5 + v]
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_normal(n)
		st.set_color(c)
		st.set_uv(uv[k])
		st.add_vertex(q[k])

static func commit(arrays: Array, mat: Material, into: ArrayMesh = null) -> ArrayMesh:
	var m := into if into != null else ArrayMesh.new()
	if arrays.is_empty():
		return m
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(m.get_surface_count() - 1, mat)
	return m

## Appends `b` (arrays) into `a` (arrays) with an optional transform; used to batch many small pieces into one surface.
static func merge(a: Array, b: Array, xf: Transform3D = Transform3D.IDENTITY) -> Array:
	if b.is_empty():
		return a
	if a.is_empty():
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array()
		a[Mesh.ARRAY_NORMAL] = PackedVector3Array()
		a[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
		a[Mesh.ARRAY_COLOR] = PackedColorArray()
		a[Mesh.ARRAY_INDEX] = PackedInt32Array()
	if a[Mesh.ARRAY_INDEX] == null:
		var seq := PackedInt32Array()
		for k in (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
			seq.append(k)
		a[Mesh.ARRAY_INDEX] = seq
	for slot in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR]:
		if a[slot] == null:
			var nv := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			if slot == Mesh.ARRAY_NORMAL:
				var pn := PackedVector3Array()
				pn.resize(nv)
				pn.fill(Vector3.UP)
				a[slot] = pn
			elif slot == Mesh.ARRAY_TEX_UV:
				var pu := PackedVector2Array()
				pu.resize(nv)
				a[slot] = pu
			else:
				var pc := PackedColorArray()
				pc.resize(nv)
				pc.fill(Color(1, 1, 1, 1))
				a[slot] = pc
	var base := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var bv: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
	var bn: PackedVector3Array = b[Mesh.ARRAY_NORMAL] if b[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var buv: PackedVector2Array = b[Mesh.ARRAY_TEX_UV] if b[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var bc: PackedColorArray = b[Mesh.ARRAY_COLOR] if b[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var av: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var an: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var auv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var ac: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var basis := xf.basis
	var nb := basis.inverse().transposed()
	for i in bv.size():
		av.append(xf * bv[i])
		an.append((nb * bn[i]).normalized() if i < bn.size() else Vector3.UP)
		auv.append(buv[i] if i < buv.size() else Vector2.ZERO)
		ac.append(bc[i] if i < bc.size() else Color(1, 1, 1, 1))
	var ai: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	if b[Mesh.ARRAY_INDEX] != null and (b[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
		for k in (b[Mesh.ARRAY_INDEX] as PackedInt32Array):
			ai.append(base + k)
	else:
		for k in bv.size():
			ai.append(base + k)
	a[Mesh.ARRAY_VERTEX] = av
	a[Mesh.ARRAY_NORMAL] = an
	a[Mesh.ARRAY_TEX_UV] = auv
	a[Mesh.ARRAY_COLOR] = ac
	a[Mesh.ARRAY_INDEX] = ai
	return a
