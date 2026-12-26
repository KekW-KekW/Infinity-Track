extends RefCounted
## Lays out the Lost City avenue after the blueprint picture: image left = start (z > 0), image right = gate (z < 0),
## image top = -X side, image bottom = +X side. Everything is in metres before the car's scale is applied.
## build() fills the mesh kit; the car script turns the areas into meshes and reads solids, lights, fires and walkable ground.

const Kit := preload("res://scripts/lost_city_meshes.gd")
const Props := preload("res://scripts/lost_city_props.gd")
const Vehicles := preload("res://scripts/lost_city_vehicles.gd")
const Buildings := preload("res://scripts/lost_city_buildings.gd")

const ROAD_X := 10.5
const WALL_X := 14.5
const CURB_H := 0.14
## Slope (radians) of the walk-up collision along the kerbs.
const KERB_SLOPE := 0.33
const START_WALL_Z := 15.0
const GATE_Z := -96.0
const GATE_HALF := 2.1
const DECK_Y := 6.5
const DECK_Z0 := -39.5
const DECK_Z1 := -49.5
## Stretches of pavement (the gaps are the cross streets).
const WALKS := [[16.0, -39.0], [-50.0, -79.0], [-85.5, -118.0]]

const TEAL := Color(0.06, 0.85, 0.9)
const PINK := Color(1.0, 0.2, 0.72)
const ORANGE := Color(1.0, 0.36, 0.06)
const RED := Color(1.0, 0.12, 0.08)
const PURPLE := Color(0.6, 0.25, 1.0)
const RUST := Color(0.5, 0.29, 0.2, 0.9)

## Standing water: x, z, half-size x, half-size z.
const PUDDLES := [
	[-7.6, -21.5, 2.7, 5.4], [6.4, -9.5, 2.5, 3.0], [-6.6, -61.5, 2.9, 5.6], [4.6, -57.5, 1.9, 2.8],
	[6.0, -72.0, 2.6, 5.8], [9.2, -78.5, 2.4, 5.4], [5.0, -1.5, 1.6, 2.6], [-5.2, -81.5, 2.6, 2.2],
	[7.6, -30.5, 1.7, 2.0], [-9.5, -44.0, 1.8, 2.4], [4.9, -88.0, 1.8, 2.2], [-8.0, 1.0, 1.5, 2.0], [5.4, 10.0, 1.5, 1.6],
	[-17.5, -44.0, 2.4, 2.4], [18.0, -82.0, 2.4, 1.8], [-18.0, -82.5, 2.4, 1.6],
]
const POTHOLES := [
	[-4.6, -12.0, 1.0, 1.4], [7.8, -17.0, 1.2, 0.9], [-9.0, -33.0, 1.1, 1.3], [4.3, -27.0, 1.0, 1.0], [-4.4, -53.5, 1.0, 1.2],
	[8.2, -63.0, 1.3, 1.2], [-8.8, -73.0, 1.2, 1.2], [-4.2, -90.0, 1.0, 1.5], [8.6, 5.0, 1.2, 1.0], [-5.0, 8.0, 1.0, 1.0], [4.0, -40.5, 1.2, 1.6],
]

var m: Kit
var p: Props
var v: Vehicles
var b: Buildings
## {xf: Transform3D, size: Vector3, zombies: bool}
var solids: Array[Dictionary] = []
## {pos, size, smoke}
var fires: Array[Dictionary] = []
var lamps: Array[Vector3] = []
## Mutant phase 2: with loose_boss_lamp on, the lit lamp nearest the Mutant is left out of the baked street (mesh, collision and
## light) and its foot is recorded here, so mutant_phase2.gd can stand it up as its own node and let him tear it out.
var loose_boss_lamp: bool = false
var boss_lamp: Dictionary = {}
## Areas whose meshes should not cast shadows (far backdrop).
var backdrop: Array[String] = []

func _init() -> void:
	m = Kit.new(77)
	p = Props.new(m)
	v = Vehicles.new(m)
	b = Buildings.new(m, p, v)

func build() -> void:
	_ground()
	_tracks()
	_pavements()
	_blocks()
	_overpass()
	_pipes()
	_vehicles()
	_start_barricade()
	_street_props()
	_gate()
	_closures()
	_greenery()
	_skyline()

static func on_walk(x: float, z: float) -> bool:
	if absf(x) < ROAD_X:
		return false
	for w: Array in WALKS:
		if z < w[0] and z > w[1]:
			return true
	return absf(x) > WALL_X and not (z < -39.0 and z > -50.0) and not (z < -79.0 and z > -85.5)

static func ground_y(x: float, z: float) -> float:
	if on_walk(x, z):
		return CURB_H
	return 0.05 if absf(x) < 1.6 else 0.0

func _seg(z: float) -> void:
	m.area("street%d" % int(floorf((30.0 - z) / 22.0)))

func solid(pos: Vector3, size: Vector3, yaw: float = 0.0, zombies: bool = true, pitch: float = 0.0, roll: float = 0.0) -> void:
	solids.append({"xf": Transform3D(Basis.from_euler(Vector3(pitch, yaw, roll)), pos), "size": size, "zombies": zombies})

## Walk-over collision where the kerb slope turns a pavement corner: the two slopes are carried round as a hip (like the corner
## of a hipped roof), so there is neither a bare 14 cm step nor a notch to wedge into. Built from two boxes, each lying in one
## slope's plane with an edge along the hip line; boxes only, the player's cylinder collides badly with convex hulls.
## apex = the pavement corner at pavement height, sx = which side of the avenue, sz = +1 when the pavement lies towards -z.
func _kerb_corner(apex: Vector3, sx: float, sz: float) -> void:
	var run := CURB_H / tan(KERB_SLOPE)
	var hip := Vector3(-sx * run, -CURB_H, sz * run).normalized()
	# [the slope's normal, the way along the kerb that leads back under that slope]
	for q: Array in [[Vector3(-sx * sin(KERB_SLOPE), cos(KERB_SLOPE), 0.0), Vector3(0.0, 0.0, -sz)], [Vector3(0.0, cos(KERB_SLOPE), sz * sin(KERB_SLOPE)), Vector3(sx, 0.0, 0.0)]]:
		var n: Vector3 = q[0]
		# In the slope's plane and square to the hip line.
		var back := n.cross(hip).normalized()
		if back.dot(q[1]) < 0.0:
			back = -back
		solids.append({"xf": Transform3D(Basis(hip, n, hip.cross(n)), apex + hip * 0.45 + back * 0.45 - n * 0.3), "size": Vector3(0.9, 0.6, 0.9), "zombies": false})

# ---------------------------------------------------------------- ground

func _spot(list: Array, x: float, z: float) -> float:
	var d := 0.0
	for s: Array in list:
		var q := Vector2((x - float(s[0])) / float(s[2]), (z - float(s[1])) / float(s[3]))
		d = maxf(d, 1.18 - q.length() * 0.75)
	return clampf(d, 0.0, 1.0)

func _road_patch(x0: float, x1: float, z0: float, z1: float, step: float, paint: float) -> void:
	var nu := maxi(int(absf(x1 - x0) / step), 1)
	var nv := maxi(int(absf(z1 - z0) / step), 1)
	var pts := PackedVector3Array()
	var cols := PackedColorArray()
	for i in nu + 1:
		for j in nv + 1:
			var x := lerpf(x0, x1, float(i) / nu)
			var z := lerpf(z0, z1, float(j) / nv)
			var water := _spot(PUDDLES, x, z) * 0.92
			var hole := _spot(POTHOLES, x, z) * 0.85
			var ax := absf(x)
			var dirt := 0.75 * smoothstep(3.9, 2.4, ax) + 0.28 * smoothstep(9.3, 10.4, ax) * (1.0 if paint > 0.0 else 0.4)
			if z < -36.0 and z > -53.0:
				dirt += 0.26
			if z > 3.0 and z < 8.0:
				dirt += 0.2
			pts.append(Vector3(x, 0.0, z))
			cols.append(Color(water, hole * (1.0 - clampf(water * 2.0, 0.0, 1.0)), clampf(dirt, 0.0, 1.0), paint))
	m.use("road")
	m.patch(pts, nu, nv, Vector2.ONE, false, cols)

func _ground() -> void:
	m.area("road")
	_road_patch(-ROAD_X, ROAD_X, 40.0, -122.0, 0.5, 1.0)
	for s: float in [-1.0, 1.0]:
		# Cross streets under the overpass and before the last block.
		for r: Array in [[-39.0, -50.0], [-79.0, -85.5]]:
			var xa := s * ROAD_X
			var xb := s * 62.0
			_road_patch(minf(xa, xb), maxf(xa, xb), r[0], r[1], 0.8, 0.0)
	# Crossings.
	m.use("decal", Color(0.6, 0.58, 0.5))
	for s: float in [-1.0, 1.0]:
		for k in 8:
			var x := s * (3.1 + k * 0.95)
			_stripe(x, -74.2, 0.52, 3.0)
		for k in 6:
			_stripe_x(s * 12.6, -79.8 - k * 1.0, 3.2, 0.5)
	# Manhole covers and storm drains.
	for q: Vector3 in [Vector3(4.6, 0, -6.0), Vector3(-4.2, 0, -30.0), Vector3(5.6, 0, -66.0), Vector3(-6.2, 0, -87.5)]:
		m.use("rustmetal", Color(0.24, 0.2, 0.18, 0.9))
		m.at(q)
		m.cyl(Vector3.ZERO, 0.42, 0.025, 20)
		m.cyl(Vector3(0, 0.02, 0), 0.34, 0.02, 20)
		for k in 5:
			m.box(Vector3(0, 0.044, -0.24 + k * 0.12), Vector3(0.5, 0.012, 0.04))
		m.pop()
	for q: Vector3 in [Vector3(-10.1, 0, -53.0), Vector3(10.1, 0, -87.5), Vector3(-10.1, 0, -17.0), Vector3(10.1, 0, -20.0)]:
		m.use("rubber", Color(0.02, 0.02, 0.02))
		m.box(q + Vector3(0, 0.004, 0), Vector3(0.56, 0.02, 1.1))
		m.use("rustmetal", Color(0.26, 0.2, 0.17, 1.0))
		for k in 9:
			m.box(q + Vector3(0, 0.02, -0.48 + k * 0.12), Vector3(0.56, 0.03, 0.05))
	solid(Vector3(0, -0.5, -40), Vector3(140, 1.0, 180), 0.0, false)

func _stripe(x: float, z: float, w: float, l: float) -> void:
	m.quad(Vector3(x - w * 0.5, 0.012, z + l * 0.5), Vector3(x + w * 0.5, 0.012, z + l * 0.5), Vector3(x + w * 0.5, 0.012, z - l * 0.5), Vector3(x - w * 0.5, 0.012, z - l * 0.5))

func _stripe_x(x: float, z: float, w: float, l: float) -> void:
	_stripe(x, z, w, l)

func _tracks() -> void:
	# Ballast shoulders.
	var z := 40.0
	m.area("tracks")
	var pts := PackedVector3Array()
	var nv := 324
	var prof := [-2.55, -2.15, -1.5, -0.9, 0.0, 0.9, 1.5, 2.15, 2.55]
	for i in prof.size():
		for j in nv + 1:
			var x: float = prof[i]
			var zz := lerpf(40.0, -122.0, float(j) / nv)
			var y := 0.055 if absf(x) < 2.0 else (0.02 if absf(x) < 2.4 else -0.06)
			pts.append(Vector3(x + (m.rf(-0.16, 0.16) if absf(x) > 2.0 else 0.0), y + m.rf(-0.018, 0.018), zz))
	m.use("ballast", Color(0.82, 0.76, 0.7))
	m.patch(pts, prof.size() - 1, nv)
	# Sleepers.
	while z > -122.0:
		if not m.chance(0.02):
			m.use("wood", Kit.shade(Color(0.62, 0.46, 0.34), m.rf(0.65, 1.05)))
			m.at(Vector3(m.rf(-0.04, 0.04), 0.05, z), m.rf(-0.025, 0.025), m.rf(-0.03, 0.03), m.rf(-0.008, 0.008))
			m.box(Vector3.ZERO, Vector3(m.rf(2.85, 3.1), 0.13, 0.25), 0.022)
			m.use("rustmetal", Color(0.32, 0.22, 0.17, 1.0))
			for sx: float in [-0.92, 0.92]:
				m.box(Vector3(sx, 0.07, 0), Vector3(0.36, 0.022, 0.19))
				for q: Vector2 in [Vector2(-0.12, -0.05), Vector2(0.12, 0.05)]:
					m.box(Vector3(sx + q.x, 0.09, q.y), Vector3(0.04, 0.035, 0.04), 0.008)
			m.pop()
		z -= 0.62
	# Rails: foot, web and a worn bright head, in 12 m lengths joined by fishplates.
	for sx: float in [-0.92, 0.92]:
		var zz := 40.0
		while zz > -122.0:
			var dy := m.rf(-0.004, 0.004)
			var c := Vector3(sx, 0.13 + dy, zz - 6.0)
			m.use("rustmetal", Color(0.4, 0.27, 0.2, 1.0))
			m.box(c + Vector3(0, 0.012, 0), Vector3(0.15, 0.022, 11.97))
			m.box(c + Vector3(0, 0.07, 0), Vector3(0.028, 0.1, 11.97))
			m.box(c + Vector3(0, 0.13, 0), Vector3(0.074, 0.044, 11.97), 0.012)
			m.use("metal", Color(0.46, 0.4, 0.36))
			m.box(c + Vector3(0, 0.1525, 0), Vector3(0.046, 0.003, 11.97))
			m.use("rustmetal", Color(0.34, 0.24, 0.18, 1.0))
			for side: float in [-1.0, 1.0]:
				m.box(Vector3(sx + side * 0.024, 0.2, zz - 12.0), Vector3(0.022, 0.07, 0.62), 0.006)
				for k in 4:
					m.box(Vector3(sx + side * 0.042, 0.2, zz - 12.22 + k * 0.15), Vector3(0.02, 0.03, 0.03))
			zz -= 12.0

func _pavements() -> void:
	for s: float in [-1.0, 1.0]:
		for w: Array in WALKS:
			var z0: float = w[0]
			var z1: float = w[1]
			# Paving in 2 m bays: some sunk, some heaved, a few smashed down to dirt.
			var z := z0
			while z > z1 + 0.01:
				var ze := maxf(z - 2.0, z1)
				_seg(z)
				var x := ROAD_X + 0.3
				while x < WALL_X + 0.5:
					var xe := minf(x + 2.1, WALL_X + 0.5)
					var zc := (z + ze) * 0.5
					var xc := s * (x + xe) * 0.5
					if m.chance(0.1):
						m.use("ballast", Color(0.6, 0.55, 0.45))
						m.quad(Vector3(minf(s * x, s * xe), CURB_H - 0.06, z), Vector3(maxf(s * x, s * xe), CURB_H - 0.06, z), Vector3(maxf(s * x, s * xe), CURB_H - 0.06, ze), Vector3(minf(s * x, s * xe), CURB_H - 0.06, ze))
						m.use("sidewalk", Color(0.86, 0.84, 0.78))
						for k in 4:
							m.slab(Vector3(xc + m.rf(-0.6, 0.6), CURB_H - 0.03, zc + m.rf(-0.6, 0.6)), m.rf(0.4, 0.7), m.rf(0.35, 0.6), 0.09, m.rf(0, TAU), m.rf(-0.1, 0.1), m.rf(-0.1, 0.1))
						p.bricks(Vector3(xc, CURB_H - 0.04, zc), 0.6, 4, Color(0.7, 0.68, 0.62))
					else:
						m.use("sidewalk", Kit.shade(Color(0.95, 0.92, 0.86), m.rf(0.86, 1.04)))
						m.at(Vector3(xc, CURB_H - 0.06 + m.rf(-0.012, 0.008), zc), 0.0, m.rf(-0.008, 0.008), m.rf(-0.008, 0.008))
						m.box(Vector3.ZERO, Vector3(xe - x - 0.015, 0.12, z - ze - 0.015), 0.014)
						m.pop()
					x = xe
				z = ze
			# Kerb stones.
			z = z0
			while z > z1 + 0.3:
				var l := m.rf(0.95, 1.35)
				_seg(z)
				if not m.chance(0.06):
					m.use("concrete", Kit.shade(Color(0.95, 0.93, 0.88), m.rf(0.82, 1.0)))
					var loose := m.chance(0.07)
					m.at(Vector3(s * (ROAD_X + 0.14 - (0.18 if loose else 0.0)), CURB_H * 0.5 - 0.02 + m.rf(-0.01, 0.01), z - l * 0.5), m.rf(-0.22, 0.22) if loose else m.rf(-0.01, 0.01), 0.0, m.rf(-0.1, 0.1) if loose else 0.0)
					m.box(Vector3.ZERO, Vector3(0.3, CURB_H + 0.06, l - 0.02), 0.035)
					m.pop()
				z -= l
			# Returns round the corners of the cross streets.
			for ze: float in [z0, z1]:
				if absf(ze) > 100.0 or ze > 10.0:
					continue
				_seg(ze)
				m.use("concrete", Color(0.86, 0.84, 0.78))
				m.box(Vector3(s * 13.0, CURB_H * 0.5 - 0.02, ze), Vector3(5.0, CURB_H + 0.07, 0.3), 0.035)
			solid(Vector3(s * (ROAD_X + 25.4), CURB_H - 0.5, (z0 + z1) * 0.5), Vector3(50.0, 1.0, z0 - z1), 0.0, false)
			# Sloped lip so nobody trips on the kerb. Each slope's top edge lies exactly on the pavement's edge at pavement height:
			# the player's collider is a flat-bottomed cylinder, so a ridge even 2 cm above the paving is a wall to it (the old
			# slopes ended 2-3 cm high and trapped the player on the pavement).
			var x0 := ROAD_X + 0.4
			var in_off := 0.3 * cos(KERB_SLOPE) - 0.5 * sin(KERB_SLOPE)
			var slope_y := CURB_H - 0.3 * sin(KERB_SLOPE) - 0.5 * cos(KERB_SLOPE)
			solid(Vector3(s * (x0 - in_off), slope_y, (z0 + z1) * 0.5), Vector3(0.6, 1.0, z0 - z1), 0.0, false, 0.0, s * KERB_SLOPE)
			for ze: float in [z0, z1]:
				var dir := 1.0 if ze == z0 else -1.0
				solid(Vector3(s * (x0 + 24.5), slope_y, ze + dir * in_off), Vector3(49.0, 1.0, 0.6), 0.0, false, dir * KERB_SLOPE, 0.0)
				_kerb_corner(Vector3(s * x0, CURB_H, ze), s, dir)
	# Alley floors beside the first block.
	m.area("street1")
	m.use("sidewalk", Color(0.75, 0.73, 0.68))
	m.quad(Vector3(-30, CURB_H - 0.01, -5), Vector3(-14.5, CURB_H - 0.01, -5), Vector3(-14.5, CURB_H - 0.01, -10), Vector3(-30, CURB_H - 0.01, -10))

# ---------------------------------------------------------------- buildings

func _blocks() -> void:
	var warm := Color(1.0, 0.94, 0.82)
	var grey := Color(0.86, 0.86, 0.82)
	var iron := Color(0, 0, 0)
	var list := [
		{"id": "L1", "x0": -27.0, "x1": -WALL_X, "z0": 14.0, "z1": -5.0, "floors": 8, "fh": 3.4, "gh": 4.6, "style": "pier", "bay": 3.8, "pier": 0.62, "proud": 0.3, "sill": 1.15, "tint": warm, "broken": 0.75, "faces": "SB",
			"dmg": {"S": [[15.5, 27.0, 5.5, 6.5], [4.0, 17.0, 2.6, 2.4]], "B": [[1.0, 27.0, 5.5, 6.5]]},
			"ivy": {"S": [[1.5, 19.0, 6.0, 1.2], [16.8, 22.0, 3.0, 1.3], [10.0, 12.5, 6.0, 1.4], [13.0, 5.2, 1.4, 2.4]], "B": [[1.6, 22.0, 1.0, 1.6]]},
			"plates": {"S": [[11.5, 14.5, 2.4, 2.6, 8], [7.5, 9.4, 1.6, 1.0, 4], [17.0, 12.0, 1.0, 2.0, 4]]},
			"shops": {"S": ["shutter", "dark", "shutter", "sheets", "shutter"]}},
		{"id": "L2", "x0": -27.0, "x1": -WALL_X, "z0": -10.0, "z1": -23.5, "floors": 3, "fh": 3.3, "gh": 4.2, "style": "pier", "bay": 3.3, "pier": 0.45, "sill": 1.05, "tint": grey, "broken": 0.8, "faces": "SF",
			"dmg": {"S": [[6.0, 13.0, 4.2, 3.4]], "F": [[9.5, 12.5, 4.0, 3.4]]},
			"signs": {"S": [[4.6, 3.95, 2.7, 0.8, TEAL, 5, false, false]]},
			"ivy": {"S": [[0.6, 14.0, 4.0, 0.9], [11.0, 14.4, 5.0, 2.2], [13.0, 9.0, 0.6, 0.9]], "F": [[10.5, 14.4, 3.0, 1.8], [4.0, 14.4, 8.0, 2.0]]},
			"plates": {"S": [[9.0, 8.0, 1.6, 1.4, 4]]},
			"shops": {"S": ["shutter_open", "shutter", "boards", "dark"], "F": ["shutter", "boards", "door"]}},
		{"id": "L3", "x0": -31.0, "x1": -WALL_X, "z0": -23.5, "z1": -38.0, "floors": 13, "fh": 3.3, "gh": 4.4, "style": "pier", "bay": 2.05, "pier": 0.26, "proud": 0.1, "sill": 0.75, "panes": 2, "tint": Color(0.78, 0.78, 0.76), "broken": 0.62,
			"dmg": {"S": [[7.0, 28.5, 8.5, 7.0], [13.5, 45.0, 5.0, 6.0]], "F": [[12.0, 27.0, 9.0, 7.0], [2.0, 46.0, 5.0, 6.0]], "B": [[3.0, 30.0, 6.0, 7.0]]},
			"signs": {"S": [[12.6, 9.6, 1.0, 4.4, PINK, 4, true, true], [5.0, 4.15, 2.6, 1.15, TEAL, 4, false, false], [9.4, 4.7, 2.3, 1.0, ORANGE, 4, false, false]]},
			"awnings": {"S": [[5.0, 3.4, 3.2, 1.8, iron], [9.4, 2.9, 3.2, 1.7, Color(0.62, 0.2, 0.12)]]},
			"ivy": {"S": [[0.8, 22.0, 6.0, 1.1], [3.4, 15.0, 8.0, 1.2], [14.0, 12.0, 1.0, 0.6]], "F": [[14.5, 23.0, 14.0, 1.6], [9.0, 22.0, 14.2, 2.0]]},
			"plates": {"S": [[3.0, 18.0, 2.2, 2.6, 13]], "F": [[13.0, 18.5, 2.6, 2.4, 12]]},
			"shops": {"S": ["boards", "window", "lit", "shutter"], "B": ["sheets", "dark", "shutter"]}},
		{"id": "L4", "x0": -28.0, "x1": -WALL_X, "z0": -52.0, "z1": -63.5, "floors": 9, "fh": 3.2, "gh": 4.2, "style": "pier", "bay": 3.8, "pier": 0.24, "proud": 0.02, "sill": 1.35, "panes": 4, "transom": false, "tint": warm, "broken": 0.6, "faces": "SF",
			"dmg": {"S": [[3.0, 27.0, 4.5, 5.0]], "F": [[10.0, 26.0, 5.0, 5.0], [4.0, 14.0, 2.6, 2.2]]},
			"signs": {"S": [[2.0, 9.5, 0.95, 4.4, TEAL, 4, true, false], [7.0, 4.0, 2.4, 0.85, RED, 4, false, true]], "F": [[9.0, 4.0, 2.4, 0.9, ORANGE, 4, false, false]]},
			"awnings": {"S": [[7.0, 3.0, 3.1, 1.6, Color(0.6, 0.2, 0.14)]]},
			"ivy": {"F": [[12.0, 19.0, 8.0, 1.4], [2.0, 10.0, 2.0, 1.2]], "S": [[10.5, 15.0, 3.0, 1.0]]},
			"shops": {"S": ["door", "window", "shutter"], "F": ["window", "dark", "shutter"]}},
		{"id": "L5", "x0": -26.0, "x1": -WALL_X, "z0": -63.5, "z1": -79.0, "floors": 3, "fh": 3.3, "gh": 4.2, "style": "brick", "bay": 2.6, "tint": Color(0.92, 0.82, 0.78), "faces": "SFB",
			"signs": {"S": [[3.2, 4.1, 2.4, 0.8, PINK, 4, false, false], [13.6, 8.2, 0.85, 3.2, TEAL, 4, true, true]]},
			"awnings": {"S": [[8.6, 3.2, 3.2, 1.6, Color(0.6, 0.16, 0.12)], [12.6, 2.6, 3.2, 1.5, iron]]},
			"ivy": {"S": [[15.0, 14.0, 8.0, 0.8], [0.8, 9.0, 3.0, 0.8]]},
			"shops": {"S": ["shutter", "window", "door", "boards"], "B": ["shutter", "boards", "window"]}},
		{"id": "L6", "x0": -27.0, "x1": -WALL_X, "z0": -85.5, "z1": -108.0, "floors": 4, "fh": 3.3, "gh": 4.2, "style": "brick", "bay": 2.5, "tint": Color(0.95, 0.9, 0.8), "faces": "SF",
			"dmg": {"F": [[9.5, 14.5, 3.6, 3.2]], "S": [[4.0, 16.0, 3.4, 3.0]]},
			"awnings": {"S": [[2.4, 3.0, 3.2, 1.5, Color(0.62, 0.16, 0.12)], [6.2, 2.8, 3.2, 1.5, Color(0.62, 0.16, 0.12)]], "F": [[6.0, 3.0, 3.2, 1.5, Color(0.6, 0.15, 0.12)]]},
			"signs": {"F": [[2.6, 4.0, 2.4, 0.85, TEAL, 4, false, true]], "S": [[8.8, 8.5, 0.85, 3.4, RED, 4, true, false]]},
			"ivy": {"F": [[11.5, 17.0, 8.0, 1.0], [1.0, 12.0, 4.0, 0.8]]},
			"shops": {"S": ["shutter", "boards", "window", "door"], "F": ["door", "shutter", "boards"]}, "escape": ["F", 4.0]},
		{"id": "R1", "x0": WALL_X, "x1": 27.0, "z0": 14.0, "z1": -4.0, "floors": 7, "fh": 3.4, "gh": 4.8, "style": "pier", "bay": 4.4, "pier": 0.7, "proud": 0.26, "sill": 1.2, "panes": 4, "tint": warm, "broken": 0.72, "faces": "SB",
			"dmg": {"S": [[3.0, 25.0, 4.0, 5.0]], "B": [[9.5, 25.0, 4.5, 5.0]]},
			"signs": {"S": [[7.5, 5.4, 3.9, 1.5, RED, 5, false, false], [1.2, 8.6, 1.0, 3.2, TEAL, 3, true, false], [2.6, 12.6, 1.0, 3.2, RED, 3, true, true]]},
			"awnings": {"S": [[5.5, 4.6, 3.7, 2.4, iron], [10.5, 4.4, 3.6, 2.2, iron]]},
			"ivy": {"S": [[8.9, 24.0, 2.0, 1.5], [13.5, 18.0, 4.0, 1.4], [4.4, 14.0, 8.0, 1.2], [11.0, 5.2, 3.0, 1.6]], "B": [[2.0, 20.0, 1.0, 2.0]]},
			"plates": {"S": [[12.5, 17.0, 2.0, 1.6, 5]]},
			"shops": {"S": ["door", "window", "shutter", "dark"], "B": ["shutter", "boards", "dark"]}},
		{"id": "R2", "x0": WALL_X, "x1": 27.0, "z0": -4.0, "z1": -15.0, "floors": 1, "fh": 3.2, "gh": 4.0, "style": "brick", "bay": 2.7, "tint": Color(0.9, 0.82, 0.76), "faces": "SF",
			"dmg": {"S": [[7.0, 7.0, 5.0, 3.0]], "F": [[6.0, 7.0, 5.0, 3.0]]},
			"plates": {"S": [[3.0, 5.4, 2.0, 1.0, 6]]},
			"shops": {"S": ["sheets", "dark", "shutter"]},
			"ivy": {"S": [[10.2, 7.0, 2.0, 0.8]]}},
		{"id": "R3", "x0": WALL_X, "x1": 28.0, "z0": -15.0, "z1": -35.0, "floors": 5, "fh": 3.3, "gh": 4.4, "style": "brick", "bay": 2.5, "win_h": 1.8, "tint": Color(0.98, 0.92, 0.82), "broken": 0.6,
			"dmg": {"S": [[17.0, 18.0, 4.0, 4.0]], "F": [[3.0, 17.0, 4.0, 4.0]], "B": [[10.5, 18.0, 4.0, 4.0]]},
			"signs": {"S": [[7.4, 4.3, 3.2, 0.95, TEAL, 5, false, false], [18.8, 8.4, 0.95, 3.6, RED, 4, true, false], [14.6, 4.2, 2.0, 0.8, PURPLE, 4, false, true]]},
			"awnings": {"S": [[12.0, 3.8, 3.3, 1.7, Color(0.65, 0.15, 0.11)], [7.4, 3.0, 3.3, 1.5, iron]]},
			"ivy": {"S": [[19.4, 21.0, 8.0, 0.8], [0.6, 12.0, 3.0, 0.8]], "F": [[12.0, 20.0, 9.0, 1.6]]},
			"shops": {"S": ["boards", "window", "shutter", "door", "shutter"], "B": ["dark", "shutter", "boards"]}, "escape": ["S", 15.6]},
		{"id": "R4", "x0": WALL_X, "x1": 28.0, "z0": -53.5, "z1": -70.5, "floors": 5, "fh": 3.3, "gh": 4.4, "style": "brick", "bay": 2.45, "tint": Color(1.0, 0.8, 0.74), "broken": 0.55, "faces": "SF",
			"dmg": {"F": [[3.5, 18.5, 4.5, 4.0]], "S": [[15.5, 18.5, 4.0, 3.6]]},
			"signs": {"S": [[13.8, 4.6, 2.9, 1.1, ORANGE, 5, false, false], [8.2, 4.3, 2.6, 0.9, TEAL, 5, false, false], [16.2, 9.4, 0.9, 3.8, PINK, 4, true, true]]},
			"awnings": {"S": [[9.2, 3.4, 3.3, 1.7, Color(0.14, 0.26, 0.42)], [4.4, 3.2, 3.3, 1.6, iron]], "F": [[3.0, 3.2, 3.3, 1.6, Color(0.6, 0.15, 0.12)]]},
			"ivy": {"F": [[9.0, 20.0, 8.0, 1.6]], "S": [[0.8, 16.0, 6.0, 0.9]]},
			"shops": {"S": ["shutter", "dark", "window", "lit", "door"], "F": ["door", "boards", "shutter"]}, "escape": ["S", 3.6]},
		{"id": "R5", "x0": WALL_X, "x1": 27.0, "z0": -70.5, "z1": -79.0, "floors": 7, "fh": 3.2, "gh": 4.2, "style": "pier", "bay": 2.8, "pier": 0.4, "sill": 1.0, "panes": 2, "tint": grey, "broken": 0.65,
			"dmg": {"S": [[3.0, 23.0, 3.4, 4.0]], "B": [[4.0, 14.0, 3.0, 3.0]]},
			"plates": {"B": [[7.0, 9.0, 2.4, 2.0, 7]]},
			"signs": {"B": [[9.6, 9.0, 0.9, 3.6, PURPLE, 4, true, false]]},
			"shops": {"S": ["boards", "shutter", "sheets"], "B": ["dark", "shutter", "boards"]}},
		{"id": "R6", "x0": WALL_X, "x1": 27.0, "z0": -85.5, "z1": -108.0, "floors": 4, "fh": 3.3, "gh": 4.2, "style": "brick", "bay": 2.5, "tint": Color(1.0, 0.76, 0.68), "faces": "SF",
			"awnings": {"S": [[18.4, 3.8, 3.2, 1.6, Color(0.12, 0.36, 0.28)]], "F": [[8.0, 3.2, 3.2, 1.5, Color(0.12, 0.36, 0.28)]]},
			"signs": {"S": [[14.2, 4.1, 2.5, 0.85, ORANGE, 4, false, false]], "F": [[3.4, 8.0, 0.9, 3.4, TEAL, 4, true, true]]},
			"ivy": {"S": [[21.5, 17.0, 9.0, 0.9]], "F": [[1.0, 17.0, 5.0, 1.1]]},
			"shops": {"S": ["shutter", "boards", "door", "window"], "F": ["window", "door", "shutter"]}, "escape": ["F", 9.0]},
	]
	for d: Dictionary in list:
		m.area("block_" + String(d.id))
		b.block(d)
		_roof(d)
		if d.has("escape"):
			var left: bool = d.x1 < 0.0
			var f: String = d.escape[0]
			var xf: Transform3D
			if f == "F":
				xf = Transform3D(Basis.IDENTITY, Vector3(d.x0, 0, d.z0))
			elif left:
				xf = Transform3D(Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT), Vector3(d.x1, 0, d.z0))
			else:
				xf = Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(d.x0, 0, d.z1))
			m.push(xf)
			b.fire_escape(d.escape[1], d.gh, d.fh, d.floors)
			m.pop()
		solid(Vector3((d.x0 + d.x1) * 0.5, 10.0, (d.z0 + d.z1) * 0.5), Vector3(d.x1 - d.x0, 20.0, d.z0 - d.z1))

func _roof(d: Dictionary) -> void:
	var x0: float = d.x0
	var x1: float = d.x1
	var z0: float = d.z0
	var z1: float = d.z1
	var y: float = d.top
	var s := -1.0 if x1 < 0.0 else 1.0
	var front := x1 if s < 0.0 else x0
	m.at(Vector3(0, y, 0))
	match String(d.id):
		"L5", "R4", "L6", "R6":
			m.at(Vector3(front + s * 4.0, 0, z0 - 4.0))
			p.water_tank(1.5, 2.8, 2.4)
			m.pop()
	_roof_wounds(d, front, s)
	if d.id != "R2":
		m.at(Vector3(front + s * 2.0, 0, (z0 + z1) * 0.5), PI * 0.5 * -s)
		p.ac_unit(1.7, 1.4, 1.3)
		m.pop()
		b.roof_hut(Vector3(front + s * 6.0, 0, lerpf(z0, z1, 0.7)), 3.0, 2.6, 3.0)
	m.use("rustmetal", Color(0.22, 0.2, 0.18, 1.0))
	for k in 3:
		var q := Vector3(front + s * m.rf(0.8, 5.0), 0, m.rf(z1 + 1, z0 - 1))
		var h := m.rf(2.0, 5.0)
		m.tube(PackedVector3Array([q, q + Vector3(m.rf(-0.1, 0.1), h, m.rf(-0.1, 0.1))]), 0.035, 0.02, 5, false)
		for j in 4:
			m.beam(q + Vector3(-0.5 + j * 0.08, h * (0.6 + j * 0.1), 0), q + Vector3(0.5 - j * 0.08, h * (0.6 + j * 0.1), 0), 0.015, 0.015)
	for k in 3:
		m.at(Vector3(front + s * m.rf(0.2, 1.5), m.rf(0.6, 1.2), m.rf(z1 + 1, z0 - 1)), m.rf(0, TAU), m.rf(-0.9, -0.3))
		m.sheet(m.rf(1.0, 1.6), m.rf(1.6, 2.4), Buildings.PLATE_COLORS[m.rng.randi() % 6])
		m.pop()
	m.pop()

## What the blueprint shows from above: cracked slabs, a hole down to bare rebar, nailed-on sheets, ducts and creepers.
func _roof_wounds(d: Dictionary, front: float, s: float) -> void:
	var w: float = float(d.x1) - float(d.x0)
	var l: float = float(d.z0) - float(d.z1)
	var xc := (float(d.x0) + float(d.x1)) * 0.5
	var zc := (float(d.z0) + float(d.z1)) * 0.5
	# Parapet round the hidden sides.
	m.use("concrete", Color(0.78, 0.75, 0.68))
	var back := xc + s * (w * 0.5 - 0.12)
	m.box(Vector3(back, 0.45, zc), Vector3(0.24, 0.9, l), 0.03)
	for e: float in [-1.0, 1.0]:
		if not String(d.get("faces", "SFB")).contains("F" if e > 0.0 else "B"):
			m.box(Vector3(xc, 0.45, zc + e * (l * 0.5 - 0.12)), Vector3(w, 0.9, 0.24), 0.03)
	# The hole.
	var hx := front + s * m.rf(3.0, 4.6)
	var hz := m.rf(zc, float(d.z0) - 3.2)
	var rx := m.rf(1.9, 2.8)
	var rz := m.rf(1.9, 2.9)
	m.use("rubber", Color(0.012, 0.012, 0.014))
	m.slab(Vector3(hx, 0.0, hz), rx, rz, 0.03, 0, 0, 0)
	for k in 5:
		m.use("rustmetal", Color(0.4, 0.25, 0.18, 1.0))
		m.beam(Vector3(hx - rx + k * rx * 0.5, 0.05, hz - rz), Vector3(hx - rx + k * rx * 0.5, 0.05, hz + rz), 0.05, 0.05)
		m.beam(Vector3(hx - rx, 0.09, hz - rz + k * rz * 0.5), Vector3(hx + rx, 0.09, hz - rz + k * rz * 0.5), 0.05, 0.05)
	for k in 16:
		var a := TAU * k / 16.0
		m.use("concrete", Kit.shade(Color(0.82, 0.8, 0.72), m.rf(0.75, 1.0)))
		m.slab(Vector3(hx + cos(a) * rx * 1.12, 0.06, hz + sin(a) * rz * 1.12), m.rf(0.5, 1.0), m.rf(0.4, 0.8), 0.16, m.rf(0, TAU), m.rf(-0.2, 0.2), m.rf(-0.2, 0.2), k % 4 == 0)
	for k in 5:
		p.plank(Vector3(hx + m.rf(-rx, rx), 0.15, hz + m.rf(-rz, rz)), Vector3(hx + m.rf(-rx, rx), m.rf(0.2, 0.9), hz + m.rf(-rz, rz)), 0.2, Color(0.55, 0.42, 0.32))
	# Sheets and a duct.
	for k in 7:
		m.at(Vector3(front + s * m.rf(1.0, w * 0.75), 0.06 + 0.03 * k, m.rf(float(d.z1) + 1.5, zc + 1.0)), m.rf(-0.4, 0.4), -PI * 0.5 + m.rf(-0.04, 0.04))
		m.sheet(m.rf(1.1, 1.7), m.rf(1.8, 2.6), Buildings.PLATE_COLORS[m.rng.randi() % 6])
		m.pop()
	var dz := m.rf(float(d.z1) + 2.0, zc)
	p.pipe(PackedVector3Array([Vector3(front + s * 2.0, 0.0, dz), Vector3(front + s * 2.0, 0.8, dz), Vector3(front + s * (w * 0.6), 0.8, dz), Vector3(front + s * (w * 0.6), 0.0, dz)]), 0.2, Color(0.55, 0.5, 0.44, 0.8), 1.6)
	m.cable(Vector3(front + s * 2.5, 0.4, zc), Vector3(front + s * w * 0.5, 0.3, float(d.z0) - 1.0), 0.15, 0.03, 8)
	# Creepers over the corners.
	for k in 26:
		var corner := float(d.z0) if k % 2 == 0 else float(d.z1)
		m.use("ivy", Kit.shade(Color(1, 1, 0.85), m.rf(0.6, 1.1)))
		var sz := m.rf(0.8, 1.5)
		m.at(Vector3(front + s * absf(m.rng.randfn(0, 1.4)), 0.1 + m.rf(0.0, 0.25), corner + (-1.0 if k % 2 == 0 else 1.0) * absf(m.rng.randfn(0, 1.6))), m.rf(0, TAU), -PI * 0.5 + m.rf(-0.3, 0.3))
		m.card(sz, sz, Rect2(0, 0, 1, 1))
		m.pop()

# ---------------------------------------------------------------- overpass

func _deck(x0: float, x1: float, broken_end: float) -> void:
	var zc := (DECK_Z0 + DECK_Z1) * 0.5
	var hw := (DECK_Z0 - DECK_Z1) * 0.5
	# Slab, torn at the broken end.
	m.push(Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(0, DECK_Y, zc)))
	m.use("concrete", Color(0.78, 0.76, 0.7))
	m.torn(x0, -hw, x1, hw, -0.4, 0.0, broken_end < 0.0, broken_end > 0.0, false, false, 1.8, Color(0.7, 0.68, 0.63))
	m.use("asphalt", Color(1.25, 1.25, 1.25))
	var ra := x0 + (1.9 if broken_end < 0.0 else 0.0)
	var rb := x1 - (1.9 if broken_end > 0.0 else 0.0)
	m.quad(Vector3(ra, -hw + 0.4, 0.006), Vector3(rb, -hw + 0.4, 0.006), Vector3(rb, hw - 0.4, 0.006), Vector3(ra, hw - 0.4, 0.006))
	m.use("decal", Color(0.62, 0.6, 0.52))
	var dx := ra
	while dx < rb - 2.0:
		m.quad(Vector3(dx, -0.07, 0.012), Vector3(dx + 1.8, -0.07, 0.012), Vector3(dx + 1.8, 0.07, 0.012), Vector3(dx, 0.07, 0.012))
		for e: float in [-1.0, 1.0]:
			m.quad(Vector3(dx, e * (hw - 0.9) - 0.05, 0.012), Vector3(dx + 4.0, e * (hw - 0.9) - 0.05, 0.012), Vector3(dx + 4.0, e * (hw - 0.9) + 0.05, 0.012), Vector3(dx, e * (hw - 0.9) + 0.05, 0.012))
		dx += 4.0
	m.pop()
	# Girders.
	for k in 5:
		var z := zc + (k - 2) * hw * 0.42
		var cut := m.rf(0.2, 1.9)
		var a := x0 + (cut if broken_end < 0.0 else 0.0)
		var c := x1 - (cut if broken_end > 0.0 else 0.0)
		m.use("concrete", Kit.shade(Color(0.7, 0.68, 0.62), m.rf(0.85, 1.0)))
		m.box_mm(Vector3(a, DECK_Y - 1.15, z - 0.2), Vector3(c, DECK_Y - 0.4, z + 0.2), 0.05)
		m.box_mm(Vector3(a, DECK_Y - 1.3, z - 0.32), Vector3(c, DECK_Y - 1.1, z + 0.32), 0.04)
		var e := a if broken_end < 0.0 else c
		for j in 6:
			m.rebar_rod(Vector3(e, DECK_Y - m.rf(0.5, 1.2), z + m.rf(-0.2, 0.2)), Vector3(broken_end, m.rf(-0.5, 0.2), m.rf(-0.4, 0.4)), m.rf(0.8, 2.2), 0.5)
	# Edge beams, parapet and rail.
	for sd: float in [-1.0, 1.0]:
		var z := zc + sd * (hw - 0.12)
		var x := x0
		while x < x1 - 0.1:
			var xe := minf(x + 2.4, x1)
			m.use("concrete", Kit.shade(Color(0.92, 0.89, 0.82), m.rf(0.86, 1.0)))
			var near_end := (broken_end < 0.0 and x - x0 < 1.2) or (broken_end > 0.0 and x1 - xe < 1.2)
			if not near_end and not m.chance(0.06):
				m.box_mm(Vector3(x + 0.02, DECK_Y - 0.55, z - 0.17), Vector3(xe - 0.02, DECK_Y + 0.75, z + 0.17), 0.04)
				m.use("rustmetal", Color(0.3, 0.26, 0.23, 1.0))
				m.box(Vector3(x + 0.3, DECK_Y + 0.95, z), Vector3(0.06, 0.42, 0.06))
				m.box(Vector3((x + xe) * 0.5, DECK_Y + 1.15, z), Vector3(xe - x, 0.06, 0.06))
			x = xe
	# Splintered slab ends: hanging plates held by their steel.
	var ex := x0 if broken_end < 0.0 else x1
	for k in 18:
		m.rebar_rod(Vector3(ex - broken_end * m.rf(0.3, 1.2), DECK_Y - m.rf(0.05, 0.35), zc + m.rf(-hw, hw)), Vector3(broken_end, m.rf(-0.6, 0.1), m.rf(-0.4, 0.4)), m.rf(1.0, 2.8), 0.6)
	for k in 4:
		m.use("concrete", Color(0.72, 0.7, 0.64))
		m.slab(Vector3(ex + broken_end * m.rf(-0.2, 0.5), DECK_Y - m.rf(0.7, 1.3), zc + m.rf(-hw * 0.85, hw * 0.85)), m.rf(0.6, 1.1), m.rf(0.5, 0.9), 0.28, m.rf(0, TAU), m.rf(-0.6, 0.6), broken_end * -m.rf(0.5, 1.2), true)

func _bent(x: float) -> void:
	var zc := (DECK_Z0 + DECK_Z1) * 0.5
	m.use("concrete", Color(0.84, 0.81, 0.74))
	m.push(Transform3D(Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT), Vector3(x - 0.55, 0, zc)))
	# Crossbeam with arched haunches between two columns.
	var pts := PackedVector2Array([Vector2(-4.7, 4.55), Vector2(-4.7, 5.2), Vector2(4.7, 5.2), Vector2(4.7, 4.55), Vector2(3.7, 4.2), Vector2(3.6, 3.4), Vector2(2.3, 3.4)])
	for k in 9:
		var a := PI * k / 8.0
		pts.append(Vector2(cos(a) * 2.1, 3.4 + sin(a) * 0.95))
	pts.append_array(PackedVector2Array([Vector2(-2.3, 3.4), Vector2(-3.6, 3.4), Vector2(-3.7, 4.2)]))
	m.prism(pts, 0.0, 1.1, 0.05)
	m.pop()
	for sd: float in [-1.0, 1.0]:
		m.use("concrete", Kit.shade(Color(0.84, 0.81, 0.74), m.rf(0.9, 1.0)))
		m.box(Vector3(x, 1.75, zc + sd * 2.95), Vector3(1.06, 3.5, 1.26), 0.1)
		m.box(Vector3(x, 0.2, zc + sd * 2.95), Vector3(1.4, 0.4, 1.6), 0.06)
		# Bars showing at a spalled corner.
		for k in 3:
			m.rebar_rod(Vector3(x + 0.55, 1.0 + 0.4 * k, zc + sd * 2.95 + 0.3), Vector3(0.4, 1, 0.2), 0.7, 0.0)
		solid(Vector3(x, 2.0, zc + sd * 2.95), Vector3(1.3, 4.0, 1.5))

func _overpass() -> void:
	m.area("overpass")
	_deck(-62.0, -5.0, 1.0)
	_deck(3.6, 62.0, -1.0)
	for x: float in [-30.0, -21.0, -11.9, -6.9, 7.0, 13.0, 21.0, 30.0]:
		_bent(x)
	# The section that fell: one long slab still leaning on the left deck, its foot in the rubble beside the rails.
	m.use("concrete", Color(0.8, 0.78, 0.71))
	m.push(Transform3D(Basis(Vector3(0.50, -0.866, 0).normalized(), Vector3.FORWARD, Vector3(0.866, 0.50, 0).normalized()), Vector3(-5.5, 6.0, -44.8)))
	m.torn(0.2, -3.2, 6.6, 3.0, -0.42, 0.0, true, true, true, true, 1.0, Color(0.68, 0.66, 0.6))
	m.use("decal", Color(0.6, 0.58, 0.5))
	m.quad(Vector3(1.2, -0.06, 0.01), Vector3(3.4, -0.06, 0.01), Vector3(3.4, 0.08, 0.01), Vector3(1.2, 0.08, 0.01))
	m.quad(Vector3(4.4, -0.06, 0.01), Vector3(5.8, -0.06, 0.01), Vector3(5.8, 0.08, 0.01), Vector3(4.4, 0.08, 0.01))
	m.pop()
	solid(Vector3(-4.0, 2.2, -44.8), Vector3(3.6, 4.4, 6.2))
	p.rubble(Vector3(-2.6, 0, -41.6), 1.3, 1.5, 1.0, 26)
	p.rubble(Vector3(-3.0, 0, -48.6), 1.6, 1.3, 1.2, 28)
	p.rubble(Vector3(4.6, 0, -44.8), 1.9, 2.2, 1.5, 44)
	p.rubble(Vector3(3.2, 0, -48.4), 1.1, 1.0, 0.7, 18)
	solid(Vector3(4.6, 0.6, -44.8), Vector3(2.8, 1.2, 3.2))
	solid(Vector3(-3.0, 0.5, -48.8), Vector3(2.2, 1.0, 1.6))
	solid(Vector3(-2.9, 0.4, -41.4), Vector3(1.6, 0.8, 1.8))
	p.scatter(Vector3(0, 0, -44.5), 4.5, 7.0, 90, 0.07, 0.5)
	# Planks and a torn sheet jammed in the gap.
	for k in 10:
		p.plank(Vector3(m.rf(1.5, 4.5), 0.1, m.rf(-49, -41)), Vector3(m.rf(2.5, 6.0), m.rf(0.3, 1.6), m.rf(-48, -42)), 0.18, Color(0.6, 0.46, 0.36))
	# Wreck burning on the left deck.
	m.push_abs(Transform3D(Basis.from_euler(Vector3(0, 0.6, 0)), Vector3(-10.4, DECK_Y, -42.6)))
	v.sedan(Color(0.36, 0.22, 0.16), true, 0.8)
	m.pop()
	m.at(Vector3(-8.4, DECK_Y, -41.0))
	p.fire_pile(0.9)
	m.pop()
	fires.append({"pos": Vector3(-8.4, DECK_Y + 0.1, -41.0), "size": 1.5, "smoke": 1.0})
	fires.append({"pos": Vector3(-10.8, DECK_Y + 0.7, -42.8), "size": 1.2, "smoke": 0.6})
	# Ivy over the edges.
	m.push(Transform3D(Basis.IDENTITY, Vector3(0, 0, DECK_Z0)))
	b.ivy(-13.0, DECK_Y + 0.7, DECK_Y - 2.4, 1.6)
	b.ivy(-18.0, DECK_Y + 0.7, DECK_Y - 2.0, 1.4)
	b.ivy(15.5, DECK_Y + 0.7, DECK_Y - 2.6, 1.6)
	m.pop()

func _pipes() -> void:
	m.area("pipes")
	# Big rusty main: out of the first block, over the alley, behind the low block, into the tower.
	p.pipe(PackedVector3Array([Vector3(-18.4, 10.6, -3.0), Vector3(-18.4, 10.6, -11.0)]), 0.62, RUST)
	# Tower to the next block, carried over the overpass on lattice legs.
	p.pipe(PackedVector3Array([Vector3(-16.6, 10.9, -36.5), Vector3(-16.6, 10.9, -53.5)]), 0.75, RUST)
	for z: float in [-39.2, -50.2]:
		m.at(Vector3(-16.6, 0, z))
		p.truss(10.1, 1.5)
		m.pop()
		solid(Vector3(-16.6, 2.0, z), Vector3(1.8, 4.0, 1.1))
	# Pipe bridge across the avenue, past the overpass.
	p.pipe(PackedVector3Array([Vector3(-15.0, 9.4, -57.0), Vector3(15.0, 9.4, -57.0)]), 0.5, RUST)
	p.pipe(PackedVector3Array([Vector3(-15.0, 8.6, -58.1), Vector3(15.0, 8.6, -58.1)]), 0.24, Color(0.42, 0.4, 0.36, 0.9), 3.4)
	m.use("rustmetal", Color(0.36, 0.25, 0.19, 1.0))
	for z: float in [-56.3, -58.6]:
		for y: float in [8.2, 10.2]:
			m.box(Vector3(0, y, z), Vector3(29.4, 0.16, 0.12))
		for k in 14:
			var xa := -14.7 + k * 2.1
			m.beam(Vector3(xa, 8.2 if k % 2 == 0 else 10.2, z), Vector3(xa + 2.1, 10.2 if k % 2 == 0 else 8.2, z), 0.07, 0.07)
			m.box(Vector3(xa, 9.2, z), Vector3(0.08, 2.0, 0.08))
	for k in 8:
		m.box(Vector3(-14.7 + k * 4.2, 8.2, -57.45), Vector3(0.12, 0.12, 2.4))
	# Thin service lines higher up, nearer the start.
	p.pipe(PackedVector3Array([Vector3(-15.0, 13.2, -14.0), Vector3(15.0, 12.4, -18.0)]), 0.2, Color(0.4, 0.33, 0.28, 0.9), 4.0)
	# Street-level pipes coming out of the pavement.
	p.pipe(PackedVector3Array([Vector3(13.6, 0.0, -36.6), Vector3(13.6, 2.6, -36.6), Vector3(13.6, 2.6, -33.8), Vector3(14.9, 2.6, -33.8)]), 0.22, RUST, 1.4)
	# Cables slung between the buildings.
	for c: Array in [[Vector3(-14.4, 12.8, -8.0), Vector3(14.4, 15.5, -13.0), 3.2], [Vector3(-14.4, 16.0, -24.0), Vector3(14.4, 14.0, -29.0), 4.0], [Vector3(-14.4, 15.0, -24.6), Vector3(14.4, 13.0, -30.5), 3.2],
			[Vector3(-14.4, 19.0, -54.0), Vector3(14.4, 15.5, -60.0), 5.0], [Vector3(-14.4, 11.5, -66.0), Vector3(14.4, 14.5, -69.0), 3.0], [Vector3(-14.4, 11.0, -87.0), Vector3(14.4, 12.0, -90.0), 2.6],
			[Vector3(-14.4, 20.0, -2.0), Vector3(-14.6, 13.0, -11.0), 1.4], [Vector3(14.4, 18.0, -2.0), Vector3(14.6, 15.0, -16.0), 2.0], [Vector3(14.4, 14.0, -70.0), Vector3(14.4, 13.0, -86.0), 2.2]]:
		m.cable(c[0], c[1], c[2], 0.035, 20)

# ---------------------------------------------------------------- things on the road

func _car_solid(pos: Vector3, yaw: float) -> void:
	solid(pos + Vector3(0, 0.45, 0), Vector3(4.5, 0.9, 1.8), yaw)
	solid(pos + Vector3(0, 1.1, 0) + Basis(Vector3.UP, yaw) * Vector3(-0.35, 0, 0), Vector3(2.2, 0.7, 1.5), yaw, false)

func _vehicles() -> void:
	# [x, z, yaw, colour, burnt, crumple, missing wheel]
	for c: Array in [
		[-6.2, -3.4, 0.16, Color(0.68, 0.7, 0.7), false, 0.0, -1],
		[-9.2, -27.1, 0.06, Color(0.6, 0.2, 0.14), false, 0.3, -1],
		[8.2, -16.8, 0.45, Color(0.78, 0.74, 0.66), false, 1.0, 2],
		[6.0, -32.8, 0.85, Color(0.36, 0.22, 0.16), true, 1.0, 0],
		[10.6, -67.8, 0.28, Color(0.76, 0.72, 0.64), false, 0.5, -1],
		[18.4, -46.8, 1.2, Color(0.72, 0.68, 0.6), false, 0.2, 1],
	]:
		_seg(c[1])
		var pos := Vector3(c[0], CURB_H if on_walk(c[0], c[1]) else 0.0, c[1])
		m.at(pos, c[2])
		v.sedan(c[3], c[4], c[5], c[6])
		m.pop()
		_car_solid(pos, c[2])
		p.scatter(pos + Vector3(0, 0, 0), 3.0, 2.2, 14, 0.04, 0.12)
	_seg(-32.0)
	m.at(Vector3(11.4, 0.05, -32.6), PI - 0.22, 0.0, 0.015)
	v.box_truck(Color(0.64, 0.4, 0.3))
	m.pop()
	solid(Vector3(11.4, 1.4, -32.6), Vector3(5.9, 2.8, 2.1), PI - 0.22)
	fires.append({"pos": Vector3(8.6, 0.02, -30.9), "size": 0.55, "smoke": 0.25})
	_seg(-69.0)
	m.at(Vector3(-8.0, 0, -69.0), 0.42)
	v.van(Color(0.44, 0.5, 0.48))
	m.pop()
	solid(Vector3(-8.0, 1.0, -69.0), Vector3(4.9, 2.0, 2.0), 0.42)
	# Wrecks beyond the gate and up the side streets.
	for c: Array in [[6.0, -104.0, 1.2, Color(0.5, 0.3, 0.22)], [-6.6, -110.0, 2.0, Color(0.6, 0.62, 0.6)], [-25.0, -47.0, 0.3, Color(0.4, 0.3, 0.25)], [26.0, -82.5, 0.2, Color(0.6, 0.55, 0.48)], [7.0, 22.0, 1.9, Color(0.5, 0.52, 0.5)]]:
		m.area("outer")
		m.at(Vector3(c[0], 0, c[1]), c[2])
		v.sedan(c[3], false, 0.6)
		m.pop()

func _barrier(x: float, z: float, yaw: float, l: float = 2.4, tip: bool = false) -> void:
	_seg(z)
	var y := CURB_H if on_walk(x, z) else 0.0
	if tip:
		m.at(Vector3(x, y + 0.3, z), yaw, PI * 0.5 - 0.25)
		p.jersey(l, false)
		m.pop()
	else:
		m.at(Vector3(x, y, z), yaw, 0.0, m.rf(-0.02, 0.02))
		p.jersey(l)
		m.pop()
	solid(Vector3(x, y + 0.43, z), Vector3(l, 0.86, 0.62), yaw)

func _heap(x: float, z: float, rx: float, rz: float, h: float, n: int, block: float = 0.7) -> void:
	_seg(z)
	var y := CURB_H if on_walk(x, z) else 0.0
	p.rubble(Vector3(x, y, z), rx, rz, h, n)
	if block > 0.0:
		solid(Vector3(x, y + h * 0.35, z), Vector3(rx * 2.0 * block, h * 0.7, rz * 2.0 * block))

func _start_barricade() -> void:
	_heap(-11.2, 5.2, 2.9, 2.2, 1.7, 62, 0.75)
	_heap(-8.6, 3.2, 1.6, 1.4, 0.9, 26, 0.6)
	_barrier(-5.6, 5.4, 0.12, 2.6)
	_barrier(-3.1, 5.0, 0.35, 2.2)
	_barrier(3.2, 5.0, -0.25, 2.4)
	_barrier(5.8, 4.3, -0.28, 2.6)
	_heap(9.6, 2.4, 2.4, 2.0, 1.2, 46, 0.7)
	_heap(12.6, 4.6, 2.2, 2.6, 1.7, 46, 0.8)
	p.scatter(Vector3(0, 0, 4.0), 10.0, 3.4, 80, 0.05, 0.34)
	# End of the line behind the player: a dead train car on the rails between sheet-metal fences.
	m.area("startwall")
	for s: float in [-1.0, 1.0]:
		_sheet_wall(Vector3(s * 2.6, 0, START_WALL_Z), Vector3(s * 14.6, 0, START_WALL_Z), 3.4)
	solid(Vector3(0, 2.5, START_WALL_Z + 0.5), Vector3(30, 5.0, 1.2))
	for k in 5:
		m.at(Vector3(-13.2 + k * 0.1, CURB_H, 11.0 - k * 1.1), m.rf(0, 3))
		if k % 2 == 0:
			p.barrel([Color(0.55, 0.14, 0.08), Color(0.35, 0.4, 0.2)][k % 4 / 2])
		else:
			p.crate(m.rf(0.6, 0.9))
		m.pop()
	solid(Vector3(-13.2, 0.6, 8.9), Vector3(1.0, 1.2, 5.4))

## Patchwork fence of corrugated sheets between two ground points.
func _sheet_wall(a: Vector3, c: Vector3, h: float, wire: bool = true) -> void:
	var l := a.distance_to(c)
	var dir := (c - a).normalized()
	var yaw := atan2(-dir.z, dir.x)
	m.at(a, yaw)
	m.use("rustmetal", Color(0.3, 0.22, 0.18, 1.0))
	var n := int(l / 2.4) + 1
	for k in n + 1:
		var x := l * k / n
		m.box(Vector3(x, h * 0.53, -0.1), Vector3(0.14, h * 1.06, 0.14), 0.015)
		m.beam(Vector3(x, h * 0.8, -0.1), Vector3(x, 0.0, -1.5), 0.08, 0.08)
	for y: float in [0.5, h * 0.82]:
		m.box(Vector3(l * 0.5, y, -0.08), Vector3(l, 0.1, 0.08))
	var x := 0.4
	var i := 0
	while x < l:
		var w := m.rf(1.0, 1.5)
		var hh := h * m.rf(0.86, 1.1)
		m.at(Vector3(x + 0.1, hh * 0.5 + m.rf(-0.05, 0.06), 0.02 + 0.05 * (i % 2)), m.rf(-0.03, 0.03), m.rf(-0.03, 0.03), m.rf(-0.05, 0.05))
		m.sheet(w, hh, [Color(0.6, 0.36, 0.28), Color(0.62, 0.6, 0.55), Color(0.52, 0.42, 0.36), Color(0.5, 0.54, 0.52)][m.rng.randi() % 4], 0.05)
		m.pop()
		x += w * 0.82
		i += 1
	if l > 4.0:
		for k in 2:
			m.at(Vector3(m.rf(1.0, l - 1.0), m.rf(0.9, h - 1.0), 0.14), 0, 0, m.rf(-0.3, 0.3))
			m.sheet(m.rf(0.9, 1.3), m.rf(1.0, 1.6), Color(0.62, 0.3, 0.2))
			m.pop()
	if wire:
		p.barbed(Vector3(0, h + 0.22, 0), Vector3(l, h + 0.22, 0))
	m.pop()

func _street_props() -> void:
	# Loose barriers along the rails and out in the lanes.
	for q: Array in [[-2.9, -17.6, 0.04, 2.4], [-2.8, -26.6, -0.03, 2.4], [-2.85, -29.2, 0.02, 2.4], [-2.9, -35.0, 0.03, 2.4], [-2.8, -37.6, -0.05, 2.2],
			[3.1, -66.4, 0.03, 2.4], [3.0, -69.2, -0.04, 2.4], [-4.6, -80.4, -0.6, 2.4], [13.2, -18.8, 0.2, 2.6], [12.2, -76.2, 0.9, 2.4],
			[-9.4, -13.2, 1.1, 2.4], [8.9, -88.2, -0.5, 2.4], [2.9, -22.6, 0.06, 2.4]]:
		var along := PI * 0.5 if absf(q[0]) < 3.6 else 0.0
		_barrier(q[0], q[1], float(q[2]) + along, q[3])
	_barrier(21.6, -53.0 + 8.0, 1.2, 2.4)
	# Broken slabs by the rails, and stray concrete.
	_heap(4.3, -18.5, 1.5, 1.7, 0.9, 30, 0.65)
	_heap(-11.8, -38.2, 1.4, 1.0, 0.8, 18, 0.6)
	_heap(12.8, -51.8, 1.4, 1.0, 0.7, 16, 0.6)
	_heap(-1.8, -74.5, 0.5, 0.7, 0.4, 8, 0.0)
	_heap(8.6, -60.6, 1.0, 0.9, 0.5, 14, 0.0)
	_heap(-12.8, -71.6, 1.1, 1.4, 0.7, 18, 0.6)
	_heap(12.9, -24.6, 0.9, 1.4, 0.6, 16, 0.6)
	for k in 12:
		_seg(-k * 9.0)
		p.scatter(Vector3(0, 0.0, -2.0 - k * 8.6), 9.8, 4.4, 22, 0.04, 0.26)
		for s: float in [-1.0, 1.0]:
			p.scatter(Vector3(s * 12.6, CURB_H, -2.0 - k * 8.6), 1.7, 4.2, 12, 0.05, 0.3)
		p.papers(Vector3(0, 0.0, -2.0 - k * 8.6), 9.0, 7)
		p.bricks(Vector3([-13.0, 13.2][k % 2], CURB_H, -4.0 - k * 8.2), 0.9, 12)
	# Sawhorses, cones, barrels, crates, tyres and rubbish.
	for q: Array in [[-5.0, -27.2, 0.1], [-7.6, -38.0, -0.5], [5.0, -52.6, 0.3], [-5.6, -76.6, 0.8]]:
		_seg(q[1])
		m.at(Vector3(q[0], 0, q[1]), q[2])
		p.sawhorse()
		m.pop()
		solid(Vector3(q[0], 0.5, q[1]), Vector3(1.5, 1.0, 0.6), q[2])
	for q: Vector2 in [Vector2(-4.0, -25.4), Vector2(-5.9, -29.8), Vector2(4.4, -54.8), Vector2(-3.8, -77.8), Vector2(6.8, -5.2)]:
		_seg(q.y)
		m.at(Vector3(q.x, 0.0, q.y), m.rf(0, 3))
		p.cone()
		m.pop()
	var reds := [Color(0.58, 0.14, 0.08), Color(0.5, 0.2, 0.1), Color(0.35, 0.4, 0.2), Color(0.6, 0.42, 0.14)]
	# [x, z, kind 0 standing 1 lying, colour]
	for q: Array in [[13.4, -8.6, 0, 0], [13.7, -9.4, 1, 0], [12.8, -10.2, 0, 1], [13.6, -10.9, 1, 0], [13.2, -9.5, 0, 0],
			[12.6, -65.4, 0, 0], [13.3, -66.2, 0, 3], [12.9, -67.1, 0, 2], [-9.3, -91.0, 1, 0], [-8.4, -92.0, 0, 0], [-9.6, -92.4, 1, 1], [-7.4, -91.2, 0, 0],
			[12.2, -90.4, 1, 0], [-13.2, -31.0, 0, 2], [-13.5, -15.2, 0, 0], [13.2, -1.4, 0, 0], [12.6, -2.1, 1, 3]]:
		_seg(q[1])
		var y := CURB_H if on_walk(q[0], q[1]) else 0.0
		m.at(Vector3(q[0], y, q[1]), m.rf(0, TAU))
		p.barrel(reds[q[3]], q[2] == 1, 0.02)
		m.pop()
		solid(Vector3(q[0], y + 0.4, q[1]), Vector3(0.62, 0.8, 0.62))
	for q: Array in [[-5.0, -35.4, 1.0, 0.3], [12.9, -71.8, 1.2, 0.2], [13.0, -73.6, 1.5, -0.1], [12.4, -70.4, 0.7, 0.8], [13.4, -14.0, 1.1, 0.1], [-13.0, -62.4, 0.9, 0.2], [-12.2, -63.3, 0.6, 0.9]]:
		_seg(q[1])
		var y := CURB_H if on_walk(q[0], q[1]) else 0.0
		m.at(Vector3(q[0], y, q[1]), q[3])
		p.crate(q[2])
		m.pop()
		solid(Vector3(q[0], y + float(q[2]) * 0.5, q[1]), Vector3.ONE * float(q[2]), q[3])
	for q: Vector2 in [Vector2(-13.4, -12.6), Vector2(-12.7, -12.0), Vector2(-13.6, -11.8), Vector2(13.5, -29.0), Vector2(13.0, -28.2), Vector2(13.7, -58.0), Vector2(-13.5, -56.0), Vector2(-12.9, -55.4), Vector2(-13.6, -88.4), Vector2(13.6, -89.2)]:
		_seg(q.y)
		p.trash_bag(Vector3(q.x, CURB_H, q.y), m.rf(0.26, 0.42))
	for q: Vector3 in [Vector3(-7.4, 0, -7.0), Vector3(9.6, 0, -13.2), Vector3(9.2, 0.2, -13.0), Vector3(-9.2, 0, -73.2), Vector3(4.2, 0, -35.6)]:
		_seg(q.z)
		p.tyre(q, m.rf(0, 3))
	# Fallen timber and sheets leaning on the shopfronts.
	for k in 26:
		var s := -1.0 if k % 2 == 0 else 1.0
		var z := m.rf(-95.0, 12.0)
		if not on_walk(s * 12.0, z):
			continue
		_seg(z)
		if k % 3 == 0:
			m.at(Vector3(s * 14.0, 1.05, z), -s * PI * 0.5, 0.0, 0.0)
			m.at(Vector3.ZERO, 0.0, -0.28, m.rf(-0.1, 0.1))
			m.sheet(m.rf(0.9, 1.3), m.rf(1.9, 2.4), Buildings.PLATE_COLORS[m.rng.randi() % 6])
			m.pop()
			m.pop()
		else:
			for j in 4:
				p.plank(Vector3(s * m.rf(12.2, 13.8), CURB_H + 0.03, z + m.rf(-0.8, 0.8)), Vector3(s * m.rf(13.6, 14.3), m.rf(0.4, 2.2), z + m.rf(-0.8, 0.8)), 0.15)
	# The big debris fire under the right deck.
	m.area("overpass")
	m.at(Vector3(10.1, 0, -46.4))
	p.fire_pile(1.5)
	m.pop()
	solid(Vector3(10.1, 0.6, -46.4), Vector3(2.4, 1.2, 2.4))
	fires.append({"pos": Vector3(10.1, 0.12, -46.4), "size": 2.5, "smoke": 1.4})
	# Lamps.
	for q: Array in [[-12.0, -9.4, true], [12.0, -23.6, true], [-12.0, -33.0, false], [-12.0, -56.4, true], [12.0, -55.2, false], [-12.0, -72.0, false], [12.0, -78.0, true], [-12.0, -88.6, true], [12.0, -89.4, false], [12.0, 8.0, false]]:
		_seg(q[1])
		var left: bool = q[0] < 0.0
		if loose_boss_lamp and is_equal_approx(q[0], -12.0) and is_equal_approx(q[1], -88.6):
			boss_lamp = {"pos": Vector3(q[0], CURB_H, q[1]), "yaw": 0.0, "light": Vector3(q[0] + 2.7, 6.1, q[1])}
			continue
		m.at(Vector3(q[0], CURB_H, q[1]), 0.0 if left else PI, 0.0, m.rf(-0.03, 0.02))
		p.lamp(q[2], 6.2, 2.3, not q[2])
		m.pop()
		solid(Vector3(q[0], 1.5, q[1]), Vector3(0.36, 3.0, 0.36))
		if q[2]:
			lamps.append(Vector3(q[0] + (2.7 if left else -2.7), 6.1, q[1]))
	# Sandbag nest before the gate, and one under the right deck.
	_seg(-90.0)
	m.at(Vector3(6.6, 0, -91.6), 0.1)
	p.sandbag_wall(5.4, 5, 0.35)
	m.pop()
	solid(Vector3(6.6, 0.45, -91.4), Vector3(5.4, 0.9, 0.8), 0.1)
	_seg(-38.0)
	m.at(Vector3(14.6, CURB_H, -38.0), 0.5)
	p.sandbag_wall(4.0, 4, -0.2)
	m.pop()
	solid(Vector3(14.6, 0.5, -38.0), Vector3(4.0, 0.8, 0.7), 0.5)

# ---------------------------------------------------------------- gate and closures

func _gate() -> void:
	m.area("gatewall")
	for s: float in [-1.0, 1.0]:
		_sheet_wall(Vector3(-14.8 if s < 0.0 else GATE_HALF + 0.3, 0, GATE_Z), Vector3(-GATE_HALF - 0.3 if s < 0.0 else 14.8, 0, GATE_Z), 3.6)
		solid(Vector3(s * 8.6, 2.5, GATE_Z - 0.3), Vector3(12.8, 5.0, 1.0))
		# Gate towers.
		m.at(Vector3(s * (GATE_HALF + 0.35), 0, GATE_Z))
		m.use("concrete", Color(0.8, 0.77, 0.7))
		m.box(Vector3(0, 0.45, 0), Vector3(1.0, 0.9, 1.1), 0.07)
		p.truss(4.9, 0.6)
		m.pop()
	# Gantry over the opening.
	m.use("rustmetal", Color(0.36, 0.27, 0.22, 1.0))
	for z: float in [-0.35, 0.35]:
		m.box(Vector3(0, 4.9, GATE_Z + z), Vector3(GATE_HALF * 2.0 + 1.6, 0.18, 0.14))
		m.box(Vector3(0, 4.1, GATE_Z + z), Vector3(GATE_HALF * 2.0 + 1.6, 0.12, 0.12))
		for k in 6:
			m.beam(Vector3(-2.4 + k * 0.8, 4.1, GATE_Z + z), Vector3(-1.6 + k * 0.8, 4.9, GATE_Z + z), 0.05, 0.05)
	m.at(Vector3(0, 4.5, GATE_Z + 0.46))
	p.hazard_board(Vector3(0, -0.62, 0), GATE_HALF * 2.0 + 0.6, 0.22)
	m.use("rustmetal", Color(0.16, 0.15, 0.15, 0.5))
	m.box(Vector3(0, 0.95, 0), Vector3(3.3, 1.15, 0.16), 0.03)
	m.pop()
	# Sliding leaf: its own area so the car script can roll it open.
	m.area("gate_leaf")
	m.use("rustmetal", Color(0.34, 0.26, 0.22, 1.0))
	for x: float in [-GATE_HALF, 0.0, GATE_HALF]:
		m.box(Vector3(x, 1.95, 0), Vector3(0.12, 3.7, 0.1), 0.015)
	for y: float in [0.16, 1.9, 3.76]:
		m.box(Vector3(0, y, 0), Vector3(GATE_HALF * 2.0, 0.12, 0.1), 0.015)
	m.beam(Vector3(-GATE_HALF, 0.16, 0.0), Vector3(0, 3.7, 0.0), 0.07, 0.08)
	m.beam(Vector3(GATE_HALF, 0.16, 0.0), Vector3(0, 3.7, 0.0), 0.07, 0.08)
	for k in 4:
		m.at(Vector3(-GATE_HALF + 0.55 + k * 1.02, 1.94, -0.09 + 0.03 * (k % 2)))
		m.sheet(1.12, 3.55, [Color(0.55, 0.5, 0.45), Color(0.6, 0.36, 0.27)][k % 2], 0.03)
		m.pop()
	p.hazard_board(Vector3(0, 1.15, 0.09), GATE_HALF * 2.0 - 0.1, 0.3)
	p.barbed(Vector3(-GATE_HALF, 4.0, 0), Vector3(GATE_HALF, 4.0, 0), 0.2)
	# Checkpoint beyond the gate.
	m.area("outer")
	for q: Array in [[-3.4, -100.5, 0.2], [3.4, -100.8, -0.2], [-3.2, -105.0, 0.0], [3.3, -105.2, 0.1]]:
		m.at(Vector3(q[0], 0, q[1]), q[2])
		p.sawhorse(1.8)
		m.pop()
	p.rubble(Vector3(-9, 0, -118), 5, 3, 2.4, 40)
	p.rubble(Vector3(9, 0, -120), 5, 3, 2.4, 40)

func _closures() -> void:
	# Dead ends: each side opening is shut by a fence, a wreck or a heap you can see.
	m.area("outer")
	m.at(Vector3(-22.0, CURB_H, -7.5), PI * 0.5)
	p.chain_fence(5.0, 2.6)
	m.pop()
	solid(Vector3(-22.4, 2.0, -7.5), Vector3(1.0, 6.0, 5.4))
	p.rubble(Vector3(-25, 0.1, -7.5), 2.0, 2.0, 1.6, 26)
	for s: float in [-1.0, 1.0]:
		p.rubble(Vector3(s * 24.5, 0, -44.5), 2.2, 5.6, 2.4, 70)
		solid(Vector3(s * 24.6, 2.0, -44.5), Vector3(2.4, 6.0, 12.0))
		for k in 2:
			m.at(Vector3(s * 22.0, 0, -80.9 - k * 3.1), PI * 0.5)
			p.chain_fence(3.1, 2.5)
			m.pop()
		solid(Vector3(s * 22.4, 2.0, -82.2), Vector3(1.0, 6.0, 7.2))
		p.rubble(Vector3(s * 25.5, 0, -82.2), 2.2, 2.8, 1.5, 30)
		_heap(s * 19.6, -84.2, 1.2, 1.0, 0.8, 16, 0.6)
	# Gap between the last tower and the overpass on each side.
	m.at(Vector3(20.0, CURB_H, -36.4), 0.0)
	p.chain_fence(6.0, 2.4)
	m.pop()

func _greenery() -> void:
	for k in 420:
		var z := m.rf(-95.0, 14.0)
		var r := m.rng.randf()
		var x := 0.0
		if r < 0.4:
			x = m.rf(1.7, 3.0)
		elif r < 0.75:
			x = m.rf(10.1, 10.9)
		else:
			x = m.rf(13.4, 14.4)
		if m.chance(0.5):
			x = -x
		_seg(z)
		m.grass(Vector3(x, CURB_H if on_walk(x, z) else 0.0, z), m.rf(0.2, 0.55), Kit.shade(Color(1.0, 1.0, 0.8), m.rf(0.6, 1.05)))
	# Thick growth where the walls meet the pavement.
	for q: Array in [[-13.8, -3.5, 1.6], [-13.6, -11.0, 1.4], [-13.9, 2.0, 1.8], [13.8, -1.0, 1.6], [13.9, 6.0, 1.6], [-13.8, -24.5, 1.0], [-11.4, -52.0, 1.3], [13.6, -35.0, 1.2], [13.8, -69.6, 1.0], [-13.8, -86.5, 1.2]]:
		_seg(q[1])
		for k in 8:
			m.use("ivy", Kit.shade(Color(1, 1, 0.8), m.rf(0.55, 1.05)))
			var s := m.rf(0.6, 1.2)
			m.at(Vector3(float(q[0]) + m.rf(-0.5, 0.5) * q[2], CURB_H - 0.1, float(q[1]) + m.rf(-1, 1) * q[2]), m.rf(0, TAU), m.rf(-0.5, 0.1))
			m.card(s * 1.2, s, Rect2(0, 0, 1, 1), true)
			m.pop()
		for k in 6:
			m.grass(Vector3(float(q[0]) + m.rf(-0.7, 0.7) * q[2], CURB_H, float(q[1]) + m.rf(-1.2, 1.2) * q[2]), m.rf(0.4, 0.85))

# ---------------------------------------------------------------- skyline

func _tower(x: float, z: float, w: float, d: float, h: float, yaw: float, tint: Color, bites: Array, lit: float = 0.0) -> void:
	m.at(Vector3(x, 0, z), yaw)
	b.skyscraper(w, d, h, tint, bites, lit)
	m.pop()

func _skyline() -> void:
	m.area("skyline")
	m.use("concrete", Color(0.34, 0.32, 0.28))
	m.quad(Vector3(-420, -0.12, 160), Vector3(420, -0.12, 160), Vector3(420, -0.12, -420), Vector3(-420, -0.12, -420))
	var blue := Color(0.58, 0.72, 0.88)
	var dusk := Color(0.74, 0.74, 0.72)
	backdrop.append("skyline")
	backdrop.append("midtowers")
	m.area("midtowers")
	# Towers standing right behind the street blocks.
	_tower(37, -14, 20, 22, 74, 0.0, blue, [[3, 0.35, 48, 9, 12], [0, 0.2, 30, 5, 6]])
	_tower(-38, -71, 16, 18, 52, 0.05, blue, [[1, 0.4, 40, 7, 9]])
	_tower(38, -61, 18, 20, 48, 0.0, dusk, [[3, 0.6, 36, 8, 7]], 0.5)
	_tower(39, -92, 18, 20, 62, -0.06, blue, [[3, 0.5, 50, 8, 10]], 0.6)
	_tower(-42, -97, 20, 18, 58, 0.08, dusk, [[1, 0.5, 44, 8, 8]])
	_tower(-42, 4, 18, 26, 60, 0.0, dusk, [])
	_tower(-40, -33, 14, 20, 34, 0.0, dusk, [])
	# The avenue goes on past the gate.
	_tower(-24, -124, 18, 22, 42, 0.03, dusk, [[1, 0.5, 34, 8, 8], [0, 0.6, 22, 5, 5]], 0.5)
	_tower(29, -126, 18, 24, 34, -0.03, dusk, [[3, 0.4, 26, 8, 6]], 0.8)
	_tower(-23, -150, 16, 20, 30, 0.0, blue, [[1, 0.5, 22, 7, 7]], 0.8)
	_tower(44, -156, 20, 24, 56, 0.0, blue, [[3, 0.5, 40, 9, 9]], 0.6)
	_tower(-26, -176, 18, 22, 48, 0.1, dusk, [[1, 0.4, 36, 8, 8]], 0.6)
	_tower(60, -180, 18, 24, 60, -0.1, dusk, [], 0.6)
	m.area("skyline")
	# The landmark pair at the end of the street: one torn open, one snapped and leaning on it.
	_tower(-3, -186, 24, 24, 104, 0.12, blue, [[0, 0.7, 60, 13, 17], [0, 0.25, 34, 8, 9], [0, 0.95, 92, 12, 16], [1, 0.4, 76, 12, 22]], 0.2)
	_tower(16, -204, 18, 20, 92, 0.1, blue, [[0, 0.5, 84, 12, 13], [0, 0.8, 44, 8, 14]], 0.2)
	m.at(Vector3(37, -7, -180), 0.1, 0.0, 0.37)
	b.skyscraper(15, 15, 72, blue, [[0, 0.5, 69, 11, 8], [0, 0.2, 34, 6, 8]], 0.15)
	m.pop()
	# A second, whole overpass far down the avenue.
	m.use("concrete", Color(0.62, 0.6, 0.55))
	m.box(Vector3(0, 7.4, -140), Vector3(110, 1.6, 9), 0.1)
	for k in 6:
		m.box(Vector3(-27.5 + k * 11.0, 3.4, -140), Vector3(1.6, 6.8, 2.4), 0.1)
	for q: Array in [[-58, -190, 24, 24, 96, blue], [62, -200, 26, 24, 88, blue], [-84, -150, 24, 24, 70, dusk], [86, -140, 24, 26, 78, dusk], [-60, -270, 26, 26, 76, blue], [74, -280, 26, 26, 104, blue],
			[-30, -220, 18, 18, 52, dusk], [52, -230, 16, 16, 46, dusk], [-100, -60, 26, 30, 64, dusk], [98, -50, 26, 30, 66, dusk], [-112, -230, 26, 26, 60, blue], [118, -230, 26, 26, 58, blue],
			[-70, 40, 26, 26, 60, dusk], [70, 44, 26, 26, 64, dusk], [-26, 44, 18, 22, 36, dusk], [26, 46, 18, 22, 40, dusk], [0, 92, 30, 20, 58, blue], [-44, 90, 24, 24, 76, blue], [44, 96, 24, 24, 70, blue]]:
		var bites := []
		if m.chance(0.7):
			bites.append([0, m.rf(0.2, 0.8), float(q[4]) * m.rf(0.6, 0.95), m.rf(6, 11), m.rf(6, 14)])
		_tower(q[0], q[1], q[2], q[3], q[4], m.rf(-0.15, 0.15), q[5], bites, 0.3 if m.chance(0.5) else 0.0)
