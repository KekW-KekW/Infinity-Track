extends RefCounted
## Sculpted ground of the Pirate Map: one height function for every island, beach and the wade-deep lagoon bed, meshed finely around the
## islands and coarsely between them. Hills, flats (arena, ruins, exit) and trodden paths are plain data from island_car_1.gd, so the walk
## routes are guaranteed flat and clear. Also scatters the plants, boulders, reef and beach finds, and answers ground-height questions for the
## enemies (ground()).

const Kit := preload("res://scripts/pirate_kit.gd")
const Flora := preload("res://scripts/pirate_flora.gd")
const BED := 4.0 # lagoon bed cell
const CELL := BED / 6.0 # island cell: the fine patches replace whole bed cells, so the two meet edge to edge
const REACH := 1.42 # island patch half size, in island radii
## Performance: plants are drawn in square patches this size (m) so the camera culls what is behind or far away, instead of a whole island.
const PATCH := 24.0
## Performance: beyond this distance (m) a patch of small plants / beach finds is not drawn. Kinds not listed are drawn at any range.
const FAR := {"tuft": 70.0, "dune": 70.0, "pebble": 40.0, "shell": 50.0, "coral": 80.0, "fern": 110.0, "shrub": 110.0, "banana": 130.0}

## Each {"center": Vector3, "radius": float, "seed": int}.
var islands: Array = []
var water_y: float = -0.12
var half_w: float = 52.0
var z_min: float = -450.0
var z_max: float = 50.0
## World-space features.
var hills: Array = [] # {"p": Vector2, "r": float, "h": float, "crag": 0..1}
var flats: Array = [] # {"p": Vector2, "half": Vector2 (box half size), "r": rounding, "soft": float, "y": float, "dirt": 0..1}
var paths: Array = [] # {"a": Vector2, "b": Vector2, "w": float}
var pits: Array = [] # {"p": Vector2, "half": Vector2, "soft": float, "y": float} deeper water (the ship's berth)
## Circles nothing may be planted in: Vector3(x, z, radius).
var keep_out: Array = []
var _grids: Array = [] # per island {"o": Vector2, "n": int, "h": PackedFloat32Array}
var _n_big := FastNoiseLite.new()
var _n_mid := FastNoiseLite.new()
var _n_rock := FastNoiseLite.new()
var _open: float = 0.0 # scratch results of height(): path / flat weight, inland 0..1, crag
var _inland: float = 0.0
var _crag: float = 0.0
var _dirt: float = 0.0
static var _mat: ShaderMaterial

func _init() -> void:
	_n_big.seed = 41
	_n_big.frequency = 0.021
	_n_big.fractal_octaves = 2
	_n_mid.seed = 97
	_n_mid.frequency = 0.085
	_n_mid.fractal_octaves = 3
	_n_rock.seed = 12
	_n_rock.frequency = 0.16
	_n_rock.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_n_rock.fractal_octaves = 4

static func _box_dist(p: Vector2, c: Vector2, half: Vector2, r: float) -> float:
	var q := (p - c).abs() - half + Vector2(r, r)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r

func height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var nb := _n_big.get_noise_2d(x, z)
	var nm := _n_mid.get_noise_2d(x, z)
	_open = 0.0
	_inland = 0.0
	_crag = 0.0
	_dirt = 0.0
	# Lagoon bed: wade-deep inside the boundary, shelving off to deep sea outside it.
	var out := Vector2(maxf(absf(x) - half_w - 3.0, 0.0), maxf(maxf(z - z_max - 3.0, z_min - 3.0 - z), 0.0)).length()
	out -= (absf(nb) * 70.0 + nm * 6.0) * smoothstep(0.0, 20.0, out)
	var h := water_y - 0.78 + 0.22 * nb + 0.10 * nm
	for d: Dictionary in pits:
		var w := 1.0 - smoothstep(0.0, float(d["soft"]), _box_dist(p, d["p"], d["half"], 2.0))
		h = lerpf(h, water_y + float(d["y"]), w)
	if out > 0.0:
		h -= 9.5 * smoothstep(0.0, 60.0, out)
	for isl: Dictionary in islands:
		var c: Vector3 = isl["center"]
		var r: float = isl["radius"]
		var o := p - Vector2(c.x, c.z)
		var dist := o.length()
		if dist > r * 1.6:
			continue
		var dir := o / maxf(dist, 0.001)
		var rad := r * (1.0 + 0.13 * _n_big.get_noise_2d(dir.x * 34.0 + float(isl["seed"]), dir.y * 34.0) + 0.05 * _n_mid.get_noise_2d(dir.x * 30.0, dir.y * 30.0 + float(isl["seed"])))
		var e := dist / rad
		var land: float
		if e > 1.0:
			land = water_y - (e - 1.0) * rad * 0.115
		else:
			land = water_y + (1.0 - e) * rad * 0.052
			_inland = smoothstep(0.04, 0.42, 1.0 - e)
			land = minf(land, 0.55) + (0.34 * nb + 0.20 * nm) * _inland
		# Soft join where the beach meets the bed.
		var k := clampf(0.5 + 0.5 * (land - h) / 0.25, 0.0, 1.0)
		h = lerpf(h, land, k) + 0.0625 * k * (1.0 - k)
		break
	for d: Dictionary in hills:
		var hr: float = d["r"]
		var q: float = p.distance_to(d["p"]) / hr
		if q > 1.35:
			continue
		q += 0.22 * nb + 0.10 * nm
		var f := 1.0 - smoothstep(0.12, 1.0, q)
		if f <= 0.0:
			continue
		var crag: float = d["crag"]
		h += float(d["h"]) * f * (1.0 + crag * 0.35 * _n_rock.get_noise_2d(x, z))
		h += crag * 0.9 * smoothstep(0.05, 0.4, f) * _n_rock.get_noise_2d(x * 1.7, z * 1.7)
		_crag = maxf(_crag, crag * smoothstep(0.08, 0.45, f))
	for d: Dictionary in flats:
		var w := 1.0 - smoothstep(0.0, float(d["soft"]), _box_dist(p, d["p"], d["half"], float(d["r"])))
		if w > 0.0:
			h = lerpf(h, float(d["y"]) + 0.025 * nm, w)
			_open = maxf(_open, w)
			_dirt = maxf(_dirt, w * float(d["dirt"]))
			_crag *= 1.0 - w
	for d: Dictionary in paths:
		var a: Vector2 = d["a"]
		var ab: Vector2 = (d["b"] as Vector2) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
		var dd := p.distance_to(a + ab * t) + nm * 0.9
		var pw: float = d["w"]
		var w := 1.0 - smoothstep(pw, pw + 4.5, dd)
		if w > 0.0:
			h = lerpf(h, 0.02 * nm, w)
			_open = maxf(_open, w)
			_dirt = maxf(_dirt, 1.0 - smoothstep(pw * 0.45, pw * 1.15, dd))
			_crag *= 1.0 - w
	return h

## Ground height under a point, from the built mesh (cheap enough for every enemy every frame).
func ground(x: float, z: float) -> float:
	for g: Dictionary in _grids:
		var o: Vector2 = g["o"]
		var n: int = g["n"]
		var fx := (x - o.x) / CELL
		var fz := (z - o.y) / CELL
		if fx < 0.0 or fz < 0.0 or fx >= float(n - 1) or fz >= float(n - 1):
			continue
		var hh: PackedFloat32Array = g["h"]
		var i := int(fx)
		var j := int(fz)
		var u := fx - i
		var v := fz - j
		var a := hh[j * n + i]
		var b := hh[j * n + i + 1]
		var c := hh[(j + 1) * n + i]
		var d := hh[(j + 1) * n + i + 1]
		return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)
	return height(x, z)

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://assets/pirate/shaders/ground.gdshader")
		for s: String in ["sand", "turf", "rock"]:
			for q: String in ["_a", "_n", "_r"]:
				_mat.set_shader_parameter(s + q, load(Kit.TEX + s + q + ".png"))
		_mat.set_shader_parameter("foam_tex", load(Kit.TEX + "foam.png"))
	return _mat

func _commit(parent: Node3D, verts: PackedVector3Array, nrm: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array, node_name: String, faces: PackedVector3Array, lodded: ImporterMesh = null) -> void:
	var mesh: ArrayMesh
	if lodded != null:
		mesh = lodded.get_mesh()
	else:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = idx
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = material()
	parent.add_child(mi)
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = sh
	var sb := StaticBody3D.new()
	sb.name = node_name + "Body"
	sb.add_child(cs)
	parent.add_child(sb)

func build(parent: Node3D) -> void:
	material().set_shader_parameter("water_y", water_y)
	for id: String in ["rock", "reef"]:
		Flora.shader_mat(id).set_shader_parameter("water_y", water_y)
	_grids.clear()
	# One worker per island plus one for the lagoon bed: each gets its own copy, because height() keeps scratch results.
	var workers: Array = []
	var results: Array = []
	results.resize(islands.size() + 1)
	for k in islands.size() + 1:
		var w := (get_script() as GDScript).new() as RefCounted
		for f: String in ["islands", "water_y", "half_w", "z_min", "z_max", "hills", "flats", "paths", "pits"]:
			w.set(f, get(f))
		workers.append(w)
	# Performance: the collision faces and (for the islands) the levels of detail are also made on the workers, not after them on the
	# main thread; far islands then draw with fewer triangles (the one underfoot is always full detail).
	var faces: Array = []
	faces.resize(islands.size() + 1)
	var lods: Array = []
	lods.resize(islands.size() + 1)
	var job := func(k: int) -> void:
		var res: Array = workers[k].call("_island_arrays", islands[k]) if k < islands.size() else workers[k].call("_bed_arrays")
		results[k] = res
		faces[k] = _faces_of(res[0], res[3])
		if k < islands.size():
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = res[0]
			arr[Mesh.ARRAY_NORMAL] = res[1]
			arr[Mesh.ARRAY_COLOR] = res[2]
			arr[Mesh.ARRAY_INDEX] = res[3]
			var im := ImporterMesh.new()
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
			im.generate_lods(25.0, 60.0, [])
			lods[k] = im
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job, islands.size() + 1, -1, true))
	for k in results.size():
		var res: Array = results[k]
		if k < islands.size():
			_grids.append(res[4])
		_commit(parent, res[0], res[1], res[2], res[3], "Island%d" % (k + 1) if k < islands.size() else "LagoonBed", faces[k], lods[k])

static func _faces_of(verts: PackedVector3Array, idx: PackedInt32Array) -> PackedVector3Array:
	var faces := PackedVector3Array()
	faces.resize(idx.size())
	for i in idx.size():
		faces[i] = verts[idx[i]]
	return faces

## Square of whole bed cells covered by an island's fine mesh.
func _patch(isl: Dictionary) -> Rect2:
	var c: Vector3 = isl["center"]
	var ext: float = float(isl["radius"]) * REACH
	var org := Vector2(-half_w - 90.0, z_min - 90.0)
	var a := ((Vector2(c.x - ext, c.z - ext) - org) / BED).floor() * BED + org
	return Rect2(a, Vector2.ONE * ceilf(ext * 2.0 / BED + 1.0) * BED)

## [vertices, normals, colours, indices, height grid] of one island.
func _island_arrays(isl: Dictionary) -> Array:
	var rect := _patch(isl)
	var o := rect.position
	var n := roundi(rect.size.x / CELL) + 1
	var hh := PackedFloat32Array()
	var verts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var cols := PackedColorArray()
	hh.resize(n * n)
	verts.resize(n * n)
	nrm.resize(n * n)
	cols.resize(n * n)
	for j in n:
		for i in n:
			var x := o.x + i * CELL
			var z := o.y + j * CELL
			var h: float
			# The rim follows the straight edges of the neighbouring bed cells: no crack and no ledge.
			if i == 0 or i == n - 1:
				var zf := floorf(float(j) / 6.0) * BED
				h = lerpf(height(x, o.y + zf), height(x, o.y + zf + BED), fposmod(j, 6.0) / 6.0)
			elif j == 0 or j == n - 1:
				var xf := floorf(float(i) / 6.0) * BED
				h = lerpf(height(o.x + xf, z), height(o.x + xf + BED, z), fposmod(i, 6.0) / 6.0)
			else:
				h = height(x, z)
			var q := j * n + i
			hh[q] = h
			verts[q] = Vector3(x, h, z)
			cols[q] = Color(_inland * (1.0 - _open * 0.55), _crag, _dirt, 1.0)
	for j in n:
		for i in n:
			var q := j * n + i
			var l := hh[j * n + maxi(i - 1, 0)]
			var r := hh[j * n + mini(i + 1, n - 1)]
			var u := hh[maxi(j - 1, 0) * n + i]
			var d := hh[mini(j + 1, n - 1) * n + i]
			var nn := Vector3(l - r, 2.0 * CELL, u - d).normalized()
			nrm[q] = nn
			var c0 := cols[q]
			# Anything steep shows its rock; hollows collect shade.
			c0.g = clampf(maxf(c0.g * smoothstep(0.96, 0.80, nn.y), smoothstep(0.86, 0.70, nn.y)), 0.0, 1.0)
			c0.a = clampf(1.0 - maxf((l + r + u + d) * 0.25 - hh[q], 0.0) * 4.0, 0.55, 1.0)
			cols[q] = c0
	var idx := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	return [verts, nrm, cols, idx, {"o": o, "n": n, "h": hh}]

func _bed_arrays() -> Array:
	var cell := BED
	var x0 := -half_w - 90.0
	var z0 := z_min - 90.0
	var nx := int((half_w * 2.0 + 180.0) / cell) + 1
	var nz := int((z_max - z_min + 180.0) / cell) + 1
	var verts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var cols := PackedColorArray()
	var hh := PackedFloat32Array()
	for j in nz:
		for i in nx:
			var x := x0 + i * cell
			var z := z0 + j * cell
			var h := height(x, z)
			verts.append(Vector3(x, h, z))
			hh.append(h)
			cols.append(Color(0, 0, 0, 1))
	for j in nz:
		for i in nx:
			nrm.append(Vector3(hh[j * nx + maxi(i - 1, 0)] - hh[j * nx + mini(i + 1, nx - 1)], cell * 2.0, hh[maxi(j - 1, 0) * nx + i] - hh[mini(j + 1, nz - 1) * nx + i]).normalized())
	var rects: Array = islands.map(_patch)
	var idx := PackedInt32Array()
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			var mid := Vector2(x0 + (i + 0.5) * cell, z0 + (j + 0.5) * cell)
			if rects.any(func(r: Rect2) -> bool: return r.has_point(mid)):
				continue
			idx.append_array([a, a + 1, a + nx, a + 1, a + nx + 1, a + nx])
	return [verts, nrm, cols, idx]

# ---------------------------------------------------------------- planting

func multi(parent: Node3D, mesh: Mesh, xforms: Array, node_name: String, shadows: bool = true, far: float = 0.0) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if far > 0.0:
		mmi.visibility_range_end = far
		mmi.visibility_range_end_margin = 12.0
	parent.add_child(mmi)

## Performance: copy of `mesh` with automatic levels of detail (same vertices, fewer triangles when small on screen).
static func with_lods(mesh: ArrayMesh) -> ArrayMesh:
	var im := ImporterMesh.new()
	for s in mesh.get_surface_count():
		im.add_surface(mesh.surface_get_primitive_type(s), mesh.surface_get_arrays(s), [], {}, mesh.surface_get_material(s), mesh.surface_get_name(s))
	im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()

func _kept(x: float, z: float, pad: float) -> bool:
	for k: Vector3 in keep_out:
		if Vector2(x - k.x, z - k.y).length() < k.z + pad:
			return true
	return false

## Plants every island. Thin trunks and big boulders are solid; everything else is walk-through.
func plant(parent: Node3D) -> Array:
	var palms: Array = []
	for v in 5:
		palms.append(Flora.palm(v + 1))
	var bananas := [Flora.banana(1), Flora.banana(2)]
	var ferns := [Flora.fern(1), Flora.fern(2)]
	var shrubs := [Flora.shrub(1), Flora.shrub(2, 5), Flora.shrub(3, 6), Flora.shrub(4, 5)]
	var tufts := [Flora.grass(1, false), Flora.grass(2, false), Flora.grass(3, false)]
	var dune := [Flora.grass(4, true), Flora.grass(5, true)]
	var rocks: Array = []
	for v in 4:
		rocks.append(Flora.boulder(v + 1, 0.82))
	var hulls: Array = []
	for m: ArrayMesh in rocks:
		hulls.append(m.create_convex_shape(true, true).points)
	var shells := [Flora.shell(0), Flora.shell(1), Flora.shell(2)]
	var corals := [Flora.coral(0), Flora.coral(1), Flora.coral(2)]
	for group: Array in [palms, bananas, ferns, shrubs, tufts, dune, rocks, shells, corals]:
		for q in group.size():
			group[q] = with_lods(group[q])
	var pebbles := [Flora.boulder(11, 1.0, 8), Flora.boulder(12, 1.0, 8)]
	var solid := StaticBody3D.new()
	solid.name = "TrunksAndBoulders"
	parent.add_child(solid)
	var circles: Array = [] # Vector3(x, z, r) solid things for the enemies to steer round
	for k in islands.size():
		var isl: Dictionary = islands[k]
		var c: Vector3 = isl["center"]
		var r: float = isl["radius"]
		var rng := RandomNumberGenerator.new()
		rng.seed = int(isl["seed"]) * 31 + 5
		var area := (r / 36.0) * (r / 36.0)
		var bag: Dictionary = {}
		var put := func(key: String, t: Transform3D) -> void:
			if not bag.has(key):
				bag[key] = []
			(bag[key] as Array).append(t)
		var spots: Array = [] # tall plants keep their distance
		var spread := func(x: float, z: float, d: float) -> bool:
			for s: Vector3 in spots:
				if Vector2(x - s.x, z - s.y).length() < d + s.z:
					return false
			return true
		# Groves: palms gather in loose clumps with undergrowth at their feet.
		var tries := 0
		var want := int(34 * area)
		while want > 0 and tries < 1400:
			tries += 1
			var a := rng.randf() * TAU
			var d := r * sqrt(rng.randf_range(0.04, 0.80))
			var x := c.x + cos(a) * d
			var z := c.z + sin(a) * d
			var h := height(x, z)
			if h < 0.12 or _open > 0.04 or _kept(x, z, 1.2) or not spread.call(x, z, 1.5):
				continue
			if _n_big.get_noise_2d(x * 2.4 + 90.0, z * 2.4) < -0.12 and rng.randf() < 0.8:
				continue
			var s := rng.randf_range(0.82, 1.18)
			put.call("palm%d" % (rng.randi() % 5), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, h, z)))
			spots.append(Vector3(x, z, 1.1))
			circles.append(Vector3(x, z, 0.42 * s))
			var cs := CollisionShape3D.new()
			var sh := CylinderShape3D.new()
			sh.radius = 0.30 * s
			sh.height = 4.0
			cs.shape = sh
			cs.position = Vector3(x, h + 1.8, z)
			solid.add_child(cs)
			want -= 1
			for q in rng.randi_range(2, 5):
				var b := rng.randf() * TAU
				var fx := x + cos(b) * rng.randf_range(0.5, 1.7)
				var fz := z + sin(b) * rng.randf_range(0.5, 1.7)
				var fh := height(fx, fz)
				if fh > 0.05 and _open < 0.2 and _inland > 0.25:
					put.call(["fern0", "fern1", "shrub%d" % (rng.randi() % 4)][rng.randi() % 3], Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.2)), Vector3(fx, fh - 0.03, fz)))
		# Boulders: family groups on the crags and along the shore.
		for q in int(15 * area):
			var a := rng.randf() * TAU
			var shore := q % 3 == 0
			var d := r * (rng.randf_range(0.88, 1.12) if shore else rng.randf_range(0.25, 0.85))
			var x := c.x + cos(a) * d
			var z := c.z + sin(a) * d
			for w in rng.randi_range(2, 5):
				var s := rng.randf_range(0.7, 1.9) if w == 0 else rng.randf_range(0.2, 0.75)
				var bx := x + rng.randf_range(-1.0, 1.0) * (0.3 + w * 0.55)
				var bz := z + rng.randf_range(-1.0, 1.0) * (0.3 + w * 0.55)
				var bh := height(bx, bz)
				if _open > 0.02 or _kept(bx, bz, s + 0.8) or not spread.call(bx, bz, s * 0.9):
					continue
				_add_boulder(rng, bx, bh, bz, s, hulls, put, solid, circles)
				if w == 0:
					spots.append(Vector3(bx, bz, s))
		# Crags grow their own rock.
		for d: Dictionary in hills:
			var hp: Vector2 = d["p"]
			if float(d["crag"]) < 0.5 or hp.distance_to(Vector2(c.x, c.z)) > r * 1.3:
				continue
			for q in int(float(d["r"]) * 2.2):
				var a := rng.randf() * TAU
				var rr := float(d["r"]) * rng.randf_range(0.15, 0.85)
				var x := hp.x + cos(a) * rr
				var z := hp.y + sin(a) * rr
				var h := height(x, z)
				if _open > 0.02 or _kept(x, z, 1.5) or not spread.call(x, z, 1.0):
					continue
				_add_boulder(rng, x, h, z, rng.randf_range(0.9, 2.3), hulls, put, solid, circles)
		# Undergrowth, grass and beach finds.
		for q in int(16 * area):
			var v := _pick(rng, c, r, 0.8)
			if v != Vector3.INF and _inland > 0.5 and _open < 0.05 and spread.call(v.x, v.z, 0.9) and not _kept(v.x, v.z, 1.0):
				put.call("banana%d" % (q % 2), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.2)), v))
		for q in int(230 * area):
			var v := _pick(rng, c, r, 0.82)
			if v != Vector3.INF and _inland > 0.35 and _open < 0.12 and not _kept(v.x, v.z, 0.2):
				put.call(["fern0", "shrub0", "fern1", "shrub%d" % (1 + q % 3)][q % 4], Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.55, 1.15)), v - Vector3(0, 0.03, 0)))
		for q in int(5200 * area):
			var v := _pick(rng, c, r, 0.86)
			if v == Vector3.INF or _kept(v.x, v.z, -0.6):
				continue
			var gn := _n_mid.get_noise_2d(v.x * 1.9 + 33.0, v.z * 1.9)
			if _inland > 0.3 and rng.randf() > _open * 1.15 + _dirt and gn > -0.22:
				put.call("tuft%d" % (q % 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.6, 1.25)), v))
			elif _inland > 0.02 and _inland <= 0.34 and gn > 0.06 and _open < 0.35:
				put.call("dune%d" % (q % 2), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.35)), v))
		for q in int(70 * area):
			var a := rng.randf() * TAU
			var d := r * rng.randf_range(0.82, 1.05)
			var x := c.x + cos(a) * d
			var z := c.z + sin(a) * d
			var h := height(x, z)
			if h > water_y - 0.1 and _inland < 0.3:
				put.call("shell%d" % (q % 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.6)), Vector3(x, h, z)))
		for q in int(80 * area):
			var a := rng.randf() * TAU
			var d := r * rng.randf_range(1.12, 1.38)
			var x := c.x + cos(a) * d
			var z := c.z + sin(a) * d
			var h := height(x, z)
			if h < water_y - 0.42 and not _kept(x, z, 1.0):
				for w in 3:
					var cx := x + rng.randf_range(-1.1, 1.1)
					var cz := z + rng.randf_range(-1.1, 1.1)
					put.call("coral%d" % ((q + w) % 3), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.45, 0.85)), Vector3(cx, height(cx, cz) - 0.04, cz)))
		# Pebbles, so trodden ground and tide lines are not bare.
		for q in int(520 * area):
			var a := rng.randf() * TAU
			var d := r * sqrt(rng.randf_range(0.0, 1.0))
			var x := c.x + cos(a) * d
			var z := c.z + sin(a) * d
			if _n_mid.get_noise_2d(x * 2.2 + 11.0, z * 2.2) < 0.02:
				continue
			var h := height(x, z)
			if h > water_y - 0.3 and _crag < 0.3:
				var s := rng.randf_range(0.03, 0.11)
				put.call("pebble%d" % (q % 2), Transform3D(Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)).scaled(Vector3(s, s * 0.7, s)), Vector3(x, h + s * 0.15, z)))
		var sets := {"palm": palms, "banana": bananas, "fern": ferns, "shrub": shrubs, "tuft": tufts, "dune": dune, "rock": rocks, "shell": shells, "coral": corals, "pebble": pebbles}
		for key: String in bag:
			var kind := key.left(-1)
			var patches: Dictionary = {}
			for t: Transform3D in bag[key]:
				var cell := Vector2i(floori(t.origin.x / PATCH), floori(t.origin.z / PATCH))
				if not patches.has(cell):
					patches[cell] = []
				(patches[cell] as Array).append(t)
			var n_patch := 0
			for cell: Vector2i in patches:
				multi(parent, (sets[kind] as Array)[int(key.right(1))], patches[cell], "I%d_%s_%d" % [k + 1, key, n_patch], kind in ["palm", "banana", "shrub", "rock", "fern"], FAR.get(kind, 0.0))
				n_patch += 1
	return circles

func _pick(rng: RandomNumberGenerator, c: Vector3, r: float, reach: float) -> Vector3:
	var a := rng.randf() * TAU
	var d := r * reach * sqrt(rng.randf())
	var x := c.x + cos(a) * d
	var z := c.z + sin(a) * d
	var h := height(x, z)
	if h < 0.0 and _open < 0.3 or _crag > 0.75 and rng.randf() < 0.7:
		return Vector3.INF
	return Vector3(x, h, z)

func _add_boulder(rng: RandomNumberGenerator, x: float, h: float, z: float, s: float, hulls: Array, put: Callable, solid: StaticBody3D, circles: Array) -> void:
	var v := rng.randi() % hulls.size()
	var b := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3)))
	var sc := Vector3(rng.randf_range(0.85, 1.25), rng.randf_range(0.7, 1.15), rng.randf_range(0.85, 1.2)) * s
	var t := Transform3D(b.scaled_local(sc), Vector3(x, h + s * 0.12, z))
	put.call("rock%d" % v, t)
	if s < 0.35:
		return
	var pts := PackedVector3Array()
	for p: Vector3 in hulls[v]:
		pts.append(t.basis * p)
	var sh := ConvexPolygonShape3D.new()
	sh.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.position = t.origin
	solid.add_child(cs)
	if h > water_y - 0.6:
		circles.append(Vector3(x, z, s * 1.05))

# ---------------------------------------------------------------- horizon

## Jungle-covered volcanic islands on the horizon (silhouettes with real ridges, tinted by distance).
static func horizon(parent: Node3D, center: Vector3) -> void:
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.9
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n.fractal_octaves = 5
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	for k in 9:
		var a := TAU * k / 9.0 + 0.35 + 0.2 * sin(k * 5.1)
		var dist := 620.0 + 420.0 * absf(sin(k * 2.3))
		var w := 150.0 + 110.0 * absf(cos(k * 1.7))
		var hgt := 34.0 + 46.0 * absf(sin(k * 3.1))
		var kit := Kit.new()
		kit.surf(&"rock", 64, 40, func(u: float, v: float) -> Vector3:
			var p := Vector2(u * 2.0 - 1.0, v * 2.0 - 1.0)
			var m := maxf(1.0 - Vector2(p.x, p.y).length(), 0.0)
			var rg := n.get_noise_2d(p.x * 1.3 + k * 7.0, p.y * 1.3)
			var peak := pow(m, 1.15) * (1.0 + 0.55 * rg) + 0.35 * maxf(0.0, 0.45 - (p - Vector2(0.35, 0.1)).length())
			return Vector3(p.x * w, peak * hgt * 1.5 - 1.5, p.y * w * 0.7), Vector2(1, 1), Vector3(0, -1.0e5, 0), func(u: float, v: float) -> Color:
			var p := Vector2(u * 2.0 - 1.0, v * 2.0 - 1.0)
			var m := 1.0 - p.length()
			var g := 0.5 + 0.5 * n.get_noise_2d(p.x * 3.0 + k, p.y * 3.0)
			return Color(0.72, 0.66, 0.50) if m < 0.05 else Color(0.16, 0.28, 0.13).lerp(Color(0.34, 0.40, 0.22), g))
		var mi := MeshInstance3D.new()
		mi.name = "HorizonIsland%d" % k
		mi.mesh = kit.mesh_of(&"rock")
		mi.material_override = mat
		mi.position = center + Vector3(cos(a) * dist, 0.0, sin(a) * dist)
		mi.rotation.y = -a + PI * 0.5
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
