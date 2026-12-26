extends RefCounted
## Vault / Treasure Car (treasure_car_1) hall, built in code to match the bank-vault reference picture:
## riveted barrel-vault ceiling on brass ribs, steel trusses with hanging pendant lanterns, mezzanine walkways with railings
## on both sides, safe-deposit box walls and barred wheel-lock gates on both floors, the circular wheel-lock vault door at
## the far end (it is the EXIT: it swings open when the car is cleared) with two defence turrets, the entry door, consoles,
## tread-plate walkways with gold trim and live cyan circuit lines.
## Everything is in hall-local metres; treasure_car_1.gd scales the whole hall by vault_car_scale.
## The central dais + vault cache and the mini lockers are NOT built here (the car builds those at player size).
##   var out := VaultBuilder.new().build(hall_root, materials, used_locker_slots, vault_car_scale)

const VaultMaterials := preload("res://scripts/vault_car_materials.gd")

const HW := 7.0
const Z_MIN := -27.7
const Z_MAX := 17.6
const SPRING := 7.4
const RISE := 3.0
const DECK_Y := 3.6
const DECK_D := 1.7
const RIB_Z0 := -25.2
const RIB_STEP := 5.0
const RIB_COUNT := 9
const BAY_COUNT := 8
const HOLE_R := 2.8
const DOOR_R := 2.65
const DOOR_CY := 2.8
const HINGE_X := -3.0
## Mini locker mounting height (centre, metres above the floor) and the wall area cut free for each one.
const LOCKER_Y := 1.16
const LOCKER_CUT := Vector2(1.12, 1.3)
## Ground-floor bay layout from the vault end (bay 0) to the entry (bay 7). "bank" bays hold the mini lockers.
const GROUND_LEFT := ["bank", "gate", "bank", "bank", "gate", "bank", "bank", "gate"]
const GROUND_RIGHT := ["gate", "bank", "bank", "gate", "bank", "bank", "gate", "bank"]

var M: VaultMaterials
var root: Node3D
var out: Dictionary = {}
var _scale: float = 1.0
var _cuts: Array = []
var _batches: Dictionary = {}
var _mesh_cache: Dictionary = {}

static func bay_center(i: int) -> float:
	return RIB_Z0 + RIB_STEP * (float(i) + 0.5)

static func rib_z(i: int) -> float:
	return RIB_Z0 + RIB_STEP * float(i)

## Every mini-locker wall slot, in the order they get used: one per "bank" bay (entry end first, alternating walls),
## then two more per bank bay. Each: {"side": -1.0 / 1.0, "z": hall-local z}.
static func locker_slots() -> Array:
	var primary: Array = []
	var secondary: Array = []
	for i in range(BAY_COUNT - 1, -1, -1):
		for side in [-1.0, 1.0]:
			var sd: float = side
			var kinds: Array = GROUND_LEFT if sd < 0.0 else GROUND_RIGHT
			if str(kinds[i]) != "bank":
				continue
			var zc := bay_center(i)
			primary.append({"side": sd, "z": zc})
			secondary.append({"side": sd, "z": zc - 1.45})
			secondary.append({"side": sd, "z": zc + 1.45})
	return primary + secondary

## Ceiling height (inner shell surface) above hall-local x.
static func arch_y_at(x: float) -> float:
	var k := clampf(x / HW, -1.0, 1.0)
	return SPRING + RISE * sqrt(maxf(0.0, 1.0 - k * k))

func build(hall: Node3D, mats: VaultMaterials, used_slots: Array, hall_scale: float) -> Dictionary:
	M = mats
	root = hall
	_scale = maxf(hall_scale, 0.1)
	_cuts = used_slots
	out = {"lanterns": [], "turret_heads": [], "door_bolts": [], "door_gears": [], "glows": []}
	_build_floor()
	_build_walls()
	_build_end_walls()
	_build_ceiling()
	_build_trusses()
	_build_mezzanines()
	_build_wall_bays()
	_build_floor_inlays()
	_build_vault_door()
	_build_turrets()
	_build_entry_door()
	_build_consoles()
	_build_lanterns()
	_build_fill_lights()
	_flush_batches()
	return out

# ---------------------------------------------------------------- primitives

func _box_mesh(size: Vector3) -> BoxMesh:
	var key := "b%.3f_%.3f_%.3f" % [size.x, size.y, size.z]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var bm := BoxMesh.new()
	bm.size = size
	_mesh_cache[key] = bm
	return bm

func _cyl_mesh(r_bot: float, r_top: float, h: float, seg: int) -> CylinderMesh:
	var key := "c%.3f_%.3f_%.3f_%d" % [r_bot, r_top, h, seg]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var cm := CylinderMesh.new()
	cm.bottom_radius = r_bot
	cm.top_radius = r_top
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	_mesh_cache[key] = cm
	return cm

func _torus_mesh(r_in: float, r_out: float, rings: int = 32, sides: int = 8) -> TorusMesh:
	var key := "t%.3f_%.3f_%d_%d" % [r_in, r_out, rings, sides]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var tm := TorusMesh.new()
	tm.inner_radius = r_in
	tm.outer_radius = r_out
	tm.rings = rings
	tm.ring_segments = sides
	_mesh_cache[key] = tm
	return tm

func _sphere_mesh(r: float, seg: int = 10) -> SphereMesh:
	var key := "s%.3f_%d" % [r, seg]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = seg
	sm.rings = maxi(seg / 2, 3)
	_mesh_cache[key] = sm
	return sm

func _mi(parent: Node, mesh: Mesh, mat: Material, xf: Transform3D, shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func box(parent: Node, pos: Vector3, size: Vector3, mat: Material, shadow: bool = true) -> MeshInstance3D:
	return _mi(parent, _box_mesh(size), mat, Transform3D(Basis(), pos), shadow)

## Cylinder: axis "y" (default), "x" or "z".
func cyl(parent: Node, pos: Vector3, r: float, h: float, mat: Material, axis: String = "y", seg: int = 16, r_top: float = -1.0, shadow: bool = true) -> MeshInstance3D:
	return _mi(parent, _cyl_mesh(r, r if r_top < 0.0 else r_top, h, seg), mat, Transform3D(_axis_basis(axis), pos), shadow)

static func _axis_basis(axis: String) -> Basis:
	if axis == "x":
		return Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5)
	if axis == "z":
		return Basis(Vector3(1.0, 0.0, 0.0), PI * 0.5)
	return Basis()

func _collider(parent: Node, pos: Vector3, size: Vector3, basis: Basis = Basis()) -> StaticBody3D:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.add_child(cs)
	sb.transform = Transform3D(basis, pos)
	parent.add_child(sb)
	return sb

## Queues one instance (hall-local transform) into a shared MultiMesh per mesh+material.
func batch(mesh: Mesh, mat: Material, xf: Transform3D, shadow: bool = true) -> void:
	var key := "%d_%d_%d" % [mesh.get_instance_id(), mat.get_instance_id(), 1 if shadow else 0]
	if not _batches.has(key):
		_batches[key] = {"mesh": mesh, "mat": mat, "shadow": shadow, "xf": []}
	(_batches[key]["xf"] as Array).append(xf)

func bbox(pos: Vector3, size: Vector3, mat: Material, basis: Basis = Basis(), shadow: bool = true) -> void:
	batch(_box_mesh(size), mat, Transform3D(basis, pos), shadow)

## Box from a to b (any direction), `thick` square section.
func bbeam(a: Vector3, b: Vector3, thick: float, mat: Material, shadow: bool = true) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.001:
		return
	var dn := d / l
	var up := Vector3.UP if absf(dn.y) < 0.95 else Vector3.RIGHT
	batch(_box_mesh(Vector3(thick, thick, l)), mat, Transform3D(Basis.looking_at(dn, up), (a + b) * 0.5), shadow)

func _flush_batches() -> void:
	for key in _batches:
		var b: Dictionary = _batches[key]
		var xs: Array = b["xf"]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = b["mesh"]
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = b["mat"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(b["shadow"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)
	_batches.clear()

static func _hash(a: float, b: float) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233) * 43758.5453, 1.0)

# ---------------------------------------------------------------- custom meshes

## Adds a triangle wound so its front face is on the side of the normals (Godot: clockwise = front).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		var t := b
		b = c
		c = t
		var tn := nb
		nb = nc
		nc = tn
		var tu := ub
		ub = uc
		uc = tu
	st.set_normal(na)
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_normal(nb)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_normal(nc)
	st.set_uv(uc)
	st.add_vertex(c)

static func _quad(st: SurfaceTool, p: Array, n: Array, uv: Array) -> void:
	_tri(st, p[0], p[1], p[2], n[0], n[1], n[2], uv[0], uv[1], uv[2])
	_tri(st, p[0], p[2], p[3], n[0], n[2], n[3], uv[0], uv[2], uv[3])

static func _flat_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, uv: Array) -> void:
	_quad(st, [p0, p1, p2, p3], [n, n, n, n], uv)

## Point on the ceiling ellipse (theta 0 = right spring line, PI = left) and its inward unit normal.
static func _arch_pt(th: float) -> Vector2:
	return Vector2(HW * cos(th), SPRING + RISE * sin(th))

static func _arch_in(th: float) -> Vector2:
	return -Vector2(cos(th) / HW, sin(th) / RISE).normalized()

## Ceiling shell: the inner face of the elliptical barrel vault, UVs in metres (u = around the arch, v = along the car).
func _shell_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 56
	var zsegs := 9
	var acc := PackedFloat32Array()
	acc.resize(n + 1)
	acc[0] = 0.0
	for i in range(1, n + 1):
		acc[i] = acc[i - 1] + _arch_pt(PI * float(i - 1) / n).distance_to(_arch_pt(PI * float(i) / n))
	for i in n:
		var t0 := PI * float(i) / n
		var t1 := PI * float(i + 1) / n
		var p0 := _arch_pt(t0)
		var p1 := _arch_pt(t1)
		var n0 := _arch_in(t0)
		var n1 := _arch_in(t1)
		for k in zsegs:
			var z0 := lerpf(Z_MIN, Z_MAX, float(k) / zsegs)
			var z1 := lerpf(Z_MIN, Z_MAX, float(k + 1) / zsegs)
			var nn0 := Vector3(n0.x, n0.y, 0.0)
			var nn1 := Vector3(n1.x, n1.y, 0.0)
			_quad(st, [Vector3(p0.x, p0.y, z0), Vector3(p1.x, p1.y, z0), Vector3(p1.x, p1.y, z1), Vector3(p0.x, p0.y, z1)],
				[nn0, nn1, nn1, nn0], [Vector2(acc[i], z0), Vector2(acc[i + 1], z0), Vector2(acc[i + 1], z1), Vector2(acc[i], z1)])
	st.generate_tangents()
	return st.commit()

## Rectangular section swept along a path in the XY plane: `thick` toward `inward`, `depth` along Z (centred).
func _sweep_mesh(pts: PackedVector2Array, inward: PackedVector2Array, thick: float, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hz := depth * 0.5
	var acc := 0.0
	for i in range(pts.size() - 1):
		var a0 := pts[i]
		var a1 := pts[i + 1]
		var b0 := a0 + inward[i] * thick
		var b1 := a1 + inward[i + 1] * thick
		var seg := a0.distance_to(a1)
		var no0 := Vector3(-inward[i].x, -inward[i].y, 0.0)
		var no1 := Vector3(-inward[i + 1].x, -inward[i + 1].y, 0.0)
		var uva := [Vector2(acc, 0.0), Vector2(acc + seg, 0.0), Vector2(acc + seg, depth), Vector2(acc, depth)]
		_quad(st, [Vector3(a0.x, a0.y, -hz), Vector3(a1.x, a1.y, -hz), Vector3(a1.x, a1.y, hz), Vector3(a0.x, a0.y, hz)], [no0, no1, no1, no0], uva)
		_quad(st, [Vector3(b0.x, b0.y, -hz), Vector3(b1.x, b1.y, -hz), Vector3(b1.x, b1.y, hz), Vector3(b0.x, b0.y, hz)], [-no0, -no1, -no1, -no0], uva)
		var uvf := [Vector2(acc, 0.0), Vector2(acc + seg, 0.0), Vector2(acc + seg, thick), Vector2(acc, thick)]
		_flat_quad(st, Vector3(a0.x, a0.y, hz), Vector3(a1.x, a1.y, hz), Vector3(b1.x, b1.y, hz), Vector3(b0.x, b0.y, hz), Vector3(0, 0, 1), uvf)
		_flat_quad(st, Vector3(a0.x, a0.y, -hz), Vector3(a1.x, a1.y, -hz), Vector3(b1.x, b1.y, -hz), Vector3(b0.x, b0.y, -hz), Vector3(0, 0, -1), uvf)
		acc += seg
	return st.commit()

## Flat ring in the XY plane facing +Z (r0 may be 0 for a disc).
func _annulus_xy(r0: float, r1: float, seg: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nz := Vector3(0, 0, 1)
	for i in seg:
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var p := [Vector3(d0.x * r0, d0.y * r0, 0), Vector3(d1.x * r0, d1.y * r0, 0), Vector3(d1.x * r1, d1.y * r1, 0), Vector3(d0.x * r1, d0.y * r1, 0)]
		var uv := [Vector2(p[0].x, p[0].y), Vector2(p[1].x, p[1].y), Vector2(p[2].x, p[2].y), Vector2(p[3].x, p[3].y)]
		_flat_quad(st, p[0], p[1], p[2], p[3], nz, uv)
	return st.commit()

## Open tube along Z (length centred on 0), faces pointing inward.
func _tube_in_mesh(r: float, length: float, seg: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hz := length * 0.5
	for i in seg:
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		var d0 := Vector3(cos(a0), sin(a0), 0.0)
		var d1 := Vector3(cos(a1), sin(a1), 0.0)
		var u0 := r * a0
		var u1 := r * a1
		_quad(st, [d0 * r + Vector3(0, 0, -hz), d1 * r + Vector3(0, 0, -hz), d1 * r + Vector3(0, 0, hz), d0 * r + Vector3(0, 0, hz)],
			[-d0, -d1, -d1, -d0], [Vector2(u0, -hz), Vector2(u1, -hz), Vector2(u1, hz), Vector2(u0, hz)])
	st.generate_tangents()
	return st.commit()

static func _inside_profile(p: Vector2) -> bool:
	if p.y < -0.001 or absf(p.x) > HW + 0.001:
		return false
	if p.y <= SPRING:
		return true
	var e := Vector2(p.x / HW, (p.y - SPRING) / RISE)
	return e.length_squared() <= 1.0 + 0.0005

static func _ray_to_profile(c: Vector2, d: Vector2) -> float:
	var lo := 0.0
	var hi := 20.0
	for _i in 24:
		var mid := (lo + hi) * 0.5
		if _inside_profile(c + d * mid):
			lo = mid
		else:
			hi = mid
	return lo

## End wall filling the hall's cross-section (rectangle + elliptical vault) with an optional round hole, facing `nz`.
func _end_wall_mesh(c: Vector2, r_in: float, nz: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 192
	var n := Vector3(0, 0, nz)
	for i in seg:
		var a0 := TAU * float(i) / seg
		var a1 := TAU * float(i + 1) / seg
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var i0 := c + d0 * r_in
		var i1 := c + d1 * r_in
		var o0 := c + d0 * _ray_to_profile(c, d0)
		var o1 := c + d1 * _ray_to_profile(c, d1)
		_flat_quad(st, Vector3(i0.x, i0.y, 0), Vector3(i1.x, i1.y, 0), Vector3(o1.x, o1.y, 0), Vector3(o0.x, o0.y, 0), n, [i0, i1, o1, o0])
	return st.commit()

# ---------------------------------------------------------------- floor, walls, ceiling

func _build_floor() -> void:
	var length := Z_MAX - Z_MIN
	var zc := (Z_MAX + Z_MIN) * 0.5
	box(root, Vector3(0.0, -0.05, zc), Vector3(HW * 2.0, 0.1, length), M.floor_plate, false)
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var gcs := CollisionShape3D.new()
	var gshape := BoxShape3D.new()
	gshape.size = Vector3(64.0, 0.4, 80.0)
	gcs.shape = gshape
	gcs.position = Vector3(0.0, -0.2, zc)
	ground.add_child(gcs)
	root.add_child(ground)

func _build_walls() -> void:
	var length := Z_MAX - Z_MIN
	var zc := (Z_MAX + Z_MIN) * 0.5
	for side in [-1.0, 1.0]:
		var s: float = side
		box(root, Vector3(s * (HW + 0.15), SPRING * 0.5, zc), Vector3(0.3, SPRING, length), M.wall, false)
		_collider(root, Vector3(s * (HW + 0.15), SPRING * 0.5, zc), Vector3(0.3, SPRING, length + 1.0))
		# base skirting along the whole wall
		bbox(Vector3(s * (HW - 0.04), 0.09, zc), Vector3(0.08, 0.18, length), M.gunmetal)
		# pilasters (the ribs continued to the floor) with a plinth and a band at deck height
		for i in RIB_COUNT:
			var z := rib_z(i)
			bbox(Vector3(s * (HW - 0.15), SPRING * 0.5, z), Vector3(0.3, SPRING, 0.44), M.brass)
			bbox(Vector3(s * (HW - 0.2), 0.35, z), Vector3(0.42, 0.7, 0.6), M.gunmetal)
			bbox(Vector3(s * (HW - 0.2), 0.72, z), Vector3(0.44, 0.06, 0.62), M.brass_plain)
			bbox(Vector3(s * (HW - 0.2), DECK_Y - 0.1, z), Vector3(0.42, 0.4, 0.56), M.gunmetal)
			bbox(Vector3(s * (HW - 0.32), SPRING * 0.5, z), Vector3(0.04, SPRING - 1.6, 0.2), M.gunmetal)
			for ry in range(0, 14):
				var y := 1.0 + float(ry) * 0.48
				if y > SPRING - 0.3:
					break
				for rz in [-0.15, 0.15]:
					batch(_sphere_mesh(0.022, 6), M.brass_plain, Transform3D(Basis(), Vector3(s * (HW - 0.3), y, z + float(rz))), false)

func _build_end_walls() -> void:
	# far (vault) end: plate with the round door hole
	var far := _mi(root, _end_wall_mesh(Vector2(0.0, DOOR_CY), HOLE_R, 1.0), M.wall, Transform3D(Basis(), Vector3(0.0, 0.0, Z_MIN)), false)
	far.name = "VaultEndWall"
	var wall_top := SPRING + RISE
	_collider(root, Vector3(-(HW + HOLE_R) * 0.5, wall_top * 0.5, Z_MIN - 0.15), Vector3(HW - HOLE_R, wall_top, 0.3))
	_collider(root, Vector3((HW + HOLE_R) * 0.5, wall_top * 0.5, Z_MIN - 0.15), Vector3(HW - HOLE_R, wall_top, 0.3))
	var above := DOOR_CY + HOLE_R
	_collider(root, Vector3(0.0, (above + wall_top) * 0.5, Z_MIN - 0.15), Vector3(HOLE_R * 2.0, wall_top - above, 0.3))
	# near (entry) end: closed
	var near := _mi(root, _end_wall_mesh(Vector2(0.0, 4.0), 0.0, -1.0), M.wall, Transform3D(Basis(), Vector3(0.0, 0.0, Z_MAX)), false)
	near.name = "EntryEndWall"
	_collider(root, Vector3(0.0, wall_top * 0.5, Z_MAX + 0.15), Vector3(HW * 2.0 + 1.0, wall_top, 0.3))
	# brass end ribs framing both end walls
	for z in [Z_MIN + 0.22, Z_MAX - 0.22]:
		var zz: float = z
		batch(_rib_mesh(), M.brass, Transform3D(Basis(), Vector3(0.0, 0.0, zz)))
		for side in [-1.0, 1.0]:
			var s: float = side
			bbox(Vector3(s * (HW - 0.15), SPRING * 0.5, zz), Vector3(0.3, SPRING, 0.44), M.brass)

var _rib_cache: ArrayMesh
func _rib_mesh() -> ArrayMesh:
	if _rib_cache != null:
		return _rib_cache
	var pts := PackedVector2Array()
	var ins := PackedVector2Array()
	var n := 48
	for i in n + 1:
		var th := PI * float(i) / n
		pts.append(_arch_pt(th))
		ins.append(_arch_in(th))
	_rib_cache = _sweep_mesh(pts, ins, 0.32, 0.44)
	return _rib_cache

func _build_ceiling() -> void:
	var shell := _mi(root, _shell_mesh(), M.ceiling, Transform3D(), false)
	shell.name = "VaultCeiling"
	var rivet := _sphere_mesh(0.026, 6)
	for i in RIB_COUNT:
		var z := rib_z(i)
		batch(_rib_mesh(), M.brass, Transform3D(Basis(), Vector3(0.0, 0.0, z)))
		# rivet heads along both faces of every rib
		var n := 44
		for k in range(1, n):
			var th := PI * float(k) / n
			var p := _arch_pt(th) + _arch_in(th) * 0.16
			for fz in [-0.225, 0.225]:
				batch(rivet, M.brass_plain, Transform3D(Basis(), Vector3(p.x, p.y, z + float(fz))), false)
		# secondary (thin) ribs halfway between the main ones
		if i < RIB_COUNT - 1:
			batch(_thin_rib_mesh(), M.gunmetal, Transform3D(Basis(), Vector3(0.0, 0.0, z + RIB_STEP * 0.5)), false)
	# longitudinal purlins on the vault
	var length := Z_MAX - Z_MIN
	var zc := (Z_MAX + Z_MIN) * 0.5
	for th in [0.42, 0.82, PI - 0.82, PI - 0.42]:
		var t: float = th
		var p := _arch_pt(t) + _arch_in(t) * 0.07
		bbox(Vector3(p.x, p.y, zc), Vector3(0.14, 0.14, length), M.brass, Basis(Vector3(0, 0, 1), t - PI * 0.5), false)
	# pipe bundles along both spring lines, collared at every rib
	for side in [-1.0, 1.0]:
		var s: float = side
		cyl(root, Vector3(s * 6.35, SPRING + 0.22, zc), 0.1, length, M.steel_plain, "z", 12, -1.0, false)
		cyl(root, Vector3(s * 6.05, SPRING + 0.3, zc), 0.075, length, M.brass_plain, "z", 12, -1.0, false)
		cyl(root, Vector3(s * 6.55, SPRING + 0.58, zc), 0.06, length, M.gunmetal, "z", 10, -1.0, false)
		for i in RIB_COUNT:
			var z := rib_z(i) + 0.4
			batch(_cyl_mesh(0.14, 0.14, 0.14, 12), M.brass_plain, Transform3D(_axis_basis("z"), Vector3(s * 6.35, SPRING + 0.22, z)), false)
			batch(_cyl_mesh(0.11, 0.11, 0.12, 12), M.gunmetal, Transform3D(_axis_basis("z"), Vector3(s * 6.05, SPRING + 0.3, z)), false)

var _thin_rib_cache: ArrayMesh
func _thin_rib_mesh() -> ArrayMesh:
	if _thin_rib_cache != null:
		return _thin_rib_cache
	var pts := PackedVector2Array()
	var ins := PackedVector2Array()
	var n := 40
	for i in n + 1:
		var th := lerpf(0.08, PI - 0.08, float(i) / n)
		pts.append(_arch_pt(th))
		ins.append(_arch_in(th))
	_thin_rib_cache = _sweep_mesh(pts, ins, 0.12, 0.16)
	return _thin_rib_cache

func _build_trusses() -> void:
	var y0 := 8.75
	var y1 := 9.85
	var length := Z_MAX - Z_MIN - 1.0
	var zc := (Z_MAX + Z_MIN) * 0.5
	var step := 1.25
	for sx in [-1.6, 1.6]:
		var x: float = sx
		bbox(Vector3(x, y0, zc), Vector3(0.18, 0.16, length), M.gunmetal)
		bbox(Vector3(x, y1, zc), Vector3(0.18, 0.16, length), M.gunmetal)
		var z := Z_MIN + 0.5
		var k := 0
		while z <= Z_MAX - 0.5:
			bbox(Vector3(x, (y0 + y1) * 0.5, z), Vector3(0.08, y1 - y0, 0.08), M.gunmetal)
			if z + step <= Z_MAX - 0.5:
				if k % 2 == 0:
					bbeam(Vector3(x, y0, z), Vector3(x, y1, z + step), 0.07, M.gunmetal)
				else:
					bbeam(Vector3(x, y1, z), Vector3(x, y0, z + step), 0.07, M.gunmetal)
			if k % 2 == 0:
				bbox(Vector3(0.0, y0, z), Vector3(3.2, 0.09, 0.09), M.gunmetal)
				bbox(Vector3(0.0, y1, z), Vector3(3.2, 0.09, 0.09), M.gunmetal)
			k += 1
			z += step
	# transverse tie beams at every rib, hung from the vault
	for i in RIB_COUNT:
		var z := rib_z(i)
		var reach := HW * sqrt(maxf(0.0, 1.0 - pow((y0 - SPRING) / RISE, 2.0))) - 0.25
		bbox(Vector3(0.0, y0 - 0.06, z), Vector3(reach * 2.0, 0.24, 0.22), M.gunmetal)
		bbox(Vector3(0.0, y0 - 0.2, z), Vector3(reach * 2.0, 0.04, 0.26), M.brass_plain)
		for hx in [-4.2, 4.2, -1.6, 1.6]:
			var xx: float = hx
			var top := arch_y_at(xx) - 0.3
			bbox(Vector3(xx, (y0 + top) * 0.5, z), Vector3(0.06, top - y0, 0.06), M.gunmetal)
	# conduit along the truss
	cyl(root, Vector3(0.0, y0 + 0.2, zc), 0.08, length, M.brass_plain, "z", 10, -1.0, false)
	cyl(root, Vector3(0.35, y0 + 0.2, zc), 0.05, length, M.steel_plain, "z", 8, -1.0, false)

# ---------------------------------------------------------------- mezzanines

func _build_mezzanines() -> void:
	var length := Z_MAX - Z_MIN
	var zc := (Z_MAX + Z_MIN) * 0.5
	var arch := _deck_arch_mesh()
	for side in [-1.0, 1.0]:
		var s: float = side
		var x_in := s * (HW - DECK_D)
		var x_mid := s * (HW - DECK_D * 0.5)
		bbox(Vector3(x_mid, DECK_Y - 0.13, zc), Vector3(DECK_D, 0.22, length), M.gunmetal)
		bbox(Vector3(x_mid, DECK_Y - 0.01, zc), Vector3(DECK_D, 0.02, length), M.tread)
		# fascia girder + brass lips
		bbox(Vector3(x_in - s * 0.03, DECK_Y - 0.26, zc), Vector3(0.1, 0.52, length), M.wall_dark)
		bbox(Vector3(x_in - s * 0.09, DECK_Y - 0.03, zc), Vector3(0.06, 0.07, length), M.brass_plain)
		bbox(Vector3(x_in - s * 0.09, DECK_Y - 0.5, zc), Vector3(0.06, 0.06, length), M.brass_plain)
		# railing
		var rx := x_in - s * 0.02
		var z := Z_MIN + 0.3
		while z <= Z_MAX - 0.3:
			batch(_cyl_mesh(0.032, 0.032, 1.05, 8), M.brass_plain, Transform3D(Basis(), Vector3(rx, DECK_Y + 0.525, z)))
			batch(_sphere_mesh(0.05, 8), M.brass_plain, Transform3D(Basis(), Vector3(rx, DECK_Y + 1.08, z)), false)
			z += 1.25
		cyl(root, Vector3(rx, DECK_Y + 1.06, zc), 0.042, length - 0.4, M.brass_plain, "z", 10)
		cyl(root, Vector3(rx, DECK_Y + 0.55, zc), 0.024, length - 0.4, M.brass_plain, "z", 8)
		bbox(Vector3(rx, DECK_Y + 0.07, zc), Vector3(0.03, 0.12, length - 0.4), M.brass)
		# columns at every rib, arched brackets between them
		for i in RIB_COUNT:
			var cz := rib_z(i)
			var cx := s * (HW - DECK_D + 0.15)
			bbox(Vector3(cx, 0.25, cz), Vector3(0.52, 0.5, 0.52), M.gunmetal)
			bbox(Vector3(cx, 0.52, cz), Vector3(0.44, 0.05, 0.44), M.brass_plain)
			bbox(Vector3(cx, 1.8, cz), Vector3(0.32, 2.56, 0.32), M.brass)
			bbox(Vector3(cx, 3.04, cz), Vector3(0.46, 0.14, 0.46), M.brass_plain)
			bbox(Vector3(cx, 1.8, cz), Vector3(0.34, 0.06, 0.34), M.gunmetal)
			_collider(root, Vector3(cx, 1.55, cz), Vector3(0.52, 3.1, 0.52))
			if i < RIB_COUNT - 1:
				var bz := cz + RIB_STEP * 0.5
				batch(arch, M.brass, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(cx, 0.0, bz)))
				# decorative ring in each spandrel
				for e in [-1.0, 1.0]:
					var ez: float = e
					batch(_torus_mesh(0.1, 0.14, 16, 6), M.brass_plain, Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(cx, 2.93, bz + ez * 2.0)), false)

func _deck_arch_mesh() -> ArrayMesh:
	var pts := PackedVector2Array()
	var ins := PackedVector2Array()
	var a := RIB_STEP * 0.5 - 0.17
	var b := 0.72
	var cy := 2.38
	var n := 28
	for i in n + 1:
		var th := PI * float(i) / n
		pts.append(Vector2(a * cos(th), cy + b * sin(th)))
		ins.append(-Vector2(cos(th) / a, sin(th) / b).normalized())
	return _sweep_mesh(pts, ins, 0.13, 0.16)

# ---------------------------------------------------------------- wall bays

func _slot_cuts(s: float, z0: float, z1: float) -> Array:
	var res: Array = []
	for c in _cuts:
		var d: Dictionary = c
		if is_equal_approx(float(d["side"]), s) and float(d["z"]) > z0 and float(d["z"]) < z1:
			res.append(float(d["z"]))
	return res

func _build_wall_bays() -> void:
	for i in BAY_COUNT:
		var zc := bay_center(i)
		for side in [-1.0, 1.0]:
			var s: float = side
			var kinds: Array = GROUND_LEFT if s < 0.0 else GROUND_RIGHT
			var cuts := _slot_cuts(s, zc - 2.4, zc + 2.4)
			_deposit_grid(s, zc - 2.25, zc + 2.25, 0.24, 3.06, 6, 7, cuts)
			if str(kinds[i]) == "gate":
				_gate(s, zc, 0.0, 1.9, 2.72)
			_strip_light(s, zc, 3.2, 3.4)
			var up_gate := (i + (0 if s < 0.0 else 1)) % 2 == 1
			_deposit_grid(s, zc - 2.25, zc + 2.25, DECK_Y + 0.22, SPRING - 0.6, 6, 6, [])
			if up_gate:
				_gate(s, zc, DECK_Y, 1.6, 2.3)
			_strip_light(s, zc, SPRING - 0.32, 3.4)
	# the short sections at each end
	for side in [-1.0, 1.0]:
		var s: float = side
		for seg in [[Z_MIN + 0.45, RIB_Z0 - 0.25], [rib_z(RIB_COUNT - 1) + 0.25, Z_MAX - 0.45]]:
			var z0: float = seg[0]
			var z1: float = seg[1]
			_deposit_grid(s, z0, z1, 0.24, 3.06, 3, 7, [])
			_deposit_grid(s, z0, z1, DECK_Y + 0.22, SPRING - 0.6, 3, 6, [])

## Wall of safe-deposit boxes on wall `s` between z0..z1, y0..y1. Cells overlapping a mini locker slot are left out.
func _deposit_grid(s: float, z0: float, z1: float, y0: float, y1: float, cols: int, rows: int, cuts: Array) -> void:
	var x_face := s * HW
	var zc := (z0 + z1) * 0.5
	bbox(Vector3(x_face - s * 0.03, (y0 + y1) * 0.5, zc), Vector3(0.06, y1 - y0 + 0.1, z1 - z0 + 0.1), M.gunmetal)
	var cw := (z1 - z0) / cols
	var rh := (y1 - y0) / rows
	var door := _box_mesh(Vector3(0.045, rh - 0.045, cw - 0.045))
	var plate := _box_mesh(Vector3(0.012, 0.045, minf(0.17, cw * 0.36)))
	var lock := _box_mesh(Vector3(0.014, 0.034, 0.034))
	var handle := _box_mesh(Vector3(0.02, 0.018, 0.09))
	var cut_hw := LOCKER_CUT.x * 0.5 / _scale
	var cut_hh := LOCKER_CUT.y * 0.5 / _scale
	var cut_y := LOCKER_Y / _scale
	for c in cols:
		for r in rows:
			var zz := z0 + cw * (float(c) + 0.5)
			var yy := y0 + rh * (float(r) + 0.5)
			var skip := false
			for cz in cuts:
				if absf(zz - float(cz)) < cut_hw + cw * 0.5 - 0.01 and absf(yy - cut_y) < cut_hh + rh * 0.5 - 0.01:
					skip = true
			if skip:
				continue
			var x := x_face - s * 0.0825
			var xf := Transform3D(Basis(), Vector3(x, yy, zz))
			var h := _hash(zz * (1.0 + s), yy)
			if h < 0.015:
				var hinge := Vector3(x, yy, zz - cw * 0.5)
				xf = Transform3D(Basis(Vector3.UP, -s * (0.18 + h * 9.0)), hinge) * Transform3D(Basis(), Vector3(0.0, 0.0, cw * 0.5))
			batch(door, M.deposit, xf, false)
			batch(plate, M.brass_plain, xf * Transform3D(Basis(), Vector3(-s * 0.028, rh * 0.22, 0.0)), false)
			batch(lock, M.bar_black, xf * Transform3D(Basis(), Vector3(-s * 0.03, -rh * 0.06, cw * 0.3)), false)
			batch(handle, M.brass_plain, xf * Transform3D(Basis(), Vector3(-s * 0.035, -rh * 0.06, cw * 0.08)), false)

## Recessed barred security gate with a wheel lock, frame and a lamp above it (wall `s`, centred on zc, sill at y_base).
func _gate(s: float, zc: float, y_base: float, w: float, h: float) -> void:
	var x_face := s * HW
	var fx := x_face - s * 0.16
	for e in [-1.0, 1.0]:
		var ez: float = e
		bbox(Vector3(fx, y_base + h * 0.5, zc + ez * (w * 0.5 + 0.11)), Vector3(0.32, h, 0.22), M.gunmetal)
		bbox(Vector3(fx - s * 0.17, y_base + h * 0.5, zc + ez * (w * 0.5 + 0.11)), Vector3(0.03, h, 0.1), M.brass_plain)
	bbox(Vector3(fx, y_base + h + 0.14, zc), Vector3(0.34, 0.28, w + 0.44), M.gunmetal)
	bbox(Vector3(fx - s * 0.175, y_base + h + 0.14, zc), Vector3(0.03, 0.1, w + 0.3), M.brass_plain)
	bbox(Vector3(fx, y_base + 0.04, zc), Vector3(0.32, 0.08, w + 0.44), M.gunmetal)
	# bars
	var bar := _cyl_mesh(0.026, 0.026, h - 0.08, 8)
	var bx := x_face - s * 0.24
	var z := zc - w * 0.5 + 0.08
	while z <= zc + w * 0.5 - 0.07:
		batch(bar, M.bar_black, Transform3D(Basis(), Vector3(bx, y_base + h * 0.5, z)))
		z += 0.135
	for fy in [0.18, 0.5, 0.82]:
		bbox(Vector3(bx - s * 0.01, y_base + h * float(fy), zc), Vector3(0.05, 0.07, w), M.bar_black)
	# wheel lock on a plate
	var wc := Vector3(x_face - s * 0.32, y_base + h * 0.5, zc)
	bbox(wc + Vector3(s * 0.05, 0.0, 0.0), Vector3(0.05, 0.62, 0.62), M.gunmetal)
	var face := Basis(Vector3(0, 0, 1), PI * 0.5)
	batch(_torus_mesh(0.2, 0.25, 24, 8), M.brass_plain, Transform3D(face, wc))
	for k in 3:
		var bs := Basis(Vector3(1, 0, 0), float(k) * PI / 3.0)
		batch(_cyl_mesh(0.018, 0.018, 0.48, 6), M.brass_plain, Transform3D(bs, wc), false)
	batch(_cyl_mesh(0.07, 0.07, 0.08, 12), M.brass, Transform3D(face, wc - Vector3(s * 0.02, 0.0, 0.0)), false)
	# lamp
	bbox(Vector3(x_face - s * 0.12, y_base + h + 0.45, zc), Vector3(0.16, 0.12, 0.8), M.gunmetal)
	bbox(Vector3(x_face - s * 0.205, y_base + h + 0.45, zc), Vector3(0.02, 0.05, 0.66), M.glow_cyan, Basis(), false)

func _strip_light(s: float, zc: float, y: float, length: float) -> void:
	var x_face := s * HW
	bbox(Vector3(x_face - s * 0.08, y, zc), Vector3(0.12, 0.15, length), M.brass_plain)
	bbox(Vector3(x_face - s * 0.15, y, zc), Vector3(0.025, 0.06, length - 0.25), M.glow_cyan, Basis(), false)

# ---------------------------------------------------------------- floor inlays

func _build_floor_inlays() -> void:
	var y := 0.006
	# tread-plate walkways
	var runs := [
		[0.0, 2.5, -4.6, Z_MAX - 0.4], # central runway, entry -> dais
		[0.0, 2.5, Z_MIN + 0.2, -13.4], # dais -> vault door
		[-4.48, 1.3, Z_MIN + 0.3, Z_MAX - 0.3], # side walkways
		[4.48, 1.3, Z_MIN + 0.3, Z_MAX - 0.3],
	]
	for r in runs:
		var cx: float = r[0]
		var w: float = r[1]
		var z0: float = r[2]
		var z1: float = r[3]
		var zc := (z0 + z1) * 0.5
		var l := z1 - z0
		bbox(Vector3(cx, y, zc), Vector3(w, 0.012, l), M.tread, Basis(), false)
		for e in [-1.0, 1.0]:
			var ex: float = e
			bbox(Vector3(cx + ex * (w * 0.5 + 0.05), 0.008, zc), Vector3(0.1, 0.016, l), M.brass_plain, Basis(), false)
			bbox(Vector3(cx + ex * (w * 0.5 + 0.05), 0.012, zc), Vector3(0.035, 0.016, l), M.glow_gold, Basis(), false)
	# live cyan circuit traces with jogs
	for e in [-1.0, 1.0]:
		var ex: float = e
		_trace(ex * 0.82, ex * 0.55, -4.9, Z_MAX - 0.8, 3.2)
		_trace(ex * 0.82, ex * 0.55, Z_MIN + 0.6, -13.2, 3.2)
		_trace(ex * 4.48, ex * 4.15, Z_MIN + 0.6, Z_MAX - 0.6, 4.4)
	# brass floor bands at every rib (across the hall between the walkways), cyan cross-feeds to the wall bays
	for i in RIB_COUNT:
		var z := rib_z(i)
		for e in [-1.0, 1.0]:
			var ex: float = e
			bbox(Vector3(ex * 2.45, 0.008, z), Vector3(2.4, 0.016, 0.09), M.brass_plain, Basis(), false)
			bbox(Vector3(ex * 6.07, 0.008, z), Vector3(1.66, 0.016, 0.09), M.brass_plain, Basis(), false)

## Cyan floor line from z0 to z1 at x = xa, stepping over to xb for a stretch every `period` metres.
func _trace(xa: float, xb: float, z0: float, z1: float, period: float) -> void:
	var pts: Array = []
	var z := z0
	var on_a := true
	pts.append(Vector3(xa, 0.0, z0))
	while z + period < z1:
		z += period * (0.7 if on_a else 0.3)
		var x_from := xa if on_a else xb
		var x_to := xb if on_a else xa
		pts.append(Vector3(x_from, 0.0, z))
		pts.append(Vector3(x_to, 0.0, z + 0.35))
		z += 0.35
		on_a = not on_a
	pts.append(Vector3(xa if on_a else xb, 0.0, z1))
	for i in range(pts.size() - 1):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		a.y = 0.014
		b.y = 0.014
		var d := b - a
		var l := d.length()
		if l < 0.01:
			continue
		bbox((a + b) * 0.5, Vector3(0.045, 0.012, l + 0.045), M.glow_cyan, Basis(Vector3.UP, atan2(d.x, d.z)), false)
	for p in [pts[0], pts[pts.size() - 1]]:
		var pp: Vector3 = p
		bbox(Vector3(pp.x, 0.016, pp.z), Vector3(0.16, 0.012, 0.16), M.glow_cyan, Basis(), false)

# ---------------------------------------------------------------- vault door (the EXIT)

func _build_vault_door() -> void:
	var zf := Z_MIN
	var vault := Node3D.new()
	vault.name = "VaultDoor"
	root.add_child(vault)
	var face := Basis(Vector3(1, 0, 0), PI * 0.5) # Y-axis primitives -> facing Z
	var c := Vector3(0.0, DOOR_CY, zf)
	# collar round the opening
	_mi(vault, _annulus_xy(HOLE_R, HOLE_R + 0.55, 96), M.gunmetal, Transform3D(Basis(), c + Vector3(0, 0, 0.24)))
	_mi(vault, _tube_in_mesh(HOLE_R, 0.26, 96), M.gunmetal, Transform3D(Basis(), c + Vector3(0, 0, 0.12)), false)
	_mi(vault, _torus_mesh(HOLE_R + 0.5, HOLE_R + 0.66, 96, 10), M.brass, Transform3D(face, c + Vector3(0, 0, 0.26)))
	_mi(vault, _torus_mesh(HOLE_R - 0.04, HOLE_R + 0.06, 96, 8), M.brass_plain, Transform3D(face, c + Vector3(0, 0, 0.25)), false)
	var hexm := _cyl_mesh(0.055, 0.055, 0.07, 6)
	for k in 28:
		var a := TAU * float(k) / 28.0
		batch(hexm, M.brass_plain, Transform3D(face, c + Vector3(cos(a) * (HOLE_R + 0.28), sin(a) * (HOLE_R + 0.28), 0.27)), false)
	# square frame plate behind the collar with corner gussets
	for e in [-1.0, 1.0]:
		var ex: float = e
		bbox(Vector3(ex * (HOLE_R + 0.9), DOOR_CY, zf + 0.1), Vector3(0.5, (HOLE_R + 0.9) * 2.0, 0.2), M.gunmetal)
		bbox(Vector3(ex * (HOLE_R + 0.66), DOOR_CY, zf + 0.21), Vector3(0.05, (HOLE_R + 0.9) * 2.0, 0.04), M.brass_plain, Basis(), false)
	bbox(Vector3(0.0, DOOR_CY + HOLE_R + 0.9, zf + 0.1), Vector3((HOLE_R + 1.15) * 2.0, 0.5, 0.2), M.gunmetal)
	bbox(Vector3(0.0, DOOR_CY + HOLE_R + 0.66, zf + 0.21), Vector3((HOLE_R + 0.9) * 2.0, 0.05, 0.04), M.brass_plain, Basis(), false)
	for e in [-1.0, 1.0]:
		var ex: float = e
		bbox(Vector3(ex * (HOLE_R * 0.78), DOOR_CY + HOLE_R * 0.78, zf + 0.12), Vector3(1.1, 0.4, 0.22), M.gunmetal, Basis(Vector3(0, 0, 1), -ex * PI * 0.25))
	# tunnel behind the door with a warm glow at its end
	var tunnel_len := 3.4
	_mi(vault, _tube_in_mesh(HOLE_R, tunnel_len, 64), M.wall_dark, Transform3D(Basis(), c + Vector3(0, 0, -tunnel_len * 0.5)), false)
	for k in 4:
		_mi(vault, _torus_mesh(HOLE_R - 0.12, HOLE_R + 0.02, 64, 8), M.brass, Transform3D(face, c + Vector3(0, 0, -0.5 - float(k) * 0.85)), false)
	var end_glow := M.glow(VaultMaterials.WARM, 1.5, 0.0, 0.0)
	end_glow.set_shader_parameter("power", 0.25)
	_mi(vault, _annulus_xy(0.0, HOLE_R, 64), end_glow, Transform3D(Basis(), c + Vector3(0, 0, -tunnel_len)), false)
	out["tunnel_glow"] = end_glow
	bbox(Vector3(0.0, 0.004, zf - tunnel_len * 0.5), Vector3(3.6, 0.008, tunnel_len), M.tread, Basis(), false)
	_collider(vault, Vector3(-2.4, 2.5, zf - tunnel_len * 0.5), Vector3(0.6, 5.0, tunnel_len))
	_collider(vault, Vector3(2.4, 2.5, zf - tunnel_len * 0.5), Vector3(0.6, 5.0, tunnel_len))
	_collider(vault, Vector3(0.0, 2.5, zf - tunnel_len - 0.2), Vector3(5.0, 5.0, 0.4))
	var tl := OmniLight3D.new()
	tl.light_color = Color(1.0, 0.82, 0.5)
	tl.light_energy = 0.3
	tl.omni_range = 7.0
	tl.position = Vector3(0.0, DOOR_CY, zf - 1.6)
	vault.add_child(tl)
	out["tunnel_light"] = tl
	# hinge barrel + wall brackets (static)
	var hinge := Vector3(HINGE_X, DOOR_CY, zf + 0.75)
	cyl(vault, hinge, 0.2, 4.4, M.brass, "y", 16)
	for e in [-1.0, 1.0]:
		var ey: float = e
		cyl(vault, hinge + Vector3(0, ey * 2.25, 0), 0.24, 0.12, M.gunmetal, "y", 16)
		bbox(Vector3(HINGE_X - 0.15, DOOR_CY + ey * 1.6, zf + 0.42), Vector3(0.5, 0.36, 0.66), M.gunmetal)
	# the door itself, on a pivot at the hinge
	var pivot := Node3D.new()
	pivot.name = "VaultDoorHinge"
	pivot.position = hinge
	vault.add_child(pivot)
	var door := Node3D.new()
	door.name = "VaultDoorLeaf"
	door.position = Vector3(-HINGE_X, 0.0, -0.3)
	pivot.add_child(door)
	var dark := M.door_steel.duplicate() as ShaderMaterial
	dark.set_shader_parameter("tint", Color(0.2, 0.22, 0.25))
	dark.set_shader_parameter("panel", Vector2(0.0, 0.0))
	cyl(door, Vector3.ZERO, DOOR_R, 0.6, M.door_steel, "z", 72)
	cyl(door, Vector3(0, 0, 0.33), 2.36, 0.08, M.door_steel, "z", 72)
	cyl(door, Vector3(0, 0, 0.4), 1.78, 0.07, dark, "z", 64)
	_mi(door, _torus_mesh(2.38, 2.6, 96, 10), M.door_brass, Transform3D(face, Vector3(0, 0, 0.32)))
	_mi(door, _torus_mesh(1.72, 1.84, 96, 8), M.door_brass, Transform3D(face, Vector3(0, 0, 0.4)), false)
	for k in 32:
		var a := TAU * float(k) / 32.0
		cyl(door, Vector3(cos(a) * 2.5, sin(a) * 2.5, 0.38), 0.035, 0.05, M.door_brass, "z", 8, -1.0, false)
	# cyan circuit inlay on the dark centre disc
	var cy_mat := M.glow(VaultMaterials.CYAN, 2.2, 1.6, 0.5)
	out["glows"].append(cy_mat)
	for k in 8:
		var a := TAU * float(k) / 8.0 + PI / 8.0
		var arm := Node3D.new()
		arm.rotation.z = a
		door.add_child(arm)
		box(arm, Vector3(1.45, 0.0, 0.445), Vector3(0.5, 0.025, 0.01), cy_mat, false)
		box(arm, Vector3(1.22, 0.1, 0.445), Vector3(0.025, 0.2, 0.01), cy_mat, false)
		box(arm, Vector3(1.66, -0.08, 0.445), Vector3(0.025, 0.16, 0.01), cy_mat, false)
	_mi(door, _torus_mesh(0.98, 1.01, 64, 4), cy_mat, Transform3D(face, Vector3(0, 0, 0.44)), false)
	# locking bolt arms (slide in when the door unlocks)
	for k in 8:
		var a := TAU * float(k) / 8.0
		var arm := Node3D.new()
		arm.rotation.z = a
		door.add_child(arm)
		var slide := Node3D.new()
		arm.add_child(slide)
		box(slide, Vector3(1.85, 0.0, 0.47), Vector3(1.0, 0.17, 0.12), M.door_steel)
		box(slide, Vector3(2.36, 0.0, 0.47), Vector3(0.14, 0.24, 0.15), M.door_brass)
		box(slide, Vector3(1.85, 0.0, 0.535), Vector3(0.86, 0.04, 0.01), M.door_brass, false)
		out["door_bolts"].append(slide)
	# gears
	for g in [[Vector3(1.0, -0.95, 0.49), 0.32, 14], [Vector3(-1.05, 0.9, 0.49), 0.26, 12], [Vector3(0.55, 1.2, 0.49), 0.18, 9]]:
		var gp: Vector3 = g[0]
		var gr: float = g[1]
		var teeth: int = g[2]
		var gear := Node3D.new()
		gear.position = gp
		door.add_child(gear)
		cyl(gear, Vector3.ZERO, gr, 0.07, M.door_brass, "z", 24)
		cyl(gear, Vector3(0, 0, 0.04), gr * 0.35, 0.04, M.door_steel, "z", 12, -1.0, false)
		for t in teeth:
			var ta := TAU * float(t) / teeth
			var tooth := box(gear, Vector3(cos(ta) * (gr + 0.035), sin(ta) * (gr + 0.035), 0.0), Vector3(0.07, 0.07, 0.07), M.door_brass, false)
			tooth.rotation.z = ta
		out["door_gears"].append(gear)
	# big spoked handwheel
	var wheel := Node3D.new()
	wheel.name = "VaultWheel"
	wheel.position = Vector3(0, 0, 0.72)
	door.add_child(wheel)
	_mi(wheel, _torus_mesh(1.05, 1.22, 96, 12), M.door_brass, Transform3D(face, Vector3.ZERO))
	_mi(wheel, _torus_mesh(0.62, 0.7, 64, 8), M.door_brass, Transform3D(face, Vector3.ZERO), false)
	for k in 4:
		var sp := MeshInstance3D.new()
		sp.mesh = _cyl_mesh(0.05, 0.05, 3.0, 10)
		sp.material_override = M.door_brass
		sp.rotation.z = float(k) * PI / 4.0
		wheel.add_child(sp)
	for k in 8:
		var a := float(k) * PI / 4.0 + PI * 0.5
		var knob := MeshInstance3D.new()
		knob.mesh = _sphere_mesh(0.1, 12)
		knob.material_override = M.door_brass
		knob.position = Vector3(cos(a) * 1.52, sin(a) * 1.52, 0.0)
		wheel.add_child(knob)
	cyl(wheel, Vector3.ZERO, 0.34, 0.26, M.door_brass, "z", 24)
	cyl(wheel, Vector3(0, 0, 0.15), 0.22, 0.08, M.door_steel, "z", 24)
	cyl(wheel, Vector3(0, 0, 0.2), 0.1, 0.02, cy_mat, "z", 16, -1.0, false)
	out["door_wheel"] = wheel
	# hinge arms (move with the door)
	for e in [-1.0, 1.0]:
		var ey: float = e
		box(pivot, Vector3(0.45, ey * 1.6, -0.05), Vector3(0.9, 0.34, 0.3), M.door_steel)
		cyl(pivot, Vector3(0, ey * 1.6, 0.0), 0.26, 0.4, M.door_brass, "y", 16)
	# moving collider
	var ab := AnimatableBody3D.new()
	ab.sync_to_physics = false
	var acs := CollisionShape3D.new()
	var ash := CylinderShape3D.new()
	ash.radius = DOOR_R
	ash.height = 0.6
	acs.shape = ash
	acs.rotation.x = PI * 0.5
	ab.add_child(acs)
	door.add_child(ab)
	out["door_pivot"] = pivot
	out["door_leaf"] = door
	# EXIT sign anchor, trigger inside the tunnel mouth, blocker in the hole
	var anchor := Node3D.new()
	anchor.name = "ExitAnchor"
	anchor.position = Vector3(0.0, DOOR_CY + HOLE_R + 1.55, zf + 0.42)
	root.add_child(anchor)
	out["exit_anchor"] = anchor
	var trig := Area3D.new()
	trig.name = "ExitTrigger"
	trig.position = Vector3(0.0, 1.9, zf - 1.0)
	var tcs := CollisionShape3D.new()
	var tsh := BoxShape3D.new()
	tsh.size = Vector3(3.6, 3.8, 1.6)
	tcs.shape = tsh
	trig.add_child(tcs)
	root.add_child(trig)
	out["exit_trigger"] = trig
	var blk := _collider(root, Vector3(0.0, DOOR_CY, zf - 0.15), Vector3(HOLE_R * 2.0, HOLE_R * 2.0, 0.3))
	blk.name = "ExitBlocker"
	out["exit_blocker"] = blk
	var dl := OmniLight3D.new()
	dl.light_color = Color(0.92, 0.96, 1.0)
	dl.light_energy = 1.3
	dl.omni_range = 10.0
	dl.position = Vector3(0.0, 6.2, zf + 4.0)
	root.add_child(dl)

# ---------------------------------------------------------------- turrets, entry door, consoles

func _build_turrets() -> void:
	for e in [-1.0, 1.0]:
		var ex: float = e
		var t := Node3D.new()
		t.name = "DefenceTurret"
		t.position = Vector3(ex * 4.45, 0.0, Z_MIN + 2.5)
		root.add_child(t)
		cyl(t, Vector3(0, 0.36, 0), 0.62, 0.72, M.gunmetal, "y", 8, 0.48)
		cyl(t, Vector3(0, 0.75, 0), 0.5, 0.07, M.brass_plain, "y", 16)
		cyl(t, Vector3(0, 1.0, 0), 0.2, 0.5, M.steel_plain, "y", 12)
		for k in 4:
			var a := float(k) * PI * 0.5 + PI * 0.25
			var foot := box(t, Vector3(cos(a) * 0.55, 0.07, sin(a) * 0.55), Vector3(0.5, 0.14, 0.2), M.gunmetal)
			foot.rotation.y = -a
		var head := Node3D.new()
		head.position = Vector3(0, 1.32, 0)
		t.add_child(head)
		box(head, Vector3(0, -0.06, 0), Vector3(0.94, 0.1, 0.42), M.gunmetal)
		for sx in [-1.0, 1.0]:
			var s2: float = sx
			box(head, Vector3(s2 * 0.43, 0.16, 0), Vector3(0.08, 0.46, 0.44), M.gunmetal)
			box(head, Vector3(s2 * 0.33, 0.2, 0.0), Vector3(0.02, 0.04, 0.5), M.glow_cyan, false)
		box(head, Vector3(0, 0.2, 0), Vector3(0.62, 0.42, 0.7), M.steel_plain)
		box(head, Vector3(0, 0.43, -0.05), Vector3(0.5, 0.05, 0.5), M.brass_plain)
		cyl(head, Vector3(0, 0.2, 0.4), 0.21, 0.18, M.gunmetal, "z", 16)
		for bx in [-0.12, 0.12]:
			var bxx: float = bx
			cyl(head, Vector3(bxx, 0.2, 0.86), 0.05, 0.8, M.bar_black, "z", 10)
			cyl(head, Vector3(bxx, 0.2, 1.24), 0.068, 0.08, M.brass_plain, "z", 10)
		var eye := MeshInstance3D.new()
		eye.mesh = _sphere_mesh(0.055, 10)
		eye.material_override = M.glow_red
		eye.position = Vector3(0, 0.34, 0.48)
		head.add_child(eye)
		for v in 3:
			box(head, Vector3(0.315, 0.12 + float(v) * 0.08, -0.18), Vector3(0.01, 0.03, 0.22), M.bar_black, false)
		out["turret_heads"].append(head)
		_collider(t, Vector3(0, 0.75, 0), Vector3(1.1, 1.5, 1.1))

func _build_entry_door() -> void:
	var d := Node3D.new()
	d.name = "EntryDoor"
	d.position = Vector3(0.0, 0.0, Z_MAX)
	root.add_child(d)
	# octagonal frame (posts, lintel, chamfered top corners), facing -Z
	for e in [-1.0, 1.0]:
		var ex: float = e
		box(d, Vector3(ex * 1.55, 1.45, -0.18), Vector3(0.36, 2.9, 0.36), M.gunmetal)
		box(d, Vector3(ex * 1.36, 1.45, -0.37), Vector3(0.03, 2.8, 0.04), M.brass_plain, false)
		var ch := box(d, Vector3(ex * 1.22, 3.22, -0.18), Vector3(0.36, 0.95, 0.36), M.gunmetal)
		ch.rotation.z = ex * PI * 0.25
	box(d, Vector3(0.0, 3.55, -0.18), Vector3(2.0, 0.36, 0.36), M.gunmetal)
	box(d, Vector3(0.0, 0.02, -0.3), Vector3(3.3, 0.04, 0.6), M.gunmetal, false)
	for e in [-1.0, 1.0]:
		var ex: float = e
		var leaf := box(d, Vector3(ex * 0.66, 1.6, -0.08), Vector3(1.3, 3.2, 0.1), M.wall_dark)
		leaf.name = "EntryLeaf"
		for g in 5:
			box(d, Vector3(ex * 0.66, 0.5 + float(g) * 0.6, -0.135), Vector3(1.1, 0.04, 0.01), M.bar_black, false)
		box(d, Vector3(ex * 0.66, 1.25, -0.14), Vector3(0.5, 0.12, 0.02), M.brass_plain, false)
	box(d, Vector3(0.0, 1.6, -0.14), Vector3(0.04, 3.0, 0.01), M.glow_cyan, false)
	box(d, Vector3(0.0, 3.95, -0.06), Vector3(1.8, 0.08, 0.05), M.glow_cyan, false)
	box(d, Vector3(0.0, 3.98, -0.1), Vector3(0.24, 0.14, 0.08), M.glow_red, false)
	# control box + pipes beside it
	var cb := Node3D.new()
	cb.position = Vector3(2.45, 1.45, -0.12)
	d.add_child(cb)
	box(cb, Vector3.ZERO, Vector3(0.62, 0.86, 0.2), M.gunmetal)
	_mi(cb, _quad_mesh(Vector2(0.42, 0.26)), M.screen(3.0), Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.16, -0.105)), false)
	for k in 3:
		box(cb, Vector3(-0.18 + float(k) * 0.18, -0.24, -0.11), Vector3(0.08, 0.08, 0.03), [M.glow_red, M.glow_green, M.glow(Color(1.0, 0.7, 0.2), 2.2, 0.0, 0.0)][k], false)
	for px in [2.95, 3.15]:
		var pxx: float = px
		cyl(d, Vector3(pxx, 3.6, -0.14), 0.065, 7.2, M.brass_plain, "y", 10)
		for cy2 in [1.0, 2.6, 4.4, 6.0]:
			cyl(d, Vector3(pxx, float(cy2), -0.14), 0.095, 0.1, M.gunmetal, "y", 10, -1.0, false)
	cyl(d, Vector3(3.05, 2.6, -0.1), 0.05, 0.6, M.gunmetal, "x", 8, -1.0, false)

var _quad_cache: Dictionary = {}
func _quad_mesh(size: Vector2) -> QuadMesh:
	var key := "%.3f_%.3f" % [size.x, size.y]
	if _quad_cache.has(key):
		return _quad_cache[key]
	var q := QuadMesh.new()
	q.size = size
	_quad_cache[key] = q
	return q

func _build_consoles() -> void:
	_console(Vector3(-4.55, 0.0, -13.4), PI * 0.5, 0.0)
	_console(Vector3(4.55, 0.0, -4.6), -PI * 0.5, 1.7)
	_console(Vector3(4.55, 0.0, 12.0), -PI * 0.5, 4.2)

func _console(pos: Vector3, yaw: float, seed: float) -> void:
	var c := Node3D.new()
	c.name = "Console"
	c.position = pos
	c.rotation.y = yaw
	root.add_child(c)
	box(c, Vector3(0, 0.42, 0), Vector3(1.1, 0.84, 0.56), M.gunmetal)
	box(c, Vector3(0, 0.04, 0.02), Vector3(1.14, 0.08, 0.6), M.bar_black)
	for e in [-1.0, 1.0]:
		var ex: float = e
		box(c, Vector3(ex * 0.565, 0.42, 0), Vector3(0.03, 0.84, 0.58), M.brass_plain)
	var desk := Node3D.new()
	desk.position = Vector3(0, 0.88, 0.1)
	desk.rotation.x = 0.5
	c.add_child(desk)
	box(desk, Vector3.ZERO, Vector3(1.14, 0.06, 0.62), M.steel_plain)
	_mi(desk, _quad_mesh(Vector2(0.6, 0.36)), M.screen(seed), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(-0.17, 0.032, -0.02)), false)
	var cols := [M.glow_red, M.glow_green, M.glow(Color(1.0, 0.7, 0.2), 2.2, 0.0, 0.0), M.glow_cyan]
	for k in 8:
		box(desk, Vector3(0.28 + float(k % 2) * 0.13, 0.04, -0.18 + float(k / 2) * 0.12), Vector3(0.07, 0.02, 0.07), cols[k % 4], false)
	box(c, Vector3(0, 1.08, -0.2), Vector3(0.08, 0.44, 0.08), M.gunmetal)
	box(c, Vector3(0, 1.4, -0.22), Vector3(0.92, 0.54, 0.1), M.gunmetal)
	box(c, Vector3(0, 1.69, -0.22), Vector3(0.94, 0.04, 0.12), M.brass_plain, false)
	_mi(c, _quad_mesh(Vector2(0.82, 0.44)), M.screen(seed + 0.6), Transform3D(Basis(), Vector3(0, 1.4, -0.168)), false)
	_collider(c, Vector3(0, 0.6, -0.02), Vector3(1.16, 1.2, 0.66))
	var l := OmniLight3D.new()
	l.light_color = Color(0.35, 0.9, 1.0)
	l.light_energy = 0.55
	l.omni_range = 2.6
	l.position = Vector3(0, 1.3, 0.5)
	c.add_child(l)

# ---------------------------------------------------------------- lanterns + light

func _build_lanterns() -> void:
	var spots := [Vector2(-3.3, -17.7), Vector2(-3.3, -7.7), Vector2(-3.3, 2.3), Vector2(-3.3, 12.3),
		Vector2(3.3, -22.7), Vector2(3.3, -12.7), Vector2(3.3, -2.7), Vector2(3.3, 7.3)]
	for p in spots:
		var v: Vector2 = p
		_lantern(v.x, v.y, 3.2 + _hash(v.x, v.y) * 0.5)

func _lantern(x: float, z: float, chain_len: float) -> void:
	var pivot := Node3D.new()
	pivot.name = "Lantern"
	pivot.position = Vector3(x, arch_y_at(x) - 0.05, z)
	root.add_child(pivot)
	out["lanterns"].append(pivot)
	cyl(pivot, Vector3(0, -0.03, 0), 0.17, 0.06, M.brass_plain, "y", 12, -1.0, false)
	# chain: alternating links in a local MultiMesh
	var link := _torus_mesh(0.016, 0.034, 10, 5)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = link
	var pitch := 0.062
	var count := int(chain_len / pitch)
	mm.instance_count = count
	for i in count:
		var b := Basis(Vector3.RIGHT, PI * 0.5)
		if i % 2 == 1:
			b = Basis(Vector3.UP, PI * 0.5) * b
		mm.set_instance_transform(i, Transform3D(b.scaled(Vector3(1.0, 1.0, 1.0)), Vector3(0, -0.06 - float(i) * pitch, 0)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = M.bar_black
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mmi)
	var body := Node3D.new()
	body.position = Vector3(0, -chain_len - 0.05, 0)
	pivot.add_child(body)
	_mi(body, _torus_mesh(0.03, 0.05, 12, 6), M.brass_plain, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.02, 0)), false)
	cyl(body, Vector3(0, -0.1, 0), 0.25, 0.17, M.brass_plain, "y", 8, 0.06, false)
	cyl(body, Vector3(0, -0.2, 0), 0.215, 0.05, M.brass, "y", 8, -1.0, false)
	cyl(body, Vector3(0, -0.44, 0), 0.165, 0.42, M.lantern_glass, "y", 8, -1.0, false)
	for k in 8:
		var a := TAU * float(k) / 8.0 + PI / 8.0
		var bar := box(body, Vector3(cos(a) * 0.178, -0.44, sin(a) * 0.178), Vector3(0.028, 0.44, 0.028), M.brass_plain, false)
		bar.rotation.y = -a
	cyl(body, Vector3(0, -0.68, 0), 0.215, 0.05, M.brass, "y", 8, -1.0, false)
	cyl(body, Vector3(0, -0.77, 0), 0.04, 0.13, M.brass_plain, "y", 8, 0.19, false)
	_mi(body, _sphere_mesh(0.035, 8), M.brass_plain, Transform3D(Basis(), Vector3(0, -0.85, 0)), false)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.76, 0.46)
	l.light_energy = 2.3
	l.omni_range = 10.0
	l.omni_attenuation = 1.1
	l.position = Vector3(0, -0.44, 0)
	body.add_child(l)

func _build_fill_lights() -> void:
	# cool fill under each mezzanine (the reference's bright lower bays)
	for i in [0, 2, 4, 6]:
		for side in [-1.0, 1.0]:
			var s: float = side
			var l := OmniLight3D.new()
			l.light_color = Color(0.8, 0.9, 1.0)
			l.light_energy = 0.9
			l.omni_range = 6.5
			l.position = Vector3(s * 6.0, 2.85, bay_center(int(i) + (0 if s < 0.0 else 1)))
			root.add_child(l)
	# entry end
	var el := OmniLight3D.new()
	el.light_color = Color(0.9, 0.95, 1.0)
	el.light_energy = 1.0
	el.omni_range = 8.0
	el.position = Vector3(0.0, 4.2, Z_MAX - 2.5)
	root.add_child(el)
