extends "res://scripts/lost_city_nav.gd"
## Walkable grid for the cheat-only Testing Room (testing_room_1.gd): one open rectangle, flat floor at y = 0. Lets the Mutant
## (mutant_boss.gd, which steers with a lost_city_nav.gd grid) be summoned in the Testing Room without the Lost City.

## Opens every cell of `area` (x, z, width, depth) inset by `radius`; everything outside it is blocked.
func build_open(area: Rect2, radius: float) -> void:
	_s = 1.0
	_cell = CELL
	_org = area.position - Vector2.ONE * CELL * 2.0
	_w = int(ceil((area.size.x + CELL * 4.0) / CELL))
	_h = int(ceil((area.size.y + CELL * 4.0) / CELL))
	_blocked.resize(_w * _h)
	_blocked.fill(1)
	var lo := _cell_of(area.position + Vector2.ONE * radius)
	var hi := _cell_of(area.end - Vector2.ONE * radius)
	for y in range(maxi(lo.y, 0), mini(hi.y, _h - 1) + 1):
		for x in range(maxi(lo.x, 0), mini(hi.x, _w - 1) + 1):
			_blocked[y * _w + x] = 0
	_grid.region = Rect2i(0, 0, _w, _h)
	_grid.cell_size = Vector2.ONE * _cell
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for y in _h:
		for x in _w:
			if _blocked[y * _w + x]:
				_grid.set_point_solid(Vector2i(x, y))

func ground(_p: Vector3) -> float:
	return 0.0
