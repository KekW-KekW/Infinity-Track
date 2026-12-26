extends RefCounted
## Walkable grid of the IKEA / Showroom Car for the Murderous Mannequins, which move by setting their position (no physics body).
## Built once after the car is assembled, straight from the StaticBody3D collision shapes (boxes and cylinders) that stand between
## knee and head height: pod walls, furniture, racks, pallet stacks, counters, turnstiles. Each shape is grown by the mannequin's
## body radius, so a path never brushes through a wall corner. World coordinates (ikea_car_scale already applied).

const CELL := 0.5

var origin := Vector2.ZERO
var w := 0
var h := 0
var _grid := AStarGrid2D.new()

## `area` = world x/z rectangle to cover, `radius` = clearance kept from every solid (metres).
func build(root: Node, area: Rect2, radius: float, y_lo: float = 0.2, y_hi: float = 1.6) -> void:
	origin = area.position
	w = ceili(area.size.x / CELL)
	h = ceili(area.size.y / CELL)
	_grid.region = Rect2i(0, 0, w, h)
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.offset = origin + Vector2(CELL, CELL) * 0.5
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	for n in root.find_children("*", "CollisionShape3D", true, false):
		var cs := n as CollisionShape3D
		if cs.disabled or not (cs.get_parent() is StaticBody3D) or cs.shape == null:
			continue
		_cut(cs, radius, y_lo, y_hi)

func _cut(cs: CollisionShape3D, radius: float, y_lo: float, y_hi: float) -> void:
	var xf := cs.global_transform
	var half := Vector3.ZERO
	var round_r := -1.0
	if cs.shape is BoxShape3D:
		half = (cs.shape as BoxShape3D).size * 0.5
	elif cs.shape is CylinderShape3D:
		var c := cs.shape as CylinderShape3D
		half = Vector3(c.radius, c.height * 0.5, c.radius)
		round_r = c.radius
	else:
		return
	# vertical extent and x/z footprint bounds of the oriented shape
	var lo := INF
	var hi := -INF
	var bmin := Vector2(INF, INF)
	var bmax := Vector2(-INF, -INF)
	for k in 8:
		var p := xf * Vector3(half.x * (1.0 if k & 1 else -1.0), half.y * (1.0 if k & 2 else -1.0), half.z * (1.0 if k & 4 else -1.0))
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
		bmin = Vector2(minf(bmin.x, p.x), minf(bmin.y, p.z))
		bmax = Vector2(maxf(bmax.x, p.x), maxf(bmax.y, p.z))
	if hi < y_lo or lo > y_hi:
		return
	if (bmax - bmin).x > 60.0 and (bmax - bmin).y > 60.0:
		return # the floor slab
	var inv := xf.affine_inverse()
	var sc := xf.basis.get_scale()
	var c0 := cell_of_xz(bmin - Vector2(radius, radius))
	var c1 := cell_of_xz(bmax + Vector2(radius, radius))
	var mid_y := (lo + hi) * 0.5
	for cy in range(maxi(c0.y, 0), mini(c1.y, h - 1) + 1):
		for cx in range(maxi(c0.x, 0), mini(c1.x, w - 1) + 1):
			var wpos := center_of(Vector2i(cx, cy))
			var lp := inv * Vector3(wpos.x, mid_y, wpos.y)
			var rx := radius / maxf(sc.x, 0.001)
			var rz := radius / maxf(sc.z, 0.001)
			var inside := false
			if round_r > 0.0:
				inside = Vector2(lp.x * sc.x, lp.z * sc.z).length() <= round_r * sc.x + radius
			else:
				var dx := maxf(absf(lp.x) - half.x, 0.0) * sc.x
				var dz := maxf(absf(lp.z) - half.z, 0.0) * sc.z
				inside = absf(lp.x) <= half.x + rx and absf(lp.z) <= half.z + rz and Vector2(dx, dz).length() <= radius
			if inside:
				_grid.set_point_solid(Vector2i(cx, cy), true)

func cell_of_xz(p: Vector2) -> Vector2i:
	return Vector2i(floori((p.x - origin.x) / CELL), floori((p.y - origin.y) / CELL))

func cell_of(p: Vector3) -> Vector2i:
	return cell_of_xz(Vector2(p.x, p.z))

func center_of(c: Vector2i) -> Vector2:
	return origin + (Vector2(c) + Vector2(0.5, 0.5)) * CELL

func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < w and c.y < h

func is_free(c: Vector2i) -> bool:
	return in_bounds(c) and not _grid.is_point_solid(c)

func is_free_at(p: Vector3) -> bool:
	return is_free(cell_of(p))

## Closest open cell to `c` (itself if open); Vector2i(-1, -1) if nothing is open nearby.
func nearest_free(c: Vector2i, max_r: int = 10) -> Vector2i:
	if is_free(c):
		return c
	for r in range(1, max_r + 1):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var q := c + Vector2i(dx, dy)
				if is_free(q):
					var d := float(dx * dx + dy * dy)
					if d < best_d:
						best_d = d
						best = q
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)

## True if a straight walk from a to b stays on open cells.
func line_clear(a: Vector3, b: Vector3) -> bool:
	var d := Vector2(b.x - a.x, b.z - a.z)
	var n := maxi(ceili(d.length() / (CELL * 0.5)), 1)
	for i in n + 1:
		var t := float(i) / float(n)
		if not is_free(cell_of_xz(Vector2(a.x, a.z) + d * t)):
			return false
	return true

## Waypoints (world x/z) from `from` to `to`, both snapped to open cells first. Empty if there is no way through.
func path(from: Vector3, to: Vector3) -> PackedVector2Array:
	var a := nearest_free(cell_of(from))
	var b := nearest_free(cell_of(to))
	if a.x < 0 or b.x < 0:
		return PackedVector2Array()
	return _grid.get_point_path(a, b, true)
