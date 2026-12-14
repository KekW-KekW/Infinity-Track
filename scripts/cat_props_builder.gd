extends RefCounted
## Cat Tree Car (cat_car_1): everything on the floor and walls around the cat tree, placed after the reference picture (hall metres,
## see cat_room_builder.gd for the axes): the big litter tray with raked litter, clumps, poops and a leaning scoop on a rubber
## catcher mat; water bowls and double feeders with kibble; free-standing sisal posts with dangling toys; a wall shelf and a
## wall-mounted cubby by the entrance; the crinkle play tunnel; the cream floor pillow (the ragdoll's), the grey round bed
## (the British Shorthair's), a tufted cushion and a two-tier bed tower; woven jute, grey and coir rugs; leaning sisal boards;
## low wooden steps; toy crates; and toys scattered across the floor.
## Solid props get box / cylinder colliders (the cats' walk grid reads them too); rugs, bowls and small toys are not solid.

const CM := preload("res://scripts/cat_room_mesh.gd")
const MeshKit := preload("res://scripts/biodome_mesh.gd")
const TreeBuilder := preload("res://scripts/cat_tree_builder.gd")

var mats
var hall: Node3D
var props: Node3D
var tb: TreeBuilder
var anchors: Dictionary = {}
var litter_scale: float = 1.6
var poop_count: int = 3
var _rng := RandomNumberGenerator.new()

func build(m, h: Node3D, litterbox_scale: float, litterbox_poops: int) -> void:
	mats = m
	hall = h
	litter_scale = litterbox_scale
	poop_count = litterbox_poops
	_rng.seed = 6200
	props = Node3D.new()
	props.name = "CatProps"
	hall.add_child(props)
	tb = TreeBuilder.new()
	tb.mats = mats
	tb.root = props
	_litterbox(Vector3(-6.2, 0.0, -18.6), 0.06)
	_feeding()
	_scratch_posts()
	_wall_pieces()
	_tunnel(Vector3(4.6, 0.0, -6.8))
	_beds()
	_rugs()
	_boards_and_steps()
	_toys()

# ---------------------------------------------------------------- helpers

func _mi(parent: Node3D, mesh: Mesh, xf: Transform3D = Transform3D.IDENTITY, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _place(pos: Vector3, yaw: float = 0.0) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	props.add_child(n)
	return n

func _solid_box(parent: Node3D, c: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	sb.transform = Transform3D(basis, c)
	parent.add_child(sb)

func _solid_cyl(parent: Node3D, c: Vector3, r: float, h: float) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	sb.add_child(cs)
	sb.position = c
	parent.add_child(sb)

func _sphere(parent: Node3D, c: Vector3, r: float, mat: Material, segs: int = 16, squash: float = 1.0) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0 * squash
	sm.radial_segments = segs
	sm.rings = maxi(segs / 2, 4)
	var mi := _mi(parent, sm, Transform3D(Basis.IDENTITY, c), false)
	mi.material_override = mat
	return mi

func _multi(parent: Node3D, mesh: Mesh, xfs: Array[Transform3D], mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

# ---------------------------------------------------------------- litter tray

func _litterbox(c: Vector3, yaw: float) -> void:
	var s := litter_scale
	var root := _place(c, yaw)
	root.name = "Litterbox"
	var w := 2.8 * s
	var d := 2.0 * s
	var wh := 0.62 * s
	var loop := CM.rounded_rect(w, d, 0.26 * s, 6)
	var prof := PackedVector2Array([Vector2(-0.05 * s, 0.02), Vector2(0.0, 0.0), Vector2(0.05 * s, wh * 0.95), Vector2(0.1 * s, wh), Vector2(0.11 * s, wh + 0.04 * s), Vector2(0.06 * s, wh + 0.06 * s), Vector2(0.0, wh + 0.03 * s), Vector2(-0.03 * s, wh * 0.9), Vector2(-0.07 * s, 0.05 * s)])
	_mi(root, CM.commit(CM.loop_sweep(loop, prof), mats.plastic_grey))
	_mi(root, CM.commit(CM.loop_cap(CM.rounded_rect(w - 0.12 * s, d - 0.12 * s, 0.2 * s, 6, 0.05 * s), true), mats.plastic_grey), Transform3D.IDENTITY, false)
	# raked litter heightfield inside the tray
	var fill := wh * 0.62
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 0.9
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 36
	var nz := 26
	var iw := w - 0.16 * s
	var idp := d - 0.16 * s
	var grid: Array = []
	for j in nz + 1:
		var row := []
		for i in nx + 1:
			var u := float(i) / nx * 2.0 - 1.0
			var v := float(j) / nz * 2.0 - 1.0
			var x := u * iw * 0.5
			var z := v * idp * 0.5
			var edge := maxf(absf(u), absf(v))
			var y := fill + noise.get_noise_2d(x * 1.4, z * 1.4) * 0.07 * s + 0.03 * s * sin(x * 7.0 + z * 2.0) * (1.0 - edge)
			y += 0.04 * s * smoothstep(0.75, 1.0, edge)
			y -= 0.09 * s * exp(-pow(x - iw * 0.18, 2.0) * 3.0 - pow(z + idp * 0.1, 2.0) * 5.0)
			row.append(Vector3(x, y, z))
		grid.append(row)
	for j in nz:
		for i in nx:
			var p00: Vector3 = grid[j][i]
			var p10: Vector3 = grid[j][i + 1]
			var p11: Vector3 = grid[j + 1][i + 1]
			var p01: Vector3 = grid[j + 1][i]
			var nn := (p01 - p00).cross(p10 - p00).normalized()
			if nn.y < 0.0:
				nn = -nn
			CM.tri(st, Transform3D.IDENTITY, [p00, p10, p11], [nn, nn, nn], [Vector2(p00.x, p00.z), Vector2(p10.x, p10.z), Vector2(p11.x, p11.z)], Color(1, 1, 1, 1))
			CM.tri(st, Transform3D.IDENTITY, [p00, p11, p01], [nn, nn, nn], [Vector2(p00.x, p00.z), Vector2(p11.x, p11.z), Vector2(p01.x, p01.z)], Color(1, 1, 1, 1))
	st.generate_normals()
	_mi(root, CM.commit(st.commit_to_arrays(), mats.litter), Transform3D.IDENTITY, false)
	# clumps and poops
	var clump_arr: Array = []
	for i in 9:
		var p := Vector3(_rng.randf_range(-iw * 0.4, iw * 0.4), fill + 0.02 * s, _rng.randf_range(-idp * 0.4, idp * 0.4))
		clump_arr = MeshKit.merge(clump_arr, MeshKit.boulder(40 + i, Vector3(0.08, 0.05, 0.07) * s, 1, 0.35, 0.4), Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), p))
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.72, 0.66, 0.55)
	cm.roughness = 0.95
	_mi(root, CM.commit(clump_arr, cm), Transform3D.IDENTITY, false)
	var poop_arr: Array = []
	var spots := [Vector2(0.62, -0.35), Vector2(0.75, -0.1), Vector2(-0.4, 0.3), Vector2(0.1, 0.45), Vector2(-0.65, -0.4)]
	for i in poop_count:
		var sp: Vector2 = spots[i % spots.size()] if i < spots.size() else Vector2(_rng.randf_range(-0.7, 0.7), _rng.randf_range(-0.6, 0.6))
		var base := Vector3(sp.x * iw * 0.5, fill + 0.01 * s, sp.y * idp * 0.5)
		var yaw2 := _rng.randf() * TAU
		for k in 3:
			var off := Vector3(0.03 * k, 0.07 * s * k, 0.02 * k).rotated(Vector3.UP, yaw2)
			var r := Vector3(0.12, 0.08, 0.1) * s * (1.0 - 0.22 * k)
			poop_arr = MeshKit.merge(poop_arr, MeshKit.boulder(90 + i * 3 + k, r, 1, 0.25, 0.3), Transform3D(Basis(Vector3.UP, yaw2 + k), base + off))
	_mi(root, CM.commit(poop_arr, mats.poop), Transform3D.IDENTITY, false)
	# colliders: walls + litter bed (you can hop in)
	_solid_box(root, Vector3(0.0, fill * 0.5, 0.0), Vector3(w - 0.2 * s, fill, d - 0.2 * s))
	for sx in [-1.0, 1.0]:
		_solid_box(root, Vector3(float(sx) * (w * 0.5 - 0.06 * s), wh * 0.5, 0.0), Vector3(0.16 * s, wh, d))
	for sz in [-1.0, 1.0]:
		_solid_box(root, Vector3(0.0, wh * 0.5, float(sz) * (d * 0.5 - 0.06 * s)), Vector3(w, wh, 0.16 * s))
	# slotted scoop lying flat on the catcher mat beside the tray, handle toward the room
	var scoop := Node3D.new()
	scoop.position = Vector3(w * 0.5 + 0.55 * s, 0.05, d * 0.5 + 0.2 * s)
	scoop.rotation = Vector3(0.0, 2.3, 0.0)
	root.add_child(scoop)
	var sw := 0.42 * s
	var sl := 0.5 * s
	var paddle := Node3D.new()
	paddle.position = Vector3(0.0, 0.012 * s, 0.0)
	scoop.add_child(paddle)
	for k in 7:
		var x := -sw * 0.5 + sw * float(k) / 6.0
		_mi(paddle, CM.commit(MeshKit.chamfer_box(Vector3(0.022 * s, 0.018 * s, sl), 0.004 * s, Vector3(x, 0.0, 0.0)), mats.plastic_white), Transform3D.IDENTITY, false)
	for sx in [-1.0, 1.0]:
		_mi(paddle, CM.commit(MeshKit.chamfer_box(Vector3(0.02 * s, 0.07 * s, sl), 0.005 * s, Vector3(float(sx) * sw * 0.5, 0.03 * s, 0.0)), mats.plastic_white), Transform3D.IDENTITY, false)
	_mi(paddle, CM.commit(MeshKit.chamfer_box(Vector3(sw, 0.03 * s, 0.03 * s), 0.005 * s, Vector3(0.0, 0.0, -sl * 0.5)), mats.plastic_white), Transform3D.IDENTITY, false)
	_mi(paddle, CM.commit(MeshKit.chamfer_box(Vector3(0.09 * s, 0.04 * s, 0.55 * s), 0.015 * s, Vector3(0.0, 0.0, -sl * 0.5 - 0.28 * s)), mats.plastic_white), Transform3D.IDENTITY, false)
	# rubber catcher mat in front of the tray (toward the room)
	var mat_c := c + Vector3(3.6, 0.0, 2.6)
	_mi(props, CM.commit(MeshKit.chamfer_box(Vector3(2.6, 0.05, 3.4), 0.02, Vector3(0.0, 0.025, 0.0)), mats.mat_rubber), Transform3D(Basis(Vector3.UP, 0.08), mat_c), false)
	anchors["litterbox"] = c
	anchors["litterbox_size"] = Vector2(w, d)

# ---------------------------------------------------------------- bowls and feeders

func _bowl_mesh(r: float, h: float) -> Array:
	return CM.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(r * 0.78, 0.0), Vector2(r * 0.86, h * 0.08), Vector2(r, h * 0.85), Vector2(r, h), Vector2(r * 0.9, h), Vector2(r * 0.78, h * 0.3), Vector2(0.0, h * 0.25)]), 28)

func _water_bowl(pos: Vector3, r: float = 0.45) -> void:
	var root := _place(pos, _rng.randf() * TAU)
	var h := 0.26
	_mi(root, CM.commit(_bowl_mesh(r, h), mats.ceramic_blue))
	var wd := CylinderMesh.new()
	wd.top_radius = r * 0.86
	wd.bottom_radius = r * 0.8
	wd.height = 0.02
	wd.radial_segments = 24
	var w := _mi(root, wd, Transform3D(Basis.IDENTITY, Vector3(0.0, h * 0.72, 0.0)), false)
	w.material_override = mats.water

func _double_feeder(pos: Vector3, yaw: float, water_in_second: bool = false) -> void:
	var root := _place(pos, yaw)
	var loop := CM.rounded_rect(1.75, 0.95, 0.3, 6)
	_mi(root, CM.commit(CM.loop_sweep(loop, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.02, 0.1), Vector2(-0.04, 0.12), Vector2(-0.08, 0.06)])), mats.plastic_grey))
	_mi(root, CM.commit(CM.loop_cap(CM.rounded_rect(1.7, 0.9, 0.28, 6, 0.06), true), mats.plastic_grey), Transform3D.IDENTITY, false)
	for k in 2:
		var bx := -0.42 + 0.84 * k
		_mi(root, CM.commit(_bowl_mesh(0.36, 0.22), mats.steel), Transform3D(Basis.IDENTITY, Vector3(bx, 0.06, 0.0)))
		if water_in_second and k == 1:
			var wd := CylinderMesh.new()
			wd.top_radius = 0.3
			wd.bottom_radius = 0.28
			wd.height = 0.02
			var w := _mi(root, wd, Transform3D(Basis.IDENTITY, Vector3(bx, 0.2, 0.0)), false)
			w.material_override = mats.water
		else:
			_kibble(root, Vector3(bx, 0.12, 0.0), 0.28)

func _kibble(parent: Node3D, c: Vector3, r: float) -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.04
	sm.height = 0.05
	sm.radial_segments = 6
	sm.rings = 3
	var xfs: Array[Transform3D] = []
	for i in 70:
		var a := _rng.randf() * TAU
		var rr := sqrt(_rng.randf()) * r
		var y := 0.09 * (1.0 - (rr / r) * (rr / r)) + _rng.randf_range(0.0, 0.03)
		xfs.append(Transform3D(Basis(Vector3(_rng.randf(), _rng.randf(), _rng.randf()).normalized(), _rng.randf() * TAU), c + Vector3(cos(a) * rr, y, sin(a) * rr)))
	_multi(parent, sm, xfs, mats.kibble)

func _feeding() -> void:
	_double_feeder(Vector3(-8.6, 0.0, -11.8), 0.3)
	_double_feeder(Vector3(8.2, 0.0, 12.6), -0.4)
	_double_feeder(Vector3(4.2, 0.0, 9.8), 0.2, true)
	_water_bowl(Vector3(10.6, 0.0, 15.4))
	_water_bowl(Vector3(-1.2, 0.0, 9.4), 0.4)
	_water_bowl(Vector3(5.6, 0.0, -21.8))
	_water_bowl(Vector3(-9.0, 0.0, 13.6), 0.38)

# ---------------------------------------------------------------- sisal posts and wall pieces

func _scratch_post(pos: Vector3, h: float, toy: Material) -> void:
	var holder := _place(pos)
	tb.root = holder
	tb.deck(Vector3.ZERO, Vector3(1.4, 0.16, 1.4), 0.16, mats.carpet_dark)
	tb.post(0.0, 0.0, 0.16, h, 0.3)
	tb.disc(Vector3.ZERO, 0.48, 0.14, h + 0.14)
	tb.dangle(Vector3(0.42, h + 0.02, 0.0), 0.9, toy, 0.15)
	tb.root = props

func _scratch_posts() -> void:
	_scratch_post(Vector3(7.0, 0.0, 16.4), 2.6, mats.toy_cols[0])
	_scratch_post(Vector3(-5.6, 0.0, -10.4), 3.2, mats.toy_cols[2])
	_scratch_post(Vector3(-10.2, 0.0, 9.0), 2.2, mats.toy_cols[4])

func _wall_pieces() -> void:
	_scratch_post(Vector3(7.0, 0.0, 16.4), 2.6, mats.yarn["teal"])
	_scratch_post(Vector3(-5.6, 0.0, -10.4), 3.0, mats.toy_cols[4])
	_scratch_post(Vector3(-10.2, 0.0, 9.0), 2.2, mats.toy_cols[0])
	# wall shelf with a ball, high on the entrance wall
	var shelf := Vector3(-6.8, 4.55, 17.55)
	_mi(props, CM.commit(MeshKit.chamfer_box(Vector3(2.0, 0.12, 0.85), 0.03, shelf), mats.wood_trim))
	for sx in [-0.7, 0.7]:
		_mi(props, CM.commit(MeshKit.chamfer_box(Vector3(0.1, 0.5, 0.6), 0.02, shelf + Vector3(float(sx), -0.31, 0.08)), mats.wood_trim), Transform3D.IDENTITY, false)
	_sphere(props, shelf + Vector3(-0.4, 0.2, -0.05), 0.14, mats.toy_cols[5])
	# wall-mounted cubby with a step deck under it on a post
	var cub := Node3D.new()
	cub.position = Vector3(-9.6, 0.0, 16.7)
	cub.rotation.y = PI
	props.add_child(cub)
	tb.root = cub
	tb.condo(Vector3(0.0, 3.6, 0.0), Vector3(1.6, 1.5, 1.4), [["round", 0.0]], true)
	tb.deck(Vector3(0.0, 0.0, -0.4), Vector3(1.7, 0.16, 1.2), 2.86, mats.carpet_dark)
	tb.post(0.0, -0.4, 0.0, 2.7, 0.24)
	tb.deck(Vector3(0.0, 0.0, -0.4), Vector3(1.4, 0.14, 1.4), 0.14, mats.carpet_dark)
	tb.dangle(Vector3(0.75, 2.75, -0.8), 0.7, mats.yarn["pink"], 0.12)
	tb.root = props

# ---------------------------------------------------------------- crinkle tunnel

func _tunnel(c: Vector3) -> void:
	var root := _place(c, 0.35)
	root.name = "PlayTunnel"
	var R := 2.3
	var r := 0.6
	var pts := PackedVector3Array()
	var sc := PackedFloat32Array()
	var sc_in := PackedFloat32Array()
	var n := 40
	for i in n + 1:
		var a := lerpf(-1.05, 1.05, float(i) / n)
		pts.append(Vector3(sin(a) * R, r * 0.92, cos(a) * R - R))
		var rib := 1.0 + 0.045 * pow(absf(sin(float(i) * PI * 0.5)), 3.0)
		sc.append(rib)
		sc_in.append(rib * 0.96)
	var prof := MeshKit.circle(20, r)
	var prof_in := PackedVector2Array()
	for k in range(prof.size() - 1, -1, -1):
		prof_in.append(prof[k])
	# squash the bottom so it sits flat on the floor
	for k in prof.size():
		prof[k] = Vector2(prof[k].x, maxf(prof[k].y, -r * 0.8))
	for k in prof_in.size():
		prof_in[k] = Vector2(prof_in[k].x, maxf(prof_in[k].y, -r * 0.8))
	var ups := PackedVector3Array()
	for i in pts.size():
		ups.append(Vector3.UP)
	_mi(root, CM.commit(MeshKit.sweep(pts, prof, ups, sc, true), mats.canvas_beige))
	var inner: Material = mats.textile(4, Color(0.62, 0.55, 0.44), Color(0.5, 0.44, 0.35), 0.008, 0.95, 0.1)
	_mi(root, CM.commit(MeshKit.sweep(pts, prof_in, ups, sc_in, true), inner), Transform3D.IDENTITY, false)
	# end hoops
	for i in [0, n]:
		var a := lerpf(-1.05, 1.05, float(i) / n)
		var p := pts[i]
		var xf := Transform3D(Basis(Vector3.UP, a + PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5), p)
		var ring := PackedVector2Array()
		for k in 9:
			var aa := TAU * float(k) / 8.0
			ring.append(Vector2(r * sc[i] + cos(aa) * 0.05, sin(aa) * 0.05))
		_mi(root, CM.commit(CM.lathe(ring, 24), mats.canvas_beige), xf, false)
	for k in 3:
		var a0 := lerpf(-1.05, 1.05, (float(k) + 0.5) / 3.0)
		_solid_box(root, Vector3(sin(a0) * R, r * 0.9, cos(a0) * R - R), Vector3(1.3, r * 1.8, 1.55), Basis(Vector3.UP, a0))
	var p_ball := root.transform * Vector3(sin(1.15) * R, 0.15, cos(1.15) * R - R)
	_sphere(props, p_ball, 0.15, mats.toy_cols[2])

# ---------------------------------------------------------------- beds and cushions

func _donut_bed(pos: Vector3, r: float, bolster: Material, inner: Material) -> Node3D:
	var root := _place(pos)
	var p := PackedVector2Array([Vector2(r * 0.5, 0.0), Vector2(r * 0.9, 0.0), Vector2(r, 0.18), Vector2(r * 0.97, 0.38), Vector2(r * 0.86, 0.48), Vector2(r * 0.72, 0.44), Vector2(r * 0.64, 0.28), Vector2(r * 0.6, 0.12)])
	_mi(root, CM.commit(CM.lathe(p, 32), bolster))
	var ip := PackedVector2Array([Vector2(0.0, 0.0), Vector2(r * 0.6, 0.0), Vector2(r * 0.66, 0.1), Vector2(r * 0.6, 0.18), Vector2(0.0, 0.22)])
	_mi(root, CM.commit(CM.lathe(ip, 28), inner), Transform3D.IDENTITY, false)
	_solid_cyl(root, Vector3(0.0, 0.22, 0.0), r * 0.95, 0.44)
	return root

func _beds() -> void:
	# ragdoll's big cream floor pillow
	var pil := _place(Vector3(9.0, 0.0, 0.6), 0.25)
	_mi(pil, CM.commit(CM.pillow(2.8, 2.5, 0.55, 18, 0.0), mats.canvas_cream), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.27, 0.0)))
	_solid_box(pil, Vector3(0.0, 0.25, 0.0), Vector3(2.6, 0.5, 2.3))
	anchors["ragdoll"] = Vector3(9.0, 0.5, 0.6)
	# British Shorthair's grey round bed
	_donut_bed(Vector3(9.4, 0.0, -6.6), 1.35, mats.fleece_grey, mats.fleece_cream)
	anchors["british"] = Vector3(9.4, 0.22, -6.6)
	# tufted cushion
	var cu := _place(Vector3(4.4, 0.0, -13.4), -0.3)
	_mi(cu, CM.commit(CM.pillow(1.9, 1.9, 0.42, 16, 0.25), mats.canvas_cream), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.21, 0.0)))
	_sphere(cu, Vector3(0.0, 0.31, 0.0), 0.05, mats.canvas_beige)
	_solid_box(cu, Vector3(0.0, 0.2, 0.0), Vector3(1.7, 0.4, 1.7))
	# two-tier bed tower
	var tw := _donut_bed(Vector3(2.0, 0.0, -9.4), 1.3, mats.fleece_tan, mats.fleece_tan)
	tb.root = tw
	tb.post(0.0, 0.0, 0.22, 1.75, 0.26)
	tb.root = props
	var top := Node3D.new()
	top.position = Vector3(0.0, 1.75, 0.0)
	tw.add_child(top)
	var p := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.95, 0.0), Vector2(1.08, 0.14), Vector2(1.05, 0.34), Vector2(0.92, 0.4), Vector2(0.8, 0.3), Vector2(0.75, 0.14), Vector2(0.0, 0.12)])
	_mi(top, CM.commit(CM.lathe(p, 30), mats.fleece_cream))

func _rugs() -> void:
	# woven jute rug with fringe in front of the tree, another bottom left, grey rug on the right, coir door mat
	_rug(Vector3(4.4, 0.0, 3.4), Vector2(4.6, 6.4), 0.05, mats.rug_jute, true)
	_rug(Vector3(9.4, 0.0, 12.8), Vector2(3.6, 5.2), -0.12, mats.rug_jute, true)
	_rug(Vector3(7.6, 0.0, -17.0), Vector2(4.2, 4.8), 0.1, mats.rug_grey, false)
	_rug(Vector3(2.6, 0.0, 16.2), Vector2(1.6, 3.2), 0.0, mats.mat_coir, false)
	_rug(Vector3(-2.0, 0.0, 12.6), Vector2(2.6, 3.4), 0.3, mats.rug_jute, false)

func _rug(c: Vector3, size: Vector2, yaw: float, mat: Material, fringe: bool) -> void:
	var root := _place(c, yaw)
	_mi(root, CM.commit(MeshKit.chamfer_box(Vector3(size.x, 0.035, size.y), 0.012, Vector3(0.0, 0.018, 0.0)), mat), Transform3D.IDENTITY, false)
	if fringe:
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.012
		cyl.bottom_radius = 0.012
		cyl.height = 0.22
		cyl.radial_segments = 4
		cyl.rings = 1
		var xfs: Array[Transform3D] = []
		for s in [-1.0, 1.0]:
			var x := -size.x * 0.5 + 0.03
			while x < size.x * 0.5:
				var b := Basis(Vector3.RIGHT, PI * 0.5 + _rng.randf_range(-0.15, 0.15)) * Basis(Vector3.UP, _rng.randf())
				xfs.append(Transform3D(b, Vector3(x + _rng.randf_range(-0.01, 0.01), 0.012, float(s) * (size.y * 0.5 + 0.1))))
				x += 0.06
		var fm := StandardMaterial3D.new()
		fm.albedo_color = Color(0.74, 0.63, 0.45)
		fm.roughness = 0.95
		_multi(root, cyl, xfs, fm)

# ---------------------------------------------------------------- boards, steps, crates, toys

func _boards_and_steps() -> void:
	# leaning sisal scratch boards on little wooden stands
	for spec in [[Vector3(10.4, 0.0, -21.8), -0.4], [Vector3(-9.8, 0.0, 5.2), 2.2]]:
		var root := _place(spec[0], float(spec[1]))
		tb.root = root
		tb._ramp(Vector3(0.0, 1.0, -0.4), Vector3(0.0, 0.0, 1.4), 1.3)
		tb.root = props
		_mi(root, CM.commit(MeshKit.chamfer_box(Vector3(1.3, 0.95, 0.12), 0.02, Vector3(0.0, 0.48, -0.55)), mats.wood_light))
	# low wooden steps (picture's front-left corner)
	for spec in [[Vector3(10.6, 0.0, 9.0), 0.2], [Vector3(10.2, 0.0, 15.6), -0.1]]:
		var root := _place(spec[0], float(spec[1]))
		_mi(root, CM.commit(MeshKit.chamfer_box(Vector3(1.9, 0.12, 0.9), 0.03, Vector3(0.0, 0.62, 0.0)), mats.wood_light))
		for sx in [-0.75, 0.75]:
			_mi(root, CM.commit(MeshKit.chamfer_box(Vector3(0.12, 0.56, 0.8), 0.02, Vector3(float(sx), 0.28, 0.0)), mats.wood_light))
		_solid_box(root, Vector3(0.0, 0.34, 0.0), Vector3(1.9, 0.68, 0.9))
	# toy crates
	_crate(Vector3(9.8, 0.0, -20.0), 0.2, 1.4, 10)
	_crate(Vector3(10.2, 0.0, -11.6), -0.25, 1.0, 6)

func _crate(c: Vector3, yaw: float, size: float, balls: int) -> void:
	var root := _place(c, yaw)
	var h := size * 0.5
	var t := 0.07
	_mi(root, CM.commit(MeshKit.chamfer_box(Vector3(size, t, size * 0.75), 0.01, Vector3(0.0, t * 0.5, 0.0)), mats.wood_light))
	for s in [-1.0, 1.0]:
		_mi(root, CM.commit(MeshKit.chamfer_box(Vector3(size, h, t), 0.015, Vector3(0.0, h * 0.5, float(s) * (size * 0.375 - t * 0.5))), mats.wood_light))
		_mi(root, CM.commit(MeshKit.chamfer_box(Vector3(t, h, size * 0.75 - t * 2.0), 0.015, Vector3(float(s) * (size * 0.5 - t * 0.5), h * 0.5, 0.0)), mats.wood_light))
	for i in balls:
		var p := Vector3(_rng.randf_range(-size * 0.36, size * 0.36), h * 0.55 + _rng.randf_range(0.0, 0.15), _rng.randf_range(-size * 0.25, size * 0.25))
		if i % 4 == 3:
			var y := _sphere(root, p, 0.16, mats.yarn[["orange", "teal", "pink", "purple"][i % 4]], 18)
			y.position.y += 0.03
		else:
			_sphere(root, p, 0.13, mats.toy_cols[i % mats.toy_cols.size()], 14)
	_solid_box(root, Vector3(0.0, h * 0.5, 0.0), Vector3(size, h, size * 0.75))

func _toys() -> void:
	var ball_spots := [Vector3(4.0, 0.0, -2.4), Vector3(7.6, 0.0, -9.2), Vector3(5.8, 0.0, -14.8), Vector3(1.2, 0.0, 7.6), Vector3(9.2, 0.0, -3.0), Vector3(-2.8, 0.0, -13.0), Vector3(7.2, 0.0, 7.0)]
	for i in ball_spots.size():
		var r := _rng.randf_range(0.12, 0.17)
		var b := _sphere(props, ball_spots[i] + Vector3(0.0, r, 0.0), r, mats.toy_cols[i % mats.toy_cols.size()])
		# a band round some balls
		if i % 2 == 0:
			var band := CM.lathe(PackedVector2Array([Vector2(r * 1.01, -0.03), Vector2(r * 1.02, 0.0), Vector2(r * 1.01, 0.03)]), 16)
			_mi(props, CM.commit(band, mats.plastic_white), Transform3D(Basis(Vector3(1, 0, 0.3).normalized(), 0.6), b.position), false)
	# big orange yarn ball with a loose thread
	var yb := Vector3(9.8, 0.36, -16.0)
	_sphere(props, yb, 0.36, mats.yarn["orange"], 24)
	var thread := MeshKit.smooth(PackedVector3Array([yb + Vector3(-0.2, -0.3, 0.1), Vector3(9.2, 0.02, -15.4), Vector3(8.6, 0.02, -15.9), Vector3(8.0, 0.02, -15.2)]), 6)
	_mi(props, CM.commit(MeshKit.tube(thread, 0.018, 0.018, 4), mats.yarn["orange"]), Transform3D.IDENTITY, false)
	_sphere(props, Vector3(3.2, 0.2, 12.4), 0.2, mats.yarn["purple"], 18)
	# feather wand lying on the floor
	var a := Vector3(6.4, 0.03, -12.2)
	var b2 := Vector3(5.2, 0.03, -10.6)
	_mi(props, CM.commit(MeshKit.tube(PackedVector3Array([a, b2]), 0.025, 0.02, 6), mats.wood_light), Transform3D.IDENTITY, false)
	var str_pts := MeshKit.smooth(PackedVector3Array([b2, Vector3(4.8, 0.02, -10.1), Vector3(4.9, 0.02, -9.4)]), 6)
	_mi(props, CM.commit(MeshKit.tube(str_pts, 0.008, 0.008, 4), mats.string_mat), Transform3D.IDENTITY, false)
	var fcol := [Color(0.9, 0.5, 0.3), Color(0.95, 0.75, 0.4), Color(0.75, 0.35, 0.25)]
	for k in 5:
		var fm := StandardMaterial3D.new()
		fm.albedo_color = fcol[k % 3]
		fm.roughness = 0.9
		fm.cull_mode = BaseMaterial3D.CULL_DISABLED
		var q := QuadMesh.new()
		q.size = Vector2(0.09, 0.42)
		var mi := _mi(props, q, Transform3D(Basis(Vector3.UP, 0.4 * k - 0.8) * Basis(Vector3.RIGHT, -PI * 0.5 + 0.15), Vector3(4.9, 0.04 + 0.005 * k, -9.25)), false)
		mi.material_override = fm
	# toy mice
	for spec in [[Vector3(3.0, 0.0, -17.6), 0.8], [Vector3(-1.4, 0.0, 6.6), -1.9]]:
		var root := _place(spec[0], float(spec[1]))
		var grey := StandardMaterial3D.new()
		grey.albedo_color = Color(0.55, 0.53, 0.5)
		grey.roughness = 0.95
		var body := _sphere(root, Vector3(0.0, 0.1, 0.0), 0.14, grey, 12, 0.7)
		body.scale = Vector3(0.8, 1.0, 1.5)
		for sx in [-0.06, 0.06]:
			_sphere(root, Vector3(float(sx), 0.18, 0.12), 0.045, mats.toy_cols[1], 8, 0.3)
		_mi(root, CM.commit(MeshKit.tube(MeshKit.smooth(PackedVector3Array([Vector3(0.0, 0.05, -0.2), Vector3(0.1, 0.02, -0.4), Vector3(0.0, 0.02, -0.6)]), 5), 0.012, 0.008, 4), mats.string_mat), Transform3D.IDENTITY, false)
	# spring toys
	for spec in [[Vector3(6.6, 0.0, -4.6), mats.toy_cols[3]], [Vector3(-0.6, 0.0, -11.2), mats.toy_cols[1]]]:
		var p := PackedVector3Array()
		for i in 60:
			var t := float(i) / 59.0
			p.append(spec[0] + Vector3(cos(t * TAU * 6.0) * 0.09, 0.1, sin(t * TAU * 6.0) * 0.09 + t * 0.35))
		_mi(props, CM.commit(MeshKit.tube(p, 0.012, 0.012, 4), spec[1]), Transform3D.IDENTITY, false)
