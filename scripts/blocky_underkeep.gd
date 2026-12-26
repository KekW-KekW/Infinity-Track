extends RefCounted
## Blocky Car (blocky_car_1) lower level: the Underkeep, carved out of the stone under the village (floor y -9, ceiling y -2).
## From the far end, where the breach stair lands, toward the entry end:
##   landing hall (z -55..-41): the stair wedge in the middle, barred cells along both walls;
##   chasm (z -38..-32): four metres deep, a railed bridge on the west lane, a bare plank on the east, climb-out stairs at the walls;
##   library (west) and store room (east) (z -32..-25) either side of a pillared corridor;
##   portal hall (z -24..4): stepped altar with the rune gate (the EXIT), four pylons, raised ledges with merlons along both walls
##   and barred cells under them;
##   cell block (z 5..14) behind a wall with one wide doorway.
## Everything is written into the layout's voxel grid (L.v) or added as detail boxes; lights go through L.light() / L.torch().

const V := preload("res://scripts/blocky_voxels.gd")
const T := preload("res://scripts/blocky_textures.gd")

const FY := -9.0          # floor top
const AIR_Y0 := -9        # first air cell
const AIR_Y1 := -3        # last air cell
const ALTAR_Z := -10.0
const GATE_CY := -5.0     # gate centre height

static func build(L) -> void:
	var v: V = L.v
	# Main hall volume.
	v.fill(-12, AIR_Y0, -55, 11, AIR_Y1, 14, V.AIR)
	_dress_shell(L)
	_landing(L)
	_chasm(L)
	_rooms(L)
	_portal_hall(L)
	_cell_block(L)
	_ceiling(L)

static func _h(v: V, x: int, y: int, z: int) -> int:
	return v._hash3(x, y, z)

## Walls in brick (some mossy, some cracked), floor in brick with cobble runs and gravel patches.
static func _dress_shell(L) -> void:
	var v: V = L.v
	for z in range(-56, 16):
		for x in range(-13, 13):
			# floor
			var h := _h(v, x, 1, z) % 100
			var fb := V.BRICK
			if h < 14:
				fb = V.MOSSY
			elif h < 22:
				fb = V.CRACKED
			elif h < 28:
				fb = V.GRAVEL
			if absi(x) <= 1 or (x >= -2 and x <= 1 and (z > -24 and z < 4)):
				fb = V.COBBLE if h % 3 != 0 else V.BRICK
			if v.get_b(x, -10, z) == V.STONE:
				v.set_b(x, -10, z, fb)
			# walls
			for y in range(AIR_Y0, AIR_Y1 + 1):
				if x == -13 or x == 12 or z == -56 or z == 15:
					var hw := _h(v, x, y, z) % 100
					var wb := V.BRICK
					if hw < 22:
						wb = V.MOSSY
					elif hw < 34:
						wb = V.CRACKED
					if y == AIR_Y0 and hw % 2 == 0:
						wb = V.MOSSY
					v.set_b(x, y, z, wb)
	# Neon trim and pipes along the top of both long walls (the train runs through down here too).
	for s in [-1.0, 1.0]:
		var wx: float = 12.0 * s
		var zc := 12.0
		var i := 0
		while zc > -54.0:
			var col := Color(0.2, 1.0, 0.95) if s < 0.0 else Color(1.0, 0.3, 0.9)
			L.bx(Vector3(wx - 0.1 * s, -2.55, zc - 1.6), Vector3(wx, -2.45, zc + 1.6), T.NEON, {"tint": col, "shade": false})
			L.bx(Vector3(wx - 0.14 * s, -2.62, zc - 1.7), Vector3(wx, -2.38, zc - 1.55), T.IRON)
			L.bx(Vector3(wx - 0.14 * s, -2.62, zc + 1.55), Vector3(wx, -2.38, zc + 1.7), T.IRON)
			i += 1
			zc -= 4.5
		L.bx(Vector3(wx - 0.55 * s - 0.14, -2.45, -55.0), Vector3(wx - 0.55 * s + 0.14, -2.17, 14.0), T.IRON, {"tint": Color(0.95, 0.62, 0.42)})

# ---------------------------------------------------------------- landing hall

static func _landing(L) -> void:
	var v: V = L.v
	for s in [-1, 1]:
		# Cell blocks against both walls: solid brick, two barred cells each.
		var xa := -12 if s < 0 else 9
		var xb := -9 if s < 0 else 11
		var front := -9 if s < 0 else 8
		v.fill(mini(xa, front), AIR_Y0, -51, maxi(xb, front), AIR_Y1, -43, V.BRICK)
		for zr in [[-50, -48], [-46, -44]]:
			var z0: int = zr[0]
			var z1: int = zr[1]
			var inner_a := -12 if s < 0 else 9
			var inner_b := -10 if s < 0 else 11
			v.fill(inner_a, AIR_Y0, z0, inner_b, -7, z1, V.AIR)
			v.fill(front, AIR_Y0, z0, front, -7, z1, V.AIR)
			_bars_x(L, front + 0.5, float(z0), float(z1 + 1), FY, FY + 3.0)
			# hay, a hanging chain and a bucket
			var hx := -12 if s < 0 else 11
			v.set_b(hx, AIR_Y0, z0, V.HAY)
			var cx := -12.6 if s < 0 else 11.6
			for k in 5:
				L.bx(Vector3(cx - 0.04, -6.6 - k * 0.2, z1 + 0.45), Vector3(cx + 0.04, -6.45 - k * 0.2, z1 + 0.55), T.IRON)
			L.bx(Vector3(cx - 0.18, -7.75, z1 + 0.3), Vector3(cx + 0.18, -7.6, z1 + 0.7), T.IRON)
			L.bx(Vector3((inner_a + inner_b + 1) * 0.5 - 0.2, FY, z0 + 1.6), Vector3((inner_a + inner_b + 1) * 0.5 + 0.2, FY + 0.35, z0 + 2.0), T.PLANK_DARK)
		# mossy and cracked accents on the block faces
		for z in range(-51, -42):
			for y in range(AIR_Y0, AIR_Y1 + 1):
				if v.get_b(front, y, z) == V.BRICK and _h(v, front, y, z) % 4 == 0:
					v.set_b(front, y, z, V.MOSSY if _h(v, front, y, z) % 8 == 0 else V.CRACKED)
		var out := Vector3(1 if s < 0 else -1, 0, 0)
		var fx := float(front + 1) if s < 0 else float(front)
		L.torch(Vector3(fx, FY + 2.6, -46.5), out, true)
		L.torch(Vector3(fx, FY + 2.6, -42.5), out, true)
	# Scattered fallen blocks and bones on the landing floor.
	for p in [Vector3(-6.5, FY, -54.0), Vector3(6.0, FY, -53.5), Vector3(-7.4, FY, -44.0)]:
		L.bx(p, p + Vector3(0.8, 0.8, 0.8), T.CRACKED_BRICK, {"solid": true, "barrier": true})
		L.bx(p + Vector3(0.9, 0, 0.1), p + Vector3(1.3, 0.4, 0.5), T.STONE_BRICK, {"barrier": true})
	_bones(L, Vector3(7.0, FY, -48.5))
	_bones(L, Vector3(-6.0, FY, -50.5))
	L.lantern(Vector3(-6.5, -2.0, -48.0), 1.2, true, 1.2, 9.0)
	L.lantern(Vector3(6.5, -2.0, -48.0), 1.2, true, 1.2, 9.0)

## Vertical iron bars across x = x, from z0 to z1, y0..y1, with two flat bands. The cells behind become barriers.
static func _bars_x(L, x: float, z0: float, z1: float, y0: float, y1: float) -> void:
	var n := int((z1 - z0) / 0.3)
	for k in n + 1:
		var z := z0 + 0.15 + k * ((z1 - z0 - 0.3) / maxf(n, 1))
		L.bx(Vector3(x - 0.045, y0, z - 0.045), Vector3(x + 0.045, y1, z + 0.045), T.IRON, {"solid": true})
	for by in [y0 + 0.35, y1 - 0.3]:
		L.bx(Vector3(x - 0.06, by, z0), Vector3(x + 0.06, by + 0.1, z1), T.IRON, {"solid": true})
	for z in range(floori(z0), floori(z1 - 0.01) + 1):
		for y in range(floori(y0), floori(y1 - 0.01) + 1):
			if L.v.get_b(floori(x), y, z) == V.AIR:
				L.v.set_b(floori(x), y, z, V.BARRIER)

static func _bars_z(L, z: float, x0: float, x1: float, y0: float, y1: float) -> void:
	var n := int((x1 - x0) / 0.3)
	for k in n + 1:
		var x := x0 + 0.15 + k * ((x1 - x0 - 0.3) / maxf(n, 1))
		L.bx(Vector3(x - 0.045, y0, z - 0.045), Vector3(x + 0.045, y1, z + 0.045), T.IRON, {"solid": true})
	for by in [y0 + 0.35, y1 - 0.3]:
		L.bx(Vector3(x0, by, z - 0.06), Vector3(x1, by + 0.1, z + 0.06), T.IRON, {"solid": true})
	for x in range(floori(x0), floori(x1 - 0.01) + 1):
		for y in range(floori(y0), floori(y1 - 0.01) + 1):
			if L.v.get_b(x, y, floori(z)) == V.AIR:
				L.v.set_b(x, y, floori(z), V.BARRIER)

static func _bones(L, p: Vector3) -> void:
	L.bx(p + Vector3(-0.35, 0.0, -0.04), p + Vector3(0.35, 0.07, 0.04), T.BONE)
	L.bx(p + Vector3(-0.42, 0.0, -0.08), p + Vector3(-0.32, 0.09, 0.08), T.BONE)
	L.bx(p + Vector3(0.32, 0.0, -0.08), p + Vector3(0.42, 0.09, 0.08), T.BONE)
	L.bx(p + Vector3(-0.1, 0.0, 0.2), p + Vector3(0.12, 0.2, 0.42), T.BONE)
	L.bx(p + Vector3(-0.05, 0.06, 0.42), p + Vector3(0.07, 0.12, 0.47), T.IRON, {"tint": Color(0.25, 0.25, 0.25)})

# ---------------------------------------------------------------- chasm

static func _chasm(L) -> void:
	var v: V = L.v
	v.fill(-12, -13, -38, 11, -10, -33, V.AIR)
	for z in range(-38, -32):
		for x in range(-12, 12):
			var h := _h(v, x, 4, z) % 10
			v.set_b(x, -14, z, V.GRAVEL if h < 4 else (V.COBBLE if h < 7 else V.STONE))
	# Raw stone in the chasm walls.
	for x in range(-12, 12):
		for y in range(-13, -9):
			for z in [-39, -32]:
				var hh := _h(v, x, y, z) % 5
				v.set_b(x, y, z, V.STONE if hh < 2 else (V.COBBLE if hh < 4 else V.CRACKED))
	# West bridge with rails; east lane a bare double plank.
	L.bx(Vector3(-10.0, FY - 0.3, -38.7), Vector3(-6.0, FY, -31.3), T.PLANK, {"solid": true, "walk": true})
	for sx in [-9.85, -6.15]:
		L.bx(Vector3(sx - 0.2, FY - 0.7, -38.9), Vector3(sx + 0.2, FY - 0.3, -31.1), T.LOG_SIDE)
		for pz in [-38.5, -35.0, -31.5]:
			L.bx(Vector3(sx - 0.09, FY, pz - 0.09), Vector3(sx + 0.09, FY + 1.05, pz + 0.09), T.PLANK_DARK, {"solid": true})
		L.bx(Vector3(sx - 0.05, FY + 0.88, -38.5), Vector3(sx + 0.05, FY + 0.98, -31.5), T.PLANK_DARK, {"solid": true})
	L.bx(Vector3(6.4, FY - 0.2, -38.6), Vector3(7.2, FY, -31.4), T.PLANK_DARK, {"solid": true, "walk": true})
	L.bx(Vector3(7.25, FY - 0.2, -38.6), Vector3(8.0, FY, -31.4), T.PLANK, {"solid": true, "walk": true})
	# Climb-out stairs at both walls.
	L.v.stairs(1, -38.0, -32.0, -12.0, -10.0, -13.0, FY, 0.5, [T.STONE_BRICK, T.COBBLE, T.COBBLE], -13.0)
	L.v.stairs(1, -32.0, -38.0, 10.0, 12.0, -13.0, FY, 0.5, [T.STONE_BRICK, T.COBBLE, T.COBBLE], -13.0)
	# Rubble, bones and a cold light down below.
	for p in [Vector3(-3.0, -13.0, -36.2), Vector3(1.5, -13.0, -34.5), Vector3(4.2, -13.0, -37.0)]:
		L.bx(p, p + Vector3(1.0, 0.8, 0.9), T.COBBLE, {"solid": true})
		L.bx(p + Vector3(1.0, 0, 0.2), p + Vector3(1.5, 0.45, 0.65), T.STONE)
	_bones(L, Vector3(-1.0, -13.0, -34.0))
	_bones(L, Vector3(3.0, -13.0, -36.0))
	L.light(Vector3(0.0, -11.5, -35.0), Color(0.45, 0.7, 1.0), 0.9, 9.0, true)
	# A low brick parapet where the corridor meets the chasm edge.
	L.bx(Vector3(-4.0, FY, -32.0), Vector3(4.0, FY + 0.9, -31.6), [T.SMOOTH_STONE, T.STONE_BRICK, T.STONE_BRICK], {"solid": true})
	for seg in [[-6.0, -4.0], [4.0, 6.4], [8.0, 10.0]]:
		L.bx(Vector3(seg[0], FY, -32.0), Vector3(seg[1], FY + 0.9, -31.6), [T.SMOOTH_STONE, T.STONE_BRICK, T.STONE_BRICK], {"solid": true})
	for seg2 in [[-6.0, 6.4], [8.0, 10.0]]:
		L.bx(Vector3(seg2[0], FY, -38.4), Vector3(seg2[1], FY + 0.9, -38.0), [T.SMOOTH_STONE, T.STONE_BRICK, T.STONE_BRICK], {"solid": true})

# ---------------------------------------------------------------- library / store / corridor

static func _rooms(L) -> void:
	var v: V = L.v
	# Partition walls between the corridor and the rooms, doorways at z -30..-29.
	for x in [-5, 4]:
		for z in range(-32, -25):
			for y in range(AIR_Y0, AIR_Y1 + 1):
				var door := (z == -30 or z == -29) and y <= -7
				if not door:
					v.set_b(x, y, z, V.BRICK if _h(v, x, y, z) % 5 != 0 else V.MOSSY)
	# Back wall toward the portal hall: openings for the corridor and a door into each room.
	for x in range(-12, 12):
		for y in range(AIR_Y0, AIR_Y1 + 1):
			var opening := (x >= -4 and x <= 3 and y <= -5) or ((x == -9 or x == -8 or x == 6 or x == 7) and y <= -7)
			if not opening:
				v.set_b(x, y, -25, V.BRICK if _h(v, x, y, -25) % 6 != 0 else V.CRACKED)
	# Library: shelves against the back wall and the outer wall, one free-standing case, a reading table.
	for x in range(-12, -5):
		if x == -9 or x == -8:
			continue
		for y in range(AIR_Y0, -6):
			v.set_b(x, y, -26, V.BOOKSHELF)
	for z in range(-30, -26):
		for y in range(AIR_Y0, -6):
			v.set_b(-12, y, z, V.BOOKSHELF)
	for x in range(-10, -7):
		for y in range(AIR_Y0, -7):
			v.set_b(x, y, -29, V.BOOKSHELF)
	var tb := Vector3(-6.6, FY, -28.0)
	L.bx(tb + Vector3(-0.7, 0.78, -0.45), tb + Vector3(0.7, 0.9, 0.45), T.PLANK, {"solid": true, "barrier": true})
	for c in [Vector2(-0.6, -0.35), Vector2(0.6, -0.35), Vector2(-0.6, 0.35), Vector2(0.6, 0.35)]:
		L.bx(tb + Vector3(c.x - 0.06, 0.0, c.y - 0.06), tb + Vector3(c.x + 0.06, 0.78, c.y + 0.06), T.PLANK_DARK)
	L.bx(tb + Vector3(-0.3, 0.9, -0.2), tb + Vector3(0.05, 0.93, 0.1), T.WOOL_WHITE)
	L.bx(tb + Vector3(0.05, 0.9, -0.2), tb + Vector3(0.36, 0.93, 0.1), T.WOOL_WHITE, {"tint": Color(0.95, 0.92, 0.85)})
	L.bx(tb + Vector3(0.1, 0.9, 0.18), tb + Vector3(0.45, 0.98, 0.38), T.WOOL_RED, {"tint": Color(0.7, 0.4, 0.35)})
	L.bx(tb + Vector3(-0.55, 0.9, 0.15), tb + Vector3(-0.45, 1.08, 0.25), T.WOOL_WHITE)
	L.bx(tb + Vector3(-0.53, 1.08, 0.17), tb + Vector3(-0.47, 1.15, 0.23), T.FLAME, {"shade": false})
	L.light(tb + Vector3(-0.5, 1.5, 0.2), Color(1.0, 0.7, 0.4), 0.9, 6.0, true)
	L.torch(Vector3(-5.0, FY + 2.6, -27.5), Vector3(-1, 0, 0), true)
	# Store room: crate stacks, barrels, sacks and two banded chests.
	for c in [Vector3i(11, -9, -31), Vector3i(10, -9, -31), Vector3i(11, -8, -31), Vector3i(11, -9, -30), Vector3i(5, -9, -27), Vector3i(5, -9, -26), Vector3i(5, -8, -26), Vector3i(9, -9, -26)]:
		v.set_b(c.x, c.y, c.z, V.CRATE)
	for c in [Vector3i(11, -9, -28), Vector3i(11, -9, -27), Vector3i(10, -9, -26)]:
		v.set_b(c.x, c.y, c.z, V.BARREL)
	_chest(L, Vector3(8.0, FY, -29.5), 0.0)
	_chest(L, Vector3(-10.7, FY, -31.0), PI * 0.5)
	for p in [Vector3(7.2, FY, -27.0), Vector3(7.8, FY, -26.6)]:
		L.bx(p, p + Vector3(0.5, 0.55, 0.45), T.WOOL_WHITE, {"tint": Color(0.78, 0.68, 0.5), "barrier": true})
	L.torch(Vector3(5.0, FY + 2.6, -27.5), Vector3(1, 0, 0), true)
	# Corridor pillars and torches.
	for x in [-3.0, 2.0]:
		for z in [-31.0, -27.0]:
			v.fill(int(x), AIR_Y0, int(z), int(x) + 1, AIR_Y1, int(z), V.CHISELED)
	L.torch(Vector3(-2.0, FY + 2.6, -27.0 + 0.5), Vector3(1, 0, 0), true)
	L.torch(Vector3(2.0, FY + 2.6, -27.0 + 0.5), Vector3(-1, 0, 0), true)

## A banded chest (decor), yaw 0 = lid hinge along x.
static func _chest(L, p: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	L.v.box(p + b * Vector3(0, 0.3, 0), Vector3(0.9, 0.6, 0.6), T.PLANK_DARK, {"basis": b, "solid": true, "barrier": true})
	L.v.box(p + b * Vector3(0, 0.66, 0), Vector3(0.92, 0.14, 0.62), T.PLANK, {"basis": b})
	L.v.box(p + b * Vector3(-0.3, 0.38, 0), Vector3(0.08, 0.66, 0.64), T.IRON, {"basis": b})
	L.v.box(p + b * Vector3(0.3, 0.38, 0), Vector3(0.08, 0.66, 0.64), T.IRON, {"basis": b})
	L.v.box(p + b * Vector3(0, 0.52, 0.31), Vector3(0.14, 0.18, 0.04), T.GOLD, {"basis": b})

# ---------------------------------------------------------------- portal hall

static func _portal_hall(L) -> void:
	var v: V = L.v
	var stone := [T.SMOOTH_STONE, T.STONE_BRICK, T.STONE_BRICK]
	var trim := [T.CHISELED, T.CHISELED, T.STONE_BRICK]
	var tiers := [[6.5, -16.5, -3.5, FY + 0.5, stone], [4.5, -14.5, -5.5, FY + 1.0, trim], [2.5, -12.5, -7.5, FY + 1.5, [T.BASALT, T.STONE_BRICK, T.STONE_BRICK]]]
	var prev_top := FY
	for t in tiers:
		var hw: float = t[0]
		var za: float = t[1]
		var zb: float = t[2]
		var top: float = t[3]
		L.bx(Vector3(-hw, FY, za), Vector3(hw, top, zb), t[4], {"solid": true, "walk": true})
		# A short flight centred on each side.
		L.v.stairs(1, za - 1.0, za, -1.5, 1.5, prev_top, top, 0.25, stone, FY)
		L.v.stairs(1, zb + 1.0, zb, -1.5, 1.5, prev_top, top, 0.25, stone, FY)
		var zm := (za + zb) * 0.5
		L.v.stairs(0, -hw - 1.0, -hw, zm - 1.5, zm + 1.5, prev_top, top, 0.25, stone, FY)
		L.v.stairs(0, hw + 1.0, hw, zm - 1.5, zm + 1.5, prev_top, top, 0.25, stone, FY)
		prev_top = top
	_gate(L)
	# Four pylons on the middle tier.
	for cx in [-3.6, 3.6]:
		for cz in [ALTAR_Z - 3.6, ALTAR_Z + 3.6]:
			var base := Vector3(cx, FY + 1.0, cz)
			L.bx(base + Vector3(-0.5, 0, -0.5), base + Vector3(0.5, 0.35, 0.5), T.CHISELED, {"solid": true})
			L.bx(base + Vector3(-0.38, 0.35, -0.38), base + Vector3(0.38, 2.2, 0.38), T.BASALT, {"solid": true})
			L.bx(base + Vector3(-0.41, 1.1, -0.41), base + Vector3(0.41, 1.45, 0.41), T.RUNE, {"fit": true})
			L.bx(base + Vector3(-0.46, 2.2, -0.46), base + Vector3(0.46, 2.38, 0.46), T.CHISELED)
			L.pylon_spots.append(base + Vector3(0, 2.38, 0))
	# Raised ledges with merlons along both walls, barred cells underneath, stairs down at the entry end.
	for s in [-1, 1]:
		var xa := -12 if s < 0 else 9
		var xb := -10 if s < 0 else 11
		var inner := -10 if s < 0 else 9
		v.fill(xa, AIR_Y0, -22, xb, -7, -6, V.BRICK)
		for z in range(-22, -5):
			for x in range(xa, xb + 1):
				if _h(v, x, -7, z) % 5 == 0:
					v.set_b(x, -7, z, V.MOSSY)
			if z % 2 == 0:
				v.set_b(inner, -6, z, V.BRICK if _h(v, inner, -6, z) % 3 != 0 else V.MOSSY)
		for zr in [[-20, -18], [-15, -13], [-10, -8]]:
			var z0: int = zr[0]
			var z1: int = zr[1]
			v.fill(xa, AIR_Y0, z0, xb, -8, z1, V.AIR)
			var bar_x := float(inner) + (0.5 if s < 0 else 0.5)
			_bars_x(L, bar_x, float(z0), float(z1 + 1), FY, FY + 2.0)
			v.set_b(-12 if s < 0 else 11, AIR_Y0, z1, V.HAY)
		var wx0 := -12.0 if s < 0 else 9.0
		var wx1 := -9.0 if s < 0 else 12.0
		L.v.stairs(1, -5.0, 1.0, wx0, wx1, -6.0, FY, 0.5, stone, FY, {}, true)
		# Wall torches above the ledge.
		var wall := -12.0 if s < 0 else 12.0
		for z in [-19.0, -12.0]:
			L.torch(Vector3(wall, -4.4, z), Vector3(1 if s < 0 else -1, 0, 0), true)
		# Standing torches on two merlons.
		L.torch(Vector3(float(inner) + 0.5, -5.0, -16.5 + 0.0), Vector3.ZERO, true)
	# Pillars.
	for px in [-7, 5]:
		for pz in [-22, 0]:
			v.fill(px, AIR_Y0, pz, px + 1, AIR_Y1, pz + 1, V.BRICK)
			for y in [AIR_Y0, AIR_Y1]:
				for xx in [px, px + 1]:
					for zz in [pz, pz + 1]:
						v.set_b(xx, y, zz, V.CHISELED)
			L.torch(Vector3(px + 1.0, FY + 2.7, pz + 2.0), Vector3(0, 0, 1), true)
	# Chests and clutter around the hall.
	_chest(L, Vector3(-7.5, FY, -3.0), 0.3)
	_chest(L, Vector3(7.0, FY, 2.2), -0.2)
	v.set_b(-12, AIR_Y0, 2, V.CRATE)
	v.set_b(-11, AIR_Y0, 2, V.BARREL)
	v.set_b(11, AIR_Y0, -24, V.CRATE)
	_bones(L, Vector3(5.5, FY, -20.0))
	_bones(L, Vector3(-4.5, FY, 1.5))

## The rune gate: an octagonal ring of 0.5 m basalt blocks standing on the altar top, open to the floor so you can walk
## through; the blocks lining the opening carry glowing runes. The car adds the void surface, light and particles.
static func _gate(L) -> void:
	var top := FY + 1.5
	L.portal_center = Vector3(0.0, top + 2.25, ALTAR_Z)
	for gy in 10:
		for gx in range(-5, 5):
			var x := gx * 0.5 + 0.25
			var y := top + gy * 0.5 + 0.25
			var h := y - (top + 2.5)
			var outer := absf(x) <= 2.5 and absf(h) <= 2.5 and absf(x) + absf(h) <= 3.9
			var inner := absf(x) < 1.5 and h < 2.0 and absf(x) + maxf(h, 0.0) <= 2.9
			if not outer or inner:
				continue
			# Blocks next to the opening glow; the rest is plain basalt.
			var edge := false
			for d in [Vector2(0.5, 0), Vector2(-0.5, 0), Vector2(0, 0.5), Vector2(0, -0.5)]:
				var xx: float = x + d.x
				var hh: float = h + d.y
				if absf(xx) < 1.5 and hh < 2.0 and absf(xx) + maxf(hh, 0.0) <= 2.9:
					edge = true
			if edge:
				L.bx(Vector3(x - 0.25, y - 0.25, ALTAR_Z - 0.36), Vector3(x + 0.25, y + 0.25, ALTAR_Z + 0.36), [T.BASALT, T.RUNE, T.BASALT, T.BASALT, T.RUNE, T.RUNE], {"fit": true, "solid": true})
			else:
				L.bx(Vector3(x - 0.25, y - 0.25, ALTAR_Z - 0.32), Vector3(x + 0.25, y + 0.25, ALTAR_Z + 0.32), T.BASALT, {"solid": true})
	# Capstone plinth for the crystal.
	L.bx(Vector3(-0.4, top + 5.0, ALTAR_Z - 0.4), Vector3(0.4, top + 5.25, ALTAR_Z + 0.4), T.CHISELED)

# ---------------------------------------------------------------- cell block

static func _cell_block(L) -> void:
	var v: V = L.v
	# Wall between the portal hall and the cell block, one wide doorway.
	for x in range(-12, 12):
		for y in range(AIR_Y0, AIR_Y1 + 1):
			if x >= -2 and x <= 1 and y <= -6:
				continue
			v.set_b(x, y, 4, V.BRICK if _h(v, x, y, 4) % 5 != 0 else V.MOSSY)
	# Cells: solid brick both sides of the aisle, carved into three cells each, barred toward the aisle.
	for s in [-1, 1]:
		var xa := -12 if s < 0 else 3
		var xb := -4 if s < 0 else 11
		var front := -3 if s < 0 else 2
		v.fill(mini(xa, front), AIR_Y0, 5, maxi(xb, front), AIR_Y1, 14, V.BRICK)
		var ci := 0
		for zr in [[5, 7], [9, 10], [12, 14]]:
			var z0: int = zr[0]
			var z1: int = zr[1]
			v.fill(xa, AIR_Y0, z0, xb, -7, z1, V.AIR)
			v.fill(front, AIR_Y0, z0, front, -7, z1, V.AIR)
			var broken: bool = (s < 0 and ci == 1) or (s > 0 and ci == 2)
			var bx_x := float(front) + 0.5
			if broken:
				# Bars torn out: stumps and rubble.
				L.bx(Vector3(bx_x - 0.05, FY, z0 + 0.1), Vector3(bx_x + 0.05, FY + 0.5, z0 + 0.2), T.IRON)
				L.bx(Vector3(bx_x - 0.05, FY + 2.6, z1 + 0.7), Vector3(bx_x + 0.05, FY + 3.0, z1 + 0.8), T.IRON)
				L.bx(Vector3(bx_x - 0.6, FY, z0 + 0.6), Vector3(bx_x + 0.1, FY + 0.4, z0 + 1.2), T.CRACKED_BRICK)
				_chest(L, Vector3((xa + xb + 1) * 0.5, FY, (z0 + z1 + 1) * 0.5), PI * 0.5)
			else:
				_bars_x(L, bx_x, float(z0), float(z1 + 1), FY, FY + 3.0)
				v.set_b(xa if s < 0 else xb, AIR_Y0, z0, V.HAY)
				_bones(L, Vector3((xa + xb + 1) * 0.5, FY, z1 + 0.3))
			ci += 1
		var out := Vector3(1 if s < 0 else -1, 0, 0)
		var fx := float(front + 1) if s < 0 else float(front)
		L.torch(Vector3(fx, FY + 2.7, 8.5), out, true)
		L.torch(Vector3(fx, FY + 2.7, 11.5), out, true)
	L.lantern(Vector3(-0.5, -2.0, 9.5), 1.0, true, 1.1, 8.0)

# ---------------------------------------------------------------- ceiling

static func _ceiling(L) -> void:
	# Stone arches across the halls (skipping the breach and the gate) and hanging lanterns.
	for z in [-22.0, -3.0, -45.0]:
		var x_ranges := [[-12.0, 12.0]]
		if z == -45.0:
			x_ranges = [[-12.0, -4.0], [4.0, 12.0]]
		for xr in x_ranges:
			L.bx(Vector3(xr[0], -2.9, z - 0.35), Vector3(xr[1], -2.0, z + 0.35), T.STONE_BRICK)
			for xe in [xr[0], xr[1]]:
				if absf(xe) > 11.9:
					var sx := 1.0 if xe < 0 else -1.0
					L.bx(Vector3(xe, -4.6, z - 0.4), Vector3(xe + sx * 0.6, -2.9, z + 0.4), T.CHISELED)
	L.lantern(Vector3(0.0, -2.0, -28.5), 1.1, true, 1.3, 9.0)
	L.lantern(Vector3(-8.0, -2.0, -28.5), 1.1, true, 1.0, 7.0)
	L.lantern(Vector3(8.0, -2.0, -28.5), 1.1, true, 1.0, 7.0)
	L.lantern(Vector3(-6.0, -2.0, -11.0), 1.0, true, 1.0, 9.0)
	L.lantern(Vector3(6.0, -2.0, -11.0), 1.0, true, 1.0, 9.0)
