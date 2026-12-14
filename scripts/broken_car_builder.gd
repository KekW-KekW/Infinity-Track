extends RefCounted
## Models the Broken Car into a lost_city_meshes kit: an arched, riveted train car with its middle torn out, frozen over.
## Positions are read off the owner's top-down picture (PX: 1932 px wide view, entrance left, EXIT right): wz() turns a picture x into
## the length of the car, wx() a picture y into its width. Details follow the street-level picture.
## broken_car_1.gd turns `m.areas` into meshes and `solids` / `rails` / `barriers` into colliders; `obstacles` is what enemies walk round.

const Kit := preload("res://scripts/lost_city_meshes.gd")
const Props := preload("res://scripts/lost_city_props.gd")

const HW := 13.0             # inner half width, same as the old car
const YH := 4.6              # where the straight wall turns into the arch
const RX := 4.6
const RY := 3.4
const TOP := YH + RY
const HX := HW - RX          # half width of the flat roof strip
const END_A := 18.9          # entrance wall (middle)
const END_B := -74.4         # EXIT wall (middle)
const CUT := 1.7             # how far the end walls fold back towards the corners
const GAP_A := -8.0          # the missing section: near and far edge
const GAP_B := -27.5
const DOOR_W := 1.8
const DOOR_H := 4.0
const ROOF_L := -1.5         # the roof strip that still spans the gap
const ROOF_R := 5.0
const RIBS := [17.0, 11.4, 5.7, 0.0, -5.6, -30.2, -35.9, -41.6, -47.3, -53.0, -58.7, -64.4, -70.1]

## Edge of the standing floor along the gap (z, x), left and right. The invisible barriers and the enemies' limits follow it.
const EDGE_L := [[-7.2, -13.0], [-9.2, -13.0], [-10.4, -8.7], [-25.0, -8.4], [-26.4, -13.0], [-28.4, -13.0]]
const EDGE_R := [[-7.2, 13.0], [-9.4, 13.0], [-10.6, 10.5], [-25.0, 10.7], [-26.2, 13.0], [-28.4, 13.0]]

const WALL := Color(0.54, 0.53, 0.41, 0.6)
const WALL2 := Color(0.43, 0.44, 0.37, 0.55)
const ARCH := Color(0.47, 0.46, 0.36, 0.6)
const RIB := Color(0.46, 0.43, 0.37, 0.95)
const BEAM := Color(0.56, 0.38, 0.28, 1.0)
const PLATE := Color(0.56, 0.57, 0.55, 0.6)
const PIPE := Color(0.56, 0.42, 0.28, 0.85)
const PIPE_R := Color(0.60, 0.33, 0.24, 0.9)
const PIPE_G := Color(0.42, 0.44, 0.46, 0.5)
const DARK := Color(0.12, 0.13, 0.14, 0.4)
const GREEN := Color(0.36, 0.42, 0.25, 0.45)

## Drifts read off the top-down picture: picture x, picture y, half length, half width (pixels), height (m).
const DRIFTS := [
	[300, 800, 70, 50, 0.26], [400, 860, 70, 60, 0.24], [430, 760, 70, 60, 0.32], [570, 770, 60, 50, 0.26],
	[470, 1100, 80, 60, 0.30], [550, 1040, 50, 50, 0.24], [560, 1130, 60, 60, 0.28], [380, 1160, 70, 40, 0.2],
	[1040, 760, 80, 55, 0.34], [1060, 870, 60, 55, 0.28], [1110, 960, 46, 60, 0.22], [1050, 1120, 60, 50, 0.30], [1010, 1200, 80, 50, 0.34],
	[1230, 840, 110, 50, 0.28], [1350, 900, 60, 46, 0.28], [1290, 740, 100, 50, 0.3], [1450, 880, 70, 50, 0.2],
	[1250, 1110, 90, 46, 0.30], [1360, 1050, 50, 50, 0.27], [1230, 1200, 110, 40, 0.3], [1480, 1120, 60, 60, 0.2],
	[1610, 1180, 90, 50, 0.38], [1680, 1120, 36, 70, 0.32], [1560, 760, 70, 50, 0.28], [1690, 860, 24, 60, 0.26], [760, 1010, 110, 70, 0.2],
]

## Deck plates torn across: centre x, z. Narrow enough to step over; the floor collider runs on underneath.
const HOLES := [[-3.35, -14.8], [-3.35, -24.85], [3.4, -19.7]]

var m: Kit
var p: Props
var solids: Array[Dictionary] = []    # {xf, size}
var barriers: Array[Dictionary] = []  # unseen walls along the torn edges
var rails: Array[Dictionary] = []     # things the camera may look through
var obstacles: Array = []             # [centre, radius]
var lamps: Array = []                 # [position, lit, yaw]
var _noise := FastNoiseLite.new()

static func wz(px: float) -> float:
	return 17.5 - (px - 170.0) * 0.0569

static func wx(py: float) -> float:
	return (py - 965.0) * 0.0433

## Limits of the standing floor at world z: (left x, right x).
static func floor_span(z: float) -> Vector2:
	return Vector2(_edge(EDGE_L, z, -HW), _edge(EDGE_R, z, HW))

static func _edge(e: Array, z: float, outside: float) -> float:
	for k in e.size() - 1:
		if z <= e[k][0] and z >= e[k + 1][0]:
			return lerpf(e[k][1], e[k + 1][1], inverse_lerp(e[k][0], e[k + 1][0], z))
	return outside

## Keeps a spot on the standing floor, `r` metres from any wall or torn edge, and out of the solid wreckage.
static func keep_on_floor(q: Vector3, r: float, round_: Array = []) -> Vector3:
	for pass_n in 2:
		for o: Array in round_:
			var d := Vector3(q.x - o[0].x, 0.0, q.z - o[0].z)
			var need := float(o[1]) + r
			if d.length() < need:
				q += (d.normalized() if d.length() > 0.01 else Vector3.RIGHT) * (need - d.length())
		q.z = clampf(q.z, END_B + CUT + r + 0.6, END_A - CUT - r - 0.4)
		var s := floor_span(q.z)
		for e: float in [-1.0, 1.0]: # the sloping ends of the hole
			var t := floor_span(q.z + e * r)
			s.x = maxf(s.x, t.x)
			s.y = minf(s.y, t.y)
		q.x = clampf(q.x, s.x + r, s.y - r)
	return q

func build() -> void:
	m = Kit.new(2611)
	p = Props.new(m)
	_noise.seed = 7
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 0.16
	_noise.fractal_octaves = 3
	_floor()
	_underfloor()
	_hazard_paint()
	_side_walls()
	_arches()
	_ribs()
	_roof()
	_pipes()
	_ends()
	_gap()
	_partitions()
	_dressing()
	_snow_floor()
	_lamp()
	_solids()

# ---------------------------------------------------------------- frames and small parts

func _solid(c: Vector3, size: Vector3, yaw: float = 0.0, round_: float = -1.0) -> void:
	solids.append({"xf": Transform3D(Basis(Vector3.UP, yaw), c), "size": size})
	if round_ != 0.0:
		obstacles.append([Vector3(c.x, 0.0, c.z), maxf(size.x, size.z) * 0.5 if round_ < 0.0 else round_])

func _line(list: Array[Dictionary], a: Vector3, b: Vector3, thick: float, y0: float, y1: float) -> void:
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
	list.append({"xf": Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), Vector3((a.x + b.x) * 0.5, (y0 + y1) * 0.5, (a.z + b.z) * 0.5)), "size": Vector3(thick, y1 - y0, d.length() + thick)})

## Wall frame: X from a to b (left to right as seen from the room), Y up, Z into the room.
func _face(a: Vector3, b: Vector3) -> float:
	var x := b - a
	var l := x.length()
	x /= l
	m.push_abs(Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), a))
	return l

## Frame on a side wall for the stretch between two z (any order).
func _side(side: float, z0: float, z1: float) -> float:
	var hi := maxf(z0, z1)
	var lo := minf(z0, z1)
	return _face(Vector3(side * HW, 0, hi if side < 0.0 else lo), Vector3(side * HW, 0, lo if side < 0.0 else hi))

func _rivets(a: Vector3, b: Vector3, step: float = 0.34, r: float = 0.032) -> void:
	var l := a.distance_to(b)
	var n := maxi(int(l / step), 1)
	for k in n:
		m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), a.lerp(b, (k + 0.5) / n)))
		m.lathe(PackedVector2Array([Vector2(r, -0.002), Vector2(r * 0.8, r * 0.5), Vector2(0.0, r * 0.75)]), 6)
		m.pop()

func _panel(u0: float, v0: float, u1: float, v1: float, z: float = 0.04, rivet: bool = true) -> void:
	if u1 - u0 < 0.04 or v1 - v0 < 0.04:
		return
	m.box_mm(Vector3(u0 + 0.012, v0 + 0.012, -0.2), Vector3(u1 - 0.012, v1 - 0.012, z), 0.016)
	m.quad(Vector3(u0 - 0.02, v0 - 0.02, 0.0), Vector3(u1 + 0.02, v0 - 0.02, 0.0), Vector3(u1 + 0.02, v1 + 0.02, 0.0), Vector3(u0 - 0.02, v1 + 0.02, 0.0))
	if rivet and u1 - u0 > 0.5 and v1 - v0 > 0.3:
		for v: float in [v0 + 0.085, v1 - 0.085]:
			_rivets(Vector3(u0 + 0.08, v, z), Vector3(u1 - 0.08, v, z))

## Diagonal hazard stripes in local XY, facing +Z.
func _stripes(u0: float, v0: float, u1: float, v1: float, z: float, vertical: bool = false) -> void:
	m.use("stripe", Color(0.10, 0.10, 0.10, 0.2))
	m.quad(Vector3(u0, v0, z), Vector3(u1, v0, z), Vector3(u1, v1, z), Vector3(u0, v1, z))
	m.use("stripe", Color(1.0, 0.76, 0.16, 0.6))
	var z2 := z + 0.004
	var w := (u1 - u0) if vertical else (v1 - v0)
	var lo := v0 if vertical else u0
	var hi := v1 if vertical else u1
	var a := lo - w
	while a < hi:
		var q := [Vector2(a, 0.0), Vector2(a + w * 0.62, 0.0), Vector2(a + w * 1.62, w), Vector2(a + w, w)]
		var poly := PackedVector2Array()
		for c: Vector2 in q:
			poly.append(c)
		for r: PackedVector2Array in Geometry2D.intersect_polygons(poly, PackedVector2Array([Vector2(lo, 0), Vector2(hi, 0), Vector2(hi, w), Vector2(lo, w)])):
			var ids := Geometry2D.triangulate_polygon(r)
			for k in range(0, ids.size(), 3):
				var t: Array[Vector3] = []
				for j in 3:
					var c := r[ids[k + j]]
					t.append(Vector3(u0 + c.y, c.x, z2) if vertical else Vector3(c.x, v0 + c.y, z2))
				if (t[1] - t[0]).cross(t[2] - t[0]).z < 0.0:
					m.tri(t[0], t[2], t[1])
				else:
					m.tri(t[0], t[1], t[2])
		a += w * 1.25

func _floor_stripes(c: Vector3, length: float, width: float, yaw: float) -> void:
	m.push_abs(Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5), c))
	_stripes(-length * 0.5, -width * 0.5, length * 0.5, width * 0.5, 0.0)
	m.pop()

## Rolled steel I-beam along a path; `up` is the way its web stands.
func _ibeam(pts: PackedVector3Array, up: Vector3, depth: float, width: float, torn_end: bool = true, torn_start: bool = false) -> void:
	for k in pts.size() - 1:
		var d := pts[k + 1] - pts[k]
		var l := d.length()
		if l < 0.01:
			continue
		d /= l
		var y := (up - d * up.dot(d)).normalized()
		m.push(Transform3D(Basis(y.cross(d), y, d), (pts[k] + pts[k + 1]) * 0.5))
		var len := l + depth * 0.12
		m.box(Vector3.ZERO, Vector3(0.05, depth, len))
		m.box(Vector3(0, depth * 0.5, 0), Vector3(width, 0.055, len), 0.01)
		m.box(Vector3(0, -depth * 0.5, 0), Vector3(width, 0.055, len), 0.01)
		m.pop()
	var n := pts.size()
	if torn_end:
		_broken_end(pts[n - 1], (pts[n - 1] - pts[n - 2]).normalized(), up, depth, width)
	if torn_start:
		_broken_end(pts[0], (pts[0] - pts[1]).normalized(), up, depth, width)

## Ripped steel at the end of a beam: both flanges and the web end in bent teeth.
func _broken_end(q: Vector3, d: Vector3, up: Vector3, depth: float, width: float) -> void:
	var y := (up - d * up.dot(d)).normalized()
	var x := y.cross(d)
	for e: float in [-0.5, 0.5]:
		m.push(Transform3D(Basis(x, d, x.cross(d)), q + y * depth * e) * Transform3D(Basis(Vector3.RIGHT, m.rf(-0.35, 0.35)), Vector3.ZERO))
		var o := PackedVector2Array([Vector2(-width * 0.5, -0.03), Vector2(width * 0.5, -0.03)])
		o.append(Vector2(width * 0.5, m.rf(0.02, 0.3)))
		o.append(Vector2(width * m.rf(0.1, 0.3), m.rf(0.0, 0.12)))
		o.append(Vector2(width * m.rf(-0.15, 0.1), m.rf(0.18, 0.5)))
		o.append(Vector2(width * m.rf(-0.4, -0.25), m.rf(0.0, 0.1)))
		o.append(Vector2(-width * 0.5, m.rf(0.05, 0.35)))
		m.prism(o, -0.026, 0.026)
		m.pop()
	m.push(Transform3D(Basis(y, d, y.cross(d)), q))
	m.prism(PackedVector2Array([Vector2(-depth * 0.5, -0.03), Vector2(depth * 0.5, -0.03), Vector2(depth * 0.42, m.rf(0.1, 0.4)), Vector2(0.0, m.rf(0.0, 0.15)), Vector2(-depth * 0.3, m.rf(0.1, 0.45))]), -0.024, 0.024)
	m.pop()

## Flat sheet with ragged sides, lying on its back: x0..x1 by z0 (near) .. z1 (far), top at y.
func _plate(x0: float, x1: float, z0: float, z1: float, l: bool, r: bool, near: bool, far: bool, y: float = 0.0, thick: float = 0.2, depth: float = 0.8) -> void:
	m.push(Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(0, y, 0)))
	m.torn(x0, -z0, x1, -z1, -thick, 0.0, l, r, near, far, depth)
	m.pop()

# ---------------------------------------------------------------- snow and ice

## Snow lying along the top of something.
func _snow_on(pts: PackedVector3Array, w: float, h: float) -> void:
	m.use("snow")
	var fine := PackedVector3Array()
	for k in pts.size() - 1:
		var n := maxi(int(pts[k].distance_to(pts[k + 1]) / 0.22), 1)
		for j in n:
			fine.append(pts[k].lerp(pts[k + 1], float(j) / n))
	fine.append(pts[pts.size() - 1])
	var nu := fine.size() - 1
	if nu < 2:
		return
	var ph := m.rf(0, 50)
	var out := PackedVector3Array()
	for i in nu + 1:
		var t := float(i) / nu
		var d := (fine[mini(i + 1, nu)] - fine[maxi(i - 1, 0)]).normalized()
		var s := d.cross(Vector3.UP).normalized()
		var f := pow(sin(clampf(t, 0.02, 0.98) * PI), 0.35) * (0.75 + 0.5 * _noise.get_noise_1d(i * 2.1 + ph))
		for j in 7:
			var a := PI * j / 6.0
			var bulge := 1.0 + 0.25 * _noise.get_noise_2d(i * 3.0 + ph, j * 4.0)
			out.append(fine[i] + s * cos(a) * w * f * bulge + Vector3(0, sin(a) * h * f * bulge - 0.01 - 0.03 * absf(cos(a)), 0))
	m.patch(out, nu, 6)

## Rounded heap of snow.
func _heap(c: Vector3, rx: float, rz: float, h: float) -> void:
	m.use("snow")
	var ph := m.rf(0, 90)
	var pts := PackedVector3Array()
	for i in 7:
		var v := float(i) / 6.0
		for j in 17:
			var a := TAU * float(j % 16) / 16.0
			var rr := v * (1.0 + 0.4 * _noise.get_noise_2d(cos(a) * 5.0 + ph, sin(a) * 5.0))
			pts.append(c + Vector3(cos(a) * rx * rr, h * pow(1.0 - v * v, 1.15) * (1.0 + 0.35 * _noise.get_noise_2d(cos(a) * 9.0 + ph, v * 9.0)) - 0.06 * v, sin(a) * rz * rr))
	m.patch(pts, 6, 16, Vector2.ONE, true)

func _icicle(q: Vector3, l: float, r: float) -> void:
	var lean := Vector3(m.rf(-0.04, 0.04), 0, m.rf(-0.04, 0.04)) * l
	m.tube(PackedVector3Array([q + Vector3(0, r, 0), q + Vector3(0, -l * 0.2, 0) + lean * 0.2, q + Vector3(0, -l * 0.55, 0) + lean * 0.6, q + Vector3(0, -l, 0) + lean]), r, 0.003, 6, false)

## Fringe of icicles under an edge, in clusters, with the frozen run-off they hang from.
func _icicles(a: Vector3, b: Vector3, longest: float = 0.8, every: float = 0.13) -> void:
	m.use("ice")
	var l := a.distance_to(b)
	var n := maxi(int(l / every), 1)
	var ph := m.rf(0, 100)
	for k in n:
		var t := (k + m.rf(0.1, 0.9)) / n
		var e := _noise.get_noise_1d(t * l * 6.0 + ph) * 1.6 + 0.12
		if e < 0.0:
			continue
		var len := longest * clampf(e, 0.05, 1.0) * m.rf(0.45, 1.0)
		_icicle(a.lerp(b, t), len, 0.02 + len * 0.085)
	# run-off skin on the edge itself
	var lip := PackedVector3Array()
	for k in 5:
		lip.append(a.lerp(b, k / 4.0) + Vector3(0, 0.015 * sin(k * 2.0 + ph), 0))
	m.tube(lip, 0.035, 0.03, 6)
	if l > 0.7: # crusted snow the cluster grows out of
		var s0 := m.rf(0.0, 0.3)
		var s1 := m.rf(0.7, 1.0)
		_snow_on(PackedVector3Array([a.lerp(b, s0), a.lerp(b, (s0 + s1) * 0.5) + Vector3(0, 0.02, 0), a.lerp(b, s1)]), 0.075, 0.06)

func _frayed(q: Vector3, d: Vector3) -> void:
	m.use("metal", Color(0.62, 0.36, 0.2))
	for k in 5:
		var e := (d + Vector3(m.rf(-0.5, 0.5), m.rf(-0.5, 0.5), m.rf(-0.5, 0.5))).normalized() * m.rf(0.06, 0.14)
		m.tube(PackedVector3Array([q, q + e * 0.5 + Vector3(0, 0.01, 0), q + e]), 0.008, 0.005, 3, false)

## Loose cable hanging from a point, curling at the end.
func _loose_cable(a: Vector3, l: float, dir: Vector3, r: float = 0.035, color: Color = Color(0.05, 0.05, 0.055)) -> void:
	m.use("rubber", color)
	var pts := PackedVector3Array([a])
	var q := a
	var d := (dir + Vector3(0, -0.4, 0)).normalized()
	for k in 9:
		d = (d + Vector3(0, -0.34 if k < 6 else 0.3, 0) + dir * (0.25 if k > 5 else 0.0)).normalized()
		q += d * l / 9.0
		pts.append(q)
	m.tube(pts, r, r * 0.9, 6, false)
	_frayed(q, d)

## Cable strung between two points with ice on its belly.
func _slung(a: Vector3, b: Vector3, sag: float, r: float = 0.03, iced: bool = true) -> void:
	m.cable(a, b, sag, r, 14, Color(0.055, 0.052, 0.055))
	if iced:
		var c := a.lerp(b, 0.5) - Vector3(0, sag, 0)
		var d := (b - a).normalized()
		_snow_on(PackedVector3Array([c - d * 0.45 + Vector3(0, 0.05, 0), c + Vector3(0, 0.02, 0), c + d * 0.45 + Vector3(0, 0.05, 0)]), r * 2.0, r * 1.8)
		_icicles(c - d * 0.4, c + d * 0.4, 0.45, 0.1)

func _chain(a: Vector3, l: float) -> void:
	m.use("metal", Color(0.28, 0.2, 0.15))
	var n := int(l / 0.15)
	for k in n:
		m.at(a + Vector3(0.0, -0.15 * k, 0.0), (PI * 0.5 if k % 2 == 0 else 0.0) + m.rf(-0.1, 0.1))
		var ring := PackedVector3Array()
		for j in 11:
			var g := TAU * j / 10.0
			ring.append(Vector3(cos(g) * 0.055, sin(g) * 0.1, 0))
		m.tube(ring, 0.018, 0.018, 5, false)
		m.pop()

## Torn reinforcement mesh hanging from an edge. u, v span it.
func _net(o: Vector3, u: Vector3, v: Vector3, nu: int, nv: int, curl: float) -> void:
	m.use("metal", Color(0.32, 0.25, 0.2))
	var nrm := u.cross(v).normalized()
	var at_ := func(a: float, b: float) -> Vector3:
		return o + u * a + v * b + nrm * curl * b * b + Vector3(0, -0.12 * a * b, 0)
	for i in nu + 1:
		var a := float(i) / nu
		var stop := m.rf(0.55, 1.0)
		var pts := PackedVector3Array()
		for k in 7:
			pts.append(at_.call(a + 0.01 * sin(k * 2.0 + i), stop * k / 6.0))
		m.tube(pts, 0.014, 0.012, 4, false)
	for j in nv + 1:
		var b := float(j) / nv
		var s0 := m.rf(0.0, 0.25) * b
		var s1 := 1.0 - m.rf(0.0, 0.3) * b
		var pts := PackedVector3Array()
		for k in 7:
			pts.append(at_.call(lerpf(s0, s1, k / 6.0), b * 0.9))
		m.tube(pts, 0.014, 0.012, 4, false)

# ---------------------------------------------------------------- floor

func _floor() -> void:
	m.area("floor")
	var cols := [-13.2, -8.9, -5.25, -1.6, 1.6, 5.25, 8.9, 13.2]
	var rows := [19.2, 14.6, 10.0, 5.4, 0.6, -4.2, -8.0, -27.5, -33.3, -39.1, -43.9, -48.7, -53.5, -58.3, -63.1, -67.9, -72.0, -74.8]
	for r in rows.size() - 1:
		var z0: float = rows[r]
		var z1: float = rows[r + 1]
		if z0 == GAP_A:
			continue
		for c in cols.size() - 1:
			var x0: float = cols[c]
			var x1: float = cols[c + 1]
			var grate := c == 3 and r > 0 and r < rows.size() - 2
			if z0 == -4.2 and c in [1, 2]:
				grate = true
			if z0 == -27.5 and c in [2, 4] or z0 == -33.3 and c in [4, 5]:
				grate = true
			if grate:
				_grate(x0, x1, z0, z1, (c == 3 and r in [4, 9, 13]))
				continue
			var edge_near := z0 == GAP_B
			var edge_far := z1 == GAP_A
			_tile(x0, x1, z0, z1, edge_near, edge_far)
	# the missing section: what is left of the deck, torn off at both sides
	var gr := [-8.0, -12.4, -17.2, -22.2, -27.5]
	for k in 4:
		var z0: float = gr[k]
		var z1: float = gr[k + 1]
		var lx := -9.3 + m.rf(-0.3, 0.3)
		var rx := 11.1 + m.rf(-0.2, 0.3)
		m.use("floor", Kit.shade(Color(0.62, 0.55, 0.5, 1.0), m.rf(0.85, 1.05)))
		_plate(lx, -5.1, z0 + 0.1, z1 - 0.1, true, false, k == 0, k == 3, 0.0, 0.16, 1.1)
		m.use("floor", Kit.shade(PLATE, m.rf(0.8, 1.0)))
		if k in [1, 3]:
			_split_plate(-5.1, -1.6, z0, z1)
		else:
			_plate(-5.1, -1.6, z0, z1, false, false, false, false)
		if k in [0, 1]:
			_grate(5.2, 8.6, z0, z1, k == 1)
		else:
			m.use("floor", Kit.shade(PLATE, m.rf(0.85, 1.05)))
			_plate(5.2, 8.6, z0, z1, false, k == 3, false, false)
		m.use("floor", Kit.shade(Color(0.6, 0.52, 0.46, 1.0), m.rf(0.85, 1.05)))
		_plate(8.6, rx, z0 + 0.1, z1 - 0.1, false, true, k == 0, k == 3, 0.0, 0.16, 1.0)
		m.use("floor", Kit.shade(PLATE, m.rf(0.85, 1.05)))
		if k == 2:
			_split_plate(1.6, 5.2, z0, z1)
		else:
			_plate(1.6, 5.2, z0, z1, false, false, false, false)
		_grate(-1.6, 1.6, z0, z1, k in [1, 2])
	# stubs of floor in the corners where the hull ends
	for s: float in [-1.0, 1.0]:
		m.use("floor", Color(0.6, 0.52, 0.46, 1.0))
		_plate(minf(s * 8.9, s * 13.2), maxf(s * 8.9, s * 13.2), -7.9, -9.5, false, false, false, true, 0.0, 0.16, 0.9)
		_plate(minf(s * 8.9, s * 13.2), maxf(s * 8.9, s * 13.2), -26.0, -27.6, false, false, true, false, 0.0, 0.16, 0.9)
	# loose and lifted plates round the breach, as in the street-level picture
	for q: Array in [[-6.6, -12.0, 0.9, 0.7], [-7.4, -19.5, 1.1, 0.8], [3.0, -10.2, 1.3, 0.9], [-3.2, -24.6, 1.2, 0.9], [9.4, -22.6, 1.0, 0.7], [-2.4, -30.6, 1.2, 0.7], [4.6, -41.0, 1.0, 0.8], [-5.4, 2.4, 0.9, 0.7], [6.8, -57.0, 1.1, 0.7]]:
		m.use("frame", Kit.shade(Color(0.66, 0.5, 0.36, 1.0), m.rf(0.8, 1.1)))
		m.slab(Vector3(q[0], 0.055, q[1]), q[2], q[3], 0.05, m.rf(0, TAU), m.rf(-0.04, 0.04), m.rf(-0.03, 0.03))

## Deck plate torn across its middle (see HOLES): joists and pipes show between the halves.
func _split_plate(x0: float, x1: float, z0: float, z1: float) -> void:
	var c := (z0 + z1) * 0.5
	_plate(x0, x1, z0, c + 0.25, false, false, false, true, 0.0, 0.1, 0.5)
	_plate(x0, x1, c - 0.25, z1, false, false, true, false, 0.0, 0.1, 0.5)
	_icicles(Vector3(x0 + 0.4, -0.1, c + 0.5), Vector3(x1 - 0.4, -0.1, c + 0.5), 0.5)

func _tile(x0: float, x1: float, z0: float, z1: float, near_torn: bool, far_torn: bool) -> void:
	m.use("floor", Kit.shade(PLATE, m.rf(0.82, 1.08)))
	if near_torn or far_torn:
		_plate(x0 + 0.01, x1 - 0.01, z0 - 0.01, z1 + 0.01, false, false, false, false)
	else:
		m.box_mm(Vector3(x0 + 0.012, -0.2, z1 + 0.012), Vector3(x1 - 0.012, 0.0, z0 - 0.012), 0.014)
	m.use("floor", DARK)
	m.box_mm(Vector3(x0, -0.24, z1), Vector3(x1, -0.06, z0))
	m.use("frame", Kit.shade(PLATE, 0.7))
	for x: float in [x0 + 0.16, x1 - 0.16]:
		for z: float in [z0 - 0.16, z1 + 0.16]:
			m.cyl(Vector3(x, 0.0, z), 0.045, 0.014, 8, 0.036)
			m.cyl(Vector3(x, 0.0, z - signf(z - (z0 + z1) * 0.5) * 0.3), 0.045, 0.014, 8, 0.036)

## Slotted grating in an angle-iron frame; `broken` rips a hole across it.
func _grate(x0: float, x1: float, z0: float, z1: float, broken: bool = false) -> void:
	m.use("grate", Kit.shade(Color(0.70, 0.58, 0.50), m.rf(0.85, 1.1)))
	if broken:
		var zc := lerpf(z0, z1, m.rf(0.4, 0.6))
		for half in 2:
			var poly := PackedVector2Array()
			var ze := z0 if half == 0 else z1
			poly.append(Vector2(x0, ze))
			poly.append(Vector2(x1, ze))
			var n := 9
			for k in n + 1:
				var x := lerpf(x1, x0, float(k) / n)
				var open := sin(PI * float(k) / n) * m.rf(0.16, 0.46)
				poly.append(Vector2(x, zc + (open if half == 0 else -open)))
			_flat(poly, -0.02)
		m.use("grate", Color(0.8, 0.6, 0.5))
		for k in 7: # bars bent down into the hole
			var x := lerpf(x0, x1, (k + 0.6) / 8.0)
			m.use("beam", BEAM)
			m.beam(Vector3(x, -0.03, zc + 0.3), Vector3(x + m.rf(-0.06, 0.06), m.rf(-0.3, -0.12), zc + m.rf(-0.05, 0.1)), 0.05, 0.03)
	else:
		m.quad(Vector3(x0, -0.02, z0), Vector3(x1, -0.02, z0), Vector3(x1, -0.02, z1), Vector3(x0, -0.02, z1))
	m.use("frame", BEAM)
	for x: float in [x0, x1]:
		m.box(Vector3(x, -0.07, (z0 + z1) * 0.5), Vector3(0.17, 0.17, z0 - z1), 0.018)
	for z: float in [z0, z1]:
		m.box(Vector3((x0 + x1) * 0.5, -0.07, z), Vector3(x1 - x0, 0.165, 0.17), 0.018)
	for x: float in [x0, x1]:
		var n := maxi(int((z0 - z1) / 0.7), 1)
		for k in n:
			m.cyl(Vector3(x, 0.014, lerpf(z0, z1, (k + 0.5) / n)), 0.036, 0.014, 7, 0.028)

func _flat(poly: PackedVector2Array, y: float) -> void:
	var ids := Geometry2D.triangulate_polygon(poly)
	for k in range(0, ids.size(), 3):
		var a := Vector3(poly[ids[k]].x, y, poly[ids[k]].y)
		var b := Vector3(poly[ids[k + 1]].x, y, poly[ids[k + 1]].y)
		var c := Vector3(poly[ids[k + 2]].x, y, poly[ids[k + 2]].y)
		if (b - a).cross(c - a).y < 0.0:
			m.tri(a, c, b)
		else:
			m.tri(a, b, c)

## Frame, joists and pipes seen through the gratings and where the floor is gone.
func _underfloor() -> void:
	m.area("under")
	m.use("frame", Kit.shade(BEAM, 0.75))
	for x: float in [-8.9, -5.25, -1.75, 1.75, 5.25, 8.9]:
		_ibeam(PackedVector3Array([Vector3(x, -0.48, END_A), Vector3(x, -0.48, GAP_A)]), Vector3.UP, 0.42, 0.26, false)
		_ibeam(PackedVector3Array([Vector3(x, -0.48, GAP_A), Vector3(x, -0.48, GAP_B)]), Vector3.UP, 0.42, 0.26, false)
		_ibeam(PackedVector3Array([Vector3(x, -0.48, GAP_B), Vector3(x, -0.48, END_B)]), Vector3.UP, 0.42, 0.26, false)
	var z := 18.0
	while z > END_B:
		if z < GAP_A + 0.5 and z > GAP_B - 0.5:
			# cross members stick out past the torn deck, bent and snapped
			var l := -m.rf(9.6, 13.4)
			var r := m.rf(11.2, 14.2)
			_ibeam(PackedVector3Array([Vector3(-7.0, -0.36, z), Vector3(-9.4, -0.38, z), Vector3(lerpf(-9.4, l, 0.6), -0.38 - m.rf(0.0, 0.3), z + m.rf(-0.1, 0.1)), Vector3(l, -0.36 - m.rf(0.1, 0.9), z + m.rf(-0.3, 0.3))]), Vector3.UP, 0.26, 0.2)
			_ibeam(PackedVector3Array([Vector3(-7.0, -0.36, z), Vector3(9.0, -0.36, z)]), Vector3.UP, 0.26, 0.2, false)
			_ibeam(PackedVector3Array([Vector3(9.0, -0.36, z), Vector3(11.0, -0.38, z), Vector3(lerpf(11.0, r, 0.6), -0.4 - m.rf(0.0, 0.3), z), Vector3(r, -0.36 - m.rf(0.1, 0.8), z + m.rf(-0.3, 0.3))]), Vector3.UP, 0.26, 0.2)
			z -= 1.62
		else:
			_ibeam(PackedVector3Array([Vector3(-9.0, -0.36, z), Vector3(9.0, -0.36, z)]), Vector3.UP, 0.26, 0.2, false)
			z -= 2.4
	# belly pan: what shows through the gratings is the dark inside of the underframe
	m.use("rubber", Color(0.022, 0.026, 0.03))
	m.box_mm(Vector3(-8.7, -1.5, END_B), Vector3(8.9, -1.4, END_A))
	for q: Array in [[-0.85, -0.78, 0.2, PIPE_R], [-0.3, -0.72, 0.12, PIPE_G], [0.55, -0.82, 0.24, PIPE], [1.15, -0.7, 0.09, PIPE_R], [-3.3, -0.75, 0.16, PIPE_G], [3.6, -0.78, 0.18, PIPE], [7.0, -0.75, 0.14, PIPE_R]]:
		m.use("frame", Kit.shade(q[3], 0.9))
		_pipe(Vector3(q[0], q[1], END_A), Vector3(q[0], q[1], END_B), q[2], 3.4)
	# snow lying on the torn deck edge and the frame sticking out of it
	for s: float in [-1.0, 1.0]:
		var e := EDGE_L if s < 0.0 else EDGE_R
		for k in 14:
			var zz := m.rf(GAP_B + 1.5, GAP_A - 1.8)
			var x := floor_span(zz)
			var xx := (x.x if s < 0.0 else x.y) + s * m.rf(0.1, 0.5)
			_snow_on(PackedVector3Array([Vector3(xx, 0.0, zz), Vector3(xx + m.rf(-0.1, 0.1), 0.02, zz - 0.5), Vector3(xx + m.rf(-0.1, 0.1), 0.0, zz - m.rf(0.9, 1.6))]), m.rf(0.2, 0.42), m.rf(0.07, 0.16))
			_icicles(Vector3(xx + s * 0.3, -0.14, zz), Vector3(xx + s * 0.3, -0.14, zz - 1.2), 0.75)

func _hazard_paint() -> void:
	m.area("paint")
	var y := 0.012
	for q: Array in [ # along the car: picture y, from, to
		[880, 262, 500], [1052, 262, 448], [880, 1200, 1276], [880, 1442, 1684], [1052, 1172, 1312], [1052, 1470, 1684]]:
		var a := wz(q[1])
		var b := wz(q[2])
		_floor_stripes(Vector3(wx(q[0]), y, (a + b) * 0.5), a - b, 0.46, PI * 0.5)
	for q: Array in [[380, 0.46], [263, 0.95], [1555, 0.46], [1668, 0.95]]: # across: picture x, width
		for s: float in [-1.0, 1.0]:
			_floor_stripes(Vector3(s * 2.72, y + 0.002, wz(q[0])), 1.95, q[1], 0.0)

# ---------------------------------------------------------------- side walls

func _side_walls() -> void:
	# what each bay between two ribs is: w window, d sliding doors, p plain plating with boxes, v vent bay
	var near := ["w", "d", "w", "w"]
	var near_r := ["w", "w", "d", "w"]
	var far := ["w", "w", "d", "w", "p", "w", "w"]
	var far_r := ["w", "d", "w", "w", "w", "p", "w"]
	for side: float in [-1.0, 1.0]:
		m.area("wall_l" if side < 0.0 else "wall_r")
		var a: Array = near if side < 0.0 else near_r
		for k in 4:
			_bay(side, RIBS[k], RIBS[k + 1], a[k])
		a = far if side < 0.0 else far_r
		for k in 7:
			_bay(side, RIBS[k + 5], RIBS[k + 6], a[k])
		_bay(side, END_A - CUT + 0.1, RIBS[0], "n")
		_bay(side, RIBS[12], END_B + CUT - 0.1, "n")
		_bay(side, RIBS[4], GAP_A + 0.4, "n")
		_bay(side, GAP_B - 0.4, RIBS[5], "n")

func _bay(side: float, z0: float, z1: float, kind: String) -> void:
	var l := _side(side, z0, z1)
	var win := kind == "w"
	var w0 := l * 0.5 - 1.95
	var w1 := l * 0.5 + 1.95
	# kick plate leaning into the room, with louvres in some bays
	m.use("hull", Kit.shade(WALL2, m.rf(0.82, 1.0)))
	m.quad(Vector3(0, 0, 0.42), Vector3(l, 0, 0.42), Vector3(l, 0.95, 0.1), Vector3(0, 0.95, 0.1))
	m.quad(Vector3(0, 0.95, 0.1), Vector3(l, 0.95, 0.1), Vector3(l, 0.95, -0.1), Vector3(0, 0.95, -0.1))
	_rivets(Vector3(0.2, 0.87, 0.13), Vector3(l - 0.2, 0.87, 0.13), 0.42)
	if l > 3.0 and m.chance(0.6):
		var u := m.rf(0.8, l - 2.4)
		m.push(Transform3D(Basis(Vector3.RIGHT, -0.325), Vector3(u, 0.14, 0.375)))
		m.use("hull", Kit.shade(RIB, 0.9))
		m.box(Vector3(0.75, 0.3, 0.02), Vector3(1.5, 0.62, 0.05), 0.015)
		m.use("hull", DARK)
		m.box(Vector3(0.75, 0.3, 0.048), Vector3(1.36, 0.5, 0.01))
		m.use("hull", WALL2)
		for j in 6:
			m.push(Transform3D(Basis(Vector3.RIGHT, 0.7), Vector3(0.75, 0.1 + 0.08 * j, 0.06)))
			m.box(Vector3.ZERO, Vector3(1.34, 0.014, 0.075))
			m.pop()
		m.pop()
	# hazard band and the ledge over it
	if kind != "d":
		m.use("hull", Kit.shade(WALL, 0.9))
		_panel(0, 0.95, l, 1.45, 0.05, false)
		_stripes(0.04, 1.02, l - 0.04, 1.38, 0.055)
		m.use("hull", RIB)
		m.box(Vector3(l * 0.5, 1.47, 0.08), Vector3(l, 0.07, 0.2), 0.015)
	if win:
		m.use("hull", Kit.shade(WALL, m.rf(0.86, 1.08)))
		_panel(0, 1.5, w0, YH)
		m.use("hull", Kit.shade(WALL, m.rf(0.86, 1.08)))
		_panel(w1, 1.5, l, YH)
		_panel(w0, 4.22, w1, YH, 0.04, false)
		_panel(w0, 1.5, w1, 1.72, 0.04, false)
		_window(w0, w1, 1.72, 4.22)
	elif kind == "d":
		_sliding_doors(l)
	else:
		var n := maxi(int(round(l / 1.9)), 1)
		for k in n:
			m.use("hull", Kit.shade(WALL, m.rf(0.84, 1.1)))
			_panel(l * k / n, 1.5, l * (k + 1) / n, 3.0)
			m.use("hull", Kit.shade(WALL, m.rf(0.84, 1.1)))
			_panel(l * k / n, 3.0, l * (k + 1) / n, YH)
		if kind == "p":
			_wall_boxes(l)
	# cornice under the arch, heavy with ice
	m.use("hull", RIB)
	m.box(Vector3(l * 0.5, YH, 0.11), Vector3(l, 0.2, 0.26), 0.03)
	if l > 3.0:
		for k in 2:
			if m.chance(0.75):
				var u := m.rf(0.2, l - 2.2)
				_snow_on(PackedVector3Array([Vector3(u, YH + 0.1, 0.16), Vector3(u + 1.0, YH + 0.1, 0.16), Vector3(u + 2.0, YH + 0.1, 0.16)]), 0.14, 0.09)
				_icicles(Vector3(u, YH - 0.09, 0.2), Vector3(u + 2.0, YH - 0.09, 0.2), 1.15)
	# handrail pipe under the window
	if kind in ["w", "p"]:
		m.use("beam", PIPE_G)
		var v := 1.16
		m.tube(PackedVector3Array([Vector3(0.45, v, 0.04), Vector3(0.45, v, 0.3), Vector3(0.58, v, 0.4), Vector3(0.8, v, 0.42), Vector3(l - 0.8, v, 0.42), Vector3(l - 0.58, v, 0.4), Vector3(l - 0.45, v, 0.3), Vector3(l - 0.45, v, 0.04)]), 0.06, 0.06, 8, false)
		for u: float in [0.45, l * 0.5, l - 0.45]:
			m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(u, v, 0.05)))
			m.cyl(Vector3.ZERO, 0.12, 0.04, 10, -1.0, 0.01)
			m.pop()
		m.tube(PackedVector3Array([Vector3(l * 0.5, v, 0.04), Vector3(l * 0.5, v, 0.42)]), 0.04, 0.04, 6, false)
		if m.chance(0.8):
			var u := m.rf(0.9, l - 2.6)
			_snow_on(PackedVector3Array([Vector3(u, v + 0.04, 0.42), Vector3(u + 0.8, v + 0.04, 0.42), Vector3(u + 1.7, v + 0.04, 0.42)]), 0.075, 0.07)
			_icicles(Vector3(u, v - 0.05, 0.42), Vector3(u + 1.7, v - 0.05, 0.42), 0.5)
	m.pop()

func _round_rect(u0: float, u1: float, v0: float, v1: float, r: float) -> PackedVector2Array:
	var o := PackedVector2Array()
	var cs := [Vector2(u1 - r, v1 - r), Vector2(u0 + r, v1 - r), Vector2(u0 + r, v0 + r), Vector2(u1 - r, v0 + r)]
	for k in 4:
		for j in 6:
			var a := PI * 0.5 * (k + j / 5.0)
			o.append(cs[k] + Vector2(cos(a), sin(a)) * r)
	return o

## Flat ring between two outlines with the same number of points, standing `h` proud, open through the wall.
func _ring(o: PackedVector2Array, i: PackedVector2Array, h: float, back: float) -> void:
	var n := o.size()
	for k in n:
		var a := o[k]
		var b := o[(k + 1) % n]
		var c := i[(k + 1) % n]
		var d := i[k]
		m.quad(Vector3(a.x, a.y, h), Vector3(b.x, b.y, h), Vector3(c.x, c.y, h), Vector3(d.x, d.y, h))
		m.quad(Vector3(a.x, a.y, 0.0), Vector3(b.x, b.y, 0.0), Vector3(b.x, b.y, h), Vector3(a.x, a.y, h))
		m.quad(Vector3(c.x, c.y, back), Vector3(d.x, d.y, back), Vector3(d.x, d.y, h), Vector3(c.x, c.y, h))

## Big rounded window with a bar across the top third and what the frost left of the glass.
func _window(u0: float, u1: float, v0: float, v1: float, r: float = 0.5) -> void:
	var o := _round_rect(u0 - 0.2, u1 + 0.2, v0 - 0.2, v1 + 0.2, r + 0.1)
	var i := _round_rect(u0 + 0.04, u1 - 0.04, v0 + 0.04, v1 - 0.04, r)
	m.use("hull", RIB)
	_ring(o, i, 0.14, -0.22)
	var loop := PackedVector3Array()
	for k in i.size() + 1:
		loop.append(Vector3(i[k % i.size()].x, i[k % i.size()].y, 0.12))
	m.tube(loop, 0.04, 0.04, 5, false)
	var bar := lerpf(v0, v1, 0.68)
	m.use("hull", RIB)
	m.box(Vector3((u0 + u1) * 0.5, bar, 0.0), Vector3(u1 - u0 - 0.04, 0.11, 0.1), 0.02)
	# the two panes: frosted whole, or shards round the frame
	_pane(i, u0, u1, bar + 0.05, v1 - 0.04, m.chance(0.45))
	_pane(i, u0, u1, v0 + 0.04, bar - 0.05, m.chance(0.3))
	_snow_on(PackedVector3Array([Vector3(u0 + 0.4, v0 + 0.02, 0.0), Vector3((u0 + u1) * 0.5, v0 + 0.02, 0.0), Vector3(u1 - 0.4, v0 + 0.02, 0.0)]), 0.16, m.rf(0.1, 0.2))
	if m.chance(0.7):
		_icicles(Vector3(u0 + 0.3, v1 - 0.03, 0.06), Vector3(lerpf(u0, u1, m.rf(0.5, 0.9)), v1 - 0.03, 0.06), 0.7)

func _pane(outline: PackedVector2Array, u0: float, u1: float, v0: float, v1: float, whole: bool) -> void:
	var cut := Geometry2D.intersect_polygons(outline, PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]))
	if cut.is_empty():
		return
	var o: PackedVector2Array = cut[0]
	var c := Vector2((u0 + u1) * 0.5, (v0 + v1) * 0.5)
	if Geometry2D.is_polygon_clockwise(o):
		o.reverse()
	m.use("glass", Color(0.0, 1, 1, 0.95))
	var n := o.size()
	if whole:
		for k in n:
			var a := o[k]
			var b := o[(k + 1) % n]
			var a2 := a.lerp(c, 0.45)
			var b2 := b.lerp(c, 0.45)
			var e := Color(0.0, 1, 1, 0.95)
			var f := Color(0.55, 1, 1, 0.95)
			m.quad_c(Vector3(a.x, a.y, -0.05), Vector3(b.x, b.y, -0.05), Vector3(b2.x, b2.y, -0.05), Vector3(a2.x, a2.y, -0.05), e, e, f, f, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			m.col = Color(0.75, 1, 1, 0.95)
			m.tri(Vector3(a2.x, a2.y, -0.05), Vector3(b2.x, b2.y, -0.05), Vector3(c.x, c.y, -0.05))
		return
	for k in n:
		var a := o[k]
		var b := o[(k + 1) % n]
		var parts := maxi(int(a.distance_to(b) / 0.34), 1)
		for j in parts:
			if m.chance(0.12):
				continue
			var q := a.lerp(b, float(j) / parts)
			var w := a.lerp(b, float(j + 1) / parts)
			var mid := (q + w) * 0.5
			var tip := mid + (c - mid).normalized().rotated(m.rf(-0.6, 0.6)) * m.rf(0.15, 0.95)
			m.col = Color(m.rf(0.1, 0.5), 1, 1, 0.95)
			m.tri(Vector3(q.x, q.y, -0.05), Vector3(w.x, w.y, -0.05), Vector3(tip.x, tip.y, -0.05 + m.rf(-0.03, 0.03)))

## Pair of subway doors frozen shut, tall windows, header with a dead sign.
func _sliding_doors(l: float) -> void:
	var c := l * 0.5
	m.use("hull", Kit.shade(WALL, m.rf(0.86, 1.05)))
	_panel(0, 0.95, c - 1.62, YH)
	_panel(c + 1.62, 0.95, l, YH)
	_panel(c - 1.62, 4.0, c + 1.62, YH, 0.07)
	m.use("hull", DARK)
	m.quad(Vector3(c - 1.62, 0, -0.16), Vector3(c + 1.62, 0, -0.16), Vector3(c + 1.62, 4.0, -0.16), Vector3(c - 1.62, 4.0, -0.16))
	for s: float in [-1.0, 1.0]:
		var a := c + (0.02 if s > 0.0 else -1.58)
		var b := a + 1.56
		m.use("hull", Kit.shade(Color(0.46, 0.50, 0.44, 0.7), m.rf(0.9, 1.1)))
		var i := _round_rect(a + 0.42, b - 0.42, 1.55, 3.6, 0.24)
		m.box_mm(Vector3(a, 0.05, -0.12), Vector3(a + 0.36, 3.98, -0.02), 0.015)
		m.box_mm(Vector3(b - 0.36, 0.05, -0.12), Vector3(b, 3.98, -0.02), 0.015)
		m.box_mm(Vector3(a + 0.36, 0.05, -0.12), Vector3(b - 0.36, 1.5, -0.02), 0.015)
		m.box_mm(Vector3(a + 0.36, 3.64, -0.12), Vector3(b - 0.36, 3.98, -0.02), 0.015)
		m.use("hull", RIB)
		_ring(_round_rect(a + 0.32, b - 0.32, 1.45, 3.7, 0.3), i, 0.03, -0.14)
		_pane(i, a, b, 1.5, 3.65, m.chance(0.6))
		m.use("hull", RIB)
		m.box(Vector3(c + s * 1.62, 2.0, 0.04), Vector3(0.14, 4.0, 0.2), 0.03)
		m.box(Vector3(c + s * 0.14, 2.1, 0.0), Vector3(0.05, 0.5, 0.05), 0.015)
	_stripes(c - 1.5, 0.3, c + 1.5, 0.62, -0.01)
	m.use("hull", DARK)
	m.box(Vector3(c, 4.3, 0.1), Vector3(1.5, 0.3, 0.08), 0.02)
	_icicles(Vector3(c - 1.5, 4.0, 0.06), Vector3(c + 1.5, 4.0, 0.06), 0.9)

func _wall_boxes(l: float) -> void:
	for q: Array in [[l * 0.3, 2.5, 0.9, 1.2], [l * 0.62, 2.9, 0.6, 0.7], [l * 0.8, 2.2, 0.4, 0.55]]:
		m.use("hull", Kit.shade(WALL, m.rf(0.95, 1.2)))
		m.box(Vector3(q[0], q[1], 0.16), Vector3(q[2], q[3], 0.28), 0.03)
		m.use("hull", RIB)
		m.box(Vector3(q[0], q[1], 0.31), Vector3(q[2] - 0.12, q[3] - 0.12, 0.02), 0.006)
		m.use("hull", PIPE_R)
		m.tube(PackedVector3Array([Vector3(q[0], q[1] + q[3] * 0.5, 0.14), Vector3(q[0], YH, 0.14)]), 0.05, 0.05, 7)
		m.use("hull", PIPE_G)
		m.tube(PackedVector3Array([Vector3(q[0] + 0.1, q[1] - q[3] * 0.5, 0.14), Vector3(q[0] + 0.1, 1.5, 0.14)]), 0.04, 0.04, 7)
		_snow_on(PackedVector3Array([Vector3(q[0] - q[2] * 0.45, q[1] + q[3] * 0.5, 0.16), Vector3(q[0], q[1] + q[3] * 0.5, 0.16), Vector3(q[0] + q[2] * 0.45, q[1] + q[3] * 0.5, 0.16)]), 0.13, 0.08)
		_icicles(Vector3(q[0] - q[2] * 0.4, q[1] - q[3] * 0.5, 0.28), Vector3(q[0] + q[2] * 0.4, q[1] - q[3] * 0.5, 0.28), 0.5)
	m.use("lampglow", Color.WHITE)
	m.box(Vector3(l * 0.62 + 0.15, 3.1, 0.33), Vector3(0.1, 0.06, 0.02))

# ---------------------------------------------------------------- arch, ribs, roof

## Point on the inside skin: s = 0 at the floor, 1 where the arch starts, 2 where it meets the flat roof, 3 in the middle of the roof.
func _skin(side: float, s: float, inset: float = 0.0) -> Vector3:
	if s <= 1.0:
		return Vector3(side * (HW - inset), YH * s, 0)
	if s <= 2.0:
		var a := PI * 0.5 * (s - 1.0)
		return Vector3(side * (HX + cos(a) * (RX - inset)), YH + sin(a) * (RY - inset), 0)
	return Vector3(side * HX * (3.0 - s), TOP - inset, 0)

func _arches() -> void:
	for side: float in [-1.0, 1.0]:
		m.area("arch_l" if side < 0.0 else "arch_r")
		var zs := [END_A] + RIBS.slice(0, 5) + [GAP_A + 0.4]
		_arch_run(side, zs)
		zs = [GAP_B - 0.4] + RIBS.slice(5) + [END_B]
		_arch_run(side, zs)

func _arch_run(side: float, zs: Array) -> void:
	for k in zs.size() - 1:
		var z0: float = zs[k]
		var z1: float = zs[k + 1]
		for q: Array in [[1.0, 1.28], [1.28, 1.72], [1.72, 2.0]]:
			m.use("hull", Kit.shade(ARCH, m.rf(0.78, 1.08)))
			var pts := PackedVector3Array()
			for i in 3:
				for j in 5:
					pts.append(_skin(side, lerpf(q[0], q[1], j / 4.0)) + Vector3(0, 0, lerpf(z0, z1, i / 2.0)))
			m.patch(pts, 2, 4, Vector2.ONE, side > 0.0)
			# seam strip
			m.use("hull", RIB)
			var c := _skin(side, q[0], 0.03)
			m.box(Vector3(c.x, c.y, (z0 + z1) * 0.5), Vector3(0.09, 0.09, z0 - z1), 0.015)
		# framed panels on the curve: old adverts, light boxes, louvres
		if z0 - z1 > 3.0:
			for e in 2:
				var zc := lerpf(z0, z1, 0.28 + 0.44 * e)
				_arch_panel(side, zc, m.rng.randi() % 3)

func _arch_panel(side: float, zc: float, kind: int) -> void:
	var a := _skin(side, 1.34, 0.05)
	var b := _skin(side, 1.68, 0.05)
	var y := (b - a).normalized()
	var x := Vector3(0, 0, side)
	var h := a.distance_to(b)
	m.push_abs(Transform3D(Basis(x, y, x.cross(y)), a + Vector3(0, 0, zc)))
	m.use("hull", RIB)
	m.box(Vector3(0, h * 0.5, -0.02), Vector3(2.1, h + 0.1, 0.1), 0.02)
	if kind < 2:
		m.use("prop", Kit.shade([Color(0.40, 0.46, 0.34, 0.5), Color(0.55, 0.49, 0.32, 0.6)][kind], m.rf(0.8, 1.05)))
		m.box(Vector3(0, h * 0.5, 0.035), Vector3(1.9, h - 0.1, 0.02), 0.005)
		m.use("prop", Color(0.2, 0.2, 0.16, 0.3))
		for j in 5: # faded print
			m.box(Vector3(m.rf(-0.2, 0.1), h * (0.2 + 0.14 * j), 0.047), Vector3(m.rf(0.7, 1.5), 0.05 if j < 4 else 0.12, 0.004))
	else:
		m.use("hull", DARK)
		m.box(Vector3(0, h * 0.5, 0.035), Vector3(1.9, h - 0.1, 0.02))
		m.use("hull", WALL2)
		for j in 9:
			m.push(Transform3D(Basis(Vector3.RIGHT, 0.7), Vector3(0, 0.1 + (h - 0.2) * j / 8.0, 0.06)))
			m.box(Vector3.ZERO, Vector3(1.88, 0.016, 0.1))
			m.pop()
	_icicles(Vector3(-0.9, 0.0, 0.05), Vector3(0.9, 0.0, 0.05), 0.5)
	m.pop()

## Riveted I-section frame following the hull from s0 to s1. `bend` swings its broken end along the car, `splay` out of the hull.
func _rib(side: float, z: float, s0: float = 0.0, s1: float = 3.0, bend: float = 0.0, splay: float = 0.0, from_top: bool = false) -> void:
	var pts: Array[Vector3] = []
	var n := maxi(int((s1 - s0) * 8.0), 3)
	for k in n + 1:
		var s := lerpf(s0, s1, float(k) / n)
		var f := float(k) / n
		if from_top:
			f = 1.0 - f
		var q := _skin(side, s, 0.16)
		q += Vector3(side * splay * f * f, 0, z + bend * f * f)
		pts.append(q)
	var broken := absf(bend) + absf(splay) > 0.0
	for k in n:
		var a := pts[k]
		var b := pts[k + 1]
		var d := b - a
		var l := d.length()
		d /= l
		var zz := Vector3(0, 0, 1)
		var inn := d.cross(zz) * (1.0 if side > 0.0 else -1.0)
		inn = -inn if inn.dot(Vector3(-a.x, 2.0 - a.y, 0)) < 0.0 else inn
		m.push_abs(Transform3D(Basis(d.cross(inn), inn, d).orthonormalized(), (a + b) * 0.5))
		m.use("beam", RIB)
		var w := l * 1.05
		m.box(Vector3(0, 0.0, 0), Vector3(0.07, 0.34, w))
		m.box(Vector3(0, 0.18, 0), Vector3(0.6, 0.07, w), 0.014)
		m.box(Vector3(0, -0.17, 0), Vector3(0.6, 0.06, w))
		for e: float in [-1.0, 1.0]:
			m.box(Vector3(e * 0.28, 0.14, 0), Vector3(0.05, 0.12, w))
		if not broken or k % 2 == 0:
			var rn := maxi(int(l / 0.36), 1)
			for j in rn:
				for e: float in [-0.19, 0.19]:
					m.push(Transform3D(Basis.IDENTITY, Vector3(e, 0.215, (j + 0.5) / rn * l - l * 0.5)))
					m.lathe(PackedVector2Array([Vector2(0.038, -0.01), Vector2(0.03, 0.016), Vector2(0.0, 0.026)]), 6)
					m.pop()
		m.pop()
	if s0 == 0.0: # foot casting
		m.push_abs(Transform3D.IDENTITY)
		m.use("beam", Kit.shade(RIB, 0.9))
		m.box(Vector3(side * (HW - 0.3), 0.3, z), Vector3(0.62, 0.6, 0.8), 0.05)
		m.box(Vector3(side * (HW - 0.22), 0.75, z), Vector3(0.44, 0.4, 0.7), 0.05)
		m.pop()
	if broken:
		m.push_abs(Transform3D.IDENTITY)
		var e := pts[0] if from_top else pts[n]
		var d := (pts[0] - pts[1]) if from_top else (pts[n] - pts[n - 1])
		m.use("beam", RIB)
		_broken_end(e, d.normalized(), Vector3(0, 0, 1) if absf(d.normalized().z) < 0.7 else Vector3.UP, 0.5, 0.36)
		m.pop()

func _ribs() -> void:
	m.area("ribs")
	for side: float in [-1.0, 1.0]:
		for z: float in RIBS:
			_rib(side, z)
		# hazard sleeves on the frames next to the breach, like the picture
		for z: float in [RIBS[4], RIBS[5], RIBS[2], RIBS[8]]:
			_side(side, z + 0.3, z - 0.3)
			_stripes(0.02, 1.4, 0.58, 3.4, 0.405, true)
			m.pop()
	# what is left of the frames across the missing section
	for q: Array in [[-1.0, -10.6, 1.45, 3.0, -0.9, 0.5], [-1.0, -15.2, 1.95, 3.0, 0.8, -0.2], [-1.0, -20.4, 1.7, 3.0, -0.7, 0.4], [-1.0, -24.8, 1.3, 3.0, 0.7, 0.6],
			[1.0, -10.9, 1.35, 3.0, -0.8, 0.5], [1.0, -16.0, 1.8, 3.0, 0.9, 0.3], [1.0, -24.6, 1.5, 3.0, 1.0, 0.4]]:
		_rib(q[0], q[1], q[2], q[3], q[4], q[5], true)
	for q: Array in [[-1.0, -9.6, 0.5, -0.8, 0.5], [-1.0, -26.2, 0.75, 0.7, 0.7], [1.0, -9.9, 0.85, -0.9, 0.6], [1.0, -25.9, 0.45, 0.7, 0.4]]:
		_rib(q[0], q[1], 0.0, q[2], q[3], q[4])

func _pipe(a: Vector3, b: Vector3, r: float, step: float = 2.6) -> void:
	m.tube(PackedVector3Array([a, b]), r, r, 12, false)
	var l := a.distance_to(b)
	var d := (b - a) / l
	for k in range(1, int(l / step) + 1):
		var c := a + d * (step * k - step * 0.4)
		m.tube(PackedVector3Array([c - d * 0.07, c + d * 0.07]), r * 1.2, r * 1.2, 12)
		m.tube(PackedVector3Array([c + d * 0.14, c + d * 0.17]), r * 1.1, r * 1.1, 12)

func _roof() -> void:
	m.area("roof")
	var cols := [-8.4, -4.9, ROOF_L, 1.75, ROOF_R, 8.4]
	var zs := [END_A + 0.2] + RIBS.slice(0, 5) + [GAP_A, -12.9, -17.8, -22.6, GAP_B] + RIBS.slice(5) + [END_B - 0.2]
	for k in zs.size() - 1:
		var z0: float = zs[k]
		var z1: float = zs[k + 1]
		var gap := z0 <= GAP_A and z1 >= GAP_B
		for c in 5:
			if gap and c not in [2, 3]:
				continue
			var x0: float = cols[c]
			var x1: float = cols[c + 1]
			m.use("hull", Kit.shade(ARCH, m.rf(0.72, 1.0)))
			m.box_mm(Vector3(x0 + 0.015, TOP, z1 + 0.015), Vector3(x1 - 0.015, TOP + 0.16, z0 - 0.015), 0.02)
			if c in [1, 3] and (k + c) % 3 == 0:
				_roof_vent(Vector3((x0 + x1) * 0.5, TOP, (z0 + z1) * 0.5))
		m.use("hull", DARK)
		if gap:
			m.box_mm(Vector3(ROOF_L + 0.2, TOP + 0.14, z1 - 0.1), Vector3(ROOF_R - 0.2, TOP + 0.4, z0 + 0.1))
		else:
			m.box_mm(Vector3(-HX - 0.4, TOP + 0.14, z1 - 0.1), Vector3(HX + 0.4, TOP + 0.4, z0 + 0.1))
	# longitudinal ceiling girders
	for x: float in [-4.9, ROOF_L, ROOF_R]:
		for q: Array in [[END_A, GAP_A], [GAP_B, END_B]]:
			m.use("beam", RIB)
			m.box(Vector3(x, TOP - 0.1, (q[0] + q[1]) * 0.5), Vector3(0.22, 0.22, q[0] - q[1]), 0.02)
	m.use("beam", BEAM)
	for x: float in [ROOF_L, ROOF_R]:
		m.box(Vector3(x, TOP - 0.08, (GAP_A + GAP_B) * 0.5), Vector3(0.26, 0.3, GAP_A - GAP_B), 0.03)

func _roof_vent(c: Vector3) -> void:
	m.use("hull", RIB)
	m.box(c + Vector3(0, -0.04, 0), Vector3(1.9, 0.1, 1.6), 0.02)
	m.use("hull", DARK)
	m.box(c + Vector3(0, -0.095, 0), Vector3(1.68, 0.02, 1.38))
	m.use("hull", WALL)
	for j in 10:
		m.at(c + Vector3(0, -0.12, -0.6 + j * 0.133), 0.0, 0.6)
		m.box(Vector3.ZERO, Vector3(1.66, 0.016, 0.11))
		m.pop()

func _pipes() -> void:
	m.area("pipes")
	# the big main left of the middle and the bundle on the right, right through the breach; iced underneath
	for q: Array in [[-0.75, 0.62, 0.40, PIPE, 4.2], [3.0, 0.5, 0.24, PIPE_R, 3.3], [3.68, 0.55, 0.30, PIPE, 3.7], [4.35, 0.45, 0.17, PIPE_R, 3.0], [1.95, 0.26, 0.07, PIPE_R, 2.4], [2.18, 0.26, 0.06, Color(0.6, 0.2, 0.14, 0.7), 2.4], [2.38, 0.27, 0.07, PIPE_G, 2.4]]:
		m.use("beam", q[3])
		_pipe(Vector3(q[0], TOP - q[1], END_A), Vector3(q[0], TOP - q[1], END_B), q[2], q[4])
	for s: Array in [[-6.4, 0.42, 0.22, PIPE_G], [-7.0, 0.36, 0.13, PIPE_R], [6.5, 0.4, 0.2, PIPE], [7.05, 0.34, 0.12, PIPE_G]]: # side runs, snapped off at the breach
		m.use("beam", s[3])
		var y: float = TOP - s[1]
		_pipe(Vector3(s[0], y, END_A), Vector3(s[0], y, GAP_A + m.rf(-0.6, 0.8)), s[2], 3.1)
		_pipe(Vector3(s[0], y, GAP_B + m.rf(-0.8, 0.6)), Vector3(s[0], y, END_B), s[2], 3.1)
		m.use("beam", s[3])
		m.tube(PackedVector3Array([Vector3(s[0], y, GAP_A + 0.5), Vector3(s[0], y - 0.05, GAP_A - 0.5), Vector3(s[0] + 0.1, y - 0.5, GAP_A - 1.2), Vector3(s[0] + 0.25, y - 1.2, GAP_A - 1.5)]), s[2] * 0.95, s[2] * 0.9, 10, false)
	for z: float in RIBS:
		m.use("beam", BEAM)
		for q: Array in [[-0.75, 0.62, 0.44], [3.68, 0.6, 0.95]]:
			var y: float = TOP - q[1] - q[2] * (1.0 if q[0] < 0.0 else 0.42)
			m.box(Vector3(q[0], y, z - 0.6), Vector3(q[2] * 2.2, 0.06, 0.2), 0.012)
			for s: float in [-1.0, 1.0]:
				m.box(Vector3(q[0] + s * q[2] * 1.1, (y + TOP) * 0.5, z - 0.6), Vector3(0.07, TOP - y, 0.2), 0.012)
	for k in 30:
		var z := m.rf(END_B + 2.0, END_A - 2.0)
		var q: Array = [[-0.75, 1.01], [3.0, 0.73], [3.68, 0.84], [4.35, 0.61], [-6.4, 0.63], [6.5, 0.59]][k % 6]
		if absf(q[0]) > 5.0 and z < GAP_A + 2.0 and z > GAP_B - 3.0:
			continue
		_icicles(Vector3(q[0], TOP - q[1], z), Vector3(q[0], TOP - q[1], z - m.rf(0.8, 2.2)), m.rf(0.4, 1.2))
	# slack cables under the roof
	for k in 26:
		var z := m.rf(END_B + 4.0, END_A - 3.0)
		if z < GAP_A + 2.0 and z > GAP_B - 2.0:
			continue
		var a := Vector3(m.rf(-7.5, 7.5), TOP - 0.15, z)
		var b := a + Vector3(m.rf(-4.0, 4.0), 0, m.rf(-4.5, 4.5))
		b.x = clampf(b.x, -8.0, 8.0)
		b.z = clampf(b.z, END_B + 1.0, END_A - 1.0)
		if a.distance_to(b) > 2.0:
			_slung(a, b, m.rf(0.4, 1.1), m.rf(0.022, 0.045), k % 2 == 0)
	for side: float in [-1.0, 1.0]: # wall cables, red and black, looping from frame to frame
		for k in RIBS.size() - 1:
			if k in [3, 4] or m.chance(0.35):
				continue
			var y := m.rf(5.1, 5.6)
			var x := side * (HW - 0.5)
			m.cable(Vector3(x, y, RIBS[k]), Vector3(x, y + m.rf(-0.2, 0.2), RIBS[k + 1]), m.rf(0.3, 0.7), 0.035, 14, Color(0.32, 0.07, 0.05) if k % 2 == 0 else Color(0.05, 0.05, 0.055))
	for q: Array in [[-3.4, -6.6, 2.6], [-4.4, -29.4, 2.0], [6.0, -44.0, 1.6], [-5.8, -60.5, 1.5]]:
		_chain(Vector3(q[0], TOP - 0.1, q[1]), q[2])
	for q: Array in [[0.95, 13.6, 1], [0.95, 4.2, 1], [0.95, -4.4, 1], [1.1, -17.6, 0], [0.95, -31.6, 1], [0.95, -40.6, 1], [0.95, -49.8, 0], [0.95, -58.4, 1], [0.95, -68.4, 1], [-6.0, 8.6, 1], [6.0, 0.6, 1], [-6.0, -38.4, 1], [6.0, -36.6, 0], [6.0, -54.6, 1], [-6.0, -62.6, 1]]:
		lamps.append([Vector3(q[0], TOP, q[1]), q[2] == 1, 0.0])

# ---------------------------------------------------------------- end walls and doors

func _ends() -> void:
	for e in 2:
		m.area("ends")
		var exit := e == 1
		var z := END_B if exit else END_A
		var s := 1.0 if exit else -1.0 # local X to world X
		for q: float in [-1.0, 1.0]:
			var a := Vector3(q * 4.3, 0, z)
			var b := Vector3(q * (HW + 0.15), 0, z + s * CUT)
			var flip := q * s < 0.0
			var l := _face(b if flip else a, a if flip else b)
			var n := 5
			for k in n:
				var u0 := l * k / n
				var u1 := l * (k + 1) / n
				m.use("hull", Kit.shade(WALL2, m.rf(0.84, 1.05)))
				_panel(u0, 0, u1, 1.2, 0.08)
				for j in 3:
					m.use("hull", Kit.shade(WALL, m.rf(0.82, 1.1)))
					_panel(u0, 1.2 + j * 2.4, u1, 3.6 + j * 2.4)
			m.use("hull", RIB)
			m.box(Vector3(l * 0.5, 1.2, 0.1), Vector3(l, 0.12, 0.2), 0.02)
			_end_wall_parts(l)
			m.pop()
			_line(solids, a, b, 0.5, 0.0, TOP)
			m.use("beam", RIB)
			m.box(Vector3(q * 4.3, TOP * 0.5, z + s * 0.1), Vector3(0.5, TOP, 0.4), 0.05)
		# wall over the door
		_face(Vector3(-s * 4.3, 0, z), Vector3(s * 4.3, 0, z))
		for k in 4:
			m.use("hull", Kit.shade(WALL, m.rf(0.85, 1.05)))
			_panel(2.15 * k, DOOR_H + 0.5, 2.15 * (k + 1), 6.3)
			_panel(2.15 * k, 6.3, 2.15 * (k + 1), TOP)
		for q: float in [0.0, 4.3 + DOOR_W + 0.4]:
			for k in 3:
				m.use("hull", Kit.shade(WALL, m.rf(0.85, 1.1)))
				_panel(q, 1.5 * k, q + 4.3 - DOOR_W - 0.4, 1.5 * (k + 1))
		m.pop()
		_vault_door(Vector3(0, 0, z), s, exit)
	for s: float in [-1.0, 1.0]: # walls behind the doors
		_solid(Vector3(0, 4, END_A + 0.7 if s < 0.0 else END_B - 0.7), Vector3(10, 8, 1.0), 0.0, 0.0)

## Frames, pipework, louvres and boxes on the wall either side of an end door.
func _end_wall_parts(l: float) -> void:
	for u: float in [l * 0.36, l * 0.7]:
		m.use("beam", RIB)
		m.box(Vector3(u, 3.1, 0.16), Vector3(0.5, 6.2, 0.1), 0.02)
		m.box(Vector3(u, 3.1, 0.26), Vector3(0.16, 6.2, 0.16), 0.02)
		_rivets(Vector3(u - 0.17, 0.2, 0.21), Vector3(u - 0.17, 6.1, 0.21), 0.4)
		_rivets(Vector3(u + 0.17, 0.2, 0.21), Vector3(u + 0.17, 6.1, 0.21), 0.4)
	m.use("hull", RIB)
	m.box(Vector3(l * 0.5, 6.2, 0.16), Vector3(l, 0.24, 0.3), 0.03)
	_icicles(Vector3(0.6, 6.08, 0.26), Vector3(l * 0.45, 6.08, 0.26), 1.2)
	_icicles(Vector3(l * 0.55, 6.08, 0.26), Vector3(l - 0.8, 6.08, 0.26), 0.9)
	_stripes(0.1, 0.75, l - 0.1, 1.1, 0.09)
	for q: Array in [[0.14, 0.13, PIPE, 0.34], [0.175, 0.09, PIPE_R, 0.3], [0.86, 0.11, PIPE_G, 0.34]]: # risers
		var u: float = l * q[0]
		m.use("beam", q[2])
		m.tube(PackedVector3Array([Vector3(u, 0.0, q[3]), Vector3(u, 4.9, q[3]), Vector3(u + 0.1, 5.2, q[3]), Vector3(u + 0.4, 5.35, q[3]), Vector3(u + 1.7, 5.4, q[3]), Vector3(u + 1.9, 5.6, q[3]), Vector3(u + 1.95, 6.3, q[3])]), q[1], q[1], 10, false)
		for y: float in [1.4, 3.0, 4.5]:
			m.tube(PackedVector3Array([Vector3(u, y - 0.06, q[3]), Vector3(u, y + 0.06, q[3])]), q[1] * 1.25, q[1] * 1.25, 10)
	var c := l * 0.53 # louvred locker between the frames
	m.use("hull", Kit.shade(WALL, 1.12))
	m.box(Vector3(c, 2.75, 0.24), Vector3(1.5, 2.1, 0.36), 0.04)
	m.use("hull", DARK)
	m.box(Vector3(c, 3.2, 0.425), Vector3(1.2, 0.8, 0.01))
	m.use("hull", WALL2)
	for j in 8:
		m.push(Transform3D(Basis(Vector3.RIGHT, 0.7), Vector3(c, 2.86 + 0.1 * j, 0.44)))
		m.box(Vector3.ZERO, Vector3(1.2, 0.016, 0.1))
		m.pop()
	m.use("prop", Color(0.72, 0.6, 0.3, 0.6))
	m.box(Vector3(c - 0.2, 2.2, 0.43), Vector3(0.6, 0.4, 0.015), 0.004)
	m.use("lampglow", Color.WHITE)
	m.box(Vector3(c + 0.5, 2.2, 0.44), Vector3(0.1, 0.1, 0.03))
	_snow_on(PackedVector3Array([Vector3(c - 0.7, 3.8, 0.24), Vector3(c, 3.8, 0.24), Vector3(c + 0.7, 3.8, 0.24)]), 0.2, 0.13)
	_icicles(Vector3(c - 0.65, 1.7, 0.4), Vector3(c + 0.65, 1.7, 0.4), 0.6)

## Round-cornered vault door: riveted frame, X bracing that meets in a hand wheel, small window, clamps, caged lamp on top.
## The EXIT leaf is its own mesh, hinged at its origin, so the car can swing it open.
func _vault_door(c: Vector3, s: float, exit: bool) -> void:
	var w := DOOR_W
	var h := DOOR_H
	m.push_abs(Transform3D(Basis(Vector3(s, 0, 0), Vector3.UP, Vector3(0, 0, s)), c))
	m.use("doorglow" if exit else "hull", Color.WHITE if exit else DARK)
	m.quad(Vector3(-w, 0, 0.02), Vector3(w, 0, 0.02), Vector3(w, h, 0.02), Vector3(-w, h, 0.02))
	m.use("hull", Kit.shade(RIB, 1.1))
	_ring(_round_rect(-w - 0.5, w + 0.5, -0.3, h + 0.5, 0.8), _round_rect(-w, w, 0.02, h, 0.55), 0.42, 0.0)
	var o := _round_rect(-w - 0.25, w + 0.25, -0.1, h + 0.25, 0.68)
	for k in o.size():
		var a := o[k]
		var b := o[(k + 1) % o.size()]
		if a.y > 0.1 and b.y > 0.1:
			_rivets(Vector3(a.x, a.y, 0.42), Vector3(b.x, b.y, 0.42), 0.36, 0.045)
	m.box(Vector3(0, 0.03, 0.5), Vector3(w * 2.0 + 0.9, 0.06, 0.7), 0.02)
	_stripes(-w, 0.065, w, 0.07, 0.86)
	m.push(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.066, 0.5)))
	_stripes(-w - 0.4, -0.3, w + 0.4, 0.3, 0.0)
	m.pop()
	for q: float in [-1.0, 1.0]: # bolted shoulders of the frame
		m.use("hull", WALL2)
		m.box(Vector3(q * (w + 0.72), h * 0.5, 0.2), Vector3(0.42, h - 0.6, 0.3), 0.04)
		m.box(Vector3(q * (w + 0.5), h * 0.28, 0.4), Vector3(0.3, 0.5, 0.16), 0.03)
		m.box(Vector3(q * (w + 0.5), h * 0.72, 0.4), Vector3(0.3, 0.5, 0.16), 0.03)
	# orange caged lamp over the door
	m.use("hull", RIB)
	m.box(Vector3(0, h + 0.92, 0.16), Vector3(1.9, 0.4, 0.2), 0.04)
	m.use("doorlamp" if exit else "lampglow", Color.WHITE)
	m.box(Vector3(0, h + 0.92, 0.3), Vector3(1.6, 0.22, 0.16), 0.05)
	m.use("metal", Color(0.25, 0.2, 0.17))
	for k in 6:
		m.tube(PackedVector3Array([Vector3(-0.75 + 0.3 * k, h + 0.74, 0.24), Vector3(-0.75 + 0.3 * k, h + 0.76, 0.42), Vector3(-0.75 + 0.3 * k, h + 1.08, 0.42), Vector3(-0.75 + 0.3 * k, h + 1.1, 0.24)]), 0.016, 0.016, 5, false)
	_snow_on(PackedVector3Array([Vector3(-0.9, h + 1.12, 0.2), Vector3(0, h + 1.12, 0.2), Vector3(0.9, h + 1.12, 0.2)]), 0.16, 0.1)
	_icicles(Vector3(-0.9, h + 0.72, 0.28), Vector3(0.9, h + 0.72, 0.28), 0.45)
	# junction boxes and conduits each side
	for q: float in [-1.0, 1.0]:
		var bx := q * (w + 1.65)
		m.use("hull", Kit.shade(WALL, 1.2))
		m.box(Vector3(bx, 2.6, 0.2), Vector3(0.72, 1.15, 0.36), 0.05)
		m.use("hull", RIB)
		m.box(Vector3(bx, 2.6, 0.39), Vector3(0.56, 0.95, 0.02), 0.01)
		m.box(Vector3(bx - q * 0.9, 1.6, 0.18), Vector3(0.3, 0.5, 0.2), 0.03)
		m.use("doorlight" if exit else "lampglow", Color.WHITE)
		m.box(Vector3(bx, 3.5, 0.2), Vector3(0.62, 0.3, 0.12), 0.04) # the red lamps beside the door in the top-down picture
		m.use("metal", Color(0.22, 0.2, 0.19))
		for k in 4:
			m.box(Vector3(bx - 0.24 + 0.16 * k, 3.5, 0.28), Vector3(0.025, 0.36, 0.03))
		m.use("beam", PIPE_G)
		m.tube(PackedVector3Array([Vector3(bx, 3.18, 0.2), Vector3(bx, 5.0, 0.2), Vector3(bx - q * 0.15, 5.3, 0.2), Vector3(bx - q * 0.5, 5.4, 0.2), Vector3(q * 1.0, 5.4, 0.2), Vector3(q * 0.7, 5.1, 0.2)]), 0.06, 0.06, 8)
		m.use("beam", PIPE_R)
		m.tube(PackedVector3Array([Vector3(bx + q * 0.2, 2.05, 0.2), Vector3(bx + q * 0.2, 0.9, 0.2), Vector3(bx + q * 0.5, 0.5, 0.2), Vector3(bx + q * 1.3, 0.4, 0.2)]), 0.055, 0.055, 8)
		m.use("rubber", Color(0.05, 0.05, 0.055))
		m.tube(PackedVector3Array([Vector3(bx - q * 0.15, 2.05, 0.3), Vector3(bx - q * 0.2, 1.2, 0.45), Vector3(bx, 0.4, 0.6), Vector3(bx + q * 0.8, 0.05, 1.0), Vector3(bx + q * 2.2, 0.04, 1.2)]), 0.04, 0.04, 6, false)
		_snow_on(PackedVector3Array([Vector3(bx - 0.3, 3.17, 0.2), Vector3(bx, 3.17, 0.2), Vector3(bx + 0.3, 3.17, 0.2)]), 0.18, 0.1)
		_icicles(Vector3(bx - 0.3, 2.03, 0.35), Vector3(bx + 0.3, 2.03, 0.35), 0.5)
	m.pop()
	# the leaf, modelled from its hinge (local x = 0) to the right
	if exit:
		m.area("exit_leaf")
		m.push_abs(Transform3D.IDENTITY)
	else:
		m.push_abs(Transform3D(Basis(Vector3(s, 0, 0), Vector3.UP, Vector3(0, 0, s)), c + Vector3(-s * w, 0, 0)))
	var tone := Color(0.50, 0.54, 0.46, 0.75)
	m.use("hull", tone)
	m.prism(_round_rect(0.03, w * 2.0 - 0.03, 0.05, h - 0.03, 0.52), 0.06, 0.27, 0.035)
	m.use("hull", Kit.shade(tone, 0.82))
	_ring(_round_rect(0.1, w * 2.0 - 0.1, 0.12, h - 0.1, 0.48), _round_rect(0.3, w * 2.0 - 0.3, 0.32, h - 0.3, 0.36), 0.31, 0.26)
	var hub := Vector3(w * 2.0 - 1.12, h * 0.44, 0.34)
	for t: Vector3 in [Vector3(0.45, h - 0.5, 0.33), Vector3(0.45, 0.5, 0.33), Vector3(w * 2.0 - 0.4, h - 0.55, 0.33), Vector3(w * 2.0 - 0.4, 0.5, 0.33), Vector3(0.35, h * 0.44, 0.33)]:
		m.use("beam", BEAM)
		m.beam(hub, t, 0.15, 0.08, 0.02)
		m.cyl(t + Vector3(0, -0.05, 0.02), 0.09, 0.1, 10)
	m.use("beam", RIB)
	m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), hub))
	m.cyl(Vector3.ZERO, 0.28, 0.1, 18, -1.0, 0.02)
	m.cyl(Vector3(0, 0.1, 0), 0.12, 0.14, 12, -1.0, 0.02)
	var ring := PackedVector3Array()
	for k in 21:
		ring.append(Vector3(cos(TAU * k / 20.0) * 0.36, 0.22, sin(TAU * k / 20.0) * 0.36))
	m.tube(ring, 0.032, 0.032, 7, false)
	for k in 3:
		var a := TAU * k / 3.0 + 0.4
		m.beam(Vector3(0, 0.2, 0), Vector3(cos(a) * 0.36, 0.22, sin(a) * 0.36), 0.04, 0.03)
	m.pop()
	var i := _round_rect(1.05, 2.15, h * 0.66, h * 0.86, 0.12)
	m.use("hull", RIB)
	_ring(_round_rect(0.95, 2.25, h * 0.66 - 0.1, h * 0.86 + 0.1, 0.2), i, 0.36, 0.2)
	m.use("rubber", Color(0.03, 0.04, 0.045))
	m.prism(i, 0.25, 0.28)
	for q: float in [0.22, 0.5, 0.78]: # clamps and hinges
		m.use("beam", RIB)
		m.box(Vector3(w * 2.0 - 0.16, h * q, 0.34), Vector3(0.4, 0.2, 0.12), 0.03)
		m.cyl(Vector3(0.06, h * q - 0.2, 0.32), 0.08, 0.4, 10)
	_icicles(Vector3(0.95, h * 0.66 - 0.1, 0.34), Vector3(2.2, h * 0.66 - 0.1, 0.34), 0.4)
	m.pop()

# ---------------------------------------------------------------- the missing section

## Ripped plating along one edge of the breach, the whole way round the hull. dir = which way along z it sticks into the gap.
func _torn_skin(side: float, ze: float, dir: float, reach: float, s_end: float) -> void:
	var s := 0.0
	var x := Vector3(0, 0, side)                       # local X of the wall frames, in world terms
	while s < s_end - 0.01:
		var ds := (0.22 if s < 1.0 else 0.16) if s < 2.0 else 0.24
		var s2 := minf(s + ds, s_end)
		var a := _skin(side, s, 0.02)
		var b := _skin(side, s2, 0.02)
		var y := (b - a).normalized()
		var h := a.distance_to(b)
		for layer in 2:
			var ext := reach * m.rf(0.2, 1.0) * (1.0 if layer == 0 else 1.25)
			var z := ze
			m.push_abs(Transform3D(Basis(x, y, x.cross(y)), a + Vector3(0, 0, z) - x.cross(y) * 0.14 * layer))
			m.push(Transform3D(Basis(Vector3.UP, m.rf(-0.12, 0.3) * signf(dir * side)), Vector3.ZERO))
			m.use("hull", Kit.shade(Color(0.60, 0.50, 0.42, 1.0) if layer == 0 else Color(0.35, 0.32, 0.3, 1.0), m.rf(0.75, 1.05)))
			if dir * side > 0.0:
				m.torn(-0.15, -0.03, ext, h + 0.03, -0.03, 0.03, false, true, false, false, ext * 0.55)
			else:
				m.torn(-ext, -0.03, 0.15, h + 0.03, -0.03, 0.03, true, false, false, false, ext * 0.55)
			m.pop()
			m.pop()
		s = s2

## Horizontal hull girder sticking out of the torn edge, sagging, snow on its back.
func _stringer(side: float, ze: float, dir: float, s: float, l: float, droop: float, out: float) -> void:
	var a := _skin(side, s, 0.2)
	a.z = ze - dir * 0.5
	var pts := PackedVector3Array()
	for k in 7:
		var t := k / 6.0
		pts.append(a + Vector3(side * out * t * t, -droop * t * t, dir * (l + 0.5) * t))
	m.use("beam", BEAM)
	_ibeam(pts, Vector3.UP, 0.3, 0.24)
	var top := PackedVector3Array()
	for k in range(2, 7):
		top.append(pts[k] + Vector3(0, 0.17, 0))
	_snow_on(top, 0.19, m.rf(0.14, 0.26))
	_icicles(pts[2] - Vector3(0, 0.17, 0), pts[6] - Vector3(0, 0.17, 0), m.rf(0.6, 1.3))

func _gap() -> void:
	m.area("breach")
	for side: float in [-1.0, 1.0]:
		var s_end := 3.0 - (absf(ROOF_L) if side < 0.0 else ROOF_R) / HX
		if side < 0.0:
			s_end = 3.0 - 1.5 / HX
		for e: Array in [[GAP_A + 0.5, -1.0], [GAP_B - 0.5, 1.0]]:
			_torn_skin(side, e[0], e[1], 1.7, s_end)
			for q: Array in [[0.28, 1.9, 0.5, 0.7], [0.62, 2.6, 0.5, 0.6], [1.0, 3.6, 0.9, 0.4], [1.42, 2.8, 0.7, 0.3], [1.95, 3.4, 1.0, 0.0], [2.35, 2.2, 0.6, 0.0]]:
				if q[0] < s_end and not m.chance(0.12):
					_stringer(side, e[0], e[1], q[0], q[1] * m.rf(0.75, 1.2), q[2] * m.rf(0.6, 1.4), q[3] * m.rf(0.4, 1.3))
			# cables ripped out of the wall
			for k in 6:
				var a := _skin(side, m.rf(0.5, s_end - 0.1), 0.15)
				a.z = e[0] + e[1] * m.rf(0.6, 1.6)
				_loose_cable(a, m.rf(1.0, 2.4), Vector3(0, 0, e[1]) * 0.5, m.rf(0.03, 0.055), Color(0.3, 0.07, 0.05) if k % 3 == 0 else Color(0.05, 0.05, 0.055))
			# reinforcement mesh hanging out of the hull
			var n0 := _skin(side, 1.15, 0.1)
			_net(Vector3(n0.x, n0.y, e[0]), Vector3(side * 0.3, -1.6, 0), Vector3(side * 0.6, -0.4, e[1] * 2.3), 8, 9, 0.5)
			# bent handrails along what is left of the side
			_bent_rail(side, e[0] + e[1] * 0.2, e[1])
		# two long cables still joining both halves
		var c0 := _skin(side, 1.0, 0.3)
		_slung(Vector3(c0.x, c0.y - 0.2, GAP_A - 0.8), Vector3(c0.x, c0.y - 0.1, GAP_B + 0.8), 1.7 if side < 0.0 else 1.2, 0.05, true)
		_slung(Vector3(c0.x - side * 0.5, c0.y + 0.9, GAP_A - 0.8), Vector3(c0.x - side * 0.7, c0.y + 1.1, GAP_B + 0.8), 1.1, 0.035, true)
	# torn edges of the roof strip that still spans the gap, plates hanging from it
	for e: Array in [[ROOF_L, -1.0], [ROOF_R, 1.0]]:
		var z := GAP_A - 0.2
		while z > GAP_B + 0.4:
			var w := m.rf(0.9, 1.9)
			var x: float = e[0]
			m.push_abs(Transform3D(Basis(Vector3(0, 0, -e[1]), Vector3(e[1], 0, 0), Vector3(0, -1, 0)), Vector3(x, TOP + 0.06, z - w * 0.5)) * Transform3D(Basis(Vector3.RIGHT, m.rf(0.1, 0.75)), Vector3.ZERO))
			m.use("hull", Kit.shade(Color(0.55, 0.47, 0.41, 1.0), m.rf(0.75, 1.05)))
			m.torn(-w * 0.5, -0.1, w * 0.5, m.rf(0.5, 2.0), -0.03, 0.03, true, true, false, true, 0.5)
			m.pop()
			if m.chance(0.6):
				_icicles(Vector3(x + e[1] * 0.1, TOP - 0.1, z), Vector3(x + e[1] * 0.1, TOP - 0.1, z - w), 1.1)
			z -= w * 0.95
		for k in 4: # roof girders snapped off sideways
			var zz := lerpf(GAP_A - 2.5, GAP_B + 2.5, k / 3.0) + m.rf(-0.6, 0.6)
			var l := m.rf(1.6, 3.2)
			m.use("beam", BEAM)
			var pts := PackedVector3Array([Vector3(e[0] - e[1] * 0.6, TOP + 0.08, zz), Vector3(e[0] + e[1] * l * 0.4, TOP, zz), Vector3(e[0] + e[1] * l * 0.8, TOP - 0.25, zz), Vector3(e[0] + e[1] * l, TOP - 0.55, zz + 0.1)])
			_ibeam(pts, Vector3.UP, 0.28, 0.22)
			_icicles(pts[1] - Vector3(0, 0.16, 0), pts[3] - Vector3(0, 0.16, 0), 0.9)
		for k in 3:
			_loose_cable(Vector3(e[0] + e[1] * m.rf(0.1, 0.5), TOP - 0.1, m.rf(GAP_B + 2.0, GAP_A - 2.0)), m.rf(1.2, 2.8), Vector3(e[1] * 0.3, 0, 0.2))
	# wreckage round the holes: beams, concrete, the heap the picture has in the middle of the gap
	m.area("wreck")
	p.rubble(Vector3(7.2, 0.0, -19.3), 2.0, 3.1, 1.5, 34)
	p.rubble(Vector3(-6.6, 0.0, -22.9), 1.35, 1.9, 0.95, 22)
	p.rubble(Vector3(9.3, 0.0, -11.6), 0.95, 1.1, 0.6, 12)
	p.scatter(Vector3(1.5, 0.0, -19.0), 5.5, 8.0, 46, 0.07, 0.34)
	for q: Array in [ # I-beams: from, to
			[Vector3(5.0, 0.12, -16.4), Vector3(8.6, 2.1, -20.8)], [Vector3(9.6, 0.1, -15.0), Vector3(6.2, 1.35, -19.8)], [Vector3(8.0, 0.1, -23.6), Vector3(6.6, 2.5, -19.0)],
			[Vector3(-5.2, 0.12, -20.6), Vector3(-8.4, 1.5, -24.0)], [Vector3(-7.9, -0.6, -11.8), Vector3(-9.0, 2.3, -10.8)], [Vector3(-9.7, -1.2, -17.4), Vector3(-7.9, 1.7, -16.2)], [Vector3(11.6, -1.0, -21.5), Vector3(10.1, 1.8, -23.2)]]:
		m.use("beam", Kit.shade(BEAM, m.rf(0.85, 1.1)))
		var a: Vector3 = q[0]
		var b: Vector3 = q[1]
		var side := (b - a).cross(Vector3.UP).normalized() * m.rf(-0.15, 0.15)
		_ibeam(PackedVector3Array([a, a.lerp(b, 0.35) + side, a.lerp(b, 0.7) + side * 1.4, b]), Vector3.UP, 0.32, 0.26, true, true)
		_snow_on(PackedVector3Array([a.lerp(b, 0.25) + side + Vector3(0, 0.18, 0), a.lerp(b, 0.6) + side * 1.3 + Vector3(0, 0.18, 0), a.lerp(b, 0.92) + Vector3(0, 0.18, 0)]), 0.15, 0.12)
	m.push_abs(Transform3D.IDENTITY)
	m.use("beam", BEAM)
	_ibeam(PackedVector3Array([Vector3(2.4, 0.16, -9.4), Vector3(5.4, 0.16, -10.9)]), Vector3.UP, 0.22, 0.3, true, true) # the loose channel on the floor
	_snow_on(PackedVector3Array([Vector3(3.0, 0.28, -9.7), Vector3(4.0, 0.28, -10.2), Vector3(5.0, 0.28, -10.7)]), 0.14, 0.07)
	m.pop()
	_net(Vector3(-8.5, 0.0, -14.0), Vector3(0, 0, -3.4), Vector3(-2.6, -0.5, 0), 9, 8, -0.6)
	_net(Vector3(10.7, 0.0, -21.6), Vector3(0, 0, 3.0), Vector3(2.0, -0.5, 0), 8, 7, -0.5)
	for q: Array in [[7.2, -19.3, 2.0, 3.1, 1.5, 15], [-6.6, -22.9, 1.35, 1.9, 0.95, 9], [9.3, -11.6, 0.95, 1.1, 0.6, 5]]: # snow settled between the rubble
		for k in int(q[5]):
			var a := TAU * k / float(q[5]) * 2.4
			var d := sqrt((k + 0.3) / float(q[5]))
			_heap(Vector3(q[0] + cos(a) * d * q[2], float(q[4]) * (1.0 - d) * 0.72, q[1] + sin(a) * d * q[3]), m.rf(0.45, 0.85), m.rf(0.45, 0.85), m.rf(0.14, 0.26))
	for q: Array in [[Vector3(7.2, 0.7, -19.3), Vector3(3.2, 1.4, 5.0), 2.5], [Vector3(-6.7, 0.5, -22.9), Vector3(2.0, 1.0, 2.8), 1.5], [Vector3(9.3, 0.4, -11.6), Vector3(1.4, 0.8, 1.6), 0.9]]:
		_solid(q[0], q[1], 0.0, q[2])
	# unseen walls along the torn edges, and for the enemies a line of round "obstacles" over the holes
	for e: Array in [EDGE_L, EDGE_R]:
		for k in e.size() - 1:
			_line(barriers, Vector3(e[k][1], 0, e[k][0]), Vector3(e[k + 1][1], 0, e[k + 1][0]), 0.3, -1.0, 16.0)
	for k in 6:
		var zz := lerpf(-12.0, -23.6, k / 5.0)
		obstacles.append([Vector3(-12.6, 0, zz), 3.9])
		obstacles.append([Vector3(14.2, 0, zz), 3.5])

## What is left of the safety rail at the edge of the breach.
func _bent_rail(side: float, z: float, dir: float) -> void:
	var x := side * (HW - 0.9)
	var r := 0.055
	m.use("beam", PIPE_R)
	var top := PackedVector3Array([Vector3(x + side * 0.6, 1.5, z - dir * 0.8), Vector3(x, 1.55, z), Vector3(x - side * 0.1, 1.5, z + dir * 0.9), Vector3(x - side * 0.15, 1.3, z + dir * 1.7), Vector3(x + side * 0.1, 0.85, z + dir * 2.3)])
	m.tube(top, r, r, 8)
	m.tube(PackedVector3Array([Vector3(x, 0.8, z - dir * 0.1), Vector3(x - side * 0.1, 0.72, z + dir * 0.9), Vector3(x + side * 0.15, 0.5, z + dir * 1.9)]), 0.045, 0.045, 7)
	for q: Array in [[0.05, 1.52], [0.75, 1.5], [1.35, 1.38]]:
		m.tube(PackedVector3Array([Vector3(x + side * 0.12, -0.05, z + dir * (q[0] + 0.1)), Vector3(x, 0.7, z + dir * q[0]), Vector3(x - side * 0.08, q[1], z + dir * q[0])]), 0.045, 0.045, 7, false)
	var cap := PackedVector3Array()
	for v in top.slice(0, 4):
		cap.append(v + Vector3(0, r * 0.6, 0))
	_snow_on(cap, 0.085, 0.09)
	_icicles(top[1] - Vector3(0, r, 0), top[3] - Vector3(0, r, 0), 0.5)

# ---------------------------------------------------------------- broken half walls

func _partitions() -> void:
	m.area("partitions")
	for q: Array in [[-1.0, 480.0, 5.0], [1.0, 525.0, 4.8], [-1.0, 1390.0, 5.2], [1.0, 1385.0, 4.8]]:
		var side: float = q[0]
		var z := wz(q[1])
		var l: float = q[2]
		# outline from the hull inwards: the top comes down in steps where it was ripped from the roof
		var o := PackedVector2Array([Vector2(0.1, 0), Vector2(l, 0), Vector2(l - 0.06, 1.0), Vector2(l + 0.04, 2.1), Vector2(l - 0.12, 3.0), Vector2(l - 0.5, 3.15), Vector2(l - 0.72, 3.7), Vector2(l - 1.3, 3.65), Vector2(l - 1.45, 4.35), Vector2(l - 2.1, 4.5), Vector2(l - 2.3, 5.3), Vector2(l - 3.0, 5.25), Vector2(l - 3.2, 6.1), Vector2(l - 3.7, 6.5), Vector2(0.8, 6.4), Vector2(0.1, 5.2)])
		var f := _face(Vector3(side * HW, 0, z), Vector3(side * (HW - l), 0, z))
		m.use("hull", Kit.shade(WALL2, 0.95))
		m.prism(o, -0.16, 0.16, 0.0, Color(0.38, 0.34, 0.3, 1.0))
		for e in 2: # plates, bolts and stiffeners on both faces
			if e == 1:
				m.push(Transform3D(Basis(Vector3.UP, PI), Vector3(l, 0, 0)))
			for k in 3:
				var u := 0.3 + k * 1.45
				var top := 2.7 if (k == 2) == (e == 0) else 4.2
				if u + 1.35 > l - 0.1:
					continue
				m.use("hull", Kit.shade(WALL, m.rf(0.8, 1.05)))
				m.box_mm(Vector3(u, 0.12, 0.14), Vector3(u + 1.38, 1.5, 0.2), 0.014)
				_rivets(Vector3(u + 0.06, 1.4, 0.2), Vector3(u + 1.3, 1.4, 0.2))
				m.use("hull", Kit.shade(WALL, m.rf(0.8, 1.05)))
				m.box_mm(Vector3(u, 1.53, 0.14), Vector3(u + 1.38, top, 0.2), 0.014)
				_rivets(Vector3(u + 0.06, top - 0.09, 0.2), Vector3(u + 1.3, top - 0.09, 0.2))
				_rivets(Vector3(u + 0.06, 1.63, 0.2), Vector3(u + 1.3, 1.63, 0.2))
			if e == 1:
				m.pop()
		m.use("beam", RIB) # the frame post at its free edge
		m.beam(Vector3(l - 0.02, 0, 0), Vector3(l - 0.08, 2.95, 0), 0.5, 0.16, 0.02)
		_stripes(l - 0.62, 0.5, l - 0.2, 2.3, 0.215, true)
		for e: Array in [[12, 11], [9, 8], [6, 5]]:
			var a: Vector2 = o[e[0]]
			var b: Vector2 = o[e[1]]
			_snow_on(PackedVector3Array([Vector3(a.x, a.y, 0), Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, 0), Vector3(b.x, b.y, 0)]), 0.2, 0.14)
			_icicles(Vector3(a.x, a.y - 0.02, 0.2), Vector3(b.x, b.y - 0.02, 0.2), 0.7)
		m.rebar_rod(Vector3(l - 0.5, 3.1, 0.05), Vector3(0.6, 0.6, 0.1), 0.9)
		m.rebar_rod(Vector3(l - 1.4, 4.3, -0.05), Vector3(0.5, 0.5, -0.2), 0.8)
		m.pop()
		var c := Vector3(side * (HW - l * 0.5), 0, z)
		_solid(c + Vector3(0, 2.2, 0), Vector3(l, 4.4, 0.5), 0.0, 0.0)
		for k in 4:
			obstacles.append([Vector3(side * (HW - 0.5 - k * (l - 0.9) / 3.0), 0, z), 0.75])

# ---------------------------------------------------------------- wreckage and cargo

func _dressing() -> void:
	m.area("props")
	# near end, left: drum and green crate in a drift
	_drum(wz(285), wx(765) - 1.4, false)
	_army_crate(Vector3(-9.1, 0, 8.4), 0.35, 1.5)
	_drum(6.6, -11.3, true)
	_cardboard(Vector3(-11.0, 0, 3.4), 0.7, 1.15)
	# near end, right: wrecked cabinet, gas can, olive chest
	_gas_can(Vector3(9.4, 0, 10.4), 0.6)
	_broken_box(Vector3(10.9, 0, 9.6), -0.4)
	_chest(Vector3(10.6, 0, 3.2), PI * 0.5 + 0.12)
	_cardboard(Vector3(10.6, 0, 14.4), -0.35, 1.5)
	# middle
	_army_crate(Vector3(-11.1, 0, -30.8), 0.2, 1.25)
	_cardboard(Vector3(-9.2, 0, -32.4), 0.5, 1.2)
	_bench(Vector3(-8.6, 0, wz(1130)), 1.2)
	_sandbags(Vector3(-12.0, 0, -44.6), PI * 0.5, 5.2, 3)
	_sandbags(Vector3(12.0, 0, -42.4), -PI * 0.5, 4.2, 2)
	_sandbags(Vector3(10.2, 0, -46.2), 0.35, 3.1, 3)
	_drum(-48.4, 9.6, false)
	_drum(-34.4, 11.3, false)
	_drum(-36.4, 10.3, true)
	# far end, left: green crate behind the half wall, drum, rust crate
	_army_crate(Vector3(-9.9, 0, -54.6), -0.15, 1.5)
	_drum(-62.4, -10.2, false)
	_metal_crate(Vector3(-11.0, 0, -65.4), 0.2, 1.35)
	_planks(Vector3(-11.6, 0, -67.6))
	# far end, right: wooden crates, chair frame, rubble
	_wood_crate(Vector3(10.2, 0, -55.0), 0.25, 1.5)
	_wood_crate(Vector3(11.2, 0, -57.0), -0.1, 1.05)
	_chair(Vector3(7.6, 0, -62.4), 2.2)
	_drum(-69.4, 11.0, false)
	_drum(-67.6, 9.9, true)
	p.rubble(Vector3(10.6, 0, -63.6), 1.0, 1.3, 0.5, 10)
	obstacles.append([Vector3(10.6, 0, -63.6), 1.0])
	# the hose on the floor by the entrance, and loose cable
	m.use("rubber", Color(0.1, 0.11, 0.12))
	m.push_abs(Transform3D.IDENTITY)
	var h := PackedVector3Array()
	for q: Array in [[310, 860], [322, 890], [338, 925], [365, 945], [410, 948], [445, 930], [466, 890], [474, 840], [478, 790], [470, 740]]:
		h.append(Vector3(wx(q[1]), 0.09, wz(q[0])))
	var fine := PackedVector3Array()
	for k in h.size() - 1:
		for j in 4:
			fine.append(h[k].cubic_interpolate(h[k + 1], h[maxi(k - 1, 0)], h[mini(k + 2, h.size() - 1)], j / 4.0))
	fine.append(h[h.size() - 1])
	m.tube(fine, 0.085, 0.085, 9)
	m.use("beam", PIPE_R)
	for k in range(0, fine.size(), 6):
		var d := (fine[mini(k + 1, fine.size() - 1)] - fine[maxi(k - 1, 0)]).normalized()
		m.tube(PackedVector3Array([fine[k] - d * 0.08, fine[k] + d * 0.08]), 0.105, 0.105, 9)
	for q: Array in [[Vector3(6.4, 0.03, -33.0), Vector3(11.8, 0.03, -38.0)], [Vector3(3.2, 0.03, -29.4), Vector3(8.6, 0.03, -31.0)], [Vector3(-12.2, 0.03, -57.0), Vector3(-6.8, 0.03, -60.4)], [Vector3(5.0, 0.03, -70.4), Vector3(9.6, 0.03, -66.0)]]:
		m.use("rubber", Color(0.05, 0.05, 0.055))
		var a: Vector3 = q[0]
		var b: Vector3 = q[1]
		var s := (b - a).cross(Vector3.UP).normalized()
		var pts := PackedVector3Array()
		for k in 15:
			pts.append(a.lerp(b, k / 14.0) + s * sin(k * 0.9) * 0.45)
		m.tube(pts, 0.04, 0.04, 6, false)
		_frayed(a, (a - b).normalized())
	m.pop()
	# boards, stones, torn cloth and paper
	for q: Array in [[2.6, 9.6, 0.4], [-3.0, -32.4, 1.1], [4.6, -47.2, 2.2], [-4.4, -57.8, 0.2], [3.4, -64.8, 1.6], [-2.6, 0.8, 2.6]]:
		var d := Vector3(cos(q[2]), 0, sin(q[2]))
		p.plank(Vector3(q[0], 0.05, q[1]) - d * m.rf(0.6, 1.0), Vector3(q[0], 0.06, q[1]) + d * m.rf(0.6, 1.0), m.rf(0.16, 0.3))
	p.scatter(Vector3(0, 0, 6.0), 10.0, 10.0, 34, 0.05, 0.3)
	p.scatter(Vector3(0, 0, -50.0), 10.5, 20.0, 70, 0.05, 0.34)
	p.papers(Vector3(2.0, 0.01, -52.0), 7.0, 12)
	for q: Array in [[-10.2, -33.6], [10.9, -50.0], [11.4, 6.6], [-11.2, 12.8], [8.8, -70.6]]:
		m.use("concrete", Color(0.7, 0.68, 0.64))
		m.rock(Vector3(q[0], 0.22, q[1]), Vector3(m.rf(0.8, 1.2), m.rf(0.5, 0.7), m.rf(0.7, 1.0)))
	# machine parts on the walls: valves and gauges
	for q: Array in [[-1.0, 16.2], [1.0, -35.1], [-1.0, -48.1], [1.0, -65.2], [1.0, 6.5]]:
		_side(q[0], q[1] + 0.5, q[1] - 0.5)
		m.use("prop", Color(0.62, 0.18, 0.11, 0.7))
		m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.5, 2.1, 0.34)))
		var ring := PackedVector3Array()
		for k in 17:
			ring.append(Vector3(cos(TAU * k / 16.0) * 0.24, 0, sin(TAU * k / 16.0) * 0.24))
		m.tube(ring, 0.03, 0.03, 7, false)
		m.beam(Vector3(-0.24, 0, 0), Vector3(0.24, 0, 0), 0.035, 0.035)
		m.beam(Vector3(0, 0, -0.24), Vector3(0, 0, 0.24), 0.035, 0.035)
		m.pop()
		m.use("beam", PIPE_R)
		m.tube(PackedVector3Array([Vector3(0.5, 0.6, 0.16), Vector3(0.5, YH, 0.16)]), 0.08, 0.08, 9, false)
		m.tube(PackedVector3Array([Vector3(0.5, 2.1, 0.12), Vector3(0.5, 2.1, 0.34)]), 0.05, 0.05, 7)
		m.pop()

func _cap(c: Vector3, rx: float, rz: float, h: float) -> void:
	_heap(c, rx, rz, h)

func _drum(z: float, x: float, lying: bool) -> void:
	m.at(Vector3(x, 0, z), m.rf(-0.5, 0.5), 0, 0, 1.45)
	p.barrel(Kit.shade(Color(0.66, 0.30, 0.17), m.rf(0.85, 1.1)), lying, m.rf(0.0, 0.025))
	m.pop()
	m.push_abs(Transform3D.IDENTITY)
	if lying:
		_cap(Vector3(x, 0.8, z), 0.5, 0.2, 0.08)
		_solid(Vector3(x, 0.42, z), Vector3(1.3, 0.84, 0.9), 0.0, 0.75)
	else:
		_cap(Vector3(x - 0.05, 1.2, z), 0.36, 0.36, 0.14)
		_solid(Vector3(x, 0.64, z), Vector3(0.8, 1.28, 0.8), 0.0, 0.5)
	_cap(Vector3(x + 0.3, 0, z + 0.45), 0.7, 0.6, 0.24)
	m.pop()

## Green army crate: boarded sides, X brace, rope handles, stencil.
func _army_crate(c: Vector3, yaw: float, s: float) -> void:
	m.at(c, yaw, 0, 0, s)
	m.use("prop", Kit.shade(GREEN, 0.6))
	m.box(Vector3(0, 0.42, 0), Vector3(1.0, 0.8, 0.8))
	for f in 4:
		var w := 1.08 if f % 2 == 0 else 0.88
		var d := 0.44 if f % 2 == 0 else 0.54
		m.at(Vector3.ZERO, f * PI * 0.5)
		for k in 4:
			m.use("prop", Kit.shade(GREEN, m.rf(0.85, 1.1)))
			m.box(Vector3(0, 0.12 + k * 0.2, d - 0.03), Vector3(w - 0.02, 0.188, 0.035), 0.007)
		m.use("prop", Kit.shade(GREEN, 0.8))
		for e: float in [-1.0, 1.0]:
			m.box(Vector3(e * (w * 0.5 - 0.055), 0.42, d + 0.005), Vector3(0.1, 0.84, 0.04), 0.008)
		if f % 2 == 0:
			m.beam(Vector3(-w * 0.4, 0.07, d + 0.004), Vector3(w * 0.4, 0.78, d + 0.004), 0.03, 0.09, 0.006)
			m.beam(Vector3(w * 0.4, 0.07, d + 0.004), Vector3(-w * 0.4, 0.78, d + 0.004), 0.028, 0.09, 0.006)
		m.pop()
	m.use("prop", Kit.shade(GREEN, 1.05))
	m.box(Vector3(0, 0.87, 0), Vector3(1.16, 0.08, 0.96), 0.015)
	m.use("rustmetal", BEAM)
	for e: float in [-0.32, 0.32]:
		m.box(Vector3(e, 0.8, 0.49), Vector3(0.1, 0.22, 0.03), 0.008)
	m.pop()
	m.push_abs(Transform3D(Basis(Vector3.UP, yaw), c))
	_cap(Vector3(-0.1 * s, 0.9 * s, 0), 0.5 * s, 0.42 * s, 0.17)
	_icicles(Vector3(-0.5 * s, 0.84 * s, 0.49 * s), Vector3(0.4 * s, 0.84 * s, 0.49 * s), 0.35)
	m.pop()
	_solid(c + Vector3(0, 0.46 * s, 0), Vector3(1.16, 0.92, 0.98) * s, yaw)

## Olive ammunition chest with ribs, clasps and handles.
func _chest(c: Vector3, yaw: float) -> void:
	var s := 1.35
	m.at(c, yaw, 0, 0, s)
	var g := Color(0.48, 0.46, 0.25, 0.45)
	m.use("prop", g)
	m.box(Vector3(0, 0.32, 0), Vector3(1.5, 0.6, 0.72), 0.04)
	m.use("prop", Kit.shade(g, 1.08))
	m.box(Vector3(0, 0.68, 0), Vector3(1.56, 0.16, 0.78), 0.04)
	m.use("prop", Kit.shade(g, 0.75))
	for k in 5:
		m.box(Vector3(-0.6 + 0.3 * k, 0.32, 0.0), Vector3(0.07, 0.56, 0.78), 0.015)
	m.use("rustmetal", BEAM)
	for e: float in [-0.45, 0.45]:
		m.box(Vector3(e, 0.6, 0.4), Vector3(0.14, 0.2, 0.04), 0.01)
	for e: float in [-1.0, 1.0]:
		m.tube(PackedVector3Array([Vector3(e * 0.76, 0.42, -0.14), Vector3(e * 0.86, 0.4, -0.12), Vector3(e * 0.86, 0.4, 0.12), Vector3(e * 0.76, 0.42, 0.14)]), 0.02, 0.02, 6)
	m.pop()
	m.push_abs(Transform3D(Basis(Vector3.UP, yaw), c))
	_cap(Vector3(0.2, 0.76 * s, 0), 0.7, 0.42, 0.13)
	m.pop()
	_solid(c + Vector3(0, 0.5, 0), Vector3(2.1, 1.0, 1.05), yaw)

## Sagging open cardboard box with scrap in it.
func _cardboard(c: Vector3, yaw: float, s: float) -> void:
	m.at(c, yaw, 0, 0, s)
	var col := Color(0.62, 0.50, 0.33)
	for f in 4:
		var w := 0.9 if f % 2 == 0 else 0.7
		var d := 0.35 if f % 2 == 0 else 0.45
		m.at(Vector3.ZERO, f * PI * 0.5)
		m.use("cloth", Kit.shade(col, m.rf(0.8, 1.0)))
		m.push(Transform3D(Basis(Vector3.RIGHT, 0.08), Vector3(0, 0, d)))
		m.torn(-w * 0.5, 0.0, w * 0.5, 0.56, -0.012, 0.012, false, false, false, true, 0.12)
		m.use("cloth", Kit.shade(col, m.rf(0.85, 1.1)))
		m.push(Transform3D(Basis(Vector3.RIGHT, m.rf(0.9, 2.2)), Vector3(0, 0.52, 0)))
		m.torn(-w * 0.48, 0.0, w * 0.48, 0.3, -0.01, 0.01, true, true, false, true, 0.07)
		m.pop()
		m.pop()
		m.pop()
	m.use("cloth", Kit.shade(col, 0.4))
	m.box(Vector3(0, 0.16, 0), Vector3(0.84, 0.3, 0.64))
	for k in 9:
		m.use("rustmetal" if k % 2 == 0 else "concrete", Color(0.5, 0.42, 0.34, 0.9))
		m.rock(Vector3(m.rf(-0.3, 0.3), 0.36, m.rf(-0.22, 0.22)), Vector3(0.26, 0.2, 0.24))
	m.pop()
	m.push_abs(Transform3D(Basis(Vector3.UP, yaw), c))
	_cap(Vector3(0.1, 0.4 * s, 0.05), 0.3 * s, 0.24 * s, 0.1)
	m.pop()
	_solid(c + Vector3(0, 0.3 * s, 0), Vector3(1.0, 0.6, 0.8) * s, yaw)

func _wood_crate(c: Vector3, yaw: float, s: float) -> void:
	m.at(c, yaw)
	p.crate(s)
	_cap(Vector3(0, s + 0.01, 0), s * 0.42, s * 0.42, 0.15)
	m.pop()
	_solid(c + Vector3(0, s * 0.5, 0), Vector3.ONE * (s + 0.06), yaw)

func _metal_crate(c: Vector3, yaw: float, s: float) -> void:
	m.at(c, yaw)
	m.use("prop", Color(0.56, 0.30, 0.2, 1.0))
	m.box(Vector3(0, s * 0.5, 0), Vector3.ONE * (s - 0.06), 0.02)
	m.use("rustmetal", BEAM)
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			m.box(Vector3(x * s, s * 0.5, z * s), Vector3(0.13, s, 0.13), 0.02)
		for y: float in [0.06, s - 0.06]:
			m.box(Vector3(x * s, y, 0), Vector3(0.12, 0.12, s), 0.02)
			m.box(Vector3(0, y, x * s), Vector3(s, 0.12, 0.12), 0.02)
	_cap(Vector3(0, s, 0), s * 0.44, s * 0.4, 0.16)
	_icicles(Vector3(-s * 0.5, s - 0.1, s * 0.56), Vector3(s * 0.5, s - 0.1, s * 0.56), 0.5)
	m.pop()
	_solid(c + Vector3(0, s * 0.5, 0), Vector3.ONE * (s + 0.1), yaw)

func _gas_can(c: Vector3, yaw: float) -> void:
	m.at(c, yaw, 0, 0.14, 1.5)
	m.use("prop", Color(0.45, 0.43, 0.36, 0.95))
	m.box(Vector3(0, 0.42, 0), Vector3(0.82, 0.8, 0.42), 0.07)
	m.use("prop", Color(0.36, 0.34, 0.29, 1.0))
	for e: float in [-1.0, 1.0]:
		m.beam(Vector3(-0.32, 0.12, e * 0.215), Vector3(0.32, 0.72, e * 0.215), 0.02, 0.06)
		m.beam(Vector3(0.32, 0.12, e * 0.215), Vector3(-0.32, 0.72, e * 0.215), 0.02, 0.06)
	m.use("rustmetal", BEAM)
	m.cyl(Vector3(0.22, 0.8, 0), 0.07, 0.12, 10)
	m.tube(PackedVector3Array([Vector3(-0.3, 0.8, 0), Vector3(-0.26, 0.93, 0), Vector3(0.02, 0.93, 0), Vector3(0.06, 0.8, 0)]), 0.025, 0.025, 6)
	_cap(Vector3(-0.06, 0.81, 0), 0.3, 0.16, 0.07)
	m.pop()
	_solid(c + Vector3(0, 0.6, 0), Vector3(1.3, 1.2, 0.8), yaw)

func _broken_box(c: Vector3, yaw: float) -> void:
	m.at(c, yaw)
	m.use("prop", Color(0.46, 0.45, 0.38, 0.9))
	m.box_mm(Vector3(-0.7, 0, -0.5), Vector3(0.7, 0.07, 0.5), 0.01)
	for q: Array in [[Vector3(0, 0, -0.5), 0.0], [Vector3(-0.7, 0, 0), PI * 0.5], [Vector3(0.75, 0, 0), -PI * 0.5 + 0.2]]:
		m.at(q[0], q[1], m.rf(-0.25, 0.1))
		m.use("prop", Kit.shade(Color(0.48, 0.47, 0.38, 0.9), m.rf(0.8, 1.1)))
		m.torn(-0.6, 0, 0.6, 0.95, -0.03, 0.03, false, true, false, true, 0.3)
		m.pop()
	m.use("beam", BEAM)
	m.beam(Vector3(-0.5, 0.2, 0.3), Vector3(0.35, 1.25, -0.2), 0.1, 0.08)
	m.beam(Vector3(0.5, 0.1, 0.4), Vector3(-0.2, 0.95, -0.3), 0.08, 0.08)
	_cap(Vector3(0, 0.1, 0), 0.5, 0.36, 0.3)
	m.pop()
	_solid(c + Vector3(0, 0.45, 0), Vector3(1.5, 0.9, 1.1), yaw)

## Long steel bench torn off its feet, tipped on its side.
func _bench(c: Vector3, yaw: float) -> void:
	m.at(c, yaw, 0, 0)
	m.push(Transform3D(Basis(Vector3.FORWARD, 1.15), Vector3(0, 0.12, 0)))
	m.use("prop", Color(0.44, 0.42, 0.37, 0.9))
	m.box(Vector3(0, 0.0, 0), Vector3(0.1, 0.14, 4.4), 0.02)
	m.box(Vector3(-0.95, 0.0, 0), Vector3(0.1, 0.14, 4.4), 0.02)
	for k in 9:
		m.use("prop", Kit.shade(Color(0.46, 0.42, 0.34, 0.9), m.rf(0.75, 1.1)))
		m.box(Vector3(-0.475, 0.05, -2.0 + 0.5 * k), Vector3(0.86, 0.05, 0.46), 0.012)
	m.use("beam", BEAM)
	for z: float in [-1.8, 0.1, 1.8]:
		m.beam(Vector3(-0.05, 0, z), Vector3(-0.05, -0.7, z + m.rf(-0.1, 0.1)), 0.09, 0.09, 0.01)
		m.beam(Vector3(-0.9, 0, z), Vector3(-0.9, -0.62, z + m.rf(-0.1, 0.1)), 0.09, 0.09, 0.01)
		m.beam(Vector3(-0.05, -0.35, z), Vector3(-0.9, -0.35, z), 0.06, 0.06)
	m.pop()
	_snow_on(PackedVector3Array([Vector3(-0.42, 1.0, -2.1), Vector3(-0.42, 1.0, 0), Vector3(-0.42, 1.0, 2.1)]), 0.16, 0.15)
	_icicles(Vector3(-0.3, 0.92, -2.0), Vector3(-0.3, 0.92, 2.0), 0.5)
	_heap(Vector3(0.4, 0, 0.6), 0.9, 1.8, 0.36)
	m.pop()
	_solid(c + Vector3(0, 0.5, 0) + Basis(Vector3.UP, yaw) * Vector3(-0.2, 0, 0), Vector3(0.9, 1.0, 4.4), yaw, 0.0)
	for k in 4:
		obstacles.append([c + Basis(Vector3.UP, yaw) * Vector3(-0.1, 0, -1.65 + 1.1 * k), 0.75])

## One filled sandbag: a slumped pillow with a tied neck, lying along X.
func _sandbag(c: Vector3, yaw: float, roll: float, l: float) -> void:
	m.use("cloth", Kit.shade(Color(1.0, 0.84, 0.57), m.rf(0.82, 1.08)))
	m.at(c, yaw, 0.0, roll)
	var ph := m.rf(0, 60)
	var pts := PackedVector3Array()
	for i in 13:
		var t := i / 12.0 * 2.0 - 1.0
		var f := pow(maxf(1.0 - pow(absf(t), 3.2), 0.0), 0.5)
		for k in 15:
			var a := TAU * float(k % 14) / 14.0
			var cx := cos(a)
			var sy := sin(a)
			var r := 1.0 + 0.16 * _noise.get_noise_2d(t * 9.0 + ph, cx * 6.0 + sy * 3.0)
			var y := signf(sy) * pow(absf(sy), 0.75) * 0.17 * f * r
			pts.append(Vector3(t * l * 0.5, 0.17 + (y if y > 0.0 else y * 0.95) - 0.03 * (1.0 - t * t), signf(cx) * pow(absf(cx), 0.8) * 0.3 * f * r))
	m.patch(pts, 12, 14)
	m.use("cloth", Color(0.4, 0.33, 0.22))
	m.tube(PackedVector3Array([Vector3(l * 0.5 - 0.03, 0.17, 0), Vector3(l * 0.5 + 0.05, 0.16, 0.02), Vector3(l * 0.5 + 0.14, 0.12, 0.05)]), 0.045, 0.07, 7)
	m.use("cloth", Color(0.34, 0.28, 0.19)) # seam
	m.tube(PackedVector3Array([Vector3(-l * 0.4, 0.31, 0.02), Vector3(0, 0.325, 0.03), Vector3(l * 0.4, 0.31, 0.02)]), 0.01, 0.01, 4, false)
	m.pop()

## Stacked sandbags, two deep at the bottom, some fallen off, snow on the top course.
func _sandbags(c: Vector3, yaw: float, length: float, rows: int) -> void:
	var bag := 1.02
	m.at(c, yaw)
	for r in rows:
		for depth in (2 if r < rows - 1 else 1):
			var n := int(length / bag) - (r % 2)
			for k in n:
				if r == rows - 1 and k == n - 1 and rows > 2:
					continue
				var x := (k - (n - 1) * 0.5) * bag + m.rf(-0.05, 0.05)
				_sandbag(Vector3(x, r * 0.29 - 0.02, depth * 0.58 + (0.2 if r == rows - 1 else 0.0) + m.rf(-0.05, 0.05)), m.rf(-0.1, 0.1) + (PI if m.chance(0.5) else 0.0), m.rf(-0.05, 0.05), bag * 1.06)
				if r >= rows - 2 and m.chance(0.7):
					var sy := r * 0.29 + 0.27
					var sz := depth * 0.58 + (0.2 if r == rows - 1 else 0.0)
					_snow_on(PackedVector3Array([Vector3(x - 0.42, sy - 0.04, sz), Vector3(x, sy, sz + 0.03), Vector3(x + 0.42, sy - 0.04, sz)]), 0.21, 0.11)
	_sandbag(Vector3(length * 0.28, 0.0, 1.35), 0.7, 0.0, bag)
	_heap(Vector3(0, 0, 0.9), length * 0.45, 0.8, 0.2)
	m.pop()
	var top := rows * 0.29
	_solid(c + Vector3(0, top * 0.5, 0) + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.3), Vector3(length, top, 1.1), yaw, 0.0)
	for k in maxi(int(length / 1.1), 2):
		obstacles.append([c + Basis(Vector3.UP, yaw) * Vector3(lerpf(-length * 0.5 + 0.5, length * 0.5 - 0.5, float(k) / maxi(int(length / 1.1) - 1, 1)), 0, 0.3), 0.8])

func _chair(c: Vector3, yaw: float) -> void:
	m.at(c, yaw, 0.0, 0.0, 1.5)
	m.push(Transform3D(Basis(Vector3.RIGHT, -1.25), Vector3(0, 0.28, 0)))
	m.use("beam", BEAM)
	for x: float in [-0.28, 0.28]:
		m.tube(PackedVector3Array([Vector3(x, -0.5, 0.3), Vector3(x, 0, 0.28), Vector3(x, 0.02, -0.22), Vector3(x, 0.4, -0.3), Vector3(x * 0.95, 0.62, -0.34)]), 0.025, 0.025, 7)
		m.tube(PackedVector3Array([Vector3(x, 0, -0.2), Vector3(x, -0.46, -0.34)]), 0.025, 0.025, 7)
	m.tube(PackedVector3Array([Vector3(-0.27, 0.62, -0.34), Vector3(0.27, 0.62, -0.34)]), 0.025, 0.025, 7)
	m.tube(PackedVector3Array([Vector3(-0.28, -0.3, 0.29), Vector3(0.28, -0.3, 0.29)]), 0.02, 0.02, 7)
	m.use("cloth", Color(0.36, 0.3, 0.24))
	m.torn(-0.27, 0.22, 0.27, 0.56, -0.34, -0.3, false, true, true, false, 0.12)
	m.pop()
	m.pop()
	m.push_abs(Transform3D.IDENTITY)
	_heap(c + Vector3(0.4, 0, 0.2), 1.0, 0.8, 0.3)
	m.pop()
	obstacles.append([c, 0.6])

## Boards leaning in the corner by the EXIT, as in the street-level picture.
func _planks(c: Vector3) -> void:
	for k in 5:
		m.use("wood", Kit.shade(Color(0.62, 0.66, 0.5) if k % 2 == 0 else Color(0.8, 0.68, 0.5), m.rf(0.7, 1.0)))
		m.beam(c + Vector3(1.1 + m.rf(-0.1, 0.2), 0, -0.5 + k * 0.28), c + Vector3(-0.95, m.rf(2.3, 3.0), -0.6 + k * 0.3 + m.rf(-0.1, 0.1)), 0.26, 0.05, 0.01)
	_heap(c + Vector3(0.6, 0, 0), 1.1, 1.2, 0.36)
	obstacles.append([c + Vector3(0.3, 0, 0), 0.9])

# ---------------------------------------------------------------- snow on the floor

func snow_h(x: float, z: float) -> float:
	var n := _noise.get_noise_2d(x * 2.2, z * 2.2)
	var h := -0.165 + n * 0.2
	for e in 2: # blown up against the side walls
		var d := (x + HW) if e == 0 else (HW - x)
		h += 0.5 * exp(-d / 1.15) * clampf(0.75 + 1.1 * _noise.get_noise_2d(z * 0.9, 40.0 + e * 30.0), 0.1, 1.4)
	for q: Array in DRIFTS:
		var u: float = (z - wz(q[0])) / (q[2] * 0.0569)
		var v: float = (x - wx(q[1])) / (q[3] * 0.0433)
		var r: float = u * u + v * v
		if r < 5.0:
			h += q[4] * exp(-r * 0.9) * (0.9 + n * 0.8)
	for q: float in [END_A, END_B]:
		h += 0.3 * exp(-absf(z - q) / 1.2) * clampf(absf(x) / 6.0 - 0.45, 0.0, 1.0)
	for q: Array in HOLES:
		h -= 0.6 * smoothstep(1.5, 0.7, absf(z - q[1])) * smoothstep(2.3, 1.7, absf(x - q[0]))
	var s := floor_span(z)
	var off := maxf(s.x + 0.15 - x, x - s.y + 0.15)
	if off > 0.0 and z < GAP_A + 1.0 and z > GAP_B - 1.0:
		h -= off * 1.5 + 0.1
	return minf(h, 0.62)

func _snow_floor() -> void:
	m.area("snow")
	m.use("snow")
	m.push_abs(Transform3D.IDENTITY)
	var st := 0.26
	var nx := int(26.2 / st)
	var nz := int((END_A - END_B) / st)
	var hs := PackedFloat32Array()
	hs.resize((nx + 1) * (nz + 1))
	for j in nz + 1:
		for i in nx + 1:
			hs[j * (nx + 1) + i] = snow_h(-13.1 + i * st, END_A - j * st)
	var sf: Kit.Surf = m._s
	var ids := {}
	for j in nz:
		for i in nx:
			var k := j * (nx + 1) + i
			var c := [k, k + 1, k + nx + 2, k + nx + 1]
			if maxf(maxf(hs[c[0]], hs[c[1]]), maxf(hs[c[2]], hs[c[3]])) < 0.0:
				continue
			for q: int in c:
				if ids.has(q):
					continue
				ids[q] = sf.v.size()
				var qi := q % (nx + 1)
				var qj := q / (nx + 1)
				var hx0 := hs[q - 1] if qi > 0 else hs[q]
				var hx1 := hs[q + 1] if qi < nx else hs[q]
				var hz0 := hs[q - nx - 1] if qj > 0 else hs[q]
				var hz1 := hs[q + nx + 1] if qj < nz else hs[q]
				sf.v.append(Vector3(-13.1 + qi * st, maxf(hs[q], -0.1), END_A - qj * st))
				sf.n.append(Vector3(hx0 - hx1, 2.0 * st, hz1 - hz0).normalized())
				sf.u.append(Vector2(qi, qj))
				sf.c.append(Color.WHITE)
			for t: Array in [[0, 2, 1], [0, 3, 2]]:
				for e: int in t:
					sf.i.append(ids[c[e]])
	m.pop()

# ---------------------------------------------------------------- lamp and colliders

## Caged strip lamp for the roof, hanging point at the origin.
func _lamp() -> void:
	for lit in 2:
		m.area("lamp_on" if lit == 1 else "lamp_off")
		m.push_abs(Transform3D.IDENTITY)
		m.use("hull", RIB)
		m.box(Vector3(0, -0.08, 0), Vector3(0.95, 0.16, 2.1), 0.04)
		m.box(Vector3(0, -0.18, 0), Vector3(0.78, 0.08, 1.9), 0.03)
		m.use("bulb" if lit == 1 else "deadbulb", Color.WHITE if lit == 1 else Color(0.35, 0.38, 0.38))
		m.box(Vector3(0, -0.28, 0), Vector3(0.5, 0.16, 1.6), 0.07)
		m.use("metal", Color(0.3, 0.24, 0.18))
		for k in 7:
			var z := -0.81 + 0.27 * k
			m.tube(PackedVector3Array([Vector3(-0.36, -0.2, z), Vector3(-0.33, -0.36, z), Vector3(-0.2, -0.43, z), Vector3(0.2, -0.43, z), Vector3(0.33, -0.36, z), Vector3(0.36, -0.2, z)]), 0.018, 0.018, 5, false)
		for x: float in [-0.33, 0.0, 0.33]:
			m.tube(PackedVector3Array([Vector3(x, -0.36 if x != 0.0 else -0.44, -0.9), Vector3(x, -0.36 if x != 0.0 else -0.44, 0.9)]), 0.018, 0.018, 5, false)
		_icicles(Vector3(-0.4, -0.18, -0.9), Vector3(-0.4, -0.18, 0.9), 0.4)
		_icicles(Vector3(0.4, -0.18, -0.9), Vector3(0.4, -0.18, 0.9), 0.5)
		m.pop()

func _solids() -> void:
	var mid := (END_A + END_B) * 0.5
	var l := END_A - END_B
	for q: Array in [[END_A + 0.5, -9.3, -13.7, 13.7], [-9.3, -26.3, -8.8, 10.8], [-26.3, END_B - 0.5, -13.7, 13.7]]: # floor: none where the deck is gone
		_solid(Vector3((q[2] + q[3]) * 0.5, -0.25, (q[0] + q[1]) * 0.5), Vector3(q[3] - q[2], 0.5, q[0] - q[1]), 0.0, 0.0)
	_solid(Vector3(0, TOP + 1.3, mid), Vector3(27.4, 0.4, l + 1.0), 0.0, 0.0)      # roof
	for s: float in [-1.0, 1.0]:
		for q: Array in [[END_A, GAP_A + 0.6], [GAP_B - 0.6, END_B]]:
			_solid(Vector3(s * (HW + 0.5), 4.5, (q[0] + q[1]) * 0.5), Vector3(1.0, 9.0, q[0] - q[1]), 0.0, 0.0)
