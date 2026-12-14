extends RefCounted
## Building shell and self-serve warehouse of the IKEA / Showroom Car (ikea_car_1), after the two reference pictures in
## references/ (wide showroom-and-warehouse view + top-down floorplan). Everything is built in hall-local metres at
## ikea_car_scale 1; the car puts it under one scaled node.
##   - painted block walls with ribbed metal panelling above, frosted high windows on both end walls
##   - steel roof trusses, purlins, corrugated deck, frosted skylights with snow drifts and icicles, high-bay pendant lamps,
##     a galvanised supply duct and the red sprinkler main
##   - towering pallet racks down both long walls (slotted uprights, beams, column guards, pallets of cardboard flat-packs)
##   - entry end: roll-up loading door, hazard stripes, turnstile line with glass barriers; exit end: checkout counters and the
##     green-lit EXIT doorway
##   - painted floor: white path borders winding between the showroom pods, direction arrows, yellow tape and loading lines
## Cardboard boxes and pallets from every part of the car are collected here and drawn as two MultiMeshes (finish()).

const Mats := preload("res://scripts/ikea_showroom_materials.gd")

const HW := 13.0
const Z_N := 17.6
const Z_S := -73.0
const ROOF_Y := 12.0
const CHORD_Y := 10.2
const RACK_FRONT := 11.55
const RACK_DEPTH := 1.2
const RACK_Z0 := 8.6
const BAY := 2.7
const RACK_BAYS := 29
const RACK_H := 9.2
const LEVELS := [0.0, 2.2, 4.3, 6.4, 8.4]
const TURNSTILE_Z := 9.3
const TURNSTILE_X := [-6.0, -3.6, -1.2, 1.2, 3.6, 6.0]
const DOOR_HALF := 2.4
const DOOR_H := 5.6
const CHECKOUT_X := [-9.2, -6.0, 6.0, 9.2]
const CHECKOUT_Z := -63.0

var car: Node3D
var m: Mats
var root: Node3D
var rng := RandomNumberGenerator.new()
## [Transform3D (unit box -> placed box), Vector3 size, float seed]
var boxes: Array = []
var pallets: Array[Transform3D] = []
var _unit_box: BoxMesh
var _pallet_mesh: ArrayMesh

func build(car_node: Node3D, mats: Mats, hall: Node3D) -> void:
	car = car_node
	m = mats
	root = hall
	rng.seed = 7041
	_unit_box = BoxMesh.new()
	_pallet_mesh = _build_pallet_mesh()
	_floor()
	_walls()
	_roof()
	_lamps()
	_services()
	for s in [-1.0, 1.0]:
		_rack_run(s)
	_entry()
	_checkout()
	_exit_doorway()

## Turns the collected boxes and pallets into MultiMeshes. Call once, after every part of the car has added its stacks.
func finish() -> void:
	var bx: Array[Transform3D] = []
	var custom: Array[Color] = []
	for b in boxes:
		var size: Vector3 = b[1]
		bx.append((b[0] as Transform3D))
		custom.append(Color(size.x, size.y, size.z, float(b[2])))
	_multimesh(_unit_box, m.cardboard, bx, custom, "CardboardBoxes")
	# Pallets sit under the boxes; their own shadow adds nothing the boxes do not already cast.
	_multimesh(_pallet_mesh, m.pine, pallets, [], "Pallets").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ---------------------------------------------------------------- small helpers

func box(parent: Node, pos: Vector3, size: Vector3, mat: Material, solid: bool = false) -> Node3D:
	return car.call("_add_box", parent, pos, size, mat, solid)

func cyl(parent: Node, pos: Vector3, r: float, h: float, mat: Material, solid: bool = false, top_r: float = -1.0) -> Node3D:
	return car.call("_add_cyl", parent, pos, r, h, mat, solid, top_r)

## Box turned about Y by `yaw` (visual only).
func box_rot(parent: Node, pos: Vector3, size: Vector3, mat: Material, yaw: float) -> Node3D:
	var b := box(parent, pos, size, mat, false)
	b.rotation.y = yaw
	return b

## Horizontal cylinder from a to b (visual only).
func rod(parent: Node, a: Vector3, b: Vector3, r: float, mat: Material) -> Node3D:
	var mid := (a + b) * 0.5
	var c := cyl(parent, mid, r, a.distance_to(b), mat)
	var d := (b - a).normalized()
	if absf(d.dot(Vector3.UP)) < 0.999:
		c.basis = Basis(Quaternion(Vector3.UP, d))
	return c

func label(parent: Node, text: String, pos: Vector3, col: Color, size: int, pixel: float, yaw: float = 0.0) -> Label3D:
	var l: Label3D = car.call("_add_label3d", parent, text, pos, col, size, pixel)
	l.outline_size = 0
	l.double_sided = false
	l.rotation.y = yaw
	return l

func spot(pos: Vector3, col: Color, energy: float, rng_m: float, angle: float, shadow: bool = false) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.spot_range = rng_m
	l.spot_angle = angle
	l.spot_angle_attenuation = 0.8
	l.shadow_enabled = shadow
	l.position = pos
	l.rotation.x = -PI * 0.5
	root.add_child(l)
	return l

func _multimesh(mesh: Mesh, mat: Material, xforms: Array[Transform3D], custom: Array, node_name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = not custom.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if not custom.is_empty():
			mm.set_instance_custom_data(i, custom[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.material_override = mat
	root.add_child(mi)
	return mi

## One mesh from many boxes: each entry [Transform3D, Vector3 size]. UVs are in metres (for triplanar-free textures).
static func merged(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parts:
		add_box(st, p[0], p[1])
	return st.commit()

const _FACES := [
	[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)],
	[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)],
	[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
	[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
]

static func add_box(st: SurfaceTool, xf: Transform3D, size: Vector3) -> void:
	var h := size * 0.5
	for f in _FACES:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var c := n * h
		var uu := u * h
		var vv := v * h
		var corners := [c - uu - vv, c + uu - vv, c + uu + vv, c - uu + vv]
		var wn := (xf.basis * n).normalized()
		var su := (u * size).length()
		var sv := (v * size).length()
		var uvs := [Vector2(0, sv), Vector2(su, sv), Vector2(su, 0), Vector2(0, 0)]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_normal(wn)
			st.set_uv(uvs[k])
			st.add_vertex(xf * (corners[k] as Vector3))

## Rounds the corners of a polyline (x, z points) with quadratic curves of radius `r`.
static func rounded(pts: PackedVector2Array, r: float, seg: int = 8) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.append(pts[0])
	for i in range(1, pts.size() - 1):
		var a := pts[i - 1]
		var b := pts[i]
		var c := pts[i + 1]
		var ra := minf(r, a.distance_to(b) * 0.5)
		var rc := minf(r, c.distance_to(b) * 0.5)
		var p0 := b + (a - b).normalized() * ra
		var p2 := b + (c - b).normalized() * rc
		for k in seg + 1:
			var t := float(k) / float(seg)
			out.append(p0.lerp(b, t).lerp(b.lerp(p2, t), t))
	out.append(pts[pts.size() - 1])
	return out

## Flat painted strip along a polyline (x, z) at height y. Cull-disabled paint material, so winding does not matter.
static func ribbon(st: SurfaceTool, pts: PackedVector2Array, width: float, y: float) -> void:
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var da := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var db := (pts[mini(i + 2, pts.size() - 1)] - pts[i]).normalized()
		var na := Vector2(-da.y, da.x) * width * 0.5
		var nb := Vector2(-db.y, db.x) * width * 0.5
		var q := [Vector3(a.x + na.x, y, a.y + na.y), Vector3(b.x + nb.x, y, b.y + nb.y), Vector3(b.x - nb.x, y, b.y - nb.y), Vector3(a.x - na.x, y, a.y - na.y)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2((q[k] as Vector3).x, (q[k] as Vector3).z))
			st.add_vertex(q[k])

## Painted arrow: shaft along `pts`, triangular head past the last point.
static func arrow(st: SurfaceTool, pts: PackedVector2Array, shaft_w: float, head_w: float, head_len: float, y: float) -> void:
	ribbon(st, pts, shaft_w, y)
	var tip_dir := (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized()
	var base := pts[pts.size() - 1]
	var n := Vector2(-tip_dir.y, tip_dir.x) * head_w * 0.5
	var tip := base + tip_dir * head_len
	for p in [base + n, tip, base - n]:
		var v := p as Vector2
		st.set_normal(Vector3.UP)
		st.set_uv(v)
		st.add_vertex(Vector3(v.x, y, v.y))

# ---------------------------------------------------------------- floor + paint

func _floor() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var gmi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(HW * 2.0 + 0.6, (Z_N - Z_S) + 6.0)
	gmi.mesh = pm
	gmi.material_override = m.concrete
	ground.add_child(gmi)
	ground.position = Vector3(0.0, 0.0, (Z_N + Z_S) * 0.5 - 2.0)
	var gcs := CollisionShape3D.new()
	var gshape := BoxShape3D.new()
	gshape.size = Vector3(HW * 2.0 + 8.0, 0.4, (Z_N - Z_S) + 16.0)
	gcs.shape = gshape
	gcs.position = Vector3(0.0, -0.2, 0.0)
	ground.add_child(gcs)
	root.add_child(ground)
	_paint()

## White path borders + arrows (the one-way route of the floorplan) and yellow loading / checkout lines.
func _paint() -> void:
	var white := SurfaceTool.new()
	white.begin(Mesh.PRIMITIVE_TRIANGLES)
	var yel := SurfaceTool.new()
	yel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := 0.006
	for s in [-1.0, 1.0]:
		# Border line of the walkway on this side: hugs the trunk, swings out round the Dining and Lounge islands.
		var raw := PackedVector2Array([
			Vector2(s * 2.3, 8.2), Vector2(s * 2.3, -7.4), Vector2(s * 9.4, -10.6), Vector2(s * 9.4, -25.0),
			Vector2(s * 2.3, -28.0), Vector2(s * 2.3, -40.6), Vector2(s * 9.4, -43.6), Vector2(s * 9.4, -56.4),
			Vector2(s * 2.6, -59.0), Vector2(s * 2.6, -61.2)])
		ribbon(white, rounded(raw, 2.6, 10), 0.11, y)
		# Inner border round each island: follows the island at 1.2 m.
		for isl in [[-11.0, -25.0], [-42.6, -57.4]]:
			var z0: float = isl[0]
			var z1: float = isl[1]
			var hx := 5.0 if z0 > -30.0 else 5.4
			var inner := PackedVector2Array([Vector2(s * 1.2, z0 + 0.4), Vector2(s * hx, z0 - 1.2), Vector2(s * hx, z1 + 1.2), Vector2(s * 1.2, z1 - 0.4)])
			ribbon(white, rounded(inner, 1.6, 8), 0.09, y)
	# Straight arrows down the centre lines.
	for a in [[0.0, 5.0], [0.0, -2.5], [-6.9, -15.0], [6.9, -15.0], [-6.9, -21.0], [6.9, -21.0], [0.0, -31.5], [0.0, -37.0],
			[-7.2, -48.0], [7.2, -48.0], [-7.2, -53.5], [7.2, -53.5]]:
		var ax: float = a[0]
		var az: float = a[1]
		arrow(white, PackedVector2Array([Vector2(ax, az + 0.9), Vector2(ax, az - 0.5)]), 0.2, 0.62, 0.55, y)
	# Curved arrows where the route forks round an island and where it merges again.
	for s2 in [-1.0, 1.0]:
		for fork in [[-7.0, 1.0], [-40.2, 1.0], [-25.6, -1.0], [-56.8, -1.0]]:
			var fz: float = fork[0]
			var dirn: float = fork[1]
			var pts := PackedVector2Array()
			for k in 9:
				var t := float(k) / 8.0
				var ang := t * PI * 0.5
				if dirn > 0.0:
					pts.append(Vector2(s2 * (0.9 + 2.6 * (1.0 - cos(ang))), fz - 2.6 * sin(ang) * 0.9))
				else:
					pts.append(Vector2(s2 * (3.9 - 2.6 * sin(ang)), fz - 2.6 * (1.0 - cos(ang)) * 0.9))
			arrow(white, pts, 0.18, 0.58, 0.5, y)
	# Checkout lane and loading-door lines (yellow).
	for lx in [-2.6, 2.6]:
		ribbon(yel, PackedVector2Array([Vector2(lx, -61.0), Vector2(lx, -72.4)]), 0.1, y)
		ribbon(yel, PackedVector2Array([Vector2(lx * 1.25, Z_N - 0.3), Vector2(lx * 1.25, 12.0)]), 0.12, y)
	for cx in CHECKOUT_X:
		var x: float = cx
		ribbon(yel, PackedVector2Array([Vector2(x - 0.85, CHECKOUT_Z + 3.2), Vector2(x - 0.85, CHECKOUT_Z - 4.6)]), 0.07, y)
		ribbon(yel, PackedVector2Array([Vector2(x + 0.85, CHECKOUT_Z + 3.2), Vector2(x + 0.85, CHECKOUT_Z - 4.6)]), 0.07, y)
	for s3 in [-1.0, 1.0]:
		ribbon(yel, PackedVector2Array([Vector2(s3 * (RACK_FRONT - 0.15), RACK_Z0), Vector2(s3 * (RACK_FRONT - 0.15), RACK_Z0 - BAY * RACK_BAYS)]), 0.1, y)
	_paint_mesh(white, m.paint_white, "FloorPaintWhite")
	_paint_mesh(yel, m.paint_yellow, "FloorPaintYellow")
	# Hazard threshold in front of the loading door.
	box(root, Vector3(0.0, 0.004, Z_N - 0.35), Vector3(DOOR_HALF * 2.8, 0.008, 0.5), m.hazard)

func _paint_mesh(st: SurfaceTool, mat: ShaderMaterial, node_name: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	# The paint shader draws both faces: the ribbons' winding varies with the direction they were laid in.
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

## Rectangle of yellow floor tape (vignette platforms and display zones).
func tape_rect(cx: float, cz: float, sx: float, sz: float) -> void:
	var t := 0.06
	for e in [[Vector3(cx, 0.03, cz - sz * 0.5), Vector3(sx + t, 0.006, t)], [Vector3(cx, 0.03, cz + sz * 0.5), Vector3(sx + t, 0.006, t)],
			[Vector3(cx - sx * 0.5, 0.03, cz), Vector3(t, 0.006, sz)], [Vector3(cx + sx * 0.5, 0.03, cz), Vector3(t, 0.006, sz)]]:
		box(root, e[0], e[1], m.safety_yellow)

# ---------------------------------------------------------------- walls

func _walls() -> void:
	var L := Z_N - Z_S
	var zc := (Z_N + Z_S) * 0.5
	for s in [-1.0, 1.0]:
		var sx: float = s
		var w := StaticBody3D.new()
		w.position = Vector3(sx * (HW + 0.15), ROOF_Y * 0.5, zc)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(0.3, ROOF_Y, L + 0.6)
		cs.shape = sh
		w.add_child(cs)
		root.add_child(w)
		box(root, Vector3(sx * (HW + 0.15), 1.6, zc), Vector3(0.3, 3.2, L), m.block_wall)
		box(root, Vector3(sx * (HW + 0.15), 3.2 + (ROOF_Y - 3.2) * 0.5, zc), Vector3(0.3, ROOF_Y - 3.2, L), m.siding)
		box(root, Vector3(sx * (HW - 0.02), 3.22, zc), Vector3(0.06, 0.08, L), m.steel_dark)
		# conduit running along the wall above the racks
		rod(root, Vector3(sx * (HW - 0.12), 10.0, Z_N - 0.5), Vector3(sx * (HW - 0.12), 10.0, Z_S + 0.5), 0.035, m.galvanized)
	# Entry end wall (loading door opening) and exit end wall (EXIT doorway opening).
	_end_wall(Z_N + 0.15, 3.2, 5.2, 1.0)
	_end_wall(Z_S - 0.15, DOOR_HALF, DOOR_H, -1.0)
	for e in [[Z_N - 0.02, PI], [Z_S + 0.02, 0.0]]:
		_high_windows(float(e[0]), float(e[1]))

## End wall with a centred opening (half width `ow`, height `oh`); `face` = +1 faces -Z (entry wall), -1 faces +Z.
func _end_wall(z: float, ow: float, oh: float, _face: float) -> void:
	var side_w := HW + 0.3 - ow
	for s in [-1.0, 1.0]:
		var sx: float = s
		var x := sx * (ow + side_w * 0.5)
		var col := StaticBody3D.new()
		col.position = Vector3(x, ROOF_Y * 0.5, z)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(side_w, ROOF_Y, 0.3)
		cs.shape = sh
		col.add_child(cs)
		root.add_child(col)
		box(root, Vector3(x, 1.6, z), Vector3(side_w, 3.2, 0.3), m.block_wall)
		box(root, Vector3(x, 3.2 + (ROOF_Y - 3.2) * 0.5, z), Vector3(side_w, ROOF_Y - 3.2, 0.3), m.siding)
	box(root, Vector3(0.0, oh + (ROOF_Y - oh) * 0.5, z), Vector3(ow * 2.0, ROOF_Y - oh, 0.3), m.siding, true)

func _high_windows(z: float, yaw: float) -> void:
	var holder := Node3D.new()
	holder.position = Vector3(0.0, 0.0, z)
	holder.rotation.y = yaw
	root.add_child(holder)
	var w := 3.3
	for i in 6:
		var x := -9.0 + i * 3.6
		var pane := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(w, 2.2)
		pane.mesh = q
		pane.material_override = m.frost(Vector2(w, 2.2), false, 1.25)
		pane.position = Vector3(x, 9.3, 0.0)
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(pane)
		for mx in [-w * 0.5, -w * 0.17, w * 0.17, w * 0.5]:
			box(holder, Vector3(x + mx, 9.3, 0.04), Vector3(0.07, 2.3, 0.08), m.steel_dark)
		for my in [8.17, 9.3, 10.43]:
			box(holder, Vector3(x, my, 0.04), Vector3(w + 0.07, 0.07, 0.08), m.steel_dark)
		# snow banked on the outside sill and frost on the glazing bars
		box(holder, Vector3(x, 8.28, -0.05), Vector3(w, 0.12, 0.12), m.snow)
		for k in 5:
			var ic := cyl(holder, Vector3(x - w * 0.4 + k * w * 0.2 + rng.randf_range(-0.1, 0.1), 10.25, 0.06), 0.025, rng.randf_range(0.12, 0.3), m.ice, false, 0.0)
			ic.rotation.x = PI

# ---------------------------------------------------------------- roof, skylights, lamps

func _truss_mesh() -> ArrayMesh:
	var parts: Array = []
	var span := HW * 2.0
	var depth := ROOF_Y - 0.15 - CHORD_Y
	var top := CHORD_Y + depth
	parts.append([Transform3D(Basis(), Vector3(0.0, CHORD_Y, 0.0)), Vector3(span, 0.16, 0.18)])
	parts.append([Transform3D(Basis(), Vector3(0.0, top, 0.0)), Vector3(span, 0.18, 0.2)])
	var n := 16
	var step := span / n
	for i in n + 1:
		var x := -HW + i * step
		parts.append([Transform3D(Basis(), Vector3(x, (CHORD_Y + top) * 0.5, 0.0)), Vector3(0.08, depth, 0.1)])
		if i < n:
			var x2 := x + step
			var a := Vector3(x, CHORD_Y, 0.0) if i % 2 == 0 else Vector3(x, top, 0.0)
			var b := Vector3(x2, top, 0.0) if i % 2 == 0 else Vector3(x2, CHORD_Y, 0.0)
			var d := b - a
			var bas := Basis(Vector3.BACK, atan2(d.y, d.x))
			parts.append([Transform3D(bas, (a + b) * 0.5), Vector3(d.length(), 0.07, 0.08)])
	# gusset plates where the truss meets the walls
	for s in [-1.0, 1.0]:
		parts.append([Transform3D(Basis(), Vector3(s * (HW - 0.3), (CHORD_Y + top) * 0.5, 0.0)), Vector3(0.6, depth + 0.3, 0.03)])
	return merged(parts)

func _roof() -> void:
	var L := Z_N - Z_S
	var zc := (Z_N + Z_S) * 0.5
	var deck := box(root, Vector3(0.0, ROOF_Y + 0.05, zc), Vector3(HW * 2.0 + 0.6, 0.1, L + 0.6), m.roof)
	(deck.get_child(0) as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var truss_x: Array[Transform3D] = []
	var z := Z_N - 3.0
	var tz: Array[float] = []
	while z > Z_S + 1.0:
		truss_x.append(Transform3D(Basis(), Vector3(0.0, 0.0, z)))
		tz.append(z)
		z -= 6.0
	var tmi := _multimesh(_truss_mesh(), m.steel_dark, truss_x, [], "RoofTrusses")
	tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# purlins along the length on top of the trusses
	for px in [-11.0, -8.4, -5.8, -0.6, 0.6, 5.8, 8.4, 11.0]:
		box(root, Vector3(px, ROOF_Y - 0.1, zc), Vector3(0.1, 0.18, L), m.steel_dark)
	# skylights: two per truss bay over the middle of the hall
	var ice_x: Array[Transform3D] = []
	var lump_x: Array[Transform3D] = []
	for i in tz.size() - 1:
		var cz := (tz[i] + tz[i + 1]) * 0.5
		for sx in [-3.2, 3.2]:
			_skylight(Vector3(sx, ROOF_Y, cz), Vector2(4.4, 3.4), ice_x, lump_x)
	var ice_mesh := CylinderMesh.new()
	ice_mesh.top_radius = 0.035
	ice_mesh.bottom_radius = 0.0
	ice_mesh.height = 1.0
	ice_mesh.radial_segments = 6
	ice_mesh.rings = 1
	var imi := _multimesh(ice_mesh, m.ice, ice_x, [], "Icicles")
	imi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lump := SphereMesh.new()
	lump.radius = 0.5
	lump.height = 1.0
	lump.radial_segments = 10
	lump.rings = 5
	var lmi := _multimesh(lump, m.snow, lump_x, [], "SnowDrifts")
	lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _skylight(c: Vector3, size: Vector2, ice_x: Array[Transform3D], lump_x: Array[Transform3D]) -> void:
	var well := 0.45
	var pane := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	pane.mesh = q
	pane.material_override = m.frost(size, true, 2.1)
	pane.rotation.x = PI * 0.5
	pane.position = c + Vector3(0.0, well - 0.02, 0.0)
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pane)
	# light well (four upstand walls) and the curb frame on the deck
	for e in [[Vector3(0.0, 0.0, size.y * 0.5), Vector3(size.x + 0.2, well, 0.08)], [Vector3(0.0, 0.0, -size.y * 0.5), Vector3(size.x + 0.2, well, 0.08)],
			[Vector3(size.x * 0.5, 0.0, 0.0), Vector3(0.08, well, size.y)], [Vector3(-size.x * 0.5, 0.0, 0.0), Vector3(0.08, well, size.y)]]:
		var b := box(root, c + (e[0] as Vector3) + Vector3(0.0, well * 0.5, 0.0), e[1], m.siding)
		(b.get_child(0) as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	box(root, c + Vector3(0.0, -0.03, size.y * 0.5), Vector3(size.x + 0.3, 0.08, 0.14), m.steel_dark)
	box(root, c + Vector3(0.0, -0.03, -size.y * 0.5), Vector3(size.x + 0.3, 0.08, 0.14), m.steel_dark)
	# glazing bars
	for k in range(1, 4):
		box(root, c + Vector3(-size.x * 0.5 + k * size.x / 4.0, well - 0.05, 0.0), Vector3(0.05, 0.05, size.y), m.steel_dark)
	# icicles hanging from the curb, snow lumps packed into the well corners
	var x := -size.x * 0.5 + 0.15
	while x < size.x * 0.5 - 0.1:
		for zs in [-1.0, 1.0]:
			if rng.randf() < 0.65:
				var ln := rng.randf_range(0.15, 0.6)
				var p := c + Vector3(x + rng.randf_range(-0.08, 0.08), -0.07 - ln * 0.5, zs * size.y * 0.5)
				ice_x.append(Transform3D(Basis.from_scale(Vector3(1.0, ln, 1.0)), p))
		x += rng.randf_range(0.18, 0.4)
	for k in 6:
		var zs2 := -1.0 if k % 2 == 0 else 1.0
		var px := rng.randf_range(-size.x * 0.45, size.x * 0.45)
		var sc := Vector3(rng.randf_range(0.5, 1.1), rng.randf_range(0.12, 0.2), rng.randf_range(0.25, 0.4))
		lump_x.append(Transform3D(Basis.from_scale(sc), c + Vector3(px, well - 0.1, zs2 * (size.y * 0.5 - 0.12))))

func _lamps() -> void:
	var col := Color(1.0, 0.93, 0.8)
	var z := Z_N - 6.0
	var k := 0
	while z > Z_S + 3.0:
		for lx in [-6.4, 6.4]:
			var x: float = lx
			var y := 8.3
			cyl(root, Vector3(x, (CHORD_Y + y) * 0.5, z), 0.008, CHORD_Y - y, m.steel_dark)
			cyl(root, Vector3(x, y + 0.12, z), 0.09, 0.22, m.steel_dark)
			cyl(root, Vector3(x, y - 0.12, z), 0.36, 0.34, m.lamp_shade, false, 0.1)
			cyl(root, Vector3(x, y - 0.28, z), 0.2, 0.03, m.bulb)
			spot(Vector3(x, y - 0.3, z), col, 4.2, 15.0, 58.0, false)
		z -= 12.0
		k += 1
	# cool daylight falling through the skylights onto the aisles
	var sz := Z_N - 9.0
	while sz > Z_S + 4.0:
		spot(Vector3(0.0, ROOF_Y - 0.4, sz), Color(0.78, 0.86, 1.0), 2.2, 16.0, 40.0, false)
		sz -= 18.0

func _services() -> void:
	var zc := (Z_N + Z_S) * 0.5
	var L := Z_N - Z_S - 1.0
	# galvanised supply duct with flanged joints and diffusers, hung from the trusses
	var dx := -7.8
	var dy := 9.55
	var duct := cyl(root, Vector3(dx, dy, zc), 0.42, L, m.galvanized)
	duct.rotation.x = PI * 0.5
	var z := Z_N - 1.0
	while z > Z_S + 1.0:
		var fl := cyl(root, Vector3(dx, dy, z), 0.45, 0.05, m.galvanized)
		fl.rotation.x = PI * 0.5
		z -= 2.4
	z = Z_N - 3.0
	while z > Z_S + 1.0:
		rod(root, Vector3(dx, dy + 0.42, z), Vector3(dx, CHORD_Y, z), 0.012, m.steel_dark)
		cyl(root, Vector3(dx, dy - 0.48, z - 3.0), 0.16, 0.12, m.galvanized, false, 0.1)
		z -= 6.0
	# sprinkler main with drops
	var sx := 4.8
	var main := cyl(root, Vector3(sx, 9.95, zc), 0.06, L, m.sprinkler_red)
	main.rotation.x = PI * 0.5
	z = Z_N - 2.0
	while z > Z_S + 1.0:
		cyl(root, Vector3(sx, 9.7, z), 0.015, 0.5, m.sprinkler_red)
		cyl(root, Vector3(sx, 9.43, z), 0.04, 0.04, m.brass)
		z -= 3.6
	# cable tray
	box(root, Vector3(2.0, 9.9, zc), Vector3(0.4, 0.06, L), m.galvanized)

# ---------------------------------------------------------------- pallet racks

func _build_pallet_mesh() -> ArrayMesh:
	var parts: Array = []
	for sx in [-0.45, 0.0, 0.45]:
		parts.append([Transform3D(Basis(), Vector3(sx, 0.072, 0.0)), Vector3(0.1, 0.098, 1.2)])
	for i in 7:
		var z := -0.55 + i * (1.1 / 6.0)
		parts.append([Transform3D(Basis(), Vector3(0.0, 0.133, z)), Vector3(1.0, 0.022, 0.1)])
	for z2 in [-0.55, 0.0, 0.55]:
		parts.append([Transform3D(Basis(), Vector3(0.0, 0.011, z2)), Vector3(1.0, 0.022, 0.1)])
	return merged(parts)

## Rack upright frame in its own space: +X = toward the aisle, posts at x = +-0.55.
func _frame_mesh() -> ArrayMesh:
	var parts: Array = []
	var half := RACK_DEPTH * 0.5 - 0.05
	for px in [-half, half]:
		parts.append([Transform3D(Basis(), Vector3(px, RACK_H * 0.5, 0.0)), Vector3(0.09, RACK_H, 0.08)])
	parts.append([Transform3D(Basis(), Vector3(0.0, 0.25, 0.0)), Vector3(half * 2.0, 0.05, 0.04)])
	parts.append([Transform3D(Basis(), Vector3(0.0, RACK_H - 0.15, 0.0)), Vector3(half * 2.0, 0.05, 0.04)])
	var y := 0.25
	var flip := false
	while y < RACK_H - 0.4:
		var y2 := minf(y + 1.1, RACK_H - 0.15)
		var a := Vector3(-half if flip else half, y, 0.0)
		var b := Vector3(half if flip else -half, y2, 0.0)
		var d := b - a
		parts.append([Transform3D(Basis(Vector3.BACK, atan2(d.y, d.x)), (a + b) * 0.5), Vector3(d.length(), 0.04, 0.035)])
		y = y2
		flip = not flip
	# base plates
	for px in [-half, half]:
		parts.append([Transform3D(Basis(), Vector3(px, 0.006, 0.0)), Vector3(0.16, 0.012, 0.14)])
	return merged(parts)

func _rack_run(s: float) -> void:
	var cx := s * (RACK_FRONT + RACK_DEPTH * 0.5)
	var face := Basis() if s < 0.0 else Basis(Vector3.UP, PI)
	var frames: Array[Transform3D] = []
	var beams: Array[Transform3D] = []
	var guards: Array[Transform3D] = []
	for i in RACK_BAYS + 1:
		var z := RACK_Z0 - i * BAY
		frames.append(Transform3D(face, Vector3(cx, 0.0, z)))
		guards.append(Transform3D(Basis(), Vector3(s * (RACK_FRONT + 0.06), 0.3, z)))
	for i in RACK_BAYS:
		var zc := RACK_Z0 - (i + 0.5) * BAY
		for li in LEVELS.size():
			var ly: float = LEVELS[li]
			if li > 0:
				for side: float in [-1.0, 1.0]:
					var bx := cx + side * (RACK_DEPTH * 0.5 - 0.05)
					beams.append(Transform3D(Basis.from_scale(Vector3(0.05, 0.13, BAY - 0.1)), Vector3(bx, ly - 0.065, zc)))
			var clearance := (float(LEVELS[li + 1]) - ly - 0.35) if li + 1 < LEVELS.size() else 1.35
			for slot in [-0.66, 0.66]:
				if rng.randf() < 0.1:
					continue
				var p := Vector3(cx, ly, zc + float(slot))
				_pallet_load(p, rng.randf_range(-0.03, 0.03), clearance, s)
	var fmi := _multimesh(_frame_mesh(), m.rack_upright, frames, [], "RackFrames")
	fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_multimesh(_unit_box, m.rack_beam, beams, [], "RackBeams")
	var guard_mesh := BoxMesh.new()
	guard_mesh.size = Vector3(0.24, 0.6, 0.22)
	_multimesh(guard_mesh, m.safety_yellow, guards, [], "ColumnGuards")
	# one solid block for the whole run
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(RACK_DEPTH, RACK_H, BAY * RACK_BAYS)
	cs.shape = sh
	sb.position = Vector3(cx, RACK_H * 0.5, RACK_Z0 - BAY * RACK_BAYS * 0.5)
	sb.add_child(cs)
	root.add_child(sb)
	# aisle-end placards on the first upright
	var tag := Node3D.new()
	tag.position = Vector3(s * (RACK_FRONT - 0.02), 2.0, RACK_Z0 - 0.3)
	tag.rotation.y = -s * PI * 0.5
	root.add_child(tag)
	box(tag, Vector3.ZERO, Vector3(0.5, 0.7, 0.02), m.sign_yellow)
	label(tag, "AISLE\n%d" % (12 if s < 0.0 else 13), Vector3(0.0, 0.0, 0.015), Color(0.05, 0.05, 0.05), 64, 0.004)

## Pallet (on the floor or a beam level, top of beam at y) with a stack of cardboard at most `clearance` tall.
func _pallet_load(p: Vector3, yaw: float, clearance: float, s: float) -> void:
	var bas := Basis(Vector3.UP, yaw)
	pallets.append(Transform3D(bas, p))
	var top := p.y + 0.144
	var kind := rng.randi_range(0, 4)
	var maxh := maxf(clearance - 0.144, 0.3)
	match kind:
		0: # one big carton
			var sz := Vector3(rng.randf_range(0.85, 1.0), rng.randf_range(0.5, minf(1.5, maxh)), rng.randf_range(1.0, 1.18))
			add_carton(p + Vector3(0.0, top - p.y + sz.y * 0.5, 0.0), sz, yaw)
		1: # flat-packs lying flat
			var y := top
			var n := rng.randi_range(4, 9)
			for i in n:
				var h := rng.randf_range(0.08, 0.2)
				if y + h - top > maxh:
					break
				var sz2 := Vector3(rng.randf_range(0.55, 0.95), h, rng.randf_range(1.0, 1.2))
				add_carton(Vector3(p.x + rng.randf_range(-0.04, 0.04), y + h * 0.5, p.z + rng.randf_range(-0.03, 0.03)), sz2, yaw + rng.randf_range(-0.04, 0.04))
				y += h
		2: # two columns
			for cz in [-0.3, 0.3]:
				var y2 := top
				for i2 in rng.randi_range(1, 3):
					var h2 := rng.randf_range(0.3, 0.6)
					if y2 + h2 - top > maxh:
						break
					var sz3 := Vector3(rng.randf_range(0.8, 0.98), h2, rng.randf_range(0.5, 0.58))
					add_carton(Vector3(p.x, y2 + h2 * 0.5, p.z + float(cz)), sz3, yaw + rng.randf_range(-0.05, 0.05))
					y2 += h2
		_: # 2x2 small cartons, one or two layers
			var y3 := top
			for layer in rng.randi_range(1, 2):
				var h3 := rng.randf_range(0.3, 0.55)
				if y3 + h3 - top > maxh:
					break
				for qx in [-0.24, 0.24]:
					for qz in [-0.29, 0.29]:
						if rng.randf() < 0.12:
							continue
						add_carton(Vector3(p.x + float(qx), y3 + h3 * 0.5, p.z + float(qz)), Vector3(0.46, h3, 0.56), yaw + rng.randf_range(-0.08, 0.08))
				y3 += h3

func add_carton(center: Vector3, size: Vector3, yaw: float) -> void:
	boxes.append([Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), center), size, rng.randf()])

## Free-standing pallet of flat-packs on the showroom floor, with its own collider. Returns the stack height.
func pallet_stack(x: float, z: float, yaw: float, layers: int) -> float:
	var p := Vector3(x, 0.0, z)
	pallets.append(Transform3D(Basis(Vector3.UP, yaw), p))
	var y := 0.144
	for i in layers:
		var h := rng.randf_range(0.12, 0.3)
		add_carton(Vector3(x + rng.randf_range(-0.03, 0.03), y + h * 0.5, z + rng.randf_range(-0.03, 0.03)), Vector3(rng.randf_range(0.8, 0.98), h, rng.randf_range(1.05, 1.2)), yaw + rng.randf_range(-0.05, 0.05))
		y += h
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.0, y, 1.2)
	cs.shape = sh
	sb.position = Vector3(x, y * 0.5, z)
	sb.rotation.y = yaw
	sb.add_child(cs)
	root.add_child(sb)
	return y

# ---------------------------------------------------------------- entry: loading door + turnstiles

func _entry() -> void:
	var z := Z_N - 0.05
	# roll-up loading door: slats, guide rails, hazard-striped jambs, motor housing
	for i in 20:
		var y := 0.13 + i * 0.255
		box(root, Vector3(0.0, y, z - 0.04), Vector3(6.4, 0.24, 0.05), m.galvanized)
		box(root, Vector3(0.0, y + 0.12, z - 0.07), Vector3(6.4, 0.02, 0.02), m.steel_dark)
	box(root, Vector3(0.0, 0.05, z - 0.08), Vector3(6.4, 0.1, 0.08), m.rubber)
	for s in [-1.0, 1.0]:
		box(root, Vector3(s * 3.35, 2.6, z - 0.12), Vector3(0.3, 5.2, 0.12), m.hazard)
		box(root, Vector3(s * 3.25, 2.6, z - 0.2), Vector3(0.08, 5.2, 0.1), m.steel_dark)
	box(root, Vector3(0.0, 5.45, z - 0.25), Vector3(7.0, 0.5, 0.45), m.steel_dark)
	box(root, Vector3(3.9, 5.45, z - 0.25), Vector3(0.5, 0.4, 0.4), m.galvanized)
	var ctl := box(root, Vector3(4.0, 1.4, z - 0.08), Vector3(0.25, 0.35, 0.1), m.safety_yellow)
	box(ctl, Vector3(0.0, 0.06, -0.06), Vector3(0.06, 0.06, 0.02), m.light_green)
	box(ctl, Vector3(0.0, -0.06, -0.06), Vector3(0.06, 0.06, 0.02), m.light_red)
	# fire extinguisher, alarm and electrical panels on the end wall
	var ext := Vector3(-5.2, 0.0, z - 0.12)
	cyl(root, ext + Vector3(0.0, 0.55, 0.0), 0.09, 0.5, m.sprinkler_red)
	cyl(root, ext + Vector3(0.0, 0.86, 0.0), 0.03, 0.1, m.steel_dark)
	box(root, ext + Vector3(0.0, 1.5, 0.05), Vector3(0.3, 0.3, 0.02), m.tag_red)
	box(root, Vector3(-6.4, 1.9, z - 0.08), Vector3(0.22, 0.22, 0.1), m.sprinkler_red)
	for i in 3:
		var px := 6.0 + i * 0.75
		box(root, Vector3(px, 1.6, z - 0.12), Vector3(0.6, 0.8, 0.2), m.counter_white)
		box(root, Vector3(px, 1.75, z - 0.23), Vector3(0.12, 0.08, 0.02), m.sign_yellow)
		rod(root, Vector3(px, 2.0, z - 0.1), Vector3(px, 9.0, z - 0.1), 0.025, m.galvanized)
	# turnstile line: cabinets, arms (outer lanes closed), glass barriers out to the racks
	for i in TURNSTILE_X.size():
		var x: float = TURNSTILE_X[i]
		var cab := box(root, Vector3(x, 0.5, TURNSTILE_Z), Vector3(0.28, 1.0, 1.1), m.chrome, true)
		box(cab, Vector3(0.0, 0.51, 0.0), Vector3(0.3, 0.03, 1.12), m.steel_dark)
		box(cab, Vector3(0.0, 0.53, 0.25), Vector3(0.16, 0.02, 0.22), m.screen_dark)
		var closed_lane := i == 0 or i == TURNSTILE_X.size() - 1
		box(cab, Vector3(0.0, 0.535, -0.3), Vector3(0.1, 0.02, 0.06), m.light_red if closed_lane else m.light_green)
		if i < TURNSTILE_X.size() - 1:
			var lane_closed := i == 0 or i == TURNSTILE_X.size() - 2
			var ax := x + 0.14
			if lane_closed:
				box(root, Vector3(ax + 1.05, 0.88, TURNSTILE_Z), Vector3(2.1, 0.05, 0.05), m.chrome, true)
			else:
				rod(root, Vector3(ax, 0.88, TURNSTILE_Z), Vector3(ax + 0.08, 0.3, TURNSTILE_Z), 0.025, m.chrome)
	for s: float in [-1.0, 1.0]:
		var x0 := s * 6.15
		var x1 := s * (RACK_FRONT - 0.05)
		var gx := (x0 + x1) * 0.5
		var w := absf(x1 - x0)
		box(root, Vector3(gx, 0.6, TURNSTILE_Z), Vector3(w, 1.1, 0.025), m.glass, true)
		box(root, Vector3(gx, 1.17, TURNSTILE_Z), Vector3(w, 0.04, 0.05), m.chrome)
		var k := 0
		while k * 1.2 <= w:
			cyl(root, Vector3(x0 + s * k * 1.2, 0.6, TURNSTILE_Z), 0.025, 1.2, m.chrome)
			k += 1
	# overhead sign over the turnstiles
	hang_sign(Vector3(0.0, 4.6, TURNSTILE_Z - 0.2), 4.4, "SHOWROOM", 0)
	# self-serve pallet and bins in the vestibule corners
	pallet_stack(-10.2, 14.8, 0.1, 6)
	pallet_stack(-10.2, 12.6, -0.05, 4)
	var bin := box(root, Vector3(10.0, 0.55, 15.6), Vector3(1.6, 1.1, 1.0), m.rope_blue, true)
	box(bin, Vector3(0.0, 0.57, 0.0), Vector3(1.66, 0.06, 1.06), m.steel_dark)
	label(bin, "RECYCLE", Vector3(0.0, 0.1, -0.505), Color(0.95, 0.95, 0.95), 48, 0.004, PI)

# ---------------------------------------------------------------- hanging signs

## Yellow hanging aisle sign: arrow (0 ahead, 1 left, 2 right), pictogram, text; readable from +Z, printed on both faces.
func hang_sign(pos: Vector3, width: float, text: String, arrow_dir: int) -> void:
	var h := Node3D.new()
	h.position = pos
	root.add_child(h)
	var hh := 0.8
	box(h, Vector3.ZERO, Vector3(width, hh, 0.08), m.sign_yellow)
	box(h, Vector3(0.0, hh * 0.5 + 0.02, 0.0), Vector3(width + 0.04, 0.04, 0.1), m.steel_dark)
	for sx in [-width * 0.38, width * 0.38]:
		cyl(h, Vector3(float(sx), (CHORD_Y - pos.y) * 0.5 + hh * 0.25, 0.0), 0.006, CHORD_Y - pos.y - hh * 0.5, m.steel_dark)
	for face in [1.0, -1.0]:
		var f: float = face
		var fh := Node3D.new()
		fh.rotation.y = 0.0 if f > 0.0 else PI
		h.add_child(fh)
		var ax := -width * 0.5 + 0.42
		var dir := arrow_dir
		if f < 0.0 and dir != 0:
			dir = 3 - dir
		_sign_arrow(fh, Vector3(ax, 0.0, 0.045), dir)
		box(fh, Vector3(ax + 0.62, 0.0, 0.045), Vector3(0.5, 0.5, 0.01), m.sign_black)
		box(fh, Vector3(ax + 0.62, -0.06, 0.052), Vector3(0.3, 0.14, 0.006), m.placard_paper)
		box(fh, Vector3(ax + 0.62, 0.08, 0.052), Vector3(0.06, 0.16, 0.006), m.placard_paper)
		label(fh, text, Vector3(ax + 0.95 + (width - 1.4) * 0.5 - 0.1, 0.06, 0.05), Color(0.04, 0.04, 0.04), 60, 0.0055)
		box(fh, Vector3(ax + 0.95 + (width - 1.4) * 0.5 - 0.1, -0.22, 0.045), Vector3(width - 1.6, 0.04, 0.006), m.sign_black)

func _sign_arrow(parent: Node3D, c: Vector3, dir: int) -> void:
	var a := Node3D.new()
	a.position = c
	a.rotation.z = [0.0, PI * 0.5, -PI * 0.5][clampi(dir, 0, 2)]
	parent.add_child(a)
	box(a, Vector3(0.0, -0.06, 0.0), Vector3(0.07, 0.42, 0.01), m.sign_black)
	box_rot(a, Vector3(-0.08, 0.1, 0.0), Vector3(0.07, 0.26, 0.01), m.sign_black, 0.0).rotation.z = -0.78
	box_rot(a, Vector3(0.08, 0.1, 0.0), Vector3(0.07, 0.26, 0.01), m.sign_black, 0.0).rotation.z = 0.78

# ---------------------------------------------------------------- checkout + exit doorway

func _checkout() -> void:
	for i in CHECKOUT_X.size():
		var x: float = CHECKOUT_X[i]
		var c := Node3D.new()
		c.position = Vector3(x, 0.0, CHECKOUT_Z)
		root.add_child(c)
		box(c, Vector3(0.0, 0.45, -0.7), Vector3(0.9, 0.9, 3.6), m.counter_white, true)
		box(c, Vector3(0.0, 0.06, -0.7), Vector3(0.92, 0.12, 3.62), m.steel_dark)
		box(c, Vector3(0.0, 0.915, 0.15), Vector3(0.6, 0.03, 1.8), m.rubber)
		for rz in [1.05, -0.75]:
			var r := cyl(c, Vector3(0.0, 0.92, float(rz)), 0.04, 0.6, m.chrome)
			r.rotation.z = PI * 0.5
		box(c, Vector3(0.0, 0.905, -1.25), Vector3(0.6, 0.01, 0.45), m.glass)
		box(c, Vector3(0.0, 0.92, -2.05), Vector3(0.86, 0.02, 0.8), m.steel_dark)
		box(c, Vector3(-0.38, 1.0, 0.15), Vector3(0.04, 0.16, 1.8), m.chrome)
		# register screen on its pole, card terminal, receipt printer
		cyl(c, Vector3(0.3, 1.15, -1.2), 0.02, 0.5, m.chrome)
		var scr := box(c, Vector3(0.3, 1.5, -1.2), Vector3(0.05, 0.3, 0.4), m.screen_dark)
		scr.rotation.z = 0.15
		box(scr, Vector3(-0.03, 0.0, 0.0), Vector3(0.005, 0.25, 0.35), m.glow(Color(0.35, 0.6, 0.9), Color(0.2, 0.3, 0.4), 1.2))
		box(c, Vector3(-0.2, 1.0, -1.5), Vector3(0.1, 0.16, 0.08), m.sign_black)
		box(c, Vector3(0.25, 0.97, -1.6), Vector3(0.14, 0.1, 0.18), m.counter_white)
		# lane light pole with its number
		cyl(c, Vector3(0.38, 1.6, 1.0), 0.025, 3.2, m.chrome)
		var lamp := box(c, Vector3(0.38, 3.3, 1.0), Vector3(0.26, 0.4, 0.26), m.sign_black)
		box(lamp, Vector3(0.0, 0.0, 0.135), Vector3(0.2, 0.34, 0.01), m.light_green if i % 2 == 0 else m.light_red)
		label(lamp, str(i + 1), Vector3(0.0, 0.0, 0.142), Color(0.05, 0.05, 0.05), 96, 0.004)
		# stacked shopping baskets at the lane mouth
		for k in 3:
			var b := box(c, Vector3(-0.55, 0.12 + k * 0.08, 1.6), Vector3(0.36, 0.22, 0.5), m.rope_blue)
			b.rotation.y = 0.1 * k
		# cashier stool
		var stool := Vector3(0.9 * (1.0 if x < 0.0 else -1.0), 0.0, -0.9)
		cyl(c, stool + Vector3(0.0, 0.35, 0.0), 0.03, 0.7, m.chrome)
		cyl(c, stool + Vector3(0.0, 0.72, 0.0), 0.18, 0.06, m.rubber)
	hang_sign(Vector3(0.0, 4.4, -58.8), 4.0, "CHECKOUT", 0)

func _exit_doorway() -> void:
	var z := Z_S
	# jambs and head with green neon reveal
	for s in [-1.0, 1.0]:
		box(root, Vector3(s * (DOOR_HALF + 0.12), DOOR_H * 0.5, z + 0.05), Vector3(0.24, DOOR_H, 0.5), m.steel_dark)
		box(root, Vector3(s * (DOOR_HALF - 0.02), DOOR_H * 0.5, z + 0.05), Vector3(0.04, DOOR_H - 0.1, 0.3), m.exit_green)
	box(root, Vector3(0.0, DOOR_H + 0.12, z + 0.05), Vector3(DOOR_HALF * 2.0 + 0.48, 0.24, 0.5), m.steel_dark)
	box(root, Vector3(0.0, DOOR_H - 0.02, z + 0.05), Vector3(DOOR_HALF * 2.0, 0.04, 0.3), m.exit_green)
	# EXIT light box over the door
	var sign_box := box(root, Vector3(0.0, DOOR_H + 0.75, z + 0.25), Vector3(2.2, 0.7, 0.22), m.exit_green)
	label(sign_box, "EXIT", Vector3(0.0, 0.0, 0.115), Color(0.97, 1.0, 0.97), 160, 0.0045)
	# vestibule beyond: floor mat, side walls, glowing ceiling, slid-open glass doors
	var vz := z - 2.4
	box(root, Vector3(0.0, 0.01, vz), Vector3(DOOR_HALF * 2.0, 0.02, 4.4), m.rubber)
	for s2 in [-1.0, 1.0]:
		box(root, Vector3(s2 * (DOOR_HALF + 0.1), DOOR_H * 0.5, vz), Vector3(0.2, DOOR_H, 4.6), m.counter_white, true)
		box(root, Vector3(s2 * (DOOR_HALF - 0.45), 2.2, z - 3.0), Vector3(0.9, 4.2, 0.04), m.glass)
		box(root, Vector3(s2 * (DOOR_HALF - 0.45), 2.2, z - 3.0), Vector3(0.95, 0.06, 0.07), m.chrome)
	box(root, Vector3(0.0, DOOR_H, vz), Vector3(DOOR_HALF * 2.0 + 0.4, 0.1, 4.6), m.glow(Color(0.55, 1.0, 0.7), Color(0.85, 1.0, 0.9), 2.4))
	box(root, Vector3(0.0, DOOR_H * 0.5, z - 4.7), Vector3(DOOR_HALF * 2.0 + 0.4, DOOR_H, 0.2), m.frost(Vector2(4.8, 5.6), false, 2.6), true)
	var l: OmniLight3D = car.call("_add_light", root, Vector3(0.0, 3.4, z - 1.6), Color(0.45, 1.0, 0.6), 2.6, 9.0)
	l.shadow_enabled = false
	car.call("_add_light", root, Vector3(0.0, 4.4, z + 2.5), Color(0.6, 1.0, 0.72), 1.1, 7.0)
