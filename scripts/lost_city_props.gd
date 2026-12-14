extends RefCounted
## Street props for the Lost City car, modelled into a lost_city_meshes kit: Jersey barriers, lamps, barrels, crates, sandbags,
## sawhorses, rubble heaps, bonfires, fences, neon signs, industrial pipes and rooftop plant.

const Kit := preload("res://scripts/lost_city_meshes.gd")

var m: Kit

func _init(kit: Kit) -> void:
	m = kit

## Concrete Jersey barrier lying along local X.
func jersey(length: float, chipped: bool = true) -> void:
	var half := PackedVector2Array([Vector2(-0.31, 0), Vector2(0.31, 0), Vector2(0.31, 0.1), Vector2(0.2, 0.3), Vector2(0.115, 0.82), Vector2(0.085, 0.86), Vector2(-0.085, 0.86), Vector2(-0.115, 0.82), Vector2(-0.2, 0.3), Vector2(-0.31, 0.1)])
	m.push(Transform3D(Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT), Vector3.ZERO))
	m.use("concrete", Color(0.9, 0.88, 0.82))
	var l0 := -length * 0.5
	var l1 := length * 0.5
	m.prism(half, 0.0, l1, 0.035)
	m.push(Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), Vector3.ZERO))
	m.prism(half, 0.0, l1, 0.035)
	m.pop()
	m.use("rubber", Color(0.05, 0.05, 0.05))
	for k: float in [-0.5, 0.5]:
		m.box(Vector3(0, 0.05, k * length * 0.5), Vector3(0.626, 0.08, 0.3), 0.0)
	m.use("decal", Color(0.78, 0.55, 0.12) if m.chance(0.5) else Color(0.6, 0.16, 0.1))
	var z := l0 + 0.2
	while z < l1 - 0.3:
		for sd: float in [-1.0, 1.0]:
			var a := Vector3(sd * 0.183, 0.4, z)
			var b := Vector3(sd * 0.183, 0.4, z + 0.16)
			var c := Vector3(sd * 0.14, 0.72, z + 0.3)
			var d := Vector3(sd * 0.14, 0.72, z + 0.14)
			if sd < 0.0:
				m.quad(a, b, c, d)
			else:
				m.quad(b, a, d, c)
		z += 0.42
	if chipped:
		m.use("concrete", Color(0.7, 0.68, 0.62))
		for k in 3:
			m.rock(Vector3(m.rf(-0.4, 0.4), 0.05, m.rf(l0, l1)), Vector3(0.2, 0.14, 0.2))
		for k in 2:
			m.rebar_rod(Vector3(m.rf(-0.05, 0.05), 0.82, l1 - 0.08 - k * 0.1), Vector3(0, 0.8, 0.5), 0.35)
	m.pop()

func barrel(color: Color, lying: bool = false, dent: float = 0.0) -> void:
	var r := 0.29
	var h := 0.88
	if lying:
		m.push(Transform3D(Basis(Vector3.UP, Vector3.RIGHT, Vector3.FORWARD), Vector3(-h * 0.5, r, 0)))
	m.use("paint", Color(color.r, color.g, color.b, 0.95))
	m.lathe(PackedVector2Array([Vector2(0, 0.03), Vector2(r - 0.03, 0.03), Vector2(r - 0.02, 0.0), Vector2(r + 0.01, 0.0), Vector2(r, 0.03), Vector2(r, 0.27), Vector2(r + 0.018, 0.29), Vector2(r, 0.31), Vector2(r - dent, 0.45), Vector2(r, 0.57), Vector2(r + 0.018, 0.59), Vector2(r, 0.61), Vector2(r, 0.85), Vector2(r + 0.01, h), Vector2(r - 0.02, h), Vector2(r - 0.03, h - 0.03), Vector2(0, h - 0.03)]), 18)
	m.use("rustmetal", Color(0.4, 0.35, 0.3))
	m.cyl(Vector3(0.14, h - 0.035, 0.06), 0.035, 0.02, 8)
	m.cyl(Vector3(-0.16, h - 0.035, -0.05), 0.022, 0.02, 8)
	if lying:
		m.pop()

func crate(s: float) -> void:
	var c := Color(0.95, 0.82, 0.62)
	m.use("wood", Kit.shade(c, 0.45))
	m.box(Vector3(0, s * 0.5, 0), Vector3.ONE * (s - 0.08))
	for f in 4:
		m.at(Vector3.ZERO, float(f) * PI * 0.5)
		for k in 5:
			if m.chance(0.1):
				continue
			m.use("wood", Kit.shade(c, m.rf(0.75, 1.0)))
			m.box(Vector3((float(k) + 0.5) / 5.0 * s - s * 0.5, s * 0.5, s * 0.5 - 0.02), Vector3(s / 5.0 - 0.014, s - 0.02, 0.03), 0.006)
		m.use("wood", Kit.shade(c, 0.85))
		m.box(Vector3(0, 0.06, s * 0.5 + 0.005), Vector3(s + 0.04, 0.1, 0.035), 0.008)
		m.box(Vector3(0, s - 0.06, s * 0.5 + 0.005), Vector3(s + 0.04, 0.1, 0.035), 0.008)
		m.beam(Vector3(-s * 0.46, 0.1, s * 0.5 + 0.006), Vector3(s * 0.46, s - 0.1, s * 0.5 + 0.006), 0.03, 0.09, 0.006)
		m.pop()
	for k in 5:
		m.use("wood", Kit.shade(c, m.rf(0.75, 1.0)))
		m.box(Vector3((float(k) + 0.5) / 5.0 * s - s * 0.5, s, 0), Vector3(s / 5.0 - 0.014, 0.03, s), 0.006)

func sandbag(pos: Vector3, yaw: float, l: float = 0.62) -> void:
	m.use("cloth", Kit.shade(Color(0.62, 0.55, 0.38), m.rf(0.8, 1.05)))
	m.at(pos, yaw, m.rf(-0.06, 0.06), m.rf(-0.06, 0.06))
	var pts := PackedVector3Array()
	var sag := m.rf(0.85, 1.1)
	for i in 11:
		var u := float(i) / 10.0 * 2.0 - 1.0
		var r := maxf(sqrt(maxf(1.0 - pow(absf(u), 4.0), 0.0)), 0.12)
		for j in 13:
			var a := TAU * float(j) / 12.0
			var y := clampf(sin(a) * 0.1 * r * sag, -0.075, 0.12) * (1.0 + 0.08 * sin(u * 9.0 + pos.x * 5.0))
			pts.append(Vector3(u * l * 0.5, y + 0.08, cos(a) * 0.19 * r))
	m.patch(pts, 10, 12)
	m.pop()

func sandbag_wall(length: float, rows: int, curve: float = 0.0) -> void:
	for r in rows:
		var n := int(length / 0.6)
		for k in n:
			if r == rows - 1 and m.chance(0.3):
				continue
			var t := (float(k) + (0.5 if r % 2 == 1 else 0.0)) / float(n) - 0.5
			sandbag(Vector3(t * length, r * 0.165, curve * length * t * t * 0.5 + m.rf(-0.03, 0.03)), -t * curve + m.rf(-0.1, 0.1))

func sawhorse(w: float = 1.5) -> void:
	m.use("rustmetal", Color(0.5, 0.45, 0.4))
	for sd: float in [-1.0, 1.0]:
		m.beam(Vector3(sd * w * 0.42, 0, 0.3), Vector3(sd * w * 0.42, 1.05, 0.02), 0.05, 0.05, 0.01)
		m.beam(Vector3(sd * w * 0.42, 0, -0.3), Vector3(sd * w * 0.42, 1.05, -0.02), 0.05, 0.05, 0.01)
		m.beam(Vector3(sd * w * 0.42, 0.35, -0.2), Vector3(sd * w * 0.42, 0.35, 0.2), 0.03, 0.04)
	hazard_board(Vector3(0, 0.88, 0.07), w, 0.24)
	hazard_board(Vector3(0, 0.52, 0.16), w, 0.24)

func hazard_board(pos: Vector3, w: float, h: float) -> void:
	m.at(pos, 0.0, 0.0, m.rf(-0.03, 0.03))
	m.use("paint", Color(0.85, 0.82, 0.74, 0.6))
	m.box(Vector3.ZERO, Vector3(w, h, 0.03), 0.006)
	m.use("paint", Color(0.62, 0.13, 0.07, 0.6))
	var x := -w * 0.5
	while x < w * 0.5 - 0.1:
		for sd: float in [-1.0, 1.0]:
			var z := sd * 0.0165
			var a := Vector3(x, -h * 0.5, z)
			var b := Vector3(minf(x + 0.14, w * 0.5), -h * 0.5, z)
			var c := Vector3(minf(x + 0.27, w * 0.5), h * 0.5, z)
			var d := Vector3(minf(x + 0.13, w * 0.5), h * 0.5, z)
			if sd > 0.0:
				m.quad(a, b, c, d)
			else:
				m.quad(b, a, d, c)
		x += 0.29
	m.pop()

## Street lamp; the arm reaches out along local +X.
func lamp(lit: bool, h: float = 6.2, reach: float = 2.1, broken: bool = false) -> void:
	var c := Color(0.34, 0.33, 0.3, 0.7)
	m.use("rustmetal", c)
	m.cyl(Vector3.ZERO, 0.2, 0.1, 12, 0.18, 0.02)
	m.cyl(Vector3(0, 0.1, 0), 0.14, 0.8, 12, 0.12, 0.02)
	m.box(Vector3(0.12, 0.5, 0), Vector3(0.04, 0.4, 0.14), 0.01)
	for k in 4:
		var a := PI * 0.25 + k * PI * 0.5
		m.cyl(Vector3(cos(a) * 0.16, 0.1, sin(a) * 0.16), 0.02, 0.05, 6)
	var pts := PackedVector3Array([Vector3(0, 0.85, 0), Vector3(0.0, h * 0.5, 0), Vector3(0.02, h * 0.82, 0)])
	for k in 9:
		var t := float(k + 1) / 9.0
		pts.append(Vector3(0.02 + reach * (1.0 - cos(t * PI * 0.5)), h * 0.82 + h * 0.18 * sin(t * PI * 0.5), 0))
	m.tube(pts, 0.085, 0.045, 10)
	m.at(pts[pts.size() - 1], 0.0, 0.0, -0.7 if broken else -0.06)
	m.use("rustmetal", c)
	m.prism(PackedVector2Array([Vector2(-0.1, -0.02), Vector2(0.1, -0.07), Vector2(0.62, -0.06), Vector2(0.72, 0.0), Vector2(0.6, 0.07), Vector2(0.15, 0.09), Vector2(-0.1, 0.05)]), -0.13, 0.13, 0.03)
	if lit:
		m.use("neon", Color(1.0, 0.72, 0.36, 0.0))
	else:
		m.use("glass", Color(0.5, 0.5, 0.45))
	m.box(Vector3(0.38, -0.075, 0), Vector3(0.38, 0.05, 0.19), 0.02)
	m.pop()

func trash_bag(pos: Vector3, r: float) -> void:
	m.use("bag", Color(0.06, 0.065, 0.07))
	m.at(pos, m.rf(0, TAU))
	var pts := PackedVector3Array()
	var ph := m.rf(0, 6)
	for i in 9:
		var v := float(i) / 8.0
		for j in 13:
			var a := TAU * float(j % 12) / 12.0
			var rr := r * pow(sin((v * 0.7 + 0.28) * PI), 0.6) * (1.0 + 0.10 * sin(a * 5.0 + ph + v * 3.0) + 0.07 * sin(a * 2.0 - ph))
			if i == 8:
				rr = r * 0.14
			pts.append(Vector3(cos(a) * rr, v * r * 1.35, sin(a) * rr))
	m.patch(pts, 8, 12)
	m.cyl(Vector3(0, r * 1.3, 0), r * 0.1, r * 0.2, 6, r * 0.2)
	m.pop()

func tyre(pos: Vector3, yaw: float, flat: bool = true) -> void:
	m.push(Transform3D(Basis.from_euler(Vector3(0.0 if flat else PI * 0.42, yaw, 0)), pos))
	m.use("rubber", Color(0.085, 0.083, 0.08))
	m.lathe(PackedVector2Array([Vector2(0.2, 0.02), Vector2(0.28, 0.0), Vector2(0.33, 0.04), Vector2(0.33, 0.16), Vector2(0.28, 0.2), Vector2(0.2, 0.18), Vector2(0.19, 0.1), Vector2(0.2, 0.02)]), 18)
	m.pop()

func plank(a: Vector3, b: Vector3, w: float = 0.16, color: Color = Color(0.85, 0.72, 0.55)) -> void:
	m.use("wood", Kit.shade(color, m.rf(0.65, 1.0)))
	m.beam(a, b, w, 0.035, 0.006)

func cone() -> void:
	m.use("paint", Color(0.82, 0.28, 0.06, 0.2))
	m.box(Vector3(0, 0.02, 0), Vector3(0.36, 0.04, 0.36), 0.01)
	m.cyl(Vector3(0, 0.04, 0), 0.13, 0.56, 12, 0.03)
	m.use("paint", Color(0.85, 0.83, 0.76, 0.2))
	m.cyl(Vector3(0, 0.26, 0), 0.094, 0.13, 12, 0.071)

func cinder(pos: Vector3, yaw: float) -> void:
	m.use("concrete", Color(0.72, 0.7, 0.66))
	m.at(pos, yaw, m.rf(-0.2, 0.2), m.rf(-0.2, 0.2))
	m.box(Vector3(0, 0.1, 0.08), Vector3(0.4, 0.2, 0.04), 0.008)
	m.box(Vector3(0, 0.1, -0.08), Vector3(0.4, 0.2, 0.04), 0.008)
	for x: float in [-0.18, 0.0, 0.18]:
		m.box(Vector3(x, 0.1, 0), Vector3(0.04, 0.2, 0.14))
	m.pop()

func bricks(ctr: Vector3, spread: float, n: int, color: Color = Color(0.62, 0.34, 0.25)) -> void:
	for k in n:
		var p := ctr + Vector3(m.rng.randfn(0, 0.45) * spread, 0.035, m.rng.randfn(0, 0.45) * spread)
		m.use("concrete", Kit.shade(color, m.rf(0.7, 1.15)))
		m.at(p, m.rf(0, TAU), m.rf(-0.3, 0.3), m.rf(-0.3, 0.3))
		m.box(Vector3.ZERO, Vector3(0.2, 0.065, 0.1), 0.008)
		m.pop()

func papers(ctr: Vector3, spread: float, n: int) -> void:
	for k in n:
		var p := ctr + Vector3(m.rf(-1, 1) * spread, 0.012 + 0.002 * (k % 5), m.rf(-1, 1) * spread)
		m.use("cloth", Kit.shade(Color(0.72, 0.68, 0.56), m.rf(0.6, 1.0)))
		m.at(p, m.rf(0, TAU), m.rf(-0.06, 0.06), m.rf(-0.06, 0.06))
		var w := m.rf(0.08, 0.16)
		var h := m.rf(0.1, 0.22)
		m.quad(Vector3(-w, 0, h), Vector3(w, 0.01, h), Vector3(w, 0, -h), Vector3(-w, 0.015, -h))
		m.pop()

## Heap of broken concrete, rebar and brick. The biggest pieces go in the middle.
func rubble(ctr: Vector3, rx: float, rz: float, height: float, n: int, color: Color = Color(0.85, 0.82, 0.75)) -> void:
	# Dirt skirt so the heap sits in the road instead of on it.
	m.use("ballast", Kit.shade(color, 0.8))
	m.at(ctr)
	var pts := PackedVector3Array()
	var ph := m.rf(0, 6)
	for i in 8:
		var v := float(i) / 7.0
		for j in 19:
			var a := TAU * float(j % 18) / 18.0
			var rr := v * (1.0 + 0.16 * sin(a * 3.0 + ph) + 0.1 * sin(a * 7.0 + ph * 2.0))
			var y := height * 0.62 * pow(1.0 - v, 1.3) * (1.0 + 0.2 * sin(a * 4.0 + v * 5.0)) - 0.05 * v
			pts.append(Vector3(cos(a) * rx * rr, y, sin(a) * rz * rr))
	m.patch(pts, 7, 18, Vector2.ONE, true)
	m.pop()
	for k in n:
		var f := pow(float(k) / float(n), 0.8)
		var a := m.rf(0, TAU)
		var r := f * m.rf(0.75, 1.12)
		var big := lerpf(1.0, 0.22, f) * clampf(height, 0.5, 1.6)
		var p := ctr + Vector3(cos(a) * rx * r, height * 0.62 * pow(maxf(1.0 - r, 0.0), 1.3) + big * 0.08, sin(a) * rz * r)
		m.use("concrete", Kit.shade(color, m.rf(0.72, 1.08)))
		if m.chance(0.5):
			m.slab(p, big * m.rf(0.5, 0.95), big * m.rf(0.4, 0.75), m.rf(0.12, 0.24) * (0.6 + big * 0.5), m.rf(0, TAU), m.rf(-0.5, 0.5), m.rf(-0.5, 0.5), big > 0.55 and m.chance(0.55))
		else:
			m.rock(p, Vector3(m.rf(0.5, 1.0), m.rf(0.35, 0.7), m.rf(0.5, 1.0)) * big)
	for k in n:
		var a := m.rf(0, TAU)
		var r := m.rf(0.7, 1.5)
		m.use("concrete", Kit.shade(color, m.rf(0.65, 1.05)))
		var s := m.rf(0.08, 0.26)
		m.rock(ctr + Vector3(cos(a) * rx * r, s * 0.22, sin(a) * rz * r), Vector3(s, s * 0.6, s))

## Loose stones over a patch of road.
func scatter(ctr: Vector3, rx: float, rz: float, n: int, smin: float = 0.06, smax: float = 0.28) -> void:
	for k in n:
		var s := lerpf(smin, smax, pow(m.rng.randf(), 2.5))
		m.use("concrete", Kit.shade(Color(0.8, 0.78, 0.72), m.rf(0.6, 1.05)))
		var p := ctr + Vector3(m.rf(-rx, rx), s * 0.2, m.rf(-rz, rz))
		if s > 0.17 and m.chance(0.4):
			m.slab(p, s * 1.3, s, s * 0.35, m.rf(0, TAU), m.rf(-0.12, 0.12), m.rf(-0.12, 0.12))
		else:
			m.rock(p, Vector3(s, s * 0.65, s * m.rf(0.7, 1.2)))

## Bonfire heap of broken timber; flames are added by the car script.
func fire_pile(r: float) -> void:
	m.use("ballast", Color(0.14, 0.12, 0.11))
	m.slab(Vector3(0, 0.0, 0), r * 1.35, r * 1.35, 0.06, 0, 0, 0)
	for k in 26:
		var a := m.rf(0, TAU)
		var d := m.rf(0.55, 1.15) * r
		var f := m.rf(0.16, 0.6)
		plank(Vector3(cos(a) * d, 0.03, sin(a) * d), Vector3(-cos(a + m.rf(-0.5, 0.5)) * r * 0.2, m.rf(0.25, 0.95) * r, -sin(a) * r * 0.2), m.rf(0.08, 0.17), Color(0.8 * f, 0.6 * f, 0.45 * f))
	for k in 9:
		var a := m.rf(0, TAU)
		plank(Vector3(cos(a) * r * 1.3, 0.04, sin(a) * r * 1.3), Vector3(cos(a + 0.7) * r * m.rf(0.9, 1.6), 0.06, sin(a + 0.7) * r * m.rf(0.9, 1.6)), 0.14, Color(0.4, 0.3, 0.22))

## Wire fence panel along local X.
func chain_fence(w: float, h: float = 2.2) -> void:
	m.use("rustmetal", Color(0.45, 0.42, 0.38, 0.9))
	for x: float in [-w * 0.5, w * 0.5]:
		m.cyl(Vector3(x, 0, 0), 0.04, h + 0.1, 8)
	m.tube(PackedVector3Array([Vector3(-w * 0.5, h, 0), Vector3(w * 0.5, h, 0)]), 0.025, 0.025, 6, false)
	m.use("metal", Color(0.4, 0.38, 0.35))
	for s: float in [-1.0, 1.0]:
		var c := -h
		while c < w:
			var x0 := maxf(c, 0.0)
			var x1 := minf(c + h, w)
			if x1 > x0:
				m.tube(PackedVector3Array([Vector3((x0 - w * 0.5) * s, x0 - c, 0), Vector3(((x0 + x1) * 0.5 - w * 0.5) * s, (x0 + x1) * 0.5 - c, m.rf(-0.02, 0.02)), Vector3((x1 - w * 0.5) * s, x1 - c, 0)]), 0.006, 0.006, 3, false)
			c += 0.16

func barbed(a: Vector3, b: Vector3, r: float = 0.28) -> void:
	m.use("metal", Color(0.4, 0.34, 0.28))
	var l := a.distance_to(b)
	var turns := maxi(int(l / 0.34), 1)
	var n := turns * 8
	var d := (b - a).normalized()
	var side := d.cross(Vector3.UP).normalized()
	var pts := PackedVector3Array()
	for k in n + 1:
		var t := float(k) / float(n)
		var g := t * turns * TAU
		pts.append(a + d * (l * t + 0.1 * sin(g * 0.5)) + (side * cos(g) + Vector3.UP * sin(g)) * r)
	m.tube(pts, 0.009, 0.009, 3, false)
	for k in range(0, n, 3):
		m.beam(pts[k] - Vector3(0.02, 0.03, 0.0), pts[k] + Vector3(0.02, 0.03, 0.0), 0.006, 0.006)

# ---------------------------------------------------------------- neon

## Invented sign glyphs: strokes on a 4 x 6 grid.
const GLYPHS := [
	[[0, 6, 4, 6], [2, 6, 2, 3], [0, 3, 4, 3], [0, 0, 1, 3]],
	[[0, 6, 4, 6], [4, 6, 4, 0], [4, 0, 0, 0], [1, 3, 3, 3]],
	[[0, 6, 0, 0], [0, 3, 4, 5], [2, 4, 4, 0]],
	[[0, 5, 4, 5], [2, 6, 2, 0], [0, 2, 4, 2], [3, 1, 4, 0]],
	[[0, 6, 4, 6], [4, 6, 2, 3], [2, 3, 4, 0], [2, 3, 0, 1]],
	[[0, 6, 0, 1], [0, 1, 1, 0], [1, 0, 4, 1], [2, 6, 2, 3], [4, 6, 4, 3]],
	[[0, 6, 4, 6], [0, 3, 4, 3], [0, 0, 4, 0]],
	[[0, 4, 4, 5], [2, 6, 1, 0], [3, 3, 4, 0]],
	[[0, 6, 4, 6], [0, 6, 0, 0], [0, 0, 4, 0], [2, 4, 2, 2]],
	[[1, 6, 0, 4], [1, 5, 4, 5], [4, 5, 1, 0], [2, 3, 4, 2]],
	[[0, 5, 1, 4], [0, 3, 1, 2], [0, 0, 4, 2], [4, 2, 4, 6]],
	[[0, 6, 2, 3], [4, 6, 2, 3], [2, 3, 2, 0], [0, 2, 4, 2]],
]

## Framed neon sign in local XY facing +Z, centred. Glyphs run across, or down on tall signs.
## Vertex alpha 1 marks a sign that flickers.
func neon_sign(w: float, h: float, color: Color, glyphs: int, flicker: bool = false, double_sided: bool = false) -> void:
	var fa := 1.0 if flicker else 0.0
	m.use("rustmetal", Color(0.22, 0.21, 0.2, 0.6))
	m.box(Vector3(0, 0, -0.02), Vector3(w, h, 0.16), 0.03)
	for s: float in ([1.0, -1.0] if double_sided else [1.0]):
		m.push(Transform3D(Basis.IDENTITY if s > 0.0 else Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), Vector3(0, 0, 0.0 if s > 0.0 else -0.04)))
		m.use("neon_dim", Color(color.r, color.g, color.b, fa))
		m.box(Vector3(0, 0, 0.065), Vector3(w - 0.1, h - 0.1, 0.012))
		m.use("neon", Color(color.r, color.g, color.b, fa))
		var ix := w * 0.5 - 0.075
		var iy := h * 0.5 - 0.075
		var fr := [Vector3(-ix, -iy, 0.1), Vector3(ix, -iy, 0.1), Vector3(ix, iy, 0.1), Vector3(-ix, iy, 0.1)]
		for k in 4:
			m.tube(PackedVector3Array([fr[k], fr[(k + 1) % 4]]), 0.014, 0.014, 5)
		var across := w > h
		var cell := (maxf(w, h) - 0.24) / float(glyphs)
		var gs := minf(cell * 0.72, minf(w, h) - 0.26)
		m.use("neon", Color(lerpf(color.r, 1.0, 0.6), lerpf(color.g, 1.0, 0.6), lerpf(color.b, 1.0, 0.55), fa))
		for k in glyphs:
			var o := (float(k) + 0.5) * cell - cell * glyphs * 0.5
			var c := Vector3(o, 0, 0.11) if across else Vector3(0, -o, 0.11)
			var gw := gs * (0.8 if across else 1.0)
			var gh := minf(gs * 1.2, (h - 0.24) if across else cell * 0.78)
			var g: Array = GLYPHS[m.rng.randi() % GLYPHS.size()]
			for st: Array in g:
				m.tube(PackedVector3Array([
					c + Vector3((float(st[0]) / 4.0 - 0.5) * gw, (float(st[1]) / 6.0 - 0.5) * gh, 0),
					c + Vector3((float(st[2]) / 4.0 - 0.5) * gw, (float(st[3]) / 6.0 - 0.5) * gh, 0)]), 0.026, 0.026, 5)
		m.pop()

# ---------------------------------------------------------------- pipes and plant

## Pipe run with bolted flanges every few metres. Inner points are elbows.
func pipe(pts: PackedVector3Array, r: float, color: Color, flange: float = 2.6) -> void:
	for k in pts.size() - 1:
		m.use("rustmetal", color)
		m.tube(PackedVector3Array([pts[k], pts[k].lerp(pts[k + 1], 0.5), pts[k + 1]]), r, r, 18, true)
		var d := pts[k + 1] - pts[k]
		var n := maxi(int(d.length() / flange), 1)
		var zb := Basis.looking_at(d, Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT)
		for j in n + 1:
			m.push(Transform3D(Basis(zb.x, -zb.z, zb.y), pts[k] + d * (float(j) / float(n))))
			m.use("rustmetal", Kit.shade(color, 0.8))
			m.lathe(PackedVector2Array([Vector2(r, -0.09), Vector2(r * 1.16, -0.09), Vector2(r * 1.16, -0.015), Vector2(r * 1.08, -0.01), Vector2(r * 1.08, 0.01), Vector2(r * 1.16, 0.015), Vector2(r * 1.16, 0.09), Vector2(r, 0.09)]), 18)
			if r > 0.3:
				for b in 10:
					var a := TAU * float(b) / 10.0
					m.box(Vector3(cos(a) * r * 1.1, 0.0, sin(a) * r * 1.1), Vector3(0.05, 0.24, 0.05))
			m.pop()
		if k > 0:
			m.use("rustmetal", color)
			m.at(pts[k])
			m.lathe(PackedVector2Array([Vector2(0, -r * 1.04), Vector2(r * 0.74, -r * 0.74), Vector2(r * 1.04, 0), Vector2(r * 0.74, r * 0.74), Vector2(0, r * 1.04)]), 18, true)
			m.pop()

## Lattice leg carrying pipes: origin on the ground, width along X.
func truss(h: float, w: float = 1.2, color: Color = Color(0.4, 0.27, 0.2, 1.0)) -> void:
	m.use("rustmetal", color)
	for sx: float in [-0.5, 0.5]:
		for sz: float in [-0.4, 0.4]:
			m.beam(Vector3(sx * w, 0, sz), Vector3(sx * w * 0.85, h, sz), 0.12, 0.12)
	var y := 0.0
	var k := 0
	while y < h - 0.5:
		var y2 := minf(y + 1.25, h)
		for sz: float in [-0.4, 0.4]:
			m.beam(Vector3(-0.48 * w, y if k % 2 == 0 else y2, sz), Vector3(0.48 * w, y2 if k % 2 == 0 else y, sz), 0.05, 0.05)
			m.beam(Vector3(-0.48 * w, y2, sz), Vector3(0.48 * w, y2, sz), 0.06, 0.06)
		for sx: float in [-0.48, 0.48]:
			m.beam(Vector3(sx * w, y, -0.4), Vector3(sx * w, y2, 0.4), 0.05, 0.05)
		y = y2
		k += 1
	m.box(Vector3(0, h, 0), Vector3(w * 1.2, 0.14, 1.0), 0.02)

func water_tank(r: float, h: float, legs: float) -> void:
	m.use("rustmetal", Color(0.42, 0.32, 0.26, 1.0))
	for k in 4:
		var a := PI * 0.25 + PI * 0.5 * k
		var b := a + PI * 0.5
		m.beam(Vector3(cos(a) * r * 1.05, 0, sin(a) * r * 1.05), Vector3(cos(a) * r * 0.85, legs, sin(a) * r * 0.85), 0.12, 0.12, 0.02)
		m.beam(Vector3(cos(a) * r, 0.1, sin(a) * r), Vector3(cos(b) * r * 0.87, legs - 0.1, sin(b) * r * 0.87), 0.04, 0.04)
		m.beam(Vector3(cos(b) * r, 0.1, sin(b) * r), Vector3(cos(a) * r * 0.87, legs - 0.1, sin(a) * r * 0.87), 0.04, 0.04)
	m.at(Vector3(0, legs, 0))
	m.use("paint", Color(0.62, 0.6, 0.55, 0.9))
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(r, 0), Vector2(r, h), Vector2(r * 1.06, h), Vector2(r * 0.5, h + r * 0.38), Vector2(0.12, h + r * 0.62), Vector2(0, h + r * 0.66)]), 20)
	m.use("rustmetal", Color(0.45, 0.33, 0.26, 1.0))
	for k in 5:
		m.at(Vector3(0, h * (0.06 + 0.22 * k), 0))
		m.lathe(PackedVector2Array([Vector2(r, 0), Vector2(r + 0.03, 0.01), Vector2(r + 0.03, 0.06), Vector2(r, 0.07)]), 20)
		m.pop()
	m.pop()

## Rooftop or wall air-conditioner with a slatted fan, facing +Z.
func ac_unit(w: float, h: float, d: float) -> void:
	m.use("paint", Color(0.68, 0.67, 0.6, 0.85))
	m.box(Vector3(0, h * 0.5 + 0.06, 0), Vector3(w, h, d), 0.03)
	m.use("rustmetal", Color(0.3, 0.27, 0.24, 1.0))
	for sx: float in [-0.35, 0.35]:
		m.box(Vector3(sx * w, 0.03, 0), Vector3(0.08, 0.08, d * 1.05))
	var r := minf(h, w) * 0.36
	m.push(Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(-w * 0.12, h * 0.5 + 0.06, d * 0.5)))
	m.use("rubber", Color(0.04, 0.04, 0.04))
	m.cyl(Vector3.ZERO, r, 0.012, 18)
	m.use("rustmetal", Color(0.36, 0.34, 0.31, 0.8))
	m.lathe(PackedVector2Array([Vector2(r, 0.0), Vector2(r * 1.08, 0.0), Vector2(r * 1.08, 0.04), Vector2(r, 0.04), Vector2(r, 0.0)]), 18)
	for k in 5:
		m.at(Vector3(0, 0.02, 0), TAU * float(k) / 5.0 + 0.3)
		m.box(Vector3(r * 0.5, 0, 0), Vector3(r * 0.85, 0.012, r * 0.34))
		m.pop()
	for k in 3:
		m.at(Vector3(0, 0.035, 0), PI * float(k) / 3.0)
		m.box(Vector3.ZERO, Vector3(r * 2.0, 0.012, 0.015))
		m.pop()
	m.cyl(Vector3(0, 0.02, 0), r * 0.2, 0.03, 10)
	m.pop()
	m.use("rubber", Color(0.07, 0.07, 0.07))
	for k in 5:
		m.box(Vector3(w * 0.36, h * (0.25 + 0.12 * k), d * 0.5 + 0.004), Vector3(w * 0.18, 0.025, 0.01))
