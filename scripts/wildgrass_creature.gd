extends Node3D
## One creature of the Wildgrass Car, built in code: rounded lofted bodies, tapering tubes and puffed fins, painted with
## vertex colours and drawn with a soft cel shader plus an ink outline (assets/wildgrass_car/shaders/creature_*.gdshader).
## Five kinds, one per element. Every kind is its own design; DATA holds its name, element, moves and the totem it becomes.
## The model faces +Z with its feet on y = 0. Ears, tails, wings and the like are separate parts that sway by themselves;
## the battle and the summon scripts drive the rest through hop() / flinch() / set_charge() / faint() / vanish().

const SH := "res://assets/wildgrass_car/shaders/"
const KINDS: Array[String] = ["cinderam", "drizzotter", "turfadillo", "rimeowl", "sporetoad"]
const DATA := {
	"cinderam": {"name": "CINDERAM", "element": "Fire", "color": Color(1.0, 0.5, 0.15), "line": Color(0.12, 0.07, 0.07), "height": 1.2,
		"basic": "HEADBUTT", "signature": "KILN BURST", "charge": "%s stokes the kiln in its wool.", "totem": "creature_cinderam"},
	"drizzotter": {"name": "DRIZZOTTER", "element": "Water", "color": Color(0.35, 0.8, 1.0), "line": Color(0.07, 0.13, 0.2), "height": 1.3,
		"basic": "TAIL SLAP", "signature": "RAIN LASH", "charge": "%s spins the drop on its tail faster and faster.", "totem": "creature_drizzotter"},
	"turfadillo": {"name": "TURFADILLO", "element": "Earth", "color": Color(0.2, 0.62, 0.24), "line": Color(0.13, 0.1, 0.06), "height": 0.9,
		"basic": "SHOULDER ROLL", "signature": "BOULDER DROP", "charge": "%s curls up tight and starts to rock.", "totem": "creature_turfadillo"},
	"rimeowl": {"name": "RIMEOWL", "element": "Frozen", "color": Color(0.6, 0.92, 1.0), "line": Color(0.1, 0.14, 0.24), "height": 1.3,
		"basic": "WING BUFFET", "signature": "WHITEOUT", "charge": "%s draws the cold in under its wings.", "totem": "creature_rimeowl"},
	"sporetoad": {"name": "SPORETOAD", "element": "Poison", "color": Color(0.45, 1.0, 0.15), "line": Color(0.1, 0.07, 0.14), "height": 0.95,
		"basic": "TONGUE SNAP", "signature": "SPORE VEIL", "charge": "%s swells. Its cap begins to smoke.", "totem": "creature_sporetoad"},
}

## Triangle soup with smooth normals and vertex colours. Alpha below 1 = glowing.
class Geo:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()

	func blob(center: Vector3, r: Vector3, col: Color, b: Basis = Basis.IDENTITY, segs: int = 20, rings: int = 12) -> void:
		var start := v.size()
		for i in rings + 1:
			var phi := PI * float(i) / rings
			for j in segs + 1:
				var th := TAU * float(j) / segs
				var p := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
				v.append(center + b * (p * r))
				n.append((b * (p / r)).normalized())
				c.append(col)
		for i in rings:
			for j in segs:
				var a := start + i * (segs + 1) + j
				var d := a + segs + 1
				ix.append_array(PackedInt32Array([a, d + 1, a + 1, a, d, d + 1]))

	## A round tube through pts. radii and cols have one entry per point; a radius near 0 closes that end to a point.
	func tube(pts: Array, radii: Array, cols: Array, sides: int = 10) -> void:
		var start := v.size()
		var x := Vector3.ZERO
		for i in pts.size():
			var p: Vector3 = pts[i]
			var t: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
			if i == 0:
				x = t.cross(Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT).normalized()
			else:
				x = (x - t * x.dot(t)).normalized()
			var y := t.cross(x)
			var col: Color = cols[mini(i, cols.size() - 1)]
			for j in sides + 1:
				var a := TAU * float(j) / sides
				var o := x * cos(a) + y * sin(a)
				v.append(p + o * float(radii[i]))
				n.append(o)
				c.append(col)
		for i in pts.size() - 1:
			for j in sides:
				var a := start + i * (sides + 1) + j
				var d := a + sides + 1
				ix.append_array(PackedInt32Array([a, d + 1, a + 1, a, d, d + 1]))
		for e in 2: # flat caps where an end is still open
			var at := 0 if e == 0 else pts.size() - 1
			if float(radii[at]) < 0.004:
				continue
			var t: Vector3 = ((pts[1] as Vector3) - (pts[0] as Vector3)).normalized() if e == 0 else ((pts[at] as Vector3) - (pts[at - 1] as Vector3)).normalized()
			var ci := v.size()
			v.append(pts[at])
			n.append(-t if e == 0 else t)
			c.append(cols[mini(at, cols.size() - 1)])
			for j in sides:
				var a := start + at * (sides + 1) + j
				if e == 0:
					ix.append_array(PackedInt32Array([ci, a + 1, a]))
				else:
					ix.append_array(PackedInt32Array([ci, a, a + 1]))

	## A puffed, leaf-like sheet: `outline` (in the sheet's own XY plane, wound round its middle) swells to `thick` at the centre.
	func fin(outline: PackedVector2Array, xf: Transform3D, thick: float, col: Color, edge_col: Color) -> void:
		var area := 0.0
		for i in outline.size():
			var p0 := outline[i]
			var p1 := outline[(i + 1) % outline.size()]
			area += p0.x * p1.y - p1.x * p0.y
		if area < 0.0: # always wound counter-clockwise, whichever way it was written
			outline = outline.duplicate()
			outline.reverse()
		var mid := Vector2.ZERO
		for p in outline:
			mid += p
		mid /= float(outline.size())
		var cnt := outline.size()
		var start := v.size()
		for p in outline: # rim
			var o := (p - mid).normalized()
			v.append(xf * Vector3(p.x, p.y, 0.0))
			n.append((xf.basis * Vector3(o.x, o.y, 0.0)).normalized())
			c.append(edge_col)
		for side in 2:
			var sg := 1.0 if side == 0 else -1.0
			for p in outline: # inner ring
				var q := mid.lerp(p, 0.55)
				var o := (p - mid).normalized()
				v.append(xf * Vector3(q.x, q.y, sg * thick * 0.8))
				n.append((xf.basis * Vector3(o.x * 0.45, o.y * 0.45, sg)).normalized())
				c.append(col.lerp(edge_col, 0.35))
			v.append(xf * Vector3(mid.x, mid.y, sg * thick))
			n.append((xf.basis * Vector3(0, 0, sg)).normalized())
			c.append(col)
		var front := start + cnt
		var fc := front + cnt
		var back := fc + 1
		var bc := back + cnt
		for i in cnt:
			var j := (i + 1) % cnt
			ix.append_array(PackedInt32Array([start + i, front + j, start + j, start + i, front + i, front + j, front + i, fc, front + j]))
			ix.append_array(PackedInt32Array([start + i, start + j, back + j, start + i, back + j, back + i, back + i, back + j, bc]))

	func mesh() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = ix
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m

@export var outline_width: float = 0.02
@export var idle_sway: float = 1.0

var kind: String = "cinderam"
var mat: ShaderMaterial
var line: ShaderMaterial
var rig: Node3D
var parts: Dictionary = {}
## While false the creature holds still (the battle freezes it during the capture).
var animate: bool = true
var charge: float = 0.0
var t: float = 0.0
var _wob: Array = []
var _blink_at: float = 2.0
var _pose_tw: Tween
var _hover: float = 0.0
var _charge_on: bool = false

static func info(kind_id: String) -> Dictionary:
	return DATA.get(kind_id, DATA["cinderam"])

func setup(kind_id: String) -> void:
	kind = kind_id if DATA.has(kind_id) else "cinderam"
	mat = ShaderMaterial.new()
	mat.shader = load(SH + "creature_toon.gdshader")
	line = ShaderMaterial.new()
	line.shader = load(SH + "creature_outline.gdshader")
	line.set_shader_parameter("width", outline_width)
	line.set_shader_parameter("line_col", info(kind)["line"])
	mat.next_pass = line
	rig = Node3D.new()
	rig.name = "Rig"
	add_child(rig)
	t = randf() * 10.0
	call("_build_" + kind)

func display_name() -> String:
	return str(info(kind)["name"])

func element() -> String:
	return str(info(kind)["element"])

func height() -> float:
	return float(info(kind)["height"]) * scale.y

func center() -> Vector3:
	return global_position + Vector3(0.0, height() * 0.5, 0.0)

# ---------------------------------------------------------------- parts

func _part(nm: String, g: Geo, pivot: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = g.mesh()
	mi.material_override = mat
	mi.position = pivot
	(parent if parent != null else rig).add_child(mi)
	parts[nm] = mi
	return mi

func _wobble(node: Node3D, amp: Vector3, freq: float, phase: float = 0.0) -> void:
	_wob.append([node, node.rotation, amp, freq, phase])

## A dark, glossy eye with a highlight, on a face that looks along +Z.
func _eye(g: Geo, at: Vector3, r: Vector3, hl: float = 0.34) -> void:
	g.blob(at, r, Color(0.07, 0.06, 0.1), Basis.IDENTITY, 12, 8)
	var sx := -signf(at.x) if absf(at.x) > 0.001 else 1.0
	g.blob(at + Vector3(sx * r.x * 0.3, r.y * 0.38, r.z * 0.75), Vector3(r.x, r.x, r.x) * hl, Color(1, 1, 1, 0.1), Basis.IDENTITY, 8, 6)

func _eyes_part(g: Geo, pivot: Vector3, parent: Node3D) -> void:
	_part("Eyes", g, pivot, parent)

func _build_cinderam() -> void:
	var coal := Color(0.24, 0.21, 0.24)
	var wool := Color(0.42, 0.37, 0.4)
	var cream := Color(0.95, 0.86, 0.72)
	var ember := Color(1.0, 0.5, 0.14, 0.25)
	var g := Geo.new()
	g.blob(Vector3(0, 0.62, 0), Vector3(0.48, 0.4, 0.58), coal, Basis.IDENTITY, 24, 14)
	var r := RandomNumberGenerator.new()
	r.seed = 11
	for i in 16: # wool tufts over the back and flanks
		var a := TAU * float(i) / 16.0 + r.randf_range(-0.2, 0.2)
		var up := r.randf_range(0.15, 1.0)
		var p := Vector3(cos(a) * 0.4 * (1.0 - up * 0.45), 0.62 + up * 0.3, sin(a) * 0.5 * (1.0 - up * 0.3))
		g.blob(p, Vector3.ONE * r.randf_range(0.15, 0.21), wool if i % 3 != 0 else coal.lightened(0.05), Basis.IDENTITY, 12, 8)
	for i in 6: # embers glowing between the tufts
		var a := TAU * float(i) / 6.0 + 0.5
		g.blob(Vector3(cos(a) * 0.43, 0.66 + 0.12 * sin(a * 2.0), sin(a) * 0.5), Vector3(0.07, 0.09, 0.07), ember, Basis.IDENTITY, 8, 6)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			g.tube([Vector3(sx * 0.25, 0.42, sz * 0.32), Vector3(sx * 0.27, 0.2, sz * 0.33), Vector3(sx * 0.27, 0.05, sz * 0.34)], [0.11, 0.09, 0.085], [coal.darkened(0.25)], 10)
			g.blob(Vector3(sx * 0.27, 0.05, sz * 0.35), Vector3(0.1, 0.06, 0.115), Color(0.95, 0.42, 0.12, 0.6), Basis.IDENTITY, 10, 6)
	_part("Body", g, Vector3.ZERO)
	# head: cream face in a wool hood, coal horns curling to glowing tips
	var h := Geo.new()
	h.blob(Vector3(0, 0.1, -0.02), Vector3(0.31, 0.27, 0.27), wool, Basis.IDENTITY, 18, 12)
	h.blob(Vector3(0, 0.02, 0.1), Vector3(0.25, 0.24, 0.23), cream, Basis.IDENTITY, 20, 12)
	h.blob(Vector3(0, -0.07, 0.28), Vector3(0.13, 0.1, 0.1), Color(0.86, 0.72, 0.6), Basis.IDENTITY, 12, 8)
	h.blob(Vector3(0, -0.04, 0.37), Vector3(0.045, 0.03, 0.025), Color(0.2, 0.13, 0.13), Basis.IDENTITY, 8, 6)
	for sx in [-1.0, 1.0]:
		h.blob(Vector3(sx * 0.18, -0.04, 0.26), Vector3(0.05, 0.035, 0.02), Color(1.0, 0.55, 0.4), Basis.IDENTITY, 8, 6)
		var pts: Array = []
		var rad: Array = []
		var cols: Array = []
		for k in 12:
			var u := float(k) / 11.0
			var a := -0.9 + u * 5.2
			var rr := 0.25 * (1.0 - u * 0.5)
			pts.append(Vector3(sx * (0.3 + 0.24 * u), 0.12 + cos(a) * rr - 0.04 * u, -0.08 - sin(a) * rr))
			rad.append(lerpf(0.1, 0.012, u))
			cols.append(Color(0.62, 0.5, 0.42).lerp(Color(1.0, 0.56, 0.14, 0.3), smoothstep(0.35, 0.95, u)))
		h.tube(pts, rad, cols, 10)
	var head := _part("Head", h, Vector3(0, 0.8, 0.5))
	_wobble(head, Vector3(0.05, 0.06, 0.03), 1.3)
	var e := Geo.new()
	for sx in [-1.0, 1.0]:
		_eye(e, Vector3(sx * 0.115, 0.07, 0.295), Vector3(0.042, 0.058, 0.03))
	_eyes_part(e, Vector3.ZERO, head)
	for sx in [-1.0, 1.0]:
		var ear := Geo.new()
		ear.blob(Vector3(sx * 0.09, 0, 0), Vector3(0.11, 0.045, 0.065), cream.darkened(0.12), Basis(Vector3(0, 0, 1), sx * -0.35), 10, 8)
		var en := _part("EarL" if sx < 0.0 else "EarR", ear, Vector3(sx * 0.2, 0.02, 0.06), head)
		_wobble(en, Vector3(0, 0, 0.18), 2.1, sx)
	var tl := Geo.new()
	tl.tube([Vector3(0, 0, 0), Vector3(0, 0.12, -0.1), Vector3(0, 0.3, -0.12), Vector3(0, 0.46, -0.08)], [0.05, 0.13, 0.1, 0.0], [Color(1.0, 0.42, 0.1, 0.2), Color(1.0, 0.55, 0.12, 0.1), Color(1.0, 0.8, 0.3, 0.0)], 10)
	tl.blob(Vector3(0, 0.16, -0.1), Vector3(0.06, 0.1, 0.06), Color(1.0, 0.92, 0.55, 0.0), Basis.IDENTITY, 8, 6)
	var tail := _part("Tail", tl, Vector3(0, 0.74, -0.56))
	_wobble(tail, Vector3(0.12, 0.0, 0.2), 5.5)

func _build_drizzotter() -> void:
	var teal := Color(0.26, 0.6, 0.74)
	var deep := Color(0.18, 0.44, 0.6)
	var cream := Color(0.96, 0.94, 0.84)
	var drop := Color(0.36, 0.86, 1.0, 0.55)
	var g := Geo.new()
	g.blob(Vector3(0, 0.56, 0), Vector3(0.255, 0.46, 0.24), teal, Basis.IDENTITY, 24, 14)
	g.blob(Vector3(0, 0.52, 0.07), Vector3(0.19, 0.36, 0.195), cream, Basis.IDENTITY, 20, 12)
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.17, 0.09, 0.07), Vector3(0.13, 0.09, 0.19), deep, Basis.IDENTITY, 12, 8)
		for k in 3:
			g.blob(Vector3(sx * 0.17 + (k - 1) * 0.07, 0.05, 0.25), Vector3(0.035, 0.03, 0.04), cream, Basis.IDENTITY, 6, 5)
	for k in 9: # a collar of water beads
		var a := TAU * float(k) / 9.0
		g.blob(Vector3(cos(a) * 0.23, 0.95 + 0.02 * sin(a * 3.0), sin(a) * 0.21 + 0.01), Vector3(0.06, 0.07, 0.06), drop, Basis.IDENTITY, 8, 6)
	_part("Body", g, Vector3.ZERO)
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		ar.tube([Vector3(0, 0, 0), Vector3(sx * 0.07, -0.16, 0.08), Vector3(sx * 0.03, -0.3, 0.17)], [0.08, 0.07, 0.06], [teal], 10)
		ar.blob(Vector3(sx * 0.03, -0.32, 0.19), Vector3(0.065, 0.06, 0.07), cream, Basis.IDENTITY, 10, 6)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.23, 0.78, 0.04))
		_wobble(arm, Vector3(0.12, 0, 0.05), 1.7, sx * 1.2)
	var h := Geo.new()
	h.blob(Vector3(0, 0.2, 0.02), Vector3(0.31, 0.215, 0.27), teal, Basis.IDENTITY, 22, 14) # broad, flat otter head
	h.blob(Vector3(0, 0.12, 0.17), Vector3(0.21, 0.115, 0.14), cream, Basis.IDENTITY, 14, 10)
	h.blob(Vector3(0, 0.185, 0.3), Vector3(0.045, 0.032, 0.03), Color(0.16, 0.2, 0.3), Basis.IDENTITY, 8, 6)
	h.tube([Vector3(0, 0.36, 0.1), Vector3(0, 0.5, 0.06), Vector3(0.03, 0.6, 0.0)], [0.02, 0.075, 0.0], [drop], 8) # the drop on its brow
	for sx in [-1.0, 1.0]:
		h.blob(Vector3(sx * 0.275, 0.31, -0.04), Vector3(0.05, 0.05, 0.035), deep, Basis.IDENTITY, 10, 8) # small ears set low on the sides
		h.blob(Vector3(sx * 0.28, 0.31, -0.015), Vector3(0.028, 0.03, 0.02), Color(1.0, 0.72, 0.7), Basis.IDENTITY, 8, 6)
		for w in 3: # whiskers
			h.tube([Vector3(sx * 0.15, 0.115, 0.27), Vector3(sx * 0.29, 0.1 + 0.035 * w, 0.25), Vector3(sx * 0.4, 0.075 + 0.06 * w, 0.17)], [0.008, 0.007, 0.0], [cream], 5)
		for k in 2:
			h.blob(Vector3(sx * (0.12 + 0.04 * k), 0.11 + 0.03 * k, 0.27 - 0.02 * k), Vector3.ONE * 0.012, deep.darkened(0.3), Basis.IDENTITY, 6, 4)
	var head := _part("Head", h, Vector3(0, 0.96, 0))
	_wobble(head, Vector3(0.04, 0.1, 0.05), 1.1)
	var e := Geo.new()
	for sx in [-1.0, 1.0]:
		_eye(e, Vector3(sx * 0.125, 0.25, 0.235), Vector3(0.042, 0.055, 0.03))
	_eyes_part(e, Vector3.ZERO, head)
	var tl := Geo.new()
	# a thick rudder tail that sweeps round to one side, the drop riding on its tip
	tl.tube([Vector3(0, 0, 0), Vector3(0.1, -0.08, -0.24), Vector3(0.32, -0.04, -0.34), Vector3(0.5, 0.12, -0.24), Vector3(0.56, 0.34, -0.14)], [0.14, 0.13, 0.11, 0.09, 0.07], [deep, teal], 12)
	tl.tube([Vector3(0.56, 0.34, -0.14), Vector3(0.57, 0.46, -0.12), Vector3(0.58, 0.62, -0.1), Vector3(0.6, 0.78, -0.08)], [0.07, 0.17, 0.14, 0.0], [drop], 12)
	tl.blob(Vector3(0.53, 0.56, -0.02), Vector3(0.04, 0.06, 0.03), Color(1, 1, 1, 0.0), Basis.IDENTITY, 6, 5)
	var tail := _part("Tail", tl, Vector3(0, 0.22, -0.2))
	_wobble(tail, Vector3(0.06, 0.22, 0.0), 1.5)

func _build_turfadillo() -> void:
	var stone := Color(0.66, 0.58, 0.44)
	var dark := Color(0.5, 0.43, 0.32)
	var hide := Color(0.86, 0.76, 0.6)
	var moss := Color(0.14, 0.42, 0.16)
	var g := Geo.new()
	g.blob(Vector3(0, 0.34, 0), Vector3(0.38, 0.26, 0.54), hide, Basis.IDENTITY, 20, 12)
	for k in 6: # banded shell plates
		var u := float(k) / 5.0
		var z := lerpf(-0.44, 0.4, u)
		var arch := sin(u * PI)
		g.blob(Vector3(0, 0.44 + 0.07 * arch, z), Vector3(0.36 + 0.1 * arch, 0.3 + 0.08 * arch, 0.15), stone if k % 2 == 0 else dark, Basis.IDENTITY, 20, 10)
	for k in 7: # moss and grass along the spine
		var u := float(k) / 6.0
		var z := lerpf(-0.42, 0.36, u)
		var top := 0.76 + 0.14 * sin(u * PI)
		g.blob(Vector3(0, top - 0.02, z), Vector3(0.09, 0.05, 0.09), moss, Basis.IDENTITY, 8, 6)
		for b in 3:
			var lean := (b - 1) * 0.11
			g.tube([Vector3(lean * 0.3, top, z), Vector3(lean, top + 0.13, z + 0.02 * (k % 3 - 1)), Vector3(lean * 1.8, top + 0.2 + 0.05 * (k % 2), z)], [0.028, 0.022, 0.0], [moss, Color(0.3, 0.6, 0.2)], 5)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			g.tube([Vector3(sx * 0.27, 0.3, sz * 0.33), Vector3(sx * 0.3, 0.12, sz * 0.35), Vector3(sx * 0.3, 0.04, sz * 0.36)], [0.1, 0.085, 0.08], [hide.darkened(0.12)], 9)
			for c3 in 3:
				g.tube([Vector3(sx * 0.3 + (c3 - 1) * 0.055, 0.04, sz * 0.36 + 0.06), Vector3(sx * 0.3 + (c3 - 1) * 0.065, 0.015, sz * 0.36 + 0.15)], [0.025, 0.0], [Color(0.96, 0.93, 0.82)], 5)
	_part("Body", g, Vector3.ZERO)
	var h := Geo.new()
	h.blob(Vector3(0, 0.03, 0.1), Vector3(0.2, 0.18, 0.23), hide, Basis.IDENTITY, 16, 10)
	h.tube([Vector3(0, 0.0, 0.2), Vector3(0, -0.04, 0.36), Vector3(0, -0.06, 0.47)], [0.13, 0.09, 0.06], [hide, hide.darkened(0.08)], 10)
	h.blob(Vector3(0, -0.06, 0.48), Vector3(0.055, 0.045, 0.04), Color(0.25, 0.17, 0.15), Basis.IDENTITY, 8, 6)
	h.blob(Vector3(0, 0.14, 0.06), Vector3(0.17, 0.09, 0.19), dark, Basis.IDENTITY, 14, 8)
	var head := _part("Head", h, Vector3(0, 0.42, 0.52))
	_wobble(head, Vector3(0.07, 0.08, 0.0), 1.0)
	var e := Geo.new()
	for sx in [-1.0, 1.0]:
		_eye(e, Vector3(sx * 0.125, 0.07, 0.24), Vector3(0.035, 0.045, 0.025))
	_eyes_part(e, Vector3.ZERO, head)
	for sx in [-1.0, 1.0]:
		var ear := Geo.new()
		var ol := PackedVector2Array([Vector2(0, 0), Vector2(0.07, 0.08), Vector2(0.06, 0.2), Vector2(0.0, 0.3), Vector2(-0.06, 0.2), Vector2(-0.07, 0.08)])
		ear.fin(ol, Transform3D(Basis(Vector3.UP, sx * 0.5), Vector3.ZERO), 0.025, Color(0.98, 0.72, 0.66), hide.darkened(0.1))
		var en := _part("EarL" if sx < 0.0 else "EarR", ear, Vector3(sx * 0.12, 0.16, 0.0), head)
		en.rotation = Vector3(-0.25, 0, sx * -0.35)
		_wobble(en, Vector3(0.1, 0, 0.12), 2.6, sx)
	var tl := Geo.new()
	tl.tube([Vector3(0, 0, 0), Vector3(0, -0.06, -0.2), Vector3(0, -0.16, -0.38), Vector3(0, -0.24, -0.52)], [0.1, 0.075, 0.05, 0.0], [dark, stone], 9)
	for k in 3:
		tl.blob(Vector3(0, -0.03 - 0.055 * k, -0.1 - 0.12 * k), Vector3(0.1 - 0.02 * k, 0.1 - 0.02 * k, 0.03), stone, Basis(Vector3.RIGHT, 0.35), 10, 6)
	var tail := _part("Tail", tl, Vector3(0, 0.42, -0.56))
	_wobble(tail, Vector3(0.0, 0.25, 0.0), 1.9)

func _build_rimeowl() -> void:
	var snow := Color(0.88, 0.94, 1.0)
	var ice := Color(0.6, 0.82, 0.98)
	var deep := Color(0.36, 0.56, 0.86)
	var beak := Color(0.99, 0.76, 0.3)
	var shard := Color(0.7, 0.95, 1.0, 0.45)
	var g := Geo.new()
	g.blob(Vector3(0, 0.55, 0), Vector3(0.4, 0.48, 0.36), snow, Basis.IDENTITY, 24, 16)
	g.blob(Vector3(0, 0.44, 0.13), Vector3(0.29, 0.31, 0.25), ice, Basis.IDENTITY, 18, 12)
	for k in 3: # frost chevrons on the chest
		for sx in [-1.0, 1.0]:
			g.blob(Vector3(sx * 0.07, 0.52 - 0.11 * k, 0.375 - 0.012 * k * k), Vector3(0.075, 0.018, 0.02), deep, Basis(Vector3(0, 0, 1), sx * -0.5), 8, 5)
	g.blob(Vector3(0, 0.76, 0.24), Vector3(0.31, 0.25, 0.13), Color(0.98, 0.99, 1.0), Basis.IDENTITY, 20, 10)
	g.tube([Vector3(0, 0.7, 0.35), Vector3(0, 0.66, 0.42), Vector3(0, 0.6, 0.44)], [0.05, 0.04, 0.0], [beak], 8)
	for sx in [-1.0, 1.0]:
		g.tube([Vector3(sx * 0.2, 0.93, 0.04), Vector3(sx * 0.27, 1.1, 0.02), Vector3(sx * 0.36, 1.3, -0.02)], [0.085, 0.06, 0.0], [snow, shard], 8) # icicle tufts
		g.blob(Vector3(sx * 0.13, 0.06, 0.08), Vector3(0.1, 0.06, 0.12), beak, Basis.IDENTITY, 10, 6)
		for c3 in 3:
			g.tube([Vector3(sx * 0.13 + (c3 - 1) * 0.06, 0.05, 0.16), Vector3(sx * 0.13 + (c3 - 1) * 0.075, 0.015, 0.26)], [0.028, 0.0], [beak.darkened(0.1)], 5)
	g.fin(PackedVector2Array([Vector2(0, 0), Vector2(0.14, -0.1), Vector2(0.1, -0.3), Vector2(0, -0.36), Vector2(-0.1, -0.3), Vector2(-0.14, -0.1)]),
		Transform3D(Basis(Vector3.RIGHT, 1.0), Vector3(0, 0.3, -0.3)), 0.03, ice, deep)
	_part("Body", g, Vector3.ZERO)
	var e := Geo.new()
	for sx in [-1.0, 1.0]:
		e.blob(Vector3(sx * 0.135, 0.78, 0.345), Vector3(0.095, 0.1, 0.035), Color(0.4, 0.86, 1.0, 0.75), Basis.IDENTITY, 14, 8)
		_eye(e, Vector3(sx * 0.135, 0.78, 0.365), Vector3(0.052, 0.058, 0.025), 0.4)
	_eyes_part(e, Vector3.ZERO, rig)
	for sx in [-1.0, 1.0]:
		var w := Geo.new()
		var ol := PackedVector2Array([Vector2(0, 0.06), Vector2(sx * 0.2, 0.1), Vector2(sx * 0.42, 0.0), Vector2(sx * 0.56, -0.2), Vector2(sx * 0.42, -0.26), Vector2(sx * 0.3, -0.36), Vector2(sx * 0.16, -0.32), Vector2(sx * 0.05, -0.38), Vector2(0, -0.2)])
		w.fin(ol, Transform3D.IDENTITY, 0.045, snow, deep)
		var wing := _part("WingL" if sx < 0.0 else "WingR", w, Vector3(sx * 0.34, 0.7, -0.02))
		wing.rotation = Vector3(0, sx * -0.3, sx * -0.5)
		_wobble(wing, Vector3(0, 0.1, 0.42), 6.5, 0.0 if sx < 0.0 else PI)
	_hover = 0.16

func _build_sporetoad() -> void:
	var skin := Color(0.33, 0.27, 0.45)
	var darkskin := Color(0.24, 0.19, 0.35)
	var belly := Color(0.82, 0.76, 0.88)
	var neon := Color(0.45, 1.0, 0.12, 0.25)
	var capc := Color(0.66, 0.24, 0.6)
	var g := Geo.new()
	g.blob(Vector3(0, 0.36, 0), Vector3(0.5, 0.34, 0.45), skin, Basis.IDENTITY, 24, 14)
	g.blob(Vector3(0, 0.27, 0.1), Vector3(0.42, 0.24, 0.38), belly, Basis.IDENTITY, 20, 12)
	g.blob(Vector3(0, 0.36, 0.405), Vector3(0.33, 0.016, 0.05), Color(0.1, 0.06, 0.14), Basis.IDENTITY, 14, 6) # the wide mouth
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.33, 0.4, 0.37), Vector3(0.03, 0.03, 0.02), Color(0.1, 0.06, 0.14), Basis.IDENTITY, 6, 5)
		g.blob(Vector3(sx * 0.24, 0.63, 0.17), Vector3(0.15, 0.14, 0.15), skin, Basis.IDENTITY, 14, 10)
		g.blob(Vector3(sx * 0.44, 0.2, -0.14), Vector3(0.2, 0.17, 0.27), darkskin, Basis.IDENTITY, 14, 10)
		g.blob(Vector3(sx * 0.5, 0.05, 0.02), Vector3(0.13, 0.05, 0.19), darkskin, Basis.IDENTITY, 10, 6)
		g.tube([Vector3(sx * 0.3, 0.26, 0.3), Vector3(sx * 0.36, 0.12, 0.4), Vector3(sx * 0.36, 0.04, 0.44)], [0.085, 0.07, 0.06], [skin], 9)
		for c3 in 3:
			g.blob(Vector3(sx * 0.36 + (c3 - 1) * 0.07, 0.035, 0.5), Vector3(0.04, 0.03, 0.045), belly, Basis.IDENTITY, 6, 5)
		for k in 3: # glowing warts down each flank
			g.blob(Vector3(sx * (0.42 - 0.03 * k), 0.47 - 0.08 * k, 0.12 - 0.14 * k), Vector3.ONE * (0.05 - 0.008 * k), neon, Basis.IDENTITY, 8, 6)
	_part("Body", g, Vector3.ZERO)
	var e := Geo.new()
	for sx in [-1.0, 1.0]:
		e.blob(Vector3(sx * 0.24, 0.65, 0.25), Vector3(0.1, 0.1, 0.08), Color(0.8, 1.0, 0.32, 0.55), Basis.IDENTITY, 12, 8)
		e.blob(Vector3(sx * 0.24, 0.65, 0.315), Vector3(0.065, 0.024, 0.02), Color(0.07, 0.05, 0.1), Basis.IDENTITY, 10, 6)
		e.blob(Vector3(sx * 0.21, 0.69, 0.32), Vector3.ONE * 0.018, Color(1, 1, 1, 0.1), Basis.IDENTITY, 6, 5)
	_eyes_part(e, Vector3.ZERO, rig)
	var sac := Geo.new()
	sac.blob(Vector3.ZERO, Vector3(0.21, 0.13, 0.13), Color(0.7, 1.0, 0.45, 0.55), Basis.IDENTITY, 14, 10)
	_part("Sac", sac, Vector3(0, 0.22, 0.37))
	# the toadstool growing from its back
	var cp := Geo.new()
	cp.tube([Vector3(0, 0, 0), Vector3(0.01, 0.12, 0), Vector3(0, 0.24, 0)], [0.12, 0.09, 0.1], [Color(0.93, 0.9, 0.8)], 10)
	cp.blob(Vector3(0, 0.24, 0), Vector3(0.4, 0.035, 0.4), Color(0.9, 0.84, 0.72), Basis.IDENTITY, 20, 6)
	cp.blob(Vector3(0, 0.27, 0), Vector3(0.42, 0.26, 0.42), capc, Basis.IDENTITY, 24, 12)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for k in 9:
		var a := TAU * float(k) / 9.0 + r.randf_range(-0.2, 0.2)
		var up := r.randf_range(0.25, 0.9)
		var rr := 0.42 * sqrt(1.0 - up * up)
		cp.blob(Vector3(cos(a) * rr * 0.97, 0.27 + up * 0.25, sin(a) * rr * 0.97), Vector3.ONE * r.randf_range(0.04, 0.075), neon, Basis.IDENTITY, 8, 6)
	cp.blob(Vector3(0, 0.52, 0), Vector3(0.07, 0.03, 0.07), neon, Basis.IDENTITY, 8, 6)
	var cap := _part("Cap", cp, Vector3(0, 0.6, -0.14))
	cap.rotation.x = -0.18
	_wobble(cap, Vector3(0.04, 0.0, 0.07), 1.6)

# ---------------------------------------------------------------- life

func _process(delta: float) -> void:
	t += delta
	if rig == null or not animate:
		return
	var k := 1.0 + charge * 2.2
	for w in _wob:
		var node: Node3D = w[0]
		if is_instance_valid(node):
			node.rotation = (w[1] as Vector3) + (w[2] as Vector3) * sin(t * float(w[3]) * k + float(w[4])) * idle_sway
	if _pose_tw == null or not _pose_tw.is_valid():
		var b := sin(t * 2.2 * k) * (0.022 + 0.03 * charge)
		rig.scale = Vector3(1.0 - b * 0.5, 1.0 + b, 1.0 - b * 0.5)
		rig.position.y = _hover * (1.0 + 0.35 * sin(t * 2.6)) if _hover > 0.0 else 0.0
		if charge > 0.0:
			rig.position.x = sin(t * 47.0) * 0.012 * charge
	var eyes := parts.get("Eyes") as Node3D
	if eyes != null:
		if t > _blink_at:
			eyes.scale.y = 0.12
			if t > _blink_at + 0.11:
				_blink_at = t + randf_range(2.2, 5.0)
		else:
			eyes.scale.y = 1.0
	var sac := parts.get("Sac") as Node3D
	if sac != null:
		var s := 1.0 + (0.5 + 0.5 * sin(t * (1.4 + 3.0 * charge))) * (0.3 + 0.5 * charge)
		sac.scale = Vector3(s, s, s)
	mat.set_shader_parameter("glow", 0.5 + 0.5 * sin(t * 3.1) + charge * 1.4)

func set_ambient(c: Color) -> void:
	mat.set_shader_parameter("ambient_tint", c)

func set_flash(v: float, col: Color = Color(1, 1, 1)) -> void:
	mat.set_shader_parameter("flash", v)
	mat.set_shader_parameter("flash_col", col)

func set_dissolve(v: float) -> void:
	mat.set_shader_parameter("dissolve", v)
	line.set_shader_parameter("dissolve", v)

## Trembling, faster idle and a brighter glow while a signature move builds.
func set_charge(on: bool) -> void:
	_charge_on = on
	create_tween().tween_property(self, "charge", 1.0 if on else 0.0, 0.5)

func _pose() -> Tween:
	if _pose_tw != null and _pose_tw.is_valid():
		_pose_tw.kill()
	_pose_tw = create_tween()
	return _pose_tw

## Squash, spring up `high` metres, land with a second squash.
func hop(high: float = 0.35, time: float = 0.42) -> void:
	var base := _hover
	var tw := _pose()
	tw.tween_property(rig, "scale", Vector3(1.14, 0.82, 1.14), time * 0.2)
	tw.tween_property(rig, "scale", Vector3(0.9, 1.14, 0.9), time * 0.15)
	tw.parallel().tween_property(rig, "position:y", base + high, time * 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(rig, "position:y", base, time * 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(rig, "scale", Vector3(1.12, 0.86, 1.12), time * 0.1)
	tw.tween_property(rig, "scale", Vector3.ONE, time * 0.15)

## Wind-up crouch before a lunge.
func crouch(time: float = 0.22) -> void:
	_pose().tween_property(rig, "scale", Vector3(1.16, 0.78, 1.16), time).set_trans(Tween.TRANS_SINE)

func stretch(time: float = 0.14) -> void:
	var tw := _pose()
	tw.tween_property(rig, "scale", Vector3(0.88, 1.12, 1.2), time)
	tw.tween_property(rig, "scale", Vector3.ONE, time * 2.0)

## A hit: white flash, a jolt back and a wobble.
func flinch(col: Color = Color(1, 1, 1)) -> void:
	set_flash(0.85, col)
	var f := create_tween()
	f.tween_method(func(x: float) -> void: set_flash(x, col), 0.85, 0.0, 0.3)
	var tw := _pose()
	tw.tween_property(rig, "scale", Vector3(1.18, 0.8, 1.18), 0.06)
	tw.parallel().tween_property(rig, "rotation:x", -0.22, 0.06)
	tw.tween_property(rig, "scale", Vector3(0.94, 1.08, 0.94), 0.1)
	tw.parallel().tween_property(rig, "rotation:x", 0.08, 0.1)
	tw.tween_property(rig, "scale", Vector3.ONE, 0.14)
	tw.parallel().tween_property(rig, "rotation:x", 0.0, 0.14)

## Knocked out: topples onto its side, then breaks up into dust. Returns the time it takes.
func faint() -> float:
	animate = false
	var tw := _pose()
	tw.tween_property(rig, "rotation:z", 1.35, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(rig, "position:y", 0.12, 0.3)
	tw.tween_interval(0.35)
	tw.tween_method(set_dissolve, 0.0, 1.0, 0.7)
	tw.tween_callback(func() -> void: visible = false)
	return 1.5

## Leaves in a swirl of dust (the uncaught creatures when one is caught, or a summon going home). Returns the time it takes.
func vanish(time: float = 0.6) -> float:
	var tw := _pose()
	tw.tween_property(rig, "scale", Vector3(1.1, 1.1, 1.1), time * 0.25)
	tw.tween_method(set_dissolve, 0.0, 1.0, time * 0.75)
	tw.parallel().tween_property(rig, "position:y", _hover + 0.5, time * 0.75)
	tw.tween_callback(func() -> void: visible = false)
	return time

## Arrives: grows out of nothing with a bounce.
func appear(time: float = 0.5) -> void:
	visible = true
	set_dissolve(0.0)
	rig.scale = Vector3(0.05, 0.05, 0.05)
	var tw := _pose()
	tw.tween_property(rig, "scale", Vector3(1.15, 1.2, 1.15), time * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(rig, "scale", Vector3.ONE, time * 0.4)
