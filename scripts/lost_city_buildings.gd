extends RefCounted
## Ruined buildings for the Lost City car. Every facade is laid out bay by bay: piers, sill panels, recessed window frames with
## whole / shattered / boarded panes, rooms that fall into darkness, torn floor slabs with rebar, ivy, patched sheets, neon.
## Facades are modelled in local XY (X right, Y up, +Z out of the wall) and placed on each side of the block.

const Kit := preload("res://scripts/lost_city_meshes.gd")
const Props := preload("res://scripts/lost_city_props.gd")
const Vehicles := preload("res://scripts/lost_city_vehicles.gd")

const ROOM := 4.2
const GLASS_TINTS := [Color(0.030, 0.042, 0.052), Color(0.045, 0.058, 0.062), Color(0.022, 0.028, 0.036), Color(0.06, 0.07, 0.065)]
const PLATE_COLORS := [Color(0.62, 0.68, 0.62), Color(0.62, 0.36, 0.2), Color(0.66, 0.58, 0.42), Color(0.55, 0.24, 0.17), Color(0.5, 0.52, 0.5), Color(0.42, 0.5, 0.5)]

var m: Kit
var p: Props
var v: Vehicles
## Filled while building: {pos, color, energy, range, flicker}
var lights: Array[Dictionary] = []

# Current facade state.
var _blobs: Array = []
var _tint := Color.WHITE

func _init(kit: Kit, props: Props, vehicles: Vehicles) -> void:
	m = kit
	p = props
	v = vehicles

func _damage(u: float, w: float) -> float:
	var d := -1.0
	for b: Array in _blobs:
		var q := Vector2((u - float(b[0])) / float(b[2]), (w - float(b[1])) / float(b[3]))
		d = maxf(d, 1.0 - q.length())
	return d

# ---------------------------------------------------------------- whole block

## b: {x0,x1,z0,z1, floors, fh, gh, style, bay, pier, sill, tint, street: -1/1, dmg:{S,F,B}, signs:{S,F,B}, awnings, roof, ivy}
## z0 is the end nearer the start, z1 the far end. The street face looks towards x = 0.
func block(b: Dictionary) -> void:
	var x0: float = b.x0
	var x1: float = b.x1
	var z0: float = b.z0
	var z1: float = b.z1
	var left: bool = x1 < 0.0
	var top: float = float(b.gh) + float(b.floors) * float(b.fh)
	b["top"] = top
	_tint = b.get("tint", Color.WHITE)
	var faces := {}
	if left:
		faces["S"] = [Transform3D(Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT), Vector3(x1, 0, z0)), z0 - z1]
	else:
		faces["S"] = [Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(x0, 0, z1)), z0 - z1]
	faces["F"] = [Transform3D(Basis(Vector3.RIGHT, Vector3.UP, Vector3.BACK), Vector3(x0, 0, z0)), x1 - x0]
	faces["B"] = [Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), Vector3(x1, 0, z1)), x1 - x0]
	for f: String in faces:
		if not String(b.get("faces", "SFB")).contains(f):
			m.push(faces[f][0])
			m.use(_wall_mat(b), Kit.shade(_tint, 0.85))
			m.quad(Vector3(0, 0, 0), Vector3(faces[f][1], 0, 0), Vector3(faces[f][1], top, 0), Vector3(0, top, 0))
			m.pop()
			continue
		_blobs = (b.get("dmg", {}) as Dictionary).get(f, [])
		m.push(faces[f][0])
		_facade(faces[f][1], b, f)
		m.pop()
	# Back wall, roof deck and what is on it.
	m.push_abs(Transform3D.IDENTITY)
	m.use(_wall_mat(b), Kit.shade(_tint, 0.7))
	var bx := x0 if left else x1
	if left:
		m.quad(Vector3(bx, 0, z1), Vector3(bx, 0, z0), Vector3(bx, top, z0), Vector3(bx, top, z1))
	else:
		m.quad(Vector3(bx, 0, z0), Vector3(bx, 0, z1), Vector3(bx, top, z1), Vector3(bx, top, z0))
	m.use("concrete", Color(0.7, 0.68, 0.63))
	m.box(Vector3((x0 + x1) * 0.5, top - 0.12, (z0 + z1) * 0.5), Vector3(x1 - x0 - 0.3, 0.22, z0 - z1 - 0.3))
	m.pop()

func _wall_mat(b: Dictionary) -> String:
	return "brick" if b.style == "brick" else "concrete"

func _facade(w: float, b: Dictionary, face: String) -> void:
	var fh: float = b.fh
	var gh: float = b.gh
	var floors: int = b.floors
	var n := maxi(roundi(w / float(b.get("bay", 3.4))), 1)
	var bw := w / float(n)
	var pw: float = b.get("pier", 0.5)
	var top := gh + floors * fh
	_rooms(w, gh, fh, floors)
	if b.style == "brick":
		for f in floors:
			for k in n:
				_brick_cell(k * bw, gh + f * fh, bw, fh, b, f)
	else:
		for f in floors:
			var y := gh + f * fh
			for k in n:
				_pier_cell(k * bw + pw * 0.5, (k + 1) * bw - pw * 0.5, y, fh, b)
			for k in n + 1:
				_pier(clampf(k * bw, pw * 0.5, w - pw * 0.5), y, y + fh, pw, b)
	_cornice(w, top, b)
	if b.get("ground", "shops") == "shops":
		_ground(w, n, bw, pw, gh, b, face)
	else:
		m.use(_wall_mat(b), Kit.shade(_tint, 0.9))
		m.quad(Vector3(0, 0, 0), Vector3(w, 0, 0), Vector3(w, gh, 0), Vector3(0, gh, 0))
	# Signs: [u, v, w, h, colour, glyphs, hang(bool), flicker(bool)]
	for s: Array in (b.get("signs", {}) as Dictionary).get(face, []):
		_sign(s)
	# Ivy: [u, v_top, v_bottom, half width]
	for s: Array in (b.get("ivy", {}) as Dictionary).get(face, []):
		ivy(s[0], s[1], s[2], s[3])
	# Patched plates: [u, v, spread u, spread v, count]
	for s: Array in (b.get("plates", {}) as Dictionary).get(face, []):
		plates(s[0], s[1], s[2], s[3], s[4])
	# Service clutter on the wall.
	for k in int(w / 5.0):
		var cu := m.rf(1.0, w - 1.0)
		var cv := m.rf(gh + 0.5, top - 1.5)
		if _damage(cu, cv) > -0.1:
			continue
		if m.chance(0.55):
			m.at(Vector3(cu, cv, 0.3))
			p.ac_unit(1.0, 0.7, 0.45)
			m.pop()
			m.use("rustmetal", Color(0.3, 0.26, 0.22))
			m.beam(Vector3(cu - 0.35, cv - 0.3, 0.02), Vector3(cu - 0.35, cv, 0.5), 0.03, 0.03)
			m.beam(Vector3(cu + 0.35, cv - 0.3, 0.02), Vector3(cu + 0.35, cv, 0.5), 0.03, 0.03)
			m.cable(Vector3(cu + 0.4, cv + 0.2, 0.15), Vector3(cu + m.rf(0.8, 2.2), gh - 0.2, 0.14), 0.3, 0.018, 6)
		else:
			m.cable(Vector3(cu, cv, 0.14), Vector3(clampf(cu + m.rf(-5, 5), 0.2, w - 0.2), cv + m.rf(-2.5, 1.0), 0.14), m.rf(0.4, 1.3), 0.02, 10)
	# Drain pipe.
	if w > 6.0:
		var du := m.rf(0.3, 0.5)
		m.use("rustmetal", Color(0.36, 0.28, 0.22, 1.0))
		m.tube(PackedVector3Array([Vector3(du, 0.2, 0.22), Vector3(du, top * 0.5, 0.2), Vector3(du, top - 0.4, 0.22)]), 0.07, 0.07, 7, false)

## Floors and ceilings that darken with depth, so openings read as rooms and not as black paint.
func _rooms(w: float, gh: float, fh: float, floors: int) -> void:
	m.use("concrete")
	var near := Color(0.34, 0.33, 0.3)
	var far := Color(0.035, 0.035, 0.04)
	for f in floors + 1:
		var y := gh + f * fh
		# floor of storey f (top of slab)
		if f < floors:
			m.quad_fade(Vector3(0.1, y, -0.22), Vector3(w - 0.1, y, -0.22), Vector3(w - 0.1, y, -ROOM), Vector3(0.1, y, -ROOM), near, far)
		# ceiling below it
		m.quad_fade(Vector3(w - 0.1, y - 0.26, -0.22), Vector3(0.1, y - 0.26, -0.22), Vector3(0.1, y - 0.26, -ROOM), Vector3(w - 0.1, y - 0.26, -ROOM), near, far)
		var y0 := y - (gh if f == 0 else fh)
		m.quad_fade(Vector3(0.1, y0, -ROOM), Vector3(w - 0.1, y0, -ROOM), Vector3(w - 0.1, y, -ROOM), Vector3(0.1, y, -ROOM), far, far)
	# Cross walls.
	var u := m.rf(2.0, 5.0)
	while u < w - 1.0:
		m.quad_fade(Vector3(u, 0, -0.3), Vector3(u, gh + floors * fh, -0.3), Vector3(u, gh + floors * fh, -ROOM), Vector3(u, 0, -ROOM), near, far)
		m.quad_fade(Vector3(u + 0.15, gh + floors * fh, -0.3), Vector3(u + 0.15, 0, -0.3), Vector3(u + 0.15, 0, -ROOM), Vector3(u + 0.15, gh + floors * fh, -ROOM), near, far)
		u += m.rf(4.0, 8.0)

func _concrete(f: float = 1.0) -> void:
	m.use("concrete", Kit.shade(_tint, f * m.rf(0.9, 1.06)))

# ---------------------------------------------------------------- pier and spandrel (concrete blocks, frame towers)

func _pier(u: float, y0: float, y1: float, pw: float, b: Dictionary) -> void:
	var d := _damage(u, (y0 + y1) * 0.5)
	var proud: float = b.get("proud", 0.16)
	if d > 0.3:
		# Only the steel or the stripped column is left.
		m.use("rustmetal", Color(0.35, 0.25, 0.2, 1.0))
		m.box(Vector3(u, (y0 + y1) * 0.5, -0.45), Vector3(0.16, y1 - y0, 0.16))
		m.box(Vector3(u, (y0 + y1) * 0.5, -0.45), Vector3(0.24, y1 - y0, 0.03))
		return
	_concrete()
	if d > 0.0:
		var cut := m.rf(0.35, 0.8)
		var below := _damage(u, y1 + 0.5) > _damage(u, y0 - 0.5)
		if below:
			m.torn(u - pw * 0.5, y0, u + pw * 0.5, lerpf(y0, y1, cut), -0.4, proud, false, false, false, true, 0.45)
			for k in 4:
				m.rebar_rod(Vector3(u + m.rf(-0.4, 0.4) * pw, lerpf(y0, y1, cut) - 0.3, m.rf(-0.3, 0.05)), Vector3(m.rf(-0.3, 0.3), 1, m.rf(0, 0.4)), m.rf(0.5, 1.1), 0.2)
		else:
			m.torn(u - pw * 0.5, lerpf(y0, y1, 1.0 - cut), u + pw * 0.5, y1, -0.4, proud, false, false, true, false, 0.45)
			for k in 4:
				m.rebar_rod(Vector3(u + m.rf(-0.4, 0.4) * pw, lerpf(y0, y1, 1.0 - cut) + 0.3, m.rf(-0.3, 0.05)), Vector3(m.rf(-0.3, 0.3), -1, m.rf(0, 0.4)), m.rf(0.5, 1.1), 0.2)
		return
	m.box(Vector3(u, (y0 + y1) * 0.5, (proud - 0.4) * 0.5), Vector3(pw, y1 - y0, proud + 0.4), 0.035)

func _pier_cell(u0: float, u1: float, y: float, fh: float, b: Dictionary) -> void:
	var sill: float = b.get("sill", 1.0)
	var uc := (u0 + u1) * 0.5
	var d := _damage(uc, y + fh * 0.5)
	var dl := _damage(u0 - 0.6, y + fh * 0.5) > 0.3
	var dr := _damage(u1 + 0.6, y + fh * 0.5) > 0.3
	if d > 0.3:
		_open_cell(u0, u1, y, fh, d)
		return
	# Beam over the window and slab edge.
	_concrete(0.92)
	m.box_mm(Vector3(u0, y - 0.28, -0.22), Vector3(u1, y + 0.02, 0.0), 0.02)
	if d > 0.0:
		_concrete()
		m.torn(u0, y, u1, y + sill, -0.2, -0.03, dl, dr, false, true, 0.6)
		for k in m.rng.randi_range(3, 6):
			m.rebar_rod(Vector3(m.rf(u0 + 0.1, u1 - 0.1), y + sill * m.rf(0.4, 0.8), -0.1), Vector3(m.rf(-0.4, 0.4), 1.0, m.rf(0.0, 0.7)), m.rf(0.4, 1.0))
		m.use("rustmetal", Color(0.2, 0.18, 0.17, 0.9))
		for k in 2:
			var mu := lerpf(u0, u1, (k + 1) / 3.0)
			m.beam(Vector3(mu, y + fh - 0.28, -0.12), Vector3(mu + m.rf(-0.3, 0.3), y + fh - m.rf(0.5, 1.4), m.rf(-0.1, 0.3)), 0.05, 0.05)
		return
	# Sill panel: sometimes cracked loose, sometimes a sagging replacement.
	var r := m.rng.randf()
	_concrete(m.rf(0.92, 1.05))
	if r < 0.12:
		m.at(Vector3(uc, y + sill * 0.5, 0.0), 0.0, m.rf(0.0, 0.16), m.rf(-0.09, 0.09))
		m.torn(-(u1 - u0) * 0.5, -sill * 0.5, (u1 - u0) * 0.5, sill * 0.5, -0.12, 0.02, m.chance(0.5), m.chance(0.5), false, true, 0.35)
		m.pop()
	else:
		m.box_mm(Vector3(u0, y, -0.2), Vector3(u1, y + sill, -0.03 + m.rf(-0.015, 0.015)), 0.025)
		m.box_mm(Vector3(u0, y + sill - 0.07, -0.24), Vector3(u1, y + sill + 0.02, 0.04), 0.015)
	_window(u0, u1, y + sill + 0.02, y + fh - 0.28, int(b.get("panes", 3)), bool(b.get("transom", true)), float(b.get("broken", 0.6)))

## Metal-framed window recessed 12 cm into the wall.
func _window(u0: float, u1: float, y0: float, y1: float, panes: int, transom: bool, broken: float) -> void:
	var z := -0.13
	var fc := Color(0.17, 0.165, 0.16, 0.85)
	m.use("rustmetal", fc)
	var t := 0.055
	m.box_mm(Vector3(u0, y0, z - 0.04), Vector3(u1, y0 + t, z + 0.04))
	m.box_mm(Vector3(u0, y1 - t, z - 0.04), Vector3(u1, y1, z + 0.04))
	m.box_mm(Vector3(u0, y0, z - 0.04), Vector3(u0 + t, y1, z + 0.04))
	m.box_mm(Vector3(u1 - t, y0, z - 0.04), Vector3(u1, y1, z + 0.04))
	var ty := lerpf(y0, y1, 0.68)
	var board := m.rng.randf() < 0.06
	for k in panes:
		var a := lerpf(u0, u1, float(k) / panes) + t * 0.5
		var c := lerpf(u0, u1, float(k + 1) / panes) - t * 0.5
		m.use("rustmetal", fc)
		if k > 0:
			m.box_mm(Vector3(a - t * 0.95, y0, z - 0.035), Vector3(a, y1, z + 0.035))
		if transom:
			m.box_mm(Vector3(a, ty - t * 0.4, z - 0.03), Vector3(c, ty + t * 0.4, z + 0.03))
			_pane(a, c, ty, y1 - t, z, broken)
			_pane(a, c, y0 + t, ty, z, broken)
		else:
			_pane(a, c, y0 + t, y1 - t, z, broken)
	if board:
		for k in 4:
			var yy := lerpf(y0 + 0.2, y1 - 0.2, k / 3.0)
			p.plank(Vector3(u0 - 0.1, yy + m.rf(-0.1, 0.1), z + 0.09), Vector3(u1 + 0.1, yy + m.rf(-0.1, 0.1), z + 0.1), 0.2, Color(0.7, 0.6, 0.46))

func _pane(a: float, c: float, y0: float, y1: float, z: float, broken: float) -> void:
	var r := m.rng.randf()
	m.use("glass", GLASS_TINTS[m.rng.randi() % GLASS_TINTS.size()])
	if r > broken:
		m.quad(Vector3(a, y0, z), Vector3(c, y0, z), Vector3(c, y1, z), Vector3(a, y1, z))
		return
	if r > broken * 0.72:
		return
	_broken_pane(a, c, y0, y1, z)

## One big hole punched out of a pane: the glass that is left hangs on the frame in a few large, uneven pieces.
func _broken_pane(a: float, c: float, y0: float, y1: float, z: float) -> void:
	var w := c - a
	var h := y1 - y0
	var hc := Vector2(a + w * m.rf(0.3, 0.7), y0 + h * m.rf(0.4, 0.75))
	var n := 9
	var hole := PackedVector2Array()
	for k in n:
		var ang := TAU * (k + m.rf(-0.3, 0.3)) / n
		var rad := m.rf(0.16, 0.55) if k % 2 == 0 else m.rf(0.45, 1.0)
		hole.append(hc + Vector2(cos(ang) * w * 0.5 * rad * 1.25, sin(ang) * h * 0.5 * rad * 1.25))
	var corners := PackedVector2Array([Vector2(c, y1), Vector2(a, y1), Vector2(a, y0), Vector2(c, y0)])
	# Fan each hole edge out to the frame.
	for k in n:
		var q0 := hole[k]
		var q1 := hole[(k + 1) % n]
		var e0 := _to_rect(hc, q0, a, c, y0, y1)
		var e1 := _to_rect(hc, q1, a, c, y0, y1)
		q0 = Vector2(clampf(q0.x, a, c), clampf(q0.y, y0, y1))
		q1 = Vector2(clampf(q1.x, a, c), clampf(q1.y, y0, y1))
		if m.chance(0.16):
			continue
		m.tri(Vector3(q0.x, q0.y, z), Vector3(e0.x, e0.y, z), Vector3(e1.x, e1.y, z))
		m.tri(Vector3(q0.x, q0.y, z), Vector3(e1.x, e1.y, z), Vector3(q1.x, q1.y, z))
		for cr in corners:
			if absf(e0.x - e1.x) > 0.001 and absf(e0.y - e1.y) > 0.001 and (is_equal_approx(cr.x, e0.x) or is_equal_approx(cr.y, e0.y)) and (is_equal_approx(cr.x, e1.x) or is_equal_approx(cr.y, e1.y)):
				m.tri(Vector3(e0.x, e0.y, z), Vector3(cr.x, cr.y, z), Vector3(e1.x, e1.y, z))
				break

func _to_rect(o: Vector2, q: Vector2, a: float, c: float, y0: float, y1: float) -> Vector2:
	var d := (q - o).normalized()
	var t := 1e9
	if absf(d.x) > 1e-5:
		t = minf(t, ((c if d.x > 0.0 else a) - o.x) / d.x)
	if absf(d.y) > 1e-5:
		t = minf(t, ((y1 if d.y > 0.0 else y0) - o.y) / d.y)
	var r := o + d * t
	return Vector2(clampf(r.x, a, c), clampf(r.y, y0, y1))

## A bay whose wall is gone: torn slab edge, dangling rebar and cables, rubble on the floor.
func _open_cell(u0: float, u1: float, y: float, fh: float, d: float) -> void:
	var back := clampf((d - 0.3) * 2.0, 0.0, 1.0)
	m.use("concrete", Kit.shade(_tint, m.rf(0.75, 0.95)))
	m.push(Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(0, y, 0)))
	m.torn(u0 - 0.3, -m.rf(0.0, 0.35) + back * 0.5, u1 + 0.3, 1.6, -0.26, 0.01, false, false, true, false, 0.55, Color(0.5, 0.48, 0.44))
	m.pop()
	for k in m.rng.randi_range(3, 7):
		m.rebar_rod(Vector3(m.rf(u0, u1), y - m.rf(0.05, 0.22), -back * 0.5 - 0.15), Vector3(m.rf(-0.5, 0.5), m.rf(-0.5, 0.15), 1.0), m.rf(0.6, 1.6), 0.5)
	if m.chance(0.5):
		p.rubble(Vector3(lerpf(u0, u1, m.rf(0.3, 0.7)), y, -1.5), 0.9, 0.7, 0.5, 6, Kit.shade(_tint, 0.6))
	if m.chance(0.4):
		m.cable(Vector3(m.rf(u0, u1), y + fh - 0.3, -0.4), Vector3(m.rf(u0, u1), y + m.rf(0.0, 1.2), 0.1), 0.1, 0.018, 6)
	if m.chance(0.35):
		# A slab section folded down from the floor above.
		m.use("concrete", Kit.shade(_tint, 0.85))
		m.at(Vector3((u0 + u1) * 0.5 + m.rf(-0.5, 0.5), y + fh - 0.4, 0.0), 0.0, m.rf(0.15, 0.5), m.rf(-0.3, 0.3))
		m.torn(-m.rf(0.6, 1.2), -m.rf(0.8, 1.5), m.rf(0.6, 1.2), 0.1, -0.1, 0.1, true, true, true, false, 0.5)
		m.pop()

# ---------------------------------------------------------------- brick walls with punched windows

func _brick_cell(u: float, y: float, bw: float, fh: float, b: Dictionary, f: int) -> void:
	var ww: float = b.get("win_w", 1.15)
	var wh: float = b.get("win_h", 1.75)
	var sill := (fh - wh) * 0.45
	var uc := u + bw * 0.5
	var d := _damage(uc, y + fh * 0.5)
	if d > 0.3:
		_open_cell(u, u + bw, y, fh, d)
		return
	m.use("brick", Kit.shade(_tint, m.rf(0.95, 1.04)))
	var a := uc - ww * 0.5
	var c := uc + ww * 0.5
	var y0 := y + sill
	var y1 := y0 + wh
	if d > 0.02:
		var lt := _damage(u - 0.6, y + fh * 0.5) > 0.3
		var rt := _damage(u + bw + 0.6, y + fh * 0.5) > 0.3
		var up := _damage(uc, y + fh + 0.6) > 0.3
		var dn := _damage(uc, y - 0.6) > 0.3
		m.torn(u, y, u + bw, y0, -0.3, 0.0, lt, rt, dn, true, 0.5)
		if not lt:
			m.torn(u, y0, a, y + fh, -0.3, 0.0, false, true, false, up, 0.35)
		if not rt:
			m.torn(c, y0, u + bw, y + fh, -0.3, 0.0, true, false, false, up, 0.35)
		return
	m.quad(Vector3(u, y, 0), Vector3(u + bw, y, 0), Vector3(u + bw, y0, 0), Vector3(u, y0, 0))
	m.quad(Vector3(u, y1, 0), Vector3(u + bw, y1, 0), Vector3(u + bw, y + fh, 0), Vector3(u, y + fh, 0))
	m.quad(Vector3(u, y0, 0), Vector3(a, y0, 0), Vector3(a, y1, 0), Vector3(u, y1, 0))
	m.quad(Vector3(c, y0, 0), Vector3(u + bw, y0, 0), Vector3(u + bw, y1, 0), Vector3(c, y1, 0))
	# Reveals.
	m.use("brick", Kit.shade(_tint, 0.6))
	m.quad(Vector3(a, y0, 0), Vector3(a, y0, -0.3), Vector3(a, y1, -0.3), Vector3(a, y1, 0))
	m.quad(Vector3(c, y0, -0.3), Vector3(c, y0, 0), Vector3(c, y1, 0), Vector3(c, y1, -0.3))
	m.quad(Vector3(a, y1, 0), Vector3(a, y1, -0.3), Vector3(c, y1, -0.3), Vector3(c, y1, 0))
	m.use("concrete", Color(0.82, 0.78, 0.7))
	m.box_mm(Vector3(a - 0.1, y0 - 0.12, -0.3), Vector3(c + 0.1, y0, 0.09), 0.02)
	m.box_mm(Vector3(a - 0.12, y1, -0.1), Vector3(c + 0.12, y1 + 0.2, 0.04), 0.02)
	_window(a, c, y0, y1, 1 if ww < 1.4 else 2, true, float(b.get("broken", 0.55)))
	if f == 0:
		m.use("concrete", Kit.shade(Color(0.8, 0.76, 0.68), m.rf(0.9, 1.0)))
		m.box_mm(Vector3(u, y - 0.16, -0.1), Vector3(u + bw, y + 0.06, 0.1), 0.03)

func _cornice(w: float, top: float, b: Dictionary) -> void:
	var brick: bool = b.style == "brick"
	var x := 0.0
	while x < w - 0.01:
		var x2 := minf(x + m.rf(1.2, 2.6), w)
		var d := _damage((x + x2) * 0.5, top + 0.4)
		m.use("brick" if brick else "concrete", Kit.shade(_tint, m.rf(0.92, 1.05)))
		if d > 0.12:
			if d < 0.4:
				for k in 3:
					m.rebar_rod(Vector3(m.rf(x, x2), top - 0.1, -0.1), Vector3(m.rf(-0.3, 0.3), 1, m.rf(-0.3, 0.5)), m.rf(0.6, 1.5), 0.15)
		elif m.chance(0.28):
			m.torn(x, top, x2, top + 0.95, -0.22, 0.0, false, false, false, true, 0.6)
		else:
			m.box_mm(Vector3(x, top, -0.22), Vector3(x2, top + 0.9, 0.0), 0.02)
			m.use("concrete", Kit.shade(Color(0.85, 0.82, 0.75), m.rf(0.85, 1.0)))
			m.box_mm(Vector3(x, top + 0.86, -0.27), Vector3(x2, top + 0.99, 0.06), 0.025)
		x = x2
	if brick and _blobs.is_empty():
		m.use("concrete", Color(0.78, 0.74, 0.66))
		m.box_mm(Vector3(0, top - 0.3, -0.05), Vector3(w, top - 0.12, 0.22), 0.03)
		m.box_mm(Vector3(0, top - 0.12, -0.05), Vector3(w, top, 0.32), 0.03)
		var du := 0.2
		while du < w:
			m.box_mm(Vector3(du, top - 0.48, 0.0), Vector3(du + 0.14, top - 0.3, 0.16))
			du += 0.42

# ---------------------------------------------------------------- shopfronts

func _ground(w: float, n: int, bw: float, pw: float, gh: float, b: Dictionary, face: String) -> void:
	var wp := maxf(pw, 0.45)
	var nb := n
	var sw := bw
	if bw < 2.8:
		nb = maxi(roundi(w / 3.8), 1)
		sw = w / nb
	var mat := _wall_mat(b)
	for k in nb + 1:
		m.use(mat, Kit.shade(_tint, m.rf(0.9, 1.04)))
		var u := clampf(k * sw, wp * 0.5, w - wp * 0.5)
		m.box_mm(Vector3(u - wp * 0.5, 0, -0.4), Vector3(u + wp * 0.5, gh - 0.8, 0.18), 0.04)
		m.use("concrete", Color(0.66, 0.64, 0.6))
		m.box_mm(Vector3(u - wp * 0.5 - 0.05, 0, -0.1), Vector3(u + wp * 0.5 + 0.05, 0.45, 0.24), 0.04)
	# Fascia over the shops.
	m.use("concrete", Kit.shade(_tint, 0.95))
	var x := 0.0
	while x < w - 0.01:
		var x2 := minf(x + sw, w)
		if m.chance(0.15):
			m.torn(x, gh - 0.85, x2, gh + 0.02, -0.3, 0.14, false, false, true, false, 0.4)
		else:
			m.box_mm(Vector3(x, gh - 0.85, -0.3), Vector3(x2, gh + 0.02, 0.16), 0.03)
		x = x2
	m.box_mm(Vector3(0, gh - 0.06, -0.3), Vector3(w, gh + 0.1, 0.28), 0.03)
	var kinds: Array = (b.get("shops", {}) as Dictionary).get(face, [])
	for k in nb:
		var a := k * sw + wp * 0.5
		var c := (k + 1) * sw - wp * 0.5
		var kind: String = kinds[k % kinds.size()] if not kinds.is_empty() else ["shutter", "window", "dark", "boards", "door"][m.rng.randi() % 5]
		_shop(a, c, gh - 0.85, kind)
	for s: Array in (b.get("awnings", {}) as Dictionary).get(face, []):
		awning(s[0], s[1], s[2], s[3], s[4])

func _shop(a: float, c: float, h: float, kind: String) -> void:
	var w := c - a
	var fc := Color(0.2, 0.19, 0.18, 0.85)
	match kind:
		"shutter", "shutter_open":
			m.use("rustmetal", fc)
			m.box_mm(Vector3(a, 0, -0.35), Vector3(a + 0.08, h, -0.15))
			m.box_mm(Vector3(c - 0.08, 0, -0.35), Vector3(c, h, -0.15))
			m.box_mm(Vector3(a, h - 0.35, -0.45), Vector3(c, h, -0.1), 0.04)
			var y0 := 0.02 if kind == "shutter" else h * 0.55
			var col := Color(0.5, 0.52, 0.48, 0.2) if m.chance(0.6) else Color(0.5, 0.36, 0.28, 0.5)
			var y := y0
			var sag := m.rf(0.0, 0.12)
			while y < h - 0.36:
				m.use("paint", Kit.shade(col, m.rf(0.92, 1.04)))
				var bend := sag * sin((y - y0) / (h - y0) * PI)
				m.box(Vector3((a + c) * 0.5, y + 0.06, -0.26 + bend), Vector3(w - 0.12, 0.118, 0.05), 0.022)
				y += 0.12
			if kind == "shutter" and m.chance(0.5):
				m.use("decal", [Color(0.1, 0.55, 0.55), Color(0.6, 0.15, 0.12), Color(0.65, 0.6, 0.5)][m.rng.randi() % 3])
				for k in 4:
					var q := Vector2(a + w * m.rf(0.15, 0.6), m.rf(0.6, h * 0.6))
					m.beam(Vector3(q.x, q.y, -0.2 + sag), Vector3(q.x + m.rf(0.2, 0.9), q.y + m.rf(-0.5, 0.5), -0.2 + sag), 0.07, 0.01)
		"window", "lit":
			m.use("concrete", Kit.shade(_tint, 0.8))
			m.box_mm(Vector3(a, 0, -0.3), Vector3(c, 0.55, -0.05), 0.02)
			_window(a, c, 0.55, h, maxi(int(w / 1.2), 2), true, 0.7)
			m.use("wood", Color(0.35, 0.28, 0.2))
			m.box_mm(Vector3(a + 0.2, 0, -2.0), Vector3(c - 0.4, 1.0, -1.5), 0.02)
			for k in 3:
				m.box_mm(Vector3(a + 0.3, 0.6 + k * 0.6, -3.6), Vector3(c - 0.3, 0.64 + k * 0.6, -3.2))
			if kind == "lit":
				m.use("neon_dim", Color(1.0, 0.62, 0.28, 0.0))
				m.box_mm(Vector3(a + 0.4, h - 0.3, -1.6), Vector3(c - 0.4, h - 0.24, -1.4))
		"door":
			m.use("rustmetal", fc)
			m.box_mm(Vector3(a, 2.3, -0.3), Vector3(c, 2.4, -0.1))
			var dw := minf(1.1, w * 0.45)
			m.box_mm(Vector3(a + dw, 0, -0.3), Vector3(a + dw + 0.07, h, -0.1))
			m.at(Vector3(a + 0.04, 0, -0.2), m.rf(0.1, 1.1))
			m.use("paint", [Color(0.28, 0.4, 0.36, 0.8), Color(0.45, 0.2, 0.14, 0.8), Color(0.4, 0.38, 0.32, 0.8)][m.rng.randi() % 3])
			m.box(Vector3(dw * 0.5, 1.13, 0), Vector3(dw - 0.04, 2.24, 0.06), 0.012)
			m.use("glass", Color(0.04, 0.05, 0.055))
			m.box(Vector3(dw * 0.5, 1.6, 0), Vector3(dw * 0.62, 0.95, 0.07))
			m.pop()
			_window(a, c, 2.4, h, 3, false, 0.7)
			_window(a + dw + 0.07, c, 0.5, 2.3, 2, false, 0.6)
			m.use("concrete", Kit.shade(_tint, 0.8))
			m.box_mm(Vector3(a + dw + 0.07, 0, -0.3), Vector3(c, 0.5, -0.05), 0.02)
		"boards":
			m.use("rustmetal", fc)
			m.box_mm(Vector3(a, h - 0.08, -0.25), Vector3(c, h, -0.12))
			var x := a + 0.05
			while x < c - 0.1:
				var bw := m.rf(0.18, 0.3)
				if not m.chance(0.14):
					p.plank(Vector3(x + bw * 0.5, m.rf(0.0, 0.15), -0.16), Vector3(x + bw * 0.5 + m.rf(-0.06, 0.06), h - m.rf(0.0, 0.5), -0.16), bw, Color(0.74, 0.64, 0.5))
				x += bw + 0.015
			for k in 2:
				p.plank(Vector3(a, h * (0.3 + 0.38 * k) + m.rf(-0.15, 0.15), -0.12), Vector3(c, h * (0.3 + 0.38 * k) + m.rf(-0.15, 0.15), -0.12), 0.18, Color(0.6, 0.5, 0.4))
		"sheets":
			for k in 3:
				m.at(Vector3(a + w * (0.2 + 0.3 * k), m.rf(1.1, 1.5), -0.12 + 0.03 * k), 0.0, m.rf(-0.1, 0.02), m.rf(-0.14, 0.14))
				m.sheet(m.rf(0.9, 1.3), m.rf(2.1, 2.7), PLATE_COLORS[m.rng.randi() % PLATE_COLORS.size()])
				m.pop()
		_:
			# Gutted shop: just the dark room with wreckage in it.
			m.use("rustmetal", fc)
			m.beam(Vector3(lerpf(a, c, 0.4), h, -0.15), Vector3(lerpf(a, c, 0.55), 0.3, 0.1), 0.06, 0.06)
			p.rubble(Vector3((a + c) * 0.5, 0, -0.9), w * 0.4, 0.7, 0.6, 12, Kit.shade(_tint, 0.75))
			for k in 3:
				p.plank(Vector3(m.rf(a, c), 0.05, m.rf(-0.8, 0.4)), Vector3(m.rf(a, c), m.rf(0.5, 1.8), m.rf(-1.2, -0.4)), 0.16, Color(0.5, 0.4, 0.32))

## Awning centred at u, w wide, from height h, reaching d out. stripes: colour of the bands, or black for corrugated iron.
func awning(u: float, w: float, h: float, d: float, stripe: Color) -> void:
	var iron := stripe.r + stripe.g + stripe.b < 0.01
	m.use("rustmetal", Color(0.3, 0.27, 0.24, 0.9))
	for sd: float in [-0.5, 0.5]:
		m.beam(Vector3(u + sd * (w - 0.1), h, 0.16), Vector3(u + sd * (w - 0.1), h - d * 0.42, d + 0.16), 0.04, 0.05)
		m.beam(Vector3(u + sd * (w - 0.1), h - d * 0.8, 0.16), Vector3(u + sd * (w - 0.1), h - d * 0.42, d + 0.1), 0.03, 0.03)
		if iron:
			m.tube(PackedVector3Array([Vector3(u + sd * (w - 0.2), 0, d), Vector3(u + sd * (w - 0.2), h - d * 0.4, d)]), 0.035, 0.035, 6)
	if iron:
		var k := 0
		var x := -w * 0.5
		while x < w * 0.5 - 0.2:
			var sw := minf(m.rf(0.9, 1.3), w * 0.5 - x)
			m.push(Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0.42, -1).normalized(), Vector3(0, 1, 0.42).normalized()), Vector3(u + x + sw * 0.5, h - d * 0.2 + 0.03 + 0.02 * (k % 2), 0.2 + d * 0.5)))
			m.sheet(sw + 0.1, d * m.rf(1.08, 1.25), [Color(0.62, 0.34, 0.26), Color(0.6, 0.6, 0.56), Color(0.5, 0.54, 0.52)][m.rng.randi() % 3], 0.03)
			m.pop()
			x += sw
			k += 1
		return
	var ns := maxi(int(w / 0.32), 2)
	for k in ns:
		if m.chance(0.07):
			continue
		m.use("cloth", stripe if k % 2 == 0 else Color(0.8, 0.77, 0.68))
		var x0 := u - w * 0.5 + w * k / ns
		var x1 := u - w * 0.5 + w * (k + 1) / ns
		var pts := PackedVector3Array()
		for i in 3:
			var xx := lerpf(x0, x1, i / 2.0)
			for j in 7:
				var t := float(j) / 6.0
				var y := h - d * 0.42 * t - 0.09 * sin(t * PI) * (1.0 + 0.4 * sin(xx * 5.0))
				var z := 0.16 + d * t
				if j == 6:
					y = h - d * 0.42 - 0.24 - (0.1 if k % 3 == 0 else 0.0)
					z = 0.18 + d
				elif j == 5:
					y = h - d * 0.42
					z = 0.16 + d
				pts.append(Vector3(xx, y, z))
		m.patch(pts, 2, 6, Vector2.ONE, true)

# ---------------------------------------------------------------- dressing

func _sign(s: Array) -> void:
	var u: float = s[0]
	var y: float = s[1]
	var w: float = s[2]
	var h: float = s[3]
	var c: Color = s[4]
	var hang: bool = s[6] if s.size() > 6 else false
	var fl: bool = s[7] if s.size() > 7 else false
	if hang:
		# Blade sign on brackets, readable from up and down the street.
		m.use("rustmetal", Color(0.25, 0.23, 0.21, 0.8))
		for k: float in [-0.36, 0.36]:
			m.beam(Vector3(u, y + k * h, 0.0), Vector3(u, y + k * h, 0.35 + w), 0.05, 0.05)
		m.push(Transform3D(Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT), Vector3(u, y, 0.35 + w * 0.5)))
		p.neon_sign(w, h, c, s[5], fl, true)
		m.pop()
		lights.append({"pos": m.xf * Vector3(u + 0.7, y, 0.5 + w), "color": c, "energy": 2.2, "range": 9.0, "flicker": fl})
	else:
		m.use("rustmetal", Color(0.25, 0.23, 0.21, 0.8))
		for k: float in [-0.35, 0.35]:
			m.box(Vector3(u + k * w, y, 0.16), Vector3(0.06, h * 0.7, 0.24))
		m.at(Vector3(u, y, 0.36))
		p.neon_sign(w, h, c, s[5], fl)
		m.pop()
		lights.append({"pos": m.xf * Vector3(u, y - 0.4, 1.5), "color": c, "energy": 2.2, "range": 9.0, "flicker": fl})

## Ivy spilling down a wall from y1 to y0 around u: leaf clumps on wandering stems, thinning out towards the tips.
func ivy(u: float, y1: float, y0: float, hw: float) -> void:
	var stems := maxi(int(hw * 2.2), 2)
	for s in stems:
		var su := u + m.rf(-hw, hw)
		var y := y1 + m.rf(-0.4, 0.3)
		var end := lerpf(y1, y0, m.rf(0.35, 1.0))
		var pts := PackedVector3Array()
		while y > end:
			var t := (y1 - y) / maxf(y1 - y0, 0.1)
			pts.append(Vector3(su, y, 0.06))
			var sz := lerpf(1.0, 0.5, t) * m.rf(0.75, 1.25)
			m.use("ivy", Kit.shade(Color(1.0, 1.0, 0.85), m.rf(0.6, 1.1)))
			m.at(Vector3(su + m.rf(-0.15, 0.15), y, m.rf(0.1, 0.24)), m.rf(-0.5, 0.5), m.rf(-0.45, 0.1), m.rf(-1.2, 1.2))
			m.push(Transform3D(Basis.IDENTITY, Vector3(0, -sz * 0.5, 0)))
			m.card(sz, sz, Rect2(0, 0, 1, 1))
			m.pop()
			m.pop()
			y -= sz * 0.42
			su += m.rf(-0.22, 0.22)
		if pts.size() > 1:
			m.use("wood", Color(0.3, 0.26, 0.18))
			m.tube(pts, 0.025, 0.012, 4, false)

## Salvaged plates and corrugated sheets nailed over holes.
func plates(u: float, y: float, su: float, sv: float, n: int) -> void:
	for k in n:
		var c: Color = PLATE_COLORS[m.rng.randi() % PLATE_COLORS.size()]
		var w := m.rf(0.8, 1.6)
		var h := m.rf(0.9, 1.9)
		m.at(Vector3(u + m.rf(-su, su), y + m.rf(-sv, sv), 0.2 + 0.035 * (k % 6)), m.rf(-0.06, 0.06), m.rf(-0.05, 0.08), m.rf(-0.3, 0.3))
		if m.chance(0.55):
			m.sheet(w, h, c)
		else:
			m.use("paint", Color(c.r * 1.15, c.g * 1.15, c.b * 1.15, 0.8))
			m.box(Vector3.ZERO, Vector3(w, h, 0.025), 0.006)
			m.use("rustmetal", Color(0.3, 0.26, 0.22, 1.0))
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				m.box(Vector3(q.x * (w * 0.5 - 0.07), q.y * (h * 0.5 - 0.07), 0.015), Vector3(0.04, 0.04, 0.02))
		m.pop()

## Iron fire escape in facade space: platforms with railings and stairs between floors.
func fire_escape(u: float, gh: float, fh: float, floors: int, w: float = 3.0) -> void:
	var c := Color(0.22, 0.17, 0.14, 0.95)
	var d := 1.1
	for f in floors:
		var y := gh + f * fh + 0.15
		m.use("rustmetal", c)
		for k in 8:
			m.box(Vector3(u, y, 0.1 + d * (k + 0.5) / 8.0), Vector3(w, 0.03, 0.05))
		for sd: float in [-0.5, 0.0, 0.5]:
			m.box(Vector3(u + sd * w, y - 0.04, 0.05 + d * 0.5), Vector3(0.05, 0.06, d))
			m.beam(Vector3(u + sd * w, y - 0.75, 0.04), Vector3(u + sd * w, y - 0.05, d), 0.04, 0.04)
		for rail: float in [0.5, 1.0]:
			m.tube(PackedVector3Array([Vector3(u - w * 0.5, y + rail, 0.05), Vector3(u - w * 0.5, y + rail, d + 0.05)]), 0.018, 0.018, 5, false)
			m.tube(PackedVector3Array([Vector3(u - w * 0.5, y + rail, d + 0.05), Vector3(u + w * 0.5, y + rail, d + 0.05)]), 0.018, 0.018, 5, false)
			m.tube(PackedVector3Array([Vector3(u + w * 0.5, y + rail, d + 0.05), Vector3(u + w * 0.5, y + rail, 0.05)]), 0.018, 0.018, 5, false)
		for k in 13:
			m.box(Vector3(u - w * 0.5 + w * k / 12.0, y + 0.5, d + 0.05), Vector3(0.02, 1.0, 0.02))
		if f < floors - 1:
			var dir := 1.0 if f % 2 == 0 else -1.0
			var a := Vector3(u - dir * w * 0.36, y + 0.02, d * 0.62)
			var b := Vector3(u + dir * w * 0.36, y + fh, d * 0.62)
			for sd: float in [-0.26, 0.26]:
				m.beam(a + Vector3(0, 0, sd), b + Vector3(0, 0, sd), 0.03, 0.14)
				m.beam(a + Vector3(0, 0.85, sd), b + Vector3(0, 0.85, sd), 0.025, 0.025)
			for k in 11:
				m.box(a.lerp(b, (k + 0.5) / 11.0), Vector3(0.2, 0.025, 0.5))
	# Drop ladder.
	m.use("rustmetal", c)
	for sd: float in [-0.2, 0.2]:
		m.beam(Vector3(u + w * 0.3 + sd, gh + 1.1, d + 0.1), Vector3(u + w * 0.3 + sd, gh - 2.2, d + 0.1), 0.03, 0.04)
	for k in 10:
		m.box(Vector3(u + w * 0.3, gh + 0.9 - k * 0.32, d + 0.1), Vector3(0.4, 0.025, 0.025))

## Rooftop stair hut.
func roof_hut(pos: Vector3, w: float, h: float, d: float) -> void:
	m.use("concrete", Kit.shade(_tint, 0.95))
	m.at(pos)
	m.box(Vector3(0, h * 0.5, 0), Vector3(w, h, d), 0.04)
	m.box(Vector3(0, h + 0.06, 0), Vector3(w + 0.3, 0.14, d + 0.3), 0.03)
	m.use("paint", Color(0.35, 0.3, 0.26, 1.0))
	m.box(Vector3(0, 1.0, d * 0.5), Vector3(0.9, 2.0, 0.06), 0.015)
	m.pop()

# ---------------------------------------------------------------- far towers

## Curtain-wall tower drawn as a grid of window cells so bites can be taken out of it. Origin at ground centre.
## bites: [face 0..3, u 0..1, height, ru, rh]; lit: share of glowing windows; tx: metres per 8-window texture tile.
func skyscraper(w: float, d: float, h: float, tint: Color, bites: Array, lit: float = 0.0, tx: float = 12.0) -> void:
	var cell := 4.0
	var c := Color(tint.r, tint.g, tint.b, lit)
	var faces := [[Vector3(-w / 2, 0, d / 2), Vector3.RIGHT, w], [Vector3(w / 2, 0, d / 2), Vector3.FORWARD, d], [Vector3(w / 2, 0, -d / 2), Vector3.LEFT, w], [Vector3(-w / 2, 0, -d / 2), Vector3.BACK, d]]
	var ny := maxi(int(h / cell), 1)
	var ch := h / ny
	for fi in 4:
		var o: Vector3 = faces[fi][0]
		var dir: Vector3 = faces[fi][1]
		var l: float = faces[fi][2]
		var nx := maxi(int(l / cell), 1)
		var cw := l / nx
		for j in ny:
			for k in nx:
				var hurt := -1.0
				for b: Array in bites:
					if int(b[0]) != fi and int(b[0]) >= 0:
						continue
					var q := Vector2(((k + 0.5) / nx - float(b[1])) * l / float(b[3]), ((j + 0.5) * ch - float(b[2])) / float(b[4]))
					hurt = maxf(hurt, 1.0 - q.length() + m.rf(-0.22, 0.22))
				var a := o + dir * (k * cw) + Vector3(0, j * ch, 0)
				var e := a + dir * cw
				var up := Vector3(0, ch, 0)
				if hurt > 0.0:
					continue
				m.use("tower", c)
				m.quad_uv(a, e, e + up, a + up, Rect2(k * cw / tx, -(j + 1) * ch / tx, cw / tx, ch / tx))
	# Floor plates and columns show wherever the skin is gone.
	m.use("concrete", Color(0.13, 0.125, 0.12))
	if not bites.is_empty():
		for j in ny * 2:
			var y := j * ch * 0.5
			var keep := true
			for b: Array in bites:
				if absf(y - float(b[2])) < float(b[4]) * 1.2:
					keep = false
			if not keep:
				m.box(Vector3(m.rf(-0.4, 0.4), y, m.rf(-0.4, 0.4)), Vector3(w - 1.2 - m.rf(0, 1.4), 0.35, d - 1.2 - m.rf(0, 1.4)))
		m.use("rustmetal", Color(0.22, 0.17, 0.15))
		for sx in 4:
			for sz in 3:
				m.box(Vector3((sx / 3.0 - 0.5) * (w - 2.5), h * 0.5, (sz / 2.0 - 0.5) * (d - 2.5)), Vector3(0.5, h, 0.5))
		m.use("rubber", Color(0.01, 0.01, 0.012))
		m.box(Vector3(0, h * 0.5, 0), Vector3(w * 0.7, h, d * 0.7))
	# Crown.
	m.use("concrete", Kit.shade(tint, 0.8))
	m.box(Vector3(0, h + 0.5, 0), Vector3(w + 0.4, 1.0, d + 0.4), 0.1)
	m.box(Vector3(w * 0.1, h + 2.4, 0), Vector3(w * 0.5, 3.2, d * 0.5), 0.1)
	m.use("rustmetal", Color(0.2, 0.18, 0.17))
	for k in 3:
		var hh := m.rf(4.0, 12.0)
		m.tube(PackedVector3Array([Vector3(m.rf(-0.3, 0.3) * w, h + 1, m.rf(-0.3, 0.3) * d), Vector3(m.rf(-0.3, 0.3) * w, h + hh, m.rf(-0.3, 0.3) * d)]), 0.14, 0.05, 5, false)
