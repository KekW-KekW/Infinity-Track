extends RefCounted
## Builds the Cryo car (cryo_car_1) from the owner's top-down floorplan, drawn after the owner's perspective picture.
## Every spot below is read off the floorplan in its own pixels (2048 x 2048): wz() turns picture-right into world -Z (forward,
## towards the EXIT) and wx() turns picture-down into world +X. The car is stretched along its length (0.05 m per pixel) more than
## across it (0.0319 m per pixel) so the five bays stay roomy to fight in.
## Cross-section (from the perspective picture): straight walls to YW, a chamfer up to the ceiling at YC, an octagonal rib at every
## bay divider. Output: mesh areas in `m`, collision boxes / cylinders, tank slots, light spots, ice and snow zones, and the
## static obstacle list enemies walk round (keep_out()).

const Kit := preload("res://scripts/lost_city_meshes.gd")

const SZ := 0.05
const SX := 0.0319
const Z0 := 16.0            # entrance wall (picture x 280)
const HW := 9.0             # inner half width
const YW := 3.9             # top of the straight wall
const YC := 6.2             # ceiling
const CX := 6.0             # where the chamfer meets the ceiling
const PART_TIP := 5.8       # bay dividers reach this close to the middle line
const PART_T := 0.42        # divider thickness
const END_A := 280.0
const END_B := 1765.0
const DIVIDERS := [590.0, 880.0, 1160.0, 1480.0]
const VEST_HW := 3.2        # entrance airlock half width
const VEST_D := 7.0
const VEST_H := 3.6
const DOOR_HW := 1.45       # EXIT door opening half width
const DOOR_H := 3.6
const TANK_X := 7.6         # distance of a tank from the middle line
const TANK_R := 1.0         # tank collision radius

## Cryo tanks read off the floorplan: picture x, side (-1 = top of the picture, +1 = bottom), what is inside:
## "S" = a specimen that breaks out, "T" = cryo-ticks that break out, "D" = a frozen specimen that stays asleep.
## The car uses the first `cryo_tank_count` entries of tank_order(), live tanks first.
const TANKS := [
	[370.0, -1.0, "D"], [458.0, -1.0, "T"], [548.0, -1.0, "D"],
	[370.0, 1.0, "D"], [458.0, 1.0, "S"], [548.0, 1.0, "D"],
	[840.0, 1.0, "S"],
	[940.0, -1.0, "T"], [1025.0, -1.0, "D"], [1110.0, -1.0, "S"],
	[1545.0, -1.0, "S"], [1635.0, -1.0, "D"], [1725.0, -1.0, "T"],
	[1545.0, 1.0, "T"], [1635.0, 1.0, "D"], [1725.0, 1.0, "S"],
	[1000.0, 1.0, "D"], # spare slot (bay 3, by the generator); used only when cryo_tank_count is raised above 16
]
## Black ice: picture x, picture y, radius along the car (px), radius across (px).
const ICE := [[395.0, 905.0, 95.0, 55.0], [430.0, 1135.0, 105.0, 60.0], [690.0, 1005.0, 70.0, 75.0], [1005.0, 1025.0, 60.0, 50.0],
	[1262.0, 905.0, 70.0, 52.0], [1388.0, 1168.0, 78.0, 60.0], [1610.0, 1050.0, 55.0, 42.0], [825.0, 1150.0, 40.0, 40.0]]
## Snow drifts: picture x, picture y, radius along (m), radius across (m), height (m), deep (slows / chills Space Nomad).
const DRIFTS := [
	[292.0, 760.0, 2.0, 1.6, 0.7, false], [292.0, 1275.0, 2.2, 1.7, 0.8, false], [300.0, 900.0, 1.2, 0.9, 0.35, false],
	[1660.0, 1235.0, 3.0, 2.0, 0.9, true], [1735.0, 830.0, 2.2, 1.5, 0.8, false], [1200.0, 1160.0, 2.4, 1.6, 0.55, true],
	[1455.0, 880.0, 1.8, 1.3, 0.5, true], [760.0, 860.0, 1.8, 1.3, 0.45, true], [610.0, 1180.0, 1.4, 1.0, 0.4, false],
	[1085.0, 1185.0, 1.6, 1.2, 0.45, false], [985.0, 1265.0, 1.5, 1.0, 0.4, false], [1560.0, 985.0, 1.3, 0.9, 0.22, false],
	[1745.0, 1010.0, 1.2, 1.0, 0.35, false],
]
## Wall windows (z, side, shattered): bays 2 and 4 where no tanks stand.
const WINDOWS := [[-3.0, -1.0, true], [-10.4, -1.0, false], [-3.0, 1.0, false], [-31.4, -1.0, false], [-41.0, -1.0, false],
	[-31.4, 1.0, false], [-41.0, 1.0, true]]
## Ceiling docks of the cryo-drones (picture x, world x).
const DRONE_DOCKS := [[690.0, -2.4], [1060.0, 2.4], [1230.0, -2.4], [1420.0, 2.4], [470.0, 2.4], [1600.0, -2.4]]

var m: Kit
var solids: Array[Dictionary] = []      # {xf, size}
var cylinders: Array[Dictionary] = []   # {pos, r, h}
var tank_slots: Array[Dictionary] = []  # {xf, content, side, bay}
var lamps: Array[Vector3] = []          # ceiling spots
var strips: Array[Vector3] = []         # cyan strip lights
var heaters: Array[Dictionary] = []     # {pos, normal}
var floor_heaters: Array[Vector3] = []
var windows: Array[Dictionary] = []     # {pos, side, broken}
var ice_polys: Array[PackedVector2Array] = []
var drift_zones: Array[Vector3] = []    # x, z, radius
var drone_docks: Array[Vector3] = []
var bay_centres: Array[float] = []

## Obstacles for enemies: circles (x, z, r) and rects (x, z, size).
static var obs_circles: Array[Vector3] = []
static var obs_rects: Array[Rect2] = []

static func wx(py: float) -> float:
	return (py - 1017.5) * SX

static func wz(px: float) -> float:
	return Z0 - (px - 280.0) * SZ

static func z_exit() -> float:
	return wz(END_B)

## Index of the bay at world z (0..4).
static func bay_of(z: float) -> int:
	var b := 0
	for d: float in DIVIDERS:
		if z < wz(d):
			b += 1
	return b

## Live tanks first (in picture order), then the sleeping ones, then the spare.
static func tank_order() -> Array:
	var out := []
	for t: Array in TANKS.slice(0, 16):
		if t[2] != "D":
			out.append(t)
	for t: Array in TANKS.slice(0, 16):
		if t[2] == "D":
			out.append(t)
	out.append(TANKS[16])
	return out

## Moves an enemy at `p` (radius r) back onto the open floor: inside the hull, out of tanks, dividers and props.
static func keep_out(p: Vector3, r: float) -> Vector3:
	var q := p
	q.x = clampf(q.x, -HW + r + 0.1, HW - r - 0.1)
	q.z = clampf(q.z, z_exit() + r + 0.3, Z0 - r - 0.2)
	for c: Vector3 in obs_circles:
		var d := Vector2(q.x - c.x, q.z - c.y)
		var rr := c.z + r
		var l := d.length()
		if l < rr:
			if l < 0.001:
				d = Vector2(-signf(c.x) if c.x != 0.0 else 1.0, 0.0)
				l = 1.0
			q.x = c.x + d.x / l * rr
			q.z = c.y + d.y / l * rr
	for b: Rect2 in obs_rects:
		var g := b.grow(r)
		if g.has_point(Vector2(q.x, q.z)):
			var dl := q.x - g.position.x
			var dr := g.end.x - q.x
			var dt := q.z - g.position.y
			var db := g.end.y - q.z
			var mn := minf(minf(dl, dr), minf(dt, db))
			if mn == dl:
				q.x = g.position.x
			elif mn == dr:
				q.x = g.end.x
			elif mn == dt:
				q.z = g.position.y
			else:
				q.z = g.end.y
	return q

func build(tank_count: int) -> void:
	m = Kit.new(5309)
	obs_circles.clear()
	obs_rects.clear()
	var zs := [Z0]
	for d: float in DIVIDERS:
		zs.append(wz(d))
	zs.append(z_exit())
	for k in 5:
		bay_centres.append((zs[k] + zs[k + 1]) * 0.5)
	_floor()
	_walls()
	_upper()
	_ribs()
	_dividers()
	_entrance()
	_exit_end()
	_tanks(tank_count)
	_props()
	_heaters()
	_ice_patches()
	_drifts()
	_icicles()
	_cables()
	for q: Array in DRONE_DOCKS:
		drone_docks.append(Vector3(q[1], YC - 0.85, wz(q[0])))

# ---------------------------------------------------------------- helpers

func _solid(a: Vector3, b: Vector3) -> void:
	solids.append({"xf": Transform3D(Basis.IDENTITY, (a + b) * 0.5), "size": (b - a).abs()})

func _rect_obstacle(cx: float, cz: float, sx: float, sz: float) -> void:
	obs_rects.append(Rect2(cx - sx * 0.5, cz - sz * 0.5, sx, sz))

## Local frame: X along `x`, Y along `y`, Z = X x Y.
func _frame(o: Vector3, x: Vector3, y: Vector3) -> void:
	m.push_abs(Transform3D(Basis(x, y, x.cross(y)), o))

## Wall frame on side s: u = s * z along the wall, v = height, depth = into the room.
func _wall_frame(s: float) -> void:
	_frame(Vector3(s * HW, 0.0, 0.0), Vector3(0.0, 0.0, s), Vector3.UP)

func _chamfer_frame(s: float) -> float:
	var a := Vector3(s * HW, YW, 0.0)
	var b := Vector3(s * CX, YC, 0.0)
	_frame(a, Vector3(0.0, 0.0, s), (b - a).normalized())
	return a.distance_to(b)

func _rivet_row(a: Vector3, b: Vector3, step: float = 0.32, r: float = 0.026) -> void:
	var n := maxi(int(a.distance_to(b) / step), 1)
	for k in n:
		var c := a.lerp(b, (k + 0.5) / n)
		m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), c))
		m.lathe(PackedVector2Array([Vector2(r, -0.002), Vector2(r * 0.8, r * 0.5), Vector2(0.0, r * 0.75)]), 5)
		m.pop()

## Bolted plate in the current frame, face at z.
func _panel(u0: float, v0: float, u1: float, v1: float, z: float = 0.05, rivets: bool = true) -> void:
	m.box_mm(Vector3(u0 + 0.014, v0 + 0.014, -0.12), Vector3(u1 - 0.014, v1 - 0.014, z), 0.018)
	if rivets and u1 - u0 > 0.7 and v1 - v0 > 0.4:
		for v: float in [v0 + 0.08, v1 - 0.08]:
			_rivet_row(Vector3(u0 + 0.1, v, z), Vector3(u1 - 0.1, v, z))

## Diagonal hazard stripes on the floor over x0..x1, z0..z1 (stripes run across x).
func _floor_stripes(x0: float, x1: float, z0: float, z1: float) -> void:
	var w := 0.34
	var y := 0.018
	var z := minf(z0, z1)
	var ze := maxf(z0, z1)
	var k := 0
	var slant := 0.3
	while z < ze:
		var za := z
		var zb := minf(z + w, ze)
		m.use("stripe", Color(0.92, 0.72, 0.08) if k % 2 == 0 else Color(0.06, 0.06, 0.06))
		var a := Vector3(x0, y, za)
		var b := Vector3(x1, y, minf(za + slant, ze))
		var c := Vector3(x1, y, minf(zb + slant, ze))
		var d := Vector3(x0, y, zb)
		_quad_up(a, b, c, d)
		z += w
		k += 1
	m.use("stripe", Color(0.06, 0.06, 0.06))

## Both sides (thin parts seen from either way).
func _quad2(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	m.quad(a, b, c, d)
	m.quad(a, d, c, b)

func _quad_up(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	if (c - a).cross(d - b).y >= 0.0:
		m.quad(a, b, c, d)
	else:
		m.quad(a, d, c, b)

## Vertical hazard stripes on a face of the current frame (u0..u1, v0..v1, at depth z).
func _face_stripes(u0: float, v0: float, u1: float, v1: float, z: float) -> void:
	var w := 0.22
	var u := u0
	var k := 0
	while u < u1:
		var ua := u
		var ub := minf(u + w, u1)
		m.use("stripe", Color(0.92, 0.72, 0.08) if k % 2 == 0 else Color(0.05, 0.05, 0.05))
		m.quad(Vector3(ua, v0, z), Vector3(ub, v0, z), Vector3(minf(ub + 0.18, u1), v1, z), Vector3(minf(ua + 0.18, u1), v1, z))
		u += w
		k += 1

## Icicle hanging from `top`, length `l`.
func _icicle(top: Vector3, l: float, r: float) -> void:
	m.use("ice")
	m.push(Transform3D(Basis(Vector3.RIGHT, PI).rotated(Vector3.UP, m.rf(0.0, TAU)), top))
	var w := m.rf(-0.05, 0.05)
	m.lathe(PackedVector2Array([Vector2(r * 1.15, -0.03), Vector2(r, l * 0.12), Vector2(r * 0.62 + w * r, l * 0.45), Vector2(r * 0.28, l * 0.8), Vector2(0.0, l)]), 5)
	m.pop()

## A row of icicles under the line a-b, the longest towards the middle of the row.
func _icicle_row(a: Vector3, b: Vector3, per_m: float = 4.0, max_l: float = 0.7) -> void:
	var n := maxi(int(a.distance_to(b) * per_m), 1)
	for k in n:
		if m.chance(0.25):
			continue
		var t := (k + m.rf(0.1, 0.9)) / n
		var mid := 1.0 - absf(t - 0.5) * 1.3
		var l := m.rf(0.12, 1.0) * max_l * (0.45 + 0.55 * mid)
		if m.chance(0.12):
			l *= 1.7
		_icicle(a.lerp(b, t) + Vector3(m.rf(-0.03, 0.03), 0.0, m.rf(-0.03, 0.03)), l, clampf(l * 0.11, 0.018, 0.075))

## Frozen drip skirt (wavy ice band) under the line a-b, then icicles under it.
func _ice_skirt(a: Vector3, b: Vector3, out: Vector3, max_l: float = 0.7) -> void:
	m.use("ice")
	var n := maxi(int(a.distance_to(b) * 5.0), 2)
	var pts := PackedVector3Array()
	for i in n + 1:
		var t := float(i) / n
		var p := a.lerp(b, t)
		var drop := 0.05 + 0.1 * absf(sin(t * 23.0 + a.x)) + m.rf(0.0, 0.05)
		pts.append(p + out * 0.025)
		pts.append(p + out * 0.04 - Vector3(0.0, drop, 0.0))
	m.patch(pts, n, 1, Vector2.ONE, false)
	m.patch(pts, n, 1, Vector2.ONE, true)
	_icicle_row(a + out * 0.04 - Vector3(0, 0.05, 0), b + out * 0.04 - Vector3(0, 0.05, 0), 3.5, max_l)

# ---------------------------------------------------------------- floor

func _floor() -> void:
	m.area("floor")
	var ze := z_exit()
	# dark sub-floor showing in the seams, then the diamond plates
	m.use("dark", Color(0.05, 0.055, 0.06))
	m.box_mm(Vector3(-HW, -0.2, ze), Vector3(HW, -0.035, Z0))
	_solid(Vector3(-HW - 1.0, -0.6, ze - 6.0), Vector3(HW + 1.0, 0.0, Z0 + VEST_D + 1.0))
	var xs := [-HW, -6.1, -3.05, 0.0, 3.05, 6.1, HW]
	var z := Z0
	var row := 0
	while z > ze + 0.05:
		var z1 := maxf(z - 2.95, ze)
		for i in xs.size() - 1:
			var shade := m.rf(0.82, 1.06)
			m.use("tread", Color(0.66 * shade, 0.69 * shade, 0.72 * shade, m.rf(0.0, 0.6)))
			m.box_mm(Vector3(xs[i] + 0.035, -0.07, z1 + 0.035), Vector3(xs[i + 1] - 0.035, 0.0, z - 0.035), 0.012)
		z = z1
		row += 1
	# floor vents in bay 3 (the picture's two grilles), with a dark pit under the slots
	for s: float in [-1.0, 1.0]:
		var cz := wz(1010.0)
		var cx := s * 3.6
		m.use("dark", Color(0.02, 0.025, 0.03))
		m.box_mm(Vector3(cx - 0.8, -0.9, cz - 2.1), Vector3(cx + 0.8, -0.8, cz + 2.1))
		m.use("grate", Color(0.6, 0.62, 0.64))
		_quad_up(Vector3(cx - 0.72, 0.006, cz - 2.0), Vector3(cx + 0.72, 0.006, cz - 2.0), Vector3(cx + 0.72, 0.006, cz + 2.0), Vector3(cx - 0.72, 0.006, cz + 2.0))
		m.use("frame", Color(0.38, 0.4, 0.42))
		for e: Array in [[Vector3(cx - 0.82, -0.02, cz - 2.1), Vector3(cx + 0.82, 0.03, cz - 1.98)], [Vector3(cx - 0.82, -0.02, cz + 1.98), Vector3(cx + 0.82, 0.03, cz + 2.1)], [Vector3(cx - 0.82, -0.02, cz - 2.0), Vector3(cx - 0.72, 0.03, cz + 2.0)], [Vector3(cx + 0.72, -0.02, cz - 2.0), Vector3(cx + 0.82, 0.03, cz + 2.0)]]:
			m.box_mm(e[0], e[1], 0.01)
	# hazard bands either side of each divider, and across the airlock threshold
	for d: float in DIVIDERS:
		var dz := wz(d)
		for s: float in [-1.0, 1.0]:
			_floor_stripes(s * HW, s * (PART_TIP - 0.5), dz + PART_T * 0.5 + 0.05, dz + PART_T * 0.5 + 0.45)
			_floor_stripes(s * HW, s * (PART_TIP - 0.5), dz - PART_T * 0.5 - 0.45, dz - PART_T * 0.5 - 0.05)
	_floor_stripes(-VEST_HW + 0.1, VEST_HW - 0.1, Z0 + 0.3, Z0 + 0.8)
	_floor_stripes(-DOOR_HW - 0.6, DOOR_HW + 0.6, ze + 0.25, ze + 0.75)

# ---------------------------------------------------------------- walls

func _windows_on(s: float) -> Array:
	var out := []
	for w: Array in WINDOWS:
		if w[1] == s:
			out.append(w)
	return out

func _walls() -> void:
	m.area("hull")
	var ze := z_exit()
	for s: float in [-1.0, 1.0]:
		_solid(Vector3(minf(s * HW, s * (HW + 1.0)), -0.5, ze - 4.0), Vector3(maxf(s * HW, s * (HW + 1.0)), YC + 1.0, Z0 + 0.5))
		var wins := _windows_on(s)
		# modules of about 2.4 m between the bay dividers
		var cuts := [Z0]
		for d: float in DIVIDERS:
			cuts.append(wz(d))
		cuts.append(ze)
		_wall_frame(s)
		for k in cuts.size() - 1:
			var za: float = cuts[k]
			var zb: float = cuts[k + 1]
			var n := maxi(int(round((za - zb) / 2.4)), 1)
			for i in n:
				var z1 := lerpf(za, zb, float(i) / n)
				var z2 := lerpf(za, zb, float(i + 1) / n)
				var u0 := minf(s * z1, s * z2)
				var u1 := maxf(s * z1, s * z2)
				var win: Array = []
				for w: Array in wins:
					if absf(w[0] - (z1 + z2) * 0.5) < (za - zb) / n * 0.5:
						win = w
				m.use("hull", Color(0.27, 0.29, 0.31, 0.6))
				_panel(u0, 0.0, u1, 0.95, 0.08, false)            # kick plate
				if win.is_empty():
					m.use("hull", Color(0.5, 0.53, 0.56, 0.35))
					_panel(u0, 0.95, u1, 2.45)
					m.use("hull", Color(0.46, 0.49, 0.52, 0.45))
					_panel(u0, 2.45, u1, YW)
				else:
					_window_module(u0, u1, s, win)
				# backing behind the plates (closes the seams)
				m.use("dark", Color(0.06, 0.065, 0.07))
				if win.is_empty():
					m.quad(Vector3(u0, 0.0, -0.11), Vector3(u1, 0.0, -0.11), Vector3(u1, YW, -0.11), Vector3(u0, YW, -0.11))
		# hand-rail pipe along the wall at waist height, with brackets
		m.use("metal", Color(0.48, 0.5, 0.53))
		m.tube(PackedVector3Array([Vector3(minf(s * Z0, s * ze), 1.18, 0.24), Vector3(maxf(s * Z0, s * ze), 1.18, 0.24)]), 0.055, -1.0, 8, false)
		var u := minf(s * Z0, s * ze) + 1.0
		while u < maxf(s * Z0, s * ze):
			m.use("frame", Color(0.4, 0.42, 0.44))
			m.box(Vector3(u, 1.18, 0.12), Vector3(0.08, 0.1, 0.24), 0.01)
			u += 2.1
		m.pop()

## Window in a wall module: frosted (or shattered) glass in a deep frame, the icy void behind it.
func _window_module(u0: float, u1: float, s: float, w: Array) -> void:
	var a := (u0 + u1) * 0.5 - 1.05
	var b := (u0 + u1) * 0.5 + 1.05
	var v0 := 1.45
	var v1 := 3.35
	m.use("hull", Color(0.5, 0.53, 0.56, 0.35))
	_panel(u0, 0.95, u1, v0)
	_panel(u0, v1, u1, YW, 0.05, false)
	_panel(u0, v0, a, v1, 0.05, false)
	_panel(b, v0, u1, v1, 0.05, false)
	m.use("dark", Color(0.06, 0.065, 0.07))
	m.quad(Vector3(u0, 0.0, -0.11), Vector3(u1, 0.0, -0.11), Vector3(u1, v0, -0.11), Vector3(u0, v0, -0.11))
	m.quad(Vector3(u0, v1, -0.11), Vector3(u1, v1, -0.11), Vector3(u1, YW, -0.11), Vector3(u0, YW, -0.11))
	m.quad(Vector3(u0, v0, -0.11), Vector3(a, v0, -0.11), Vector3(a, v1, -0.11), Vector3(u0, v1, -0.11))
	m.quad(Vector3(b, v0, -0.11), Vector3(u1, v0, -0.11), Vector3(u1, v1, -0.11), Vector3(b, v1, -0.11))
	# rounded deep frame (reveal through the hull)
	m.use("frame", Color(0.36, 0.38, 0.41, 0.5))
	var r := 0.28
	var pts := PackedVector2Array()
	for c: Array in [[b - r, v0 + r, -PI * 0.5], [b - r, v1 - r, 0.0], [a + r, v1 - r, PI * 0.5], [a + r, v0 + r, PI]]:
		for k in 4:
			var ang: float = c[2] + PI * 0.5 * k / 3.0
			pts.append(Vector2(c[0] + cos(ang) * r, c[1] + sin(ang) * r))
	var n := pts.size()
	for k in n:
		var p := pts[k]
		var q := pts[(k + 1) % n]
		_quad2(Vector3(q.x, q.y, -0.45), Vector3(p.x, p.y, -0.45), Vector3(p.x, p.y, 0.09), Vector3(q.x, q.y, 0.09))
		var po := p + (p - Vector2((a + b) * 0.5, (v0 + v1) * 0.5)).normalized() * 0.16
		var qo := q + (q - Vector2((a + b) * 0.5, (v0 + v1) * 0.5)).normalized() * 0.16
		_quad2(Vector3(p.x, p.y, 0.09), Vector3(q.x, q.y, 0.09), Vector3(qo.x, qo.y, 0.09), Vector3(po.x, po.y, 0.09))
	_rivet_row(Vector3(a + 0.1, v1 + 0.08, 0.1), Vector3(b - 0.1, v1 + 0.08, 0.1), 0.25)
	_rivet_row(Vector3(a + 0.1, v0 - 0.08, 0.1), Vector3(b - 0.1, v0 - 0.08, 0.1), 0.25)
	# glass (vertex red = distance from the edge, for the frost ferns)
	var cu := (a + b) * 0.5
	var cv := (v0 + v1) * 0.5
	m.use("window", Color(0.0, 0.0, 0.0, 1.0))
	var broken: bool = w[2]
	var rim := PackedVector2Array()
	for k in n:
		rim.append(pts[k])
	if not broken:
		for k in n:
			var p := rim[k]
			var q := rim[(k + 1) % n]
			var ci := Color(0.45, 0, 0, 1)
			var co := Color(0, 0, 0, 1)
			m.quad_c(Vector3(cu, cv, -0.2), Vector3(cu, cv, -0.2), Vector3(q.x, q.y, -0.2), Vector3(p.x, p.y, -0.2), ci, ci, co, co, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	else:
		# jagged shards still in the frame, a hole torn through the middle
		for k in n:
			var p := rim[k]
			var q := rim[(k + 1) % n]
			var inner := Vector2(cu, cv)
			var t1 := m.rf(0.35, 0.78)
			var t2 := m.rf(0.35, 0.78)
			var pi := p.lerp(inner, t1 * 0.6)
			var qi := q.lerp(inner, t2 * 0.6)
			var tip := p.lerp(q, 0.5).lerp(inner, m.rf(0.2, 0.75))
			var co := Color(0.05, 0, 0, 1)
			var ci := Color(0.3, 0, 0, 1)
			m.quad_c(Vector3(tip.x, tip.y, -0.2), Vector3(qi.x, qi.y, -0.2), Vector3(q.x, q.y, -0.2), Vector3(p.x, p.y, -0.2), ci, ci, co, co, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			m.quad_c(Vector3(tip.x, tip.y, -0.2), Vector3(p.x, p.y, -0.2), Vector3(pi.x, pi.y, -0.2), Vector3(pi.x, pi.y, -0.2), ci, co, ci, ci, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	# icicles along the top of the frame, snow on the sill
	m.use("ice")
	m.pop()
	var mid := Vector3(s * HW, 0.0, s * cu)
	var o := Vector3(-s * 0.12, 0.0, 0.0)
	_wall_frame(s)
	m.pop()
	_icicle_row(Vector3(s * (HW - 0.12), v1 + 0.02, s * (a + 0.1)), Vector3(s * (HW - 0.12), v1 + 0.02, s * (b - 0.1)), 5.0, 0.55 if not broken else 0.9)
	_wall_frame(s)
	windows.append({"pos": mid + Vector3(0.0, cv, 0.0) + o, "side": s, "broken": broken})

# ---------------------------------------------------------------- chamfers, ceiling, pipes, strip lights

func _upper() -> void:
	m.area("hull")
	var ze := z_exit()
	_solid(Vector3(-HW - 1.0, YC, ze - 4.0), Vector3(HW + 1.0, YC + 1.0, Z0 + 0.5))
	for s: float in [-1.0, 1.0]:
		var cl := _chamfer_frame(s)
		var u0 := minf(s * Z0, s * ze)
		var u1 := maxf(s * Z0, s * ze)
		var u := u0
		while u < u1 - 0.01:
			var e := minf(u + 2.4, u1)
			m.use("hull", Color(0.46, 0.49, 0.52, 0.4))
			_panel(u, 0.0, e, cl * 0.36, 0.05, false)
			_panel(u, cl * 0.64, e, cl, 0.05, false)
			u = e
		m.use("dark", Color(0.06, 0.065, 0.07))
		m.quad(Vector3(u0, 0.0, -0.11), Vector3(u1, 0.0, -0.11), Vector3(u1, cl, -0.11), Vector3(u0, cl, -0.11))
		# strip light housing along the middle of the chamfer, lit between the ribs
		m.use("frame", Color(0.32, 0.34, 0.36))
		m.box_mm(Vector3(u0, cl * 0.36, -0.05), Vector3(u1, cl * 0.64, 0.12), 0.02)
		var cuts := [Z0]
		for d: float in DIVIDERS:
			cuts.append(wz(d))
		cuts.append(ze)
		var mid := Vector3(s * HW, YW, 0.0).lerp(Vector3(s * CX, YC, 0.0), 0.5)
		var nrm := Vector3(-s * 0.61, -0.79, 0.0)
		for k in cuts.size() - 1:
			var za: float = cuts[k] - 0.7
			var zb: float = cuts[k + 1] + 0.7
			m.area("glow")
			m.use("strip")
			m.box_mm(Vector3(minf(s * za, s * zb), cl * 0.44, 0.12), Vector3(maxf(s * za, s * zb), cl * 0.56, 0.17))
			m.area("hull")
			m.use("metal", Color(0.6, 0.62, 0.65))
			var zz := za - 0.6
			while zz > zb + 0.3:
				m.box(Vector3(s * zz, cl * 0.5, 0.175), Vector3(0.05, cl * 0.16, 0.03))
				zz -= 1.2
			for zl: float in [za - 1.6, zb + 1.6]:
				strips.append(Vector3(mid.x, mid.y, zl) + nrm * 0.55)
		m.pop()
	# ceiling plates and the big vents in the middle of each bay
	_frame(Vector3(0.0, YC, 0.0), Vector3.RIGHT, Vector3(0.0, 0.0, 1.0))
	var z := Z0
	while z > ze + 0.01:
		var z1 := maxf(z - 2.4, ze)
		m.use("hull", Color(0.42, 0.45, 0.48, 0.4))
		for xs: Array in [[-CX, -2.9], [-2.9, -1.1], [1.1, 2.9], [2.9, CX]]:
			_panel(xs[0], z1, xs[1], z, 0.04, false)
		var vent := false
		for bc in bay_centres:
			if absf((z + z1) * 0.5 - bc) < 2.0:
				vent = true
		m.use("hull", Color(0.36, 0.39, 0.42, 0.4))
		if not vent:
			_panel(-1.1, z1, 1.1, z, 0.04, false)
		z = z1
	m.use("dark", Color(0.05, 0.055, 0.06))
	m.quad(Vector3(-CX, ze, -0.11), Vector3(CX, ze, -0.11), Vector3(CX, Z0, -0.11), Vector3(-CX, Z0, -0.11))
	m.pop()
	for bc in bay_centres:
		# vent: frame, slats, dark plenum above
		m.use("frame", Color(0.34, 0.36, 0.38))
		m.box_mm(Vector3(-1.2, YC - 0.12, bc - 2.0), Vector3(1.2, YC - 0.02, bc + 2.0), 0.02)
		m.use("dark", Color(0.03, 0.035, 0.04))
		m.box_mm(Vector3(-1.0, YC + 0.3, bc - 1.8), Vector3(1.0, YC + 0.4, bc + 1.8))
		m.use("metal", Color(0.42, 0.44, 0.47))
		var zz := bc - 1.7
		while zz < bc + 1.75:
			m.push(Transform3D(Basis(Vector3.RIGHT, 0.6), Vector3(0.0, YC - 0.07, zz)))
			m.box(Vector3.ZERO, Vector3(2.0, 0.22, 0.03))
			m.pop()
			zz += 0.2
		lamps.append(Vector3(0.0, YC - 0.4, bc))
	# pipes along the ceiling, brackets at every 2.4 m, sagging cables between them
	var pipes := [[-3.6, 0.16, Color(0.45, 0.47, 0.5)], [-2.4, 0.11, Color(0.5, 0.36, 0.26)], [2.4, 0.11, Color(0.45, 0.47, 0.5)], [3.6, 0.16, Color(0.4, 0.43, 0.46)], [-4.4, 0.07, Color(0.55, 0.5, 0.3)], [4.4, 0.07, Color(0.5, 0.52, 0.55)]]
	for p: Array in pipes:
		m.use("metal", p[2])
		var y: float = YC - 0.28 - p[1]
		m.tube(PackedVector3Array([Vector3(p[0], y, ze), Vector3(p[0], y, Z0)]), p[1], -1.0, 10, false)
		var zb := Z0 - 1.2
		while zb > ze + 0.5:
			m.use("frame", Color(0.36, 0.38, 0.4))
			m.box(Vector3(p[0], y + p[1] * 0.5 + 0.08, zb), Vector3(p[1] * 2.6, 0.3, 0.09), 0.01)
			m.use("metal", Color(0.55, 0.57, 0.6))
			m.cyl(Vector3(p[0], y - p[1] * 1.12, zb - 0.06), p[1] * 1.16, 0.12, 10)
			zb -= 2.4
	var zc := Z0 - 3.0
	while zc > ze + 3.0:
		m.cable(Vector3(-2.4, YC - 0.4, zc), Vector3(-2.4, YC - 0.4, zc - 2.8), 0.32, 0.022)
		m.cable(Vector3(3.6, YC - 0.45, zc - 1.0), Vector3(2.4, YC - 0.42, zc - 3.6), 0.4, 0.02)
		zc -= 5.9

## Octagonal frames: at both ends and every divider (full), mid-bay (roof only, ending in brackets on the wall).
func _ribs() -> void:
	m.area("hull")
	var zs := [Z0 - 0.25, z_exit() + 0.25]
	for d: float in DIVIDERS:
		zs.append(wz(d))
	for bc in bay_centres:
		zs.append(bc)
	for k in zs.size():
		var z: float = zs[k]
		var full := k < 6
		m.use("frame", Color(0.42, 0.45, 0.48, 0.55))
		for s: float in [-1.0, 1.0]:
			var a := Vector3(s * (HW - 0.22), YW, z)
			var b := Vector3(s * (CX - 0.2), YC - 0.25, z)
			if full and k < 2:
				m.box_mm(Vector3(s * HW - (0.0 if s > 0 else 0.0) - s * 0.45, 0.0, z - 0.3), Vector3(s * HW, YW + 0.2, z + 0.3), 0.03)
			elif not full:
				m.box_mm(Vector3(minf(s * HW, s * (HW - 0.35)), YW - 0.7, z - 0.28), Vector3(maxf(s * HW, s * (HW - 0.35)), YW + 0.1, z + 0.28), 0.03)
			m.beam(a, b, 0.56, 0.42, 0.03)
			_rivet_row(a + Vector3(0, 0, 0.29), b + Vector3(0, 0, 0.29), 0.3)
			_rivet_row(a + Vector3(0, 0, -0.29), b + Vector3(0, 0, -0.29), 0.3)
			# ice skirt hanging off the chamfer frame
			_ice_skirt(a + Vector3(-s * 0.2, -0.22, 0.3), b + Vector3(-s * 0.15, -0.22, 0.3), Vector3(0, 0, 1), 0.5)
		m.use("frame", Color(0.42, 0.45, 0.48, 0.55))
		m.box_mm(Vector3(-CX + 0.05, YC - 0.45, z - 0.28), Vector3(CX - 0.05, YC, z + 0.28), 0.03)
		_ice_skirt(Vector3(-CX + 0.3, YC - 0.45, z + 0.29), Vector3(CX - 0.3, YC - 0.45, z + 0.29), Vector3(0, 0, 1), 0.85)
		_ice_skirt(Vector3(CX - 0.3, YC - 0.45, z - 0.29), Vector3(-CX + 0.3, YC - 0.45, z - 0.29), Vector3(0, 0, -1), 0.6)
		m.area("hull")

# ---------------------------------------------------------------- bay dividers (alcove walls with a post at the tip)

func _dividers() -> void:
	m.area("hull")
	for d: float in DIVIDERS:
		var z := wz(d)
		for s: float in [-1.0, 1.0]:
			var x0 := minf(s * HW, s * PART_TIP)
			var x1 := maxf(s * HW, s * PART_TIP)
			_solid(Vector3(x0, 0.0, z - PART_T * 0.5), Vector3(x1, YW, z + PART_T * 0.5))
			_rect_obstacle((x0 + x1) * 0.5, z, x1 - x0, PART_T)
			m.use("frame", Color(0.4, 0.43, 0.46, 0.5))
			m.box_mm(Vector3(x0, 0.0, z - PART_T * 0.5), Vector3(x1, YW, z + PART_T * 0.5), 0.03)
			# bolted plates on both faces
			for f: float in [-1.0, 1.0]:
				_frame(Vector3(s * PART_TIP, 0.0, z + f * PART_T * 0.5), Vector3(f, 0.0, 0.0), Vector3.UP)
				var g := s * f
				var len := HW - PART_TIP - 0.6
				var ua := minf(g * 0.55, g * (0.55 + len))
				var ub := maxf(g * 0.55, g * (0.55 + len))
				var um := (ua + ub) * 0.5
				m.use("hull", Color(0.48, 0.51, 0.54, 0.4))
				_panel(ua, 0.3, um - 0.02, 2.0)
				_panel(um + 0.02, 0.3, ub, 2.0)
				_panel(ua, 2.0, ub, YW - 0.15)
				m.use("hull", Color(0.27, 0.29, 0.31, 0.6))
				_panel(ua, 0.0, ub, 0.3, 0.06, false)
				m.pop()
			# the post at the tip, a lamp cap on top, snow and icicles
			var px := s * PART_TIP
			m.use("frame", Color(0.33, 0.35, 0.38, 0.6))
			m.box(Vector3(px, YW * 0.5 + 0.05, z), Vector3(0.66, YW + 0.1, 0.66), 0.04)
			m.use("dark", Color(0.08, 0.08, 0.09))
			m.box(Vector3(px, 0.08, z), Vector3(0.8, 0.16, 0.8), 0.02)
			m.use("frame", Color(0.3, 0.32, 0.35))
			m.box(Vector3(px, YW + 0.12, z), Vector3(0.78, 0.14, 0.78), 0.02)
			obs_circles.append(Vector3(px, z, 0.5))
			_icicle_row(Vector3(px - 0.36, YW + 0.04, z + 0.4), Vector3(px + 0.36, YW + 0.04, z + 0.4), 6.0, 0.5)
			_icicle_row(Vector3(px + 0.36, YW + 0.04, z - 0.4), Vector3(px - 0.36, YW + 0.04, z - 0.4), 6.0, 0.4)
			_icicle_row(Vector3(x0 + 0.3, YW - 0.02, z + PART_T * 0.5 + 0.03), Vector3(x1 - 0.3, YW - 0.02, z + PART_T * 0.5 + 0.03), 4.0, 0.55)
			_icicle_row(Vector3(x1 - 0.3, YW - 0.02, z - PART_T * 0.5 - 0.03), Vector3(x0 + 0.3, YW - 0.02, z - PART_T * 0.5 - 0.03), 4.0, 0.45)
			# hazard edge on the post
			_frame(Vector3(px - s * 0.335, 0.0, z), Vector3(0.0, 0.0, s), Vector3.UP)
			_face_stripes(-0.3, 0.2, 0.3, 1.0, 0.0)
			m.pop()

# ---------------------------------------------------------------- entrance airlock

func _entrance() -> void:
	m.area("hull")
	var zb := Z0 + VEST_D
	# end wall around the airlock opening
	_frame(Vector3(0.0, 0.0, Z0 + 0.3), Vector3(-1.0, 0.0, 0.0), Vector3.UP)
	m.use("hull", Color(0.44, 0.47, 0.5, 0.4))
	for o: PackedVector2Array in [PackedVector2Array([Vector2(-HW, 0), Vector2(-VEST_HW, 0), Vector2(-VEST_HW, YC), Vector2(-CX, YC), Vector2(-HW, YW)]),
			PackedVector2Array([Vector2(VEST_HW, 0), Vector2(HW, 0), Vector2(HW, YW), Vector2(CX, YC), Vector2(VEST_HW, YC)]),
			PackedVector2Array([Vector2(-VEST_HW, VEST_H), Vector2(VEST_HW, VEST_H), Vector2(VEST_HW, YC), Vector2(-VEST_HW, YC)])]:
		m.prism(o, -0.3, 0.3)
	m.use("hull", Color(0.5, 0.53, 0.56, 0.35))
	for s: float in [-1.0, 1.0]:
		var a := s * (VEST_HW + 0.5)
		var b := s * (HW - 0.7)
		_panel(minf(a, b), 0.3, maxf(a, b), 2.2, 0.38)
		_panel(minf(a, b), 2.2, maxf(a, b), YW - 0.1, 0.38)
	m.pop()
	for s: float in [-1.0, 1.0]:
		_solid(Vector3(minf(s * VEST_HW, s * HW), 0.0, Z0), Vector3(maxf(s * VEST_HW, s * HW), YC, Z0 + 0.6))
		# airlock side walls with control panels
		_solid(Vector3(minf(s * VEST_HW, s * (VEST_HW + 0.6)), 0.0, Z0), Vector3(maxf(s * VEST_HW, s * (VEST_HW + 0.6)), VEST_H + 1.0, zb + 0.5))
		_frame(Vector3(s * VEST_HW, 0.0, 0.0), Vector3(0.0, 0.0, s), Vector3.UP)
		m.use("hull", Color(0.46, 0.49, 0.52, 0.4))
		var u0 := minf(s * Z0, s * zb)
		var u1 := maxf(s * Z0, s * zb)
		_panel(u0, 0.0, u1, 0.9, 0.06, false)
		_panel(u0, 0.9, (u0 + u1) * 0.5, VEST_H)
		_panel((u0 + u1) * 0.5, 0.9, u1, VEST_H)
		# control panel with screen and buttons (picture: left wall of the airlock)
		var pu := s * (Z0 + VEST_D * 0.55)
		m.use("prop", Color(0.36, 0.39, 0.42))
		m.box_mm(Vector3(pu - 0.45, 1.2, 0.0), Vector3(pu + 0.45, 1.9, 0.16), 0.02)
		m.area("glow")
		m.use("screen_g" if s < 0.0 else "screen")
		m.box_mm(Vector3(pu - 0.36, 1.5, 0.16), Vector3(pu + 0.1, 1.82, 0.17))
		m.use("red")
		for k in 3:
			m.box(Vector3(pu + 0.22, 1.32 + k * 0.17, 0.175), Vector3(0.09, 0.09, 0.03))
		m.area("hull")
		m.pop()
	_solid(Vector3(-VEST_HW, VEST_H, Z0), Vector3(VEST_HW, VEST_H + 1.0, zb))
	_solid(Vector3(-VEST_HW, 0.0, zb), Vector3(VEST_HW, VEST_H, zb + 0.5))
	# airlock ceiling and the closed outer door with hazard stripes
	_frame(Vector3(0.0, VEST_H, 0.0), Vector3.RIGHT, Vector3(0.0, 0.0, 1.0))
	m.use("hull", Color(0.4, 0.43, 0.46, 0.4))
	_panel(-VEST_HW, Z0, VEST_HW, zb, 0.04, false)
	m.pop()
	_frame(Vector3(0.0, 0.0, zb), Vector3(-1.0, 0.0, 0.0), Vector3.UP)
	m.use("prop", Color(0.48, 0.5, 0.53, 0.3))
	m.box_mm(Vector3(-VEST_HW, 0.0, -0.1), Vector3(VEST_HW, VEST_H, 0.06), 0.02)
	m.use("frame", Color(0.33, 0.35, 0.38))
	m.box_mm(Vector3(-1.5, 0.0, 0.06), Vector3(1.5, 3.05, 0.2), 0.03)
	_face_stripes(-1.45, 0.05, 1.45, 0.65, 0.205)
	_face_stripes(-1.45, 2.45, 1.45, 3.0, 0.205)
	m.use("dark", Color(0.06, 0.06, 0.07))
	m.box_mm(Vector3(-0.03, 0.65, 0.2), Vector3(0.03, 2.45, 0.24))
	m.pop()
	m.area("floor")
	var zp := Z0
	while zp < zb - 0.01:
		var z2 := minf(zp + 2.4, zb)
		for xs: Array in [[-VEST_HW, 0.0], [0.0, VEST_HW]]:
			m.use("tread", Color(0.6, 0.63, 0.66, m.rf(0.0, 0.5)))
			m.box_mm(Vector3(xs[0] + 0.035, -0.07, zp + 0.035), Vector3(xs[1] - 0.035, 0.0, z2 - 0.035), 0.012)
		zp = z2
	m.use("dark", Color(0.05, 0.055, 0.06))
	m.box_mm(Vector3(-VEST_HW, -0.2, Z0), Vector3(VEST_HW, -0.035, zb))
	for s: float in [-1.0, 1.0]:
		_floor_stripes(s * (VEST_HW - 0.05), s * (VEST_HW - 0.55), Z0 + 1.0, zb - 0.3)
	m.area("glow")
	m.use("strip")
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(s * (VEST_HW - 0.1), VEST_H - 0.15, Z0 + VEST_D * 0.5), Vector3(0.08, 0.1, VEST_D - 1.2))
	m.area("hull")
	strips.append(Vector3(0.0, VEST_H - 0.5, Z0 + VEST_D * 0.5))

# ---------------------------------------------------------------- EXIT end: bulkhead frame (the door leaves are their own areas)

func _exit_end() -> void:
	m.area("hull")
	var ze := z_exit()
	_frame(Vector3(0.0, 0.0, ze - 0.3), Vector3.RIGHT, Vector3.UP)
	m.use("hull", Color(0.44, 0.47, 0.5, 0.4))
	for o: PackedVector2Array in [PackedVector2Array([Vector2(-HW, 0), Vector2(-DOOR_HW, 0), Vector2(-DOOR_HW, YC), Vector2(-CX, YC), Vector2(-HW, YW)]),
			PackedVector2Array([Vector2(DOOR_HW, 0), Vector2(HW, 0), Vector2(HW, YW), Vector2(CX, YC), Vector2(DOOR_HW, YC)]),
			PackedVector2Array([Vector2(-DOOR_HW, DOOR_H), Vector2(DOOR_HW, DOOR_H), Vector2(DOOR_HW, YC), Vector2(-DOOR_HW, YC)])]:
		m.prism(o, 0.0, 0.3)
	m.use("hull", Color(0.5, 0.53, 0.56, 0.35))
	for s: float in [-1.0, 1.0]:
		var a := s * (DOOR_HW + 1.3)
		var b := s * (HW - 0.7)
		_panel(minf(a, b), 0.3, maxf(a, b), 2.2, 0.38)
		_panel(minf(a, b), 2.2, maxf(a, b), YW - 0.1, 0.38)
	# heavy bulkhead frame round the door
	m.use("frame", Color(0.36, 0.38, 0.41, 0.6))
	for s: float in [-1.0, 1.0]:
		m.box_mm(Vector3(minf(s * DOOR_HW, s * (DOOR_HW + 0.55)), 0.0, 0.25), Vector3(maxf(s * DOOR_HW, s * (DOOR_HW + 0.55)), DOOR_H + 0.55, 0.62), 0.05)
		# keypad / junction boxes on both sides (picture)
		m.use("prop", Color(0.4, 0.43, 0.46))
		m.box_mm(Vector3(s * (DOOR_HW + 0.75) - 0.24, 1.25, 0.3), Vector3(s * (DOOR_HW + 0.75) + 0.24, 1.95, 0.5), 0.02)
		m.area("glow")
		m.use("screen")
		m.box_mm(Vector3(s * (DOOR_HW + 0.75) - 0.16, 1.62, 0.5), Vector3(s * (DOOR_HW + 0.75) + 0.16, 1.85, 0.51))
		m.use("red")
		m.box(Vector3(s * (DOOR_HW + 0.75), 1.4, 0.51), Vector3(0.1, 0.1, 0.02))
		m.area("hull")
		m.use("metal", Color(0.45, 0.47, 0.5))
		m.tube(PackedVector3Array([Vector3(s * (DOOR_HW + 0.75), 1.95, 0.4), Vector3(s * (DOOR_HW + 0.75), 3.2, 0.4), Vector3(s * (DOOR_HW + 0.55), 3.9, 0.4), Vector3(0.0, 3.9, 0.4)]), 0.035, -1.0, 6, false)
		m.use("frame", Color(0.36, 0.38, 0.41, 0.6))
		# wall pipes down the corners of the end wall (picture)
		m.use("metal", Color(0.5, 0.52, 0.55))
		m.tube(PackedVector3Array([Vector3(s * (HW - 0.4), 0.0, 0.5), Vector3(s * (HW - 0.4), 3.3, 0.5), Vector3(s * (HW - 0.65), 3.7, 0.5), Vector3(s * (HW - 0.65), YW + 0.5, 0.5)]), 0.13, -1.0, 10, false)
		m.use("frame", Color(0.36, 0.38, 0.41, 0.6))
	m.box_mm(Vector3(-DOOR_HW - 0.55, DOOR_H, 0.25), Vector3(DOOR_HW + 0.55, DOOR_H + 0.55, 0.62), 0.05)
	_face_stripes(-DOOR_HW - 0.5, DOOR_H + 0.08, DOOR_HW + 0.5, DOOR_H + 0.48, 0.625)
	# EXIT sign box above the door
	m.use("prop", Color(0.3, 0.32, 0.35))
	m.box_mm(Vector3(-0.75, DOOR_H + 0.75, 0.25), Vector3(0.75, DOOR_H + 1.25, 0.5), 0.02)
	m.area("glow")
	m.use("exit")
	m.box_mm(Vector3(-0.66, DOOR_H + 0.82, 0.5), Vector3(0.66, DOOR_H + 1.18, 0.51))
	m.area("hull")
	m.pop()
	_icicle_row(Vector3(-DOOR_HW - 0.5, DOOR_H + 0.53, ze + 0.64), Vector3(DOOR_HW + 0.5, DOOR_H + 0.53, ze + 0.64), 5.0, 0.6)
	for s: float in [-1.0, 1.0]:
		_solid(Vector3(minf(s * DOOR_HW, s * HW), 0.0, ze - 0.4), Vector3(maxf(s * DOOR_HW, s * HW), YC, ze + 0.3))
	_solid(Vector3(-DOOR_HW, DOOR_H, ze - 0.4), Vector3(DOOR_HW, YC, ze + 0.3))
	# the short dark vestibule behind the door
	var zv := ze - 3.2
	for s: float in [-1.0, 1.0]:
		_solid(Vector3(minf(s * DOOR_HW, s * (DOOR_HW + 0.5)), 0.0, zv), Vector3(maxf(s * DOOR_HW, s * (DOOR_HW + 0.5)), DOOR_H, ze))
		_frame(Vector3(s * DOOR_HW, 0.0, 0.0), Vector3(0.0, 0.0, s), Vector3.UP)
		m.use("hull", Color(0.34, 0.37, 0.4, 0.4))
		_panel(minf(s * zv, s * ze), 0.0, maxf(s * zv, s * ze), DOOR_H, 0.03, false)
		m.pop()
	_solid(Vector3(-DOOR_HW, 0.0, zv - 0.5), Vector3(DOOR_HW, DOOR_H, zv))
	m.use("dark", Color(0.03, 0.035, 0.04))
	m.box_mm(Vector3(-DOOR_HW, 0.0, zv - 0.2), Vector3(DOOR_HW, DOOR_H, zv))
	m.box_mm(Vector3(-DOOR_HW, DOOR_H, zv), Vector3(DOOR_HW, DOOR_H + 0.1, ze))
	m.use("tread", Color(0.5, 0.52, 0.55))
	m.box_mm(Vector3(-DOOR_HW, -0.07, zv), Vector3(DOOR_HW, 0.0, ze - 0.05), 0.01)
	_door_leaves(ze)

## The two sliding door leaves (areas door_l / door_r), built round the door's own origin at (0, 0, exit z).
func _door_leaves(ze: float) -> void:
	for s: float in [-1.0, 1.0]:
		m.area("door_l" if s < 0.0 else "door_r")
		_frame(Vector3(0.0, 0.0, 0.0), Vector3.RIGHT, Vector3.UP)
		var x0 := minf(0.0, s * DOOR_HW)
		var x1 := maxf(0.0, s * DOOR_HW)
		m.use("prop", Color(0.52, 0.55, 0.58, 0.3))
		m.box_mm(Vector3(x0 + 0.01, 0.0, -0.08), Vector3(x1 - 0.01, DOOR_H, 0.1), 0.025)
		m.use("frame", Color(0.38, 0.4, 0.43))
		m.box_mm(Vector3(x0 + 0.12, 0.25, 0.1), Vector3(x1 - 0.12, 1.4, 0.16), 0.02)
		m.box_mm(Vector3(x0 + 0.12, 2.75, 0.1), Vector3(x1 - 0.12, DOOR_H - 0.15, 0.16), 0.02)
		# porthole
		var cx := s * DOOR_HW * 0.5
		m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(cx, 2.05, 0.1)))
		m.use("frame", Color(0.3, 0.32, 0.34))
		m.lathe(PackedVector2Array([Vector2(0.36, 0.0), Vector2(0.36, 0.08), Vector2(0.28, 0.1), Vector2(0.28, 0.02)]), 16)
		m.use("dark", Color(0.05, 0.12, 0.16))
		m.lathe(PackedVector2Array([Vector2(0.28, 0.02), Vector2(0.0, 0.02)]), 16)
		m.pop()
		# lock bar and hazard foot
		_face_stripes(x0 + 0.05, 0.03, x1 - 0.05, 0.22, 0.105)
		m.use("metal", Color(0.55, 0.57, 0.6))
		m.box_mm(Vector3(s * 0.08 - 0.05 if s > 0 else -0.13, 1.55, 0.1), Vector3(s * 0.08 + 0.05 if s > 0 else -0.03, 2.5, 0.2), 0.01)
		m.pop()
	m.area("hull")

# ---------------------------------------------------------------- tanks (the car builds the tanks themselves; this keeps slots, collision and the wall plumbing)

func _tanks(count: int) -> void:
	m.area("hull")
	var order := tank_order()
	for i in mini(count, order.size()):
		var t: Array = order[i]
		var s: float = t[1]
		var z := wz(t[0])
		var pos := Vector3(s * TANK_X, 0.0, z)
		var yaw := PI * 0.5 if s < 0.0 else -PI * 0.5 # front (+Z local) faces the aisle
		tank_slots.append({"xf": Transform3D(Basis(Vector3.UP, yaw), pos), "content": t[2], "side": s, "bay": bay_of(z), "px": t[0]})
		cylinders.append({"pos": pos + Vector3(0.0, 1.8, 0.0), "r": TANK_R, "h": 3.6})
		obs_circles.append(Vector3(pos.x, pos.z, TANK_R + 0.05))
		# feed pipes from the tank top into the wall, frost on them
		m.use("metal", Color(0.42, 0.44, 0.47))
		for k in 2:
			var dz := (-0.32 + 0.64 * k)
			m.tube(PackedVector3Array([Vector3(s * (TANK_X + 0.55), 3.1, z + dz), Vector3(s * (TANK_X + 0.9), 3.35, z + dz), Vector3(s * (HW - 0.05), 3.45, z + dz)]), 0.07, -1.0, 6, false)
		m.use("frame", Color(0.34, 0.36, 0.38))
		m.box_mm(Vector3(minf(s * (HW - 0.02), s * (HW - 0.3)), 2.95, z - 0.65), Vector3(maxf(s * (HW - 0.02), s * (HW - 0.3)), 3.85, z + 0.65), 0.03)
		_icicle_row(Vector3(s * (HW - 0.3), 2.93, z - 0.6), Vector3(s * (HW - 0.3), 2.93, z + 0.6), 6.0, 0.4)
		# horizontal manifold pipe behind the tank row (picture)
		m.use("metal", Color(0.46, 0.48, 0.51))
		m.tube(PackedVector3Array([Vector3(s * (HW - 0.35), 0.55, z - 2.2), Vector3(s * (HW - 0.35), 0.55, z + 2.2)]), 0.12, -1.0, 8, false)

# ---------------------------------------------------------------- props (crates, cabinets, machines, boiler)

func _crate(c: Vector3, size: Vector3, yaw: float, wood: bool) -> void:
	m.push(Transform3D(Basis(Vector3.UP, yaw), c))
	if wood:
		m.use("wood", Color(0.72, 0.6, 0.45))
		m.box(Vector3(0.0, size.y * 0.5, 0.0), size - Vector3(0.06, 0.06, 0.06), 0.02)
		m.use("wood", Color(0.58, 0.47, 0.34))
		var h := size * 0.5
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				m.box(Vector3(sx * (h.x - 0.05), h.y, sz * (h.z - 0.05)), Vector3(0.1, size.y, 0.1), 0.01)
		for f: float in [-1.0, 1.0]:
			m.push(Transform3D(Basis(Vector3.RIGHT, 0.0), Vector3(0.0, h.y, f * h.z)))
			m.box(Vector3.ZERO, Vector3(size.x - 0.12, 0.09, 0.04), 0.01)
			m.push(Transform3D(Basis(Vector3.FORWARD, atan2(size.y, size.x)), Vector3.ZERO))
			m.box(Vector3.ZERO, Vector3(Vector2(size.x, size.y).length() - 0.2, 0.09, 0.04), 0.01)
			m.pop()
			m.pop()
	else:
		m.use("prop", Color(0.34, 0.4, 0.44, 0.4))
		m.box(Vector3(0.0, size.y * 0.5, 0.0), size, 0.035)
		m.use("frame", Color(0.24, 0.26, 0.28))
		m.box(Vector3(0.0, size.y * 0.62, 0.0), Vector3(size.x + 0.04, 0.06, size.z + 0.04), 0.01)
		m.use("metal", Color(0.6, 0.62, 0.65))
		for f: float in [-1.0, 1.0]:
			m.box(Vector3(f * size.x * 0.3, size.y + 0.02, 0.0), Vector3(0.05, 0.04, size.z * 0.4), 0.01)
	m.pop()

func _props() -> void:
	m.area("props")
	# footlocker in the aisle (bay 2), crates in bays 3 and 4
	var boxes := [
		[Vector3(wx(995.0), 0.0, wz(830.0)), Vector3(1.25, 0.55, 0.7), 0.45, false],
		[Vector3(wx(1225.0), 0.0, wz(1125.0)), Vector3(1.1, 1.0, 1.1), 0.15, true],
		[Vector3(wx(1275.0), 0.0, wz(1095.0)), Vector3(0.95, 0.9, 0.95), 0.6, true],
		[Vector3(wx(1080.0), 0.0, wz(1365.0)), Vector3(1.35, 1.0, 1.05), -0.25, true],
	]
	for b: Array in boxes:
		_crate(b[0], b[1], b[2], b[3])
		var e: Vector3 = b[1]
		var r: float = maxf(e.x, e.z) * 0.6
		_solid((b[0] as Vector3) - Vector3(r, 0.0, r), (b[0] as Vector3) + Vector3(r, e.y, r))
		obs_circles.append(Vector3((b[0] as Vector3).x, (b[0] as Vector3).z, r + 0.05))
	# a second crate stacked on the bay 3 one, snow on top
	_crate(Vector3(wx(1225.0), 1.0, wz(1125.0)), Vector3(0.75, 0.6, 0.75), 0.7, true)
	# lab cart with a monitor (bay 4)
	var cp := Vector3(wx(1095.0), 0.0, wz(1435.0))
	m.push(Transform3D(Basis(Vector3.UP, 0.2), cp))
	m.use("prop", Color(0.44, 0.47, 0.5))
	m.box(Vector3(0.0, 0.85, 0.0), Vector3(0.75, 0.06, 1.0), 0.01)
	m.box(Vector3(0.0, 0.25, 0.0), Vector3(0.75, 0.05, 1.0), 0.01)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			m.box(Vector3(sx * 0.33, 0.45, sz * 0.46), Vector3(0.04, 0.9, 0.04))
			m.use("rubber", Color(0.05, 0.05, 0.05))
			m.cyl(Vector3(sx * 0.33, 0.0, sz * 0.46), 0.06, 0.08, 8)
			m.use("prop", Color(0.44, 0.47, 0.5))
	m.use("dark", Color(0.08, 0.09, 0.1))
	m.box(Vector3(0.0, 1.15, -0.1), Vector3(0.6, 0.45, 0.08), 0.015)
	m.area("glow")
	m.use("screen")
	m.box(Vector3(0.0, 1.16, -0.055), Vector3(0.5, 0.35, 0.01))
	m.area("props")
	m.pop()
	_solid(cp - Vector3(0.6, 0.0, 0.6), cp + Vector3(0.6, 1.4, 0.6))
	obs_circles.append(Vector3(cp.x, cp.z, 0.7))
	# desks / cabinets against the walls of bay 4, a generator in bay 3, a water heater and a boiler in bay 2
	var cabs := [[1190.0, -1.0, 2.2, 1.15], [1450.0, -1.0, 1.6, 1.3], [1440.0, 1.0, 1.4, 1.5], [1215.0, 1.0, 1.6, 0.7]]
	for c: Array in cabs:
		var s: float = c[1]
		var z := wz(c[0])
		var d := 0.75
		var x := s * (HW - d * 0.5 - 0.05)
		m.use("prop", Color(0.38, 0.42, 0.45, 0.35))
		m.box(Vector3(x, c[3] * 0.5, z), Vector3(d, c[3], c[2]), 0.03)
		m.use("frame", Color(0.26, 0.28, 0.3))
		var k := 0
		var y := 0.18
		while y < c[3] - 0.2:
			m.box(Vector3(x - s * d * 0.5, y + 0.12, z), Vector3(0.03, 0.26, c[2] - 0.2), 0.008)
			m.use("metal", Color(0.65, 0.66, 0.7))
			m.box(Vector3(x - s * (d * 0.5 + 0.03), y + 0.12, z), Vector3(0.03, 0.04, 0.3))
			m.use("frame", Color(0.26, 0.28, 0.3))
			y += 0.32
			k += 1
		if c[3] < 1.2:
			m.use("dark", Color(0.08, 0.09, 0.1))
			m.box(Vector3(x + s * 0.15, c[3] + 0.25, z), Vector3(0.06, 0.4, 0.6), 0.01)
			m.area("glow")
			m.use("screen_g")
			m.box(Vector3(x + s * 0.11, c[3] + 0.26, z), Vector3(0.01, 0.3, 0.5))
			m.area("props")
		_solid(Vector3(x - d * 0.5, 0.0, z - c[2] * 0.5), Vector3(x + d * 0.5, c[3], z + c[2] * 0.5))
		_rect_obstacle(x, z, d, c[2])
	# generator (bay 3, bottom)
	var g := Vector3(wx(1220.0), 0.0, wz(920.0))
	g.x = HW - 1.0
	m.use("prop", Color(0.36, 0.42, 0.46, 0.4))
	m.box(Vector3(g.x, 0.65, g.z), Vector3(1.4, 1.3, 1.8), 0.05)
	m.use("frame", Color(0.24, 0.26, 0.28))
	for k in 7:
		m.box(Vector3(g.x - 0.71, 0.3 + k * 0.12, g.z + 0.3), Vector3(0.04, 0.05, 0.9))
	m.use("metal", Color(0.5, 0.52, 0.55))
	m.cyl(Vector3(g.x - 0.2, 1.3, g.z - 0.5), 0.18, 0.4, 10)
	m.tube(PackedVector3Array([Vector3(g.x - 0.2, 1.7, g.z - 0.5), Vector3(g.x - 0.2, 2.2, g.z - 0.5), Vector3(g.x + 0.65, 2.5, g.z - 0.5), Vector3(HW, 2.5, g.z - 0.5)]), 0.08, -1.0, 8, false)
	m.area("glow")
	m.use("screen_g")
	m.box(Vector3(g.x - 0.71, 1.0, g.z - 0.45), Vector3(0.01, 0.25, 0.4))
	m.area("props")
	_solid(g - Vector3(0.7, 0.0, 0.9), g + Vector3(0.7, 1.3, 0.9))
	_rect_obstacle(g.x, g.z, 1.4, 1.8)
	# water heater (tall frosted cylinder on the bay 2 top wall) and the round boiler beside the divider
	var wh := Vector3(-(HW - 0.65), 0.0, wz(855.0))
	m.use("pod", Color(0.55, 0.58, 0.62, 0.3))
	m.cyl(wh, 0.58, 2.7, 16, -1.0, 0.06)
	m.use("frame", Color(0.3, 0.32, 0.35))
	for y: float in [0.3, 1.35, 2.4]:
		m.cyl(wh + Vector3(0.0, y, 0.0), 0.61, 0.08, 16)
	m.use("metal", Color(0.45, 0.47, 0.5))
	m.tube(PackedVector3Array([wh + Vector3(0.0, 2.7, 0.0), wh + Vector3(0.0, 3.2, 0.0), wh + Vector3(-0.6, 3.4, 0.0)]), 0.07, -1.0, 6, false)
	m.tube(PackedVector3Array([wh + Vector3(0.45, 1.0, 0.3), wh + Vector3(0.9, 0.9, 0.6), wh + Vector3(1.0, 0.05, 1.1), wh + Vector3(1.6, 0.04, 1.5)]), 0.04, -1.0, 6, false)
	cylinders.append({"pos": wh + Vector3(0.0, 1.35, 0.0), "r": 0.6, "h": 2.7})
	obs_circles.append(Vector3(wh.x, wh.z, 0.7))
	_icicle_row(wh + Vector3(-0.3, 2.68, 0.55), wh + Vector3(0.45, 2.68, 0.3), 8.0, 0.45)
	var bo := Vector3(wx(850.0), 0.0, wz(625.0))
	m.use("prop", Color(0.42, 0.46, 0.5, 0.3))
	m.cyl(bo, 0.46, 1.05, 14, -1.0, 0.05)
	m.use("frame", Color(0.3, 0.32, 0.35))
	m.cyl(bo + Vector3(0.0, 0.2, 0.0), 0.48, 0.07, 14)
	m.cyl(bo + Vector3(0.0, 0.85, 0.0), 0.48, 0.07, 14)
	m.use("metal", Color(0.5, 0.52, 0.55))
	m.tube(PackedVector3Array([bo + Vector3(0.0, 1.05, 0.0), bo + Vector3(0.0, 1.5, 0.0), bo + Vector3(-1.2, 1.7, 0.0), Vector3(-HW, 1.7, bo.z)]), 0.07, -1.0, 6, false)
	cylinders.append({"pos": bo + Vector3(0.0, 0.52, 0.0), "r": 0.48, "h": 1.05})
	obs_circles.append(Vector3(bo.x, bo.z, 0.55))
	# pipe elbows on the bay 2 top wall (picture)
	m.use("metal", Color(0.47, 0.49, 0.52))
	m.tube(PackedVector3Array([Vector3(-HW, 2.6, wz(610.0)), Vector3(-HW + 0.6, 2.6, wz(610.0)), Vector3(-HW + 0.6, 0.0, wz(610.0))]), 0.12, -1.0, 10, false)

# ---------------------------------------------------------------- heaters (warm amber, picture: wall heaters in bays 2 and 4, caged heaters on the posts)

func _heater(c: Vector3, n: Vector3, w: float, h: float) -> void:
	var x := Vector3.UP.cross(n).normalized()
	_frame(c, x, Vector3.UP)
	m.area("props")
	m.use("frame", Color(0.22, 0.23, 0.25))
	m.box_mm(Vector3(-w * 0.5, -h * 0.5, 0.0), Vector3(w * 0.5, h * 0.5, 0.16), 0.03)
	m.area("glow")
	m.use("coil")
	var k := 0
	var y := -h * 0.5 + 0.08
	while y < h * 0.5 - 0.08:
		m.box(Vector3(0.0, y, 0.17), Vector3(w - 0.16, 0.035, 0.02))
		y += 0.085
		k += 1
	m.area("props")
	m.use("metal", Color(0.55, 0.56, 0.58))
	var u := -w * 0.5 + 0.08
	while u < w * 0.5 - 0.04:
		m.box(Vector3(u, 0.0, 0.215), Vector3(0.018, h - 0.06, 0.018))
		u += 0.07
	m.pop()
	heaters.append({"pos": c + n * 0.6, "normal": n})

func _heaters() -> void:
	for d: float in DIVIDERS:
		var z := wz(d)
		for s: float in [-1.0, 1.0]:
			_heater(Vector3(s * (PART_TIP - 0.33), 1.9, z), Vector3(-s, 0.0, 0.0), 0.5, 1.35)
	for px: float in [735.0, 1330.0]:
		for s: float in [-1.0, 1.0]:
			_heater(Vector3(s * (HW - 0.05), 2.4, wz(px)), Vector3(-s, 0.0, 0.0), 1.3, 0.55)
	# vertical heater on the bay 2 divider face (picture, bottom left)
	_heater(Vector3(HW - 1.2, 1.5, wz(590.0) - PART_T * 0.5), Vector3(0.0, 0.0, -1.0), 0.45, 1.3)
	# round floor heaters, glowing through a grille (bay 2 bottom, bay 4 top)
	for q: Array in [[740.0, 1215.0], [1320.0, 850.0]]:
		var c := Vector3(wx(q[1]), 0.0, wz(q[0]))
		m.area("props")
		m.use("frame", Color(0.25, 0.26, 0.28))
		m.cyl(c + Vector3(0.0, -0.02, 0.0), 0.62, 0.06, 18)
		m.area("glow")
		m.use("coil")
		m.push(Transform3D(Basis.IDENTITY, c + Vector3(0.0, 0.041, 0.0)))
		m.lathe(PackedVector2Array([Vector2(0.48, 0.0), Vector2(0.0, 0.0)]), 18)
		m.pop()
		m.area("props")
		m.use("metal", Color(0.5, 0.51, 0.53))
		for k in 7:
			m.box(c + Vector3(-0.48 + k * 0.16, 0.05, 0.0), Vector3(0.025, 0.02, 0.92))
		floor_heaters.append(c + Vector3(0.0, 0.4, 0.0))

# ---------------------------------------------------------------- black ice

func _ice_patches() -> void:
	m.area("blackice")
	m.use("blackice")
	for q: Array in ICE:
		var c := Vector3(wx(q[1]), 0.0, wz(q[0]))
		var rz: float = q[2] * SZ
		var rx: float = q[3] * SX
		var outline := m.blob(rx, rz, 22, 0.3)
		var poly := PackedVector2Array()
		for p in outline:
			poly.append(Vector2(c.x + p.x, c.z + p.y))
		ice_polys.append(poly)
		var y := 0.014
		var n := outline.size()
		for k in n:
			var p := outline[k]
			var p2 := outline[(k + 1) % n]
			var a0 := Vector3(c.x + p.x, y, c.z + p.y)
			var b0 := Vector3(c.x + p2.x, y, c.z + p2.y)
			var a1 := Vector3(c.x + p.x * 0.55, y, c.z + p.y * 0.55)
			var b1 := Vector3(c.x + p2.x * 0.55, y, c.z + p2.y * 0.55)
			var cc := Vector3(c.x, y, c.z)
			var co := Color(0.0, 0.0, 0.0)
			var cm := Color(0.6, 0.0, 0.0)
			var ci := Color(1.0, 0.0, 0.0)
			_quad_up_c(a0, b0, b1, a1, co, co, cm, cm)
			_quad_up_c(a1, b1, cc, cc, cm, cm, ci, ci)
			# bevelled skirt down to the plate
			_quad_side(Vector3(c.x + p.x * 1.04, -0.005, c.z + p.y * 1.04), Vector3(c.x + p2.x * 1.04, -0.005, c.z + p2.y * 1.04), b0, a0, co)

func _quad_up_c(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	if (c - a).cross(d - b).y >= 0.0:
		m.quad_c(a, b, c, d, ca, cb, cc, cd, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	else:
		m.quad_c(a, d, c, b, ca, cd, cc, cb, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)

func _quad_side(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	if (c - a).cross(d - b).y >= 0.0:
		m.quad_c(a, b, c, d, col, col, col, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	else:
		m.quad_c(a, d, c, b, col, col, col, col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)

# ---------------------------------------------------------------- snow drifts

func _drift(c: Vector3, rz: float, rx: float, h: float) -> void:
	var nu := 12
	var nv := 12
	var pts := PackedVector3Array()
	var ph := m.rf(0.0, TAU)
	for i in nu + 1:
		for j in nv + 1:
			var u := float(i) / nu * 2.0 - 1.0
			var v := float(j) / nv * 2.0 - 1.0
			# square -> disc
			var dx := v * sqrt(1.0 - u * u * 0.5)
			var dz := u * sqrt(1.0 - v * v * 0.5)
			var r := Vector2(dx, dz).length()
			var wob := 1.0 + 0.18 * sin(atan2(dz, dx) * 3.0 + ph) + 0.1 * sin(atan2(dz, dx) * 7.0 + ph * 2.0)
			var rr := clampf(r, 0.0, 1.0)
			var y := h * pow(1.0 - rr * rr, 1.4) * (0.85 + 0.15 * sin(dx * 4.0 + ph))
			if rr >= 0.999:
				y = -0.03
			pts.append(Vector3(c.x + dx * rx * wob, maxf(y, -0.03) + 0.005, c.z + dz * rz * wob))
	m.patch(pts, nu, nv, Vector2(rz, rx))

func _drifts() -> void:
	m.area("snow")
	m.use("snow")
	for q: Array in DRIFTS:
		var c := Vector3(wx(q[1]), 0.0, wz(q[0]))
		_drift(c, q[2], q[3], q[4])
		if q[5]:
			drift_zones.append(Vector3(c.x, c.z, minf(q[2], q[3]) * 0.75))
	# snow piled round the foot of every divider post and in the alcove corners
	for d: float in DIVIDERS:
		var z := wz(d)
		for s: float in [-1.0, 1.0]:
			_drift(Vector3(s * (PART_TIP + 0.1), 0.0, z + 0.55), 0.85, 0.7, 0.32)
			_drift(Vector3(s * (PART_TIP + 0.2), 0.0, z - 0.6), 0.7, 0.6, 0.26)
			_drift(Vector3(s * (HW - 0.4), 0.0, z + 0.9), 1.1, 0.6, 0.55)
	# snow banked against the tank bases
	for t: Dictionary in tank_slots:
		var p: Vector3 = (t.xf as Transform3D).origin
		var s: float = t.side
		_drift(p + Vector3(-s * 0.95, 0.0, m.rf(-0.6, 0.6)), m.rf(0.7, 1.1), m.rf(0.5, 0.75), m.rf(0.22, 0.4))
	# under the shattered windows: blown-in snow
	for w: Dictionary in windows:
		if w.broken:
			var p: Vector3 = w.pos
			_drift(Vector3(p.x - w.side * 0.9, 0.0, p.z), 1.8, 1.0, 0.5)
			drift_zones.append(Vector3(p.x - w.side * 0.9, p.z, 0.8))

# ---------------------------------------------------------------- icicles under the pipes and along the wall tops

func _icicles() -> void:
	m.area("ice")
	var ze := z_exit()
	for p: Array in [[-3.6, 0.16], [3.6, 0.16], [-2.4, 0.11], [2.4, 0.11]]:
		var z := Z0 - 0.5
		while z > ze + 1.0:
			var l := m.rf(1.0, 2.8)
			if m.chance(0.55):
				_icicle_row(Vector3(p[0], YC - 0.28 - p[1] * 2.0, z), Vector3(p[0], YC - 0.28 - p[1] * 2.0, z - l), 3.0, 0.75)
			z -= l + m.rf(0.4, 2.0)
	for s: float in [-1.0, 1.0]:
		var z := Z0 - 0.4
		while z > ze + 0.5:
			var l := m.rf(1.5, 3.5)
			_ice_skirt(Vector3(s * (HW - 0.15), YW - 0.02, z), Vector3(s * (HW - 0.15), YW - 0.02, z - l), Vector3(-s, 0.0, 0.0), 0.8)
			z -= l + m.rf(0.5, 2.5)

# ---------------------------------------------------------------- floor cables snaking out of the tank bases

func _cables() -> void:
	m.area("props")
	var k := 0
	for t: Dictionary in tank_slots:
		k += 1
		if k % 2 == 0:
			continue
		var p: Vector3 = (t.xf as Transform3D).origin
		var s: float = t.side
		var pts := PackedVector3Array()
		var a := p + Vector3(-s * 0.85, 0.06, 0.25)
		var dz := m.rf(-1.0, 1.0)
		for i in 9:
			var f := float(i) / 8.0
			pts.append(a + Vector3(-s * f * m.rf(2.4, 3.2), 0.0, dz * f * 3.0 + sin(f * 7.0 + k) * 0.35))
		m.use("rubber", Color(0.06, 0.06, 0.065) if k % 3 != 0 else Color(0.32, 0.16, 0.1))
		m.tube(pts, 0.045, -1.0, 6, true)
