extends RefCounted
## Geometry + material kit for the Pirate Map (island_car_1): the galleon, bridges, docks, camps and props are all modelled with it.
## Parts are appended to one batch per material and committed as a handful of meshes, so thousands of planks, ropes and rivets stay cheap.
## Every part carries normals, tangents and metre-true UVs for the baked PBR sets in res://assets/pirate/tex/ (see
## scripts/tools/pirate_textures.py). U always runs along the grain (wood), the lay (rope) or the length of a part.
##   var k := Kit.new()
##   k.at(Vector3(0, 1, 0)); k.beam(&"timber", a, b, 0.3, 0.2); Props.barrel(k, ...)
##   k.commit(parent)

const TEX := "res://assets/pirate/tex/"
const CYAN := Color(0.2, 1.9, 2.2)
const MAGENTA := Color(2.0, 0.4, 1.8)
const AMBER := Color(2.6, 1.5, 0.45)
## Texture tile size in metres per material.
const TILE := {&"hull": 2.4, &"deck": 2.4, &"timber": 1.4, &"rope": 0.35, &"canvas": 3.0, &"iron": 0.9, &"brass": 0.8, &"rock": 3.6, &"stone": 2.4, &"bark": 1.2, &"sand": 3.0, &"turf": 3.0}

static var _mats: Dictionary = {}

var xf: Transform3D = Transform3D.IDENTITY
var tint: Color = Color(1, 1, 1)
## Multiplies the UVs (for kits that are scaled up afterwards, like the ship).
var uv_scale: float = 1.0
var _geo: Dictionary = {}

class Geo:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedFloat32Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

# ---------------------------------------------------------------- materials

## Shared PBR material by name: a baked texture set, or a neon / plain colour created on demand.
static func mat(id: StringName) -> Material:
	if _mats.has(id):
		return _mats[id]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	var s := String(id)
	if TILE.has(id):
		m.albedo_texture = load(TEX + s + "_a.png")
		m.normal_enabled = true
		m.normal_texture = load(TEX + s + "_n.png")
		var r: Texture2D = load(TEX + s + "_r.png")
		m.roughness_texture = r
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.ao_enabled = true
		m.ao_texture = r
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.roughness = 1.0
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if id in [&"iron", &"brass"]:
			m.metallic = 0.8 if id == &"iron" else 1.0
			m.metallic_texture = r
			m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		if id in [&"hull", &"deck", &"timber"]:
			m.metallic_specular = 0.35
		if id == &"stone":
			m.albedo_color = Color(0.80, 0.78, 0.74)
		if id == &"canvas":
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.backlight_enabled = true
			m.backlight = Color(0.35, 0.28, 0.18)
	elif s.begins_with("neon_"):
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = {"neon_cyan": CYAN, "neon_magenta": MAGENTA, "neon_amber": AMBER, "neon_green": Color(0.4, 2.2, 0.6), "neon_red": Color(2.4, 0.35, 0.25)}[s]
	else:
		var row: Array = {
			"dark": [Color(0.02, 0.02, 0.025), 0.95, 0.0],
			"bone": [Color(0.80, 0.74, 0.60), 0.7, 0.0],
			"gold": [Color(1.0, 0.76, 0.32), 0.3, 0.85],
			"glass": [Color(0.10, 0.22, 0.16), 0.08, 0.0],
			"cloth": [Color(1, 1, 1), 0.95, 0.0],
			"leather": [Color(0.26, 0.15, 0.085), 0.7, 0.0],
			"steel": [Color(0.62, 0.65, 0.70), 0.28, 0.95],
			"gem": [Color(1, 1, 1), 0.05, 0.1],
		}[s]
		m.albedo_color = row[0]
		m.roughness = row[1]
		m.metallic = row[2]
		if s in ["cloth", "gem"]:
			m.vertex_color_is_srgb = true
		if s == "gold": # keeps the hoard warm in deep shade
			m.emission_enabled = true
			m.emission = Color(0.16, 0.08, 0.015)
		if s == "cloth":
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.normal_enabled = true
			m.normal_texture = load(TEX + "canvas_n.png")
		if s == "gem":
			m.emission_enabled = true
			m.emission = Color(0.25, 0.25, 0.25)
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_mats[id] = m
	return m

# ---------------------------------------------------------------- batch plumbing

func at(pos: Vector3, yaw: float = 0.0, scale: float = 1.0) -> void:
	xf = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), pos)

func _g(m: StringName) -> Geo:
	if not _geo.has(m):
		_geo[m] = Geo.new()
	return _geo[m]

func _uvk(m: StringName) -> float:
	return uv_scale / float(TILE.get(m, 1.0))

## Vertex in the current transform (local position, normal, U direction).
func _vert(g: Geo, p: Vector3, n: Vector3, tang: Vector3, uv: Vector2, c: Color, hand: float = -1.0) -> void:
	g.v.append(xf * p)
	g.n.append((xf.basis * n).normalized())
	var tt := (xf.basis * tang).normalized()
	g.t.append(tt.x)
	g.t.append(tt.y)
	g.t.append(tt.z)
	g.t.append(hand)
	g.uv.append(uv)
	g.c.append(c)

## Flat quad a-b-c-d (around the rim) facing `n`; winding is fixed from the normal. `u_dir` = grain direction.
func quad(m: StringName, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, u_dir: Vector3, off: Vector2 = Vector2.ZERO, col: Color = tint) -> void:
	var g := _g(m)
	var k := _uvk(m)
	var base := g.v.size()
	var v_dir := n.cross(u_dir).normalized()
	for p: Vector3 in [a, b, c, d]:
		_vert(g, p, n, u_dir, Vector2(p.dot(u_dir), p.dot(v_dir)) * k + off, col)
	if (b - a).cross(c - a).dot(n) > 0.0:
		g.i.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
	else:
		g.i.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

## Regular grid patch from point / normal arrays laid out [row * (cols + 1) + col]. Winding is fixed from the normals.
func patch(m: StringName, rows: int, cols: int, pts: PackedVector3Array, nrm: PackedVector3Array, uvs: PackedVector2Array, cols_v: PackedColorArray = PackedColorArray()) -> void:
	var g := _g(m)
	var base := g.v.size()
	var w := cols + 1
	# Which grid axis carries U, and the handedness of the normal map on this patch.
	var mid := (rows / 2) * w + cols / 2
	var uc := uvs[mid + (1 if cols > 0 else 0)] - uvs[mid] if cols / 2 < cols else Vector2(1, 0)
	var ur := uvs[mid + w] - uvs[mid] if rows / 2 < rows else Vector2(0, 1)
	var u_on_cols := absf(uc.x) >= absf(uc.y)
	var su := signf(uc.x if u_on_cols else ur.x)
	var sv := signf(ur.y if u_on_cols else uc.y)
	var dc := pts[mid + 1] - pts[mid]
	var dr := pts[mid + w] - pts[mid]
	var u_mid := (dc if u_on_cols else dr) * su
	var v_mid := (dr if u_on_cols else dc) * sv
	var hand := -1.0 if nrm[mid].cross(u_mid).dot(v_mid) >= 0.0 else 1.0
	for j in pts.size():
		var tang: Vector3
		if u_on_cols:
			tang = (pts[j + 1] - pts[j]) if j % w < cols else (pts[j] - pts[j - 1])
		else:
			tang = (pts[j + w] - pts[j]) if j + w < pts.size() else (pts[j] - pts[j - w])
		tang *= su
		if tang.length_squared() < 1.0e-12:
			tang = nrm[j].cross(Vector3.UP) + Vector3(0.001, 0, 0)
		_vert(g, pts[j], nrm[j], tang, uvs[j], cols_v[j] if not cols_v.is_empty() else tint, hand)
	# The whole patch winds one way: area-weighted vote, so pinched corners cannot decide it.
	var vote := 0.0
	for j in rows * w:
		if j % w < cols:
			vote += (pts[j + 1] - pts[j]).cross(pts[j + w] - pts[j]).dot(nrm[j])
	var flip := vote > 0.0
	for r in rows:
		for c in cols:
			var a := base + r * w + c
			if flip:
				g.i.append_array([a, a + w, a + 1, a + 1, a + w, a + w + 1])
			else:
				g.i.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])

## Commits every batch as MeshInstance3Ds under `parent`. Returns them.
func commit(parent: Node3D, shadows: bool = true, prefix: String = "Pirate") -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for m: StringName in _geo:
		var mi := MeshInstance3D.new()
		mi.name = "%s_%s" % [prefix, m]
		mi.mesh = mesh_of(m)
		mi.material_override = mat(m)
		if not shadows or String(m).begins_with("neon"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		out.append(mi)
	_geo.clear()
	return out

func mesh_of(m: StringName) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_surface(mesh, m)
	return mesh

## All batches as one multi-surface mesh with its materials set (for MultiMesh props).
func one_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for m: StringName in _geo:
		_surface(mesh, m)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat(m))
	_geo.clear()
	return mesh

func _surface(mesh: ArrayMesh, m: StringName) -> void:
	var g: Geo = _geo[m]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = g.v
	arr[Mesh.ARRAY_NORMAL] = g.n
	arr[Mesh.ARRAY_TANGENT] = g.t
	arr[Mesh.ARRAY_TEX_UV] = g.uv
	arr[Mesh.ARRAY_COLOR] = g.c
	arr[Mesh.ARRAY_INDEX] = g.i
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

static func shade(rng: RandomNumberGenerator, lo: float, hi: float) -> Color:
	var k := rng.randf_range(lo, hi)
	return Color(k * rng.randf_range(0.97, 1.03), k, k * rng.randf_range(0.95, 1.03))

# ---------------------------------------------------------------- solids

## Box with chamfered edges. `b` places it (its X is the grain direction unless `grain` says 1 = Y or 2 = Z).
func box(m: StringName, pos: Vector3, size: Vector3, b: Basis = Basis.IDENTITY, grain: int = 0, bevel: float = 0.02) -> void:
	var h := size * 0.5
	var bv := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.45)
	var keep := xf
	xf = xf * Transform3D(b, pos)
	var off := Vector2(fposmod(pos.x * 0.37 + pos.y * 0.71, 1.0), fposmod(pos.z * 0.53 + pos.y * 0.29 + pos.x * 0.17, 1.0))
	var g_dir := Vector3.ZERO
	g_dir[grain] = 1.0
	for ax in 3:
		var u := (ax + 1) % 3
		var w := (ax + 2) % 3
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var c: Array[Vector3] = []
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p := Vector3.ZERO
				p[ax] = sg * h[ax]
				p[u] = q.x * (h[u] - bv)
				p[w] = q.y * (h[w] - bv)
				c.append(p)
			var ud := g_dir
			if grain == ax:
				ud = Vector3.ZERO
				ud[u] = 1.0
			quad(m, c[0], c[1], c[2], c[3], n, ud, off)
		# Chamfers along this axis (worn, slightly lighter edges).
		for su: float in [-1.0, 1.0]:
			for sw: float in [-1.0, 1.0]:
				var n2 := Vector3.ZERO
				n2[u] = su
				n2[w] = sw
				var a := Vector3.ZERO
				var a2 := Vector3.ZERO
				a[u] = su * h[u]
				a[w] = sw * (h[w] - bv)
				a2[u] = su * (h[u] - bv)
				a2[w] = sw * h[w]
				var e := Vector3.ZERO
				e[ax] = h[ax] - bv
				var edge := Vector3.ZERO
				edge[ax] = 1.0
				quad(m, a - e, a + e, a2 + e, a2 - e, n2.normalized(), edge, off, tint * 1.12)
	xf = keep

## Square timber from a to b (w = sideways, h = vertical thickness), grain along it.
func beam(m: StringName, a: Vector3, b: Vector3, w: float, h: float, bevel: float = 0.02, roll: float = 0.0) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.0001:
		return
	var x := d / l
	var up := Vector3.UP if absf(x.y) < 0.97 else Vector3.BACK
	var z := x.cross(up).normalized()
	var bas := Basis(x, z.cross(x), z) * Basis(Vector3.RIGHT, roll)
	box(m, (a + b) * 0.5, Vector3(l, h, w), bas, 0, bevel)

## Solid of revolution around local Y. profile = Vector2(radius, y) bottom to top; hard corners are split automatically.
func lathe(m: StringName, pos: Vector3, profile: PackedVector2Array, sides: int = 14, b: Basis = Basis.IDENTITY, u_tiles: float = 0.0, grain_up: bool = true) -> void:
	var keep := xf
	xf = xf * Transform3D(b, pos)
	var k := _uvk(m)
	var rmax := 0.0
	for p in profile:
		rmax = maxf(rmax, p.x)
	var around := u_tiles if u_tiles > 0.0 else maxf(1.0, roundf(TAU * rmax * k))
	# Split into smooth runs at corners sharper than ~35 degrees.
	var run := PackedVector2Array([profile[0]])
	var y_len := 0.0
	for i in range(1, profile.size()):
		run.append(profile[i])
		var last := i == profile.size() - 1
		var sharp := false
		if not last:
			var d0 := (profile[i] - profile[i - 1]).normalized()
			var d1 := (profile[i + 1] - profile[i]).normalized()
			sharp = d0.dot(d1) < 0.82
		if last or sharp:
			y_len = _lathe_run(m, run, sides, around, k, y_len, grain_up)
			run = PackedVector2Array([profile[i]])
	xf = keep

func _lathe_run(m: StringName, run: PackedVector2Array, sides: int, around: float, k: float, y0: float, grain_up: bool) -> float:
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uvs := PackedVector2Array()
	var len_a := PackedFloat32Array([y0])
	for i in range(1, run.size()):
		len_a.append(len_a[i - 1] + run[i].distance_to(run[i - 1]))
	# Rows around, columns up the profile: U = along the profile (grain) when grain_up.
	for s in sides + 1:
		var ang := TAU * float(s) / float(sides)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		for i in run.size():
			var d := (run[mini(i + 1, run.size() - 1)] - run[maxi(i - 1, 0)]).normalized()
			var n := (dir * d.y - Vector3.UP * d.x)
			if n.length_squared() < 0.0001:
				n = dir
			pts.append(dir * run[i].x + Vector3(0.0, run[i].y, 0.0))
			nrm.append(n.normalized())
			var along := len_a[i] * k
			var ar := float(s) / float(sides) * around
			uvs.append(Vector2(along, ar) if grain_up else Vector2(ar, along))
	patch(m, sides, run.size() - 1, pts, nrm, uvs)
	return len_a[len_a.size() - 1]

func cyl(m: StringName, a: Vector3, b: Vector3, r0: float, r1: float, sides: int = 10, caps: bool = true) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.0001:
		return
	var prof := PackedVector2Array([Vector2(r0, 0.0), Vector2(r1, l)])
	if caps:
		var cb := minf(r0, r1) * 0.15
		prof = PackedVector2Array([Vector2(0.0, 0.0), Vector2(maxf(r0 - cb, 0.0), 0.0), Vector2(r0, cb), Vector2(r1, l - cb), Vector2(maxf(r1 - cb, 0.0), l), Vector2(0.0, l)])
	lathe(m, a, prof, sides, _up_to(d / l))

static func _up_to(dir: Vector3) -> Basis:
	if dir.dot(Vector3.UP) < -0.9999:
		return Basis(Vector3.RIGHT, PI)
	return Basis(Quaternion(Vector3.UP, dir))

## Ellipsoid.
func ball(m: StringName, pos: Vector3, r: Vector3, sides: int = 12, rings: int = 7, b: Basis = Basis.IDENTITY) -> void:
	var keep := xf
	xf = xf * Transform3D(b, pos)
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uvs := PackedVector2Array()
	var k := _uvk(m)
	for i in rings + 1:
		var ph := PI * float(i) / float(rings)
		for s in sides + 1:
			var ang := TAU * float(s) / float(sides)
			var d := Vector3(sin(ph) * cos(ang), cos(ph), sin(ph) * sin(ang))
			pts.append(d * r)
			nrm.append((d / r).normalized())
			uvs.append(Vector2(float(s) / float(sides) * maxf(1.0, roundf(TAU * r.x * k)), ph * r.y * k))
	patch(m, rings, sides, pts, nrm, uvs)
	xf = keep

## Round rope / pipe / branch through points, radius r0 -> r1.
func tube(m: StringName, p: PackedVector3Array, r0: float, r1: float = -1.0, sides: int = 6, closed: bool = false) -> void:
	if p.size() < 2:
		return
	if r1 < 0.0:
		r1 = r0
	var k := _uvk(m)
	var around := maxf(1.0, roundf(TAU * r0 * k)) if m != &"rope" else 1.0
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uvs := PackedVector2Array()
	var n_pts := p.size()
	var ref := Vector3.UP
	var t0 := (p[1] - p[0]).normalized()
	if absf(t0.y) > 0.9:
		ref = Vector3.RIGHT
	var side := t0.cross(ref).normalized()
	var ring_s: Array[Vector3] = []
	var ring_u: Array[Vector3] = []
	var lens := PackedFloat32Array([0.0])
	for i in n_pts:
		var a := p[(i - 1 + n_pts) % n_pts] if closed else p[maxi(i - 1, 0)]
		var b := p[(i + 1) % n_pts] if closed else p[mini(i + 1, n_pts - 1)]
		var t := (b - a).normalized()
		side = (side - t * side.dot(t)).normalized() # parallel transport: no twisting
		ring_s.append(side)
		ring_u.append(t.cross(side))
		if i > 0:
			lens.append(lens[i - 1] + p[i].distance_to(p[i - 1]))
	var last := n_pts if closed else n_pts - 1
	for s in sides + 1:
		var ang := TAU * float(s) / float(sides)
		for i in last + 1:
			var ii := i % n_pts
			var n := ring_s[ii] * cos(ang) + ring_u[ii] * sin(ang)
			var r := lerpf(r0, r1, float(i) / float(last))
			pts.append(p[ii] + n * r)
			nrm.append(n)
			var ln := lens[ii] if i < n_pts else lens[n_pts - 1] + p[0].distance_to(p[n_pts - 1])
			uvs.append(Vector2(ln * k, float(s) / float(sides) * around))
	patch(m, sides, last, pts, nrm, uvs)

## Rope hanging between two points.
func rope(a: Vector3, b: Vector3, sag: float, r: float = 0.025, m: StringName = &"rope", segs: int = 8, sides: int = 5) -> void:
	tube(m, sag_line(a, b, sag, segs), r, r, sides)

static func sag_line(a: Vector3, b: Vector3, sag: float, segs: int) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in segs + 1:
		var f := float(i) / float(segs)
		pts.append(a.lerp(b, f) - Vector3(0.0, sag * 4.0 * f * (1.0 - f), 0.0))
	return pts

## Rounds off a hand-placed polyline (Catmull-Rom, n points per span).
static func smooth(p: PackedVector3Array, n: int = 5) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in p.size() - 1:
		for q in n:
			out.append(p[i].cubic_interpolate(p[i + 1], p[maxi(i - 1, 0)], p[mini(i + 2, p.size() - 1)], float(q) / n))
	out.append(p[p.size() - 1])
	return out

func ring(m: StringName, center: Vector3, axis: Vector3, radius: float, r: float, sides: int = 14, tube_sides: int = 6, squash: float = 1.0) -> void:
	var b := _up_to(axis.normalized())
	var pts := PackedVector3Array()
	for i in sides:
		var ang := TAU * float(i) / float(sides)
		pts.append(center + b * Vector3(cos(ang) * radius, 0.0, sin(ang) * radius * squash))
	tube(m, pts, r, r, tube_sides, true)

func chain(a: Vector3, b: Vector3, sag: float, link: float = 0.09, m: StringName = &"iron") -> void:
	var total := a.distance_to(b) + sag
	var n := maxi(int(total / (link * 1.45)), 2)
	var line := sag_line(a, b, sag, n)
	for i in n:
		var d := (line[i + 1] - line[i]).normalized()
		var side := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var ax := side if i % 2 == 0 else d.cross(side).normalized()
		var c := (line[i] + line[i + 1]) * 0.5
		var pts := PackedVector3Array()
		var v := ax.cross(d).normalized()
		for q in 8:
			var ang := TAU * float(q) / 8.0
			pts.append(c + d * cos(ang) * link + v * sin(ang) * link * 0.55)
		tube(m, pts, link * 0.2, link * 0.2, 4, true)

## Parametric smooth surface. pf(u, v) -> Vector3; normals come from the surface itself and face `out` (a point to look away from).
func surf(m: StringName, nu: int, nv: int, pf: Callable, uv_size: Vector2, out_from: Vector3 = Vector3(0, -1.0e5, 0), cf: Callable = Callable()) -> void:
	var pts := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	for j in nv + 1:
		for i in nu + 1:
			pts.append(pf.call(float(i) / nu, float(j) / nv))
			uvs.append(Vector2(float(i) / nu * uv_size.x, float(j) / nv * uv_size.y))
			if cf.is_valid():
				cols.append(cf.call(float(i) / nu, float(j) / nv))
	var w := nu + 1
	for j in nv + 1:
		for i in w:
			var du := pts[j * w + mini(i + 1, nu)] - pts[j * w + maxi(i - 1, 0)]
			var dv := pts[mini(j + 1, nv) * w + i] - pts[maxi(j - 1, 0) * w + i]
			var n := du.cross(dv)
			n = n.normalized() if n.length_squared() > 1.0e-12 else Vector3.UP
			if n.dot(pts[j * w + i] - out_from) < 0.0:
				n = -n
			nrm.append(n)
	patch(m, nv, nu, pts, nrm, uvs, cols)

# ---------------------------------------------------------------- colliders

## Collision shapes gathered next to the geometry: [Shape3D, Transform3D]. Scale of `xf` is baked into the shape.
var solids: Array = []

func _solid(shape: Shape3D, t: Transform3D) -> void:
	solids.append([shape, Transform3D(t.basis.orthonormalized(), t.origin)])

func solid_box(pos: Vector3, size: Vector3, b: Basis = Basis.IDENTITY) -> void:
	var sh := BoxShape3D.new()
	sh.size = size * xf.basis.get_scale().x
	_solid(sh, xf * Transform3D(b, pos))

## Upright cylinder standing on `pos`.
func solid_cyl(pos: Vector3, r: float, h: float) -> void:
	var sh := CylinderShape3D.new()
	sh.radius = r * xf.basis.get_scale().x
	sh.height = h * xf.basis.get_scale().x
	_solid(sh, xf * Transform3D(Basis.IDENTITY, pos + Vector3(0.0, h * 0.5, 0.0)))

## Walkable plank / ramp from a to b (top surface through both points).
func solid_ramp(a: Vector3, b: Vector3, width: float, thick: float = 0.3) -> void:
	var d := b - a
	var x := d.normalized()
	var z := x.cross(Vector3.UP).normalized()
	var bas := Basis(x, z.cross(x), z)
	solid_box((a + b) * 0.5 - bas.y * thick * 0.5, Vector3(d.length(), thick, width), bas)

## Convex collider swept along X from a side profile of (z, y) points. One piece, so ramps and landings meet without a lip.
func solid_profile(x0: float, x1: float, profile: PackedVector2Array) -> void:
	var pts := PackedVector3Array()
	for x: float in [x0, x1]:
		for q: Vector2 in profile:
			pts.append(Vector3(x, q.y, q.x))
	var sh := ConvexPolygonShape3D.new()
	sh.points = pts
	solids.append([sh, Transform3D.IDENTITY])

func commit_solids(body: CollisionObject3D) -> void:
	for s: Array in solids:
		var cs := CollisionShape3D.new()
		cs.shape = s[0]
		cs.transform = s[1]
		body.add_child(cs)
	solids.clear()
