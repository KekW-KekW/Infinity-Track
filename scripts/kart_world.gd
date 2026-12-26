extends RefCounted
## Builds the circuit of the Go-Kart car around a kart_track.gd lap: road, curbs, verges and gravel, barriers and fences, tunnel, gantry,
## arches, footbridge, grandstands with a crowd, pits, paddock, floodlights, trees, hills, fair and sky. kart_car_1.gd calls build() once,
## then animate() every frame and set_start_lamps() / set_tower() during the race.

const Kit := preload("res://scripts/lost_city_meshes.gd")
const Props := preload("res://scripts/kart_props.gd")
const Mats := preload("res://scripts/kart_materials.gd")
const Track := preload("res://scripts/kart_track.gd")

const EDGE := 8.6            # half width of the asphalt, painted run-off included
const WALL_D := 8.95         # where the barriers stand
const TUNNEL := Vector2(484.0, 544.0)
const PIT_X := 52.4          # garage fronts
const PIT_Z := 4.0
const PIT_BAYS := 9
const LANE_Z := Vector2(-44.0, 41.0)
const EXIT_POS := Vector3(56.1, 0.0, -37.0)
const FOOT_SPOT := Vector3(57.2, 0.05, 9.0)
const PADDOCK := Rect2(10.0, -56.0, 52.0, 116.0)
const TREES := ["Tree_1", "Tree_3", "Tree_6", "Tree_8", "Pine_1", "Pine_3", "Pine_5"]
const SPONSORS := [
	["INFINITY TRAIN", Color(0.03, 0.10, 0.22), Color(0.35, 0.95, 1.0)], ["OVER CHARGE", Color(0.75, 0.10, 0.05), Color(1.0, 0.95, 0.85)],
	["DATA CHIPS", Color(0.03, 0.30, 0.34), Color(0.85, 1.0, 0.95)], ["LASER LIGHT", Color(0.30, 0.05, 0.28), Color(1.0, 0.55, 0.85)],
	["NOMAD MOTORS", Color(0.95, 0.62, 0.05), Color(0.07, 0.05, 0.04)], ["TURBO LINE", Color(0.10, 0.12, 0.15), Color(1.0, 0.45, 0.15)],
]

var track: Track
var root: Node3D
var font: Font
var mats: Dictionary
var rng := RandomNumberGenerator.new()
var tri_total := 0
var lamps: Array[StandardMaterial3D] = []
var tower_rows: Array = []     # [[Label3D, ...] per face]
var wheel: Node3D
var cabins: Array[Node3D] = []
var blimp: Node3D
var crowd_mat: ShaderMaterial
var _noise := FastNoiseLite.new()
var _coarse: Array[Vector3] = [] # x, z, road height every 8 m

func _init(t: Track, parent: Node3D, f: Font) -> void:
	track = t
	root = parent
	font = f
	mats = Mats.all()
	rng.seed = 77
	_noise.seed = 5
	_noise.frequency = 0.008
	for k in int(track.length / 8.0):
		var p := track.point(k * 8.0, 0.0)
		_coarse.append(Vector3(p.x, p.z, p.y))

func build() -> void:
	_road()
	_curbs()
	_verges()
	_terrain()
	_tunnel()
	_barriers()
	_fences()
	_trackside()
	_gantry()
	_stands()
	_pits()
	_paddock()
	_floodlights()
	_trees()
	_tufts()
	_fair()

# ---------------------------------------------------------------- helpers

func _mesh(m: Mesh, nm: String, xf: Transform3D = Transform3D.IDENTITY, shadow: bool = true, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else root).add_child(mi)
	return mi

func _kit(seed_v: int) -> Props:
	return Props.new(Kit.new(seed_v))

func _done(p: Props, nm: String, shadow: bool = true, xf: Transform3D = Transform3D.IDENTITY) -> MeshInstance3D:
	tri_total += p.m.tri_count()
	return _mesh(p.m.commit("main", mats), nm, xf, shadow)

func _multi(mesh: Mesh, xfs: Array[Transform3D], nm: String, shadow: bool = true, colors: PackedColorArray = PackedColorArray(), custom: PackedColorArray = PackedColorArray()) -> MultiMeshInstance3D:
	if xfs.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.use_custom_data = not custom.is_empty()
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, custom[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi

## Splits a long MultiMesh into bunches of neighbours, so whatever is behind the camera is skipped.
func _multi_split(mesh: Mesh, xfs: Array[Transform3D], nm: String, bunch: int, shadow: bool = true, reach: float = 0.0) -> void:
	var k := 0
	while k < xfs.size():
		var mi := _multi(mesh, xfs.slice(k, k + bunch), "%s_%d" % [nm, k / bunch], shadow)
		if reach > 0.0:
			mi.visibility_range_end = reach
		k += bunch

func _text(parent: Node3D, txt: String, xf: Transform3D, size: float, color: Color, outline: Color = Color(0, 0, 0, 0), max_w: float = 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	if font != null:
		l.font = font
	l.font_size = 128
	l.pixel_size = size / 128.0
	if max_w > 0.0 and font != null:
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 128).x * l.pixel_size
		if w > max_w:
			l.pixel_size *= max_w / w
	l.modulate = color
	l.outline_modulate = outline
	l.outline_size = 14 if outline.a > 0.0 else 0
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.transform = xf
	parent.add_child(l)
	return l

func _solid(body: StaticBody3D, xf: Transform3D, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = xf
	body.add_child(cs)

## The stretch of the main straight that has the pit lane beside it.
func _by_pits(s: float) -> bool:
	var u := fposmod(s + 120.0, track.length) - 120.0
	return u > -50.0 and u < 66.0

func _in(s: float, a: float, b: float) -> bool:
	var u := fposmod(s - a, track.length)
	return u <= b - a

# ---------------------------------------------------------------- ground

func _road() -> void:
	var cols := [EDGE, 4.3, 0.0, -4.3, -EDGE]
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var u := PackedVector2Array()
	var u2 := PackedVector2Array()
	var tg := PackedFloat32Array()
	var ix := PackedInt32Array()
	var rows := track.n + 1
	for i in rows:
		var s := i * track.ds
		var fr := track.frame(s, 0.0)
		for d: float in cols:
			v.append(track.point(s, d))
			nn.append(fr.basis.y)
			u.append(Vector2(d, s))
			u2.append(Vector2(track.line_at(s), track.braking[i % track.n]))
			tg.append_array([-fr.basis.x.x, -fr.basis.x.y, -fr.basis.x.z, 1.0])
	for i in rows - 1:
		for j in cols.size() - 1:
			var a := i * cols.size() + j
			var b := a + cols.size()
			ix.append_array([a, b, a + 1, a + 1, b, b + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_TEX_UV2] = u2
	arr[Mesh.ARRAY_TANGENT] = tg
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := mats["road"] as ShaderMaterial
	mat.set_shader_parameter("lap", track.length)
	mat.set_shader_parameter("half_w", track.half)
	m.surface_set_material(0, mat)
	_mesh(m, "Road", Transform3D.IDENTITY, false)

func curb_spans() -> Array:
	var out: Array = [] # [s0, s1, side, colour pair]
	for k in track.turns.size():
		var t: Dictionary = track.turns[k]
		var c := 1 if k == 3 or k == 4 else 0
		out.append([float(t.s0) - 3.0, float(t.s1) + 5.0, float(t.side), c])
		out.append([float(t.s1) - 2.0, float(t.s1) + 20.0, -float(t.side), c])
		out.append([float(t.s0) - 20.0, float(t.s0) + 2.0, -float(t.side), c])
	return out

## Rumble strips: blocks that climb towards the next one, so they bite the tyres and catch the light.
func _curbs() -> void:
	var p := _kit(3)
	var m := p.m
	var prof := [Vector2(6.75, 0.004), Vector2(6.95, 0.045), Vector2(7.65, 0.085), Vector2(7.98, 0.07), Vector2(8.06, 0.0)]
	for span: Array in curb_spans():
		var l: float = span[1] - span[0]
		var cnt := int(round(l / 1.25))
		var side: float = span[2]
		var pair: Array = [[Color(0.80, 0.07, 0.05), Color(0.86, 0.85, 0.82)], [Color(0.05, 0.22, 0.62), Color(0.92, 0.72, 0.10)]][span[3]]
		for b in cnt:
			m.use("curb", pair[b % 2])
			var sa := float(span[0]) + l * b / cnt
			var sb := float(span[0]) + l * (b + 1) / cnt
			var fade := minf(minf(b, cnt - 1 - b) / 3.0 + 0.35, 1.0)
			for j in prof.size() - 1:
				var q: Vector2 = prof[j]
				var r: Vector2 = prof[j + 1]
				var a0 := track.point(sa, side * q.x, q.y * 0.72 * fade)
				var a1 := track.point(sa, side * r.x, r.y * 0.72 * fade)
				var b0 := track.point(sb, side * q.x, q.y * fade)
				var b1 := track.point(sb, side * r.x, r.y * fade)
				if side > 0.0:
					m.quad(a0, b0, b1, a1)
				else:
					m.quad(a1, b1, b0, a0)
			# the step down to the next block
			for j in prof.size() - 1:
				var q: Vector2 = prof[j]
				var r: Vector2 = prof[j + 1]
				var hi0 := track.point(sb, side * q.x, q.y * fade)
				var hi1 := track.point(sb, side * r.x, r.y * fade)
				var lo0 := track.point(sb, side * q.x, q.y * 0.72 * fade - 0.004)
				var lo1 := track.point(sb, side * r.x, r.y * 0.72 * fade - 0.004)
				if side > 0.0:
					m.quad(lo1, lo0, hi0, hi1)
				else:
					m.quad(lo0, lo1, hi1, hi0)
	_done(p, "Curbs", false)

## Height of the open ground at a spot (away from the road this is what you see; under the road it is pushed down by _terrain()).
func ground_y(x: float, z: float) -> float:
	var sw := 0.0
	var sh := 0.0
	var near := INF
	for c in _coarse:
		var dx := c.x - x
		var dz := c.y - z
		var q := dx * dx + dz * dz + 4.0
		near = minf(near, q)
		var w := 1.0 / (q * q)
		sw += w
		sh += c.z * w
	near = sqrt(near)
	var h := sh / sw - 0.25
	var far := smoothstep(26.0, 90.0, near)
	h = lerpf(h, 0.6 + _noise.get_noise_2d(x, z) * 5.0, far)
	# The paddock is dead level.
	var ox := maxf(maxf(PADDOCK.position.x - x, x - PADDOCK.end.x), 0.0)
	var oz := maxf(maxf(PADDOCK.position.y - z, z - PADDOCK.end.y), 0.0)
	h = lerpf(-0.06, h, smoothstep(0.0, 14.0, sqrt(ox * ox + oz * oz)))
	# Hills all round, far enough to stay off the circuit.
	var r := Vector2(x * 1.05, z * 0.82).length()
	var hill := smoothstep(135.0, 420.0, r)
	h += hill * (46.0 + 46.0 * _noise.get_noise_2d(x * 1.2 + 300.0, z * 1.2) + 18.0 * _noise.get_noise_2d(x * 4.0, z * 4.0 + 90.0))
	return h

func _verge_width(s: float, side: float) -> float:
	if side > 0.0 and _by_pits(s):
		return 0.5
	var k := track.curvature(s) * side
	return minf(17.0, 0.66 / maxf(k, 0.001) - EDGE)

func _verges() -> void:
	for side: float in [1.0, -1.0]:
		var v := PackedVector3Array()
		var u := PackedVector2Array()
		var c := PackedColorArray()
		var ix := PackedInt32Array()
		var steps := track.n / 2
		var fr := [0.0, 0.05, 0.16, 0.34, 0.58, 0.8, 1.0]
		var w := fr.size()
		for i in steps + 1:
			var s := track.length * i / steps
			var wid := _verge_width(s, side)
			var edge := track.height(s, side * EDGE)
			# Gravel on the outside of the fast corners.
			var trap := 0.0
			for t: Dictionary in track.turns:
				if float(t.side) != side:
					var mid := (float(t.s0) + float(t.s1)) * 0.5 + 6.0
					var hl := (float(t.s1) - float(t.s0)) * 0.5 + 8.0
					trap = maxf(trap, 1.0 - smoothstep(hl - 7.0, hl, absf(s - mid)))
			for j in w:
				var o: float = fr[j] * wid
				var p := track.point(s, side * (EDGE + o))
				var g := ground_y(p.x, p.z)
				var y := lerpf(edge - 0.03 - o * 0.02, g, smoothstep(0.1, 1.0, fr[j]))
				if j == w - 1:
					y = g - (0.12 if wid > 4.0 else 0.35)
				v.append(Vector3(p.x, y, p.z))
				u.append(Vector2(o, s))
				c.append(Color(trap * (1.0 - smoothstep(0.62, 0.9, fr[j])) * smoothstep(-0.02, 0.05, fr[j]), 1.0, 1.0 if wid < 4.0 else 0.0, 0.72 if j == 0 else 1.0))
		for i in steps:
			var ms := track.length * (i + 0.5) / steps
			if ms > TUNNEL.x + 1.0 and ms < TUNNEL.y - 1.0:
				continue
			for j in w - 1:
				var a := i * w + j
				var b := a + w
				if side > 0.0:
					ix.append_array([a, a + 1, b, a + 1, b + 1, b])
				else:
					ix.append_array([a, b, a + 1, a + 1, b, b + 1])
		_surface(v, u, c, ix, "Verge", true)

func _surface(v: PackedVector3Array, u: PackedVector2Array, c: PackedColorArray, ix: PackedInt32Array, nm: String, up: bool) -> void:
	var nn := PackedVector3Array()
	nn.resize(v.size())
	for k in range(0, ix.size(), 3):
		var q := (v[ix[k + 2]] - v[ix[k]]).cross(v[ix[k + 1]] - v[ix[k]])
		for e in 3:
			nn[ix[k + e]] += q
	for k in nn.size():
		nn[k] = nn[k].normalized() if nn[k].length_squared() > 0.0 else Vector3.UP
		if up and nn[k].y < 0.0:
			nn[k] = -nn[k]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, mats["ground"])
	_mesh(m, nm, Transform3D.IDENTITY, false)

static func _axis(near: float, step: float, far: float) -> PackedFloat32Array:
	var half := PackedFloat32Array()
	var x := 0.0
	while x < near:
		half.append(x)
		x += step
	while x < far:
		half.append(x)
		step *= 1.22
		x += step
	half.append(far)
	var out := PackedFloat32Array()
	for k in range(half.size() - 1, 0, -1):
		out.append(-half[k])
	out.append_array(half)
	return out

func _terrain() -> void:
	var xs := _axis(130.0, 5.0, 900.0)
	var zs := _axis(170.0, 5.0, 900.0)
	var v := PackedVector3Array()
	var u := PackedVector2Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	for z in zs:
		for x in xs:
			var y := ground_y(x, z)
			var near := INF
			for q in _coarse:
				near = minf(near, (q.x - x) * (q.x - x) + (q.y - z) * (q.y - z))
			if near < 900.0: # tuck it under the road and its verges
				var l := track.locate(Vector2(x, z))
				var side := 1.0 if l.y > 0.0 else -1.0
				var keep := EDGE + _verge_width(l.x, side)
				if l.x > TUNNEL.x - 4.0 and l.x < TUNNEL.y + 4.0:
					keep = 24.0
				y -= 2.6 * (1.0 - smoothstep(keep - 5.5, keep - 1.5, absf(l.y)))
			v.append(Vector3(x, y, z))
			u.append(Vector2(x, z))
			var pad := 1.0 if PADDOCK.grow(-2.0).has_point(Vector2(x, z)) and x > 16.0 else 0.0
			c.append(Color(0.0, 0.0, pad, 1.0))
	var w := xs.size()
	for i in zs.size() - 1:
		for j in w - 1:
			var a := i * w + j
			ix.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
	_surface(v, u, c, ix, "Ground", true)

# ---------------------------------------------------------------- tunnel

func _arch(k: int, kk: int, grow: float = 0.0) -> Vector2:
	var t := float(k) / kk
	var a := PI * t
	return Vector2(cos(a) * 1.0, 0.0) * 0.0 + Vector2(signf(cos(a)) * pow(absf(cos(a)), 0.55) * (9.15 + grow), pow(maxf(sin(a), 0.0), 0.62) * (6.9 + grow))

func _mound_y(s: float, d: float) -> float:
	var top := track.height(s, 0.0) + 8.3
	var p := track.point(s, d)
	return lerpf(top, ground_y(p.x, p.z) - 0.2, smoothstep(10.5, 25.0, absf(d)))

func _tunnel() -> void:
	var p := _kit(9)
	var m := p.m
	var s0 := TUNNEL.x
	var s1 := TUNNEL.y
	var nu := 30
	var nv := 18
	var pts := PackedVector3Array()
	for i in nu + 1:
		var s := lerpf(s0, s1, float(i) / nu)
		for k in nv + 1:
			var a := _arch(k, nv)
			pts.append(track.point(s, a.x) * Vector3(1, 0, 1) + Vector3(0, track.height(s, clampf(a.x, -EDGE, EDGE)) + a.y - 0.05, 0))
	# Glazed panels up to head height with a painted line, bare concrete over them.
	for part: Array in [[0, 3, "panel", Color(0.74, 0.77, 0.80, 0.25)], [3, 4, "panel", Color(0.06, 0.34, 0.50, 0.2)], [4, 14, "concrete", Color(1.25, 1.22, 1.2, 0.2)], [14, 15, "panel", Color(0.70, 0.10, 0.08, 0.2)], [15, 18, "panel", Color(0.74, 0.77, 0.80, 0.25)]]:
		var cut := PackedVector3Array()
		for i in nu + 1:
			for k in range(part[0], int(part[1]) + 1):
				cut.append(pts[i * (nv + 1) + k])
		m.use(part[2], part[3])
		m.patch(cut, nu, int(part[1]) - int(part[0]))
		m.patch(cut, nu, int(part[1]) - int(part[0]), Vector2.ONE, true)
	# Ribs, light lines and lamps.
	for i in 9:
		var s := lerpf(s0 + 1.0, s1 - 1.0, i / 8.0)
		var rib := PackedVector3Array()
		for k in nv + 1:
			var a := _arch(k, nv, -0.12)
			rib.append(track.point(s, a.x) * Vector3(1, 0, 1) + Vector3(0, track.height(s, a.x) + a.y, 0))
		m.use("steel", Props.STEEL)
		m.tube(rib, 0.2, -1.0, 6)
		if i < 8:
			var ring := PackedVector3Array()
			for k in range(3, nv - 2):
				var a := _arch(k, nv, -0.22)
				ring.append(track.point(s + 3.6, a.x) * Vector3(1, 0, 1) + Vector3(0, track.height(s + 3.6, a.x) + a.y, 0))
			m.use("neon", Props.CYAN if i % 2 == 0 else Props.PINK)
			m.tube(ring, 0.07, -1.0, 6)
	for sd: float in [-1.0, 1.0]:
		for lv: float in [1.25, 4.6]:
			var run := PackedVector3Array()
			for i in nu + 1:
				var s := lerpf(s0 + 0.4, s1 - 0.4, float(i) / nu)
				run.append(track.point(s, sd * (8.98 if lv < 2.0 else 8.35)) * Vector3(1, 0, 1) + Vector3(0, track.height(s, sd * 8.6) + lv, 0))
			m.use("neon", Props.AMBER if lv < 2.0 else Props.WARM)
			m.tube(run, 0.05, -1.0, 5)
	for i in 10:
		var s := lerpf(s0 + 3.0, s1 - 3.0, i / 9.0)
		m.push(track.upright(s, 0.0, 6.55))
		m.use("panel", Props.DARK)
		m.box(Vector3(0, 0.1, 0), Vector3(1.5, 0.2, 0.5), 0.04)
		m.use("lamp", Props.WARM)
		m.box(Vector3(0, -0.02, 0), Vector3(1.3, 0.03, 0.34))
		m.pop()
	# Portals: a wall around the mouth that also holds the mound back.
	for e in 2:
		var s := s0 if e == 0 else s1
		var out := -1.0 if e == 0 else 1.0
		var cn := 32
		var inner := PackedVector3Array()
		var outer := PackedVector3Array()
		for k in cn + 1:
			var a := _arch(k, cn)
			inner.append(track.point(s + out * 0.6, a.x) * Vector3(1, 0, 1) + Vector3(0, track.height(s, clampf(a.x, -EDGE, EDGE)) + a.y - 0.1, 0))
			var od := cos(PI * k / cn) * 22.0
			var op := track.point(s + out * 0.6, od)
			outer.append(Vector3(op.x, _mound_y(s, od) + 0.9, op.z))
		m.use("concrete", Color(0.96, 0.94, 0.90, 0.55))
		for k in cn:
			if out > 0.0:
				m.quad(inner[k + 1], inner[k], outer[k], outer[k + 1])
			else:
				m.quad(inner[k], inner[k + 1], outer[k + 1], outer[k])
		# coping along the top, hazard blocks round the mouth
		var back := track.upright(s, 0.0).basis.z * -out
		for k in cn:
			m.use("concrete", Color(1, 1, 1, 0.3))
			m.beam(outer[k] + back * 0.2, outer[k + 1] + back * 0.2, 0.9, 0.28, 0.04)
			m.use("panel", Props.YELLOW if k % 2 == 0 else Props.DARK)
			m.beam(inner[k] - back * 0.02, inner[k + 1] - back * 0.02, 0.2, 0.34, 0.03)
		m.use("neon", Props.PINK if e == 0 else Props.CYAN)
		var glow := PackedVector3Array()
		for k in cn + 1:
			var a := _arch(k, cn, 0.45)
			glow.append(track.point(s + out * 0.72, a.x) * Vector3(1, 0, 1) + Vector3(0, track.height(s, clampf(a.x, -EDGE, EDGE)) + a.y, 0))
		m.tube(glow, 0.06, -1.0, 6)
	_done(p, "Tunnel")
	var sign_ := track.upright(s0 - 0.75, 0.0, 7.75)
	_text(root, "INFINITY TUNNEL", sign_, 0.95, Color(1.0, 0.9, 0.7), Color(0.12, 0.05, 0.03))
	var s2 := track.upright(s1 + 0.75, 0.0, 7.75)
	_text(root, "FLAT OUT", s2 * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO), 0.95, Color(0.75, 0.95, 1.0), Color(0.02, 0.06, 0.12))
	# Grass over the top.
	var v := PackedVector3Array()
	var u := PackedVector2Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var ds := PackedFloat32Array()
	for k in 25:
		ds.append(-30.0 + 60.0 * k / 24.0)
	for i in 21:
		var s := lerpf(s0 - 0.2, s1 + 0.2, i / 20.0)
		for d in ds:
			var q := track.point(s, d)
			v.append(Vector3(q.x, _mound_y(s, d) + 0.5 * _noise.get_noise_2d(q.x * 6.0, q.z * 6.0) - (0.8 if absf(d) > 27.0 else 0.0), q.z))
			u.append(Vector2(d, s))
			c.append(Color(0, 0, 0, 1))
	for i in 20:
		for j in 24:
			var a := i * 25 + j
			ix.append_array([a, a + 25, a + 1, a + 1, a + 25, a + 26])
	var rev := PackedInt32Array()
	for k in range(0, ix.size(), 3):
		rev.append_array([ix[k], ix[k + 2], ix[k + 1]])
	_surface(v, u, c, rev, "TunnelMound", true)
	for i in 5:
		var l := OmniLight3D.new()
		l.position = track.point(lerpf(s0 + 6.0, s1 - 6.0, i / 4.0), 0.0, 5.0)
		l.light_color = Color(1.0, 0.90, 0.76)
		l.light_energy = 4.2
		l.omni_range = 15.0
		l.light_specular = 0.6
		root.add_child(l)

# ---------------------------------------------------------------- barriers

func _tyre_span(s: float) -> float: # side (+1 / -1) with tyre walls at s, 0 = none
	for t: Dictionary in track.turns:
		if _in(s, float(t.s0) + 6.0, float(t.s1) + 10.0):
			return -float(t.side)
	return 0.0

func _barriers() -> void:
	var jr: Array[Transform3D] = []
	var jb: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	var ta: Array[Transform3D] = []
	var tb: Array[Transform3D] = []
	var p := _kit(11)
	var m := p.m
	for side: float in [1.0, -1.0]:
		var facing := Transform3D(Basis(Vector3.UP, -PI * 0.5 * side), Vector3.ZERO) # +Z of the prop looks at the road
		var s := 0.0
		var count := int(track.length / 3.0)
		var step := track.length / count
		var run := PackedFloat32Array()
		for k in count + 1:
			s = k * step
			var mid := s + step * 0.5
			var straight := _in(mid, track.length - 72.0, track.length + 88.0)
			var tun := mid > TUNNEL.x - 1.0 and mid < TUNNEL.y + 1.0
			var armco := not straight and not tun and k < count
			if armco:
				if run.is_empty():
					run.append(s)
				run.append(s + step)
				posts.append(track.upright(s, side * (WALL_D + 0.12), -0.12) * facing)
			elif not run.is_empty():
				_armco(m, run, side)
				run = PackedFloat32Array()
			if straight and k < count:
				(jr if k % 2 == 0 else jb).append(track.upright(mid, side * WALL_D, -0.06) * facing)
		if not run.is_empty():
			_armco(m, run, side)
		# Tyre walls stand in front of the rail where karts run wide.
		var q := 0.0
		var i := 0
		while q < track.length:
			if _tyre_span(q) == side:
				(ta if (i / 4) % 2 == 0 else tb).append(track.upright(q, side * (WALL_D - 0.36), -0.04).rotated_local(Vector3.UP, rng.randf() * TAU))
				i += 1
			q += 0.68 * (1.0 + (0.0 if side * track.curvature(q) < 0.0 else 0.2))
	_done(p, "Armco")
	for e: Array in [[jr, Props.RED, "WallRed"], [jb, Props.WHITE, "WallWhite"]]:
		var kp := _kit(12)
		kp.jersey(e[1])
		_multi_split(kp.m.commit("main", mats), e[0], e[2], 14)
	var kq := _kit(13)
	kq.armco_post()
	_multi_split(kq.m.commit("main", mats), posts, "ArmcoPost", 40, false, 140.0)
	for e: Array in [[ta, Color(0.80, 0.80, 0.78), "TyresWhite"], [tb, Color(0.75, 0.08, 0.06), "TyresRed"]]:
		var kp := _kit(14)
		kp.tyre_stack(e[1], 4)
		_multi_split(kp.m.commit("main", mats), e[0], e[2], 30, true, 220.0)

## Two W-beam rails following the road.
func _armco(m: Kit, run: PackedFloat32Array, side: float) -> void:
	var prof := [Vector2(0.0, -0.155), Vector2(0.07, -0.12), Vector2(0.07, -0.055), Vector2(0.0, -0.02), Vector2(0.0, 0.02), Vector2(0.07, 0.055), Vector2(0.07, 0.12), Vector2(0.0, 0.155)]
	for lv: float in [0.40, 0.80]:
		var pts := PackedVector3Array()
		for s in run:
			for q: Vector2 in prof:
				pts.append(track.point(s, side * (WALL_D - q.x), lv + q.y - 0.02))
		m.use("steel", Color(0.60, 0.62, 0.66, 0.7))
		m.patch(pts, run.size() - 1, prof.size() - 1, Vector2.ONE, side < 0.0)
		m.patch(pts, run.size() - 1, prof.size() - 1, Vector2.ONE, side > 0.0)
	# Painted top edge, broken into dashes.
	for k in run.size() - 1:
		if k % 2 == 0:
			m.use("panel", Props.RED)
			m.beam(track.point(run[k], side * (WALL_D - 0.02), 0.965), track.point(run[k + 1], side * (WALL_D - 0.02), 0.965), 0.05, 0.035)

func fence_spans() -> Array:
	var t: Array[Dictionary] = track.turns
	return [[-70.0, 86.0, -1.0], [float(t[2].s0) - 34.0, float(t[2].s1) - 14.0, -1.0], [float(t[0].s0) + 4.0, float(t[0].s0) + 74.0, -1.0]]

func _fences() -> void:
	var posts: Array[Transform3D] = []
	var p := _kit(15)
	var m := p.m
	var prof := [Vector2(0, 0.9), Vector2(0, 3.3), Vector2(0.12, 3.8), Vector2(0.42, 4.15), Vector2(0.85, 4.35)]
	for f: Array in fence_spans():
		var side: float = f[2]
		var facing := Transform3D(Basis(Vector3.UP, -PI * 0.5 * side), Vector3.ZERO)
		var n := int(round((f[1] - f[0]) / 4.0))
		var d0 := WALL_D + 0.62
		for k in n + 1:
			posts.append(track.upright(lerpf(f[0], f[1], float(k) / n), side * d0, -0.1) * facing)
		for k in n:
			var sa := lerpf(f[0], f[1], float(k) / n)
			var sb := lerpf(f[0], f[1], float(k + 1) / n)
			m.use("fence", Color.WHITE)
			var v := 0.0
			for j in prof.size() - 1:
				var q: Vector2 = prof[j]
				var r: Vector2 = prof[j + 1]
				var h := q.distance_to(r)
				m.quad_c(track.point(sa, side * (d0 - q.x), q.y - 0.1), track.point(sb, side * (d0 - q.x), q.y - 0.1), track.point(sb, side * (d0 - r.x), r.y - 0.1), track.point(sa, side * (d0 - r.x), r.y - 0.1),
					Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Vector2(sa, v), Vector2(sb, v), Vector2(sb, v + h), Vector2(sa, v + h))
				v += h
			m.use("steel", Props.GREY)
			for q: Vector2 in [prof[1], prof[4], Vector2(0, 2.1)]:
				m.tube(PackedVector3Array([track.point(sa, side * (d0 - q.x), q.y - 0.1), track.point(sb, side * (d0 - q.x), q.y - 0.1)]), 0.016, -1.0, 4, false)
	_done(p, "CatchFence", false)
	var kp := _kit(16)
	kp.fence_post()
	_multi_split(kp.m.commit("main", mats), posts, "FencePost", 14)

# ---------------------------------------------------------------- beside the road

func _trackside() -> void:
	# Chevron boards around the outside of every bend.
	var left: Array[Transform3D] = []
	var right: Array[Transform3D] = []
	for t: Dictionary in track.turns:
		if float(t.tight) < 0.02:
			continue
		var s := float(t.s0) + 8.0
		while s < float(t.s1) + 2.0:
			if s < TUNNEL.x - 6.0 or s > TUNNEL.y + 6.0:
				var xf := track.upright(s, -float(t.side) * (WALL_D + 1.1), 0.0).rotated_local(Vector3.UP, -float(t.side) * 0.35)
				xf.origin.y -= 0.15
				(left if float(t.side) > 0.0 else right).append(xf)
			s += 9.0
	for e: Array in [[left, -1.0, "ChevronLeft"], [right, 1.0, "ChevronRight"]]:
		var kp := _kit(21)
		kp.m.push(Transform3D(Basis.from_scale(Vector3(e[1], 1, 1)), Vector3.ZERO))
		kp.chevron_board(Color(0.75, 0.24, 0.02))
		kp.m.pop()
		_multi(kp.m.commit("main", mats), e[0], e[2])
	# Distance boards: three, two, one stripe before the hard braking zones.
	var p := _kit(22)
	for k in [0, 1, 2, 5, 6]:
		var t: Dictionary = track.turns[k]
		for b in 3:
			var s := float(t.s0) - 8.0 - (b + 1) * 13.0
			if k == 1 and b == 2:
				continue
			var xf := track.upright(s, -float(t.side) * (WALL_D + 1.0), -0.1)
			if float(t.side) > 0.0 or not _by_pits(s):
				p.m.push(xf)
				p.distance_board(b + 1)
				p.m.pop()
	# Advertising boards.
	var spots := [[104.0, 1.0], [132.0, 1.0], [206.0, 1.0], [222.0, 1.0], [262.0, 1.0], [300.0, 1.0], [336.0, -1.0], [352.0, -1.0], [372.0, 1.0], [400.0, 1.0], [418.0, -1.0], [430.0, -1.0], [452.0, 1.0], [470.0, 1.0],
		[556.0, -1.0], [564.0, 1.0], [592.0, 1.0], [608.0, 1.0], [622.0, 1.0]]
	for k in spots.size():
		var sp: Array = SPONSORS[k % SPONSORS.size()]
		var s: float = spots[k][0]
		var side: float = spots[k][1]
		var xf := track.upright(s, side * (WALL_D + 1.5), -0.2) * Transform3D(Basis(Vector3.UP, -PI * 0.5 * side + side * 0.42), Vector3.ZERO)
		p.m.push(xf)
		var bg: Color = sp[1]
		p.m.use("steel", Props.STEEL)
		for x: float in [-2.6, 0.0, 2.6]:
			p.m.beam(Vector3(x, -0.3, -0.12), Vector3(x, 1.9, -0.12), 0.09, 0.09)
			p.m.beam(Vector3(x, -0.2, -1.0), Vector3(x, 1.5, -0.14), 0.06, 0.06)
		p.m.use("panel", Color(bg.r, bg.g, bg.b, 0.3))
		p.m.box(Vector3(0, 1.2, 0), Vector3(6.0, 1.35, 0.08), 0.02)
		p.m.use("panel", Props.WHITE)
		for y: float in [0.5, 1.9]:
			p.m.box(Vector3(0, y, 0.02), Vector3(6.1, 0.07, 0.1), 0.01)
		p.m.pop()
		_text(root, sp[0], xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.18, 0.055)), 1.02, sp[2], Color(0, 0, 0, 0), 5.5)
	# Cones and spare tyres at the chicane.
	for k in 9:
		var xf := track.upright(404.0 + k * 2.2, WALL_D + 1.4 + (k % 3) * 0.5, -0.2)
		p.m.push(xf)
		p.cone(Vector3.ZERO)
		p.m.pop()
	for s: float in [90.0, 268.0, 366.0, 430.0, 560.0]:
		p.m.push(track.upright(s, (WALL_D + 1.6) * (1.0 if s != 90.0 else -1.0), -0.25))
		for q in 5:
			p.m.at(Vector3(p.m.rf(-1.4, 1.4), 0, p.m.rf(-0.7, 0.7)))
			p.tyre_stack([Props.RED, Props.WHITE, Props.YELLOW][q % 3], p.m.rng.randi_range(1, 3))
			p.m.pop()
		p.m.pop()
	# Sector gates and the footbridge.
	for g: Array in [[208.0, Props.CYAN, Props.BLUE, "SECTOR 2"], [418.0, Props.AMBER, Props.RED, "SECTOR 3"]]:
		var xf := track.upright(g[0], 0.0, 0.0)
		p.m.push(xf)
		p.sector_arch(20.6, g[1], g[2])
		p.m.pop()
		_text(root, g[3], xf * Transform3D(Basis.IDENTITY, Vector3(0, 6.02, 0.66)), 0.92, Color(1, 0.97, 0.9))
	var bx := track.upright(71.0, 0.0, 0.0)
	bx.origin.y = 0.0
	p.m.push(bx)
	p.footbridge(20.8)
	p.m.pop()
	p.m.push(bx)
	p.m.use("panel", Props.RED)
	p.m.box(Vector3(0, 7.1, 1.46), Vector3(13.0, 0.9, 0.08), 0.02)
	p.m.pop()
	_text(root, "RACE CLEAN // RACE FAST", bx * Transform3D(Basis.IDENTITY, Vector3(0, 7.08, 1.51)), 0.72, Color(1, 0.97, 0.9), Color(0, 0, 0, 0), 12.2)
	_done(p, "Trackside")
	# Glowing marker posts along the inside line of the lap.
	var py: Array = [[], []]
	var typed: Array[Transform3D] = []
	var typed2: Array[Transform3D] = []
	var s := 88.0
	var i := 0
	while s < track.length - 74.0:
		if s < TUNNEL.x - 2.0 or s > TUNNEL.y + 2.0:
			for side: float in [1.0, -1.0]:
				if _tyre_span(s) != side:
					(typed if i % 2 == 0 else typed2).append(track.upright(s, side * (WALL_D + 0.55), -0.1))
		s += 7.0
		i += 1
	for e: Array in [[typed, Props.CYAN, "PylonCyan"], [typed2, Props.PINK, "PylonPink"]]:
		var kp := _kit(23)
		kp.pylon(e[1])
		_multi(kp.m.commit("main", mats), e[0], e[2], false)

func _gantry() -> void:
	var xf := track.upright(0.0, 0.0, 0.0)
	var p := _kit(31)
	p.m.push(xf)
	p.start_gantry(21.4)
	for k in 5:
		p.m.at(Vector3(-2.4 + k * 1.2, 6.55, 1.25))
		p.start_lamp_box()
		p.m.pop()
	p.m.pop()
	_done(p, "StartGantry")
	_text(root, "KART CAR", xf * Transform3D(Basis.IDENTITY, Vector3(0, 8.78, 1.06)), 1.75, Color(1.0, 0.96, 0.88), Color(0.75, 0.12, 0.05), 11.0)
	_text(root, "START // FINISH", xf * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 8.78, -1.06)), 1.35, Color(0.8, 0.97, 1.0), Color(0.04, 0.12, 0.25), 13.0)
	lamps.clear()
	for k in 5:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.10, 0.02, 0.02)
		mat.roughness = 0.2
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.06, 0.03)
		mat.emission_energy_multiplier = 0.0
		lamps.append(mat)
		for y: float in [-0.25, -0.74]:
			var sm := SphereMesh.new()
			sm.radius = 0.18
			sm.height = 0.2
			sm.radial_segments = 16
			sm.rings = 6
			sm.material = mat
			var mi := _mesh(sm, "StartLamp", xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-2.4 + k * 1.2, 6.55 + y, 1.25 + 0.14)), false)
			mi.name = "StartLamp_%d_%d" % [k, int(y * -100)]
	for x: float in [-5.0, 5.0]:
		_spot(xf * Vector3(x, 7.4, 0.0), xf * Vector3(x * 0.8, 0.0, 3.0), Color(0.86, 0.93, 1.0), 5.0, 14.0, 58.0)

## lit = how many of the five pairs burn; go turns them all green.
func set_start_lamps(lit: int, go: bool = false) -> void:
	for k in lamps.size():
		var on := k < lit or go
		lamps[k].emission = Color(0.1, 1.0, 0.25) if go else Color(1.0, 0.06, 0.03)
		lamps[k].albedo_color = Color(0.02, 0.10, 0.03) if go else Color(0.10, 0.02, 0.02)
		lamps[k].emission_energy_multiplier = (5.0 if on else 0.0) * Mats.emission_scale()

func _spot(from: Vector3, to: Vector3, color: Color, energy: float, reach: float, angle: float) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.spot_range = reach
	l.spot_angle = angle
	l.spot_attenuation = 0.6
	l.spot_angle_attenuation = 0.7
	l.light_specular = 0.7
	var up := Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT
	l.transform = Transform3D(Basis.looking_at(to - from, up), from)
	root.add_child(l)
	return l

# ---------------------------------------------------------------- grandstands

func _stands() -> void:
	var seats: Array[Transform3D] = []
	crowd_mat = mats["crowd"]
	var t3: Dictionary = track.turns[2]
	var s3 := float(t3.s0) - 12.0
	var face := Basis(Vector3.UP, -PI * 0.5)
	var x3 := track.upright(s3, -(WALL_D + 5.0), 0.0) * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3.ZERO)
	x3.origin.y = minf(track.height(s3 - 20.0, -8.0), track.height(s3 + 18.0, -8.0)) - 0.6
	var list := [
		[Transform3D(face, Vector3(83.0, 0.0, 34.0)), 48.0, Props.RED, Props.AMBER, "Stand A"],
		[Transform3D(face, Vector3(82.2, 0.0, -18.0)), 48.0, Props.BLUE, Props.CYAN, "Stand B"],
		[x3, 36.0, Color(0.42, 0.10, 0.45, 0.3), Props.PINK, "Stand C"],
	]
	for k in list.size():
		var xf: Transform3D = list[k][0]
		var p := _kit(40 + k)
		var local := p.grandstand(list[k][1], list[k][2], list[k][3])
		if k == 2: # stilts down to the slope behind the bend
			p.m.use("concrete", Props.CONC)
			p.m.box(Vector3(0, -2.0, -4.9), Vector3(list[k][1], 4.0, 9.6), 0.05)
		_done(p, "Grandstand_%d" % k, true, xf)
		for q in local:
			seats.append(xf * q)
		var w: float = list[k][1]
		for f in 7:
			var fp := _kit(50 + f)
			var fc: Color = [Props.RED, Props.YELLOW, Props.BLUE, Props.WHITE, Props.TEAL][(f + k) % 5]
			fp.flag(3.2, 1.9, 1.15, fc, f == 3)
			_done(fp, "Flag", false, xf * Transform3D(Basis(Vector3.UP, 0.5), Vector3(lerpf(-w * 0.48, w * 0.48, f / 6.0), 12.0, -0.4)))
		var tx := "INFINITY SPEEDWAY" if k != 1 else "GO NOMAD GO"
		_text(root, tx, xf * Transform3D(Basis.IDENTITY, Vector3(0, 1.9 + 9 * 0.46 + 3.6 + 1.72, 1.14)), 0.72, Color(1, 0.97, 0.9))
	var sp := _kit(60)
	sp.seat()
	_multi_split(sp.m.commit("main", mats), seats, "Seats", 140, false, 120.0)
	var pose: Array = [[], [], []]
	var cust: Array = [[], [], []]
	for q in seats:
		if rng.randf() > 0.80:
			continue
		var k := 0 if rng.randf() < 0.45 else (1 if rng.randf() < 0.6 else 2)
		var xf := q * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.35, 0.35)).scaled(Vector3.ONE * rng.randf_range(0.92, 1.08)), Vector3(0, 0, 0.02 if k == 0 else 0.22))
		pose[k].append(xf)
		cust[k].append(Color(rng.randf(), rng.randf() * (0.5 if k == 0 else 1.0), rng.randf(), rng.randf()))
	for k in 3:
		var kp := _kit(61 + k)
		kp.person(k)
		var mesh := kp.m.commit("main", mats)
		var bunch := 130
		var i := 0
		while i < pose[k].size():
			var part: Array[Transform3D] = []
			part.assign(pose[k].slice(i, i + bunch))
			_multi(mesh, part, "Crowd_%d_%d" % [k, i / bunch], false, PackedColorArray(), PackedColorArray(cust[k].slice(i, i + bunch)))
			i += bunch
	for z: float in [44.0, 22.0, -8.0, -30.0]: # roof lights spill on the crowd
		var l := OmniLight3D.new()
		l.position = Vector3(86.0, 9.0, z)
		l.light_color = Color(1.0, 0.82, 0.6)
		l.light_energy = 2.4
		l.omni_range = 16.0
		root.add_child(l)

# ---------------------------------------------------------------- pits

func _pits() -> void:
	var p := _kit(70)
	var m := p.m
	var xf := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(PIT_X, 0.0, PIT_Z))
	m.push(xf)
	var bays := p.pit_building(PIT_BAYS)
	m.pop()
	_done(p, "PitBuilding")
	_text(root, "INFINITY SPEEDWAY  //  PIT LANE", xf * Transform3D(Basis.IDENTITY, Vector3(0, 4.53, 1.645)), 0.62, Color(1.0, 0.9, 0.7))
	for k in bays.size():
		if absf(bays[k].x) > 13.0:
			_text(root, str(k + 1), xf * Transform3D(Basis.IDENTITY, Vector3(bays[k].x, 4.53, 1.645)), 0.6, Color(0.4, 0.95, 1.0))
		if true:
			var l := OmniLight3D.new()
			l.position = xf * Vector3(bays[k].x, 3.2, -3.2)
			l.light_color = Color(0.86, 0.94, 1.0)
			l.light_energy = 2.2
			l.omni_range = 8.0
			root.add_child(l)
	# Pit lane: paved up to the pit wall, with box markings.
	var q := _kit(71)
	m = q.m
	var v := PackedVector3Array()
	var u := PackedVector2Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var rows := 24
	for i in rows + 1:
		var s := lerpf(-46.0, 62.0, float(i) / rows)
		var e := track.point(s, EDGE + 0.1)
		for x: float in [PIT_X - 0.4, 57.0, e.x]:
			v.append(Vector3(x, 0.0, e.z))
			u.append(Vector2(x, e.z))
			c.append(Color(0, 0, 1, 1))
	for i in rows:
		for j in 2:
			var a := i * 3 + j
			ix.append_array([a, a + 3, a + 1, a + 1, a + 3, a + 4])
	_surface(v, u, c, ix, "PitLane", true)
	var paint := Color(0.82, 0.82, 0.78, 0.8)
	m.use("panel", paint)
	for z: float in [PIT_X + 3.6]:
		m.box(Vector3(z, 0.006, (LANE_Z.x + LANE_Z.y) * 0.5 + 2.0), Vector3(0.12, 0.012, 74.0))
	for k in PIT_BAYS + 1:
		var z := PIT_Z - PIT_BAYS * Props.BAY * 0.5 + k * Props.BAY
		m.use("panel", Props.YELLOW)
		m.box(Vector3(PIT_X + 2.0, 0.006, z), Vector3(3.0, 0.012, 0.1))
	for k in 8: # arrows that lead to the exit gate
		var z := 4.0 - k * 5.2
		m.use("neon", Color(0.10, 0.55, 0.65, 0.0))
		m.quad(Vector3(57.4, 0.014, z + 0.7), Vector3(57.4, 0.014, z + 1.0), Vector3(57.95, 0.014, z + 0.3), Vector3(57.95, 0.014, z))
		m.quad(Vector3(58.5, 0.014, z + 1.0), Vector3(58.5, 0.014, z + 0.7), Vector3(57.95, 0.014, z), Vector3(57.95, 0.014, z + 0.3))
	# Timing stands along the wall.
	var body := StaticBody3D.new()
	body.name = "PitSolids"
	root.add_child(body)
	for k in 4:
		var s := 26.0 - k * 15.0
		var t := track.point(s, WALL_D + 1.5)
		var tx := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(t.x, 0.0, t.z))
		m.push(tx)
		q.timing_stand([Props.RED, Props.YELLOW, Props.TEAL, Props.BLUE][k])
		m.pop()
		_solid(body, tx * Transform3D(Basis.IDENTITY, Vector3(0, 1.0, -0.3)), Vector3(3.3, 2.0, 1.5))
	# Podium at the south end.
	var px := Transform3D(Basis(Vector3.UP, PI), Vector3(56.8, 0.0, 37.6))
	m.push(px)
	q.podium()
	m.pop()
	for k in 3:
		_solid(body, px * Transform3D(Basis.IDENTITY, Vector3([0.0, -1.7, 1.7][k], [0.5, 0.35, 0.225][k], 0)), Vector3(1.66, [1.0, 0.7, 0.45][k], 1.4))
		_text(root, str(k + 1), px * Transform3D(Basis.IDENTITY, Vector3([0.0, -1.7, 1.7][k], [0.5, 0.35, 0.235][k], 0.735)), [0.8, 0.55, 0.36][k], Color(0.08, 0.07, 0.07))
	_text(root, "INFINITY SPEEDWAY", px * Transform3D(Basis.IDENTITY, Vector3(0, 3.1, -1.13)), 0.7, Color(1.0, 0.85, 0.5), Color(0.3, 0.06, 0.03), 5.6)
	_solid(body, px * Transform3D(Basis.IDENTITY, Vector3(0, 2, -1.25)), Vector3(7.2, 4, 0.5))
	# Loose kit along the garages.
	for k in 14:
		var z := PIT_Z + (k / 13.0 - 0.5) * 56.0
		m.push(Transform3D(Basis(Vector3.UP, m.rf(-0.3, 0.3)), Vector3(PIT_X + 0.55, 0.0, PIT_Z - PIT_BAYS * Props.BAY * 0.5 + (k % 10) * Props.BAY)))
		if k < 10 and k % 2 == 0:
			q.tyre_stack([Props.RED, Props.YELLOW, Props.WHITE][k % 3], 2 + k % 3)
		m.pop()
		if k % 4 == 1:
			q.cone(Vector3(PIT_X + 3.2, 0.0, z))
	# Wire fence that closes the ends of the lane.
	var fence := [[Vector3(PIT_X - 0.2, 0, PIT_Z - PIT_BAYS * Props.BAY * 0.5), Vector3(PIT_X - 0.2, 0, LANE_Z.x)], [Vector3(PIT_X - 0.2, 0, LANE_Z.y), Vector3(PIT_X - 0.2, 0, PIT_Z + PIT_BAYS * Props.BAY * 0.5)],
		[Vector3(PIT_X - 0.2, 0, LANE_Z.x), Vector3(60.2, 0, LANE_Z.x)], [Vector3(PIT_X - 0.2, 0, LANE_Z.y), Vector3(62.4, 0, LANE_Z.y)]]
	for f: Array in fence:
		var a: Vector3 = f[0]
		var b: Vector3 = f[1]
		var n := maxi(int(round(a.distance_to(b) / 2.6)), 1)
		var l := a.distance_to(b)
		for k in n + 1:
			m.use("steel", Props.STEEL)
			var g := a.lerp(b, float(k) / n)
			m.tube(PackedVector3Array([g, g + Vector3(0, 2.7, 0)]), 0.045, -1.0, 6)
			if k < n:
				m.use("panel", [Props.RED, Props.WHITE][k % 2])
				m.beam(g + Vector3(0, 0.4, 0), a.lerp(b, float(k + 1) / n) + Vector3(0, 0.4, 0), 0.06, 0.8, 0.02)
		m.use("fence", Color.WHITE)
		m.quad_c(a + Vector3(0, 0.8, 0), b + Vector3(0, 0.8, 0), b + Vector3(0, 2.6, 0), a + Vector3(0, 2.6, 0), Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE, Vector2(0, 0), Vector2(l, 0), Vector2(l, 1.8), Vector2(0, 1.8))
		m.use("steel", Props.GREY)
		m.tube(PackedVector3Array([a + Vector3(0, 2.65, 0), b + Vector3(0, 2.65, 0)]), 0.03, -1.0, 5)
		var mid := (a + b) * 0.5
		_solid(body, Transform3D(Basis.looking_at(b - a), mid + Vector3(0, 3, 0)), Vector3(0.4, 6.0, l + 0.4))
	_done(q, "PitLaneKit")
	# What the Nomad can walk on and bump into.
	_solid(body, Transform3D(Basis.IDENTITY, Vector3(53.0, -0.5, 0.0)), Vector3(22.0, 1.0, 100.0))
	for k in 18:
		var s := lerpf(-48.0, 64.0, (k + 0.5) / 18.0)
		_solid(body, track.upright(s, WALL_D + 0.1, 3.0), Vector3(0.7, 6.0, 6.6))
	var hl := PIT_BAYS * Props.BAY * 0.5
	_solid(body, xf * Transform3D(Basis.IDENTITY, Vector3(0, 3, -Props.PIT_D - 0.15)), Vector3(hl * 2.0 + 1.0, 6, 0.5))
	for k in PIT_BAYS + 1:
		_solid(body, xf * Transform3D(Basis.IDENTITY, Vector3(-hl + k * Props.BAY, 2.2, -Props.PIT_D * 0.5)), Vector3(0.62, 4.4, Props.PIT_D + 0.6))
	_solid(body, xf * Transform3D(Basis.IDENTITY, Vector3(0, 4.55, -Props.PIT_D * 0.5 + 0.7)), Vector3(hl * 2.0 + 0.8, 0.5, Props.PIT_D + 1.6))
	for b in bays:
		_solid(body, xf * Transform3D(Basis.IDENTITY, Vector3(b.x + 0.2, 0.5, -Props.PIT_D + 0.45)), Vector3(4.8, 1.0, 0.9)) # bench
		_solid(body, xf * Transform3D(Basis.IDENTITY, Vector3(b.x - 2.45, 0.5, -Props.PIT_D + 1.6)), Vector3(0.7, 1.0, 1.6)) # tool chest
		_solid(body, xf * Transform3D(Basis.IDENTITY, Vector3(b.x + 1.85, 1.1, -5.3)), Vector3(2.1, 2.3, 0.8)) # tyre rack

## The gate around the EXIT portal (its trigger, blocker and labels come from car_base.gd).
func exit_gate(parent: Node3D) -> void:
	var p := _kit(80)
	p.exit_gate()
	_mesh(p.m.commit("main", mats), "ExitGate", Transform3D.IDENTITY, true, parent)

func _paddock() -> void:
	var p := _kit(90)
	var m := p.m
	for k in 4:
		m.push(Transform3D(Basis(Vector3.UP, PI * 0.5 + 0.04 * (k - 1.5)), Vector3(38.0 - (k % 2) * 4.6, 0.0, 26.0 - k * 17.0)))
		p.transporter([Color(0.72, 0.07, 0.06), Color(0.90, 0.55, 0.05), Color(0.26, 0.09, 0.50), Color(0.04, 0.40, 0.30)][k])
		m.pop()
	for k in 7:
		m.push(Transform3D(Basis(Vector3.UP, 0.1 * k), Vector3(24.0 - (k % 2) * 7.0, 0.0, -38.0 + k * 13.5)))
		p.marquee(5.0 + (k % 3), [Props.RED, Props.TEAL, Props.YELLOW][k % 3], Color(0.90, 0.88, 0.84))
		m.pop()
	_done(p, "Paddock")
	# Scoring tower: live order on two faces.
	var t := _kit(91)
	var h := 19.0
	t.scoring_tower(h)
	var tx := Transform3D(Basis(Vector3.UP, 0.5), Vector3(43.0, 0.0, -50.0))
	_done(t, "ScoringTower", true, tx)
	tower_rows = []
	for f in 2:
		var face := tx * Transform3D(Basis(Vector3.UP, PI * 0.5 * f), Vector3.ZERO)
		_text(root, "LIVE", face * Transform3D(Basis.IDENTITY, Vector3(0, h + 0.75, 1.67)), 1.0, Color(1.0, 0.95, 0.85))
		var rows: Array = []
		for r in 9:
			rows.append(_text(root, "", face * Transform3D(Basis.IDENTITY, Vector3(0, h - 0.78 - r * 1.2, 1.47)), 0.92, Color(1, 1, 1)))
		tower_rows.append(rows)

## Names and colours of the karts in race order, for the scoring tower.
func set_tower(names: PackedStringArray, colors: PackedColorArray) -> void:
	for face: Array in tower_rows:
		for r in face.size():
			var l: Label3D = face[r]
			var txt := "%d %s" % [r + 1, names[r]] if r < names.size() else ""
			if l.text == txt:
				continue
			l.text = txt
			if r < names.size():
				l.modulate = colors[r]
				l.pixel_size = 0.92 / 128.0
				if font != null:
					var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 128).x * l.pixel_size
					l.pixel_size *= minf(1.0, 2.6 / maxf(w, 0.1))

# ---------------------------------------------------------------- light

func _floodlights() -> void:
	var list := [[-38.0, -1.0, 23.0], [30.0, -1.0, 23.0], [62.0, 1.0, 15.0], [112.0, -1.0, 15.0], [148.0, -1.0, 15.0], [188.0, -1.0, 15.0], [226.0, 1.0, 15.0], [256.0, 1.0, 15.0], [312.0, -1.0, 15.0], [348.0, 1.0, 15.0], [392.0, 1.0, 15.0],
		[426.0, -1.0, 15.0], [458.0, -1.0, 15.0], [560.0, 1.0, 15.0], [592.0, -1.0, 15.0], [622.0, 1.0, 15.0]]
	var xfs: Array[Transform3D] = []
	var head := Vector3.ZERO
	var kp := _kit(100)
	head = kp.floodlight(17.0)
	for q: Array in list:
		var side: float = q[1]
		var base := track.upright(q[0], side * float(q[2]), 0.0) * Transform3D(Basis(Vector3.UP, -PI * 0.5 * side), Vector3.ZERO)
		base.origin.y = ground_y(base.origin.x, base.origin.z) - 0.2
		xfs.append(base)
		var from := base * head
		_spot(from, track.point(q[0], 0.0), Color(0.80, 0.90, 1.0), 17.0, 54.0, 60.0)
	_multi(kp.m.commit("main", mats), xfs, "Floodlights")
	# Light shafts in the haze.
	var b := _kit(101)
	var beam := ShaderMaterial.new()
	beam.shader = load("res://assets/kart/shaders/beam.gdshader")
	beam.set_shader_parameter("strength", 0.05)
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var u := PackedVector2Array()
	var ix := PackedInt32Array()
	var sides := 20
	for k in 7:
		var t := k / 6.0
		for j in sides + 1:
			var a := TAU * j / sides
			var r := lerpf(1.7, 8.5, t)
			v.append(Vector3(cos(a) * r * 1.3, sin(a) * r * 0.8, 21.0 * t))
			nn.append(Vector3(cos(a), sin(a), -0.3).normalized())
			u.append(Vector2(float(j) / sides, t))
	for k in 6:
		for j in sides:
			var a := k * (sides + 1) + j
			ix.append_array([a, a + sides + 1, a + 1, a + 1, a + sides + 1, a + sides + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_INDEX] = ix
	var cone := ArrayMesh.new()
	cone.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	cone.surface_set_material(0, beam)
	var shafts: Array[Transform3D] = []
	for base in xfs:
		shafts.append(base * Transform3D(Basis(Vector3.RIGHT, 0.95), head))
	_multi(cone, shafts, "LightShafts", false)
	b.m.use("panel")

# ---------------------------------------------------------------- plants

static func _find_mesh(n: Node, xf: Transform3D) -> Array:
	var t := xf * (n as Node3D).transform if n is Node3D else xf
	if n is MeshInstance3D:
		return [(n as MeshInstance3D).mesh, t]
	for c in n.get_children():
		var r := _find_mesh(c, t)
		if not r.is_empty():
			return r
	return []

func _leaf_mat(tex_path: String) -> StandardMaterial3D:
	var s := StandardMaterial3D.new()
	s.albedo_texture = load(tex_path)
	s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	s.alpha_scissor_threshold = 0.45
	s.cull_mode = BaseMaterial3D.CULL_DISABLED
	s.vertex_color_use_as_albedo = true
	s.roughness = 0.95
	s.metallic_specular = 0.1
	s.backlight_enabled = true
	s.backlight = Color(0.16, 0.20, 0.08)
	return s

func _trees() -> void:
	var bark := StandardMaterial3D.new()
	bark.albedo_texture = load("res://assets/kart/trees/Tree_Bark.jpg")
	bark.albedo_color = Color(0.75, 0.68, 0.66)
	bark.roughness = 1.0
	var leaf := {"Tree": _leaf_mat("res://assets/kart/trees/Tree_Leaves.png"), "Pine": _leaf_mat("res://assets/kart/trees/Pine_Leaves.png")}
	var meshes: Array = []
	for nm: String in TREES:
		var ps := load("res://assets/kart/trees/%s.fbx" % nm) as PackedScene
		if ps == null:
			continue
		var inst := ps.instantiate()
		var r := _find_mesh(inst, Transform3D.IDENTITY)
		inst.free()
		if r.is_empty():
			continue
		var mesh := (r[0] as ArrayMesh).duplicate() as ArrayMesh
		for s in mesh.get_surface_count():
			var sn := mesh.surface_get_name(s)
			var om := mesh.surface_get_material(s)
			var key := sn + (om.resource_name if om != null else "")
			mesh.surface_set_material(s, bark if key.contains("Bark") else leaf[nm.get_slice("_", 0)])
		var box := (r[1] as Transform3D) * mesh.get_aabb()
		meshes.append([mesh, r[1], box, nm.begins_with("Pine")])
	if meshes.is_empty():
		return
	var xfs: Array = []
	var cols: Array = []
	for k in meshes.size():
		xfs.append([] as Array[Transform3D])
		cols.append([])
	var tries := 0
	var placed := 0
	while placed < 430 and tries < 6000:
		tries += 1
		var a := rng.randf() * TAU
		var r := lerpf(0.0, 300.0, sqrt(rng.randf()))
		var x := cos(a) * r
		var z := sin(a) * r * 1.15
		var l := track.locate(Vector2(x, z))
		var clear := absf(l.y)
		if clear < 27.0 and not (l.x > TUNNEL.x + 4.0 and l.x < TUNNEL.y - 4.0 and clear > 13.0):
			continue
		if PADDOCK.grow(9.0).has_point(Vector2(x, z)) or (x > 78.0 and x < 112.0 and z > -50.0 and z < 66.0):
			continue
		if Vector2(x + 14.0, z - 14.0).length() < 25.0:
			continue
		var c3 := track.point(float(track.turns[2].s0) - 12.0, -20.0)
		if Vector2(x - c3.x, z - c3.z).length() < 27.0:
			continue
		var clump := _noise.get_noise_2d(x * 3.5 + 40.0, z * 3.5)
		if clump < -0.02 + (0.16 if l.y > 0.0 else 0.0):
			continue
		var gy := ground_y(x, z)
		if l.x > TUNNEL.x and l.x < TUNNEL.y and clear < 26.0:
			gy = _mound_y(l.x, l.y)
		var pine := _noise.get_noise_2d(x * 1.4, z * 1.4 + 500.0) + gy * 0.012 > 0.02
		var pick := rng.randi_range(0, meshes.size() - 1)
		for q in 12:
			if bool(meshes[pick][3]) == pine:
				break
			pick = rng.randi_range(0, meshes.size() - 1)
		var box: AABB = meshes[pick][2]
		var want := rng.randf_range(9.0, 15.0) if pine else rng.randf_range(7.0, 11.0)
		var sc := want / maxf(box.size.y, 0.01)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc)), Vector3(x, gy - 0.25 - box.position.y * sc, z)) * (meshes[pick][1] as Transform3D)
		(xfs[pick] as Array[Transform3D]).append(xf)
		var t := rng.randf()
		cols[pick].append(Color(lerpf(0.50, 0.62, t), lerpf(0.62, 0.70, t), 0.62) if pine else Color(lerpf(0.62, 1.15, t), lerpf(0.80, 0.82, t), lerpf(0.55, 0.45, t)))
		placed += 1
	for k in meshes.size():
		var c := PackedColorArray(cols[k])
		_multi(meshes[k][0], xfs[k], "Trees_%s" % TREES[k], true, c)

func _tufts() -> void:
	var kp := _kit(110)
	kp.m.grass(Vector3.ZERO, 0.55, Color(0.62, 0.78, 0.42))
	var mesh := kp.m.commit("main", mats)
	var xfs: Array[Transform3D] = []
	var s := 0.0
	while s < track.length:
		for side: float in [1.0, -1.0]:
			if (s > TUNNEL.x - 2.0 and s < TUNNEL.y + 2.0) or (side > 0.0 and _by_pits(s)):
				continue
			for q in 3:
				var d := WALL_D + 0.35 + pow(rng.randf(), 2.0) * 7.0
				if d - EDGE > _verge_width(s, side) - 1.0 or (_tyre_span(s) == side and d > WALL_D + 1.0):
					continue
				var ss := s + rng.randf()
				var p := track.point(ss, side * d)
				var wid := _verge_width(ss, side)
				var t := (d - EDGE) / wid
				p.y = lerpf(track.height(ss, side * EDGE) - 0.03 - (d - EDGE) * 0.02, ground_y(p.x, p.z), smoothstep(0.1, 1.0, t))
				xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.6, 1.5)), p))
		s += 1.0
	var tint := PackedColorArray()
	for k in xfs.size():
		tint.append(Color(2.1, 3.1, 1.5) * rng.randf_range(0.8, 1.15))
	var k := 0
	while k < xfs.size():
		var mi := _multi(mesh, xfs.slice(k, k + 160), "Tufts_%d" % (k / 160), false, tint.slice(k, k + 160))
		mi.visibility_range_end = 90.0
		k += 160

# ---------------------------------------------------------------- fair

func _fair() -> void:
	var hub := Vector3(-14.0, 0.0, 14.0)
	hub.y = ground_y(hub.x, hub.z) - 0.2
	var face := Basis(Vector3.UP, 0.95)
	var r := 17.0
	var h := 20.5
	var l := _kit(120)
	l.ferris_legs(h)
	_done(l, "WheelLegs", true, Transform3D(face, hub))
	wheel = Node3D.new()
	wheel.name = "FerrisWheel"
	wheel.transform = Transform3D(face, hub + Vector3(0, h, 0))
	root.add_child(wheel)
	var w := _kit(121)
	w.ferris_wheel(r)
	tri_total += w.m.tri_count()
	_mesh(w.m.commit("main", mats), "Rim", Transform3D.IDENTITY, true, wheel)
	cabins.clear()
	for k in 16:
		var c := _kit(122)
		c.ferris_cabin([Color(0.80, 0.10, 0.08), Color(0.92, 0.60, 0.08), Color(0.06, 0.45, 0.52), Color(0.42, 0.14, 0.60)][k % 4])
		var mi := _mesh(c.m.commit("main", mats), "Cabin_%d" % k, Transform3D(Basis.IDENTITY, Vector3(cos(TAU * k / 16.0), sin(TAU * k / 16.0), 0) * r), true, wheel)
		cabins.append(mi)
	blimp = Node3D.new()
	blimp.name = "Airship"
	root.add_child(blimp)
	var a := _kit(130)
	a.airship()
	_mesh(a.m.commit("main", mats), "Hull", Transform3D.IDENTITY, false, blimp)
	for s: float in [-1.0, 1.0]:
		_text(blimp, "INFINITY TRAIN", Transform3D(Basis(Vector3.UP, PI * 0.5 * s), Vector3(s * 4.25, 0.2, -0.5)), 2.2, Color(0.10, 0.12, 0.2), Color(0, 0, 0, 0), 13.0)
	animate(0.0, 0.0)

func animate(t: float, cheer: float) -> void:
	if wheel != null:
		(wheel.get_child(0) as Node3D).rotation.z = t * 0.07
		for k in cabins.size():
			var a := TAU * k / 16.0 + t * 0.07
			cabins[k].position = Vector3(cos(a), sin(a), 0) * 17.0
			cabins[k].rotation.z = sin(t * 0.8 + k * 1.7) * 0.05
	if blimp != null:
		var a := t * 0.018 - 1.2
		blimp.position = Vector3(cos(a) * 85.0, 58.0 + sin(t * 0.2) * 1.2, sin(a) * 105.0 - 5.0)
		blimp.rotation.y = -a + PI
	if crowd_mat != null:
		crowd_mat.set_shader_parameter("cheer", cheer)

# ---------------------------------------------------------------- sky

static func dress_environment(env: Environment, sun: DirectionalLight3D) -> void:
	var sm := ShaderMaterial.new()
	sm.shader = load("res://assets/kart/shaders/sky.gdshader")
	sm.set_shader_parameter("clouds", load("res://assets/lost_city/tex/clouds.png"))
	var sky := Sky.new()
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.ambient_light_energy = 2.1
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.2
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.42, 0.50)
	env.fog_light_energy = 0.8
	env.fog_sun_scatter = 0.35
	env.fog_density = 0.0014
	env.fog_aerial_perspective = 0.5
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.06
	if sun != null:
		sun.rotation_degrees = Vector3(-17.0, -58.0 - 180.0, 0.0)
		sun.light_color = Color(1.0, 0.62, 0.38)
		sun.light_energy = 1.7
		sun.light_angular_distance = 0.8
		sun.shadow_enabled = true
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 130.0
		sun.directional_shadow_split_1 = 0.07
		sun.directional_shadow_split_2 = 0.2
		sun.directional_shadow_split_3 = 0.48
		sun.directional_shadow_blend_splits = true
		sun.shadow_bias = 0.05
		sun.shadow_normal_bias = 1.6
