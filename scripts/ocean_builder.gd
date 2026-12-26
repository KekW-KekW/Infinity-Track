extends RefCounted
## Models the Ocean car into a lost_city_meshes kit: a flooded aquarium carriage with ribbed bulkheads, reinforced viewing windows and
## skylights, standing on a seabed that splits into a trench down the middle. ocean_car_1.gd turns `m.areas` into meshes and
## `solids` / `sticks` into colliders. ground(x, z) is the seabed height everything else (player, sharks, plants) keeps above.

const Kit := preload("res://scripts/lost_city_meshes.gd")

const HW := 13.0              # inner half width
const YH := 4.4               # where the straight wall turns into the arch
const RX := 4.8
const RY := 3.7
const TOP := YH + RY
const HX := HW - RX           # half width of the flat roof strip
const END_A := 17.6           # entrance bulkhead
const END_B := -70.4          # EXIT bulkhead
const TUNNEL := 3.2           # airlock depth behind the EXIT bulkhead
const DOOR_W := 2.1
const DOOR_H := 4.3
const RIB0 := 16.0
const BAY := 5.6
const BAYS := 15

## One letter per bay: W viewing window, P portholes, H hull machinery, B torn open to the sea. k = skylight in the roof.
const LEFT := "WPWHWBWWPWHWWPH"
const RIGHT := "PWHWWPWBWWPWHWP"
const ROOF := "k..k.k..k..k.k."

const HULL := Color(0.50, 0.62, 0.66, 0.6)
const HULL2 := Color(0.40, 0.50, 0.55, 0.6)
const RIB := Color(0.36, 0.47, 0.50, 0.85)
const BEAM := Color(0.42, 0.40, 0.38, 1.0)
const FRAME := Color(0.58, 0.60, 0.55, 0.7)
const PIPE := Color(0.30, 0.50, 0.52, 0.8)
const PIPE_R := Color(0.60, 0.33, 0.24, 0.9)
const PIPE_Y := Color(0.66, 0.55, 0.26, 0.6)
const BONE := Color(0.96, 0.92, 0.78, 0.0)
const BRASS := Color(0.80, 0.60, 0.30, 0.0)
const TRAIN := Color(0.42, 0.56, 0.52, 1.0)

var m: Kit
var solids: Array[Dictionary] = []   # {xf, size}
var sticks: Array = []               # [a, b, radius] capsules: bones, columns
var blockers: Array = []             # [centre, radius] places plants stay out of
var lamps: Array = []                # [position, colour, energy, range, flicker]
var vents: Array = []                # [position, strength] bubble streams
var rays: Array = []                 # [top centre, colour] skylight shafts
var chests: Array = []               # [position, up, yaw, pitch, roll, size]
var perches: Array = []              # [position, up] spots on the wrecks where corals grow
static var _noise: FastNoiseLite

# ---------------------------------------------------------------- the seabed

static func nz(x: float, z: float, f: float) -> float:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
		_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		_noise.frequency = 1.0
		_noise.seed = 31
	return _noise.get_noise_2d(x * f, z * f)

static func trench_c(z: float) -> float:
	return 1.5 * sin(z * 0.085 + 0.9) + 0.7 * sin(z * 0.21)

static func trench_w(z: float) -> float:
	return 4.1 + 0.8 * sin(z * 0.17 + 2.0)

static func trench_k(z: float) -> float:
	return (1.0 - smoothstep(-5.0, 6.5, z)) * smoothstep(-64.5, -55.0, z)

static func ground(x: float, z: float) -> float:
	var ends := (1.0 - smoothstep(10.0, 17.0, z)) * smoothstep(-70.0, -63.0, z)
	var ax := absf(x)
	var h := 0.06 * nz(x, z, 0.13) + 0.035 * nz(x, z, 0.5)
	# Rubble and silt piled against the hull.
	var pile := smoothstep(9.9, 13.3, ax + nz(x, z, 0.35) * 1.1)
	h += pile * (0.28 + 0.75 * maxf(nz(signf(x) * 40.0, z, 0.12), 0.0) + 0.25 * nz(x, z, 0.9)) * lerpf(0.35, 1.0, ends)
	# The sea bed pushes in through the two breaches.
	var bz := RIB0 - BAY * (5.5 if x < 0.0 else 7.5)
	var dz := (z - bz) / 3.0
	if absf(dz) < 3.0 and ax > 7.0:
		h += 1.5 * exp(-dz * dz) * smoothstep(8.6, 13.0, ax + nz(x, z, 0.5) * 0.8)
	var k := trench_k(z)
	if k > 0.001 and ax < 9.5:
		var w := trench_w(z) * lerpf(0.55, 1.0, k)
		var d := absf(x - trench_c(z)) + nz(x, z, 0.42) * 0.85 + nz(x, z, 1.1) * 0.28
		var c := 1.0 - smoothstep(w - 2.0, w + 0.3, d)
		c += 0.05 * sin(c * 19.0) * c # ledges
		h -= c * k * (5.0 + 0.55 * nz(x, z, 0.2) + 0.2 * nz(x, z, 0.8))
		h += 0.16 * k * exp(-pow((d - w - 0.4) * 1.6, 2.0)) # raised lip
	return h

static func normal_at(x: float, z: float) -> Vector3:
	var e := 0.25
	return Vector3(ground(x - e, z) - ground(x + e, z), 2.0 * e, ground(x, z - e) - ground(x, z + e)).normalized()

## Highest point of the water at x (underside of the arch).
static func ceiling(x: float) -> float:
	var d := absf(x) - HX
	if d <= 0.0:
		return TOP
	return YH + RY * sqrt(maxf(1.0 - pow(d / RX, 2.0), 0.0))

static func pillar_spots() -> Array:
	return [Vector3(7.0, 0, -25.6), Vector3(-6.0, 0, -44.6), Vector3(6.4, 0, -57.6), Vector3(-7.0, 0, -5.6), Vector3(6.0, 0, 1.4), Vector3(-6.8, 0, -32.6)]

func build() -> void:
	m = Kit.new(77)
	m.area("bed")
	_seabed()
	m.area("hull")
	_walls()
	_arches()
	m.area("ribs")
	_ribs()
	_roof()
	_ends()
	m.area("works")
	_pipes()
	_entry_deck()
	_left_deck()
	_catwalk()
	_bridges()
	_exit_deck()
	_columns()
	m.area("wrecks")
	_whale()
	_carriage()
	_bell()
	_anchor()
	_lost_cargo()
	_shell_solids()

func _seabed() -> void:
	m.use("seabed", Color(0, 0, 0, 1))
	var nu := 68
	var nv := 224
	var x0 := -13.6
	var dx := 27.2 / nu
	var dz := (END_A + 0.8 - (END_B - 0.6)) / nv
	var pts := PackedVector3Array()
	pts.resize((nu + 1) * (nv + 1))
	for i in nu + 1:
		var x := x0 + dx * i
		for j in nv + 1:
			var z := END_A + 0.8 - dz * j
			pts[i * (nv + 1) + j] = Vector3(x, ground(x, z), z)
	m.patch(pts, nu, nv)

# ---------------------------------------------------------------- frames and small parts

func _solid(c: Vector3, size: Vector3, b: Basis = Basis.IDENTITY) -> void:
	solids.append({"xf": Transform3D(b, c), "size": size})

## Wall frame: X from a to b (left to right as seen from the room), Y up, Z into the room.
func _face(a: Vector3, b: Vector3) -> float:
	var x := b - a
	var l := x.length()
	x /= l
	m.push_abs(Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), a))
	return l

func _side(side: float, z0: float, z1: float) -> float:
	var hi := maxf(z0, z1)
	var lo := minf(z0, z1)
	return _face(Vector3(side * HW, 0, hi if side < 0.0 else lo), Vector3(side * HW, 0, lo if side < 0.0 else hi))

func _bolt(p: Vector3, r: float) -> void: # bolts get areas of their own so the car can drop them in the distance
	var keep := m._area
	if not keep.begins_with("door"):
		m.area("bolts%d" % int((END_A - (m.xf * p).z) / 11.0))
	m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), p))
	m.lathe(PackedVector2Array([Vector2(r, -0.004), Vector2(r * 0.8, r * 0.6), Vector2(0.0, r * 0.75)]), 5)
	m.pop()
	m.area(keep)

func _rivets(a: Vector3, b: Vector3, step: float = 0.4, r: float = 0.036) -> void:
	var n := maxi(int(a.distance_to(b) / step), 1)
	for k in n:
		_bolt(a.lerp(b, (k + 0.5) / n), r)

func _panel(u0: float, v0: float, u1: float, v1: float, z: float = 0.05, rivet: bool = true) -> void:
	if u1 - u0 < 0.04 or v1 - v0 < 0.04:
		return
	m.box_mm(Vector3(u0 + 0.014, v0 + 0.014, -0.2), Vector3(u1 - 0.014, v1 - 0.014, z), 0.022)
	m.quad(Vector3(u0 - 0.02, v0 - 0.02, 0.0), Vector3(u1 + 0.02, v0 - 0.02, 0.0), Vector3(u1 + 0.02, v1 + 0.02, 0.0), Vector3(u0 - 0.02, v1 + 0.02, 0.0))
	if rivet and u1 - u0 > 0.5 and v1 - v0 > 0.3:
		for v: float in [v0 + 0.1, v1 - 0.1]:
			_rivets(Vector3(u0 + 0.08, v, z), Vector3(u1 - 0.08, v, z))

## Steel I-beam along a path; `up` is the way its web stands.
func _ibeam(pts: PackedVector3Array, up: Vector3, depth: float, width: float) -> void:
	for k in pts.size() - 1:
		var d := pts[k + 1] - pts[k]
		var l := d.length()
		if l < 0.01:
			continue
		d /= l
		var y := up - d * up.dot(d)
		if y.length() < 0.05:
			y = Vector3.RIGHT - d * d.x
		y = y.normalized()
		m.push(Transform3D(Basis(y.cross(d), y, d), (pts[k] + pts[k + 1]) * 0.5))
		var ln := l + depth * 0.1
		m.box(Vector3.ZERO, Vector3(0.05, depth, ln))
		m.box(Vector3(0, depth * 0.5, 0), Vector3(width, 0.055, ln), 0.012)
		m.box(Vector3(0, -depth * 0.5, 0), Vector3(width, 0.055, ln), 0.012)
		m.pop()

func _pipe(pts: PackedVector3Array, r: float, c: Color, flange: float = 2.8) -> void:
	m.use("pipe", c)
	m.tube(pts, r, r, 9)
	for k in pts.size() - 1:
		var l := pts[k].distance_to(pts[k + 1])
		var d := (pts[k + 1] - pts[k]).normalized()
		var n := int(l / flange)
		for j in n:
			var p := pts[k].lerp(pts[k + 1], (j + 0.5) / n)
			m.tube(PackedVector3Array([p - d * 0.05, p + d * 0.05]), r * 1.4, r * 1.4, 10)
			m.tube(PackedVector3Array([p - d * 0.075, p + d * 0.075]), r * 1.12, r * 1.12, 9)

## Piece of grating on a steel frame. Local space: centre of the top at the origin, X across, Z along.
func _grating(lx: float, lz: float, legs: float = 0.0, joist: float = 1.1) -> void:
	m.use("grate", Color(0.52, 0.60, 0.60))
	var a := Vector3(-lx * 0.5, 0, lz * 0.5)
	m.quad_c(a, a + Vector3(lx, 0, 0), a + Vector3(lx, 0, -lz), a + Vector3(0, 0, -lz), m.col, m.col, m.col, m.col, Vector2(0, 0), Vector2(lx, 0), Vector2(lx, lz), Vector2(0, lz))
	m.use("beam", BEAM)
	for e: float in [-1.0, 1.0]:
		m.box(Vector3(e * (lx * 0.5), -0.07, 0), Vector3(0.09, 0.2, lz + 0.09), 0.015)
		m.box(Vector3(0, -0.07, e * lz * 0.5), Vector3(lx, 0.2, 0.09), 0.015)
	var n := maxi(int(lz / joist), 1)
	for k in range(1, n):
		m.box(Vector3(0, -0.1, -lz * 0.5 + lz * k / n), Vector3(lx, 0.12, 0.06))
	if legs > 0.0:
		for e: float in [-1.0, 1.0]:
			for f: float in [-1.0, 1.0]:
				m.box(Vector3(e * (lx * 0.5 - 0.06), -legs * 0.5 - 0.1, f * (lz * 0.5 - 0.1)), Vector3(0.14, legs, 0.14), 0.02)
			m.beam(Vector3(e * (lx * 0.5 - 0.06), -0.2, -lz * 0.45), Vector3(e * (lx * 0.5 - 0.06), -legs, lz * 0.45), 0.05, 0.05)

## Handrail along local points; some posts lean and some rails are gone.
func _rail(a: Vector3, b: Vector3, damage: float = 0.25, h: float = 1.05) -> void:
	m.use("stripe", Color(0.80, 0.62, 0.24, 0.8))
	var l := a.distance_to(b)
	var n := maxi(int(round(l / 1.25)), 1)
	var tops := PackedVector3Array()
	for k in n + 1:
		var p := a.lerp(b, float(k) / n)
		var lean := Vector3(m.rf(-0.1, 0.1), 0, m.rf(-0.1, 0.1)) if m.chance(damage) else Vector3.ZERO
		tops.append(p + Vector3(0, h, 0) + lean * 2.0)
		m.tube(PackedVector3Array([p, tops[k]]), 0.03, 0.028, 6)
		m.cyl(p, 0.07, 0.03, 8)
	for k in n:
		if m.chance(damage * 0.8): # rail gone: a bent stub is left
			m.tube(PackedVector3Array([tops[k], tops[k].lerp(tops[k + 1], 0.3) + Vector3(0, -0.06, 0), tops[k].lerp(tops[k + 1], 0.45) + Vector3(m.rf(-0.1, 0.1), -0.35, 0)]), 0.028, 0.026, 6)
			continue
		m.tube(PackedVector3Array([tops[k], tops[k + 1]]), 0.03, 0.03, 6)
		var mid := Vector3(0, -h * 0.48, 0)
		m.tube(PackedVector3Array([tops[k] + mid, tops[k + 1] + mid]), 0.022, 0.022, 5)

func _world(p: Vector3) -> Vector3:
	return m.xf * p

# ---------------------------------------------------------------- side walls

func _bay_z(k: int) -> float:
	return RIB0 - BAY * k

func _walls() -> void:
	for s: float in [-1.0, 1.0]:
		var plan := LEFT if s < 0.0 else RIGHT
		# Short end pieces between the first / last rib and the bulkheads.
		for e: Array in [[END_A, RIB0], [_bay_z(BAYS), END_B]]:
			if absf(float(e[0]) - float(e[1])) < 0.1:
				continue
			var l0 := _side(s, e[0], e[1])
			m.use("hull", HULL2)
			_panel(0, -0.6, l0, 1.6)
			_panel(0, 1.6, l0, YH)
			m.pop()
		for k in BAYS:
			var l := _side(s, _bay_z(k), _bay_z(k + 1))
			match plan[k]:
				"W": _bay_window(l)
				"P": _bay_portholes(l)
				"B": _bay_breach(l)
				_: _bay_machinery(l, k)
			m.pop()

func _oct(u0: float, v0: float, u1: float, v1: float, c: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(u0 + c, v0), Vector2(u1 - c, v0), Vector2(u1, v0 + c), Vector2(u1, v1 - c), Vector2(u1 - c, v1), Vector2(u0 + c, v1), Vector2(u0, v1 - c), Vector2(u0, v0 + c)])

## Glass over a convex outline at depth z: vertex red runs from 0 at the rim to 1 inside, so weed grows in from the frame.
func _pane(o: PackedVector2Array, z: float, rim: float) -> void:
	m.use("glass")
	var c := Vector2.ZERO
	for p in o:
		c += p / o.size()
	var edge := Color(0, 0, 0)
	var mid := Color(1, 1, 1)
	for k in o.size():
		var p := o[k]
		var q := o[(k + 1) % o.size()]
		var pa := p.lerp(c, minf(rim / p.distance_to(c), 0.9))
		var qa := q.lerp(c, minf(rim / q.distance_to(c), 0.9))
		m.quad_c(Vector3(p.x, p.y, z), Vector3(q.x, q.y, z), Vector3(qa.x, qa.y, z), Vector3(pa.x, pa.y, z), edge, edge, mid, mid, p, q, qa, pa)
		m.quad_c(Vector3(pa.x, pa.y, z), Vector3(qa.x, qa.y, z), Vector3(c.x, c.y, z), Vector3(c.x, c.y, z), mid, mid, mid, mid, pa, qa, c, c)

## Heavy bolted frame that follows an outline.
func _window_frame(o: PackedVector2Array, w: float, z0: float, z1: float, bolts: bool = true) -> void:
	var n := o.size()
	for k in n:
		var p := Vector3(o[k].x, o[k].y, (z0 + z1) * 0.5)
		var q := Vector3(o[(k + 1) % n].x, o[(k + 1) % n].y, (z0 + z1) * 0.5)
		var d := (q - p).normalized()
		var side := Vector3.BACK.cross(d)
		m.push(Transform3D(Basis(side, Vector3.BACK, side.cross(Vector3.BACK)), (p + q) * 0.5))
		m.box(Vector3.ZERO, Vector3(w, z1 - z0, p.distance_to(q) + w * 0.42), minf(0.035, w * 0.2))
		m.pop()
		if bolts:
			_rivets(Vector3(p.x, p.y, z1), Vector3(q.x, q.y, z1), 0.36, 0.042)

func _bay_window(l: float) -> void:
	var u0 := 0.55
	var u1 := l - 0.55
	var v0 := 1.05
	var v1 := YH - 0.12
	var c := 0.62
	m.use("hull", HULL)
	_panel(0, -0.8, l * 0.5, v0, 0.06)
	_panel(l * 0.5, -0.8, l, v0, 0.06)
	_panel(0, v0, u0, YH, 0.04, false)
	_panel(u1, v0, l, YH, 0.04, false)
	_panel(u0, v1, u1, YH, 0.04, false)
	for q: Array in [[Vector2(u0, v0), Vector2(u0 + c, v0), Vector2(u0, v0 + c)], [Vector2(u1 - c, v0), Vector2(u1, v0), Vector2(u1, v0 + c)], [Vector2(u1, v1 - c), Vector2(u1, v1), Vector2(u1 - c, v1)], [Vector2(u0, v1 - c), Vector2(u0 + c, v1), Vector2(u0, v1)]]:
		m.prism(PackedVector2Array(q), -0.2, 0.04)
	var o := _oct(u0, v0, u1, v1, c)
	_pane(o, -0.08, 1.15)
	m.use("beam", FRAME)
	_window_frame(o, 0.26, -0.16, 0.20)
	# sill rail and two slim braces in front of the glass
	m.use("beam", RIB)
	m.box(Vector3(l * 0.5, v0 - 0.18, 0.2), Vector3(l - 0.7, 0.12, 0.34), 0.03)
	for u: float in [l * 0.5 - 0.95, l * 0.5 + 0.95]:
		m.box(Vector3(u, (v0 + v1) * 0.5, 0.06), Vector3(0.09, v1 - v0, 0.14), 0.02)
		m.box(Vector3(u, v0 + 0.16, 0.12), Vector3(0.22, 0.3, 0.12), 0.03)
		m.box(Vector3(u, v1 - 0.16, 0.12), Vector3(0.22, 0.3, 0.12), 0.03)

func _ring_wall(u0: float, v0: float, u1: float, v1: float, c: Vector2, r: float, z: float) -> void:
	var n := 24
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var p := c + d0 * r
		var q := c + d1 * r
		var po := _to_rect(c, d0, u0, v0, u1, v1)
		var qo := _to_rect(c, d1, u0, v0, u1, v1)
		m.quad(Vector3(p.x, p.y, z), Vector3(po.x, po.y, z), Vector3(qo.x, qo.y, z), Vector3(q.x, q.y, z))
		if absf(po.x - qo.x) > 0.001 and absf(po.y - qo.y) > 0.001: # the corner the two rays straddle
			var cx := u1 if (d0 + d1).x > 0.0 else u0
			var cy := v1 if (d0 + d1).y > 0.0 else v0
			m.tri(Vector3(po.x, po.y, z), Vector3(cx, cy, z), Vector3(qo.x, qo.y, z))

func _to_rect(c: Vector2, d: Vector2, u0: float, v0: float, u1: float, v1: float) -> Vector2:
	var t := INF
	if absf(d.x) > 1e-5:
		t = minf(t, ((u1 if d.x > 0.0 else u0) - c.x) / d.x)
	if absf(d.y) > 1e-5:
		t = minf(t, ((v1 if d.y > 0.0 else v0) - c.y) / d.y)
	return c + d * t

func _porthole(c: Vector2, r: float) -> void:
	var o := PackedVector2Array()
	for k in 20:
		o.append(c + Vector2(cos(TAU * k / 20.0), sin(TAU * k / 20.0)) * r)
	_pane(o, -0.06, 0.7)
	m.use("brass", BRASS)
	m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(c.x, c.y, 0)))
	m.lathe(PackedVector2Array([Vector2(r + 0.24, 0.02), Vector2(r + 0.19, 0.17), Vector2(r + 0.05, 0.19), Vector2(r - 0.03, 0.10), Vector2(r - 0.02, -0.14)]), 24, true)
	m.pop()
	for k in 10:
		var a := TAU * (k + 0.5) / 10.0
		_bolt(Vector3(c.x + cos(a) * (r + 0.12), c.y + sin(a) * (r + 0.12), 0.175), 0.045)

func _bay_portholes(l: float) -> void:
	var r := 0.92
	m.use("hull", HULL)
	_panel(0, -0.8, l, 1.2, 0.07)
	_ring_wall(0, 1.2, l * 0.5, YH, Vector2(l * 0.27, 2.75), r, 0.03)
	_ring_wall(l * 0.5, 1.2, l, YH, Vector2(l * 0.73, 2.75), r, 0.03)
	m.use("beam", RIB)
	m.box(Vector3(l * 0.5, 2.8, 0.06), Vector3(0.2, 3.2, 0.1), 0.02)
	_rivets(Vector3(l * 0.5, 1.3, 0.11), Vector3(l * 0.5, 4.2, 0.11))
	_porthole(Vector2(l * 0.27, 2.75), r)
	_porthole(Vector2(l * 0.73, 2.75), r)

func _bay_machinery(l: float, k: int) -> void:
	m.use("hull", HULL)
	var v := -0.8
	for h: float in [1.9, 1.75, 1.75]:
		var u := 0.0
		while u < l - 0.01:
			var w := m.rf(1.1, 2.3)
			if l - u - w < 0.8:
				w = l - u
			m.col = Kit.shade(HULL if m.chance(0.6) else HULL2, m.rf(0.8, 1.12))
			_panel(u, v, u + w, minf(v + h, YH), m.rf(0.03, 0.09))
			u += w
		v += h
	# Pump cabinet, gauge board, valve wheel and a fat duct.
	m.use("beam", Color(0.34, 0.44, 0.42, 0.8))
	var cu := l * (0.3 if k % 2 == 0 else 0.68)
	m.box(Vector3(cu, 1.35, 0.32), Vector3(1.5, 1.7, 0.6), 0.06)
	m.box(Vector3(cu, 2.26, 0.30), Vector3(1.62, 0.14, 0.68), 0.04)
	m.use("stripe", Color(0.20, 0.25, 0.26, 0.3))
	for j in 5:
		m.box(Vector3(cu - 0.36, 0.9 + j * 0.15, 0.63), Vector3(0.56, 0.05, 0.05), 0.01)
	m.use("dark", Color(0.03, 0.05, 0.06))
	m.box(Vector3(cu + 0.34, 1.75, 0.62), Vector3(0.52, 0.36, 0.04), 0.01)
	m.use("cyan" if k % 3 != 0 else "magenta")
	for j in 4:
		m.box(Vector3(cu + 0.16 + j * 0.12, 1.66 + m.rf(0.0, 0.1), 0.645), Vector3(0.06, m.rf(0.06, 0.2), 0.012))
	var vu := l - cu
	m.use("pipe", PIPE_R)
	m.push(Transform3D(Basis.IDENTITY, Vector3(vu, 1.9, 0.0)))
	m.tube(PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, 0.42)]), 0.05, 0.05, 8)
	var wheel := PackedVector3Array()
	for j in 17:
		wheel.append(Vector3(cos(TAU * j / 16.0) * 0.34, sin(TAU * j / 16.0) * 0.34, 0.42))
	m.tube(wheel, 0.035, 0.035, 6, false)
	for j in 5:
		m.tube(PackedVector3Array([Vector3(0, 0, 0.42), Vector3(cos(TAU * j / 5.0) * 0.34, sin(TAU * j / 5.0) * 0.34, 0.42)]), 0.02, 0.02, 5)
	m.pop()
	_pipe(PackedVector3Array([Vector3(vu, -0.6, 0.24), Vector3(vu, 1.2, 0.24)]), 0.14, PIPE)
	_pipe(PackedVector3Array([Vector3(vu, 2.5, 0.24), Vector3(vu, 3.5, 0.24), Vector3(lerpf(vu, l * 0.5, 0.15), 3.75, 0.24), Vector3(0.3 if vu > l * 0.5 else l - 0.3, 3.75, 0.24)]), 0.14, PIPE)
	vents.append([_world(Vector3(vu, 1.35, 0.3)), 0.6])

## Torn open: ripped plates, bent stringers, and the sea bed coming in.
func _bay_breach(l: float) -> void:
	m.use("hull", HULL2)
	m.torn(0, -0.6, 1.35, YH, -0.08, 0.04, false, true, false, false, 0.8)
	m.torn(l - 1.25, -0.6, l, YH, -0.08, 0.04, true, false, false, false, 0.75)
	m.torn(0.9, 3.35, l - 0.9, YH, -0.07, 0.03, false, false, true, false, 0.75)
	# plates peeled into the car
	for q: Array in [[0.95, 1.5, 0.95, 0.9], [l - 1.05, 2.3, -1.0, 0.8], [l - 1.1, 0.8, -0.7, 0.7]]:
		m.push(Transform3D(Basis(Vector3.UP, -q[2]), Vector3(q[0], q[1], 0.05)))
		var e := 1.0 if q[2] > 0.0 else -1.0
		m.torn(0.0 if e > 0.0 else -q[3], -0.5, q[3] if e > 0.0 else 0.0, 0.55, -0.03, 0.03, e < 0.0, e > 0.0, true, true, 0.35)
		m.pop()
	m.use("rust", Color(0.8, 0.7, 0.6, 1.0))
	for u: float in [1.7, l * 0.5, l - 1.6]: # bent stringers across the hole
		var b := m.rf(0.3, 0.9)
		m.tube(PackedVector3Array([Vector3(u, YH, -0.1), Vector3(u + 0.05, 3.4, -0.1), Vector3(u + m.rf(-0.2, 0.2), 2.8, b * 0.4), Vector3(u + m.rf(-0.4, 0.4), 2.35, b)]), 0.055, 0.04, 6)
	m.cable(Vector3(1.2, 3.7, 0.05), Vector3(l - 1.4, 3.4, 0.1), 0.5, 0.03)
	m.cable(Vector3(0.9, 3.0, 0.05), Vector3(1.9, 0.9, 0.5), 0.2, 0.025)

# ---------------------------------------------------------------- arch and roof

func _arch_pt(s: float, a: float) -> Vector3:
	return Vector3(s * (HX + RX * cos(a)), YH + RY * sin(a), 0.0)

func _arches() -> void:
	var segs := 6
	var zero := Vector2.ZERO
	for s: float in [-1.0, 1.0]:
		var plan := LEFT if s < 0.0 else RIGHT
		for k in range(-1, BAYS + 1):
			var z0 := END_A if k < 0 else _bay_z(k)
			var z1 := END_B if k == BAYS else _bay_z(k + 1)
			var l := z0 - z1
			if l < 0.1:
				continue
			var glass := k >= 0 and k < BAYS and plan[k] == "W"
			for j in segs:
				var p := _arch_pt(s, PI * 0.5 * j / segs)
				var q := _arch_pt(s, PI * 0.5 * (j + 1) / segs)
				var y := (q - p).normalized()
				var x := Vector3(0, 0, 1.0 if s > 0.0 else -1.0)
				m.push_abs(Transform3D(Basis(x, y, x.cross(y)), Vector3(p.x, p.y, z1 if s > 0.0 else z0)))
				var h := p.distance_to(q)
				if glass and j >= 1 and j <= 4:
					m.use("glass")
					var ca := Color(0, 0, 0) if j == 1 else Color(1, 1, 1)
					var cb := Color(0, 0, 0) if j == 4 else Color(1, 1, 1)
					var e0 := Color(0, 0, 0)
					m.quad_c(Vector3(0.3, 0, -0.05), Vector3(1.2, 0, -0.05), Vector3(1.2, h, -0.05), Vector3(0.3, h, -0.05), e0, ca, cb, e0, zero, zero, zero, zero)
					m.quad_c(Vector3(1.2, 0, -0.05), Vector3(l - 1.2, 0, -0.05), Vector3(l - 1.2, h, -0.05), Vector3(1.2, h, -0.05), ca, ca, cb, cb, zero, zero, zero, zero)
					m.quad_c(Vector3(l - 1.2, 0, -0.05), Vector3(l - 0.3, 0, -0.05), Vector3(l - 0.3, h, -0.05), Vector3(l - 1.2, h, -0.05), ca, e0, e0, cb, zero, zero, zero, zero)
					m.use("beam", FRAME)
					for u: float in [0.22, l - 0.22]:
						m.box(Vector3(u, h * 0.5, 0.02), Vector3(0.24, h + 0.06, 0.24), 0.03)
					if j == 1 or j == 4:
						var v := 0.0 if j == 1 else h
						m.box(Vector3(l * 0.5, v, 0.03), Vector3(l, 0.18, 0.24), 0.03)
						_rivets(Vector3(0.2, v, 0.15), Vector3(l - 0.2, v, 0.15))
					if j == 3:
						m.box(Vector3(l * 0.5, 0, 0.0), Vector3(l, 0.1, 0.14), 0.02)
				else:
					m.use("hull", Kit.shade(HULL2, m.rf(0.85, 1.1)))
					if l > 3.0 and m.chance(0.5):
						var cut := m.rf(0.35, 0.65) * l
						_panel(0, 0, cut, h, m.rf(0.02, 0.05))
						_panel(cut, 0, l, h, m.rf(0.02, 0.05))
					else:
						_panel(0, 0, l, h, 0.03)
				m.pop()

func _ribs() -> void:
	var inset := 0.22
	for k in BAYS + 1:
		var z := _bay_z(k)
		if z < END_B + 0.5:
			continue
		for s: float in [-1.0, 1.0]:
			m.use("beam", RIB)
			var pts := PackedVector3Array([Vector3(s * (HW - inset), ground(s * (HW - 0.4), z) - 0.5, z), Vector3(s * (HW - inset), YH, z)])
			for j in range(1, 7):
				var a := PI * 0.5 * j / 6.0
				pts.append(Vector3(s * (HX + (RX - inset) * cos(a)), YH + (RY - inset) * sin(a), z))
			pts.append(Vector3(0, TOP - inset, z))
			for j in pts.size() - 1:
				var mid := (pts[j] + pts[j + 1]) * 0.5
				var inward := Vector3(-s, 0, 0) if j == 0 else Vector3(s * HX * 0.5 - mid.x, YH - 1.0 - mid.y, 0)
				_ibeam(PackedVector3Array([pts[j], pts[j + 1]]), inward, 0.40, 0.36)
			# gusset where the wall meets the arch
			m.push_abs(Transform3D(Basis(Vector3(-s, 0, 0), Vector3.UP, Vector3(0, 0, -s)), Vector3(s * (HW - 0.1), YH - 0.75, z)))
			var plate := PackedVector2Array([Vector2(0.1, 0), Vector2(0.52, 0.15), Vector2(0.72, 0.9), Vector2(1.0, 1.5), Vector2(0.55, 1.55), Vector2(0.1, 0.8)])
			m.prism(plate, 0.06, 0.1)
			m.prism(plate, -0.1, -0.06)
			m.pop()
			# boot of the rib
			m.use("rust", Color(0.75, 0.72, 0.68, 1.0))
			m.box(Vector3(s * (HW - 0.36), ground(s * 12.6, z) + 0.12, z), Vector3(0.8, 0.5, 0.72), 0.08)
			# neon bar on the inner flange; one in five is dead
			m.push_abs(Transform3D(Basis(Vector3(0, 0, s), Vector3.UP, Vector3(-s, 0, 0)), Vector3(s * (HW - 0.47), 2.35, z)))
			var dead := (k * 7 + (0 if s > 0.0 else 3)) % 5 == 0
			m.use("metal", Color(0.07, 0.10, 0.11))
			m.box(Vector3(0, 0, 0), Vector3(0.2, 1.5, 0.06), 0.02)
			m.use("dead" if dead else ("cyan" if (k + (0 if s > 0.0 else 1)) % 2 == 0 else "magenta"), Color(0.14, 0.18, 0.2))
			m.box(Vector3(0, 0, 0.04), Vector3(0.07, 1.3, 0.04), 0.01)
			m.pop()
			# caged bulkhead lamp up on the arch
			if (k + (0 if s > 0.0 else 1)) % 2 == 0:
				_cage_lamp(Vector3(s * 11.75, 5.9, z), Vector3(-s, -0.8, 0).normalized(), k % 6 == 3 or k % 6 == 4, k in [4, 9, 12])

func _cage_lamp(p: Vector3, n: Vector3, mag: bool, flicker: bool) -> void:
	var x := Vector3(0, 0, 1)
	m.push_abs(Transform3D(Basis(x, n.cross(x).normalized(), n) * Basis(Vector3.RIGHT, PI * 0.5), p))
	m.use("metal", Color(0.15, 0.2, 0.2))
	m.cyl(Vector3(0, -0.12, 0), 0.24, 0.14, 12, 0.2, 0.02)
	m.use("lampm" if mag else "lampc")
	m.lathe(PackedVector2Array([Vector2(0.14, 0.0), Vector2(0.14, 0.2), Vector2(0.09, 0.3), Vector2(0, 0.33)]), 10, true)
	m.use("metal", Color(0.2, 0.24, 0.24))
	for j in 6:
		var a := TAU * j / 6.0
		var d := Vector3(cos(a), 0, sin(a))
		m.tube(PackedVector3Array([d * 0.2, d * 0.2 + Vector3(0, 0.24, 0), d * 0.12 + Vector3(0, 0.37, 0), Vector3(0, 0.4, 0)]), 0.013, 0.013, 4, false)
	m.pop()
	lamps.append([p + n * 0.6, Color(1.0, 0.30, 0.80) if mag else Color(0.35, 0.90, 1.0), 2.0 if mag else 2.3, 10.0, flicker])

func _roof() -> void:
	for k in range(-1, BAYS + 1):
		var z0 := END_A if k < 0 else _bay_z(k)
		var z1 := END_B if k == BAYS else _bay_z(k + 1)
		var l := z0 - z1
		if l < 0.1:
			continue
		# X towards -Z, Y towards +X, Z down into the room
		m.push_abs(Transform3D(Basis(Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, -1, 0)), Vector3(0, TOP, z0)))
		var sky := k >= 0 and k < BAYS and ROOF[k] == "k"
		var rows: Array = [[-HX, -5.6], [-5.6, -3.0], [3.0, 5.6], [5.6, HX]]
		if not sky:
			rows.append_array([[-3.0, 0.0], [0.0, 3.0]])
		for r: Array in rows:
			m.use("roof", Kit.shade(HULL2, m.rf(0.85, 1.15)))
			_panel(0, r[0], l, r[1], m.rf(0.02, 0.07), absf(r[0]) < 6.0)
		if sky:
			var o := _oct(0.35, -2.9, l - 0.35, 2.9, 0.8)
			_pane(o, -0.1, 1.3)
			m.use("roof", HULL2)
			for q: Array in [[Vector2(0, -3), Vector2(1.15, -3), Vector2(0, -2.1)], [Vector2(l - 1.15, -3), Vector2(l, -3), Vector2(l, -2.1)], [Vector2(l, 2.1), Vector2(l, 3), Vector2(l - 1.15, 3)], [Vector2(0, 2.1), Vector2(1.15, 3), Vector2(0, 3)]]:
				m.prism(PackedVector2Array(q), -0.2, 0.04)
			m.use("beam", FRAME)
			_window_frame(o, 0.3, -0.2, 0.22)
			m.box(Vector3(l * 0.5, 0, 0.05), Vector3(0.12, 5.8, 0.2), 0.02)
			rays.append([Vector3(0, TOP - 0.2, (z0 + z1) * 0.5), Color(0.40, 0.88, 1.0)])
		m.pop()
	# Girders, pipes and cables running the whole length.
	m.push_abs(Transform3D.IDENTITY)
	m.use("beam", BEAM)
	for x: float in [-3.4, 3.4]:
		_ibeam(PackedVector3Array([Vector3(x, TOP - 0.62, END_A), Vector3(x, TOP - 0.62, END_B)]), Vector3.UP, 0.36, 0.3)
	_pipe(PackedVector3Array([Vector3(6.2, TOP - 0.5, END_A), Vector3(6.2, TOP - 0.5, -21.0), Vector3(6.6, TOP - 0.7, -22.0), Vector3(6.6, TOP - 0.7, END_B)]), 0.2, PIPE, 4.0)
	_pipe(PackedVector3Array([Vector3(5.5, TOP - 0.42, END_A), Vector3(5.5, TOP - 0.42, -16.4)]), 0.11, PIPE_R, 3.0)
	_pipe(PackedVector3Array([Vector3(-6.4, TOP - 0.55, END_A), Vector3(-6.4, TOP - 0.55, -33.0)]), 0.26, PIPE, 4.6)
	_pipe(PackedVector3Array([Vector3(-6.4, TOP - 0.6, -36.5), Vector3(-6.4, TOP - 0.55, END_B)]), 0.26, PIPE, 4.6)
	vents.append([Vector3(-6.4, TOP - 0.9, -33.1), 0.5])
	for k in 12: # cables that came loose
		var z := m.rf(-64.0, 12.0)
		var s := -1.0 if m.chance(0.5) else 1.0
		var a := Vector3(s * m.rf(3.4, 7.0), TOP - 0.5, z)
		if m.chance(0.55):
			m.cable(a, Vector3(s * m.rf(3.6, 7.6), TOP - 0.5, z - m.rf(3.0, 6.0)), m.rf(0.3, 0.9), 0.03)
		else:
			m.use("rubber", Color(0.025, 0.03, 0.03))
			m.tube(PackedVector3Array([a, a + Vector3(0.05, -0.5, 0.1), a + Vector3(m.rf(-0.2, 0.3), -1.0, m.rf(-0.3, 0.3)), a + Vector3(m.rf(-0.4, 0.5), -1.5, m.rf(-0.5, 0.5))]), 0.028, 0.022, 5)
	m.pop()

# ---------------------------------------------------------------- end bulkheads and the airlocks

func _ends() -> void:
	for e in 2:
		var is_exit := e == 1
		if is_exit:
			_face(Vector3(-HW, 0, END_B), Vector3(HW, 0, END_B))
		else:
			_face(Vector3(HW, 0, END_A), Vector3(-HW, 0, END_A))
		m.push(Transform3D(Basis.IDENTITY, Vector3(HW, 0, 0)))
		m.use("hull", HULL)
		var gap := DOOR_W + 0.15
		var v := -0.8
		for h: float in [2.0, 1.7, 1.65]: # up to 4.55
			for s: float in [-1.0, 1.0]:
				var u := gap
				while u < HW - 0.01:
					var w := m.rf(1.6, 3.0)
					if HW - u - w < 1.2:
						w = HW - u
					m.col = Kit.shade(HULL if m.chance(0.5) else HULL2, m.rf(0.85, 1.1))
					_panel(minf(s * u, s * (u + w)), v, maxf(s * u, s * (u + w)), v + h, m.rf(0.03, 0.08))
					u += w
			v += h
		for u in range(-5, 5):
			m.col = Kit.shade(HULL2, m.rf(0.85, 1.1))
			_panel(u * 2.6, v, (u + 1) * 2.6, v + 1.9, 0.05)
			_panel(u * 2.6, v + 1.9, (u + 1) * 2.6, TOP + 0.3, 0.04)
		# vertical stiffeners and one deep cross-girder
		m.use("beam", RIB)
		for u: float in [-9.6, -6.4, -3.6, 3.6, 6.4, 9.6]:
			m.box(Vector3(u, 2.4, 0.14), Vector3(0.12, 6.6, 0.28), 0.02)
			m.box(Vector3(u, 2.4, 0.29), Vector3(0.36, 6.6, 0.05), 0.012)
		m.box(Vector3(0, 5.95, 0.2), Vector3(HW * 2.0, 0.14, 0.4), 0.03)
		m.box(Vector3(0, 6.25, 0.2), Vector3(HW * 2.0, 0.14, 0.4), 0.03)
		_airlock_frame(is_exit)
		m.pop()
		m.pop()

func _airlock_frame(is_exit: bool) -> void:
	var o := PackedVector2Array([Vector2(DOOR_W, -0.3), Vector2(DOOR_W, DOOR_H - 0.7), Vector2(DOOR_W - 0.7, DOOR_H), Vector2(-DOOR_W + 0.7, DOOR_H), Vector2(-DOOR_W, DOOR_H - 0.7), Vector2(-DOOR_W, -0.3)])
	m.use("beam", FRAME)
	for ring: Array in [[0.12, 0.40, 0.0, 0.34], [0.42, 0.3, 0.0, 0.5]]: # two stepped rings
		for k in o.size() - 1:
			var p := o[k]
			var q := o[k + 1]
			var d := (q - p).normalized()
			var off := Vector2(d.y, -d.x) * float(ring[0])
			var zc: float = (ring[2] + ring[3]) * 0.5
			var a := Vector3(p.x + off.x, p.y + off.y, zc)
			var b := Vector3(q.x + off.x, q.y + off.y, zc)
			var side := Vector3(-d.y, d.x, 0)
			m.push(Transform3D(Basis(side, Vector3.BACK, side.cross(Vector3.BACK)), (a + b) * 0.5))
			m.box(Vector3.ZERO, Vector3(ring[1], ring[3] - ring[2], a.distance_to(b) + 0.28), 0.04)
			m.pop()
	for k in o.size() - 1:
		var p := o[k]
		var q := o[k + 1]
		var d := (q - p).normalized()
		var off := Vector2(d.y, -d.x) * 0.42
		_rivets(Vector3(p.x + off.x, p.y + off.y, 0.5), Vector3(q.x + off.x, q.y + off.y, 0.5), 0.36, 0.05)
	for s: float in [-1.0, 1.0]: # hydraulic rams
		m.use("pipe", PIPE_Y)
		m.tube(PackedVector3Array([Vector3(s * 3.05, 0.2, 0.36), Vector3(s * 3.05, 2.3, 0.36)]), 0.13, 0.13, 10)
		m.use("metal", Color(0.6, 0.66, 0.68))
		m.tube(PackedVector3Array([Vector3(s * 3.05, 2.3, 0.36), Vector3(s * 3.05, 3.5, 0.36)]), 0.06, 0.06, 8)
		m.use("beam", FRAME)
		m.box(Vector3(s * 2.95, 3.6, 0.36), Vector3(0.5, 0.26, 0.3), 0.04)
	if not is_exit: # the door Space Nomad came through: shut
		for s: float in [-1.0, 1.0]:
			_door_leaf(s)
		return
	# airlock chamber behind the EXIT opening
	for s: float in [-1.0, 1.0]:
		m.use("hull", HULL2)
		m.push(Transform3D(Basis(Vector3(0, 0, s), Vector3.UP, Vector3(-s, 0, 0)), Vector3(s * (DOOR_W + 0.05), 0, -TUNNEL if s > 0.0 else 0.0)))
		_panel(0, -0.2, TUNNEL * 0.5, DOOR_H + 0.1, 0.03)
		_panel(TUNNEL * 0.5, -0.2, TUNNEL, DOOR_H + 0.1, 0.03)
		m.pop()
	m.use("deck", HULL2)
	m.box(Vector3(0, 0.0, -TUNNEL * 0.5), Vector3(DOOR_W * 2.0 + 0.2, 0.16, TUNNEL), 0.02)
	m.use("roof", HULL2)
	m.box(Vector3(0, DOOR_H + 0.12, -TUNNEL * 0.5), Vector3(DOOR_W * 2.0 + 0.2, 0.2, TUNNEL), 0.02)
	m.use("dark", Color(0.01, 0.03, 0.04))
	m.box(Vector3(0, DOOR_H * 0.5, -TUNNEL - 0.05), Vector3(DOOR_W * 2.0 + 0.4, DOOR_H + 0.4, 0.1))
	m.use("beam", RIB)
	for z: float in [-0.9, -2.1]:
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(s * (DOOR_W - 0.06), DOOR_H * 0.5, z), Vector3(0.16, DOOR_H, 0.2), 0.03)
		m.box(Vector3(0, DOOR_H - 0.06, z), Vector3(DOOR_W * 2.0, 0.16, 0.2), 0.03)

## One half of the airlock door, closed position, in the frame of its bulkhead (Z into the car). s = -1 left, 1 right.
func _door_leaf(s: float) -> void:
	m.use("hull", Color(0.62, 0.68, 0.66, 0.8))
	var w := DOOR_W
	var o := PackedVector2Array([Vector2(0, 0), Vector2(s * w, 0), Vector2(s * w, DOOR_H - 0.7), Vector2(s * (w - 0.7), DOOR_H), Vector2(0, DOOR_H)])
	m.prism(o, -0.1, 0.08, 0.03)
	m.use("beam", FRAME)
	for v: float in [0.5, 1.35, 3.1, 3.75]:
		var vw := w - 0.25 if v < 3.6 else w - 0.75
		m.box(Vector3(s * (vw * 0.5 + 0.05), v, 0.12), Vector3(vw, 0.16, 0.12), 0.03)
		_rivets(Vector3(minf(s * 0.2, s * vw), v, 0.18), Vector3(maxf(s * 0.2, s * vw), v, 0.18), 0.3)
	m.box(Vector3(s * (w - 0.2), 1.75, 0.11), Vector3(0.18, 3.3, 0.1), 0.02)
	# hazard teeth along the meeting edge
	for k in 10:
		m.use("stripe", Color(0.95, 0.72, 0.16, 0.5) if k % 2 == 0 else Color(0.10, 0.11, 0.11, 0.2))
		m.box(Vector3(s * 0.09, 0.25 + k * 0.42, 0.1), Vector3(0.17, 0.41, 0.06), 0.01)
	# half of the round lock boss
	m.use("brass", BRASS)
	var boss := PackedVector2Array()
	for k in 13:
		var a := -PI * 0.5 + PI * k / 12.0
		boss.append(Vector2(s * cos(a) * 0.72, 2.25 + sin(a) * 0.72))
	m.prism(boss, 0.08, 0.26, 0.05)
	for k in 5:
		var a := -PI * 0.5 + PI * (k + 0.5) / 5.0
		_bolt(Vector3(s * cos(a) * 0.56, 2.25 + sin(a) * 0.56, 0.26), 0.06)

## The EXIT door halves as separate areas, so the car can slide them apart.
func door_leaves() -> void:
	for s: float in [-1.0, 1.0]:
		m.area("door_l" if s < 0.0 else "door_r")
		m.push_abs(Transform3D.IDENTITY)
		_door_leaf(s)
		m.pop()

# ---------------------------------------------------------------- pipes along the sills

func _pipes() -> void:
	m.push_abs(Transform3D.IDENTITY)
	for s: float in [-1.0, 1.0]:
		var plan := LEFT if s < 0.0 else RIGHT
		var k := 0
		while k < BAYS:
			if plan[k] in ["B", "H"]:
				k += 1
				continue
			var e := k
			while e < BAYS and not plan[e] in ["B", "H"]:
				e += 1
			var z0 := _bay_z(k) - 0.3
			var z1 := maxf(_bay_z(e) + 0.3, END_B + 0.5)
			var x := s * (HW - 0.34)
			_pipe(PackedVector3Array([Vector3(x, -0.4, z0), Vector3(x, 0.45, z0), Vector3(x, 0.62, z0 - 0.2), Vector3(x, 0.62, z1 + 0.2), Vector3(x, 0.45, z1), Vector3(x, -0.4, z1)]), 0.12, PIPE if s < 0.0 else PIPE_R, 2.8)
			_pipe(PackedVector3Array([Vector3(x + s * 0.08, 0.33, z0), Vector3(x + s * 0.08, 0.33, z1)]), 0.07, PIPE_Y, 2.1)
			vents.append([Vector3(x - s * 0.1, 0.75, lerpf(z0, z1, m.rf(0.2, 0.8))), m.rf(0.5, 0.9)])
			k = e
	m.pop()

# ---------------------------------------------------------------- decks, catwalk, bridges

func _entry_deck() -> void:
	m.at(Vector3(0, 0.22, 14.2))
	_grating(6.4, 6.4)
	m.pop()
	_solid(Vector3(0, 0.0, 14.2), Vector3(6.4, 0.44, 6.4))
	for s: float in [-1.0, 1.0]:
		m.use("deck", HULL2)
		m.box(Vector3(s * 3.9, 0.12, 14.2), Vector3(1.3, 0.3, 6.6), 0.04)
		_solid(Vector3(s * 3.9, 0.02, 14.2), Vector3(1.3, 0.5, 6.6))
		m.push_abs(Transform3D(Basis.IDENTITY, Vector3(s * 4.4, 0.27, 0)))
		_rail(Vector3(0, 0, 17.2), Vector3(0, 0, 11.0), 0.3)
		m.pop()
	# last plates broken off towards the trench
	for q: Array in [[-1.9, 9.6, 0.12, -0.10, 0.1], [1.5, 9.2, -0.2, 0.06, -0.08], [0.2, 7.2, 0.5, -0.16, 0.12]]:
		m.at(Vector3(q[0], ground(q[0], q[1]) + 0.2, q[1]), q[2], q[3], q[4])
		_grating(2.6, 2.3)
		m.pop()
	blockers.append([Vector3(0, 0, 14.2), 4.8])
	blockers.append([Vector3(0, 0, 9.0), 2.8])

func _left_deck() -> void:
	# Sunken grating on the left bank: each piece has settled its own way.
	for k in 6:
		var z := 8.0 - k * 3.9
		var x := -9.6 + m.rf(-0.25, 0.25)
		var y := ground(x, z) + 0.24 + m.rf(-0.06, 0.08)
		var b := Basis.from_euler(Vector3(m.rf(-0.05, 0.05), m.rf(-0.05, 0.05), m.rf(-0.07, 0.05)))
		m.push_abs(Transform3D(b, Vector3(x, y, z)))
		_grating(3.0, 3.75)
		if k in [1, 2, 4]:
			_rail(Vector3(1.4, 0, 1.8), Vector3(1.4, 0, -1.8), 0.45)
		m.pop()
		_solid(Vector3(x, y - 0.15, z), Vector3(3.0, 0.26, 3.75), b)
		blockers.append([Vector3(x, 0, z), 1.7])

func _catwalk() -> void:
	# Raised walkway on the right bank with its middle span fallen, and the stairs up to it.
	var y := 2.35
	for q: Array in [[-2.0, 4.0], [-6.0, 4.0], [-10.0, 4.0], [-21.5, 4.0], [-25.5, 4.0]]:
		m.at(Vector3(10.0, y, q[0]))
		_grating(2.0, q[1], y + 0.3)
		_rail(Vector3(-0.95, 0, q[1] * 0.5), Vector3(-0.95, 0, -q[1] * 0.5), 0.3)
		m.pop()
		_solid(Vector3(10.0, y - 0.1, q[0]), Vector3(2.0, 0.22, q[1]))
		blockers.append([Vector3(10.0, 0, q[0]), 1.3])
	for q: Array in [[-13.9, -0.46, 1.45, 4.0], [-18.2, 0.62, 1.2, 3.6]]: # the span that gave way
		var b := Basis(Vector3.RIGHT, q[1]) * Basis(Vector3.BACK, m.rf(-0.12, 0.12))
		m.push_abs(Transform3D(b, Vector3(10.0, q[2], q[0])))
		_grating(2.0, q[3])
		_rail(Vector3(-0.95, 0, q[3] * 0.5), Vector3(-0.95, 0, -q[3] * 0.5), 0.7)
		m.pop()
		_solid(Vector3(10.0, q[2] - 0.1, q[0]), Vector3(2.0, 0.2, q[3]), b)
		blockers.append([Vector3(10.0, 0, q[0]), 1.6])
	# stairs
	m.use("beam", BEAM)
	var n := 9
	for k in n:
		var t := float(k) / n
		m.box(Vector3(10.0, y - 0.16 - t * (y - 0.1), 0.15 + t * 3.0), Vector3(1.7, 0.06, 0.32), 0.01)
	for s: float in [-1.0, 1.0]:
		m.use("beam", BEAM)
		m.beam(Vector3(10.0 + s * 0.9, y - 0.1, 0.0), Vector3(10.0 + s * 0.9, -0.1, 3.2), 0.07, 0.26)
		m.use("stripe", Color(0.80, 0.62, 0.24, 0.8))
		m.tube(PackedVector3Array([Vector3(10.0 + s * 0.9, y + 1.0, 0.0), Vector3(10.0 + s * 0.9, 0.95, 3.1), Vector3(10.0 + s * 0.9, 0.0, 3.1)]), 0.03, 0.03, 6)
	_solid(Vector3(10.0, y * 0.5 - 0.15, 1.6), Vector3(1.8, 0.16, 4.1), Basis(Vector3.RIGHT, atan2(y, 3.2)))
	blockers.append([Vector3(10.0, 0, 1.8), 1.6])

## Bridge across the trench at z. `gap` = the part of its length (0..1 from, to) that has fallen in.
func _bridge(z: float, width: float, gap: Vector2, sag: float, yaw: float) -> void:
	var c := trench_c(z)
	var half := trench_w(z) + 1.7
	var n := 8
	for k in n:
		var t0 := float(k) / n
		var t1 := float(k + 1) / n
		var fallen := t1 > gap.x + 0.01 and t0 < gap.y - 0.01
		var x0 := c - half + t0 * half * 2.0
		var x1 := c - half + t1 * half * 2.0
		var y0 := 0.34 - sag * sin(t0 * PI)
		var y1 := 0.34 - sag * sin(t1 * PI)
		var ctr := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, z - (t0 + t1 - 1.0) * half * sin(yaw))
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, atan2(y1 - y0, x1 - x0))
		if fallen:
			ctr.y = ground(ctr.x, ctr.z + 0.8) + 0.45
			ctr.z += m.rf(-0.8, 1.2)
			b = Basis.from_euler(Vector3(m.rf(-0.5, 0.5), m.rf(-0.8, 0.8), m.rf(-0.5, 0.5)))
		m.push_abs(Transform3D(b, ctr))
		_grating(half * 2.0 / n * 1.01, width, 0.0, 0.9)
		if not fallen:
			for s: float in [-1.0, 1.0]:
				m.use("beam", BEAM)
				m.box(Vector3(0, -0.28, s * width * 0.42), Vector3(half * 2.0 / n + 0.02, 0.34, 0.12), 0.02)
				_rail(Vector3(-half / n, 0, s * (width * 0.5 - 0.05)), Vector3(half / n, 0, s * (width * 0.5 - 0.05)), 0.22)
		m.pop()
		_solid(ctr + b * Vector3(0, -0.12, 0), Vector3(half * 2.0 / n, 0.26, width), b)
	blockers.append([Vector3(c - half, 0, z), 1.6])
	blockers.append([Vector3(c + half, 0, z), 1.6])
	perches.append([Vector3(c - half + 0.6, 0.36, z + width * 0.4), Vector3.UP])

func _bridges() -> void:
	_bridge(-10.6, 2.3, Vector2(2, 2), 0.12, 0.05)
	_bridge(-36.6, 2.1, Vector2(0.375, 0.75), 0.25, -0.08)
	_bridge(-55.4, 2.3, Vector2(2, 2), 0.18, 0.06)

func _exit_deck() -> void:
	m.at(Vector3(0, 0.22, -67.2))
	_grating(6.2, 6.4)
	m.pop()
	_solid(Vector3(0, 0.0, -67.2), Vector3(6.2, 0.44, 6.4))
	for s: float in [-1.0, 1.0]:
		m.use("deck", HULL2)
		m.box(Vector3(s * 3.75, 0.12, -67.2), Vector3(1.2, 0.3, 6.6), 0.04)
		_solid(Vector3(s * 3.75, 0.02, -67.2), Vector3(1.2, 0.5, 6.6))
		m.push_abs(Transform3D(Basis.IDENTITY, Vector3(s * 4.2, 0.27, 0)))
		_rail(Vector3(0, 0, -64.0), Vector3(0, 0, -69.6), 0.2)
		m.pop()
		# guide lights that lead to the door
		for k in 4:
			m.use("metal", Color(0.10, 0.13, 0.14))
			m.box(Vector3(s * 3.3, 0.3, -64.6 - k * 1.6), Vector3(0.22, 0.08, 0.5), 0.02)
			m.use("cyan" if k % 2 == 0 else "magenta")
			m.box(Vector3(s * 3.3, 0.345, -64.6 - k * 1.6), Vector3(0.08, 0.03, 0.36))
	blockers.append([Vector3(0, 0, -67.2), 4.8])

func _columns() -> void:
	for p: Vector3 in pillar_spots():
		var y0 := ground(p.x, p.z) - 0.6
		m.at(Vector3(p.x, 0, p.z))
		m.use("beam", Color(0.40, 0.52, 0.54, 0.9))
		m.lathe(PackedVector2Array([Vector2(0.52, y0), Vector2(0.52, TOP)]), 18, true)
		m.lathe(PackedVector2Array([Vector2(0.95, y0), Vector2(0.95, y0 + 0.75), Vector2(0.62, y0 + 1.15), Vector2(0.52, y0 + 1.2)]), 12)
		m.lathe(PackedVector2Array([Vector2(0.52, TOP - 0.7), Vector2(0.85, TOP - 0.25), Vector2(0.85, TOP)]), 12)
		m.use("rust", Color(0.8, 0.74, 0.68, 1.0))
		for y: float in [1.15, 3.1, 5.05, 7.0]:
			m.lathe(PackedVector2Array([Vector2(0.52, y - 0.16), Vector2(0.61, y - 0.14), Vector2(0.61, y + 0.14), Vector2(0.52, y + 0.16)]), 18)
			for j in 9:
				m.push(Transform3D(Basis(Vector3.UP, TAU * j / 9.0), Vector3.ZERO))
				_bolt(Vector3(0, y, 0.61), 0.045)
				m.pop()
		m.use("cyan" if p.x > 0.0 else "magenta")
		for y: float in [2.1, 4.1]:
			m.lathe(PackedVector2Array([Vector2(0.52, y - 0.04), Vector2(0.555, y - 0.03), Vector2(0.555, y + 0.03), Vector2(0.52, y + 0.04)]), 18)
		m.pop()
		blockers.append([Vector3(p.x, 0, p.z), 1.0])
		for j in 5:
			var a := m.rf(0, TAU)
			var d := Vector3(cos(a), 0, sin(a))
			perches.append([Vector3(p.x, m.rf(0.6, 3.6), p.z) + d * 0.52, (d + Vector3.UP * 0.5).normalized()])

# ---------------------------------------------------------------- wrecks

## Whale fall: the skeleton lies along the trench floor, ribs standing up past the rim.
func _whale() -> void:
	m.use("bone", BONE)
	var z0 := -15.5
	var z1 := -29.5
	var spine: Array[Vector3] = []
	var n := 22
	for k in n + 1:
		var z := lerpf(z0, z1, float(k) / n)
		var x := trench_c(z) + 0.5 * sin(k * 0.35)
		spine.append(Vector3(x, ground(x, z) + 0.55 + 0.35 * sin(PI * k / n), z))
	for k in n:
		var p := spine[k]
		var d := (spine[k + 1] - p).normalized()
		var s := lerpf(0.45, 1.0, smoothstep(0.0, 0.5, float(k) / n))
		var x := d.cross(Vector3.UP).normalized()
		m.push_abs(Transform3D(Basis(x, x.cross(d), -d), p))
		# vertebra: drum, spine and wings
		m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
		m.lathe(PackedVector2Array([Vector2(0, -0.2), Vector2(0.30 * s, -0.2), Vector2(0.22 * s, 0.0), Vector2(0.30 * s, 0.2), Vector2(0, 0.2)]), 10)
		m.pop()
		m.prism(PackedVector2Array([Vector2(-0.07 * s, 0.2 * s), Vector2(0.07 * s, 0.2 * s), Vector2(0.05 * s, 0.95 * s), Vector2(-0.04 * s, 0.9 * s)]), -0.11, 0.11, 0.02)
		for e: float in [-1.0, 1.0]:
			m.prism(PackedVector2Array([Vector2(e * 0.2 * s, -0.06), Vector2(e * 0.72 * s, 0.08), Vector2(e * 0.7 * s, 0.18), Vector2(e * 0.2 * s, 0.1)]), -0.08, 0.08, 0.02)
		m.pop()
	for k in range(6, n - 1, 2): # ribs
		var p := spine[k]
		var t := float(k - 6) / (n - 7)
		var r := lerpf(2.0, 3.0, sin(PI * clampf(t * 1.1, 0.0, 1.0)))
		for e: float in [-1.0, 1.0]:
			if (k == 10 and e > 0.0) or (k == 16 and e < 0.0): # snapped off
				var q := p + Vector3(e * 1.9, 0.1, 0.4)
				q.y = ground(q.x, q.z) + 0.15
				m.push_abs(Transform3D.IDENTITY)
				m.tube(PackedVector3Array([q, q + Vector3(e * 0.6, 0.15, -0.7), q + Vector3(e * 0.8, 0.1, -1.6)]), 0.10, 0.04, 7)
				m.pop()
				continue
			var pts := PackedVector3Array()
			var tall := m.rf(0.9, 1.12)
			for j in 10:
				var a := lerpf(-0.15, 2.35, j / 9.0)
				pts.append(p + Vector3(e * r * 0.82 * sin(a), r * tall * (1.0 - cos(a)) * 0.86, 0.35 * sin(a)))
			m.push_abs(Transform3D.IDENTITY)
			m.tube(pts, 0.135, 0.055, 8)
			m.pop()
			for j in range(0, 9, 3):
				sticks.append([pts[j], pts[j + 3], 0.13])
			perches.append([pts[7], (Vector3(e, 0.6, 0)).normalized()])
	for k in range(0, n, 4):
		sticks.append([spine[k], spine[mini(k + 4, n)], 0.4])
	# Skull: long tapering upper jaw, brow, two lower jaw bows.
	var s0 := spine[n] + Vector3(0, 0.25, -0.2)
	var sz := z1 - 4.4
	var sx := trench_c(sz)
	var s1 := Vector3(sx, ground(sx, sz) + 0.5, sz)
	var dir := (s1 - s0)
	var l := dir.length()
	dir /= l
	var sd := dir.cross(Vector3.UP).normalized()
	m.push_abs(Transform3D(Basis(sd, sd.cross(dir), -dir), s0))
	var nu := 12
	var nv := 14
	var sp := PackedVector3Array()
	for i in nu + 1:
		var t := float(i) / nu
		var w := lerpf(1.15, 0.16, smoothstep(0.12, 1.0, t)) * (0.55 + 0.45 * smoothstep(0.0, 0.16, t))
		var h := lerpf(0.75, 0.14, smoothstep(0.1, 0.9, t)) * (0.6 + 0.4 * smoothstep(0.0, 0.14, t))
		for j in nv + 1:
			var a := TAU * j / nv
			var eye := 1.0 - 0.35 * exp(-pow((t - 0.2) * 9.0, 2.0)) * exp(-pow(sin(a) * 2.2 + 0.1, 2.0))
			sp.append(Vector3(cos(a) * w * eye, sin(a) * h + 0.28 * sin(t * PI), -t * l))
	m.patch(sp, nu, nv)
	m.box(Vector3(0, 0.1, 0.02), Vector3(1.0, 0.7, 0.3), 0.12)
	for e: float in [-1.0, 1.0]:
		m.tube(PackedVector3Array([Vector3(e * 1.0, -0.3, -0.2), Vector3(e * 1.35, -0.4, -l * 0.35), Vector3(e * 1.05, -0.35, -l * 0.75), Vector3(e * 0.3, -0.25, -l * 1.05)]), 0.16, 0.09, 8)
		m.prism(PackedVector2Array([Vector2(e * 0.7, 0.2), Vector2(e * 1.5, 0.05), Vector2(e * 1.5, 0.25), Vector2(e * 0.7, 0.5)]), -1.0, -0.7, 0.05)
	m.pop()
	sticks.append([s0, s1, 0.6])
	perches.append([s0 + Vector3(0, 0.95, -0.7), Vector3.UP])
	blockers.append([s0.lerp(s1, 0.5), 1.8])

## An old carriage of the same line, slid nose-first down the trench wall.
func _carriage() -> void:
	var l := 11.5
	var w := 2.9
	var z := -46.2
	var c := trench_c(z)
	var b := Basis.from_euler(Vector3(-0.13, 0.12, 0.30))
	var org := Vector3(c + 0.5, ground(c, z) + 1.25, z)
	m.push_abs(Transform3D(b, org))
	m.use("train", TRAIN)
	# floor, sides with window openings, arched roof, ends
	m.box(Vector3(0, -0.1, 0), Vector3(w, 0.22, l), 0.04)
	for s: float in [-1.0, 1.0]:
		m.push(Transform3D(Basis(Vector3(0, 0, -s), Vector3.UP, Vector3(s, 0, 0)), Vector3(s * w * 0.5, 0, 0)))
		# local X along the car, Z outwards
		m.use("train", TRAIN)
		m.box_mm(Vector3(-l * 0.5, 0.0, -0.06), Vector3(l * 0.5, 1.05, 0.02), 0.02)
		m.box_mm(Vector3(-l * 0.5, 2.0, -0.06), Vector3(l * 0.5, 2.3, 0.02), 0.02)
		var u := -l * 0.5
		var k := 0
		while u < l * 0.5 - 0.1:
			m.use("train", TRAIN)
			m.box_mm(Vector3(u, 1.05, -0.06), Vector3(u + 0.28, 2.0, 0.02), 0.02)
			if k == 2 or k == 6: # doorway: slid half open
				m.use("train", Kit.shade(TRAIN, 0.7))
				m.box_mm(Vector3(u + 0.34, 0.05, 0.03), Vector3(u + 0.95, 2.1, 0.08), 0.02)
				m.use("dark", Color(0.015, 0.03, 0.035))
				m.quad(Vector3(u + 0.95, 0.05, 0.03), Vector3(u + 1.38, 0.05, 0.03), Vector3(u + 1.38, 1.05, 0.03), Vector3(u + 0.95, 1.05, 0.03))
			elif u + 1.3 < l * 0.5:
				var o := _oct(u + 0.36, 1.12, u + 1.30, 1.94, 0.12)
				m.use("brass", BRASS)
				_window_frame(o, 0.06, 0.0, 0.06, false)
				if m.chance(0.5):
					_pane(o, 0.0, 0.3)
			u += 1.40
			k += 1
		m.use("stripe", Color(0.72, 0.28, 0.22, 0.7))
		m.box_mm(Vector3(-l * 0.5, 0.82, 0.02), Vector3(l * 0.5, 0.96, 0.045), 0.01)
		m.use("train", Kit.shade(TRAIN, 0.8))
		_rivets(Vector3(-l * 0.5, 0.2, 0.02), Vector3(l * 0.5, 0.2, 0.02), 0.45, 0.03)
		_rivets(Vector3(-l * 0.5, 2.18, 0.02), Vector3(l * 0.5, 2.18, 0.02), 0.45, 0.03)
		m.pop()
	m.use("train", Kit.shade(TRAIN, 0.85))
	var roof := PackedVector3Array()
	var ru := 10
	for i in ru + 1:
		var a := PI * i / ru
		for j in 13:
			var dent := 1.0 - 0.14 * exp(-pow((j - 8) * 0.7, 2.0)) * sin(a)
			roof.append(Vector3(-cos(a) * w * 0.53, 2.28 + sin(a) * 0.62 * dent, l * 0.5 + 0.15 - (l + 0.3) * j / 12.0))
	m.patch(roof, ru, 12)
	m.patch(roof, ru, 12, Vector2.ONE, true)
	for k in 4: # roof vents
		m.box(Vector3(0, 2.92, -l * 0.36 + k * l * 0.24), Vector3(0.5, 0.2, 0.8), 0.05)
	for e: float in [-1.0, 1.0]: # ends
		m.use("train", TRAIN)
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(s * w * 0.34, 1.12, e * l * 0.5), Vector3(w * 0.32, 2.3, 0.1), 0.03)
		m.box(Vector3(0, 2.3, e * l * 0.5), Vector3(w * 0.96, 0.5, 0.1), 0.03)
		m.use("rust", Color(0.7, 0.65, 0.6, 1.0))
		m.box(Vector3(0, -0.15, e * (l * 0.5 + 0.35)), Vector3(0.3, 0.26, 0.7), 0.05)
		for s: float in [-1.0, 1.0]:
			m.push(Transform3D(Basis(Vector3.RIGHT, e * PI * 0.5), Vector3(s * 0.85, -0.1, e * (l * 0.5 + 0.05))))
			m.cyl(Vector3.ZERO, 0.08, 0.35, 8)
			m.cyl(Vector3(0, 0.35, 0), 0.2, 0.08, 12, 0.18, 0.02)
			m.pop()
		# bogie
		m.box(Vector3(0, -0.45, e * l * 0.33), Vector3(2.1, 0.3, 2.2), 0.06)
		for s: float in [-1.0, 1.0]:
			for f: float in [-0.7, 0.7]:
				m.push(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(s * 1.05, -0.65, e * l * 0.33 + f)))
				m.lathe(PackedVector2Array([Vector2(0, -0.07), Vector2(0.44, -0.07), Vector2(0.44, 0.0), Vector2(0.38, 0.02), Vector2(0.36, 0.07), Vector2(0, 0.07)]), 16)
				m.pop()
	# benches inside, seen through the windows
	m.use("wood", Color(0.75, 0.62, 0.48, 0.0))
	for k in 6:
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(s * 0.95, 0.42, -4.4 + k * 1.75), Vector3(0.8, 0.08, 0.45), 0.02)
			m.box(Vector3(s * 0.95, 0.75, -4.4 + k * 1.75 + 0.22), Vector3(0.8, 0.6, 0.06), 0.02)
	m.use("lampm")
	m.box(Vector3(0.0, 2.2, 1.6), Vector3(0.12, 0.05, 0.9), 0.02)
	lamps.append([_world(Vector3(0, 1.8, 1.6)), Color(1.0, 0.35, 0.8), 1.8, 5.5, true])
	for k in 9:
		perches.append([_world(Vector3(m.rf(-0.8, 0.8), 2.80, m.rf(-5.2, 5.2))), (b * Vector3(m.rf(-0.3, 0.3), 1, 0)).normalized()])
	vents.append([_world(Vector3(0.9, 2.0, -3.0)), 1.0])
	m.pop()
	_solid(org + b * Vector3(0, 1.2, 0), Vector3(w, 3.0, l), b)
	for dz: float in [4.0, 0.0, -4.0]:
		blockers.append([Vector3(org.x, 0, z + dz), 2.4])

## Brass diving bell that came down with its chain.
func _bell() -> void:
	var p := Vector3(9.7, 0, 7.6)
	p.y = ground(p.x, p.z) + 1.15
	var b := Basis.from_euler(Vector3(0.10, 0.6, -0.16))
	m.push_abs(Transform3D(b, p))
	m.use("brass", BRASS)
	m.lathe(PackedVector2Array([Vector2(1.12, -1.2), Vector2(1.18, -1.05), Vector2(1.08, -0.95), Vector2(1.10, 0.2), Vector2(0.98, 0.75), Vector2(0.66, 1.15), Vector2(0.28, 1.32), Vector2(0.0, 1.36)]), 24, true)
	m.use("rust", Color(0.75, 0.7, 0.62, 1.0))
	for y: float in [-0.95, -0.1, 0.72]:
		var r := 1.14 if y < 0.5 else 1.02
		m.lathe(PackedVector2Array([Vector2(r - 0.06, y - 0.07), Vector2(r + 0.03, y - 0.06), Vector2(r + 0.03, y + 0.06), Vector2(r - 0.06, y + 0.07)]), 24)
	for k in 4:
		m.push(Transform3D(Basis(Vector3.UP, TAU * k / 4.0), Vector3(0, 0.3, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 1.04)))
		m.use("brass", BRASS)
		m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
		m.lathe(PackedVector2Array([Vector2(0.37, 0.0), Vector2(0.36, 0.1), Vector2(0.30, 0.15), Vector2(0.24, 0.12), Vector2(0.24, 0.0)]), 16, true)
		m.pop()
		m.use("lampw")
		var o := PackedVector2Array()
		for j in 12:
			o.append(Vector2(cos(TAU * j / 12.0), sin(TAU * j / 12.0)) * 0.25)
		m.prism(o, 0.0, 0.06)
		m.use("metal", Color(0.2, 0.2, 0.16))
		for s: float in [-0.09, 0.09]:
			m.box(Vector3(s, 0, 0.12), Vector3(0.025, 0.52, 0.025))
		m.pop()
	m.use("rust", Color(0.75, 0.7, 0.62, 1.0))
	var ring := PackedVector3Array()
	for j in 13:
		ring.append(Vector3(cos(TAU * j / 12.0) * 0.2, 1.52 + sin(TAU * j / 12.0) * 0.2, 0))
	m.tube(ring, 0.045, 0.045, 6, false)
	var top := _world(Vector3(0, 1.7, 0))
	m.pop()
	_chain(PackedVector3Array([top, top + Vector3(-0.5, -0.4, -0.5), Vector3(p.x - 1.3, ground(p.x - 1.3, p.z - 1.2) + 0.1, p.z - 1.2), Vector3(p.x - 2.0, ground(p.x - 2.0, p.z - 2.8) + 0.1, p.z - 2.8)]), 0.13)
	lamps.append([p + Vector3(-1.5, 0.5, -0.3), Color(1.0, 0.75, 0.42), 1.5, 5.5, false])
	vents.append([p + Vector3(-0.8, -0.9, 0.6), 1.2])
	_solid(p + Vector3(0, 0.05, 0), Vector3(2.0, 2.5, 2.0), b)
	blockers.append([p, 1.7])

func _chain(path: PackedVector3Array, link: float) -> void:
	m.use("rust", Color(0.62, 0.55, 0.50, 1.0))
	m.push_abs(Transform3D.IDENTITY)
	var k := 0
	for i in path.size() - 1:
		var l := path[i].distance_to(path[i + 1])
		var n := maxi(int(l / (link * 1.5)), 1)
		var d := (path[i + 1] - path[i]).normalized()
		var x := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized()
		for j in n:
			var c := path[i].lerp(path[i + 1], (j + 0.5) / n)
			var y := x if k % 2 == 0 else x.cross(d)
			var pts := PackedVector3Array()
			for q in 9:
				var a := TAU * q / 8.0
				pts.append(c + d * cos(a) * link + y * sin(a) * link * 0.62)
			m.tube(pts, link * 0.2, link * 0.2, 5, false)
			k += 1
	m.pop()

## The big anchor leaning by the last bridge, its chain running to the roof girder.
func _anchor() -> void:
	var p := Vector3(-9.8, 0, -58.4)
	p.y = ground(p.x, p.z)
	m.push_abs(Transform3D(Basis.from_euler(Vector3(0.28, 0.7, 0.42)), p))
	m.use("rust", Color(0.72, 0.66, 0.60, 1.0))
	m.box(Vector3(0, 1.75, 0), Vector3(0.28, 3.3, 0.24), 0.06)
	m.box(Vector3(0, 3.0, 0), Vector3(0.22, 0.2, 2.4), 0.05)
	for s: float in [-1.0, 1.0]:
		m.tube(PackedVector3Array([Vector3(0, 0.05, 0), Vector3(s * 0.65, 0.16, 0), Vector3(s * 1.2, 0.6, 0), Vector3(s * 1.45, 1.2, 0)]), 0.19, 0.10, 8)
		m.push(Transform3D(Basis(Vector3.BACK, -s * 0.35), Vector3(s * 1.36, 1.0, 0)))
		m.prism(PackedVector2Array([Vector2(-0.36, -0.28), Vector2(0.36, -0.28), Vector2(0.0, 0.72)]), -0.05, 0.05, 0.02)
		m.pop()
		m.box(Vector3(0, 3.0, s * 1.2), Vector3(0.3, 0.3, 0.16), 0.06)
	var ring := PackedVector3Array()
	for j in 13:
		ring.append(Vector3(0, 3.62 + sin(TAU * j / 12.0) * 0.24, cos(TAU * j / 12.0) * 0.24))
	m.tube(ring, 0.055, 0.055, 6, false)
	var top := _world(Vector3(0, 3.85, 0))
	m.pop()
	_chain(PackedVector3Array([top, top + Vector3(0.2, -0.9, -0.8), top + Vector3(0.7, -0.5, -2.0), Vector3(-6.3, TOP - 0.4, -63.2)]), 0.17)
	sticks.append([p + Vector3(0, 0.2, 0), top, 0.25])
	blockers.append([p, 1.9])

## Closed treasure chests (the car adds the models) and drums spilled round the wrecks.
func _lost_cargo() -> void:
	for q: Array in [
		[-4.4, 5.6, 0.7, 1.15], [7.2, 4.2, -0.6, 1.0], [-11.2, -15.6, 1.2, 1.1], [8.1, -7.2, 2.6, 1.05], [-8.6, -20.4, 0.4, 1.25], [7.9, -33.4, -0.9, 1.1],
		[-9.4, -37.6, 1.7, 1.2], [9.3, -41.0, 0.3, 1.0], [10.6, -49.4, -1.3, 1.25], [-8.3, -51.8, 0.9, 1.1], [8.6, -62.2, -0.4, 1.2], [-6.6, -63.6, 0.6, 1.05]]:
		_chest(q[0], q[1], q[2], q[3])
	for q: Array in [[-1.2, -13.6, 0.4, 1.15], [1.5, -38.4, -2.2, 1.0], [-0.6, -53.2, 2.9, 1.1]]: # and three that went down into the trench
		_chest(trench_c(q[1]) + q[0], q[1], q[2], q[3])
	for q: Array in [[-5.6, 9.8], [11.2, -35.4], [-11.0, -46.2], [5.6, -61.0], [-10.9, 11.6]]: # drums
		var y := ground(q[0], q[1])
		var yaw := m.rf(0, TAU)
		m.push_abs(Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5 - 0.12), Vector3(q[0], y + 0.28, q[1])))
		m.use("pipe", PIPE_Y if m.chance(0.5) else PIPE_R)
		m.lathe(PackedVector2Array([Vector2(0, -0.45), Vector2(0.31, -0.45), Vector2(0.33, -0.42), Vector2(0.31, -0.39), Vector2(0.31, -0.16), Vector2(0.335, -0.14), Vector2(0.31, -0.12), Vector2(0.31, 0.12), Vector2(0.335, 0.14), Vector2(0.31, 0.16), Vector2(0.31, 0.42), Vector2(0.33, 0.45), Vector2(0.29, 0.45), Vector2(0.29, 0.41), Vector2(0, 0.41)]), 16)
		m.pop()
		_solid(Vector3(q[0], y + 0.28, q[1]), Vector3(0.62, 0.6, 0.9), Basis(Vector3.UP, yaw))
		blockers.append([Vector3(q[0], 0, q[1]), 0.6])

func _chest(x: float, z: float, yaw: float, size: float) -> void:
	var p := Vector3(x, ground(x, z) - 0.12 * size, z)
	var up := normal_at(x, z).lerp(Vector3.UP, 0.5).normalized()
	chests.append([p, up, yaw, m.rf(-0.14, 0.14), m.rf(-0.14, 0.14), size])
	blockers.append([Vector3(x, 0, z), size * 0.85])

# ---------------------------------------------------------------- colliders of the shell

func _shell_solids() -> void:
	var zc := (END_A + END_B) * 0.5
	var l := END_A - END_B + 8.0
	for s: float in [-1.0, 1.0]:
		_solid(Vector3(s * (HW + 0.5), 0, zc), Vector3(1.0, 14.0, l))
		for j in 3:
			var p := _arch_pt(s, PI * 0.5 * j / 3.0)
			var q := _arch_pt(s, PI * 0.5 * (j + 1) / 3.0)
			var y := (q - p).normalized()
			var b := Basis(y.cross(Vector3.BACK), y, Vector3.BACK)
			var away := b.x * signf(b.x.dot(p - Vector3(s * HX * 0.5, YH, 0)))
			_solid((p + q) * 0.5 + away * 0.5 + Vector3(0, 0, zc), Vector3(1.0, p.distance_to(q) + 0.5, l), b)
		for k in BAYS + 1:
			_solid(Vector3(s * (HW - 0.2), 2.4, _bay_z(k)), Vector3(0.5, 6.0, 0.4))
		# EXIT bulkhead on both sides of the door, and the chamber walls
		_solid(Vector3(s * (DOOR_W + (HW - DOOR_W) * 0.5), 3.0, END_B - 0.3), Vector3(HW - DOOR_W, 13.0, 0.6))
		_solid(Vector3(s * (DOOR_W + 0.45), 2.0, END_B - TUNNEL * 0.5), Vector3(0.8, 6.0, TUNNEL))
	_solid(Vector3(0, TOP + 0.5, zc), Vector3(HX * 2.0 + 1.0, 1.0, l))
	_solid(Vector3(0, 3.0, END_A + 0.4), Vector3(HW * 2.0, 13.0, 0.8))
	_solid(Vector3(0, DOOR_H + 4.0, END_B - 1.6), Vector3(DOOR_W * 2.0 + 1.0, 8.0, TUNNEL))
	_solid(Vector3(0, -0.42, END_B - TUNNEL * 0.5), Vector3(DOOR_W * 2.0 + 1.0, 1.0, TUNNEL + 0.4))
	_solid(Vector3(0, 3.0, END_B - TUNNEL - 0.3), Vector3(DOOR_W * 2.0 + 1.0, 9.0, 0.6))
	for p: Vector3 in pillar_spots():
		sticks.append([Vector3(p.x, ground(p.x, p.z) - 0.5, p.z), Vector3(p.x, TOP, p.z), 0.6])
