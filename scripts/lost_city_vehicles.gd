extends RefCounted
## Wrecked vehicles for the Lost City car, modelled into a lost_city_meshes kit: sedans, a box truck and a van.
## Nose towards +X, wheels on y = 0.

const Kit := preload("res://scripts/lost_city_meshes.gd")

const WHEEL_X := 1.36
const WHEEL_R := 0.33
const DARK := Color(0.06, 0.06, 0.06)

var m: Kit

func _init(kit: Kit) -> void:
	m = kit

func _car_top(x: float) -> float:
	if x > 1.0:
		var t := clampf((x - 1.0) / 1.25, 0.0, 1.0)
		return lerpf(0.91, 0.66, t * t * 0.85 + t * 0.15)
	if x < -1.5:
		var t := clampf((-1.5 - x) / 0.75, 0.0, 1.0)
		return lerpf(0.98, 0.88, t * t)
	return lerpf(0.98, 0.91, clampf((x + 1.5) / 2.5, 0.0, 1.0))

func _car_bottom(x: float) -> float:
	var y := 0.23 + 0.05 * smoothstep(1.7, 2.25, absf(x))
	for wx: float in [-WHEEL_X, WHEEL_X]:
		var d := absf(x - wx)
		if d < 0.43:
			y = maxf(y, 0.29 + sqrt(0.43 * 0.43 - d * d) * 0.98)
	return y

func _car_half(x: float) -> float:
	var t := smoothstep(1.2, 2.28, absf(x))
	return 0.885 - 0.17 * t * t

func _car_side(x: float, y: float) -> float:
	var t := _car_top(x)
	var f := clampf((y - 0.23) / maxf(t - 0.23, 0.01), 0.0, 1.0)
	var bulge := 0.94 + 0.06 * sin(clampf(f * 1.25, 0.0, 1.0) * PI * 0.62)
	return _car_half(x) * (bulge - 0.07 * smoothstep(0.86, 1.0, f))

func sedan(paint: Color, burnt: bool = false, crumple: float = 0.0, missing_wheel: int = -1) -> void:
	var body := Color(paint.r * 0.72, paint.g * 0.69, paint.b * 0.63, 1.0 if burnt else 0.75)
	var bm := "rustmetal" if burnt else "paint"
	var xs := PackedFloat32Array()
	var x := -2.28
	while x < 2.25:
		xs.append(x)
		x += 0.057 if absf(absf(x) - WHEEL_X) < 0.5 else 0.12
	xs.append(2.28)
	var rows: Array[float] = [0.0, 0.22, 0.45, 0.68, 0.86, 0.95, 1.0]
	for sd: float in [-1.0, 1.0]:
		m.use(bm, body)
		var pts := PackedVector3Array()
		for px in xs:
			var b := _car_bottom(px)
			var t := _car_top(px)
			for r in rows:
				var y := lerpf(b, t, r)
				var dent := 0.0
				if crumple > 0.0 and px > 1.5:
					dent = crumple * 0.12 * sin(px * 9.0 + sd) * sin(y * 8.0)
				pts.append(Vector3(px - crumple * 0.12 * smoothstep(1.6, 2.28, px) * (1.0 + sd * 0.5), y, sd * (_car_side(px, y) + dent)))
		m.patch(pts, xs.size() - 1, rows.size() - 1, Vector2.ONE, sd < 0.0)
		for wx: float in [-WHEEL_X, WHEEL_X]:
			var lip := PackedVector3Array()
			for k in 13:
				var a := PI * float(k) / 12.0
				var px := wx + cos(a) * 0.43
				var py := maxf(0.29 + sin(a) * 0.42, 0.25)
				lip.append(Vector3(px, py, sd * (_car_side(px, py) + 0.004)))
			m.tube(lip, 0.018, 0.018, 4, false)
		# Door seams, rub strip, handles and mirror.
		m.use("rubber", DARK)
		for sx: float in [0.93, -0.26, -1.0]:
			var seam := PackedVector3Array()
			for k in 8:
				var py := lerpf(0.27, _car_top(sx) - 0.01, float(k) / 7.0)
				var bx := sx
				if sx < -0.9:
					bx = -0.92 - 0.32 * smoothstep(0.55, 0.95, py)
				seam.append(Vector3(bx, maxf(py, _car_bottom(bx)), sd * (_car_side(bx, py) + 0.002)))
			m.tube(seam, 0.009, 0.009, 4, false)
		for seg: Vector2 in [Vector2(-2.1, -1.82), Vector2(-0.9, 0.9), Vector2(1.82, 2.1)]:
			var strip := PackedVector3Array()
			for k in 7:
				var px := lerpf(seg.x, seg.y, float(k) / 6.0)
				strip.append(Vector3(px, 0.5, sd * (_car_side(px, 0.5) + 0.004)))
			m.tube(strip, 0.02, 0.02, 4, true)
		if not burnt:
			m.use("metal", Color(0.5, 0.5, 0.5))
			for hx: float in [0.02, -0.82]:
				m.box(Vector3(hx, 0.79, sd * (_car_side(hx, 0.79) + 0.015)), Vector3(0.17, 0.035, 0.03), 0.01)
		if m.chance(0.7):
			m.use(bm, body)
			m.at(Vector3(0.78, 1.0, sd * 0.95), 0.2 * sd)
			m.box(Vector3.ZERO, Vector3(0.09, 0.13, 0.2), 0.035)
			m.pop()
	m.use(bm, body)
	_lid(0.98, 2.28, crumple)
	_lid(-2.28, -1.5, 0.0)
	_nose(1.0, bm, body, burnt, crumple)
	_nose(-1.0, bm, body, burnt, 0.0)
	# Underbody, arches and cabin floor.
	m.use("rubber", Color(0.035, 0.035, 0.035))
	m.box(Vector3(0, 0.27, 0), Vector3(4.2, 0.08, 1.3))
	for wx: float in [-WHEEL_X, WHEEL_X]:
		m.box(Vector3(wx, 0.5, 0), Vector3(0.86, 0.5, 1.14))
	m.box(Vector3(-0.28, 0.68, 0), Vector3(2.5, 0.1, 1.62))
	# Seats, dash and steering wheel.
	m.use("cloth", Color(0.12, 0.11, 0.1) if not burnt else Color(0.07, 0.05, 0.04))
	for sd: float in [-1.0, 1.0]:
		m.at(Vector3(-0.2, 0.72, sd * 0.36), 0.0, 0.0, 0.18)
		m.box(Vector3(0, 0.22, 0), Vector3(0.14, 0.5, 0.44), 0.05)
		m.box(Vector3(0, 0.55, 0), Vector3(0.09, 0.14, 0.24), 0.03)
		m.pop()
	m.box(Vector3(-1.15, 0.9, 0), Vector3(0.18, 0.42, 1.25), 0.06)
	m.box(Vector3(0.78, 0.85, 0), Vector3(0.34, 0.16, 1.4), 0.05)
	m.use("rubber", DARK)
	var sw := PackedVector3Array()
	for k in 13:
		var a := TAU * float(k) / 12.0
		sw.append(Vector3(0.5 - sin(a) * 0.07, 0.96 + sin(a) * 0.16, 0.36 + cos(a) * 0.17))
	m.tube(sw, 0.014, 0.014, 4, false)
	# Roof and pillars.
	m.use(bm, body)
	var roof := PackedVector3Array()
	for i in 11:
		var u := float(i) / 10.0
		for j in 9:
			var v := float(j) / 8.0 * 2.0 - 1.0
			var y := 1.435 - 0.035 * v * v - 0.05 * pow(absf(v), 6.0) - 0.045 * pow(absf(u * 2.0 - 1.0), 3.0)
			if burnt:
				y -= 0.06 * sin(u * PI) * (1.0 - v * v)
			roof.append(Vector3(lerpf(-0.98, 0.34, u), y, v * 0.635))
	m.patch(roof, 10, 8, Vector2.ONE, true)
	m.use("rubber", Color(0.05, 0.05, 0.05))
	m.box(Vector3(-0.32, 1.335, 0), Vector3(1.2, 0.03, 1.16))
	m.use(bm, body)
	for sd: float in [-1.0, 1.0]:
		m.beam(Vector3(1.04, 0.9, sd * 0.79), Vector3(0.32, 1.375, sd * 0.6), 0.065, 0.06, 0.015)
		m.beam(Vector3(-0.29, 0.9, sd * 0.815), Vector3(-0.33, 1.375, sd * 0.61), 0.06, 0.09, 0.015)
		m.beam(Vector3(-1.62, 0.95, sd * 0.775), Vector3(-0.96, 1.375, sd * 0.595), 0.07, 0.17, 0.02)
		m.beam(Vector3(0.34, 1.375, sd * 0.605), Vector3(-0.98, 1.375, sd * 0.605), 0.06, 0.05, 0.015)
		m.beam(Vector3(1.04, 0.905, sd * 0.79), Vector3(-1.6, 0.955, sd * 0.79), 0.06, 0.05, 0.015)
	m.beam(Vector3(0.34, 1.385, -0.6), Vector3(0.34, 1.385, 0.6), 0.06, 0.05, 0.015)
	m.beam(Vector3(-0.98, 1.385, -0.6), Vector3(-0.98, 1.385, 0.6), 0.06, 0.05, 0.015)
	# Glass: whole, broken to jagged stumps, or gone.
	if not burnt:
		pane(Vector3(1.0, 0.94, 0.74), Vector3(1.0, 0.94, -0.74), Vector3(0.37, 1.36, -0.56), Vector3(0.37, 1.36, 0.56), _state())
		pane(Vector3(-1.56, 0.99, -0.72), Vector3(-1.56, 0.99, 0.72), Vector3(-1.0, 1.36, 0.55), Vector3(-1.0, 1.36, -0.55), _state())
		for sd: float in [-1.0, 1.0]:
			pane(Vector3(-0.24, 0.94, sd * 0.81), Vector3(0.9, 0.93, sd * 0.79), Vector3(0.36, 1.35, sd * 0.61), Vector3(-0.28, 1.35, sd * 0.61), _state())
			pane(Vector3(-1.4, 0.97, sd * 0.79), Vector3(-0.34, 0.94, sd * 0.81), Vector3(-0.37, 1.35, sd * 0.61), Vector3(-0.97, 1.35, sd * 0.6), _state())
	var wi := 0
	for wx: float in [-WHEEL_X, WHEEL_X]:
		for sd: float in [-1.0, 1.0]:
			wheel(Vector3(wx, WHEEL_R - 0.02, sd * 0.76), sd, WHEEL_R, 0.21, burnt or wi == missing_wheel)
			wi += 1

func _state() -> int:
	var r := m.rng.randf()
	return 0 if r < 0.35 else (1 if r < 0.75 else 2)

func _lid(x0: float, x1: float, crumple: float) -> void:
	var pts := PackedVector3Array()
	var nu := 12
	for i in nu + 1:
		var x := lerpf(x0, x1, float(i) / float(nu))
		var w := _car_side(x, _car_top(x))
		for j in 11:
			var v := float(j) / 10.0 * 2.0 - 1.0
			var y := _car_top(x) + 0.035 * (1.0 - v * v) + (0.012 if absf(absf(v) - 0.6) < 0.15 else 0.0)
			y += crumple * 0.14 * smoothstep(1.2, 1.75, x) * smoothstep(2.28, 1.75, x) * (1.0 - v * v * 0.5) * (1.0 + 0.4 * sin(v * 7.0))
			pts.append(Vector3(x - crumple * 0.12 * smoothstep(1.6, 2.28, x) * (1.0 + v * 0.5), y, v * w))
	m.patch(pts, nu, 10, Vector2.ONE, true)

func _nose(e: float, bm: String, body: Color, burnt: bool, crumple: float) -> void:
	var ex := e * 2.28
	var w := _car_half(ex) * 0.96
	var pts := PackedVector3Array()
	for i in 13:
		var vv := lerpf(-1.0, 1.0, float(i) / 12.0)
		for j in 6:
			var y := lerpf(_car_bottom(ex), _car_top(ex), float(j) / 5.0)
			var zz := vv * _car_side(ex, y)
			var bul := 0.075 * (1.0 - pow(absf(vv), 3.0)) * sin(PI * (0.25 + 0.6 * float(j) / 5.0)) * (0.0 if j == 5 else 1.0)
			if j == 5:
				y += 0.035 * (1.0 - vv * vv) + (0.012 if absf(absf(vv) - 0.6) < 0.15 else 0.0)
			pts.append(Vector3(ex + e * bul - crumple * 0.12 * (1.0 + signf(zz) * 0.5), y, zz))
	m.use(bm, body)
	m.patch(pts, 12, 5, Vector2.ONE, e > 0.0)
	m.at(Vector3(ex + e * 0.06 - crumple * 0.12, 0.0, 0.0), 0.0, 0.05 * crumple)
	m.use(bm, Kit.shade(body, 0.75))
	m.box(Vector3(0, 0.4, 0), Vector3(0.13, 0.19, w * 1.94), 0.045)
	m.use("rubber", DARK)
	m.box(Vector3(e * 0.055, 0.4, 0), Vector3(0.05, 0.05, w * 1.7), 0.015)
	m.box(Vector3(e * 0.02, 0.27, 0), Vector3(0.1, 0.08, w * 1.2), 0.02)
	if e > 0.0:
		m.box(Vector3(0.0, 0.59, 0), Vector3(0.1, 0.11, 0.62), 0.02)
		m.use("metal", Color(0.45, 0.45, 0.43) if not burnt else Color(0.3, 0.18, 0.12))
		for k in 4:
			m.box(Vector3(0.05, 0.552 + 0.026 * k, 0), Vector3(0.02, 0.009, 0.6))
		m.box(Vector3(0.056, 0.59, 0), Vector3(0.02, 0.06, 0.09), 0.01)
		for sd: float in [-1.0, 1.0]:
			m.use("rubber", DARK)
			m.box(Vector3(-0.03, 0.585, sd * 0.5), Vector3(0.12, 0.14, 0.33), 0.03)
			if not burnt and m.chance(0.75):
				m.use("glass", Color(0.75, 0.74, 0.66))
				m.box(Vector3(0.005, 0.585, sd * 0.49), Vector3(0.09, 0.105, 0.27), 0.03)
	else:
		for sd: float in [-1.0, 1.0]:
			m.use("rubber", DARK)
			m.box(Vector3(0.05, 0.72, sd * 0.53), Vector3(0.1, 0.17, 0.3), 0.025)
			if not burnt:
				m.use("glass", Color(0.45, 0.03, 0.02))
				m.box(Vector3(0.02, 0.74, sd * 0.53), Vector3(0.09, 0.1, 0.26), 0.02)
				m.use("glass", Color(0.6, 0.25, 0.04))
				m.box(Vector3(0.02, 0.665, sd * 0.53), Vector3(0.085, 0.04, 0.26), 0.01)
		m.use("paint", Color(0.8, 0.78, 0.7, 0.6))
		m.box(Vector3(-0.01, 0.62, 0.0), Vector3(0.05, 0.12, 0.36), 0.01)
	m.pop()

## Window pane, corners counter-clockwise: a-b along the bottom, c-d along the top. state 0 whole, 1 jagged, 2 gone.
func pane(a: Vector3, b: Vector3, c: Vector3, d: Vector3, state: int, tint: Color = Color(0.035, 0.045, 0.05)) -> void:
	m.use("glass", tint)
	if state == 0:
		m.quad(a, b, c, d)
	elif state == 1:
		shards(a, b, d, c)
		if m.chance(0.6):
			shards(d, a, c, b)
		if m.chance(0.5):
			shards(c, d, b, a)

## Jagged splinters along the edge a-b, pointing at the opposite edge (c lies over a, d over b).
func shards(a: Vector3, b: Vector3, c: Vector3, d: Vector3, hmax: float = 0.62) -> void:
	var t := 0.0
	while t < 1.0:
		var t2 := minf(t + m.rf(0.12, 0.34), 1.0)
		var tm := lerpf(t, t2, m.rf(0.15, 0.85))
		m.tri(a.lerp(b, t), a.lerp(b, t2), a.lerp(b, tm).lerp(c.lerp(d, tm), m.rf(0.08, hmax)))
		t = t2

func wheel(pos: Vector3, side: float, r: float, w: float, bare: bool = false) -> void:
	m.push(Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0, side), Vector3(0, -side, 0)), pos))
	if not bare:
		m.use("rubber", Color(0.09, 0.088, 0.085))
		m.lathe(PackedVector2Array([Vector2(r * 0.66, -w * 0.5), Vector2(r * 0.9, -w * 0.5), Vector2(r, -w * 0.32), Vector2(r, w * 0.32), Vector2(r * 0.9, w * 0.5), Vector2(r * 0.66, w * 0.46), Vector2(r * 0.6, w * 0.2)]), 20)
	m.use("rustmetal", Color(0.72, 0.68, 0.62, 0.8) if not bare else Color(0.42, 0.32, 0.26, 1.0))
	m.lathe(PackedVector2Array([Vector2(r * 0.64, -w * 0.4), Vector2(r * 0.66, w * 0.44), Vector2(r * 0.58, w * 0.44), Vector2(r * 0.54, w * 0.22), Vector2(r * 0.3, w * 0.3), Vector2(r * 0.26, w * 0.42), Vector2(0.0, w * 0.44)]), 16)
	m.use("rubber", Color(0.03, 0.03, 0.03))
	for k in 6:
		var a := TAU * float(k) / 6.0
		m.at(Vector3(cos(a) * r * 0.42, w * 0.27, sin(a) * r * 0.42), -a)
		m.box(Vector3.ZERO, Vector3(r * 0.15, 0.012, r * 0.2))
		m.pop()
	m.pop()

## Side-view outline extruded to both sides with rounded edges.
func _hull(o: PackedVector2Array, half: float, bev: float) -> void:
	m.prism(o, 0.0, half, bev)
	m.push(Transform3D(Basis(Vector3.RIGHT, Vector3.UP, Vector3.FORWARD), Vector3.ZERO))
	m.prism(o, 0.0, half, bev)
	m.pop()

func box_truck(paint: Color) -> void:
	var body := Color(paint.r, paint.g, paint.b, 0.75)
	m.use("rustmetal", Color(0.3, 0.27, 0.25, 1.0))
	for sd: float in [-1.0, 1.0]:
		m.box(Vector3(-0.3, 0.58, sd * 0.42), Vector3(5.2, 0.16, 0.1), 0.02)
	for k in 5:
		m.box(Vector3(-2.6 + k * 1.1, 0.58, 0), Vector3(0.1, 0.12, 0.9))
	m.box(Vector3(-0.4, 0.5, 0.78), Vector3(0.8, 0.34, 0.36), 0.05)
	# Cab.
	m.use("paint", body)
	_hull(PackedVector2Array([Vector2(1.0, 0.5), Vector2(1.32, 0.5), Vector2(1.36, 0.72), Vector2(1.5, 0.92), Vector2(1.78, 1.0), Vector2(2.05, 0.92), Vector2(2.2, 0.72), Vector2(2.24, 0.45), Vector2(2.62, 0.45), Vector2(2.66, 1.18), Vector2(2.6, 1.32), Vector2(2.28, 2.12), Vector2(2.14, 2.2), Vector2(1.05, 2.22), Vector2(1.0, 2.16)]), 0.95, 0.06)
	for sd: float in [-1.0, 1.0]:
		m.use("rubber", DARK)
		m.beam(Vector3(1.2, 0.98, sd * 0.955), Vector3(1.2, 2.08, sd * 0.955), 0.012, 0.015)
		m.beam(Vector3(2.36, 1.0, sd * 0.955), Vector3(2.4, 1.36, sd * 0.955), 0.012, 0.015)
		m.box(Vector3(1.72, 1.72, sd * 0.952), Vector3(0.86, 0.68, 0.012), 0.0)
		pane(Vector3(1.32, 1.42, sd * 0.962), Vector3(2.12, 1.42, sd * 0.962), Vector3(2.0, 2.03, sd * 0.962), Vector3(1.32, 2.03, sd * 0.962), _state(), Color(0.07, 0.085, 0.09))
		m.use("metal", Color(0.4, 0.4, 0.4))
		m.box(Vector3(1.34, 1.26, sd * 0.965), Vector3(0.18, 0.04, 0.03), 0.01)
		m.use("rubber", DARK)
		m.tube(PackedVector3Array([Vector3(2.4, 1.5, sd * 0.94), Vector3(2.62, 1.62, sd * 1.12), Vector3(2.6, 1.95, sd * 1.12), Vector3(2.3, 2.0, sd * 0.94)]), 0.014, 0.014, 5)
		m.box(Vector3(2.62, 1.78, sd * 1.13), Vector3(0.05, 0.3, 0.16), 0.02)
	m.use("rubber", Color(0.025, 0.025, 0.025))
	m.box(Vector3(1.78, 0.7, 0), Vector3(1.0, 0.66, 1.3))
	# Windscreen and nose.
	var fa := Vector3(2.585, 1.4, 0.0)
	var fb := Vector3(2.315, 2.07, 0.0)
	var nx := Vector3(0.93, 0.36, 0).normalized() * 0.012
	m.use("rubber", DARK)
	m.quad(fa + nx + Vector3(0, 0, 0.86), fa + nx + Vector3(0, 0, -0.86), fb + nx + Vector3(0, 0, -0.84), fb + nx + Vector3(0, 0, 0.84))
	pane(fa + nx * 2.0 + Vector3(0, 0.03, 0.82), fa + nx * 2.0 + Vector3(0, 0.03, -0.82), fb + nx * 2.0 + Vector3(0, -0.03, -0.8), fb + nx * 2.0 + Vector3(0, -0.03, 0.8), 1, Color(0.09, 0.11, 0.11))
	m.use("rubber", DARK)
	m.box(Vector3(2.665, 1.0, 0), Vector3(0.03, 0.2, 1.0), 0.01)
	m.use("metal", Color(0.45, 0.44, 0.42))
	for k in 4:
		m.box(Vector3(2.685, 0.93 + k * 0.047, 0), Vector3(0.015, 0.014, 0.96))
	for sd: float in [-1.0, 1.0]:
		m.use("rubber", DARK)
		m.box(Vector3(2.65, 1.0, sd * 0.7), Vector3(0.05, 0.22, 0.3), 0.015)
		m.use("glass", Color(0.75, 0.73, 0.64))
		m.box(Vector3(2.67, 1.0, sd * 0.7), Vector3(0.05, 0.16, 0.22), 0.02)
		m.use("glass", Color(0.65, 0.28, 0.05))
		m.box(Vector3(2.65, 0.82, sd * 0.78), Vector3(0.05, 0.07, 0.18), 0.015)
	m.use("rustmetal", Color(0.55, 0.52, 0.48, 1.0))
	m.box(Vector3(2.7, 0.58, 0), Vector3(0.16, 0.24, 1.86), 0.04)
	m.use("rubber", DARK)
	m.beam(Vector3(2.62, 1.36, -0.1), Vector3(2.42, 1.84, 0.35), 0.015, 0.02)
	# Cargo box with ribs, corner posts and a half-open roller door.
	m.use("paint", Color(0.6, 0.56, 0.48, 0.9))
	m.box(Vector3(-1.1, 1.7, 0), Vector3(3.9, 1.95, 2.0), 0.03)
	m.use("rustmetal", Color(0.6, 0.57, 0.52, 1.0))
	for sd: float in [-1.0, 1.0]:
		for k in 9:
			m.box(Vector3(-2.85 + k * 0.44, 1.7, sd * 1.01), Vector3(0.035, 1.85, 0.025))
		for ex: float in [-3.05, 0.85]:
			m.box(Vector3(ex, 1.7, sd * 1.0), Vector3(0.1, 2.0, 0.07), 0.015)
		m.box(Vector3(-1.1, 2.68, sd * 1.0), Vector3(3.98, 0.07, 0.07), 0.015)
		m.box(Vector3(-1.1, 0.74, sd * 1.0), Vector3(3.98, 0.09, 0.07), 0.015)
	m.use("rubber", Color(0.04, 0.04, 0.04))
	m.box(Vector3(-3.06, 1.65, 0), Vector3(0.03, 1.7, 1.75))
	m.use("paint", Color(0.62, 0.6, 0.56, 1.0))
	for k in 5:
		m.box(Vector3(-3.09, 2.4 - k * 0.2, 0), Vector3(0.04, 0.19, 1.72), 0.012)
	m.use("rustmetal", Color(0.4, 0.36, 0.33, 1.0))
	m.box(Vector3(-3.15, 0.56, 0), Vector3(0.12, 0.14, 1.8), 0.03)
	for sd: float in [-1.0, 1.0]:
		m.use("glass", Color(0.45, 0.03, 0.02))
		m.box(Vector3(-3.17, 0.72, sd * 0.8), Vector3(0.05, 0.1, 0.24), 0.015)
		wheel(Vector3(1.78, 0.42, sd * 0.8), sd, 0.42, 0.25)
		wheel(Vector3(-1.9, 0.42, sd * 0.82), sd, 0.42, 0.3)

func van(paint: Color) -> void:
	m.use("paint", Color(paint.r * 0.75, paint.g * 0.72, paint.b * 0.67, 0.85))
	_hull(PackedVector2Array([Vector2(-2.3, 0.4), Vector2(-1.82, 0.4), Vector2(-1.76, 0.66), Vector2(-1.58, 0.82), Vector2(-1.35, 0.86), Vector2(-1.12, 0.82), Vector2(-0.94, 0.66), Vector2(-0.88, 0.36), Vector2(0.98, 0.36), Vector2(1.04, 0.66), Vector2(1.22, 0.82), Vector2(1.45, 0.86), Vector2(1.68, 0.82), Vector2(1.86, 0.66), Vector2(1.92, 0.4), Vector2(2.35, 0.42), Vector2(2.4, 0.95), Vector2(2.3, 1.12), Vector2(1.75, 1.24), Vector2(1.2, 1.94), Vector2(0.95, 2.04), Vector2(-2.2, 2.04), Vector2(-2.34, 1.92), Vector2(-2.36, 0.6)]), 0.95, 0.09)
	for sd: float in [-1.0, 1.0]:
		m.use("rubber", DARK)
		for x: float in [0.28, -0.85]:
			m.beam(Vector3(x, 0.42, sd * 0.953), Vector3(x, 1.92, sd * 0.953), 0.012, 0.016)
		m.beam(Vector3(-2.2, 1.08, sd * 0.955), Vector3(-0.3, 1.08, sd * 0.955), 0.014, 0.03)
		m.prism(PackedVector2Array([Vector2(0.36, 1.2), Vector2(1.6, 1.2), Vector2(1.12, 1.86), Vector2(0.36, 1.86)]), 0.94 if sd > 0.0 else -0.958, 0.958 if sd > 0.0 else -0.94)
		pane(Vector3(0.42, 1.25, sd * 0.965), Vector3(1.48, 1.25, sd * 0.965), Vector3(1.08, 1.81, sd * 0.965), Vector3(0.42, 1.81, sd * 0.965), _state(), Color(0.07, 0.085, 0.09))
		m.use("rubber", DARK)
		m.box(Vector3(-1.5, 1.52, sd * 0.945), Vector3(1.1, 0.56, 0.02), 0.0)
		pane(Vector3(-2.0, 1.28, sd * 0.962), Vector3(-1.0, 1.28, sd * 0.962), Vector3(-1.0, 1.76, sd * 0.962), Vector3(-2.0, 1.76, sd * 0.962), _state(), Color(0.07, 0.085, 0.09))
		m.use("rubber", DARK)
		m.box(Vector3(1.45, 1.3, sd * 1.06), Vector3(0.09, 0.2, 0.2), 0.04)
		m.box(Vector3(2.36, 0.82, sd * 0.68), Vector3(0.08, 0.24, 0.36), 0.03)
		m.use("glass", Color(0.75, 0.73, 0.64))
		m.box(Vector3(2.385, 0.83, sd * 0.68), Vector3(0.07, 0.17, 0.28), 0.03)
		m.use("glass", Color(0.45, 0.03, 0.02))
		m.box(Vector3(-2.35, 0.95, sd * 0.82), Vector3(0.06, 0.36, 0.14), 0.02)
		wheel(Vector3(1.45, 0.36, sd * 0.8), sd, 0.36, 0.22, sd > 0.0)
		wheel(Vector3(-1.35, 0.36, sd * 0.8), sd, 0.36, 0.22)
	m.use("rubber", Color(0.025, 0.025, 0.025))
	for x: float in [1.45, -1.35]:
		m.box(Vector3(x, 0.6, 0), Vector3(1.0, 0.55, 1.36))
	m.use("rubber", DARK)
	m.box(Vector3(2.39, 0.82, 0), Vector3(0.05, 0.16, 0.86), 0.015)
	m.box(Vector3(2.4, 0.5, 0), Vector3(0.16, 0.2, 1.8), 0.05)
	m.box(Vector3(-2.38, 0.5, 0), Vector3(0.14, 0.18, 1.8), 0.05)
	m.beam(Vector3(-2.375, 0.6, 0), Vector3(-2.36, 1.9, 0), 0.016, 0.016)
	var wa := Vector3(1.78, 1.27, 0)
	var wb := Vector3(1.25, 1.92, 0)
	var nn := Vector3(0.78, 0.62, 0).normalized() * 0.03
	m.quad(wa + nn + Vector3(0, 0, 0.8), wa + nn + Vector3(0, 0, -0.8), wb + nn + Vector3(0, 0, -0.74), wb + nn + Vector3(0, 0, 0.74))
	pane(wa + nn * 1.3 + Vector3(0, 0, 0.77), wa + nn * 1.3 + Vector3(0, 0, -0.77), wb + nn * 1.3 + Vector3(0, 0, -0.71), wb + nn * 1.3 + Vector3(0, 0, 0.71), 0, Color(0.07, 0.085, 0.09))
	for sd: float in [-1.0, 1.0]:
		pane(Vector3(-2.375, 1.3, sd * 0.1), Vector3(-2.375, 1.3, sd * 0.75), Vector3(-2.365, 1.78, sd * 0.72), Vector3(-2.365, 1.78, sd * 0.1), _state())
	m.use("rustmetal", Color(0.4, 0.34, 0.3, 1.0))
	for k in 3:
		m.beam(Vector3(0.5 - k * 1.1, 2.1, -0.75), Vector3(0.5 - k * 1.1, 2.1, 0.75), 0.04, 0.04)
