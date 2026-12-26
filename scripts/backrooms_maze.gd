extends RefCounted
## Backrooms Car hall (backrooms_car_1), built in code from two reference pictures: a top-down plan of three maze chambers joined
## by ribbed gangway bellows (entry with hazard stripes on one end, a green-lit EXIT on the other), and an over-the-shoulder view of
## the inside: waist-to-head-high wallpapered partitions under a high drop ceiling of fluorescent troffers, steel I-beam trusses,
## pipe bundles in trays along the wall tops with cyan and magenta neon on their lips, handrails, doors and electrical boxes on the
## walls, recessed floor grates in the damp carpet, and office wreckage everywhere.
##
## Everything sits on one grid of CELL-metre cells, COLS across (x) and ROWS down the car (row 0 = the entry end, +z):
##   rows 0-1 gangway in | 2-9 chamber 1 | 10-11 gangway | 12-19 chamber 2 | 20-21 gangway | 22-29 chamber 3 | 30-31 gangway out
## (gangways are one cell wide, col DOOR_COL). The EXIT door is in chamber 3's far bulkhead; the gangways are the car's
## "connecting car" passages: round bellows, footplates over the coupling, airlocks (see _build_gangways).
## Walls stand on cell edges. Each chamber's partitions come from an ASCII map below (+ posts, - and | walls, letters = props);
## everything around the walkable cells is hull. Hall-local metres; the car scales the whole hall (backrooms_car_scale).
##
## The maze partitions are the "backrooms_wall" list: one StaticBody3D each (group backrooms_wall), drawn by one MultiMesh.
## set_ghosts() takes collision off any of them (the car picks which; see backrooms_car_1.gd) and tells the wallpaper shader,
## which may let those panels flicker very faintly. Hull, doors and props are never in that list.
## The same grid gives the creatures their way around (flow field toward the player, sight lines, wall push-out).

const Kit := preload("res://scripts/pirate_kit.gd")
const M := preload("res://scripts/backrooms_materials.gd")

const CELL := 2.6
const COLS := 11
const ROWS := 32
const X0 := -14.3
const Z_TOP := 16.0
const WALL_H := 2.6
const WALL_T := 0.2
const CEIL_Y := 5.6
const HULL_T := 0.3
const DOOR_COL := 5
const DOOR_H := 3.1
const CHAMBERS := [2, 12, 22]
const CHAMBER_ROWS := 8
const CONNECTORS := [10, 20]
const ENTRY_ROW := 0
const EXIT_ROW := 30
const BAY_HW := 1.55 # half width of the open service bay down the middle of each chamber ceiling
const TILE := 0.62
const GW_R := 1.9 # gangway bellows radius
const GW_CY := 1.25 # height of the gangway axis (the round profile is cut off by the floor)
const GW_SIDES := 22

enum { NONE = 0, PART = 1, HULL = 2 }

## Chamber maps, entry side at the top. Posts '+' at the corners, '-' / '|' = partition, letters in cells:
## D desk + chair, C filing cabinets, B cardboard boxes, X fallen-ceiling wreckage.
const MAPS := [
	[
		"+-+-+-+-+-+ +-+-+-+-+-+",
		"|     |       |      B|",
		"+ +-+ + +-+-+ + +-+-+ +",
		"|   |   |       |     |",
		"+-+ + +-+ +-+-+-+ + +-+",
		"|     |   |       |   |",
		"+ +-+-+ + + +-+ +-+-+ +",
		"|   |     |   |       |",
		"+-+ + +-+-+-+ +-+-+ + +",
		"|   |   |       |   | |",
		"+ +-+-+ + +-+-+ + +-+ +",
		"| |D    |   |     |   |",
		"+ + +-+-+-+ + +-+-+ +-+",
		"| |   |C  |   |   |   |",
		"+ +-+ + + + +-+ + +-+ +",
		"|D  |    B    |       |",
		"+-+-+-+-+-+ +-+-+-+-+-+",
	],
	[
		"+-+-+-+-+-+ +-+-+-+-+-+",
		"|D  |           |     |",
		"+ + + + + + + +-+-+ + +",
		"|  D|         |D C|   |",
		"+-+ + +-+-+ + + + +-+ +",
		"|     |D  |   |D  |   |",
		"+ + + + + + + +-+ + +-+",
		"| |   |  C            |",
		"+ + + +-+-+-+-+ + + +-+",
		"|           |         |",
		"+-+-+ + +-+ + + +-+-+ +",
		"|D  | |  D|     |D  | |",
		"+ + + + + + +-+ + + + +",
		"|  C  |B  |        D| |",
		"+-+-+ +-+-+ + + +-+-+ +",
		"|           |         |",
		"+-+-+-+-+-+ +-+-+-+-+-+",
	],
	[
		"+-+-+-+-+-+ +-+-+-+-+-+",
		"|X    |   |     |    X|",
		"+ +-+ + + +-+ +-+ +-+ +",
		"|   |   |   |   |   | |",
		"+-+ +-+-+-+ + + +-+ + +",
		"|   |           |     |",
		"+ +-+ +-+-+-+-+ + +-+-+",
		"|   | |   |     |     |",
		"+ + + + + + +-+-+-+ + +",
		"| |   |   |       | | |",
		"+ +-+-+-+ +-+ + + + + +",
		"| |   |     | |   |   |",
		"+ + + + +-+ + +-+-+-+ +",
		"|X  |   |       |    C|",
		"+-+ +-+ + +-+ + + +-+ +",
		"|     |   |       |  X|",
		"+-+-+-+-+-+ +-+-+-+-+-+",
	],
]

## Creature lairs per kind (global row, col), spread across the chambers in the order they fill up.
const PALE_SPOTS := [Vector2i(4, 6), Vector2i(14, 5), Vector2i(25, 1), Vector2i(7, 9), Vector2i(19, 8), Vector2i(27, 6), Vector2i(16, 0), Vector2i(26, 8)]
const TWISTED_SPOTS := [Vector2i(24, 9), Vector2i(18, 6), Vector2i(6, 4), Vector2i(28, 3)]
const SMILER_SPOTS := [Vector2i(15, 10), Vector2i(29, 9), Vector2i(9, 1), Vector2i(12, 8), Vector2i(22, 7)]

var open := PackedByteArray()
var h_edge := PackedByteArray() # (ROWS + 1) * COLS: edge above cell (r, c)
var v_edge := PackedByteArray() # ROWS * (COLS + 1): edge left of cell (r, c)
var h_ghost := PackedByteArray()
var v_ghost := PackedByteArray()
var props := PackedByteArray() # ROWS * COLS, map letter
## Partition walls: {h: bool, r, c, body: StaticBody3D, shape: CollisionShape3D, mm: int, propped: bool, ghost: bool}
var walls: Array[Dictionary] = []
var _wall_of := {} # Vector3i(h ? 1 : 0, r, c) -> walls index
var _prop_rects := {} # cell index -> Array[Rect2]
var nav_point := PackedVector2Array() # per cell: where creatures aim inside it (clear of props)
var flow := PackedInt32Array()
var flow_target := Vector2i(-1, -1)

var hall: Node3D
var car: Node3D
var partition_mm: MultiMesh
var lights: Array[OmniLight3D] = []
var light_base: Array[float] = []
var faulty: Array[Dictionary] = [] # {mat: ShaderMaterial, light: OmniLight3D, base: float, seed: float}
var exit_leaves: Array[Node3D] = []
var exit_lamps: Array[OmniLight3D] = []
var exit_status_mat: StandardMaterial3D
var exit_sign_anchor: Node3D
var exit_door_z := 0.0
## Gangway lamps, animated by the car: {light, base, phase, far (down the bellows beyond an end airlock)}.
var gangway_lights: Array[Dictionary] = []
## 0..1, set by the car before build(): how hazy and dusty the gangways and chambers are.
var mystery := 0.6
var start_point := Vector3.ZERO
var exit_trigger_point := Vector3.ZERO
var dark_cells: Array[Vector2i] = []

var _rng := RandomNumberGenerator.new()
var _props_body: StaticBody3D
var _desk_scene: PackedScene
var _chair_scene: PackedScene

# ================================================================= grid

static func cell_center(r: int, c: int) -> Vector3:
	return Vector3(X0 + (c + 0.5) * CELL, 0.0, Z_TOP - (r + 0.5) * CELL)

static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori((Z_TOP - p.z) / CELL), floori((p.x - X0) / CELL))

func _ci(r: int, c: int) -> int:
	return r * COLS + c

func is_open(r: int, c: int) -> bool:
	return r >= 0 and r < ROWS and c >= 0 and c < COLS and open[_ci(r, c)] == 1

func chamber_of_row(r: int) -> int:
	for k in 3:
		if r >= CHAMBERS[k] and r < CHAMBERS[k] + CHAMBER_ROWS:
			return k
	return -1

## Edge above cell (r, c) blocks movement (solid partition or hull). Outside the grid = blocked.
func h_blocked(r: int, c: int) -> bool:
	if r < 0 or r > ROWS or c < 0 or c >= COLS:
		return true
	var i := r * COLS + c
	var e := h_edge[i]
	if e == HULL:
		return true
	if e == PART:
		return h_ghost[i] == 0
	return not (is_open(r - 1, c) and is_open(r, c))

## True when the edge above / left of cell (r, c) is a partition that has lost its collision (it still looks solid).
func _h_ghost_at(r: int, c: int) -> bool:
	if r < 0 or r > ROWS or c < 0 or c >= COLS:
		return false
	var i := r * COLS + c
	return h_edge[i] == PART and h_ghost[i] != 0

func _v_ghost_at(r: int, c: int) -> bool:
	if r < 0 or r >= ROWS or c < 0 or c > COLS:
		return false
	var i := r * (COLS + 1) + c
	return v_edge[i] == PART and v_ghost[i] != 0

## Edge left of cell (r, c).
func v_blocked(r: int, c: int) -> bool:
	if r < 0 or r >= ROWS or c < 0 or c > COLS:
		return true
	var i := r * (COLS + 1) + c
	var e := v_edge[i]
	if e == HULL:
		return true
	if e == PART:
		return v_ghost[i] == 0
	return not (is_open(r, c - 1) and is_open(r, c))

func _parse() -> void:
	open.resize(ROWS * COLS)
	open.fill(0)
	props.resize(ROWS * COLS)
	props.fill(32)
	h_edge.resize((ROWS + 1) * COLS)
	h_edge.fill(NONE)
	v_edge.resize(ROWS * (COLS + 1))
	v_edge.fill(NONE)
	h_ghost.resize(h_edge.size())
	h_ghost.fill(0)
	v_ghost.resize(v_edge.size())
	v_ghost.fill(0)
	for r in ROWS:
		for c in COLS:
			var o := false
			if chamber_of_row(r) >= 0:
				o = true
			elif r in [CONNECTORS[0], CONNECTORS[0] + 1, CONNECTORS[1], CONNECTORS[1] + 1]:
				o = c == DOOR_COL
			elif r < CHAMBERS[0] or r >= EXIT_ROW:
				o = c == DOOR_COL
			open[_ci(r, c)] = 1 if o else 0
	var bounds := [CHAMBERS[0], CHAMBERS[0] + CHAMBER_ROWS, CHAMBERS[1], CHAMBERS[1] + CHAMBER_ROWS, CHAMBERS[2], CHAMBERS[2] + CHAMBER_ROWS]
	for r in ROWS + 1:
		for c in COLS:
			var a := is_open(r - 1, c)
			var b := is_open(r, c)
			if a != b:
				h_edge[r * COLS + c] = HULL
			elif a and b and r in bounds and c != DOOR_COL:
				h_edge[r * COLS + c] = HULL
	for r in ROWS:
		for c in COLS + 1:
			if is_open(r, c - 1) != is_open(r, c):
				v_edge[r * (COLS + 1) + c] = HULL
	for k in 3:
		var rows: Array = MAPS[k]
		var r0: int = CHAMBERS[k]
		for cz in CHAMBER_ROWS:
			var line: String = rows[2 * cz + 1]
			for cx in COLS:
				var ch := line[2 * cx + 1]
				if ch != " ":
					props[_ci(r0 + cz, cx)] = ch.unicode_at(0)
				if cx > 0 and line[2 * cx] == "|":
					v_edge[(r0 + cz) * (COLS + 1) + cx] = PART
			if cz > 0:
				var hl: String = rows[2 * cz]
				for cx in COLS:
					if hl[2 * cx + 1] == "-":
						h_edge[(r0 + cz) * COLS + cx] = PART
	for i in h_edge.size():
		if h_edge[i] == PART:
			_wall_of[Vector3i(1, i / COLS, i % COLS)] = walls.size()
			walls.append({"h": true, "r": i / COLS, "c": i % COLS, "propped": false, "ghost": false})
	for i in v_edge.size():
		if v_edge[i] == PART:
			_wall_of[Vector3i(0, i / (COLS + 1), i % (COLS + 1))] = walls.size()
			walls.append({"h": false, "r": i / (COLS + 1), "c": i % (COLS + 1), "propped": false, "ghost": false})

## Centre (hall metres, y = 0) and footprint size of a wall record.
func wall_center(w: Dictionary) -> Vector3:
	if w["h"]:
		return Vector3(X0 + (int(w["c"]) + 0.5) * CELL, 0.0, Z_TOP - int(w["r"]) * CELL)
	return Vector3(X0 + int(w["c"]) * CELL, 0.0, Z_TOP - (int(w["r"]) + 0.5) * CELL)

# ================================================================= ghosts (no-collision partitions)

## `ghost_ids` = indices into `walls` that lose collision; every other partition is made solid again.
func set_ghosts(ghost_ids: Dictionary) -> void:
	for i in walls.size():
		var w := walls[i]
		var g := ghost_ids.has(i)
		w["ghost"] = g
		var body := w["body"] as StaticBody3D
		var cs := w["shape"] as CollisionShape3D
		cs.disabled = g
		body.collision_layer = 0 if g else 1
		var key := int(w["r"]) * COLS + int(w["c"]) if w["h"] else int(w["r"]) * (COLS + 1) + int(w["c"])
		if w["h"]:
			h_ghost[key] = 1 if g else 0
		else:
			v_ghost[key] = 1 if g else 0
		var cd := partition_mm.get_instance_custom_data(int(w["mm"]))
		cd.r = 1.0 if g else 0.0
		partition_mm.set_instance_custom_data(int(w["mm"]), cd)
	flow_target = Vector2i(-1, -1)

func eligible_walls() -> Array[int]:
	var out: Array[int] = []
	for i in walls.size():
		if not walls[i]["propped"]:
			out.append(i)
	return out

## Walls whose solid box overlaps a circle (hall metres), so a re-roll never closes a wall on someone.
func walls_touching(p: Vector3, radius: float) -> Array[int]:
	var out: Array[int] = []
	for i in walls.size():
		var rect := _wall_rect(walls[i]).grow(radius)
		if rect.has_point(Vector2(p.x, p.z)):
			out.append(i)
	return out

func _wall_rect(w: Dictionary) -> Rect2:
	var c := wall_center(w)
	var half := Vector2(CELL * 0.5 + WALL_T * 0.5, WALL_T * 0.5) if w["h"] else Vector2(WALL_T * 0.5, CELL * 0.5 + WALL_T * 0.5)
	return Rect2(Vector2(c.x, c.z) - half, half * 2.0)

## Breadth-first walk over passable edges (ghost partitions count as open).
func reachable(from: Vector2i, to: Vector2i) -> bool:
	return _bfs(from)[_ci(to.x, to.y)] >= 0

func _bfs(from: Vector2i) -> PackedInt32Array:
	var d := PackedInt32Array()
	d.resize(ROWS * COLS)
	d.fill(-1)
	if not is_open(from.x, from.y):
		return d
	d[_ci(from.x, from.y)] = 0
	var q: Array[Vector2i] = [from]
	var head := 0
	while head < q.size():
		var cur := q[head]
		head += 1
		var nd := d[_ci(cur.x, cur.y)] + 1
		for n in _neighbours(cur):
			if d[_ci(n.x, n.y)] < 0:
				d[_ci(n.x, n.y)] = nd
				q.append(n)
	return d

func _neighbours(cur: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r := cur.x
	var c := cur.y
	if not h_blocked(r, c) and is_open(r - 1, c):
		out.append(Vector2i(r - 1, c))
	if not h_blocked(r + 1, c) and is_open(r + 1, c):
		out.append(Vector2i(r + 1, c))
	if not v_blocked(r, c) and is_open(r, c - 1):
		out.append(Vector2i(r, c - 1))
	if not v_blocked(r, c + 1) and is_open(r, c + 1):
		out.append(Vector2i(r, c + 1))
	return out

# ================================================================= creature navigation (hall metres)

## True when nothing solid stands between a and b (x/z), walking the grid edges the segment crosses.
## opaque_ghosts: no-collision partitions block the line too (they still look like walls, so they block eyesight).
func seg_clear(a: Vector2, b: Vector2, opaque_ghosts: bool = false) -> bool:
	var gx := (a.x - X0) / CELL
	var gz := (Z_TOP - a.y) / CELL
	var ex := (b.x - X0) / CELL
	var ez := (Z_TOP - b.y) / CELL
	var cx := floori(gx)
	var cz := floori(gz)
	var tx := floori(ex)
	var tz := floori(ez)
	if not is_open(cz, cx):
		return false
	var dx := ex - gx
	var dz := ez - gz
	var sx := 1 if dx > 0.0 else -1
	var sz := 1 if dz > 0.0 else -1
	var tdx := absf(1.0 / dx) if absf(dx) > 1e-6 else INF
	var tdz := absf(1.0 / dz) if absf(dz) > 1e-6 else INF
	var tmx := (float(cx + (1 if sx > 0 else 0)) - gx) / dx if absf(dx) > 1e-6 else INF
	var tmz := (float(cz + (1 if sz > 0 else 0)) - gz) / dz if absf(dz) > 1e-6 else INF
	var n := absi(tx - cx) + absi(tz - cz)
	for i in n:
		if tmx < tmz:
			if v_blocked(cz, cx + (1 if sx > 0 else 0)) or (opaque_ghosts and _v_ghost_at(cz, cx + (1 if sx > 0 else 0))):
				return false
			cx += sx
			tmx += tdx
		else:
			if h_blocked(cz + (1 if sz > 0 else 0), cx) or (opaque_ghosts and _h_ghost_at(cz + (1 if sz > 0 else 0), cx)):
				return false
			cz += sz
			tmz += tdz
		if not is_open(cz, cx):
			return false
	return true

## Sight line as wide as a body: the centre line and both edges must be clear.
func seg_clear_wide(a: Vector3, b: Vector3, radius: float) -> bool:
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var d := b2 - a2
	if d.length_squared() < 1e-6:
		return true
	var side := Vector2(-d.y, d.x).normalized() * radius
	return seg_clear(a2, b2) and seg_clear(a2 + side, b2 + side) and seg_clear(a2 - side, b2 - side)

## Where a creature at `p` should head to reach `target`: straight at it if the way is clear, else the farthest cell down the
## flow field it can see (up to 5 cells ahead).
func steer(p: Vector3, target: Vector3, radius: float) -> Vector3:
	var tc := cell_of(target)
	if not is_open(tc.x, tc.y):
		return p
	if tc != flow_target:
		flow = _bfs(tc)
		flow_target = tc
	if seg_clear_wide(p, target, radius):
		return target
	var cur := cell_of(p)
	if not is_open(cur.x, cur.y) or flow[_ci(cur.x, cur.y)] < 0:
		var nearest := _nearest_open(p)
		return Vector3(nav_point[_ci(nearest.x, nearest.y)].x, 0.0, nav_point[_ci(nearest.x, nearest.y)].y)
	var best := Vector3.INF
	for i in 5:
		var nxt := cur
		var bd := flow[_ci(cur.x, cur.y)]
		for n in _neighbours(cur):
			var nd := flow[_ci(n.x, n.y)]
			if nd >= 0 and nd < bd:
				bd = nd
				nxt = n
		if nxt == cur:
			break
		var np := nav_point[_ci(nxt.x, nxt.y)]
		var cand := Vector3(np.x, 0.0, np.y)
		if best != Vector3.INF and not seg_clear_wide(p, cand, radius):
			break
		best = cand
		cur = nxt
		if cur == tc:
			if seg_clear_wide(p, target, radius):
				best = target
			break
	return best if best != Vector3.INF else target

func _nearest_open(p: Vector3) -> Vector2i:
	var c := cell_of(p)
	var best := Vector2i(1, DOOR_COL)
	var bd := INF
	for r in range(c.x - 2, c.x + 3):
		for cc in range(c.y - 2, c.y + 3):
			if is_open(r, cc):
				var d := cell_center(r, cc).distance_squared_to(Vector3(p.x, 0.0, p.z))
				if d < bd:
					bd = d
					best = Vector2i(r, cc)
	return best

## Pushes a circle (hall metres) out of every solid wall, hull edge and prop around it.
func keep_in(p: Vector3, radius: float) -> Vector3:
	var q := Vector2(p.x, p.z)
	for it in 2:
		var c := cell_of(Vector3(q.x, 0.0, q.y))
		for r in range(c.x - 1, c.x + 2):
			for cc in range(c.y - 1, c.y + 2):
				if r < 0 or r >= ROWS or cc < 0 or cc >= COLS:
					continue
				if h_blocked(r, cc):
					q = _push_out(q, Rect2(X0 + cc * CELL - WALL_T * 0.5, Z_TOP - r * CELL - WALL_T * 0.5, CELL + WALL_T, WALL_T), radius)
				if v_blocked(r, cc):
					q = _push_out(q, Rect2(X0 + cc * CELL - WALL_T * 0.5, Z_TOP - (r + 1) * CELL - WALL_T * 0.5, WALL_T, CELL + WALL_T), radius)
				if r == c.x + 1 and h_blocked(r + 1, cc):
					q = _push_out(q, Rect2(X0 + cc * CELL - WALL_T * 0.5, Z_TOP - (r + 1) * CELL - WALL_T * 0.5, CELL + WALL_T, WALL_T), radius)
				if cc == c.y + 1 and v_blocked(r, cc + 1):
					q = _push_out(q, Rect2(X0 + (cc + 1) * CELL - WALL_T * 0.5, Z_TOP - (r + 1) * CELL - WALL_T * 0.5, WALL_T, CELL + WALL_T), radius)
				var pr = _prop_rects.get(_ci(r, cc))
				if pr != null:
					for rect: Rect2 in pr:
						q = _push_out(q, rect, radius)
	var cell := cell_of(Vector3(q.x, 0.0, q.y))
	if not is_open(cell.x, cell.y):
		var n := _nearest_open(Vector3(q.x, 0.0, q.y))
		var np := nav_point[_ci(n.x, n.y)]
		q = np
	return Vector3(q.x, p.y, q.y)

static func _push_out(q: Vector2, rect: Rect2, radius: float) -> Vector2:
	var g := rect.grow(radius)
	if not g.has_point(q):
		return q
	var dl := q.x - g.position.x
	var dr := g.end.x - q.x
	var dt := q.y - g.position.y
	var db := g.end.y - q.y
	var m := minf(minf(dl, dr), minf(dt, db))
	if m == dl:
		q.x = g.position.x - 0.001
	elif m == dr:
		q.x = g.end.x + 0.001
	elif m == dt:
		q.y = g.position.y - 0.001
	else:
		q.y = g.end.y + 0.001
	return q

# ================================================================= build

func build(owner: Node3D, root: Node3D) -> void:
	car = owner
	hall = root
	_rng.seed = 7311
	M.register(root.scale.x)
	_parse()
	nav_point.resize(ROWS * COLS)
	for r in ROWS:
		for c in COLS:
			var cc := cell_center(r, c)
			nav_point[_ci(r, c)] = Vector2(cc.x, cc.z)
	_props_body = StaticBody3D.new()
	_props_body.name = "BackroomsProps"
	hall.add_child(_props_body)
	for s in SMILER_SPOTS:
		dark_cells.append(s)
	_build_floor()
	_build_hull_collision()
	_build_chambers()
	_build_gangways()
	_build_partitions()
	_build_props()
	_build_papers()
	_build_nav_points()
	start_point = cell_center(1, DOOR_COL) + Vector3(0.0, 0.05, 0.6)
	exit_trigger_point = Vector3(0.0, 1.6, exit_door_z - 3.0)

func _commit(k: Kit, shadows: bool, prefix: String, parent: Node3D = null) -> void:
	k.commit(parent if parent != null else hall, shadows, prefix)

func _solid_box(center: Vector3, size: Vector3, body: StaticBody3D = null) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = center
	(body if body != null else _props_body).add_child(cs)

func _prop_rect(center: Vector3, size_x: float, size_z: float, solid: bool = true, height: float = 1.2) -> void:
	var rect := Rect2(center.x - size_x * 0.5, center.z - size_z * 0.5, size_x, size_z)
	var c := cell_of(center)
	for r in range(c.x - 1, c.x + 2):
		for cc in range(c.y - 1, c.y + 2):
			var cr := Rect2(X0 + cc * CELL, Z_TOP - (r + 1) * CELL, CELL, CELL)
			if cr.intersects(rect) and r >= 0 and r < ROWS and cc >= 0 and cc < COLS:
				if not _prop_rects.has(_ci(r, cc)):
					_prop_rects[_ci(r, cc)] = []
				_prop_rects[_ci(r, cc)].append(rect)
	if solid:
		_solid_box(Vector3(center.x, height * 0.5, center.z), Vector3(size_x, height, size_z))

func _light(pos: Vector3, col: Color, energy: float, rng: float, track: bool = true) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.3
	l.shadow_enabled = false
	l.light_specular = 0.35
	hall.add_child(l)
	if track:
		lights.append(l)
		light_base.append(energy)
	return l

# ---------------------------------------------------------------- floor

func _build_floor() -> void:
	var z0 := Z_TOP + 0.6
	var z1 := Z_TOP - ROWS * CELL - 3.4
	var k := Kit.new()
	k.quad(M.CARPET, Vector3(X0 - 0.4, 0.0, z0), Vector3(-X0 + 0.4, 0.0, z0), Vector3(-X0 + 0.4, 0.0, z1), Vector3(X0 - 0.4, 0.0, z1), Vector3.UP, Vector3.RIGHT)
	_commit(k, false, "Carpet")
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	hall.add_child(ground)
	_solid_box(Vector3(0.0, -0.25, (z0 + z1) * 0.5), Vector3(-X0 * 2.0 + 2.0, 0.5, z0 - z1 + 2.0), ground)

## Hull edges merged into runs, one physics box each, set just outside the walkable side so the inner face is on the grid line.
func _build_hull_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "BackroomsHull"
	hall.add_child(body)
	var h := 6.2
	for r in ROWS + 1:
		var c := 0
		while c < COLS:
			if h_edge[r * COLS + c] != HULL:
				c += 1
				continue
			var below := _inside_below(r, c)
			var c1 := c
			while c1 + 1 < COLS and h_edge[r * COLS + c1 + 1] == HULL and _inside_below(r, c1 + 1) == below:
				c1 += 1
			var zl := Z_TOP - r * CELL
			var out := HULL_T * 0.5 if below else -HULL_T * 0.5
			var x0 := X0 + c * CELL - HULL_T
			var x1 := X0 + (c1 + 1) * CELL + HULL_T
			_solid_box(Vector3((x0 + x1) * 0.5, h * 0.5, zl + out), Vector3(x1 - x0, h, HULL_T), body)
			c = c1 + 1
	for c in COLS + 1:
		var r := 0
		while r < ROWS:
			if v_edge[r * (COLS + 1) + c] != HULL:
				r += 1
				continue
			var right := is_open(r, c)
			var r1 := r
			while r1 + 1 < ROWS and v_edge[(r1 + 1) * (COLS + 1) + c] == HULL and is_open(r1 + 1, c) == right:
				r1 += 1
			var xl := X0 + c * CELL
			var out := -HULL_T * 0.5 if right else HULL_T * 0.5
			var za := Z_TOP - r * CELL + HULL_T
			var zb := Z_TOP - (r1 + 1) * CELL - HULL_T
			_solid_box(Vector3(xl + out, h * 0.5, (za + zb) * 0.5), Vector3(HULL_T, h, za - zb), body)
			r = r1 + 1

## Which side of a hull edge is walkable: the cell below (true) or above. Between a chamber and a vestibule, the chamber side.
func _inside_below(r: int, c: int) -> bool:
	if is_open(r, c) and is_open(r - 1, c):
		return chamber_of_row(r) >= 0
	return is_open(r, c)

# ---------------------------------------------------------------- chambers

func _chamber_z(k: int) -> Vector2:
	var r0: int = CHAMBERS[k]
	return Vector2(Z_TOP - r0 * CELL, Z_TOP - (r0 + CHAMBER_ROWS) * CELL)

func _build_chambers() -> void:
	for k in 3:
		_build_chamber(k)

func _build_chamber(k: int) -> void:
	var zz := _chamber_z(k)
	var zt := zz.x
	var zb := zz.y
	var xw := -X0
	var shell := Kit.new()
	var high := Kit.new() # everything above the partitions: no shadows (the key light comes from above)
	var steel_dark := Color(0.3, 0.31, 0.29)
	# --- side walls: wallpaper to the tray line, painted band above; baseboard.
	for s: float in [-1.0, 1.0]:
		var xi := s * xw
		shell.tint = Color(1, 1, 1)
		shell.box(M.WALLPAPER, Vector3(xi + s * 0.15, 2.1, (zt + zb) * 0.5), Vector3(0.3, 4.2, zt - zb + 0.6), Basis.IDENTITY, 0, 0.0)
		high.tint = Color(0.36, 0.34, 0.27)
		high.box(M.PAINTED, Vector3(xi + s * 0.15, 4.9, (zt + zb) * 0.5), Vector3(0.3, 1.4, zt - zb + 0.6), Basis.IDENTITY, 0, 0.0)
		shell.tint = Color(1, 1, 1)
		shell.box(M.BASEBOARD, Vector3(xi - s * 0.015, 0.06, (zt + zb) * 0.5), Vector3(0.03, 0.12, zt - zb), Basis.IDENTITY, 0, 0.005)
	# --- end walls with the bulkhead doorway in the middle.
	for e in 2:
		var zl := zt if e == 0 else zb
		var outz := 0.15 if e == 0 else -0.15
		var dw := CELL * 0.5
		for s: float in [-1.0, 1.0]:
			var xa := s * dw
			var xb := s * (xw + 0.3)
			shell.tint = Color(1, 1, 1)
			shell.box(M.WALLPAPER, Vector3((xa + xb) * 0.5, 2.1, zl + outz), Vector3(absf(xb - xa), 4.2, 0.3), Basis.IDENTITY, 0, 0.0)
			high.tint = Color(0.36, 0.34, 0.27)
			high.box(M.PAINTED, Vector3((xa + xb) * 0.5, 4.9, zl + outz), Vector3(absf(xb - xa), 1.4, 0.3), Basis.IDENTITY, 0, 0.0)
			shell.tint = Color(1, 1, 1)
			shell.box(M.BASEBOARD, Vector3((xa + xb) * 0.5 - s * 0.15, 0.06, zl - outz * 0.1), Vector3(absf(xb - xa) - 0.3, 0.12, 0.03), Basis.IDENTITY, 0, 0.005)
		shell.tint = Color(0.36, 0.34, 0.27)
		shell.box(M.PAINTED, Vector3(0.0, (DOOR_H + CEIL_Y) * 0.5, zl + outz), Vector3(CELL, CEIL_Y - DOOR_H, 0.3), Basis.IDENTITY, 0, 0.0)
		# Close the end of the service bay recess above the ceiling line.
		high.tint = Color(0.22, 0.22, 0.21)
		high.box(M.PAINTED, Vector3(0.0, CEIL_Y + 0.65, zl + outz), Vector3(BAY_HW * 2.0 + 0.1, 1.3, 0.3), Basis.IDENTITY, 0, 0.0)
		if k == 2 and e == 1:
			_exit_door(shell, zl)
		else:
			_bulkhead_frame(shell, zl, -1.0 if e == 0 else 1.0, k, e)
		# Upper rail trim with alternating cyan / magenta neon along the end wall.
		high.tint = steel_dark
		var inz := -0.06 if e == 0 else 0.06
		for s: float in [-1.0, 1.0]:
			high.box(M.STEEL, Vector3(s * (xw + 1.3) * 0.5, 4.22, zl + inz), Vector3(xw - 1.6, 0.1, 0.12), Basis.IDENTITY, 0, 0.01)
			var seg := 0
			var x := 2.2
			while x + 2.2 < xw - 0.4:
				var nm: StringName = M.NEON_CYAN if (seg + e + k) % 2 == 0 else M.NEON_MAGENTA
				high.cyl(nm, Vector3(s * x, 4.33, zl + inz * 1.6), Vector3(s * (x + 2.0), 4.33, zl + inz * 1.6), 0.028, 0.028, 6)
				x += 2.45
				seg += 1
	# --- service bay down the middle of the ceiling: fascia, high dark grating, beams and sagging cables.
	high.tint = Color(0.22, 0.22, 0.21)
	for s: float in [-1.0, 1.0]:
		high.box(M.PAINTED, Vector3(s * BAY_HW, CEIL_Y + 0.55, (zt + zb) * 0.5), Vector3(0.04, 1.1, zt - zb), Basis.IDENTITY, 0, 0.0)
	high.tint = Color(1, 1, 1)
	high.quad(M.GRATE_X, Vector3(-BAY_HW, CEIL_Y + 1.1, zt), Vector3(BAY_HW, CEIL_Y + 1.1, zt), Vector3(BAY_HW, CEIL_Y + 1.1, zb), Vector3(-BAY_HW, CEIL_Y + 1.1, zb), Vector3.DOWN, Vector3.RIGHT)
	high.quad(M.VOID, Vector3(-BAY_HW, CEIL_Y + 1.25, zt), Vector3(BAY_HW, CEIL_Y + 1.25, zt), Vector3(BAY_HW, CEIL_Y + 1.25, zb), Vector3(-BAY_HW, CEIL_Y + 1.25, zb), Vector3.DOWN, Vector3.RIGHT)
	for s: float in [-1.0, 1.0]:
		high.tint = Color(0.08, 0.08, 0.08) if s < 0.0 else Color(0.32, 0.12, 0.08)
		var pts := PackedVector3Array()
		var nseg := 18
		for i in nseg + 1:
			var f := float(i) / nseg
			var z := lerpf(zt, zb, f)
			pts.append(Vector3(s * 0.6, CEIL_Y + 0.95 - absf(sin(f * PI * 4.0)) * 0.3, z))
		high.tube(M.RUBBER, pts, 0.035, 0.035, 5)
	# --- ceiling tiles on both sides of the bay.
	high.tint = Color(1, 1, 1)
	for s: float in [-1.0, 1.0]:
		var xa := s * BAY_HW
		var xb := s * xw
		high.quad(M.CEILING, Vector3(xa, CEIL_Y, zt), Vector3(xb, CEIL_Y, zt), Vector3(xb, CEIL_Y, zb), Vector3(xa, CEIL_Y, zb), Vector3.DOWN, Vector3.RIGHT)
	# --- steel: transverse I-beams every 2 cells with wall columns and knee braces, longitudinal beams at the bay edges.
	var zb_list: Array[float] = []
	for i in range(1, CHAMBER_ROWS, 2):
		zb_list.append(zt - i * CELL)
	for z in zb_list:
		_i_beam_x(high, -xw, xw, z, CEIL_Y - 0.42, steel_dark)
		for s: float in [-1.0, 1.0]:
			_column(shell, Vector3(s * (xw - 0.12), 0.0, z), steel_dark, s)
			high.tint = steel_dark
			high.beam(M.STEEL, Vector3(s * (xw - 0.2), CEIL_Y - 1.5, z), Vector3(s * (xw - 1.3), CEIL_Y - 0.42, z), 0.12, 0.1, 0.01)
			_prop_rect(Vector3(s * (xw - 0.14), 0.0, z), 0.28, 0.34, true, 3.0)
	for s: float in [-1.0, 1.0]:
		_i_beam_z(high, s * BAY_HW, zt, zb, CEIL_Y - 0.3, steel_dark)
		_i_beam_z(high, s * 8.0, zt, zb, CEIL_Y - 0.22, steel_dark)
	# --- pipe trays with neon lips along both side walls, hangers, conduits down to electrical boxes, handrails, doors.
	for s: float in [-1.0, 1.0]:
		_pipe_run(high, s, zt, zb, k)
		_wall_dressing(shell, s, zt, zb, zb_list, k)
	_commit(shell, true, "Chamber%d" % k)
	_commit(high, false, "ChamberHigh%d" % k)
	_build_troffers(k, zt, zb)
	_build_grates(k, zt, zb)

func _i_beam_x(k: Kit, x0: float, x1: float, z: float, y: float, col: Color) -> void:
	k.tint = col
	k.box(M.STEEL, Vector3((x0 + x1) * 0.5, y + 0.02, z), Vector3(x1 - x0, 0.04, 0.26), Basis.IDENTITY, 0, 0.008)
	k.box(M.STEEL, Vector3((x0 + x1) * 0.5, y + 0.21, z), Vector3(x1 - x0, 0.34, 0.03), Basis.IDENTITY, 0, 0.004)
	k.box(M.STEEL, Vector3((x0 + x1) * 0.5, y + 0.40, z), Vector3(x1 - x0, 0.04, 0.26), Basis.IDENTITY, 0, 0.008)
	var x := x0 + 0.6
	while x < x1 - 0.4:
		k.box(M.STEEL, Vector3(x, y + 0.21, z), Vector3(0.012, 0.34, 0.24), Basis.IDENTITY, 0, 0.003)
		x += 1.3

func _i_beam_z(k: Kit, x: float, z0: float, z1: float, y: float, col: Color) -> void:
	k.tint = col
	var zc := (z0 + z1) * 0.5
	var l := absf(z0 - z1)
	k.box(M.STEEL, Vector3(x, y + 0.02, zc), Vector3(0.22, 0.04, l), Basis.IDENTITY, 2, 0.008)
	k.box(M.STEEL, Vector3(x, y + 0.15, zc), Vector3(0.03, 0.24, l), Basis.IDENTITY, 2, 0.004)
	k.box(M.STEEL, Vector3(x, y + 0.28, zc), Vector3(0.22, 0.04, l), Basis.IDENTITY, 2, 0.008)

func _column(k: Kit, base: Vector3, col: Color, s: float) -> void:
	k.tint = col
	var h := CEIL_Y - 0.4
	k.box(M.STEEL, base + Vector3(-s * 0.1, h * 0.5, 0.0), Vector3(0.03, h, 0.3), Basis.IDENTITY, 1, 0.005)
	k.box(M.STEEL, base + Vector3(0.0, h * 0.5, 0.0), Vector3(0.22, h, 0.03), Basis.IDENTITY, 1, 0.004)
	k.box(M.STEEL, base + Vector3(s * 0.1, h * 0.5, 0.0), Vector3(0.03, h, 0.3), Basis.IDENTITY, 1, 0.005)
	k.box(M.STEEL, base + Vector3(0.0, 0.04, 0.0), Vector3(0.3, 0.08, 0.4), Basis.IDENTITY, 0, 0.01)
	for i in 5:
		k.tint = col * 1.15
		k.ball(M.STEEL, base + Vector3(s * 0.12, 0.06, -0.15 + i * 0.075), Vector3(0.016, 0.012, 0.016), 6, 3)

## Ribbed bulkhead frame around a chamber doorway; `facing` = -1 looks down the car (entry side), +1 looks back.
func _bulkhead_frame(k: Kit, zl: float, facing: float, chamber: int, end: int) -> void:
	var col := Color(0.38, 0.39, 0.38)
	var hw := CELL * 0.5
	var zf := zl + facing * 0.02
	# The airlock you came in through wears hazard chevrons, as in the plan; the links between chambers are plain steel.
	var hazard := chamber == 0 and end == 0
	var jm: StringName = M.HAZARD if hazard else M.STEEL
	for s: float in [-1.0, 1.0]:
		k.tint = Color(1, 1, 1) if hazard else col
		k.box(jm, Vector3(s * (hw + 0.17), DOOR_H * 0.5 + 0.1, zf), Vector3(0.34, DOOR_H + 0.2, 0.5), Basis.IDENTITY, 1, 0.03)
		k.tint = col
		for i in 6:
			k.box(M.STEEL, Vector3(s * (hw + 0.17), 0.35 + i * 0.52, zf + facing * 0.26), Vector3(0.38, 0.06, 0.04), Basis.IDENTITY, 0, 0.01)
	k.tint = Color(1, 1, 1) if hazard else col
	k.box(jm, Vector3(0.0, DOOR_H + 0.18, zf), Vector3(CELL + 0.68, 0.36, 0.5), Basis.IDENTITY, 0, 0.03)
	for s: float in [-1.0, 1.0]:
		_prop_rect(Vector3(s * (hw + 0.17), 0.0, zl), 0.34, 0.5, true, DOOR_H)
	k.tint = Color(0.12, 0.12, 0.12)
	k.box(M.STEEL, Vector3(0.0, 0.012, zl), Vector3(CELL + 0.1, 0.024, 0.55), Basis.IDENTITY, 0, 0.006)
	# Indicator lamps either side (pink-red like the plan), with a cage.
	for s: float in [-1.0, 1.0]:
		var lp := Vector3(s * (hw + 0.17), 2.35, zf + facing * 0.27)
		k.tint = Color(1, 1, 1)
		k.box(M.LAMP_AMBER if hazard else M.LAMP_RED, lp, Vector3(0.12, 0.2, 0.04), Basis.IDENTITY, 0, 0.01)
		k.tint = Color(0.15, 0.15, 0.15)
		for j in 3:
			k.box(M.STEEL, lp + Vector3(0.0, -0.09 + j * 0.09, facing * 0.03), Vector3(0.15, 0.012, 0.012), Basis.IDENTITY, 0, 0.0)
	_light(Vector3(0.0, 2.6, zl + facing * 0.6), Color(1.0, 0.62, 0.25) if hazard else Color(1.0, 0.45, 0.55), 0.55, 3.2)

func _pipe_run(k: Kit, s: float, zt: float, zb: float, chamber: int) -> void:
	var xw := -X0
	var l := zt - zb
	var zc := (zt + zb) * 0.5
	# Tray: sloped bottom plate from the wall out to a vertical lip.
	var a := Vector3(s * xw, 4.18, 0.0)
	var b := Vector3(s * (xw - 1.35), 4.55, 0.0)
	var mid := (a + b) * 0.5
	var ang := atan2(b.y - a.y, absf(b.x - a.x)) * -s
	k.tint = Color(0.34, 0.34, 0.32)
	k.box(M.PAINTED, Vector3(mid.x, mid.y, zc), Vector3(a.distance_to(b), 0.035, l), Basis(Vector3.BACK, ang), 0, 0.005)
	k.box(M.PAINTED, Vector3(s * (xw - 1.37), 4.72, zc), Vector3(0.035, 0.36, l), Basis.IDENTITY, 2, 0.005)
	# Neon in short tubes along the underside of the lip, cyan / magenta alternating.
	var z := zt - 0.25
	var seg := chamber
	while z - 2.2 > zb:
		var nm: StringName = M.NEON_CYAN if seg % 2 == 0 else M.NEON_MAGENTA
		k.cyl(nm, Vector3(s * (xw - 1.33), 4.52, z), Vector3(s * (xw - 1.33), 4.52, z - 2.15), 0.026, 0.026, 6)
		k.tint = Color(0.2, 0.2, 0.2)
		k.box(M.STEEL, Vector3(s * (xw - 1.33), 4.56, z - 0.05), Vector3(0.06, 0.05, 0.06), Basis.IDENTITY, 0, 0.005)
		k.box(M.STEEL, Vector3(s * (xw - 1.33), 4.56, z - 2.1), Vector3(0.06, 0.05, 0.06), Basis.IDENTITY, 0, 0.005)
		var lc := Color(0.25, 0.9, 1.0) if seg % 2 == 0 else Color(1.0, 0.3, 0.85)
		if seg % 2 == chamber % 2:
			_light(Vector3(s * (xw - 1.5), 4.3, z - 1.1), lc, 0.45, 3.6)
		z -= 2.6
		seg += 1
	# The pipe bundle: different bores and paints, sitting in the tray and above it.
	var runs := [
		[0.13, 0.25, 4.42, Color(0.32, 0.3, 0.27)],
		[0.09, 0.55, 4.43, Color(0.42, 0.22, 0.12)],
		[0.07, 0.82, 4.5, Color(0.24, 0.3, 0.25)],
		[0.11, 0.45, 4.78, Color(0.5, 0.5, 0.48)],
		[0.05, 1.05, 4.62, Color(0.12, 0.12, 0.12)],
		[0.16, 0.35, 5.18, Color(0.3, 0.29, 0.26)],
		[0.06, 0.9, 5.3, Color(0.55, 0.35, 0.15)],
	]
	for p in runs:
		var r: float = p[0]
		var x: float = s * (xw - float(p[1]))
		var y: float = p[2]
		k.tint = p[3]
		k.cyl(M.STEEL, Vector3(x, y, zt), Vector3(x, y, zb), r, r, 10, false)
		var zf := zt - 1.7 - _rng.randf() * 1.0
		while zf > zb + 0.5:
			k.cyl(M.STEEL, Vector3(x, y, zf + 0.04), Vector3(x, y, zf - 0.04), r * 1.32, r * 1.32, 10, true)
			zf -= 3.9
	# A valve with a red handwheel on the biggest pipe.
	var vz := zt - 5.0 - chamber * 2.0
	k.tint = Color(0.32, 0.3, 0.27)
	k.box(M.STEEL, Vector3(s * (xw - 0.25), 4.42, vz), Vector3(0.32, 0.32, 0.36), Basis.IDENTITY, 0, 0.03)
	k.cyl(M.STEEL, Vector3(s * (xw - 0.25), 4.58, vz), Vector3(s * (xw - 0.25), 4.82, vz), 0.035, 0.035, 8)
	k.tint = Color(0.55, 0.08, 0.06)
	k.ring(M.PAINTED, Vector3(s * (xw - 0.25), 4.84, vz), Vector3.UP, 0.16, 0.018, 14, 5)
	# Hangers from the ceiling every two cells.
	k.tint = Color(0.25, 0.25, 0.24)
	var zh := zt - 1.3
	while zh > zb:
		for hx: float in [0.12, 1.2]:
			k.cyl(M.STEEL, Vector3(s * (xw - hx), CEIL_Y, zh), Vector3(s * (xw - hx), 4.2 + hx * 0.27, zh), 0.012, 0.012, 5, false)
		k.box(M.STEEL, Vector3(s * (xw - 0.66), 5.42, zh), Vector3(1.3, 0.05, 0.05), Basis.IDENTITY, 0, 0.005)
		zh -= CELL * 2.0

## Handrails, doors and electrical boxes on one side wall (shadow-casting layer).
func _wall_dressing(k: Kit, s: float, zt: float, zb: float, columns: Array[float], chamber: int) -> void:
	var xw := -X0
	var xi := s * xw
	# Doors: two per side, in the cells that sit between columns.
	var door_z: Array[float] = []
	for cz: int in [[1, 5], [2, 6], [0, 4]][chamber]:
		door_z.append(zt - (cz + 0.5) * CELL)
	for dz in door_z:
		var zz := dz + (0.3 if s > 0 else -0.3)
		k.tint = Color(0.27, 0.22, 0.15)
		k.box(M.PAINTED, Vector3(xi - s * 0.04, 1.17, zz), Vector3(0.08, 2.34, 1.24), Basis.IDENTITY, 1, 0.012)
		k.tint = Color(0.16, 0.14, 0.11)
		k.box(M.DOOR_LEAF, Vector3(xi - s * 0.07, 1.1, zz), Vector3(0.05, 2.16, 1.0), Basis.IDENTITY, 1, 0.01)
		k.tint = Color(0.3, 0.3, 0.3)
		k.box(M.DOOR_LEAF, Vector3(xi - s * 0.1, 1.06, zz + 0.36), Vector3(0.03, 0.03, 0.14), Basis.IDENTITY, 0, 0.005)
		k.tint = Color(0.1, 0.1, 0.1)
		k.box(M.STEEL, Vector3(xi - s * 0.1, 1.85, zz), Vector3(0.02, 0.22, 0.5), Basis.IDENTITY, 0, 0.004)
	# Electrical boxes with conduit up to the tray, near the first door and mid wall.
	var box_z: Array[float] = [door_z[0] - (0.82 if s > 0 else -0.82), zt - 4.0 * CELL - 0.5]
	for bz in box_z:
		k.tint = Color(0.44, 0.45, 0.42)
		k.box(M.PAINTED, Vector3(xi - s * 0.09, 1.65, bz), Vector3(0.18, 0.62, 0.44), Basis.IDENTITY, 1, 0.02)
		k.tint = Color(0.3, 0.31, 0.29)
		k.box(M.PAINTED, Vector3(xi - s * 0.185, 1.65, bz), Vector3(0.012, 0.56, 0.38), Basis.IDENTITY, 1, 0.003)
		k.tint = Color(1, 1, 1)
		k.box(M.LAMP_RED, Vector3(xi - s * 0.19, 1.86, bz + 0.12), Vector3(0.012, 0.035, 0.035), Basis.IDENTITY, 0, 0.0)
		k.tint = Color(0.38, 0.38, 0.36)
		k.cyl(M.STEEL, Vector3(xi - s * 0.08, 1.96, bz - 0.1), Vector3(xi - s * 0.08, 4.2, bz - 0.1), 0.025, 0.025, 6)
		k.cyl(M.STEEL, Vector3(xi - s * 0.08, 0.1, bz + 0.12), Vector3(xi - s * 0.08, 1.34, bz + 0.12), 0.02, 0.02, 6)
		k.tint = Color(0.5, 0.35, 0.12)
		k.box(M.PAINTED, Vector3(xi - s * 0.2, 1.98, bz - 0.12), Vector3(0.01, 0.06, 0.1), Basis.IDENTITY, 0, 0.0)
	# Handrail at 1 m, broken at the columns and the doors.
	var cuts: Array[Vector2] = []
	for cz in columns:
		cuts.append(Vector2(cz - 0.3, cz + 0.3))
	for dz in door_z:
		var zz := dz + (0.3 if s > 0 else -0.3)
		cuts.append(Vector2(zz - 0.75, zz + 0.75))
	for bz in box_z:
		cuts.append(Vector2(bz - 0.35, bz + 0.35))
	var segs: Array[Vector2] = [Vector2(zb + 0.4, zt - 0.4)]
	for cut in cuts:
		var nxt: Array[Vector2] = []
		for sg in segs:
			if cut.y <= sg.x or cut.x >= sg.y:
				nxt.append(sg)
			else:
				if cut.x - sg.x > 0.5:
					nxt.append(Vector2(sg.x, cut.x))
				if sg.y - cut.y > 0.5:
					nxt.append(Vector2(cut.y, sg.y))
		segs = nxt
	for sg in segs:
		k.tint = Color(0.7, 0.7, 0.7)
		k.cyl(M.CHROME, Vector3(xi - s * 0.1, 1.0, sg.y), Vector3(xi - s * 0.1, 1.0, sg.x), 0.028, 0.028, 8, true)
		var zz := sg.y - 0.1
		while zz > sg.x:
			k.tint = Color(0.5, 0.5, 0.5)
			k.box(M.CHROME, Vector3(xi - s * 0.05, 0.94, zz), Vector3(0.1, 0.03, 0.03), Basis.IDENTITY, 0, 0.004)
			zz -= 1.3

func _build_troffers(k: int, zt: float, zb: float) -> void:
	var frame := Kit.new()
	var xs := [-9.61, -4.03, 4.03, 9.61]
	var lens_xf: Array[Transform3D] = []
	var lens_cd: Array[Color] = []
	var z := zt - 1.9
	var row := 0
	var faulty_pick: Array = [[1, 2], [2, 0], [3, 3]][k]
	while z > zb + 1.2:
		var zs := roundf(z / TILE) * TILE
		for i in xs.size():
			var p := Vector3(xs[i], CEIL_Y - 0.012, zs)
			frame.tint = Color(0.78, 0.77, 0.72)
			frame.box(M.PAINTED, p + Vector3(0.0, 0.0, 0.0), Vector3(0.68, 0.035, 1.3), Basis.IDENTITY, 0, 0.008)
			var dead := false
			for dc in dark_cells:
				if chamber_of_row(dc.x) == k and Vector2(p.x, p.z).distance_to(Vector2(cell_center(dc.x, dc.y).x, cell_center(dc.x, dc.y).z)) < 4.2:
					dead = true
			if row == faulty_pick[0] and i == faulty_pick[1] and not dead:
				_faulty_panel(p)
				continue
			lens_xf.append(Transform3D(Basis.IDENTITY, p + Vector3(0.0, -0.02, 0.0)))
			lens_cd.append(Color(1.0 if dead else 0.0, _rng.randf(), 0.0, 0.0))
		for s: float in [-1.0, 1.0]:
			_light(Vector3(s * 6.8, CEIL_Y - 0.75, zs), Color(1.0, 0.94, 0.76), 1.15, 8.5)
		z -= 3.72
		row += 1
	_commit(frame, false, "TrofferFrames%d" % k)
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.6, 1.22)
	pm.material = M.panel_light(2.6, Vector2(0.6, 1.22))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = pm
	mm.instance_count = lens_xf.size()
	for i in lens_xf.size():
		mm.set_instance_transform(i, lens_xf[i])
		mm.set_instance_custom_data(i, lens_cd[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Troffers%d" % k
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hall.add_child(mmi)

func _faulty_panel(p: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.6, 1.22)
	var mat := M.panel_light(2.6, Vector2(0.6, 1.22))
	pm.material = mat
	mi.mesh = pm
	mi.position = p + Vector3(0.0, -0.02, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hall.add_child(mi)
	var l := _light(p + Vector3(0.0, -0.6, 0.0), Color(1.0, 0.95, 0.8), 0.9, 5.5, false)
	faulty.append({"mat": mat, "light": l, "base": 0.9, "seed": _rng.randf() * 10.0})

func _build_grates(k: int, zt: float, zb: float) -> void:
	var g := Kit.new()
	var xw := -X0
	for s: float in [-1.0, 1.0]:
		var xc := s * (xw - 0.62)
		_grate(g, M.GRATE_Z, Vector3(xc, 0.0, (zt + zb) * 0.5), Vector2(0.62, zt - zb - 1.0))
	for e in 2:
		var zc := zt - 0.9 if e == 0 else zb + 0.9
		_grate(g, M.GRATE_X, Vector3(0.0, 0.0, zc), Vector2(CELL * 1.5, 0.66))
	var extra: Array = [[Vector2i(3, 3), Vector2i(5, 7)], [Vector2i(4, 5), Vector2i(1, 2)], [Vector2i(2, 6), Vector2i(4, 2)]][k]
	for cell: Vector2i in extra:
		var r: int = CHAMBERS[k] + cell.x
		var c := cell_center(r, cell.y)
		var along_z := not v_blocked(r, cell.y) or not v_blocked(r, cell.y + 1)
		if along_z:
			_grate(g, M.GRATE_X, c, Vector2(1.6, 0.56))
		else:
			_grate(g, M.GRATE_Z, c, Vector2(0.56, 1.6))
	_commit(g, false, "Grates%d" % k)

## Recessed floor grate: slatted top over a dark channel, steel angle frame. size = (x, z).
func _grate(k: Kit, mat: StringName, c: Vector3, size: Vector2) -> void:
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	k.tint = Color(1, 1, 1)
	k.quad(mat, Vector3(c.x - hx, 0.006, c.z - hz), Vector3(c.x + hx, 0.006, c.z - hz), Vector3(c.x + hx, 0.006, c.z + hz), Vector3(c.x - hx, 0.006, c.z + hz), Vector3.UP, Vector3.RIGHT)
	k.tint = Color(0.26, 0.26, 0.25)
	k.box(M.STEEL, Vector3(c.x - hx - 0.03, 0.008, c.z), Vector3(0.06, 0.016, size.y + 0.12), Basis.IDENTITY, 2, 0.004)
	k.box(M.STEEL, Vector3(c.x + hx + 0.03, 0.008, c.z), Vector3(0.06, 0.016, size.y + 0.12), Basis.IDENTITY, 2, 0.004)
	k.box(M.STEEL, Vector3(c.x, 0.008, c.z - hz - 0.03), Vector3(size.x, 0.016, 0.06), Basis.IDENTITY, 0, 0.004)
	k.box(M.STEEL, Vector3(c.x, 0.008, c.z + hz + 0.03), Vector3(size.x, 0.016, 0.06), Basis.IDENTITY, 0, 0.004)

# ---------------------------------------------------------------- gangways (the connecting-car passages)

## Every way between two spaces is a train gangway, as in the plan: the one you came in by (its far airlock is sealed behind
## you), the two bellows between the chambers, and the one past the EXIT door (its far airlock is the next car's). Each has
## steel collar drums bolted to the bulkheads, black accordion bellows with steel hoops between them, a jumper cable sagging
## along the roof, a two-plate diamond-tread bridge over the coupling gap, a caged lamp and haze. The two end airlocks have
## portholes: through them the bellows run on into the dark toward the neighbouring car, with a light far down that is not
## always on. How hazy and how restless all of this is comes from `mystery` (the car's connecting_car_mystery_intensity).
func _build_gangways() -> void:
	var z_in := Z_TOP - CHAMBERS[0] * CELL
	_gangway(Z_TOP, z_in, "GangwayIn", true, false)
	for ci in 2:
		var zt := Z_TOP - int(CONNECTORS[ci]) * CELL
		_gangway(zt, zt - 2.0 * CELL, "Gangway%d" % ci, false, false)
	var z_out := Z_TOP - ROWS * CELL
	_gangway(exit_door_z, z_out, "GangwayOut", false, true)
	_far_airlock(Z_TOP, 1.0, true, "AirlockIn")
	_far_airlock(z_out, -1.0, false, "AirlockOut")
	for k in 3:
		var zz := _chamber_z(k)
		_dust(Vector3(0.0, 2.2, (zz.x + zz.y) * 0.5), Vector3(-X0 - 0.5, 2.0, (zz.x - zz.y) * 0.5 - 0.3), 260)

## Angle where a bellows ring of radius r meets the floor (right side); the arc runs from there over the top to PI - it.
func _gw_a0(r: float) -> float:
	return -asin(clampf(GW_CY / r, 0.0, 1.0))

func _gw_pt(a: float, r: float, z: float) -> Vector3:
	return Vector3(cos(a) * r, GW_CY + sin(a) * r, z)

func _gw_arc(r: float, z: float, n: int) -> PackedVector3Array:
	var a0 := _gw_a0(r)
	var out := PackedVector3Array()
	for i in n + 1:
		out.append(_gw_pt(lerpf(a0, PI - a0, float(i) / n), r, z))
	return out

## One gangway from z_a down to z_b (z_a > z_b). `far_a` / `far_b`: that end is a far airlock, not a chamber bulkhead.
func _gangway(z_a: float, z_b: float, nm: String, far_a: bool, far_b: bool) -> void:
	var k := Kit.new()
	# Chamber bulkheads are 0.3 thick on the chamber side of the grid line; far airlocks sit on the line itself.
	var ca := z_a - (0.05 if far_a else 0.3)
	var cb := z_b + (0.05 if far_b else 0.3)
	if not far_a:
		_collar_plate(k, ca, 1.0)
		_bulk_plate(k, ca - 0.004, GW_R - 0.04, CELL * 0.5, DOOR_H, -1.0)
	if not far_b:
		_collar_plate(k, cb, -1.0)
		_bulk_plate(k, cb + 0.004, GW_R - 0.04, CELL * 0.5, DOOR_H, 1.0)
	_collar(k, ca, -1.0)
	_collar(k, cb, 1.0)
	var ba := ca - 0.55
	var bb := cb + 0.55
	_bellows(k, ba, bb)
	# Jumper cable sagging along the roof from collar to collar, and a thinner one on the other side.
	for s: float in [1.0, -1.0]:
		var x := 0.55 * s
		var top := GW_CY + sqrt(GW_R * GW_R - x * x) - 0.12
		k.tint = Color(0.06, 0.06, 0.06) if s > 0.0 else Color(0.2, 0.08, 0.05)
		k.tube(M.RUBBER, Kit.sag_line(Vector3(x, top, ca - 0.2), Vector3(x, top, cb + 0.2), 0.22 if s > 0.0 else 0.32, 14), 0.032 if s > 0.0 else 0.018, -1.0, 6)
	_footplates(k, ca, cb)
	# Caged lamp in the roof, halfway.
	var zm := (z_a + z_b) * 0.5
	var ly := GW_CY + GW_R - 0.08
	k.tint = Color(0.18, 0.18, 0.17)
	k.box(M.STEEL, Vector3(0.0, ly, zm), Vector3(0.3, 0.06, 0.3), Basis.IDENTITY, 0, 0.01)
	k.tint = Color(1, 1, 1)
	k.ball(M.LAMP_AMBER, Vector3(0.0, ly - 0.12, zm), Vector3(0.06, 0.08, 0.06), 10, 6)
	k.tint = Color(0.12, 0.12, 0.12)
	for i in 4:
		var a := i * PI * 0.5 + PI * 0.25
		k.cyl(M.STEEL, Vector3(cos(a) * 0.1, ly - 0.02, zm + sin(a) * 0.1), Vector3(cos(a) * 0.08, ly - 0.22, zm + sin(a) * 0.08), 0.007, 0.007, 4, false)
	k.ring(M.STEEL, Vector3(0.0, ly - 0.14, zm), Vector3.UP, 0.09, 0.007, 12, 4)
	_commit(k, true, nm)
	var l := _light(Vector3(0.0, ly - 0.35, zm), Color(1.0, 0.78, 0.5), 0.85, 5.2, false)
	gangway_lights.append({"light": l, "base": 0.85, "phase": absf(zm) * 0.37, "far": false})
	_haze(Vector3(0.0, 1.55, zm), Vector3(GW_R * 2.0, 3.1, absf(z_a - z_b)), 1.0)
	_dust(Vector3(0.0, 1.5, zm), Vector3(1.2, 1.3, absf(z_a - z_b) * 0.5 - 0.3), 70)

## Steel collar drum: the bellows bolt onto it. Inner band, a heavy flange ring at each end with bolts, grab handles.
## `dir` = which way along z the drum runs from z0.
func _collar(k: Kit, z0: float, dir: float) -> void:
	var z1 := z0 + dir * 0.55
	var n := GW_SIDES
	var r := GW_R - 0.04
	var pa := _gw_arc(r, z0, n)
	var pb := _gw_arc(r, z1, n)
	k.tint = Color(0.33, 0.34, 0.33)
	for i in n:
		var mid := (pa[i] + pa[i + 1]) * 0.5
		var nrm := Vector3(-mid.x, GW_CY - mid.y, 0.0).normalized()
		k.quad(M.STEEL, pa[i], pa[i + 1], pb[i + 1], pb[i], nrm, Vector3.BACK)
	# Annular face where the bellows (wider) bolt on: closes the drum off so nothing outside the gangway shows round its rim.
	var face_in := _gw_arc(r, z1, n)
	var face_out := _gw_arc(GW_R + 0.16, z1, n)
	k.tint = Color(0.24, 0.25, 0.24)
	for i in n:
		k.quad(M.STEEL, face_in[i], face_in[i + 1], face_out[i + 1], face_out[i], Vector3(0.0, 0.0, dir), Vector3.RIGHT)
	k.tint = Color(0.26, 0.27, 0.26)
	for zf: float in [z0 + dir * 0.08, z1 - dir * 0.04]:
		var ring := _gw_arc(r - 0.05, zf, n)
		k.tube(M.STEEL, ring, 0.055, -1.0, 6)
		var a0 := _gw_a0(r - 0.1)
		for j in 13:
			var a := lerpf(a0 + 0.12, PI - a0 - 0.12, j / 12.0)
			k.ball(M.STEEL, _gw_pt(a, r - 0.11, zf), Vector3(0.022, 0.022, 0.016), 6, 3)
	k.tint = Color(0.62, 0.63, 0.6)
	for s: float in [-1.0, 1.0]:
		var x := s * 1.72
		var zc := (z0 + z1) * 0.5
		k.cyl(M.CHROME, Vector3(x, 0.85, zc), Vector3(x, 1.65, zc), 0.022, 0.022, 8, true)
		k.cyl(M.CHROME, Vector3(x, 0.85, zc), Vector3(x + s * 0.12, 0.85, zc), 0.02, 0.02, 6, false)
		k.cyl(M.CHROME, Vector3(x, 1.65, zc), Vector3(x + s * 0.1, 1.65, zc), 0.02, 0.02, 6, false)

## Bulkhead face plate round a collar, behind a chamber doorway: fills between the round gangway and the square opening.
## `facing` = which way along z it faces (toward the chamber).
func _collar_plate(k: Kit, z: float, facing: float) -> void:
	var n := GW_SIDES
	var inner := _gw_arc(GW_R - 0.04, z, n)
	var w := 2.2
	var top := 3.6
	k.tint = Color(0.3, 0.31, 0.3)
	for i in n:
		var o: Array[Vector3] = []
		for j in [i, i + 1]:
			var p: Vector3 = inner[j]
			var d := Vector3(p.x, p.y - GW_CY, 0.0).normalized()
			var t := 99.0
			if absf(d.x) > 0.001:
				t = minf(t, w / absf(d.x))
			if d.y > 0.001:
				t = minf(t, (top - GW_CY) / d.y)
			elif d.y < -0.001:
				t = minf(t, GW_CY / -d.y)
			o.append(Vector3(d.x * t, GW_CY + d.y * t, z))
		k.quad(M.STEEL, inner[i], inner[i + 1], o[1], o[0], Vector3(0.0, 0.0, facing), Vector3.RIGHT)

## Flat steel plate inside a gangway ring of radius r, around a doorway |x| < hw, y < h, on z, facing `facing` along z.
func _bulk_plate(k: Kit, z: float, r: float, hw: float, h: float, facing: float) -> void:
	var n := GW_SIDES * 2
	var ring := _gw_arc(r, z, n)
	for i in n:
		var o: Array[Vector3] = []
		for j in [i, i + 1]:
			var p: Vector3 = ring[j]
			var d := Vector3(p.x, p.y - GW_CY, 0.0).normalized()
			var t := r
			if absf(d.x) > 0.001:
				t = minf(t, hw / absf(d.x))
			if d.y > 0.001:
				t = minf(t, (h - GW_CY) / d.y)
			elif d.y < -0.001:
				t = minf(t, GW_CY / -d.y)
			o.append(Vector3(d.x * t, GW_CY + d.y * t, z))
		k.quad(M.STEEL, ring[i], ring[i + 1], o[1], o[0], Vector3(0.0, 0.0, facing), Vector3.RIGHT)

## Accordion bellows between two collars, a fold every `pitch` metres, a steel hoop every fourth fold.
func _bellows(k: Kit, z0: float, z1: float, pitch: float = 0.15) -> void:
	var folds := maxi(int(roundf(absf(z0 - z1) / pitch)), 2)
	var dz := (z1 - z0) / folds
	var n := GW_SIDES
	var depth := 0.11
	for i in folds:
		var za := z0 + dz * i
		var zb := za + dz
		var ra := GW_R + (0.0 if i % 2 == 0 else depth)
		var rb := GW_R + (depth if i % 2 == 0 else 0.0)
		var pa := _gw_arc(ra, za, n)
		var pb := _gw_arc(rb, zb, n)
		# Crest-to-valley faces darker than valley-to-crest (dust settles on the faces turned to the lamp).
		k.tint = Color(0.62, 0.6, 0.56) if i % 2 == 0 else Color(1, 1, 1)
		for j in n:
			var e1 := pa[j + 1] - pa[j]
			var e2 := pb[j] - pa[j]
			var nrm := e1.cross(e2).normalized()
			var mid := (pa[j] + pb[j + 1]) * 0.5
			if nrm.dot(Vector3(0.0, GW_CY, mid.z) - mid) < 0.0:
				nrm = -nrm
			k.quad(M.BELLOWS, pa[j], pa[j + 1], pb[j + 1], pb[j], nrm, Vector3.BACK)
		if i % 4 == 2:
			k.tint = Color(0.2, 0.21, 0.21)
			k.tube(M.STEEL, _gw_arc(GW_R - 0.02, za, n), 0.03, -1.0, 5)

## Two diamond-plate bridge plates meeting over the coupling (the upper one overlapping), hinge pin, hazard edges at both ends,
## and the dark gap down each side where the floor of one car ends and the next begins.
func _footplates(k: Kit, za: float, zb: float) -> void:
	var zm := (za + zb) * 0.5
	var hw := 1.26
	k.tint = Color(1, 1, 1)
	k.box(M.TREAD, Vector3(0.0, 0.03, (za + zm - 0.1) * 0.5), Vector3(hw * 2.0, 0.03, absf(za - zm) - 0.1), Basis.IDENTITY, 2, 0.008)
	k.box(M.TREAD, Vector3(0.0, 0.045, (zb + zm + 0.12) * 0.5), Vector3(hw * 2.0 - 0.04, 0.03, absf(zb - zm) + 0.12), Basis.IDENTITY, 2, 0.008)
	k.tint = Color(0.24, 0.24, 0.23)
	k.cyl(M.STEEL, Vector3(-hw + 0.08, 0.05, zm + 0.06), Vector3(hw - 0.08, 0.05, zm + 0.06), 0.022, 0.022, 8, true)
	for s: float in [-1.0, 1.0]:
		k.box(M.STEEL, Vector3(s * (hw - 0.18), 0.06, zm + 0.06), Vector3(0.16, 0.05, 0.1), Basis.IDENTITY, 0, 0.01)
	k.tint = Color(1, 1, 1)
	for zz: float in [za - 0.16, zb + 0.16]:
		k.box(M.HAZARD, Vector3(0.0, 0.064, zz), Vector3(hw * 2.0 - 0.1, 0.006, 0.18), Basis.IDENTITY, 0, 0.0)
	var gx := sqrt(GW_R * GW_R - GW_CY * GW_CY) + 0.08
	for s: float in [-1.0, 1.0]:
		k.quad(M.VOID, Vector3(s * hw, 0.006, za), Vector3(s * gx, 0.006, za), Vector3(s * gx, 0.006, zb), Vector3(s * hw, 0.006, zb), Vector3.UP, Vector3.RIGHT)
		k.tint = Color(0.18, 0.18, 0.17)
		k.box(M.STEEL, Vector3(s * (hw + 0.02), 0.03, zm), Vector3(0.04, 0.06, absf(za - zb)), Basis.IDENTITY, 2, 0.005)
		k.tint = Color(1, 1, 1)

## End airlock on the grid line z: a round steel bulkhead with a two-leaf door (portholes), sealed. `out` = which way along z is
## outside the car. Beyond it the bellows run on toward the neighbouring car: seen only through the portholes.
func _far_airlock(z: float, out: float, hazard: bool, nm: String) -> void:
	var k := Kit.new()
	var dw := 0.92
	var dh := 2.72
	var face := z - out * 0.06
	# Bulkhead plate: between the round gangway and the door opening.
	k.tint = Color(0.3, 0.31, 0.3)
	_bulk_plate(k, face, GW_R + 0.12, dw, dh, -out)
	# Door frame: hazard chevrons on the way you came in, plain steel on the next car's.
	var fm: StringName = M.HAZARD if hazard else M.STEEL
	k.tint = Color(1, 1, 1) if hazard else Color(0.36, 0.37, 0.36)
	for s: float in [-1.0, 1.0]:
		k.box(fm, Vector3(s * (dw + 0.09), dh * 0.5, face - out * 0.06), Vector3(0.18, dh + 0.18, 0.14), Basis.IDENTITY, 1, 0.02)
	k.box(fm, Vector3(0.0, dh + 0.09, face - out * 0.06), Vector3(dw * 2.0 + 0.36, 0.18, 0.14), Basis.IDENTITY, 0, 0.02)
	# Leaves, each with a porthole (a real hole, ring frame, smoked glass) and a locking bar across both.
	for s: float in [-1.0, 1.0]:
		var cx := s * dw * 0.5
		var lz := z
		var win := 0.17
		var wy := 1.72
		k.tint = Color(0.4, 0.41, 0.4)
		var hx := dw * 0.5
		k.box(M.DOOR_LEAF, Vector3(cx, (wy - win) * 0.5, lz), Vector3(dw - 0.02, wy - win, 0.08), Basis.IDENTITY, 1, 0.01)
		k.box(M.DOOR_LEAF, Vector3(cx, (wy + win + dh) * 0.5, lz), Vector3(dw - 0.02, dh - wy - win, 0.08), Basis.IDENTITY, 1, 0.01)
		k.box(M.DOOR_LEAF, Vector3(cx - (hx + win) * 0.5 + 0.005, wy, lz), Vector3(hx - win - 0.01, win * 2.0, 0.08), Basis.IDENTITY, 1, 0.005)
		k.box(M.DOOR_LEAF, Vector3(cx + (hx + win) * 0.5 - 0.005, wy, lz), Vector3(hx - win - 0.01, win * 2.0, 0.08), Basis.IDENTITY, 1, 0.005)
		k.tint = Color(0.22, 0.23, 0.22)
		k.ring(M.STEEL, Vector3(cx, wy, lz - out * 0.05), Vector3(0.0, 0.0, 1.0), win + 0.02, 0.035, 18, 6)
		for i in 4:
			k.box(M.DOOR_LEAF, Vector3(cx, 0.3 + i * 0.32, lz - out * 0.05), Vector3(dw - 0.24, 0.04, 0.025), Basis.IDENTITY, 0, 0.006)
		var glass := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(win * 2.0, win * 2.0)
		glass.mesh = qm
		glass.material_override = M.get_mat(M.GLASS)
		glass.position = Vector3(cx, wy, lz)
		glass.rotation.y = 0.0 if out < 0.0 else PI
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hall.add_child(glass)
	k.tint = Color(0.28, 0.28, 0.27)
	k.box(M.STEEL, Vector3(0.0, 1.1, z - out * 0.07), Vector3(dw * 1.7, 0.08, 0.05), Basis.IDENTITY, 0, 0.01)
	for s: float in [-1.0, 1.0]:
		k.box(M.STEEL, Vector3(s * dw * 0.85, 1.1, z - out * 0.08), Vector3(0.1, 0.16, 0.07), Basis.IDENTITY, 0, 0.01)
	# A small status lamp above the door: amber on the way in (sealed), red on the next car's (not ours to open).
	k.tint = Color(1, 1, 1)
	k.box(M.LAMP_AMBER if hazard else M.LAMP_RED, Vector3(0.0, dh + 0.32, face - out * 0.08), Vector3(0.2, 0.1, 0.06), Basis.IDENTITY, 0, 0.01)
	_light(Vector3(0.0, dh + 0.2, face - out * 0.5), Color(1.0, 0.62, 0.25) if hazard else Color(1.0, 0.3, 0.32), 0.4, 2.6)
	# Beyond the portholes: the bellows going on, a footplate, a lamp far down, and the neighbour's door.
	var far := z + out * 11.0
	_bellows(k, z + out * 0.12, far, 0.17)
	k.tint = Color(1, 1, 1)
	k.box(M.TREAD, Vector3(0.0, 0.03, (z + far) * 0.5), Vector3(3.1, 0.03, 11.0), Basis.IDENTITY, 2, 0.008)
	var end := _gw_arc(GW_R + 0.12, far, GW_SIDES)
	k.tint = Color(0.18, 0.18, 0.18)
	var hub := Vector3(0.0, GW_CY, far)
	for i in GW_SIDES:
		k.quad(M.STEEL, end[i], end[i + 1], hub, hub, Vector3(0.0, 0.0, -out), Vector3.RIGHT)
	k.quad(M.STEEL, end[GW_SIDES], end[0], hub, hub, Vector3(0.0, 0.0, -out), Vector3.RIGHT)
	k.tint = Color(0.28, 0.27, 0.25)
	k.box(M.DOOR_LEAF, Vector3(0.0, 1.3, far - out * 0.05), Vector3(1.5, 2.6, 0.06), Basis.IDENTITY, 1, 0.01)
	k.tint = Color(1, 1, 1)
	k.box(M.LAMP_AMBER, Vector3(0.0, 1.75, far - out * 0.09), Vector3(0.22, 0.22, 0.01), Basis.IDENTITY, 0, 0.0)
	_commit(k, false, nm)
	var lamp := _light(Vector3(0.0, 2.6, z + out * 7.5), Color(1.0, 0.8, 0.52), 0.55, 4.5, false)
	gangway_lights.append({"light": lamp, "base": 0.55, "phase": absf(z) * 0.21, "far": true})
	_haze(Vector3(0.0, 1.55, (z + far) * 0.5), Vector3(GW_R * 2.0, 3.1, 11.0), 2.2)

## A box of haze (volumetric fog) filling a passage; thicker with `mystery`. Needs the car's environment to run volumetric fog.
func _haze(center: Vector3, size: Vector3, thickness: float) -> void:
	if mystery <= 0.01:
		return
	var fv := FogVolume.new()
	fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	fv.size = size
	fv.position = center
	var fm := FogMaterial.new()
	fm.density = 0.11 * mystery * thickness
	fm.albedo = Color(0.82, 0.76, 0.6)
	fm.edge_fade = 0.25
	fv.material = fm
	hall.add_child(fv)

## Dust hanging in the still air, barely drifting: specks only where light catches them. Count scales with `mystery`.
func _dust(center: Vector3, half: Vector3, amount: int) -> void:
	var n := int(roundf(amount * mystery))
	if n <= 0:
		return
	var p := GPUParticles3D.new()
	p.amount = n
	p.lifetime = 16.0
	p.preprocess = 16.0
	p.randomness = 1.0
	p.visibility_aabb = AABB(-half - Vector3.ONE, (half + Vector3.ONE) * 2.0)
	p.position = center
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = half
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.005
	pm.initial_velocity_max = 0.04
	pm.gravity = Vector3(0.0, -0.004, 0.0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.15
	pm.turbulence_noise_scale = 6.0
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.add_point(0.8, Color(1, 1, 1, 1))
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	pm.color_ramp = gt
	p.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.008, 0.008)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.5, 0.46, 0.36, 0.35)
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.4
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 9.0
	mat.distance_fade_max_distance = 3.0
	qm.material = mat
	p.draw_pass_1 = qm
	hall.add_child(p)

## The EXIT: a heavy two-leaf steel door in the far bulkhead of the last chamber (the green-lit door in both pictures), green lamps
## either side, a lit EXIT box sign above. The leaves slide into the bulkhead on unlock; the gangway to the next car is behind.
func _exit_door(k: Kit, zl: float) -> void:
	exit_door_z = zl
	var hw := CELL * 0.5
	k.tint = Color(0.36, 0.37, 0.37)
	for s: float in [-1.0, 1.0]:
		k.box(M.STEEL, Vector3(s * (hw + 0.2), DOOR_H * 0.5, zl + 0.1), Vector3(0.4, DOOR_H, 0.34), Basis.IDENTITY, 1, 0.03)
		k.tint = Color(1, 1, 1)
		k.box(M.LAMP_GREEN, Vector3(s * (hw + 0.2), 2.2, zl + 0.28), Vector3(0.14, 0.24, 0.04), Basis.IDENTITY, 0, 0.01)
		k.box(M.LAMP_GREEN, Vector3(s * (hw + 0.2), 1.6, zl + 0.28), Vector3(0.14, 0.24, 0.04), Basis.IDENTITY, 0, 0.01)
		k.tint = Color(0.36, 0.37, 0.37)
		_prop_rect(Vector3(s * (hw + 0.2), 0.0, zl + 0.1), 0.4, 0.34, true, DOOR_H)
	k.box(M.STEEL, Vector3(0.0, DOOR_H + 0.15, zl + 0.1), Vector3(CELL + 0.8, 0.3, 0.34), Basis.IDENTITY, 0, 0.03)
	k.tint = Color(0.12, 0.12, 0.12)
	k.box(M.STEEL, Vector3(0.0, 0.012, zl), Vector3(CELL + 0.1, 0.024, 0.55), Basis.IDENTITY, 0, 0.006)
	# EXIT box sign.
	k.tint = Color(0.85, 0.85, 0.82)
	k.box(M.PAINTED, Vector3(0.0, DOOR_H + 0.62, zl + 0.16), Vector3(1.0, 0.4, 0.14), Basis.IDENTITY, 0, 0.02)
	k.tint = Color(1, 1, 1)
	k.box(M.SIGN_GREEN, Vector3(0.0, DOOR_H + 0.62, zl + 0.235), Vector3(0.9, 0.32, 0.01), Basis.IDENTITY, 0, 0.0)
	exit_sign_anchor = Node3D.new()
	exit_sign_anchor.position = Vector3(0.0, DOOR_H + 0.62, zl + 0.25)
	hall.add_child(exit_sign_anchor)
	exit_lamps.append(_light(Vector3(0.0, DOOR_H + 0.4, zl + 0.8), Color(0.3, 1.0, 0.45), 0.9, 4.0, false))
	# Status lamp strip under the lintel (red while locked).
	exit_status_mat = StandardMaterial3D.new()
	exit_status_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	exit_status_mat.albedo_color = Color(2.4, 0.25, 0.2)
	var strip := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(CELL - 0.2, 0.05, 0.03)
	strip.mesh = bm
	strip.material_override = exit_status_mat
	strip.position = Vector3(0.0, DOOR_H - 0.06, zl + 0.2)
	hall.add_child(strip)
	# Leaves (moving: their own nodes, object-space paint), in the bulkhead's plane so they slide away inside it.
	for s: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.name = "ExitLeaf%s" % ("L" if s < 0.0 else "R")
		leaf.position = Vector3(s * hw * 0.5, 0.0, zl - 0.15)
		hall.add_child(leaf)
		var lk := Kit.new()
		lk.tint = Color(0.42, 0.44, 0.43)
		lk.box(M.DOOR_LEAF, Vector3(0.0, DOOR_H * 0.5, 0.0), Vector3(hw, DOOR_H - 0.04, 0.14), Basis.IDENTITY, 1, 0.02)
		for i in 4:
			lk.box(M.DOOR_LEAF, Vector3(0.0, 0.35 + i * 0.75, 0.08), Vector3(hw - 0.2, 0.06, 0.03), Basis.IDENTITY, 0, 0.01)
		lk.tint = Color(0.3, 0.31, 0.3)
		lk.ring(M.DOOR_LEAF, Vector3(-s * 0.2, 1.85, 0.085), Vector3.BACK, 0.2, 0.035, 16, 6)
		lk.tint = Color(1, 1, 1)
		lk.box(M.LAMP_GREEN, Vector3(-s * 0.2, 1.85, 0.06), Vector3(0.26, 0.26, 0.01), Basis(Vector3.BACK, PI * 0.25), 0, 0.0)
		lk.commit(leaf, true, "ExitLeaf")
		exit_leaves.append(leaf)
	exit_lamps.append(_light(Vector3(0.0, 2.2, zl - 1.2), Color(0.6, 1.0, 0.7), 0.0, 3.6, false))

func open_exit(tw: Tween) -> void:
	var hw := CELL * 0.5
	for leaf in exit_leaves:
		var s := -1.0 if leaf.name.ends_with("L") else 1.0
		tw.tween_property(leaf, "position:x", s * (hw * 1.5 + 0.05), 2.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if exit_status_mat != null:
		tw.tween_property(exit_status_mat, "albedo_color", Color(0.4, 2.4, 0.7), 0.6)
	if exit_lamps.size() > 1:
		tw.tween_property(exit_lamps[1], "light_energy", 0.7, 1.6)

# ---------------------------------------------------------------- partitions

func _build_partitions() -> void:
	var k := Kit.new()
	var L := CELL
	k.tint = Color(1, 1, 1)
	k.box(M.PARTITION, Vector3(0.0, (WALL_H - 0.06) * 0.5 + 0.01, 0.0), Vector3(L - 0.27, WALL_H - 0.08, WALL_T), Basis.IDENTITY, 0, 0.012)
	k.tint = Color(1, 1, 1)
	k.box(M.TRIM, Vector3(0.0, WALL_H - 0.03, 0.0), Vector3(L - 0.26, 0.06, WALL_T + 0.04), Basis.IDENTITY, 0, 0.01)
	k.box(M.BASEBOARD, Vector3(0.0, 0.05, 0.0), Vector3(L - 0.26, 0.1, WALL_T + 0.025), Basis.IDENTITY, 0, 0.006)
	var panel_mesh := k.one_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = panel_mesh
	mm.instance_count = walls.size()
	var bodies := Node3D.new()
	bodies.name = "BackroomsWalls"
	hall.add_child(bodies)
	var posts := {}
	for i in walls.size():
		var w := walls[i]
		var c := wall_center(w)
		var b := Basis.IDENTITY if w["h"] else Basis(Vector3.UP, PI * 0.5)
		mm.set_instance_transform(i, Transform3D(b, c))
		mm.set_instance_custom_data(i, Color(0.0, _rng.randf(), _rng.randf_range(0.35, 1.0), 0.0))
		w["mm"] = i
		var body := StaticBody3D.new()
		body.name = "BackroomsWall_%s_%d_%d" % ["h" if w["h"] else "v", w["r"], w["c"]]
		body.add_to_group("backrooms_wall")
		body.set_meta("backrooms_wall_index", i)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(CELL + WALL_T, WALL_H, WALL_T)
		cs.shape = sh
		cs.position = Vector3(0.0, WALL_H * 0.5, 0.0)
		body.add_child(cs)
		body.transform = Transform3D(b, c)
		bodies.add_child(body)
		w["body"] = body
		w["shape"] = cs
		var ends := [c - b.x * CELL * 0.5, c + b.x * CELL * 0.5]
		for e: Vector3 in ends:
			posts[Vector2i(roundi(e.x * 10.0), roundi(e.z * 10.0))] = e
	partition_mm = mm
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "PartitionPanels"
	mmi.multimesh = mm
	hall.add_child(mmi)
	# Posts where panels meet, and where a partition butts into the hull.
	var pk := Kit.new()
	pk.tint = Color(1, 1, 1)
	pk.box(M.WALLPAPER, Vector3(0.0, WALL_H * 0.5 - 0.02, 0.0), Vector3(0.27, WALL_H - 0.04, 0.27), Basis.IDENTITY, 0, 0.015)
	pk.box(M.TRIM, Vector3(0.0, WALL_H - 0.02, 0.0), Vector3(0.31, 0.07, 0.31), Basis.IDENTITY, 0, 0.012)
	pk.box(M.BASEBOARD, Vector3(0.0, 0.05, 0.0), Vector3(0.29, 0.1, 0.29), Basis.IDENTITY, 0, 0.006)
	var post_mesh := pk.one_mesh()
	var pmm := MultiMesh.new()
	pmm.transform_format = MultiMesh.TRANSFORM_3D
	pmm.mesh = post_mesh
	pmm.instance_count = posts.size()
	var j := 0
	for key in posts:
		pmm.set_instance_transform(j, Transform3D(Basis(Vector3.UP, _rng.randi_range(0, 3) * PI * 0.5), posts[key]))
		j += 1
	var pmi := MultiMeshInstance3D.new()
	pmi.name = "PartitionPosts"
	pmi.multimesh = pmm
	hall.add_child(pmi)

# ---------------------------------------------------------------- props

func _load_models() -> void:
	if ResourceLoader.exists("res://assets/furniture/Desk.fbx"):
		_desk_scene = load("res://assets/furniture/Desk.fbx")
	if ResourceLoader.exists("res://assets/furniture/OfficeChair.fbx"):
		_chair_scene = load("res://assets/furniture/OfficeChair.fbx")

## Instances a furniture model scaled so its footprint's longest side is `size` metres, feet on the floor, materials replaced.
func _furniture(ps: PackedScene, pos: Vector3, yaw: float, size: float, mat_for: Callable, tilt: Basis = Basis.IDENTITY) -> Node3D:
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	var acc: Array = []
	_bounds(inst, Transform3D.IDENTITY, acc)
	if acc.is_empty():
		inst.free()
		return null
	var bb: AABB = acc[0]
	var sc := size / maxf(maxf(bb.size.x, bb.size.z), 0.001)
	var holder := Node3D.new()
	holder.position = pos
	holder.basis = Basis(Vector3.UP, yaw) * tilt
	var inner := Node3D.new()
	inner.scale = Vector3.ONE * sc
	inner.position = -Vector3(bb.get_center().x, bb.position.y, bb.get_center().z) * sc
	inner.add_child(inst)
	holder.add_child(inner)
	hall.add_child(holder)
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		for si in mi.mesh.get_surface_count():
			mi.set_surface_override_material(si, mat_for.call(si, mi.mesh.get_surface_count()))
	holder.set_meta("size", bb.size * sc)
	return holder

func _bounds(node: Node, xf: Transform3D, acc: Array) -> void:
	var cur := xf
	if node is Node3D:
		cur = xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var bb: AABB = cur * (node as MeshInstance3D).get_aabb()
		if acc.is_empty():
			acc.append(bb)
		else:
			acc[0] = (acc[0] as AABB).merge(bb)
	for c in node.get_children():
		_bounds(c, cur, acc)

## Which side of cell (r, c) has a solid wall to set a prop against: 0 = +z (up), 1 = -z, 2 = -x, 3 = +x. Hull first.
func _wall_side(r: int, c: int) -> int:
	var sides := [[h_edge[r * COLS + c], 0], [h_edge[(r + 1) * COLS + c], 1], [v_edge[r * (COLS + 1) + c], 2], [v_edge[r * (COLS + 1) + c + 1], 3]]
	for want in [HULL, PART]:
		var opts: Array[int] = []
		for s in sides:
			if s[0] == want:
				opts.append(s[1])
		if not opts.is_empty():
			return opts[_rng.randi() % opts.size()]
	return -1

func _mark_propped(r: int, c: int, side: int) -> void:
	var key: Vector3i
	match side:
		0: key = Vector3i(1, r, c)
		1: key = Vector3i(1, r + 1, c)
		2: key = Vector3i(0, r, c)
		_: key = Vector3i(0, r, c + 1)
	if _wall_of.has(key):
		walls[_wall_of[key]]["propped"] = true

static func _side_dir(side: int) -> Vector3:
	return [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(1, 0, 0)][side]

func _build_props() -> void:
	_load_models()
	var k := Kit.new()
	var wood := M.get_mat(M.WOOD)
	var plastic := StandardMaterial3D.new()
	plastic.albedo_color = Color(0.09, 0.085, 0.08)
	plastic.roughness = 0.55
	var fabric := StandardMaterial3D.new()
	fabric.albedo_color = Color(0.2, 0.17, 0.13)
	fabric.roughness = 0.95
	for r in ROWS:
		for c in COLS:
			var ch := props[_ci(r, c)]
			if ch == 32:
				continue
			var cc := cell_center(r, c)
			match String.chr(ch):
				"D":
					_desk_set(k, r, c, cc, wood, plastic, fabric)
				"C":
					_cabinets(k, r, c, cc)
				"B":
					_boxes(k, r, c, cc)
				"X":
					_wreckage(k, r, c, cc)
	_commit(k, true, "Props")
	_dark_alcoves()

func _desk_set(k: Kit, r: int, c: int, cc: Vector3, wood: Material, plastic: Material, fabric: Material) -> void:
	var side := _wall_side(r, c)
	var dir := _side_dir(side) if side >= 0 else Vector3(0, 0, 1)
	if side >= 0:
		_mark_propped(r, c, side)
	var yaw := atan2(-dir.x, -dir.z)
	var depth := 0.75
	var width := 1.5
	var along := Vector3(dir.z, 0.0, -dir.x)
	var slide := along * _rng.randf_range(-0.35, 0.35)
	var dpos := cc + dir * (CELL * 0.5 - WALL_T * 0.5 - depth * 0.5 - 0.04) + slide
	var desk := _furniture(_desk_scene, dpos, yaw + PI, width, func(_i: int, _n: int) -> Material: return wood)
	var top_y := 0.76
	if desk != null:
		var sz: Vector3 = desk.get_meta("size")
		top_y = sz.y
	else:
		k.tint = Color(0.5, 0.33, 0.2)
		k.box(M.PAINTED, dpos + Vector3(0, 0.74, 0), Vector3(width, 0.04, depth).rotated(Vector3.UP, yaw).abs(), Basis.IDENTITY, 0, 0.01)
	var fx := Vector3(absf(along.x) * width + absf(dir.x) * depth, 0.0, absf(along.z) * width + absf(dir.z) * depth)
	_prop_rect(dpos, fx.x, fx.z, true, top_y)
	# CRT monitor (some knocked over), keyboard, paper stacks.
	var mon := dpos + dir * 0.12 + along * _rng.randf_range(-0.3, 0.3) + Vector3(0, top_y, 0)
	var fallen := _rng.randf() < 0.3
	var mb := Basis(Vector3.UP, yaw + _rng.randf_range(-0.3, 0.3))
	if fallen:
		mb = mb * Basis(Vector3.RIGHT, -PI * 0.5)
		mon += Vector3(0, -0.1, 0) - dir * 0.15
	k.at(mon, 0.0)
	k.tint = Color(0.62, 0.58, 0.48)
	k.box(M.PLASTIC, Vector3(0, 0.2, 0), Vector3(0.42, 0.36, 0.38), mb, 0, 0.03)
	k.box(M.PLASTIC, Vector3(0, 0.03, 0), Vector3(0.3, 0.06, 0.26), mb, 0, 0.01)
	k.tint = Color(1, 1, 1)
	k.box(M.SCREEN, mb * Vector3(0, 0.21, -0.19), Vector3(0.34, 0.27, 0.01), mb, 0, 0.0)
	k.at(Vector3.ZERO)
	k.tint = Color(0.6, 0.57, 0.5)
	k.box(M.PLASTIC, dpos - dir * 0.2 + Vector3(0, top_y + 0.015, 0), Vector3(0.44, 0.03, 0.15).rotated(Vector3.UP, yaw).abs(), Basis.IDENTITY, 0, 0.005)
	for i in _rng.randi_range(1, 3):
		var pp := dpos + along * _rng.randf_range(-0.6, 0.6) - dir * _rng.randf_range(-0.2, 0.2) + Vector3(0, top_y, 0)
		var h := _rng.randf_range(0.02, 0.12)
		k.tint = Color(0.82, 0.8, 0.72)
		k.box(M.DRYWALL, pp + Vector3(0, h * 0.5, 0), Vector3(0.22, h, 0.3), Basis(Vector3.UP, _rng.randf_range(-0.4, 0.4)), 0, 0.004)
	# Office chair, pushed out or tipped over.
	var chair_pos := dpos - dir * (depth * 0.5 + 0.45) + along * _rng.randf_range(-0.3, 0.3)
	var tipped := _rng.randf() < 0.35
	var tilt := Basis(Vector3.RIGHT, PI * 0.5) if tipped else Basis.IDENTITY
	_furniture(_chair_scene, chair_pos + (Vector3(0, 0.3, 0) if tipped else Vector3.ZERO), yaw + _rng.randf_range(-0.8, 0.8), 0.62, func(i: int, n: int) -> Material: return fabric if i == 0 and n > 1 else plastic, tilt)

func _cabinets(k: Kit, r: int, c: int, cc: Vector3) -> void:
	var side := _wall_side(r, c)
	var dir := _side_dir(side) if side >= 0 else Vector3(0, 0, 1)
	if side >= 0:
		_mark_propped(r, c, side)
	var along := Vector3(dir.z, 0.0, -dir.x)
	var yaw := atan2(dir.x, dir.z)
	var n := _rng.randi_range(2, 3)
	for i in n:
		var p := cc + dir * (CELL * 0.5 - WALL_T * 0.5 - 0.36) + along * ((i - (n - 1) * 0.5) * 0.52)
		var h := 1.32 if i != 1 else 1.0
		var b := Basis(Vector3.UP, yaw)
		k.tint = Color(0.52, 0.5, 0.44) if i % 2 == 0 else Color(0.4, 0.42, 0.4)
		k.box(M.PAINTED, p + Vector3(0, h * 0.5, 0), Vector3(0.48, h, 0.62), b, 1, 0.015)
		var drawers := 4 if h > 1.2 else 3
		for d in drawers:
			var dy := 0.08 + (d + 0.5) * (h - 0.12) / drawers
			var open_d := d == 1 and i == 0
			var out := 0.32 if open_d else 0.0
			k.box(M.PAINTED, p + b * Vector3(0, dy, -0.315 - out), Vector3(0.44, (h - 0.12) / drawers - 0.025, 0.02), b, 0, 0.005)
			k.tint = Color(0.75, 0.75, 0.72)
			k.box(M.CHROME, p + b * Vector3(0, dy + 0.06, -0.335 - out), Vector3(0.12, 0.02, 0.02), b, 0, 0.004)
			k.tint = Color(0.52, 0.5, 0.44) if i % 2 == 0 else Color(0.4, 0.42, 0.4)
			if open_d:
				k.box(M.PAINTED, p + b * Vector3(0, dy - 0.05, -0.3 - out * 0.5), Vector3(0.42, 0.18, out + 0.3), b, 0, 0.005)
				k.tint = Color(0.82, 0.8, 0.7)
				k.box(M.DRYWALL, p + b * Vector3(0, dy + 0.05, -0.3 - out * 0.5), Vector3(0.36, 0.08, out + 0.2), b, 0, 0.003)
	var mid := cc + dir * (CELL * 0.5 - WALL_T * 0.5 - 0.36)
	var fx := absf(along.x) * n * 0.52 + absf(dir.x) * 0.66
	var fz := absf(along.z) * n * 0.52 + absf(dir.z) * 0.66
	_prop_rect(mid, fx, fz, true, 1.32)

func _boxes(k: Kit, r: int, c: int, cc: Vector3) -> void:
	var side := _wall_side(r, c)
	var dir := _side_dir(side) if side >= 0 else Vector3(0, 0, 1)
	if side >= 0:
		_mark_propped(r, c, side)
	var along := Vector3(dir.z, 0.0, -dir.x)
	var base := cc + dir * (CELL * 0.5 - WALL_T * 0.5 - 0.4) + along * 0.5
	var y := 0.0
	var stack := [[0.0, 0.0, Vector3(0.7, 0.5, 0.55)], [0.65, 0.05, Vector3(0.6, 0.45, 0.5)], [0.1, 0.0, Vector3(0.55, 0.4, 0.45)], [-0.6, -0.15, Vector3(0.45, 0.35, 0.4)]]
	for i in stack.size():
		var s: Array = stack[i]
		var sz: Vector3 = s[2]
		var p := base + along * float(s[0]) - dir * float(s[1])
		var py := 0.0
		if i == 2:
			py = 0.5
		var b := Basis(Vector3.UP, atan2(dir.x, dir.z) + _rng.randf_range(-0.25, 0.25))
		k.tint = Color(0.62, 0.45, 0.28) * _rng.randf_range(0.85, 1.1)
		k.box(M.CARDBOARD, p + Vector3(0, py + sz.y * 0.5, 0), sz, b, 0, 0.01)
		k.tint = Color(0.78, 0.66, 0.45)
		k.box(M.CARDBOARD, p + Vector3(0, py + sz.y + 0.002, 0), Vector3(sz.x * 0.18, 0.006, sz.z + 0.004), b, 0, 0.0)
		k.box(M.CARDBOARD, p + b * Vector3(0, 0, -sz.z * 0.5 - 0.002) + Vector3(0, py + sz.y * 0.75, 0), Vector3(sz.x * 0.18, sz.y * 0.5, 0.006), b, 0, 0.0)
		if i == 3:
			k.tint = Color(0.6, 0.44, 0.27)
			k.box(M.CARDBOARD, p + b * Vector3(0, 0, sz.z * 0.5 + 0.12) + Vector3(0, sz.y + 0.05, 0), Vector3(sz.x, 0.01, 0.25), b * Basis(Vector3.RIGHT, 0.9), 0, 0.0)
	var fx := absf(along.x) * 2.0 + absf(dir.x) * 0.7
	var fz := absf(along.z) * 2.0 + absf(dir.z) * 0.7
	_prop_rect(base, fx, fz, true, 0.9)

## Fallen ceiling: a black hole in the tiles above with wires hanging out, tile slabs, drywall chunks, a dropped troffer and dust.
func _wreckage(k: Kit, r: int, c: int, cc: Vector3) -> void:
	var hole := cc + Vector3(_rng.randf_range(-0.4, 0.4), 0.0, _rng.randf_range(-0.4, 0.4))
	var hx := roundf(hole.x / TILE) * TILE
	var hz := roundf(hole.z / TILE) * TILE
	k.tint = Color(1, 1, 1)
	k.quad(M.VOID, Vector3(hx - TILE, CEIL_Y - 0.004, hz - TILE * 0.5), Vector3(hx + TILE, CEIL_Y - 0.004, hz - TILE * 0.5), Vector3(hx + TILE, CEIL_Y - 0.004, hz + TILE * 0.5), Vector3(hx - TILE, CEIL_Y - 0.004, hz + TILE * 0.5), Vector3.DOWN, Vector3.RIGHT)
	for i in 4:
		var top := Vector3(hx + _rng.randf_range(-0.5, 0.5), CEIL_Y, hz + _rng.randf_range(-0.2, 0.2))
		var drop := _rng.randf_range(0.8, 2.2)
		var pts := Kit.smooth(PackedVector3Array([top, top + Vector3(_rng.randf_range(-0.2, 0.2), -drop * 0.5, _rng.randf_range(-0.2, 0.2)), top + Vector3(_rng.randf_range(-0.4, 0.4), -drop, _rng.randf_range(-0.3, 0.3))]), 4)
		k.tint = [Color(0.08, 0.08, 0.08), Color(0.5, 0.08, 0.05), Color(0.6, 0.5, 0.1), Color(0.15, 0.2, 0.4)][i]
		k.tube(M.RUBBER, pts, 0.012, 0.012, 4)
	k.tint = Color(0.7, 0.68, 0.6)
	k.box(M.TILE_BITS, Vector3(hx + 0.3, CEIL_Y - 0.45, hz), Vector3(0.6, 0.015, 0.6), Basis(Vector3.BACK, 1.1), 0, 0.0)
	for i in 9:
		var p := cc + Vector3(_rng.randf_range(-0.9, 0.9), 0.0, _rng.randf_range(-0.9, 0.9))
		var b := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, _rng.randf_range(-0.4, 0.4)) * Basis(Vector3.BACK, _rng.randf_range(-0.3, 0.3))
		if i < 4:
			k.tint = Color(0.78, 0.75, 0.64) * _rng.randf_range(0.8, 1.0)
			k.box(M.TILE_BITS, p + Vector3(0, 0.05, 0), Vector3(_rng.randf_range(0.3, 0.62), 0.016, _rng.randf_range(0.25, 0.62)), b, 0, 0.0)
		else:
			k.tint = Color(0.86, 0.84, 0.8) * _rng.randf_range(0.75, 1.0)
			k.box(M.DRYWALL, p + Vector3(0, 0.06, 0), Vector3(_rng.randf_range(0.12, 0.4), _rng.randf_range(0.04, 0.12), _rng.randf_range(0.1, 0.35)), b, 0, 0.01)
	k.tint = Color(0.78, 0.77, 0.72)
	var tb := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.BACK, 0.35)
	k.box(M.PAINTED, cc + Vector3(0.3, 0.2, -0.3), Vector3(0.68, 0.06, 1.3), tb, 0, 0.008)
	k.tint = Color(0.5, 0.5, 0.48)
	k.box(M.PAINTED, cc + Vector3(0.3, 0.17, -0.3), Vector3(0.6, 0.02, 1.22), tb, 0, 0.0)

## Smiler lairs: the panels above are dead (see _build_troffers) and soot stains spread over the walls and carpet.
func _dark_alcoves() -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(0.0, 0.0, 0.0, 0.92))
	grad.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	grad.add_point(0.55, Color(0.0, 0.0, 0.0, 0.55))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 128
	tex.height = 128
	for s in dark_cells:
		var d := Decal.new()
		d.texture_albedo = tex
		d.size = Vector3(CELL * 1.35, 3.2, CELL * 1.35)
		d.position = cell_center(s.x, s.y) + Vector3(0.0, 1.4, 0.0)
		d.normal_fade = 0.0
		d.upper_fade = 0.05
		d.lower_fade = 0.05
		d.cull_mask = 1
		hall.add_child(d)

# ---------------------------------------------------------------- papers

func _build_papers() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.21, 0.297)
	pm.material = M.paper()
	var xfs: Array[Transform3D] = []
	for r in ROWS:
		for c in COLS:
			if not is_open(r, c):
				continue
			var inside := chamber_of_row(r) >= 0
			var n := _rng.randi_range(0, 7) if inside else _rng.randi_range(0, 1)
			var cc := cell_center(r, c)
			var dr := 0.7 if inside else 0.15
			var drift := Vector3(_rng.randf_range(-dr, dr), 0.0, _rng.randf_range(-dr, dr))
			for i in n:
				var p := cc + drift + Vector3(_rng.randf_range(-0.55, 0.55), 0.0, _rng.randf_range(-0.55, 0.55))
				var b := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, _rng.randf_range(-0.06, 0.06))
				xfs.append(Transform3D(b, p + Vector3(0.0, 0.004 + i * 0.0015, 0.0)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = pm
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_custom_data(i, Color(0.0, _rng.randf(), 0.0, 0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Papers"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hall.add_child(mmi)

## Where creatures aim inside each cell: the centre, unless a prop sits there.
func _build_nav_points() -> void:
	for r in ROWS:
		for c in COLS:
			var pr = _prop_rects.get(_ci(r, c))
			if pr == null:
				continue
			var cc := cell_center(r, c)
			var best := Vector2(cc.x, cc.z)
			var best_d := -1.0
			for ox in [-0.7, 0.0, 0.7]:
				for oz in [-0.7, 0.0, 0.7]:
					var q := Vector2(cc.x + ox, cc.z + oz)
					var dmin := INF
					for rect: Rect2 in pr:
						var cx := clampf(q.x, rect.position.x, rect.end.x)
						var cz := clampf(q.y, rect.position.y, rect.end.y)
						dmin = minf(dmin, q.distance_to(Vector2(cx, cz)))
					dmin -= Vector2(ox, oz).length() * 0.3
					if dmin > best_d:
						best_d = dmin
						best = q
			nav_point[_ci(r, c)] = best
