extends RefCounted
## Everything that stands beside the circuit of the Go-Kart car, modelled part by part into a lost_city_meshes kit: tyre stacks, barriers,
## lattice gantries, grandstands, pit garages, floodlight masts, the footbridge, scoring tower, Ferris wheel and airship.
## Props stand on y = 0 and face +Z unless noted. kart_world.gd places them.

const Kit := preload("res://scripts/lost_city_meshes.gd")

const WHITE := Color(0.86, 0.87, 0.88, 0.3)
const GREY := Color(0.46, 0.48, 0.52, 0.45)
const STEEL := Color(0.30, 0.33, 0.39, 0.55)
const DARK := Color(0.085, 0.09, 0.11, 0.3)
const RED := Color(0.78, 0.09, 0.08, 0.35)
const YELLOW := Color(0.98, 0.68, 0.10, 0.4)
const BLUE := Color(0.08, 0.26, 0.55, 0.35)
const TEAL := Color(0.06, 0.48, 0.56, 0.35)
const RUB := Color(0.035, 0.035, 0.04)
const CONC := Color(1.0, 0.98, 0.95, 0.3)
const CYAN := Color(0.15, 0.85, 1.0, 0.0)
const PINK := Color(1.0, 0.16, 0.62, 0.0)
const AMBER := Color(1.0, 0.50, 0.10, 0.0)
const WARM := Color(1.0, 0.80, 0.52, 0.0)
const COOL := Color(0.78, 0.90, 1.0, 0.0)

var m: Kit

func _init(kit: Kit) -> void:
	m = kit

# ---------------------------------------------------------------- small parts

func bolt(p: Vector3, axis: Vector3, r: float = 0.03) -> void:
	var up := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var x := up.cross(axis).normalized()
	m.push(Transform3D(Basis(x, axis, x.cross(axis)), p))
	m.lathe(PackedVector2Array([Vector2(r, 0.0), Vector2(r, r * 0.5), Vector2(r * 0.6, r * 0.8), Vector2(0.0, r * 0.8)]), 6)
	m.pop()

## Square lattice girder from a to b: four tube chords, ring frames and diagonals.
func truss(a: Vector3, b: Vector3, size: float, chord: float = 0.055, brace: float = 0.028) -> void:
	var d := b - a
	var l := d.length()
	d /= l
	var up := Vector3.UP if absf(d.y) < 0.9 else Vector3.BACK
	var x := up.cross(d).normalized()
	var y := d.cross(x)
	var h := size * 0.5
	var cs := [x * h + y * h, -x * h + y * h, -x * h - y * h, x * h - y * h]
	var bays := maxi(int(round(l / (size * 1.15))), 1)
	for c: Vector3 in cs:
		m.tube(PackedVector3Array([a + c, b + c]), chord, chord, 6)
	for k in bays + 1:
		var p := a + d * l * k / bays
		for j in 4:
			m.tube(PackedVector3Array([p + cs[j], p + cs[(j + 1) % 4]]), brace, brace, 4, false)
		if k < bays:
			var q := a + d * l * (k + 1) / bays
			for j in 4:
				var e := (j + k) % 2
				m.tube(PackedVector3Array([p + cs[(j + e) % 4], q + cs[(j + 1 - e) % 4]]), brace, brace, 4, false)

func handrail(pts: PackedVector3Array, h: float = 1.05, step: float = 1.5, r: float = 0.028) -> void:
	for lv: float in [h, h * 0.55]:
		var q := PackedVector3Array()
		for p in pts:
			q.append(p + Vector3(0, lv, 0))
		m.tube(q, r if lv == h else r * 0.7, -1.0, 5)
	for k in pts.size() - 1:
		var n := maxi(int(round(pts[k].distance_to(pts[k + 1]) / step)), 1)
		for j in n + (1 if k == pts.size() - 2 else 0):
			var p := pts[k].lerp(pts[k + 1], float(j) / n)
			m.tube(PackedVector3Array([p, p + Vector3(0, h, 0)]), r * 0.9, -1.0, 5, false)

## Flag on a pole, cloth towards +X.
func flag(h: float, w: float, fh: float, color: Color, checker: bool = false) -> void:
	m.use("chrome", Color(0.7, 0.72, 0.75))
	m.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, h, 0)]), 0.035, 0.022, 6)
	m.cyl(Vector3(0, h, 0), 0.05, 0.06, 8, 0.02)
	m.use("checkflag" if checker else "flag", color)
	var pts := PackedVector3Array()
	for i in 9:
		for j in 4:
			pts.append(Vector3(0.03 + w * i / 8.0, h - 0.08 - fh + fh * j / 3.0, 0))
	m.patch(pts, 8, 3)

# ---------------------------------------------------------------- track edge

## Racing slick lying flat, axis up.
func tyre(p: Vector3, r: float, w: float, stripe: Color = Color(0, 0, 0, 0)) -> void:
	m.at(p, m.rf(0, TAU))
	m.use("rubber", Color(RUB.r * m.rf(0.8, 1.7), RUB.g * m.rf(0.8, 1.6), RUB.b * m.rf(0.8, 1.6)))
	var i := r * 0.56
	m.lathe(PackedVector2Array([Vector2(i, w * 0.18), Vector2(i * 1.08, w * 0.02), Vector2(r * 0.86, 0.0), Vector2(r, w * 0.2), Vector2(r, w * 0.8), Vector2(r * 0.86, w), Vector2(i * 1.08, w * 0.98), Vector2(i, w * 0.82)]), 14)
	if stripe.a > 0.0:
		m.use("plastic", stripe)
		m.lathe(PackedVector2Array([Vector2(r + 0.004, w * 0.25), Vector2(r + 0.008, w * 0.5), Vector2(r + 0.004, w * 0.75)]), 14)
	m.pop()

## Three or four tyres high, strapped together.
func tyre_stack(stripe: Color, count: int = 4) -> void:
	for k in count:
		tyre(Vector3(m.rf(-0.02, 0.02), k * 0.245, m.rf(-0.02, 0.02)), 0.33, 0.24, stripe if k % 2 == 1 else Color(0, 0, 0, 0))
	m.use("plastic", Color(0.8, 0.8, 0.78))
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(s * 0.335, count * 0.1225, 0.0), Vector3(0.012, count * 0.245, 0.04))

## Concrete safety barrier, 3 m, front face towards +Z. stripe paints the top band.
func jersey(stripe: Color) -> void:
	var o := PackedVector2Array([Vector2(-0.31, 0.0), Vector2(0.31, 0.0), Vector2(0.31, 0.09), Vector2(0.2, 0.34), Vector2(0.125, 0.94), Vector2(0.08, 1.0), Vector2(-0.08, 1.0), Vector2(-0.125, 0.94), Vector2(-0.2, 0.34), Vector2(-0.31, 0.09)])
	m.push(Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3(1.485, 0, 0)))
	m.use("concrete", CONC)
	m.prism(o, 0.0, 2.97, 0.02)
	m.pop()
	m.use("panel", stripe)
	for s: float in [1.0, -1.0]:
		var a := Vector3(-1.44 * s, 0.52, 0.185 * s)
		var b := Vector3(1.44 * s, 0.52, 0.185 * s)
		var up := Vector3(0, 0.38, -0.0475 * s)
		m.quad(a, b, b + up, a + up)
	m.use("rubber", RUB)
	for s: float in [-0.9, 0.9]:
		m.box(Vector3(s, 0.06, 0), Vector3(0.5, 0.1, 0.66), 0.01)
	m.use("chrome", Color(0.4, 0.4, 0.42))
	for s: float in [-0.7, 0.7]:
		m.tube(PackedVector3Array([Vector3(s - 0.07, 0.98, 0), Vector3(s - 0.07, 1.07, 0), Vector3(s + 0.07, 1.07, 0), Vector3(s + 0.07, 0.98, 0)]), 0.014, -1.0, 5)

func armco_post() -> void:
	m.use("steel", Color(0.5, 0.52, 0.55, 0.9))
	m.box(Vector3(0, 0.5, -0.12), Vector3(0.015, 1.05, 0.14))
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(0, 0.5, -0.12 + s * 0.07), Vector3(0.1, 1.05, 0.015))
	m.use("chrome", Color(0.5, 0.5, 0.52))
	for y: float in [0.38, 0.8]:
		bolt(Vector3(0, y, 0.035), Vector3(0, 0, 1), 0.035)

## Catch fence post, 4.4 m, bending over the track (+Z).
func fence_post() -> void:
	m.use("steel", Color(0.42, 0.45, 0.50, 0.5))
	m.tube(PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 3.3, 0), Vector3(0, 3.8, 0.12), Vector3(0, 4.15, 0.42), Vector3(0, 4.35, 0.85)]), 0.055, 0.04, 7)
	m.box(Vector3(0, 0.02, 0), Vector3(0.3, 0.04, 0.3), 0.01)
	m.tube(PackedVector3Array([Vector3(0, 0, -1.0), Vector3(0, 2.3, -0.02)]), 0.03, -1.0, 5)

## Glowing marker post.
func pylon(glow: Color) -> void:
	m.use("panel", DARK)
	m.lathe(PackedVector2Array([Vector2(0.17, 0), Vector2(0.17, 0.12), Vector2(0.1, 0.2), Vector2(0.085, 0.4)]), 8)
	m.use("neon", glow)
	m.lathe(PackedVector2Array([Vector2(0.07, 0.4), Vector2(0.07, 1.25)]), 8)
	m.use("panel", DARK)
	m.lathe(PackedVector2Array([Vector2(0.09, 1.25), Vector2(0.1, 1.29), Vector2(0.1, 1.36), Vector2(0.05, 1.42), Vector2(0, 1.42)]), 8)
	for k in 3:
		var a := TAU * k / 3.0
		m.tube(PackedVector3Array([Vector3(cos(a) * 0.09, 0.38, sin(a) * 0.09), Vector3(cos(a) * 0.09, 1.27, sin(a) * 0.09)]), 0.012, -1.0, 4, false)

## Arrow board for the outside of a bend: LED chevrons in a steel frame on two legs, facing +Z, arrows towards +X.
func chevron_board(glow: Color) -> void:
	m.use("steel", STEEL)
	for s: float in [-0.95, 0.95]:
		m.tube(PackedVector3Array([Vector3(s, 0, -0.06), Vector3(s, 2.0, -0.06)]), 0.045, -1.0, 6)
		m.tube(PackedVector3Array([Vector3(s, 0, -0.8), Vector3(s, 1.3, -0.1)]), 0.03, -1.0, 5)
	m.use("panel", DARK)
	m.box(Vector3(0, 1.62, -0.02), Vector3(2.8, 1.28, 0.1), 0.03)
	m.use("led_chev", glow)
	m.quad(Vector3(-1.3, 1.07, 0.035), Vector3(1.3, 1.07, 0.035), Vector3(1.3, 2.17, 0.035), Vector3(-1.3, 2.17, 0.035))
	m.use("neon", glow)
	m.box(Vector3(0, 2.3, -0.02), Vector3(2.8, 0.035, 0.05))

## Distance board before a braking zone: bars = how many stripes are left (3, 2, 1).
func distance_board(bars: int) -> void:
	m.use("steel", STEEL)
	for s: float in [-0.35, 0.35]:
		m.tube(PackedVector3Array([Vector3(s, 0, -0.04), Vector3(s, 1.9, -0.04)]), 0.03, -1.0, 6)
	m.use("panel", WHITE)
	m.box(Vector3(0, 1.45, 0), Vector3(1.0, 1.3, 0.05), 0.012)
	m.use("panel", RED)
	for k in bars:
		m.push(Transform3D(Basis(Vector3.BACK, 0.6), Vector3(0, 1.45 + (k - (bars - 1) * 0.5) * 0.36, 0.03)))
		m.box(Vector3.ZERO, Vector3(0.95, 0.15, 0.012))
		m.pop()

func cone(p: Vector3, s: float = 1.0) -> void:
	m.at(p, m.rf(0, TAU), 0, 0, s)
	m.use("rubber", RUB)
	m.box(Vector3(0, 0.025, 0), Vector3(0.42, 0.05, 0.42), 0.01)
	m.use("plastic", Color(0.95, 0.25, 0.04))
	m.lathe(PackedVector2Array([Vector2(0.16, 0.05), Vector2(0.115, 0.26)]), 12)
	m.lathe(PackedVector2Array([Vector2(0.085, 0.4), Vector2(0.045, 0.6), Vector2(0.03, 0.62), Vector2(0.0, 0.6)]), 12)
	m.use("plastic", Color(0.9, 0.9, 0.9))
	m.lathe(PackedVector2Array([Vector2(0.115, 0.26), Vector2(0.085, 0.4)]), 12)
	m.pop()

# ---------------------------------------------------------------- gantries

## Lattice leg with a bolted foot and concrete base.
func _leg(x: float, z: float, h: float, size: float) -> void:
	m.use("concrete", CONC)
	m.box(Vector3(x, 0.25, z), Vector3(size + 0.9, 0.9, size + 0.9), 0.06)
	m.use("steel", STEEL)
	truss(Vector3(x, 0.7, z), Vector3(x, h, z), size, 0.075, 0.035)
	m.box(Vector3(x, 0.74, z), Vector3(size + 0.35, 0.06, size + 0.35), 0.015)
	for a: float in [-1.0, 1.0]:
		for b: float in [-1.0, 1.0]:
			bolt(Vector3(x + a * (size * 0.5 + 0.1), 0.77, z + b * (size * 0.5 + 0.1)), Vector3.UP, 0.05)

## Start / finish gantry across the track (X), `w` between the legs. The five start lamps and the words are added by the world builder.
func start_gantry(w: float) -> void:
	var x := w * 0.5
	var y := 8.4
	for s: float in [-1.0, 1.0]:
		_leg(s * x, 0.0, y + 1.1, 1.1)
		m.use("neon", CYAN if s < 0 else PINK)
		for e: float in [-0.58, 0.58]:
			m.box(Vector3(s * x + e, 4.3, 0.6), Vector3(0.05, 6.4, 0.05))
		m.use("checkflag", Color.WHITE)
		m.use("panel", BLUE)
		m.box(Vector3(s * x, 3.1, 0.64), Vector3(0.94, 3.6, 0.05), 0.02)
	m.use("steel", STEEL)
	truss(Vector3(-x - 0.5, y, 0), Vector3(x + 0.5, y, 0), 1.15, 0.075, 0.035)
	truss(Vector3(-x - 0.5, y + 1.75, 0), Vector3(x + 0.5, y + 1.75, 0), 0.6, 0.05, 0.028)
	# Sign box: curved dark casing, checker LED bands above and below the words.
	m.use("panel", DARK)
	m.box(Vector3(0, y + 0.35, 0.85), Vector3(w - 1.4, 3.0, 0.36), 0.08)
	m.box(Vector3(0, y + 0.35, -0.85), Vector3(w - 1.4, 3.0, 0.36), 0.08)
	for s: float in [1.0, -1.0]:
		m.push(Transform3D(Basis(Vector3.UP, 0.0 if s > 0 else PI), Vector3.ZERO))
		var q := w * 0.5 - 0.95
		m.use("led_check", Color(0.9, 0.95, 1.0))
		for v: float in [y - 1.02, y + 1.28]:
			m.quad(Vector3(-q, v, 1.04), Vector3(q, v, 1.04), Vector3(q, v + 0.44, 1.04), Vector3(-q, v + 0.44, 1.04))
		m.use("neon", AMBER)
		m.box(Vector3(0, y - 0.46, 1.04), Vector3(w - 1.8, 0.04, 0.03))
		m.box(Vector3(0, y + 1.18, 1.04), Vector3(w - 1.8, 0.04, 0.03))
		m.pop()
	# Work lights and cable runs under the beam.
	for k in 6:
		var px := lerpf(-x + 1.6, x - 1.6, k / 5.0)
		m.use("panel", DARK)
		m.box(Vector3(px, y - 0.75, -0.2), Vector3(0.4, 0.14, 0.5), 0.03)
		m.use("lamp", COOL)
		m.box(Vector3(px, y - 0.83, -0.2), Vector3(0.3, 0.02, 0.4))
	m.cable(Vector3(-x, y - 0.5, -0.5), Vector3(0, y - 0.5, -0.5), 0.35)
	m.cable(Vector3(0, y - 0.5, -0.5), Vector3(x, y - 0.5, -0.5), 0.3)

## Housing for one start lamp pair, hanging below the gantry beam (top at y = 0), lenses towards +Z.
func start_lamp_box() -> void:
	m.use("steel", STEEL)
	m.tube(PackedVector3Array([Vector3(0, 0.7, 0), Vector3(0, 0, 0)]), 0.035, -1.0, 6)
	m.use("panel", DARK)
	m.box(Vector3(0, -0.5, 0), Vector3(0.62, 1.05, 0.26), 0.05)
	for y: float in [-0.25, -0.74]:
		m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, y, 0.12)))
		m.lathe(PackedVector2Array([Vector2(0.19, 0.0), Vector2(0.23, 0.0), Vector2(0.23, 0.16), Vector2(0.19, 0.16), Vector2(0.19, 0.0)]), 14)
		m.pop()

## Plain truss arch over the road with a banner, for the sector gates.
func sector_arch(w: float, glow: Color, band: Color) -> void:
	var x := w * 0.5
	var h := 7.2
	m.use("concrete", CONC)
	for s: float in [-1.0, 1.0]:
		m.box(Vector3(s * x, 0.2, 0), Vector3(1.3, 0.9, 1.5), 0.06)
	m.use("steel", STEEL)
	var n := 16
	var ring := PackedVector3Array()
	for k in n + 1:
		var a := PI * k / n
		var c := cos(a)
		ring.append(Vector3(x * signf(c) * pow(absf(c), 0.42), 0.6 + h * pow(sin(a), 0.5), 0))
	for e: Vector2 in [Vector2(0, 0.32), Vector2(0, -0.32), Vector2(0.55, 0)]:
		var q := PackedVector3Array()
		for k in n + 1:
			var out := (ring[k] - Vector3(0, 2.4, 0)).normalized()
			q.append(ring[k] + out * e.x + Vector3(0, 0, e.y))
		m.tube(q, 0.06, -1.0, 6)
	for k in n:
		var o1 := (ring[k] - Vector3(0, 2.4, 0)).normalized() * 0.55
		var o2 := (ring[k + 1] - Vector3(0, 2.4, 0)).normalized() * 0.55
		for z: float in [0.32, -0.32]:
			m.tube(PackedVector3Array([ring[k] + Vector3(0, 0, z), ring[k + 1] + o2]), 0.026, -1.0, 4, false)
			m.tube(PackedVector3Array([ring[k] + Vector3(0, 0, z), ring[k] + o1]), 0.026, -1.0, 4, false)
		m.tube(PackedVector3Array([ring[k] + Vector3(0, 0, 0.32), ring[k + 1] + Vector3(0, 0, -0.32)]), 0.026, -1.0, 4, false)
	m.use("neon", glow)
	for z: float in [0.4, -0.4]:
		var q := PackedVector3Array()
		for k in n + 1:
			q.append(ring[k] + Vector3(0, -0.02, z))
		m.tube(q, 0.04, -1.0, 5)
	m.use("cloth", band)
	var pts := PackedVector3Array()
	for i in 13:
		var u := i / 12.0
		for j in 4:
			pts.append(Vector3(lerpf(-x * 0.66, x * 0.66, u), h - 0.35 - j * 0.42 - sin(u * PI) * 0.16, 0.42 + 0.07 * sin(u * 17.0 + j)))
	m.patch(pts, 12, 3, Vector2.ONE, true)
	m.use("cloth", WHITE)
	for j: float in [0.0, 1.0]:
		var edge := PackedVector3Array()
		for i in 13:
			var u := i / 12.0
			edge.append(Vector3(lerpf(-x * 0.66, x * 0.66, u), h - 0.35 - j * 1.26 - sin(u * PI) * 0.16, 0.43 + 0.07 * sin(u * 17.0 + j * 3.0)))
		m.tube(edge, 0.03, -1.0, 4)

## Covered footbridge across X, with stair towers at both ends.
func footbridge(w: float) -> void:
	var x := w * 0.5
	var y := 6.6
	m.use("steel", STEEL)
	for z: float in [-1.35, 1.35]:
		var n := int(w / 2.2)
		for k in n:
			var a := lerpf(-x, x, float(k) / n)
			var b := lerpf(-x, x, float(k + 1) / n)
			m.beam(Vector3(a, y, z), Vector3(b, y, z), 0.14, 0.2, 0.02)
			m.beam(Vector3(a, y + 2.5, z), Vector3(b, y + 2.5, z), 0.14, 0.18, 0.02)
			m.beam(Vector3(a, y, z), Vector3(a, y + 2.5, z), 0.1, 0.1, 0.01)
			if k % 2 == 0:
				m.beam(Vector3(a, y + 0.1, z), Vector3(b, y + 2.4, z), 0.08, 0.08)
			else:
				m.beam(Vector3(a, y + 2.4, z), Vector3(b, y + 0.1, z), 0.08, 0.08)
		m.beam(Vector3(x, y, z), Vector3(x, y + 2.5, z), 0.1, 0.1, 0.01)
	m.use("concrete", CONC)
	m.box(Vector3(0, y - 0.02, 0), Vector3(w, 0.16, 2.6), 0.02)
	m.use("sheet", Color(0.20, 0.42, 0.50, 0.3))
	var roof := PackedVector3Array()
	for i in 9:
		for j in 9:
			var a := PI * (0.12 + 0.76 * j / 8.0)
			roof.append(Vector3(lerpf(-x - 0.4, x + 0.4, i / 8.0), y + 2.45 + sin(a) * 0.75, cos(a) * 1.75))
	m.patch(roof, 8, 8, Vector2(3.0, w), true)
	m.patch(roof, 8, 8, Vector2(3.0, w), false)
	m.use("neon", WARM)
	m.box(Vector3(0, y + 2.46, 0), Vector3(w - 1.0, 0.05, 0.09))
	for s: float in [-1.0, 1.0]:
		m.use("neon", PINK if s > 0 else CYAN)
		m.box(Vector3(0, y - 0.16, s * 1.46), Vector3(w, 0.06, 0.04))
		# Stair tower: four posts, two flights, landing, wire sides.
		m.use("concrete", CONC)
		m.box(Vector3(s * (x + 1.6), 0.1, 0), Vector3(3.6, 0.5, 3.6), 0.05)
		m.use("steel", STEEL)
		for a: float in [0.1, 3.0]:
			for z: float in [-1.5, 1.5]:
				m.beam(Vector3(s * (x + a), 0.3, z), Vector3(s * (x + a), y + 2.5, z), 0.16, 0.16, 0.02)
		for f in 2:
			var z := -0.75 if f == 0 else 0.75
			var y0 := 0.35 + f * 3.15
			var xa := s * (x + (0.3 if f == 0 else 2.8))
			var xb := s * (x + (2.8 if f == 0 else 0.3))
			m.use("panel", YELLOW)
			m.beam(Vector3(xa, y0, z - 0.6), Vector3(xb, y0 + 3.15, z - 0.6), 0.06, 0.24)
			m.beam(Vector3(xa, y0, z + 0.6), Vector3(xb, y0 + 3.15, z + 0.6), 0.06, 0.24)
			m.use("steel", GREY)
			for k in 13:
				var t := (k + 0.5) / 13.0
				m.box(Vector3(lerpf(xa, xb, t), y0 + 3.15 * t, z), Vector3(0.26, 0.04, 1.16))
			handrail(PackedVector3Array([Vector3(xa, y0, z - 0.6), Vector3(xb, y0 + 3.15, z - 0.6)]), 1.0, 1.0, 0.022)

# ---------------------------------------------------------------- floodlights and towers

## Lattice mast with a tilted bank of lamps facing +Z. Returns the lamp position.
func floodlight(h: float = 17.0) -> Vector3:
	m.use("concrete", CONC)
	m.box(Vector3(0, 0.2, 0), Vector3(1.9, 0.9, 1.9), 0.08)
	m.use("steel", STEEL)
	truss(Vector3(0, 0.6, 0), Vector3(0, h, 0), 0.85, 0.06, 0.03)
	for k in int(h / 0.45):
		m.tube(PackedVector3Array([Vector3(-0.18, 0.8 + k * 0.45, -0.46), Vector3(0.18, 0.8 + k * 0.45, -0.46)]), 0.014, -1.0, 4, false)
	m.box(Vector3(0, h, 0), Vector3(3.0, 0.07, 1.5), 0.02)
	handrail(PackedVector3Array([Vector3(1.45, h, 0.7), Vector3(1.45, h, -0.7), Vector3(-1.45, h, -0.7), Vector3(-1.45, h, 0.7)]), 0.95, 1.0, 0.02)
	m.at(Vector3(0, h + 1.5, 0.5), 0.0, 0.62)
	m.use("steel", STEEL)
	for y: float in [-1.05, -0.35, 0.35, 1.05]:
		m.beam(Vector3(-2.2, y, -0.1), Vector3(2.2, y, -0.1), 0.07, 0.07)
	for x: float in [-1.5, 1.5]:
		m.beam(Vector3(x, -1.3, -0.16), Vector3(x, 1.3, -0.16), 0.09, 0.09)
	for i in 5:
		for j in 3:
			m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-1.8 + i * 0.9, -0.72 + j * 0.72, 0.0)))
			m.use("panel", DARK)
			m.lathe(PackedVector2Array([Vector2(0.0, -0.22), Vector2(0.12, -0.2), Vector2(0.3, 0.06), Vector2(0.33, 0.1), Vector2(0.33, 0.16), Vector2(0.29, 0.16), Vector2(0.27, 0.1)]), 10)
			m.use("lamp", COOL)
			m.lathe(PackedVector2Array([Vector2(0.28, 0.09), Vector2(0.18, 0.13), Vector2(0.0, 0.14)]), 10)
			m.pop()
	m.pop()
	return Vector3(0, h + 1.5, 0.6)

## Scoring tower in the infield: four LED faces, rows for nine racers. The numbers are Label3Ds added by the world builder.
func scoring_tower(h: float) -> void:
	m.use("concrete", CONC)
	m.box(Vector3(0, 0.5, 0), Vector3(4.6, 1.2, 4.6), 0.12)
	m.use("steel", STEEL)
	truss(Vector3(0, 1.0, 0), Vector3(0, h + 1.2, 0), 1.7, 0.1, 0.045)
	m.use("panel", DARK)
	var y0 := h - 11.2
	m.box(Vector3(0, (y0 + h) * 0.5, 0), Vector3(2.9, h - y0, 2.9), 0.1)
	m.use("panel", RED)
	m.box(Vector3(0, h + 0.75, 0), Vector3(3.3, 1.5, 3.3), 0.14)
	m.use("neon", CYAN)
	for y: float in [y0 - 0.02, h]:
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(0, y, s * 1.5), Vector3(3.0, 0.06, 0.06))
			m.box(Vector3(s * 1.5, y, 0), Vector3(0.06, 0.06, 3.0))
	m.use("steel", GREY)
	m.lathe(PackedVector2Array([Vector2(0.05, h + 1.5), Vector2(0.05, h + 4.4), Vector2(0, h + 4.4)]), 6)
	m.use("lamp", Color(1.0, 0.1, 0.06, 0.0))
	m.lathe(PackedVector2Array([Vector2(0, h + 4.4), Vector2(0.14, h + 4.48), Vector2(0.14, h + 4.62), Vector2(0, h + 4.72)]), 8)

# ---------------------------------------------------------------- grandstand

const ROWS := 10
const ROW_D := 0.92
const ROW_H := 0.46
const STAND_Y := 1.9

## Covered grandstand, `len` wide along X, seats looking towards +Z (front edge at z = 0). Returns the seat spots (local transforms).
func grandstand(len: float, cloth: Color, glow: Color) -> Array[Transform3D]:
	var seats: Array[Transform3D] = []
	var hx := len * 0.5
	var depth := ROWS * ROW_D
	# Front wall with coloured panels and a lit lip.
	m.use("concrete", CONC)
	m.box(Vector3(0, STAND_Y * 0.5, -0.14), Vector3(len, STAND_Y, 0.28), 0.03)
	var np := int(len / 3.0)
	for k in np:
		m.use("panel", [cloth, WHITE, BLUE, WHITE][k % 4])
		m.box(Vector3(-hx + (k + 0.5) * len / np, STAND_Y * 0.52, 0.03), Vector3(len / np - 0.12, STAND_Y * 0.62, 0.05), 0.015)
	m.use("neon", glow)
	m.box(Vector3(0, STAND_Y - 0.06, 0.05), Vector3(len, 0.05, 0.05))
	# Steps.
	m.use("concrete", CONC)
	for r in ROWS:
		var y := STAND_Y + r * ROW_H
		var z := -0.28 - r * ROW_D
		m.box_mm(Vector3(-hx, y - ROW_H - 0.12, z - ROW_D), Vector3(hx, y, z), 0.02)
	m.use("steel", STEEL)
	# Underside: raking beams and posts.
	var nb := int(round(len / 6.0))
	for k in nb + 1:
		var x := lerpf(-hx + 0.2, hx - 0.2, float(k) / nb)
		m.beam(Vector3(x, STAND_Y - 0.5, -0.3), Vector3(x, STAND_Y + (ROWS - 1) * ROW_H - 0.4, -0.28 - depth), 0.22, 0.4, 0.02)
		for f: float in [0.35, 0.7, 1.0]:
			m.beam(Vector3(x, 0, -0.28 - depth * f), Vector3(x, STAND_Y + (ROWS - 1) * ROW_H * f - 0.4, -0.28 - depth * f), 0.2, 0.2, 0.02)
		m.beam(Vector3(x, 0.2, -0.28 - depth), Vector3(x, STAND_Y + ROWS * ROW_H * 0.6, -0.28 - depth * 0.7), 0.1, 0.1)
	# Aisles with yellow nosings and the seats between them.
	var aisles := maxi(int(round(len / 12.0)), 1)
	var block := len / aisles
	for a in aisles:
		var cx := -hx + (a + 0.5) * block
		for r in ROWS:
			var y := STAND_Y + r * ROW_H
			var z := -0.28 - r * ROW_D
			m.use("panel", YELLOW)
			m.box(Vector3(cx, y + 0.012, z - 0.05), Vector3(1.0, 0.03, 0.1))
			m.use("concrete", CONC)
			m.box(Vector3(cx, y + ROW_H * 0.25, z - ROW_D + 0.15), Vector3(1.0, ROW_H * 0.5, 0.3), 0.01)
			var nseat := int((block * 0.5 - 0.65) / 0.56)
			for s: float in [-1.0, 1.0]:
				for q in nseat:
					seats.append(Transform3D(Basis(), Vector3(cx + s * (0.85 + q * 0.56), y, z - 0.52)))
	# Rear wall and side rails.
	m.use("sheet", Color(0.36, 0.42, 0.52, 0.3))
	var top := STAND_Y + (ROWS - 1) * ROW_H
	m.at(Vector3(0, top + 1.45, -0.36 - depth))
	m.sheet(len, 3.0, Color(0.32, 0.38, 0.48, 0.3), 0.0, false)
	m.pop()
	m.push(Transform3D(Basis(Vector3.UP, PI), Vector3(0, (top + 2.9) * 0.5, -0.42 - depth)))
	m.sheet(len, top + 2.9, Color(0.24, 0.30, 0.42, 0.4), 0.0, false)
	m.pop()
	m.use("steel", GREY)
	handrail(PackedVector3Array([Vector3(-hx, STAND_Y, -0.1), Vector3(hx, STAND_Y, -0.1)]), 0.95, 1.6)
	for s: float in [-1.0, 1.0]:
		handrail(PackedVector3Array([Vector3(s * hx, STAND_Y, -0.2), Vector3(s * hx, top, -0.28 - depth)]), 1.05, 1.1)
	# Cantilever roof: lattice ribs, corrugated skin, fascia with lights.
	var ry := top + 3.6
	m.use("steel", WHITE)
	for k in nb + 1:
		var x := lerpf(-hx + 0.2, hx - 0.2, float(k) / nb)
		truss(Vector3(x, 0.0, -0.75 - depth), Vector3(x, ry + 0.1, -0.75 - depth), 0.5, 0.06, 0.03)
		truss(Vector3(x, ry, -1.0 - depth), Vector3(x, ry + 1.3, 0.8), 0.5, 0.055, 0.028)
		m.tube(PackedVector3Array([Vector3(x, ry - 2.4, -0.7 - depth), Vector3(x, ry + 0.45, -depth * 0.55)]), 0.06, -1.0, 6)
	for f in 5:
		var t := f / 4.0
		m.beam(Vector3(-hx - 0.3, lerpf(ry, ry + 1.3, t) + 0.32, lerpf(-1.0 - depth, 0.8, t)), Vector3(hx + 0.3, lerpf(ry, ry + 1.3, t) + 0.32, lerpf(-1.0 - depth, 0.8, t)), 0.12, 0.12)
	var l2 := depth + 2.4
	for side: float in [1.0, -1.0]:
		m.push(Transform3D(Basis(Vector3.RIGHT, (-PI * 0.5 + atan2(1.3, depth + 1.8)) * side), Vector3(0, ry + 1.05, -0.1 - depth * 0.5)))
		if side < 0.0:
			m.push(Transform3D(Basis(Vector3.RIGHT, 2.0 * atan2(1.3, depth + 1.8)), Vector3(0, 0, 0.0)))
		m.sheet(len + 0.8, l2, Color(0.62, 0.66, 0.74, 0.25), 0.0, false)
		if side < 0.0:
			m.pop()
		m.pop()
	m.use("panel", cloth)
	m.box(Vector3(0, ry + 1.72, 1.05), Vector3(len + 0.9, 0.85, 0.16), 0.04)
	m.use("neon", glow)
	m.box(Vector3(0, ry + 1.24, 1.08), Vector3(len + 0.9, 0.05, 0.1))
	for k in nb:
		var x := lerpf(-hx, hx, (k + 0.5) / nb)
		m.use("panel", DARK)
		m.box(Vector3(x, ry + 0.82, -1.2), Vector3(1.5, 0.12, 0.36), 0.03)
		m.use("lamp", WARM)
		m.box(Vector3(x, ry + 0.75, -1.2), Vector3(1.35, 0.02, 0.24))
	return seats

func seat() -> void:
	m.use("plastic", Color(0.10, 0.20, 0.42))
	m.box(Vector3(0, 0.42, 0.02), Vector3(0.46, 0.05, 0.42), 0.02)
	m.at(Vector3(0, 0.66, -0.2), 0, -0.18)
	m.box(Vector3.ZERO, Vector3(0.46, 0.46, 0.05), 0.02)
	m.pop()
	m.use("plastic", Color(0.05, 0.05, 0.06))
	m.box(Vector3(0, 0.2, -0.06), Vector3(0.08, 0.42, 0.1))

## One spectator. pose 0 sitting, 1 standing with arms up, 2 standing. Colours are part codes for crowd.gdshader.
func person(pose: int) -> void:
	var sit := pose == 0
	var y := 0.44 if sit else 0.86
	m.use("crowd", Color(0.75, 0, 1.0))
	for s: float in [-1.0, 1.0]:
		if sit:
			m.tube(PackedVector3Array([Vector3(s * 0.1, y + 0.06, -0.02), Vector3(s * 0.12, y + 0.08, 0.38), Vector3(s * 0.12, 0.06, 0.42)]), 0.085, 0.06, 6)
		else:
			m.tube(PackedVector3Array([Vector3(s * 0.09, y + 0.04, 0), Vector3(s * 0.11, 0.45, 0.03), Vector3(s * 0.12, 0.05, 0.0)]), 0.09, 0.06, 6)
		m.col = Color(0.25, 0, 0.5)
		m.box(Vector3(s * 0.12, 0.045, 0.06 + (0.42 if sit else 0.0)), Vector3(0.1, 0.09, 0.24), 0.02)
		m.col = Color(0.75, 0, 1.0)
	m.use("crowd", Color(0.5, 0, 1.0))
	m.push(Transform3D(Basis().scaled(Vector3(1.0, 1.0, 0.66)), Vector3(0, y, 0)))
	m.lathe(PackedVector2Array([Vector2(0.17, 0.0), Vector2(0.18, 0.1), Vector2(0.2, 0.32), Vector2(0.21, 0.44), Vector2(0.15, 0.53), Vector2(0.06, 0.57)]), 8, true)
	m.pop()
	for s: float in [-1.0, 1.0]:
		var sh := Vector3(s * 0.2, y + 0.46, 0)
		m.col = Color(0.5, 1.0 if pose == 1 else 0.0, 0.92)
		if pose == 1:
			m.tube(PackedVector3Array([sh, sh + Vector3(s * 0.12, 0.24, 0.05)]), 0.055, 0.045, 5)
			m.col = Color(0.0, 1.0, 1.0)
			m.tube(PackedVector3Array([sh + Vector3(s * 0.12, 0.24, 0.05), sh + Vector3(s * 0.1, 0.55, 0.06)]), 0.042, 0.035, 5)
			m.box(sh + Vector3(s * 0.1, 0.6, 0.06), Vector3(0.07, 0.1, 0.05), 0.015)
		else:
			var el := sh + Vector3(s * 0.05, -0.26, 0.06)
			m.tube(PackedVector3Array([sh, el]), 0.055, 0.045, 5)
			m.col = Color(0.0, 0.0, 1.0)
			m.tube(PackedVector3Array([el, el + Vector3(-s * 0.08, 0.02 if sit else 0.08, 0.24)]), 0.04, 0.033, 5)
	m.use("crowd", Color(0.0, 0, 1.0))
	var hy := y + 0.7
	m.tube(PackedVector3Array([Vector3(0, y + 0.52, 0), Vector3(0, hy, 0.01)]), 0.05, 0.05, 6, false)
	m.at(Vector3(0, hy, 0.01))
	m.lathe(PackedVector2Array([Vector2(0.0, -0.13), Vector2(0.075, -0.1), Vector2(0.11, 0.0), Vector2(0.1, 0.08), Vector2(0.05, 0.13), Vector2(0.0, 0.14)]), 8, true)
	m.col = Color(0.25, 0, 1.0)
	m.at(Vector3(0, 0.015, -0.012), 0, -0.2)
	m.lathe(PackedVector2Array([Vector2(0.122, 0.0), Vector2(0.115, 0.08), Vector2(0.06, 0.145), Vector2(0.0, 0.155)]), 8, true)
	m.box(Vector3(0, 0.02, 0.14), Vector3(0.16, 0.015, 0.12))
	m.pop()
	m.pop()

# ---------------------------------------------------------------- pits

const BAY := 6.4
const PIT_D := 8.4

## Pit building, garages open towards +Z (front at z = 0), centred on X. Returns bay centres (local).
func pit_building(bays: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var hx := bays * BAY * 0.5
	var fh := 4.3
	# Shell.
	m.use("concrete", CONC)
	m.box_mm(Vector3(-hx - 0.4, 0, -PIT_D - 0.35), Vector3(hx + 0.4, fh + 3.6, -PIT_D), 0.03)
	for k in bays + 1:
		var x := -hx + k * BAY
		m.box_mm(Vector3(x - 0.2, 0, -PIT_D), Vector3(x + 0.2, fh, -0.3), 0.0)
		m.use("panel", [RED, WHITE][k % 2])
		m.box(Vector3(x, fh * 0.5, 0.0), Vector3(0.62, fh, 0.66), 0.05)
		m.use("neon", CYAN if k % 2 == 0 else PINK)
		m.box(Vector3(x, 2.2, 0.345), Vector3(0.07, 3.1, 0.03))
		m.use("concrete", CONC)
	m.box_mm(Vector3(-hx - 0.4, fh, -PIT_D), Vector3(hx + 0.4, fh + 0.45, 1.5), 0.04)
	# Fascia over the doors.
	m.use("panel", DARK)
	m.box(Vector3(0, fh + 0.25, 1.56), Vector3(hx * 2.0 + 0.9, 0.75, 0.14), 0.04)
	m.use("neon", AMBER)
	m.box(Vector3(0, fh - 0.08, 1.58), Vector3(hx * 2.0 + 0.8, 0.05, 0.05))
	# Garages.
	for k in bays:
		var cx := -hx + (k + 0.5) * BAY
		out.append(Vector3(cx, 0, -3.6))
		m.at(Vector3(cx, 0, 0))
		_garage(k, fh)
		m.pop()
	# Lounge above: slanted glass, mullions, balcony rail, flat roof with plant.
	var y := fh + 0.45
	for k in bays * 2:
		var xa := -hx + k * BAY * 0.5
		var xb := xa + BAY * 0.5
		var lit := m.chance(0.7)
		m.use("neon" if lit else "glass", Color(0.16, 0.10, 0.05, 0.0) if lit else Color(0.03, 0.05, 0.07))
		m.quad(Vector3(xa, y, -1.2), Vector3(xb, y, -1.2), Vector3(xb, y + 2.7, -0.7), Vector3(xa, y + 2.7, -0.7))
		m.use("steel", WHITE)
		m.beam(Vector3(xa, y, -1.17), Vector3(xa, y + 2.75, -0.66), 0.1, 0.12)
		m.use("panel", DARK)
		if lit: # people at the glass
			for j in m.rng.randi_range(0, 2):
				var px := m.rf(xa + 0.4, xb - 0.4)
				m.box(Vector3(px, y + 0.65, -1.12), Vector3(0.36, 1.1, 0.05), 0.02)
				m.box(Vector3(px, y + 1.36, -0.98), Vector3(0.2, 0.24, 0.05), 0.02)
	m.use("steel", WHITE)
	m.beam(Vector3(hx, y, -1.17), Vector3(hx, y + 2.75, -0.66), 0.1, 0.12)
	m.beam(Vector3(-hx, y + 1.25, -0.95), Vector3(hx, y + 1.25, -0.95), 0.07, 0.07)
	m.use("concrete", CONC)
	m.box_mm(Vector3(-hx - 0.6, y + 2.7, -PIT_D - 0.3), Vector3(hx + 0.6, y + 3.1, 0.5), 0.05)
	for s: float in [-1.0, 1.0]:
		m.box_mm(Vector3(s * hx - 0.2, y, -PIT_D), Vector3(s * hx + 0.2, y + 2.7, -0.95), 0.02)
	m.use("chrome", Color(0.6, 0.62, 0.66))
	handrail(PackedVector3Array([Vector3(-hx, y, 1.4), Vector3(hx, y, 1.4)]), 1.05, 1.6, 0.03)
	m.use("glass", Color(0.10, 0.22, 0.28))
	var yr := y + 3.1
	for k in bays:
		var cx := -hx + (k + 0.5) * BAY
		if k % 2 == 0:
			m.use("panel", GREY)
			m.box(Vector3(cx, yr + 0.5, -5.2), Vector3(2.0, 1.0, 1.5), 0.05)
			for j in 5:
				m.use("rubber", RUB)
				m.box(Vector3(cx - 0.8 + j * 0.4, yr + 0.5, -4.44), Vector3(0.3, 0.7, 0.03))
			m.use("steel", GREY)
			m.tube(PackedVector3Array([Vector3(cx + 1.0, yr + 0.6, -5.2), Vector3(cx + 1.7, yr + 0.6, -5.2), Vector3(cx + 1.9, yr + 0.3, -5.2), Vector3(cx + 1.9, yr, -5.2)]), 0.12, -1.0, 8)
		else:
			m.use("steel", GREY)
			m.tube(PackedVector3Array([Vector3(cx, yr, -6.0), Vector3(cx, yr + 2.6, -6.0)]), 0.05, 0.02, 6)
			m.push(Transform3D(Basis(Vector3.RIGHT, 1.0), Vector3(cx, yr + 1.0, -5.8)))
			m.use("panel", WHITE)
			m.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.35, 0.05), Vector2(0.62, 0.2), Vector2(0.6, 0.23), Vector2(0.33, 0.09), Vector2(0.0, 0.05)]), 14, true)
			m.pop()
	return out

func _garage(idx: int, fh: float) -> void:
	var hw := BAY * 0.5 - 0.32
	# Checked floor.
	var n := 8
	for i in n:
		for j in 9:
			m.use("panel", Color(0.62, 0.63, 0.66, 0.2) if (i + j) % 2 == 0 else Color(0.07, 0.075, 0.09, 0.2))
			var a := Vector3(-hw + 2.0 * hw * i / n, 0.015, -PIT_D + (j + 1) * (PIT_D - 0.2) / 9.0)
			var sx := 2.0 * hw / n
			var sz := (PIT_D - 0.2) / 9.0
			m.quad(a, a + Vector3(sx, 0, 0), a + Vector3(sx, 0, -sz), a + Vector3(0, 0, -sz))
	# Painted walls and ceiling.
	var team: Color = [RED, YELLOW, Color(0.36, 0.14, 0.62, 0.3), Color(0.06, 0.52, 0.32, 0.3), Color(0.72, 0.20, 0.50, 0.3), GREY, Color(0.85, 0.36, 0.05, 0.3)][idx % 7]
	m.use("panel", WHITE)
	m.quad(Vector3(-hw, 0, -PIT_D + 0.01), Vector3(hw, 0, -PIT_D + 0.01), Vector3(hw, fh, -PIT_D + 0.01), Vector3(-hw, fh, -PIT_D + 0.01))
	m.use("panel", team)
	m.quad(Vector3(-hw, 1.5, -PIT_D + 0.02), Vector3(hw, 1.5, -PIT_D + 0.02), Vector3(hw, 2.1, -PIT_D + 0.02), Vector3(-hw, 2.1, -PIT_D + 0.02))
	for s: float in [-1.0, 1.0]:
		for band: Array in [[0.0, 1.5, WHITE], [1.5, 2.1, team], [2.1, fh, WHITE]]:
			m.use("panel", band[2])
			var w := s * (hw + 0.1)
			var za := -0.35 if s < 0.0 else -PIT_D
			var zb := -PIT_D if s < 0.0 else -0.35
			m.quad(Vector3(w, band[0], za), Vector3(w, band[0], zb), Vector3(w, band[1], zb), Vector3(w, band[1], za))
	# Tube lights.
	for z: float in [-2.2, -5.4]:
		m.use("panel", WHITE)
		m.box(Vector3(0, fh - 0.12, z), Vector3(3.4, 0.1, 0.24), 0.02)
		m.use("lamp", COOL)
		m.box(Vector3(0, fh - 0.18, z), Vector3(3.2, 0.03, 0.12))
	# Roller door, rolled up with its last slats hanging.
	m.use("steel", GREY)
	m.push(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(hw, fh - 0.28, -0.5)))
	m.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.26, 0.0), Vector2(0.26, hw * 2.0), Vector2(0.0, hw * 2.0)]), 12)
	m.pop()
	for k in m.rng.randi_range(2, 6):
		m.box(Vector3(0, fh - 0.5 - k * 0.13, -0.28), Vector3(hw * 2.0, 0.12, 0.04), 0.015)
	# Tool chest, bench with vice and lamps, pegboard.
	m.at(Vector3(-hw + 0.45, 0, -PIT_D + 1.6), PI * 0.5)
	m.use("gloss", Color(team.r, team.g, team.b, 0.7))
	m.box(Vector3(0, 0.56, 0), Vector3(1.5, 0.86, 0.6), 0.03)
	m.use("chrome", Color(0.65, 0.66, 0.7))
	for r in 4:
		m.box(Vector3(0, 0.26 + r * 0.2, 0.305), Vector3(1.36, 0.02, 0.02))
		m.box(Vector3(0, 0.34 + r * 0.2, 0.315), Vector3(0.5, 0.02, 0.03))
	m.use("rubber", RUB)
	m.box(Vector3(0, 1.0, 0), Vector3(1.5, 0.03, 0.6))
	for s: float in [-0.6, 0.6]:
		m.push(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(s + 0.04, 0.07, 0.2)))
		m.cyl(Vector3.ZERO, 0.07, 0.08, 10)
		m.pop()
	m.pop()
	m.use("panel", Color(0.5, 0.36, 0.22, 0.2))
	m.box(Vector3(1.0, 0.92, -PIT_D + 0.45), Vector3(3.2, 0.08, 0.8), 0.015)
	m.use("steel", STEEL)
	for x: float in [-0.5, 2.5]:
		for z: float in [0.12, 0.76]:
			m.beam(Vector3(x, 0, -PIT_D + z), Vector3(x, 0.9, -PIT_D + z), 0.06, 0.06)
	m.use("panel", DARK)
	m.box(Vector3(1.0, 2.7, -PIT_D + 0.06), Vector3(3.0, 1.0, 0.04), 0.01)
	for k in 12:
		m.use("chrome", Color(0.7, 0.7, 0.74))
		var x := -0.35 + k * 0.245
		var l := m.rf(0.25, 0.6)
		m.box(Vector3(x, 3.1 - l * 0.5, -PIT_D + 0.1), Vector3(0.04, l, 0.03), 0.008)
		m.box(Vector3(x, 3.1, -PIT_D + 0.1), Vector3(0.1, 0.09, 0.03), 0.01)
	for k in 3:
		m.use("gloss", [RED, YELLOW, BLUE][k])
		m.cyl(Vector3(0.1 + k * 0.5, 0.96, -PIT_D + 0.3), 0.09, 0.3, 10, 0.07, 0.02)
	# Tyre rack and loose stacks.
	m.use("steel", STEEL)
	for x: float in [hw - 2.0, hw - 0.1]:
		for z: float in [-5.6, -5.0]:
			m.beam(Vector3(x, 0, z), Vector3(x, 2.3, z), 0.05, 0.05)
	for y: float in [0.5, 1.35]:
		for z: float in [-5.6, -5.0]:
			m.beam(Vector3(hw - 2.0, y, z), Vector3(hw - 0.1, y, z), 0.05, 0.05)
		for k in 5:
			m.push(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(hw - 1.62 + k * 0.34, y + 0.36, -5.3)))
			tyre(Vector3.ZERO, 0.33, 0.26, team if k % 2 == 0 else Color(0, 0, 0, 0))
			m.pop()
	for k in 3:
		tyre(Vector3(-hw + 0.5, k * 0.24, -1.2), 0.34, 0.24, team if k == 2 else Color(0, 0, 0, 0))
	# Fuel drum and air bottle.
	m.use("gloss", Color(0.75, 0.10, 0.08, 0.5))
	m.at(Vector3(hw - 0.45, 0, -1.4))
	m.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.28, 0.0), Vector2(0.29, 0.28), Vector2(0.31, 0.3), Vector2(0.29, 0.32), Vector2(0.29, 0.56), Vector2(0.31, 0.58), Vector2(0.29, 0.6), Vector2(0.28, 0.86), Vector2(0.0, 0.86)]), 14)
	m.pop()
	# Hoses on the ceiling.
	m.cable(Vector3(-1.6, fh - 0.2, -3.0), Vector3(1.8, fh - 0.2, -4.4), 0.8, 0.03, 12, Color(0.6, 0.35, 0.02))

## Timing stand on the pit wall: desk with screens under a canopy, facing +Z.
func timing_stand(team: Color) -> void:
	m.use("steel", STEEL)
	for x: float in [-1.5, 1.5]:
		m.beam(Vector3(x, 0, -0.9), Vector3(x, 2.9, -0.9), 0.08, 0.08)
		m.beam(Vector3(x, 0, 0.2), Vector3(x, 2.7, 0.2), 0.08, 0.08)
		m.beam(Vector3(x, 2.75, -1.1), Vector3(x, 2.6, 0.7), 0.07, 0.1)
	m.box(Vector3(0, 0.55, -0.35), Vector3(3.2, 0.06, 1.2), 0.01)
	m.use("cloth", team)
	m.quad(Vector3(-1.7, 2.62, 0.75), Vector3(1.7, 2.62, 0.75), Vector3(1.7, 2.88, -1.15), Vector3(-1.7, 2.88, -1.15))
	for k in 9:
		var x := -1.7 + k * 0.378
		m.tri(Vector3(x, 2.62, 0.75), Vector3(x + 0.19, 2.36, 0.77), Vector3(x + 0.378, 2.62, 0.75))
	m.use("panel", DARK)
	m.box(Vector3(0, 1.3, 0.0), Vector3(3.0, 0.07, 0.55), 0.02)
	for k in 4:
		m.box(Vector3(-1.1 + k * 0.74, 1.68, 0.12), Vector3(0.66, 0.44, 0.06), 0.02)
		m.use("neon", [CYAN, AMBER, Color(0.2, 1.0, 0.5, 0.0), PINK][k] * Color(0.5, 0.5, 0.5))
		m.quad(Vector3(-0.81 + k * 0.74, 1.49, 0.085), Vector3(-1.39 + k * 0.74, 1.49, 0.085), Vector3(-1.39 + k * 0.74, 1.87, 0.085), Vector3(-0.81 + k * 0.74, 1.87, 0.085))
		m.use("panel", DARK)
	for k in 3:
		m.use("rubber", RUB)
		m.at(Vector3(-1.0 + k * 1.0, 0.58, -0.5))
		m.cyl(Vector3.ZERO, 0.03, 0.5, 6)
		m.cyl(Vector3(0, 0.5, 0), 0.2, 0.07, 10, 0.18, 0.02)
		m.pop()

## Team transporter with trailer, side towards +Z.
func transporter(paint: Color) -> void:
	m.use("gloss", Color(paint.r, paint.g, paint.b, 0.75))
	m.box(Vector3(-1.2, 2.35, 0), Vector3(10.4, 2.7, 2.5), 0.1)
	m.use("gloss", Color(0.86, 0.87, 0.9, 0.7))
	m.push(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	for s: float in [1.0, -1.0]:
		var o := PackedVector2Array([Vector2(-6.2, 1.2), Vector2(-1.8, 1.2), Vector2(1.4, 3.5), Vector2(-3.0, 3.5)])
		m.push(Transform3D(Basis(Vector3.UP, 0.0 if s > 0 else PI), Vector3.ZERO))
		m.prism(o, 1.25, 1.262)
		m.pop()
	m.pop()
	m.use("rubber", RUB)
	m.box(Vector3(-0.2, 0.85, 0), Vector3(12.0, 0.3, 1.0), 0.02)
	# Cab.
	m.use("gloss", Color(paint.r, paint.g, paint.b, 0.8))
	m.push(Transform3D(Basis.IDENTITY, Vector3(0, 0, 0)))
	var cab := PackedVector2Array([Vector2(4.5, 0.7), Vector2(6.9, 0.7), Vector2(7.0, 1.6), Vector2(6.75, 2.9), Vector2(6.2, 3.35), Vector2(4.5, 3.6)])
	m.prism(cab, 0.0, 1.2, 0.1)
	m.push(Transform3D(Basis(Vector3.RIGHT, Vector3.UP, Vector3.FORWARD), Vector3.ZERO))
	m.prism(cab, 0.0, 1.2, 0.1)
	m.pop()
	m.pop()
	m.use("glass", Color(0.03, 0.05, 0.07))
	m.quad(Vector3(7.0, 1.75, 1.05), Vector3(7.0, 1.75, -1.05), Vector3(6.8, 2.8, -1.0), Vector3(6.8, 2.8, 1.0))
	for s: float in [-1.0, 1.0]:
		m.quad(Vector3(5.3, 1.8, s * 1.21), Vector3(6.75, 1.8, s * 1.21), Vector3(6.6, 2.75, s * 1.21), Vector3(5.3, 2.75, s * 1.21))
		m.use("lamp", WARM)
		m.box(Vector3(7.0, 1.0, s * 0.85), Vector3(0.06, 0.16, 0.34), 0.02)
		m.use("glass", Color(0.03, 0.05, 0.07))
	for x: float in [5.8, 3.4, -4.4, -5.4]:
		for s: float in [-1.0, 1.0]:
			m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, 0.5, s * 1.0 - 0.18)))
			tyre(Vector3.ZERO, 0.5, 0.36)
			m.use("chrome", Color(0.6, 0.6, 0.63))
			m.cyl(Vector3(0, 0.1, 0), 0.29, 0.16, 12, 0.26, 0.03)
			m.pop()

## Round paddock umbrella / tent: pointed canopy on legs.
func marquee(size: float, a: Color, b: Color) -> void:
	var h := size * 0.5
	m.use("chrome", Color(0.65, 0.66, 0.7))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			m.tube(PackedVector3Array([Vector3(x * h, 0, z * h), Vector3(x * h, 2.4, z * h)]), 0.04, -1.0, 6)
	for side in 4:
		m.push(Transform3D(Basis(Vector3.UP, PI * 0.5 * side), Vector3.ZERO))
		var strips := 6
		for k in strips:
			m.use("cloth", a if (k + side * strips) % 2 == 0 else b)
			var u0 := lerpf(-h, h, float(k) / strips)
			var u1 := lerpf(-h, h, float(k + 1) / strips)
			var pts := PackedVector3Array()
			for i in 5:
				var t := i / 4.0
				var yy := 2.4 + 1.7 * t * t + 0.35 * t
				for u: float in [u0, u1]:
					pts.append(Vector3(u * (1.0 - t), yy, h * (1.0 - t)))
			m.patch(pts, 4, 1, Vector2.ONE, true)
			m.quad(Vector3(u0, 2.12, h + 0.01), Vector3(u1, 2.12, h + 0.01), Vector3(u1, 2.4, h + 0.01), Vector3(u0, 2.4, h + 0.01))
		m.pop()
	m.use("chrome", Color(0.7, 0.7, 0.74))
	m.tube(PackedVector3Array([Vector3(0, 4.3, 0), Vector3(0, 5.1, 0)]), 0.03, -1.0, 5)

## Winners' steps, 1 in the middle, facing +Z.
func podium() -> void:
	for k in 3:
		var x: float = [0.0, -1.7, 1.7][k]
		var h: float = [1.0, 0.7, 0.45][k]
		m.use("panel", WHITE)
		m.box(Vector3(x, h * 0.5, 0), Vector3(1.66, h, 1.4), 0.04)
		m.use("panel", [YELLOW, Color(0.66, 0.70, 0.76, 0.2), Color(0.66, 0.36, 0.16, 0.2)][k])
		m.box(Vector3(x, h * 0.5, 0.71), Vector3(1.4, h - 0.16, 0.03), 0.01)
		m.use("neon", [AMBER, COOL, PINK][k])
		m.box(Vector3(x, h + 0.005, 0.69), Vector3(1.6, 0.03, 0.04))
	m.use("panel", DARK)
	m.box(Vector3(0, 1.9, -1.2), Vector3(6.2, 3.8, 0.12), 0.04)
	m.use("steel", STEEL)
	truss(Vector3(-3.2, 0, -1.3), Vector3(-3.2, 4.2, -1.3), 0.3, 0.035, 0.018)
	truss(Vector3(3.2, 0, -1.3), Vector3(3.2, 4.2, -1.3), 0.3, 0.035, 0.018)
	truss(Vector3(-3.4, 4.2, -1.3), Vector3(3.4, 4.2, -1.3), 0.3, 0.035, 0.018)

## Gate around the EXIT portal: twin lattice arch with neon, 4.6 m opening, facing +Z.
func exit_gate() -> void:
	for s: float in [-1.0, 1.0]:
		_leg(s * 2.75, 0, 4.9, 0.62)
		m.use("neon", CYAN)
		m.box(Vector3(s * 2.36, 2.5, 0.28), Vector3(0.06, 4.3, 0.06))
	m.use("steel", STEEL)
	truss(Vector3(-3.1, 5.25, 0), Vector3(3.1, 5.25, 0), 0.62, 0.06, 0.03)
	m.use("panel", DARK)
	m.box(Vector3(0, 6.1, 0.05), Vector3(5.2, 1.5, 0.4), 0.1)
	m.use("led_check", Color(0.9, 0.95, 1.0))
	m.quad(Vector3(-2.5, 5.42, 0.26), Vector3(2.5, 5.42, 0.26), Vector3(2.5, 5.62, 0.26), Vector3(-2.5, 5.62, 0.26))
	m.use("neon", CYAN)
	m.box(Vector3(0, 4.82, 0.3), Vector3(4.7, 0.06, 0.06))
	m.use("panel", YELLOW)
	for s: float in [-1.0, 1.0]:
		for k in 6:
			m.box(Vector3(s * 2.75, 0.15 + k * 0.22, 0.79), Vector3(1.4, 0.11, 0.02))

# ---------------------------------------------------------------- fair and sky

## Ferris wheel rim, spokes and lamps, centred on the hub, axis Z. Cabins are separate so they can stay level.
func ferris_wheel(r: float) -> void:
	for z: float in [-1.5, 1.5]:
		m.use("steel", WHITE)
		for q: float in [r, r * 0.8]:
			var ring := PackedVector3Array()
			for k in 49:
				var a := TAU * k / 48.0
				ring.append(Vector3(cos(a) * q, sin(a) * q, z))
			m.tube(ring, 0.11, -1.0, 6, false)
		for k in 48:
			var a := TAU * k / 48.0
			var b := TAU * (k + 1) / 48.0
			m.tube(PackedVector3Array([Vector3(cos(a), sin(a), 0) * r + Vector3(0, 0, z), Vector3(cos(b), sin(b), 0) * r * 0.8 + Vector3(0, 0, z)]), 0.05, -1.0, 4, false)
		for k in 16:
			var a := TAU * k / 16.0
			m.use("steel", WHITE)
			m.tube(PackedVector3Array([Vector3(0, 0, z), Vector3(cos(a) * r, sin(a) * r, z)]), 0.06, -1.0, 5, false)
			m.use("neon", [PINK, CYAN, AMBER, Color(0.5, 0.25, 1.0, 0.0)][k % 4])
			m.tube(PackedVector3Array([Vector3(cos(a) * r * 0.15, sin(a) * r * 0.15, z * 1.06), Vector3(cos(a) * r * 0.78, sin(a) * r * 0.78, z * 1.06)]), 0.09, -1.0, 5)
		m.use("lamp", WARM)
		for k in 48:
			var a := TAU * (k + 0.5) / 48.0
			m.at(Vector3(cos(a) * r, sin(a) * r, z * 1.12))
			m.lathe(PackedVector2Array([Vector2(0, -0.14), Vector2(0.14, 0), Vector2(0, 0.14)]), 6)
			m.pop()
	m.use("steel", RED)
	for k in 16:
		var a := TAU * k / 16.0
		m.tube(PackedVector3Array([Vector3(cos(a) * r, sin(a) * r, -1.5), Vector3(cos(a) * r, sin(a) * r, 1.5)]), 0.08, -1.0, 5, false)
	m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -2.0)))
	m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(1.1, 0.1), Vector2(1.3, 0.6), Vector2(1.3, 3.4), Vector2(1.1, 3.9), Vector2(0, 4.0)]), 16)
	m.pop()

func ferris_legs(h: float) -> void:
	m.use("steel", RED)
	for z: float in [-2.6, 2.6]:
		for s: float in [-1.0, 1.0]:
			truss(Vector3(s * h * 0.42, 0, z * 1.9), Vector3(s * 0.4, h, z), 1.0, 0.1, 0.05)
	m.use("concrete", CONC)
	m.box(Vector3(0, 0.4, 0), Vector3(h * 1.0, 1.0, 12.0), 0.1)

func ferris_cabin(paint: Color) -> void:
	m.use("gloss", Color(paint.r, paint.g, paint.b, 0.7))
	m.lathe(PackedVector2Array([Vector2(0, -2.3), Vector2(0.9, -2.25), Vector2(1.1, -2.0), Vector2(1.1, -1.35), Vector2(1.02, -1.35), Vector2(1.0, -2.0), Vector2(0, -2.1)]), 12)
	m.lathe(PackedVector2Array([Vector2(1.2, -0.45), Vector2(0.7, -0.1), Vector2(0, 0.0)]), 12)
	m.use("chrome", Color(0.7, 0.7, 0.74))
	for k in 6:
		var a := TAU * k / 6.0
		m.tube(PackedVector3Array([Vector3(cos(a) * 1.05, -1.35, sin(a) * 1.05), Vector3(cos(a) * 1.05, -0.4, sin(a) * 1.05)]), 0.04, -1.0, 5, false)
	m.use("neon", WARM)
	m.lathe(PackedVector2Array([Vector2(1.06, -1.36), Vector2(1.14, -1.32), Vector2(1.06, -1.28)]), 12)

## Airship, nose towards -Z, ~26 m long.
func airship() -> void:
	m.push(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)) # lathe axis along -Z
	var prof := PackedVector2Array()
	for k in 25:
		var t := k / 24.0
		prof.append(Vector2(4.1 * pow(sin(PI * pow(t, 0.85)), 0.72), lerpf(-13.0, 13.0, t)))
	for g in 12: # gores in two tones
		m.use("gloss", Color(0.82, 0.84, 0.88, 0.5) if g % 3 else Color(0.80, 0.10, 0.14, 0.5))
		var pts := PackedVector3Array()
		for k in 25:
			for j in 4:
				var a := TAU * (g + j / 3.0) / 12.0
				var bulge := 1.0 + 0.02 * sin(PI * j / 3.0)
				pts.append(Vector3(cos(a) * prof[k].x * bulge, prof[k].y, sin(a) * prof[k].x * bulge))
		m.patch(pts, 24, 3, Vector2.ONE, true)
	m.pop()
	m.use("gloss", Color(0.10, 0.22, 0.50, 0.5))
	for k in 4:
		m.push(Transform3D(Basis(Vector3.BACK, PI * 0.25 + PI * 0.5 * k), Vector3.ZERO))
		m.push(Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3(0.1, 0, 0)))
		m.prism(PackedVector2Array([Vector2(6.6, 2.4), Vector2(12.6, 0.8), Vector2(13.6, 4.6), Vector2(11.0, 4.9)]), 0.0, 0.2, 0.05)
		m.pop()
		m.pop()
	m.use("panel", DARK)
	m.box(Vector3(0, -4.5, -1.0), Vector3(1.6, 1.3, 4.6), 0.3)
	m.use("neon", WARM)
	for s: float in [-1.0, 1.0]:
		for k in 4:
			m.box(Vector3(s * 0.81, -4.35, -2.4 + k * 0.95), Vector3(0.02, 0.45, 0.6))
	for s: float in [-1.0, 1.0]:
		m.use("gloss", Color(0.2, 0.22, 0.26, 0.6))
		m.push(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(s * 2.2, -3.9, 2.0)))
		m.lathe(PackedVector2Array([Vector2(0, -0.9), Vector2(0.35, -0.7), Vector2(0.4, 0.4), Vector2(0, 0.8)]), 10, true)
		m.pop()
		m.use("steel", STEEL)
		m.beam(Vector3(s * 0.8, -4.2, 1.0), Vector3(s * 2.0, -3.9, 2.0), 0.1, 0.1)
