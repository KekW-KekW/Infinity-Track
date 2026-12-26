extends RefCounted
## Cat Tree Car (cat_car_1): the giant multi-level cat tree complex from the reference picture, built in tree-local metres (origin
## = footprint centre on the floor, +x toward the room's open side, +z toward the entrance). The car scales the whole tree with
## cat_tree_scale. Parts, left (entrance side) to right:
##   - tuxedo tower: tall sisal post with a round carpeted deck on top
##   - wicker basket on its own post (the tabby's bed) and the low half-round deck below it (the Maine Coon's)
##   - central tower: four posts under a big deck, the two-door condo on it with a roof deck, a top lounger with a dangling toy,
##     a low front deck with a cubby condo and capped post, a wooden ladder up from the base and a long sisal ramp to the floor
##   - right tower: post, round-door condo, bridge deck, top perch with a lip (the Siamese's); a curved sisal arm out to a framed
##     cushion deck (the Persian's)
##   - a high rope-and-plank bridge between the towers (the calico walks it), a low bridge, and a canvas hammock under them
## Every deck, post, condo and ramp is solid (boxes / cylinders, which the cats' walk grid also reads). `anchors` returns the perch
## spots and the bridge walk for the cats.

const CM := preload("res://scripts/cat_room_mesh.gd")
const MeshKit := preload("res://scripts/biodome_mesh.gd")

var mats
var root: Node3D
var anchors: Dictionary = {}
var _rng := RandomNumberGenerator.new()

func build(m, parent: Node3D, pos: Vector3, scale: float) -> Node3D:
	mats = m
	_rng.seed = 6611
	root = Node3D.new()
	root.name = "GiantCatTree"
	root.position = pos
	root.scale = Vector3.ONE * scale
	parent.add_child(root)
	_bases()
	_tuxedo_tower()
	_basket_and_low_deck()
	_central_tower()
	_right_tower()
	_bridges()
	return root

# ---------------------------------------------------------------- primitives

func _mi(mesh: Mesh, xf: Transform3D = Transform3D.IDENTITY, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi

func _solid_box(c: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	sb.transform = Transform3D(basis, c)
	root.add_child(sb)

func _solid_cyl(c: Vector3, r: float, h: float) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	sb.add_child(cs)
	sb.position = c
	root.add_child(sb)

## Carpeted deck (chamfered slab) whose top is at `top`.
func deck(c: Vector3, size: Vector3, top: float, mat: Material = null) -> void:
	var cc := Vector3(c.x, top - size.y * 0.5, c.z)
	var arr := MeshKit.chamfer_box(size, minf(0.07, size.y * 0.4), Vector3.ZERO, Transform3D(Basis.IDENTITY, cc))
	_mi(CM.commit(arr, mat if mat != null else mats.carpet))
	_solid_box(cc, size)

## Round carpeted deck, rounded edge, top at `top`.
func disc(c: Vector3, r: float, thick: float, top: float, lip: float = 0.0) -> void:
	var p := PackedVector2Array([Vector2(0.0, -thick), Vector2(r - 0.06, -thick), Vector2(r, -thick + 0.06), Vector2(r, -0.06), Vector2(r - 0.06, 0.0)])
	if lip > 0.0:
		p.append_array([Vector2(r - 0.02, lip * 0.7), Vector2(r - 0.12, lip), Vector2(r - 0.22, lip * 0.6), Vector2(r - 0.28, 0.02)])
	p.append(Vector2(0.0, 0.0))
	_mi(CM.commit(CM.lathe(p, 28), mats.carpet), Transform3D(Basis.IDENTITY, Vector3(c.x, top, c.z)))
	_solid_cyl(Vector3(c.x, top - thick * 0.5, c.z), r, thick)

## Sisal-wrapped post from y0 to y1 with carpet collars.
func post(x: float, z: float, y0: float, y1: float, r: float = 0.34) -> void:
	var h := y1 - y0
	var prof := PackedVector2Array([Vector2(r, 0.0), Vector2(r, h)])
	_mi(CM.commit(CM.lathe(prof, 18), mats.sisal_rope), Transform3D(Basis.IDENTITY, Vector3(x, y0, z)))
	for y in [y0, y1]:
		var col := PackedVector2Array([Vector2(r + 0.06, -0.06), Vector2(r + 0.08, 0.0), Vector2(r + 0.06, 0.06)])
		_mi(CM.commit(CM.lathe(col, 18), mats.carpet_dark), Transform3D(Basis.IDENTITY, Vector3(x, float(y), z)), false)
	_solid_cyl(Vector3(x, (y0 + y1) * 0.5, z), r, h)

## Carpeted condo box. `doors` = Array of [kind ("arch" / "round"), offset along the face] on its +x face (or +z if face_z).
func condo(c: Vector3, size: Vector3, doors: Array, face_z: bool = false) -> void:
	var t := 0.1
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var y0 := c.y - size.y * 0.5
	var mat: Material = mats.carpet
	# floor, roof, back and side walls
	for spec in [[Vector3(0.0, -size.y * 0.5 + t * 0.5, 0.0), Vector3(size.x, t, size.z)], [Vector3(0.0, size.y * 0.5 - t * 0.5, 0.0), Vector3(size.x, t, size.z)]]:
		_mi(CM.commit(MeshKit.chamfer_box(spec[1], 0.05, Vector3.ZERO, Transform3D(Basis.IDENTITY, c + (spec[0] as Vector3))), mat))
	var walls: Array = []
	if face_z:
		walls = [[Vector3(-hx + t * 0.5, 0.0, 0.0), Vector3(t, size.y - t * 2.0, size.z)], [Vector3(hx - t * 0.5, 0.0, 0.0), Vector3(t, size.y - t * 2.0, size.z)], [Vector3(0.0, 0.0, -hz + t * 0.5), Vector3(size.x - t * 2.0, size.y - t * 2.0, t)]]
	else:
		walls = [[Vector3(-t * 0.5, 0.0, -hz + t * 0.5), Vector3(size.x - t, size.y - t * 2.0, t)], [Vector3(-t * 0.5, 0.0, hz - t * 0.5), Vector3(size.x - t, size.y - t * 2.0, t)], [Vector3(-hx + t * 0.5, 0.0, 0.0), Vector3(t, size.y - t * 2.0, size.z - t * 2.0)]]
	for wsp in walls:
		_mi(CM.commit(MeshKit.chamfer_box(wsp[1], 0.03, Vector3.ZERO, Transform3D(Basis.IDENTITY, c + (wsp[0] as Vector3))), mat))
	# the front face, one panel per door
	var face_w := size.z if not face_z else size.x
	var ph := size.y - t * 2.0
	var n := maxi(doors.size(), 1)
	var seg := (face_w - (t * 2.0 if face_z else 0.0)) / n
	for i in n:
		var d: Array = doors[i] if i < doors.size() else ["round", 0.0]
		var hole: PackedVector2Array
		var hc: Vector2
		if str(d[0]) == "arch":
			hole = CM.arch(0.0, -ph * 0.5 + 0.22, seg * 0.3, ph * 0.3, 12)
			hc = Vector2(0.0, -ph * 0.5 + 0.22 + ph * 0.25)
		else:
			var rr := minf(seg, ph) * 0.3
			hc = Vector2(float(d[1]), -0.05)
			hole = CM.circle_hole(hc, rr, 22)
		var off := -face_w * 0.5 + (t if face_z else 0.0) + seg * (float(i) + 0.5)
		var basis := Basis(Vector3.UP, PI * 0.5) if not face_z else Basis.IDENTITY
		var pos := c + (Vector3(hx - t * 0.5, 0.0, -off) if not face_z else Vector3(off, 0.0, hz - t * 0.5))
		var arr := CM.panel_with_hole(seg, ph, t, hole, hc, Transform3D(basis, pos))
		_mi(CM.commit(arr, mat))
	# dim interior so the doorways read as deep
	var inner := StandardMaterial3D.new()
	inner.albedo_color = Color(0.22, 0.17, 0.12)
	inner.roughness = 1.0
	inner.cull_mode = BaseMaterial3D.CULL_FRONT
	var ib := BoxMesh.new()
	ib.size = size - Vector3.ONE * (t * 2.0 + 0.02)
	var imi := _mi(ib, Transform3D(Basis.IDENTITY, c), false)
	imi.material_override = inner
	_solid_box(c, size)

## Bowl-shaped bed / lounger (carpet or wicker) with a soft rim; `inner_top` = height of its floor inside.
func bowl(c: Vector3, r: float, depth: float, mat: Material, cushion: Material = null) -> void:
	var p := PackedVector2Array([Vector2(0.0, 0.0), Vector2(r * 0.7, 0.0), Vector2(r * 0.95, depth * 0.35), Vector2(r, depth * 0.8), Vector2(r * 0.97, depth), Vector2(r * 0.88, depth * 1.02), Vector2(r * 0.82, depth * 0.8), Vector2(r * 0.62, depth * 0.3), Vector2(0.0, depth * 0.2)])
	_mi(CM.commit(CM.lathe(p, 30), mat), Transform3D(Basis.IDENTITY, c))
	# braided rim
	var rim := PackedVector2Array()
	for k in 9:
		var a := TAU * float(k) / 8.0
		rim.append(Vector2(r * 0.93 + cos(a) * 0.07, depth + sin(a) * 0.07))
	_mi(CM.commit(CM.lathe(rim, 30), mat), Transform3D(Basis.IDENTITY, c), false)
	if cushion != null:
		var cp := PackedVector2Array([Vector2(0.0, 0.0), Vector2(r * 0.6, 0.0), Vector2(r * 0.72, 0.08), Vector2(r * 0.66, 0.16), Vector2(0.0, 0.2)])
		_mi(CM.commit(CM.lathe(cp, 24), cushion), Transform3D(Basis.IDENTITY, c + Vector3(0.0, depth * 0.2, 0.0)), false)
	_solid_cyl(c + Vector3(0.0, depth * 0.5, 0.0), r, depth)

## Dangling toy: string from `from` and a pom-pom / ball at its end.
func dangle(from: Vector3, length: float, ball: Material, r: float = 0.13) -> void:
	var to := from + Vector3(0.0, -length, 0.0)
	_mi(CM.commit(MeshKit.tube(PackedVector3Array([from, to]), 0.012, 0.012, 5), mats.string_mat), Transform3D.IDENTITY, false)
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 14
	sm.rings = 8
	var mi := _mi(sm, Transform3D(Basis.IDENTITY, to + Vector3(0.0, -r, 0.0)), false)
	mi.material_override = ball

# ---------------------------------------------------------------- the complex

func _bases() -> void:
	deck(Vector3(1.0, 0.0, 3.4), Vector3(4.8, 0.4, 5.6), 0.4)
	deck(Vector3(-0.6, 0.0, -0.8), Vector3(3.6, 0.4, 3.6), 0.4)
	deck(Vector3(-0.6, 0.0, -6.4), Vector3(3.4, 0.4, 3.2), 0.4)

func _tuxedo_tower() -> void:
	post(-1.0, 5.2, 0.4, 4.4, 0.36)
	disc(Vector3(-1.0, 0.0, 5.2), 1.2, 0.22, 4.62)
	anchors["tuxedo"] = Vector3(-1.0, 4.62, 5.2)
	dangle(Vector3(-0.0, 4.4, 5.9), 1.1, mats.toy_cols[3], 0.14)

func _basket_and_low_deck() -> void:
	post(1.3, 4.1, 0.4, 2.5, 0.34)
	bowl(Vector3(1.3, 2.5, 4.1), 1.35, 0.75, mats.wicker, mats.fleece_cream)
	anchors["tabby"] = Vector3(1.3, 2.68, 4.1)
	post(2.0, 2.0, 0.4, 1.32, 0.3)
	post(2.9, 1.5, 0.4, 1.32, 0.26)
	disc(Vector3(2.4, 0.0, 1.6), 1.55, 0.2, 1.52)
	anchors["maine_coon"] = Vector3(2.45, 1.52, 1.6)
	# wooden ladder from the base up to the big deck of the central tower
	var a := Vector3(0.5, 0.4, 2.7)
	var b := Vector3(-0.1, 2.6, 0.75)
	var mid := (a + b) * 0.5
	var dir := (b - a).normalized()
	var basis := _basis_along(dir)
	var len := a.distance_to(b)
	for s in [-0.55, 0.55]:
		var off := basis.x * float(s)
		_mi(CM.commit(MeshKit.chamfer_box(Vector3(0.12, len, 0.1), 0.02, Vector3.ZERO, Transform3D(basis, mid + off)), mats.wood_light))
	var rungs := int(len / 0.42)
	for k in rungs:
		var p := a + dir * (0.3 + float(k) * (len - 0.5) / maxf(rungs - 1, 1))
		_mi(CM.commit(MeshKit.chamfer_box(Vector3(1.1, 0.07, 0.24), 0.02, Vector3.ZERO, Transform3D(basis, p + basis.z * 0.04)), mats.wood_light))
	_solid_box(mid, Vector3(1.2, len, 0.12), basis)

## Basis whose +Y runs along `dir` (x stays level).
func _basis_along(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)

func _central_tower() -> void:
	var cx := -0.6
	var cz := -0.8
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			post(cx + float(sx) * 1.2, cz + float(sz) * 1.05, 0.4, 2.38, 0.3)
	deck(Vector3(cx, 0.0, cz), Vector3(3.5, 0.22, 3.2), 2.6)
	condo(Vector3(cx - 0.25, 2.6 + 1.05, cz), Vector3(2.8, 2.1, 2.7), [["arch", 0.0], ["arch", 0.0]])
	deck(Vector3(cx - 0.2, 0.0, cz), Vector3(3.0, 0.2, 2.9), 4.9, mats.carpet_light)
	anchors["bridge_a"] = Vector3(cx - 0.3, 4.9, cz - 1.45)
	# top lounger on its own post, toy hanging off the side
	post(cx - 0.7, cz + 0.6, 4.9, 6.15, 0.32)
	bowl(Vector3(cx - 0.7, 6.15, cz + 0.6), 1.0, 0.5, mats.carpet_light)
	dangle(Vector3(cx + 0.25, 6.55, cz + 0.6), 1.3, mats.carpet_dark, 0.17)
	anchors["lounger"] = Vector3(cx - 0.7, 6.25, cz + 0.6)
	# low front deck with the cubby condo and a capped post on top
	post(2.4, -2.5, 0.0, 1.4, 0.26)
	post(2.4, -0.7, 0.0, 1.4, 0.26)
	for pz in [-2.5, -0.7]:
		_mi(CM.commit(MeshKit.chamfer_box(Vector3(0.9, 0.08, 0.9), 0.02, Vector3.ZERO, Transform3D(Basis.IDENTITY, Vector3(2.4, 0.04, float(pz)))), mats.carpet_dark))
	deck(Vector3(1.55, 0.0, -1.6), Vector3(2.4, 0.22, 2.4), 1.62)
	condo(Vector3(1.45, 1.62 + 0.8, -1.55), Vector3(1.6, 1.6, 1.6), [["round", 0.0]])
	post(1.45, -1.55, 3.22, 3.9, 0.28)
	disc(Vector3(1.45, 0.0, -1.55), 0.6, 0.14, 4.0)
	anchors["low_deck"] = Vector3(2.0, 1.62, -2.4)
	# long sisal ramp from the low deck down to the floor
	var a := Vector3(2.55, 1.6, -2.65)
	var b := Vector3(4.5, 0.0, -5.1)
	_ramp(a, b, 1.15)
	anchors["ramp_foot"] = b

## Sisal scratch ramp board from a (top) to b (floor end), `w` wide, wood frame round a woven sisal face.
func _ramp(a: Vector3, b: Vector3, w: float) -> void:
	var dir := (a - b).normalized()
	var basis := _basis_along(dir)
	var len := a.distance_to(b)
	var mid := (a + b) * 0.5 + basis.z * 0.06
	_mi(CM.commit(MeshKit.chamfer_box(Vector3(w, len, 0.12), 0.025, Vector3.ZERO, Transform3D(basis, mid)), mats.wood_light))
	var face := MeshKit.chamfer_box(Vector3(w - 0.16, len - 0.16, 0.02), 0.005, Vector3.ZERO, Transform3D(basis, mid + basis.z * 0.065))
	_mi(CM.commit(face, mats.sisal_mat), Transform3D.IDENTITY, false)
	_solid_box(mid, Vector3(w, len, 0.12), basis)

func _right_tower() -> void:
	var cx := -0.6
	var cz := -6.4
	post(cx, cz, 0.4, 2.3, 0.38)
	condo(Vector3(cx, 2.3 + 1.0, cz), Vector3(2.3, 2.0, 2.3), [["round", 0.35]])
	deck(Vector3(cx, 0.0, cz), Vector3(2.4, 0.22, 2.4), 4.52)
	anchors["bridge_b"] = Vector3(cx - 0.1, 4.52, cz + 1.2)
	post(cx, cz - 0.25, 4.52, 5.95, 0.32)
	disc(Vector3(cx, 0.0, cz - 0.25), 1.25, 0.2, 6.15, 0.22)
	anchors["siamese"] = Vector3(cx, 6.15, cz - 0.25)
	# low side deck for the low bridge
	deck(Vector3(0.85, 0.0, -4.7), Vector3(1.5, 0.2, 1.4), 1.95)
	post(0.85, -4.7, 0.0, 1.75, 0.22)
	anchors["low_b"] = Vector3(0.85, 1.95, -4.15)
	# curved sisal arm out to the Persian's framed cushion deck
	var arm := MeshKit.smooth(PackedVector3Array([Vector3(cx + 0.9, 2.55, cz - 0.9), Vector3(cx + 1.4, 2.1, cz - 1.5), Vector3(cx + 1.85, 2.35, cz - 2.2), Vector3(cx + 1.95, 2.95, cz - 2.45), Vector3(cx + 1.95, 3.42, cz - 2.45)]), 6)
	var sc := PackedFloat32Array()
	for i in arm.size():
		sc.append(0.3)
	_mi(CM.commit(MeshKit.sweep(arm, MeshKit.circle(16), PackedVector3Array(), sc, true, Color(0.3, 0.0, 0.0, 1.0)), mats.sisal_rope))
	for i in range(0, arm.size() - 1, 3):
		var p0 := arm[i]
		var p1 := arm[mini(i + 3, arm.size() - 1)]
		_solid_box((p0 + p1) * 0.5, Vector3(0.6, p0.distance_to(p1) + 0.1, 0.6), _basis_along(p1 - p0))
	var pc := Vector3(cx + 1.95, 3.5, cz - 2.45)
	deck(pc, Vector3(2.3, 0.18, 2.1), 3.55, mats.wood_light)
	for s in [-1.0, 1.0]:
		_mi(CM.commit(MeshKit.chamfer_box(Vector3(2.36, 0.12, 0.1), 0.02, Vector3.ZERO, Transform3D(Basis.IDENTITY, pc + Vector3(0.0, 0.1, float(s) * 1.03))), mats.wood_trim))
		_mi(CM.commit(MeshKit.chamfer_box(Vector3(0.1, 0.12, 2.16), 0.02, Vector3.ZERO, Transform3D(Basis.IDENTITY, pc + Vector3(float(s) * 1.13, 0.1, 0.0))), mats.wood_trim))
	_mi(CM.commit(CM.pillow(2.0, 1.8, 0.4, 14, 0.15), mats.canvas_cream), Transform3D(Basis.IDENTITY, pc + Vector3(0.0, 0.25, 0.0)))
	anchors["persian"] = pc + Vector3(0.0, 0.38, 0.0)
	dangle(Vector3(cx + 0.5, 6.0, cz - 1.3), 0.9, mats.toy_cols[1], 0.11)

func _bridges() -> void:
	var a: Vector3 = anchors["bridge_a"]
	var b: Vector3 = anchors["bridge_b"]
	anchors["bridge_walk"] = _plank_bridge(a, b, 0.32, 1.15)
	_plank_bridge(anchors["low_deck"] + Vector3(-0.6, 0.0, -0.15), anchors["low_b"], 0.18, 0.95)
	# canvas hammock between the two towers under the high bridge
	var h0 := Vector3(-0.5, 2.9, -2.55)
	var h1 := Vector3(-0.5, 2.9, -5.15)
	_hammock(h0, h1, 1.5, 0.55)

## Planks on a sagging curve between a and b with rope hand-lines and ties. Returns the walk line (centre of the planks' tops).
func _plank_bridge(a: Vector3, b: Vector3, sag: float, w: float) -> PackedVector3Array:
	var n := maxi(int(a.distance_to(b) / 0.3), 4)
	var pts := CM.catenary(a, b, sag, n)
	var walk := PackedVector3Array()
	for i in pts.size():
		var p := pts[i]
		var tg := (pts[mini(i + 1, n)] - pts[maxi(i - 1, 0)]).normalized()
		var side := tg.cross(Vector3.UP).normalized()
		var upp := Vector3.UP.slide(tg).normalized()
		var basis := Basis(side, upp, side.cross(upp).normalized())
		var jitter := Basis(Vector3.UP, _rng.randf_range(-0.04, 0.04))
		if i > 0 and i < pts.size() - 1:
			_mi(CM.commit(MeshKit.chamfer_box(Vector3(w, 0.07, 0.24), 0.015, Vector3.ZERO, Transform3D(basis * jitter, p + Vector3(0.0, -0.035, 0.0))), mats.wood_light))
		walk.append(p)
	var side0 := (b - a).cross(Vector3.UP).normalized()
	for s in [-1.0, 1.0]:
		var off := side0 * (w * 0.5 + 0.02) * float(s)
		var rail := CM.catenary(a + off + Vector3(0.0, 0.55, 0.0), b + off + Vector3(0.0, 0.55, 0.0), sag * 0.7, n)
		_mi(CM.commit(MeshKit.tube(rail, 0.03, 0.03, 6), mats.rope), Transform3D.IDENTITY, false)
		var under := CM.catenary(a + off, b + off, sag, n)
		_mi(CM.commit(MeshKit.tube(under, 0.025, 0.025, 6), mats.rope), Transform3D.IDENTITY, false)
		for i in range(1, n, 2):
			_mi(CM.commit(MeshKit.tube(PackedVector3Array([under[i], rail[i]]), 0.014, 0.014, 4), mats.rope), Transform3D.IDENTITY, false)
	return walk

func _hammock(a: Vector3, b: Vector3, w: float, sag: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu := 8
	var nv := 14
	var side := (b - a).cross(Vector3.UP).normalized()
	var grid: Array = []
	for j in nv + 1:
		var t := float(j) / nv
		var row := []
		for i in nu + 1:
			var u := float(i) / nu * 2.0 - 1.0
			var p := a.lerp(b, t) + side * u * w * 0.5 * (0.55 + 0.45 * sin(PI * t))
			p.y -= sag * 4.0 * t * (1.0 - t) * (1.0 - 0.35 * u * u)
			row.append(p)
		grid.append(row)
	for face in [1.0, -1.0]:
		for j in nv:
			for i in nu:
				var p00: Vector3 = grid[j][i]
				var p10: Vector3 = grid[j][i + 1]
				var p11: Vector3 = grid[j + 1][i + 1]
				var p01: Vector3 = grid[j + 1][i]
				var nn := (p10 - p00).cross(p01 - p00).normalized()
				if nn.y * float(face) < 0.0:
					nn = -nn
				var off := nn * 0.01
				CM.tri(st, Transform3D.IDENTITY, [p00 + off, p10 + off, p11 + off], [nn, nn, nn], [Vector2(i * 0.2, j * 0.2), Vector2((i + 1) * 0.2, j * 0.2), Vector2((i + 1) * 0.2, (j + 1) * 0.2)], Color(1, 1, 1, 1))
				CM.tri(st, Transform3D.IDENTITY, [p00 + off, p11 + off, p01 + off], [nn, nn, nn], [Vector2(i * 0.2, j * 0.2), Vector2((i + 1) * 0.2, (j + 1) * 0.2), Vector2(i * 0.2, (j + 1) * 0.2)], Color(1, 1, 1, 1))
	_mi(CM.commit(st.commit_to_arrays(), mats.canvas_beige))
	# corner ropes up to the decks above
	for c in [[grid[0][0], a + side * -0.9 + Vector3(0.0, 0.9, 0.0)], [grid[0][nu], a + side * 0.9 + Vector3(0.0, 0.9, 0.0)], [grid[nv][0], b + side * -0.9 + Vector3(0.0, 0.9, 0.0)], [grid[nv][nu], b + side * 0.9 + Vector3(0.0, 0.9, 0.0)]]:
		_mi(CM.commit(MeshKit.tube(PackedVector3Array([c[0], c[1]]), 0.025, 0.025, 5), mats.rope), Transform3D.IDENTITY, false)
