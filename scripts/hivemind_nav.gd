extends RefCounted
## Walkable map of the Hivemind car for the Tech-Ticks, which move without physics: a grid over walkways, steps and side bays with the
## bulkheads, brood clusters, barrels and the Host cut out. Handrails and deck edges stay open (ticks climb them) but cost extra, so
## the steps are used when they are close. height() is the surface a tick walks on, with a hump over every rail.

const Builder := preload("res://scripts/hivemind_builder.gd")
const CELL := 0.3
const ORG := Vector2(-14.1, -54.0)
const W := 94
const H := 240
const RAIL_HUMP := 1.02

var _grid := AStarGrid2D.new()
var _blocked := PackedByteArray()
var _height := PackedFloat32Array()

func build(b: Builder, blocks: Array[Dictionary], radius: float) -> void:
	_blocked.resize(W * H)
	_blocked.fill(0)
	_height.resize(W * H)
	_height.fill(Builder.FLOOR)
	var boxes: Array[Rect2] = []
	for d in b.decks:
		var r := Rect2(d[0], Vector2.ZERO)
		for q in d:
			r = r.expand(q)
		boxes.append(r)
	var z0 := Builder.wz(Builder.END_B) + radius + 0.3
	var z1 := Builder.wz(Builder.END_A) - radius - 0.3
	for y in H:
		for x in W:
			var k := y * W + x
			var p := _center(Vector2i(x, y))
			if absf(p.x) > Builder.wall_x(signf(p.x), p.y) - radius or p.y < z0 or p.y > z1:
				_blocked[k] = 1
				continue
			for i in b.decks.size():
				if boxes[i].has_point(p) and Geometry2D.is_point_in_polygon(p, b.decks[i]):
					_height[k] = 0.0
					break
			if _height[k] < -0.01:
				for s in b.ramps:
					var v := p - Vector2(s.c.x, s.c.z)
					var dir := Vector2(s.dir.x, s.dir.z)
					var along := v.dot(dir)
					if along > -0.1 and along < s.run and absf(v.cross(dir)) < s.width * 0.5:
						_height[k] = maxf(_height[k], Builder.FLOOR * clampf(along / s.run, 0.0, 1.0))
	for d in b.solids: # bulkheads and other things that stand on the floor
		var top: float = d.xf.origin.y + d.size.y * 0.5
		var low: float = d.xf.origin.y - d.size.y * 0.5
		if top > 0.3 and low < 1.0 and d.size.x < 12.0 and d.size.z < 12.0:
			_cut(d, radius)
	for d in blocks:
		_cut(d, radius)
	var costly := PackedByteArray()
	costly.resize(W * H)
	for d in b.rails:
		_hump(d, costly)
	_grid.region = Rect2i(0, 0, W, H)
	_grid.cell_size = Vector2.ONE * CELL
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for y in H:
		for x in W:
			if _blocked[y * W + x]:
				_grid.set_point_solid(Vector2i(x, y))
			elif costly[y * W + x]:
				_grid.set_point_weight_scale(Vector2i(x, y), 4.0)

func _local(d: Dictionary, p: Vector2) -> Vector2:
	var xf: Transform3D = d.xf
	var v := p - Vector2(xf.origin.x, xf.origin.z)
	return Vector2(absf(v.dot(Vector2(xf.basis.x.x, xf.basis.x.z).normalized())) - d.size.x * 0.5, absf(v.dot(Vector2(xf.basis.z.x, xf.basis.z.z).normalized())) - d.size.z * 0.5)

func _span(d: Dictionary, grow: float) -> Rect2i:
	var xf: Transform3D = d.xf
	var e := Vector2(absf(xf.basis.x.x) * d.size.x + absf(xf.basis.z.x) * d.size.z, absf(xf.basis.x.z) * d.size.x + absf(xf.basis.z.z) * d.size.z) * 0.5 + Vector2.ONE * grow
	var c := Vector2(xf.origin.x, xf.origin.z)
	var lo := _cell_of(c - e).clamp(Vector2i.ZERO, Vector2i(W - 1, H - 1))
	var hi := _cell_of(c + e).clamp(Vector2i.ZERO, Vector2i(W - 1, H - 1))
	return Rect2i(lo, hi - lo + Vector2i.ONE)

func _cut(d: Dictionary, radius: float) -> void:
	var r := _span(d, radius)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var o := _local(d, _center(Vector2i(x, y))).max(Vector2.ZERO)
			if o.length() < radius:
				_blocked[y * W + x] = 1

func _hump(d: Dictionary, costly: PackedByteArray) -> void:
	var r := _span(d, 0.8)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var o := _local(d, _center(Vector2i(x, y))).max(Vector2.ZERO).length()
			var k := y * W + x
			_height[k] = maxf(_height[k], RAIL_HUMP * smoothstep(0.62, 0.12, o) if o < 0.62 else -9.0)
			if o < 0.5:
				costly[k] = 1

func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(((p - ORG) / CELL).floor())

func _center(c: Vector2i) -> Vector2:
	return ORG + (Vector2(c) + Vector2(0.5, 0.5)) * CELL

func _open(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < W and c.y < H and _blocked[c.y * W + c.x] == 0

func is_free(p: Vector3) -> bool:
	return _open(_cell_of(Vector2(p.x, p.z)))

## Frees the spot of something that is gone (an exploded barrel).
func open_up(p: Vector3, radius: float) -> void:
	var c := _cell_of(Vector2(p.x, p.z))
	var n := int(ceil(radius / CELL))
	for dy in range(-n, n + 1):
		for dx in range(-n, n + 1):
			var q := c + Vector2i(dx, dy)
			if q.x < 0 or q.y < 0 or q.x >= W or q.y >= H:
				continue
			if _center(q).distance_to(Vector2(p.x, p.z)) < radius and absf(_center(q).x) < Builder.wall_x(signf(_center(q).x), _center(q).y) - 0.6:
				_blocked[q.y * W + q.x] = 0
				_grid.set_point_solid(q, false)

## Surface height, smoothly blended between cells.
func height(p: Vector3) -> float:
	var f := (Vector2(p.x, p.z) - ORG) / CELL - Vector2(0.5, 0.5)
	var x := clampi(int(floor(f.x)), 0, W - 2)
	var y := clampi(int(floor(f.y)), 0, H - 2)
	var u := clampf(f.x - x, 0.0, 1.0)
	var v := clampf(f.y - y, 0.0, 1.0)
	var k := y * W + x
	return lerpf(lerpf(_height[k], _height[k + 1], u), lerpf(_height[k + W], _height[k + W + 1], u), v)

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

func clear(a: Vector3, b: Vector3) -> bool:
	var p := Vector2(a.x, a.z)
	var d := Vector2(b.x, b.z) - p
	var n := int(ceil(d.length() / (CELL * 0.8)))
	for k in range(1, n + 1):
		if not _open(_cell_of(p + d * (float(k) / n))):
			return false
	return true

## Flat direction to walk in to get from `a` to `b`.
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
	for k in range(2, mini(path.size(), 18)):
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
