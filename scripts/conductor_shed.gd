extends "res://scripts/conductor_kit.gd"
## The ruined engine shed of the Conductor boss car (conductor_car_1.gd). Code-built with the batching kit:
## riveted steel columns and X-braced wall bays on a sooty brick plinth, clerestory glazing, pitched roof trusses with purlins
## and a corrugated roof torn open to the smoke-filled sky, three rail tracks with sleepers and buffer stops, worn hazard
## paint, pipe runs, sagging cables, chains, an overhead travelling crane, a wall breach with its rubble heap, stores along
## the walls (crates, drums, gas bottles, spare wheelsets) and the caged amber floor beacons.
## Every wall, column, door leaf and solid prop gets a real collider (one StaticBody3D), which scripts/blade_wall.gd needs.
## After build() the car reads the outputs below to place lights, steam, sparks and light shafts.

const Mats := preload("res://scripts/conductor_materials.gd")

## Track centre lines (x). The boss charges down these.
const TRACK_X: Array[float] = [-5.5, 0.0, 5.5]
const GAUGE := 1.5
const BAY := 6.0

var hw: float = 11.0
var z0: float = -30.0
var z1: float = 18.0
var eave: float = 9.0
var ridge: float = 12.6
var door_w: float = 4.4
var door_h: float = 4.4
var layout_seed: int = 13
var roof_hole_fraction: float = 0.34
## False = the wall (clerestory) windows are open frames with no glass or glass shards (the RNG stream is unchanged).
var window_glass_visible: bool = true

## Outputs.
var floor_lamps: Array[Vector3] = []
var pendant_lamps: Array[Vector3] = []
var steam_points: Array = [] ## {pos: Vector3, dir: Vector3, strength: float}
var spark_points: Array[Vector3] = []
var roof_holes: Array[Vector3] = []
var door_leaves: Array[Node3D] = []

var M: Dictionary = {}
var _rng := RandomNumberGenerator.new()

func make_materials() -> void:
	M = {
		"frame": Mats.steel(Color(0.15, 0.15, 0.155), 0.6, 0.0, 0.7, 0.5),
		"plate": Mats.steel(Color(0.2, 0.225, 0.24), 0.6, 1.5, 0.65, 0.5),
		"door": Mats.steel(Color(0.3, 0.12, 0.09), 0.5, 1.1, 0.6, 0.5),
		"sheet": Mats.corrugated(Color(0.27, 0.29, 0.3), 0.6),
		"concrete": Mats.concrete(Color(0.3, 0.3, 0.31)),
		"bed": Mats.concrete(Color(0.17, 0.165, 0.16)),
		"hazard": Mats.hazard(0.5, 0.55),
		"brick": Mats.brick(),
		"wood_x": Mats.wood(Color(0.2, 0.12, 0.07), 0),
		"wood_y": Mats.wood(Color(0.3, 0.2, 0.11), 1),
		"rail": Mats.plain(Color(0.55, 0.53, 0.5), 0.28, 0.95),
		"rail_rust": Mats.steel(Color(0.3, 0.2, 0.14), 0.85, 0.0, 0.6, 0.6),
		"glass": Mats.glass(),
		"pipe": Mats.steel(Color(0.2, 0.27, 0.24), 0.55, 0.0, 0.7, 0.45),
		"red": Mats.steel(Color(0.5, 0.07, 0.05), 0.4, 0.0, 0.5, 0.5),
		"drum": Mats.steel(Color(0.1, 0.22, 0.3), 0.5, 0.0, 0.6, 0.45),
		"dark": Mats.plain(Color(0.03, 0.03, 0.035), 0.7, 0.4),
		"amber": Mats.lamp(Color(1.0, 0.5, 0.08), 3.2),
		"bulb": Mats.lamp(Color(1.0, 0.8, 0.55), 2.6),
		"dead": Mats.plain(Color(0.16, 0.15, 0.13), 0.4, 0.2),
	}
	no_shadow(M["amber"])
	no_shadow(M["bulb"])
	no_shadow(M["glass"])

func build(parent: Node3D) -> void:
	_rng.seed = layout_seed
	if M.is_empty():
		make_materials()
	collide_under(parent, "ShedCollision")
	_floor()
	_tracks()
	_side_walls()
	_end_walls()
	_roof()
	_crane()
	_services()
	_stores()
	_beacons()
	commit(parent, "ShedGeo")

# ---------------------------------------------------------------- floor and tracks

func _floor() -> void:
	var zc := (z0 + z1) * 0.5
	var length := z1 - z0
	quad(M["concrete"], Vector3(-hw, 0.0, z0 - 3.0), Vector3(hw, 0.0, z0 - 3.0), Vector3(hw, 0.0, z1), Vector3(-hw, 0.0, z1), Vector3.UP)
	solid_box(Vector3(0.0, -0.5, zc - 1.5), Vector3(hw * 2.0 + 4.0, 1.0, length + 7.0))
	# Hazard walkways along both walls and a striped threshold in front of the exit door.
	for s in [-1.0, 1.0]:
		var x: float = s * 8.45
		quad(M["hazard"], Vector3(x - 0.3, 0.006, z0 + 0.4), Vector3(x + 0.3, 0.006, z0 + 0.4), Vector3(x + 0.3, 0.006, z1 - 0.4), Vector3(x - 0.3, 0.006, z1 - 0.4), Vector3.UP)
	quad(M["hazard"], Vector3(-door_w * 0.5 - 0.6, 0.007, z0 + 0.3), Vector3(door_w * 0.5 + 0.6, 0.007, z0 + 0.3), Vector3(door_w * 0.5 + 0.6, 0.007, z0 + 1.5), Vector3(-door_w * 0.5 - 0.6, 0.007, z0 + 1.5), Vector3.UP)

func _tracks() -> void:
	var a := z0 + 1.9
	var b := z1 - 1.6
	for tx in TRACK_X:
		# Sunken track bed strip.
		quad(M["bed"], Vector3(tx - 1.35, 0.004, a - 0.3), Vector3(tx + 1.35, 0.004, a - 0.3), Vector3(tx + 1.35, 0.004, b + 0.3), Vector3(tx - 1.35, 0.004, b + 0.3), Vector3.UP)
		var z := a + 0.3
		var i := 0
		while z < b - 0.2:
			var skew := _rng.randf_range(-0.03, 0.03)
			box(M["wood_x"], Vector3(tx, 0.028, z), Vector3(2.35, 0.05, 0.25), 0.012, Basis(Vector3.UP, skew), 0)
			for s in [-1.0, 1.0]:
				var rx: float = tx + s * GAUGE * 0.5
				box(M["rail_rust"], Vector3(rx, 0.058, z), Vector3(0.24, 0.014, 0.17))
				bolt(M["rail_rust"], Vector3(rx - 0.09, 0.065, z + 0.04), 0.016)
				bolt(M["rail_rust"], Vector3(rx + 0.09, 0.065, z - 0.04), 0.016)
			z += 0.7
			i += 1
		for s in [-1.0, 1.0]:
			var rx: float = tx + s * GAUGE * 0.5
			box(M["rail_rust"], Vector3(rx, 0.075, (a + b) * 0.5), Vector3(0.13, 0.022, b - a))
			box(M["rail_rust"], Vector3(rx, 0.125, (a + b) * 0.5), Vector3(0.028, 0.08, b - a))
			box(M["rail_rust"], Vector3(rx, 0.178, (a + b) * 0.5), Vector3(0.07, 0.03, b - a), 0.008)
			box(M["rail"], Vector3(rx, 0.1945, (a + b) * 0.5), Vector3(0.05, 0.004, b - a)) # polished running surface
		_buffer_stop(tx, z1 - 1.35)
	# Inspection drain grates between the tracks (steam rises through two of them).
	for g in [Vector3(2.75, 0.0, 7.0), Vector3(-2.75, 0.0, -3.0), Vector3(2.75, 0.0, -13.0), Vector3(-2.75, 0.0, -21.0)]:
		_grate(g)
		steam_points.append({"pos": g + Vector3(0.0, 0.05, 0.0), "dir": Vector3.UP, "strength": 1.0})

func _grate(c: Vector3) -> void:
	box(M["dark"], c + Vector3(0.0, 0.004, 0.0), Vector3(1.3, 0.006, 1.9))
	for i in 9:
		box(M["frame"], c + Vector3(-0.56 + 0.14 * float(i), 0.014, 0.0), Vector3(0.05, 0.02, 1.8))
	for s in [-1.0, 1.0]:
		box(M["frame"], c + Vector3(0.0, 0.014, s * 0.92), Vector3(1.34, 0.022, 0.07))
		box(M["hazard"], c + Vector3(0.0, 0.007, s * 1.12), Vector3(1.7, 0.004, 0.2))
		box(M["hazard"], c + Vector3(s * 0.78, 0.007, 0.0), Vector3(0.2, 0.004, 2.04))

func _buffer_stop(x: float, z: float) -> void:
	push(Transform3D(Basis.IDENTITY, Vector3(x, 0.0, z)))
	for s in [-1.0, 1.0]:
		var rx: float = s * GAUGE * 0.5
		beam(M["frame"], Vector3(rx, 0.0, 0.2), Vector3(rx, 1.15, 0.2), 0.14, 0.14, 0.02)
		beam(M["frame"], Vector3(rx, 0.0, -1.3), Vector3(rx, 1.1, 0.12), 0.12, 0.12, 0.02)
		beam(M["frame"], Vector3(rx, 0.0, 0.95), Vector3(rx, 0.75, 0.26), 0.1, 0.1, 0.02)
		tube(M["frame"], Vector3(rx, 1.0, 0.0), Vector3(rx, 1.0, -0.32), 0.075, 0.075, 10)
		tube(M["rail"], Vector3(rx, 1.0, -0.32), Vector3(rx, 1.0, -0.38), 0.2, 0.2, 14)
	bevel_box(M["red"], Vector3(0.0, 1.0, 0.1), Vector3(2.5, 0.36, 0.2), 0.03)
	box(M["hazard"], Vector3(0.0, 1.0, -0.006), Vector3(1.1, 0.3, 0.02))
	solid_box(Vector3(0.0, 0.7, 0.0), Vector3(2.5, 1.4, 1.0))
	pop()

# ---------------------------------------------------------------- walls

func _column_zs() -> Array[float]:
	var out: Array[float] = []
	var z := z0
	while z <= z1 + 0.01:
		out.append(z)
		z += BAY
	return out

func _side_walls() -> void:
	var cols := _column_zs()
	var zc := (z0 + z1) * 0.5
	var length := z1 - z0
	for s in [-1.0, 1.0]:
		var side: float = s
		var xw := side * hw # inner face of the cladding
		# Colliders: the wall itself, each column.
		solid_box(Vector3(side * (hw + 0.5), eave * 0.5, zc), Vector3(1.0, eave, length + 2.0))
		for cz in cols:
			_column(Vector3(side * (hw - 0.26), 0.0, cz), side)
		for i in cols.size() - 1:
			var a: float = cols[i] + 0.26
			var b: float = cols[i + 1] - 0.26
			var breach := side < 0.0 and i == 4
			_wall_bay(side, xw, a, b, breach, i)
		# Eave girder and crane rail along the wall.
		ibeam(M["frame"], Vector3(side * (hw - 0.26), eave - 0.2, z0), Vector3(side * (hw - 0.26), eave - 0.2, z1), 0.3, 0.42, 0.04)
		ibeam(M["frame"], Vector3(side * (hw - 0.75), 7.05, z0 + 0.3), Vector3(side * (hw - 0.75), 7.05, z1 - 0.3), 0.26, 0.4, 0.04)
		box(M["rail"], Vector3(side * (hw - 0.75), 7.28, zc), Vector3(0.07, 0.06, length - 0.8))

func _column(base: Vector3, side: float) -> void:
	ibeam(M["frame"], base, base + Vector3(0.0, eave, 0.0), 0.44, 0.5, 0.045)
	bevel_box(M["frame"], base + Vector3(0.0, 0.03, 0.0), Vector3(0.78, 0.06, 0.7), 0.015)
	for bx in [-0.3, 0.3]:
		for bz in [-0.27, 0.27]:
			bolt(M["rail_rust"], base + Vector3(bx, 0.06, bz), 0.035)
	# Hazard-striped impact sleeve and a bracket for the crane rail.
	box(M["hazard"], base + Vector3(0.0, 0.7, 0.0), Vector3(0.56, 1.25, 0.5), 0.03, Basis.IDENTITY, 1)
	beam(M["frame"], base + Vector3(0.0, 6.85, 0.0), base + Vector3(-side * 0.72, 6.85, 0.0), 0.3, 0.14, 0.02)
	beam(M["frame"], base + Vector3(0.0, 6.2, 0.0), base + Vector3(-side * 0.66, 6.8, 0.0), 0.1, 0.1, 0.01)
	# Riveted splice plate.
	bevel_box(M["plate"], base + Vector3(-side * 0.262, 3.4, 0.0), Vector3(0.02, 0.7, 0.36), 0.008)
	solid_box(base + Vector3(0.0, eave * 0.5, 0.0), Vector3(0.52, eave, 0.46))

func _wall_bay(side: float, xw: float, a: float, b: float, breach: bool, index: int) -> void:
	var mid := (a + b) * 0.5
	var span := b - a
	var xin := xw - side * 0.02
	var plinth := 1.4
	var girt := 6.2
	var glass_top := 8.1
	# Brick plinth with a stone cap.
	box(M["brick"], Vector3(xw - side * 0.14, plinth * 0.5, mid), Vector3(0.3, plinth, span))
	box(M["concrete"], Vector3(xw - side * 0.17, plinth + 0.04, mid), Vector3(0.4, 0.09, span), 0.02, Basis.IDENTITY, 2)
	if breach:
		_breach(side, xw, a, b, plinth, girt)
	else:
		# Plate cladding, girts and the X brace.
		box(M["plate"], Vector3(xw + side * 0.03, (plinth + girt) * 0.5, mid), Vector3(0.06, girt - plinth, span))
		for gy in [plinth + 0.2, 3.8, girt]:
			beam(M["frame"], Vector3(xin - side * 0.07, gy, a), Vector3(xin - side * 0.07, gy, b), 0.16, 0.12, 0.015)
		var x2 := xin - side * 0.1
		beam(M["frame"], Vector3(x2, plinth + 0.28, a + 0.05), Vector3(x2, girt - 0.08, b - 0.05), 0.11, 0.07, 0.01, Vector3(side, 0.0, 0.0))
		beam(M["frame"], Vector3(x2 - side * 0.05, girt - 0.08, a + 0.05), Vector3(x2 - side * 0.05, plinth + 0.28, b - 0.05), 0.11, 0.07, 0.01, Vector3(side, 0.0, 0.0))
		prism(M["plate"], ngon(0.26, 8), frame(Vector3(x2 - side * 0.02, 3.76, mid), Vector3(x2 - side * 0.1, 3.76, mid)), 0.0, 0.07)
		for k in 4:
			var ang := TAU * (float(k) + 0.5) / 4.0
			bolt(M["rail_rust"], Vector3(x2 - side * 0.09, 3.76 + sin(ang) * 0.16, mid + cos(ang) * 0.16), 0.03, Vector3(-side, 0.0, 0.0))
	# Clerestory: mullioned glazing, some panes gone.
	var panes := 5
	var pw := span / float(panes)
	for p in panes:
		var pz := a + pw * (float(p) + 0.5)
		var gone := _rng.randf() < 0.26 or (breach and p > 0 and p < 4)
		if not gone:
			if window_glass_visible: quad(M["glass"], Vector3(xw, girt + 0.1, pz - pw * 0.5), Vector3(xw, girt + 0.1, pz + pw * 0.5), Vector3(xw, glass_top, pz + pw * 0.5), Vector3(xw, glass_top, pz - pw * 0.5), Vector3(-side, 0.0, 0.0))
		elif _rng.randf() < 0.6: # a jagged shard left in the frame
			if window_glass_visible: tri(M["glass"], Vector3(xw, girt + 0.1, pz - pw * 0.5), Vector3(xw, girt + 0.1, pz + pw * 0.3), Vector3(xw, girt + 0.9, pz - pw * 0.4), Vector3(-side, 0.0, 0.0))
		if p > 0:
			beam(M["frame"], Vector3(xin, girt + 0.05, pz - pw * 0.5), Vector3(xin, glass_top, pz - pw * 0.5), 0.05, 0.06)
	beam(M["frame"], Vector3(xin, (girt + glass_top) * 0.5, a), Vector3(xin, (girt + glass_top) * 0.5, b), 0.05, 0.05)
	beam(M["frame"], Vector3(xin - side * 0.05, glass_top + 0.06, a), Vector3(xin - side * 0.05, glass_top + 0.06, b), 0.14, 0.12, 0.015)
	quad(M["sheet"], Vector3(xw, glass_top + 0.1, a - 0.3), Vector3(xw, glass_top + 0.1, b + 0.3), Vector3(xw, eave, b + 0.3), Vector3(xw, eave, a - 0.3), Vector3(-side, 0.0, 0.0))
	if index % 2 == 1 and not breach:
		# Wall lamp bracket (dead) and a stencilled bay plate.
		beam(M["frame"], Vector3(xin, 5.3, mid), Vector3(xin - side * 0.5, 5.45, mid), 0.05, 0.05)
		tube(M["dead"], Vector3(xin - side * 0.5, 5.48, mid), Vector3(xin - side * 0.5, 5.2, mid), 0.07, 0.2, 10)

## The left wall has been punched in: torn plate edges, a bent girt, and a heap of brick and steel spilling onto the floor.
func _breach(side: float, xw: float, a: float, b: float, plinth: float, girt: float) -> void:
	var mid := (a + b) * 0.5
	var xin := xw - side * 0.02
	var inward := Vector3(-side, 0.0, 0.0)
	# What is left of the cladding: jagged teeth along both columns and the top girt.
	var teeth := 7
	for t in teeth:
		var u0 := float(t) / float(teeth)
		var u1 := float(t + 1) / float(teeth)
		var y0 := lerpf(plinth, girt, u0)
		var y1 := lerpf(plinth, girt, u1)
		var d0 := _rng.randf_range(0.35, 1.5)
		var d1 := _rng.randf_range(0.35, 1.5)
		tri(M["plate"], Vector3(xw, y0, a), Vector3(xw, y1, a), Vector3(xw - side * _rng.randf_range(0.0, 0.5), (y0 + y1) * 0.5, a + d0), inward)
		tri(M["plate"], Vector3(xw, y0, b), Vector3(xw, y1, b), Vector3(xw - side * _rng.randf_range(0.0, 0.5), (y0 + y1) * 0.5, b - d1), inward)
		var zt0 := lerpf(a, b, u0)
		var zt1 := lerpf(a, b, u1)
		tri(M["plate"], Vector3(xw, girt, zt0), Vector3(xw, girt, zt1), Vector3(xw - side * _rng.randf_range(0.0, 0.4), girt - _rng.randf_range(0.4, 1.6), (zt0 + zt1) * 0.5), inward)
	beam(M["frame"], Vector3(xin - side * 0.07, girt, a), Vector3(xin - side * 0.07, girt, b), 0.16, 0.12, 0.015)
	# Bent girt and a fallen brace.
	beam(M["frame"], Vector3(xin - side * 0.07, 3.8, a), Vector3(xin - side * 0.9, 2.9, a + 2.1), 0.16, 0.12, 0.015)
	beam(M["frame"], Vector3(xin - side * 0.3, 5.9, b - 0.1), Vector3(xin - side * 2.2, 0.5, mid + 0.4), 0.11, 0.07, 0.01)
	ibeam(M["frame"], Vector3(xin - side * 0.2, 1.9, a + 0.6), Vector3(xin - side * 2.9, 0.16, b - 0.5), 0.26, 0.32, 0.035)
	# Rubble heap: a brick mound with loose bricks and plate scraps.
	for h in [[0.0, 2.0, 1.6, 0.55], [-1.3, 1.6, 1.3, 0.45], [1.5, 1.5, 1.4, 0.4], [0.4, 2.6, 1.0, 0.3]]:
		ball(M["brick"], Vector3(xw - side * float(h[2]) * 0.55, 0.0, mid + float(h[0])), float(h[1]), 10, 5, Vector3(float(h[2]) / float(h[1]), float(h[3]) / float(h[1]) * 1.6, 1.0), 0.0, 1.0)
	# Broken slabs of the plinth and wall, tumbled on top.
	for k in 26:
		var sp := Vector3(xw - side * _rng.randf_range(0.2, 2.8), 0.0, mid + _rng.randf_range(-2.6, 2.6))
		sp.y = maxf(1.35 - absf(sp.x - xw) * 0.42 - absf(sp.z - mid) * 0.2, 0.12) + _rng.randf_range(0.0, 0.25)
		var sb := Basis.from_euler(Vector3(_rng.randf_range(-0.7, 0.7), _rng.randf() * TAU, _rng.randf_range(-0.7, 0.7)))
		bevel_box(M["brick"] if k % 4 != 0 else M["concrete"], sp, Vector3(_rng.randf_range(0.45, 1.25), _rng.randf_range(0.22, 0.42), _rng.randf_range(0.4, 0.9)), 0.03, sb)
	for k in 46:
		var p := Vector3(xw - side * _rng.randf_range(0.3, 3.6), 0.0, mid + _rng.randf_range(-2.9, 2.9))
		p.y = maxf(1.5 - absf(p.x - xw) * 0.45 - absf(p.z - mid) * 0.25, 0.0) + 0.05
		var bas := Basis.from_euler(Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf() * TAU, _rng.randf_range(-0.6, 0.6)))
		box(M["brick"], p, Vector3(0.22, 0.075, 0.105), 0.0, bas)
	for k in 7:
		var p2 := Vector3(xw - side * _rng.randf_range(0.8, 3.2), _rng.randf_range(0.1, 0.9), mid + _rng.randf_range(-2.4, 2.4))
		var bas2 := Basis.from_euler(Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf() * TAU, _rng.randf_range(-1.2, 1.2)))
		box(M["plate"], p2, Vector3(_rng.randf_range(0.5, 1.2), 0.02, _rng.randf_range(0.4, 0.9)), 0.0, bas2)
	solid_box(Vector3(xw - side * 0.9, 0.8, mid), Vector3(1.8, 1.6, 4.6))
	solid_box(Vector3(xw - side * 2.1, 0.4, mid), Vector3(1.4, 0.8, 3.2))
	spark_points.append(Vector3(xw - side * 0.6, 5.6, b - 0.6))

func _end_walls() -> void:
	# Exit end (z0): plate wall with the roller-door portal in the middle, hazard jambs, a gable of corrugated sheet and a
	# dead extractor fan. The door leaves themselves are separate nodes so the car can slide them open.
	var dw := door_w * 0.5
	var zi := z0 + 0.02
	for s in [-1.0, 1.0]:
		var side: float = s
		var cx := side * (dw + (hw - dw) * 0.5)
		box(M["brick"], Vector3(cx, 0.7, z0 - 0.14), Vector3(hw - dw, 1.4, 0.3))
		box(M["plate"], Vector3(cx, (1.4 + eave) * 0.5, z0 - 0.03), Vector3(hw - dw, eave - 1.4, 0.06))
		solid_box(Vector3(cx, eave * 0.5, z0 - 0.5), Vector3(hw - dw, eave, 1.0))
		# Jamb: a heavy hazard-striped post with a riveted cap.
		box(M["hazard"], Vector3(side * (dw + 0.3), door_h * 0.5, zi + 0.2), Vector3(0.6, door_h, 0.5), 0.04, Basis.IDENTITY, 1)
		bevel_box(M["frame"], Vector3(side * (dw + 0.3), door_h + 0.15, zi + 0.2), Vector3(0.8, 0.3, 0.66), 0.04)
		solid_box(Vector3(side * (dw + 0.3), door_h * 0.5, zi + 0.2), Vector3(0.6, door_h, 0.5))
		for gy in [3.4, 6.2]:
			beam(M["frame"], Vector3(side * (dw + 0.6), gy, zi + 0.07), Vector3(side * hw, gy, zi + 0.07), 0.16, 0.12, 0.015, Vector3(0.0, 0.0, 1.0))
		beam(M["frame"], Vector3(side * (dw + 0.7), 1.6, zi + 0.1), Vector3(side * (hw - 0.6), 6.1, zi + 0.1), 0.11, 0.07, 0.01, Vector3(0.0, 0.0, 1.0))
		beam(M["frame"], Vector3(side * (dw + 0.7), 6.1, zi + 0.15), Vector3(side * (hw - 0.6), 1.6, zi + 0.15), 0.11, 0.07, 0.01, Vector3(0.0, 0.0, 1.0))
	# Lintel girder and the wall above the door.
	ibeam(M["frame"], Vector3(-dw - 0.7, door_h + 0.55, zi + 0.2), Vector3(dw + 0.7, door_h + 0.55, zi + 0.2), 0.5, 0.5, 0.05)
	box(M["plate"], Vector3(0.0, (door_h + 0.8 + eave) * 0.5, z0 - 0.03), Vector3(door_w, eave - door_h - 0.8, 0.06))
	solid_box(Vector3(0.0, (door_h + eave) * 0.5 + 0.2, z0 - 0.5), Vector3(door_w + 0.2, eave - door_h - 0.4, 1.0))
	# Vestibule behind the door (the next car's coupling): dark walls so the opened door shows depth, closed at the back.
	for s in [-1.0, 1.0]:
		box(M["dark"], Vector3(s * (dw + 0.1), door_h * 0.5, z0 - 1.6), Vector3(0.2, door_h, 3.0))
		solid_box(Vector3(s * (dw + 0.5), door_h * 0.5, z0 - 1.6), Vector3(1.0, door_h, 3.2))
	box(M["dark"], Vector3(0.0, door_h + 0.1, z0 - 1.6), Vector3(door_w + 0.4, 0.2, 3.0))
	box(M["dark"], Vector3(0.0, door_h * 0.5, z0 - 3.1), Vector3(door_w + 0.4, door_h, 0.2))
	solid_box(Vector3(0.0, door_h * 0.5, z0 - 3.5), Vector3(door_w + 2.0, door_h, 1.0))
	_gable(z0, 1.0, true)
	# Entry end (z1): three pairs of riveted shed doors, shut and chained, one per track.
	solid_box(Vector3(0.0, eave * 0.5, z1 + 0.5), Vector3(hw * 2.0 + 2.0, eave, 1.0))
	box(M["plate"], Vector3(0.0, eave * 0.5, z1 + 0.05), Vector3(hw * 2.0, eave, 0.06))
	var zf := z1 - 0.02
	for tx in TRACK_X:
		for s in [-1.0, 1.0]:
			var cx2: float = tx + s * 1.02
			bevel_box(M["door"], Vector3(cx2, 2.6, zf - 0.05), Vector3(1.98, 5.2, 0.1), 0.02)
			beam(M["frame"], Vector3(cx2 - 0.9, 0.25, zf - 0.13), Vector3(cx2 + 0.9, 5.0, zf - 0.13), 0.1, 0.05, 0.01, Vector3(0.0, 0.0, 1.0))
			beam(M["frame"], Vector3(cx2 - 0.9, 5.0, zf - 0.16), Vector3(cx2 + 0.9, 0.25, zf - 0.16), 0.1, 0.05, 0.01, Vector3(0.0, 0.0, 1.0))
			for hy in [0.9, 2.6, 4.3]:
				box(M["frame"], Vector3(cx2 + s * 0.85, hy, zf - 0.13), Vector3(0.3, 0.12, 0.05))
		box(M["hazard"], Vector3(tx, 5.42, zf - 0.08), Vector3(4.3, 0.36, 0.14))
		cable(M["rail_rust"], Vector3(tx - 0.5, 2.6, zf - 0.2), Vector3(tx + 0.5, 2.6, zf - 0.2), 0.28, 0.025, 8)
		bevel_box(M["rail"], Vector3(tx, 2.3, zf - 0.22), Vector3(0.14, 0.18, 0.06), 0.015)
	for px in [-2.75, 2.75, -8.6, 8.6]:
		beam(M["frame"], Vector3(px, 0.0, zf - 0.12), Vector3(px, eave, zf - 0.12), 0.3, 0.22, 0.03)
	_gable(z1, -1.0, false)

func _gable(z: float, inward: float, fan_on: bool) -> void:
	var zi := z + inward * 0.02
	var hint := Vector3(0.0, 0.0, inward)
	tri(M["sheet"], Vector3(-hw, eave, z), Vector3(hw, eave, z), Vector3(0.0, ridge, z), hint)
	if fan_on:
		var c := Vector3(0.0, eave + 1.35, zi + inward * 0.06)
		var xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), c)
		ring(M["frame"], xf, 1.05, 0.09, 20, 6)
		disc(M["dark"], c - hint * 0.04, hint, 1.02, 20)
		for k in 5:
			var ang := TAU * float(k) / 5.0 + 0.3
			var dir := Vector3(cos(ang), sin(ang), 0.0)
			quad(M["plate"], c + dir * 0.15 + hint * 0.02, c + dir * 0.95 + dir.rotated(Vector3(0.0, 0.0, 1.0), 0.5) * 0.25 + hint * 0.08,
				c + dir * 0.95 - dir.rotated(Vector3(0.0, 0.0, 1.0), 0.5) * 0.1 + hint * 0.02, c + dir * 0.15 - hint * 0.01, hint)
		ball(M["frame"], c + hint * 0.05, 0.16, 10, 6)

# ---------------------------------------------------------------- roof

func _roof() -> void:
	var cols := _column_zs()
	var rise := ridge - eave
	# Trusses on every column line.
	for cz in cols:
		_truss(cz, rise)
	# Purlins.
	var slope_n := 5
	for s in [-1.0, 1.0]:
		for k in slope_n + 1:
			var u := float(k) / float(slope_n)
			var px: float = s * hw * (1.0 - u)
			var py := eave + rise * u + 0.16
			beam(M["frame"], Vector3(px, py, z0), Vector3(px, py, z1), 0.1, 0.14, 0.01)
	# Longitudinal lattice girders under the trusses.
	for s in [-1.0, 1.0]:
		var gx: float = s * hw * 0.5
		for i in cols.size() - 1:
			var a: float = cols[i]
			var b: float = cols[i + 1]
			beam(M["frame"], Vector3(gx, eave - 0.05, a), Vector3(gx, eave - 0.05, b), 0.12, 0.1, 0.01)
			beam(M["frame"], Vector3(gx, eave - 0.95, a), Vector3(gx, eave - 0.95, b), 0.12, 0.1, 0.01)
			var steps := 4
			for k in steps:
				var za := lerpf(a, b, float(k) / float(steps))
				var zb := lerpf(a, b, float(k + 1) / float(steps))
				var up_first := k % 2 == 0
				beam(M["frame"], Vector3(gx, eave - (0.95 if up_first else 0.05), za), Vector3(gx, eave - (0.05 if up_first else 0.95), zb), 0.06, 0.06)
	# Corrugated sheets: a grid per bay and slope; some are gone, some hang by a corner.
	var strips := 4
	for i in cols.size() - 1:
		var a2: float = cols[i]
		var b2: float = cols[i + 1]
		for s in [-1.0, 1.0]:
			for k in strips:
				var u0 := float(k) / float(strips)
				var u1 := float(k + 1) / float(strips)
				var p_low := Vector3(s * hw * (1.0 - u0), eave + rise * u0 + 0.25, 0.0)
				var p_high := Vector3(s * hw * (1.0 - u1), eave + rise * u1 + 0.25, 0.0)
				for half in 2:
					var za := lerpf(a2, b2, float(half) * 0.5)
					var zb := lerpf(a2, b2, float(half + 1) * 0.5)
					var roll := _rng.randf()
					var near_edge := (i == 0 or i == cols.size() - 2)
					var hole := roll < roof_hole_fraction * (0.5 if near_edge else 1.15) * (1.3 if k >= 1 else 0.7)
					var q0 := p_low + Vector3(0.0, 0.0, za)
					var q1 := p_low + Vector3(0.0, 0.0, zb)
					var q2 := p_high + Vector3(0.0, 0.0, zb)
					var q3 := p_high + Vector3(0.0, 0.0, za)
					var up := Vector3(s * rise, hw, 0.0).normalized()
					if not hole:
						quad(M["sheet"], q0, q1, q2, q3, up)
						continue
					roof_holes.append((q0 + q1 + q2 + q3) * 0.25)
					var kind := _rng.randf()
					if kind < 0.3: # hangs from its upper edge
						var drop := (p_low - p_high).length()
						var swing := _rng.randf_range(0.5, 1.2)
						var dn := Vector3(s * sin(swing) * 0.35, -cos(swing * 0.4), 0.0).normalized() * drop
						quad(M["sheet"], q3, q2, q2 + dn + Vector3(0.0, 0.0, _rng.randf_range(-0.4, 0.4)), q3 + dn * _rng.randf_range(0.6, 1.0), Vector3(-s, 0.2, 0.0))
					elif kind < 0.62: # a torn corner is left
						tri(M["sheet"], q3, q2, q0.lerp(q3, _rng.randf_range(0.3, 0.7)), up)
					elif kind < 0.8:
						tri(M["sheet"], q0, q1, q1.lerp(q2, _rng.randf_range(0.3, 0.8)), up)
	# Ridge cap.
	beam(M["frame"], Vector3(0.0, ridge + 0.3, z0), Vector3(0.0, ridge + 0.3, z1), 0.5, 0.08, 0.03)

func _truss(z: float, rise: float) -> void:
	var bl := Vector3(-hw + 0.1, eave, z)
	var br := Vector3(hw - 0.1, eave, z)
	var apex := Vector3(0.0, eave + rise, z)
	var up_z := Vector3(0.0, 0.0, 1.0)
	beam(M["frame"], bl, br, 0.2, 0.26, 0.02, up_z)
	beam(M["frame"], bl, apex, 0.2, 0.24, 0.02, up_z)
	beam(M["frame"], br, apex, 0.2, 0.24, 0.02, up_z)
	var n := 3
	for s in [-1.0, 1.0]:
		for k in range(1, n + 1):
			var u := float(k) / float(n)
			var x: float = s * (hw - 0.1) * (1.0 - u)
			var top := Vector3(x, eave + rise * u, z)
			var bot := Vector3(x, eave, z)
			if k < n or s < 0.0:
				beam(M["frame"], bot, top, 0.1, 0.1, 0.01, up_z)
			var prev := Vector3(s * (hw - 0.1) * (1.0 - float(k - 1) / float(n)), eave, z)
			beam(M["frame"], prev, top, 0.08, 0.1, 0.01, up_z)
			# Gusset plates.
			box(M["plate"], bot + Vector3(0.0, 0.06, 0.0), Vector3(0.5, 0.42, 0.25))
			box(M["plate"], top - Vector3(0.0, 0.1, 0.0), Vector3(0.46, 0.36, 0.24))
	# Knee braces down to the columns.
	for s in [-1.0, 1.0]:
		beam(M["frame"], Vector3(s * (hw - 0.3), eave - 1.5, z), Vector3(s * (hw - 2.2), eave - 0.1, z), 0.1, 0.12, 0.01, up_z)

# ---------------------------------------------------------------- crane, pipes, cables

func _crane() -> void:
	var cz := z1 - 5.0
	var y := 7.6
	for dz in [-0.7, 0.7]:
		ibeam(M["red"], Vector3(-hw + 0.5, y, cz + dz), Vector3(hw - 0.5, y, cz + dz), 0.34, 0.62, 0.05)
	for s in [-1.0, 1.0]:
		bevel_box(M["frame"], Vector3(s * (hw - 0.75), y - 0.1, cz), Vector3(0.5, 0.5, 2.2), 0.05)
		for dz in [-0.8, 0.8]:
			tube(M["rail"], Vector3(s * (hw - 0.75) - 0.12, 7.42, cz + dz), Vector3(s * (hw - 0.75) + 0.12, 7.42, cz + dz), 0.13, 0.13, 12)
	box(M["hazard"], Vector3(0.0, y, cz + 0.88), Vector3(6.0, 0.4, 0.02))
	# Trolley, hoist drum, chain and hook, left where it stopped.
	var tx := 3.4
	bevel_box(M["frame"], Vector3(tx, y + 0.45, cz), Vector3(1.5, 0.3, 1.8), 0.04)
	tube(M["rail_rust"], Vector3(tx - 0.5, y + 0.1, cz), Vector3(tx + 0.5, y + 0.1, cz), 0.26, 0.26, 12)
	_chain(Vector3(tx, y - 0.15, cz), 2.6)
	_hook(Vector3(tx, y - 2.75, cz))
	# Two more chains hang from the trusses.
	_chain(Vector3(-7.2, eave - 0.1, -9.0), 3.4)
	_hook(Vector3(-7.2, eave - 3.5, -9.0))
	_chain(Vector3(7.6, eave - 0.1, -21.0), 2.2)

func _chain(top: Vector3, length: float) -> void:
	var n := int(length / 0.13)
	for i in n:
		var c := top - Vector3(0.0, 0.065 + 0.13 * float(i), 0.0)
		var b := Basis(Vector3.UP, PI * 0.5 if i % 2 == 0 else 0.0) * Basis(Vector3.RIGHT, PI * 0.5)
		ring(M["rail_rust"], Transform3D(b.scaled(Vector3(0.7, 1.0, 1.0)), c), 0.07, 0.018, 8, 4)

func _hook(top: Vector3) -> void:
	bevel_box(M["red"], top - Vector3(0.0, 0.12, 0.0), Vector3(0.3, 0.3, 0.22), 0.04)
	ring(M["frame"], Transform3D(Basis(Vector3.RIGHT, PI * 0.5), top - Vector3(0.0, 0.5, 0.0)), 0.18, 0.045, 12, 6, PI * 0.1, PI * 1.45)
	tube(M["frame"], top - Vector3(0.0, 0.25, 0.0), top - Vector3(-0.18, 0.5, 0.0), 0.045, 0.045, 6)

func _services() -> void:
	# Pipe runs along the right wall with flanges, a valve wheel and drops; steam leaks from two joints.
	var x := hw - 0.55
	for py in [4.6, 5.0]:
		tube(M["pipe"], Vector3(x, py, z0 + 0.4), Vector3(x, py, z1 - 0.4), 0.11 if py < 4.8 else 0.07, -1.0, 10)
		var z := z0 + 2.0
		while z < z1:
			tube(M["pipe"], Vector3(x, py, z - 0.04), Vector3(x, py, z + 0.04), 0.17 if py < 4.8 else 0.11, -1.0, 10)
			z += 3.0
	for dz in [-21.0, -3.0, 9.0]:
		pipe(M["pipe"], PackedVector3Array([Vector3(x, 4.6, dz), Vector3(x - 0.3, 4.6, dz), Vector3(x - 0.3, 0.0, dz)]), 0.08, 8)
		ring(M["red"], Transform3D(Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5), Vector3(x - 0.46, 1.3, dz)), 0.17, 0.02, 14, 5)
		tube(M["frame"], Vector3(x - 0.3, 1.3, dz), Vector3(x - 0.48, 1.3, dz), 0.025, 0.025, 6)
	steam_points.append({"pos": Vector3(x - 0.1, 4.6, -15.0), "dir": Vector3(-1.0, 0.25, 0.1), "strength": 0.7})
	steam_points.append({"pos": Vector3(x - 0.1, 5.0, 3.0), "dir": Vector3(-0.8, -0.3, 0.0), "strength": 0.6})
	# Left wall: a cable tray with drooping cable bundles.
	var lx := -hw + 0.5
	box(M["frame"], Vector3(lx, 5.4, (z0 + z1) * 0.5), Vector3(0.32, 0.04, z1 - z0 - 1.0))
	var cz := z0 + 1.0
	while cz < z1 - 6.0:
		cable(M["dark"], Vector3(lx, 5.36, cz), Vector3(lx - 0.02, 5.36, cz + 6.0), _rng.randf_range(0.25, 0.7), 0.035, 8)
		cz += 6.0
	# Cables slung between trusses; two of them have snapped and spit sparks.
	var cols := _column_zs()
	for i in cols.size() - 1:
		var cx := _rng.randf_range(-7.0, 7.0)
		cable(M["dark"], Vector3(cx, eave - 0.1, cols[i]), Vector3(cx + _rng.randf_range(-2.0, 2.0), eave - 0.1, cols[i + 1]), _rng.randf_range(0.5, 1.5), 0.03, 10)
	for sp in [Vector3(-3.6, eave - 0.1, -12.0), Vector3(6.3, eave - 0.1, 0.0)]:
		var end: Vector3 = sp + Vector3(_rng.randf_range(-0.6, 0.6), -_rng.randf_range(2.2, 3.2), _rng.randf_range(-0.8, 0.8))
		pipe(M["dark"], PackedVector3Array([sp, sp.lerp(end, 0.5) + Vector3(0.3, 0.0, 0.2), end]), 0.03, 5)
		ball(M["amber"], end, 0.035, 6, 4)
		spark_points.append(end)
	# Pendant lamps under the lattice girders: most are dead, the lit ones sway (the car adds the light).
	for lp in [Vector3(-5.5, 0.0, 6.0), Vector3(5.5, 0.0, -6.0), Vector3(-5.5, 0.0, -18.0), Vector3(5.5, 0.0, 12.0), Vector3(-5.5, 0.0, -6.0), Vector3(5.5, 0.0, -18.0)]:
		var top := Vector3(lp.x, eave - 0.95, lp.z)
		var lit := pendant_lamps.size() < 3
		tube(M["dark"], top, top - Vector3(0.0, 1.1, 0.0), 0.015, 0.015, 5)
		tube(M["frame"], top - Vector3(0.0, 1.1, 0.0), top - Vector3(0.0, 1.45, 0.0), 0.08, 0.42, 14, false)
		disc(M["bulb"] if lit else M["dead"], top - Vector3(0.0, 1.44, 0.0), Vector3.DOWN, 0.3, 12)
		if lit:
			pendant_lamps.append(top - Vector3(0.0, 1.5, 0.0))

# ---------------------------------------------------------------- stores along the walls

func _stores() -> void:
	# Left of the entry: oil drums and a plank crate (as in the concept). Right: crate stack with a hose reel.
	_drum(Vector3(-9.7, 0.0, 13.0), false)
	_drum(Vector3(-9.9, 0.0, 11.9), false)
	_drum(Vector3(-8.9, 0.0, 12.3), true)
	_crate(Vector3(-9.6, 0.0, 9.6), Vector3(1.3, 1.0, 1.3), 0.2)
	_crate(Vector3(9.6, 0.0, 10.4), Vector3(1.5, 1.2, 1.5), -0.12)
	_crate(Vector3(9.75, 1.2, 10.5), Vector3(1.0, 0.8, 1.0), 0.3)
	_crate(Vector3(9.8, 0.0, 8.6), Vector3(1.1, 0.9, 1.4), 0.05)
	ring(M["red"], Transform3D(Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5), Vector3(9.0, 0.55, 12.6)), 0.4, 0.13, 16, 6)
	tube(M["frame"], Vector3(8.82, 0.55, 12.6), Vector3(9.18, 0.55, 12.6), 0.14, 0.14, 10)
	solid_box(Vector3(9.0, 0.5, 12.6), Vector3(0.5, 1.0, 1.0))
	# Spare wheelsets against the left wall.
	_wheelset(Vector3(-9.5, 0.0, -13.5), 0.0)
	_wheelset(Vector3(-9.6, 0.0, -16.2), 0.06)
	# Gas bottles and a work bench on the right.
	for k in 3:
		var gb := Vector3(10.1, 0.0, -9.4 - 0.5 * float(k))
		tube(M["drum"] if k != 1 else M["red"], gb, gb + Vector3(0.0, 1.3, 0.0), 0.17, 0.17, 10)
		ball(M["drum"] if k != 1 else M["red"], gb + Vector3(0.0, 1.3, 0.0), 0.17, 10, 4, Vector3.ONE, 0.0, 1.0)
		tube(M["rail"], gb + Vector3(0.0, 1.45, 0.0), gb + Vector3(0.0, 1.6, 0.0), 0.05, 0.05, 6)
	cable(M["rail_rust"], Vector3(10.3, 1.0, -9.1), Vector3(10.3, 1.0, -10.7), 0.12, 0.02, 6)
	solid_box(Vector3(10.1, 0.8, -9.9), Vector3(0.7, 1.6, 1.7))
	bevel_box(M["wood_x"], Vector3(9.9, 0.95, -13.2), Vector3(1.1, 0.1, 2.6), 0.02)
	for lz in [-14.3, -12.1]:
		for lx in [9.5, 10.3]:
			beam(M["frame"], Vector3(lx, 0.0, lz), Vector3(lx, 0.9, lz), 0.08, 0.08)
	bevel_box(M["red"], Vector3(9.9, 1.13, -13.6), Vector3(0.5, 0.26, 0.9), 0.03)
	bevel_box(M["frame"], Vector3(9.8, 1.1, -12.5), Vector3(0.35, 0.2, 0.3), 0.03)
	solid_box(Vector3(9.9, 0.6, -13.2), Vector3(1.1, 1.2, 2.6))
	_drum(Vector3(9.9, 0.0, -21.0), false)
	_drum(Vector3(9.7, 0.0, -22.2), false)
	_drum(Vector3(-9.8, 0.0, -22.5), true)
	_crate(Vector3(-9.7, 0.0, -24.6), Vector3(1.2, 1.1, 1.2), 0.1)
	# Coal heap in the far left corner.
	ball(M["dark"], Vector3(-9.6, 0.0, 15.6), 1.5, 12, 5, Vector3(0.9, 0.55, 1.0), 0.0, 1.0)
	for k in 30:
		var cp := Vector3(-9.6 + _rng.randf_range(-1.5, 1.6), 0.0, 15.6 + _rng.randf_range(-1.6, 1.4))
		cp.y = maxf(0.75 - cp.distance_to(Vector3(-9.6, 0.0, 15.6)) * 0.45, 0.02)
		bevel_box(M["dark"], cp, Vector3.ONE * _rng.randf_range(0.1, 0.24), 0.03, Basis.from_euler(Vector3(_rng.randf() * 3.0, _rng.randf() * 3.0, 0.0)))
	solid_box(Vector3(-9.8, 0.4, 15.8), Vector3(2.2, 0.8, 2.6))

func _drum(base: Vector3, tipped: bool) -> void:
	var b := Basis.IDENTITY
	var o := base
	if tipped:
		b = Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5) * Basis(Vector3.UP, 0.4)
		o = base + Vector3(0.45, 0.31, 0.0)
	push(Transform3D(b, o))
	tube(M["drum"], Vector3.ZERO, Vector3(0.0, 0.9, 0.0), 0.3, 0.3, 14)
	for ry in [0.02, 0.3, 0.6, 0.88]:
		ring(M["drum"], Transform3D(Basis.IDENTITY, Vector3(0.0, ry, 0.0)), 0.3, 0.02, 14, 4)
	tube(M["rail_rust"], Vector3(0.14, 0.9, 0.05), Vector3(0.14, 0.93, 0.05), 0.04, 0.04, 6)
	pop()
	if tipped:
		solid_box(base + Vector3(0.0, 0.31, 0.0), Vector3(0.95, 0.62, 0.66))
	else:
		solid_cyl(base + Vector3(0.0, 0.45, 0.0), 0.31, 0.9)

func _crate(base: Vector3, size: Vector3, yaw: float) -> void:
	push(Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0.0, size.y * 0.5, 0.0)))
	box(M["wood_y"], Vector3.ZERO, size - Vector3(0.06, 0.02, 0.06))
	var t := 0.045
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(M["wood_x"], Vector3(sx * (size.x * 0.5 - 0.05), 0.0, sz * (size.z * 0.5 - 0.05)), Vector3(0.11, size.y, 0.11))
	for sy in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(M["wood_x"], Vector3(0.0, sy * (size.y * 0.5 - 0.06), sz * (size.z * 0.5 - t * 0.5)), Vector3(size.x, 0.12, t))
		for sx in [-1.0, 1.0]:
			box(M["wood_x"], Vector3(sx * (size.x * 0.5 - t * 0.5), sy * (size.y * 0.5 - 0.06), 0.0), Vector3(t, 0.12, size.z))
	for sz in [-1.0, 1.0]:
		beam(M["wood_x"], Vector3(-size.x * 0.5 + 0.1, -size.y * 0.5 + 0.1, sz * (size.z * 0.5 - 0.01)), Vector3(size.x * 0.5 - 0.1, size.y * 0.5 - 0.1, sz * (size.z * 0.5 - 0.01)), 0.1, 0.03, 0.0, Vector3(0.0, 0.0, 1.0))
	pop()
	solid_box(base + Vector3(0.0, size.y * 0.5, 0.0), size, Basis(Vector3.UP, yaw))

func _wheelset(base: Vector3, lean: float) -> void:
	push(Transform3D(Basis(Vector3.UP, PI * 0.5 + lean), base + Vector3(0.0, 0.55, 0.0)))
	tube(M["rail_rust"], Vector3(-0.95, 0.0, 0.0), Vector3(0.95, 0.0, 0.0), 0.09, 0.09, 10)
	for s in [-1.0, 1.0]:
		var wx: float = s * 0.75
		ring(M["rail_rust"], Transform3D(Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5), Vector3(wx, 0.0, 0.0)), 0.5, 0.055, 20, 6)
		tube(M["rail_rust"], Vector3(wx - 0.05, 0.0, 0.0), Vector3(wx + 0.05, 0.0, 0.0), 0.16, 0.16, 10)
		for k in 8:
			var ang := TAU * float(k) / 8.0
			beam(M["rail_rust"], Vector3(wx, cos(ang) * 0.14, sin(ang) * 0.14), Vector3(wx, cos(ang) * 0.47, sin(ang) * 0.47), 0.04, 0.05)
	pop()
	solid_box(base + Vector3(0.0, 0.55, 0.0), Vector3(1.1, 1.1, 2.0), Basis(Vector3.UP, lean))

# ---------------------------------------------------------------- amber floor beacons

func _beacons() -> void:
	for p in [Vector3(-2.75, 0.0, 11.0), Vector3(2.75, 0.0, 1.0), Vector3(-2.75, 0.0, -9.0), Vector3(2.75, 0.0, -19.0),
			Vector3(8.0, 0.0, 14.5), Vector3(-8.0, 0.0, 3.0), Vector3(8.0, 0.0, -7.0), Vector3(-8.0, 0.0, -19.5)]:
		tube(M["frame"], p, p + Vector3(0.0, 0.06, 0.0), 0.2, 0.17, 12)
		ball(M["amber"], p + Vector3(0.0, 0.06, 0.0), 0.12, 10, 5, Vector3(1.0, 1.25, 1.0), 0.0, 1.0)
		for k in 4:
			var ang := TAU * float(k) / 4.0 + 0.4
			var d := Vector3(cos(ang), 0.0, sin(ang))
			pipe(M["frame"], PackedVector3Array([p + d * 0.16 + Vector3(0.0, 0.05, 0.0), p + d * 0.16 + Vector3(0.0, 0.17, 0.0), p + Vector3(0.0, 0.25, 0.0)]), 0.012, 4)
		floor_lamps.append(p + Vector3(0.0, 0.3, 0.0))
