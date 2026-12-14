extends RefCounted
## Plant life of the Biodome Forest (jungle_car_1): the Quaternius trees from the layout (two ancient hero trees with exposed roots,
## moss and glowing knots), the forest outside the glass, fern and grass cover that keeps off the trails and the stream bed, a dense
## rim of ferns against the glass, round bushes, red / violet / orange mushroom clusters, cyan crystal lilies and blue glow bulbs,
## lily pads on the pond, and flytrap plants along the edges. Every plant is generated geometry or a model from the project's packs.

const Mats := preload("res://scripts/biodome_materials.gd")
const Layout := preload("res://scripts/biodome_layout.gd")
const MeshKit := preload("res://scripts/biodome_mesh.gd")
const TREE_DIR := "res://assets/biodome/trees/"
const CYAN := Color(0.3, 0.95, 1.0)
const VIOLET := Color(0.75, 0.35, 1.0)

var L: Layout
var solids: Array ## shared with biodome_props.gd: [centre, radius] of every hard obstacle
var rng := RandomNumberGenerator.new()
var body: StaticBody3D
var _tree_cache: Dictionary = {}
var lights: Array[OmniLight3D] = []

func _init(layout: Layout, shared_solids: Array) -> void:
	L = layout
	solids = shared_solids
	rng.seed = 5150

func build(parent: Node3D, dome) -> void:
	body = StaticBody3D.new()
	body.name = "Trees"
	parent.add_child(body)
	_trees(parent)
	_bushes(parent)
	_ground_cover(parent)
	_mushrooms(parent)
	_glow_flora(parent)
	_lily_pads(parent)
	_edge_flytraps(parent)
	if dome != null:
		var outside := {}
		for nm in ["Pine_1", "Pine_2", "Pine_3", "Pine_5", "Tree_1", "Tree_2", "Tree_8", "Tree_10"]:
			var tm := tree_mesh(nm)
			if tm != null:
				outside[nm] = tm
		dome.build_outside_trees(parent, outside)

# ---------------------------------------------------------------- trees

## The pack's tree with its node transform baked in (so it stands upright at metre scale) and the project's bark / leaf materials.
func tree_mesh(nm: String, hero: bool = false) -> ArrayMesh:
	var key := nm + ("_hero" if hero else "")
	if _tree_cache.has(key):
		return _tree_cache[key]
	var path := TREE_DIR + nm + ".fbx"
	if not ResourceLoader.exists(path):
		_tree_cache[key] = null
		return null
	var inst := (load(path) as PackedScene).instantiate()
	var found := _find_mesh(inst, Transform3D.IDENTITY)
	inst.free()
	if found.is_empty():
		_tree_cache[key] = null
		return null
	var src: Mesh = found[0]
	var xf: Transform3D = found[1]
	var out := ArrayMesh.new()
	var pine := nm.begins_with("Pine")
	var birch := nm.begins_with("DeadBirch")
	for s in src.get_surface_count():
		var sname: String = (src as ArrayMesh).surface_get_name(s) if src is ArrayMesh else ""
		var om := src.surface_get_material(s)
		var tag: String = sname + (om.resource_name if om != null else "")
		var arr := MeshKit.merge([], src.surface_get_arrays(s), xf)
		var mat: Material
		if tag.contains("Bark"):
			mat = Mats.bark(0.9, 0.55, 0.0, Color(0.72, 0.6, 0.5)) if hero else Mats.tree_bark(birch)
		else:
			mat = Mats.leaf_card("Pine_Leaves.png" if pine else "Tree_Leaves.png", Color(0.86, 0.95, 0.8) if pine else Color(0.95, 1.0, 0.9))
		MeshKit.commit(arr, mat, out)
	_tree_cache[key] = out
	return out

func _find_mesh(n: Node, xf: Transform3D) -> Array:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return [(n as MeshInstance3D).mesh, t]
	for c in n.get_children():
		var r := _find_mesh(c, t)
		if not r.is_empty():
			return r
	return []

## Height under the glass at (x, z) with a margin for the canopy's spread.
func _room_above(x: float, z: float, spread: float) -> float:
	var c := Vector3(0.0, 0.0, L.zc())
	var p := Vector3(x, 0.0, z)
	var out := (p - c)
	out.y = 0.0
	var edge := p + (out.normalized() * spread if out.length() > 0.01 else Vector3.ZERO)
	var r := clampf(L.dome_r(edge.x, edge.z), 0.0, 0.999)
	return L.dome_h * sqrt(1.0 - r * r)

## Trunk radius of a baked tree near its base (bark vertices in the lowest metre).
func _trunk_radius(mesh: ArrayMesh) -> float:
	var best := 0.15
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s)
		if m is StandardMaterial3D or (m is ShaderMaterial and String((m as ShaderMaterial).shader.resource_path).contains("bark")):
			var v: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var aabb := mesh.get_aabb()
			var acc := 0.0
			var n := 0
			for p in v:
				if p.y < aabb.position.y + 1.2 and p.y > aabb.position.y + 0.3:
					acc += Vector2(p.x, p.z).length()
					n += 1
			if n > 0:
				best = maxf(best, acc / n)
	return best

func _trees(parent: Node3D) -> void:
	for t: Array in Layout.TREES:
		var nm: String = t[2]
		var hero: bool = t[4]
		var mesh := tree_mesh(nm, hero)
		if mesh == null:
			continue
		var p := L.w(t[0], t[1])
		p.y = L.height(p.x, p.z)
		var aabb := mesh.get_aabb()
		var sc: float = float(t[3]) * L.s
		var spread := maxf(aabb.size.x, aabb.size.z) * 0.5 * sc
		var room := _room_above(p.x, p.z, spread * 0.8) - p.y - 0.6
		if aabb.size.y * sc > room:
			sc = room / aabb.size.y
		var yaw := rng.randf() * TAU
		var mi := MeshInstance3D.new()
		mi.name = "Tree_%s" % nm
		mi.mesh = mesh
		mi.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), p + Vector3(0, -0.12 - aabb.position.y * sc, 0))
		parent.add_child(mi)
		var tr := _trunk_radius(mesh) * sc
		var cyl := CylinderShape3D.new()
		cyl.radius = maxf(tr * 0.9, 0.18)
		cyl.height = 3.0
		var cs := CollisionShape3D.new()
		cs.shape = cyl
		cs.position = p + Vector3(0, 1.4, 0)
		body.add_child(cs)
		solids.append([p, cyl.radius + 0.2])
		if hero:
			_hero_dress(parent, p, maxf(tr, 0.35))

## Exposed roots gripping the ground, a moss collar, and glowing knots on the ancient trees.
func _hero_dress(parent: Node3D, p: Vector3, tr: float) -> void:
	var roots := []
	var n := 9
	for k in n:
		var a := TAU * k / n + rng.randf_range(-0.25, 0.25)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var reach := tr * rng.randf_range(3.0, 5.2)
		var pts := PackedVector3Array()
		for j in 8:
			var t := float(j) / 7.0
			var q := p + dir * (tr * 0.55 + reach * t) + Vector3(0, tr * 1.6 * pow(1.0 - t, 2.2) + 0.05, 0)
			q += Vector3(-dir.z, 0, dir.x) * sin(t * 4.0 + a * 3.0) * tr * 0.35
			var g := L.height(q.x, q.z)
			q.y = maxf(q.y, g - 0.05 * t) if j < 7 else g - 0.15
			if j > 0 and q.y < g + 0.06 and j < 7:
				q.y = g + 0.06 * (1.0 - t)
			pts.append(q)
		roots = MeshKit.merge(roots, MeshKit.tube(MeshKit.smooth(pts, 3), tr * rng.randf_range(0.42, 0.55), tr * 0.06, 8, Color(1, 1, 1, 1), 0.12, rng.randi()))
		# a side root forking off
		if rng.randf() < 0.6:
			var f0 := pts[3]
			var fd := (dir + Vector3(-dir.z, 0, dir.x) * (1.0 if rng.randf() < 0.5 else -1.0)).normalized()
			var fp := PackedVector3Array([f0, f0 + fd * reach * 0.3 + Vector3(0, -0.05, 0), f0 + fd * reach * 0.55 + Vector3(0, -0.2, 0)])
			fp[1].y = maxf(fp[1].y, L.height(fp[1].x, fp[1].z) + 0.04)
			fp[2].y = L.height(fp[2].x, fp[2].z) - 0.1
			roots = MeshKit.merge(roots, MeshKit.tube(MeshKit.smooth(fp, 3), tr * 0.2, tr * 0.04, 6, Color(1, 1, 1, 1), 0.1, rng.randi()))
	var mi := MeshInstance3D.new()
	mi.name = "HeroRoots"
	mi.mesh = MeshKit.commit(roots, Mats.bark(1.0, 0.35, 0.0, Color(0.72, 0.6, 0.5)))
	parent.add_child(mi)
	# glow-knot light on the trunk (the picture's green-lit knots)
	var l := OmniLight3D.new()
	l.light_color = Color(0.45, 1.0, 0.55)
	l.light_energy = 0.6
	l.omni_range = 3.5
	l.position = p + Vector3(0, 2.2, 0)
	parent.add_child(l)
	lights.append(l)

# ---------------------------------------------------------------- bushes

func _bushes(parent: Node3D) -> void:
	var arr := []
	for b: Array in Layout.BUSHES:
		var p := L.w(b[0], b[1])
		var r: float = float(b[2]) * L.s
		p.y = L.height(p.x, p.z)
		_bush_into(arr, p, r)
	# a hedge of bushes in the rim band between the walkable floor and the glass
	var c := Vector3(0, 0, L.zc())
	for k in 64:
		var th := TAU * (k + rng.randf() * 0.6) / 64.0
		var o := L.outline(th, 1.0)
		var f := rng.randf_range(0.9, 0.95)
		var p := c + (o - c) * f
		if L.on_landing(p.x, p.z) or p.z < Layout.EXIT_CLIFF_Z * L.s + 1.0 or absf(p.x) < 4.5 and p.z > (Layout.Z_ENTRY - 6.0) * L.s:
			continue
		if L.glass_dist(p.x, p.z) < 0.6 or L.walkable(p.x, p.z, 0.2):
			continue
		p.y = L.height(p.x, p.z)
		_bush_into(arr, p, rng.randf_range(0.7, 1.25))
	var mi := MeshInstance3D.new()
	mi.name = "Bushes"
	mi.mesh = MeshKit.commit(arr, Mats.leaf_card("Tree_Leaves.png", Color(0.8, 0.95, 0.72)))
	parent.add_child(mi)

func _bush_into(arr: Array, p: Vector3, r: float) -> void:
	var clump := MeshKit.leaf_clump(rng, Vector3(r, r * 0.8, r), int(26 * r * r) + 14, 0.75 * r, Color(1, 1, 1), Vector3(0, r * 0.7, 0))
	MeshKit.merge(arr, clump, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p))
	var inner := MeshKit.leaf_clump(rng, Vector3(r, r * 0.7, r) * 0.55, int(10 * r) + 6, 0.6 * r, Color(0.7, 0.8, 0.65), Vector3(0, r * 0.55, 0))
	MeshKit.merge(arr, inner, Transform3D(Basis.IDENTITY, p))

# ---------------------------------------------------------------- ferns and grass

func _fern_mesh(fronds: int, length: float) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in fronds:
		var a := TAU * f / fronds + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var len := length * rng.randf_range(0.75, 1.1)
		var lift := rng.randf_range(0.55, 0.9)
		var segs := 10
		var prev := Vector3.ZERO
		for k in range(1, segs + 1):
			var t := float(k) / segs
			var p := dir * len * t + Vector3(0, len * lift * sin(t * PI * 0.62) - len * 0.25 * t * t, 0)
			var lw := len * 0.22 * sin(PI * minf(t * 1.15, 1.0)) * (1.0 - t * 0.35)
			var c := Color(0.25, 0.42, 0.16).lerp(Color(0.38, 0.52, 0.2), t)
			# a pair of narrow leaflets per segment, angled forward and drooping at their tips
			var seg_len := prev.distance_to(p)
			var fwd := (p - prev).normalized()
			for sg: float in [-1.0, 1.0]:
				var root := prev.lerp(p, 0.5)
				var tip := root + side * sg * lw + fwd * lw * 0.45 - Vector3(0, lw * 0.3, 0)
				var mid := root.lerp(tip, 0.45)
				var q := [root, mid + fwd * seg_len * 0.42, tip, mid - fwd * seg_len * 0.42]
				var uv := [Vector2(0.5, 0.0), Vector2(1.0, 0.45), Vector2(0.5, 1.0), Vector2(0.0, 0.45)]
				for v in [0, 1, 2, 0, 2, 3]:
					var cc := c
					cc.a = t
					st.set_color(cc)
					st.set_normal(Vector3.UP)
					st.set_uv(uv[v])
					st.add_vertex(q[v])
			# the rachis itself
			var rq := [prev - side * 0.008, p, p - side * 0.005]
			for v in [0, 1, 2]:
				st.set_color(Color(0.3, 0.42, 0.2, t))
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(0.5, 0.5))
				st.add_vertex(rq[v])
			prev = p
	return st.commit_to_arrays()

func _grass_mesh(blades: int, h: float) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in blades:
		var a := rng.randf() * TAU
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var base := dir * rng.randf_range(0.0, 0.08)
		var hh := h * rng.randf_range(0.6, 1.2)
		var lean := rng.randf_range(0.15, 0.45)
		var w := 0.035
		var pts: Array[Vector3] = []
		for k in 4:
			var t := float(k) / 3.0
			pts.append(base + dir * hh * lean * t * t + Vector3(0, hh * t, 0))
		var c := Color(0.3, 0.45, 0.17).lerp(Color(0.48, 0.52, 0.24), rng.randf())
		for k in 3:
			var t0 := float(k) / 3.0
			var t1 := float(k + 1) / 3.0
			var w0 := w * (1.0 - t0)
			var w1 := w * (1.0 - t1)
			var q := [pts[k] - side * w0, pts[k] + side * w0, pts[k + 1] + side * w1, pts[k + 1] - side * w1]
			var uv := [Vector2(0, t0), Vector2(1, t0), Vector2(1, t1), Vector2(0, t1)]
			var aa := [t0, t0, t1, t1]
			for v in [0, 1, 2, 0, 2, 3]:
				var cc: Color = c * (0.75 + 0.35 * float(aa[v]))
				cc.a = aa[v]
				st.set_color(cc)
				st.set_normal(Vector3.UP)
				st.set_uv(uv[v])
				st.add_vertex(q[v])
	return st.commit_to_arrays()

func _blocked(x: float, z: float, pad: float) -> bool:
	for s: Array in solids:
		var c: Vector3 = s[0]
		if Vector2(x - c.x, z - c.z).length() < float(s[1]) * 0.8 + pad:
			return true
	return false

func _ground_cover(parent: Node3D) -> void:
	var ferns: Array[Transform3D] = []
	var grass: Array[Transform3D] = []
	var x0 := -L.a()
	var z0 := L.zc() - L.b()
	var tries := 0
	while (ferns.size() < 620 or grass.size() < 1700) and tries < 26000:
		tries += 1
		var x := rng.randf_range(x0, -x0)
		var z := rng.randf_range(z0, L.zc() + L.b())
		var r := L.dome_r(x, z)
		if r > 0.985 or z < Layout.EXIT_CLIFF_Z * L.s + 0.3:
			continue
		if L.on_landing(x, z) and z > (Layout.Z_ENTRY - 3.8) * L.s:
			continue
		var tw := L.trail_w(x, z)
		var wt := L.wet(x, z)
		if tw > 0.22 or wt > 0.05:
			continue
		var rim := not L.walkable(x, z)
		var clump := L.noise2(x * 2.3 + 17.0, z * 2.3)
		var y := L.height(x, z)
		if _blocked(x, z, 0.1):
			continue
		var want_fern := rim or clump > 0.05 or (tw > 0.05 and rng.randf() < 0.35)
		if want_fern and ferns.size() < 620:
			if not rim and rng.randf() < 0.35:
				continue
			var sc := rng.randf_range(0.7, 1.25) * (1.25 if rim else 1.0)
			ferns.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(x, y - 0.03, z)))
		elif grass.size() < 1700:
			var sc2 := rng.randf_range(0.7, 1.3) * (0.7 if tw > 0.05 else 1.0)
			grass.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc2), Vector3(x, y - 0.02, z)))
	# bank reeds where the brook runs flat
	for i in range(0, L.stream_pts.size() - 1, 2):
		var sp := L.stream_pts[i]
		var nx := L.stream_pts[i + 1] - sp
		var side := Vector3(-nx.z, 0.0, nx.x).normalized()
		for sg: float in [-1.0, 1.0]:
			if rng.randf() < 0.45:
				continue
			var q: Vector3 = sp + side * sg * (L.stream_hw[i] + rng.randf_range(0.5, 1.1))
			if L.trail_w(q.x, q.z) > 0.15 or _blocked(q.x, q.z, 0.0) or L.wet(q.x, q.z) > 0.3:
				continue
			grass.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1.0, 1.8, 1.0) * rng.randf_range(0.8, 1.2)), Vector3(q.x, L.height(q.x, q.z) - 0.02, q.z)))
	var fern_mat := Mats.plant(0.0, Color.BLACK, 0.7)
	var grass_mat := Mats.plant(0.0, Color.BLACK, 1.0)
	_multi(parent, "Ferns", MeshKit.commit(_fern_mesh(6, 0.85), fern_mat), ferns, false)
	_multi(parent, "Grass", MeshKit.commit(_grass_mesh(9, 0.42), grass_mat), grass, false)

func _multi(parent: Node3D, nm: String, mesh: Mesh, xfs: Array[Transform3D], shadows: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nm
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)

# ---------------------------------------------------------------- mushrooms

## Triangle with its winding chosen so it faces `out` (Godot front faces wind clockwise).
static func _tri_out(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, out: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(out) > 0.0:
		var t := b
		b = c
		c = t
		var tn := nb
		nb = nc
		nc = tn
	for e in [[a, na], [b, nb], [c, nc]]:
		st.set_color(col)
		st.set_normal(e[1])
		st.set_uv(Vector2(e[0].x + e[0].z, e[0].y))
		st.add_vertex(e[0])

## Lathe a (radius, height) profile around Y. Profiles run bottom to top (outward is to the right of the direction of travel).
static func _lathe(st: SurfaceTool, prof: Array, sides: int, xf: Transform3D, col: Color, col_under: Color = Color(0, 0, 0, 0)) -> void:
	var n := prof.size()
	var nrm2: Array[Vector2] = []
	for i in n:
		var t: Vector2 = (prof[mini(i + 1, n - 1)] as Vector2) - (prof[maxi(i - 1, 0)] as Vector2)
		nrm2.append(Vector2(t.y, -t.x).normalized())
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		for i in n - 1:
			var ps := []
			var ns := []
			for e in [[i, a0], [i, a1], [i + 1, a1], [i + 1, a0]]:
				var pr: Vector2 = prof[e[0]]
				var nr: Vector2 = nrm2[e[0]]
				ps.append(xf * Vector3(cos(e[1]) * pr.x, pr.y, sin(e[1]) * pr.x))
				ns.append((xf.basis * Vector3(cos(e[1]) * nr.x, nr.y, sin(e[1]) * nr.x)).normalized())
			var out: Vector3 = (ns[0] + ns[1] + ns[2] + ns[3])
			var c := col if col_under.a == 0.0 or nrm2[i].y > -0.3 else col_under
			_tri_out(st, ps[0], ps[1], ps[2], ns[0], ns[1], ns[2], out, c)
			_tri_out(st, ps[0], ps[2], ps[3], ns[0], ns[2], ns[3], out, c)

func _mushroom(st: SurfaceTool, p: Vector3, h: float, capr: float, kind: int, tilt: Vector3) -> void:
	var basis := Basis(tilt.normalized(), tilt.length()) if tilt.length() > 0.001 else Basis.IDENTITY
	basis = basis * Basis(Vector3.UP, rng.randf() * TAU)
	var xf := Transform3D(basis, p)
	var stem_col := Color(0.92, 0.88, 0.78) if kind != 1 else Color(0.78, 0.74, 0.9)
	var sr := capr * 0.22
	_lathe(st, [Vector2(sr * 1.25, -0.05), Vector2(sr * 1.1, h * 0.3), Vector2(sr * 0.95, h * 0.8), Vector2(sr * 0.9, h)], 8, xf, stem_col)
	var cap_col: Color = [Color(0.75, 0.12, 0.08), Color(0.62, 0.3, 0.85), Color(0.9, 0.45, 0.12)][kind]
	var gill := Color(0.85, 0.78, 0.66) if kind != 1 else Color(0.55, 0.4, 0.8)
	var ch := capr * (0.55 if kind != 2 else 0.4)
	var prof := [Vector2(0.0, h + ch), Vector2(capr * 0.45, h + ch * 0.93), Vector2(capr * 0.8, h + ch * 0.62), Vector2(capr, h + ch * 0.2),
		Vector2(capr * 0.97, h + ch * 0.02), Vector2(capr * 0.6, h + ch * 0.05), Vector2(sr * 0.9, h + ch * 0.08)]
	prof.reverse() # under the cap, out to the rim, then over the top
	_lathe(st, prof, 12, xf, cap_col, gill)
	if kind != 2:
		# pale spots on the cap
		for k in rng.randi_range(4, 8):
			var a := rng.randf() * TAU
			var rr := capr * rng.randf_range(0.15, 0.8)
			var t := rr / capr
			var y := h + ch * (1.0 - t * t * 0.85) + 0.004
			var c := xf * Vector3(cos(a) * rr, y, sin(a) * rr)
			var nrm := (xf.basis * Vector3(cos(a) * t, 1.0, sin(a) * t)).normalized()
			var u := nrm.cross(Vector3.RIGHT if absf(nrm.x) < 0.9 else Vector3.FORWARD).normalized()
			var v := nrm.cross(u)
			var sr2 := capr * rng.randf_range(0.07, 0.13)
			var spot := Color(0.98, 0.95, 0.88) if kind == 0 else Color(0.9, 0.8, 1.0)
			for j in 6:
				var b0 := TAU * j / 6.0
				var b1 := TAU * (j + 1) / 6.0
				_tri_out(st, c, c + (u * cos(b0) + v * sin(b0)) * sr2, c + (u * cos(b1) + v * sin(b1)) * sr2, nrm, nrm, nrm, nrm, spot)

func _mushrooms(parent: Node3D) -> void:
	var sts := [SurfaceTool.new(), SurfaceTool.new(), SurfaceTool.new()]
	for s: SurfaceTool in sts:
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lit := 0
	for m: Array in Layout.MUSHROOMS:
		var c := L.w(m[0], m[1])
		var kind: int = m[2]
		var big := rng.randf_range(0.9, 1.35)
		for k in int(m[3]):
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.0, 0.65) * (1.0 if k > 0 else 0.0)
			var p := c + Vector3(cos(a) * d, 0.0, sin(a) * d)
			p.y = L.height(p.x, p.z)
			var s := (big if k == 0 else rng.randf_range(0.35, 0.8)) * L.s
			var h := rng.randf_range(0.22, 0.34) * s * (1.4 if kind == 1 else 1.0)
			var capr := rng.randf_range(0.13, 0.2) * s * (1.3 if kind == 0 else 1.0)
			_mushroom(sts[kind], p, h, capr, kind, Vector3(rng.randf_range(-0.2, 0.2), 0.0, rng.randf_range(-0.2, 0.2)))
		if kind == 1 and lit < 3:
			var l := OmniLight3D.new()
			l.light_color = VIOLET
			l.light_energy = 0.7
			l.omni_range = 2.6
			l.position = c + Vector3(0, L.height(c.x, c.z) + 0.5, 0)
			parent.add_child(l)
			lights.append(l)
			lit += 1
	for kind in 3:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.55
		if kind == 1:
			mat.emission_enabled = true
			mat.emission = VIOLET
			mat.emission_energy_multiplier = 0.9
		var mi := MeshInstance3D.new()
		mi.name = ["RedMushrooms", "GlowMushrooms", "OrangeMushrooms"][kind]
		mi.mesh = (sts[kind] as SurfaceTool).commit()
		mi.material_override = mat
		parent.add_child(mi)

# ---------------------------------------------------------------- glowing flora

func _crystal_lily(st: SurfaceTool, p: Vector3, s: float) -> void:
	var petals := rng.randi_range(5, 7)
	for k in petals:
		var a := TAU * k / petals + rng.randf_range(-0.15, 0.15)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var len := s * rng.randf_range(0.32, 0.45)
		var up := rng.randf_range(0.7, 1.1)
		var base := p + Vector3(0, 0.02, 0)
		var mid := base + (dir * 0.45 + Vector3(0, up * 0.6, 0)) * len
		var tip := base + (dir * 0.95 + Vector3(0, up, 0)) * len
		var w := len * 0.22
		# two faces meeting along a crease, like a cut crystal petal
		var q := [[base, mid - side * w, tip, Vector2(0, 0), Vector2(0, 0.5), Vector2(0.5, 1)], [base, tip, mid + side * w, Vector2(0.5, 0), Vector2(0.5, 1), Vector2(1, 0.5)]]
		for tri: Array in q:
			for v in 3:
				var c := Color(0.55, 0.85, 1.0, 0.35)
				st.set_color(c)
				st.set_normal((dir + Vector3(0, 0.6, 0)).normalized())
				st.set_uv(tri[3 + v])
				st.add_vertex(tri[v])
	# leaves at the base
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var len := s * 0.5
		var q := [p, p + dir * len * 0.5 + side * len * 0.15 + Vector3(0, 0.06, 0), p + dir * len, p + dir * len * 0.5 - side * len * 0.15 + Vector3(0, 0.06, 0)]
		var uvs := [Vector2(0.5, 0), Vector2(1, 0.5), Vector2(0.5, 1), Vector2(0, 0.5)]
		for v in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(0.2, 0.42, 0.32, 0.5))
			st.set_normal(Vector3.UP)
			st.set_uv(uvs[v] * Vector2(1, 0.3))
			st.add_vertex(q[v])

func _glow_flora(parent: Node3D) -> void:
	var lily := SurfaceTool.new()
	lily.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stalks := []
	var bulbs := SurfaceTool.new()
	bulbs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for g: Array in Layout.GLOW:
		var c := L.w(g[0], g[1])
		c.y = L.height(c.x, c.z)
		if int(g[2]) == 0:
			for k in rng.randi_range(2, 4):
				var a := rng.randf() * TAU
				var p := c + Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.7) * (0.0 if k == 0 else 1.0)
				p.y = L.height(p.x, p.z)
				_crystal_lily(lily, p, rng.randf_range(0.7, 1.15) * L.s)
		else:
			for k in rng.randi_range(5, 8):
				var a := rng.randf() * TAU
				var p := c + Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.5)
				p.y = L.height(p.x, p.z)
				var h := rng.randf_range(0.2, 0.55)
				var top := p + Vector3(rng.randf_range(-0.08, 0.08), h, rng.randf_range(-0.08, 0.08))
				MeshKit.merge(stalks, MeshKit.tube(PackedVector3Array([p, p.lerp(top, 0.5) + Vector3(0.03, 0, 0), top]), 0.014, 0.008, 5, Color(0.25, 0.45, 0.35, 0.6)))
				var r := rng.randf_range(0.04, 0.075)
				var prof := []
				for j in 7:
					var t := PI * j / 6.0
					prof.append(Vector2(sin(t) * r, -cos(t) * r * 1.2 + r))
				_lathe(bulbs, prof, 8, Transform3D(Basis.IDENTITY, top), Color(0.4, 0.75, 1.0))
		if n % 2 == 0:
			var l := OmniLight3D.new()
			l.light_color = CYAN if int(g[2]) == 0 else Color(0.35, 0.6, 1.0)
			l.light_energy = 0.75
			l.omni_range = 2.8
			l.position = c + Vector3(0, 0.45, 0)
			parent.add_child(l)
			lights.append(l)
		n += 1
	var lm := MeshInstance3D.new()
	lm.name = "CrystalLilies"
	lm.mesh = lily.commit()
	var lmat := Mats.plant(2.2, CYAN, 0.4)
	lmat.set_shader_parameter("gloss", 0.2)
	lm.material_override = lmat
	parent.add_child(lm)
	var sm := MeshInstance3D.new()
	sm.name = "GlowBulbStalks"
	sm.mesh = MeshKit.commit(stalks, Mats.plant(0.0, Color.BLACK, 0.6))
	parent.add_child(sm)
	var bm := MeshInstance3D.new()
	bm.name = "GlowBulbs"
	bm.mesh = bulbs.commit()
	bm.material_override = Mats.neon(Color(0.35, 0.7, 1.0), 2.5)
	parent.add_child(bm)

# ---------------------------------------------------------------- pond and edges

func _lily_pads(parent: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := L.pond_center()
	var rad := L.pond_radius()
	for k in 7:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.75
		var p := c + Vector3(cos(a) * rad.x * d, -0.12, sin(a) * rad.y * d)
		var r := rng.randf_range(0.14, 0.26)
		var notch := rng.randf() * TAU
		var seg := 14
		for j in seg:
			var a0 := notch + 0.35 + (TAU - 0.7) * j / seg
			var a1 := notch + 0.35 + (TAU - 0.7) * (j + 1) / seg
			var q := [p + Vector3(0, 0.004, 0), p + Vector3(cos(a0) * r, 0, sin(a0) * r), p + Vector3(cos(a1) * r, 0, sin(a1) * r)]
			for v in 3:
				st.set_color(Color(0.3, 0.5, 0.2, 0.15))
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(0.5 + (q[v].x - p.x) / r * 0.5, (q[v] - p).length() / r))
				st.add_vertex(q[v])
	var mi := MeshInstance3D.new()
	mi.name = "LilyPads"
	mi.mesh = st.commit()
	mi.material_override = Mats.plant(0.0, Color.BLACK, 0.1)
	parent.add_child(mi)

## Decorative flytrap plants in the fern rim (the Tech Flytraps are the enemies; these are their wild cousins).
func _edge_flytraps(parent: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var placed := 0
	var c := Vector3(0, 0, L.zc())
	var tries := 0
	while placed < 12 and tries < 400:
		tries += 1
		var th := rng.randf() * TAU
		var o := L.outline(th, 1.0)
		var p := c + (o - c) * rng.randf_range(0.88, 0.93)
		if L.walkable(p.x, p.z) or L.on_landing(p.x, p.z) or p.z < Layout.EXIT_CLIFF_Z * L.s + 1.0 or L.wet(p.x, p.z) > 0.0:
			continue
		p.y = L.height(p.x, p.z)
		var heads := rng.randi_range(2, 4)
		for k in heads:
			var a := rng.randf() * TAU
			var h := rng.randf_range(0.35, 0.75)
			var base := p + Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.25)
			var top := base + Vector3(cos(a) * 0.15, h, sin(a) * 0.15)
			_trap_head(st, base, top, Vector3(cos(a), 0.35, sin(a)).normalized(), rng.randf_range(0.11, 0.17))
		placed += 1
	var mi := MeshInstance3D.new()
	mi.name = "WildFlytraps"
	mi.mesh = st.commit()
	mi.material_override = Mats.plant(0.0, Color.BLACK, 0.5)
	parent.add_child(mi)

func _trap_head(st: SurfaceTool, base: Vector3, top: Vector3, facing: Vector3, r: float) -> void:
	# stem: a narrow ribbon pair
	var side := facing.cross(Vector3.UP).normalized()
	for sd: Vector3 in [side, (top - base).normalized().cross(side).normalized()]:
		var q := [base - sd * 0.015, base + sd * 0.015, top + sd * 0.01, top - sd * 0.01]
		for v in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color(0.3, 0.5, 0.2, float(v) * 0.1))
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.5, 0.5))
			st.add_vertex(q[v])
	# two cupped jaws opening upward, red inside, green outside, with teeth along the rims
	var up := facing.cross(side).normalized()
	for jaw: float in [-1.0, 1.0]:
		var open := 0.6
		var seg := 8
		var axis_out := (up * cos(open) * jaw + facing * sin(open)).normalized()
		var rim: Array[Vector3] = []
		for j in seg + 1:
			var t := PI * j / seg
			var p := top + side * cos(t) * r + axis_out * sin(t) * r * 1.25
			rim.append(p)
		for j in seg:
			for layer in 2:
				var off := (axis_out * -0.006) if layer == 0 else Vector3.ZERO
				var col := Color(0.75, 0.15, 0.25, 0.9) if layer == 0 else Color(0.35, 0.55, 0.22, 0.9)
				var q := [top + off, rim[j] + off, rim[j + 1] + off]
				for v in 3:
					st.set_color(col)
					st.set_normal(axis_out)
					st.set_uv(Vector2(0.5, 0.2 if v == 0 else 1.0))
					st.add_vertex(q[v])
			# teeth
			var mid := (rim[j] + rim[j + 1]) * 0.5
			var outw := (mid - top).normalized()
			var tq := [rim[j], rim[j + 1], mid + outw * r * 0.35 + axis_out * r * 0.1]
			for v in 3:
				st.set_color(Color(0.9, 0.9, 0.7, 0.9))
				st.set_normal(axis_out)
				st.set_uv(Vector2(0.5, 1.0))
				st.add_vertex(tq[v])
