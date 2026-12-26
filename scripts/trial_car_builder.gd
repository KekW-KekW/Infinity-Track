extends RefCounted
## Models the hull of the Trial car (level_plane_1) into a lost_city_meshes kit: a ribbed cyberpunk training carriage in five sections along -Z,
## boarding bay > traversal lanes > blade range > drone bay > EXIT. The things standing in it are in trial_car_props.gd.
## trial_car_world.gd turns `m.areas` into meshes, `solids` into colliders, `lamps` into lights and `labels` into lettering.
## Everything is built at scale 1 and multiplied by tutorial_car_scale.

const Kit := preload("res://scripts/lost_city_meshes.gd")
const Mats := preload("res://scripts/trial_car_materials.gd")

const HW := 13.0          # inner half width, same as the old car
const KNEE := 4.7         # the wall leans in from here
const ROOF := 7.4
const ROOF_X := 10.0      # half width of the flat roof
const REAR := 20.6        # wall behind the SKIP door
const FRONT := -71.2      # wall behind the EXIT
const DEPTH := 0.34       # wall panels sit this far behind the ribs
const RIBS := [17.9, 10.9, 3.9, -3.1, -10.1, -17.1, -24.1, -31.1, -38.1, -45.1, -52.1, -59.1, -66.1]
const TRENCH_A := 11.15   # open grating between these two
const TRENCH_B := 12.45
const GATE_Z := -35.6
const GATE_HW := 9.6
const GATE_H := 3.4

const STEEL := Color(0.30, 0.34, 0.40, 0.45)
const STEEL_L := Color(0.45, 0.50, 0.57, 0.5)
const STEEL_D := Color(0.15, 0.17, 0.21, 0.35)
const DARK := Color(0.07, 0.08, 0.10, 0.2)
const BLUE := Color(0.13, 0.30, 0.40, 0.75)
const PLUM := Color(0.36, 0.14, 0.32, 0.75)
const YELLOW := Color(0.80, 0.55, 0.09, 0.85)
const COPPER := Color(0.62, 0.36, 0.22, 0.4)
const GREY := Color(0.42, 0.45, 0.48, 0.35)

## Left wall, right wall, from the boarding bay to the EXIT.
const BAYS := [
	["window", "lockers"], ["screens", "window"], ["window", "window"], ["service", "window"], ["window", "fans"],
	["rack", "service"], ["window", "screens"], ["fans", "window"], ["dock", "dock"], ["window", "dock"], ["dock", "window"], ["dock", "dock"], ["service", "screens"],
]

var m: Kit
var solids: Array[Dictionary] = []   # {xf, size, prop}
var lamps: Array[Dictionary] = []    # {p, kind}
var labels: Array[Dictionary] = []   # {text, xf, px, col}
var fans: Array[Transform3D] = []
var hanging: Array[Dictionary] = []  # {area, p}: parts that swing with the train
var s := 1.0
var _bay_i := 0

func build_hull(scale_: float) -> void:
	s = scale_
	m = Kit.new(1907)
	m.push(Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3.ZERO))
	_deck()
	_walls()
	for k in RIBS.size():
		m.area("ribs%d" % (k / 3))
		_rib(RIBS[k])
	_roof()
	_ends()
	_bulkhead(3.9, "01  TRAVERSAL", 1.0)
	_bulkhead(-17.1, "02  BLADE RANGE", -1.0)
	_gate()
	_bulkhead(-66.1, "EXIT", 1.0)

# ---------------------------------------------------------------- helpers

func solid(c: Vector3, size: Vector3, yaw: float = 0.0, prop: bool = false) -> void:
	solids.append({"xf": Transform3D(Basis(Vector3.UP, yaw), c * s), "size": size * s, "prop": prop})

func label(text: String, p: Vector3, yaw: float, px: float, col: Color, pitch: float = 0.0) -> void:
	labels.append({"text": text, "xf": Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), p * s), "px": px * s, "col": col})

func lamp(p: Vector3, kind: String) -> void:
	lamps.append({"p": p * s, "kind": kind})

func neon(c: Color) -> void:
	m.use("neon", c)

func side_col(side: float) -> Color:
	return Mats.CYAN if side < 0.0 else Mats.MAGENTA

func bolt(p: Vector3, axis: Vector3, r: float = 0.035) -> void:
	var b := Basis(Vector3.RIGHT, PI) if axis.y < -0.99 else Basis(Quaternion(Vector3.UP, axis.normalized()))
	m.push(Transform3D(b, p))
	m.lathe(PackedVector2Array([Vector2(r, 0), Vector2(r * 0.8, r * 0.55), Vector2(0, r * 0.55)]), 6)
	m.pop()

func bolts(a: Vector3, b: Vector3, step: float, axis: Vector3, r: float = 0.035) -> void:
	var n := maxi(int(round(a.distance_to(b) / step)), 1)
	for k in n + 1:
		bolt(a.lerp(b, float(k) / n), axis, r)

## Frame on a side wall: X to the right seen from the room, Y up, Z into the room. Returns its length.
func face(side: float, z0: float, z1: float) -> float:
	m.push(Transform3D(Basis(Vector3(0, 0, side), Vector3.UP, Vector3(-side, 0, 0)), Vector3(side * HW, 0, z0 if side < 0.0 else z1)))
	return z0 - z1

## The same point of that frame in car space.
func wall_point(side: float, z0: float, z1: float, u: float, v: float, w: float) -> Vector3:
	return Vector3(side * (HW - w), v, z0 - u if side < 0.0 else z1 + u)

static func round_rect(u0: float, u1: float, v0: float, v1: float, r: float, n: int = 4) -> PackedVector2Array:
	var o := PackedVector2Array()
	for c: Array in [[u1 - r, v0 + r, -PI * 0.5], [u1 - r, v1 - r, 0.0], [u0 + r, v1 - r, PI * 0.5], [u0 + r, v0 + r, PI]]:
		for k in n + 1:
			var a: float = c[2] + PI * 0.5 * k / n
			o.append(Vector2(c[0] + cos(a) * r, c[1] + sin(a) * r))
	return o

## Rectangle with cut corners, the shape the techno wall picture uses everywhere.
static func cut_rect(u0: float, u1: float, v0: float, v1: float, c: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(u0 + c, v0), Vector2(u1 - c, v0), Vector2(u1, v0 + c), Vector2(u1, v1 - c), Vector2(u1 - c, v1), Vector2(u0 + c, v1), Vector2(u0, v1 - c), Vector2(u0, v0 + c)])

## Flat ring between two outlines of the same length, standing `h` off the wall, with its inner and outer edges.
func ring(o: PackedVector2Array, i: PackedVector2Array, h: float, back: float) -> void:
	for k in o.size():
		var j := (k + 1) % o.size()
		m.quad(Vector3(o[k].x, o[k].y, h), Vector3(o[j].x, o[j].y, h), Vector3(i[j].x, i[j].y, h), Vector3(i[k].x, i[k].y, h))
		m.quad(Vector3(o[k].x, o[k].y, back), Vector3(o[j].x, o[j].y, back), Vector3(o[j].x, o[j].y, h), Vector3(o[k].x, o[k].y, h))
		m.quad(Vector3(i[j].x, i[j].y, back), Vector3(i[k].x, i[k].y, back), Vector3(i[k].x, i[k].y, h), Vector3(i[j].x, i[j].y, h))

func circle(c: Vector3, r: float, ax: Vector3, ay: Vector3, n: int = 28, a0: float = 0.0, a1: float = TAU) -> PackedVector3Array:
	var p := PackedVector3Array()
	for k in n + 1:
		var a := lerpf(a0, a1, float(k) / n)
		p.append(c + ax * cos(a) * r + ay * sin(a) * r)
	return p

## Pipe with collars every `step` metres.
func pipe(pts: PackedVector3Array, r: float, step: float = 1.8, sides: int = 10) -> void:
	m.tube(pts, r, r, sides, false)
	for k in pts.size() - 1:
		var l := pts[k].distance_to(pts[k + 1])
		if l < step * 0.8:
			continue
		var d := (pts[k + 1] - pts[k]) / l
		var n := int(l / step)
		for j in n:
			var q := pts[k] + d * l * (j + 0.5) / n
			m.tube(PackedVector3Array([q - d * 0.05, q + d * 0.05]), r * 1.28, r * 1.28, sides)

## Smooth bend through the points.
func curve(pts: Array, n: int = 5) -> PackedVector3Array:
	var o := PackedVector3Array()
	for k in pts.size() - 1:
		var a: Vector3 = pts[maxi(k - 1, 0)]
		var b: Vector3 = pts[k]
		var c: Vector3 = pts[k + 1]
		var d: Vector3 = pts[mini(k + 2, pts.size() - 1)]
		for j in n:
			o.append(b.cubic_interpolate(c, a, d, float(j) / n))
	o.append(pts[pts.size() - 1])
	return o

func hose(pts: Array, r: float, c: Color = Color(0.045, 0.047, 0.055)) -> void:
	m.use("rubber", c)
	m.tube(curve(pts), r, r, 7, false)

## Louvred vent in the wall plane (local XY, facing +Z), in the current colour.
func louvre(u0: float, v0: float, u1: float, v1: float, z: float, n: int) -> void:
	var c := m.col
	m.use("panel", DARK)
	m.box(Vector3((u0 + u1) * 0.5, (v0 + v1) * 0.5, z), Vector3(u1 - u0, v1 - v0, 0.012))
	m.use("panel", c)
	ring(round_rect(u0 - 0.05, u1 + 0.05, v0 - 0.05, v1 + 0.05, 0.05, 2), round_rect(u0, u1, v0, v1, 0.03, 2), z + 0.05, z)
	for k in n:
		m.push(Transform3D(Basis(Vector3.RIGHT, 0.62), Vector3((u0 + u1) * 0.5, lerpf(v0, v1, (k + 0.5) / n), z + 0.02)))
		m.box(Vector3.ZERO, Vector3(u1 - u0, 0.012, (v1 - v0) / n * 0.9))
		m.pop()

## Neon tube lying in a channel: two steel lips with the tube between them.
func tube_light(a: Vector3, b: Vector3, out: Vector3, c: Color, r: float = 0.028) -> void:
	var d := (b - a).normalized()
	var sd := d.cross(out).normalized()
	m.use("frame", STEEL_D)
	for q: float in [-1.0, 1.0]:
		m.beam(a + sd * q * r * 2.7 + out * r * 0.6, b + sd * q * r * 2.7 + out * r * 0.6, r * 1.9, r * 1.9)
	neon(c)
	m.tube(PackedVector3Array([a + out * r * 1.1, b + out * r * 1.1]), r, r, 6, false)
	m.use("chrome", Color(0.4, 0.42, 0.46))
	for q: Vector3 in [a, b]:
		m.tube(PackedVector3Array([q + out * r * 1.1, q + out * r * 1.1 + d * (0.05 if q == a else -0.05)]), r * 1.5, r * 1.5, 6)

# ---------------------------------------------------------------- deck

func _deck() -> void:
	var zs: Array = [REAR] + RIBS + [FRONT]
	for k in zs.size() - 1:
		var z0: float = zs[k]
		var z1: float = zs[k + 1]
		var zc := (z0 + z1) * 0.5
		m.area("deck%d" % (k / 2))
		m.use("deck")
		m.quad(Vector3(-TRENCH_A, 0, z0), Vector3(TRENCH_A, 0, z0), Vector3(TRENCH_A, 0, z1), Vector3(-TRENCH_A, 0, z1))
		for side: float in [-1.0, 1.0]:
			var a := side * TRENCH_A
			var b := side * TRENCH_B
			var l := minf(a, b)
			var r := maxf(a, b)
			m.use("panel", DARK) # the trench: bottom and walls
			m.quad(Vector3(l, -0.62, z0), Vector3(r, -0.62, z0), Vector3(r, -0.62, z1), Vector3(l, -0.62, z1))
			m.quad(Vector3(l, -0.62, z1), Vector3(l, 0.0, z1), Vector3(l, 0.0, z0), Vector3(l, -0.62, z0))
			m.quad(Vector3(r, -0.62, z0), Vector3(r, 0.0, z0), Vector3(r, 0.0, z1), Vector3(r, -0.62, z1))
			m.use("pipe", COPPER)
			m.tube(PackedVector3Array([Vector3(a + side * 0.28, -0.42, z0), Vector3(a + side * 0.28, -0.42, z1)]), 0.085, 0.085, 8, false)
			m.use("pipe", GREY)
			m.tube(PackedVector3Array([Vector3(a + side * 0.54, -0.46, z0), Vector3(a + side * 0.54, -0.46, z1)]), 0.06, 0.06, 8, false)
			m.use("rubber", Color(0.05, 0.05, 0.06))
			for j in 3:
				m.tube(PackedVector3Array([Vector3(a + side * (0.78 + 0.09 * j), -0.55, z0), Vector3(a + side * (0.80 + 0.07 * j), -0.50 - 0.04 * j, zc), Vector3(a + side * (0.78 + 0.09 * j), -0.55, z1)]), 0.035, 0.035, 6, false)
			neon(side_col(side))
			m.box(Vector3(b - side * 0.03, -0.24, zc), Vector3(0.035, 0.05, z0 - z1))
			m.use("grate", Color(0.36, 0.39, 0.43))
			m.quad(Vector3(l, -0.012, z0), Vector3(r, -0.012, z0), Vector3(r, -0.012, z1), Vector3(l, -0.012, z1))
			m.use("frame", STEEL_L)
			for x: float in [a, b]:
				m.box(Vector3(x, 0.004, zc), Vector3(0.11, 0.045, z0 - z1), 0.012)
			var n := maxi(int((z0 - z1) / 1.75), 1)
			for j in n + 1:
				m.box(Vector3((a + b) * 0.5, -0.006, lerpf(z0, z1, float(j) / n)), Vector3(absf(b - a), 0.03, 0.07), 0.008)
			m.use("panel", STEEL_D)
			var o := side * (HW + DEPTH)
			m.quad(Vector3(minf(b, o), 0, z0), Vector3(maxf(b, o), 0, z0), Vector3(maxf(b, o), 0, z1), Vector3(minf(b, o), 0, z1))
		if k > 0: # a bolted joint strip across the deck at every rib
			m.use("frame", STEEL)
			m.box(Vector3(0, 0.004, z0), Vector3(TRENCH_A * 2.0, 0.02, 0.42), 0.008)
			for x in 24:
				bolt(Vector3(-TRENCH_A + 0.5 + x * (TRENCH_A * 2.0 - 1.0) / 23.0, 0.013, z0 + (0.13 if x % 2 == 0 else -0.13)), Vector3.UP, 0.03)

# ---------------------------------------------------------------- side walls

func _walls() -> void:
	var zs: Array = [REAR] + RIBS + [FRONT]
	for k in zs.size() - 1:
		_bay_i = k
		for e in 2:
			var side := -1.0 if e == 0 else 1.0
			m.area("wall%d" % (k / 2))
			_bay(side, zs[k], zs[k + 1], "plain" if k == 0 else String(BAYS[k - 1][e]))
			_haunch(side, zs[k], zs[k + 1])
	for side: float in [-1.0, 1.0]:
		solid(Vector3(side * (HW + 0.35), ROOF * 0.5, (REAR + FRONT) * 0.5), Vector3(0.7, ROOF, REAR - FRONT + 1.0))
		solid(Vector3(side * (HW - 0.2), 0.3, (REAR + FRONT) * 0.5), Vector3(0.5, 0.6, REAR - FRONT))

func _bay(side: float, z0: float, z1: float, kind: String) -> void:
	var l := face(side, z0, z1)
	var c := l * 0.5
	if kind == "window":
		_window_bay(l, side)
	else:
		m.use("wall")
		m.quad(Vector3(0, 0, -DEPTH), Vector3(l, 0, -DEPTH), Vector3(l, KNEE, -DEPTH), Vector3(0, KNEE, -DEPTH))
	_trunking(l, side)
	m.use("frame", STEEL) # ledge where the wall leans in
	m.box(Vector3(c, KNEE - 0.06, -0.1), Vector3(l, 0.2, 0.5), 0.04)
	m.use("pipe", GREY)
	m.tube(PackedVector3Array([Vector3(0, KNEE - 0.28, 0.04), Vector3(l, KNEE - 0.28, 0.04)]), 0.05, 0.05, 8, false)
	m.use("pipe", COPPER)
	m.tube(PackedVector3Array([Vector3(0, KNEE - 0.42, 0.0), Vector3(l, KNEE - 0.42, 0.0)]), 0.035, 0.035, 8, false)
	match kind:
		"service": _service(l)
		"screens": _screens(l, side, z0, z1)
		"lockers": _lockers(l, side, z0, z1)
		"dock": _dock(l, side, z0, z1)
		"rack": _rack(l, side, z0, z1)
		"fans": _fans(l, side, z0, z1)
	m.pop()

## Cable trunking along the foot of the wall, lit from underneath.
func _trunking(l: float, side: float) -> void:
	m.use("frame", STEEL_D)
	m.box(Vector3(l * 0.5, 0.36, 0.02), Vector3(l, 0.46, 0.74), 0.05)
	m.use("panel", STEEL)
	var n := maxi(int(l / 1.7), 1)
	for k in n:
		var a := l * (k + 0.5) / n
		m.box(Vector3(a, 0.37, 0.4), Vector3(l / n - 0.1, 0.3, 0.035), 0.012)
		for q: float in [-1.0, 1.0]:
			for v: float in [0.28, 0.46]:
				bolt(Vector3(a + q * (l / n * 0.5 - 0.16), v, 0.417), Vector3.BACK, 0.022)
	neon(side_col(side))
	m.box(Vector3(l * 0.5, 0.115, 0.34), Vector3(l, 0.03, 0.05))

func _window_bay(l: float, side: float) -> void:
	var v0 := 1.35
	var v1 := 3.95
	m.use("wall")
	for q: Array in [[0.0, l, 0.0, v0 + 0.1], [0.0, l, v1 - 0.1, KNEE], [0.0, 0.62, v0, v1], [l - 0.62, l, v0, v1], [l * 0.5 - 0.22, l * 0.5 + 0.22, v0, v1]]:
		m.quad(Vector3(q[0], q[2], -DEPTH), Vector3(q[1], q[2], -DEPTH), Vector3(q[1], q[3], -DEPTH), Vector3(q[0], q[3], -DEPTH))
	for e in 2:
		var a := 0.72 if e == 0 else l * 0.5 + 0.28
		var b := l * 0.5 - 0.28 if e == 0 else l - 0.72
		var inner := round_rect(a, b, v0 + 0.08, v1 - 0.08, 0.34)
		m.use("frame", STEEL_L)
		ring(round_rect(a - 0.2, b + 0.2, v0 - 0.12, v1 + 0.12, 0.42), inner, -0.12, -DEPTH - 0.22)
		m.use("rubber", Color(0.03, 0.032, 0.038)) # gasket
		ring(inner, round_rect(a + 0.07, b - 0.07, v0 + 0.15, v1 - 0.15, 0.28), -0.22, -0.4)
		var ctr := Vector3((a + b) * 0.5, (v0 + v1) * 0.5, -0.34)
		m.use("frame", STEEL)
		for k in range(0, inner.size(), 2):
			var o := (inner[k] - Vector2(ctr.x, ctr.y)).normalized() * 0.1
			bolt(Vector3(inner[k].x + o.x, inner[k].y + o.y, -0.12), Vector3.BACK, 0.028)
		m.use("glass")
		for k in inner.size():
			var p := inner[k]
			var q := inner[(k + 1) % inner.size()]
			m.quad_c(Vector3(p.x, p.y, ctr.z), Vector3(q.x, q.y, ctr.z), ctr, ctr, Color(0, 1, 1), Color(0, 1, 1), Color.WHITE, Color.WHITE, Vector2.ZERO, Vector2.ZERO, Vector2.ONE, Vector2.ONE)
	m.use("frame", STEEL) # sill with a grab rail
	m.box(Vector3(l * 0.5, v0 - 0.2, -0.1), Vector3(l - 0.9, 0.14, 0.4), 0.04)
	m.use("chrome", Color(0.5, 0.53, 0.58))
	m.tube(PackedVector3Array([Vector3(0.7, v0 - 0.02, 0.1), Vector3(l - 0.7, v0 - 0.02, 0.1)]), 0.03, 0.03, 8)
	for k in 4:
		var u := lerpf(0.9, l - 0.9, k / 3.0)
		m.tube(PackedVector3Array([Vector3(u, v0 - 0.14, 0.02), Vector3(u, v0 - 0.02, 0.1)]), 0.018, 0.018, 6)
	tube_light(Vector3(0.9, v1 + 0.3, -DEPTH + 0.02), Vector3(l - 0.9, v1 + 0.3, -DEPTH + 0.02), Vector3.BACK, side_col(-side))

## Wall leaning in to the roof, with inset panels, vents and a long neon tube.
func _haunch(side: float, z0: float, z1: float) -> void:
	var l := face(side, z0, z1)
	var h := Vector2(HW - ROOF_X, ROOF - KNEE).length()
	var y := Vector3(0, ROOF - KNEE, HW - ROOF_X) / h
	m.push(Transform3D(Basis(Vector3.RIGHT, y, Vector3.RIGHT.cross(y)), Vector3(0, KNEE, 0)))
	m.use("panel", STEEL_D)
	m.quad(Vector3(0, 0, 0), Vector3(l, 0, 0), Vector3(l, h, 0), Vector3(0, h, 0))
	var n := 3 if l > 4.0 else 1
	for k in n:
		var a := 0.62 + (l - 1.24) * k / n + 0.06
		var b := 0.62 + (l - 1.24) * (k + 1) / n - 0.06
		m.use("panel", Kit.shade(STEEL, 0.95 + 0.12 * ((k + _bay_i) % 2)))
		m.prism(cut_rect(a, b, 0.25, 1.95, 0.22), 0.0, 0.07, 0.025)
		for q: Array in [[a + 0.14, 0.62], [b - 0.14, 0.62], [a + 0.14, 1.58], [b - 0.14, 1.58]]:
			bolt(Vector3(q[0], q[1], 0.07), Vector3.BACK, 0.03)
		if (k + _bay_i) % 3 == 0:
			m.use("panel", STEEL_L)
			louvre(a + 0.34, 0.72, b - 0.34, 1.5, 0.075, 7)
		elif (k + _bay_i) % 3 == 1:
			m.use("panel", PLUM if side > 0.0 else BLUE)
			m.box(Vector3((a + b) * 0.5, 1.1, 0.08), Vector3(b - a - 0.62, 0.34, 0.03), 0.01)
			m.use("lamp", side_col(side))
			m.box(Vector3(b - 0.42, 1.55, 0.085), Vector3(0.12, 0.05, 0.03))
		m.use("panel", Kit.shade(STEEL, 0.8))
		m.prism(cut_rect(a, b, 2.5, 3.85, 0.18), 0.0, 0.05, 0.02)
	if l > 4.0:
		tube_light(Vector3(0.6, 2.22, 0.05), Vector3(l - 0.6, 2.22, 0.05), Vector3.BACK, side_col(side), 0.036)
	m.pop()
	m.pop()

func _rib(z: float) -> void:
	for side: float in [-1.0, 1.0]:
		# X along the car, Y up, Z into the room
		m.push(Transform3D(Basis(Vector3(0, 0, side), Vector3.UP, Vector3(-side, 0, 0)), Vector3(side * HW, 0, z)))
		m.use("frame", STEEL)
		m.box(Vector3(0, KNEE * 0.5, 0.0), Vector3(0.96, KNEE, 0.72), 0.07)
		m.use("frame", STEEL_L)
		m.prism(PackedVector2Array([Vector2(-0.62, 0), Vector2(0.62, 0), Vector2(0.62, 0.55), Vector2(0.44, 0.86), Vector2(-0.44, 0.86), Vector2(-0.62, 0.55)]), 0.2, 0.62, 0.06)
		for q: Array in [[-0.44, 0.16], [0.44, 0.16], [-0.44, 0.48], [0.44, 0.48]]:
			bolt(Vector3(q[0], q[1], 0.62), Vector3.BACK, 0.05)
		m.use("frame", STEEL_D)
		m.box(Vector3(0, 2.75, 0.4), Vector3(0.46, 3.7, 0.12), 0.03)
		for q: float in [-1.0, 1.0]:
			bolts(Vector3(q * 0.36, 1.1, 0.36), Vector3(q * 0.36, 4.4, 0.36), 0.55, Vector3.BACK, 0.03)
		tube_light(Vector3(0, 1.05, 0.46), Vector3(0, 4.35, 0.46), Vector3.BACK, side_col(side), 0.034)
		m.use("panel", STEEL_L) # collar half way up
		m.box(Vector3(0, 2.7, 0.47), Vector3(0.6, 0.2, 0.16), 0.03)
		# the leaning part and its gussets
		m.use("frame", STEEL)
		m.beam(Vector3(0, KNEE - 0.1, 0.12), Vector3(0, ROOF - 0.05, HW - ROOF_X + 0.12), 0.8, 0.5, 0.06)
		m.use("frame", STEEL_L)
		m.beam(Vector3(0, KNEE + 0.05, 0.44), Vector3(0, ROOF - 0.5, HW - ROOF_X + 0.1), 0.34, 0.1, 0.025)
		for q: float in [-0.3, 0.3]:
			m.push(Transform3D(Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(-1, 0, 0)), Vector3(q, 0, 0)))
			m.prism(PackedVector2Array([Vector2(0.3, KNEE - 1.0), Vector2(0.58, KNEE - 0.5), Vector2(1.35, KNEE + 0.5), Vector2(0.9, KNEE + 0.72), Vector2(0.3, KNEE + 0.2)]), -0.04, 0.04, 0.012)
			m.pop()
		m.pop()
	# roof beam: a deep I-section with stiffeners
	m.use("frame", STEEL)
	m.box(Vector3(0, ROOF - 0.26, z), Vector3(ROOF_X * 2.0 + 0.6, 0.5, 0.13))
	m.box(Vector3(0, ROOF - 0.55, z), Vector3(ROOF_X * 2.0 + 0.2, 0.08, 0.62), 0.02)
	m.use("frame", STEEL_L)
	for k in 11:
		var x := -ROOF_X + 1.0 + k * (ROOF_X * 2.0 - 2.0) / 10.0
		m.box(Vector3(x, ROOF - 0.27, z), Vector3(0.05, 0.46, 0.54))
		for q: float in [-0.22, 0.22]:
			bolt(Vector3(x + 0.35, ROOF - 0.59, z + q), Vector3.DOWN, 0.032)

func _service(l: float) -> void:
	for q: Array in [[0.95, 0.13, COPPER], [1.38, 0.1, GREY], [1.72, 0.075, BLUE]]: # risers with bends and a valve
		m.use("pipe", q[2])
		pipe(curve([Vector3(q[0], 0.5, 0.0), Vector3(q[0], 1.6, 0.0), Vector3(q[0], 3.3, 0.0), Vector3(q[0] + 0.15, 3.75, 0.0), Vector3(q[0] + 0.7, 3.95, 0.0), Vector3(l - 0.5, 3.95 - (q[0] - 0.95) * 0.35, 0.0)], 6), q[1], 2.0)
		m.use("frame", STEEL_L)
		for v: float in [1.0, 2.2, 3.2]:
			m.box(Vector3(q[0], v, -0.1), Vector3(q[1] * 2.8, 0.08, 0.4), 0.02)
	m.use("panel", Color(0.65, 0.12, 0.10, 0.5)) # valve wheel
	var c := Vector3(0.95, 1.6, 0.28)
	m.tube(circle(c, 0.2, Vector3.RIGHT, Vector3.UP, 20), 0.024, 0.024, 6, false)
	for k in 3:
		m.beam(c, c + Vector3(cos(TAU * k / 3.0), sin(TAU * k / 3.0), 0) * 0.2, 0.03, 0.02)
	m.use("chrome", Color(0.5, 0.52, 0.55))
	m.tube(PackedVector3Array([c - Vector3(0, 0, 0.25), c + Vector3(0, 0, 0.04)]), 0.03, 0.03, 8)
	# breaker cabinet
	var a := l * 0.5 + 0.3
	m.use("panel", STEEL_L)
	m.box(Vector3(a + 0.75, 1.95, 0.0), Vector3(1.7, 2.1, 0.55), 0.05)
	for q: float in [0.36, 1.15]:
		m.use("panel", STEEL)
		m.prism(cut_rect(a + q - 0.36, a + q + 0.36, 1.05, 2.86, 0.1), 0.27, 0.31, 0.012)
		m.use("chrome", Color(0.45, 0.47, 0.5))
		m.box(Vector3(a + q + 0.25, 1.95, 0.34), Vector3(0.035, 0.26, 0.05), 0.01)
	m.use("panel", STEEL)
	louvre(a + 0.15, 1.15, a + 0.58, 1.55, 0.31, 6)
	for k in 5:
		m.use("lamp", [Mats.GREEN, Mats.GREEN, Mats.AMBER, Mats.GREEN, Mats.RED][k])
		m.box(Vector3(a + 0.92 + 0.11 * k, 2.66, 0.318), Vector3(0.05, 0.05, 0.02))
	m.use("hazard", Color.WHITE)
	m.box(Vector3(a + 0.36, 2.55, 0.314), Vector3(0.42, 0.16, 0.012))
	for k in 4: # conduits to the roof
		m.use("pipe", GREY if k % 2 == 0 else STEEL_D)
		m.tube(PackedVector3Array([Vector3(a + 0.25 + 0.3 * k, 3.0, 0.0), Vector3(a + 0.25 + 0.3 * k, KNEE, 0.0)]), 0.045, 0.045, 8, false)
	hose([Vector3(a + 1.5, 1.0, 0.2), Vector3(a + 1.65, 0.75, 0.45), Vector3(a + 2.0, 0.62, 0.45), Vector3(l - 0.45, 0.62, 0.3)], 0.04)

func _screens(l: float, side: float, z0: float, z1: float) -> void:
	var c := l * 0.5
	m.use("frame", STEEL_D)
	m.box(Vector3(c, 2.62, -0.16), Vector3(4.7, 2.1, 0.3), 0.05)
	for q: Array in [[c, 2.72, 2.5, 1.5, 0.2, 0.0, Mats.CYAN], [c - 1.83, 2.85, 0.98, 0.95, 0.1, 0.16, Mats.MAGENTA], [c + 1.83, 2.85, 0.98, 0.95, 0.3, -0.16, Mats.CYAN], [c - 1.83, 1.98, 0.98, 0.48, 0.3, 0.16, Mats.AMBER], [c + 1.83, 1.98, 0.98, 0.48, 0.4, -0.16, Mats.MAGENTA]]:
		var w: float = q[2] * 0.5
		var h: float = q[3] * 0.5
		var cc: Color = q[6]
		m.push(Transform3D(Basis(Vector3.UP, q[5]), Vector3(q[0], q[1], 0.06 + absf(q[5]) * 0.6)))
		m.use("panel", STEEL)
		ring(round_rect(-w - 0.07, w + 0.07, -h - 0.07, h + 0.07, 0.07, 2), round_rect(-w, w, -h, h, 0.03, 2), 0.06, -0.06)
		m.use("screen", Color(cc.r, cc.g, cc.b, q[4]))
		m.quad(Vector3(-w, -h, 0.02), Vector3(w, -h, 0.02), Vector3(w, h, 0.02), Vector3(-w, h, 0.02))
		m.pop()
	# desk with a sloping keyboard
	m.push(Transform3D(Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(-1, 0, 0)), Vector3(c + 2.1, 0, 0)))
	m.use("panel", STEEL)
	m.prism(PackedVector2Array([Vector2(-0.3, 0.0), Vector2(0.75, 0.0), Vector2(0.85, 0.25), Vector2(1.12, 0.92), Vector2(1.10, 1.0), Vector2(0.5, 1.24), Vector2(-0.3, 1.24)]), 0.0, 4.2)
	m.pop()
	m.push(Transform3D(Basis(Vector3.RIGHT, atan2(0.24, 0.6) - PI * 0.5), Vector3(c, 1.13, 0.81)))
	for k in 3:
		m.use("panel", DARK)
		m.box(Vector3(-1.4 + 1.4 * k, 0.0, 0.01), Vector3(1.15, 0.46, 0.03), 0.01)
		for r in 4:
			for j in 11:
				var lit := m.chance(0.16)
				m.use("lamp" if lit else "panel", [Mats.CYAN, Mats.MAGENTA, Mats.AMBER][m.rng.randi() % 3] if lit else GREY)
				m.box(Vector3(-1.88 + 1.4 * k + 0.095 * j, 0.15 - 0.1 * r, 0.035), Vector3(0.07, 0.07, 0.025))
	m.pop()
	tube_light(Vector3(c - 2.0, 0.22, 0.86), Vector3(c + 2.0, 0.22, 0.86), Vector3.BACK, side_col(side), 0.022)
	m.use("chrome", Color(0.4, 0.42, 0.46)) # stool
	m.cyl(Vector3(c - 0.5, 0, 1.75), 0.24, 0.05, 14, 0.18)
	m.cyl(Vector3(c - 0.5, 0.05, 1.75), 0.035, 0.55, 8)
	m.use("rubber", Color(0.06, 0.06, 0.075))
	m.cyl(Vector3(c - 0.5, 0.58, 1.75), 0.22, 0.1, 16, 0.24, 0.03)
	solid(wall_point(side, z0, z1, c, 0.6, 0.45), Vector3(1.3, 1.25, 4.2), 0.0, true)

func _lockers(l: float, side: float, z0: float, z1: float) -> void:
	var n := 6
	var w := 0.86
	var a0 := l * 0.5 - n * w * 0.5
	for k in n:
		var a := a0 + w * k
		m.use("panel", BLUE if k != 4 else PLUM)
		m.box(Vector3(a + w * 0.5, 1.72, 0.1), Vector3(w - 0.03, 2.3, 0.7), 0.03)
		if k == 2: # one stands open: dark inside, a spare helmet on the hook
			m.use("panel", DARK)
			m.box(Vector3(a + w * 0.5, 1.72, 0.455), Vector3(w - 0.14, 2.16, 0.012))
			m.use("panel", Color(0.55, 0.57, 0.6, 0.6))
			m.push(Transform3D(Basis.IDENTITY, Vector3(a + w * 0.5, 2.3, 0.5)))
			m.lathe(PackedVector2Array([Vector2(0, -0.17), Vector2(0.13, -0.15), Vector2(0.19, -0.02), Vector2(0.16, 0.12), Vector2(0.07, 0.19), Vector2(0, 0.2)]), 14, true)
			m.pop()
			m.use("chrome", Color(0.1, 0.55, 0.65))
			m.box(Vector3(a + w * 0.5, 2.31, 0.66), Vector3(0.24, 0.1, 0.06), 0.03)
			m.use("panel", BLUE)
			m.push(Transform3D(Basis(Vector3.UP, -1.9), Vector3(a + 0.03, 1.72, 0.47)))
			m.box(Vector3(w * 0.5, 0, 0), Vector3(w - 0.06, 2.18, 0.04), 0.012)
			m.pop()
			continue
		m.prism(cut_rect(a + 0.07, a + w - 0.07, 0.68, 2.8, 0.07), 0.44, 0.475, 0.012)
		louvre(a + 0.2, 2.3, a + w - 0.2, 2.6, 0.478, 5)
		m.use("chrome", Color(0.5, 0.52, 0.56))
		m.box(Vector3(a + w - 0.17, 1.7, 0.5), Vector3(0.04, 0.22, 0.05), 0.01)
		m.use("lamp", Mats.GREEN if k % 3 else Mats.AMBER)
		m.box(Vector3(a + w - 0.17, 1.92, 0.485), Vector3(0.05, 0.03, 0.015))
		label("%02d" % (k + 1), wall_point(side, z0, z1, a + 0.3, 2.05, 0.485), -PI * 0.5 * side, 0.0032, Color(0.75, 0.85, 0.9))
	m.use("frame", STEEL) # top plate
	m.box(Vector3(l * 0.5, 2.92, 0.1), Vector3(n * w + 0.1, 0.1, 0.76), 0.02)
	m.use("rubber", Color(0.22, 0.22, 0.19)) # kit bags on top
	for q: Array in [[1.5, 0.5], [2.3, 0.36], [4.4, 0.6]]:
		m.push(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(a0 + q[0] + q[1] * 0.5, 3.14, 0.1)))
		m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.12, 0.02), Vector2(0.17, 0.1), Vector2(0.17, q[1]), Vector2(0.12, q[1] + 0.08), Vector2(0, q[1] + 0.1)]), 10, true)
		m.pop()
	# bench in front
	m.use("frame", STEEL_D)
	for q: float in [-1.4, 0.0, 1.4]:
		m.beam(Vector3(l * 0.5 + q, 0, 1.55), Vector3(l * 0.5 + q, 0.42, 1.65), 0.06, 0.06, 0.01)
		m.beam(Vector3(l * 0.5 + q, 0, 1.95), Vector3(l * 0.5 + q, 0.42, 1.85), 0.06, 0.06, 0.01)
	m.use("panel", STEEL_L)
	for k in 4:
		m.box(Vector3(l * 0.5, 0.46, 1.57 + 0.12 * k), Vector3(3.4, 0.05, 0.1), 0.015)
	solid(wall_point(side, z0, z1, l * 0.5, 1.5, 0.15), Vector3(0.75, 3.0, n * w), 0.0, true)
	solid(wall_point(side, z0, z1, l * 0.5, 0.25, 1.75), Vector3(0.5, 0.5, 3.4), 0.0, true)

## Wall cradle where the sentry drones recharge.
func _dock(l: float, side: float, z0: float, z1: float) -> void:
	var c := Vector3(l * 0.5, 2.15, 0.1)
	m.use("frame", STEEL_D)
	m.prism(cut_rect(c.x - 1.35, c.x + 1.35, 0.75, 3.6, 0.45), -DEPTH, -0.02, 0.05)
	m.use("panel", STEEL_L)
	m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), c - Vector3(0, 0, 0.14)))
	m.lathe(PackedVector2Array([Vector2(0.95, 0.0), Vector2(0.95, 0.12), Vector2(0.88, 0.2), Vector2(0.7, 0.2), Vector2(0.62, 0.1), Vector2(0.62, 0.0)]), 28)
	m.use("panel", DARK)
	m.lathe(PackedVector2Array([Vector2(0.62, 0.03), Vector2(0.0, 0.03)]), 28)
	m.pop()
	neon(Mats.RED if (_bay_i % 3) else Mats.AMBER)
	m.tube(circle(c + Vector3(0, 0, -0.02), 0.6, Vector3.RIGHT, Vector3.UP, 30), 0.022, 0.022, 6, false)
	for k in 3: # gripper arms
		var a := PI * 0.5 + TAU * k / 3.0
		var d := Vector3(cos(a), sin(a), 0)
		m.use("panel", YELLOW)
		m.beam(c + d * 0.84 + Vector3(0, 0, 0.06), c + d * 0.78 + Vector3(0, 0, 0.5), 0.14, 0.1, 0.02)
		m.beam(c + d * 0.78 + Vector3(0, 0, 0.46), c + d * 0.5 + Vector3(0, 0, 0.68), 0.11, 0.08, 0.02)
		m.use("chrome", Color(0.5, 0.52, 0.56))
		m.beam(c + d * 0.98 + Vector3(0, 0, 0.1), c + d * 0.74 + Vector3(0, 0, 0.4), 0.035, 0.035)
		m.use("rubber", Color(0.05, 0.05, 0.05))
		m.beam(c + d * 0.52 + Vector3(0, 0, 0.66), c + d * 0.42 + Vector3(0, 0, 0.74), 0.1, 0.08, 0.01)
	hose([c + Vector3(-0.5, 0.7, 0.05), c + Vector3(-0.9, 1.35, 0.3), c + Vector3(-1.5, 1.45, 0.2), c + Vector3(-1.7, 2.3, 0.0)], 0.05)
	hose([c + Vector3(0.5, 0.7, 0.05), c + Vector3(1.0, 1.1, 0.35), c + Vector3(1.5, 1.7, 0.15), c + Vector3(1.6, 2.3, 0.0)], 0.04, Color(0.35, 0.05, 0.06))
	for q: float in [-1.0, 1.0]: # charge columns
		var u := c.x + q * 2.2
		m.use("panel", STEEL)
		m.box(Vector3(u, 2.0, -0.05), Vector3(0.7, 2.3, 0.5), 0.05)
		for k in 8:
			m.use("lamp", Mats.CYAN if k < 5 + int(q) else Color(0.05, 0.09, 0.1))
			m.box(Vector3(u, 1.25 + 0.2 * k, 0.21), Vector3(0.38, 0.11, 0.03))
	m.use("panel", STEEL)
	m.box(Vector3(c.x, 0.64, 0.3), Vector3(2.2, 0.14, 0.9), 0.03)
	m.use("hazard", Color.WHITE)
	m.box(Vector3(c.x, 0.64, 0.755), Vector3(2.14, 0.1, 0.012))
	label("DOCK %d" % (_bay_i * 2 + (0 if side < 0.0 else 1) - 17), wall_point(side, z0, z1, c.x, 3.78, -0.28), -PI * 0.5 * side, 0.0036, Color(1.0, 0.75, 0.35))

func _rack(l: float, side: float, z0: float, z1: float) -> void:
	m.use("frame", YELLOW)
	for u: float in [0.7, l * 0.5, l - 0.7]:
		for w: float in [-0.2, 0.62]:
			m.box(Vector3(u, 1.75, w), Vector3(0.09, 3.1, 0.09), 0.012)
	for v: float in [0.62, 1.62, 2.62]:
		m.use("frame", YELLOW)
		for w: float in [-0.2, 0.62]:
			m.box(Vector3(l * 0.5, v, w), Vector3(l - 1.3, 0.1, 0.06), 0.01)
		m.use("panel", STEEL_D)
		m.box(Vector3(l * 0.5, v + 0.05, 0.2), Vector3(l - 1.4, 0.025, 0.8))
		var u := 1.15
		while u < l - 1.6:
			var w := m.rf(0.55, 0.95)
			if absf(u + w * 0.5 - l * 0.5) < w * 0.5 + 0.06:
				u = l * 0.5 + 0.1
			if m.chance(0.72):
				equipment_case(Vector3(u + w * 0.5, v + 0.065, 0.2), Vector3(w - 0.08, m.rf(0.42, 0.72), 0.6), [STEEL_L, BLUE, PLUM, GREY][m.rng.randi() % 4], m.rf(-0.06, 0.06))
			else:
				for k in 2:
					canister(Vector3(u + 0.16 + 0.3 * k, v + 0.065, 0.2 + 0.12 * k), 0.13, 0.55, Color(0.2, 0.5, 0.55, 0.4))
			u += w + 0.06
	solid(wall_point(side, z0, z1, l * 0.5, 1.7, 0.2), Vector3(1.0, 3.4, l - 1.2), 0.0, true)

func _fans(l: float, side: float, z0: float, z1: float) -> void:
	for q: float in [-1.0, 1.0]:
		var c := Vector3(l * 0.5 + q * 1.45, 2.35, 0.0)
		var oct := PackedVector2Array()
		var rim := PackedVector2Array()
		for k in 32: # an octagonal plate with a round hole
			var a := TAU * k / 32.0
			var d := Vector2(cos(a), sin(a))
			oct.append(Vector2(c.x, c.y) + d * 1.28 / cos(fposmod(a + PI / 8.0, PI / 4.0) - PI / 8.0))
			rim.append(Vector2(c.x, c.y) + d * 0.98)
		m.use("panel", STEEL)
		ring(oct, rim, 0.06, -DEPTH)
		m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), c + Vector3(0, 0, -DEPTH)))
		m.use("frame", STEEL_D)
		m.lathe(PackedVector2Array([Vector2(0.98, 0.42), Vector2(0.94, 0.38), Vector2(0.94, 0.02), Vector2(0.0, 0.02)]), 32)
		m.pop()
		neon(side_col(side))
		m.tube(circle(c + Vector3(0, 0, -0.25), 0.9, Vector3.RIGHT, Vector3.UP, 32), 0.02, 0.02, 6, false)
		m.use("frame", STEEL_L)
		for r: float in [0.25, 0.48, 0.72]:
			m.tube(circle(c + Vector3(0, 0, 0.1), r, Vector3.RIGHT, Vector3.UP, 28), 0.012, 0.012, 5, false)
		for k in 8:
			var d := Vector3(cos(TAU * k / 8.0), sin(TAU * k / 8.0), 0)
			m.tube(PackedVector3Array([c + Vector3(0, 0, 0.1) + d * 0.12, c + Vector3(0, 0, 0.07) + d * 1.0]), 0.014, 0.014, 5, false)
		m.box(c + Vector3(0, 0, 0.1), Vector3(0.26, 0.26, 0.04), 0.012)
		fans.append(Transform3D(Basis(Vector3(0, 0, side), Vector3.UP, Vector3(-side, 0, 0)).scaled(Vector3.ONE * s), wall_point(side, z0, z1, c.x, c.y, -0.14) * s))
	m.use("panel", STEEL_L)
	m.box(Vector3(l * 0.5, 0.98, -0.05), Vector3(4.6, 0.3, 0.4), 0.03)
	for k in 6:
		m.use("lamp", Mats.GREEN if k % 4 else Mats.AMBER)
		m.box(Vector3(l * 0.5 - 1.6 + 0.64 * k, 0.98, 0.155), Vector3(0.09, 0.05, 0.02))

# ---------------------------------------------------------------- things used in several places

## Ribbed equipment case with corner guards and a latch. `p` = centre of its foot.
func equipment_case(p: Vector3, size: Vector3, c: Color, yaw: float) -> void:
	m.push(Transform3D(Basis(Vector3.UP, yaw), p))
	m.use("panel", c)
	m.box(Vector3(0, size.y * 0.5, 0), size, 0.035)
	for q: float in [-0.28, 0.28]:
		m.box(Vector3(q * size.x, size.y * 0.5, 0), Vector3(0.09, size.y + 0.03, size.z + 0.03), 0.015)
	m.use("frame", STEEL_D)
	m.box(Vector3(0, size.y * 0.68, 0), Vector3(size.x + 0.02, 0.035, size.z + 0.02))
	for a: float in [-1.0, 1.0]:
		for b: float in [-1.0, 1.0]:
			for d: float in [0.0, 1.0]:
				m.box(Vector3(a * (size.x * 0.5 - 0.04), 0.06 + d * (size.y - 0.12), b * (size.z * 0.5 - 0.04)), Vector3(0.11, 0.13, 0.11), 0.015)
	m.use("chrome", Color(0.5, 0.52, 0.55))
	m.box(Vector3(0, size.y * 0.66, size.z * 0.5 + 0.02), Vector3(0.1, 0.12, 0.03), 0.008)
	m.use("lamp", Mats.CYAN)
	m.box(Vector3(size.x * 0.14, size.y * 0.3, size.z * 0.5 + 0.003), Vector3(0.09, 0.025, 0.012))
	m.pop()

func canister(p: Vector3, r: float, h: float, c: Color) -> void:
	m.push(Transform3D(Basis.IDENTITY, p))
	m.use("frame", STEEL_D)
	m.lathe(PackedVector2Array([Vector2(r, 0), Vector2(r * 1.08, 0.03), Vector2(r * 1.08, 0.1), Vector2(r, 0.12)]), 14)
	m.lathe(PackedVector2Array([Vector2(r, h - 0.12), Vector2(r * 1.08, h - 0.1), Vector2(r * 1.08, h - 0.03), Vector2(r * 0.8, h), Vector2(0, h)]), 14)
	m.use("panel", c)
	m.lathe(PackedVector2Array([Vector2(r, 0.12), Vector2(r, h - 0.12)]), 14)
	neon(Mats.CYAN)
	m.lathe(PackedVector2Array([Vector2(r * 1.01, h * 0.45), Vector2(r * 1.03, h * 0.46), Vector2(r * 1.03, h * 0.54), Vector2(r * 1.01, h * 0.55)]), 14)
	m.use("chrome", Color(0.5, 0.52, 0.55))
	m.cyl(Vector3(0, h, 0), r * 0.25, 0.07, 8)
	m.pop()

# ---------------------------------------------------------------- roof

func _roof() -> void:
	var zs: Array = [REAR] + RIBS + [FRONT]
	for k in zs.size() - 1:
		m.area("roof%d" % (k / 2))
		var z0: float = zs[k]
		var z1: float = zs[k + 1]
		var zc := (z0 + z1) * 0.5
		m.use("ceil")
		m.quad(Vector3(-ROOF_X, ROOF, z1), Vector3(ROOF_X, ROOF, z1), Vector3(ROOF_X, ROOF, z0), Vector3(-ROOF_X, ROOF, z0))
		m.use("frame", STEEL)
		for x: float in [-7.4, -3.3, 3.3, 7.4]:
			m.box(Vector3(x, ROOF - 0.1, zc), Vector3(0.22, 0.22, z0 - z1), 0.03)
		# cable ladder down the middle
		m.use("frame", STEEL_L)
		for x: float in [-0.42, 0.42]:
			m.box(Vector3(x, ROOF - 0.86, zc), Vector3(0.05, 0.14, z0 - z1))
		for j in maxi(int((z0 - z1) / 0.5), 1):
			m.box(Vector3(0, ROOF - 0.9, z0 - 0.25 - 0.5 * j), Vector3(0.84, 0.03, 0.06))
		for j in 5:
			var x := -0.3 + 0.15 * j
			m.use("rubber", [Color(0.05, 0.05, 0.06), Color(0.05, 0.05, 0.06), Color(0.28, 0.05, 0.16), Color(0.04, 0.16, 0.2), Color(0.06, 0.06, 0.07)][j])
			m.tube(PackedVector3Array([Vector3(x, ROOF - 0.84, z0), Vector3(x + m.rf(-0.04, 0.04), ROOF - 0.84, lerpf(z0, z1, 0.35)), Vector3(x + m.rf(-0.04, 0.04), ROOF - 0.84, lerpf(z0, z1, 0.7)), Vector3(x, ROOF - 0.84, z1)]), 0.045, 0.045, 7, false)
		for q: Array in [[-1.5, 0.14, COPPER], [-1.95, 0.1, GREY], [1.6, 0.17, STEEL_L], [8.7, 0.11, COPPER], [9.1, 0.08, GREY], [-8.7, 0.11, GREY], [-9.1, 0.08, COPPER]]:
			m.use("pipe", q[2])
			pipe(PackedVector3Array([Vector3(q[0], ROOF - 0.78, z0), Vector3(q[0], ROOF - 0.78, z1)]), q[1], 2.33, 9)
		if k == 0:
			continue
		m.use("frame", STEEL_D) # hangers at the rib
		for q: Array in [[0.0, 1.1], [-1.72, 0.9], [1.6, 0.6], [8.9, 0.8], [-8.9, 0.8]]:
			m.box(Vector3(q[0], ROOF - 1.0, z0), Vector3(q[1], 0.06, 0.1), 0.01)
			for e: float in [-1.0, 1.0]:
				m.box(Vector3(q[0] + e * (q[1] * 0.5 - 0.02), ROOF - 0.8, z0), Vector3(0.04, 0.46, 0.08))
		for x: float in [-5.35, 5.35]:
			_fixture(Vector3(x, ROOF - 0.92, zc), minf(3.4, z0 - z1 - 1.6), k)
			lamp(Vector3(x, ROOF - 1.05, zc), "roof%d" % k)
	solid(Vector3(0, ROOF + 0.25, (REAR + FRONT) * 0.5), Vector3(HW * 2.0 + 1.0, 0.5, REAR - FRONT + 1.0))

## Hanging work light: folded steel housing, two tubes behind a guard, end caps, rods up to the roof.
func _fixture(c: Vector3, l: float, k: int) -> void:
	m.push(Transform3D(Basis.IDENTITY, c))
	m.use("panel", STEEL_L)
	m.prism(PackedVector2Array([Vector2(-0.36, 0.0), Vector2(-0.32, 0.0), Vector2(-0.16, 0.12), Vector2(0.16, 0.12), Vector2(0.32, 0.0), Vector2(0.36, 0.0), Vector2(0.18, 0.2), Vector2(-0.18, 0.2)]), -l * 0.5, l * 0.5)
	m.use("frame", STEEL_D)
	for q: float in [-1.0, 1.0]:
		m.box(Vector3(0, 0.08, q * l * 0.5), Vector3(0.76, 0.26, 0.07), 0.02)
		m.tube(PackedVector3Array([Vector3(0, 0.2, q * l * 0.32), Vector3(0, 0.92, q * l * 0.32)]), 0.018, 0.018, 6, false)
	m.use("lamp", Color(0.84, 0.94, 1.0) if k > 1 else Color(1.0, 0.9, 0.74))
	for q: float in [-0.11, 0.11]:
		m.tube(PackedVector3Array([Vector3(q, 0.045, -l * 0.5 + 0.06), Vector3(q, 0.045, l * 0.5 - 0.06)]), 0.036, 0.036, 7, false)
	m.use("chrome", Color(0.45, 0.47, 0.5))
	for j in int(l / 0.34) + 1:
		var z := -l * 0.5 + 0.1 + 0.34 * j
		m.tube(PackedVector3Array([Vector3(-0.33, 0.0, z), Vector3(-0.2, -0.05, z), Vector3(0.2, -0.05, z), Vector3(0.33, 0.0, z)]), 0.009, 0.009, 4, false)
	m.pop()

# ---------------------------------------------------------------- end walls, bulkheads, gate

func _ends() -> void:
	for e: float in [1.0, -1.0]:
		m.area("end_a" if e > 0.0 else "end_b")
		var z := REAR if e > 0.0 else FRONT
		m.push(Transform3D(Basis(Vector3(-e, 0, 0), Vector3.UP, Vector3(0, 0, -e)), Vector3(0, 0, z))) # X right, Z into the room
		m.use("wall")
		m.prism(PackedVector2Array([Vector2(-HW - DEPTH, 0), Vector2(HW + DEPTH, 0), Vector2(HW + DEPTH, KNEE), Vector2(ROOF_X, ROOF), Vector2(-ROOF_X, ROOF), Vector2(-HW - DEPTH, KNEE)]), -0.2, 0.0)
		for q: float in [-1.0, 1.0]:
			m.use("frame", STEEL)
			m.box(Vector3(q * 4.9, ROOF * 0.5, 0.18), Vector3(0.7, ROOF, 0.4), 0.06)
			m.box(Vector3(q * 9.3, 3.3, 0.15), Vector3(0.6, 6.6, 0.34), 0.05)
			for x: float in [4.9, 9.3]:
				for d: float in [-0.24, 0.24]:
					bolts(Vector3(q * x + d, 0.4, 0.36), Vector3(q * x + d, 5.6, 0.36), 0.6, Vector3.BACK)
			tube_light(Vector3(q * 4.9, 0.5, 0.39), Vector3(q * 4.9, 5.9, 0.39), Vector3.BACK, Mats.CYAN if q * e > 0.0 else Mats.MAGENTA, 0.04)
			m.use("panel", STEEL_D)
			m.prism(cut_rect(q * 7.1 - 1.55, q * 7.1 + 1.55, 1.1, 4.3, 0.4), 0.0, 0.16, 0.05)
			m.use("panel", STEEL_L)
			louvre(q * 7.1 - 1.0, 2.9, q * 7.1 + 1.0, 3.8, 0.17, 9)
			m.use("panel", BLUE if q < 0.0 else PLUM)
			m.box(Vector3(q * 7.1, 2.0, 0.2), Vector3(2.2, 1.1, 0.1), 0.03)
			for k in 4:
				m.use("pipe", [COPPER, GREY, STEEL_L, COPPER][k])
				m.tube(curve([Vector3(q * (10.4 + 0.4 * k), 0.0, 0.2), Vector3(q * (10.4 + 0.4 * k), 3.4 - 0.2 * k, 0.2), Vector3(q * (10.2 + 0.3 * k), 4.2 - 0.2 * k, 0.2), Vector3(q * 9.6, 4.6 - 0.22 * k, 0.2)], 5), 0.1 - 0.015 * k, 0.1 - 0.015 * k, 8, false)
			hose([Vector3(q * 8.0, 1.5, 0.22), Vector3(q * 8.5, 0.7, 0.6), Vector3(q * 8.8, 0.06, 0.9), Vector3(q * 10.2, 0.05, 1.1), Vector3(q * 11.4, 0.06, 0.7)], 0.045)
		m.use("frame", STEEL)
		m.box(Vector3(0, 6.15, 0.14), Vector3(HW * 2.0 - 2.2, 0.36, 0.34), 0.05)
		m.use("hazard", Color.WHITE)
		m.box(Vector3(0, 6.15, 0.32), Vector3(9.0, 0.2, 0.012))
		m.pop()
		solid(Vector3(0, ROOF * 0.5, z + e * 0.2), Vector3(HW * 2.0 + 1.0, ROOF, 0.4))

## Frame across the car between two sections: two armoured fins and a header with a lit sign.
func _bulkhead(z: float, title: String, tint: float) -> void:
	m.area("bulk%d" % int(absf(z)))
	var open := 9.9
	var head := 5.35
	m.push(Transform3D(Basis.IDENTITY, Vector3(0, 0, z)))
	m.use("panel", STEEL)
	m.prism(PackedVector2Array([Vector2(HW + 0.2, 0), Vector2(HW + 0.2, KNEE), Vector2(ROOF_X, ROOF), Vector2(-ROOF_X, ROOF), Vector2(-HW - 0.2, KNEE), Vector2(-HW - 0.2, 0), Vector2(-open, 0),
		Vector2(-open, head - 1.5), Vector2(-open + 1.5, head), Vector2(open - 1.5, head), Vector2(open, head - 1.5), Vector2(open, 0)]), -0.34, 0.34)
	for f: float in [1.0, -1.0]: # both faces
		m.push(Transform3D(Basis(Vector3.UP, 0.0 if f > 0.0 else PI), Vector3.ZERO))
		for q: float in [-1.0, 1.0]:
			m.use("frame", STEEL_L)
			m.beam(Vector3(q * open, 0, 0.3), Vector3(q * open, head - 1.45, 0.3), 0.24, 0.44, 0.05)
			m.beam(Vector3(q * open, head - 1.55, 0.3), Vector3(q * (open - 1.55), head, 0.3), 0.24, 0.44, 0.05)
			m.use("hazard", Color.WHITE)
			m.box(Vector3(q * open, 0.9, 0.425), Vector3(0.36, 1.5, 0.012))
			m.use("panel", STEEL_D)
			m.prism(cut_rect(minf(q * 10.3, q * 12.2), maxf(q * 10.3, q * 12.2), 1.0, 4.3, 0.3), 0.34, 0.4, 0.03)
			bolts(Vector3(q * 11.95, 1.4, 0.4), Vector3(q * 11.95, 3.9, 0.4), 0.5, Vector3.BACK)
			tube_light(Vector3(q * (open + 0.75), 1.35, 0.4), Vector3(q * (open + 0.75), 3.95, 0.4), Vector3.BACK, side_col(q * f), 0.036)
		m.use("frame", STEEL_L)
		m.box(Vector3(0, head, 0.3), Vector3(open * 2.0 - 3.0, 0.44, 0.24), 0.05)
		tube_light(Vector3(-open + 1.9, head - 0.02, 0.43), Vector3(open - 1.9, head - 0.02, 0.43), Vector3.BACK, Mats.CYAN if tint * f > 0.0 else Mats.MAGENTA, 0.036)
		for q: float in [-1.0, 1.0]:
			m.use("panel", STEEL_D)
			m.prism(cut_rect(minf(q * 4.0, q * 8.4), maxf(q * 4.0, q * 8.4), head + 0.42, ROOF - 0.35, 0.25), 0.34, 0.4, 0.03)
			m.use("panel", STEEL_L)
			louvre(minf(q * 5.2, q * 7.2), head + 0.7, maxf(q * 5.2, q * 7.2), ROOF - 0.62, 0.4, 5)
		if f > 0.0: # sign housing
			m.use("frame", STEEL)
			m.box(Vector3(0, 6.35, 0.44), Vector3(6.6, 1.02, 0.28), 0.06)
			m.use("panel", DARK)
			m.box(Vector3(0, 6.35, 0.585), Vector3(6.2, 0.76, 0.02))
			neon(Mats.CYAN)
			for v: float in [5.92, 6.78]:
				m.box(Vector3(0, v, 0.59), Vector3(6.3, 0.03, 0.03))
		m.pop()
	m.pop()
	label(title, Vector3(0, 6.35, z + 0.61), 0.0, 0.0078, Color(0.75, 2.0, 2.3))
	for q: float in [-1.0, 1.0]:
		solid(Vector3(q * (open + HW) * 0.5, ROOF * 0.5, z), Vector3(HW - open, ROOF, 0.9))
	solid(Vector3(0, (head + ROOF) * 0.5, z), Vector3(open * 2.0, ROOF - head, 0.8))

## The power-locked gate between blade range and drone bay: only its frame, the energy curtain belongs to tutorial_manager.gd.
func _gate() -> void:
	m.area("gate")
	var z := GATE_Z
	var w := GATE_HW
	m.push(Transform3D(Basis.IDENTITY, Vector3(0, 0, z)))
	m.use("panel", STEEL)
	m.prism(PackedVector2Array([Vector2(HW + DEPTH, 0), Vector2(HW + DEPTH, KNEE), Vector2(ROOF_X, ROOF), Vector2(-ROOF_X, ROOF), Vector2(-HW - DEPTH, KNEE), Vector2(-HW - DEPTH, 0), Vector2(-w, 0), Vector2(-w, GATE_H), Vector2(w, GATE_H), Vector2(w, 0)]), -0.5, 0.5)
	for f: float in [1.0, -1.0]:
		m.push(Transform3D(Basis(Vector3.UP, 0.0 if f > 0.0 else PI), Vector3.ZERO))
		m.use("frame", STEEL_L)
		m.box(Vector3(0, GATE_H + 0.24, 0.5), Vector3(w * 2.0 + 1.2, 0.5, 0.3), 0.06)
		m.use("hazard", Color.WHITE)
		m.box(Vector3(0, GATE_H + 0.24, 0.655), Vector3(w * 2.0 + 0.8, 0.28, 0.012))
		for q: float in [-1.0, 1.0]:
			m.use("frame", STEEL_L)
			m.box(Vector3(q * (w + 0.35), GATE_H * 0.5, 0.5), Vector3(0.7, GATE_H, 0.36), 0.06)
			for k in 3: # field coils up the posts
				var v := 0.6 + 1.05 * k
				m.use("frame", STEEL_D)
				m.box(Vector3(q * (w + 0.12), v, 0.62), Vector3(0.5, 0.5, 0.22), 0.04)
				m.use("pipe", COPPER)
				for j in 4:
					m.box(Vector3(q * (w + 0.12), v - 0.17 + 0.11 * j, 0.74), Vector3(0.42, 0.06, 0.06), 0.015)
			m.use("wall")
			m.box(Vector3(q * 11.45, 2.1, 0.53), Vector3(2.3, 3.3, 0.06))
			m.use("frame", STEEL)
			ring(round_rect(q * 11.45 - 1.15, q * 11.45 + 1.15, 0.35, 3.85, 0.2), round_rect(q * 11.45 - 1.0, q * 11.45 + 1.0, 0.5, 3.7, 0.12), 0.66, 0.5)
			# transformer on top of the header
			m.use("panel", STEEL_D)
			m.prism(cut_rect(q * 6.4 - 1.9, q * 6.4 + 1.9, GATE_H + 0.95, ROOF - 0.85, 0.3), 0.5, 0.62, 0.04)
			m.use("pipe", STEEL_L)
			for j in 9:
				m.box(Vector3(q * 6.4 - 1.4 + 0.35 * j, 5.45, 0.72), Vector3(0.07, 1.7, 0.24), 0.02)
		tube_light(Vector3(-w, GATE_H + 0.66, 0.52), Vector3(w, GATE_H + 0.66, 0.52), Vector3.BACK, Mats.MAGENTA, 0.036)
		m.use("frame", STEEL)
		m.box(Vector3(0, 5.35, 0.6), Vector3(5.8, 1.4, 0.3), 0.07)
		m.use("panel", DARK)
		m.box(Vector3(0, 5.35, 0.755), Vector3(5.4, 1.1, 0.02))
		m.pop()
	for k in 16: # emitters along the header and the sill
		var x := lerpf(-w + 0.6, w - 0.6, k / 15.0)
		m.use("frame", STEEL_D)
		m.cyl(Vector3(x, GATE_H - 0.12, 0), 0.1, 0.14, 10, 0.16)
		m.cyl(Vector3(x, 0.0, 0), 0.15, 0.05, 10, 0.1)
		m.use("chrome", Color(0.5, 0.52, 0.56))
		m.cyl(Vector3(x, 0.04, 0), 0.05, 0.03, 8)
	m.use("hazard", Color(1, 1, 1, 0.9))
	for q: float in [-0.62, 0.62]:
		m.box(Vector3(0, 0.005, q), Vector3(w * 2.0, 0.016, 0.3))
	m.pop()
	label("03  DRONE BAY", Vector3(0, 5.57, z + 0.78), 0.0, 0.0062, Color(2.1, 0.55, 1.75))
	for q: float in [-1.0, 1.0]:
		solid(Vector3(q * ((w + HW) * 0.5 + 0.2), ROOF * 0.5, z), Vector3(HW - w + 0.4, ROOF, 1.1))
		lamp(Vector3(q * 6.0, 2.2, z + 1.6), "gate")
	solid(Vector3(0, (GATE_H + ROOF) * 0.5 + 0.1, z), Vector3(w * 2.0, ROOF - GATE_H, 1.1))
