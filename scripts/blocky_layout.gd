extends RefCounted
## Blocky Car (blocky_car_1) layout, hall-local metres (x across -13..13, z from the entry +16 to the far bulkhead -56).
## Upper level, ground at y 0: the Hamlet, a farming village under the train's riveted roof (lanterns on chains from the
## trusses, neon tubes between the ribs): cottages with stepped plank roofs, a smithy with two glowing furnaces, a well on the
## cobbled plaza, market stalls, fenced wheat / carrot plots with irrigation, an animal pen, a stream with footbridges and the
## breach at the far end: a broad stair dropping through the floor between terraced banks.
## Lower level, floor at y -9 (blocky_underkeep.gd): the Underkeep, stone-brick halls with barred cells, a chasm with plank
## bridges, a library and a store room, and the portal hall with its stepped altar.
## Both levels are sealed: earth and stone banks plus the train hull above (village), brick walls all round (underkeep).

const V := preload("res://scripts/blocky_voxels.gd")
const T := preload("res://scripts/blocky_textures.gd")
const Under := preload("res://scripts/blocky_underkeep.gd")
const BoxBatch := preload("res://scripts/blocky_box_batch.gd")

const GROUND := 0.0
const UNDER_Y := -9.0
## The breach: stair band x -3..3 (parapets to +-4), from z -40 (top) down to z -52.
const PIT_X0 := -4
const PIT_X1 := 3
const PIT_Z_TOP := -40.0
const PIT_Z_BOT := -52.0

var v: V
var hall: Node3D
var seal_blocks := true
var rng := RandomNumberGenerator.new()

## Lights the car animates.
var torch_lights: Array[OmniLight3D] = []
var lantern_pivots: Array[Node3D] = []
var forge_lights: Array[OmniLight3D] = []
## Underkeep results (set by blocky_underkeep.gd).
var portal_center := Vector3.ZERO
var pylon_spots: Array[Vector3] = []
var chip_spots: Array[Vector3] = []
var critter_spots: Array[Vector3] = []
var pen_rect := Rect2()
var sign_spots: Array = []
var smoke_spots: Array[Vector3] = []
var _lantern_mesh: ArrayMesh

func build(hall_node: Node3D, seal: bool) -> void:
	hall = hall_node
	seal_blocks = seal
	rng.seed = 1337
	v = V.new()
	_base_volume()
	_village_ground()
	_stream()
	_breach()
	_banks()
	_houses()
	_smithy()
	_plaza()
	_stalls()
	_crops()
	_pen()
	_tower()
	_village_scatter()
	_hull()
	Under.build(self)
	v.build(hall)

# ---------------------------------------------------------------- helpers

func bx(a: Vector3, b: Vector3, tiles, opts: Dictionary = {}) -> void:
	v.box_ab(a, b, tiles, opts)

func light(pos: Vector3, col: Color, energy: float, rng_m: float, under: bool, shadow: bool = false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.4
	l.light_cull_mask = 1 | (V.VIS_UNDER if under else V.VIS_VILLAGE)
	l.shadow_enabled = shadow
	if shadow:
		l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
		l.shadow_bias = 0.08
	hall.add_child(l)
	return l

## Wall torch: `at` is the point on the wall face, `out` the wall's outward normal (flat). out == ZERO: standing torch.
func torch(at: Vector3, out: Vector3, under: bool) -> void:
	var stick := T.PLANK_DARK
	if out == Vector3.ZERO:
		bx(at + Vector3(-0.06, 0.0, -0.06), at + Vector3(0.06, 0.55, 0.06), stick)
		bx(at + Vector3(-0.09, 0.55, -0.09), at + Vector3(0.09, 0.73, 0.09), T.FLAME, {"shade": false})
		var l0 := light(at + Vector3(0, 0.95, 0), Color(1.0, 0.66, 0.32), 1.2, 6.5, under)
		torch_lights.append(l0)
		return
	var tilt := Basis(out.cross(Vector3.UP).normalized(), -0.38)
	var base := at + out * 0.06
	v.box(base + tilt * Vector3(0, 0.22, 0) + out * 0.12, Vector3(0.12, 0.5, 0.12), stick, {"basis": tilt})
	var head := base + out * 0.28 + Vector3(0, 0.5, 0)
	v.box(head, Vector3(0.17, 0.17, 0.17), T.FLAME, {"basis": tilt, "shade": false})
	bx(at + Vector3(-0.1, -0.05, -0.1) + out * 0.02, at + Vector3(0.1, 0.12, 0.1) + out * 0.06, T.IRON)
	var l := light(head + out * 0.35 + Vector3(0, 0.2, 0), Color(1.0, 0.64, 0.3), 1.35, 7.0, under)
	torch_lights.append(l)

## Fence along a straight line of cell centres (a, b inclusive, axis-aligned), posts every metre, two rails. Cells become barriers.
func fence_line(a: Vector2, b: Vector2, y: float, skip: Array = []) -> void:
	var d := (b - a)
	var n := int(round(d.length()))
	var step := d / maxf(float(n), 1.0)
	for k in n + 1:
		var p := a + step * k
		var cell := Vector2i(floori(p.x), floori(p.y))
		if skip.has(cell):
			continue
		bx(Vector3(p.x - 0.12, y, p.y - 0.12), Vector3(p.x + 0.12, y + 1.05, p.y + 0.12), T.PLANK, {"solid": true})
		if v.get_b(cell.x, floori(y), cell.y) == V.AIR:
			v.set_b(cell.x, floori(y), cell.y, V.BARRIER)
		if k < n:
			var q := p + step
			var qcell := Vector2i(floori(q.x), floori(q.y))
			if skip.has(qcell):
				continue
			for ry in [0.42, 0.82]:
				var lo := Vector3(minf(p.x, q.x) - 0.05, y + ry, minf(p.y, q.y) - 0.05)
				var hi := Vector3(maxf(p.x, q.x) + 0.05, y + ry + 0.11, maxf(p.y, q.y) + 0.05)
				bx(lo, hi, T.PLANK, {"solid": true})

## Fence around cells x0..x1, z0..z1 (the border ring), skipping `gate` cells.
func fence_rect(x0: int, z0: int, x1: int, z1: int, y: float, gate: Array) -> void:
	fence_line(Vector2(x0 + 0.5, z0 + 0.5), Vector2(x1 + 0.5, z0 + 0.5), y, gate)
	fence_line(Vector2(x0 + 0.5, z1 + 0.5), Vector2(x1 + 0.5, z1 + 0.5), y, gate)
	fence_line(Vector2(x0 + 0.5, z0 + 0.5), Vector2(x0 + 0.5, z1 + 0.5), y, gate)
	fence_line(Vector2(x1 + 0.5, z0 + 0.5), Vector2(x1 + 0.5, z1 + 0.5), y, gate)

## Stepped gable roof over the footprint (metres) xa..xb, za..zb starting at base_y. ridge_z: ridge runs along z.
func gable_roof(xa: float, za: float, xb: float, zb: float, base_y: float, ridge_z: bool, roof_t: int, gable_t: int) -> void:
	var o := 0.5
	var width := (xb - xa) if ridge_z else (zb - za)
	var k := 0
	while true:
		var inset := k * 0.5
		var core := width - inset * 2.0
		var y0 := base_y + k * 0.5
		var tiles := [roof_t, roof_t, T.PLANK_DARK]
		if core <= 0.6:
			# ridge cap
			if ridge_z:
				var cx := (xa + xb) * 0.5
				bx(Vector3(cx - 0.55, y0 - 0.25, za - o - 0.1), Vector3(cx + 0.55, y0 + 0.2, zb + o + 0.1), tiles)
				bx(Vector3(cx - 0.18, y0 + 0.2, za - o - 0.2), Vector3(cx + 0.18, y0 + 0.42, zb + o + 0.2), T.LOG_SIDE)
			else:
				var cz := (za + zb) * 0.5
				bx(Vector3(xa - o - 0.1, y0 - 0.25, cz - 0.55), Vector3(xb + o + 0.1, y0 + 0.2, cz + 0.55), tiles)
				bx(Vector3(xa - o - 0.2, y0 + 0.2, cz - 0.18), Vector3(xb + o + 0.2, y0 + 0.42, cz + 0.18), T.LOG_SIDE)
			break
		if ridge_z:
			bx(Vector3(xa + inset, y0, za), Vector3(xb - inset, y0 + 0.5, zb), gable_t, {"solid": true})
			bx(Vector3(xa - o + inset, y0, za - o), Vector3(xa - o + inset + 0.8, y0 + 0.5, zb + o), tiles)
			bx(Vector3(xb + o - inset - 0.8, y0, za - o), Vector3(xb + o - inset, y0 + 0.5, zb + o), tiles)
		else:
			bx(Vector3(xa, y0, za + inset), Vector3(xb, y0 + 0.5, zb - inset), gable_t, {"solid": true})
			bx(Vector3(xa - o, y0, za - o + inset), Vector3(xb + o, y0 + 0.5, za - o + inset + 0.8), tiles)
			bx(Vector3(xa - o, y0, zb + o - inset - 0.8), Vector3(xb + o, y0 + 0.5, zb + o - inset), tiles)
		k += 1

## Four-sided stepped roof (well, tower).
func pyramid_roof(xa: float, za: float, xb: float, zb: float, base_y: float, roof_t: int) -> void:
	var o := 0.45
	var k := 0
	while true:
		var inset := k * 0.4
		var lo := Vector3(xa - o + inset, base_y + k * 0.4, za - o + inset)
		var hi := Vector3(xb + o - inset, base_y + k * 0.4 + 0.4, zb + o - inset)
		if hi.x - lo.x < 0.5 or hi.z - lo.z < 0.5:
			var c := (lo + hi) * 0.5
			bx(Vector3(c.x - 0.12, lo.y, c.z - 0.12), Vector3(c.x + 0.12, lo.y + 0.5, c.z + 0.12), T.LOG_SIDE)
			break
		bx(lo, hi, [roof_t, roof_t, T.PLANK_DARK])
		k += 1

## A lantern on a chain from `attach` (on the truss) hanging `chain` metres; swings (the car animates the pivot).
func lantern(attach: Vector3, chain: float, under: bool, energy: float = 1.6, rng_m: float = 10.0) -> void:
	if _lantern_mesh == null:
		_lantern_mesh = _make_lantern_mesh()
	var pivot := Node3D.new()
	pivot.position = attach
	hall.add_child(pivot)
	# The chain is one merged mesh (one draw call per lantern).
	var links := int(chain / 0.22)
	var batch := BoxBatch.new()
	for i in links:
		var sz := Vector3(0.05, 0.18, 0.05) if i % 2 == 0 else Vector3(0.09, 0.14, 0.02)
		batch.add(sz, Transform3D(Basis.IDENTITY, Vector3(0, -0.11 - i * 0.22, 0)), Color(1, 1, 1))
	if not batch.is_empty():
		var cm := MeshInstance3D.new()
		cm.mesh = batch.commit(_chain_mat())
		cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(cm)
	var mi := MeshInstance3D.new()
	mi.mesh = _lantern_mesh
	mi.position = Vector3(0, -chain, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	var l := OmniLight3D.new()
	l.position = Vector3(0, -chain - 0.4, 0)
	l.light_color = Color(1.0, 0.72, 0.42)
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.2
	l.light_cull_mask = 1 | (V.VIS_UNDER if under else V.VIS_VILLAGE)
	pivot.add_child(l)
	torch_lights.append(l)
	lantern_pivots.append(pivot)

var _cmat: StandardMaterial3D
func _chain_mat() -> StandardMaterial3D:
	if _cmat == null:
		_cmat = StandardMaterial3D.new()
		_cmat.albedo_color = Color(0.2, 0.2, 0.22)
		_cmat.metallic = 0.7
		_cmat.roughness = 0.45
	return _cmat

func _make_lantern_mesh() -> ArrayMesh:
	var b := V.Buf.new()
	var o := {"target": b}
	var fr := {"target": b, "shade": false}
	# cap, glass core, iron frame posts, base
	v.box(Vector3(0, -0.04, 0), Vector3(0.22, 0.08, 0.22), T.IRON, o)
	v.box(Vector3(0, -0.12, 0), Vector3(0.34, 0.08, 0.34), T.IRON, o)
	v.box(Vector3(0, -0.36, 0), Vector3(0.26, 0.4, 0.26), T.GLASS_GLOW, fr)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			v.box(Vector3(sx * 0.14, -0.36, sz * 0.14), Vector3(0.05, 0.42, 0.05), T.IRON, o)
	v.box(Vector3(0, -0.6, 0), Vector3(0.32, 0.07, 0.32), T.IRON, o)
	v.box(Vector3(0, -0.66, 0), Vector3(0.16, 0.05, 0.16), T.IRON, o)
	var m := ArrayMesh.new()
	b.commit(m, v.opaque_mat)
	return m

# ---------------------------------------------------------------- volume

func _base_volume() -> void:
	# Everything below the village starts as stone; the underkeep carves its halls out of it.
	v.fill(V.X0, V.Y0, V.Z0, V.X0 + V.NX - 1, -3, V.Z0 + V.NZ - 1, V.STONE)
	# Slab between the levels: brick underside (underkeep ceiling) and the village ground on top.
	v.fill(V.X0, -2, V.Z0, V.X0 + V.NX - 1, -2, V.Z0 + V.NZ - 1, V.CEIL_BRICK)
	v.fill(V.X0, -1, V.Z0, V.X0 + V.NX - 1, -1, V.Z0 + V.NZ - 1, V.GRASS)

func _village_ground() -> void:
	# Entry vestibule and far platform: train floor plates.
	v.fill(-13, -1, 12, 12, -1, 15, V.METAL)
	v.fill(-13, -1, -56, 12, -1, -54, V.METAL)
	# Main road from the vestibule to the plaza, ragged edges.
	for z in range(-11, 12):
		var h := (z * 7919) % 5
		var xa := -2 - (1 if h == 0 else 0)
		var xb := 1 + (1 if h == 3 else 0)
		v.fill(xa, -1, z, xb, -1, z, V.PATH)
	# From the plaza to the breach.
	for z in range(-39, -25):
		var h2 := absi(z * 31) % 4
		v.fill(-2 - (1 if h2 == 1 else 0), -1, z, 1 + (1 if h2 == 2 else 0), -1, z, V.PATH)
	# Side paths to doors.
	v.fill(-6, -1, 7, -3, -1, 7, V.PATH)
	v.fill(-5, -1, -13, -3, -1, -13, V.PATH)
	v.fill(2, -1, -1, 5, -1, -1, V.PATH)
	v.fill(2, -1, -13, 4, -1, -13, V.PATH)
	v.fill(-4, -1, -34, -3, -1, -34, V.PATH)

func _plaza() -> void:
	for z in range(-26, -10):
		for x in range(-6, 6):
			var corner := (x == -6 or x == 5) and (z == -26 or z == -11)
			if corner:
				continue
			var edge := x == -6 or x == 5 or z == -26 or z == -11
			if edge and (v._hash3(x, 3, z) % 3 == 0):
				continue
			v.set_b(x, -1, z, V.COBBLE)
	# Well: 4x4 cobble ring at y 0, water inside, log posts, stepped roof, crank and bucket.
	for z in range(-20, -16):
		for x in range(-2, 2):
			var inner := x >= -1 and x <= 0 and z >= -19 and z <= -18
			if inner:
				v.set_b(x, -1, z, V.WATER)
			else:
				v.set_b(x, 0, z, V.COBBLE)
	for c in [Vector2i(-2, -20), Vector2i(1, -20), Vector2i(-2, -17), Vector2i(1, -17)]:
		bx(Vector3(c.x + 0.3, 1.0, c.y + 0.3), Vector3(c.x + 0.7, 3.0, c.y + 0.7), T.LOG_SIDE, {"solid": true})
	pyramid_roof(-2.0, -20.0, 2.0, -16.0, 3.0, T.ROOF_DARK)
	bx(Vector3(-1.7, 2.55, -18.12), Vector3(1.7, 2.75, -17.88), T.LOG_SIDE)
	bx(Vector3(1.7, 2.35, -18.06), Vector3(1.95, 2.45, -17.94), T.IRON)
	bx(Vector3(1.9, 2.0, -18.05), Vector3(1.98, 2.45, -17.95), T.IRON)
	bx(Vector3(-0.03, 1.35, -18.03), Vector3(0.03, 2.55, -17.97), T.IRON)
	bx(Vector3(-0.2, 1.0, -18.2), Vector3(0.2, 1.35, -17.8), T.PLANK_DARK)
	bx(Vector3(-0.22, 1.28, -18.22), Vector3(0.22, 1.33, -17.78), T.IRON)
	# Lamp posts at the plaza corners.
	for c in [Vector2(-5.0, -12.0), Vector2(4.0, -25.0)]:
		bx(Vector3(c.x + 0.36, 0.0, c.y + 0.36), Vector3(c.x + 0.64, 2.6, c.y + 0.64), T.PLANK_DARK, {"solid": true})
		bx(Vector3(c.x + 0.25, 2.6, c.y + 0.25), Vector3(c.x + 0.75, 2.75, c.y + 0.75), T.IRON)
		bx(Vector3(c.x + 0.33, 2.75, c.y + 0.33), Vector3(c.x + 0.67, 3.15, c.y + 0.67), T.GLASS_GLOW, {"shade": false})
		bx(Vector3(c.x + 0.27, 3.15, c.y + 0.27), Vector3(c.x + 0.73, 3.25, c.y + 0.73), T.IRON)
		v.set_b(int(c.x), 0, int(c.y), V.BARRIER)
		torch_lights.append(light(Vector3(c.x + 0.5, 3.0, c.y + 0.5), Color(1.0, 0.72, 0.42), 1.4, 9.0, false))

func _stream() -> void:
	# An irrigation stream across the car at z -7..-5, one block deep, crossed by a railed bridge and two footbridges.
	for x in range(-11, 11):
		v.set_b(x, -1, -7, V.WATER)
		v.set_b(x, -1, -6, V.WATER)
		v.set_b(x, -2, -7, V.TRENCH_BED)
		v.set_b(x, -2, -6, V.TRENCH_BED)
	# Main bridge on the road.
	bx(Vector3(-2.6, -0.22, -7.8), Vector3(2.6, 0.0, -4.2), T.PLANK, {"solid": true, "walk": true})
	for sx in [-2.45, 2.45]:
		bx(Vector3(sx - 0.18, -0.6, -7.9), Vector3(sx + 0.18, -0.22, -4.1), T.LOG_SIDE)
		for pz in [-7.7, -6.0, -4.3]:
			bx(Vector3(sx - 0.1, 0.0, pz - 0.1), Vector3(sx + 0.1, 1.0, pz + 0.1), T.PLANK_DARK, {"solid": true})
		bx(Vector3(sx - 0.06, 0.82, -7.7), Vector3(sx + 0.06, 0.94, -4.3), T.PLANK_DARK, {"solid": true})
		bx(Vector3(sx - 0.05, 0.45, -7.7), Vector3(sx + 0.05, 0.55, -4.3), T.PLANK_DARK, {"solid": true})
	# Footbridges.
	for xr in [Vector2(-9.6, -8.0), Vector2(7.4, 9.0)]:
		bx(Vector3(xr.x, -0.18, -7.6), Vector3(xr.y, 0.0, -4.4), T.PLANK_DARK, {"solid": true, "walk": true})
		bx(Vector3(xr.x - 0.05, -0.4, -7.7), Vector3(xr.x + 0.2, -0.18, -4.3), T.LOG_SIDE)
		bx(Vector3(xr.y - 0.2, -0.4, -7.7), Vector3(xr.y + 0.05, -0.18, -4.3), T.LOG_SIDE)
	# Stones along the banks and reeds.
	for i in 14:
		var x := rng.randi_range(-11, 10)
		if absi(x) <= 3 or (x >= -10 and x <= -8) or (x >= 7 and x <= 9):
			continue
		var side := -8.0 if i % 2 == 0 else -4.0
		v.plant(Vector3(x + rng.randf_range(0.2, 0.8), 0.0, side + rng.randf_range(0.1, 0.9)), 0.8, 0.8, T.TALLGRASS, Color(0.9, 1.05, 0.85))

func _breach() -> void:
	# Open the stair band through the slab.
	for z in range(int(PIT_Z_BOT), int(PIT_Z_TOP)):
		for x in range(PIT_X0, PIT_X1 + 1):
			v.set_b(x, -1, z, V.AIR)
			v.set_b(x, -2, z, V.AIR)
	# Cobbled rim around the opening.
	for z in range(int(PIT_Z_BOT) - 1, int(PIT_Z_TOP) + 1):
		for x in [PIT_X0 - 1, PIT_X1 + 1]:
			v.set_b(x, -1, z, V.COBBLE)
	for x in range(PIT_X0 - 1, PIT_X1 + 2):
		v.set_b(x, -1, int(PIT_Z_BOT) - 1, V.COBBLE)
		v.set_b(x, -1, int(PIT_Z_TOP), V.COBBLE if x < -2 or x > 1 else V.PATH)
	# Railings along the long sides and the far end (the stair entrance at the +z end stays open).
	fence_line(Vector2(PIT_X0 - 0.5, PIT_Z_TOP - 0.5), Vector2(PIT_X0 - 0.5, PIT_Z_BOT - 0.5), GROUND)
	fence_line(Vector2(PIT_X1 + 1.5, PIT_Z_TOP - 0.5), Vector2(PIT_X1 + 1.5, PIT_Z_BOT - 0.5), GROUND)
	fence_line(Vector2(PIT_X0 + 0.5, PIT_Z_BOT - 0.5), Vector2(PIT_X1 + 0.5, PIT_Z_BOT - 0.5), GROUND)
	# Stone stair from the village down into the underkeep, brick parapets on both sides.
	v.stairs(1, PIT_Z_TOP, PIT_Z_BOT, -3.0, 3.0, GROUND, UNDER_Y, 0.5, [T.SMOOTH_STONE, T.STONE_BRICK, T.STONE_BRICK], UNDER_Y, {}, true)
	var n := 18
	var depth := (PIT_Z_TOP - PIT_Z_BOT) / n
	for k in n:
		var za := PIT_Z_TOP - depth * k
		var zb := PIT_Z_TOP - depth * (k + 1)
		var top := GROUND - 0.5 * (k + 1) + 1.0
		for xs in [Vector2(-4.0, -3.0), Vector2(3.0, 4.0)]:
			var tiles := [T.SMOOTH_STONE, T.MOSSY_BRICK if (k + int(xs.x)) % 4 == 0 else T.STONE_BRICK, T.STONE_BRICK]
			bx(Vector3(xs.x, UNDER_Y, zb), Vector3(xs.y, top, za), tiles, {"solid": true})
	# Banners of torches at the top of the stair.
	torch(Vector3(-3.5, 0.5, -40.35), Vector3.ZERO, false)
	torch(Vector3(3.5, 0.5, -40.35), Vector3.ZERO, false)
	sign_spots.append([Vector3(-5.2, 0.0, -38.8), "THE UNDERKEEP\n↓  DOWN  ↓"])
	# Terraced banks at the breach corners (stepped earth, stone at the base).
	for side in [-1, 1]:
		for z in range(-53, -42):
			for xi in range(5, 12):
				var x := -xi - 1 if side < 0 else xi
				if (side < 0 and x > -6) or (side > 0 and x < 5):
					continue
				var dist_pit := xi - 5
				var far := float(-42 - z) / 11.0
				var h := clampi(int(1 + dist_pit * 0.55 + far * 1.6 + (v._hash3(x, 1, z) % 2) * 0.6), 0, 4)
				if xi == 5:
					h = 0
					v.set_b(x, -1, z, V.COBBLE if v._hash3(x, 2, z) % 3 != 0 else V.PATH)
				elif xi == 6:
					h = mini(h, 1 if z < -46 else 0)
				for y in h:
					var top_layer := y == h - 1
					var b := V.GRASS if top_layer else (V.DIRT if y >= 1 else V.STONE)
					if not top_layer and v._hash3(x, y, z) % 7 == 0:
						b = V.COBBLE
					v.set_b(x, y, z, b)
				if h > 0 and v._hash3(x, 9, z) % 6 == 0:
					chip_spots.append(Vector3(x + 0.5, h + 0.35, z + 0.5))
				elif h > 0 and v._hash3(x, 5, z) % 4 == 0:
					v.plant(Vector3(x + 0.5, h, z + 0.5), 0.7, 0.8, T.TALLGRASS)

func _banks() -> void:
	if not seal_blocks:
		return
	# Earth and stone banks along both side walls: the outer column stands taller than the inner one.
	for z in range(-53, 12):
		for side in [-1, 1]:
			var xo := -13 if side < 0 else 12
			var xi := -12 if side < 0 else 11
			var wave := sin(z * 0.37 + side) * 1.3 + sin(z * 0.11 + side * 2.0) * 0.9
			var ho := clampi(int(3.4 + wave + (v._hash3(xo, 0, z) % 2)), 2, 5)
			var hi := clampi(ho - 1 - (v._hash3(xi, 0, z) % 2), 1, 4)
			for col in [[xo, ho], [xi, hi]]:
				var x: int = col[0]
				var h: int = col[1]
				for y in h:
					if v.get_b(x, y, z) != V.AIR:
						continue
					var b := V.GRASS if y == h - 1 else (V.DIRT if y >= h - 3 else V.STONE)
					if b == V.STONE and v._hash3(x, y, z) % 5 == 0:
						b = V.COBBLE
					v.set_b(x, y, z, b)
				if v._hash3(x, 7, z) % 5 == 0 and v.get_b(x, h, z) == V.AIR:
					v.plant(Vector3(x + 0.5, h, z + 0.5), 0.75, 0.85, T.TALLGRASS)
				elif v._hash3(x, 8, z) % 13 == 0:
					v.plant(Vector3(x + 0.5, h, z + 0.5), 0.55, 0.6, T.FLOWER_Y if z % 2 == 0 else T.FLOWER_R)

# ---------------------------------------------------------------- houses

## A cottage on cells x0..x1, z0..z1 (inclusive), walls 4 high. door: [face ("+x" | "-x" | "+z" | "-z"), cell along that face].
func house(x0: int, z0: int, x1: int, z1: int, wall_b: int, base_b: int, roof_t: int, gable_t: int, door: Array, ridge_z: bool) -> void:
	var H := 4
	for y in H:
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				var corner := (x == x0 or x == x1) and (z == z0 or z == z1)
				var b := wall_b
				if y == 0:
					b = base_b
				if y == H - 1:
					b = V.PLANK_DARK
				if corner:
					b = V.LOG
				v.set_b(x, y, z, b)
	var face: String = door[0]
	var dc: int = door[1]
	var dx := 0
	var dz := 0
	var out := Vector3.ZERO
	match face:
		"+x":
			dx = x1
			dz = dc
			out = Vector3(1, 0, 0)
		"-x":
			dx = x0
			dz = dc
			out = Vector3(-1, 0, 0)
		"+z":
			dx = dc
			dz = z1
			out = Vector3(0, 0, 1)
		_:
			dx = dc
			dz = z0
			out = Vector3(0, 0, -1)
	v.set_b(dx, 0, dz, V.DOOR_BOT)
	v.set_b(dx, 1, dz, V.DOOR_TOP)
	var dcen := Vector3(dx + 0.5, 0.0, dz + 0.5) + out * 0.5
	var across := Vector3(abs(out.z), 0, abs(out.x))
	# Door frame, lintel and a cobble step.
	for s in [-1.0, 1.0]:
		var p: Vector3 = dcen + across * (0.5 * s)
		v.box(p + Vector3(0, 1.05, 0) + out * 0.04, across * 0.12 + Vector3(0, 2.1, 0) + out.abs() * 0.12, T.LOG_SIDE)
	v.box(dcen + Vector3(0, 2.1, 0) + out * 0.05, across * 1.3 + Vector3(0, 0.16, 0) + out.abs() * 0.16, T.LOG_SIDE)
	v.box(dcen + out * 0.4 + Vector3(0, 0.06, 0), across * 1.2 + Vector3(0, 0.12, 0) + out.abs() * 0.6, T.COBBLE)
	torch(dcen + across * 0.95 + Vector3(0, 1.35, 0), out, false)
	# Windows: every other cell along the long walls at y 1, skipping corners and the door.
	for z in range(z0 + 1, z1):
		for x in [x0, x1]:
			if (z - z0) % 2 == 1 and not (x == dx and z == dz):
				_window(x, 1, z, Vector3(1 if x == x1 else -1, 0, 0))
	for x in range(x0 + 1, x1):
		for z in [z0, z1]:
			if (x - x0) % 2 == 1 and not (x == dx and z == dz):
				_window(x, 1, z, Vector3(0, 0, 1 if z == z1 else -1))
	gable_roof(float(x0), float(z0), float(x1 + 1), float(z1 + 1), float(H), ridge_z, roof_t, gable_t)

func _window(x: int, y: int, z: int, out: Vector3) -> void:
	if v.get_b(x + int(out.x), y, z + int(out.z)) != V.AIR:
		return
	v.set_b(x, y, z, V.WINDOW)
	var c := Vector3(x + 0.5, y, z + 0.5) + out * 0.5
	var across := Vector3(abs(out.z), 0, abs(out.x))
	v.box(c + Vector3(0, -0.04, 0) + out * 0.08, across * 1.15 + Vector3(0, 0.1, 0) + out.abs() * 0.18, T.PLANK_DARK)
	v.box(c + Vector3(0, 1.02, 0) + out * 0.04, across * 1.1 + Vector3(0, 0.08, 0) + out.abs() * 0.1, T.PLANK_DARK)
	for s in [-1.0, 1.0]:
		v.box(c + across * (0.68 * s) + Vector3(0, 0.5, 0) + out * 0.05, across * 0.3 + Vector3(0, 0.95, 0) + out.abs() * 0.06, T.PLANK)

func _houses() -> void:
	# West side (x < 0), entry end first.
	house(-11, 5, -7, 9, V.PLASTER, V.COBBLE, T.ROOF, T.PLANK, ["+x", 7], true)
	house(-11, -16, -6, -10, V.PLANK, V.COBBLE, T.ROOF_DARK, T.PLANK_DARK, ["+x", -13], true)
	# Second storey of cobble for the big house: give it a stone lower half.
	for z in range(-16, -9):
		for x in range(-11, -5):
			if v.get_b(x, 1, z) == V.PLANK and (x == -11 or x == -6 or z == -16 or z == -10):
				v.set_b(x, 1, z, V.COBBLE)
	# East side.
	house(5, -16, 10, -10, V.PLASTER, V.COBBLE, T.ROOF_DARK, T.PLANK, ["-x", -13], true)
	_cube_house(6, -3, 10, 1)

## The square plank house with a flat roof, parapet and brick chimney (east side, near the entry).
func _cube_house(x0: int, z0: int, x1: int, z1: int) -> void:
	for y in 4:
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				var corner := (x == x0 or x == x1) and (z == z0 or z == z1)
				v.set_b(x, y, z, V.LOG if corner else (V.COBBLE if y == 0 else V.PLANK))
	v.set_b(x0, 0, -1, V.DOOR_BOT)
	v.set_b(x0, 1, -1, V.DOOR_TOP)
	var dcen := Vector3(x0, 0, -0.5)
	for s in [-1.0, 1.0]:
		v.box(dcen + Vector3(-0.04, 1.05, 0.5 * s), Vector3(0.12, 2.1, 0.12), T.LOG_SIDE)
	v.box(dcen + Vector3(-0.05, 2.1, 0), Vector3(0.16, 0.16, 1.3), T.LOG_SIDE)
	v.box(dcen + Vector3(-0.4, 0.06, 0), Vector3(0.6, 0.12, 1.2), T.COBBLE)
	torch(dcen + Vector3(0, 1.35, 0.95), Vector3(-1, 0, 0), false)
	for z in [z0 + 1, z1 - 1]:
		_window(x0, 1, z, Vector3(-1, 0, 0))
	for x in [x0 + 1, x0 + 3]:
		_window(x, 1, z1, Vector3(0, 0, 1))
		_window(x, 1, z0, Vector3(0, 0, -1))
	# Overhanging flat roof with a low parapet.
	bx(Vector3(x0 - 0.4, 4.0, z0 - 0.4), Vector3(x1 + 1.4, 4.35, z1 + 1.4), [T.PLANK_DARK, T.PLANK_DARK, T.PLANK_DARK], {"solid": true})
	for e in [[Vector3(x0 - 0.4, 4.35, z0 - 0.4), Vector3(x1 + 1.4, 4.75, z0 - 0.1)], [Vector3(x0 - 0.4, 4.35, z1 + 1.1), Vector3(x1 + 1.4, 4.75, z1 + 1.4)],
			[Vector3(x0 - 0.4, 4.35, z0 - 0.1), Vector3(x0 - 0.1, 4.75, z1 + 1.1)], [Vector3(x1 + 1.1, 4.35, z0 - 0.1), Vector3(x1 + 1.4, 4.75, z1 + 1.1)]]:
		bx(e[0], e[1], T.LOG_SIDE)
	for y in range(4, 7):
		v.set_b(x1 - 1, y, z0 + 1, V.BRICK)
	bx(Vector3(x1 - 1.1, 7.0, z0 + 0.9), Vector3(x1 + 0.1, 7.2, z0 + 2.1), T.STONE_BRICK)
	smoke_spots.append(Vector3(x1 - 0.5, 7.3, z0 + 1.5))

# ---------------------------------------------------------------- smithy

func _smithy() -> void:
	var x0 := -12
	var x1 := -5
	var z0 := -38
	var z1 := -30
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			v.set_b(x, -1, z, V.COBBLE if (x + z) % 5 != 0 else V.STONE)
	# Back and end walls of cobble (open toward the road).
	for y in 4:
		for z in range(z0, z1 + 1):
			v.set_b(x0, y, z, V.COBBLE if y < 3 else V.PLANK_DARK)
		for x in range(x0, x0 + 4):
			if y < 3:
				v.set_b(x, y, z0, V.COBBLE)
				v.set_b(x, y, z1, V.COBBLE)
	# Posts at the open front.
	for z in [z0, (z0 + z1) / 2, z1]:
		for y in 4:
			v.set_b(x1, y, z, V.LOG)
	gable_roof(float(x0), float(z0), float(x1 + 1), float(z1 + 1), 4.0, true, T.ROOF_DARK, T.PLANK_DARK)
	# Twin furnaces in the back wall with a stone hood and a chimney through the roof.
	for z in [-35, -33]:
		v.set_b(x0 + 1, 0, z, V.FURNACE)
		v.set_b(x0 + 1, 1, z, V.COBBLE)
		v.front_dir[v._i(x0 + 1, 0, z)] = 0
	v.set_b(x0 + 1, 0, -34, V.COBBLE)
	v.set_b(x0 + 1, 1, -34, V.COBBLE)
	for y in range(2, 4):
		v.set_b(x0 + 1, y, -34, V.COBBLE)
	for y in range(4, 9):
		v.set_b(x0 + 1, y, -34, V.BRICK)
	bx(Vector3(x0 + 0.9, 9.0, -34.1), Vector3(x0 + 2.1, 9.2, -32.9), T.STONE_BRICK)
	smoke_spots.append(Vector3(x0 + 1.5, 9.3, -33.5))
	for z in [-35, -33]:
		forge_lights.append(light(Vector3(x0 + 2.4, 0.7, z + 0.5), Color(1.0, 0.45, 0.14), 2.2, 7.5, false, z == -35))
	# Ember trough set into the floor.
	for z in range(-37, -35):
		v.set_b(-9, -1, z, V.AIR)
	bx(Vector3(-9.0, -0.75, -37.0), Vector3(-8.0, -0.3, -35.0), T.EMBER, {"shade": false, "barrier": true})
	bx(Vector3(-9.12, -0.3, -37.12), Vector3(-7.88, -0.12, -36.92), T.STONE_BRICK)
	bx(Vector3(-9.12, -0.3, -35.08), Vector3(-7.88, -0.12, -34.88), T.STONE_BRICK)
	v.set_b(-9, 0, -37, V.BARRIER)
	v.set_b(-9, 0, -36, V.BARRIER)
	# Anvil.
	var an := Vector3(-7.5, 0.0, -33.0)
	bx(an + Vector3(-0.32, 0, -0.22), an + Vector3(0.32, 0.22, 0.22), T.IRON, {"solid": true})
	bx(an + Vector3(-0.16, 0.22, -0.13), an + Vector3(0.16, 0.5, 0.13), T.IRON)
	bx(an + Vector3(-0.45, 0.5, -0.2), an + Vector3(0.38, 0.72, 0.2), T.IRON)
	bx(an + Vector3(0.38, 0.56, -0.1), an + Vector3(0.62, 0.68, 0.1), T.IRON)
	v.set_b(-8, 0, -33, V.BARRIER)
	# Hammer on the anvil.
	bx(an + Vector3(-0.1, 0.72, -0.04), an + Vector3(0.3, 0.76, 0.04), T.PLANK_DARK)
	bx(an + Vector3(-0.18, 0.72, -0.07), an + Vector3(-0.06, 0.84, 0.07), T.IRON)
	# Quench barrel, coal pile, ore crate, grindstone.
	v.set_b(-7, 0, -31, V.BARREL)
	bx(Vector3(-6.95, 0.98, -30.95), Vector3(-6.05, 1.0, -30.05), T.METAL_DARK, {"tint": Color(0.3, 0.5, 0.7)})
	v.set_b(-11, 0, -37, V.CRATE)
	v.set_b(-10, 0, -37, V.CRATE)
	v.set_b(-11, 1, -37, V.CRATE)
	for i in 6:
		var p := Vector3(-10.6 + i * 0.13, 1.0, -36.6 + (i % 2) * 0.2)
		bx(p, p + Vector3(0.22, 0.14, 0.2), T.GRAVEL, {"tint": Color(0.45, 0.42, 0.4)})
	bx(Vector3(-10.9, 0.0, -31.9), Vector3(-9.9, 0.35, -30.9), T.GRAVEL, {"tint": Color(0.32, 0.3, 0.3), "barrier": true})
	bx(Vector3(-10.6, 0.35, -31.6), Vector3(-10.1, 0.55, -31.1), T.GRAVEL, {"tint": Color(0.3, 0.28, 0.28)})
	bx(Vector3(-8.0, 0.0, -31.4), Vector3(-7.8, 0.6, -31.2), T.LOG_SIDE)
	bx(Vector3(-8.0, 0.0, -30.8), Vector3(-7.8, 0.6, -30.6), T.LOG_SIDE)
	bx(Vector3(-8.05, 0.45, -31.45), Vector3(-7.75, 1.15, -30.55), T.SMOOTH_STONE)
	v.set_b(-8, 0, -31, V.BARRIER)
	# Tool rack on the back wall: board with an axe, a hammer and a blade.
	var w := float(x0 + 1)
	bx(Vector3(w, 1.4, -32.6), Vector3(w + 0.08, 2.4, -30.4), T.PLANK_DARK)
	bx(Vector3(w + 0.08, 1.5, -32.2), Vector3(w + 0.14, 2.35, -32.12), T.PLANK_DARK)
	bx(Vector3(w + 0.08, 2.1, -32.4), Vector3(w + 0.16, 2.35, -32.12), T.IRON)
	bx(Vector3(w + 0.08, 1.5, -31.4), Vector3(w + 0.14, 2.3, -31.32), T.PLANK_DARK)
	bx(Vector3(w + 0.08, 2.15, -31.55), Vector3(w + 0.17, 2.32, -31.17), T.IRON)
	bx(Vector3(w + 0.08, 1.45, -30.75), Vector3(w + 0.12, 2.35, -30.65), T.IRON)
	bx(Vector3(w + 0.08, 1.6, -30.85), Vector3(w + 0.14, 1.66, -30.55), T.GOLD)
	torch(Vector3(x1 + 1.0, 1.6, -33.5), Vector3(1, 0, 0), false)

# ---------------------------------------------------------------- stalls

func _stalls() -> void:
	_stall(Vector3(-8.5, 0.0, -20.0), 1.0, T.WOOL_RED, 0)
	_stall(Vector3(7.5, 0.0, -20.0), -1.0, T.WOOL_YELLOW, 1)
	_stall(Vector3(7.5, 0.0, -24.5), -1.0, T.WOOL_BLUE, 2)

## A 3 m market stall centred at c with the counter facing `face` (+1 = toward +x).
func _stall(c: Vector3, face: float, stripe: int, kind: int) -> void:
	var fx := c.x + face * 1.0
	# Counter along the front: a plank cell row with a darker top.
	for dz in [-1, 0, 1]:
		v.set_b(floori(fx), 0, floori(c.z) + dz, V.PLANK)
	bx(Vector3(floori(fx) - 0.06, 1.0, floori(c.z) - 1.06), Vector3(floori(fx) + 1.06, 1.1, floori(c.z) + 2.06), T.PLANK_DARK)
	# Posts.
	for px in [c.x - face * 1.0, fx + 0.5 * face]:
		for pz in [floori(c.z) - 1.0, floori(c.z) + 2.0]:
			bx(Vector3(px - 0.1, 0.0, pz - 0.1), Vector3(px + 0.1, 2.75, pz + 0.1), T.LOG_SIDE, {"solid": true})
			v.set_b(floori(px), 0, floori(pz - 0.05) if pz > c.z else floori(pz + 0.05), V.BARRIER)
	# Striped awning sloping down toward the front.
	var tilt := Basis(Vector3(0, 0, 1), -face * 0.2)
	var back_x := c.x - face * 1.25
	var front_x := fx + face * 1.0
	var mid := Vector3((back_x + front_x) * 0.5, 2.85, floori(c.z) + 0.5)
	var span := absf(front_x - back_x) + 0.2
	for i in 7:
		var zz := floori(c.z) - 1.25 + i * 0.5 + 0.25
		var t := stripe if i % 2 == 0 else T.WOOL_WHITE
		v.box(Vector3(mid.x, mid.y, zz), Vector3(span, 0.1, 0.5), t, {"basis": tilt, "shade": false})
	# Scalloped valance at the front edge.
	for i in 7:
		var zz2 := floori(c.z) - 1.25 + i * 0.5 + 0.25
		var t2 := stripe if i % 2 == 0 else T.WOOL_WHITE
		bx(Vector3(front_x - 0.06, 2.45, zz2 - 0.25), Vector3(front_x + 0.06, 2.68, zz2 + 0.25), t2, {"shade": false})
	# Goods on the counter.
	var top := 1.1
	var cx := floori(fx) + 0.5
	for i in 5:
		var zz3 := floori(c.z) - 0.8 + i * 0.6
		match kind:
			0:
				# produce: carrot bundles and red apples in crates
				bx(Vector3(cx - 0.3, top, zz3 - 0.22), Vector3(cx + 0.3, top + 0.2, zz3 + 0.22), T.CRATE)
				for k in 4:
					var p := Vector3(cx - 0.2 + (k % 2) * 0.22, top + 0.2, zz3 - 0.12 + (k / 2) * 0.18)
					bx(p, p + Vector3(0.14, 0.12, 0.12), T.WOOL_RED if i % 2 == 0 else T.WOOL_YELLOW, {"tint": Color(1.0, 0.75, 0.6) if i % 2 == 1 else Color(1, 1, 1)})
			1:
				# bread loaves and cheese wheels
				bx(Vector3(cx - 0.25, top, zz3 - 0.15), Vector3(cx + 0.25, top + 0.18, zz3 + 0.15), T.HAY_TOP, {"tint": Color(0.85, 0.6, 0.38)})
				bx(Vector3(cx - 0.18, top + 0.18, zz3 - 0.1), Vector3(cx + 0.18, top + 0.24, zz3 + 0.1), T.HAY_TOP, {"tint": Color(0.75, 0.5, 0.3)})
			_:
				# cloth bolts
				var t3: int = [T.WOOL_BLUE, T.WOOL_RED, T.WOOL_WHITE, T.WOOL_YELLOW, T.WOOL_BLUE][i]
				bx(Vector3(cx - 0.35, top, zz3 - 0.14), Vector3(cx + 0.35, top + 0.26, zz3 + 0.14), t3)
	# A barrel and crate behind the counter.
	v.set_b(floori(c.x - face * 1.0), 0, floori(c.z) + 1, V.BARREL)
	v.set_b(floori(c.x - face * 1.0), 0, floori(c.z) - 1, V.CRATE)

# ---------------------------------------------------------------- crops / pen

func _crops() -> void:
	_plot(-11, -4, -4, 3, true)
	_plot(4, 3, 10, 11, false)

## Fenced plot on border cells x0..x1, z0..z1: farmland inside with a water channel down the middle.
func _plot(x0: int, z0: int, x1: int, z1: int, water_along_x: bool) -> void:
	var gate_side := x1 if x0 < 0 else x0
	var gz := (z0 + z1) / 2
	var gate := [Vector2i(gate_side, gz), Vector2i(gate_side, gz + 1)]
	for z in range(z0 + 1, z1):
		for x in range(x0 + 1, x1):
			var channel := (z == gz) if water_along_x else (x == (x0 + x1) / 2)
			if channel:
				v.set_b(x, -1, z, V.WATER)
				v.set_b(x, -2, z, V.TRENCH_BED)
			else:
				v.set_b(x, -1, z, V.FARMLAND)
				var wheat := (z < gz) if water_along_x else (x < (x0 + x1) / 2)
				for k in 2:
					var p := Vector3(x + 0.27 + k * 0.46, 0.0, z + 0.5 + (0.12 if k == 0 else -0.12))
					if wheat:
						v.plant(p, 0.95, 0.75, T.WHEAT)
					else:
						v.plant(p, 0.55, 0.7, T.CARROT)
	for gcell in gate:
		v.set_b(gcell.x, -1, gcell.y, V.PATH)
	fence_rect(x0, z0, x1, z1, GROUND, gate)
	# Gate posts a little taller with lantern caps.
	for gcell in [Vector2i(gate_side, gz - 1), Vector2i(gate_side, gz + 2)]:
		bx(Vector3(gcell.x + 0.36, 1.05, gcell.y + 0.36), Vector3(gcell.x + 0.64, 1.25, gcell.y + 0.64), T.PLANK_DARK)

func _pen() -> void:
	var x0 := 4
	var x1 := 10
	var z0 := -38
	var z1 := -29
	var gate := [Vector2i(x0, -34), Vector2i(x0, -33)]
	for z in range(z0 + 1, z1):
		for x in range(x0 + 1, x1):
			if v._hash3(x, 2, z) % 4 == 0:
				v.set_b(x, -1, z, V.DIRT)
	fence_rect(x0, z0, x1, z1, GROUND, gate)
	pen_rect = Rect2(x0 + 1.4, z0 + 1.4, (x1 - x0) - 1.8, (z1 - z0) - 1.8)
	# Hay bales and a water trough.
	v.set_b(9, 0, -37, V.HAY)
	v.set_b(9, 0, -36, V.HAY)
	v.set_b(9, 1, -37, V.HAY)
	bx(Vector3(8.1, 0.0, -31.0), Vector3(9.9, 0.55, -30.2), T.PLANK_DARK, {"solid": true, "barrier": true})
	bx(Vector3(8.2, 0.5, -30.9), Vector3(9.8, 0.52, -30.3), T.METAL_DARK, {"tint": Color(0.3, 0.55, 0.75), "shade": false})
	critter_spots.append_array([Vector3(6.5, 0, -35.5), Vector3(7.8, 0, -33.0), Vector3(6.2, 0, -31.5), Vector3(8.2, 0, -35.0)])

# ---------------------------------------------------------------- watchtower

func _tower() -> void:
	var x0 := -11
	var z0 := -27
	var x1 := -9
	var z1 := -25
	for c in [Vector2i(x0, z0), Vector2i(x1, z0), Vector2i(x0, z1), Vector2i(x1, z1)]:
		for y in 7:
			v.set_b(c.x, y, c.y, V.LOG)
	# Cross braces on the two outer faces.
	for face_z in [float(z0) - 0.02, float(z1) + 1.02]:
		var br := Basis(Vector3(0, 0, 1), 0.507)
		v.box(Vector3(x0 + 1.5, 2.6, face_z), Vector3(0.16, 4.1, 0.1), T.PLANK_DARK, {"basis": br})
		v.box(Vector3(x0 + 1.5, 2.6, face_z), Vector3(0.16, 4.1, 0.1), T.PLANK_DARK, {"basis": br.inverse()})
	# Platform, railings, roof posts and a stepped roof.
	bx(Vector3(x0 - 0.4, 4.75, z0 - 0.4), Vector3(x1 + 1.4, 5.0, z1 + 1.4), T.PLANK, {"solid": true})
	for e in [[Vector3(x0 - 0.4, 5.0, z0 - 0.4), Vector3(x1 + 1.4, 5.85, z0 - 0.25)], [Vector3(x0 - 0.4, 5.0, z1 + 1.25), Vector3(x1 + 1.4, 5.85, z1 + 1.4)],
			[Vector3(x0 - 0.4, 5.0, z0 - 0.25), Vector3(x0 - 0.25, 5.85, z1 + 1.25)], [Vector3(x1 + 1.25, 5.0, z0 - 0.25), Vector3(x1 + 1.4, 5.85, z1 + 1.25)]]:
		bx(e[0], e[1], T.PLANK_DARK, {"solid": true})
	pyramid_roof(float(x0), float(z0), float(x1 + 1), float(z1 + 1), 7.0, T.ROOF)
	# Ladder up the inner face.
	for k in 9:
		bx(Vector3(x1 + 1.02, 0.35 + k * 0.5, z0 + 0.95), Vector3(x1 + 1.1, 0.42 + k * 0.5, z0 + 2.05), T.PLANK_DARK)
	bx(Vector3(x1 + 1.02, 0.0, z0 + 0.92), Vector3(x1 + 1.12, 4.8, z0 + 1.02), T.PLANK_DARK)
	bx(Vector3(x1 + 1.02, 0.0, z0 + 1.98), Vector3(x1 + 1.12, 4.8, z0 + 2.08), T.PLANK_DARK)
	lantern(Vector3(x0 + 1.5, 7.0, z0 + 1.5), 0.6, false, 1.2, 8.0)
	chip_spots.append(Vector3(x0 + 1.5, 5.35, z0 + 1.5))

# ---------------------------------------------------------------- scatter

func _village_scatter() -> void:
	# Crates and barrels in little clusters, hay by the houses, pumpkins by the plots.
	for c in [Vector3i(-12, 0, 11), Vector3i(-11, 0, 11), Vector3i(-12, 1, 11), Vector3i(4, 0, -9), Vector3i(10, 0, 2), Vector3i(-4, 0, -27), Vector3i(-5, 0, -28)]:
		if v.get_b(c.x, c.y, c.z) == V.AIR:
			v.set_b(c.x, c.y, c.z, V.CRATE)
	for c in [Vector3i(-3, 0, 10), Vector3i(3, 0, -27), Vector3i(4, 0, -28), Vector3i(-12, 0, -17), Vector3i(10, 0, -17)]:
		if v.get_b(c.x, c.y, c.z) == V.AIR:
			v.set_b(c.x, c.y, c.z, V.BARREL)
	for c in [Vector3i(-12, 0, 4), Vector3i(-12, 0, -9), Vector3i(10, 0, -9), Vector3i(10, 0, -8), Vector3i(10, 1, -9)]:
		if v.get_b(c.x, c.y, c.z) == V.AIR:
			v.set_b(c.x, c.y, c.z, V.HAY)
	for p in [Vector3(3.5, 0, 2.4), Vector3(2.6, 0, -2.7), Vector3(-5.2, 0, -8.6)]:
		bx(p + Vector3(-0.3, 0, -0.3), p + Vector3(0.3, 0.5, 0.3), T.WOOL_YELLOW, {"tint": Color(1.1, 0.62, 0.2), "barrier": true})
		bx(p + Vector3(-0.05, 0.5, -0.05), p + Vector3(0.05, 0.64, 0.05), T.PLANK_DARK, {"tint": Color(0.6, 0.9, 0.5)})
	# Grass tufts and flowers on open grass.
	for z in range(-52, 12):
		for x in range(-11, 11):
			if v.get_b(x, -1, z) != V.GRASS or v.get_b(x, 0, z) != V.AIR:
				continue
			var h := v._hash3(x, 11, z) % 100
			if h < 9:
				v.plant(Vector3(x + 0.3 + (h % 5) * 0.1, 0.0, z + 0.5), 0.6 + (h % 3) * 0.12, 0.75, T.TALLGRASS)
			elif h < 11:
				v.plant(Vector3(x + 0.5, 0.0, z + 0.5), 0.55, 0.55, T.FLOWER_Y if h == 9 else T.FLOWER_R)

# ---------------------------------------------------------------- train hull (village level)

func _hull() -> void:
	var zf := 16.0
	var zb := -56.0
	var metal := T.METAL
	var dark := T.METAL_DARK
	var o_half := {"uv_scale": 0.5, "solid": true}
	for s in [-1.0, 1.0]:
		var wx: float = 13.0 * s
		# Wall, chamfer and their ribs.
		bx(Vector3(wx, 0.0, zb), Vector3(wx + 0.4 * s, 7.0, zf), metal, o_half)
		var ch := Basis(Vector3(0, 0, 1), s * 0.823)
		v.box(Vector3(11.72 * s, 8.43, (zf + zb) * 0.5), Vector3(0.35, 3.95, zf - zb), metal, {"basis": ch, "uv_scale": 0.5})
		# Pipes along the chamfer and a cable tray under it.
		for k in 2:
			var px: float = (12.2 - k * 0.45) * s
			var py := 7.35 + k * 0.5
			bx(Vector3(px - 0.12, py - 0.12, zb), Vector3(px + 0.12, py + 0.12, zf), T.IRON, {"tint": Color(0.95, 0.62, 0.42) if k == 0 else Color(1, 1, 1)})
		var zr := zf - 2.0
		var ni := 0
		while zr > zb + 1.0:
			# Rib (wall + chamfer), with a bracket.
			bx(Vector3(wx - 0.3 * s, 0.0, zr - 0.25), Vector3(wx, 7.0, zr + 0.25), dark)
			v.box(Vector3(11.48 * s, 8.18, zr), Vector3(0.3, 3.9, 0.5), dark, {"basis": ch})
			# Neon tube between ribs, alternating teal and magenta.
			if ni % 2 == 0 or ni % 3 == 0:
				var col := Color(0.2, 1.0, 0.95) if ni % 2 == 0 else Color(1.0, 0.3, 0.9)
				var nz := zr - 2.0
				bx(Vector3(wx - 0.12 * s, 6.25, nz - 1.3), Vector3(wx - 0.02 * s, 6.37, nz + 1.3), T.NEON, {"tint": col, "shade": false})
				bx(Vector3(wx - 0.16 * s, 6.18, nz - 1.4), Vector3(wx, 6.44, nz - 1.25), T.IRON)
				bx(Vector3(wx - 0.16 * s, 6.18, nz + 1.25), Vector3(wx, 6.44, nz + 1.4), T.IRON)
			ni += 1
			zr -= 4.0
	# Ceiling with vents, two lattice trusses and cross beams.
	bx(Vector3(-10.2, 9.6, zb), Vector3(10.2, 10.0, zf), dark, {"uv_scale": 0.5, "solid": true})
	var zc := zf - 2.0
	var ci := 0
	while zc > zb + 1.0:
		bx(Vector3(-10.2, 9.1, zc - 0.25), Vector3(10.2, 9.6, zc + 0.25), dark)
		if ci % 2 == 1:
			bx(Vector3(-1.2, 9.5, zc - 2.6), Vector3(1.2, 9.6, zc - 1.4), T.GRATE)
		ci += 1
		zc -= 4.0
	for tx in [-4.5, 4.5]:
		bx(Vector3(tx - 0.16, 9.25, zb), Vector3(tx + 0.16, 9.55, zf), dark)
		bx(Vector3(tx - 0.14, 8.0, zb), Vector3(tx + 0.14, 8.25, zf), dark)
		var zt := zf - 1.0
		var flipb := false
		while zt > zb + 1.0:
			var br := Basis(Vector3(1, 0, 0), 0.866 if flipb else -0.866)
			v.box(Vector3(tx, 8.76, zt - 0.75), Vector3(0.12, 1.97, 0.12), T.IRON, {"basis": br})
			flipb = not flipb
			zt -= 1.5
	# Lanterns hanging from the trusses over the village.
	for p in [Vector2(-4.5, 9.0), Vector2(4.5, 4.0), Vector2(-4.5, -3.0), Vector2(4.5, -12.0), Vector2(-4.5, -18.0), Vector2(4.5, -26.0), Vector2(-4.5, -33.0), Vector2(4.5, -44.0), Vector2(-4.5, -49.0)]:
		lantern(Vector3(p.x, 8.0, p.y), 1.6 + fmod(absf(p.y), 3.0) * 0.4, false, 1.8, 12.0)
	# Bulkheads with sealed hatches at both ends.
	for e in [[zf, -1.0], [zb, 1.0]]:
		var ez: float = e[0]
		var inward: float = e[1]
		bx(Vector3(-13.4, 0.0, ez), Vector3(13.4, 10.0, ez - 0.4 * inward), metal, o_half)
		var fz := ez + 0.02 * inward
		bx(Vector3(-2.4, 0.0, fz), Vector3(-1.9, 4.6, fz + 0.3 * inward), dark)
		bx(Vector3(1.9, 0.0, fz), Vector3(2.4, 4.6, fz + 0.3 * inward), dark)
		bx(Vector3(-2.4, 4.1, fz), Vector3(2.4, 4.6, fz + 0.3 * inward), dark)
		bx(Vector3(-1.9, 0.0, fz), Vector3(-0.03, 4.1, fz + 0.12 * inward), metal)
		bx(Vector3(0.03, 0.0, fz), Vector3(1.9, 4.1, fz + 0.12 * inward), metal)
		for k in 6:
			var hy := 0.25 + k * 0.32
			bx(Vector3(-1.85, hy, fz + 0.12 * inward), Vector3(1.85, hy + 0.14, fz + 0.15 * inward), T.WOOL_YELLOW if k % 2 == 0 else T.IRON)
		var red := Color(1.0, 0.15, 0.1)
		bx(Vector3(-2.15, 3.6, fz + 0.3 * inward), Vector3(-2.0, 3.9, fz + 0.36 * inward), T.NEON, {"tint": red, "shade": false})
		bx(Vector3(2.0, 3.6, fz + 0.3 * inward), Vector3(2.15, 3.9, fz + 0.36 * inward), T.NEON, {"tint": red, "shade": false})
	# Fill lights for the open village floor (no shadows) and a couple along the banks.
	for p in [Vector3(0, 7.5, 8), Vector3(0, 7.5, -8), Vector3(0, 7.5, -24), Vector3(0, 7.5, -40)]:
		light(p, Color(0.75, 0.82, 1.0), 0.9, 20.0, false)
