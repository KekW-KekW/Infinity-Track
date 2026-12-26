extends RefCounted
## The geodesic biodome itself (jungle_car_1): hexagonal glazing on a rounded-rectangle footprint, curved steel meridian ribs that
## meet at the crown, ring trusses, the concrete curb it stands on, moss and vines hanging off the steelwork, and the forest
## outside the glass. A shadow-only twin of the glazing throws the hexagon lattice onto the forest floor.

const Mats := preload("res://scripts/biodome_materials.gd")
const Layout := preload("res://scripts/biodome_layout.gd")
const MeshKit := preload("res://scripts/biodome_mesh.gd")
const CURB_TOP := 0.95
const RIBS := 26
const SEG := 192   ## around
const ROWS := 30   ## base to crown

var L: Layout
var opacity: float = 0.22
var _theta_by_len: PackedFloat32Array ## evenly spaced (by perimeter) angles
var _perim: PackedFloat32Array        ## perimeter length up to each SEG sample
var ribs_xf: Array = []               ## sample points along each rib, for hanging moss

func _init(layout: Layout, glass_opacity: float) -> void:
	L = layout
	opacity = glass_opacity

## Point on the dome surface at outline angle th and elevation phi (0 = base, PI/2 = crown).
func surf(th: float, phi: float) -> Vector3:
	var o := L.outline(th, 1.0)
	var c := cos(phi)
	return Vector3(o.x * c, L.dome_h * sin(phi), L.zc() + (o.z - L.zc()) * c)

func _phi0() -> float:
	return asin(clampf(CURB_TOP / L.dome_h, 0.0, 0.9))

func build(parent: Node3D) -> void:
	_measure_perimeter()
	_build_glass(parent)
	_build_ribs(parent)
	_build_curb(parent)
	_build_hanging_moss(parent)

func _measure_perimeter() -> void:
	_perim = PackedFloat32Array([0.0])
	var prev := L.outline(0.0)
	for k in range(1, SEG + 1):
		var p := L.outline(TAU * k / SEG)
		_perim.append(_perim[k - 1] + p.distance_to(prev))
		prev = p
	_theta_by_len = PackedFloat32Array()
	var total := _perim[SEG]
	for r in RIBS:
		var target := total * r / RIBS
		var k := 0
		while k < SEG and _perim[k + 1] < target:
			k += 1
		var f := (target - _perim[k]) / maxf(_perim[k + 1] - _perim[k], 1e-5)
		_theta_by_len.append(TAU * (k + f) / SEG)

# ---------------------------------------------------------------- glazing

func _build_glass(parent: Node3D) -> void:
	var p0 := _phi0()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var total := _perim[SEG]
	# meridian arc length per row (same for every column is close enough for the hex pattern)
	for j in ROWS + 1:
		var phi := lerpf(p0, PI * 0.5 - 0.004, float(j) / ROWS)
		for k in SEG + 1:
			var th := TAU * k / SEG
			var p := surf(th, phi)
			verts.append(p)
			var c := Vector3(0.0, 0.0, L.zc())
			var nrm := (p - c)
			nrm = Vector3(nrm.x / (L.a() * L.a()), nrm.y / (L.dome_h * L.dome_h), nrm.z / (L.b() * L.b())).normalized()
			norms.append(nrm)
			var arc := (phi - p0) * (L.dome_h + (L.a() + L.b()) * 0.25) * 0.82
			uvs.append(Vector2(_perim[k] * cos(phi) + (total - total * cos(phi)) * 0.5, arc))
	for j in ROWS:
		for k in SEG:
			var a := j * (SEG + 1) + k
			var b := a + SEG + 1
			idx.append_array([a, a + 1, b, a + 1, b + 1, b])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var glass := MeshInstance3D.new()
	glass.name = "DomeGlass"
	glass.mesh = mesh
	glass.material_override = Mats.glass(opacity)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(glass)
	var shadow := MeshInstance3D.new()
	shadow.name = "DomeLatticeShadow"
	shadow.mesh = mesh
	shadow.material_override = Mats.glass_shadow()
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	parent.add_child(shadow)

# ---------------------------------------------------------------- steelwork

func _rib_profile(w: float, h: float) -> PackedVector2Array:
	# box section with chamfered corners, hanging inward (negative "up" = into the dome)
	var c := minf(w, h) * 0.18
	var hw := w * 0.5
	return PackedVector2Array([Vector2(-hw + c, 0.0), Vector2(hw - c, 0.0), Vector2(hw, -c), Vector2(hw, -h + c), Vector2(hw - c, -h),
		Vector2(-hw + c, -h), Vector2(-hw, -h + c), Vector2(-hw, -c)])

func _build_ribs(parent: Node3D) -> void:
	var steel := Mats.steel(Color(0.7, 0.73, 0.74))
	var all := []
	var prof := _rib_profile(0.24, 0.34)
	var p0 := _phi0() - 0.02
	for r in RIBS:
		var th := _theta_by_len[r]
		var pts := PackedVector3Array()
		var ups := PackedVector3Array()
		var samples := 34
		for j in samples + 1:
			var phi := lerpf(p0, PI * 0.5 - 0.07, float(j) / samples)
			var p := surf(th, phi)
			var c := Vector3(0.0, 0.0, L.zc())
			var nrm := Vector3((p - c).x / (L.a() * L.a()), (p - c).y / (L.dome_h * L.dome_h), (p - c).z / (L.b() * L.b())).normalized()
			pts.append(p + nrm * 0.04)
			ups.append(nrm)
		ribs_xf.append([pts, ups])
		all = MeshKit.merge(all, MeshKit.sweep(pts, prof, ups))
		# gusset plate where each rib meets the curb
		all = MeshKit.merge(all, MeshKit.chamfer_box(Vector3(0.6, 0.5, 0.06), 0.03, Vector3.ZERO,
			Transform3D(Basis.looking_at(ups[0] * Vector3(1, 0, 1), Vector3.UP), pts[0] + Vector3(0, 0.05, 0) - ups[0] * 0.2)))
	# crown ring where the ribs meet
	var ring_prof := _rib_profile(0.2, 0.26)
	for phi: float in [0.26, 0.56, 0.9, 1.2, PI * 0.5 - 0.07]:
		var pts2 := PackedVector3Array()
		var ups2 := PackedVector3Array()
		for k in SEG + 1:
			var th2 := TAU * k / SEG
			var p := surf(th2, phi)
			var c := Vector3(0.0, 0.0, L.zc())
			var nrm := Vector3((p - c).x / (L.a() * L.a()), (p - c).y / (L.dome_h * L.dome_h), (p - c).z / (L.b() * L.b())).normalized()
			pts2.append(p + nrm * 0.02)
			ups2.append(nrm)
		all = MeshKit.merge(all, MeshKit.sweep(pts2, ring_prof, ups2))
	var mesh := MeshKit.commit(all, steel)
	var mi := MeshInstance3D.new()
	mi.name = "DomeRibs"
	mi.mesh = mesh
	parent.add_child(mi)

func _build_curb(parent: Node3D) -> void:
	var pts := PackedVector3Array()
	var ups := PackedVector3Array()
	for k in SEG + 1:
		var p := L.outline(TAU * k / SEG, 1.0)
		pts.append(p)
		ups.append(Vector3.UP)
	# concrete upstand with a chamfered top, sitting on a wide footing
	var prof := PackedVector2Array([Vector2(-0.42, -0.35), Vector2(0.42, -0.35), Vector2(0.42, 0.25), Vector2(0.3, 0.32), Vector2(0.3, CURB_TOP - 0.06),
		Vector2(0.24, CURB_TOP), Vector2(-0.24, CURB_TOP), Vector2(-0.3, CURB_TOP - 0.06), Vector2(-0.3, 0.32), Vector2(-0.42, 0.25)])
	var mi := MeshInstance3D.new()
	mi.name = "DomeCurb"
	mi.mesh = MeshKit.commit(MeshKit.sweep(pts, prof, ups), Mats.concrete())
	parent.add_child(mi)
	# steel glazing sill on top
	var sill := PackedVector2Array([Vector2(-0.2, CURB_TOP), Vector2(0.2, CURB_TOP), Vector2(0.2, CURB_TOP + 0.08), Vector2(-0.2, CURB_TOP + 0.08)])
	var si := MeshInstance3D.new()
	si.name = "DomeSill"
	si.mesh = MeshKit.commit(MeshKit.sweep(pts, sill, ups), Mats.steel(Color(0.5, 0.53, 0.54)))
	parent.add_child(si)

# ---------------------------------------------------------------- moss and vines on the steel

func _build_hanging_moss(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	var moss_arr := []
	var vine_arr := []
	for r in ribs_xf.size():
		var pts: PackedVector3Array = ribs_xf[r][0]
		var ups: PackedVector3Array = ribs_xf[r][1]
		# ribs over the entrance and EXIT stay cleaner so the doors read
		for j in range(6, pts.size() - 4, 3):
			if rng.randf() < 0.42:
				continue
			var p := pts[j] - ups[j] * 0.36
			var n := rng.randi_range(3, 6)
			for q in n:
				var len := rng.randf_range(0.35, 1.0) * (2.2 if rng.randf() < 0.25 else 1.0)
				var off := Vector3(rng.randf_range(-0.18, 0.18), 0.0, rng.randf_range(-0.18, 0.18))
				moss_arr = MeshKit.merge(moss_arr, _moss_strand(rng, p + off, len))
	# draped vines between neighbouring ribs, sagging under their own weight
	for r in ribs_xf.size():
		if rng.randf() < 0.45:
			continue
		var a: PackedVector3Array = ribs_xf[r][0]
		var b: PackedVector3Array = ribs_xf[(r + 1) % ribs_xf.size()][0]
		var j := rng.randi_range(8, a.size() - 10)
		var pa := a[j] - (ribs_xf[r][1] as PackedVector3Array)[j] * 0.3
		var pb := b[j + rng.randi_range(-2, 2)] - (ribs_xf[(r + 1) % ribs_xf.size()][1] as PackedVector3Array)[j] * 0.3
		var sag := rng.randf_range(1.0, 2.8)
		var vp := PackedVector3Array()
		for k in 14:
			var t := float(k) / 13.0
			vp.append(pa.lerp(pb, t) + Vector3(0.0, -sag * 4.0 * t * (1.0 - t), 0.0))
		vine_arr = MeshKit.merge(vine_arr, MeshKit.tube(vp, 0.035, 0.03, 5, Color(0.55, 0.75, 0.45, 1.0)))
		# leaves along the vine and a few loose ends hanging down
		for k in range(1, 13):
			if rng.randf() < 0.5:
				moss_arr = MeshKit.merge(moss_arr, _leaf_pair(rng, vp[k]))
		if rng.randf() < 0.7:
			var mid := vp[7]
			var drop := PackedVector3Array()
			var hl := rng.randf_range(1.2, 3.5)
			for k in 8:
				drop.append(mid + Vector3(sin(k * 0.7) * 0.06, -hl * k / 7.0, cos(k * 0.5) * 0.06))
			vine_arr = MeshKit.merge(vine_arr, MeshKit.tube(drop, 0.025, 0.012, 4, Color(0.55, 0.75, 0.45, 1.0)))
			for k in range(1, 8):
				if rng.randf() < 0.6:
					moss_arr = MeshKit.merge(moss_arr, _leaf_pair(rng, drop[k]))
	var mm := MeshInstance3D.new()
	mm.name = "HangingMoss"
	var moss_mat := Mats.plant(0.0, Color.BLACK, 0.8)
	moss_mat.set_shader_parameter("fringe", 1.0)
	mm.mesh = MeshKit.commit(moss_arr, moss_mat)
	mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mm)
	var vm := MeshInstance3D.new()
	vm.name = "DomeVines"
	vm.mesh = MeshKit.commit(vine_arr, Mats.bark(0.0, 0.0, 0.0, Color(0.45, 0.55, 0.32)))
	vm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(vm)

## A drooping beard of moss: a few narrow ribbons that hang and taper, swaying at the tips.
func _moss_strand(rng: RandomNumberGenerator, top: Vector3, length: float) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var yaw := rng.randf() * TAU
	var side := Vector3(cos(yaw), 0.0, sin(yaw))
	var col := Color(0.30, 0.36, 0.17).lerp(Color(0.42, 0.46, 0.24), rng.randf())
	var segs := 5
	var w0 := rng.randf_range(0.16, 0.3)
	var bend := Vector3(rng.randf_range(-0.1, 0.1), 0.0, rng.randf_range(-0.1, 0.1))
	for sd: Vector3 in [side, side.cross(Vector3.UP)]: # two crossed ribbons so the beard has body from every side
		for k in segs:
			var t0 := float(k) / segs
			var t1 := float(k + 1) / segs
			var p0 := top + Vector3(0.0, -length * t0, 0.0) + bend * t0 * t0
			var p1 := top + Vector3(0.0, -length * t1, 0.0) + bend * t1 * t1
			var w_0 := w0 * (1.0 - t0 * 0.45)
			var w_1 := w0 * (1.0 - t1 * 0.45)
			var q := [p0 - sd * w_0, p0 + sd * w_0, p1 + sd * w_1, p1 - sd * w_1]
			var uv := [Vector2(0, t0), Vector2(1, t0), Vector2(1, t1), Vector2(0, t1)]
			var sw := [t0, t0, t1, t1]
			for v in [0, 1, 2, 0, 2, 3]:
				var c := col
				c.a = clampf(sw[v] * 1.2, 0.0, 1.0)
				st.set_color(c)
				st.set_normal(sd.cross(Vector3.UP))
				st.set_uv(uv[v])
				st.add_vertex(q[v])
	return st.commit_to_arrays()

func _leaf_pair(rng: RandomNumberGenerator, p: Vector3) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		var yaw := rng.randf() * TAU
		var dir := Vector3(cos(yaw), -0.3 * s, sin(yaw)).normalized()
		var side := dir.cross(Vector3.UP).normalized()
		var l := rng.randf_range(0.09, 0.16)
		var col := Color(0.22, 0.45, 0.14).lerp(Color(0.35, 0.55, 0.18), rng.randf())
		col.a = 0.8
		var q := [p, p + dir * l * 0.5 + side * l * 0.25, p + dir * l, p + dir * l * 0.5 - side * l * 0.25]
		var uv := [Vector2(0.5, 0), Vector2(1, 0.5), Vector2(0.5, 1), Vector2(0, 0.5)]
		for v in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_normal(Vector3.UP)
			st.set_uv(uv[v])
			st.add_vertex(q[v])
	return st.commit_to_arrays()

# ---------------------------------------------------------------- forest outside the glass

## Trees standing outside the dome (the picture shows a misty forest through the panes).
func build_outside_trees(parent: Node3D, tree_meshes: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var by_mesh := {}
	var names: Array = tree_meshes.keys()
	if names.is_empty():
		return
	var tries := 0
	var placed := 0
	while placed < 70 and tries < 900:
		tries += 1
		var th := rng.randf() * TAU
		var f := rng.randf_range(1.12, 2.4)
		var o := L.outline(th, 1.0)
		var c := Vector3(0.0, 0.0, L.zc())
		var p := c + (o - c) * f
		# keep the airlock and the EXIT end clear of big trunks right at the glass
		if absf(p.x) < 6.0 and f < 1.3:
			continue
		var nm: String = names[rng.randi() % names.size()]
		if rng.randf() < 0.55:
			nm = names.filter(func(x): return String(x).begins_with("Pine")).pick_random() if names.any(func(x): return String(x).begins_with("Pine")) else nm
		if not by_mesh.has(nm):
			by_mesh[nm] = []
		var sc := rng.randf_range(1.2, 2.1)
		p.y = 0.25
		(by_mesh[nm] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), p))
		placed += 1
	for nm in by_mesh:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = tree_meshes[nm]
		var list: Array = by_mesh[nm]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "OutsideTrees_" + String(nm)
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)
