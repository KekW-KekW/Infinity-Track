extends RefCounted
## Procedural meshes for the Island car: lumpy sandy islands, seabed, palms, rocks, coral. All static helpers returning ArrayMesh.

static func _noise(seed_v: int, freq: float, octaves: int = 3) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	return n

static func _vtx(st: SurfaceTool, p: Vector3, uv: Vector2, c: Color) -> void:
	st.set_color(c)
	st.set_uv(uv)
	st.add_vertex(p)

## Appends an (nu x nv) parametric patch to `st` (smooth group 0). pf(u,v)->Vector3, cf(u,v)->Color.
static func grid_into(st: SurfaceTool, nu: int, nv: int, pf: Callable, cf: Callable, uvs: Vector2, flip: bool = false) -> void:
	var pts: Array = []
	var cols: Array = []
	for i in nu + 1:
		for j in nv + 1:
			var u := float(i) / float(nu)
			var v := float(j) / float(nv)
			pts.append(pf.call(u, v))
			cols.append(cf.call(u, v))
	st.set_smooth_group(0)
	for i in nu:
		for j in nv:
			var ia := i * (nv + 1) + j
			var ib := (i + 1) * (nv + 1) + j
			var ic := i * (nv + 1) + j + 1
			var id := (i + 1) * (nv + 1) + j + 1
			var order: Array = [ia, ib, ic, ic, ib, id]
			if flip:
				order = [ia, ic, ib, id, ib, ic]
			for idx in order:
				var ii: int = idx
				var iu := float(ii / (nv + 1)) / float(nu)
				var iv := float(ii % (nv + 1)) / float(nv)
				_vtx(st, pts[ii], Vector2(iu * uvs.x, iv * uvs.y), cols[ii])

static func tube_into(st: SurfaceTool, pts: PackedVector3Array, r0: float, r1: float, sides: int, col: Color) -> void:
	st.set_smooth_group(0)
	var rings: Array = []
	for i in pts.size():
		var tg := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var up := Vector3.UP if absf(tg.y) < 0.95 else Vector3.RIGHT
		var n := tg.cross(up).normalized()
		var bn := tg.cross(n).normalized()
		var f := float(i) / float(maxi(pts.size() - 1, 1))
		var r := lerpf(r0, r1, f) * (1.0 + 0.07 * sin(f * 55.0))
		var ring: Array = []
		for k in sides:
			var ang := TAU * float(k) / float(sides)
			ring.append(pts[i] + (n * cos(ang) + bn * sin(ang)) * r)
		rings.append(ring)
	for i in pts.size() - 1:
		for k in sides:
			var k2 := (k + 1) % sides
			var a: Vector3 = (rings[i] as Array)[k]
			var b: Vector3 = (rings[i + 1] as Array)[k]
			var c: Vector3 = (rings[i] as Array)[k2]
			var d: Vector3 = (rings[i + 1] as Array)[k2]
			for q in [a, b, c, c, b, d]:
				_vtx(st, q, Vector2(float(k) / float(sides), float(i) / float(pts.size())), col)

# ---------------------------------------------------------------- islands

static var _ncache: Dictionary = {}

static func _cached(seed_v: int, freq: float, octaves: int) -> FastNoiseLite:
	var key := "%d_%.2f_%d" % [seed_v, freq, octaves]
	if not _ncache.has(key):
		_ncache[key] = _noise(seed_v, freq, octaves)
	return _ncache[key]

static func island_radius(r: float, theta: float, seed_v: int) -> float:
	var n1 := _cached(seed_v, 1.0, 2)
	var n2 := _cached(seed_v + 9, 3.0, 2)
	return r * (1.0 + 0.16 * n1.get_noise_2d(cos(theta) * 1.4, sin(theta) * 1.4) + 0.06 * n2.get_noise_2d(cos(theta) * 3.0, sin(theta) * 3.0))

## Flat sandy island (top at y 0 up to rho 0.82) sloping into the water, with grass patches and wet-sand rim (vertex colours).
static func island(radius: float, seed_v: int, water_y: float) -> ArrayMesh:
	var rn := 26
	var sn := 72
	var gnoise := _noise(seed_v + 3, 0.035, 3)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pf := func(u: float, v: float) -> Vector3:
		var rho := u * 1.12
		var th := v * TAU
		var re := island_radius(radius, th, seed_v) * rho
		var h := -0.75 * smoothstep(0.82, 1.1, rho)
		return Vector3(cos(th) * re, h, sin(th) * re)
	var cf := func(u: float, v: float) -> Color:
		var rho := u * 1.12
		var th := v * TAU
		var re := island_radius(radius, th, seed_v) * rho
		var x := cos(th) * re
		var z := sin(th) * re
		var c := Color(0.97, 0.9, 0.72)
		var g := gnoise.get_noise_2d(x, z)
		if g > 0.1 and rho < 0.72:
			c = c.lerp(Color(0.42, 0.62, 0.3), smoothstep(0.1, 0.4, g) * (1.0 - smoothstep(0.55, 0.72, rho)))
		if rho > 0.78:
			c = c.lerp(Color(0.72, 0.62, 0.44), smoothstep(0.78, 0.96, rho))
		if rho > 1.0:
			c = c.lerp(Color(0.5, 0.72, 0.62), smoothstep(1.0, 1.12, rho))
		return c
	grid_into(st, rn, sn, pf, cf, Vector2(1.0, 1.0))
	st.generate_normals()
	return st.commit()

## Walkable seabed (+ sloping skirt to deep water). Height = shallow near islands, deeper mid-channel, plunging outside the lagoon rect.
static func seabed(hw: float, z_min: float, z_max: float, pad: float, cell: float, islands: Array, seed_v: int) -> ArrayMesh:
	var nx := int((hw * 2.0 + pad * 2.0) / cell)
	var nz := int((z_max - z_min + pad * 2.0) / cell)
	var x0 := -hw - pad
	var zz0 := z_min - pad
	var n := _noise(seed_v, 0.012, 3)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pf := func(u: float, v: float) -> Vector3:
		var x := x0 + u * float(nx) * cell
		var z := zz0 + v * float(nz) * cell
		return Vector3(x, _bed_h(x, z, hw, z_min, z_max, pad, islands, n), z)
	var cf := func(u: float, v: float) -> Color:
		var x := x0 + u * float(nx) * cell
		var z := zz0 + v * float(nz) * cell
		var h := _bed_h(x, z, hw, z_min, z_max, pad, islands, n)
		var c := Color(0.9, 0.82, 0.6).lerp(Color(0.35, 0.6, 0.5), smoothstep(-0.5, -1.2, h))
		return c.lerp(Color(0.1, 0.25, 0.35), smoothstep(-1.5, -9.0, h))
	grid_into(st, nx, nz, pf, cf, Vector2(float(nx) * cell * 0.04, float(nz) * cell * 0.04))
	st.generate_normals()
	return st.commit()

static func _bed_h(x: float, z: float, hw: float, z_min: float, z_max: float, pad: float, islands: Array, n: FastNoiseLite) -> float:
	var dmin := 1.0e9
	for isl in islands:
		var d: Dictionary = isl
		var c: Vector3 = d["center"]
		dmin = minf(dmin, Vector2(x - c.x, z - c.z).length() - float(d["radius"]))
	var depth := 0.5 + 0.55 * (n.get_noise_2d(x, z) * 0.5 + 0.5)
	var h := -0.45 - depth * smoothstep(2.0, 40.0, dmin)
	var e := maxf(maxf(absf(x) - hw, z - z_max), maxf(z_min - z, 0.0))
	return lerpf(h, -12.0, smoothstep(0.0, pad, e))

# ---------------------------------------------------------------- palms / rocks / coral

## Palm tree with a curved ringed trunk and 11 arching fronds (surface 0 = trunk, surface 1 = fronds; vertex colours).
static func palm(seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var h := rng.randf_range(7.5, 10.0)
	var lean := rng.randf_range(0.8, 2.4)
	var yaw := rng.randf() * TAU
	var ldir := Vector3(cos(yaw), 0.0, sin(yaw))
	var trunk := PackedVector3Array()
	for i in 13:
		var f := float(i) / 12.0
		trunk.append(ldir * lean * f * f * 2.4 + Vector3(0.0, h * f, 0.0))
	var top := trunk[12]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	tube_into(st, trunk, 0.42, 0.24, 8, Color(0.5, 0.36, 0.22))
	st.generate_normals()
	var mesh := st.commit()
	var lt := SurfaceTool.new()
	lt.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 11:
		var ang := TAU * float(k) / 11.0 + rng.randf_range(-0.2, 0.2)
		var d := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-d.z, 0.0, d.x)
		var length := rng.randf_range(4.6, 6.0)
		var droop := rng.randf_range(0.6, 1.1)
		var pf := func(u: float, v: float) -> Vector3:
			var w := 0.75 * pow(sin(PI * pow(u, 0.7)), 0.8) + 0.04
			var y := length * (0.42 * u - 0.55 * droop * u * u)
			var off := (v - 0.5) * 2.0 * w
			return top + d * (length * u) + side * off + Vector3(0.0, y - absf(off) * 0.35, 0.0)
		var cf := func(u: float, v: float) -> Color:
			return Color(0.12, 0.38, 0.14).lerp(Color(0.35, 0.68, 0.22), u) * (0.85 + 0.3 * absf(v - 0.5))
		grid_into(lt, 8, 3, pf, cf, Vector2(1.0, 1.0))
	lt.generate_normals()
	lt.commit(mesh)
	return mesh

static func rock(seed_v: int) -> ArrayMesh:
	var n := _noise(seed_v, 1.1, 3)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dirf := func(u: float, v: float) -> Vector3:
		var th := u * TAU
		var ph := v * PI
		return Vector3(sin(ph) * cos(th), cos(ph), sin(ph) * sin(th))
	var pf := func(u: float, v: float) -> Vector3:
		var d: Vector3 = dirf.call(u, v)
		var r := 1.0 + 0.4 * n.get_noise_3d(d.x * 1.3, d.y * 1.3, d.z * 1.3)
		return Vector3(d.x * r, d.y * r * 0.75 - 0.15, d.z * r)
	var cf := func(u: float, v: float) -> Color:
		var d: Vector3 = dirf.call(u, v)
		var c := Color(0.5, 0.5, 0.52) * (0.8 + 0.25 * n.get_noise_3d(d.x * 4.0, d.y * 4.0, d.z * 4.0))
		if d.y > 0.55:
			c = c.lerp(Color(0.3, 0.5, 0.26), 0.7)
		return Color(c.r, c.g, c.b, 1.0)
	grid_into(st, 16, 10, pf, cf, Vector2(2.0, 1.0))
	st.generate_normals()
	return st.commit()

## Branching coral cluster in white-ish vertex colours (tint it per instance).
static func coral(seed_v: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 7:
		var ang := rng.randf() * TAU
		var lean := Vector3(cos(ang), 0.0, sin(ang)) * rng.randf_range(0.2, 0.7)
		var hgt := rng.randf_range(0.7, 1.5)
		var pts := PackedVector3Array()
		var base := Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3))
		for i in 6:
			var f := float(i) / 5.0
			pts.append(base + lean * f * f + Vector3(0.0, hgt * f, 0.0))
		tube_into(st, pts, 0.1, 0.045, 6, Color(1.0, 1.0, 1.0) * rng.randf_range(0.8, 1.0))
		# a forked twig
		var tw := PackedVector3Array()
		var s0 := pts[3]
		for i in 4:
			var f2 := float(i) / 3.0
			tw.append(s0 + Vector3(-lean.z, 0.0, lean.x).normalized() * 0.4 * f2 + Vector3(0.0, 0.45 * f2, 0.0))
		tube_into(st, tw, 0.05, 0.025, 5, Color(1.0, 0.95, 0.95))
	st.generate_normals()
	return st.commit()
