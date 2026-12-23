extends RefCounted
## Woods Car: builds the whole hunting forest in code (no imported models): a valley floor ringed by wooded ridges,
## rock knolls, dirt trails between clearings, five kinds of tree in stands (fir, pine, broadleaf, birch, dead snags),
## young firs, bushes, ferns, grass, flowers, mushrooms, fallen logs, stumps, boulders, a pond, a bear den and sun
## shafts. Everything that repeats is drawn with MultiMesh in chunks, so the map stays cheap for its size.
## The walkable floor is flat for the physics (pickups, chips and knockback all expect a floor at y = 0); the relief you
## see inside the valley is a few centimetres, and everything taller is a solid obstacle.
## woods_car_1.gd fills in the layout (clearings, trails, knolls) and calls build().

const Model := preload("res://scripts/woods_animal_model.gd")
const SH := "res://assets/woods_car/shaders/"
## Surface kinds for woods_solid.gdshader (stored in the paint colour's alpha).
const BARK := 1.0
const ROCK := 0.75
const WOOD := 0.5
const CELL := 6.0

var seed_value: int = 20261223
var half_width: float = 80.0
var south_z: float = 24.0
var north_z: float = -170.0
var ridge_height: float = 13.0
var ridge_width: float = 34.0
var tree_count: int = 620
var border_tree_count: int = 520
var young_fir_count: int = 260
var grass_count: int = 4200
var fern_count: int = 1400
var bush_count: int = 420
var boulder_count: int = 110
var stone_count: int = 520
var log_count: int = 42
var stump_count: int = 55
var flower_count: int = 520
var mushroom_count: int = 220
var shaft_count: int = 16
var wind_strength: float = 0.16
var undergrowth_distance: float = 75.0
## Whole trees inside the valley stop being drawn past this (fog has swallowed them by then).
var tree_distance: float = 175.0
## The way sunlight travels (the car reads it from its own sun).
var sun_dir: Vector3 = Vector3(-0.25, -0.866, -0.433)

## {"c": Vector2, "r": float, "kind": "meadow" / "glade" / "fern"}
var clearings: Array = []
## Trails: each a PackedVector2Array of points in metres.
var trails: Array = []
## {"c": Vector2, "r": float, "h": float, "den": Vector2 (optional: the way the den mouth faces)}
var knolls: Array = []
## Vector3(x, z, radius): nothing solid is placed inside.
var keep_out: Array = []
## x, z, radius (radius 0 = no pond).
var pond: Vector3 = Vector3.ZERO

var root: Node3D
var body: StaticBody3D
## Vector3(x, z, radius) of every solid thing an animal has to walk round.
var obstacles: Array = []
var big_obstacles: Array = []
var rng := RandomNumberGenerator.new()

var _grid: Dictionary = {}
var _space: Dictionary = {}
var _noise := FastNoiseLite.new()
var _mats: Dictionary = {}
var _batches: Dictionary = {}
var _segs: Array = []
var _seg_grid: Dictionary = {}
var _meshes: Dictionary = {}

func to_world(u: float, v: float) -> Vector2:
	return Vector2(u * half_width, south_z + (north_z - south_z) * v)

func build(parent: Node3D) -> void:
	rng.seed = seed_value
	_noise.seed = seed_value
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	root = Node3D.new()
	root.name = "Woods"
	parent.add_child(root)
	body = StaticBody3D.new()
	body.name = "WoodsCollision"
	root.add_child(body)
	_index_trails()
	_build_meshes()
	_build_collision_floor()
	_build_ground()
	_build_knolls()
	_build_trees()
	_build_border()
	_build_deadwood()
	_build_rocks()
	_build_undergrowth()
	_build_pond()
	_build_shafts()
	_flush()

# ---------------------------------------------------------------- queries

func _n(x: float, z: float, f: float) -> float:
	return _noise.get_noise_2d(x * f, z * f) * 0.5 + 0.5

## Distance outside the walkable rectangle (negative inside).
func edge(x: float, z: float) -> float:
	return maxf(absf(x) - half_width, maxf(z - south_z, north_z - z))

## Height of the ground you see at a spot.
func height_at(x: float, z: float) -> float:
	var h := (_n(x, z, 0.09) - 0.5) * 0.08
	var d := edge(x, z)
	if d > -2.0:
		var k := clampf((d + 2.0) / ridge_width, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		h += pow(k, 1.4) * ridge_height * (0.75 + 0.5 * _n(x, z, 0.02)) + (_n(x, z, 0.06) - 0.5) * 3.0 * k
	for kn: Dictionary in knolls:
		var c: Vector2 = kn["c"]
		var r := float(kn["r"])
		var dx := x - c.x
		var dz := z - c.y
		if absf(dx) < r and absf(dz) < r:
			var dist := sqrt(dx * dx + dz * dz)
			if dist < r:
				var q := 1.0 - dist / r
				h += float(kn["h"]) * q * q * (3.0 - 2.0 * q) * (0.8 + 0.4 * _n(x, z, 0.13))
	return h

func _index_trails() -> void:
	_segs.clear()
	_seg_grid.clear()
	for t: PackedVector2Array in trails:
		for i in t.size() - 1:
			var a := t[i]
			var b := t[i + 1]
			var seg := [a, b]
			_segs.append(seg)
			for ix in range(int(floor((minf(a.x, b.x) - 8.0) / 8.0)), int(floor((maxf(a.x, b.x) + 8.0) / 8.0)) + 1):
				for iz in range(int(floor((minf(a.y, b.y) - 8.0) / 8.0)), int(floor((maxf(a.y, b.y) + 8.0) / 8.0)) + 1):
					var k := Vector2i(ix, iz)
					if not _seg_grid.has(k):
						_seg_grid[k] = []
					(_seg_grid[k] as Array).append(seg)

## Distance to the nearest trail (capped at 8 m).
func trail_dist(x: float, z: float) -> float:
	var list: Variant = _seg_grid.get(Vector2i(int(floor(x / 8.0)), int(floor(z / 8.0))))
	if list == null:
		return 8.0
	var best := 8.0
	var p := Vector2(x, z)
	for s: Array in list:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var ab := b - a
		var k := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * k))
	return best

## The clearing a spot is in, or null.
func clearing_at(x: float, z: float, pad: float = 0.0) -> Variant:
	for c: Dictionary in clearings:
		if Vector2(x, z).distance_to(c["c"]) < float(c["r"]) + pad:
			return c
	return null

func _blocked(x: float, z: float, pad: float, in_clearings: bool = false) -> bool:
	if edge(x, z) > -pad:
		return true
	if not in_clearings and clearing_at(x, z, -1.0 + pad * 0.4) != null:
		return true
	if trail_dist(x, z) < 1.7 + pad:
		return true
	for k: Vector3 in keep_out:
		if Vector2(x, z).distance_to(Vector2(k.x, k.y)) < k.z + pad:
			return true
	for kn: Dictionary in knolls:
		if Vector2(x, z).distance_to(kn["c"]) < float(kn["r"]) * 0.96 + pad:
			return true
	if pond.z > 0.0 and Vector2(x, z).distance_to(Vector2(pond.x, pond.y)) < pond.z + 0.6 + pad:
		return true
	return false

func _key(x: float, z: float) -> Vector2i:
	return Vector2i(int(floor(x / CELL)), int(floor(z / CELL)))

func _crowded(x: float, z: float, r: float) -> bool:
	var k := _key(x, z)
	var reach := int(ceil((r + 6.0) / CELL))
	for ix in range(k.x - reach, k.x + reach + 1):
		for iz in range(k.y - reach, k.y + reach + 1):
			var list: Variant = _space.get(Vector2i(ix, iz))
			if list == null:
				continue
			for o: Vector3 in list:
				var rr := (r + o.z)
				if (x - o.x) * (x - o.x) + (z - o.y) * (z - o.y) < rr * rr:
					return true
	return false

func _claim(x: float, z: float, r: float) -> void:
	var k := _key(x, z)
	if not _space.has(k):
		_space[k] = []
	(_space[k] as Array).append(Vector3(x, z, r))

func _obstacle(x: float, z: float, r: float) -> void:
	var o := Vector3(x, z, r)
	obstacles.append(o)
	if r > CELL * 0.6:
		big_obstacles.append(o)
		return
	var k := _key(x, z)
	if not _grid.has(k):
		_grid[k] = []
	(_grid[k] as Array).append(o)

## Moves a body of the given radius out of every trunk, boulder, log and knoll it overlaps.
func push_out(p: Vector3, radius: float) -> Vector3:
	var k := _key(p.x, p.z)
	for ix in range(k.x - 1, k.x + 2):
		for iz in range(k.y - 1, k.y + 2):
			var list: Variant = _grid.get(Vector2i(ix, iz))
			if list == null:
				continue
			for o: Vector3 in list:
				p = _push(p, o, radius)
	for o: Vector3 in big_obstacles:
		p = _push(p, o, radius)
	return p

func _push(p: Vector3, o: Vector3, radius: float) -> Vector3:
	var dx := p.x - o.x
	var dz := p.z - o.y
	var rr := o.z + radius
	var d2 := dx * dx + dz * dz
	if d2 < rr * rr and d2 > 0.000001:
		var d := sqrt(d2)
		p.x = o.x + dx / d * rr
		p.z = o.y + dz / d * rr
	return p

## True when a straight walk from a to b is clear of the big obstacles (knolls); small ones are slid round.
func open_line(a: Vector3, b: Vector3, radius: float) -> bool:
	var a2 := Vector2(a.x, a.z)
	var ab := Vector2(b.x, b.z) - a2
	for o: Vector3 in big_obstacles:
		var k := clampf((Vector2(o.x, o.y) - a2).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		if (a2 + ab * k).distance_to(Vector2(o.x, o.y)) < o.z + radius:
			return false
	return true

# ---------------------------------------------------------------- materials and batching

func _mat(id: String) -> ShaderMaterial:
	if _mats.has(id):
		return _mats[id]
	var m := ShaderMaterial.new()
	match id:
		"ground":
			m.shader = load(SH + "woods_ground.gdshader") as Shader
		"solid":
			m.shader = load(SH + "woods_solid.gdshader") as Shader
		"water":
			m.shader = load(SH + "woods_water.gdshader") as Shader
		"shaft":
			m.shader = load(SH + "woods_shaft.gdshader") as Shader
		_:
			m.shader = load(SH + "woods_plant.gdshader") as Shader
			m.set_shader_parameter("wind_strength", wind_strength)
			if id == "grass":
				m.set_shader_parameter("wind_strength", wind_strength * 0.75)
				m.set_shader_parameter("backlight", 0.5)
				m.set_shader_parameter("lift_normals", 0.8)
			elif id == "still":
				m.set_shader_parameter("wind_strength", 0.0)
				m.set_shader_parameter("flutter", 0.0)
				m.set_shader_parameter("backlight", 0.1)
			elif id == "needle":
				m.set_shader_parameter("backlight", 0.2)
				m.set_shader_parameter("warm_tint", Color(0.8, 0.95, 0.75))
				m.set_shader_parameter("lift_normals", 0.22)
				m.set_shader_parameter("fill", 0.14)
			elif id == "leaf":
				m.set_shader_parameter("lift_normals", 0.15)
				m.set_shader_parameter("fill", 0.07)
	_mats[id] = m
	return m

## Queues one instance of a mesh; _flush() turns each (mesh, chunk) group into a MultiMesh.
func _put(id: String, mesh: Mesh, xf: Transform3D, custom: Color, chunk: float, shadows: bool, far: float = 0.0) -> void:
	var key := "%s|%d|%d|%d" % [id, mesh.get_instance_id(), int(floor(xf.origin.x / chunk)), int(floor(xf.origin.z / chunk))]
	if not _batches.has(key):
		_batches[key] = {"mesh": mesh, "xf": [], "cd": [], "shadows": shadows, "far": far}
	var b: Dictionary = _batches[key]
	(b["xf"] as Array).append(xf)
	(b["cd"] as Array).append(custom)

func _flush() -> void:
	for key: String in _batches:
		var b: Dictionary = _batches[key]
		var xfs: Array = b["xf"]
		var cds: Array = b["cd"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = b["mesh"]
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
			mm.set_instance_custom_data(i, cds[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(b["shadows"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if float(b["far"]) > 0.0:
			mi.visibility_range_end = float(b["far"])
			mi.visibility_range_end_margin = 8.0
		root.add_child(mi)
	_batches.clear()

func _custom() -> Color:
	return Color(rng.randf() * rng.randf() * 0.7, rng.randf_range(0.8, 1.14), rng.randf(), 1.0)

func _xf(x: float, z: float, s: float, yaw: float = -1.0, tilt: float = 0.0, sink: float = 0.0, sy: float = 1.0) -> Transform3D:
	var b := Basis(Vector3.UP, rng.randf() * TAU if yaw < 0.0 else yaw)
	if tilt > 0.0:
		b = Basis(Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)).normalized(), rng.randf() * tilt) * b
	return Transform3D(b.scaled(Vector3(s, s * sy, s)), Vector3(x, height_at(x, z) - sink, z))

func _solid(shape: Shape3D, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = xf
	body.add_child(cs)

func _c(col: Color, a: float) -> Color:
	return Color(col.r, col.g, col.b, a)

# ---------------------------------------------------------------- geometry helpers

## Triangle with its own colour at every corner (rgb leaf colour, a wind weight), lit from the `up` side.
func _tri_v(m: Model.Mech, a: Vector3, b: Vector3, d: Vector3, ca: Color, cb: Color, cd: Color, up: Vector3) -> void:
	var nn := (b - a).cross(d - a)
	if nn.length_squared() < 1.0e-14:
		return
	nn = nn.normalized()
	if nn.dot(up) < 0.0:
		nn = -nn
	m._push(a, nn, ca, 0.0)
	m._push(d, nn, cd, 0.0)
	m._push(b, nn, cb, 0.0)

## A lumpy faceted mass: a leaf clump, a bush, a boulder. `rough` is how far the surface wanders.
func _blob(m: Model.Mech, c: Vector3, r: Vector3, top: Color, bottom: Color, a: float, segs: int = 7, rings: int = 5, rough: float = 0.26) -> void:
	var rows: Array = []
	for i in rings + 1:
		var la := PI * float(i) / float(rings)
		var row: Array = []
		for j in segs:
			var lo := TAU * (float(j) + (0.5 if i % 2 == 1 else 0.0)) / float(segs)
			var d := Vector3(sin(la) * cos(lo), cos(la), sin(la) * sin(lo))
			var k := 1.0 + (rng.randf() - 0.5) * 2.0 * rough
			if i == 0 or i == rings:
				k = 1.0 - rough * 0.3
				d = Vector3(0, cos(la), 0)
			row.append(c + d * r * k)
		rows.append(row)
	for i in rings:
		for j in segs:
			var j1 := (j + 1) % segs
			var p00: Vector3 = rows[i][j]
			var p01: Vector3 = rows[i][j1]
			var p10: Vector3 = rows[i + 1][j]
			var p11: Vector3 = rows[i + 1][j1]
			var mid_y := (p00.y + p11.y) * 0.5
			var t := clampf((mid_y - (c.y - r.y)) / maxf(2.0 * r.y, 0.001), 0.0, 1.0)
			var col := bottom.lerp(top, t)
			var jit := rng.randf_range(0.9, 1.1)
			col = Color(col.r * jit, col.g * jit, col.b * jit, a)
			if i == 0:
				m.tri(p00, p10, p11, col, c)
			elif i == rings - 1:
				m.tri(p00, p01, p10, col, c)
			elif i % 2 == 0:
				m.tri(p00, p01, p10, col, c)
				m.tri(p01, p11, p10, col, c)
			else:
				m.tri(p00, p01, p11, col, c)
				m.tri(p00, p11, p10, col, c)

## Trunk: a tapering, slightly wandering stem with flared roots. Returns its spine.
func _trunk(m: Model.Mech, h: float, r0: float, r1: float, col: Color, sides: int = 7, flare: float = 1.75, wander: float = 0.03, roots: bool = true) -> Array:
	var pts: Array = []
	var rr: Array = []
	var lean := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * h * 0.035
	var bend := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * h * wander
	var n := 6
	for i in n + 1:
		var t := float(i) / float(n)
		pts.append(Vector3(0, h * t, 0) + lean * t + bend * sin(t * PI))
		var r := lerpf(r0, r1, pow(t, 0.85))
		if i == 0:
			r *= flare
		elif i == 1:
			r *= lerpf(flare, 1.0, 0.8)
		rr.append(r)
	pts[0] = Vector3(0, -0.4, 0)
	pts.insert(1, Vector3(0, 0.12, 0))
	rr.insert(1, r0 * lerpf(flare, 1.0, 0.45))
	m.tube(pts, rr, col, sides)
	if not roots:
		return pts
	# buttress roots
	for k in 4:
		var a := TAU * (float(k) + rng.randf() * 0.6) / 4.0
		var d := Vector3(cos(a), 0, sin(a))
		m.tube([Vector3(0, r0 * 2.6, 0) + d * r0 * 0.6, d * r0 * 1.7 + Vector3(0, r0 * 0.7, 0), d * r0 * 3.2 + Vector3(0, -0.2, 0)], [r0 * 0.5, r0 * 0.42, r0 * 0.16], col, 4)
	return pts

func _on_spine(spine: Array, y: float) -> Vector3:
	for i in spine.size() - 1:
		var a: Vector3 = spine[i]
		var b: Vector3 = spine[i + 1]
		if y <= b.y or i == spine.size() - 2:
			return a.lerp(b, clampf((y - a.y) / maxf(b.y - a.y, 0.001), 0.0, 1.0))
	return spine[spine.size() - 1]

## One whorl of drooping fir boughs.
func _fir_tier(m: Model.Mech, cen: Vector3, r: float, th: float, droop: float, fronds: int, col_in: Color, col_tip: Color, sway: float) -> void:
	var top := cen + Vector3(0, th, 0)
	var under := cen + Vector3(0, -droop - 1.0, 0)
	var twist := rng.randf() * TAU
	var cin := _c(col_in, sway)
	for k in fronds:
		var a0 := TAU * float(k) / float(fronds) + twist + rng.randf_range(-0.12, 0.12)
		var aw := TAU / float(fronds) * 0.66
		var rr := r * rng.randf_range(0.8, 1.1)
		var dp := droop * rng.randf_range(0.7, 1.25)
		var tip := cen + Vector3(cos(a0) * rr, -dp, sin(a0) * rr)
		var mid := cen + Vector3(cos(a0) * rr * 0.5, th * 0.4, sin(a0) * rr * 0.5)
		var lf := cen + Vector3(cos(a0 - aw) * rr * 0.6, -dp * 0.3, sin(a0 - aw) * rr * 0.6)
		var rt := cen + Vector3(cos(a0 + aw) * rr * 0.6, -dp * 0.3, sin(a0 + aw) * rr * 0.6)
		var jit := rng.randf_range(0.88, 1.12)
		var ct := Color(col_tip.r * jit, col_tip.g * jit, col_tip.b * jit, sway)
		m.tri(top, mid, lf, cin, under)
		m.tri(top, rt, mid, cin, under)
		m.tri(mid, tip, lf, ct, under)
		m.tri(mid, rt, tip, ct, under)

## A mass of leaves: one big clump, darker underneath, with smaller, lighter clumps riding on its top and sides.
func _leaf_mass(m: Model.Mech, c: Vector3, r: float, g: Array, sway: float, riders: int) -> void:
	var lo: Color = g[0]
	var hi: Color = g[1]
	_blob(m, c, Vector3(r, r * 0.72, r), _c(lo.lerp(hi, 0.62), 0.0), _c(lo.darkened(0.15), 0.0), sway, 7, 5, 0.24)
	for k in riders:
		var a := TAU * (float(k) + rng.randf() * 0.7) / float(riders)
		var up := rng.randf_range(0.1, 0.75)
		var d := Vector3(cos(a) * sqrt(1.0 - up * up), up, sin(a) * sqrt(1.0 - up * up))
		var rr := r * rng.randf_range(0.36, 0.5)
		_blob(m, c + d * Vector3(r, r * 0.72, r) * 0.82, Vector3(rr, rr * 0.8, rr), _c(hi.lerp(lo, rng.randf() * 0.25), 0.0), _c(lo.lerp(hi, 0.3), 0.0), sway, 6, 4, 0.26)

func _two_surface(trunk: Model.Mech, crown: Model.Mech, crown_mat: String) -> ArrayMesh:
	var out := ArrayMesh.new()
	trunk.surface(out, Vector3.ZERO, _mat("solid"))
	crown.surface(out, Vector3.ZERO, _mat(crown_mat))
	return out

# ---------------------------------------------------------------- mesh library

func _build_meshes() -> void:
	_meshes["fir"] = []
	for i in 4:
		(_meshes["fir"] as Array).append(_fir_mesh(rng.randf_range(15.0, 22.0), false, i % 2 == 1))
	_meshes["fir_far"] = []
	for i in 3:
		(_meshes["fir_far"] as Array).append(_fir_mesh(rng.randf_range(16.0, 23.0), false, i == 1, true))
	_meshes["young"] = []
	for i in 3:
		(_meshes["young"] as Array).append(_fir_mesh(rng.randf_range(2.0, 3.4), true, i == 2))
	_meshes["pine"] = []
	for i in 3:
		(_meshes["pine"] as Array).append(_pine_mesh(rng.randf_range(16.0, 22.0)))
	_meshes["leaf"] = []
	for i in 4:
		(_meshes["leaf"] as Array).append(_broadleaf_mesh(rng.randf_range(9.5, 13.5), i))
	_meshes["birch"] = []
	for i in 3:
		(_meshes["birch"] as Array).append(_birch_mesh(rng.randf_range(8.0, 11.5)))
	_meshes["snag"] = []
	for i in 2:
		(_meshes["snag"] as Array).append(_snag_mesh(rng.randf_range(6.0, 10.0)))
	_meshes["rock"] = []
	for i in 5:
		(_meshes["rock"] as Array).append(_rock_mesh())
	_meshes["log"] = []
	for i in 3:
		(_meshes["log"] as Array).append(_log_mesh(rng.randf_range(4.2, 6.8), rng.randf_range(0.26, 0.4)))
	_meshes["stump"] = [_stump_mesh(0.42, 0.55), _stump_mesh(0.34, 0.85)]
	_meshes["bush"] = [_bush_mesh(false), _bush_mesh(false), _bush_mesh(true)]
	_meshes["fern"] = [_fern_mesh(6, 0.85), _fern_mesh(8, 1.05)]
	_meshes["grass"] = [_grass_mesh(8, 0.34, false), _grass_mesh(9, 0.52, false), _grass_mesh(7, 0.95, true)]
	_meshes["flower"] = [_flower_mesh(Color(0.96, 0.95, 0.9), Color(0.95, 0.78, 0.2)), _flower_mesh(Color(0.95, 0.8, 0.22), Color(0.6, 0.38, 0.1)),
		_flower_mesh(Color(0.55, 0.42, 0.85), Color(0.9, 0.85, 0.5))]
	_meshes["mushroom"] = [_mushroom_mesh(Color(0.72, 0.16, 0.1), true), _mushroom_mesh(Color(0.62, 0.45, 0.28), false)]

func _pick(id: String) -> Mesh:
	var list: Array = _meshes[id]
	return list[rng.randi() % list.size()]

func _fir_mesh(h: float, young: bool, blue: bool, far: bool = false) -> ArrayMesh:
	var tm := Model.Mech.new()
	var cm := Model.Mech.new()
	var bark := Color(0.43, 0.34, 0.27, BARK)
	var r0 := (0.1 + h * 0.021) if not young else 0.05 + h * 0.012
	var spine := _trunk(tm, h, r0, 0.03, bark, 5 if (young or far) else 7, 1.7 if not young else 1.2, 0.012, not (young or far))
	var tiers := 6 if young else (7 if far else 9)
	var base_y := h * (0.12 if young else 0.36) # grown firs have shed their low boughs, so you walk (and see) under them
	var big_r := h * (0.3 if young else 0.17) + (0.0 if young else 0.5)
	var c_in := Color(0.055, 0.13, 0.08) if not blue else Color(0.05, 0.125, 0.105)
	var c_lo := Color(0.11, 0.24, 0.11) if not blue else Color(0.11, 0.24, 0.19)
	var c_hi := Color(0.2, 0.36, 0.14) if not blue else Color(0.2, 0.35, 0.27)
	var step := (h * 0.94 - base_y) / float(tiers)
	for i in tiers:
		var t := float(i) / float(tiers)
		var y := lerpf(base_y, h * 0.94, pow(t, 0.94))
		var r := big_r * pow(1.0 - t, 0.82) * rng.randf_range(0.9, 1.08) + (0.12 if young else 0.3)
		var cen := _on_spine(spine, y)
		_fir_tier(cm, cen, r, step * 1.7, r * (0.4 if young else 0.3) + (0.05 if young else 0.2), (7 if young else (8 if far else 10)) - int(t * 3.0), c_in, c_lo.lerp(c_hi, t * t * 0.9 + rng.randf() * 0.1), 0.2 + 0.8 * t)
		# a dark core so the stem does not show between the boughs
		var core_r := r * 0.42
		for k in 5:
			var a0 := TAU * float(k) / 5.0
			var a1 := TAU * float(k + 1) / 5.0
			cm.tri(cen + Vector3(0, step * 1.9, 0), cen + Vector3(cos(a0) * core_r, -0.1, sin(a0) * core_r), cen + Vector3(cos(a1) * core_r, -0.1, sin(a1) * core_r), _c(c_in.darkened(0.25), 0.2 + 0.8 * t), cen)
	var tip: Vector3 = spine[spine.size() - 1]
	cm.cyl(tip + Vector3(0, -step * 0.6, 0), tip + Vector3(0, step * 0.9, 0), step * 0.22, 0.0, _c(c_hi, 1.0), 5, false)
	if not young and not far: # dead twigs under the crown
		for k in 6:
			var y := rng.randf_range(h * 0.07, base_y)
			var a := rng.randf() * TAU
			var p := _on_spine(spine, y)
			var d := Vector3(cos(a), rng.randf_range(-0.25, 0.1), sin(a))
			tm.tube([p, p + d * rng.randf_range(0.5, 1.3), p + d * rng.randf_range(1.4, 2.2) + Vector3(0, -0.25, 0)], [r0 * 0.24, r0 * 0.16, 0.0], Color(0.33, 0.3, 0.27, WOOD), 4)
	return _two_surface(tm, cm, "needle")

func _pine_mesh(h: float) -> ArrayMesh:
	var tm := Model.Mech.new()
	var cm := Model.Mech.new()
	var bark := Color(0.46, 0.29, 0.19, BARK)
	var r0 := 0.2 + h * 0.012
	var spine := _trunk(tm, h * 0.93, r0, 0.07, bark, 7, 1.6, 0.03)
	var c_lo := Color(0.09, 0.2, 0.1)
	var c_hi := Color(0.24, 0.39, 0.15)
	var clumps := 7 + rng.randi() % 3
	for i in clumps:
		var t := float(i) / float(clumps - 1)
		var y := lerpf(h * 0.56, h * 0.9, t) + rng.randf_range(-0.4, 0.4)
		var a := float(i) * 2.4 + rng.randf_range(-0.4, 0.4)
		var p := _on_spine(spine, y)
		var reach := lerpf(3.3, 1.4, t) * rng.randf_range(0.8, 1.15)
		var end := p + Vector3(cos(a) * reach, reach * 0.3 + 0.4, sin(a) * reach)
		tm.tube([p, p.lerp(end, 0.55) + Vector3(0, -0.25, 0), end], [r0 * 0.3, r0 * 0.2, r0 * 0.08], bark, 5)
		var cr := lerpf(2.2, 1.5, t) * rng.randf_range(0.85, 1.15)
		_blob(cm, end + Vector3(0, cr * 0.2, 0), Vector3(cr, cr * 0.52, cr), _c(c_hi, 0.0), _c(c_lo, 0.0), 0.45 + 0.5 * t, 7, 4, 0.3)
	var top: Vector3 = spine[spine.size() - 1]
	_blob(cm, top + Vector3(0, 0.5, 0), Vector3(1.6, 1.1, 1.6), _c(c_hi, 0.0), _c(c_lo, 0.0), 1.0, 7, 4, 0.3)
	for k in 4: # broken limbs lower down
		var y := rng.randf_range(h * 0.22, h * 0.52)
		var a := rng.randf() * TAU
		var p := _on_spine(spine, y)
		var d := Vector3(cos(a), rng.randf_range(-0.15, 0.2), sin(a))
		tm.tube([p, p + d * rng.randf_range(0.6, 1.5)], [r0 * 0.24, r0 * 0.13], Color(0.36, 0.3, 0.26, WOOD), 5)
	return _two_surface(tm, cm, "needle")

func _broadleaf_mesh(h: float, style: int) -> ArrayMesh:
	var tm := Model.Mech.new()
	var cm := Model.Mech.new()
	var bark := Color(0.43, 0.38, 0.31, BARK)
	var r0 := rng.randf_range(0.3, 0.46)
	var th := h * rng.randf_range(0.34, 0.42)
	var spine := _trunk(tm, th, r0, r0 * 0.72, bark, 8, 1.9, 0.04)
	var top: Vector3 = spine[spine.size() - 1]
	var greens: Array = [[Color(0.1, 0.22, 0.08), Color(0.27, 0.42, 0.15)], [Color(0.09, 0.2, 0.09), Color(0.23, 0.39, 0.17)],
		[Color(0.13, 0.23, 0.07), Color(0.36, 0.45, 0.16)], [Color(0.1, 0.21, 0.1), Color(0.26, 0.4, 0.2)]]
	var g: Array = greens[style % greens.size()]
	var limbs := 4 + rng.randi() % 2
	var crown_r := h * 0.36
	for i in limbs:
		var a := TAU * float(i) / float(limbs) + rng.randf_range(-0.35, 0.35)
		var reach := crown_r * rng.randf_range(0.62, 0.92)
		var end := top + Vector3(cos(a) * reach, (h - th) * rng.randf_range(0.3, 0.55), sin(a) * reach)
		var elbow := top.lerp(end, 0.5) + Vector3(0, (h - th) * 0.12, 0)
		tm.tube([top + Vector3(0, -0.3, 0), elbow, end], [r0 * 0.55, r0 * 0.36, r0 * 0.14], bark, 5)
		_leaf_mass(cm, end + Vector3(0, crown_r * 0.12, 0), crown_r * rng.randf_range(0.46, 0.6), g, 0.45 + 0.35 * rng.randf(), 3)
	for k in 2: # the dome on top
		var c := top + Vector3(rng.randf_range(-1.0, 1.0), (h - th) * rng.randf_range(0.6, 0.8), rng.randf_range(-1.0, 1.0))
		_leaf_mass(cm, c, crown_r * rng.randf_range(0.5, 0.64), g, 0.9, 4)
	return _two_surface(tm, cm, "leaf")

func _birch_mesh(h: float) -> ArrayMesh:
	var tm := Model.Mech.new()
	var cm := Model.Mech.new()
	var white := Color(0.87, 0.86, 0.8, WOOD)
	var dark := Color(0.13, 0.12, 0.11, WOOD)
	var r0 := rng.randf_range(0.12, 0.17)
	var spine := _trunk(tm, h * 0.95, r0, 0.03, white, 6, 1.35, 0.05)
	var y := 0.5
	while y < h * 0.8: # the dark bands
		var p := _on_spine(spine, y)
		var r := lerpf(r0, 0.03, pow(y / (h * 0.95), 0.85)) * 1.04
		var bh := rng.randf_range(0.03, 0.09)
		tm.cyl(p, p + Vector3(0, bh, 0), r, r, dark, 6, false)
		if rng.randf() < 0.4:
			var a := rng.randf() * TAU
			tm.ball(p + Vector3(cos(a) * r, bh * 2.0, sin(a) * r), Vector3(r * 0.5, r * 0.9, r * 0.5), dark, 5, 3)
		y += rng.randf_range(0.45, 1.1)
	var c_lo := Color(0.2, 0.34, 0.12)
	var c_hi := Color(0.42, 0.54, 0.2)
	var clumps := 8 + rng.randi() % 3
	for i in clumps:
		var t := float(i) / float(clumps - 1)
		var yy := lerpf(h * 0.45, h * 0.97, t)
		var a := float(i) * 2.4 + rng.randf_range(-0.5, 0.5)
		var p := _on_spine(spine, yy)
		var reach := lerpf(1.7, 0.3, t * t) * rng.randf_range(0.7, 1.15)
		var end := p + Vector3(cos(a) * reach, 0.25, sin(a) * reach)
		if reach > 0.6:
			tm.tube([p, end], [r0 * 0.22, r0 * 0.07], white, 4)
		var cr := lerpf(1.25, 0.8, t) * rng.randf_range(0.8, 1.15)
		_blob(cm, end + Vector3(0, -cr * 0.15, 0), Vector3(cr, cr * 0.85, cr), _c(c_hi, 0.0), _c(c_lo, 0.0), 0.7 + 0.3 * t, 6, 4, 0.3)
	return _two_surface(tm, cm, "leaf")

func _snag_mesh(h: float) -> ArrayMesh:
	var tm := Model.Mech.new()
	var grey := Color(0.44, 0.42, 0.39, WOOD)
	var r0 := rng.randf_range(0.26, 0.38)
	var spine := _trunk(tm, h, r0, r0 * 0.5, grey, 7, 1.7, 0.03)
	var top: Vector3 = spine[spine.size() - 1]
	for k in 4: # splintered crown
		var a := TAU * float(k) / 4.0 + rng.randf()
		tm.cyl(top + Vector3(cos(a), 0, sin(a)) * r0 * 0.28, top + Vector3(cos(a) * r0 * 0.4, rng.randf_range(0.4, 1.1), sin(a) * r0 * 0.4), r0 * 0.24, 0.0, grey, 4, false)
	for k in 5:
		var y := rng.randf_range(h * 0.3, h * 0.92)
		var a := rng.randf() * TAU
		var p := _on_spine(spine, y)
		var d := Vector3(cos(a), rng.randf_range(0.0, 0.5), sin(a))
		var l := rng.randf_range(0.7, 2.2)
		tm.tube([p, p + d * l * 0.6 + Vector3(0, 0.1, 0), p + d * l], [r0 * 0.3, r0 * 0.2, r0 * 0.1], grey, 5)
	var out := ArrayMesh.new()
	tm.surface(out, Vector3.ZERO, _mat("solid"))
	return out

func _rock_mesh() -> ArrayMesh:
	var m := Model.Mech.new()
	var hi := Color(0.5, 0.5, 0.48)
	var lo := Color(0.33, 0.33, 0.34)
	_blob(m, Vector3(0, 0.32, 0), Vector3(1.0, rng.randf_range(0.55, 0.85), rng.randf_range(0.75, 1.0)), _c(hi, ROCK), _c(lo, ROCK), ROCK, 7, 5, 0.34)
	if rng.randf() < 0.6:
		var a := rng.randf() * TAU
		_blob(m, Vector3(cos(a) * 0.7, 0.18, sin(a) * 0.7), Vector3(0.55, 0.4, 0.5), _c(hi, ROCK), _c(lo, ROCK), ROCK, 6, 4, 0.32)
	var out := ArrayMesh.new()
	m.surface(out, Vector3.ZERO, _mat("solid"))
	return out

## A fallen trunk lying along X, resting on the ground.
func _log_mesh(length: float, r: float) -> ArrayMesh:
	var m := Model.Mech.new()
	var bark := Color(0.38, 0.31, 0.25, BARK)
	var cut := Color(0.62, 0.5, 0.34, WOOD)
	var pts: Array = []
	var rr: Array = []
	for i in 7:
		var t := float(i) / 6.0
		pts.append(Vector3((t - 0.5) * length, r * 0.86 + sin(t * 9.0) * 0.02, sin(t * PI) * 0.12))
		rr.append(r * lerpf(1.0, 0.78, t) * rng.randf_range(0.95, 1.05))
	m.tube(pts, rr, bark, 8)
	# pale cut faces with a ring
	for e in [0, 6]:
		var p: Vector3 = pts[e]
		var dx := -0.012 if e == 0 else 0.012
		m.cyl(p, p + Vector3(dx, 0, 0), float(rr[e]) * 0.9, float(rr[e]) * 0.9, cut, 8)
		m.cyl(p + Vector3(dx, 0, 0), p + Vector3(dx * 2.0, 0, 0), float(rr[e]) * 0.45, float(rr[e]) * 0.45, cut.darkened(0.25), 8)
	for k in 3:
		var t := rng.randf_range(0.2, 0.9)
		var p: Vector3 = pts[int(t * 6.0)]
		var a := rng.randf_range(-0.6, PI + 0.6)
		var d := Vector3(rng.randf_range(-0.3, 0.3), sin(a), cos(a)).normalized()
		m.tube([p, p + d * rng.randf_range(0.5, 1.1)], [r * 0.26, r * 0.14], bark, 5)
	var out := ArrayMesh.new()
	m.surface(out, Vector3.ZERO, _mat("solid"))
	return out

func _stump_mesh(r: float, h: float) -> ArrayMesh:
	var m := Model.Mech.new()
	var bark := Color(0.38, 0.31, 0.24, BARK)
	var cut := Color(0.6, 0.48, 0.32, WOOD)
	m.tube([Vector3(0, -0.3, 0), Vector3(0, 0.1, 0), Vector3(0, h * 0.5, 0), Vector3(0, h, 0)], [r * 1.7, r * 1.3, r * 1.03, r], bark, 9)
	m.cyl(Vector3(0, h, 0), Vector3(0, h + 0.015, 0), r * 0.93, r * 0.93, cut, 9)
	m.cyl(Vector3(0, h + 0.015, 0), Vector3(0, h + 0.03, 0), r * 0.55, r * 0.55, cut.darkened(0.18), 9)
	m.cyl(Vector3(0, h + 0.03, 0), Vector3(0, h + 0.04, 0), r * 0.2, r * 0.2, cut.darkened(0.35), 9)
	for k in 5:
		var a := TAU * float(k) / 5.0 + rng.randf() * 0.5
		var d := Vector3(cos(a), 0, sin(a))
		m.tube([d * r * 0.7 + Vector3(0, h * 0.5, 0), d * r * 1.7 + Vector3(0, 0.12, 0), d * r * 3.0 + Vector3(0, -0.2, 0)], [r * 0.4, r * 0.32, r * 0.1], bark, 5)
	var out := ArrayMesh.new()
	m.surface(out, Vector3.ZERO, _mat("solid"))
	return out

func _bush_mesh(berries: bool) -> ArrayMesh:
	var m := Model.Mech.new()
	var lo := Color(0.08, 0.2, 0.07)
	var hi := Color(0.26, 0.44, 0.13) if not berries else Color(0.2, 0.4, 0.16)
	var n := 4 + rng.randi() % 2
	for i in n:
		var a := TAU * float(i) / float(n) + rng.randf() * 0.6
		var d := rng.randf_range(0.25, 0.6) if i > 0 else 0.0
		var r := rng.randf_range(0.42, 0.72)
		var c := Vector3(cos(a) * d, r * 0.75 + rng.randf_range(0.0, 0.3), sin(a) * d)
		_blob(m, c, Vector3(r, r * 0.8, r), _c(hi, 0.0), _c(lo, 0.0), 0.3 + 0.5 * c.y, 6, 4, 0.3)
		if berries:
			for k in 5:
				var b := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.2, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
				m.ball(c + b * r * 0.98, Vector3.ONE * 0.045, Color(0.75, 0.1, 0.12, 0.3 + 0.5 * c.y), 5, 3)
	var out := ArrayMesh.new()
	m.surface(out, Vector3.ZERO, _mat("leaf"))
	return out

func _fern_mesh(fronds: int, size: float) -> ArrayMesh:
	var m := Model.Mech.new()
	var lo := Color(0.1, 0.2, 0.08)
	var hi := Color(0.3, 0.46, 0.16)
	for i in fronds:
		var a := TAU * float(i) / float(fronds) + rng.randf_range(-0.25, 0.25)
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var length := size * rng.randf_range(0.75, 1.1)
		var width := size * 0.2
		var arch := size * rng.randf_range(0.42, 0.62)
		var segs := 4
		var pc := Vector3.ZERO
		var plf := Vector3.ZERO
		var prt := Vector3.ZERO
		var pcol := Color(lo.r, lo.g, lo.b, 0.0)
		for s in segs + 1:
			var t := float(s) / float(segs)
			var c := dir * length * t + Vector3(0, sin(t * PI * 0.62) * arch - t * t * arch * 0.42 + 0.03, 0)
			var w := width * pow(sin(PI * clampf(t * 0.9 + 0.07, 0.0, 1.0)), 0.8) * (1.25 if s % 2 == 1 else 0.85)
			var lf := c - side * w + Vector3(0, -w * 0.3, 0)
			var rt := c + side * w + Vector3(0, -w * 0.3, 0)
			var col := Color(lerpf(lo.r, hi.r, t), lerpf(lo.g, hi.g, t), lerpf(lo.b, hi.b, t), t * t)
			if s > 0:
				_tri_v(m, pc, c, lf, pcol, col, col, Vector3.UP)
				_tri_v(m, pc, lf, plf, pcol, col, pcol, Vector3.UP)
				_tri_v(m, pc, rt, c, pcol, col, col, Vector3.UP)
				_tri_v(m, pc, prt, rt, pcol, pcol, col, Vector3.UP)
			pc = c
			plf = lf
			prt = rt
			pcol = col
	var out := ArrayMesh.new()
	m.surface(out, Vector3.ZERO, _mat("grass"))
	return out

func _grass_mesh(blades: int, height: float, seeds: bool) -> ArrayMesh:
	var m := Model.Mech.new()
	var lo := Color(0.13, 0.22, 0.07)
	var hi := Color(0.33, 0.43, 0.15) if not seeds else Color(0.42, 0.46, 0.2)
	for i in blades:
		var a := rng.randf() * TAU
		var base := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.02, 0.2)
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.05, 0.3) * height
		var side := Vector3(-sin(a + rng.randf_range(-0.8, 0.8)), 0, cos(a)) * (0.022 + height * 0.022)
		var h := height * rng.randf_range(0.6, 1.1)
		var p1 := base + lean * 0.45 + Vector3(0, h * 0.55, 0)
		var p2 := base + lean * 1.3 + Vector3(0, h, 0)
		var c0 := Color(lo.r, lo.g, lo.b, 0.0)
		var c1 := Color(lerpf(lo.r, hi.r, 0.55), lerpf(lo.g, hi.g, 0.55), lerpf(lo.b, hi.b, 0.55), 0.35)
		var c2 := Color(hi.r, hi.g, hi.b, 1.0)
		var nrm := Vector3(cos(a), 0.6, sin(a))
		_tri_v(m, base - side, base + side, p1 + side * 0.7, c0, c0, c1, nrm)
		_tri_v(m, base - side, p1 + side * 0.7, p1 - side * 0.7, c0, c1, c1, nrm)
		_tri_v(m, p1 - side * 0.7, p1 + side * 0.7, p2, c1, c1, c2, nrm)
		if seeds and i % 2 == 0:
			var sc := Color(0.66, 0.56, 0.3, 1.0)
			m.ball(p2 + Vector3(0, 0.05, 0), Vector3(0.022, 0.085, 0.022), sc, 4, 3)
	var out := ArrayMesh.new()
	m.surface(out, Vector3.ZERO, _mat("grass"))
	return out

func _flower_mesh(petal: Color, heart: Color) -> ArrayMesh:
	var m := Model.Mech.new()
	var stem := Color(0.16, 0.34, 0.1)
	for i in 5:
		var a := rng.randf() * TAU
		var base := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.03, 0.3)
		var h := rng.randf_range(0.28, 0.5)
		var top := base + Vector3(rng.randf_range(-0.06, 0.06), h, rng.randf_range(-0.06, 0.06))
		var s0 := Color(stem.r, stem.g, stem.b, 0.0)
		var s1 := Color(stem.r, stem.g, stem.b, 1.0)
		_tri_v(m, base + Vector3(-0.008, 0, 0), base + Vector3(0.008, 0, 0), top, s0, s0, s1, Vector3(0, 0.3, 1))
		_tri_v(m, base + Vector3(0, 0, -0.008), base + Vector3(0, 0, 0.008), top, s0, s0, s1, Vector3(1, 0.3, 0))
		var pc := Color(petal.r, petal.g, petal.b, 1.0)
		var tiltv := Vector3(rng.randf_range(-0.3, 0.3), 1.0, rng.randf_range(-0.3, 0.3)).normalized()
		var bx := tiltv.cross(Vector3.RIGHT).normalized()
		var bz := tiltv.cross(bx)
		for k in 6:
			var p0 := TAU * float(k) / 6.0
			var p1 := TAU * (float(k) + 0.62) / 6.0
			var pm := TAU * (float(k) + 0.31) / 6.0
			_tri_v(m, top, top + (bx * cos(p0) + bz * sin(p0)) * 0.03, top + (bx * cos(pm) + bz * sin(pm)) * 0.075 + tiltv * 0.012, pc, pc, pc, tiltv)
			_tri_v(m, top, top + (bx * cos(pm) + bz * sin(pm)) * 0.075 + tiltv * 0.012, top + (bx * cos(p1) + bz * sin(p1)) * 0.03, pc, pc, pc, tiltv)
		m.ball(top + tiltv * 0.012, Vector3(0.02, 0.012, 0.02), Color(heart.r, heart.g, heart.b, 1.0), 5, 3)
	var out := ArrayMesh.new()
	m.surface(out, Vector3.ZERO, _mat("grass"))
	return out

func _mushroom_mesh(cap: Color, spots: bool) -> ArrayMesh:
	var m := Model.Mech.new()
	var stem := Color(0.9, 0.87, 0.78, 0.0)
	for i in 3:
		var a := TAU * float(i) / 3.0 + rng.randf()
		var base := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.16)
		var h := rng.randf_range(0.08, 0.17)
		var r := h * rng.randf_range(0.5, 0.75)
		m.cyl(base, base + Vector3(0, h, 0), r * 0.3, r * 0.22, stem, 6, false)
		m.ball(base + Vector3(0, h, 0), Vector3(r, r * 0.55, r), Color(cap.r, cap.g, cap.b, 0.0), 8, 4)
		m.cyl(base + Vector3(0, h - r * 0.08, 0), base + Vector3(0, h - r * 0.02, 0), r * 0.92, r * 0.98, Color(0.86, 0.82, 0.7, 0.0), 8)
		if spots:
			for k in 5:
				var sa := rng.randf() * TAU
				var sr := rng.randf_range(0.2, 0.75)
				m.ball(base + Vector3(cos(sa) * r * sr, h + r * 0.55 * sqrt(1.0 - sr * sr) , sin(sa) * r * sr), Vector3.ONE * r * 0.11, Color(0.95, 0.93, 0.88, 0.0), 4, 3)
	var out := ArrayMesh.new()
	m.surface(out, Vector3.ZERO, _mat("still"))
	return out

# ---------------------------------------------------------------- ground and collision

func _build_collision_floor() -> void:
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(half_width * 2.0 + 120.0, 2.0, absf(north_z - south_z) + 120.0)
	_solid(floor_shape, Transform3D(Basis.IDENTITY, Vector3(0, -1.0, (north_z + south_z) * 0.5)))
	var len_z := absf(north_z - south_z) + 8.0
	for sgn: float in [-1.0, 1.0]:
		var wx := BoxShape3D.new()
		wx.size = Vector3(2.0, 14.0, len_z)
		_solid(wx, Transform3D(Basis.IDENTITY, Vector3(sgn * (half_width + 1.0), 7.0, (north_z + south_z) * 0.5)))
	for z: float in [south_z + 1.0, north_z - 1.0]:
		var wz := BoxShape3D.new()
		wz.size = Vector3(half_width * 2.0 + 8.0, 14.0, 2.0)
		_solid(wz, Transform3D(Basis.IDENTITY, Vector3(0, 7.0, z)))

func _masks(x: float, z: float) -> Color:
	var trail := 1.0 - smoothstep(0.9, 2.5, trail_dist(x, z))
	var meadow := 0.0
	for c: Dictionary in clearings:
		var d := Vector2(x, z).distance_to(c["c"])
		var r := float(c["r"])
		if d < r * 1.1:
			var k := 1.0 - smoothstep(r * 0.72, r * 1.08, d)
			meadow = maxf(meadow, k * (1.0 if str(c["kind"]) == "meadow" else 0.3))
	var rock := 0.0
	for kn: Dictionary in knolls:
		var d := Vector2(x, z).distance_to(kn["c"])
		var r := float(kn["r"])
		if d < r:
			rock = maxf(rock, smoothstep(0.12, 0.5, 1.0 - d / r))
	var e := edge(x, z)
	if e > 0.0:
		rock = maxf(rock, smoothstep(0.45, 0.85, e / ridge_width) * 0.75 * smoothstep(0.35, 0.7, _n(x, z, 0.05)))
	var damp := 0.0
	if pond.z > 0.0:
		damp = 1.0 - smoothstep(pond.z * 0.9, pond.z * 1.45, Vector2(x, z).distance_to(Vector2(pond.x, pond.y)))
	return Color(trail, meadow, rock, damp)

func _build_ground() -> void:
	var cell := 2.5
	var per := 12
	var reach := ridge_width + 30.0
	var x0 := -half_width - reach
	var x1 := half_width + reach
	var z0 := north_z - reach
	var z1 := south_z + reach
	var cx_n := int(ceil((x1 - x0) / (cell * per)))
	var cz_n := int(ceil((z1 - z0) / (cell * per)))
	var mat := _mat("ground")
	for cz in cz_n:
		for cx in cx_n:
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var cust := PackedFloat32Array()
			var idx := PackedInt32Array()
			var hs := PackedFloat32Array() # heights with a one-cell skirt, so normals come from neighbours
			var w := per + 3
			hs.resize(w * w)
			for iz in w:
				for ix in w:
					hs[iz * w + ix] = height_at(x0 + (cx * per + ix - 1) * cell, z0 + (cz * per + iz - 1) * cell)
			for iz in per + 1:
				for ix in per + 1:
					var x := x0 + (cx * per + ix) * cell
					var z := z0 + (cz * per + iz) * cell
					var hi := (iz + 1) * w + ix + 1
					verts.append(Vector3(x, hs[hi], z))
					norms.append(Vector3(hs[hi - 1] - hs[hi + 1], 2.0 * cell, hs[hi - w] - hs[hi + w]).normalized())
					var mk := _masks(x, z)
					cust.append(mk.r)
					cust.append(mk.g)
					cust.append(mk.b)
					cust.append(mk.a)
			for iz in per:
				for ix in per:
					var i0 := iz * (per + 1) + ix
					idx.append(i0)
					idx.append(i0 + 1)
					idx.append(i0 + per + 2)
					idx.append(i0)
					idx.append(i0 + per + 2)
					idx.append(i0 + per + 1)
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_NORMAL] = norms
			arr[Mesh.ARRAY_CUSTOM0] = cust
			arr[Mesh.ARRAY_INDEX] = idx
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
			var mi := MeshInstance3D.new()
			mi.mesh = am
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)

# ---------------------------------------------------------------- knolls, den, exit

func _build_knolls() -> void:
	for kn: Dictionary in knolls:
		var c: Vector2 = kn["c"]
		var r := float(kn["r"])
		var h := float(kn["h"])
		var shape := CylinderShape3D.new()
		shape.radius = r * 0.8
		shape.height = h + 8.0
		_solid(shape, Transform3D(Basis.IDENTITY, Vector3(c.x, (h + 8.0) * 0.5 - 1.0, c.y)))
		_obstacle(c.x, c.y, r * 0.82)
		_claim(c.x, c.y, r)
		var den_dir: Vector2 = kn.get("den", Vector2.ZERO)
		var count := int(r * 1.5)
		for i in count: # boulders round the foot and up the sides
			var a := TAU * float(i) / float(count) + rng.randf_range(-0.2, 0.2)
			if den_dir != Vector2.ZERO and absf(angle_difference(a, den_dir.angle())) < 0.5:
				continue
			var d := r * rng.randf_range(0.6, 0.93)
			var s := rng.randf_range(1.3, 2.9)
			var x := c.x + cos(a) * d
			var z := c.y + sin(a) * d
			_put("rock", _pick("rock"), _xf(x, z, s, -1.0, 0.35, s * 0.28, rng.randf_range(0.8, 1.3)), _custom(), 48.0, true)
		for i in 3 + int(r * 0.4): # crags on top
			var a := rng.randf() * TAU
			var d := r * rng.randf_range(0.0, 0.45)
			var s := rng.randf_range(1.4, 3.2)
			_put("rock", _pick("rock"), _xf(c.x + cos(a) * d, c.y + sin(a) * d, s, -1.0, 0.5, s * 0.3, rng.randf_range(1.0, 1.7)), _custom(), 48.0, true)
		for i in 2 + int(r * 0.3): # trees that found a foothold
			var a := rng.randf() * TAU
			var d := r * rng.randf_range(0.15, 0.6)
			var kind := "fir" if rng.randf() < 0.6 else "pine"
			_put(kind, _pick(kind), _xf(c.x + cos(a) * d, c.y + sin(a) * d, rng.randf_range(0.55, 0.85), -1.0, 0.06, 0.4), _custom(), 48.0, true)
		for i in int(r * 1.2):
			var a := rng.randf() * TAU
			var d := r * rng.randf_range(0.3, 0.95)
			_put("fern", _pick("fern"), _xf(c.x + cos(a) * d, c.y + sin(a) * d, rng.randf_range(0.8, 1.3)), _custom(), 40.0, false, undergrowth_distance)
		if den_dir != Vector2.ZERO:
			_build_den(c, r, den_dir.normalized())

## The bear den: a dark mouth in the side of a knoll under a lintel of slabs.
func _build_den(c: Vector2, r: float, dir: Vector2) -> void:
	var mouth := c + dir * r * 0.72
	var y := height_at(mouth.x, mouth.y)
	var fwd := Vector3(dir.x, 0, dir.y)
	var side := Vector3(-dir.y, 0, dir.x)
	var m := Model.Mech.new()
	_blob(m, Vector3.ZERO, Vector3(2.0, 1.9, 1.5), Color(0.012, 0.012, 0.014, 0.0), Color(0.012, 0.012, 0.014, 0.0), 0.0, 8, 5, 0.12)
	var mi := MeshInstance3D.new()
	mi.mesh = m.mesh()
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.012, 0.012, 0.014)
	mi.material_override = dark
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D(Basis(side, Vector3.UP, fwd), Vector3(mouth.x, y * 0.35 + 0.4, mouth.y) - fwd * 0.5)
	root.add_child(mi)
	for i in 9: # the arch of stones round the mouth
		var a := PI * float(i) / 8.0
		var p := Vector3(mouth.x, 0, mouth.y) + side * cos(a) * 2.45 + Vector3(0, sin(a) * 2.5 + 0.2, 0) + fwd * rng.randf_range(0.0, 0.5)
		var s := rng.randf_range(0.85, 1.25) * (1.3 if i == 4 else 1.0)
		var b := Basis(fwd, a - PI * 0.5) * Basis(Vector3.UP, rng.randf() * TAU)
		_put("rock", _pick("rock"), Transform3D(b.scaled(Vector3(s, s * 0.9, s)), p), _custom(), 48.0, true)
	for i in 5: # gnawed scrap by the door
		var p := mouth + dir * rng.randf_range(1.2, 3.2) + Vector2(-dir.y, dir.x) * rng.randf_range(-2.4, 2.4)
		_put("rock", _pick("rock"), _xf(p.x, p.y, rng.randf_range(0.18, 0.4), -1.0, 0.6, 0.05), _custom(), 48.0, true)

## Stone work round the EXIT gate: a pass cut into the ridge, with a black throat behind the frame.
func dress_exit(pos: Vector3) -> void:
	var m := Model.Mech.new()
	m.block(Transform3D(Basis.IDENTITY, Vector3(0, 2.4, -1.6)), Vector3(5.4, 5.6, 2.4), 0.05, Color(0.01, 0.01, 0.012, 0.0))
	var mi := MeshInstance3D.new()
	mi.mesh = m.mesh()
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.01, 0.01, 0.012)
	mi.material_override = dark
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	root.add_child(mi)
	var local := Node3D.new()
	local.position = pos
	root.add_child(local)
	var rocks: Array = _meshes["rock"]
	for side: float in [-1.0, 1.0]:
		for i in 7: # piled pillars each side
			var s := rng.randf_range(1.2, 1.9) * (1.0 - i * 0.06)
			var r := MeshInstance3D.new()
			r.mesh = rocks[rng.randi() % rocks.size()]
			r.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 0.95, s)),
				Vector3(side * (3.3 + rng.randf_range(0.0, 1.1) + (0.6 if i < 2 else 0.0)), 0.1 + i * 0.86, rng.randf_range(-1.2, 0.3)))
			local.add_child(r)
	for i in 6: # the lintel
		var s := rng.randf_range(1.2, 1.7)
		var r := MeshInstance3D.new()
		r.mesh = rocks[rng.randi() % rocks.size()]
		r.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.2, s * 0.7, s)), Vector3(-3.2 + i * 1.28, 5.9 + rng.randf_range(-0.15, 0.3), rng.randf_range(-1.0, -0.2)))
		local.add_child(r)
	for side: float in [-1.0, 1.0]:
		var shape := BoxShape3D.new()
		shape.size = Vector3(3.2, 7.0, 3.0)
		_solid(shape, Transform3D(Basis.IDENTITY, pos + Vector3(side * 4.1, 3.5, -0.6)))
		_obstacle(pos.x + side * 4.1, pos.z - 0.6, 2.2)

# ---------------------------------------------------------------- trees

func _species(x: float, z: float) -> String:
	var near: Variant = clearing_at(x, z, 5.0)
	var roll := rng.randf()
	if near != null:
		if roll < 0.5:
			return "birch"
		return "leaf" if roll < 0.82 else "fir"
	var stand := _n(x + 300.0, z - 120.0, 0.011)
	if stand > 0.55:
		if roll < 0.68:
			return "fir"
		if roll < 0.9:
			return "pine"
		return "snag" if roll < 0.95 else "birch"
	if stand > 0.42:
		if roll < 0.34:
			return "fir"
		if roll < 0.52:
			return "pine"
		if roll < 0.82:
			return "leaf"
		return "birch" if roll < 0.96 else "snag"
	if roll < 0.56:
		return "leaf"
	if roll < 0.8:
		return "birch"
	if roll < 0.92:
		return "fir"
	return "pine" if roll < 0.97 else "snag"

func _build_trees() -> void:
	var spacing := {"fir": 2.1, "pine": 2.3, "leaf": 3.0, "birch": 1.5, "snag": 1.8}
	var trunk := {"fir": 0.5, "pine": 0.48, "leaf": 0.5, "birch": 0.24, "snag": 0.42}
	var placed := 0
	var tries := 0
	while placed < tree_count and tries < tree_count * 14:
		tries += 1
		var x := rng.randf_range(-half_width + 1.5, half_width - 1.5)
		var z := rng.randf_range(north_z + 1.5, south_z - 1.5)
		if _blocked(x, z, 0.9):
			continue
		# thinner where the big-scale noise says so: glades between the stands
		if _n(x - 70.0, z + 40.0, 0.03) < 0.3 and rng.randf() < 0.7:
			continue
		var kind := _species(x, z)
		var sp := float(spacing[kind])
		if _crowded(x, z, sp):
			continue
		var s := rng.randf_range(0.82, 1.2)
		_claim(x, z, sp)
		var tr := float(trunk[kind]) * s
		_obstacle(x, z, tr)
		var shape := CylinderShape3D.new()
		shape.radius = tr
		shape.height = 5.0
		_solid(shape, Transform3D(Basis.IDENTITY, Vector3(x, 2.5, z)))
		_put(kind, _pick(kind), _xf(x, z, s, -1.0, 0.03, 0.0), _custom(), 48.0, true, tree_distance)
		placed += 1
	# young firs and saplings under the canopy
	placed = 0
	tries = 0
	while placed < young_fir_count and tries < young_fir_count * 10:
		tries += 1
		var x := rng.randf_range(-half_width + 1.0, half_width - 1.0)
		var z := rng.randf_range(north_z + 1.0, south_z - 1.0)
		if _blocked(x, z, 0.3) or _crowded(x, z, 0.5):
			continue
		_claim(x, z, 0.7)
		_put("young", _pick("young"), _xf(x, z, rng.randf_range(0.7, 1.25), -1.0, 0.05), _custom(), 48.0, true, undergrowth_distance * 1.6)
		placed += 1

## The wooded ridges all round, and the thicket that marks the edge of the walkable valley.
func _build_border() -> void:
	var placed := 0
	var tries := 0
	while placed < border_tree_count and tries < border_tree_count * 12:
		tries += 1
		var x := rng.randf_range(-half_width - ridge_width - 14.0, half_width + ridge_width + 14.0)
		var z := rng.randf_range(north_z - ridge_width - 14.0, south_z + ridge_width + 14.0)
		var e := edge(x, z)
		if e < 1.2 or _crowded(x, z, 2.1):
			continue
		_claim(x, z, 2.1 + e * 0.02)
		var roll := rng.randf()
		var kind := "fir" if roll < 0.62 else ("pine" if roll < 0.84 else "leaf")
		if kind == "fir" and e > 7.0:
			kind = "fir_far"
		_put(kind, _pick(kind), _xf(x, z, rng.randf_range(0.95, 1.45), -1.0, 0.04, 0.3), _custom(), 64.0, e < 30.0)
		placed += 1
	# the thicket along the line
	var step := 2.3
	var per := [[Vector2(-half_width, south_z), Vector2(half_width, south_z)], [Vector2(half_width, south_z), Vector2(half_width, north_z)],
		[Vector2(half_width, north_z), Vector2(-half_width, north_z)], [Vector2(-half_width, north_z), Vector2(-half_width, south_z)]]
	for seg: Array in per:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var n := int(a.distance_to(b) / step)
		var out := Vector2((b - a).y, -(b - a).x).normalized()
		if edge(a.x + out.x * 2.0 + (b.x - a.x) * 0.5, a.y + out.y * 2.0 + (b.y - a.y) * 0.5) < 0.0:
			out = -out
		for i in n:
			var p := a.lerp(b, (float(i) + rng.randf()) / float(n)) + out * rng.randf_range(0.2, 2.4)
			var skip := false
			for k: Vector3 in keep_out:
				if p.distance_to(Vector2(k.x, k.y)) < k.z:
					skip = true
			if skip:
				continue
			var roll := rng.randf()
			if roll < 0.55:
				_put("bush", _pick("bush"), _xf(p.x, p.y, rng.randf_range(1.2, 2.0)), _custom(), 40.0, true, undergrowth_distance * 1.5)
			elif roll < 0.8:
				_put("young", _pick("young"), _xf(p.x, p.y, rng.randf_range(1.0, 1.7)), _custom(), 48.0, true, undergrowth_distance * 1.6)
			elif roll < 0.92:
				var s := rng.randf_range(0.8, 1.7)
				_put("rock", _pick("rock"), _xf(p.x, p.y, s, -1.0, 0.4, s * 0.25), _custom(), 48.0, true)
			else:
				_put("fern", _pick("fern"), _xf(p.x, p.y, rng.randf_range(1.0, 1.5)), _custom(), 40.0, false, undergrowth_distance)

# ---------------------------------------------------------------- deadwood and rocks

func _build_deadwood() -> void:
	var placed := 0
	var tries := 0
	while placed < log_count and tries < log_count * 20:
		tries += 1
		var x := rng.randf_range(-half_width + 5.0, half_width - 5.0)
		var z := rng.randf_range(north_z + 5.0, south_z - 5.0)
		if _blocked(x, z, 2.6) or _crowded(x, z, 2.4):
			continue
		var yaw := rng.randf() * TAU
		var mesh: Mesh = _pick("log")
		var half := mesh.get_aabb().size.x * 0.5
		var ax := Vector3(cos(yaw), 0, -sin(yaw))
		_claim(x, z, 2.2)
		for k in [-0.7, 0.0, 0.7]:
			_obstacle(x + ax.x * half * float(k), z + ax.z * half * float(k), 0.55)
			_claim(x + ax.x * half * float(k), z + ax.z * half * float(k), 0.9)
		var shape := BoxShape3D.new()
		shape.size = Vector3(half * 2.0, 0.7, 0.66)
		_solid(shape, Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0.35, z)))
		_put("log", mesh, _xf(x, z, 1.0, yaw), _custom(), 48.0, true)
		for k in 3: # mushrooms and ferns keep it company
			var o := ax * rng.randf_range(-half, half) + Vector3(-ax.z, 0, ax.x) * rng.randf_range(0.45, 0.9) * (1.0 if rng.randf() < 0.5 else -1.0)
			if k == 0:
				_put("fern", _pick("fern"), _xf(x + o.x, z + o.z, rng.randf_range(0.8, 1.2)), _custom(), 40.0, false, undergrowth_distance)
			else:
				_put("mushroom", _pick("mushroom"), _xf(x + o.x, z + o.z, rng.randf_range(0.9, 1.7)), _custom(), 40.0, false, undergrowth_distance * 0.7)
		placed += 1
	placed = 0
	tries = 0
	while placed < stump_count and tries < stump_count * 20:
		tries += 1
		var x := rng.randf_range(-half_width + 3.0, half_width - 3.0)
		var z := rng.randf_range(north_z + 3.0, south_z - 3.0)
		if _blocked(x, z, 0.8) or _crowded(x, z, 1.2):
			continue
		_claim(x, z, 1.0)
		_obstacle(x, z, 0.55)
		var shape := CylinderShape3D.new()
		shape.radius = 0.48
		shape.height = 0.9
		_solid(shape, Transform3D(Basis.IDENTITY, Vector3(x, 0.45, z)))
		_put("stump", _pick("stump"), _xf(x, z, rng.randf_range(0.9, 1.25)), _custom(), 48.0, true)
		placed += 1

func _build_rocks() -> void:
	var placed := 0
	var tries := 0
	while placed < boulder_count and tries < boulder_count * 20:
		tries += 1
		var x := rng.randf_range(-half_width + 3.0, half_width - 3.0)
		var z := rng.randf_range(north_z + 3.0, south_z - 3.0)
		var clr: Variant = clearing_at(x, z)
		var rocky: bool = clr != null and str((clr as Dictionary)["kind"]) == "glade"
		if _blocked(x, z, 1.4, rocky) or _crowded(x, z, 1.6):
			continue
		if rocky and Vector2(x, z).distance_to((clr as Dictionary)["c"]) < float((clr as Dictionary)["r"]) * 0.45:
			continue
		if not rocky and _n(x + 55.0, z + 91.0, 0.035) < 0.5:
			continue
		var s := rng.randf_range(0.8, 1.9)
		_claim(x, z, s * 1.1)
		_obstacle(x, z, s * 0.78)
		var shape := CylinderShape3D.new()
		shape.radius = s * 0.74
		shape.height = 2.4
		_solid(shape, Transform3D(Basis.IDENTITY, Vector3(x, 1.2, z)))
		_put("rock", _pick("rock"), _xf(x, z, s, -1.0, 0.3, s * 0.2), _custom(), 48.0, true)
		placed += 1
	for i in stone_count:
		var x := rng.randf_range(-half_width, half_width)
		var z := rng.randf_range(north_z, south_z)
		if trail_dist(x, z) < 0.9 or edge(x, z) > -0.5:
			continue
		var s := rng.randf_range(0.1, 0.3)
		_put("rock", _pick("rock"), _xf(x, z, s, -1.0, 0.8, s * 0.3), _custom(), 40.0, false, undergrowth_distance)
	for t: PackedVector2Array in trails: # cairns where the trails start and end
		for e in [0, t.size() - 1]:
			var p := t[e] + Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized() * 2.6
			if _crowded(p.x, p.y, 0.5) or edge(p.x, p.y) > -2.0:
				continue
			_claim(p.x, p.y, 0.8)
			for k in 5:
				var s := lerpf(0.44, 0.16, float(k) / 4.0)
				_put("rock", _pick("rock"), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 0.6, s)), Vector3(p.x, 0.06 + k * 0.19, p.y)), _custom(), 48.0, true)

# ---------------------------------------------------------------- undergrowth

func _build_undergrowth() -> void:
	var far := undergrowth_distance
	# grass in the clearings: thick in meadows, thinner in forest glades
	for c: Dictionary in clearings:
		var cc: Vector2 = c["c"]
		var r := float(c["r"])
		var kind := str(c["kind"])
		var n := int(PI * r * r * (1.25 if kind == "meadow" else 0.5))
		for i in n:
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * r * 1.08
			var x := cc.x + cos(a) * d
			var z := cc.y + sin(a) * d
			if trail_dist(x, z) < 1.0 or edge(x, z) > -0.4 or (pond.z > 0.0 and Vector2(x, z).distance_to(Vector2(pond.x, pond.y)) < pond.z):
				continue
			var list: Array = _meshes["grass"]
			var tall := rng.randf() < (0.16 if kind == "meadow" else 0.06)
			_put("grass", list[2] if tall else list[rng.randi() % 2], _xf(x, z, rng.randf_range(0.8, 1.5)), _custom(), 40.0, false, far)
		if kind == "meadow":
			for i in int(flower_count * r * r / 600.0):
				var a := rng.randf() * TAU
				var d := sqrt(rng.randf()) * r * 0.95
				var x := cc.x + cos(a) * d
				var z := cc.y + sin(a) * d
				if trail_dist(x, z) < 1.0:
					continue
				# flowers grow in drifts of one colour
				var list: Array = _meshes["flower"]
				var which := int(_n(x, z, 0.12) * 2.99)
				_put("flower", list[which], _xf(x, z, rng.randf_range(0.9, 1.4)), _custom(), 40.0, false, far * 0.8)
		if kind == "fern":
			for i in int(PI * r * r * 0.45):
				var a := rng.randf() * TAU
				var d := sqrt(rng.randf()) * r
				var x := cc.x + cos(a) * d
				var z := cc.y + sin(a) * d
				if trail_dist(x, z) < 1.2:
					continue
				_put("fern", _pick("fern"), _xf(x, z, rng.randf_range(0.9, 1.6)), _custom(), 40.0, false, far)
	# grass along the trail edges
	for s: Array in _segs:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var n := int(a.distance_to(b) / 0.55)
		var side := Vector2((b - a).y, -(b - a).x).normalized()
		for i in n:
			var p := a.lerp(b, rng.randf()) + side * rng.randf_range(1.5, 2.9) * (1.0 if rng.randf() < 0.5 else -1.0)
			if edge(p.x, p.y) > -0.4 or trail_dist(p.x, p.y) < 1.2:
				continue
			var list: Array = _meshes["grass"]
			_put("grass", list[rng.randi() % 2], _xf(p.x, p.y, rng.randf_range(0.8, 1.4)), _custom(), 40.0, false, far)
	# tufts, ferns and bushes over the forest floor, in patches
	for i in grass_count:
		var x := rng.randf_range(-half_width, half_width)
		var z := rng.randf_range(north_z, south_z)
		if _n(x + 11.0, z - 37.0, 0.06) < 0.42 or trail_dist(x, z) < 1.3:
			continue
		var list: Array = _meshes["grass"]
		_put("grass", list[rng.randi() % 2], _xf(x, z, rng.randf_range(0.7, 1.3)), _custom(), 40.0, false, far)
	var placed := 0
	var tries := 0
	while placed < fern_count and tries < fern_count * 6:
		tries += 1
		var x := rng.randf_range(-half_width, half_width)
		var z := rng.randf_range(north_z, south_z)
		if _n(x - 90.0, z + 17.0, 0.045) < 0.48 or trail_dist(x, z) < 1.4 or clearing_at(x, z, -2.0) != null:
			continue
		_put("fern", _pick("fern"), _xf(x, z, rng.randf_range(0.8, 1.5)), _custom(), 40.0, false, far)
		placed += 1
	placed = 0
	tries = 0
	while placed < bush_count and tries < bush_count * 10:
		tries += 1
		var x := rng.randf_range(-half_width + 1.0, half_width - 1.0)
		var z := rng.randf_range(north_z + 1.0, south_z - 1.0)
		if _blocked(x, z, 0.6) or _crowded(x, z, 0.4):
			continue
		_claim(x, z, 0.9)
		_put("bush", _pick("bush"), _xf(x, z, rng.randf_range(0.9, 1.6)), _custom(), 40.0, true, far * 1.5)
		placed += 1
	for i in mushroom_count:
		var x := rng.randf_range(-half_width, half_width)
		var z := rng.randf_range(north_z, south_z)
		if trail_dist(x, z) < 1.2 or clearing_at(x, z) != null:
			continue
		_put("mushroom", _pick("mushroom"), _xf(x, z, rng.randf_range(0.9, 1.8)), _custom(), 40.0, false, far * 0.7)

# ---------------------------------------------------------------- pond and light

func _build_pond() -> void:
	if pond.z <= 0.0:
		return
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	norms.append(Vector3.UP)
	uvs.append(Vector2(1, 0))
	var n := 28
	for ring in 2:
		for i in n:
			var a := TAU * float(i) / float(n)
			var r := pond.z * (0.8 if ring == 0 else 1.0) * (0.9 + 0.16 * _n(cos(a) * 9.0, sin(a) * 9.0, 0.2))
			verts.append(Vector3(cos(a) * r, 0, sin(a) * r))
			norms.append(Vector3.UP)
			uvs.append(Vector2(1.0 if ring == 0 else 0.0, 0))
	for i in n:
		var j := (i + 1) % n
		idx.append_array(PackedInt32Array([0, 1 + j, 1 + i, 1 + i, 1 + j, 1 + n + j, 1 + i, 1 + n + j, 1 + n + i]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = _mat("water")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(pond.x, 0.045, pond.y)
	root.add_child(mi)
	var reeds: Array = _meshes["grass"]
	for i in 70: # reeds and stones round the rim
		var a := rng.randf() * TAU
		var d := pond.z * rng.randf_range(0.86, 1.25)
		var x := pond.x + cos(a) * d
		var z := pond.y + sin(a) * d
		if i % 5 == 0:
			var s := rng.randf_range(0.25, 0.7)
			_put("rock", _pick("rock"), _xf(x, z, s, -1.0, 0.5, s * 0.3), _custom(), 48.0, true)
		else:
			_put("grass", reeds[2], _xf(x, z, rng.randf_range(1.1, 1.9)), _custom(), 40.0, false, undergrowth_distance)

func _build_shafts() -> void:
	var spots: Array = []
	for c: Dictionary in clearings:
		var cc: Vector2 = c["c"]
		var r := float(c["r"])
		spots.append(Vector3(cc.x + rng.randf_range(-0.4, 0.4) * r, 0, cc.y + rng.randf_range(-0.4, 0.4) * r))
		if r > 11.0:
			spots.append(Vector3(cc.x + rng.randf_range(-0.6, 0.6) * r, 0, cc.y + rng.randf_range(-0.6, 0.6) * r))
	while spots.size() < shaft_count:
		var x := rng.randf_range(-half_width + 8.0, half_width - 8.0)
		var z := rng.randf_range(north_z + 8.0, south_z - 8.0)
		if trail_dist(x, z) < 4.0:
			spots.append(Vector3(x, 0, z))
	var l := sun_dir.normalized()
	var w1 := l.cross(Vector3.UP).normalized()
	var w2 := l.cross(w1).normalized()
	var mat := _mat("shaft")
	for i in mini(spots.size(), shaft_count):
		var ground: Vector3 = spots[i]
		var length := rng.randf_range(20.0, 27.0)
		var width := rng.randf_range(2.6, 4.6)
		var top := ground - l * length
		for axis: Vector3 in [w1, w2]:
			var verts := PackedVector3Array([top - axis * width * 0.5, top + axis * width * 0.5, ground + axis * width * 0.75, ground - axis * width * 0.75])
			var nn := axis.cross(l).normalized()
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([nn, nn, nn, nn])
			arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
			arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var mi := MeshInstance3D.new()
			mi.mesh = am
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
