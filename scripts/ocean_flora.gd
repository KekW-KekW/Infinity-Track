extends RefCounted
## Grows the living things of the Ocean car: kelp, seagrass, sea fans, stony corals, sponges, anemones, glowing spore pods, starfish,
## urchins and boulders. Each kind is modelled a few times here and then scattered with MultiMeshes, so thousands stay cheap.
## The swaying and the glow live in assets/ocean/shaders (flora, coral).

const Kit := preload("res://scripts/lost_city_meshes.gd")
const Builder := preload("res://scripts/ocean_builder.gd")
const CHUNK := 23.0

var m: Kit
var kinds: Dictionary = {}     # kind -> Array of ArrayMesh
var _put: Dictionary = {}      # [kind, variant, chunk] -> Array of [Transform3D, Color]
var pods: Array = []           # centres of the spore pod clusters [position, colour]
var _mats: Dictionary = {}

func materials(mats: RefCounted) -> void:
	_mats = {
		"kelp": mats.shader("flora", {"sway": 1.15, "ripple": 0.09, "vein": 0.8, "back": Color(0.34, 0.42, 0.08)}),
		"grass": mats.shader("flora", {"sway": 0.42, "ripple": 0.05, "back": Color(0.16, 0.40, 0.16)}),
		"fan": mats.shader("flora", {"sway": 0.16, "ripple": 0.015, "back": Color(0.45, 0.12, 0.30), "glow": 0.10, "glow_tint": Color(1.0, 0.35, 0.75)}),
		"anemone": mats.shader("flora", {"sway": 0.20, "ripple": 0.05, "back": Color(0.4, 0.2, 0.35), "glow": 0.55, "glow_tint": Color(0.45, 1.0, 0.85)}),
		"coral": mats.shader("coral", {"polyps": 1.0, "pale": 0.5}),
		"brain": mats.shader("coral", {"polyps": 0.0, "maze": 1.0, "pale": 0.0}),
		"sponge": mats.shader("coral", {"polyps": 0.6, "pale": 0.25}),
		"pod": mats.shader("coral", {"polyps": 0.25, "pale": 0.0, "glow": 1.5, "glow_power": 2.5}),
		"rock": mats.seabed({"rock_bias": 0.30}),
	}

# ---------------------------------------------------------------- models

func model() -> void:
	m = Kit.new(909)
	_make("kelp", 5, _kelp)
	_make("grass", 4, _grass)
	_make("fan", 3, _fan)
	_make("staghorn", 4, _staghorn)
	_make("table", 3, _table)
	_make("brain", 2, _brain)
	_make("sponge", 3, _sponge)
	_make("anemone", 2, _anemone)
	_make("pod", 3, _pod)
	_make("star", 2, _star)
	_make("urchin", 1, _urchin)
	_make("rock", 5, _boulder)

func _make(kind: String, n: int, f: Callable) -> void:
	var list: Array = []
	for k in n:
		var a := "%s%d" % [kind, k]
		m.area(a)
		f.call(k)
		list.append(m.commit(a, _mats))
		m.areas.erase(a)
	kinds[kind] = list

func _tip(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, clampf(a, 0.0, 1.0))

## Tapered strip along points; `side` is its width direction. Vertex alpha runs a0 -> a1.
func _strip(pts: PackedVector3Array, side: Vector3, w: float, c: Color, a0: float, a1: float, frill: float = 0.0, nu: int = 2) -> void:
	var out := PackedVector3Array()
	var cols := PackedColorArray()
	var n := pts.size() - 1
	var ph := m.rf(0, TAU)
	for i in nu + 1:
		var u := float(i) / nu * 2.0 - 1.0
		for j in n + 1:
			var t := float(j) / n
			var half := w * 0.5 * pow(sin(PI * clampf(t * 0.93 + 0.05, 0.0, 1.0)), 0.6)
			var d := (pts[mini(j + 1, n)] - pts[maxi(j - 1, 0)]).normalized()
			var up := side.cross(d).normalized()
			out.append(pts[j] + side * u * half + up * (frill * absf(u) * sin(t * 15.0 + ph + u) - 0.12 * w * (1.0 - u * u)))
			cols.append(_tip(Kit.shade(c, 0.85 + 0.3 * t), lerpf(a0, a1, t)))
	m.patch(out, nu, n, Vector2.ONE, false, cols)

## Built 5 m tall.
func _kelp(k: int) -> void:
	var h := 5.0
	var stems: int = [1, 2, 3, 2, 1][k]
	for s in stems:
		var col: Color = [Color(0.33, 0.38, 0.09), Color(0.40, 0.36, 0.10), Color(0.24, 0.38, 0.13)][(k + s) % 3]
		var top := h * m.rf(0.72, 1.0) * (1.0 if s == 0 else 0.8)
		var base := Vector3(m.rf(-0.16, 0.16), 0, m.rf(-0.16, 0.16)) if s > 0 else Vector3.ZERO
		var lean := Vector3(m.rf(-0.5, 0.5), 0, m.rf(-0.5, 0.5))
		var n := 12
		var pts := PackedVector3Array()
		for j in n + 1:
			var t := float(j) / n
			pts.append(base + lean * t * t + Vector3(0.10 * sin(t * 7.0 + s * 2.0 + k), top * t, 0.10 * cos(t * 6.0 + k)))
		_stipe(pts, 0.024, 0.010, Kit.shade(col, 0.75), top / h)
		var blades := 14
		for j in blades:
			var t := 0.10 + 0.90 * float(j) / (blades - 1)
			var f := t * n
			var i := mini(int(f), n - 1)
			var p := pts[i].lerp(pts[i + 1], f - i)
			var yaw := j * 2.4 + m.rf(-0.3, 0.3)
			var out := Vector3(cos(yaw), 0, sin(yaw))
			var l := m.rf(0.95, 1.45) * (0.6 + 0.55 * sin(PI * minf(t + 0.12, 1.0)))
			var rise := m.rf(0.45, 0.95) if t < 0.93 else 1.5
			var bp := PackedVector3Array()
			for q in 7:
				var u := q / 6.0
				bp.append(p + out * (l * u * 0.8) + Vector3(0, l * (rise * u - 0.75 * u * u * (1.2 - rise * 0.4)), 0))
			var a := t * top / h
			m.use("kelp", col)
			_strip(bp, out.cross(Vector3.UP).normalized(), m.rf(0.085, 0.125), Kit.shade(col, m.rf(0.85, 1.35)), a, minf(a + 0.16, 1.0), 0.018)
			if j % 2 == 0: # float bladder at the foot of the blade
				m.push(Transform3D(Basis.IDENTITY, p + out * 0.05))
				m.col = _tip(Kit.shade(col, 1.5), a)
				m.lathe(PackedVector2Array([Vector2(0, -0.05), Vector2(0.034, -0.015), Vector2(0.03, 0.03), Vector2(0, 0.06)]), 6, true)
				m.pop()
	# holdfast
	for j in 7:
		var a := TAU * j / 7.0
		m.use("kelp", Color(0.20, 0.17, 0.08, 0.0))
		m.tube(PackedVector3Array([Vector3(0, 0.12, 0), Vector3(cos(a) * 0.14, 0.04, sin(a) * 0.14), Vector3(cos(a + 0.3) * 0.26, -0.08, sin(a + 0.3) * 0.26)]), 0.03, 0.012, 4, false)

## Tube whose alpha follows the height, so the stem bends together with its blades.
func _stipe(pts: PackedVector3Array, r0: float, r1: float, c: Color, top: float) -> void:
	var n := pts.size() - 1
	for j in n:
		m.use("kelp", _tip(c, top * (j + 0.5) / n))
		var k := m._s.c.size()
		m.tube(PackedVector3Array([pts[j], pts[j + 1]]), lerpf(r0, r1, float(j) / n), lerpf(r0, r1, float(j + 1) / n), 5, false)
		for q in range(k, m._s.c.size()):
			var lower := q - k < 6
			m._s.c[q] = _tip(c, top * (float(j) if lower else j + 1.0) / n)

func _grass(k: int) -> void:
	m.use("grass")
	for j in 24:
		var a := m.rf(0, TAU)
		var r := m.rf(0.0, 0.3)
		var d := Vector3(cos(a), 0, sin(a))
		var h := m.rf(0.35, 1.0)
		var bend := m.rf(0.1, 0.5)
		var pts := PackedVector3Array()
		for q in 6:
			var t := q / 5.0
			pts.append(d * (r + bend * t * t * h) + Vector3(0, h * t * (1.0 - 0.15 * t * bend) - 0.03, 0))
		var c: Color = [Color(0.16, 0.36, 0.16), Color(0.22, 0.40, 0.14), Color(0.10, 0.34, 0.28), Color(0.30, 0.30, 0.12)][(k + j % 2) % 4]
		_strip(pts, d.cross(Vector3.UP).rotated(Vector3.UP, m.rf(-0.8, 0.8)), m.rf(0.022, 0.042), c, 0.0, h, 0.0, 1)

## Sea fan, about 1 m tall, in the XY plane.
func _fan(k: int) -> void:
	var c: Color = [Color(0.56, 0.13, 0.36), Color(0.64, 0.34, 0.12), Color(0.36, 0.16, 0.56)][k]
	m.use("fan", c)
	_fan_branch(Vector3(0, -0.05, 0), PI * 0.5, 0.34, 0.034, 0, c)
	_fan_branch(Vector3(0.0, 0.12, 0), PI * 0.5 + 0.7, 0.22, 0.02, 1, c)
	_fan_branch(Vector3(0.0, 0.12, 0), PI * 0.5 - 0.7, 0.22, 0.02, 1, c)

func _fan_branch(p: Vector3, a: float, l: float, r: float, depth: int, c: Color) -> void:
	var q := p + Vector3(cos(a), sin(a), 0) * l + Vector3(0, 0, m.rf(-0.03, 0.03))
	m.col = _tip(Kit.shade(c, 0.8 + 0.12 * depth), q.y)
	m.tube(PackedVector3Array([p, p.lerp(q, 0.5) + Vector3(m.rf(-0.01, 0.01), 0, 0), q]), r, r * 0.7, 4 if depth < 3 else 3, false)
	if depth >= 5 or l < 0.05:
		return
	var sp := m.rf(0.26, 0.5)
	_fan_branch(q, a + sp, l * m.rf(0.66, 0.82), maxf(r * 0.68, 0.0045), depth + 1, c)
	_fan_branch(q, a - sp * m.rf(0.7, 1.1), l * m.rf(0.66, 0.82), maxf(r * 0.68, 0.0045), depth + 1, c)
	if depth > 0 and m.chance(0.4):
		_fan_branch(p.lerp(q, 0.5), a + (0.7 if m.chance(0.5) else -0.7), l * 0.5, maxf(r * 0.5, 0.004), depth + 2, c)

## Staghorn, about 1 m tall.
func _staghorn(k: int) -> void:
	var c: Color = [Color(0.66, 0.26, 0.20), Color(0.70, 0.46, 0.16), Color(0.30, 0.34, 0.66), Color(0.62, 0.22, 0.50)][k]
	m.use("coral", c)
	for j in 7:
		var a := TAU * j / 7.0 + m.rf(-0.3, 0.3)
		_horn(Vector3(cos(a) * 0.06, -0.06, sin(a) * 0.06), Vector3(cos(a) * m.rf(0.5, 1.1), 1.0, sin(a) * m.rf(0.5, 1.1)).normalized(), m.rf(0.26, 0.36), 0.060, 0, c)

func _horn(p: Vector3, d: Vector3, l: float, r: float, depth: int, c: Color) -> void:
	var up := (d + Vector3(0, 0.35, 0) + Vector3(m.rf(-0.2, 0.2), 0, m.rf(-0.2, 0.2))).normalized()
	var mid := p + d * l * 0.5
	var q := mid + up * l * 0.5
	var last := depth >= 3
	m.col = _tip(c, 1.0 if last else depth * 0.14)
	m.tube(PackedVector3Array([p, mid, q]), r, r * (0.35 if last else 0.74), 6, last)
	if last:
		return
	for s in 2 + (1 if m.chance(0.35) else 0):
		var e := Vector3(m.rf(-1, 1), m.rf(-0.1, 0.8), m.rf(-1, 1)).normalized()
		_horn(q - up * 0.01, (up * 0.9 + e * 0.75).normalized(), l * m.rf(0.62, 0.86), r * 0.72, depth + 1, c)

## Table coral, about 1.6 m wide: stalk and a terraced, knobbly plate.
func _table(k: int) -> void:
	var c: Color = [Color(0.48, 0.34, 0.20), Color(0.26, 0.46, 0.42), Color(0.56, 0.28, 0.36)][k]
	m.use("coral", _tip(c, 0.1))
	m.lathe(PackedVector2Array([Vector2(0.24, -0.1), Vector2(0.15, 0.12), Vector2(0.14, 0.3), Vector2(0.3, 0.46)]), 12, true)
	for e in 2 + k % 2:
		var r0 := m.rf(0.55, 0.85) * (1.0 - e * 0.22)
		var y0 := 0.44 + e * 0.17
		var off := Vector3(m.rf(-0.2, 0.2), 0, m.rf(-0.2, 0.2)) * e
		var nu := 30
		var nv := 6
		for side in 2:
			var pts := PackedVector3Array()
			var cols := PackedColorArray()
			for i in nu + 1:
				var a := TAU * i / nu
				var rr := r0 * (1.0 + 0.14 * sin(a * 3.0 + e) + 0.07 * sin(a * 7.0 + k) + 0.04 * sin(a * 13.0))
				for j in nv + 1:
					var t := float(j) / nv
					var y := y0 + 0.10 * t * t + 0.02 * sin(a * 9.0 + t * 6.0) * t - (0.05 * (1.0 - t * 0.6) if side == 1 else 0.0)
					pts.append(Vector3(cos(a) * rr * t, y, sin(a) * rr * t) + off)
					cols.append(_tip(Kit.shade(c, 0.8 + 0.35 * t), t * t * 0.9))
			m.patch(pts, nu, nv, Vector2.ONE, side == 1, cols)
		for j in 46: # polyps stubs on top
			var a := m.rf(0, TAU)
			var r := r0 * sqrt(m.rf(0.02, 0.85))
			var p := Vector3(cos(a) * r, y0 + 0.10 * pow(r / r0, 2.0) - 0.01, sin(a) * r) + off
			m.col = _tip(Kit.shade(c, 1.15), 0.75)
			m.tube(PackedVector3Array([p, p + Vector3(cos(a) * 0.02, m.rf(0.04, 0.09), sin(a) * 0.02)]), 0.018, 0.008, 4)

func _dome(r: Vector3, lump: float, seed_o: float, nu: int = 22, nv: int = 10) -> void:
	var pts := PackedVector3Array()
	for i in nu + 1:
		var a := TAU * (i % nu) / nu
		for j in nv + 1:
			var b := lerpf(-0.35, PI * 0.5, float(j) / nv)
			var d := Vector3(cos(a) * cos(b), sin(b), sin(a) * cos(b))
			var f := 1.0 + lump * Builder.nz(d.x + seed_o, d.z + d.y * 1.7, 1.3) + lump * 0.4 * Builder.nz(d.x - seed_o, d.z - d.y, 3.1)
			pts.append(Vector3(d.x * r.x, d.y * r.y, d.z * r.z) * f)
	m.patch(pts, nu, nv, Vector2.ONE, true)

func _brain(k: int) -> void:
	m.use("brain", [Color(0.50, 0.46, 0.22, 0.0), Color(0.58, 0.34, 0.30, 0.0)][k])
	_dome(Vector3(0.5, 0.42, 0.48), 0.16, k * 7.0)

func _sponge(k: int) -> void:
	var c: Color = [Color(0.72, 0.48, 0.12), Color(0.52, 0.22, 0.56), Color(0.20, 0.48, 0.58)][k]
	for j in 6 + k:
		var a := TAU * j / (6.0 + k) + m.rf(-0.3, 0.3)
		var r := m.rf(0.05, 0.24)
		var h := m.rf(0.35, 0.95)
		var w := m.rf(0.06, 0.10)
		m.at(Vector3(cos(a) * r, -0.06, sin(a) * r), 0, sin(a) * r * 0.9, -cos(a) * r * 0.9)
		m.use("sponge", _tip(c, 0.1))
		m.lathe(PackedVector2Array([Vector2(w * 0.7, 0), Vector2(w * 0.95, h * 0.3), Vector2(w * 0.88, h * 0.6), Vector2(w * 1.15, h * 0.94)]), 11, true)
		m.col = _tip(Kit.shade(c, 1.2), 0.85)
		m.lathe(PackedVector2Array([Vector2(w * 1.15, h * 0.94), Vector2(w * 1.08, h), Vector2(w * 0.82, h * 0.98)]), 11, true)
		m.col = _tip(Kit.shade(c, 0.22), 0.0)
		m.lathe(PackedVector2Array([Vector2(w * 0.82, h * 0.98), Vector2(w * 0.62, h * 0.72), Vector2(0, h * 0.66)]), 11, true)
		m.pop()

func _anemone(k: int) -> void:
	var c: Color = [Color(0.62, 0.26, 0.42), Color(0.26, 0.50, 0.46)][k]
	m.use("anemone", _tip(Kit.shade(c, 0.7), 0.0))
	m.lathe(PackedVector2Array([Vector2(0.24, -0.06), Vector2(0.17, 0.08), Vector2(0.19, 0.26), Vector2(0.10, 0.32), Vector2(0, 0.30)]), 14, true)
	for j in 52:
		var a := j * 2.39996
		var r := 0.05 + 0.15 * sqrt(j / 52.0)
		var d := Vector3(cos(a), 0, sin(a))
		var l := m.rf(0.22, 0.36)
		var sp := r * 3.4
		var p := d * r + Vector3(0, 0.29, 0)
		var q := p + (d * sp + Vector3.UP).normalized() * l * 0.55
		var e := q + (d * sp * 0.5 + Vector3(m.rf(-0.4, 0.4), 1.0 - sp * 0.4, m.rf(-0.4, 0.4))).normalized() * l * 0.5
		var i := m._s.c.size()
		m.col = _tip(c, 0.3)
		m.tube(PackedVector3Array([p, q, e]), 0.016, 0.010, 5)
		for s in range(i, m._s.c.size()):
			var rise := clampf((m._s.v[s].y - 0.28) / 0.36, 0.0, 1.0)
			m._s.c[s] = _tip(c.lerp(Color(0.8, 0.95, 0.85), rise * 0.6), 0.25 + 0.75 * rise)

## Spore pods: fleshy stalks that end in glowing bulbs, with a rosette of leaves.
func _pod(k: int) -> void:
	var n: int = [5, 7, 4][k]
	for j in n:
		var a := TAU * j / n + m.rf(-0.4, 0.4)
		var d := Vector3(cos(a), 0, sin(a))
		var h := m.rf(0.3, 0.95)
		var out := m.rf(0.1, 0.38)
		var top := d * out + Vector3(0, h, 0)
		m.use("pod", Color(1, 1, 1, 0.12))
		m.col = Color(0.35, 0.42, 0.5, 0.1)
		m.tube(PackedVector3Array([d * 0.05 + Vector3(0, -0.06, 0), d * (out * 0.35) + Vector3(0, h * 0.5, 0), d * (out * 0.8) + Vector3(0, h * 0.85, 0), top]), 0.032, 0.016, 6, false)
		var r := m.rf(0.07, 0.13)
		m.push(Transform3D(Basis.from_euler(Vector3(m.rf(-0.4, 0.4), 0, m.rf(-0.4, 0.4))), top))
		m.col = Color(0.9, 0.95, 1.0, 0.35)
		m.lathe(PackedVector2Array([Vector2(0.018, -0.02), Vector2(r * 0.7, r * 0.2)]), 12, true)
		m.col = Color(1, 1, 1, 1.0)
		m.lathe(PackedVector2Array([Vector2(r * 0.7, r * 0.2), Vector2(r, r * 0.95), Vector2(r * 0.82, r * 1.6), Vector2(r * 0.4, r * 2.0)]), 12, true)
		m.col = Color(0.8, 0.9, 1.0, 0.5)
		for q in 5: # the collar of hooks the spores leave through
			var b := TAU * q / 5.0
			var e := Vector3(cos(b), 0, sin(b))
			m.tube(PackedVector3Array([e * r * 0.4 + Vector3(0, r * 1.98, 0), e * r * 0.6 + Vector3(0, r * 2.4, 0), e * r * 1.0 + Vector3(0, r * 2.5, 0)]), r * 0.11, r * 0.03, 4, false)
		m.pop()
	for j in 9:
		var a := TAU * j / 9.0
		var d := Vector3(cos(a), 0, sin(a))
		m.use("pod", Color(0.3, 0.5, 0.5, 0.2))
		_strip(PackedVector3Array([Vector3(0, 0.0, 0), d * 0.16 + Vector3(0, 0.10, 0), d * 0.32 + Vector3(0, 0.10, 0), d * 0.44 + Vector3(0, 0.02, 0)]), d.cross(Vector3.UP), 0.12, Color(0.28, 0.46, 0.5), 0.0, 0.45, 0.01)

func _star(k: int) -> void:
	m.use("sponge")
	var c: Color = [Color(0.78, 0.30, 0.12), Color(0.52, 0.20, 0.52)][k]
	var n := 30
	var pts := PackedVector3Array()
	var cols := PackedColorArray()
	for i in n + 1:
		var a := TAU * i / n
		var arm := pow(absf(cos(a * 2.5)), 1.6)
		for j in 5:
			var t := j / 4.0
			var r := lerpf(0.26, 1.0, arm) * t
			pts.append(Vector3(cos(a) * r, 0.16 * (1.0 - t * t) * lerpf(0.6, 1.0, arm) - 0.01, sin(a) * r))
			cols.append(_tip(Kit.shade(c, 1.0 + 0.3 * (1.0 - t)), 0.15 + 0.3 * t))
	m.patch(pts, n, 4, Vector2.ONE, false, cols)

func _urchin(_k: int) -> void:
	m.use("sponge", Color(0.10, 0.07, 0.14, 0.0))
	_dome(Vector3(0.36, 0.30, 0.36), 0.0, 1.0, 12, 6)
	for j in 70:
		var y := lerpf(-0.1, 0.98, (j + 0.5) / 70.0)
		var a := j * 2.39996
		var r := sqrt(1.0 - y * y)
		var d := Vector3(cos(a) * r, y, sin(a) * r)
		m.col = Color(0.16, 0.10, 0.24, 0.3)
		m.tube(PackedVector3Array([d * 0.28, d * m.rf(0.8, 1.05)]), 0.022, 0.004, 3, false)

func _boulder(k: int) -> void:
	m.use("rock", Color(1, 0, 0, 1))
	var nu := 24
	var nv := 14
	var pts := PackedVector3Array()
	var s := Vector3(1.0, [0.62, 0.8, 0.5, 1.3, 0.7][k], [0.8, 0.95, 0.7, 0.75, 1.0][k])
	for i in nu + 1:
		var a := TAU * (i % nu) / nu
		for j in nv + 1:
			var b := lerpf(-0.7, PI * 0.5, float(j) / nv)
			var d := Vector3(cos(a) * cos(b), sin(b), sin(a) * cos(b))
			var f := 0.82 + 0.34 * Builder.nz(d.x + k * 9.0, d.z + d.y * 2.1, 0.9) + 0.09 * Builder.nz(d.x * 2.0 + k, d.z * 2.0 - d.y * 2.6, 1.7)
			f = lerpf(f, roundf(f * 6.0) / 6.0, 0.18) # ledges
			pts.append(d * s * f)
	m.patch(pts, nu, nv, Vector2.ONE, true)

# ---------------------------------------------------------------- scattering

func put(kind: String, pos: Vector3, size: float, up: Vector3 = Vector3.UP, yaw: float = INF, tint: Color = Color.WHITE, stretch: float = 1.0) -> void:
	var v: int = m.rng.randi() % (kinds[kind] as Array).size()
	put_variant(kind, v, pos, size, up, yaw, tint, stretch)

func put_variant(kind: String, v: int, pos: Vector3, size: float, up: Vector3 = Vector3.UP, yaw: float = INF, tint: Color = Color.WHITE, stretch: float = 1.0) -> void:
	var b := Basis(Quaternion(Vector3.UP, up.normalized())) if up.y > -0.99 else Basis.IDENTITY
	b = b * Basis(Vector3.UP, m.rf(0, TAU) if is_inf(yaw) else yaw)
	b = b.scaled_local(Vector3(size, size * stretch, size))
	var key := [kind, v, int(floorf(pos.z / CHUNK)) * 10 + (1 if pos.x > 0.0 else 0)]
	if not _put.has(key):
		_put[key] = []
	_put[key].append([Transform3D(b, pos), tint])

## Makes the MultiMeshes out of everything that was put.
func flush(parent: Node3D, far: float, shadows: bool) -> int:
	var tris := 0
	for key: Array in _put:
		var list: Array = _put[key]
		var mesh: ArrayMesh = kinds[key[0]][key[1]]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			mm.set_instance_color(i, list[i][1])
		var mi := MultiMeshInstance3D.new()
		mi.name = "%s_%d" % [key[0], parent.get_child_count()]
		mi.multimesh = mm
		mi.extra_cull_margin = 1.5
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows and key[0] in ["kelp", "rock"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if far > 0.0:
			mi.visibility_range_end = far * (0.6 if key[0] in ["star", "urchin", "grass"] else 1.0) + 24.0
		parent.add_child(mi)
		for s in mesh.get_surface_count():
			tris += mesh.surface_get_array_index_len(s) / 3 * list.size()
	_put.clear()
	return tris

func _free(b: Builder, x: float, z: float, r: float) -> bool:
	for o: Array in b.blockers:
		var c: Vector3 = o[0]
		if Vector2(x - c.x, z - c.z).length() < float(o[1]) + r:
			return false
	return true

## Plants the inside of the car.
func plant(b: Builder) -> void:
	var z0 := Builder.END_B + 1.5
	var z1 := Builder.END_A - 1.5
	# Boulders along the trench lip, against the hull and on the trench floor.
	var big: Array = []
	for k in 150:
		var z := m.rf(z0 + 3.0, z1 - 3.0)
		var where := m.rf(0, 1)
		var s := -1.0 if m.chance(0.5) else 1.0
		var x := 0.0
		var size := m.rf(0.25, 0.7)
		if where < 0.42:
			x = s * m.rf(11.3, 12.8)
			size = m.rf(0.35, 1.1)
		elif where < 0.72 and Builder.trench_k(z) > 0.6:
			x = Builder.trench_c(z) + s * (Builder.trench_w(z) + m.rf(-0.9, 0.9))
			size = m.rf(0.3, 0.85)
		elif Builder.trench_k(z) > 0.6:
			x = Builder.trench_c(z) + s * m.rf(0.6, 3.0)
			size = m.rf(0.4, 1.0)
		else:
			x = m.rf(-12.0, 12.0)
			size = m.rf(0.15, 0.4)
		if not _free(b, x, z, size * 0.8):
			continue
		var y := Builder.ground(x, z) - size * 0.12
		put("rock", Vector3(x, y, z), size, Builder.normal_at(x, z).lerp(Vector3.UP, 0.4), INF, Color.WHITE, m.rf(0.7, 1.2))
		if size > 0.55:
			big.append([Vector3(x, y, z), size])
	for q: Array in big: # corals like to sit on the boulders
		var p: Vector3 = q[0]
		_sprout(p + Vector3(m.rf(-0.2, 0.2), float(q[1]) * 0.5, m.rf(-0.2, 0.2)) , Vector3.UP, float(q[1]) * 0.8)
	for q: Array in b.perches:
		_sprout(q[0], q[1], m.rf(0.35, 0.75))
	# Kelp groves: thick by the hull and round the columns, thin by the trench so the lanes stay readable.
	for g in 26:
		var s := -1.0 if g % 2 == 0 else 1.0
		var gz := lerpf(z1 - 1.0, z0 + 3.0, (g + m.rf(0.1, 0.9)) / 26.0)
		var gx := s * m.rf(10.6, 12.2)
		for j in m.rng.randi_range(4, 8):
			var x := clampf(gx + m.rf(-1.5, 1.5), -12.5, 12.5)
			var z := gz + m.rf(-1.8, 1.8)
			if z > z1 or z < z0 or not _free(b, x, z, 0.1):
				continue
			var y := Builder.ground(x, z)
			var h := minf(m.rf(2.2, 6.4), Builder.ceiling(x) - y - 0.5)
			put("kelp", Vector3(x, y, z), h / 5.0, Vector3.UP, INF, Kit.shade(Color.WHITE, m.rf(0.75, 1.0)), 1.0)
	for k in 34: # strays that root in the trench and reach up past the rim
		var z := m.rf(-58.0, -2.0)
		var x := Builder.trench_c(z) + (1.0 if m.chance(0.5) else -1.0) * m.rf(2.0, 3.8)
		if _free(b, x, z, 0.4):
			put("kelp", Vector3(x, Builder.ground(x, z), z), m.rf(0.5, 1.05))
	# Seagrass meadows.
	for g in 46:
		var gx := m.rf(-11.5, 11.5)
		var gz := m.rf(z0 + 1.0, z1)
		for j in m.rng.randi_range(6, 13):
			var x := clampf(gx + m.rf(-1.4, 1.4), -12.4, 12.4)
			var z := clampf(gz + m.rf(-1.4, 1.4), z0, z1)
			if Builder.normal_at(x, z).y > 0.72 and _free(b, x, z, 0.0):
				put("grass", Vector3(x, Builder.ground(x, z), z), m.rf(0.45, 1.0), Builder.normal_at(x, z).lerp(Vector3.UP, 0.5), INF, Kit.shade(Color.WHITE, m.rf(0.7, 1.0)))
	# Coral gardens.
	for g in 30:
		var gz := m.rf(z0 + 4.0, z1 - 3.0)
		var gx := (1.0 if g % 2 == 0 else -1.0) * m.rf(6.5, 11.6)
		for j in m.rng.randi_range(3, 7):
			var x := clampf(gx + m.rf(-1.5, 1.5), -12.2, 12.2)
			var z := gz + m.rf(-1.5, 1.5)
			if _free(b, x, z, 0.35):
				_sprout(Vector3(x, Builder.ground(x, z), z), Builder.normal_at(x, z), m.rf(0.55, 1.25))
	# Spore pods: pockets of light, most of them on the trench walls and floor.
	for g in 13:
		var gz := lerpf(8.0, -62.0, (g + m.rf(0.2, 0.8)) / 13.0)
		var s := -1.0 if g % 2 == 0 else 1.0
		var gx := Builder.trench_c(gz) + s * m.rf(1.4, 3.6) if g % 3 != 2 else s * m.rf(8.2, 11.4)
		var c := Color(0.16, 0.95, 0.90) if g % 2 == 0 else Color(0.98, 0.28, 0.85)
		var n := 0
		for j in 9:
			var x := gx + m.rf(-1.1, 1.1)
			var z := gz + m.rf(-1.1, 1.1)
			if _free(b, x, z, 0.2):
				put("pod", Vector3(x, Builder.ground(x, z), z), m.rf(0.55, 1.15), Builder.normal_at(x, z).lerp(Vector3.UP, 0.55), INF, c if m.chance(0.85) else Color(0.55, 0.45, 1.0))
				n += 1
		if n > 0:
			pods.append([Vector3(gx, Builder.ground(gx, gz) + 0.6, gz), c])
	for k in 70:
		var x := m.rf(-11.8, 11.8)
		var z := m.rf(z0, z1)
		if _free(b, x, z, 0.1):
			put("star" if k % 3 != 0 else "urchin", Vector3(x, Builder.ground(x, z) + 0.01, z), m.rf(0.10, 0.22), Builder.normal_at(x, z))

func _sprout(p: Vector3, up: Vector3, size: float) -> void:
	var r := m.rf(0, 1)
	var lean := up.lerp(Vector3.UP, 0.35)
	if r < 0.30:
		put("staghorn", p, size * 0.85, lean)
	elif r < 0.42:
		put("table", p, size * 0.7, lean)
	elif r < 0.56:
		put("brain", p, size * 0.75, up)
	elif r < 0.74:
		put("fan", p, size * m.rf(0.8, 1.2), lean, m.rf(-0.5, 0.5))
	elif r < 0.88:
		put("sponge", p, size * 0.85, lean)
	else:
		put("anemone", p, size * 0.8, up)
