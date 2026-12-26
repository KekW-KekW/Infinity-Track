extends RefCounted
## Lava Car (lava_car_1) geometry kit: code-built meshes for the volcanic train cavern. Static helpers only, called by
## lava_car_1.gd. Rock pillars / ledges are faceted, jittered prisms (no boxes) with convex colliders; steel ribs are swept
## I-beam profiles; walkways are cut-out grating decks on framed trusses with pipe railings; chains are MultiMesh links.
## All materials come from lava_materials.gd.

const LavaMaterials := preload("res://scripts/lava_materials.gd")

# ---------------------------------------------------------------- basic mesh helpers

static func add_mesh(parent: Node, mesh: Mesh, mat: Material, xf: Transform3D, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat != null:
		mi.material_override = mat
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func box(parent: Node, xf: Transform3D, size: Vector3, mat: Material, shadows: bool = true) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return add_mesh(parent, bm, mat, xf, shadows)

## Invisible solid box (collision only).
static func collider_box(parent: Node, xf: Transform3D, size: Vector3) -> StaticBody3D:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	sb.transform = xf
	parent.add_child(sb)
	return sb

## Basis whose local Y runs along `dir` (for cylinders between two points).
static func basis_y_along(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var up := Vector3.UP if absf(y.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var x := y.cross(up).normalized()
	var z := x.cross(y)
	return Basis(x, y, z)

## Basis for a deck running from A to B: local -Z points along the run, X across it, Y is the deck's up.
static func basis_run(dir: Vector3) -> Basis:
	var f := dir.normalized()
	var r := f.cross(Vector3.UP)
	if r.length_squared() < 0.0001:
		r = Vector3.RIGHT
	r = r.normalized()
	var u := r.cross(f)
	return Basis(r, u, -f)

static func cyl_between(parent: Node, a: Vector3, b: Vector3, radius: float, mat: Material, sides: int = 10, shadows: bool = true) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = maxf(a.distance_to(b), 0.001)
	cm.radial_segments = sides
	cm.rings = 1
	return add_mesh(parent, cm, mat, Transform3D(basis_y_along(b - a), (a + b) * 0.5), shadows)

# ---------------------------------------------------------------- rock

## Rounded-rectangle (superellipse) outline with radial jitter, counter-clockwise in x/z.
static func rock_outline(hx: float, hz: float, exponent: float, count: int, rng: RandomNumberGenerator, jitter: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in count:
		var a := TAU * float(i) / float(count)
		var ca := cos(a)
		var sa := sin(a)
		var x := hx * signf(ca) * pow(absf(ca), 2.0 / exponent)
		var z := hz * signf(sa) * pow(absf(sa), 2.0 / exponent)
		var j := 1.0 + rng.randf_range(-jitter, jitter)
		pts.append(Vector2(x * j, z * j))
	return pts

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

## Faceted rock prism: flat walkable top at y = 0 (local), bevelled lip, jagged flaring sides down to `-depth`.
## Returns {"mesh": ArrayMesh, "hull": PackedVector3Array} (hull points for a convex collider).
static func rock_prism(outline: PackedVector2Array, depth: float, rng: RandomNumberGenerator, flare: float = 1.18, layers: int = 4, bevel: float = 0.16, side_jitter: float = 0.14) -> Dictionary:
	var n := outline.size()
	var c := Vector2.ZERO
	for p in outline:
		c += p
	c /= float(n)
	var rings: Array = []
	var cap := PackedVector3Array()
	var lip := PackedVector3Array()
	for p in outline:
		var d: Vector2 = p - c
		var dl := maxf(d.length(), 0.001)
		var inset: Vector2 = p - d / dl * minf(bevel, dl * 0.4)
		cap.append(Vector3(inset.x, 0.0, inset.y))
		lip.append(Vector3(p.x, -bevel * 0.85, p.y))
	rings.append(cap)
	rings.append(lip)
	for L in range(1, layers + 1):
		var t := float(L) / float(layers)
		var ring := PackedVector3Array()
		var y := lerpf(-bevel * 0.85, -depth, t)
		var s := lerpf(1.0, flare, t * t)
		for i in n:
			var p: Vector2 = outline[i]
			var d := p - c
			var r := 1.0 + rng.randf_range(-side_jitter, side_jitter) * (0.4 + t)
			var q := c + d * s * r
			ring.append(Vector3(q.x, y + rng.randf_range(-0.12, 0.12) * (1.0 if L < layers else 0.0), q.y))
		rings.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cc := Vector3(c.x, 0.0, c.y)
	for i in n:
		var j := (i + 1) % n
		_tri(st, cc, cap[j], cap[i])
	for k in rings.size() - 1:
		var a: PackedVector3Array = rings[k]
		var b: PackedVector3Array = rings[k + 1]
		for i in n:
			var j := (i + 1) % n
			_tri(st, a[i], a[j], b[j])
			_tri(st, a[i], b[j], b[i])
	st.generate_normals()
	var hull := PackedVector3Array()
	hull.append_array(cap)
	hull.append_array(lip)
	var last: PackedVector3Array = rings[rings.size() - 1]
	for p in last:
		hull.append(Vector3(p.x, -minf(depth, 1.6), p.z) if depth > 1.6 else p)
	return {"mesh": st.commit(), "hull": hull}

## Places a rock prism with its flat top centred at `top` (world). solid = convex collider matching the top.
static func rock(parent: Node, top: Vector3, outline: PackedVector2Array, depth: float, rng: RandomNumberGenerator, mat: Material, solid: bool, flare: float = 1.18, yaw: float = 0.0) -> Node3D:
	var data := rock_prism(outline, depth, rng, flare)
	var holder: Node3D
	if solid:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := ConvexPolygonShape3D.new()
		sh.points = data["hull"]
		cs.shape = sh
		sb.add_child(cs)
		holder = sb
	else:
		holder = Node3D.new()
	holder.position = top
	holder.rotation.y = yaw
	parent.add_child(holder)
	add_mesh(holder, data["mesh"], mat, Transform3D.IDENTITY, true)
	return holder

## Small loose rubble chunk (decor, no collision): a squashed, randomly rotated faceted prism.
static func rubble(parent: Node, pos: Vector3, size: float, rng: RandomNumberGenerator, mat: Material) -> void:
	var ol := rock_outline(size, size * rng.randf_range(0.6, 1.0), 2.2, 6, rng, 0.25)
	var data := rock_prism(ol, size * rng.randf_range(0.6, 1.0), rng, 1.1, 2, size * 0.25, 0.2)
	var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3))
	add_mesh(parent, data["mesh"], mat, Transform3D(b, pos + Vector3(0.0, size * 0.35, 0.0)), false)

# ---------------------------------------------------------------- swept profiles (ribs, arches, skins)

## Sweeps a rectangle along `path`. At each point the rectangle spans `side` (constant) by +-w/2 and the per-point
## `normals[i]` from h0 to h1. UV.x = metres along the path, UV.y = metres around the profile.
static func sweep_rect(path: PackedVector3Array, normals: PackedVector3Array, side: Vector3, w: float, h0: float, h1: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners: Array = []
	var dist := PackedFloat32Array()
	var acc := 0.0
	for i in path.size():
		if i > 0:
			acc += path[i].distance_to(path[i - 1])
		dist.append(acc)
		var p: Vector3 = path[i]
		var nn: Vector3 = normals[i]
		var s := side * (w * 0.5)
		corners.append([p - s + nn * h0, p + s + nn * h0, p + s + nn * h1, p - s + nn * h1])
	var vs := [0.0, w, w + (h1 - h0), w * 2.0 + (h1 - h0), (w + h1 - h0) * 2.0]
	for i in path.size() - 1:
		var a: Array = corners[i]
		var b: Array = corners[i + 1]
		for k in 4:
			var k2 := (k + 1) % 4
			var u0: float = dist[i]
			var u1: float = dist[i + 1]
			var v0: float = vs[k]
			var v1: float = vs[k + 1]
			st.set_uv(Vector2(u0, v0)); st.add_vertex(a[k])
			st.set_uv(Vector2(u0, v1)); st.add_vertex(a[k2])
			st.set_uv(Vector2(u1, v1)); st.add_vertex(b[k2])
			st.set_uv(Vector2(u0, v0)); st.add_vertex(a[k])
			st.set_uv(Vector2(u1, v1)); st.add_vertex(b[k2])
			st.set_uv(Vector2(u1, v0)); st.add_vertex(b[k])
	st.generate_normals()
	return st.commit()

## Extrudes a 2D profile (x, y) along Z from z0 to z1 as a single skin. UV = (z metres, profile metres).
static func extrude_profile(profile: PackedVector2Array, z0: float, z1: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var acc := 0.0
	for i in profile.size() - 1:
		var p: Vector2 = profile[i]
		var q: Vector2 = profile[i + 1]
		var l := p.distance_to(q)
		var a := Vector3(p.x, p.y, z0)
		var b := Vector3(q.x, q.y, z0)
		var c := Vector3(q.x, q.y, z1)
		var d := Vector3(p.x, p.y, z1)
		st.set_uv(Vector2(z0, acc)); st.add_vertex(a)
		st.set_uv(Vector2(z0, acc + l)); st.add_vertex(b)
		st.set_uv(Vector2(z1, acc + l)); st.add_vertex(c)
		st.set_uv(Vector2(z0, acc)); st.add_vertex(a)
		st.set_uv(Vector2(z1, acc + l)); st.add_vertex(c)
		st.set_uv(Vector2(z1, acc)); st.add_vertex(d)
		acc += l
	st.generate_normals()
	return st.commit()

## Flat bulkhead filling a closed 2D profile at plane z (triangle fan from the centroid). UV = metres.
static func profile_cap(profile: PackedVector2Array, z: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Vector2.ZERO
	for p in profile:
		c += p
	c /= float(profile.size())
	for i in profile.size():
		var p: Vector2 = profile[i]
		var q: Vector2 = profile[(i + 1) % profile.size()]
		st.set_uv(c); st.add_vertex(Vector3(c.x, c.y, z))
		st.set_uv(p); st.add_vertex(Vector3(p.x, p.y, z))
		st.set_uv(q); st.add_vertex(Vector3(q.x, q.y, z))
	st.generate_normals()
	return st.commit()

## Steel I-beam rib following a 2D profile (x, y) at plane z. inward_ref = point the web points toward.
static func i_beam_rib(parent: Node, profile: PackedVector2Array, z: float, depth: float, flange: float, mat: Material, inward_ref: Vector2) -> void:
	var path := PackedVector3Array()
	var nrm := PackedVector3Array()
	for i in profile.size():
		var p: Vector2 = profile[i]
		var prev: Vector2 = profile[maxi(i - 1, 0)]
		var nxt: Vector2 = profile[mini(i + 1, profile.size() - 1)]
		var t := (nxt - prev).normalized()
		var n2 := Vector2(-t.y, t.x)
		if n2.dot(inward_ref - p) < 0.0:
			n2 = -n2
		path.append(Vector3(p.x, p.y, z))
		nrm.append(Vector3(n2.x, n2.y, 0.0))
	var side := Vector3(0.0, 0.0, 1.0)
	add_mesh(parent, sweep_rect(path, nrm, side, flange, 0.0, 0.07), mat, Transform3D.IDENTITY)
	add_mesh(parent, sweep_rect(path, nrm, side, 0.09, 0.07, depth - 0.07), mat, Transform3D.IDENTITY)
	add_mesh(parent, sweep_rect(path, nrm, side, flange, depth - 0.07, depth), mat, Transform3D.IDENTITY)

# ---------------------------------------------------------------- walkways

## Grating deck plane (cut-out holes) of width x length, centred at local origin, facing +Y. Visual only.
static func grating(parent: Node, xf: Transform3D, width: float, length: float) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = Vector2(width, length)
	var mi := add_mesh(parent, pm, LavaMaterials.grating_material(), xf, true)
	mi.set_instance_shader_parameter("size", Vector2(width, length))
	return mi

## Pipe railing from a to b (deck-level points); posts about every 1.4 m, top + mid rails. solid adds a thin blocker.
static func railing(parent: Node, a: Vector3, b: Vector3, height: float, solid: bool) -> void:
	var iron := LavaMaterials.iron_material()
	var run_len := a.distance_to(b)
	var posts := maxi(int(ceil(run_len / 1.4)), 1)
	for i in posts + 1:
		var p := a.lerp(b, float(i) / float(posts))
		cyl_between(parent, p, p + Vector3(0.0, height, 0.0), 0.035, iron, 8)
		cyl_between(parent, p + Vector3(0.0, -0.02, 0.0), p + Vector3(0.0, 0.03, 0.0), 0.07, iron, 8, false)
	var up := Vector3(0.0, height, 0.0)
	cyl_between(parent, a + up, b + up, 0.032, iron, 8)
	cyl_between(parent, a + up * 0.52, b + up * 0.52, 0.026, iron, 8)
	if solid and run_len > 0.05:
		var mid := (a + b) * 0.5 + up * 0.5
		var bas := basis_run(b - a)
		collider_box(parent, Transform3D(bas, mid), Vector3(0.08, height, run_len))

## Framed grating deck between points A and B (deck-top centre line), with side channels, cross members and a solid
## collider. Returns the Node3D frame (local -Z runs from A to B).
static func walkway(parent: Node, a: Vector3, b: Vector3, width: float, steel: Material) -> Node3D:
	var run_len := a.distance_to(b)
	var root := StaticBody3D.new()
	root.transform = Transform3D(basis_run(b - a), (a + b) * 0.5)
	parent.add_child(root)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(width, 0.2, run_len)
	cs.shape = sh
	cs.position = Vector3(0.0, -0.1, 0.0)
	root.add_child(cs)
	grating(root, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.005, 0.0)), width - 0.1, run_len)
	for s in [-1.0, 1.0]:
		var x: float = s * (width * 0.5 - 0.04)
		box(root, Transform3D(Basis.IDENTITY, Vector3(x, -0.14, 0.0)), Vector3(0.09, 0.28, run_len), steel)
		box(root, Transform3D(Basis.IDENTITY, Vector3(x + s * 0.03, -0.02, 0.0)), Vector3(0.16, 0.04, run_len), steel)
	var cross := maxi(int(run_len / 0.9), 1)
	for i in cross + 1:
		var z := lerpf(-run_len * 0.5 + 0.05, run_len * 0.5 - 0.05, float(i) / float(cross))
		box(root, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.12, z)), Vector3(width - 0.1, 0.07, 0.06), steel, false)
	return root

## Steel trestle leg from the deck underside down into the lava, with a diagonal brace.
static func trestle(parent: Node, top: Vector3, bottom_y: float, across: Vector3, half_width: float, steel: Material) -> void:
	var l := top - across * half_width
	var r := top + across * half_width
	var lb := Vector3(l.x, bottom_y, l.z) - across * 0.25
	var rb := Vector3(r.x, bottom_y, r.z) + across * 0.25
	for pair in [[l, lb], [r, rb]]:
		var p0: Vector3 = pair[0]
		var p1: Vector3 = pair[1]
		var mid := (p0 + p1) * 0.5
		box(parent, Transform3D(basis_y_along(p1 - p0), mid), Vector3(0.14, p0.distance_to(p1), 0.14), steel)
	var lh := l.lerp(lb, 0.45)
	var rh := r.lerp(rb, 0.45)
	box(parent, Transform3D(basis_y_along(rh - lh), (lh + rh) * 0.5), Vector3(0.08, lh.distance_to(rh), 0.08), steel, false)
	box(parent, Transform3D(basis_y_along(rb - l), (l + rb) * 0.5), Vector3(0.07, l.distance_to(rb), 0.07), steel, false)
	box(parent, Transform3D(basis_y_along(lb - r), (r + lb) * 0.5), Vector3(0.07, r.distance_to(lb), 0.07), steel, false)

## Broken walkway end: a torn beam stub bent down and a dangling grating flap. at = deck edge centre, dir = run direction.
static func broken_end(parent: Node, at: Vector3, dir: Vector3, width: float, steel: Material, rng: RandomNumberGenerator) -> void:
	var f := Vector3(dir.x, 0.0, dir.z).normalized()
	var r := f.cross(Vector3.UP).normalized()
	for s in [-1.0, 1.0]:
		var base: Vector3 = at + r * (float(s) * (width * 0.5 - 0.05)) + Vector3(0.0, -0.14, 0.0)
		var drop := rng.randf_range(0.35, 0.8)
		var tip := base + f * rng.randf_range(0.35, 0.6) + Vector3(0.0, -drop, 0.0)
		box(parent, Transform3D(basis_y_along(tip - base), (base + tip) * 0.5), Vector3(0.09, base.distance_to(tip), 0.26), steel)
	var flap_b := basis_run(f) * Basis(Vector3.RIGHT, -rng.randf_range(0.7, 1.1))
	var flap := grating(parent, Transform3D(flap_b, at + f * 0.05 + Vector3(0.0, -0.32, 0.0)), width * rng.randf_range(0.5, 0.7), 0.6)
	flap.position += f * 0.15

# ---------------------------------------------------------------- chains / hooks

## Appends link transforms for a chain hanging between a and b with sag (m) to `out`.
static func chain_links(out: Array, a: Vector3, b: Vector3, sag: float, link_len: float = 0.13) -> void:
	var pts := PackedVector3Array()
	var steps := 24
	for i in steps + 1:
		var t := float(i) / float(steps)
		var p := a.lerp(b, t)
		p.y -= sag * 4.0 * t * (1.0 - t)
		pts.append(p)
	var flip := false
	for i in steps:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var seg := p0.distance_to(p1)
		var d := (p1 - p0).normalized()
		var k := 0.0
		while k < seg:
			var pos := p0 + d * k
			var ref := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
			var a1 := d.cross(ref).normalized()
			var ax := a1 if not flip else d.cross(a1).normalized()
			var bas := Basis(d * 1.45, ax, d.cross(ax))
			out.append(Transform3D(bas, pos))
			flip = not flip
			k += link_len
	return

## One MultiMesh for every chain link in the car.
static func chain_multimesh(parent: Node, xforms: Array) -> void:
	if xforms.is_empty():
		return
	var tm := TorusMesh.new()
	tm.inner_radius = 0.032
	tm.outer_radius = 0.068
	tm.rings = 8
	tm.ring_segments = 6
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tm
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = LavaMaterials.iron_material()
	parent.add_child(mmi)

## Crane hook hanging at `pos` (top of the shank): shank, eye, and a curled hook made of short segments.
static func hook(parent: Node, pos: Vector3, scale: float = 1.0) -> void:
	var iron := LavaMaterials.iron_material()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.05 * scale
	tm.outer_radius = 0.1 * scale
	add_mesh(parent, tm, iron, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), pos))
	var shank_top := pos + Vector3(0.0, -0.08, 0.0) * scale
	var shank_bot := pos + Vector3(0.0, -0.42, 0.0) * scale
	cyl_between(parent, shank_top, shank_bot, 0.045 * scale, iron, 8)
	box(parent, Transform3D(Basis.IDENTITY, pos + Vector3(0.0, -0.2, 0.0) * scale), Vector3(0.16, 0.18, 0.1) * scale, iron)
	var c := shank_bot + Vector3(0.16, 0.0, 0.0) * scale
	var r := 0.16 * scale
	var prev := shank_bot
	for i in range(1, 9):
		var a := PI + float(i) / 8.0 * PI * 1.35
		var p := c + Vector3(cos(a) * r, sin(a) * r, 0.0)
		cyl_between(parent, prev, p, 0.04 * scale * (1.0 - float(i) * 0.06), iron, 8)
		prev = p

# ---------------------------------------------------------------- lava falls

## Molten curtain pouring over a lip at `top` toward `out` (horizontal), down to y = bottom_y. Returns the mesh.
static func lava_fall(parent: Node, top: Vector3, out: Vector3, width: float, bottom_y: float) -> MeshInstance3D:
	var o := Vector3(out.x, 0.0, out.z).normalized()
	var across := o.cross(Vector3.UP).normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 18
	var h := top.y - bottom_y
	var rows: Array = []
	var total := 0.0
	var prev_c := top
	for i in steps + 1:
		var u := float(i) / float(steps)
		var outward := 0.65 * sqrt(u) + 0.35 * u
		var c := top + o * outward + Vector3(0.0, -h * pow(u, 1.12), 0.0)
		if i > 0:
			total += c.distance_to(prev_c)
		prev_c = c
		var w := width * (1.0 + u * 0.3) * 0.5
		rows.append([c - across * w, c + across * w, total])
	for i in steps:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		var v0: float = float(a[2]) / maxf(total, 0.01)
		var v1: float = float(b[2]) / maxf(total, 0.01)
		st.set_normal(o); st.set_uv(Vector2(0.0, v0)); st.add_vertex(a[0])
		st.set_normal(o); st.set_uv(Vector2(1.0, v0)); st.add_vertex(a[1])
		st.set_normal(o); st.set_uv(Vector2(1.0, v1)); st.add_vertex(b[1])
		st.set_normal(o); st.set_uv(Vector2(0.0, v0)); st.add_vertex(a[0])
		st.set_normal(o); st.set_uv(Vector2(1.0, v1)); st.add_vertex(b[1])
		st.set_normal(o); st.set_uv(Vector2(0.0, v1)); st.add_vertex(b[0])
	var mi := add_mesh(parent, st.commit(), LavaMaterials.lava_fall_material(), Transform3D.IDENTITY, false)
	mi.set_instance_shader_parameter("fall_len", total)
	return mi

# ---------------------------------------------------------------- particles

static func _curve(points: Array) -> Curve:
	var c := Curve.new()
	for p in points:
		c.add_point(p)
	return c

## Rising embers over a box area.
static func embers(parent: Node, center: Vector3, extents: Vector3, amount: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 5.5
	p.preprocess = 5.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	p.direction = Vector3.UP
	p.spread = 30.0
	p.gravity = Vector3(0.0, 0.32, 0.0)
	p.initial_velocity_min = 0.35
	p.initial_velocity_max = 1.4
	p.damping_min = 0.05
	p.damping_max = 0.2
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	p.scale_amount_curve = _curve([Vector2(0.0, 0.2), Vector2(0.15, 1.0), Vector2(1.0, 0.0)])
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1.0, 0.85, 0.4, 1.0), Color(1.0, 0.55, 0.12, 1.0), Color(0.9, 0.25, 0.05, 0.8), Color(0.5, 0.08, 0.02, 0.0)])
	p.color_ramp = g
	var qm := QuadMesh.new()
	qm.size = Vector2(0.07, 0.07)
	qm.material = LavaMaterials.particle_material(Color(2.0, 1.1, 0.4), true)
	p.mesh = qm
	p.position = center
	parent.add_child(p)
	return p

## Soft steam / smoke column.
static func steam(parent: Node, pos: Vector3, radius: float, amount: int = 14, rise: float = 1.1) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 4.2
	p.preprocess = 4.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 14.0
	p.gravity = Vector3(0.0, 0.18, 0.0)
	p.initial_velocity_min = rise * 0.6
	p.initial_velocity_max = rise
	p.angular_velocity_min = -20.0
	p.angular_velocity_max = 20.0
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.5
	p.scale_amount_curve = _curve([Vector2(0.0, 0.35), Vector2(1.0, 2.4)])
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.65, 1.0])
	g.colors = PackedColorArray([Color(0.75, 0.6, 0.5, 0.0), Color(0.7, 0.62, 0.56, 0.3), Color(0.45, 0.42, 0.4, 0.16), Color(0.3, 0.3, 0.3, 0.0)])
	p.color_ramp = g
	var qm := QuadMesh.new()
	qm.size = Vector2(1.3, 1.3)
	qm.material = LavaMaterials.particle_material(Color(1, 1, 1), false)
	p.mesh = qm
	p.position = pos
	parent.add_child(p)
	return p

## Constant molten splash (base of a lava fall).
static func splash(parent: Node, pos: Vector3, width: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 28
	p.lifetime = 0.9
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(width * 0.5, 0.05, 0.4)
	p.direction = Vector3.UP
	p.spread = 40.0
	p.gravity = Vector3(0.0, -9.0, 0.0)
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 3.6
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	g.colors = PackedColorArray([Color(1.0, 0.85, 0.4, 1.0), Color(1.0, 0.45, 0.08, 1.0), Color(0.5, 0.1, 0.02, 0.0)])
	p.color_ramp = g
	var qm := QuadMesh.new()
	qm.size = Vector2(0.12, 0.12)
	qm.material = LavaMaterials.particle_material(Color(2.0, 1.0, 0.35), true)
	p.mesh = qm
	p.position = pos
	parent.add_child(p)
	return p

## One-shot burst (lava sizzle, impacts, fireball explosions). Frees itself.
static func burst(parent: Node, pos: Vector3, col: Color, amount: int, speed: float, size: float = 0.1) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = 0.8
	p.direction = Vector3.UP
	p.spread = 70.0
	p.gravity = Vector3(0.0, -7.5, 0.0)
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1.0, 0.9, 0.5, 1.0), col, Color(col.r * 0.4, col.g * 0.2, col.b * 0.1, 0.0)])
	p.color_ramp = g
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	qm.material = LavaMaterials.particle_material(Color(2.0, 1.0, 0.35), true)
	p.mesh = qm
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.get_tree().create_timer(1.4).timeout.connect(p.queue_free)
