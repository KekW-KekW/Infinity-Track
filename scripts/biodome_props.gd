extends RefCounted
## Built props of the Biodome Forest (jungle_car_1): boulders, waterfall lips and the rock cliff around the EXIT, stepping stones,
## the two wooden footbridges, fallen logs and stumps, the rusted airlock the player arrives through (with its landing, stairs,
## pipes and a supply crate), the rock-framed EXIT bulkhead with cyan light strips, the drain where the brook leaves the dome, and
## the invisible boundary at the foot of the planted rim. All geometry is generated (biodome_mesh.gd) and batched per material.

const Mats := preload("res://scripts/biodome_materials.gd")
const Layout := preload("res://scripts/biodome_layout.gd")
const MeshKit := preload("res://scripts/biodome_mesh.gd")
const AMBER := Color(1.0, 0.55, 0.15)
const CYAN := Color(0.25, 0.95, 1.0)

var L: Layout
var rng := RandomNumberGenerator.new()
var body: StaticBody3D
var _rock_arr := []
var _steel_arr := []
var _rust_arr := []
var _timber_arr := []
var _bark_arr := []
var _end_arr := []
var _dark_arr := []

## Filled by build(): what the car needs to drive the doors and the EXIT.
var exit_z: float = 0.0
var exit_door_l: Node3D
var exit_door_r: Node3D
var exit_lights: Array[OmniLight3D] = []
var exit_strips: Array[StandardMaterial3D] = []
var exit_sign_pos := Vector3.ZERO
var start_pos := Vector3.ZERO
var entry_lights: Array[OmniLight3D] = []
var solids: Array = [] ## [Vector3 centre, radius] of every boulder / trunk-sized obstacle, for the Forest Monster and the flora scatter

func _init(layout: Layout) -> void:
	L = layout
	rng.seed = 31337

func build(parent: Node3D) -> void:
	body = StaticBody3D.new()
	body.name = "Props"
	parent.add_child(body)
	_boulders()
	_fall_rocks()
	_stepping_stones()
	for br: Array in Layout.BRIDGE_ENDS:
		_bridge(br)
	for lg: Array in Layout.LOGS:
		_log(lg)
	for st: Array in Layout.STUMPS:
		_stump(st)
	_airlock(parent)
	_exit_bulkhead(parent)
	_drain()
	_boundary()
	_commit(parent, _rock_arr, Mats.rock(1.0), "Rocks", true)
	_commit(parent, _steel_arr, Mats.steel(Color(0.62, 0.65, 0.66)), "Steel", true)
	_commit(parent, _rust_arr, Mats.steel(Color(0.85, 0.8, 0.75), true), "RustedSteel", true)
	_commit(parent, _timber_arr, Mats.timber(), "Timber", true)
	_commit(parent, _bark_arr, Mats.bark(0.9, 0.0), "Wood", true)
	_commit(parent, _end_arr, Mats.wood_end(), "WoodEnds", false)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.02, 0.025, 0.03)
	dark.roughness = 0.9
	_commit(parent, _dark_arr, dark, "Recesses", false)

func _commit(parent: Node3D, arr: Array, mat: Material, nm: String, shadows: bool) -> void:
	if arr.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = MeshKit.commit(arr, mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func _shape(shape: Shape3D, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = xf
	body.add_child(cs)

# ---------------------------------------------------------------- rocks

## One boulder: visual into the rock batch, convex collider, footprint into `solids`.
## Rock collision straight from the rock's own vertices (every 3rd one is plenty for a hull). Mesh.create_convex_shape with simplify cost
## ~60 ms a rock and made the car hitch for seconds on entry.
func _hull(arr: Array) -> ConvexPolygonShape3D:
	var src: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var pts := PackedVector3Array()
	for i in range(0, src.size(), 3):
		pts.append(src[i])
	var sh := ConvexPolygonShape3D.new()
	sh.points = pts
	return sh

func rock_at(p: Vector3, radius: Vector3, sink: float = 0.3, solid: bool = true, tint: float = 1.0) -> void:
	var arr := MeshKit.boulder(rng.randi(), radius, 2, 0.26)
	var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p + Vector3(0.0, radius.y * (1.0 - sink) - radius.y * 0.35, 0.0))
	var cols := PackedColorArray()
	var c := Color(tint, tint, tint) * rng.randf_range(0.85, 1.1)
	for v in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
		cols.append(c)
	arr[Mesh.ARRAY_COLOR] = cols
	_rock_arr = MeshKit.merge(_rock_arr, arr, xf)
	if solid:
		_shape(_hull(arr), xf)
		solids.append([p, maxf(radius.x, radius.z)])

func _boulders() -> void:
	for r: Array in Layout.ROCKS:
		var p := L.w(r[0], r[1])
		var rad: float = float(r[2]) * L.s
		p.y = L.height(p.x, p.z)
		rock_at(p, Vector3(rad, rad * float(r[3]), rad * rng.randf_range(0.8, 1.15)))
		# a few loose stones around the big ones
		if rad > 0.8:
			for k in rng.randi_range(1, 3):
				var a := rng.randf() * TAU
				var q := p + Vector3(cos(a), 0.0, sin(a)) * rad * rng.randf_range(1.1, 1.5)
				q.y = L.height(q.x, q.z)
				var sr := rng.randf_range(0.18, 0.35)
				rock_at(q, Vector3(sr, sr * 0.6, sr), 0.35, false)

## Rocks at every waterfall lip and in the plunge pool, plus pebbles along the banks.
func _fall_rocks() -> void:
	var st: Array = Layout.STREAM
	for k in st.size() - 1:
		var drop: float = float(st[k][2]) - float(st[k + 1][2])
		var a0 := L.w(st[k][0], st[k][1])
		var a1 := L.w(st[k + 1][0], st[k + 1][1])
		var d := Vector3(a1.x - a0.x, 0.0, a1.z - a0.z).normalized()
		var side := Vector3(-d.z, 0.0, d.x)
		var hw: float = float(st[k][3]) * L.s
		if drop >= 0.18:
			var lip := a0.lerp(a1, 0.55)
			for sgn: float in [-1.0, 1.0]:
				var q: Vector3 = lip + side * sgn * (hw + rng.randf_range(0.1, 0.5))
				q.y = L.height(q.x, q.z)
				var rr := rng.randf_range(0.7, 1.0) * maxf(drop, 0.5)
				rock_at(q, Vector3(rr, rr * 0.9, rr * 0.8), 0.4)
			# a lip stone mid-stream the water pours around, and boulders in the plunge pool
			var mid := lip + side * rng.randf_range(-0.3, 0.3) * hw
			mid.y = L.height(mid.x, mid.z)
			rock_at(mid, Vector3(0.45, 0.35, 0.4), 0.5, false)
			for j in 2:
				var pp := a0.lerp(a1, 0.85) + side * (rng.randf_range(-0.9, 0.9) * hw)
				pp.y = L.height(pp.x, pp.z)
				rock_at(pp, Vector3(0.35, 0.28, 0.3), 0.5, false)
		# bank pebbles
		for j in 3:
			var t := rng.randf()
			var sgn2 := -1.0 if rng.randf() < 0.5 else 1.0
			var q2 := a0.lerp(a1, t) + side * sgn2 * (hw + rng.randf_range(-0.1, 0.4))
			if L.trail_w(q2.x, q2.z) > 0.3:
				continue
			q2.y = L.height(q2.x, q2.z)
			var sr := rng.randf_range(0.12, 0.3)
			rock_at(q2, Vector3(sr, sr * 0.55, sr * 0.9), 0.4, false)

func _stepping_stones() -> void:
	var f0 := L.wv(Layout.FORD_ENDS[0])
	var f1 := L.wv(Layout.FORD_ENDS[1])
	var n := 7
	for k in n:
		var t := (float(k) + 0.5) / n
		var p := f0.lerp(f1, t)
		var d := (f1 - f0).normalized()
		p += Vector3(-d.z, 0.0, d.x) * rng.randf_range(-0.15, 0.15)
		var r := rng.randf_range(0.36, 0.46)
		var top := 0.04
		var arr := MeshKit.boulder(rng.randi(), Vector3(r, 0.3, r * 0.9), 2, 0.12, 0.2)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(p.x, top - 0.3 * 0.82, p.z))
		_rock_arr = MeshKit.merge(_rock_arr, arr, xf)
		_shape(_hull(arr), xf)

# ---------------------------------------------------------------- bridges

func _bridge(br: Array) -> void:
	var a := L.wv(br[1])
	var b := L.wv(br[2])
	var rails: bool = br[3]
	a.y = L.height(a.x, a.z)
	b.y = L.height(b.x, b.z)
	var d := b - a
	var len := Vector2(d.x, d.z).length()
	var fwd := Vector3(d.x, 0.0, d.z).normalized()
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var width := 1.6 if rails else 1.35
	var rise := 0.42 if rails else 0.22
	var deck_y := func(t: float) -> float: return lerpf(a.y, b.y, t) + rise * sin(PI * t) + 0.08
	var n := int(len / 0.25)
	for k in n:
		var t := (float(k) + 0.5) / n
		var p := a.lerp(b, t)
		p.y = deck_y.call(t)
		var slope := (float(deck_y.call(minf(t + 0.02, 1.0))) - float(deck_y.call(maxf(t - 0.02, 0.0)))) / (len * 0.04)
		var basis := Basis.looking_at(fwd + Vector3(0, slope, 0), Vector3.UP)
		basis = basis.rotated(basis.y, rng.randf_range(-0.04, 0.04))
		var pw := rng.randf_range(0.2, 0.23)
		var plank_len := width + rng.randf_range(-0.06, 0.08)
		_timber_arr = MeshKit.merge(_timber_arr, MeshKit.chamfer_box(Vector3(plank_len, 0.06, pw), 0.015), Transform3D(basis, p + Vector3(0, rng.randf_range(-0.01, 0.01), 0)))
	# stringers under the deck, following the arch
	for sgn: float in [-0.38, 0.38]:
		var pts := PackedVector3Array()
		for k in 13:
			var t := float(k) / 12.0
			var p := a.lerp(b, t) + side * sgn * width
			p.y = float(deck_y.call(t)) - 0.12
			pts.append(p)
		var prof := PackedVector2Array([Vector2(-0.07, -0.1), Vector2(0.07, -0.1), Vector2(0.07, 0.08), Vector2(-0.07, 0.08)])
		_timber_arr = MeshKit.merge(_timber_arr, MeshKit.sweep(pts, prof))
	if rails:
		var posts := 5
		for sgn: float in [-1.0, 1.0]:
			var top := PackedVector3Array()
			for k in posts:
				var t := float(k) / (posts - 1)
				var p := a.lerp(b, t) + side * sgn * (width * 0.5 - 0.06)
				p.y = deck_y.call(t)
				_timber_arr = MeshKit.merge(_timber_arr, MeshKit.chamfer_box(Vector3(0.1, 0.95, 0.1), 0.02), Transform3D(Basis(Vector3.UP, rng.randf_range(-0.05, 0.05)), p + Vector3(0, 0.42, 0)))
				top.append(p + Vector3(0, 0.9, 0))
			var smooth := MeshKit.smooth(top, 4)
			_timber_arr = MeshKit.merge(_timber_arr, MeshKit.sweep(smooth, PackedVector2Array([Vector2(-0.05, -0.04), Vector2(0.05, -0.04), Vector2(0.05, 0.04), Vector2(-0.05, 0.04)])))
			var mid := PackedVector3Array()
			for q in smooth:
				mid.append(q - Vector3(0, 0.42, 0))
			_timber_arr = MeshKit.merge(_timber_arr, MeshKit.sweep(mid, PackedVector2Array([Vector2(-0.035, -0.03), Vector2(0.035, -0.03), Vector2(0.035, 0.03), Vector2(-0.035, 0.03)])))
			# rail collision so nobody walks off the side into the water
			var rc := BoxShape3D.new()
			rc.size = Vector3(0.12, 1.0, len)
			_shape(rc, Transform3D(Basis.looking_at(fwd, Vector3.UP), a.lerp(b, 0.5) + side * sgn * (width * 0.5 - 0.06) + Vector3(0, rise + 0.5, 0)))
	# walkable deck collision: one convex hull under the arch (the top of an arch is convex), so there is no seam at the crest to
	# catch a foot on; the ends run 0.5 m under the banks so there is no lip either
	var hull := PackedVector3Array()
	var low := minf(a.y, b.y) - 0.45
	for k in 17:
		var t := float(k) / 16.0
		var p := a.lerp(b, t)
		p.y = float(deck_y.call(t)) + 0.03
		for sgn: float in [-1.0, 1.0]:
			hull.append(p + side * sgn * width * 0.5)
			hull.append(Vector3(p.x, low, p.z) + side * sgn * width * 0.5)
	for e: Vector3 in [a - fwd * 0.5, b + fwd * 0.5]:
		for sgn: float in [-1.0, 1.0]:
			hull.append(e + side * sgn * width * 0.5 + Vector3(0, -0.06, 0))
			hull.append(Vector3(e.x, low, e.z) + side * sgn * width * 0.5)
	var deck_shape := ConvexPolygonShape3D.new()
	deck_shape.points = hull
	_shape(deck_shape, Transform3D.IDENTITY)
	# end abutment stones
	for e: Vector3 in [a, b]:
		for sgn: float in [-1.0, 1.0]:
			var q: Vector3 = e + side * sgn * (width * 0.5 + 0.3) - fwd * (0.15 if e == a else -0.15)
			q.y = L.height(q.x, q.z)
			rock_at(q, Vector3(0.32, 0.3, 0.3), 0.4, false)

# ---------------------------------------------------------------- logs and stumps

func _log(lg: Array) -> void:
	var a := L.wv(lg[0])
	var b := L.wv(lg[1])
	var r: float = float(lg[2]) * L.s
	a.y = L.height(a.x, a.z) + r * 0.8
	b.y = L.height(b.x, b.z) + r * 0.8
	var pts := PackedVector3Array()
	var d := b - a
	var side := Vector3(-d.z, 0.0, d.x).normalized()
	for k in 12:
		var t := float(k) / 11.0
		pts.append(a.lerp(b, t) + side * sin(t * PI) * 0.12)
	var arr := MeshKit.tube(pts, r, r * 0.8, 12, Color(1, 1, 1, 1), 0.08, rng.randi())
	_bark_arr = MeshKit.merge(_bark_arr, arr)
	_end_cap(a, (a - b).normalized(), r)
	_end_cap(b, (b - a).normalized(), r * 0.8)
	# snapped branch stubs, one still holding a twig
	for k in 3:
		var t := rng.randf_range(0.2, 0.85)
		var p := a.lerp(b, t)
		var dir := (side * (1.0 if k % 2 == 0 else -1.0) + Vector3(0, 0.8, 0) + d.normalized() * 0.4).normalized()
		var stub := PackedVector3Array([p, p + dir * r * 1.6, p + dir * r * 2.4 + Vector3(0, 0.1, 0)])
		_bark_arr = MeshKit.merge(_bark_arr, MeshKit.tube(stub, r * 0.32, r * 0.12, 6))
	var cap := CapsuleShape3D.new()
	cap.radius = r * 0.95
	cap.height = a.distance_to(b) + r
	_shape(cap, Transform3D(Basis.looking_at(d.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5), (a + b) * 0.5))
	solids.append([(a + b) * 0.5, a.distance_to(b) * 0.4])

func _end_cap(p: Vector3, out: Vector3, r: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var u := out.cross(Vector3.UP).normalized()
	if u.length() < 0.1:
		u = Vector3.RIGHT
	var v := out.cross(u).normalized()
	var seg := 14
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var q := [p + out * 0.01, p + (u * cos(a1) + v * sin(a1)) * r * 0.97, p + (u * cos(a0) + v * sin(a0)) * r * 0.97]
		var uv := [Vector2(0.5, 0.5), Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5), Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5)]
		if ((q[1] - q[0]) as Vector3).cross(q[2] - q[0]).dot(out) > 0.0: # front faces wind clockwise
			q = [q[0], q[2], q[1]]
			uv = [uv[0], uv[2], uv[1]]
		for i in 3:
			st.set_normal(out)
			st.set_uv(uv[i])
			st.add_vertex(q[i])
	_end_arr = MeshKit.merge(_end_arr, st.commit_to_arrays())

func _stump(sp: Array) -> void:
	var p := L.w(sp[0], sp[1])
	var r: float = float(sp[2]) * L.s
	p.y = L.height(p.x, p.z)
	var h := r * 1.5
	var pts := PackedVector3Array()
	for k in 6:
		pts.append(p + Vector3(0, -0.15 + h * k / 5.0, 0))
	var sc := PackedFloat32Array([r * 1.45, r * 1.15, r * 1.02, r, r * 0.98, r * 0.96])
	_bark_arr = MeshKit.merge(_bark_arr, MeshKit.sweep(pts, MeshKit.circle(14), PackedVector3Array(), sc))
	_end_cap(p + Vector3(0, h - 0.15, 0), Vector3.UP, r * 0.96)
	_roots(p, r, 6, 1.4)
	var cyl := CylinderShape3D.new()
	cyl.radius = r * 1.1
	cyl.height = h
	_shape(cyl, Transform3D(Basis.IDENTITY, p + Vector3(0, h * 0.5 - 0.1, 0)))
	solids.append([p, r * 1.4])

## Exposed roots spreading from a trunk base into the ground.
func _roots(p: Vector3, r: float, n: int, reach: float) -> void:
	for k in n:
		var a := TAU * k / n + rng.randf_range(-0.3, 0.3)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var pts := PackedVector3Array()
		var len := r * reach * rng.randf_range(1.6, 2.6)
		for j in 6:
			var t := float(j) / 5.0
			var q := p + dir * (r * 0.7 + len * t) + Vector3(0, r * 0.55 * (1.0 - t) * (1.0 - t) - 0.06 * t, 0)
			q += Vector3(-dir.z, 0, dir.x) * sin(t * 3.0 + a) * 0.12
			q.y = maxf(q.y, L.height(q.x, q.z) - 0.08 * t) if t > 0.0 else q.y
			pts.append(q)
		_bark_arr = MeshKit.merge(_bark_arr, MeshKit.tube(pts, r * 0.32, r * 0.05, 7, Color(1, 1, 1, 1), 0.1, rng.randi()))

# ---------------------------------------------------------------- airlock (entrance)

func _airlock(parent: Node3D) -> void:
	var z_face := (Layout.DOME_ZC + Layout.DOME_B) * L.s - 0.75
	var deck_y := 0.45
	var cx := 0.0
	# octagonal housing pushing out through the glass
	var oct := PackedVector2Array()
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		oct.append(Vector2(cos(a) * 2.35, sin(a) * 2.35))
	var tube_pts := PackedVector3Array([Vector3(cx, deck_y + 1.85, z_face - 0.05), Vector3(cx, deck_y + 1.85, z_face + 5.5)])
	_rust_arr = MeshKit.merge(_rust_arr, MeshKit.sweep(tube_pts, oct, PackedVector3Array([Vector3.UP, Vector3.UP])))
	# heavy chamfered frame ring with rivet plates
	var ring_in := PackedVector2Array()
	var ring_out := PackedVector2Array()
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		ring_in.append(Vector2(cos(a) * 1.65, sin(a) * 1.65))
		ring_out.append(Vector2(cos(a) * 2.6, sin(a) * 2.6))
	_frame_ring(Vector3(cx, deck_y + 1.85, z_face - 0.12), ring_in, ring_out, 0.34, _rust_arr)
	# door leaves (closed behind the player), panel seams, small viewport, hazard sill
	for sgn: float in [-1.0, 1.0]:
		_steel_arr = MeshKit.merge(_steel_arr, MeshKit.chamfer_box(Vector3(1.6, 3.2, 0.16), 0.04), Transform3D(Basis.IDENTITY, Vector3(cx + sgn * 0.81, deck_y + 1.75, z_face + 0.12)))
		for j in 3:
			_steel_arr = MeshKit.merge(_steel_arr, MeshKit.chamfer_box(Vector3(1.2, 0.08, 0.05), 0.02), Transform3D(Basis.IDENTITY, Vector3(cx + sgn * 0.81, deck_y + 0.8 + j * 0.95, z_face + 0.02)))
	_dark_arr = MeshKit.merge(_dark_arr, MeshKit.chamfer_box(Vector3(0.04, 3.2, 0.05), 0.01), Transform3D(Basis.IDENTITY, Vector3(cx, deck_y + 1.75, z_face + 0.02)))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(1.0, 0.62, 0.25)
	glass.emission_enabled = true
	glass.emission = AMBER
	glass.emission_energy_multiplier = 1.2
	var port := MeshInstance3D.new()
	port.mesh = MeshKit.commit(MeshKit.chamfer_box(Vector3(0.5, 0.28, 0.04), 0.06), glass)
	port.position = Vector3(cx, deck_y + 2.55, z_face - 0.0)
	parent.add_child(port)
	_hazard(parent, Vector3(cx, deck_y + 0.012, z_face - 0.45), Vector2(2.9, 0.5))
	# amber light strips either side of the hatch (glowing in the picture)
	var amber := Mats.neon(AMBER, 4.0)
	for sgn: float in [-1.0, 1.0]:
		var strip := MeshInstance3D.new()
		strip.mesh = MeshKit.commit(MeshKit.chamfer_box(Vector3(0.12, 1.1, 0.08), 0.03), amber)
		strip.position = Vector3(cx + sgn * 2.05, deck_y + 1.95, z_face - 0.5)
		parent.add_child(strip)
		var l := OmniLight3D.new()
		l.light_color = AMBER
		l.light_energy = 0.7
		l.omni_range = 3.2
		l.position = Vector3(cx + sgn * 2.05, deck_y + 2.2, z_face - 0.75)
		parent.add_child(l)
		entry_lights.append(l)
	var top := MeshInstance3D.new()
	top.mesh = MeshKit.commit(MeshKit.chamfer_box(Vector3(0.9, 0.1, 0.08), 0.03), amber)
	top.position = Vector3(cx, deck_y + 3.95, z_face - 0.5)
	parent.add_child(top)
	# grated landing and stairs down to the forest floor
	var deck_len := 2.6
	var deck_c := Vector3(cx, deck_y - 0.06, z_face - deck_len * 0.5)
	_steel_arr = MeshKit.merge(_steel_arr, MeshKit.chamfer_box(Vector3(4.2, 0.12, deck_len), 0.03), Transform3D(Basis.IDENTITY, deck_c))
	for k in 9:
		_dark_arr = MeshKit.merge(_dark_arr, MeshKit.chamfer_box(Vector3(3.9, 0.02, 0.07), 0.005), Transform3D(Basis.IDENTITY, Vector3(cx, deck_y + 0.005, z_face - 0.25 - k * 0.27)))
	for sgn: float in [-1.9, 1.9]:
		_rust_arr = MeshKit.merge(_rust_arr, MeshKit.chamfer_box(Vector3(0.16, deck_y + 0.3, 0.16), 0.03), Transform3D(Basis.IDENTITY, Vector3(cx + sgn, (deck_y - 0.3) * 0.5, z_face - deck_len + 0.1)))
	var steps := 3
	var step_h := deck_y / (steps + 1)
	# Space Nomad starts at the foot of the stairs, facing into the dome
	start_pos = Vector3(cx, L.height(cx, z_face - deck_len - steps * 0.32 - 1.2) + 0.05, z_face - deck_len - steps * 0.32 - 1.2)
	for k in steps:
		var sz := z_face - deck_len - 0.18 - k * 0.32
		_steel_arr = MeshKit.merge(_steel_arr, MeshKit.chamfer_box(Vector3(2.4, 0.07, 0.34), 0.02), Transform3D(Basis.IDENTITY, Vector3(cx, deck_y - step_h * (k + 1), sz)))
	# handrails along the landing and stairs
	for sgn: float in [-1.0, 1.0]:
		var rail := PackedVector3Array([
			Vector3(cx + sgn * 1.25, deck_y - step_h * steps + 0.95, z_face - deck_len - 0.18 - (steps - 1) * 0.32),
			Vector3(cx + sgn * 1.25, deck_y + 0.95, z_face - deck_len),
			Vector3(cx + sgn * 2.0, deck_y + 0.95, z_face - deck_len + 0.1),
			Vector3(cx + sgn * 2.0, deck_y + 0.95, z_face - 0.4)])
		_steel_arr = MeshKit.merge(_steel_arr, MeshKit.tube(rail, 0.035, 0.035, 8))
		for q in rail:
			_steel_arr = MeshKit.merge(_steel_arr, MeshKit.tube(PackedVector3Array([q, q - Vector3(0, 0.95 if q.y > deck_y + 0.5 else 0.95, 0)]), 0.03, 0.03, 6))
	# collision: deck, stair ramp, side walls, the closed door
	var deck_box := BoxShape3D.new()
	deck_box.size = Vector3(4.2, deck_y + 0.4, deck_len)
	_shape(deck_box, Transform3D(Basis.IDENTITY, Vector3(cx, (deck_y - 0.4) * 0.5, z_face - deck_len * 0.5)))
	var ramp_len := steps * 0.32 + 0.4
	var ramp := BoxShape3D.new()
	ramp.size = Vector3(2.4, 0.1, sqrt(ramp_len * ramp_len + deck_y * deck_y))
	var ang := atan2(deck_y, ramp_len)
	_shape(ramp, Transform3D(Basis(Vector3.RIGHT, -ang), Vector3(cx, deck_y * 0.5 - 0.05, z_face - deck_len - ramp_len * 0.5)))
	for sgn: float in [-1.0, 1.0]:
		var wall := BoxShape3D.new()
		wall.size = Vector3(0.2, 2.0, deck_len + 0.2)
		_shape(wall, Transform3D(Basis.IDENTITY, Vector3(cx + sgn * 2.05, deck_y + 1.0, z_face - deck_len * 0.5)))
		var rail_wall := BoxShape3D.new()
		rail_wall.size = Vector3(0.15, 1.2, ramp_len)
		_shape(rail_wall, Transform3D(Basis(Vector3.RIGHT, -ang), Vector3(cx + sgn * 1.27, deck_y * 0.5 + 0.6, z_face - deck_len - ramp_len * 0.5)))
	var door := BoxShape3D.new()
	door.size = Vector3(4.6, 5.0, 0.4)
	_shape(door, Transform3D(Basis.IDENTITY, Vector3(cx, 2.5, z_face + 0.2)))
	# pipes out of the housing, bending down into the ground
	for sgn: float in [-1.0, 1.0]:
		for j in 2:
			var x0: float = cx + sgn * (2.45 + j * 0.28)
			var y0 := deck_y + 2.9 - j * 0.5
			var pipe := PackedVector3Array([Vector3(x0, y0, z_face + 0.5), Vector3(x0, y0, z_face - 0.4), Vector3(x0 + sgn * 0.25, y0 - 0.25, z_face - 0.7),
				Vector3(x0 + sgn * 0.35, 0.6, z_face - 0.75), Vector3(x0 + sgn * 0.4, -0.2, z_face - 0.8)])
			_rust_arr = MeshKit.merge(_rust_arr, MeshKit.tube(MeshKit.smooth(pipe, 4), 0.09 - j * 0.02, 0.09 - j * 0.02, 10))
			for q: Vector3 in [pipe[1], pipe[3]]:
				_steel_arr = MeshKit.merge(_steel_arr, MeshKit.tube(PackedVector3Array([q - Vector3(0, 0.04, 0), q + Vector3(0, 0.04, 0)]), 0.13 - j * 0.02, 0.13 - j * 0.02, 10))
	# supply crate beside the stairs
	_crate(Vector3(cx + 2.9, L.height(cx + 2.9, z_face - deck_len - 0.6), z_face - deck_len - 0.6), 0.35)

func _frame_ring(c: Vector3, inner: PackedVector2Array, outer: PackedVector2Array, depth: float, into: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := inner.size()
	for k in n:
		var i0 := inner[k]
		var i1 := inner[(k + 1) % n]
		var o0 := outer[k]
		var o1 := outer[(k + 1) % n]
		var f := -depth
		var quads := [
			[Vector3(i0.x, i0.y, f), Vector3(o0.x, o0.y, f), Vector3(o1.x, o1.y, f), Vector3(i1.x, i1.y, f)],
			[Vector3(i0.x, i0.y, 0), Vector3(i0.x, i0.y, f), Vector3(i1.x, i1.y, f), Vector3(i1.x, i1.y, 0)],
			[Vector3(o0.x, o0.y, f), Vector3(o0.x, o0.y, 0), Vector3(o1.x, o1.y, 0), Vector3(o1.x, o1.y, f)],
		]
		var mid_in := (i0 + i1) * 0.5
		var dirs := [Vector3(0, 0, -1), Vector3(-mid_in.x, -mid_in.y, 0).normalized(), Vector3((o0.x + o1.x) * 0.5, (o0.y + o1.y) * 0.5, 0).normalized()]
		for qi in 3:
			var q: Array = quads[qi]
			var nrm := ((q[1] - q[0]) as Vector3).cross(q[2] - q[0]).normalized()
			if nrm.dot(dirs[qi]) < 0.0:
				q = [q[0], q[3], q[2], q[1]]
				nrm = -nrm
			for v in [0, 2, 1, 0, 3, 2]: # clockwise from the facing side
				st.set_normal(nrm)
				st.set_uv(Vector2(q[v].x + q[v].z, q[v].y))
				st.add_vertex(c + q[v])
	var arr := st.commit_to_arrays()
	_merge_into(into, arr)
	# bolts around the face
	for k in 16:
		var a := TAU * k / 16.0
		var r := (inner[0].length() + outer[0].length()) * 0.5
		var p := c + Vector3(cos(a) * r, sin(a) * r, -depth - 0.02)
		_merge_into(into, MeshKit.chamfer_box(Vector3(0.08, 0.08, 0.05), 0.02, p))

func _merge_into(into: Array, arr: Array) -> void:
	var m := MeshKit.merge(into, arr)
	if into.is_empty():
		into.append_array(m)

func _hazard(parent: Node3D, c: Vector3, size: Vector2) -> void:
	var m := StandardMaterial3D.new()
	var img := Image.create(64, 8, false, Image.FORMAT_RGB8)
	for x in 64:
		for y in 8:
			img.set_pixel(x, y, Color(0.95, 0.72, 0.08) if ((x + y) / 4) % 2 == 0 else Color(0.06, 0.06, 0.06))
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.7
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.material_override = m
	mi.position = c
	parent.add_child(mi)

func _crate(p: Vector3, s: float) -> void:
	var size := Vector3(1.0, 0.8, 0.8) * s * 2.0
	var xf := Transform3D(Basis(Vector3.UP, 0.3), p + Vector3(0, size.y * 0.5, 0))
	_timber_arr = MeshKit.merge(_timber_arr, MeshKit.chamfer_box(size, 0.03), xf)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_rust_arr = MeshKit.merge(_rust_arr, MeshKit.chamfer_box(Vector3(0.08, size.y + 0.02, 0.08), 0.015, Vector3(sx * size.x * 0.5, 0, sz * size.z * 0.5)), xf)
	_timber_arr = MeshKit.merge(_timber_arr, MeshKit.chamfer_box(Vector3(size.x * 1.1, 0.07, 0.1), 0.015, Vector3(0, 0, size.z * 0.5 + 0.02)), xf * Transform3D(Basis(Vector3.FORWARD, 0.62), Vector3.ZERO))
	var bx := BoxShape3D.new()
	bx.size = size
	_shape(bx, xf)
	solids.append([p, 0.6])

# ---------------------------------------------------------------- EXIT bulkhead in the rock cliff

func _exit_bulkhead(parent: Node3D) -> void:
	exit_z = Layout.EXIT_CLIFF_Z * L.s
	var cx := 0.0
	var floor_y := 0.0
	var door_w := 2.8
	var door_h := 3.4
	# the cliff: two rows of big boulders across the far end, leaving the doorway
	var x := -L.a()
	while x < L.a():
		var gap := absf(x) < door_w * 0.5 + 1.1
		if not gap and L.dome_r(x, exit_z - 1.0) < 1.02:
			var r := rng.randf_range(1.3, 2.1)
			var p := Vector3(x, 0.0, exit_z - 1.1 - rng.randf_range(0.0, 0.8))
			p.y = L.height(p.x, p.z) - 0.4
			rock_at(p, Vector3(r, r * rng.randf_range(1.0, 1.5), r * 0.9), 0.25, true, 0.95)
			if rng.randf() < 0.7:
				var q := p + Vector3(rng.randf_range(-0.6, 0.6), r * 1.4, -0.6)
				rock_at(q, Vector3(r * 0.8, r * 0.85, r * 0.7), 0.2, true, 0.9)
			x += r * 1.35
		else:
			x += 0.5
	# door pillars and lintel of stacked stone
	for sgn: float in [-1.0, 1.0]:
		for j in 3:
			var p := Vector3(cx + sgn * (door_w * 0.5 + 0.95 + rng.randf_range(-0.1, 0.1)), floor_y + 0.2 + j * 1.35, exit_z - 0.7)
			rock_at(p, Vector3(1.0, 0.85, 0.9) * rng.randf_range(0.95, 1.1), 0.0, true, 1.0)
	rock_at(Vector3(cx, floor_y + door_h + 0.9, exit_z - 0.8), Vector3(2.6, 0.85, 1.0), 0.0, true, 1.0)
	rock_at(Vector3(cx + 1.4, floor_y + door_h + 2.0, exit_z - 1.3), Vector3(1.6, 0.8, 1.0), 0.0, true, 0.92)
	rock_at(Vector3(cx - 1.6, floor_y + door_h + 2.1, exit_z - 1.4), Vector3(1.5, 0.9, 1.1), 0.0, true, 0.92)
	# octagonal steel frame set into the rock
	var ring_in := PackedVector2Array()
	var ring_out := PackedVector2Array()
	var hw := door_w * 0.5
	var hh := door_h * 0.5
	var cham := 0.5
	var octo := [Vector2(-hw + cham, -hh), Vector2(hw - cham, -hh), Vector2(hw, -hh + cham), Vector2(hw, hh - cham), Vector2(hw - cham, hh), Vector2(-hw + cham, hh), Vector2(-hw, hh - cham), Vector2(-hw, -hh + cham)]
	for v: Vector2 in octo:
		ring_in.append(v)
		ring_out.append(v * Vector2((hw + 0.45) / hw, (hh + 0.45) / hh))
	var fc := Vector3(cx, floor_y + hh, exit_z + 0.05)
	_frame_ring(fc, ring_in, ring_out, 0.3, _steel_arr)
	# tunnel behind the doors (dark, cyan-lit once open)
	var tunnel_pts := PackedVector3Array([Vector3(cx, floor_y + hh, exit_z + 0.05), Vector3(cx, floor_y + hh, exit_z - 3.6)])
	var oct2 := PackedVector2Array()
	for v: Vector2 in octo:
		oct2.append(Vector2(v.x, v.y) * 1.02)
	oct2.reverse()
	_rust_arr = MeshKit.merge(_rust_arr, MeshKit.sweep(tunnel_pts, oct2, PackedVector3Array([Vector3.UP, Vector3.UP])))
	_dark_arr = MeshKit.merge(_dark_arr, MeshKit.chamfer_box(Vector3(door_w, door_h, 0.1), 0.02), Transform3D(Basis.IDENTITY, Vector3(cx, floor_y + hh, exit_z - 3.55)))
	_steel_arr = MeshKit.merge(_steel_arr, MeshKit.chamfer_box(Vector3(door_w + 0.6, 0.12, 4.0), 0.03), Transform3D(Basis.IDENTITY, Vector3(cx, floor_y - 0.03, exit_z - 1.6)))
	# sliding door leaves
	var door_mat := Mats.steel(Color(0.72, 0.76, 0.78))
	var trim := Mats.neon(CYAN, 2.5)
	exit_strips.append(trim)
	for sgn: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.name = "ExitDoorL" if sgn < 0.0 else "ExitDoorR"
		leaf.position = Vector3(cx, floor_y, exit_z - 0.12)
		parent.add_child(leaf)
		var dm := MeshInstance3D.new()
		var arr := MeshKit.chamfer_box(Vector3(hw, door_h - 0.04, 0.14), 0.03, Vector3(sgn * hw * 0.5, hh, 0))
		for j in 3:
			arr = MeshKit.merge(arr, MeshKit.chamfer_box(Vector3(hw * 0.7, 0.06, 0.04), 0.015, Vector3(sgn * hw * 0.5, 0.7 + j * 1.0, 0.08)))
		dm.mesh = MeshKit.commit(arr, door_mat)
		leaf.add_child(dm)
		var tm := MeshInstance3D.new()
		tm.mesh = MeshKit.commit(MeshKit.chamfer_box(Vector3(0.05, door_h * 0.7, 0.05), 0.015, Vector3(sgn * 0.08, hh, 0.09)), trim)
		leaf.add_child(tm)
		if sgn < 0.0:
			exit_door_l = leaf
		else:
			exit_door_r = leaf
	# vertical cyan light strips in the frame (the picture's glowing accents)
	for sgn: float in [-1.0, 1.0]:
		var strip := MeshInstance3D.new()
		strip.mesh = MeshKit.commit(MeshKit.chamfer_box(Vector3(0.1, door_h * 0.75, 0.08), 0.03), trim)
		strip.position = Vector3(cx + sgn * (hw + 0.24), floor_y + hh, exit_z + 0.42)
		parent.add_child(strip)
		var l := OmniLight3D.new()
		l.light_color = CYAN
		l.light_energy = 1.2
		l.omni_range = 5.0
		l.position = Vector3(cx + sgn * (hw + 0.3), floor_y + hh, exit_z + 1.0)
		parent.add_child(l)
		exit_lights.append(l)
	var inner := OmniLight3D.new()
	inner.light_color = CYAN
	inner.light_energy = 0.0
	inner.omni_range = 6.0
	inner.position = Vector3(cx, floor_y + hh, exit_z - 2.2)
	parent.add_child(inner)
	exit_lights.append(inner)
	exit_sign_pos = Vector3(cx, floor_y + door_h + 0.75, exit_z + 0.75)
	# cliff collision, leaving the doorway (the door itself is the car's exit_blocker)
	for sgn: float in [-1.0, 1.0]:
		var wall := BoxShape3D.new()
		wall.size = Vector3(L.a(), 8.0, 1.2)
		_shape(wall, Transform3D(Basis.IDENTITY, Vector3(cx + sgn * (hw + 0.2 + L.a() * 0.5), 4.0, exit_z - 0.6)))
	var lintel := BoxShape3D.new()
	lintel.size = Vector3(door_w + 1.0, 4.0, 1.2)
	_shape(lintel, Transform3D(Basis.IDENTITY, Vector3(cx, floor_y + door_h + 2.0, exit_z - 0.6)))
	var back := BoxShape3D.new()
	back.size = Vector3(door_w + 1.0, 6.0, 0.4)
	_shape(back, Transform3D(Basis.IDENTITY, Vector3(cx, 3.0, exit_z - 3.9)))
	for sgn: float in [-1.0, 1.0]:
		var side := BoxShape3D.new()
		side.size = Vector3(0.3, 6.0, 4.0)
		_shape(side, Transform3D(Basis.IDENTITY, Vector3(cx + sgn * (hw + 0.15), 3.0, exit_z - 1.8)))

# ---------------------------------------------------------------- where the brook leaves the dome

func _drain() -> void:
	var st: Array = Layout.STREAM
	var e := L.w(st[st.size() - 1][0], st[st.size() - 1][1])
	var th := atan2((e.z - L.zc()) / L.b(), e.x / L.a())
	var at := L.outline(th, 1.0)
	var inward := (Vector3(0, 0, L.zc()) - at).normalized()
	var basis := Basis.looking_at(inward, Vector3.UP)
	var c := at + inward * 0.2 + Vector3(0, -0.45, 0)
	_dark_arr = MeshKit.merge(_dark_arr, MeshKit.chamfer_box(Vector3(2.0, 0.9, 0.3), 0.04), Transform3D(basis, c))
	for k in 7:
		_steel_arr = MeshKit.merge(_steel_arr, MeshKit.chamfer_box(Vector3(0.06, 0.95, 0.08), 0.015, Vector3(-0.9 + k * 0.3, 0, -0.2)), Transform3D(basis, c))
	_steel_arr = MeshKit.merge(_steel_arr, MeshKit.chamfer_box(Vector3(2.3, 0.14, 0.2), 0.03, Vector3(0, 0.5, -0.2)), Transform3D(basis, c))

# ---------------------------------------------------------------- boundary

## Invisible wall at the foot of the planted rim so Space Nomad stays on the forest floor.
func _boundary() -> void:
	var pts: Array[Vector3] = []
	var n := 120
	var c := Vector3(0.0, 0.0, L.zc())
	for k in n:
		var th := TAU * k / n
		var o := L.outline(th, 1.0)
		var lo := 0.5
		var hi := 1.0
		for it in 18:
			var mid := (lo + hi) * 0.5
			var q := c + (o - c) * mid
			if L.glass_dist(q.x, q.z) > Layout.WALK_INSET_M:
				lo = mid
			else:
				hi = mid
		pts.append(c + (o - c) * lo)
	for k in n:
		var a := pts[k]
		var b := pts[(k + 1) % n]
		var mid := (a + b) * 0.5
		if absf(mid.x) < 3.0 and mid.z > (Layout.Z_ENTRY - 5.0) * L.s:
			continue # the airlock landing has its own walls
		if mid.z < exit_z + 0.3:
			continue # behind the cliff
		var seg := b - a
		var box := BoxShape3D.new()
		box.size = Vector3(0.4, 4.0, seg.length() + 0.3)
		_shape(box, Transform3D(Basis.looking_at(seg.normalized(), Vector3.UP), mid + Vector3(0, 2.0, 0) - seg.normalized().cross(Vector3.UP) * 0.0))
	# close the gaps between the landing walls and the rim
	for sgn: float in [-1.0, 1.0]:
		var gap := BoxShape3D.new()
		gap.size = Vector3(0.4, 4.0, 3.2)
		_shape(gap, Transform3D(Basis.IDENTITY, Vector3(sgn * 2.95, 2.0, (Layout.Z_ENTRY - 3.0) * L.s)))
