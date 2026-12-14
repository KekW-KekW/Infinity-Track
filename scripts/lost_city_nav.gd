extends RefCounted
## Walkable map of the Lost City for enemies that move without physics: a grid over the streets, side streets and alley with every
## wreck, pier, barrier and wall cut out (from the same boxes the player collides with). Built once per body size by
## lost_city_car_1.gd; lost_city_zombie.gd and mutant_boss.gd steer with it.

const Builder := preload("res://scripts/lost_city_builder.gd")
const CELL := 0.4
## Walkable areas at scale 1: x, z, width, depth.
const AREAS := [
	Rect2(-14.2, -94.8, 28.4, 107.0), # the avenue, gate to starting barricade
	Rect2(-21.4, -10.0, 8.0, 4.9), # alley on the left
	Rect2(-22.6, -49.8, 45.2, 10.6), # under the overpass, both sides
	Rect2(-21.2, -85.3, 42.4, 6.2), # cross street before the gate
]

var _grid := AStarGrid2D.new()
var _s: float = 1.0
var _cell: float = CELL
var _org := Vector2.ZERO
var _w: int = 0
var _h: int = 0
var _blocked := PackedByteArray()

func build(solids: Array[Dictionary], city_scale: float, radius: float) -> void:
	_s = city_scale
	_cell = CELL * _s
	_org = Vector2(-23.0, -97.0) * _s
	_w = int(46.0 / CELL)
	_h = int(112.0 / CELL)
	_blocked.resize(_w * _h)
	_blocked.fill(1)
	for a: Rect2 in AREAS:
		var lo := _cell_of(a.position * _s + Vector2.ONE * radius * 0.5)
		var hi := _cell_of(a.end * _s - Vector2.ONE * radius * 0.5)
		for y in range(maxi(lo.y, 0), mini(hi.y, _h - 1) + 1):
			for x in range(maxi(lo.x, 0), mini(hi.x, _w - 1) + 1):
				_blocked[y * _w + x] = 0
	for d: Dictionary in solids:
		if d.zombies:
			_cut(d, radius)
	_grid.region = Rect2i(0, 0, _w, _h)
	_grid.cell_size = Vector2.ONE * _cell
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for y in _h:
		for x in _w:
			if _blocked[y * _w + x]:
				_grid.set_point_solid(Vector2i(x, y))

func _cut(d: Dictionary, radius: float) -> void:
	var xf: Transform3D = d.xf
	var half: Vector3 = (d.size as Vector3) * 0.5 * _s
	var c := Vector2(xf.origin.x, xf.origin.z) * _s
	var ax := Vector2(xf.basis.x.x, xf.basis.x.z).normalized()
	var az := Vector2(xf.basis.z.x, xf.basis.z.z).normalized()
	var ext := Vector2(absf(ax.x) * half.x + absf(az.x) * half.z, absf(ax.y) * half.x + absf(az.y) * half.z) + Vector2.ONE * radius
	var lo := _cell_of(c - ext)
	var hi := _cell_of(c + ext)
	for y in range(maxi(lo.y, 0), mini(hi.y, _h - 1) + 1):
		for x in range(maxi(lo.x, 0), mini(hi.x, _w - 1) + 1):
			var q := _center(Vector2i(x, y)) - c
			var o := Vector2(maxf(absf(q.dot(ax)) - half.x, 0.0), maxf(absf(q.dot(az)) - half.z, 0.0))
			if o.length() < radius:
				_blocked[y * _w + x] = 1

func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(((p - _org) / _cell).floor())

func _center(c: Vector2i) -> Vector2:
	return _org + (Vector2(c) + Vector2(0.5, 0.5)) * _cell

func _open(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < _w and c.y < _h and _blocked[c.y * _w + c.x] == 0

func is_free(p: Vector3) -> bool:
	return _open(_cell_of(Vector2(p.x, p.z)))

## Closest walkable spot (keeps y).
func nearest_free(p: Vector3) -> Vector3:
	var c := _cell_of(Vector2(p.x, p.z))
	if _open(c):
		return p
	for r in range(1, 40):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var q := c + Vector2i(dx, dy)
				var d := float(dx * dx + dy * dy)
				if d < best_d and _open(q):
					best = q
					best_d = d
		if best.x >= 0:
			var w := _center(best)
			return Vector3(w.x, p.y, w.y)
	return p

## Nothing in the way between two spots?
func clear(a: Vector3, b: Vector3) -> bool:
	var p := Vector2(a.x, a.z)
	var d := Vector2(b.x, b.z) - p
	var n := int(ceil(d.length() / (_cell * 0.8)))
	for k in range(1, n + 1):
		if not _open(_cell_of(p + d * (float(k) / n))):
			return false
	return true

## Flat direction to walk in to get from `a` to `b` around the wrecks.
func dir_to(a: Vector3, b: Vector3) -> Vector3:
	var straight := Vector3(b.x - a.x, 0.0, b.z - a.z)
	if straight.length() < 0.01:
		return Vector3.ZERO
	if clear(a, b):
		return straight.normalized()
	var from := nearest_free(a)
	var to := nearest_free(b)
	var path := _grid.get_id_path(_cell_of(Vector2(from.x, from.z)), _cell_of(Vector2(to.x, to.z)), true)
	if path.size() < 2:
		return straight.normalized()
	var aim := _center(path[1])
	for k in range(2, mini(path.size(), 22)):
		var q := _center(path[k])
		if not clear(a, Vector3(q.x, 0.0, q.y)):
			break
		aim = q
	return Vector3(aim.x - a.x, 0.0, aim.y - a.z).normalized()

## Where a step from `old` to `new` really ends: slides along whatever is in the way.
func slide(old: Vector3, new: Vector3) -> Vector3:
	if is_free(new):
		return new
	if not is_free(old):
		return nearest_free(new)
	var sx := Vector3(new.x, new.y, old.z)
	if is_free(sx):
		return sx
	var sz := Vector3(old.x, new.y, new.z)
	if is_free(sz):
		return sz
	return Vector3(old.x, new.y, old.z)

## Street, rail bed or pavement height under a spot.
func ground(p: Vector3) -> float:
	return Builder.ground_y(p.x / _s, p.z / _s) * _s
