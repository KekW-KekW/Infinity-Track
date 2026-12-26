extends RefCounted
## Builds the steel of the Hivemind car from the owner's top-down picture. Every position below is read off that picture in its own
## pixels: wx() turns picture-down into world X (picture up = left of the train) and wz() turns picture-right into world -Z
## (forward). The resin in assets/hivemind/*.glb was sculpted with the same two functions, so steel and resin always line up.
## Output: mesh areas in `m`, player collision in `solids` / `hulls` / `rails`, plus `lamps` and `strips` for the car to light.

const Kit := preload("res://scripts/lost_city_meshes.gd")
const PX := 0.042
const HW := 9.77            # inner half width of the car
const FLOOR := -0.8         # service floor beside the raised walkway (walkway = 0)
const PIT := -2.0           # bottom of the service channels
const YH := 3.2             # where the straight wall turns into the arch
const RX := 3.3
const RY := 2.9
const TOP := YH + RY
const DECK := 2.415         # half width of the walkway
const CH := 3.62            # outer edge of the open channels
const END_A := 130.0        # entrance wall
const END_B := 1790.0       # exit wall
const PLAT := Vector2(1160.0, 967.5)
const PLAT_R := 5.46
const PLAT_CUT := 1.5
const ALCOVE_ROOF := 4.5
const DOOR_W := 1.75
const DOOR_H := 3.7
## side, outer x, outer wall px range, opening px range, window px range
const ALCOVES := [[-1.0, 13.5, 385.0, 640.0, 345.0, 682.0, 436.0, 590.0], [1.0, 13.5, 708.0, 965.0, 668.0, 1003.0, 782.0, 893.0]]
## side, px range of the side walkways that run from the main walkway to the wall
const BAYS := [[1.0, 452.0, 577.0], [-1.0, 776.0, 903.0], [1.0, 1422.0, 1547.0]]
## Low bulkheads between the bays: side, px
const PARTITIONS := [[1.0, 447.0], [1.0, 582.0], [-1.0, 771.0], [-1.0, 908.0], [-1.0, 1416.0], [1.0, 1417.0], [1.0, 1552.0]]
const PART_IN := 4.95       # how close to the walkway a bulkhead comes
const PART_TOP := 1.85
const RIBS := [152.0, 345.0, 682.0, 905.0, 1040.0, 1284.0, 1416.0, 1552.0, 1768.0]
const RIBS_R := [152.0, 345.0, 447.0, 668.0, 1003.0, 1284.0, 1416.0, 1552.0, 1768.0]
## picture y, picture x, radius, height of the solid brood clusters
const LUMPS := [[722.0, 518.0, 1.55, 2.2], [1208.0, 837.0, 1.55, 2.2], [792.0, 1531.0, 1.2, 1.8], [783.0, 325.0, 0.85, 1.1], [690.0, 618.0, 0.8, 1.1], [1168.0, 1072.0, 0.8, 1.1], [1152.0, 1590.0, 0.85, 1.1], [1084.0, 318.0, 0.6, 0.9], [1090.0, 940.0, 0.55, 0.9]]

const WALL := Color(0.50, 0.53, 0.46, 0.5)
const WALL2 := Color(0.40, 0.43, 0.40, 0.45)
const RIB := Color(0.62, 0.55, 0.45, 0.95)
const PLATE := Color(0.52, 0.51, 0.48, 0.8)
const BEAM := Color(0.52, 0.45, 0.38, 1.0)
const PIPE := Color(0.40, 0.40, 0.43, 0.5)
const PIPE_R := Color(0.60, 0.36, 0.25, 0.95)
const DARK := Color(0.10, 0.10, 0.11, 0.3)

var m: Kit
var solids: Array[Dictionary] = []   # {xf, size}
var hulls: Array[PackedVector3Array] = []
var rails: Array[Dictionary] = []    # {xf, size}: the camera ignores these
var lamps: Array[Vector3] = []
var strips: Array[Vector3] = []
var decks: Array[PackedVector2Array] = [] # outlines (x, z) of everything at walkway height
var ramps: Array[Dictionary] = []    # {c, dir, width, run}

static func wx(py: float) -> float:
	return (py - 967.5) * PX

static func wz(px: float) -> float:
	return 14.0 - (px - 210.0) * PX

static func px_of(z: float) -> float:
	return 210.0 + (14.0 - z) / PX

## Distance from the middle line to the side wall at world z, alcoves included.
static func wall_x(side: float, z: float) -> float:
	var px := px_of(z)
	var x := HW
	for a: Array in ALCOVES:
		if a[0] == side:
			var t := clampf(minf((px - a[4]) / (a[2] - a[4]), (a[5] - px) / (a[5] - a[3])), 0.0, 1.0)
			x = maxf(x, HW + (a[1] - HW) * t)
	return x

func build() -> void:
	m = Kit.new(4207)
	_floors()
	_walkway()
	_host_platform()
	_end_platforms()
	_bays()
	_walls()
	_alcoves()
	_ribs()
	_roof()
	_end_walls()
	_dressing()
	_lamp()

# ---------------------------------------------------------------- helpers

## Solid block under a deck: top at walkway height.
func _deck_solid(x0: float, x1: float, z0: float, z1: float) -> void:
	_solid(Vector3(x0, FLOOR, z0), Vector3(x1, 0.0, z1))
	decks.append(PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]))

func _solid(a: Vector3, b: Vector3, rail: bool = false) -> void:
	var d := {"xf": Transform3D(Basis.IDENTITY, (a + b) * 0.5), "size": (b - a).abs()}
	if rail:
		rails.append(d)
	else:
		solids.append(d)

func _solid_line(a: Vector3, b: Vector3, thick: float, y0: float, y1: float, rail: bool = false) -> void:
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var e := {"xf": Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), Vector3((a.x + b.x) * 0.5, (y0 + y1) * 0.5, (a.z + b.z) * 0.5)), "size": Vector3(thick, y1 - y0, d.length())}
	if rail:
		rails.append(e)
	else:
		solids.append(e)

## Local frame on a wall: X runs from a to b (left to right as seen from the room), Y up, Z into the room.
func _face(a: Vector3, b: Vector3) -> float:
	var x := (b - a)
	var l := x.length()
	x /= l
	m.push_abs(Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), a))
	return l

func _rivets(a: Vector3, b: Vector3, step: float = 0.3, r: float = 0.028) -> void:
	var l := a.distance_to(b)
	var n := maxi(int(l / step), 1)
	for k in n:
		var c := a.lerp(b, (k + 0.5) / n)
		m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), c))
		m.lathe(PackedVector2Array([Vector2(r, -0.002), Vector2(r * 0.8, r * 0.5), Vector2(0.0, r * 0.75)]), 6)
		m.pop()

## Bolted plate in a wall frame, rivets along its long edges.
func _panel(u0: float, v0: float, u1: float, v1: float, z: float = 0.04, rivet: bool = true) -> void:
	m.box_mm(Vector3(u0 + 0.012, v0 + 0.012, -0.2), Vector3(u1 - 0.012, v1 - 0.012, z), 0.016)
	m.quad(Vector3(u0 - 0.02, v0 - 0.02, 0.0), Vector3(u1 + 0.02, v0 - 0.02, 0.0), Vector3(u1 + 0.02, v1 + 0.02, 0.0), Vector3(u0 - 0.02, v1 + 0.02, 0.0)) # closes the seams
	if rivet and u1 - u0 > 0.5 and v1 - v0 > 0.3:
		for v: float in [v0 + 0.075, v1 - 0.075]:
			_rivets(Vector3(u0 + 0.08, v, z), Vector3(u1 - 0.08, v, z))

## Diagonal hazard stripes in local XY, facing +Z.
func _stripes(u0: float, v0: float, u1: float, v1: float, z: float, vertical: bool = false) -> void:
	m.use("hull", Color(0.06, 0.06, 0.06, 0.0))
	m.quad(Vector3(u0, v0, z), Vector3(u1, v0, z), Vector3(u1, v1, z), Vector3(u0, v1, z))
	m.use("paint", Color(0.98, 0.72, 0.1, 0.35))
	var z2 := z + 0.004
	if vertical:
		var w := u1 - u0
		var v := v0 + 0.02
		while v + w + w * 0.62 < v1:
			m.quad(Vector3(u0, v, z2), Vector3(u1, v + w, z2), Vector3(u1, v + w * 1.62, z2), Vector3(u0, v + w * 0.62, z2))
			v += w * 1.25
	else:
		var h := v1 - v0
		var u := u0 + 0.02
		while u + h + h * 0.62 < u1:
			m.quad(Vector3(u, v0, z2), Vector3(u + h * 0.62, v0, z2), Vector3(u + h * 1.62, v1, z2), Vector3(u + h, v1, z2))
			u += h * 1.25

func _floor_stripes(c: Vector3, w: float, h: float, yaw: float) -> void:
	m.push(Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5), c))
	_stripes(-w * 0.5, -h * 0.5, w * 0.5, h * 0.5, 0.0)
	m.pop()

## Handrail along a line on a deck: two bars, posts, toe plate, rounded ends.
func _rail(a: Vector3, b: Vector3, color: Color = BEAM, mat: String = "hull") -> void:
	var d := b - a
	var l := d.length()
	if l < 0.3:
		return
	var dir := d / l
	m.use(mat, color)
	var up := Vector3(0.0, 1.06, 0.0)
	var c := 0.16
	var r := 0.042
	m.tube(PackedVector3Array([a + dir * 0.04 + up * 0.5, a + dir * 0.04 + up - Vector3(0, c, 0), a + dir * (0.04 + c * 0.3) + up - Vector3(0, c * 0.3, 0), a + dir * (c + 0.04) + up, b - dir * (c + 0.04) + up, b - dir * (0.04 + c * 0.3) + up - Vector3(0, c * 0.3, 0), b - dir * 0.04 + up - Vector3(0, c, 0), b - dir * 0.04 + up * 0.5]), r, r, 8)
	m.tube(PackedVector3Array([a + dir * 0.04 + up * 0.55, b - dir * 0.04 + up * 0.55]), 0.03, 0.03, 7)
	var n := maxi(int(round(l / 1.45)), 1)
	for k in n + 1:
		var p := a + dir * lerpf(0.04, l - 0.04, float(k) / n)
		m.tube(PackedVector3Array([p, p + Vector3(0, 1.05 if k > 0 and k < n else 0.6, 0)]), 0.034, 0.034, 7)
		m.cyl(p, 0.075, 0.03, 8)
		m.box(p + Vector3(0, 0.02, 0), Vector3(0.16, 0.03, 0.16), 0.01)
	m.beam(a + Vector3(0, 0.07, 0), b + Vector3(0, 0.07, 0), 0.02, 0.12)
	_solid_line(a, b, 0.1, a.y - 0.05, a.y + 1.08, true)

## Open steel deck with a channel frame round it.
func _deck(x0: float, x1: float, z0: float, z1: float, rusty: bool = false) -> void:
	if x0 > x1:
		var t := x0
		x0 = x1
		x1 = t
	m.use("grate", Color(1.25, 0.85, 0.65) if rusty else Color(0.95, 0.95, 0.98))
	m.quad(Vector3(x0, 0.0, z0), Vector3(x1, 0.0, z0), Vector3(x1, 0.0, z1), Vector3(x0, 0.0, z1))
	m.use("hull", PIPE_R if rusty else BEAM)
	for x: float in [x0, x1]:
		m.box(Vector3(x, -0.09, (z0 + z1) * 0.5), Vector3(0.13, 0.21, absf(z1 - z0)), 0.02)
	for z: float in [z0, z1]:
		m.box(Vector3((x0 + x1) * 0.5, -0.085, z), Vector3(x1 - x0, 0.2, 0.13), 0.02)
	for s: float in [x0, x1]:
		for z: float in [z0, z1]:
			m.box(Vector3(move_toward(s, (x0 + x1) * 0.5, 0.14), 0.012, move_toward(z, (z0 + z1) * 0.5, 0.14)), Vector3(0.24, 0.016, 0.24), 0.005)
	m.use("hull", DARK)
	m.box(Vector3((x0 + x1) * 0.5, -0.2, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.14, 0.09))

## Steps from a deck down to the service floor. `dir` points down the stairs.
func _steps(c: Vector3, dir: Vector3, width: float) -> void:
	var side := dir.cross(Vector3.UP)
	var run := 1.55
	m.push_abs(Transform3D(Basis(side, Vector3.UP, -dir), c))
	for k in 3:
		var z := -0.2 - 0.46 * k
		var y := -0.2 * (k + 1)
		m.use("tread", Color(0.9, 0.9, 0.9))
		m.box(Vector3(0.0, y - 0.02, z - 0.06), Vector3(width - 0.1, 0.05, 0.44), 0.012)
		m.use("paint", Color(0.95, 0.7, 0.12, 0.6))
		m.box(Vector3(0.0, y - 0.02, z - 0.285), Vector3(width - 0.1, 0.054, 0.035))
	m.use("hull", BEAM)
	for s: float in [-1.0, 1.0]:
		m.beam(Vector3(s * width * 0.5, -0.1, 0.0), Vector3(s * width * 0.5, FLOOR + 0.02, -run), 0.06, 0.3, 0.01)
	m.pop()
	ramps.append({"c": c, "dir": dir, "width": width, "run": run})
	var h := width * 0.5
	var f := Vector3(0.0, FLOOR, 0.0)
	hulls.append(PackedVector3Array([c + side * h, c - side * h, c + side * h + dir * run + f, c - side * h + dir * run + f, c + side * h + f, c - side * h + f]))

## Long pipe with collars every `step` metres.
func _pipe(a: Vector3, b: Vector3, r: float, step: float = 2.6) -> void:
	m.tube(PackedVector3Array([a, b]), r, r, 10, false)
	var l := a.distance_to(b)
	var n := int(l / step)
	var d := (b - a) / l
	for k in range(1, n + 1):
		var c := a + d * (step * k - step * 0.4)
		m.tube(PackedVector3Array([c - d * 0.06, c + d * 0.06]), r * 1.22, r * 1.22, 10)

# ---------------------------------------------------------------- floors

func _floors() -> void:
	m.area("floor")
	var za := wz(END_A)
	var zb := wz(END_B)
	# riveted floor plates of the side bays, out to the walls and into the alcoves
	var n := int((za - zb) / 2.1)
	for k in n:
		var z0 := lerpf(za, zb, float(k) / n)
		var z1 := lerpf(za, zb, float(k + 1) / n)
		for side: float in [-1.0, 1.0]:
			var xo := maxf(wall_x(side, z0), wall_x(side, z1))
			var cols := int(ceil((xo - CH) / 2.15))
			for c in cols:
				var xa := lerpf(CH, xo + 0.2, float(c) / cols)
				var xb := lerpf(CH, xo + 0.2, float(c + 1) / cols)
				var mid := Vector3(side * (xa + xb) * 0.5, FLOOR, (z0 + z1) * 0.5)
				m.use("hull", Kit.shade(PLATE, m.rf(0.82, 1.15)))
				m.box(mid + Vector3(0, -0.06 + m.rf(-0.006, 0.0), 0), Vector3(xb - xa - 0.025, 0.12, z0 - z1 - 0.025), 0.018)
				m.use("hull", DARK) # closes the seams between the plates
				m.box(mid + Vector3(0, -0.1, 0), Vector3(xb - xa + 0.03, 0.04, z0 - z1 + 0.03))
				m.use("hull", Kit.shade(PLATE, 0.95))
				m.push_abs(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), mid))
				for s: float in [-1.0, 1.0]:
					_rivets(Vector3((xa - xb) * 0.5 + 0.1, s * ((z0 - z1) * 0.5 - 0.1), 0.0), Vector3((xb - xa) * 0.5 - 0.1, s * ((z0 - z1) * 0.5 - 0.1), 0.0), 0.42, 0.024)
				m.pop()
	# open channels on both sides of the walkway: grating over a deep trench full of pipes and glowing resin
	for side: float in [-1.0, 1.0]:
		var z := za
		while z > zb + 0.1:
			var z2 := maxf(z - 2.4, zb)
			m.use("grate", Color(0.8, 0.8, 0.85))
			var xa := minf(side * DECK, side * CH)
			var xb := maxf(side * DECK, side * CH)
			m.quad(Vector3(xa, FLOOR, z), Vector3(xb, FLOOR, z), Vector3(xb, FLOOR, z2), Vector3(xa, FLOOR, z2))
			m.use("hull", BEAM)
			m.box(Vector3((xa + xb) * 0.5, FLOOR - 0.06, z2), Vector3(CH - DECK, 0.14, 0.1), 0.01)
			m.box(Vector3(side * (DECK + 0.1), PIT + 1.1, z2), Vector3(0.16, 2.2, 0.16), 0.02)
			z = z2
		m.use("hull", DARK)
		m.box(Vector3(side * (CH + 0.03), (FLOOR + PIT) * 0.5, (za + zb) * 0.5), Vector3(0.1, FLOOR - PIT, za - zb))
		for k in 3:
			var r: float = [0.2, 0.13, 0.16][k]
			var px := side * (DECK + 0.22 + 0.36 * k)
			m.use("hull", PIPE_R if k == 1 else PIPE)
			_pipe(Vector3(px, PIT + 0.45 + 0.12 * (k % 2), za), Vector3(px, PIT + 0.45 + 0.12 * (k % 2), zb), r, 3.1)
	m.use("goo", Color(0.06, 0.95, 0.3, 0.0))
	var nu := 60
	var pts := PackedVector3Array()
	for i in nu + 1:
		for j in 9:
			pts.append(Vector3(lerpf(CH, -CH, j / 8.0), PIT + 0.08 + m.rf(0.0, 0.28), lerpf(za, zb, float(i) / nu)))
	m.patch(pts, nu, 8)
	_solid(Vector3(-14.5, FLOOR - 1.0, za + 2.0), Vector3(14.5, FLOOR, zb - 3.0))

# ---------------------------------------------------------------- walkway

func _walkway() -> void:
	m.area("walk")
	var stops := [262.0, 330.0, 390.0, 452.0, 577.0, 645.0, 710.0, 776.0, 903.0, 968.0, 1030.0]
	var after := [1290.0, 1355.0, 1422.0, 1547.0, 1615.0, 1682.0]
	for list: Array in [stops, after]:
		for k in list.size() - 1:
			_deck(-DECK, DECK, wz(list[k]), wz(list[k + 1]), list[k] == 776.0 or list[k] == 452.0 or list[k] == 1422.0)
	_deck_solid(-DECK - 0.06, DECK + 0.06, wz(262.0), wz(1030.0))
	_deck_solid(-DECK - 0.06, DECK + 0.06, wz(1290.0), wz(1682.0))
	# girders, hazard paint and the pink marker strips along the edges
	for side: float in [-1.0, 1.0]:
		for seg: Array in [[262.0, 1030.0], [1290.0, 1682.0]]:
			var z0 := wz(seg[0])
			var z1 := wz(seg[1])
			m.use("hull", BEAM)
			m.box(Vector3(side * (DECK + 0.05), -0.3, (z0 + z1) * 0.5), Vector3(0.1, 0.44, z0 - z1), 0.012)
			for y: float in [-0.1, -0.52]:
				m.box(Vector3(side * (DECK + 0.1), y, (z0 + z1) * 0.5), Vector3(0.24, 0.05, z0 - z1), 0.01)
			var px: float = seg[0] + 24.0
			var k := 0
			while px < seg[1] - 20.0:
				if not _is_open(px, 14.0):
					if k % 2 == 0:
						m.use("pink", Color(1, 1, 1))
						m.box(Vector3(side * (DECK + 0.13), -0.055, wz(px)), Vector3(0.1, 0.035, 0.85), 0.008)
						m.use("hull", DARK)
						m.box(Vector3(side * (DECK + 0.13), -0.075, wz(px)), Vector3(0.15, 0.035, 0.95), 0.008)
						if k % 4 == 0:
							strips.append(Vector3(side * (DECK + 0.25), 0.0, wz(px)))
					else:
						var f := _face(Vector3(side * (DECK + 0.102), -0.3, wz(px) - side * 0.65), Vector3(side * (DECK + 0.102), -0.3, wz(px) + side * 0.65))
						# the girder faces away from the walkway, so the frame is turned round
						m.pop()
						_face(Vector3(side * (DECK + 0.102), -0.3, wz(px) + side * 0.65), Vector3(side * (DECK + 0.102), -0.3, wz(px) - side * 0.65))
						_stripes(0.0, -0.13, f, 0.13, 0.004)
						m.pop()
				px += 33.0
				k += 1
	# handrails exactly where the picture has them
	for r: Array in [[-1.0, 262.0, 446.0], [-1.0, 581.0, 768.0], [-1.0, 907.0, 1028.0], [-1.0, 1292.0, 1416.0], [-1.0, 1551.0, 1680.0], [1.0, 262.0, 448.0], [1.0, 581.0, 770.0], [1.0, 907.0, 1028.0], [1.0, 1292.0, 1418.0], [1.0, 1551.0, 1680.0]]:
		_rail(Vector3(r[0] * (DECK - 0.04), 0.0, wz(r[1])), Vector3(r[0] * (DECK - 0.04), 0.0, wz(r[2])))
	# steps down into the bays opposite each side walkway
	_steps(Vector3(-DECK - 0.1, 0.0, wz(514.0)), Vector3.LEFT, 3.0)
	_steps(Vector3(DECK + 0.1, 0.0, wz(839.0)), Vector3.RIGHT, 3.0)
	_steps(Vector3(-DECK - 0.1, 0.0, wz(1484.0)), Vector3.LEFT, 3.0)

func _is_open(px: float, pad: float) -> bool:
	for r: Array in [[452.0, 577.0], [776.0, 903.0], [1422.0, 1547.0]]:
		if px > r[0] - pad and px < r[1] + pad:
			return true
	return false

# ---------------------------------------------------------------- platforms

## Rectangle in (x, z) with its corners cut; cut = chamfer at (x0,z0) (x1,z0) (x1,z1) (x0,z1).
func _cut_poly(x0: float, x1: float, z0: float, z1: float, cut: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	var c := [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]
	for k in 4:
		var q: Vector2 = c[k]
		var e: float = cut[k]
		if e <= 0.0:
			p.append(q)
			continue
		p.append(q.move_toward(c[(k + 3) % 4], e))
		p.append(q.move_toward(c[(k + 1) % 4], e))
	return p

## Tread-plate deck over an outline in (x, z), with a riveted rim.
func _plate_deck(poly: PackedVector2Array) -> void:
	var loc := PackedVector2Array()
	for q in poly:
		loc.append(Vector2(q.x, -q.y))
	m.push_abs(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO))
	m.use("tread", Color(0.95, 0.95, 0.95))
	m.prism(loc, -0.1, 0.0, 0.02)
	m.pop()
	decks.append(poly)
	var hull := PackedVector3Array()
	m.use("hull", BEAM)
	for k in poly.size():
		var a := poly[k]
		var b := poly[(k + 1) % poly.size()]
		m.beam(Vector3(a.x, -0.14, a.y), Vector3(b.x, -0.14, b.y), 0.16, 0.26, 0.02)
		m.beam(Vector3(a.x, -0.55, a.y), Vector3(b.x, -0.55, b.y), 0.06, 0.6)
		hull.append(Vector3(a.x, 0.0, a.y))
		hull.append(Vector3(a.x, FLOOR, a.y))
	hulls.append(hull)

func _host_platform() -> void:
	m.area("platform")
	var c := Vector3(0.0, 0.0, wz(PLAT.x))
	var r := PLAT_R
	_plate_deck(_cut_poly(-r, r, c.z + r, c.z - r, [PLAT_CUT, PLAT_CUT, PLAT_CUT, PLAT_CUT]))
	var i := r - 0.1
	var k := r - PLAT_CUT - 0.06
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_rail(c + Vector3(sx * i, 0, sz * k), c + Vector3(sx * k, 0, sz * i))
			_rail(c + Vector3(sx * k, 0, sz * i), c + Vector3(sx * (DECK + 0.1), 0, sz * i))
			_rail(c + Vector3(sx * i, 0, sz * k), c + Vector3(sx * i, 0, sz * 2.35))
			_floor_stripes(c + Vector3(sx * (k + i) * 0.5 - sx * 0.35, 0.006, sz * (k + i) * 0.5 - sz * 0.35), 1.7, 0.26, sx * sz * PI * 0.25)
		_steps(c + Vector3(sx * (r + 0.08), 0, 0), Vector3(sx, 0, 0), 3.6)

func _end_platforms() -> void:
	m.area("platform")
	var yel := Color(0.95, 0.68, 0.1, 0.6)
	var w := wx(1115.0)
	var za := wz(END_A) + 0.2
	var z0 := wz(262.0)
	_plate_deck(_cut_poly(-w, w, za, z0, [0.0, 0.0, 1.1, 1.1]))
	for s: float in [-1.0, 1.0]:
		_rail(Vector3(s * (w - 0.08), 0, za - 0.3), Vector3(s * (w - 0.08), 0, z0 + 1.1), yel, "paint")
		_rail(Vector3(s * (w - 0.08), 0, z0 + 1.1), Vector3(s * (w - 1.1), 0, z0 + 0.08), yel, "paint")
		_rail(Vector3(s * (w - 1.1), 0, z0 + 0.08), Vector3(s * (DECK + 0.02), 0, z0 + 0.08), yel, "paint")
	_floor_stripes(Vector3(0, 0.006, wz(186.0)), 4.4, 0.34, 0.0)
	var zb := wz(END_B) - 0.2
	z0 = wz(1682.0)
	w = wx(1095.0)
	_plate_deck(_cut_poly(-w, w, zb, z0, [0.0, 0.0, 0.9, 0.9]))
	for s: float in [-1.0, 1.0]:
		_rail(Vector3(s * (w - 0.08), 0, zb + 1.7), Vector3(s * (w - 0.08), 0, z0 - 0.9))
		_rail(Vector3(s * (w - 0.08), 0, z0 - 0.9), Vector3(s * (w - 0.9), 0, z0 - 0.08))
		_rail(Vector3(s * (w - 0.9), 0, z0 - 0.08), Vector3(s * (DECK + 0.02), 0, z0 - 0.08))
		# hydraulic door rams
		var a := Vector3(s * 4.35, 0.45, wz(1728.0))
		var b := Vector3(s * 3.3, 1.15, wz(1782.0))
		m.use("hull", PIPE)
		m.box(a + Vector3(0, -0.2, 0), Vector3(0.7, 0.5, 0.7), 0.05)
		m.tube(PackedVector3Array([a, a.lerp(b, 0.55)]), 0.2, 0.2, 14)
		m.tube(PackedVector3Array([a.lerp(b, 0.5), a.lerp(b, 0.58)]), 0.235, 0.235, 14)
		m.use("chrome", Color(0.8, 0.8, 0.82))
		m.tube(PackedVector3Array([a.lerp(b, 0.55), b]), 0.1, 0.1, 12)
		_solid(a - Vector3(0.35, 0.45, 0.35), a + Vector3(0.35, 0.6, 0.35))
	_floor_stripes(Vector3(0, 0.006, wz(1752.0)), 4.6, 0.34, 0.0)

func _bays() -> void:
	m.area("bays")
	for b: Array in BAYS:
		var s: float = b[0]
		var z0 := wz(b[1])
		var z1 := wz(b[2])
		for k in 3:
			_deck(s * lerpf(DECK + 0.1, HW, k / 3.0), s * lerpf(DECK + 0.1, HW, (k + 1) / 3.0), z0, z1)
		_deck_solid(s * DECK, s * (HW + 0.2), z0, z1)
		m.use("hull", BEAM)
		for z: float in [z0, z1]:
			m.box(Vector3(s * (DECK + HW) * 0.5, -0.45, z), Vector3(HW - DECK, 0.7, 0.07), 0.01)
		# steps off both flanks, through the gap between the bulkhead and the walkway
		_steps(Vector3(s * (CH + 0.1), 0.0, z0 + 0.08), Vector3(0, 0, 1), 2.1)
		_steps(Vector3(s * (CH + 0.1), 0.0, z1 - 0.08), Vector3(0, 0, -1), 2.1)
	for p: Array in PARTITIONS:
		var s: float = p[0]
		var z := wz(p[1])
		var y1 := PART_TOP
		var x0 := s * PART_IN
		var x1 := s * (HW + 0.1)
		for f: float in [1.0, -1.0]:
			var xa := minf(x0, x1) if f > 0.0 else maxf(x0, x1)
			var xb := maxf(x0, x1) if f > 0.0 else minf(x0, x1)
			var l := _face(Vector3(xa, 0.0, z + f * 0.07), Vector3(xb, 0.0, z + f * 0.07))
			m.use("hull", WALL2)
			for k in 3:
				_panel(l * k / 3.0, FLOOR, l * (k + 1) / 3.0, 0.35)
				_panel(l * k / 3.0, 0.35, l * (k + 1) / 3.0, y1 - 0.06)
			_stripes(0.25, 0.22, l - 0.25, 0.46, 0.05)
			m.pop()
		m.use("hull", RIB)
		m.box(Vector3((x0 + x1) * 0.5, y1, z), Vector3(absf(x1 - x0) + 0.1, 0.16, 0.36), 0.03)
		m.box(Vector3(x0, (FLOOR + y1) * 0.5, z), Vector3(0.28, y1 - FLOOR + 0.2, 0.4), 0.04)
		m.box(Vector3(x0, FLOOR + 0.12, z), Vector3(0.5, 0.24, 0.62), 0.04)
		_solid(Vector3(x0 - s * 0.1, FLOOR, z - 0.17), Vector3(x1, y1 + 0.06, z + 0.17))

# ---------------------------------------------------------------- shell

func _wall_run(side: float, pa: float, pb: float, wins: Array) -> void:
	var a := Vector3(side * HW, 0.0, wz(pa if side < 0.0 else pb))
	var b := Vector3(side * HW, 0.0, wz(pb if side < 0.0 else pa))
	var w: Array = []
	for q: Array in wins:
		var u0 := absf(wz(q[0]) - a.z)
		var u1 := absf(wz(q[1]) - a.z)
		w.append([minf(u0, u1), maxf(u0, u1), 0.62, 2.5])
	_wall(a, b, FLOOR, YH, w)
	_solid_line(a + Vector3(side * 0.5, 0, 0), b + Vector3(side * 0.5, 0, 0), 1.0, FLOOR, YH + 0.4)

## Plated wall between two floor points with riveted windows cut in ([u0, u1, v0, v1]).
func _wall(a: Vector3, b: Vector3, y0: float, y1: float, wins: Array, seam: float = 2.2) -> void:
	var l := _face(a, b)
	var us: Array[float] = [0.0, l]
	for q: Array in wins:
		us.append(q[0])
		us.append(q[1])
	us.sort()
	var all: Array[float] = [us[0]]
	for k in us.size() - 1:
		var mid := (us[k] + us[k + 1]) * 0.5
		var n := maxi(int(round((us[k + 1] - us[k]) / seam)), 1)
		for q: Array in wins:
			if mid > q[0] and mid < q[1]:
				n = 1
		for j in range(1, n + 1):
			all.append(lerpf(us[k], us[k + 1], float(j) / n))
	for k in all.size() - 1:
		var u0 := all[k]
		var u1 := all[k + 1]
		if u1 - u0 < 0.02:
			continue
		var win: Array = []
		for q: Array in wins:
			if (u0 + u1) * 0.5 > q[0] and (u0 + u1) * 0.5 < q[1]:
				win = q
		m.use("hull", Kit.shade(WALL2, m.rf(0.88, 1.1)))
		_panel(u0, y0, u1, 0.55, 0.07)
		m.use("hull", Kit.shade(WALL, m.rf(0.86, 1.12)))
		if win.is_empty():
			_panel(u0, 0.55, u1, 2.62)
		else:
			_panel(u0, 0.55, u1, win[2], 0.04, false)
			_panel(u0, win[3], u1, 2.62, 0.04, false)
		_panel(u0, 2.62, u1, y1)
	for q: Array in wins:
		_window(q[0], q[1], q[2], q[3])
	m.pop()

func _round_rect(u0: float, u1: float, v0: float, v1: float, r: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	var cs := [Vector2(u1 - r, v1 - r), Vector2(u0 + r, v1 - r), Vector2(u0 + r, v0 + r), Vector2(u1 - r, v0 + r)]
	for k in 4:
		var c: Vector2 = cs[k]
		for j in 6:
			var a := PI * 0.5 * (k + j / 5.0)
			p.append(c + Vector2(cos(a), sin(a)) * r)
	return p

## Riveted window ring with what is left of the glass.
func _window(u0: float, u1: float, v0: float, v1: float) -> void:
	var o := _round_rect(u0 - 0.2, u1 + 0.2, v0 - 0.2, v1 + 0.2, 0.42)
	var i := _round_rect(u0 + 0.04, u1 - 0.04, v0 + 0.04, v1 - 0.04, 0.28)
	m.use("hull", RIB)
	var n := o.size()
	for k in n:
		var a := o[k]
		var b := o[(k + 1) % n]
		var c := i[(k + 1) % n]
		var d := i[k]
		m.quad(Vector3(a.x, a.y, 0.15), Vector3(b.x, b.y, 0.15), Vector3(c.x, c.y, 0.15), Vector3(d.x, d.y, 0.15))
		m.quad(Vector3(a.x, a.y, 0.0), Vector3(b.x, b.y, 0.0), Vector3(b.x, b.y, 0.15), Vector3(a.x, a.y, 0.15))
		m.quad(Vector3(c.x, c.y, -0.25), Vector3(d.x, d.y, -0.25), Vector3(d.x, d.y, 0.15), Vector3(c.x, c.y, 0.15))
		if a.distance_to(b) > 0.05:
			_rivets(Vector3((a.x + d.x) * 0.5, (a.y + d.y) * 0.5, 0.15), Vector3((b.x + c.x) * 0.5, (b.y + c.y) * 0.5, 0.15), 0.26, 0.026)
	var loop := PackedVector3Array()
	for k in n + 1:
		loop.append(Vector3(i[k % n].x, i[k % n].y, 0.13))
	m.tube(loop, 0.035, 0.035, 5, false)
	m.use("glass", Color(0.5, 0.62, 0.68, 0.5))
	var ctr := Vector2((u0 + u1) * 0.5, (v0 + v1) * 0.5)
	for k in n:
		var a := i[k]
		var b := i[(k + 1) % n]
		var parts := maxi(int(a.distance_to(b) / 0.3), 1)
		for j in parts:
			if m.chance(0.14):
				continue
			var p := a.lerp(b, float(j) / parts)
			var q := a.lerp(b, float(j + 1) / parts)
			var mid := (p + q) * 0.5
			var tip := mid + (ctr - mid).normalized().rotated(m.rf(-0.5, 0.5)) * m.rf(0.12, 0.62)
			m.tri(Vector3(p.x, p.y, -0.06), Vector3(q.x, q.y, -0.06), Vector3(tip.x, tip.y, -0.06 + m.rf(-0.02, 0.02)))

func _arc(t: float, inset: float = 0.0) -> Vector2:
	return Vector2(HW - RX + cos(t) * (RX - inset), YH + sin(t) * (RY - inset))

func _walls() -> void:
	m.area("walls")
	_wall_run(-1.0, END_A, 345.0, [[176.0, 262.0]])
	_wall_run(-1.0, 682.0, END_B, [[948.0, 1020.0], [1085.0, 1245.0], [1600.0, 1700.0]])
	_wall_run(1.0, END_A, 668.0, [[176.0, 276.0]])
	_wall_run(1.0, 1003.0, END_B, [[1085.0, 1240.0], [1620.0, 1710.0]])
	# arch above the walls; over an alcove it starts higher, above the lintel
	var low := asin((ALCOVE_ROOF - YH) / RY)
	for r: Array in [[-1.0, END_A, 345.0, 0.0], [-1.0, 345.0, 682.0, low], [-1.0, 682.0, END_B, 0.0], [1.0, END_A, 668.0, 0.0], [1.0, 668.0, 1003.0, low], [1.0, 1003.0, END_B, 0.0]]:
		var side: float = r[0]
		var za := wz(r[1])
		var zb := wz(r[2])
		var seg := 8
		var n := maxi(int((za - zb) / 2.4), 1)
		var pts := PackedVector3Array()
		for i in n + 1:
			for j in seg + 1:
				var c := _arc(lerpf(r[3], PI * 0.5, float(j) / seg))
				pts.append(Vector3(side * c.x, c.y, lerpf(za, zb, float(i) / n)))
		m.use("hull", WALL2)
		m.patch(pts, n, seg, Vector2.ONE, side > 0.0)
		m.use("hull", WALL)
		for t: float in ([0.4, 0.98] if r[3] == 0.0 else [0.98]):
			var c := _arc(t, 0.02)
			m.beam(Vector3(side * c.x, c.y, za), Vector3(side * c.x, c.y, zb), 0.06, 0.2)
		for j in 4:
			var p := _arc(lerpf(r[3], PI * 0.5, j / 4.0))
			var q := _arc(lerpf(r[3], PI * 0.5, (j + 1) / 4.0))
			var d := (q - p).normalized()
			var out := Vector2(d.y, -d.x) * 0.35
			var mid := (p + q) * 0.5 + out
			solids.append({"xf": Transform3D(Basis(Vector3(0, 0, 1), atan2(d.y, side * d.x)), Vector3(side * mid.x, mid.y, (za + zb) * 0.5)), "size": Vector3(p.distance_to(q) + 0.1, 0.7, za - zb)})

func _alcoves() -> void:
	m.area("alcoves")
	for a: Array in ALCOVES:
		var s: float = a[0]
		var pts := [Vector3(s * HW, 0, wz(a[4])), Vector3(s * a[1], 0, wz(a[2])), Vector3(s * a[1], 0, wz(a[3])), Vector3(s * HW, 0, wz(a[5]))]
		if s > 0.0:
			pts.reverse()
		for k in 3:
			var p: Vector3 = pts[k]
			var q: Vector3 = pts[k + 1]
			var wins: Array = []
			if k == 1:
				var u := absf(wz(a[6]) - p.z)
				var v := absf(wz(a[7]) - p.z)
				wins = [[minf(u, v), maxf(u, v), 0.55, 2.55]]
			_wall(p, q, FLOOR, ALCOVE_ROOF + 0.12, wins)
			var out := (q - p).normalized().cross(Vector3.UP) * -0.5
			_solid_line(p + out, q + out, 1.0, FLOOR, ALCOVE_ROOF)
			m.use("hull", RIB)
			if k > 0:
				m.box(Vector3(p.x - s * 0.1, (FLOOR + ALCOVE_ROOF) * 0.5, p.z), Vector3(0.42, ALCOVE_ROOF - FLOOR, 0.42), 0.05)
		m.use("hull", WALL2)
		var y := ALCOVE_ROOF
		var r0: Vector3 = pts[0] + Vector3(-s * 0.5, y, 0)
		var r1: Vector3 = pts[1] + Vector3(0, y, 0)
		var r2: Vector3 = pts[2] + Vector3(0, y, 0)
		var r3: Vector3 = pts[3] + Vector3(-s * 0.5, y, 0)
		m.quad(r0, r1, r2, r3)
		_solid(Vector3(s * (HW - 0.3), y, r0.z), Vector3(s * (a[1] + 0.5), y + 0.6, r3.z))
		m.use("hull", RIB)
		for t: float in [0.2, 0.5, 0.8]:
			m.beam(r0.lerp(r3, t) + Vector3(0, -0.1, 0), r1.lerp(r2, t) + Vector3(0, -0.1, 0), 0.22, 0.24, 0.03)
		# heavy lintel where the bay meets the car
		m.beam(Vector3(s * (HW - 0.38), y - 0.02, wz(a[4])), Vector3(s * (HW - 0.38), y - 0.02, wz(a[5])), 0.4, 0.46, 0.05)
		m.use("hull", PIPE)
		for k in 3:
			_pipe(Vector3(s * (a[1] - 0.25 - 0.28 * k), y - 0.34, wz(a[2])), Vector3(s * (a[1] - 0.25 - 0.28 * k), y - 0.34, wz(a[3])), 0.1)

func _ribs() -> void:
	m.area("ribs")
	for side: float in [-1.0, 1.0]:
		for px: float in (RIBS if side < 0.0 else RIBS_R):
			_rib(side, wz(px), px == 905.0 or px == 1040.0)

## Wide riveted half frame from the floor over the arch to the middle of the roof.
func _rib(side: float, z: float, slim: bool = false) -> void:
	var w := 0.2 if slim else 0.31
	var d := 0.24 if slim else 0.34
	var pts := PackedVector2Array([Vector2(HW, FLOOR), Vector2(HW, YH)])
	for k in range(1, 9):
		pts.append(_arc(PI * 0.5 * k / 8.0))
	pts.append(Vector2(0.0, TOP))
	var inn := PackedVector2Array()
	for k in pts.size():
		var t := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
		inn.append(pts[k] + Vector2(-t.y, t.x) * d)
	m.use("hull", RIB)
	for k in pts.size() - 1:
		var a := inn[k]
		var b := inn[k + 1]
		var oa := pts[k]
		var ob := pts[k + 1]
		var c := [Vector3(side * a.x, a.y, z + w), Vector3(side * b.x, b.y, z + w), Vector3(side * b.x, b.y, z - w), Vector3(side * a.x, a.y, z - w)]
		var oc := [Vector3(side * oa.x, oa.y, z + w), Vector3(side * ob.x, ob.y, z + w), Vector3(side * ob.x, ob.y, z - w), Vector3(side * oa.x, oa.y, z - w)]
		if side < 0.0:
			m.quad(c[3], c[2], c[1], c[0])
			m.quad(c[0], c[1], oc[1], oc[0])
			m.quad(oc[3], oc[2], c[2], c[3])
		else:
			m.quad(c[0], c[1], c[2], c[3])
			m.quad(oc[0], oc[1], c[1], c[0])
			m.quad(c[3], c[2], oc[2], oc[3])
		# raised lips and rivets along both edges
		for e: float in [-1.0, 1.0]:
			m.beam(Vector3(side * a.x, a.y, z + e * (w - 0.03)), Vector3(side * b.x, b.y, z + e * (w - 0.03)), 0.06, 0.07)
		if slim:
			continue
		var n := maxi(int(a.distance_to(b) / 0.4), 1)
		var dir := Vector3(side * (b.x - a.x), b.y - a.y, 0).normalized()
		var nn := Vector3(-side * (b.y - a.y), b.x - a.x, 0).normalized()
		if side < 0.0:
			nn = Vector3(b.y - a.y, b.x - a.x, 0).normalized()
		for j in n:
			for e: float in [-0.5, 0.5]:
				var p := Vector3(side * a.x, a.y, z + e * w * 1.05).lerp(Vector3(side * b.x, b.y, z + e * w * 1.05), (j + 0.5) / n)
				m.push_abs(Transform3D(Basis(dir, nn, dir.cross(nn)), p))
				m.lathe(PackedVector2Array([Vector2(0.034, -0.01), Vector2(0.028, 0.016), Vector2(0.0, 0.026)]), 6)
				m.pop()
	# foot plate
	m.box(Vector3(side * (HW - d * 0.7), FLOOR + 0.3, z), Vector3(d * 1.7, 0.6, w * 2.0 + 0.16), 0.05)

func _roof() -> void:
	m.area("roof")
	var za := wz(END_A)
	var zb := wz(END_B)
	var hx := HW - RX
	var n := 24
	for k in n:
		var z0 := lerpf(za, zb, float(k) / n)
		var z1 := lerpf(za, zb, float(k + 1) / n)
		for c in 4:
			var x0 := lerpf(-hx, hx, c / 4.0)
			var x1 := lerpf(-hx, hx, (c + 1) / 4.0)
			var mx := (x0 + x1) * 0.5
			var mz := (z0 + z1) * 0.5
			m.use("hull", Kit.shade(WALL2, m.rf(0.8, 1.05)))
			m.box(Vector3(mx, TOP + 0.08, mz), Vector3(x1 - x0 - 0.03, 0.16, z0 - z1 - 0.03), 0.02)
			if (c == 1 or c == 2) and (k + c) % 3 == 0:
				# slatted vent
				m.use("hull", BEAM)
				m.box(Vector3(mx, TOP - 0.03, mz), Vector3(1.7, 0.08, 1.35), 0.02)
				m.use("hull", DARK)
				m.box(Vector3(mx, TOP - 0.075, mz), Vector3(1.5, 0.02, 1.15))
				m.use("hull", WALL)
				for j in 9:
					m.at(Vector3(mx, TOP - 0.1, mz - 0.5 + j * 0.125), 0.0, 0.6)
					m.box(Vector3.ZERO, Vector3(1.48, 0.015, 0.1))
					m.pop()
		m.use("hull", RIB)
		m.box(Vector3(0, TOP - 0.1, z0), Vector3(hx * 2.0, 0.2, 0.13), 0.02)
	m.use("hull", DARK) # dark ceiling above the plates, so no sky shows through the seams
	m.box(Vector3(0, TOP + 0.3, (za + zb) * 0.5), Vector3(hx * 2.0 + 1.0, 0.4, za - zb + 2.4))
	_solid(Vector3(-hx - 0.3, TOP, za + 1.0), Vector3(hx + 0.3, TOP + 0.6, zb - 1.0))
	# pipe bundles and brackets
	for q: Array in [[-2.9, 0.15, PIPE], [-3.35, 0.11, PIPE_R], [-3.7, 0.11, PIPE], [2.95, 0.16, PIPE], [3.42, 0.12, PIPE], [3.8, 0.1, PIPE_R], [-5.5, 0.13, PIPE], [-5.85, 0.1, PIPE_R], [5.55, 0.14, PIPE], [5.95, 0.1, PIPE], [1.0, 0.07, PIPE_R], [-1.1, 0.06, PIPE]]:
		m.use("hull", q[2])
		_pipe(Vector3(q[0], TOP - 0.33 - q[1], za), Vector3(q[0], TOP - 0.33 - q[1], zb), q[1], 3.3)
	m.use("hull", BEAM)
	var z := za - 1.4
	while z > zb + 1.0:
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(s * 3.35, TOP - 0.7, z), Vector3(1.35, 0.05, 0.14), 0.01)
			m.box(Vector3(s * 4.0, TOP - 0.45, z), Vector3(0.06, 0.55, 0.14))
			m.box(Vector3(s * 2.7, TOP - 0.45, z), Vector3(0.06, 0.55, 0.14))
		z -= 3.0
	# wall bundles, broken by the alcoves
	for run: Array in [[-1.0, END_A, 345.0], [-1.0, 682.0, END_B], [1.0, END_A, 668.0], [1.0, 1003.0, END_B]]:
		for k in 4:
			m.use("hull", [PIPE, PIPE_R, PIPE, PIPE][k])
			var r: float = [0.1, 0.075, 0.1, 0.07][k]
			var y := 2.78 + 0.24 * k
			var x := HW - 0.16 - (0.0 if y < YH else 0.05)
			_pipe(Vector3(run[0] * x, y, wz(run[1])), Vector3(run[0] * x, y, wz(run[2])), r, 2.7 + 0.2 * k)
	# slack cables
	for k in 26:
		var px := m.rf(180.0, 1740.0)
		var a := Vector3(m.rf(-4.5, 4.5), TOP - 0.4, wz(px))
		var b := a + Vector3(m.rf(-3.0, 3.0), m.rf(-0.1, 0.1), m.rf(-3.4, 3.4))
		if a.distance_to(b) > 1.5 and absf(px - PLAT.x) > 130.0:
			m.cable(a, b, m.rf(0.25, 0.7), m.rf(0.018, 0.035), 14, Color(0.05, 0.045, 0.045))
	for p: float in [300.0, 514.0, 720.0, 905.0, 1350.0, 1484.0, 1640.0]:
		lamps.append(Vector3(0.0, TOP - 0.2, wz(p)))

# ---------------------------------------------------------------- bulkheads

func _octagon(w: float, h: float, c: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-w + c, 0), Vector2(w - c, 0), Vector2(w, c), Vector2(w, h - c), Vector2(w - c, h), Vector2(-w + c, h), Vector2(-w, h - c), Vector2(-w, c)])

func _end_walls() -> void:
	for e in 2:
		m.area("ends")
		var exit := e == 1
		var z := wz(END_B if exit else END_A)
		var s := 1.0 if exit else -1.0      # local X to world X
		_wall(Vector3(-s * 6.4, 0, z), Vector3(s * 6.4, 0, z), FLOOR, TOP, [], 2.13)
		_solid(Vector3(-7.0, FLOOR, z), Vector3(7.0, TOP, z - s))
		for q: float in [-1.0, 1.0]:
			var c := Vector3(q * 6.4, 0, z)
			var d := Vector3(q * (HW + 0.05), 0, z + s * 1.05)
			if q * s < 0.0:
				_wall(d, c, FLOOR, TOP, [], 1.8)
			else:
				_wall(c, d, FLOOR, TOP, [], 1.8)
			_solid_line(c, d, 0.3, FLOOR, TOP)
		_door(Vector3(0, 0, z), s, exit)

## Octagonal blast door in its frame. The exit leaves are their own meshes so they can slide apart.
func _door(c: Vector3, s: float, exit: bool) -> void:
	m.push_abs(Transform3D(Basis(Vector3(s, 0, 0), Vector3.UP, Vector3(0, 0, s)), c))
	var w := DOOR_W
	var h := DOOR_H
	m.use("doorglow" if exit else "hull", Color(1, 1, 1) if exit else DARK)
	m.prism(_octagon(w, h, 0.6), 0.0, 0.07)
	var o := _octagon(w + 0.42, h + 0.36, 0.95)
	var i := _octagon(w, h, 0.72)
	m.use("hull", RIB if exit else Color(0.5, 0.46, 0.34, 0.7))
	for k in range(1, 8):
		var p := o[k]
		var q := o[(k + 1) % 8]
		var r := i[(k + 1) % 8]
		var t := i[k]
		m.quad(Vector3(p.x, p.y, 0.5), Vector3(q.x, q.y, 0.5), Vector3(r.x, r.y, 0.5), Vector3(t.x, t.y, 0.5))
		m.quad(Vector3(p.x, p.y, 0.04), Vector3(q.x, q.y, 0.04), Vector3(q.x, q.y, 0.5), Vector3(p.x, p.y, 0.5))
		m.quad(Vector3(r.x, r.y, 0.04), Vector3(t.x, t.y, 0.04), Vector3(t.x, t.y, 0.5), Vector3(r.x, r.y, 0.5))
		_rivets(Vector3((p.x + t.x) * 0.5, (p.y + t.y) * 0.5, 0.5), Vector3((q.x + r.x) * 0.5, (q.y + r.y) * 0.5, 0.5), 0.34, 0.034)
	# housings the leaves slide into, with hazard paint
	for q: float in [-1.0, 1.0]:
		m.use("hull", WALL)
		m.box(Vector3(q * (w + 1.05), 1.85, 0.46), Vector3(1.3, 3.7, 0.2), 0.03)
		m.box(Vector3(q * (w + 1.68), 1.85, 0.26), Vector3(0.1, 3.7, 0.44), 0.02)
		_stripes(q * (w + 0.78) - 0.16, 0.75, q * (w + 0.78) + 0.16, 2.95, 0.572, true)
	_stripes(-0.75, h + 0.1, 0.75, h + 0.28, 0.512)
	m.use("hull", WALL2)
	m.box(Vector3(0, h + 0.78, 0.3), Vector3(1.9, 0.34, 0.5), 0.05)
	m.use("doorlight" if exit else "lampglow", Color(1, 1, 1))
	m.box(Vector3(0, h + 0.76, 0.56), Vector3(1.5, 0.13, 0.05), 0.02)
	# control boxes, conduits, junction boxes
	for q: float in [-1.0, 1.0]:
		var bx := q * (w + 2.15)
		m.use("hull", WALL)
		m.box(Vector3(bx, 1.55, 0.16), Vector3(0.42, 0.78, 0.24), 0.03)
		m.box(Vector3(bx + q * 0.75, 2.4, 0.14), Vector3(0.7, 1.0, 0.2), 0.03)
		m.box(Vector3(bx + q * 0.9, 4.35, 0.14), Vector3(0.85, 0.7, 0.2), 0.03)
		m.use("doorlight" if exit else "lampglow", Color(1, 1, 1))
		m.box(Vector3(bx, 1.75, 0.29), Vector3(0.2, 0.14, 0.03), 0.01)
		m.use("hull", DARK)
		m.box(Vector3(bx, 1.45, 0.285), Vector3(0.26, 0.2, 0.02), 0.005)
		m.use("hull", PIPE_R)
		m.tube(PackedVector3Array([Vector3(bx, 1.95, 0.14), Vector3(bx, 3.4, 0.14), Vector3(bx - q * 0.12, 3.75, 0.14), Vector3(bx - q * 0.5, 4.2, 0.14), Vector3(q * 1.0, 4.5, 0.2)]), 0.045, 0.045, 7)
		m.use("hull", PIPE)
		m.tube(PackedVector3Array([Vector3(bx + q * 0.2, 1.2, 0.14), Vector3(bx + q * 0.2, -0.7, 0.14)]), 0.05, 0.05, 7)
		m.tube(PackedVector3Array([Vector3(bx + q * 0.75, 1.9, 0.14), Vector3(bx + q * 0.75, 0.4, 0.14), Vector3(bx + q * 1.5, 0.3, 0.14)]), 0.06, 0.06, 7)
		m.tube(PackedVector3Array([Vector3(bx + q * 0.9, 4.7, 0.14), Vector3(bx + q * 0.9, TOP, 0.14)]), 0.07, 0.07, 7)
	m.pop()
	# the two leaves; the exit pair is built at the origin and placed by the car
	for q: float in [-1.0, 1.0]:
		m.area(("door_l" if q < 0.0 else "door_r") if exit else "ends")
		m.push_abs(Transform3D.IDENTITY if exit else Transform3D(Basis(Vector3(s, 0, 0), Vector3.UP, Vector3(0, 0, s)), c))
		m.use("hull", Color(0.45, 0.46, 0.43, 0.6) if exit else Color(0.5, 0.48, 0.38, 0.6))
		m.prism(PackedVector2Array([Vector2(q * 0.008, 0), Vector2(q * (w - 0.55), 0), Vector2(q * w, 0.55), Vector2(q * w, h - 0.55), Vector2(q * (w - 0.55), h), Vector2(q * 0.008, h)]), 0.12, 0.28, 0.03)
		# X bracing and hub, like the picture
		m.use("hull", Color(0.36, 0.37, 0.35, 0.6))
		var hub := Vector3(q * 0.12, h * 0.48, 0.31)
		for t: Vector3 in [Vector3(q * (w - 0.5), 0.6, 0.3), Vector3(q * (w - 0.5), h - 0.6, 0.3)]:
			m.beam(hub, t, 0.26, 0.1, 0.03)
			m.beam(hub + Vector3(0, 0, 0.05), t + Vector3(0, 0, 0.05), 0.08, 0.06, 0.02)
		m.box(Vector3(q * 0.1, h * 0.5, 0.3), Vector3(0.17, h - 0.3, 0.09), 0.02)
		m.box(Vector3(q * (w - 0.2), h * 0.5, 0.3), Vector3(0.24, h - 1.3, 0.09), 0.02)
		m.box(Vector3(q * w * 0.5, h * 0.48, 0.3), Vector3(w * 0.8, 0.2, 0.1), 0.02)
		m.use("hull", BEAM)
		m.box(Vector3(q * 0.3, h * 0.48, 0.38), Vector3(0.5, 0.42, 0.14), 0.04)
		m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(q * 0.34, h * 0.48, 0.45)))
		m.cyl(Vector3.ZERO, 0.13, 0.07, 14, -1.0, 0.015)
		m.pop()
		_stripes(minf(q * 0.3, q * (w - 0.65)), 0.14, maxf(q * 0.3, q * (w - 0.65)), 0.34, 0.285)
		m.use("doorlight" if exit else "lampglow", Color(1, 1, 1))
		m.box(Vector3(q * (w - 0.6), h * 0.5 + 0.35, 0.29), Vector3(0.28, 0.1, 0.03), 0.01)
		m.pop()

# ---------------------------------------------------------------- loose detail

func _dressing() -> void:
	m.area("dressing")
	# wall boxes, valves and risers between the frames
	for q: Array in [[-1.0, 735.0], [-1.0, 925.0], [-1.0, 1392.0], [1.0, 415.0], [1.0, 610.0], [1.0, 1035.0], [1.0, 1380.0], [1.0, 1580.0], [-1.0, 1735.0], [1.0, 1745.0]]:
		var s: float = q[0]
		var z := wz(q[1])
		_face(Vector3(s * (HW - 0.04), 0, z), Vector3(s * (HW - 0.04), 0, z + s))
		m.use("hull", WALL)
		m.box(Vector3(0, 1.65, 0.14), Vector3(0.62, 0.82, 0.24), 0.03)
		m.use("hull", BEAM)
		m.box(Vector3(0, 1.65, 0.265), Vector3(0.5, 0.7, 0.02), 0.005)
		m.use("lampglow", Color(1, 1, 1))
		m.box(Vector3(0.14, 1.9, 0.28), Vector3(0.1, 0.05, 0.02))
		m.use("hull", PIPE_R)
		m.tube(PackedVector3Array([Vector3(-0.15, 2.05, 0.12), Vector3(-0.15, 2.75, 0.12)]), 0.04, 0.04, 7)
		m.tube(PackedVector3Array([Vector3(0.12, 1.25, 0.12), Vector3(0.12, 0.2, 0.12), Vector3(0.3, -0.05, 0.14), Vector3(0.9, -0.1, 0.14)]), 0.05, 0.05, 7)
		m.use("hull", Color(0.6, 0.16, 0.1, 0.7))
		m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.12, 0.6, 0.24)))
		var ring := PackedVector3Array()
		for k in 15:
			ring.append(Vector3(cos(TAU * k / 14.0) * 0.16, 0, sin(TAU * k / 14.0) * 0.16))
		m.tube(ring, 0.02, 0.02, 6, false)
		m.beam(Vector3(-0.16, 0, 0), Vector3(0.16, 0, 0), 0.025, 0.025)
		m.beam(Vector3(0, 0, -0.16), Vector3(0, 0, 0.16), 0.025, 0.025)
		m.pop()
		m.pop()
	# dropped cover plates and scrap on the service floor
	for k in 22:
		var s := -1.0 if k % 2 == 0 else 1.0
		var px := m.rf(290.0, 1650.0)
		m.use("hull", Kit.shade(PIPE_R if m.chance(0.5) else PLATE, m.rf(0.7, 1.1)))
		m.at(Vector3(s * m.rf(6.0, 8.6), FLOOR + 0.03, wz(px)), m.rf(0, TAU), m.rf(-0.06, 0.06), m.rf(-0.06, 0.06))
		if m.chance(0.5):
			m.box(Vector3.ZERO, Vector3(m.rf(0.3, 0.9), 0.04, m.rf(0.3, 0.6)), 0.012)
		else:
			m.tube(PackedVector3Array([Vector3(-0.5, 0.03, 0), Vector3(0.1, 0.03, 0.03), Vector3(0.5, 0.06, 0.2)]), 0.04, 0.04, 7)
		m.pop()

## One caged roof lamp, hanging point at the origin.
func _lamp() -> void:
	m.area("lamp")
	m.push_abs(Transform3D.IDENTITY)
	m.use("hull", BEAM)
	m.cyl(Vector3(0, -0.1, 0), 0.32, 0.12, 18, -1.0, 0.02)
	m.cyl(Vector3(0, -0.24, 0), 0.25, 0.15, 18, -1.0, 0.02)
	for k in 8:
		var a := TAU * k / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		m.tube(PackedVector3Array([d * 0.24 + Vector3(0, -0.22, 0), d * 0.25 + Vector3(0, -0.52, 0), d * 0.21 + Vector3(0, -0.68, 0), d * 0.1 + Vector3(0, -0.79, 0), Vector3(0, -0.81, 0)]), 0.014, 0.014, 5, false)
	for y: float in [-0.36, -0.52]:
		var ring := PackedVector3Array()
		for k in 17:
			ring.append(Vector3(cos(TAU * k / 16.0) * 0.252, y, sin(TAU * k / 16.0) * 0.252))
		m.tube(ring, 0.014, 0.014, 5, false)
	m.use("bulb", Color(1, 1, 1))
	m.push(Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0, -0.22, 0)))
	m.lathe(PackedVector2Array([Vector2(0.17, 0.0), Vector2(0.18, 0.18), Vector2(0.17, 0.36), Vector2(0.11, 0.47), Vector2(0, 0.51)]), 14, true)
	m.pop()
	m.pop()
