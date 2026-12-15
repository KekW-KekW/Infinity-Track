extends RefCounted
## Floorplan and retro geometry of the Doom Car (doom_car_1). An original map laid out after the user's top-down plan picture:
## a rusted industrial base with a reactor hall (entrance), a hub, a control room, an airlock into the gem wing, a lava channel,
## a ritual chamber inside a lava moat and an outer service corridor loop.
##
## The plan is a grid of 2 m cells (ROWS). Every open cell gets a floor, a ceiling at its room's height and a wall wherever it
## meets a solid cell; diagonal cells make the bevelled octagon corners. All of it is one batched mesh with flat, unlit pixel
## textures (doom_sprites.gd) and per-corner "sector light" baked into vertex colours, plus real collision: one box per run of
## wall cells, a prism per diagonal corner, a floor slab and a ceiling slab.
##
## Cell characters:
##   #  solid wall            R  reactor column (solid, glowing core texture)
##   .  floor plate           ,  floor grate          =  hazard-stripe floor (doorways)
##   ~  lava (hurts)          b  grate bridge over lava (safe)
##   r  ritual stone          G  gem room inlay floor
##   1 2 3 4  bevelled corner, solid on the NW / NE / SW / SE side
##   T  briefing table (open floor with a low solid block on it)
## Positions used by the car are "cell coordinates": Vector2(column, row) of a cell centre; fractions are allowed.

const Sprites := preload("res://scripts/doom_sprites.gd")

const CELL := 2.0
const W := 39
const H := 53
const ORIGIN := Vector3(-39.0, 0.0, -53.0)
## Height of the lower wall band (feature texture); the upper band tiles above it.
const LOWER_H := 2.0
const COLLIDER_H := 9.0

const ROWS: PackedStringArray = [
	"#######################################",
	"#############==########################",
	"#############==########################",
	"###########..,,..######################",
	"###########..,,..######################",
	"###########..,,..######################",
	"###########..,,..#GG#####,,,,,,,,,,,,2#",
	"###########..,,..=GG#####,,,,,,,,,,,,,#",
	"###########..,,..#GG################,,#",
	"###########.#,,#####################,,#",
	"###########.....~###################,,#",
	"###########.....~1,,2#.........2####,,#",
	"###########.....b,,,,=..........####,,#",
	"###########.....~3,,4#======....####,,#",
	"###########.....~#####~~~~~.=...####,,#",
	"######################..~~~~=...####,,#",
	"######################....~~=...,,,,,,#",
	"##############1.............=...,,,,,,#",
	"##############..................####,,#",
	"###..==..#####..######3........4####,,#",
	"###......#####..####################,,#",
	"####,,,,######,,####################,,#",
	"####,,,,###..#,,####################,,#",
	"####,,,,###..#..####################,,#",
	"#1.....,,.2..#..#####1~~2###########,,#",
	"#......,,..#=======##~bb~###########,,#",
	"#..RR..,,..##......##~bb~###########,,#",
	"#..RR..,,..##......##3b~4###########,,#",
	"#......,,..##......###b~############,,#",
	"#,,,,,,,,,,==..TT..###b~############,,#",
	"#,,,,,,,,,,==..TT..bbbbb############,,#",
	"#......,,..##......~~~~~############,,#",
	"#..RR..,,..##......#################,,#",
	"#..RR..,,..##......=,,,,,,,,,,,,,,,,,,#",
	"#......,,..##3....4#,,,,,,,,,,,,,,,,,4#",
	"#3.....,,.4####==######################",
	"###############==######################",
	"###########1rrrrr2#####################",
	"#####.~~,#1rrrrrrr2#,~~.###############",
	"#####.~~,#rrrrrrrrr#,~~.###############",
	"#####.bb,#rrrrrrrrr#,~~.###############",
	"#####.~~,=rrrrrrrrr=,~~.###############",
	"#####.~~,#rrrrrrrrr#,~~.###############",
	"#####.~~,#rrrrrrrrr#,~~.###############",
	"#####.~~,#3rrrrrrr4#,bb.###############",
	"#####.~~,##3rrrrr4##,~~.###############",
	"#####.~~,###########,~~.###############",
	"#####.~~,,,,,,,,,,,,,~~.###############",
	"#####.~~~~~~~~b~~~~~~~~.###############",
	"#####.~~~~~~~~b~~~~~~~~.###############",
	"#####3.................4###############",
	"######3...............4################",
	"#######################################",
]

## Rooms: [x0, y0, x1, y1, ceiling height, light colour, lower wall texture, upper wall texture, ceiling light fixtures].
## The first rectangle containing a cell wins, so the specific rooms come before the big ones.
const ROOMS := [
	[17, 6, 19, 8, 4.0, Color(0.55, 0.95, 0.65), "wall_tech", "wall_tech", false],        # gem room
	[17, 11, 21, 13, 3.4, Color(0.6, 0.72, 0.95), "wall_hazard", "wall_rust", true],      # airlock
	[13, 1, 14, 2, 3.2, Color(0.7, 0.62, 0.5), "wall_hazard", "wall_rust", false],        # gem wing alcove
	[11, 1, 16, 14, 5.0, Color(0.78, 0.72, 0.66), "wall_rust", "wall_rust", true],        # gem wing
	[3, 19, 8, 23, 4.0, Color(0.95, 0.85, 0.7), "wall_hazard", "wall_rust", true],        # entrance alcove
	[1, 24, 10, 35, 7.0, Color(0.95, 0.78, 0.6), "wall_tech", "wall_rust", true],         # reactor hall
	[11, 29, 12, 30, 3.2, Color(0.8, 0.7, 0.55), "wall_hazard", "wall_hazard", false],    # reactor door
	[11, 22, 12, 25, 3.4, Color(0.55, 0.5, 0.48), "wall_rust", "wall_rust", false],       # storage nook
	[13, 25, 18, 34, 5.0, Color(0.9, 0.88, 0.85), "wall_tech", "wall_rust", true],        # hub
	[14, 17, 21, 24, 3.6, Color(0.6, 0.56, 0.52), "wall_pipe", "wall_rust", true],        # north corridor
	[22, 11, 31, 19, 6.0, Color(0.72, 0.9, 0.92), "wall_console", "wall_tech", true],     # control room
	[19, 24, 24, 31, 4.0, Color(0.42, 0.32, 0.3), "wall_rust", "wall_rust", false],       # lava channel
	[15, 35, 16, 36, 3.2, Color(0.6, 0.4, 0.4), "wall_hazard", "wall_ritual", false],     # ritual door
	[9, 37, 19, 45, 7.0, Color(0.62, 0.4, 0.46), "wall_ritual", "wall_ritual", false],    # ritual chamber
	[5, 38, 23, 51, 6.0, Color(0.46, 0.36, 0.36), "wall_rust", "wall_ritual", false],     # moat ring
	[19, 33, 19, 33, 3.0, Color(0.6, 0.55, 0.5), "wall_hazard", "wall_hazard", false],    # hub side door
	[20, 6, 37, 34, 3.4, Color(0.56, 0.54, 0.56), "wall_pipe", "wall_rust", true],        # service corridor
]
const DEFAULT_ROOM := [0, 0, 0, 0, 4.0, Color(0.6, 0.6, 0.6), "wall_rust", "wall_rust", false]
const FLOOR_KEYS := {".": "floor_plate", ",": "floor_grate", "=": "floor_hazard", "~": "lava", "b": "floor_bridge", "r": "floor_ritual", "G": "floor_gem", "T": "floor_plate"}
const SOLID := 0
const OPEN := 1
# sides: 0 north (row - 1), 1 east (col + 1), 2 south (row + 1), 3 west (col - 1)
const SIDE_DC := [0, 1, 0, -1]
const SIDE_DR := [-1, 0, 1, 0]
## Which sides of a bevelled corner cell are open: kind 2..5 = solid NW / NE / SW / SE.
const DIAG_OPEN := {2: [false, true, true, false], 3: [false, false, true, true], 4: [true, true, false, false], 5: [true, false, false, true]}

## ---- tunables (set by the car before build)
## Overall brightness of the baked sector light.
var light_scale: float = 1.0
## Orange light a lava cell throws on the cells around it, and how far (cells).
var lava_glow_strength: float = 0.75
var lava_glow_reach: float = 3.5
## Extra light under each ceiling light fixture.
var fixture_light: float = 0.4
## How dark the far distance gets (1 = no distance dimming) and where the dimming starts / ends (metres).
var distance_dim_floor: float = 0.32
var distance_dim_start: float = 7.0
var distance_dim_end: float = 46.0
## Cell coordinate of the gem (its green light is baked around it and switched off when the gem is taken).
var gem_cell: Vector2 = Vector2(18.5, 7.0)
var gem_glow_reach: float = 4.5

var kind := PackedByteArray()
var chars := PackedByteArray()
var blocked_cell := PackedByteArray()   # 1 = a prop (table, crate) blocks ground and air movement
var ceil_h := PackedFloat32Array()
var cell_light: Array[Color] = []
var cell_gem := PackedFloat32Array()
var room_of := PackedInt32Array()
var fixture := PackedByteArray()
var root: Node3D
var body: StaticBody3D
var materials: Array[ShaderMaterial] = []
var _surf: Dictionary = {}   # texture key -> Surf
var _level_shader: Shader
var _lava_shader: Shader

## Triangles collected for one texture.
class Surf:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()

# ---------------------------------------------------------------- queries

func idx(c: int, r: int) -> int:
	return r * W + c

func inside(c: int, r: int) -> bool:
	return c >= 0 and r >= 0 and c < W and r < H

func kind_at(c: int, r: int) -> int:
	return kind[idx(c, r)] if inside(c, r) else SOLID

func char_at(c: int, r: int) -> String:
	return char(chars[idx(c, r)]) if inside(c, r) else "#"

## World position of a cell coordinate (cell centre for whole numbers).
func cell_pos(cc: Vector2, y: float = 0.0) -> Vector3:
	return ORIGIN + Vector3((cc.x + 0.5) * CELL, y, (cc.y + 0.5) * CELL)

func world_to_cell(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x - ORIGIN.x) / CELL), floori((p.z - ORIGIN.z) / CELL))

## True when an enemy can stand in / fly through this cell. Ground enemies keep off the lava.
func walkable(c: int, r: int, air: bool) -> bool:
	if not inside(c, r) or kind[idx(c, r)] != OPEN or blocked_cell[idx(c, r)] != 0:
		return false
	return air or chars[idx(c, r)] != 126 # "~"

func is_lava(p: Vector3) -> bool:
	var c := world_to_cell(p)
	return inside(c.x, c.y) and chars[idx(c.x, c.y)] == 126

## Circle (radius metres) against the grid: true when any part of it would sit in a cell the enemy cannot enter.
func blocked(p: Vector3, radius: float, air: bool) -> bool:
	for off in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2.ZERO]:
		var c := world_to_cell(p + Vector3(off.x * radius, 0.0, off.y * radius))
		if not walkable(c.x, c.y, air):
			return true
	return false

## Sector light where `p` stands (used to light the billboard sprites like the room they are in).
func light_at(p: Vector3) -> Color:
	var c := world_to_cell(p)
	if not inside(c.x, c.y) or kind[idx(c.x, c.y)] == SOLID:
		return Color(0.6, 0.6, 0.6)
	return cell_light[idx(c.x, c.y)]

## Straight sight line between two points (walls and reactor columns block it; lava, tables and crates do not).
func los(a: Vector3, b: Vector3) -> bool:
	var d := b - a
	d.y = 0.0
	var n := maxi(ceili(d.length() / 0.5), 1)
	for i in range(1, n):
		var c := world_to_cell(a + d * (float(i) / float(n)))
		if kind_at(c.x, c.y) != OPEN:
			return false
	return true

## Breadth-first distances (in cells) from `target` to every cell an enemy of that type can reach; -1 = unreachable.
func flow(target: Vector2i, air: bool) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(W * H)
	dist.fill(-1)
	if not inside(target.x, target.y) or kind[idx(target.x, target.y)] != OPEN:
		return dist
	var queue: Array[Vector2i] = [target]
	dist[idx(target.x, target.y)] = 0
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var dcur := dist[idx(cur.x, cur.y)]
		for s in 4:
			var nc := cur.x + int(SIDE_DC[s])
			var nr := cur.y + int(SIDE_DR[s])
			if walkable(nc, nr, air) and dist[idx(nc, nr)] < 0:
				dist[idx(nc, nr)] = dcur + 1
				queue.append(Vector2i(nc, nr))
	return dist

## The neighbouring cell that is one step closer along `dist` (diagonal steps only when both straight steps are free).
func next_step(dist: PackedInt32Array, from: Vector2i, air: bool) -> Vector2i:
	var best := from
	var best_d := 1 << 30
	if inside(from.x, from.y) and dist[idx(from.x, from.y)] >= 0:
		best_d = dist[idx(from.x, from.y)]
	for dr in [-1, 0, 1]:
		for dc in [-1, 0, 1]:
			if dc == 0 and dr == 0:
				continue
			var nc: int = from.x + dc
			var nr: int = from.y + dr
			if not walkable(nc, nr, air) or dist[idx(nc, nr)] < 0:
				continue
			if dc != 0 and dr != 0 and (not walkable(from.x + dc, from.y, air) or not walkable(from.x, from.y + dr, air)):
				continue
			if dist[idx(nc, nr)] < best_d:
				best_d = dist[idx(nc, nr)]
				best = Vector2i(nc, nr)
	return best

## Nearest cell an enemy can stand in (used to keep spawn spots out of walls if the plan is edited).
func nearest_walkable(cc: Vector2, air: bool) -> Vector2:
	var c0 := Vector2i(floori(cc.x + 0.5), floori(cc.y + 0.5))
	if walkable(c0.x, c0.y, air):
		return cc
	for ring in range(1, 6):
		for dr in range(-ring, ring + 1):
			for dc in range(-ring, ring + 1):
				if walkable(c0.x + dc, c0.y + dr, air):
					return Vector2(c0.x + dc, c0.y + dr)
	return cc

# ---------------------------------------------------------------- build

func build(parent: Node3D) -> void:
	root = Node3D.new()
	root.name = "DoomMap"
	parent.add_child(root)
	body = StaticBody3D.new()
	body.name = "MapCollision"
	root.add_child(body)
	_parse()
	_bake_light()
	_emit_geometry()
	_build_collision()

func _room_index(c: int, r: int) -> int:
	for i in ROOMS.size():
		var rm: Array = ROOMS[i]
		if c >= int(rm[0]) and c <= int(rm[2]) and r >= int(rm[1]) and r <= int(rm[3]):
			return i
	return -1

func _room(c: int, r: int) -> Array:
	var i := room_of[idx(c, r)] if inside(c, r) else -1
	return ROOMS[i] if i >= 0 else DEFAULT_ROOM

func _parse() -> void:
	var n := W * H
	kind.resize(n)
	chars.resize(n)
	blocked_cell.resize(n)
	ceil_h.resize(n)
	cell_gem.resize(n)
	room_of.resize(n)
	fixture.resize(n)
	cell_light.resize(n)
	for r in H:
		var row: String = ROWS[r]
		for c in W:
			var ch := row[c] if c < row.length() else "#"
			var i := idx(c, r)
			chars[i] = ch.unicode_at(0)
			blocked_cell[i] = 1 if ch == "T" else 0
			if ch == "#" or ch == "R":
				kind[i] = SOLID
			elif ch >= "1" and ch <= "4":
				kind[i] = 1 + int(ch)
			else:
				kind[i] = OPEN
			room_of[i] = _room_index(c, r)
			var rm := _room(c, r)
			ceil_h[i] = float(rm[4])
			fixture[i] = 1 if (bool(rm[8]) and kind[i] == OPEN and c % 3 == 1 and r % 3 == 1 and ch != "~") else 0
			cell_light[i] = Color(0, 0, 0)
			cell_gem[i] = 0.0

func _bake_light() -> void:
	var lava: Array[Vector2i] = []
	var lamps: Array[Vector2i] = []
	for r in H:
		for c in W:
			if chars[idx(c, r)] == 126:
				lava.append(Vector2i(c, r))
			if fixture[idx(c, r)] != 0:
				lamps.append(Vector2i(c, r))
	for r in H:
		for c in W:
			var i := idx(c, r)
			if kind[i] == SOLID:
				continue
			var col: Color = _room(c, r)[5]
			var add := 0.0
			for l in lamps:
				if absi(l.x - c) <= 2 and absi(l.y - r) <= 2:
					add = maxf(add, fixture_light * (1.0 - Vector2(l.x - c, l.y - r).length() / 3.2))
			col = col * (1.0 + maxf(add, 0.0))
			var glow := 0.0
			for l in lava:
				if absi(l.x - c) <= 4 and absi(l.y - r) <= 4:
					glow = maxf(glow, 1.0 - Vector2(l.x - c, l.y - r).length() / maxf(lava_glow_reach, 0.5))
			col += Color(1.0, 0.42, 0.1) * glow * lava_glow_strength
			col = col * light_scale
			col.a = 1.0
			cell_light[i] = col
			cell_gem[i] = clampf(1.0 - Vector2(c - gem_cell.x, r - gem_cell.y).length() / maxf(gem_glow_reach, 0.5), 0.0, 1.0)

## Light at grid corner (i, j): the average of the open cells touching it, with the gem share in alpha.
func _corner(i: int, j: int, shade: float = 1.0) -> Color:
	var sum := Color(0, 0, 0, 0)
	var gem := 0.0
	var n := 0
	for dr in [-1, 0]:
		for dc in [-1, 0]:
			var c: int = i + dc
			var r: int = j + dr
			if inside(c, r) and kind[idx(c, r)] != SOLID:
				sum += cell_light[idx(c, r)]
				gem += cell_gem[idx(c, r)]
				n += 1
	if n == 0:
		return Color(0.5, 0.5, 0.5, 0.0)
	var out := sum / float(n) * shade
	out.a = gem / float(n)
	return out

func _arr(key: String) -> Surf:
	if not _surf.has(key):
		_surf[key] = Surf.new()
	return _surf[key]

func _tri(key: String, p: Array, uv: Array, col: Array) -> void:
	var a := _arr(key)
	for k in 3:
		a.v.append(p[k])
		a.uv.append(uv[k])
		a.col.append(col[k])

func _quad(key: String, p: Array, uv: Array, col: Array) -> void:
	_tri(key, [p[0], p[1], p[2]], [uv[0], uv[1], uv[2]], [col[0], col[1], col[2]])
	_tri(key, [p[0], p[2], p[3]], [uv[0], uv[2], uv[3]], [col[0], col[2], col[3]])

## Vertical wall strip from a (left) to b (right), floor to `top`: a lower band and an upper band with their own textures.
func _wall(a: Vector3, b: Vector3, ca: Color, cb: Color, y0: float, top: float, lower: String, upper: String, u0: float, u1: float) -> void:
	if top - y0 < 0.01:
		return
	var cuts := [y0, top]
	if y0 < LOWER_H and top > LOWER_H:
		cuts = [y0, LOWER_H, top]
	for k in cuts.size() - 1:
		var ya: float = cuts[k]
		var yb: float = cuts[k + 1]
		var key := lower if yb <= LOWER_H + 0.001 else upper
		var fade_a := 1.0 - 0.05 * ya
		var fade_b := 1.0 - 0.05 * yb
		_quad(key,
			[Vector3(a.x, ya, a.z), Vector3(b.x, ya, b.z), Vector3(b.x, yb, b.z), Vector3(a.x, yb, a.z)],
			[Vector2(u0, 1.0 - ya / 2.0), Vector2(u1, 1.0 - ya / 2.0), Vector2(u1, 1.0 - yb / 2.0), Vector2(u0, 1.0 - yb / 2.0)],
			[_dim(ca, fade_a), _dim(cb, fade_a), _dim(cb, fade_b), _dim(ca, fade_b)])

func _dim(c: Color, f: float) -> Color:
	return Color(c.r * f, c.g * f, c.b * f, c.a)

func _side_open(c: int, r: int, side: int) -> bool:
	var k := kind_at(c, r)
	if k == SOLID:
		return false
	if k == OPEN:
		return true
	return bool(DIAG_OPEN[k][side])

func _emit_geometry() -> void:
	for r in H:
		for c in W:
			var i := idx(c, r)
			var k := kind[i]
			if k == SOLID:
				continue
			var rm := _room(c, r)
			var h := ceil_h[i]
			var x0 := ORIGIN.x + c * CELL
			var x1 := x0 + CELL
			var z0 := ORIGIN.z + r * CELL
			var z1 := z0 + CELL
			# corner order: NW, NE, SE, SW
			var px := [x0, x1, x1, x0]
			var pz := [z0, z0, z1, z1]
			var ci := [c, c + 1, c + 1, c]
			var cj := [r, r, r + 1, r + 1]
			var ch := char(chars[i])
			var fkey: String = FLOOR_KEYS.get(ch, "floor_ritual" if str(rm[6]) == "wall_ritual" else "floor_plate")
			var ckey := "ceil_light" if fixture[i] != 0 else "ceil_panel"
			var corners: Array = [0, 1, 2, 3]
			if k == 2:
				corners = [1, 2, 3]
			elif k == 3:
				corners = [0, 2, 3]
			elif k == 4:
				corners = [0, 1, 2]
			elif k == 5:
				corners = [0, 1, 3]
			var fp: Array = []
			var cp: Array = []
			var fuv: Array = []
			var fcol: Array = []
			var ccol: Array = []
			for q in corners:
				fp.append(Vector3(px[q], 0.0, pz[q]))
				cp.append(Vector3(px[q], h, pz[q]))
				fuv.append(Vector2(px[q] / CELL, pz[q] / CELL))
				var lc := _corner(ci[q], cj[q])
				fcol.append(lc)
				ccol.append(_dim(lc, 0.8))
			if corners.size() == 4:
				_quad(fkey, fp, fuv, fcol)
				_quad(ckey, cp, fuv, ccol)
			else:
				_tri(fkey, fp, fuv, fcol)
				_tri(ckey, cp, fuv, ccol)
				# the bevel wall runs along the cell's diagonal
				var da := 1 if (k == 2 or k == 5) else 0
				var db := 3 if (k == 2 or k == 5) else 2
				_wall(Vector3(px[da], 0.0, pz[da]), Vector3(px[db], 0.0, pz[db]), _corner(ci[da], cj[da], 0.9), _corner(ci[db], cj[db], 0.9), 0.0, h, str(rm[6]), str(rm[7]), 0.0, 1.4142)
			# walls / lintels on each open side
			var ea := [0, 1, 2, 3]   # side -> first corner
			var eb := [1, 2, 3, 0]   # side -> second corner
			for s in 4:
				if not _side_open(c, r, s):
					continue
				var nc := c + int(SIDE_DC[s])
				var nr := r + int(SIDE_DR[s])
				var a := Vector3(px[ea[s]], 0.0, pz[ea[s]])
				var b := Vector3(px[eb[s]], 0.0, pz[eb[s]])
				var shade := 0.8 if s == 0 or s == 2 else 1.0
				var la := _corner(ci[ea[s]], cj[ea[s]], shade)
				var lb := _corner(ci[eb[s]], cj[eb[s]], shade)
				var ua: float = (a.x if s == 0 or s == 2 else a.z) / CELL
				var ub: float = (b.x if s == 0 or s == 2 else b.z) / CELL
				if not _side_open(nc, nr, (s + 2) % 4):
					var lower := str(rm[6])
					var upper := str(rm[7])
					if char_at(nc, nr) == "R":
						lower = "wall_reactor"
						upper = "wall_reactor"
					_wall(a, b, la, lb, 0.0, h, lower, upper, ua, ub)
				else:
					var nh := ceil_h[idx(nc, nr)]
					if nh < h - 0.01:
						_wall(a, b, la, lb, nh, h, str(rm[7]), str(rm[7]), ua, ub)
	_commit_mesh()

func _commit_mesh() -> void:
	var mesh := ArrayMesh.new()
	for key in _surf.keys():
		var a: Surf = _surf[key]
		if a.v.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = a.v
		arrays[Mesh.ARRAY_TEX_UV] = a.uv
		arrays[Mesh.ARRAY_COLOR] = a.col
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material(str(key)))
	var mi := MeshInstance3D.new()
	mi.name = "LevelMesh"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	root.add_child(mi)
	_surf.clear()

func _add_shape(shape: Shape3D, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = pos
	body.add_child(cs)

func _near_open(c: int, r: int) -> bool:
	for dr in [-1, 0, 1]:
		for dc in [-1, 0, 1]:
			if kind_at(c + dc, r + dr) != SOLID:
				return true
	return false

func _build_collision() -> void:
	var slab := BoxShape3D.new()
	slab.size = Vector3(W * CELL, 1.0, H * CELL)
	_add_shape(slab, ORIGIN + Vector3(W * CELL * 0.5, -0.5, H * CELL * 0.5))
	var lid := BoxShape3D.new()
	lid.size = slab.size
	_add_shape(lid, ORIGIN + Vector3(W * CELL * 0.5, COLLIDER_H + 0.5, H * CELL * 0.5))
	for r in H:
		var c := 0
		while c < W:
			if kind[idx(c, r)] == SOLID and _near_open(c, r):
				var c1 := c
				while c1 + 1 < W and kind[idx(c1 + 1, r)] == SOLID and _near_open(c1 + 1, r):
					c1 += 1
				var box := BoxShape3D.new()
				box.size = Vector3((c1 - c + 1) * CELL, COLLIDER_H, CELL)
				_add_shape(box, ORIGIN + Vector3((c + c1 + 1) * 0.5 * CELL, COLLIDER_H * 0.5, (r + 0.5) * CELL))
				c = c1 + 1
			else:
				c += 1
	for r in H:
		for c in W:
			var k := kind[idx(c, r)]
			if k < 2:
				continue
			var x0 := ORIGIN.x + c * CELL
			var z0 := ORIGIN.z + r * CELL
			var pts := [Vector2(x0, z0), Vector2(x0 + CELL, z0), Vector2(x0 + CELL, z0 + CELL), Vector2(x0, z0 + CELL)]
			var solid_corner: int = [0, 1, 3, 2][k - 2]   # NW, NE, SW, SE corner index in NW/NE/SE/SW order
			var tri := [pts[solid_corner], pts[(solid_corner + 1) % 4], pts[(solid_corner + 3) % 4]]
			var hull := PackedVector3Array()
			for p in tri:
				hull.append(Vector3(p.x, 0.0, p.y))
				hull.append(Vector3(p.x, COLLIDER_H, p.y))
			var shape := ConvexPolygonShape3D.new()
			shape.points = hull
			_add_shape(shape, Vector3.ZERO)

# ---------------------------------------------------------------- props

## Solid textured block standing on the floor at a cell coordinate (crates, the briefing table, the gem plinth). Blocks enemies
## from that cell when `blocks_cell` is set.
func add_block(cc: Vector2, size: Vector3, side_key: String, top_key: String, blocks_cell: bool = true) -> void:
	var c := cell_pos(cc)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var light := light_at(c)
	light.a = 0.0
	var ring := [Vector3(c.x - hx, 0, c.z - hz), Vector3(c.x + hx, 0, c.z - hz), Vector3(c.x + hx, 0, c.z + hz), Vector3(c.x - hx, 0, c.z + hz)]
	for s in 4:
		var a: Vector3 = ring[s]
		var b: Vector3 = ring[(s + 1) % 4]
		var lc := _dim(light, 0.8 if s % 2 == 0 else 1.0)
		var top := Vector3(0.0, size.y, 0.0)
		var w := a.distance_to(b)
		_quad(side_key, [a, b, b + top, a + top], [Vector2(0, 1), Vector2(w / size.y, 1), Vector2(w / size.y, 0), Vector2(0, 0)], [lc, lc, lc, lc])
	var up := Vector3(0.0, size.y, 0.0)
	var tl := _dim(light, 1.1)
	_quad(top_key, [ring[0] + up, ring[1] + up, ring[2] + up, ring[3] + up], [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], [tl, tl, tl, tl])
	var box := BoxShape3D.new()
	box.size = size
	_add_shape(box, c + Vector3(0.0, size.y * 0.5, 0.0))
	if blocks_cell:
		var cell := world_to_cell(c)
		if inside(cell.x, cell.y):
			blocked_cell[idx(cell.x, cell.y)] = 1

## Flat decal lying on the floor (the ritual sigil).
func add_floor_decal(cc: Vector2, size: float, key: String) -> void:
	var c := cell_pos(cc, 0.03)
	var hs := size * 0.5
	var col := Color(1, 1, 1, 0)
	_quad(key, [c + Vector3(-hs, 0, -hs), c + Vector3(hs, 0, -hs), c + Vector3(hs, 0, hs), c + Vector3(-hs, 0, hs)],
		[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], [col, col, col, col])

## Call once after the add_block / add_floor_decal calls: turns them into one more mesh.
func commit_props() -> void:
	_commit_mesh()

# ---------------------------------------------------------------- materials

func material(key: String) -> ShaderMaterial:
	if _level_shader == null:
		_level_shader = Shader.new()
		_level_shader.code = LEVEL_SHADER
		_lava_shader = Shader.new()
		_lava_shader.code = LAVA_SHADER
	var m := ShaderMaterial.new()
	m.shader = _lava_shader if key == "lava" else _level_shader
	m.set_shader_parameter("tex", Sprites.tex(key))
	if key != "lava":
		m.set_shader_parameter("dim_floor", distance_dim_floor)
		m.set_shader_parameter("dim_start", distance_dim_start)
		m.set_shader_parameter("dim_end", distance_dim_end)
		m.set_shader_parameter("cutout", key == "sigil")
	materials.append(m)
	return m

## 0..1 warm flash over the whole level (the shotgun's muzzle flash lighting the room).
func set_flash(v: float) -> void:
	for m in materials:
		m.set_shader_parameter("flash", v)

func set_gem_glow(v: float) -> void:
	for m in materials:
		m.set_shader_parameter("gem_glow", v)

const LEVEL_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, filter_nearest, repeat_enable;
uniform float flash = 0.0;
uniform float gem_glow = 1.0;
uniform float dim_floor = 0.32;
uniform float dim_start = 7.0;
uniform float dim_end = 46.0;
uniform bool cutout = false;
void fragment() {
	vec4 t = texture(tex, UV);
	if (cutout && t.a < 0.5) {
		discard;
	}
	float mx = max(t.r, max(t.g, t.b));
	float fullbright = smoothstep(0.58, 0.72, mx); // the bright pixels of a texture (lamps, screens, molten slots) ignore the room light
	float dim = mix(1.0, dim_floor, smoothstep(dim_start, dim_end, length(VERTEX)));
	vec3 light = COLOR.rgb;
	light += vec3(0.12, 0.95, 0.35) * COLOR.a * gem_glow * (0.85 + 0.15 * sin(TIME * 3.0));
	light = light * dim + vec3(1.0, 0.82, 0.55) * flash;
	ALBEDO = mix(t.rgb * light, t.rgb * 1.45, fullbright);
}
"""

const LAVA_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, filter_nearest, repeat_enable;
uniform float flash = 0.0;
uniform float gem_glow = 1.0;
void fragment() {
	vec2 uv = UV * 0.5;
	vec3 a = texture(tex, uv + vec2(TIME * 0.021, TIME * 0.013)).rgb;
	vec3 b = texture(tex, uv * 0.73 + vec2(-TIME * 0.017, TIME * 0.019) + a.rg * 0.06).rgb;
	vec3 col = max(a * 0.8, b);
	col *= 0.92 + 0.12 * sin(TIME * 1.7 + UV.x * 2.0 + UV.y * 1.3);
	ALBEDO = col * 1.4;
}
"""
