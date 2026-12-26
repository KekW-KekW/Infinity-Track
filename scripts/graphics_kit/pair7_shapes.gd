extends RefCounted
## Graphics Pass pair 7 (cryo_car_1, gravity_car_1): small seeded procedural meshes for the instanced scatter layers.
## Additive companion of graphics_kit.gd (that file is shared, so these live here). Visual only, no collision, no nodes.

static func _rng(seed_: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	return r

## A tight bunch of hexagonal ice / crystal spires with pointed, slightly bent tips and a noisy radius.
## `height` is the tallest spire (m), `radius` the footprint of the whole cluster.
static func crystal_cluster(seed_: int, spires: int = 5, height: float = 0.32, radius: float = 0.12) -> ArrayMesh:
	var rng := _rng(seed_)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in spires:
		var a := rng.randf() * TAU
		var d := rng.randf() * radius * (0.0 if i == 0 else 1.0)
		var base := Vector3(cos(a) * d, -0.01, sin(a) * d)
		var h := height * (1.0 if i == 0 else rng.randf_range(0.35, 0.8))
		var r := height * rng.randf_range(0.11, 0.17) * (1.0 if i == 0 else 0.8)
		var lean := Vector3(rng.randf_range(-0.25, 0.25), 0.0, rng.randf_range(-0.25, 0.25)) * h * (0.4 if i == 0 else 1.0)
		var phase := rng.randf() * TAU
		var ring: Array[Vector3] = []
		var ring2: Array[Vector3] = []
		for k in 6:
			var ang := phase + TAU * k / 6.0
			var rr := r * rng.randf_range(0.85, 1.12)
			ring.append(base + Vector3(cos(ang) * rr, 0.0, sin(ang) * rr))
			ring2.append(base + Vector3(cos(ang) * rr * 0.9, h * 0.72, sin(ang) * rr * 0.9) + lean * 0.55)
		var tip := base + Vector3(0.0, h, 0.0) + lean
		for k in 6:
			var k2 := (k + 1) % 6
			_quad(st, ring[k], ring[k2], ring2[k2], ring2[k])
			st.add_vertex(ring2[k])
			st.add_vertex(ring2[k2])
			st.add_vertex(tip)
	st.generate_normals()
	return st.commit()

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		st.add_vertex(v)

## A thin, chipped, slightly bent plate (torn hull scrap, frozen shards, floor debris). `size` is the longest edge.
static func scrap_plate(seed_: int, size: float = 0.12, thick: float = 0.012, sides: int = 6) -> ArrayMesh:
	var rng := _rng(seed_)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var pts: Array[Vector2] = []
	for k in sides:
		var a := TAU * k / float(sides) + rng.randf_range(-0.2, 0.2)
		var rr := size * 0.5 * rng.randf_range(0.5, 1.0)
		pts.append(Vector2(cos(a) * rr * 1.25, sin(a) * rr * 0.8))
	var top: Array[Vector3] = []
	var bot: Array[Vector3] = []
	var bend := rng.randf_range(-0.25, 0.25)
	for p in pts:
		var y := p.x * bend
		top.append(Vector3(p.x, y + thick, p.y))
		bot.append(Vector3(p.x, y, p.y))
	var ctop := Vector3(0.0, thick * 1.4, 0.0)
	for k in sides:
		var k2 := (k + 1) % sides
		for v: Vector3 in [ctop, top[k2], top[k]]:
			st.add_vertex(v)
		_quad(st, bot[k], bot[k2], top[k2], top[k])
	st.generate_normals()
	return st.commit()

## A hexagonal bolt / nut / rivet head lying on the deck (loose hardware that has drifted down in the zero-G hold).
static func hex_bolt(seed_: int, radius: float = 0.03, length: float = 0.07) -> ArrayMesh:
	var rng := _rng(seed_)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var head: Array[Vector3] = []
	var head_t: Array[Vector3] = []
	for k in 6:
		var a := TAU * k / 6.0
		head.append(Vector3(cos(a) * radius, radius * 0.9, sin(a) * radius))
		head_t.append(Vector3(cos(a) * radius * 0.86, radius * 1.15, sin(a) * radius * 0.86))
	for k in 6:
		var k2 := (k + 1) % 6
		_quad(st, Vector3(head[k].x, 0.0, head[k].z), Vector3(head[k2].x, 0.0, head[k2].z), head[k2], head[k])
		_quad(st, head[k], head[k2], head_t[k2], head_t[k])
		for v: Vector3 in [Vector3(0.0, radius * 1.18, 0.0), head_t[k2], head_t[k]]:
			st.add_vertex(v)
	# shank lying along +X
	var sr := radius * 0.42
	var ring0: Array[Vector3] = []
	var ring1: Array[Vector3] = []
	for k in 6:
		var a := TAU * k / 6.0
		ring0.append(Vector3(radius * 0.9, sr + sin(a) * sr, cos(a) * sr))
		ring1.append(Vector3(radius * 0.9 + length, sr + sin(a) * sr, cos(a) * sr))
	for k in 6:
		var k2 := (k + 1) % 6
		_quad(st, ring0[k], ring1[k], ring1[k2], ring0[k2])
	st.generate_normals()
	var m := st.commit()
	# a random yaw is baked in so the MultiMesh does not need to rely on instance rotation for variety
	var ang := rng.randf() * TAU
	var arr := m.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var bs := Basis(Vector3.UP, ang)
	for i in verts.size():
		verts[i] = bs * verts[i]
		nrm[i] = bs * nrm[i]
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrm
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out

## A low, soft mound (snow / frost crust / settled dust) from a grid pushed up by multi-octave noise and faded to zero at the rim.
## `size` is the footprint (m), `max_h` the highest point (m). Decorative only: keep it a few centimetres tall on real floors.
static func noise_mound(seed_: int, size: Vector2 = Vector2(1.6, 1.0), max_h: float = 0.07, res: int = 16, octaves: int = 4, scale: float = 1.0) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.frequency = 0.9 * scale
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hs: Array = []
	for j in res + 1:
		for i in res + 1:
			var u := float(i) / res * 2.0 - 1.0
			var v := float(j) / res * 2.0 - 1.0
			var edge := clampf(1.0 - maxf(absf(u), absf(v)), 0.0, 1.0)
			var fall := smoothstep(0.0, 0.55, edge)
			var n := noise.get_noise_2d(u * size.x, v * size.y) * 0.5 + 0.5
			hs.append(max_h * fall * (0.35 + 0.65 * n))
	for j in res:
		for i in res:
			var idx := [j * (res + 1) + i, j * (res + 1) + i + 1, (j + 1) * (res + 1) + i + 1, (j + 1) * (res + 1) + i]
			var p: Array[Vector3] = []
			for q: int in idx:
				var ii: int = q % (res + 1)
				var jj: int = q / (res + 1)
				p.append(Vector3((float(ii) / res - 0.5) * size.x, float(hs[q]), (float(jj) / res - 0.5) * size.y))
			for tri: Array in [[0, 1, 2], [0, 2, 3]]:
				for t: int in tri:
					st.set_smooth_group(1)
					st.set_uv(Vector2(p[t].x / size.x + 0.5, p[t].z / size.y + 0.5))
					st.add_vertex(p[t])
	st.generate_normals()
	return st.commit()
