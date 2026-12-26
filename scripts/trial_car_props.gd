extends "res://scripts/trial_car_builder.gd"
## Everything that stands or hangs in the Trial car: boarding bay, traversal course, blade range, drone bay, the gantry crane and the two doors.
## Rows of obstacles always leave a lane open, so nobody can get stuck while walking or using click-to-move.

const LANES := [-7.2, 0.0, 7.2]
const STATUE_Z := -29.6
const ARENA_Z := -52.6
const FLOOR_TEXT := Color(0.75, 1.5, 1.7, 0.85)

func build(scale_: float) -> void:
	build_hull(scale_)
	_boarding()
	_traversal()
	_range()
	_drone_bay()
	_crane()
	_lock_ring()
	m.pop() # the fan rotor is modelled around its own origin, trial_car_world.gd places and spins it
	_fan_rotor()

# ---------------------------------------------------------------- deck markings

func lane_strip(x0: float, x1: float, z0: float, z1: float, c: Color, base: float) -> void:
	m.use("lane", Color(c.r, c.g, c.b, base))
	m.quad(Vector3(x0, 0.006, z0), Vector3(x1, 0.006, z0), Vector3(x1, 0.006, z1), Vector3(x0, 0.006, z1))

## Arrow head let into the deck, pointing to -Z.
func chevron(x: float, z: float, w: float, c: Color) -> void:
	m.use("lane", Color(c.r, c.g, c.b, 1.0))
	for q: float in [-1.0, 1.0]:
		var a := Vector3(x, 0.007, z - w * 0.5)
		var b := Vector3(x + q * w * 0.5, 0.007, z)
		var t := Vector3(0, 0, w * 0.26)
		if q > 0.0:
			m.quad(a + t, b + t, b, a)
		else:
			m.quad(b + t, a + t, a, b)

func arc_strip(c: Vector3, r: float, w: float, a0: float, a1: float, n: int) -> void:
	for k in n:
		var a := lerpf(a0, a1, float(k) / n)
		var b := lerpf(a0, a1, float(k + 1) / n)
		var da := Vector3(cos(a), 0, -sin(a))
		var db := Vector3(cos(b), 0, -sin(b))
		m.quad(c + da * r, c + da * (r + w), c + db * (r + w), c + db * r)

func floor_text(t: String, p: Vector3, px: float, c: Color = FLOOR_TEXT) -> void:
	label(t, p + Vector3(0, 0.014, 0), 0.0, px, c, -PI * 0.5)

# ---------------------------------------------------------------- boarding bay

func _boarding() -> void:
	m.area("boarding")
	# arrival pad
	m.use("panel", STEEL_D)
	m.cyl(Vector3(0, 0.0, 14.0), 1.75, 0.018, 40)
	m.use("frame", STEEL_L)
	for k in 12:
		var a := TAU * k / 12.0
		m.push(Transform3D(Basis(Vector3.UP, a), Vector3(0, 0, 14.0)))
		m.box(Vector3(1.95, 0.012, 0), Vector3(0.3, 0.03, 0.16), 0.01)
		m.pop()
	neon(Mats.CYAN)
	arc_strip(Vector3(0, 0.022, 14.0), 1.56, 0.06, 0.0, TAU, 44)
	m.use("lane", Color(1.0, 0.16, 0.74, 0.8))
	arc_strip(Vector3(0, 0.021, 14.0), 1.05, 0.13, 0.35, PI - 0.35, 20)
	arc_strip(Vector3(0, 0.021, 14.0), 1.05, 0.13, PI + 0.35, TAU - 0.35, 20)
	floor_text("TRIAL CAR", Vector3(0, 0.0, 12.65 + 1.95), 0.0034)
	for x: float in LANES: # the three lanes start here
		for q: float in [-1.55, 1.55]:
			lane_strip(x + q - 0.05, x + q + 0.05, 10.2, 4.8, Mats.CYAN if q < 0.0 else Mats.MAGENTA, 1.0)
		for k in 3:
			chevron(x, 9.4 - 1.7 * k, 0.9, Mats.CYAN)
	# key boards
	_key_board(-7.4, [["W", 0.0, 0.46], ["A", -0.92, -0.46], ["S", 0.0, -0.46], ["D", 0.92, -0.46]], "MOVE", 0.84)
	_key_board(7.4, [["SPACE", 0.0, 0.0]], "JUMP", 2.9)
	# what passengers left here
	equipment_case(Vector3(-10.2, 0, 16.3), Vector3(1.1, 0.72, 0.7), BLUE, 0.3)
	equipment_case(Vector3(-10.1, 0.72, 16.25), Vector3(0.8, 0.46, 0.56), STEEL_L, 0.12)
	equipment_case(Vector3(-8.9, 0, 17.0), Vector3(0.8, 0.5, 0.6), PLUM, -0.35)
	solid(Vector3(-10.15, 0.6, 16.3), Vector3(1.15, 1.2, 0.8), 0.3, true)
	solid(Vector3(-8.9, 0.25, 17.0), Vector3(0.8, 0.5, 0.6), -0.35, true)
	for q: Array in [[9.6, 16.9], [10.05, 16.5], [9.95, 17.15]]:
		canister(Vector3(q[0], 0, q[1]), 0.2, 0.95, Color(0.75, 0.45, 0.1, 0.6))
	solid(Vector3(9.87, 0.5, 16.85), Vector3(0.9, 1.0, 1.0), 0.0, true)
	hose([Vector3(9.6, 1.0, 16.9), Vector3(9.3, 1.25, 16.6), Vector3(8.9, 0.5, 16.2), Vector3(8.5, 0.04, 16.0), Vector3(8.2, 0.04, 17.2), Vector3(8.6, 0.04, 19.2)], 0.035)
	# grab rails with swinging straps
	for x: float in [-6.2, 6.2]:
		m.area("boarding")
		m.use("chrome", Color(0.55, 0.58, 0.62))
		m.tube(PackedVector3Array([Vector3(x, 4.35, 17.2), Vector3(x, 4.35, 5.6)]), 0.032, 0.032, 8)
		for z: float in [17.0, 13.2, 9.5, 5.8]:
			m.tube(PackedVector3Array([Vector3(x, 4.35, z), Vector3(x, ROOF - 0.1, z)]), 0.022, 0.022, 7, false)
			m.tube(PackedVector3Array([Vector3(x, 4.35, z - 0.07), Vector3(x, 4.35, z + 0.07)]), 0.05, 0.05, 8)
		for k in 9:
			hanging.append({"area": "strap", "p": Vector3(x, 4.35, 16.1 - 1.2 * k) * s})
	m.area("strap") # modelled around the rail
	m.use("rubber", Color(0.07, 0.07, 0.085))
	m.beam(Vector3(0, 0.04, 0), Vector3(0, -0.42, 0), 0.05, 0.014)
	m.use("chrome", Color(0.5, 0.2, 0.42))
	m.tube(PackedVector3Array([Vector3(0, -0.40, 0), Vector3(0, -0.60, -0.12), Vector3(0, -0.62, 0), Vector3(0, -0.60, 0.12), Vector3(0, -0.40, 0)]), 0.016, 0.016, 6, false)

func _key_board(x: float, keys: Array, word: String, key_w: float) -> void:
	var z := 5.0
	var c := Vector3(x, 3.75, z)
	m.use("frame", STEEL_D)
	m.box(c + Vector3(0, 0, -0.1), Vector3(3.7, 2.5, 0.14), 0.05)
	m.use("frame", STEEL_L)
	ring_at(c, 1.85, 1.25, 1.68, 1.08, 0.04, -0.08)
	for q: float in [-1.4, 1.4]:
		m.box(c + Vector3(q, 2.4, -0.1), Vector3(0.08, 2.4, 0.08), 0.012)
	var up := 0.22
	for k: Array in keys:
		var p := c + Vector3(k[1], float(k[2]) + up, 0.0)
		var h := 0.84
		m.use("panel", STEEL)
		m.push(Transform3D(Basis.IDENTITY, p))
		m.prism(round_rect(-key_w * 0.5 + 0.02, key_w * 0.5 - 0.02, -h * 0.5 + 0.02, h * 0.5 - 0.02, 0.12, 3), -0.03, 0.07, 0.035)
		m.pop()
		neon(Mats.CYAN if x < 0.0 else Mats.MAGENTA)
		var rim := round_rect(-key_w * 0.5 + 0.1, key_w * 0.5 - 0.1, -h * 0.5 + 0.1, h * 0.5 - 0.1, 0.07, 3)
		var loop := PackedVector3Array()
		for r in rim.size() + 1:
			loop.append(p + Vector3(rim[r % rim.size()].x, rim[r % rim.size()].y, 0.075))
		m.tube(loop, 0.014, 0.014, 5, false)
		label(k[0], p + Vector3(0, 0, 0.09), 0.0, 0.0042, Color(0.9, 2.0, 2.2) if x < 0.0 else Color(2.2, 0.9, 1.9))
	label(word, c + Vector3(0, -0.93 + (0.0 if keys.size() > 1 else 0.25), 0.02), 0.0, 0.0026, Color(0.75, 0.82, 0.88))

## Flat rectangular frame around `c`, facing +Z.
func ring_at(c: Vector3, ow: float, oh: float, iw: float, ih: float, front: float, back: float) -> void:
	m.push(Transform3D(Basis.IDENTITY, c))
	ring(round_rect(-ow, ow, -oh, oh, 0.1, 2), round_rect(-iw, iw, -ih, ih, 0.05, 2), front, back)
	m.pop()

# ---------------------------------------------------------------- traversal course

func _traversal() -> void:
	m.area("course")
	for x: float in LANES:
		for q: float in [-1.75, 1.75]:
			for seg: Array in [[3.2, 1.5], [-0.7, -5.4], [-7.8, -12.4], [-14.8, -16.5]]:
				lane_strip(x + q - 0.05, x + q + 0.05, seg[0], seg[1], Mats.CYAN if q < 0.0 else Mats.MAGENTA, 1.0)
		for z: float in [0.4, -6.6, -13.6]: # take-off marks, two metres before each beam
			chevron(x, z + 1.75, 1.0, Mats.AMBER)
			if x != 0.0 or z > -13.0: # the ramped deck ends here in the middle lane
				chevron(x, z + 2.25, 1.0, Mats.AMBER)
				floor_text("JUMP", Vector3(x, 0.0, z + 2.85), 0.0042, Color(1.6, 0.95, 0.3, 0.9))
	for z: float in [0.4, -6.6, -13.6]: # danger strips and the rail each laser line stands on
		m.use("hazard", Color.WHITE)
		for q: float in [-0.62, 0.62]:
			m.box(Vector3(0, 0.004, z + q), Vector3(TRENCH_A * 2.0 - 0.4, 0.014, 0.26))
		m.use("frame", STEEL_D)
		m.box(Vector3(0, 0.006, z), Vector3(TRENCH_A * 2.0, 0.024, 0.34), 0.008)
		for x in 13:
			bolt(Vector3(-TRENCH_A + 0.7 + x * (TRENCH_A * 2.0 - 1.4) / 12.0, 0.018, z), Vector3.UP, 0.05)
	for x: float in [-7.2, 7.2]:
		_vault(Vector3(x, 0, -2.75))
	_step_deck(Vector3(0, 0, -9.6))
	for q: Array in [[-10.2, -4.4, 0.2], [10.2, -11.0, -0.25]]:
		_hurdle_stack(Vector3(q[0], 0, q[1]), q[2])
	for q: Array in [[10.3, 1.9, 0.1], [-10.3, -11.6, -0.2]]:
		equipment_case(Vector3(q[0], 0, q[1]), Vector3(0.95, 0.62, 0.66), STEEL_L, q[2])
		solid(Vector3(q[0], 0.31, q[1]), Vector3(0.95, 0.62, 0.66), q[2], true)
	# a lesson board on both sides
	for side: float in [-1.0, 1.0]:
		label("KEEP CLEAR OF THE BEAMS", Vector3(side * (HW - 0.43), 0.37, -8.75), -PI * 0.5 * side, 0.0021, Color(1.0, 0.72, 0.3))

## Padded vault block: steel frame, two rows of foam pads, lit step edge.
func _vault(p: Vector3) -> void:
	m.push(Transform3D(Basis.IDENTITY, p))
	m.use("frame", STEEL_D)
	m.box(Vector3(0, 0.07, 0), Vector3(3.3, 0.14, 1.15), 0.03)
	for q: float in [-1.0, 1.0]:
		m.use("frame", STEEL_L)
		m.box(Vector3(q * 1.58, 0.4, 0), Vector3(0.14, 0.68, 1.0), 0.03)
		m.use("hazard", Color.WHITE)
		m.box(Vector3(q * 1.655, 0.38, 0), Vector3(0.012, 0.36, 0.8))
	for k in 4:
		for f: float in [-1.0, 1.0]:
			m.use("pad", Color(0.10, 0.30, 0.36, 0.1) if (k + int(f > 0.0)) % 2 == 0 else Color(0.36, 0.10, 0.28, 0.1))
			m.box(Vector3(-1.14 + 0.76 * k, 0.38, f * 0.33), Vector3(0.72, 0.5, 0.28), 0.05)
	for k in 3: # worn foam tops with seams and grip strips
		m.use("pad", Color(0.15, 0.16, 0.19, 0.15))
		m.box(Vector3(-1.07 + 1.07 * k, 0.69, 0), Vector3(1.04, 0.12, 1.0), 0.04)
		m.use("rubber", Color(0.035, 0.037, 0.045))
		for q: float in [-0.3, -0.18, 0.18, 0.3]:
			m.box(Vector3(-1.07 + 1.07 * k, 0.753, q), Vector3(0.8, 0.012, 0.05), 0.004)
	m.use("chrome", Color(0.5, 0.52, 0.56))
	for q: float in [-0.5, 0.5]:
		for x: float in [-1.52, 1.52]:
			bolt(Vector3(x, 0.75, q * 0.8), Vector3.UP, 0.03)
	tube_light(Vector3(-1.5, 0.17, 0.585), Vector3(1.5, 0.17, 0.585), Vector3.BACK, Mats.CYAN, 0.02)
	tube_light(Vector3(1.5, 0.17, -0.585), Vector3(-1.5, 0.17, -0.585), Vector3.FORWARD, Mats.MAGENTA, 0.02)
	m.pop()
	solid(p + Vector3(0, 0.375, 0), Vector3(3.3, 0.75, 1.15), 0.0, true)

## Low walk-over deck with ramps on both ends.
func _step_deck(p: Vector3) -> void:
	var h := 0.42
	var top := 0.75
	var foot := 1.95
	var w := 2.0
	m.push(Transform3D(Basis.IDENTITY, p))
	m.push(Transform3D(Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(-1, 0, 0)), Vector3.ZERO)) # outline in z/y, extruded along x
	m.use("panel", STEEL)
	for q: float in [-1.0, 1.0]:
		var a := q * w
		m.prism(PackedVector2Array([Vector2(-foot, 0), Vector2(foot, 0), Vector2(top, h), Vector2(-top, h)]), minf(a, a - q * 0.12), maxf(a, a - q * 0.12))
	m.pop()
	m.use("grate", Color(0.4, 0.43, 0.47))
	m.quad(Vector3(-w + 0.1, h - 0.02, top), Vector3(w - 0.1, h - 0.02, top), Vector3(w - 0.1, h - 0.02, -top), Vector3(-w + 0.1, h - 0.02, -top))
	m.use("panel", STEEL_L)
	for q: float in [-1.0, 1.0]:
		var a := Vector3(0, 0.0, q * foot)
		var b := Vector3(0, h, q * top)
		var mid := (a + b) * 0.5
		m.push(Transform3D(Basis(Vector3.RIGHT, q * atan2(h, foot - top)), mid))
		m.box(Vector3(0, -0.02, 0), Vector3(w * 2.0 - 0.2, 0.03, a.distance_to(b)))
		m.use("rubber", Color(0.06, 0.06, 0.07))
		for k in 5:
			m.box(Vector3(0, 0.0, -0.45 + 0.225 * k), Vector3(w * 2.0 - 0.6, 0.02, 0.07), 0.006)
		m.use("panel", STEEL_L)
		m.pop()
	neon(Mats.AMBER)
	for q: float in [-1.0, 1.0]:
		m.box(Vector3(0, h - 0.005, q * top), Vector3(w * 2.0 - 0.1, 0.03, 0.035))
		m.box(Vector3(q * (w + 0.01), 0.1, 0), Vector3(0.02, 0.03, foot * 1.7))
	for k in 4:
		m.use("frame", STEEL_D)
		m.box(Vector3(-1.5 + k, 0.2, 0), Vector3(0.06, 0.38, 1.45))
	m.pop()
	solids.append({"xf": Transform3D(Basis.IDENTITY, p * s), "size": Vector3(w * 2.0, h, foot * 2.0) * s, "prop": true, "wedge": top * s})

func _hurdle_stack(p: Vector3, yaw: float) -> void:
	m.push(Transform3D(Basis(Vector3.UP, yaw), p))
	for k in 4:
		var y := 0.02 + 0.13 * k
		m.use("frame", STEEL_L if k % 2 == 0 else STEEL)
		m.box(Vector3(0.03 * k, y + 0.04, 0.0), Vector3(0.08, 0.07, 1.7), 0.012)
		m.box(Vector3(0.6 + 0.03 * k, y + 0.04, 0.0), Vector3(0.08, 0.07, 1.7), 0.012)
		m.use("hazard", Color.WHITE)
		m.box(Vector3(0.3 + 0.03 * k, y + 0.05, -0.75), Vector3(0.62, 0.09, 0.06), 0.01)
		m.box(Vector3(0.3 + 0.03 * k, y + 0.05, 0.75), Vector3(0.62, 0.09, 0.06), 0.01)
	m.pop()
	solid(p + Basis(Vector3.UP, yaw) * Vector3(0.34, 0.28, 0), Vector3(0.9, 0.56, 1.75), yaw, true)

# ---------------------------------------------------------------- blade range

func _range() -> void:
	m.area("range")
	for k in 3:
		var x: float = LANES[k]
		for q: float in [-1.9, 1.9]:
			lane_strip(x + q - 0.05, x + q + 0.05, -18.6, -27.6, Mats.CYAN if q < 0.0 else Mats.MAGENTA, 1.0)
		for z: float in [-20.0, -22.4, -24.8]:
			chevron(x, z, 0.8, Mats.CYAN)
		floor_text("LOCK %d" % (k + 1), Vector3(x, 0, -27.35), 0.006)
		# flush dais, the glowing ring around the statue
		m.use("panel", STEEL_D)
		m.cyl(Vector3(x, 0, STATUE_Z), 1.5, 0.014, 40)
		m.use("frame", STEEL_L)
		for j in 16:
			var a := TAU * j / 16.0
			m.push(Transform3D(Basis(Vector3.UP, a), Vector3(x, 0, STATUE_Z)))
			m.box(Vector3(1.58, 0.01, 0), Vector3(0.16, 0.026, 0.4), 0.008)
			m.pop()
		_backstop(Vector3(x, 0, -32.4))
		# the power line this lock feeds, running to the gate
		m.use("rubber", Color(0.05, 0.05, 0.06))
		for q: float in [-0.12, 0.0, 0.12]:
			m.tube(curve([Vector3(x + q + 1.5, 0.03, STATUE_Z - 0.2), Vector3(x + q + 2.0, 0.03, -31.0), Vector3(x + q + 2.0, 0.03, -33.6), Vector3(x + q + 1.9, 0.03, GATE_Z + 0.5)]), 0.035, 0.035, 6, false)
		m.use("frame", STEEL)
		for z: float in [-30.9, -32.2, -33.5]:
			m.box(Vector3(x + 2.0, 0.035, z), Vector3(0.56, 0.07, 0.16), 0.02)
	for x: float in [-3.6, 3.6]:
		_partition(x, -21.4, -27.0)
	_bench(Vector3(-11.0, 0, -27.6))
	_blade_stand(Vector3(10.0, 0, -20.2))

## Waist-high glass screen between two range lanes.
func _partition(x: float, z0: float, z1: float) -> void:
	var n := 3
	m.use("frame", STEEL_D)
	m.box(Vector3(x, 0.06, (z0 + z1) * 0.5), Vector3(0.34, 0.12, z0 - z1 + 0.2), 0.03)
	for k in n + 1:
		var z := lerpf(z0, z1, float(k) / n)
		m.use("frame", STEEL_L)
		m.box(Vector3(x, 0.62, z), Vector3(0.13, 1.12, 0.13), 0.025)
		m.use("lamp", Mats.CYAN)
		m.box(Vector3(x, 1.2, z), Vector3(0.09, 0.035, 0.09), 0.01)
		if k < n:
			var zn := lerpf(z0, z1, float(k + 1) / n)
			m.use("glass", Color(0.5, 1, 1, 1))
			m.quad(Vector3(x, 0.2, z - 0.08), Vector3(x, 0.2, zn + 0.08), Vector3(x, 1.08, zn + 0.08), Vector3(x, 1.08, z - 0.08))
			m.use("chrome", Color(0.5, 0.53, 0.57))
			m.tube(PackedVector3Array([Vector3(x, 1.12, z), Vector3(x, 1.12, zn)]), 0.026, 0.026, 7, false)
	for q: float in [-1.0, 1.0]:
		neon(Mats.CYAN if q < 0.0 else Mats.MAGENTA)
		m.box(Vector3(x + q * 0.175, 0.075, (z0 + z1) * 0.5), Vector3(0.015, 0.025, z0 - z1))
	solid(Vector3(x, 0.6, (z0 + z1) * 0.5), Vector3(0.3, 1.2, z0 - z1 + 0.2), 0.0, true)

## Scarred armour plate behind each power lock.
func _backstop(p: Vector3) -> void:
	m.push(Transform3D(Basis.IDENTITY, p))
	m.use("frame", STEEL_D)
	for q: float in [-1.3, 1.3]:
		m.beam(Vector3(q, 0, -0.5), Vector3(q, 1.7, -0.08), 0.1, 0.1, 0.02)
		m.box(Vector3(q, 0.05, -0.2), Vector3(0.18, 0.1, 0.9), 0.02)
	m.use("panel", STEEL_L)
	m.prism(cut_rect(-1.5, 1.5, 0.25, 2.3, 0.3), -0.06, 0.06, 0.03)
	m.use("pad", Color(0.13, 0.14, 0.17, 0.25))
	for r in 2:
		for k in 4:
			m.box(Vector3(-1.02 + 0.68 * k, 0.8 + 0.9 * r, 0.09), Vector3(0.62, 0.82, 0.07), 0.025)
	neon(Mats.RED)
	var c := Vector3(0, 1.25, 0.135)
	for r: float in [0.28, 0.55]:
		m.tube(circle(c, r, Vector3.RIGHT, Vector3.UP, 26), 0.014, 0.014, 5, false)
	m.use("lamp", Color(1.0, 0.5, 0.2)) # old cuts, still glowing
	for k in 5:
		var a := Vector3(m.rf(-1.1, 0.5), m.rf(0.6, 1.9), 0.128)
		m.beam(a, a + Vector3(m.rf(0.3, 0.7), m.rf(-0.35, 0.35), 0), 0.012, 0.008)
	m.pop()
	solid(p + Vector3(0, 1.15, -0.15), Vector3(3.0, 2.3, 0.7), 0.0, true)

## Where the drones get repaired. A real drone lies here in pieces (added by trial_car_world.gd at the "bench" lamp).
func _bench(p: Vector3) -> void:
	m.push(Transform3D(Basis(Vector3.UP, PI * 0.5), p))
	m.use("panel", STEEL_L)
	m.box(Vector3(0, 0.9, 0), Vector3(3.0, 0.09, 1.0), 0.02)
	m.use("rubber", Color(0.05, 0.09, 0.1))
	m.box(Vector3(0.1, 0.95, 0.0), Vector3(1.7, 0.015, 0.8))
	m.use("frame", STEEL_D)
	for x: float in [-1.4, 1.4]:
		for z: float in [-0.42, 0.42]:
			m.box(Vector3(x, 0.43, z), Vector3(0.09, 0.86, 0.09), 0.015)
	m.box(Vector3(0, 0.22, 0), Vector3(2.8, 0.04, 0.86))
	m.use("panel", BLUE) # drawers
	for k in 3:
		m.box(Vector3(0.95, 0.76 - 0.2 * k, 0.05), Vector3(0.8, 0.18, 0.86), 0.015)
		m.use("chrome", Color(0.5, 0.52, 0.55))
		m.box(Vector3(0.95, 0.78 - 0.2 * k, 0.5), Vector3(0.3, 0.025, 0.04))
		m.use("panel", BLUE)
	m.use("panel", STEEL) # tool board
	m.box(Vector3(0, 1.75, -0.5), Vector3(3.0, 1.3, 0.05), 0.01)
	m.use("chrome", Color(0.55, 0.57, 0.6))
	for k in 7:
		var x := -1.25 + 0.3 * k
		var l := 0.28 + 0.07 * float((k * 3) % 4)
		m.beam(Vector3(x, 2.2, -0.45), Vector3(x, 2.2 - l, -0.45), 0.04, 0.02, 0.005)
		m.box(Vector3(x, 2.2, -0.45), Vector3(0.11, 0.08, 0.03), 0.01)
	m.use("rubber", Color(0.5, 0.1, 0.08))
	for k in 7:
		var x := -1.25 + 0.3 * k
		m.box(Vector3(x, 2.1 - 0.28 - 0.07 * float((k * 3) % 4), -0.45), Vector3(0.05, 0.14, 0.04), 0.01)
	m.use("chrome", Color(0.4, 0.42, 0.45)) # swing-arm lamp
	m.tube(PackedVector3Array([Vector3(-1.3, 0.94, -0.35), Vector3(-1.25, 1.5, -0.2), Vector3(-0.75, 1.75, 0.0)]), 0.018, 0.018, 6)
	m.use("panel", YELLOW)
	m.push(Transform3D(Basis(Vector3.BACK, 0.4), Vector3(-0.7, 1.68, 0.0)))
	m.lathe(PackedVector2Array([Vector2(0.16, 0.0), Vector2(0.06, 0.16), Vector2(0.0, 0.17)]), 14)
	m.use("lamp", Color(1.0, 0.86, 0.6))
	m.cyl(Vector3(0, -0.005, 0), 0.13, 0.015, 14)
	m.pop()
	for k in 5: # loose screws and boards on the mat
		m.use("chrome" if k % 2 else "panel", COPPER)
		m.box(Vector3(m.rf(-0.5, 0.8), 0.97, m.rf(0.1, 0.38)), Vector3(m.rf(0.04, 0.12), 0.025, m.rf(0.03, 0.08)), 0.005)
	m.pop()
	lamp(p + Vector3(0.1, 1.6, 0.6), "bench")
	solid(p + Vector3(-0.1, 0.5, 0), Vector3(1.1, 1.0, 3.0), 0.0, true)

## Rack of spare training blades by the way in.
func _blade_stand(p: Vector3) -> void:
	m.push(Transform3D(Basis(Vector3.UP, -0.9), p))
	m.use("frame", STEEL_D)
	m.box(Vector3(0, 0.06, 0), Vector3(1.8, 0.12, 0.6), 0.03)
	for q: float in [-0.82, 0.82]:
		m.box(Vector3(q, 0.75, 0), Vector3(0.08, 1.4, 0.12), 0.02)
	m.use("panel", STEEL_L)
	for v: float in [0.5, 1.25]:
		m.box(Vector3(0, v, 0.02), Vector3(1.7, 0.1, 0.16), 0.02)
	for k in 5:
		var x := -0.62 + 0.31 * k
		m.use("chrome", Color(0.45, 0.47, 0.52))
		m.tube(PackedVector3Array([Vector3(x, 0.14, 0.14), Vector3(x, 0.44, 0.13)]), 0.03, 0.03, 9)
		m.use("rubber", Color(0.05, 0.05, 0.06))
		for j in 4:
			m.tube(PackedVector3Array([Vector3(x, 0.18 + 0.055 * j, 0.14), Vector3(x, 0.2 + 0.055 * j, 0.14)]), 0.036, 0.036, 9)
		if k != 3:
			neon([Mats.CYAN, Mats.MAGENTA, Mats.CYAN, Mats.AMBER, Mats.MAGENTA][k])
			m.tube(PackedVector3Array([Vector3(x, 0.45, 0.13), Vector3(x, 1.42, 0.12), Vector3(x, 1.48, 0.12)]), 0.02, 0.012, 7)
	m.pop()
	solid(p + Vector3(0, 0.75, 0), Vector3(1.8, 1.5, 0.6), -0.9, true)

# ---------------------------------------------------------------- drone bay

func _drone_bay() -> void:
	_ring_light()
	m.area("arena")
	var c := Vector3(0, 0.012, ARENA_Z)
	m.use("frame", STEEL)
	arc_strip(c, 7.02, 0.5, 0.0, TAU, 72)
	m.use("lane", Color(1.0, 0.16, 0.74, 1.0))
	for k in 24:
		arc_strip(c + Vector3(0, 0.004, 0), 7.2, 0.13, TAU * k / 24.0 + 0.03, TAU * (k + 1) / 24.0 - 0.03, 4)
	m.use("hazard", Color.WHITE)
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		arc_strip(c + Vector3(0, 0.002, 0), 7.6, 0.3, a - 0.12, a + 0.12, 5)
	neon(Mats.CYAN)
	arc_strip(c + Vector3(0, 0.004, 0), 2.3, 0.05, 0.0, TAU, 40)
	m.use("frame", STEEL_D)
	for k in 4: # inlaid rails to the centre
		var a := TAU * (k + 0.5) / 4.0
		var d := Vector3(cos(a), 0, -sin(a))
		m.beam(c + d * 2.35, c + d * 7.0, 0.22, 0.02)
		for j in 5:
			bolt(c + d * (2.9 + 0.9 * j) + Vector3(0, 0.01, 0), Vector3.UP, 0.045)
	floor_text("DRONE BAY", Vector3(0, 0.0, -38.6), 0.0075, Color(1.9, 0.6, 1.6, 0.9))
	for x: float in LANES:
		for q: float in [-1.75, 1.75]:
			lane_strip(x + q - 0.05, x + q + 0.05, -37.0, -41.5, Mats.CYAN if q < 0.0 else Mats.MAGENTA, 1.0)
	for q: float in [-2.3, 2.3]:
		lane_strip(q - 0.05, q + 0.05, -60.6, -69.0, Mats.CYAN if q < 0.0 else Mats.MAGENTA, 1.0)
	for k in 5:
		chevron(0, -61.4 - 1.5 * k, 1.1, Mats.GREEN)
	for q: Array in [[-4.6, -48.2, 0.0], [4.6, -48.2, 0.0], [-4.6, -57.0, PI], [4.6, -57.0, PI]]:
		_barricade(Vector3(q[0], 0, q[1]), q[2])
	for q: Array in [[-10.1, -39.8, 0.15], [10.2, -41.0, -0.2], [10.0, -64.2, 0.3]]:
		equipment_case(Vector3(q[0], 0, q[1]), Vector3(1.25, 0.85, 0.85), PLUM if q[0] > 0.0 else BLUE, q[2])
		equipment_case(Vector3(q[0] + 0.08, 0.85, q[1]), Vector3(0.85, 0.5, 0.6), STEEL_L, q[2] - 0.25)
		solid(Vector3(q[0], 0.68, q[1]), Vector3(1.25, 1.36, 0.85), q[2], true)
	for q: Array in [[-10.2, -63.6], [-9.75, -64.0], [-10.25, -64.3]]:
		canister(Vector3(q[0], 0, q[1]), 0.22, 1.1, Color(0.65, 0.12, 0.1, 0.5))
	solid(Vector3(-10.05, 0.55, -63.95), Vector3(0.9, 1.1, 1.1), 0.0, true)

## Round light truss hanging over the middle of the arena.
func _ring_light() -> void:
	m.area("ringlight")
	var c := Vector3(0, 5.25, ARENA_Z)
	m.use("frame", STEEL_L)
	for q: Array in [[2.55, 0.0], [3.15, 0.0], [2.85, 0.42]]:
		m.tube(circle(c + Vector3(0, q[1], 0), q[0], Vector3.RIGHT, Vector3.BACK, 40), 0.045, 0.045, 7, false)
	m.use("chrome", Color(0.42, 0.44, 0.5))
	for k in 24:
		var d := Vector3(cos(TAU * k / 24.0), 0, sin(TAU * k / 24.0))
		var e := Vector3(cos(TAU * (k + 0.5) / 24.0), 0, sin(TAU * (k + 0.5) / 24.0))
		var top := c + e * 2.85 + Vector3(0, 0.42, 0)
		for q: Vector3 in [c + d * 2.55, c + d * 3.15]:
			m.tube(PackedVector3Array([q, top]), 0.016, 0.016, 5, false)
		m.tube(PackedVector3Array([c + d * 2.55, c + d * 3.15]), 0.016, 0.016, 5, false)
	neon(Mats.CYAN)
	m.tube(circle(c + Vector3(0, -0.09, 0), 2.85, Vector3.RIGHT, Vector3.BACK, 48), 0.04, 0.04, 7, false)
	for k in 6:
		var d := Vector3(cos(TAU * k / 6.0), 0, sin(TAU * k / 6.0))
		m.use("chrome", Color(0.35, 0.37, 0.42))
		m.tube(PackedVector3Array([c + d * 2.85 + Vector3(0, 0.42, 0), Vector3(d.x * 2.85, ROOF - 0.05, c.z + d.z * 2.85)]), 0.022, 0.022, 6, false)
		m.push(Transform3D(Basis(Vector3.UP, -TAU * k / 6.0) * Basis(Vector3.BACK, 0.5), c + d * 3.3 + Vector3(0, -0.12, 0)))
		m.use("panel", STEEL)
		m.lathe(PackedVector2Array([Vector2(0.17, -0.2), Vector2(0.15, 0.0), Vector2(0.09, 0.16), Vector2(0.0, 0.18)]), 14)
		m.use("lamp", Color(0.8, 0.95, 1.0))
		m.cyl(Vector3(0, -0.19, 0), 0.14, 0.02, 14)
		m.pop()
	lamp(c + Vector3(0, -0.3, 0), "ring")

## Bent-steel cover with a lit slit.
func _barricade(p: Vector3, yaw: float) -> void:
	m.push(Transform3D(Basis(Vector3.UP, yaw), p))
	m.push(Transform3D(Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(-1, 0, 0)), Vector3.ZERO))
	m.use("panel", STEEL_L)
	m.prism(PackedVector2Array([Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(0.42, 0.22), Vector2(0.2, 0.42), Vector2(0.16, 1.0), Vector2(0.06, 1.1), Vector2(-0.1, 1.1), Vector2(-0.2, 1.0), Vector2(-0.24, 0.42), Vector2(-0.42, 0.22)]), -1.25, 1.25, 0.03)
	for q: float in [-1.3, 1.2]:
		m.use("frame", STEEL_D)
		m.prism(PackedVector2Array([Vector2(-0.56, 0), Vector2(0.56, 0), Vector2(0.48, 0.28), Vector2(0.26, 0.48), Vector2(0.22, 1.06), Vector2(0.08, 1.17), Vector2(-0.12, 1.17), Vector2(-0.26, 1.06), Vector2(-0.3, 0.48), Vector2(-0.48, 0.28)]), q, q + 0.1, 0.02)
	m.pop()
	for f: float in [-1.0, 1.0]:
		m.use("hazard", Color.WHITE)
		m.box(Vector3(0, 0.9, f * (0.19 if f > 0.0 else 0.215)), Vector3(2.3, 0.16, 0.012))
	tube_light(Vector3(-1.05, 0.62, 0.19), Vector3(1.05, 0.62, 0.19), Vector3.BACK, Mats.MAGENTA, 0.02)
	m.pop()
	solid(p + Vector3(0, 0.58, 0), Vector3(2.7, 1.17, 0.9), yaw, true)

## Overhead crane that carries the drones to their docks.
func _crane() -> void:
	m.area("crane")
	var z := -46.6
	m.use("frame", YELLOW)
	for x: float in [-8.3, 8.3]:
		m.box(Vector3(x, 6.12, -51.0), Vector3(0.16, 0.34, 27.0))
		m.box(Vector3(x, 5.94, -51.0), Vector3(0.34, 0.05, 27.0))
		m.use("frame", STEEL_D)
		for k in RIBS.size():
			if RIBS[k] < -37.0 and RIBS[k] > -65.0:
				m.box(Vector3(x, 6.56, RIBS[k]), Vector3(0.3, 0.56, 0.3), 0.03)
		m.use("frame", YELLOW)
	for q: float in [-0.45, 0.45]:
		m.box(Vector3(0, 6.2, z + q), Vector3(16.8, 0.3, 0.14), 0.02)
	m.use("frame", STEEL_L)
	for k in 13:
		m.box(Vector3(-7.8 + 1.3 * k, 6.2, z), Vector3(0.08, 0.2, 0.8))
	m.use("hazard", Color.WHITE)
	m.box(Vector3(0, 6.2, z + 0.525), Vector3(16.6, 0.2, 0.01))
	m.use("panel", STEEL) # trolley
	m.box(Vector3(5.2, 6.0, z), Vector3(1.3, 0.34, 1.3), 0.05)
	m.use("pipe", GREY)
	m.push(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(5.7, 5.72, z)))
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.2, 0), Vector2(0.2, 1.0), Vector2(0, 1.0)]), 16)
	m.pop()
	m.use("lamp", Mats.AMBER)
	m.cyl(Vector3(4.7, 5.74, z + 0.5), 0.07, 0.09, 10)
	hanging.append({"area": "hook", "p": Vector3(5.2, 5.6, z) * s})
	m.area("hook") # modelled around the drum it hangs from
	m.use("rubber", Color(0.12, 0.12, 0.13))
	for q: float in [-0.07, 0.07]:
		m.tube(PackedVector3Array([Vector3(q, 0, 0), Vector3(q, -1.1, 0)]), 0.014, 0.014, 5, false)
	m.use("frame", YELLOW)
	m.box(Vector3(0, -1.22, 0), Vector3(0.34, 0.34, 0.2), 0.05)
	m.use("chrome", Color(0.42, 0.44, 0.48))
	m.tube(circle(Vector3(0, -1.6, 0), 0.15, Vector3.UP, Vector3.RIGHT, 14, 0.0, TAU * 0.78), 0.035, 0.022, 8)

## Red ring in the dais of a power lock; trial_car_world.gd turns it cyan once the lock is broken.
func _lock_ring() -> void:
	m.area("lockring")
	neon(Color.WHITE)
	arc_strip(Vector3(0, 0.018, 0), 1.28, 0.055, 0.0, TAU, 40)
	for j in 4:
		arc_strip(Vector3(0, 0.017, 0), 0.92, 0.14, TAU * j / 4.0 + 0.2, TAU * (j + 1) / 4.0 - 0.2, 8)
	m.area("fan")

func _fan_rotor() -> void:
	m.use("chrome", Color(0.3, 0.32, 0.37))
	m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	m.lathe(PackedVector2Array([Vector2(0.17, -0.1), Vector2(0.17, 0.06), Vector2(0.1, 0.13), Vector2(0, 0.14)]), 16)
	m.pop()
	m.use("panel", STEEL_L)
	for k in 7:
		m.push(Transform3D(Basis(Vector3.BACK, TAU * k / 7.0) * Basis(Vector3.UP, 0.6), Vector3.ZERO))
		m.prism(PackedVector2Array([Vector2(-0.07, 0.14), Vector2(0.07, 0.14), Vector2(0.2, 0.55), Vector2(0.17, 0.84), Vector2(-0.12, 0.86), Vector2(-0.16, 0.5)]), -0.012, 0.012)
		m.pop()

# ---------------------------------------------------------------- the EXIT / SKIP door

## Returns a kit with the areas "door" (frame, vestibule, sign housing) and "shutter" (origin at its top edge, 3.5 x 3.95).
## Local +Z faces the room. The SKIP door is a duplicate of the EXIT one, see level_plane_1.gd.
func build_door() -> Kit:
	m = Kit.new(7)
	m.area("door")
	m.use("panel", STEEL_D) # vestibule back to the wall behind
	for q: float in [-1.0, 1.0]:
		m.box(Vector3(q * 2.2, 2.2, -0.5), Vector3(0.5, 4.4, 0.8), 0.03)
	m.box(Vector3(0, 4.4, -0.5), Vector3(4.9, 0.6, 0.8), 0.03)
	m.use("deck")
	m.quad(Vector3(-1.95, 0.02, 0.2), Vector3(1.95, 0.02, 0.2), Vector3(1.95, 0.02, -0.9), Vector3(-1.95, 0.02, -0.9))
	for q: float in [-1.0, 1.0]:
		m.use("frame", STEEL)
		m.prism(cut_rect(minf(q * 1.78, q * 2.72), maxf(q * 1.78, q * 2.72), 0.0, 4.4, 0.12), -0.2, 0.26, 0.05)
		m.use("frame", STEEL_L)
		m.prism(cut_rect(minf(q * 1.7, q * 2.9), maxf(q * 1.7, q * 2.9), 0.0, 0.7, 0.16), -0.2, 0.4, 0.05)
		m.use("hazard", Color.WHITE)
		m.box(Vector3(q * 2.3, 0.35, 0.405), Vector3(0.8, 0.3, 0.012))
		m.use("panel", STEEL_D)
		m.box(Vector3(q * 2.36, 2.5, 0.28), Vector3(0.36, 3.0, 0.08), 0.02)
		m.use("pipe", COPPER)
		for k in 9:
			m.box(Vector3(q * 2.36, 1.2 + 0.32 * k, 0.33), Vector3(0.28, 0.1, 0.06), 0.015)
		tube_light(Vector3(q * 1.95, 0.75, 0.27), Vector3(q * 1.95, 4.1, 0.27), Vector3.BACK, Mats.CYAN, 0.036)
		tube_light(Vector3(q * 2.62, 0.75, 0.27), Vector3(q * 2.62, 4.1, 0.27), Vector3.BACK, Mats.MAGENTA, 0.03)
		bolts(Vector3(q * 2.14, 0.95, 0.26), Vector3(q * 2.14, 4.0, 0.26), 0.45, Vector3.BACK, 0.028)
		m.use("frame", STEEL) # struts holding the sign
		m.beam(Vector3(q * 2.5, 4.3, 0.0), Vector3(q * 1.7, 5.5, 0.0), 0.16, 0.16, 0.03)
		hose([Vector3(q * 2.6, 4.35, 0.1), Vector3(q * 2.75, 4.9, 0.2), Vector3(q * 2.3, 5.3, 0.15), Vector3(q * 1.85, 5.2, 0.05)], 0.035)
	m.use("frame", STEEL_L)
	m.box(Vector3(0, 4.16, 0.06), Vector3(5.1, 0.42, 0.56), 0.07)
	m.use("panel", STEEL_D)
	m.box(Vector3(0, 4.16, 0.35), Vector3(3.3, 0.2, 0.04), 0.01)
	for k in 7:
		m.use("lamp", Mats.AMBER)
		m.box(Vector3(-1.35 + 0.45 * k, 4.16, 0.375), Vector3(0.2, 0.06, 0.02))
	m.use("frame", STEEL_D) # sill
	m.box(Vector3(0, 0.02, 0.5), Vector3(3.5, 0.05, 0.9), 0.015)
	m.use("hazard", Color.WHITE)
	m.box(Vector3(0, 0.048, 0.86), Vector3(3.4, 0.012, 0.14))
	neon(Mats.CYAN)
	m.box(Vector3(0, 0.05, 0.3), Vector3(3.3, 0.016, 0.05))
	# sign housing, the lettering is the scene's SignBoard
	m.use("frame", STEEL)
	m.push(Transform3D(Basis.IDENTITY, Vector3(0, 4.97, 0.1)))
	m.prism(cut_rect(-1.95, 1.95, -0.66, 0.66, 0.16), -0.16, 0.07, 0.04)
	m.use("panel", DARK)
	m.prism(cut_rect(-1.78, 1.78, -0.52, 0.52, 0.1), 0.05, 0.085)
	neon(Mats.CYAN)
	var o := cut_rect(-1.83, 1.83, -0.57, 0.57, 0.12)
	var loop := PackedVector3Array()
	for k in o.size() + 1:
		loop.append(Vector3(o[k % o.size()].x, o[k % o.size()].y, 0.1))
	m.tube(loop, 0.02, 0.02, 6, false)
	m.use("chrome", Color(0.45, 0.47, 0.5))
	for q: Array in [[-1.86, 0.0], [1.86, 0.0]]:
		bolt(Vector3(q[0], q[1], 0.07), Vector3.BACK, 0.04)
	m.pop()
	m.area("shutter")
	for k in 13:
		var y := -0.15 - 0.303 * k
		m.use("panel", STEEL if k % 2 == 0 else STEEL_L)
		m.box(Vector3(0, y, 0), Vector3(3.56, 0.28, 0.07), 0.025)
		m.use("rubber", Color(0.03, 0.03, 0.035))
		m.box(Vector3(0, y - 0.15, 0), Vector3(3.56, 0.03, 0.04))
	m.use("hazard", Color.WHITE)
	m.box(Vector3(0, -3.78, 0.037), Vector3(3.5, 0.18, 0.012))
	m.box(Vector3(0, -1.97, 0.037), Vector3(3.5, 0.18, 0.012))
	return m

## Emitter post of a laser barrier, `h` high, facing +X. Areas "post" and "lens" (the lens takes the beam colour).
func build_emitter(h: float) -> Kit:
	m = Kit.new(11)
	m.area("post")
	m.use("frame", STEEL_D)
	m.box(Vector3(0, 0.05, 0), Vector3(0.56, 0.1, 0.62), 0.025)
	m.use("panel", STEEL_L)
	m.box(Vector3(-0.04, h * 0.5 + 0.05, 0), Vector3(0.3, h, 0.36), 0.05)
	m.use("hazard", Color.WHITE)
	for q: float in [-1.0, 1.0]:
		m.box(Vector3(-0.04, h * 0.5 + 0.05, q * 0.185), Vector3(0.2, h * 0.7, 0.01))
	m.use("frame", STEEL)
	m.box(Vector3(-0.03, h + 0.09, 0), Vector3(0.38, 0.1, 0.44), 0.03)
	m.use("chrome", Color(0.45, 0.47, 0.52))
	for v: float in [0.12, 0.35, 0.58]:
		m.push(Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(0.1, v, 0)))
		m.lathe(PackedVector2Array([Vector2(0.085, 0.0), Vector2(0.085, 0.07), Vector2(0.06, 0.1), Vector2(0.05, 0.06), Vector2(0.0, 0.06)]), 14)
		m.pop()
	hose([Vector3(-0.1, h * 0.8, 0.18), Vector3(-0.15, h * 0.6, 0.36), Vector3(-0.2, 0.2, 0.38), Vector3(-0.3, 0.04, 0.3)], 0.025)
	m.area("lens")
	m.use("beam")
	for v: float in [0.12, 0.35, 0.58]:
		m.push(Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(0.165, v, 0)))
		m.lathe(PackedVector2Array([Vector2(0.045, 0.0), Vector2(0.03, 0.02), Vector2(0.0, 0.03)]), 12)
		m.pop()
	m.push(Transform3D(Basis.IDENTITY, Vector3(-0.03, h + 0.14, 0)))
	m.lathe(PackedVector2Array([Vector2(0.09, 0.0), Vector2(0.09, 0.07), Vector2(0.05, 0.12), Vector2(0, 0.13)]), 14, true)
	m.pop()
	return m
