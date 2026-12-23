extends Node3D
## One creature of the Wildgrass Car, built in code: bodies lofted along a spine, tapering tubes and puffed fins, painted
## with vertex colours and drawn with a soft watercolour shader plus an ink outline
## (assets/wildgrass_car/shaders/creature_*.gdshader). Ten kinds, two per element; every kind is its own design. DATA
## holds its name, element, moves and the totem it becomes. The model faces +Z with its feet on y = 0. Heads, arms,
## wings, gills and tails are separate parts that sway by themselves; the battle and the summon scripts drive the rest
## through hop() / flinch() / set_charge() / faint() / vanish().

const SH := "res://assets/wildgrass_car/shaders/"
const KINDS: Array[String] = ["cindrake", "tidewyrm", "cragback", "rimewing", "gloopcap", "sootfist", "jelliback", "nibbloaf", "chillump", "wispaw"]
const DATA := {
	"cindrake": {"name": "CINDRAKE", "element": "Fire", "color": Color(1.0, 0.5, 0.15), "line": Color(0.21, 0.1, 0.1), "height": 1.45, "gloss": 0.1,
		"basic": "CLAW RAKE", "signature": "KILN BURST", "charge": "%s stokes the kiln behind its ribs.", "totem": "creature_cindrake"},
	"tidewyrm": {"name": "TIDEWYRM", "element": "Water", "color": Color(0.35, 0.8, 1.0), "line": Color(0.06, 0.16, 0.25), "height": 1.2, "gloss": 0.2,
		"basic": "TAIL SLAP", "signature": "RAIN LASH", "charge": "%s turns the tide over its fluke, faster and faster.", "totem": "creature_tidewyrm"},
	"cragback": {"name": "CRAGBACK", "element": "Earth", "color": Color(0.2, 0.62, 0.24), "line": Color(0.17, 0.12, 0.08), "height": 1.0, "gloss": 0.05,
		"basic": "CLAW SWIPE", "signature": "BOULDER ROLL", "charge": "%s tucks in behind its plates and starts to rock.", "totem": "creature_cragback"},
	"rimewing": {"name": "RIMEWING", "element": "Frozen", "color": Color(0.6, 0.92, 1.0), "line": Color(0.1, 0.15, 0.32), "height": 1.45, "gloss": 0.28,
		"basic": "WING BUFFET", "signature": "WHITEOUT", "charge": "%s draws the cold in under its wings.", "totem": "creature_rimewing"},
	"gloopcap": {"name": "GLOOPCAP", "element": "Poison", "color": Color(0.45, 1.0, 0.15), "line": Color(0.12, 0.2, 0.1), "height": 1.1, "gloss": 0.7,
		"basic": "GOO SLAP", "signature": "SPORE VEIL", "charge": "%s swells. The bulb on its cap begins to smoke.", "totem": "creature_gloopcap"},
	"sootfist": {"name": "SOOTFIST", "element": "Fire", "color": Color(1.0, 0.5, 0.15), "line": Color(0.1, 0.07, 0.1), "height": 1.3, "gloss": 0.08,
		"basic": "JAB", "signature": "HAYMAKER", "charge": "%s winds one coal-hot fist all the way back.", "totem": "creature_sootfist"},
	"jelliback": {"name": "JELLIBACK", "element": "Water", "color": Color(0.35, 0.8, 1.0), "line": Color(0.14, 0.27, 0.33), "height": 1.0, "gloss": 0.6,
		"basic": "FLIPPER SLAP", "signature": "BUBBLE BURST", "charge": "%s puffs up. Its shell fills with bubbles.", "totem": "creature_jelliback"},
	"nibbloaf": {"name": "NIBBLOAF", "element": "Earth", "color": Color(0.2, 0.62, 0.24), "line": Color(0.3, 0.17, 0.08), "height": 1.15, "gloss": 0.08,
		"basic": "HEADBUTT", "signature": "FRUIT FLING", "charge": "%s stops chewing and weighs its snack in one paw.", "totem": "creature_nibbloaf"},
	"chillump": {"name": "CHILLUMP", "element": "Frozen", "color": Color(0.6, 0.92, 1.0), "line": Color(0.18, 0.27, 0.45), "height": 1.05, "gloss": 0.3,
		"basic": "SNOWBALL", "signature": "COLD SNAP", "charge": "%s holds its breath. Frost creeps out across the grass.", "totem": "creature_chillump"},
	"wispaw": {"name": "WISPAW", "element": "Poison", "color": Color(0.45, 1.0, 0.15), "line": Color(0.05, 0.05, 0.09), "height": 1.15, "gloss": 0.1,
		"basic": "NIP", "signature": "WISP CHASE", "charge": "%s howls without a sound. Its wisps gather.", "totem": "creature_wispaw"},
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

	## A body lofted along a spine that runs in the YZ plane (tail or hips first, head last): at each point an ellipse
	## `hw` wide (along X) and `hd` deep. `belly` paints the underside; `belly_edge` (-1..1) is how far round it reaches.
	func loft(pts: Array, hw: Array, hd: Array, back: Color, belly: Color, belly_edge: float = 0.3, sides: int = 24) -> void:
		var start := v.size()
		for i in pts.size():
			var p: Vector3 = pts[i]
			var t: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
			var d := t.cross(Vector3.RIGHT).normalized()
			var w := maxf(float(hw[i]), 0.0005)
			var dp := maxf(float(hd[i]), 0.0005)
			var closed := float(hw[i]) < 0.004
			for j in sides + 1:
				var a := TAU * float(j) / sides
				var ca := cos(a)
				var sa := sin(a)
				v.append(p + Vector3.RIGHT * (ca * w) + d * (sa * dp))
				if closed:
					n.append(-t if i == 0 else t)
				else:
					n.append((Vector3.RIGHT * (ca / w) + d * (sa / dp)).normalized())
				c.append(back.lerp(belly, smoothstep(belly_edge - 0.12, belly_edge + 0.12, -sa)))
		for i in pts.size() - 1:
			for j in sides:
				var a := start + i * (sides + 1) + j
				var e := a + sides + 1
				ix.append_array(PackedInt32Array([a, e + 1, a + 1, a, e, e + 1]))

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

@export var outline_width: float = 0.014
@export var idle_sway: float = 1.0

var kind: String = "cindrake"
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
	return DATA.get(kind_id, DATA["cindrake"])

func setup(kind_id: String) -> void:
	kind = kind_id if DATA.has(kind_id) else "cindrake"
	mat = ShaderMaterial.new()
	mat.shader = load(SH + "creature_toon.gdshader")
	mat.set_shader_parameter("gloss", float(info(kind).get("gloss", 0.3)))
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

## An eye on a face that looks along +Z: dark and glossy, or (with `iris`) a coloured iris round a dark pupil.
func _eye(g: Geo, at: Vector3, r: Vector3, hl: float = 0.34, iris: Color = Color(0, 0, 0, 0)) -> void:
	var dark := Color(0.07, 0.06, 0.1)
	var front := 0.75
	if iris.a > 0.0:
		g.blob(at, r, iris, Basis.IDENTITY, 12, 8)
		g.blob(at + Vector3(0, -r.y * 0.04, r.z * 0.42), Vector3(r.x * 0.6, r.y * 0.72, r.z * 0.72), dark, Basis.IDENTITY, 10, 8)
		front = 1.12
	else:
		g.blob(at, r, dark, Basis.IDENTITY, 12, 8)
	var sx := -signf(at.x) if absf(at.x) > 0.001 else 1.0
	g.blob(at + Vector3(sx * r.x * 0.3, r.y * 0.38, r.z * front), Vector3(r.x, r.x, r.x) * hl, Color(1, 1, 1, 0.1), Basis.IDENTITY, 8, 6)

## A derpy eye: a white ball with a small pupil that wanders wherever `look` says (x sideways, y up, each -1..1), so the
## two eyes of one face can stare off in different directions. `iris` adds a coloured ring round the pupil.
func _derp_eye(g: Geo, at: Vector3, r: Vector3, look: Vector2, pupil: float = 0.4, iris: Color = Color(0, 0, 0, 0)) -> void:
	g.blob(at, r, Color(0.98, 0.98, 0.95), Basis.IDENTITY, 14, 10)
	var k := sqrt(maxf(1.0 - 0.3 * look.length_squared(), 0.15))
	var p := at + Vector3(look.x * r.x * 0.55, look.y * r.y * 0.55, r.z * k * 0.92)
	var pr := r.x * pupil
	if iris.a > 0.0:
		g.blob(p - Vector3(0, 0, r.z * 0.06), Vector3(pr * 1.5, pr * 1.5, r.z * 0.3), iris, Basis.IDENTITY, 10, 8)
	g.blob(p, Vector3(pr, pr, r.z * 0.34), Color(0.07, 0.06, 0.1), Basis.IDENTITY, 10, 8)
	g.blob(p + Vector3(-pr * 0.35, pr * 0.4, r.z * 0.3), Vector3.ONE * pr * 0.32, Color(1, 1, 1, 0.1), Basis.IDENTITY, 6, 5)

## A tongue lolling out of a mouth: a flat pink strip along `pts` (the first point sits inside the mouth), `w` wide.
func _tongue(g: Geo, pts: Array, w: float) -> void:
	var pink := Color(1.0, 0.5, 0.62)
	var path: Array = pts.slice(0, pts.size() - 1)
	var hw: Array = []
	var hd: Array = []
	for i in path.size():
		var f := 0.74 + 0.26 * sin(PI * float(i) / float(path.size()))
		hw.append(w * f)
		hd.append(w * 0.3 * f)
	var a: Vector3 = pts[pts.size() - 2]
	var b: Vector3 = pts[pts.size() - 1]
	for u in [0.45, 0.75, 0.93, 1.0]: # the last stretch rounds off into the tip
		var f := sqrt(maxf(1.0 - u * u, 0.0))
		path.append(a.lerp(b, u))
		hw.append(w * 0.9 * f)
		hd.append(w * 0.27 * f)
	g.loft(path, hw, hd, pink, pink.lightened(0.2), 0.3, 12)
	var groove: Array = [] # the crease down the middle
	for i in range(1, pts.size() - 1):
		var t: Vector3 = ((pts[i + 1] as Vector3) - (pts[i - 1] as Vector3)).normalized()
		groove.append((pts[i] as Vector3) + t.cross(Vector3.RIGHT).normalized() * w * 0.27)
	if groove.size() >= 2:
		var gr: Array = []
		for i in groove.size():
			gr.append(w * 0.07 if i < groove.size() - 1 else 0.0)
		g.tube(groove, gr, [pink.darkened(0.28)], 5)

## The eyes hang on their own part, pivoted at eye height, so a blink closes them in place.
func _eyes_part(g: Geo, pivot: Vector3, parent: Node3D) -> void:
	_part("Eyes", g, pivot, parent)

## Point on the skin of a loft whose spine runs upward: `y` picks the height, `x` the sideways offset, `side` +1 the
## belly (front) or -1 the back; `lift` pushes it out of (or, negative, into) the skin.
func _on_loft(pts: Array, hw: Array, hd: Array, y: float, x: float, side: float = 1.0, lift: float = 0.0) -> Vector3:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		if y >= a.y and y <= b.y:
			var u := inverse_lerp(a.y, b.y, y)
			var w := maxf(lerpf(float(hw[i]), float(hw[i + 1]), u), 0.001)
			var d := lerpf(float(hd[i]), float(hd[i + 1]), u)
			var k := sqrt(maxf(1.0 - (x / w) * (x / w), 0.0))
			return Vector3(x, y, lerpf(a.z, b.z, u) + side * (d * k + lift))
	return Vector3(x, y, 0.0)

func _claws(g: Geo, at: Vector3, dir: Vector3, count: int, spread: float, r: float, length: float, col: Color) -> void:
	var d := dir.normalized()
	var side := d.cross(Vector3.UP).normalized()
	for k in count:
		var o := side * (float(k) - float(count - 1) * 0.5) * spread
		g.tube([at + o, at + o + d * length * 0.55 + Vector3(0, length * 0.06, 0), at + o + d * length - Vector3(0, length * 0.12, 0)], [r, r * 0.7, 0.0], [col], 7)

## Places a fin sheet: its own X along `x_axis`, its Y as close to `y_axis` as it can be.
func _sheet(origin: Vector3, x_axis: Vector3, y_axis: Vector3) -> Transform3D:
	var x := x_axis.normalized()
	var y := (y_axis - x * y_axis.dot(x)).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), origin)

func _outline(pts: Array, mirror: float = 1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(Vector2((p as Vector2).x * mirror, (p as Vector2).y))
	return out

## A thin band round `center`, spanned by the two axis vectors.
func _ring(g: Geo, center: Vector3, ax1: Vector3, ax2: Vector3, r: float, col: Color, steps: int = 14) -> void:
	var pts: Array = []
	var radii: Array = []
	for i in steps + 1:
		var a := TAU * float(i) / steps
		pts.append(center + ax1 * cos(a) + ax2 * sin(a))
		radii.append(r)
	g.tube(pts, radii, [col], 6)

# Fire: a lean ash-grey drake with a furnace grate for a belly, ember spines down its back and a poker-spade tail.
func _build_cindrake() -> void:
	var ash := Color(0.84, 0.78, 0.9)
	var soot := Color(0.38, 0.29, 0.44)
	var kiln := Color(1.0, 0.66, 0.26)
	var ember := Color(1.0, 0.5, 0.14, 0.25)
	var horn := Color(0.27, 0.21, 0.25)
	var bone := Color(0.97, 0.93, 0.85)
	var tp := [Vector3(0, 0.37, -0.06), Vector3(0, 0.42, -0.055), Vector3(0, 0.52, -0.04), Vector3(0, 0.68, 0.0), Vector3(0, 0.84, 0.03), Vector3(0, 0.96, 0.05), Vector3(0, 1.03, 0.07)]
	var tw := [0.0, 0.13, 0.19, 0.21, 0.19, 0.15, 0.09]
	var td := [0.0, 0.12, 0.175, 0.195, 0.17, 0.13, 0.085]
	var g := Geo.new()
	g.loft(tp, tw, td, ash, kiln, 0.35, 24)
	for k in 3: # the grate: three sooty bars with the fire showing between them
		var y := 0.55 + 0.105 * k
		g.tube([_on_loft(tp, tw, td, y, -0.14, 1.0, -0.012), _on_loft(tp, tw, td, y, -0.075, 1.0, 0.008), _on_loft(tp, tw, td, y, 0.0, 1.0, 0.012),
			_on_loft(tp, tw, td, y, 0.075, 1.0, 0.008), _on_loft(tp, tw, td, y, 0.14, 1.0, -0.012)], [0.0, 0.016, 0.018, 0.016, 0.0], [soot], 6)
		if k < 2:
			g.blob(_on_loft(tp, tw, td, y + 0.052, 0.0, 1.0, -0.014), Vector3(0.09, 0.028, 0.03), ember, Basis.IDENTITY, 10, 6)
	for k in 4: # ember spines down the back
		var b := _on_loft(tp, tw, td, 0.6 + 0.11 * k, 0.0, -1.0, -0.02)
		g.tube([b, b + Vector3(0, 0.07, -0.11)], [0.04, 0.0], [ember], 6)
	g.tube([Vector3(0, 1.0, 0.06), Vector3(0, 1.1, 0.1), Vector3(0, 1.19, 0.13)], [0.09, 0.075, 0.072], [ash], 12)
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.15, 0.42, -0.02), Vector3(0.11, 0.17, 0.145), ash, Basis.IDENTITY, 16, 10)
		g.tube([Vector3(sx * 0.16, 0.32, 0.04), Vector3(sx * 0.17, 0.17, -0.03), Vector3(sx * 0.17, 0.07, 0.02)], [0.078, 0.06, 0.066], [ash, soot, soot], 10)
		g.blob(Vector3(sx * 0.17, 0.048, 0.09), Vector3(0.085, 0.05, 0.13), soot, Basis.IDENTITY, 12, 8)
		_claws(g, Vector3(sx * 0.17, 0.04, 0.19), Vector3(0, 0, 1), 3, 0.05, 0.024, 0.09, bone)
	for sx in [-1.0, 1.0]: # darker scales scattered over the thighs
		for k in 4:
			g.blob(Vector3(sx * (0.2 + 0.035 * (k % 2)), 0.5 - 0.055 * k, 0.03 - 0.05 * (k % 2)), Vector3(0.026, 0.03, 0.02), soot.lerp(ash, 0.35), Basis.IDENTITY, 6, 5)
	_part("Body", g, Vector3.ZERO)
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		ar.tube([Vector3(0, 0, 0), Vector3(sx * 0.09, -0.13, 0.06), Vector3(sx * 0.07, -0.25, 0.16)], [0.06, 0.046, 0.04], [ash, ash, soot], 10)
		ar.blob(Vector3(sx * 0.07, -0.27, 0.18), Vector3(0.05, 0.045, 0.055), soot, Basis.IDENTITY, 10, 8)
		_claws(ar, Vector3(sx * 0.07, -0.28, 0.22), Vector3(0, -0.3, 1), 3, 0.03, 0.016, 0.06, bone)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.17, 0.93, 0.05))
		_wobble(arm, Vector3(0.1, 0.0, 0.05), 1.5, sx)
	# wings: a sooty arm and fingers, the web between them burning from red at the root to gold at the scalloped edge
	var web := [Vector2(0.0, 0.03), Vector2(0.28, 0.25), Vector2(0.64, 0.34), Vector2(0.6, 0.17), Vector2(0.7, 0.04), Vector2(0.5, -0.03),
		Vector2(0.55, -0.2), Vector2(0.36, -0.13), Vector2(0.3, -0.3), Vector2(0.17, -0.15), Vector2(0.03, -0.22)]
	for sx in [-1.0, 1.0]:
		var w := Geo.new()
		var xf := Transform3D(Basis(Vector3.UP, sx * 0.4), Vector3(0, 0, -0.01))
		w.fin(_outline(web, sx), xf, 0.014, Color(0.58, 0.36, 0.8), Color(1.0, 0.64, 0.3, 0.6))
		w.tube([xf * Vector3(0, 0.0, 0.0), xf * Vector3(sx * 0.28, 0.25, 0.0), xf * Vector3(sx * 0.64, 0.34, 0.0)], [0.04, 0.03, 0.012], [soot], 8)
		w.tube([xf * Vector3(sx * 0.63, 0.335, 0.0), xf * Vector3(sx * 0.7, 0.44, 0.0)], [0.02, 0.0], [bone], 6) # thumb claw
		for tip in [Vector2(0.7, 0.04), Vector2(0.55, -0.2), Vector2(0.3, -0.3)]:
			w.tube([xf * Vector3(sx * 0.28, 0.25, 0.0), xf * Vector3(sx * tip.x, tip.y, 0.0)], [0.022, 0.006], [soot], 6)
		var wing := _part("WingL" if sx < 0.0 else "WingR", w, Vector3(sx * 0.1, 0.95, -0.1))
		_wobble(wing, Vector3(0.0, 0.16, 0.12), 1.3, 0.0 if sx > 0.0 else PI)
	var tl := Geo.new()
	var tpts := [Vector3(0, 0, 0), Vector3(0.05, -0.12, -0.2), Vector3(0.16, -0.24, -0.42), Vector3(0.32, -0.3, -0.56), Vector3(0.5, -0.27, -0.56), Vector3(0.63, -0.15, -0.5)]
	tl.tube(tpts, [0.13, 0.115, 0.09, 0.07, 0.05, 0.035], [ash, ash, ash, soot, soot, soot], 12)
	var tdir := Vector3(0.5, 0.75, 0.35).normalized()
	tl.fin(PackedVector2Array([Vector2(0, -0.02), Vector2(0.1, 0.1), Vector2(0, 0.28), Vector2(-0.1, 0.1)]), _sheet(tpts[5], tdir.cross(Vector3(0, 0, 1)), tdir), 0.03, horn, Color(1.0, 0.6, 0.2, 0.3))
	for k in 3:
		var b: Vector3 = (tpts[k] as Vector3).lerp(tpts[k + 1], 0.5)
		tl.tube([b + Vector3(0, 0.08, 0), b + Vector3(0, 0.19, -0.04)], [0.035, 0.0], [ember], 6)
	var tail := _part("Tail", tl, Vector3(0, 0.44, -0.14))
	_wobble(tail, Vector3(0.0, 0.2, 0.04), 1.2)
	var h := Geo.new()
	h.blob(Vector3(0, 0.06, 0.0), Vector3(0.15, 0.135, 0.16), ash, Basis.IDENTITY, 20, 14)
	h.tube([Vector3(0, 0.04, 0.06), Vector3(0, 0.03, 0.2), Vector3(0, 0.02, 0.3), Vector3(0, 0.012, 0.35)], [0.11, 0.08, 0.05, 0.0], [ash, ash, ash.darkened(0.1), soot], 12)
	h.blob(Vector3(0, -0.035, 0.15), Vector3(0.085, 0.045, 0.15), kiln.lightened(0.35), Basis.IDENTITY, 12, 8)
	for sx in [-1.0, 1.0]:
		h.blob(Vector3(sx * 0.024, 0.062, 0.29), Vector3(0.011, 0.009, 0.012), soot, Basis.IDENTITY, 6, 5)
		h.tube([Vector3(sx * 0.09, 0.15, -0.04), Vector3(sx * 0.17, 0.3, -0.1), Vector3(sx * 0.15, 0.45, -0.2)], [0.05, 0.036, 0.0], [horn, horn, kiln], 8)
		h.tube([Vector3(sx * 0.135, 0.03, -0.02), Vector3(sx * 0.25, 0.07, -0.11)], [0.035, 0.0], [ember], 6)
	for k in 3:
		h.tube([Vector3(0, 0.18 - 0.02 * k, -0.02 - 0.06 * k), Vector3(0, 0.27 - 0.02 * k, -0.1 - 0.07 * k)], [0.032, 0.0], [ember], 6)
	_tongue(h, [Vector3(0.0, -0.005, 0.24), Vector3(0.012, -0.012, 0.33), Vector3(0.03, -0.045, 0.375), Vector3(0.045, -0.105, 0.38), Vector3(0.05, -0.128, 0.376)], 0.036)
	h.tube([Vector3(-0.045, -0.02, 0.27), Vector3(-0.05, 0.035, 0.285)], [0.02, 0.0], [Color(1.0, 0.99, 0.94)], 6) # the one fang that never fit
	var head := _part("Head", h, Vector3(0, 1.2, 0.13))
	head.scale = Vector3.ONE * 1.2
	_wobble(head, Vector3(0.05, 0.12, 0.03), 1.0)
	var e := Geo.new() # wall-eyed: each eye minds its own business
	_derp_eye(e, Vector3(-0.095, 0.012, 0.112), Vector3(0.062, 0.068, 0.04), Vector2(-0.75, 0.55), 0.3, Color(1.0, 0.72, 0.2))
	_derp_eye(e, Vector3(0.09, -0.006, 0.118), Vector3(0.05, 0.054, 0.034), Vector2(0.55, -0.65), 0.3, Color(1.0, 0.72, 0.2))
	_eyes_part(e, Vector3(0, 0.085, 0), head)

# Water: a round river wyrm that sits back on its coiled tail: a sail down its spine, feathery coral gills, paddle
# flippers and a broad two-lobed fluke.
func _build_tidewyrm() -> void:
	var teal := Color(0.16, 0.6, 0.74)
	var deep := Color(0.1, 0.38, 0.58)
	var cream := Color(0.86, 0.97, 0.95)
	var coral := Color(1.0, 0.78, 0.3)
	var aqua := Color(0.5, 0.9, 0.93)
	var glint := Color(0.55, 0.96, 1.0, 0.45)
	var tp := [Vector3(0, 0.02, -0.02), Vector3(0, 0.07, -0.02), Vector3(0, 0.16, -0.015), Vector3(0, 0.32, 0.0), Vector3(0, 0.5, 0.02), Vector3(0, 0.66, 0.05), Vector3(0, 0.78, 0.08)]
	var tw := [0.0, 0.26, 0.36, 0.41, 0.37, 0.27, 0.17]
	var td := [0.0, 0.24, 0.33, 0.37, 0.32, 0.23, 0.15]
	var back_plane := Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3.ZERO)
	var g := Geo.new()
	g.loft(tp, tw, td, teal, cream, 0.38, 28)
	var r := RandomNumberGenerator.new()
	r.seed = 23
	for i in 18: # white spots over the back and flanks
		var y := r.randf_range(0.2, 0.66)
		var wide := lerpf(0.4, 0.26, inverse_lerp(0.2, 0.66, y))
		g.blob(_on_loft(tp, tw, td, y, r.randf_range(-wide, wide) * 0.92, -1.0, -0.012), Vector3.ONE * r.randf_range(0.02, 0.036), Color(0.92, 0.98, 1.0), Basis.IDENTITY, 8, 6)
	for sx in [-1.0, 1.0]: # haunches and broad paddle feet resting on the ground
		var turn := Basis(Vector3.UP, sx * 0.35)
		g.blob(Vector3(sx * 0.31, 0.17, 0.1), Vector3(0.17, 0.16, 0.21), teal, Basis.IDENTITY, 16, 10)
		g.blob(Vector3(sx * 0.36, 0.05, 0.36), Vector3(0.115, 0.045, 0.17), deep, turn, 14, 8)
		for k in 3:
			g.blob(Vector3(sx * 0.36, 0.045, 0.36) + turn * Vector3((k - 1) * 0.07, 0.0, 0.15), Vector3(0.04, 0.035, 0.045), deep, Basis.IDENTITY, 8, 6)
	g.fin(PackedVector2Array([Vector2(0.08, 0.76), Vector2(0.2, 0.84), Vector2(0.34, 0.76), Vector2(0.45, 0.62), Vector2(0.52, 0.47), Vector2(0.54, 0.32),
		Vector2(0.48, 0.19), Vector2(0.3, 0.13), Vector2(0.27, 0.3), Vector2(0.22, 0.5), Vector2(0.1, 0.66)]), back_plane, 0.02, aqua, glint)
	_part("Body", g, Vector3.ZERO)
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		ar.blob(Vector3(sx * 0.08, -0.13, 0.07), Vector3(0.07, 0.19, 0.11), teal, Basis(Vector3(0, 0, 1), sx * 0.5), 14, 10)
		ar.blob(Vector3(sx * 0.15, -0.26, 0.1), Vector3(0.05, 0.07, 0.08), deep, Basis(Vector3(0, 0, 1), sx * 0.5), 10, 8)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.3, 0.6, 0.1))
		_wobble(arm, Vector3(0.14, 0.0, 0.08), 1.6, sx * 1.3)
	var h := Geo.new()
	h.blob(Vector3(0, 0.14, 0.02), Vector3(0.3, 0.255, 0.27), teal, Basis.IDENTITY, 26, 16)
	h.blob(Vector3(0, 0.06, 0.21), Vector3(0.17, 0.105, 0.13), cream, Basis.IDENTITY, 18, 12)
	h.blob(Vector3(0, 0.012, 0.3), Vector3(0.085, 0.045, 0.04), Color(0.2, 0.1, 0.24), Basis.IDENTITY, 14, 8) # mouth hanging open
	for sx in [-1.0, 1.0]: # buck teeth
		h.blob(Vector3(sx * 0.021, 0.034, 0.335), Vector3(0.02, 0.028, 0.012), Color(1.0, 0.99, 0.94), Basis.IDENTITY, 8, 6)
	_tongue(h, [Vector3(0.0, -0.005, 0.3), Vector3(0.015, -0.02, 0.352), Vector3(0.035, -0.07, 0.378), Vector3(0.05, -0.15, 0.376), Vector3(0.055, -0.178, 0.37)], 0.05)
	for sx in [-1.0, 1.0]:
		h.blob(Vector3(sx * 0.035, 0.105, 0.33), Vector3(0.012, 0.01, 0.008), deep.darkened(0.3), Basis.IDENTITY, 6, 5)
		var barb: Array = [] # barbels: long whiskers that hang off the corners of the muzzle
		var barb_r: Array = []
		for k in 9:
			var u := k / 8.0
			barb.append(Vector3(sx * (0.13 + 0.17 * sin(u * 2.2)), 0.035 - 0.3 * u * u, 0.27 + 0.05 * sin(u * PI)))
			barb_r.append(lerpf(0.022, 0.011, u) if k < 8 else 0.02)
		h.tube(barb, barb_r, [cream, cream, cream, coral, coral, coral, coral, coral, coral], 8)
		for k in 3: # white spots on the brow
			h.blob(Vector3(sx * (0.1 + 0.07 * k), 0.33 - 0.035 * k * k, 0.12 - 0.05 * k), Vector3.ONE * (0.026 - 0.004 * k), Color(0.92, 0.98, 1.0), Basis.IDENTITY, 8, 6)
	h.fin(PackedVector2Array([Vector2(-0.12, 0.35), Vector2(-0.02, 0.5), Vector2(0.14, 0.5), Vector2(0.27, 0.36), Vector2(0.2, 0.2), Vector2(0.0, 0.28)]), back_plane, 0.02, aqua, glint)
	var head := _part("Head", h, Vector3(0, 0.8, 0.1))
	_wobble(head, Vector3(0.04, 0.1, 0.05), 1.1)
	for sx in [-1.0, 1.0]: # feathery gills
		var gl := Geo.new()
		for k in 3:
			var tip := Vector3(sx * (0.22 - 0.02 * k), 0.16 - 0.15 * k, -0.1 - 0.02 * k)
			gl.tube([Vector3.ZERO, tip * 0.55 + Vector3(sx * 0.03, 0.02, 0), tip], [0.04, 0.036, 0.012], [coral, coral, coral.lightened(0.3)], 8)
			for f in 3:
				gl.blob(tip * (0.45 + 0.2 * f) + Vector3(0, 0.0, -0.025), Vector3(0.028, 0.028, 0.04), coral.lightened(0.15), Basis.IDENTITY, 6, 5)
		var gill := _part("GillL" if sx < 0.0 else "GillR", gl, Vector3(sx * 0.27, 0.12, -0.03), head)
		_wobble(gill, Vector3(0.0, 0.14, 0.1), 1.9, sx)
	var e := Geo.new() # one eye on the sky, one on its own nose
	_derp_eye(e, Vector3(-0.14, 0.02, 0.228), Vector3(0.08, 0.09, 0.05), Vector2(-0.25, 0.85), 0.3)
	_derp_eye(e, Vector3(0.135, -0.012, 0.243), Vector3(0.055, 0.062, 0.038), Vector2(-0.8, -0.45), 0.32)
	_eyes_part(e, Vector3(0, 0.2, 0), head)
	var tl := Geo.new()
	var tpts := [Vector3(0, 0, 0), Vector3(0.16, -0.03, -0.2), Vector3(0.42, -0.06, -0.22), Vector3(0.62, -0.085, -0.04), Vector3(0.66, -0.1, 0.2), Vector3(0.58, -0.1, 0.4)]
	tl.tube(tpts, [0.2, 0.17, 0.14, 0.11, 0.085, 0.06], [teal, teal, teal, teal, deep, deep], 14)
	tl.fin(PackedVector2Array([Vector2(0, -0.03), Vector2(0.1, 0.06), Vector2(0.22, 0.2), Vector2(0.13, 0.25), Vector2(0.035, 0.19), Vector2(-0.035, 0.19),
		Vector2(-0.13, 0.25), Vector2(-0.22, 0.2), Vector2(-0.1, 0.06)]), _sheet(tpts[5], Vector3(0.85, 0.0, -0.5), Vector3(-0.15, 1.0, 0.1)), 0.025, deep, glint)
	for k in 3: # the tide it keeps turning over its fluke
		tl.blob((tpts[5] as Vector3) + Vector3(-0.12 + 0.12 * k, 0.4 + 0.07 * (k % 2), 0.06), Vector3.ONE * (0.03 + 0.01 * k), glint, Basis.IDENTITY, 8, 6)
	var tail := _part("Tail", tl, Vector3(0, 0.2, -0.26))
	_wobble(tail, Vector3(0.0, 0.07, 0.0), 1.3)

# Earth: a hunched, knuckle-walking crag beast: slab plates with green veins in the seams, shovel claws, a nose horn
# and a boulder on its tail.
func _build_cragback() -> void:
	var hide := Color(0.74, 0.62, 0.46)
	var dusk := Color(0.54, 0.44, 0.34)
	var belly := Color(0.9, 0.82, 0.64)
	var slate := Color(0.5, 0.51, 0.54)
	var pale := Color(0.7, 0.71, 0.72)
	var moss := Color(0.16, 0.44, 0.18)
	var leaf := Color(0.32, 0.62, 0.22)
	var vein := Color(0.12, 0.6, 0.22, 0.3)
	var bone := Color(0.97, 0.94, 0.85)
	var sp := [Vector3(0, 0.3, -0.36), Vector3(0, 0.36, -0.31), Vector3(0, 0.48, -0.16), Vector3(0, 0.6, 0.0), Vector3(0, 0.69, 0.15), Vector3(0, 0.72, 0.27)]
	var g := Geo.new()
	g.loft(sp, [0.0, 0.25, 0.36, 0.41, 0.37, 0.22], [0.0, 0.21, 0.3, 0.33, 0.28, 0.17], hide, belly, 0.3, 26)
	var up := Vector3(0, 0.8, -0.6) # out through the back, square to the spine
	var along := Vector3(0, 0.6, 0.8)
	var pb := Basis(Vector3.RIGHT, up, along)
	for k in 5: # slab plates over the back, each lapping the next
		var u := float(k) / 4.0
		var c: Vector3 = (sp[1] as Vector3).lerp(sp[5], 0.12 + u * 0.8)
		var deep := lerpf(0.24, 0.3, sin(u * PI))
		var flip := 1.0 if k % 2 == 0 else -1.0
		g.blob(c + up * (deep * 0.8), Vector3(0.3 + 0.07 * sin(u * PI), 0.085, 0.13), slate if k % 2 == 0 else pale, pb, 18, 10)
		g.blob(c + up * (deep * 0.8 + 0.06) + Vector3(0.1 * flip, 0, 0), Vector3(0.09, 0.05, 0.07), pale if k % 2 == 0 else slate, pb, 10, 6)
		if k < 4: # the vein glowing in the seam
			var s: Vector3 = c + along * 0.09
			g.tube([s + Vector3(-0.32, 0, 0) + up * (deep * 0.35), s + Vector3(-0.18, 0, 0) + up * (deep * 0.86), s + up * deep,
				s + Vector3(0.18, 0, 0) + up * (deep * 0.86), s + Vector3(0.32, 0, 0) + up * (deep * 0.35)], [0.0, 0.017, 0.02, 0.017, 0.0], [vein], 6)
	var rb := RandomNumberGenerator.new()
	rb.seed = 77
	for i in 9: # barnacles on the plates
		var u := rb.randf_range(0.12, 0.92)
		var c: Vector3 = (sp[1] as Vector3).lerp(sp[5], 0.12 + u * 0.8)
		var p := c + up * (lerpf(0.24, 0.3, sin(u * PI)) * 0.8 + 0.07) + Vector3(rb.randf_range(-0.17, 0.17), 0, 0)
		var rr := rb.randf_range(0.022, 0.036)
		g.tube([p - up * 0.03, p + up * 0.03], [rr * 1.35, rr * 0.8], [bone.darkened(0.14)], 7)
		g.blob(p + up * 0.03, Vector3(rr * 0.62, rr * 0.3, rr * 0.62), dusk.darkened(0.55), pb, 6, 4)
	for sx in [-1.0, 1.0]: # a coral fan rooted on the plates behind each shoulder
		var foot: Vector3 = (sp[1] as Vector3).lerp(sp[5], 0.6) + up * 0.29 + Vector3(sx * 0.2, 0, 0)
		var ccol := Color(0.97, 0.48, 0.44) if sx > 0.0 else Color(0.26, 0.78, 0.74)
		for b in 4:
			var reach := Vector3(sx * (0.05 * b - 0.02), 0.0, 0.0) + up * (0.21 - 0.02 * b) + along * (0.06 * (b - 1.5))
			g.tube([foot, foot + reach * 0.5 + up * 0.02, foot + reach], [0.026, 0.02, 0.012], [ccol], 6)
			g.blob(foot + reach, Vector3.ONE * 0.023, ccol.lightened(0.25), Basis.IDENTITY, 6, 5)
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.25, 0.3, -0.2), Vector3(0.17, 0.2, 0.2), dusk, Basis.IDENTITY, 16, 10)
		g.tube([Vector3(sx * 0.27, 0.2, -0.16), Vector3(sx * 0.28, 0.08, -0.12)], [0.115, 0.105], [dusk], 12)
		g.blob(Vector3(sx * 0.28, 0.058, -0.06), Vector3(0.13, 0.06, 0.17), dusk.darkened(0.1), Basis.IDENTITY, 14, 8)
		_claws(g, Vector3(sx * 0.28, 0.045, 0.08), Vector3(0, 0, 1), 3, 0.075, 0.032, 0.1, bone)
		g.blob(Vector3(sx * 0.27, 0.36, -0.08), Vector3(0.1, 0.09, 0.07), slate, Basis.IDENTITY, 10, 8)
	_part("Body", g, Vector3.ZERO)
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		ar.tube([Vector3(0, 0, 0), Vector3(sx * 0.09, -0.19, 0.08), Vector3(sx * 0.12, -0.42, 0.2)], [0.13, 0.12, 0.15], [hide, hide, dusk], 12)
		ar.blob(Vector3(sx * 0.03, 0.06, 0.0), Vector3(0.2, 0.14, 0.2), slate, Basis.IDENTITY, 16, 10) # shoulder slab
		ar.blob(Vector3(sx * 0.1, 0.13, -0.06), Vector3(0.09, 0.06, 0.09), pale, Basis.IDENTITY, 10, 6)
		ar.blob(Vector3(sx * 0.02, 0.19, 0.02), Vector3(0.12, 0.045, 0.11), moss, Basis.IDENTITY, 10, 6)
		for f in 3: # a fern in the moss
			var lean := Vector3(sx * (0.04 + 0.06 * f), 0.17 - 0.025 * f, -0.07 + 0.07 * f)
			var root := Vector3(sx * 0.02, 0.21, 0.02)
			ar.tube([root, root + lean * 0.6 + Vector3(0, 0.03, 0), root + lean], [0.022, 0.018, 0.0], [moss, leaf], 5)
		ar.blob(Vector3(sx * 0.115, -0.33, 0.15), Vector3(0.17, 0.12, 0.17), slate, Basis.IDENTITY, 14, 10) # stone bracer
		_ring(ar, Vector3(sx * 0.115, -0.33, 0.15), Vector3(0.172, 0, 0), Vector3(0, 0, 0.172), 0.014, vein)
		for k in 2: # kelp snagged on the bracer
			ar.fin(PackedVector2Array([Vector2(-0.03, 0.0), Vector2(0.03, 0.0), Vector2(0.045, -0.09), Vector2(0.02, -0.19), Vector2(0.035, -0.27), Vector2(0.0, -0.33),
				Vector2(-0.03, -0.24), Vector2(-0.012, -0.14), Vector2(-0.04, -0.07)]),
				_sheet(Vector3(sx * (0.27 - 0.02 * k), -0.36, 0.1 + 0.11 * k), Vector3(0.3 * sx, 0, 1.0 - 0.5 * k), Vector3(sx * 0.25, 1, 0)), 0.012, Color(0.2, 0.5, 0.3), Color(0.42, 0.72, 0.38))
		ar.blob(Vector3(sx * 0.12, -0.52, 0.26), Vector3(0.15, 0.11, 0.16), dusk, Basis.IDENTITY, 14, 10)
		_claws(ar, Vector3(sx * 0.12, -0.55, 0.38), Vector3(0, -0.25, 1), 3, 0.085, 0.045, 0.17, bone)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.36, 0.68, 0.2))
		_wobble(arm, Vector3(0.05, 0.0, 0.025), 1.2, sx * 0.9)
	var h := Geo.new()
	h.blob(Vector3(0, 0.02, 0.06), Vector3(0.24, 0.19, 0.22), hide, Basis.IDENTITY, 22, 14)
	h.blob(Vector3(0, -0.06, 0.2), Vector3(0.19, 0.11, 0.17), hide, Basis.IDENTITY, 18, 12)
	h.blob(Vector3(0, -0.105, 0.2), Vector3(0.19, 0.075, 0.175), belly, Basis.IDENTITY, 16, 10)
	h.blob(Vector3(0, 0.135, 0.09), Vector3(0.245, 0.07, 0.17), slate, Basis.IDENTITY, 18, 10) # brow slab
	h.blob(Vector3(0, 0.17, -0.03), Vector3(0.14, 0.05, 0.1), moss, Basis.IDENTITY, 10, 6)
	h.blob(Vector3(0.1, 0.2, 0.1), Vector3(0.075, 0.012, 0.05), Color(0.42, 0.9, 0.95, 0.4), Basis.IDENTITY, 10, 4) # a tide pool on its brow
	h.tube([Vector3(0, 0.03, 0.33), Vector3(0, 0.14, 0.4), Vector3(0, 0.25, 0.39)], [0.07, 0.05, 0.0], [pale, pale, bone], 8) # nose horn
	h.tube([Vector3(-0.12, -0.09, 0.31), Vector3(-0.17, -0.03, 0.36), Vector3(-0.22, 0.07, 0.35)], [0.04, 0.032, 0.0], [bone], 7) # tusks: one long and splayed,
	h.tube([Vector3(0.12, -0.09, 0.31), Vector3(0.14, -0.045, 0.355), Vector3(0.135, -0.005, 0.36)], [0.034, 0.028, 0.0], [bone], 7) # one a stub
	for sx in [-1.0, 1.0]:
		h.blob(Vector3(sx * 0.055, 0.0, 0.362), Vector3(0.016, 0.012, 0.01), dusk.darkened(0.5), Basis.IDENTITY, 6, 5)
	_tongue(h, [Vector3(0.02, -0.09, 0.3), Vector3(0.03, -0.1, 0.385), Vector3(0.045, -0.15, 0.405), Vector3(0.055, -0.22, 0.4), Vector3(0.058, -0.245, 0.394)], 0.05)
	var head := _part("Head", h, Vector3(0, 0.74, 0.34))
	_wobble(head, Vector3(0.04, 0.08, 0.03), 0.9)
	var e := Geo.new() # cross-eyed: both eyes stuck on its own horn
	_derp_eye(e, Vector3(-0.135, -0.016, 0.234), Vector3(0.068, 0.07, 0.042), Vector2(0.85, 0.1), 0.3)
	_derp_eye(e, Vector3(0.13, -0.008, 0.238), Vector3(0.05, 0.052, 0.034), Vector2(-0.85, -0.25), 0.3)
	_eyes_part(e, Vector3(0, 0.055, 0), head)
	var tl := Geo.new()
	tl.tube([Vector3(0, 0, 0), Vector3(0, -0.08, -0.2), Vector3(0, -0.1, -0.38)], [0.17, 0.13, 0.1], [hide, hide, dusk], 12)
	tl.blob(Vector3(0, -0.08, -0.5), Vector3(0.17, 0.15, 0.17), slate, Basis.IDENTITY, 16, 10)
	for k in 5:
		var a := TAU * float(k) / 5.0
		tl.blob(Vector3(cos(a) * 0.12, -0.08 + sin(a) * 0.1, -0.52 - 0.06 * cos(a * 2.0)), Vector3(0.07, 0.06, 0.07), pale, Basis.IDENTITY, 8, 6)
	_ring(tl, Vector3(0, -0.095, -0.37), Vector3(0.11, 0, 0), Vector3(0, 0.11, 0), 0.014, vein)
	var tail := _part("Tail", tl, Vector3(0, 0.36, -0.34))
	_wobble(tail, Vector3(0.0, 0.16, 0.0), 1.0)

# Frozen: a slim frost drake in rime armour: an icicle crown, a crystal heart and wings made of long ice blades.
func _build_rimewing() -> void:
	var deep := Color(0.27, 0.43, 0.8)
	var mid := Color(0.46, 0.67, 0.93)
	var frost := Color(0.93, 0.97, 1.0)
	var ice := Color(0.72, 0.96, 1.0, 0.4)
	var blade := Color(0.8, 0.95, 1.0, 0.72)
	var tp := [Vector3(0, 0.5, -0.08), Vector3(0, 0.54, -0.07), Vector3(0, 0.62, -0.04), Vector3(0, 0.74, 0.0), Vector3(0, 0.86, 0.04), Vector3(0, 0.94, 0.07)]
	var tw := [0.0, 0.14, 0.205, 0.225, 0.19, 0.1]
	var td := [0.0, 0.13, 0.19, 0.205, 0.17, 0.09]
	var g := Geo.new()
	g.loft(tp, tw, td, deep, frost, 0.3, 24)
	var heart := _on_loft(tp, tw, td, 0.79, 0.0, 1.0, 0.0)
	g.blob(heart + Vector3(0, 0, 0.012), Vector3(0.064, 0.064, 0.046), Color(1.0, 0.86, 0.96, 0.4), Basis.IDENTITY, 12, 8) # the pearl it carries in its chest
	_ring(g, heart + Vector3(0, 0, 0.004), Vector3(0.072, 0, 0), Vector3(0, 0.072, 0), 0.016, frost, 14)
	for k in 6: # frost petals round it
		var pa := TAU * k / 6.0 + 0.5
		g.tube([heart + Vector3(cos(pa) * 0.075, sin(pa) * 0.075, 0.0), heart + Vector3(cos(pa) * 0.14, sin(pa) * 0.14, -0.014)], [0.02, 0.0], [ice], 4)
	g.tube([Vector3(0, 0.92, 0.06), Vector3(0, 1.02, 0.09), Vector3(0, 1.12, 0.15), Vector3(0, 1.18, 0.2)], [0.1, 0.086, 0.08, 0.08], [deep, deep, mid, mid], 12) # long neck
	for k in 9: # a collar of ice needles where the neck meets the chest
		var a := TAU * k / 9.0
		var out := Vector3(sin(a), 0.0, cos(a))
		var at := Vector3(0, 0.93, 0.065) + out * Vector3(0.1, 0, 0.09)
		g.tube([at, at + out * (0.1 + 0.03 * (k % 2)) + Vector3(0, -0.07, 0)], [0.034, 0.0], [frost, ice], 5)
	for k in 4: # ice spurs down the spine
		var b := _on_loft(tp, tw, td, 0.62 + 0.09 * k, 0.0, -1.0, -0.02)
		g.tube([b, b + Vector3(0, 0.1, -0.13)], [0.038, 0.0], [ice], 4)
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.15, 0.5, -0.03), Vector3(0.115, 0.18, 0.15), deep, Basis.IDENTITY, 14, 10)
		g.tube([Vector3(sx * 0.14, 0.39, 0.04), Vector3(sx * 0.15, 0.21, -0.07), Vector3(sx * 0.15, 0.07, -0.01)], [0.076, 0.056, 0.06], [deep, mid, frost], 10)
		g.blob(Vector3(sx * 0.15, 0.23, -0.05), Vector3(0.062, 0.1, 0.06), frost, Basis(Vector3.RIGHT, 0.5), 10, 8) # shin guard
		g.blob(Vector3(sx * 0.15, 0.045, 0.06), Vector3(0.075, 0.045, 0.125), frost, Basis.IDENTITY, 12, 8)
		_claws(g, Vector3(sx * 0.15, 0.04, 0.16), Vector3(0, 0, 1), 3, 0.045, 0.022, 0.09, ice)
	_part("Body", g, Vector3.ZERO)
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		ar.tube([Vector3(0, 0, 0), Vector3(sx * 0.07, -0.11, 0.07), Vector3(sx * 0.05, -0.21, 0.17)], [0.058, 0.046, 0.042], [deep, mid, frost], 10)
		_claws(ar, Vector3(sx * 0.05, -0.22, 0.19), Vector3(0, -0.3, 1), 3, 0.026, 0.015, 0.07, ice)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.2, 0.84, 0.07))
		_wobble(arm, Vector3(0.1, 0.0, 0.04), 1.6, sx)
	# each wing is a fan of three long ice blades
	var long_blade := [Vector2(0.0, 0.0), Vector2(0.14, 0.085), Vector2(0.62, 0.05), Vector2(0.78, -0.01), Vector2(0.55, -0.09), Vector2(0.12, -0.075)]
	for sx in [-1.0, 1.0]:
		var w := Geo.new()
		for b in 3:
			var xf := Transform3D(Basis(Vector3.UP, sx * 0.45) * Basis(Vector3(0, 0, 1), sx * (0.75 - 0.5 * b)), Vector3(0, -0.05 * b, 0)).scaled_local(Vector3.ONE * (1.0 - 0.17 * b))
			w.fin(_outline(long_blade, sx), xf, 0.016, blade, ice)
			w.tube([xf * Vector3(sx * 0.02, 0.0, 0.0), xf * Vector3(sx * 0.74, -0.005, 0.0)], [0.014, 0.004], [frost], 5)
		var wing := _part("WingL" if sx < 0.0 else "WingR", w, Vector3(sx * 0.09, 0.86, -0.1))
		_wobble(wing, Vector3(0.0, 0.2, 0.1), 2.1, 0.0 if sx > 0.0 else PI)
	var tl := Geo.new()
	var tpts := [Vector3(0, 0, 0), Vector3(0, -0.07, -0.2), Vector3(0, -0.06, -0.44), Vector3(0, 0.04, -0.64), Vector3(0, 0.18, -0.78)]
	tl.tube(tpts, [0.12, 0.1, 0.072, 0.05, 0.034], [deep, deep, mid, mid, frost], 12)
	var tdir := Vector3(0, 0.7, -0.7).normalized()
	var shard := PackedVector2Array([Vector2(0, -0.03), Vector2(0.075, 0.06), Vector2(0.075, 0.2), Vector2(0, 0.32), Vector2(-0.075, 0.2), Vector2(-0.075, 0.06)])
	tl.fin(shard, _sheet(tpts[4], Vector3(0, 0.7, 0.7), tdir), 0.02, blade, ice)
	tl.fin(shard, _sheet(tpts[4], Vector3.RIGHT, tdir), 0.02, blade, ice)
	for k in 2:
		var b: Vector3 = (tpts[1 + k] as Vector3).lerp(tpts[2 + k], 0.5)
		tl.tube([b + Vector3(0, 0.06, 0), b + Vector3(0, 0.17, -0.07)], [0.03, 0.0], [ice], 4)
	var tail := _part("Tail", tl, Vector3(0, 0.56, -0.12))
	_wobble(tail, Vector3(0.05, 0.18, 0.0), 1.1)
	var h := Geo.new()
	h.blob(Vector3(0, 0.06, 0.0), Vector3(0.15, 0.14, 0.155), mid, Basis.IDENTITY, 20, 14)
	h.tube([Vector3(0, 0.03, 0.07), Vector3(0, 0.025, 0.18), Vector3(0, 0.02, 0.255), Vector3(0, 0.012, 0.3)], [0.1, 0.075, 0.048, 0.0], [mid, frost, frost, frost], 12)
	h.blob(Vector3(0, -0.04, 0.11), Vector3(0.072, 0.034, 0.11), frost, Basis.IDENTITY, 12, 8)
	h.tube([Vector3(0, 0.14, -0.04), Vector3(0, 0.3, -0.14), Vector3(0, 0.42, -0.3)], [0.045, 0.03, 0.0], [ice], 5) # icicle crown
	for sx in [-1.0, 1.0]:
		h.tube([Vector3(sx * 0.08, 0.12, -0.04), Vector3(sx * 0.17, 0.25, -0.12), Vector3(sx * 0.24, 0.33, -0.26)], [0.038, 0.026, 0.0], [ice], 5)
		h.blob(Vector3(sx * 0.02, 0.058, 0.245), Vector3(0.009, 0.008, 0.01), deep.darkened(0.3), Basis.IDENTITY, 6, 5)
		h.blob(Vector3(sx * 0.13, 0.0, 0.03), Vector3(0.035, 0.05, 0.07), frost, Basis.IDENTITY, 10, 8) # frosted cheeks
	_tongue(h, [Vector3(0.0, -0.01, 0.2), Vector3(-0.008, -0.016, 0.275), Vector3(-0.025, -0.05, 0.31), Vector3(-0.04, -0.115, 0.312), Vector3(-0.044, -0.138, 0.308)], 0.034)
	h.tube([Vector3(0.04, -0.012, 0.235), Vector3(0.048, -0.055, 0.25)], [0.017, 0.0], [Color(1.0, 0.99, 0.94)], 6) # a tooth that hangs outside
	var head := _part("Head", h, Vector3(0, 1.2, 0.22))
	head.scale = Vector3.ONE * 1.18
	_wobble(head, Vector3(0.05, 0.14, 0.03), 1.2)
	var e := Geo.new() # one eye up and away, the other on the floor
	_derp_eye(e, Vector3(-0.094, 0.016, 0.112), Vector3(0.072, 0.08, 0.044), Vector2(-0.55, 0.75), 0.3, Color(0.45, 0.8, 1.0))
	_derp_eye(e, Vector3(0.09, -0.006, 0.12), Vector3(0.052, 0.056, 0.035), Vector2(0.25, -0.85), 0.3, Color(0.45, 0.8, 1.0))
	_eyes_part(e, Vector3(0, 0.08, 0), head)

# Poison: a happy heap of lime jelly that sits in its own puddle and grows violet toadstools; the bulb on the big cap
# swells before it spores.
func _build_gloopcap() -> void:
	var goo := Color(0.62, 0.94, 0.3)
	var murk := Color(0.36, 0.76, 0.22)
	var pale := Color(0.87, 1.0, 0.62)
	var cap := Color(0.6, 0.31, 0.76)
	var spot := Color(0.78, 1.0, 0.3, 0.3)
	var stem := Color(0.95, 0.92, 0.82)
	var tp := [Vector3(0, 0.0, 0.0), Vector3(0, 0.05, 0.0), Vector3(0, 0.14, 0.0), Vector3(0, 0.3, 0.0), Vector3(0, 0.48, 0.01), Vector3(0, 0.64, 0.03),
		Vector3(0, 0.77, 0.05), Vector3(0, 0.85, 0.06), Vector3(0, 0.89, 0.06)]
	var tw := [0.0, 0.3, 0.42, 0.46, 0.41, 0.33, 0.23, 0.12, 0.0]
	var td := [0.0, 0.27, 0.38, 0.42, 0.37, 0.3, 0.21, 0.11, 0.0]
	var g := Geo.new()
	g.loft(tp, tw, td, goo, pale, 0.5, 30)
	g.blob(Vector3(0, 0.014, 0.03), Vector3(0.62, 0.022, 0.56), murk, Basis.IDENTITY, 24, 6) # the puddle it sits in
	var r := RandomNumberGenerator.new()
	r.seed = 41
	for i in 7:
		var a := TAU * float(i) / 7.0 + r.randf_range(-0.2, 0.2)
		g.blob(Vector3(cos(a) * 0.58, 0.012, 0.03 + sin(a) * 0.52), Vector3(r.randf_range(0.1, 0.17), 0.018, r.randf_range(0.09, 0.14)), murk, Basis.IDENTITY, 12, 5)
	for i in 6: # slow drips off its sides
		var a := -0.5 + 0.85 * i + r.randf_range(-0.15, 0.15)
		var p := _on_loft(tp, tw, td, r.randf_range(0.26, 0.4), clampf(cos(a) * 0.4, -0.38, 0.38), 1.0 if sin(a) > 0.0 else -1.0, -0.01)
		g.tube([p + Vector3(0, 0.03, 0), p - Vector3(0, 0.1, 0)], [0.03, 0.018], [goo], 8)
		g.blob(p - Vector3(0, 0.125, 0), Vector3(0.036, 0.046, 0.036), goo, Basis.IDENTITY, 10, 8)
	for k in 2: # rolls where it sags
		var fold: Array = []
		for j in 7:
			fold.append(_on_loft(tp, tw, td, 0.19 + 0.1 * k - 0.02 * cos((j - 3) * 0.6), (j - 3) * 0.09, 1.0, 0.004))
		g.tube(fold, [0.0, 0.012, 0.016, 0.018, 0.016, 0.012, 0.0], [murk], 6)
	for i in 7: # bubbles under the skin
		g.blob(_on_loft(tp, tw, td, r.randf_range(0.14, 0.56), r.randf_range(-0.32, 0.32), 1.0 if i % 3 != 0 else -1.0, -0.018), Vector3.ONE * r.randf_range(0.028, 0.05), pale, Basis.IDENTITY, 8, 6)
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.25, 0.1, 0.4), Vector3(0.13, 0.1, 0.13), goo, Basis.IDENTITY, 14, 10) # stubby feet
		if sx > 0.0: # one lid that never quite opens
			g.blob(_on_loft(tp, tw, td, 0.66, sx * 0.15, 1.0, -0.012) + Vector3(0, 0.028, 0), Vector3(0.078, 0.034, 0.054), goo, Basis(Vector3(0, 0, 1), -0.22), 12, 8)
		var base := _on_loft(tp, tw, td, 0.72, sx * 0.2, -1.0, -0.03) # a small toadstool on each shoulder
		var lean := Vector3(sx * 0.1, 0.13, -0.04)
		g.tube([base, base + lean], [0.035, 0.03], [stem], 8)
		g.blob(base + lean * 1.25, Vector3(0.1, 0.05, 0.1), cap, Basis(Vector3(0, 0, 1), -sx * 0.5), 12, 8)
		g.blob(base + lean * 1.25 + Vector3(sx * 0.02, 0.045, 0.02), Vector3(0.028, 0.012, 0.028), spot, Basis.IDENTITY, 6, 5)
	var m := _on_loft(tp, tw, td, 0.44, 0.0, 1.0, 0.0) # the mouth: slack, lopsided, tongue hanging out
	g.blob(m + Vector3(0, 0, -0.018), Vector3(0.135, 0.07, 0.042), Color(0.27, 0.13, 0.32), Basis(Vector3(0, 0, 1), 0.14), 14, 8)
	g.tube([m + Vector3(0.07, 0.06, 0.012), m + Vector3(0.068, 0.012, 0.022)], [0.022, 0.0], [Color(1, 1, 1)], 6)
	g.tube([m + Vector3(-0.06, -0.052, 0.012), m + Vector3(-0.064, -0.01, 0.022)], [0.02, 0.0], [Color(1, 1, 1)], 6)
	_tongue(g, [m + Vector3(-0.01, -0.02, -0.01), m + Vector3(-0.02, -0.04, 0.045), m + Vector3(-0.04, -0.1, 0.07), m + Vector3(-0.055, -0.19, 0.075), m + Vector3(-0.058, -0.22, 0.07)], 0.06)
	var body := _part("Body", g, Vector3.ZERO)
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		ar.tube([Vector3(0, 0, 0), Vector3(sx * 0.12, -0.05, 0.08), Vector3(sx * 0.19, -0.15, 0.13)], [0.095, 0.085, 0.075], [goo], 10)
		ar.blob(Vector3(sx * 0.2, -0.17, 0.14), Vector3(0.08, 0.075, 0.08), goo, Basis.IDENTITY, 10, 8)
		ar.tube([Vector3(sx * 0.2, -0.2, 0.14), Vector3(sx * 0.2, -0.29, 0.14)], [0.028, 0.016], [goo], 8)
		ar.blob(Vector3(sx * 0.2, -0.31, 0.14), Vector3(0.03, 0.04, 0.03), goo, Basis.IDENTITY, 8, 6)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.36, 0.5, 0.08))
		_wobble(arm, Vector3(0.1, 0.0, 0.1), 1.4, sx * 1.1)
	var cp := Geo.new()
	cp.tube([Vector3(0, -0.04, 0), Vector3(0.015, 0.1, 0)], [0.075, 0.062], [stem], 10)
	cp.blob(Vector3(0.02, 0.115, 0.0), Vector3(0.2, 0.04, 0.2), stem.darkened(0.12), Basis.IDENTITY, 18, 6)
	cp.blob(Vector3(0.02, 0.15, 0.0), Vector3(0.25, 0.13, 0.25), cap, Basis.IDENTITY, 22, 12)
	for k in 6: # glowing spots
		var a := TAU * float(k) / 6.0 + 0.4
		var rr := 0.15 if k % 2 == 0 else 0.09
		var y := 0.15 + 0.13 * sqrt(maxf(1.0 - (rr / 0.25) * (rr / 0.25), 0.0))
		cp.blob(Vector3(0.02 + cos(a) * rr, y, sin(a) * rr), Vector3(0.04, 0.016, 0.04) * (1.0 if k % 2 == 0 else 0.75), spot, Basis.IDENTITY, 8, 5)
	var capn := _part("Cap", cp, Vector3(0.02, 0.86, 0.04))
	capn.rotation = Vector3(0.08, 0.0, -0.16)
	_wobble(capn, Vector3(0.05, 0.0, 0.06), 1.2)
	var sc := Geo.new()
	sc.blob(Vector3.ZERO, Vector3(0.05, 0.06, 0.05), spot, Basis.IDENTITY, 10, 8)
	_part("Sac", sc, Vector3(0.02, 0.3, 0.0), capn)
	var e := Geo.new() # one eye far too big, the other half asleep
	var big := _on_loft(tp, tw, td, 0.66, -0.16, 1.0, -0.03)
	var small := _on_loft(tp, tw, td, 0.63, 0.15, 1.0, -0.02)
	_derp_eye(e, Vector3(big.x, 0.02, big.z), Vector3(0.095, 0.1, 0.055), Vector2(-0.6, 0.65), 0.28)
	_derp_eye(e, Vector3(small.x, -0.01, small.z), Vector3(0.056, 0.06, 0.04), Vector2(0.75, -0.4), 0.32)
	_eyes_part(e, Vector3(0, 0.64, 0), body)

# Fire: a stocky alley-cat boxer. Coal fur, linen wraps, mitts whose knuckles glow like stoked coals, a singed
# neckerchief, one chewed ear and an ember on the end of its bottlebrush tail.
func _build_sootfist() -> void:
	var coal := Color(0.29, 0.26, 0.33)
	var dusk := Color(0.17, 0.15, 0.21)
	var chest := Color(0.66, 0.6, 0.63)
	var ember := Color(1.0, 0.5, 0.14, 0.25)
	var hot := Color(1.0, 0.8, 0.32, 0.4)
	var linen := Color(0.95, 0.9, 0.78)
	var scarf := Color(0.87, 0.27, 0.16)
	var pink := Color(1.0, 0.6, 0.66)
	var bone := Color(0.98, 0.95, 0.87)
	var tp := [Vector3(0, 0.26, -0.02), Vector3(0, 0.3, -0.02), Vector3(0, 0.4, -0.01), Vector3(0, 0.55, 0.0), Vector3(0, 0.7, 0.02), Vector3(0, 0.8, 0.03), Vector3(0, 0.87, 0.04)]
	var tw := [0.0, 0.17, 0.24, 0.27, 0.29, 0.24, 0.14]
	var td := [0.0, 0.15, 0.2, 0.22, 0.22, 0.18, 0.11]
	var g := Geo.new()
	g.loft(tp, tw, td, coal, chest, 0.5, 24)
	for k in 5: # chest tuft
		var a := _on_loft(tp, tw, td, 0.73 - 0.03 * absf(k - 2.0), (k - 2) * 0.05, 1.0, -0.012)
		g.tube([a, a + Vector3((k - 2) * 0.014, -0.1, 0.05)], [0.036, 0.0], [chest], 6)
	for k in 3: # darker stripes over the back
		var bar: Array = []
		for j in 5:
			bar.append(_on_loft(tp, tw, td, 0.46 + 0.12 * k - 0.02 * absf(j - 2.0), (j - 2) * 0.09, -1.0, 0.004))
		g.tube(bar, [0.0, 0.02, 0.025, 0.02, 0.0], [dusk], 6)
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.16, 0.28, 0.0), Vector3(0.12, 0.15, 0.14), coal, Basis.IDENTITY, 14, 10)
		g.tube([Vector3(sx * 0.17, 0.2, 0.03), Vector3(sx * 0.18, 0.1, 0.0), Vector3(sx * 0.18, 0.05, 0.03)], [0.08, 0.065, 0.07], [coal, dusk, dusk], 10)
		g.blob(Vector3(sx * 0.18, 0.045, 0.09), Vector3(0.095, 0.05, 0.14), dusk, Basis.IDENTITY, 12, 8)
		_claws(g, Vector3(sx * 0.18, 0.035, 0.2), Vector3(0, 0, 1), 3, 0.05, 0.022, 0.07, bone)
	# the neckerchief: a knotted band and two singed tails
	_ring(g, Vector3(0, 0.865, 0.04), Vector3(0.175, 0, 0), Vector3(0, 0.03, 0.15), 0.048, scarf, 18)
	g.blob(Vector3(0.1, 0.845, 0.175), Vector3(0.055, 0.05, 0.045), scarf, Basis.IDENTITY, 8, 6)
	for k in 2:
		g.fin(PackedVector2Array([Vector2(0, 0.02), Vector2(0.07, -0.05), Vector2(0.055, -0.25), Vector2(0.0, -0.17), Vector2(-0.05, -0.27), Vector2(-0.065, -0.05)]),
			_sheet(Vector3(0.1 + 0.03 * k, 0.83, 0.2), Vector3(1.0, 0.0, -0.25 - 0.55 * k), Vector3(0.2 * (k * 2 - 1), 1.0, 0.25)), 0.014, scarf, Color(1.0, 0.62, 0.2, 0.5))
	_part("Body", g, Vector3.ZERO)
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		var elbow := Vector3(sx * 0.13, -0.17, 0.05)
		var wrist := Vector3(sx * 0.1, -0.3, 0.22)
		ar.blob(Vector3.ZERO, Vector3(0.11, 0.1, 0.1), coal, Basis.IDENTITY, 12, 8)
		ar.tube([Vector3.ZERO, elbow, wrist], [0.085, 0.08, 0.1], [coal], 12)
		var ax := (wrist - elbow).normalized()
		var u := ax.cross(Vector3.UP).normalized()
		for k in 3: # linen wraps
			var c := elbow.lerp(wrist, 0.3 + 0.26 * k)
			_ring(ar, c, u * (0.09 + 0.007 * k), ax.cross(u) * (0.09 + 0.007 * k), 0.022, linen, 12)
		var fist := wrist + Vector3(0.0, -0.06, 0.09)
		ar.blob(fist, Vector3(0.15, 0.135, 0.15), dusk, Basis.IDENTITY, 16, 12)
		for k in 4: # knuckles
			ar.blob(fist + Vector3((k - 1.5) * 0.065, -0.02, 0.132 - 0.012 * absf(k - 1.5)), Vector3(0.036, 0.042, 0.03), ember if k % 2 == 0 else hot, Basis.IDENTITY, 8, 6)
		ar.tube([fist + Vector3(-sx * 0.11, 0.02, 0.04), fist + Vector3(-sx * 0.17, 0.05, 0.1)], [0.05, 0.04], [dusk], 8) # thumb
		ar.blob(fist + Vector3(-sx * 0.18, 0.055, 0.11), Vector3(0.045, 0.045, 0.045), dusk, Basis.IDENTITY, 8, 6)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.3, 0.74, 0.04))
		_wobble(arm, Vector3(0.12, 0.0, 0.05), 1.7, sx * 1.2)
	var tl := Geo.new()
	var tpts: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0, 0.0, -0.16), Vector3(0.03, 0.12, -0.3), Vector3(0.07, 0.3, -0.34), Vector3(0.09, 0.46, -0.27)]
	tl.tube(tpts, [0.06, 0.07, 0.085, 0.095, 0.06], [coal, coal, coal, dusk, dusk], 12)
	tl.blob(tpts[4] + Vector3(0.0, 0.05, 0.02), Vector3(0.075, 0.09, 0.075), ember, Basis.IDENTITY, 10, 8)
	tl.tube([tpts[4] + Vector3(0, 0.1, 0.02), tpts[4] + Vector3(0.02, 0.25, 0.06)], [0.048, 0.0], [hot], 6)
	for k in 4: # bottlebrush fur
		var b := tpts[2].lerp(tpts[3], k / 3.0)
		tl.tube([b, b + Vector3(0.0, -0.03, -0.15)], [0.05, 0.0], [dusk], 6)
	var tail := _part("Tail", tl, Vector3(0, 0.36, -0.2))
	_wobble(tail, Vector3(0.0, 0.25, 0.08), 1.5)
	var h := Geo.new()
	h.blob(Vector3(0, 0.18, 0.0), Vector3(0.28, 0.235, 0.25), coal, Basis.IDENTITY, 24, 16)
	h.blob(Vector3(0, 0.09, 0.19), Vector3(0.14, 0.095, 0.1), chest, Basis.IDENTITY, 16, 10) # muzzle
	h.blob(Vector3(0, 0.135, 0.287), Vector3(0.032, 0.022, 0.02), pink, Basis.IDENTITY, 8, 6) # nose
	h.blob(Vector3(0, 0.045, 0.24), Vector3(0.075, 0.042, 0.04), Color(0.22, 0.1, 0.17), Basis.IDENTITY, 12, 8) # mouth
	h.tube([Vector3(0.045, 0.075, 0.268), Vector3(0.05, 0.02, 0.282)], [0.017, 0.0], [bone], 6)
	_tongue(h, [Vector3(-0.01, 0.04, 0.22), Vector3(-0.02, 0.03, 0.287), Vector3(-0.04, -0.02, 0.312), Vector3(-0.055, -0.09, 0.312), Vector3(-0.06, -0.118, 0.306)], 0.036)
	for sx in [-1.0, 1.0]:
		var tall := 0.21 if sx > 0.0 else 0.1 # the left ear was chewed down to a stub long ago
		var tip := Vector3(sx * 0.245, 0.33 + tall, -0.04)
		h.tube([Vector3(sx * 0.17, 0.33, -0.02), Vector3(sx * 0.215, 0.33 + tall * 0.6, -0.03), tip], [0.085, 0.06, 0.0 if sx > 0.0 else 0.04], [coal, coal, dusk], 8)
		if sx < 0.0:
			h.blob(tip, Vector3(0.042, 0.03, 0.04), dusk, Basis.IDENTITY, 8, 6)
		h.blob(Vector3(sx * 0.2, 0.36 + tall * 0.3, 0.025), Vector3(0.035, tall * 0.32, 0.02), pink, Basis(Vector3(0, 0, 1), -sx * 0.25), 8, 6)
		for k in 3: # cheek ruff
			h.tube([Vector3(sx * 0.22, 0.14 - 0.06 * k, 0.06), Vector3(sx * (0.37 - 0.03 * k), 0.1 - 0.09 * k, 0.03)], [0.055, 0.0], [coal], 6)
		for k in 2: # whiskers
			h.tube([Vector3(sx * 0.1, 0.1 - 0.03 * k, 0.26), Vector3(sx * 0.2, 0.125 - 0.06 * k, 0.26), Vector3(sx * 0.31, 0.12 - 0.1 * k, 0.23)], [0.007, 0.006, 0.0], [linen], 4)
	for k in 3: # scruff between the ears
		h.tube([Vector3((k - 1) * 0.06, 0.39, -0.02), Vector3((k - 1) * 0.09, 0.51 - 0.03 * absf(k - 1.0), -0.07)], [0.05, 0.0], [dusk], 6)
	var head := _part("Head", h, Vector3(0, 0.9, 0.05))
	_wobble(head, Vector3(0.05, 0.12, 0.04), 1.2)
	var e := Geo.new() # one eye on the crowd, one on its own nose
	_derp_eye(e, Vector3(-0.115, 0.012, 0.2), Vector3(0.078, 0.084, 0.046), Vector2(-0.6, 0.7), 0.3, Color(1.0, 0.72, 0.2))
	_derp_eye(e, Vector3(0.11, -0.01, 0.21), Vector3(0.055, 0.06, 0.036), Vector2(-0.8, -0.35), 0.32, Color(1.0, 0.72, 0.2))
	_eyes_part(e, Vector3(0, 0.22, 0), head)

# Water: a turtle pup under a dome of pink jelly. Bubbles and a lost starfish ride on the shell, it drips, and a dollop
# of the stuff sits on its head like a cap.
func _build_jelliback() -> void:
	var skin := Color(0.56, 0.88, 0.8)
	var deep := Color(0.27, 0.62, 0.66)
	var cream := Color(0.95, 0.99, 0.9)
	var jelly := Color(1.0, 0.56, 0.76, 0.72)
	var jelly_d := Color(0.92, 0.4, 0.64)
	var bubble := Color(1.0, 0.88, 0.94, 0.35)
	var star := Color(1.0, 0.72, 0.3)
	var tp := [Vector3(0, 0.02, 0.0), Vector3(0, 0.06, 0.0), Vector3(0, 0.16, 0.0), Vector3(0, 0.32, 0.01), Vector3(0, 0.48, 0.03), Vector3(0, 0.6, 0.05)]
	var tw := [0.0, 0.22, 0.3, 0.31, 0.25, 0.15]
	var td := [0.0, 0.2, 0.26, 0.26, 0.2, 0.12]
	var g := Geo.new()
	g.loft(tp, tw, td, skin, cream, 0.25, 24)
	for k in 3: # soft plates down the belly
		var bar: Array = []
		for j in 5:
			bar.append(_on_loft(tp, tw, td, 0.2 + 0.11 * k + 0.015 * absf(j - 2.0), (j - 2) * 0.075, 1.0, 0.002))
		g.tube(bar, [0.0, 0.009, 0.01, 0.009, 0.0], [deep], 5)
	var sc := Vector3(0, 0.37, -0.17) # the shell
	var sr := Vector3(0.38, 0.37, 0.27)
	g.blob(sc, sr, jelly, Basis.IDENTITY, 26, 16)
	_ring(g, sc + Vector3(0, 0, 0.1), Vector3(0.355, 0, 0), Vector3(0, 0.345, 0), 0.04, cream, 24)
	var r := RandomNumberGenerator.new()
	r.seed = 61
	for i in 12: # bubbles caught in it
		var a := r.randf_range(0.0, TAU)
		var up := r.randf_range(-0.55, 0.9)
		var cr := sqrt(1.0 - up * up)
		var dir := Vector3(cos(a) * cr, up, -absf(sin(a)) * cr - 0.25).normalized()
		g.blob(sc + dir * sr * 0.985, Vector3.ONE * r.randf_range(0.02, 0.048), bubble, Basis.IDENTITY, 8, 6)
	var sf := sc + Vector3(0.1, 0.5, -0.82).normalized() * sr # the starfish that got stuck
	for k in 5:
		var a := TAU * k / 5.0 + 0.3
		g.tube([sf, sf + Vector3(cos(a) * 0.085, sin(a) * 0.075, sin(a) * 0.03 + 0.01)], [0.03, 0.0], [star], 6)
	g.blob(sf, Vector3(0.036, 0.036, 0.026), star.lightened(0.2), Basis.IDENTITY, 8, 6)
	var rim_at: Array[float] = [1.05, 1.17, 1.83, 1.95]
	for k in 4: # drips off the rim
		var a := PI * rim_at[k]
		var p := sc + Vector3(cos(a) * 0.36, sin(a) * 0.35, 0.08)
		var drop := 0.06 + 0.035 * (k % 2)
		g.tube([p + Vector3(0, 0.03, 0), p - Vector3(0, drop, 0)], [0.032, 0.02], [jelly_d], 8)
		g.blob(p - Vector3(0, drop + 0.025, 0), Vector3(0.034, 0.042, 0.034), jelly_d, Basis.IDENTITY, 8, 6)
	for sx in [-1.0, 1.0]: # hind flippers splayed on the ground
		var turn := Basis(Vector3.UP, -sx * 0.6)
		g.blob(Vector3(sx * 0.3, 0.05, 0.2), Vector3(0.17, 0.045, 0.11), deep, turn, 14, 8)
		for k in 3:
			g.blob(Vector3(sx * 0.3, 0.05, 0.2) + turn * Vector3(sx * 0.15, 0.0, (k - 1) * 0.06), Vector3(0.036, 0.03, 0.036), skin, Basis.IDENTITY, 8, 6)
	g.tube([Vector3(0, 0.08, -0.38), Vector3(0, 0.05, -0.5), Vector3(0, 0.09, -0.58)], [0.055, 0.04, 0.0], [skin], 8) # stub of a tail
	_part("Body", g, Vector3.ZERO)
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		var lean := Basis(Vector3(0, 0, 1), sx * 0.55)
		ar.blob(lean * Vector3(0, -0.17, 0.03), Vector3(0.08, 0.21, 0.05), skin, lean, 14, 10)
		ar.blob(lean * Vector3(0, -0.33, 0.035), Vector3(0.06, 0.07, 0.042), deep, lean, 10, 8)
		for k in 2:
			ar.blob(lean * Vector3(0.02 * (k * 2 - 1), -0.12 - 0.1 * k, 0.072), Vector3(0.022, 0.026, 0.014), deep, lean, 6, 5)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.26, 0.47, 0.1))
		_wobble(arm, Vector3(0.1, 0.0, 0.16), 1.5, sx * 1.4)
	var h := Geo.new()
	h.blob(Vector3(0, 0.17, 0.02), Vector3(0.25, 0.21, 0.23), skin, Basis.IDENTITY, 24, 16)
	h.blob(Vector3(0, 0.1, 0.19), Vector3(0.13, 0.085, 0.09), cream, Basis.IDENTITY, 14, 10)
	h.tube([Vector3(0, 0.15, 0.25), Vector3(0, 0.128, 0.31), Vector3(0, 0.085, 0.305)], [0.045, 0.034, 0.0], [star.lerp(cream, 0.45)], 8) # a blunt little beak
	h.blob(Vector3(0, 0.05, 0.225), Vector3(0.07, 0.036, 0.04), Color(0.26, 0.1, 0.2), Basis.IDENTITY, 12, 8)
	_tongue(h, [Vector3(0.01, 0.045, 0.21), Vector3(0.02, 0.035, 0.272), Vector3(0.04, -0.015, 0.297), Vector3(0.055, -0.08, 0.297), Vector3(0.06, -0.107, 0.292)], 0.036)
	h.blob(Vector3(0, 0.335, -0.03), Vector3(0.19, 0.09, 0.18), jelly, Basis.IDENTITY, 18, 10) # the jelly cap
	for k in 4:
		var a := -0.9 + 0.75 * k
		var p := Vector3(sin(a) * 0.19, 0.3, cos(a) * 0.15 - 0.02)
		var drop := 0.05 + 0.035 * (k % 2)
		h.tube([p + Vector3(0, 0.03, 0), p - Vector3(0, drop, 0)], [0.03, 0.02], [jelly_d], 8)
		h.blob(p - Vector3(0, drop + 0.02, 0), Vector3(0.03, 0.038, 0.03), jelly_d, Basis.IDENTITY, 8, 6)
	for sx in [-1.0, 1.0]:
		h.blob(Vector3(sx * 0.175, 0.08, 0.14), Vector3(0.045, 0.03, 0.03), Color(1.0, 0.66, 0.74), Basis.IDENTITY, 8, 6) # blush
	var head := _part("Head", h, Vector3(0, 0.6, 0.08))
	_wobble(head, Vector3(0.05, 0.1, 0.06), 1.0)
	var e := Geo.new() # the small eye checks its nose, the big one checks the floor
	_derp_eye(e, Vector3(-0.11, 0.01, 0.195), Vector3(0.06, 0.066, 0.04), Vector2(0.8, 0.3), 0.32)
	_derp_eye(e, Vector3(0.115, 0.0, 0.19), Vector3(0.084, 0.092, 0.05), Vector2(0.35, -0.8), 0.3)
	_eyes_part(e, Vector3(0, 0.2, 0), head)
	var bb := Geo.new() # bubbles that never quite leave
	bb.blob(Vector3.ZERO, Vector3.ONE * 0.06, bubble, Basis.IDENTITY, 12, 8)
	bb.blob(Vector3(0.12, 0.1, 0.03), Vector3.ONE * 0.04, bubble, Basis.IDENTITY, 10, 8)
	bb.blob(Vector3(-0.06, 0.16, -0.02), Vector3.ONE * 0.028, bubble, Basis.IDENTITY, 8, 6)
	var bub := _part("Bubbles", bb, Vector3(0.3, 0.9, -0.2))
	_wobble(bub, Vector3(0.0, 0.5, 0.2), 0.7)

# Earth: a loaf-round glutton. Golden, toasted on top and scored like bread, cheeks stuffed, a sprout on its head, and
# a half-eaten gourd it will not put down.
func _build_nibbloaf() -> void:
	var honey := Color(0.97, 0.77, 0.34)
	var crust := Color(0.72, 0.46, 0.2)
	var cream := Color(1.0, 0.95, 0.8)
	var pink := Color(1.0, 0.62, 0.66)
	var leaf := Color(0.3, 0.62, 0.25)
	var rind := Color(0.78, 0.36, 0.2)
	var flesh := Color(1.0, 0.9, 0.62)
	var white := Color(1.0, 0.99, 0.94)
	var tp := [Vector3(0, 0.02, 0.0), Vector3(0, 0.07, 0.0), Vector3(0, 0.18, 0.0), Vector3(0, 0.36, 0.01), Vector3(0, 0.54, 0.02), Vector3(0, 0.68, 0.04), Vector3(0, 0.77, 0.05)]
	var tw := [0.0, 0.3, 0.4, 0.44, 0.38, 0.27, 0.16]
	var td := [0.0, 0.27, 0.36, 0.39, 0.33, 0.24, 0.14]
	var g := Geo.new()
	g.loft(tp, tw, td, honey, cream, 0.3, 28)
	for k in 3: # scored like a loaf across the back
		var cut: Array = []
		for j in 5:
			cut.append(_on_loft(tp, tw, td, 0.3 + 0.13 * k + 0.035 * (j - 2), (j - 2) * 0.1, -1.0, 0.004))
		g.tube(cut, [0.0, 0.022, 0.027, 0.022, 0.0], [crust], 6)
	for sx in [-1.0, 1.0]: # feet stuck straight out, soles to the world
		var f := Vector3(sx * 0.29, 0.1, 0.36)
		g.blob(f, Vector3(0.13, 0.12, 0.15), honey, Basis.IDENTITY, 14, 10)
		g.blob(f + Vector3(0, -0.012, 0.128), Vector3(0.055, 0.05, 0.03), pink, Basis.IDENTITY, 8, 6)
		for k in 3:
			g.blob(f + Vector3((k - 1) * 0.06, 0.07 - 0.015 * absf(k - 1.0), 0.118), Vector3(0.026, 0.026, 0.02), pink, Basis.IDENTITY, 6, 5)
	_part("Body", g, Vector3.ZERO)
	for sx in [-1.0, 1.0]: # arms wrapped round the snack
		var ar := Geo.new()
		ar.blob(Vector3.ZERO, Vector3(0.11, 0.1, 0.1), honey, Basis.IDENTITY, 12, 8)
		ar.tube([Vector3.ZERO, Vector3(-sx * 0.05, -0.08, 0.16), Vector3(-sx * 0.17, -0.1, 0.27)], [0.1, 0.085, 0.075], [honey], 10)
		ar.blob(Vector3(-sx * 0.19, -0.1, 0.29), Vector3(0.078, 0.072, 0.072), honey, Basis.IDENTITY, 10, 8)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.34, 0.56, 0.1))
		_wobble(arm, Vector3(0.05, 0.0, 0.03), 2.2, sx)
	var sn := Geo.new() # the gourd, with a bite out of its shoulder
	sn.blob(Vector3(0, -0.02, 0), Vector3(0.15, 0.14, 0.14), rind, Basis.IDENTITY, 18, 12)
	sn.blob(Vector3(-0.01, 0.1, 0.0), Vector3(0.1, 0.1, 0.1), rind, Basis.IDENTITY, 14, 10)
	sn.blob(Vector3(0.055, 0.135, 0.05), Vector3(0.085, 0.062, 0.08), flesh, Basis.IDENTITY, 12, 8)
	for k in 4: # tooth marks round the bite
		var a := 0.3 + 1.0 * k
		sn.blob(Vector3(0.055 + cos(a) * 0.07, 0.15, 0.05 + sin(a) * 0.065), Vector3(0.028, 0.03, 0.028), flesh.darkened(0.14), Basis.IDENTITY, 6, 5)
	sn.tube([Vector3(-0.05, 0.18, -0.03), Vector3(-0.07, 0.24, -0.04), Vector3(-0.1, 0.28, -0.03)], [0.022, 0.016, 0.012], [crust], 6)
	sn.fin(PackedVector2Array([Vector2(0, 0), Vector2(0.06, 0.05), Vector2(0.15, 0.03), Vector2(0.07, -0.04)]),
		_sheet(Vector3(-0.1, 0.28, -0.03), Vector3(-1.0, 0.25, 0.3), Vector3(0, 1, 0)), 0.012, leaf, leaf.lightened(0.35))
	var snack := _part("Snack", sn, Vector3(0.0, 0.48, 0.43))
	_wobble(snack, Vector3(0.04, 0.0, 0.05), 2.2)
	var tl := Geo.new() # a bun of a tail with its own leaf
	tl.blob(Vector3.ZERO, Vector3(0.13, 0.12, 0.12), honey, Basis.IDENTITY, 14, 10)
	tl.blob(Vector3(0, 0.05, -0.03), Vector3(0.1, 0.075, 0.09), crust, Basis.IDENTITY, 12, 8)
	tl.fin(PackedVector2Array([Vector2(0, 0), Vector2(0.05, 0.06), Vector2(0.13, 0.04), Vector2(0.06, -0.03)]),
		_sheet(Vector3(0, 0.11, -0.03), Vector3(0.6, 0.6, -0.5), Vector3(0, 1, 0)), 0.012, leaf, leaf.lightened(0.35))
	var tail := _part("Tail", tl, Vector3(0, 0.17, -0.38))
	_wobble(tail, Vector3(0.0, 0.2, 0.0), 2.0)
	var h := Geo.new()
	h.blob(Vector3(0, 0.2, 0.02), Vector3(0.33, 0.27, 0.29), honey, Basis.IDENTITY, 26, 16)
	h.blob(Vector3(0, 0.37, -0.04), Vector3(0.26, 0.12, 0.23), crust, Basis.IDENTITY, 18, 10) # toasted crown
	for sx in [-1.0, 1.0]:
		h.blob(Vector3(sx * 0.22, 0.1, 0.15), Vector3(0.16, 0.14, 0.14), cream.lerp(honey, 0.35), Basis.IDENTITY, 16, 12) # cheeks full of food
		h.blob(Vector3(sx * 0.27, 0.44, -0.04), Vector3(0.095, 0.095, 0.05), crust, Basis.IDENTITY, 12, 8) # round ears
		h.blob(Vector3(sx * 0.27, 0.44, -0.002), Vector3(0.055, 0.055, 0.025), pink, Basis.IDENTITY, 8, 6)
		for k in 3: # crumbs
			h.blob(Vector3(sx * (0.15 + 0.07 * k), 0.02 + 0.05 * k, 0.285 - 0.03 * k), Vector3.ONE * (0.018 - 0.003 * k), flesh, Basis.IDENTITY, 6, 5)
	h.blob(Vector3(0, 0.14, 0.27), Vector3(0.1, 0.07, 0.07), cream, Basis.IDENTITY, 12, 8) # muzzle
	h.blob(Vector3(0, 0.185, 0.337), Vector3(0.03, 0.02, 0.02), crust.darkened(0.35), Basis.IDENTITY, 8, 6) # nose
	h.blob(Vector3(0, 0.095, 0.315), Vector3(0.05, 0.03, 0.03), Color(0.3, 0.12, 0.16), Basis.IDENTITY, 10, 6) # mouth
	for sx in [-1.0, 1.0]: # buck teeth
		h.blob(Vector3(sx * 0.017, 0.108, 0.343), Vector3(0.017, 0.026, 0.012), white, Basis.IDENTITY, 8, 6)
	_tongue(h, [Vector3(0.02, 0.085, 0.3), Vector3(0.04, 0.07, 0.352), Vector3(0.075, 0.02, 0.368), Vector3(0.1, -0.04, 0.362), Vector3(0.105, -0.062, 0.357)], 0.03)
	h.tube([Vector3(0, 0.46, -0.04), Vector3(0.01, 0.56, -0.05), Vector3(0.03, 0.63, -0.03)], [0.022, 0.018, 0.014], [leaf], 6) # the sprout
	var lf := PackedVector2Array([Vector2(0, 0), Vector2(0.05, 0.06), Vector2(0.15, 0.07), Vector2(0.21, 0.0), Vector2(0.13, -0.05), Vector2(0.05, -0.04)])
	h.fin(lf, _sheet(Vector3(0.03, 0.63, -0.03), Vector3(1.0, 0.45, 0.2), Vector3(0, 1, 0)), 0.012, leaf, leaf.lightened(0.35))
	h.fin(lf, _sheet(Vector3(0.03, 0.63, -0.03), Vector3(-1.0, 0.7, -0.15), Vector3(0, 1, 0)), 0.012, leaf, leaf.lightened(0.35))
	var head := _part("Head", h, Vector3(0, 0.74, 0.06))
	_wobble(head, Vector3(0.04, 0.08, 0.05), 2.2)
	var e := Geo.new() # the little eye never leaves the snack; the big one has wandered off
	_derp_eye(e, Vector3(-0.125, 0.0, 0.252), Vector3(0.06, 0.066, 0.04), Vector2(0.45, -0.85), 0.32)
	_derp_eye(e, Vector3(0.125, 0.012, 0.247), Vector3(0.084, 0.092, 0.05), Vector2(0.7, 0.6), 0.3)
	_eyes_part(e, Vector3(0, 0.27, 0), head)

# Frozen: a waddling lump of packed snow with mitten flippers, a ruff of snow puffs, a beard of icicles and a crown of
# ice crystals. It has been licking the icicles again.
func _build_chillump() -> void:
	var snow := Color(0.96, 0.98, 1.0)
	var shade := Color(0.76, 0.87, 0.99)
	var deep := Color(0.3, 0.5, 0.86)
	var ice := Color(0.72, 0.96, 1.0, 0.4)
	var blush := Color(0.6, 0.8, 1.0)
	var tp := [Vector3(0, 0.03, 0.0), Vector3(0, 0.08, 0.0), Vector3(0, 0.2, 0.0), Vector3(0, 0.36, 0.0), Vector3(0, 0.5, 0.01), Vector3(0, 0.6, 0.02)]
	var tw := [0.0, 0.27, 0.36, 0.37, 0.3, 0.2]
	var td := [0.0, 0.25, 0.33, 0.34, 0.27, 0.18]
	var g := Geo.new()
	g.loft(tp, tw, td, shade, snow, 0.05, 26)
	for k in 3: # three ice studs down its front
		var at := _on_loft(tp, tw, td, 0.2 + 0.12 * k, 0.0, 1.0, -0.012)
		g.tube([at, at + Vector3(0, 0.0, 0.045)], [0.036, 0.0], [ice], 6)
	var r := RandomNumberGenerator.new()
	r.seed = 9
	for i in 10: # lumps where the snow was patted on
		var y := r.randf_range(0.14, 0.5)
		g.blob(_on_loft(tp, tw, td, y, r.randf_range(-0.26, 0.26), -1.0 if i % 2 == 0 else 1.0, -0.03), Vector3.ONE * r.randf_range(0.05, 0.085), snow, Basis.IDENTITY, 10, 8)
	for sx in [-1.0, 1.0]: # paddle feet
		var turn := Basis(Vector3.UP, -sx * 0.3)
		g.blob(Vector3(sx * 0.19, 0.045, 0.27), Vector3(0.13, 0.05, 0.18), deep, turn, 14, 8)
		for k in 3:
			g.blob(Vector3(sx * 0.19, 0.045, 0.27) + turn * Vector3((k - 1) * 0.075, 0.0, 0.16), Vector3(0.042, 0.036, 0.045), deep.lightened(0.15), Basis.IDENTITY, 8, 6)
	for k in 11: # the ruff
		var a := TAU * k / 11.0
		g.blob(Vector3(sin(a) * 0.21, 0.6 + 0.012 * (k % 2), 0.02 + cos(a) * 0.19), Vector3(0.085, 0.07, 0.085), snow, Basis.IDENTITY, 10, 8)
	g.blob(Vector3(0, 0.17, -0.34), Vector3(0.1, 0.1, 0.1), snow, Basis.IDENTITY, 12, 8) # snowball tail
	_part("Body", g, Vector3.ZERO)
	for sx in [-1.0, 1.0]: # mitten flippers
		var ar := Geo.new()
		var lean := Basis(Vector3(0, 0, 1), sx * 0.7)
		ar.blob(lean * Vector3(0, -0.11, 0.02), Vector3(0.075, 0.14, 0.07), shade, lean, 12, 8)
		ar.blob(lean * Vector3(0, -0.25, 0.03), Vector3(0.085, 0.09, 0.065), deep, lean, 12, 8)
		ar.blob(lean * Vector3(-sx * 0.07, -0.22, 0.05), Vector3(0.035, 0.045, 0.035), deep, lean, 8, 6) # thumb
		_ring(ar, lean * Vector3(0, -0.175, 0.025), lean * Vector3(0.082, 0, 0), Vector3(0, 0, 0.07), 0.026, snow, 12)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.3, 0.5, 0.06))
		_wobble(arm, Vector3(0.0, 0.0, 0.22), 2.4, sx * 1.6)
	var h := Geo.new()
	h.blob(Vector3(0, 0.2, 0.0), Vector3(0.27, 0.24, 0.25), snow, Basis.IDENTITY, 24, 16)
	for k in 5: # crown of crystals
		var a := -1.0 + 0.5 * k
		var base := Vector3(sin(a) * 0.14, 0.4 - 0.03 * absf(k - 2.0), -0.02)
		var up := Vector3(sin(a) * 0.5, 1.0, -0.15).normalized() * (0.24 - 0.05 * absf(k - 2.0))
		h.tube([base - up * 0.2, base + up * 0.55, base + up], [0.04, 0.046, 0.0], [ice], 6)
	for sx in [-1.0, 1.0]:
		h.blob(Vector3(sx * 0.17, 0.13, 0.17), Vector3(0.055, 0.04, 0.035), blush, Basis.IDENTITY, 8, 6)
	h.blob(Vector3(0, 0.2, 0.255), Vector3(0.042, 0.036, 0.04), deep, Basis.IDENTITY, 10, 8) # pebble of a nose
	h.blob(Vector3(0, 0.1, 0.225), Vector3(0.075, 0.045, 0.04), Color(0.16, 0.2, 0.42), Basis.IDENTITY, 12, 8) # mouth
	for k in 4: # icicle beard
		var x := (k - 1.5) * 0.085
		var drop := 0.16 - 0.04 * absf(k - 1.5)
		h.tube([Vector3(x, 0.02, 0.17 - 0.02 * absf(k - 1.5)), Vector3(x * 1.05, 0.02 - drop, 0.19 - 0.02 * absf(k - 1.5))], [0.034, 0.0], [ice], 6)
	_tongue(h, [Vector3(0.0, 0.09, 0.21), Vector3(0.005, 0.08, 0.27), Vector3(0.02, 0.03, 0.292), Vector3(0.03, -0.04, 0.29), Vector3(0.033, -0.066, 0.285)], 0.04)
	var head := _part("Head", h, Vector3(0, 0.63, 0.03))
	_wobble(head, Vector3(0.04, 0.1, 0.08), 1.4)
	var e := Geo.new() # one eye up at its own crown, one off to the side
	_derp_eye(e, Vector3(-0.115, 0.014, 0.205), Vector3(0.082, 0.09, 0.05), Vector2(0.3, 0.85), 0.3)
	_derp_eye(e, Vector3(0.115, -0.006, 0.212), Vector3(0.056, 0.062, 0.038), Vector2(0.85, -0.2), 0.32)
	_eyes_part(e, Vector3(0, 0.27, 0), head)

# Poison: a soot-black fox on four legs. Its socks, ear tips and the brush of its tail burn with green wispfire,
# crescents glow on its brow and flanks, and three wisps trail after it wherever it goes.
func _build_wispaw() -> void:
	var soot := Color(0.19, 0.18, 0.25)
	var fur := Color(0.36, 0.34, 0.44)
	var wisp := Color(0.5, 1.0, 0.25, 0.3)
	var wisp_hot := Color(0.86, 1.0, 0.55, 0.45)
	var bone := Color(0.98, 0.95, 0.87)
	var g := Geo.new()
	g.blob(Vector3(0, 0.5, -0.31), Vector3(0.18, 0.18, 0.16), soot, Basis.IDENTITY, 16, 10) # rump
	g.tube([Vector3(0, 0.5, -0.34), Vector3(0, 0.52, -0.2), Vector3(0, 0.53, 0.0), Vector3(0, 0.55, 0.18), Vector3(0, 0.6, 0.3)], [0.13, 0.19, 0.2, 0.19, 0.14], [soot], 14)
	g.blob(Vector3(0, 0.55, 0.25), Vector3(0.17, 0.19, 0.15), fur, Basis.IDENTITY, 16, 10) # chest
	for k in 5: # chest ruff
		var x := (k - 2) * 0.055
		g.tube([Vector3(x, 0.5 - 0.02 * absf(k - 2.0), 0.36), Vector3(x * 1.3, 0.36 + 0.03 * absf(k - 2.0), 0.43)], [0.05, 0.0], [fur], 6)
	g.tube([Vector3(0, 0.6, 0.28), Vector3(0, 0.68, 0.34), Vector3(0, 0.74, 0.38)], [0.14, 0.125, 0.12], [soot], 12) # neck
	var bib: Array = [] # a crescent low on the chest, under the ruff
	for j in 7:
		var ba := -1.2 + 2.4 * j / 6.0
		bib.append(Vector3(sin(ba) * 0.1, 0.3 + (1.0 - cos(ba)) * 0.075, 0.385 - absf(sin(ba)) * 0.06))
	g.tube(bib, [0.0, 0.012, 0.018, 0.022, 0.018, 0.012, 0.0], [wisp], 6)
	for k in 6: # hackles down the spine
		var z := 0.2 - 0.1 * k
		g.tube([Vector3(0, 0.69 - 0.006 * k, z), Vector3(0, 0.82 - 0.012 * k, z - 0.11)], [0.055, 0.0], [soot], 6)
	for sx in [-1.0, 1.0]:
		g.tube([Vector3(sx * 0.13, 0.46, 0.22), Vector3(sx * 0.17, 0.25, 0.25), Vector3(sx * 0.19, 0.07, 0.23)], [0.082, 0.06, 0.054], [soot, soot, wisp], 10)
		g.blob(Vector3(sx * 0.19, 0.045, 0.27), Vector3(0.072, 0.048, 0.095), wisp_hot, Basis.IDENTITY, 10, 8)
		g.blob(Vector3(sx * 0.13, 0.42, -0.27), Vector3(0.1, 0.16, 0.14), soot, Basis.IDENTITY, 14, 10) # haunch
		g.tube([Vector3(sx * 0.14, 0.32, -0.3), Vector3(sx * 0.14, 0.18, -0.37), Vector3(sx * 0.14, 0.07, -0.31)], [0.072, 0.052, 0.05], [soot, soot, wisp], 10)
		g.blob(Vector3(sx * 0.14, 0.045, -0.27), Vector3(0.066, 0.045, 0.09), wisp_hot, Basis.IDENTITY, 10, 8)
		var moon: Array = [] # a crescent on each flank
		for j in 7:
			var a := -1.25 + 2.5 * j / 6.0
			var dy := sin(a) * 0.085
			moon.append(Vector3(sx * (sqrt(0.04 - dy * dy) + 0.004), 0.535 + dy, -0.02 + (1.0 - cos(a)) * 0.07))
		g.tube(moon, [0.0, 0.012, 0.019, 0.022, 0.019, 0.012, 0.0], [wisp], 6)
	_part("Body", g, Vector3.ZERO)
	var tl := Geo.new() # the brush: soot at the root, fire the rest of the way
	var tdir := Vector3(0, 0.82, -0.45).normalized()
	tl.tube([Vector3(0, 0, 0), Vector3(0, 0.12, -0.16), Vector3(0, 0.36, -0.24), Vector3(0, 0.74, -0.2)], [0.08, 0.115, 0.105, 0.0], [soot, soot, wisp, wisp_hot], 10)
	var flame := PackedVector2Array([Vector2(0, -0.06), Vector2(0.2, 0.03), Vector2(0.27, 0.3), Vector2(0.15, 0.22), Vector2(0.17, 0.56), Vector2(0.02, 0.4),
		Vector2(-0.09, 0.72), Vector2(-0.16, 0.37), Vector2(-0.28, 0.46), Vector2(-0.23, 0.08)])
	tl.fin(flame, _sheet(Vector3(0, 0.1, -0.13), Vector3.RIGHT, tdir), 0.03, wisp, wisp_hot)
	tl.fin(flame, _sheet(Vector3(0, 0.1, -0.13), tdir.cross(Vector3.RIGHT), tdir), 0.03, wisp, wisp_hot)
	var tail := _part("Tail", tl, Vector3(0, 0.56, -0.42))
	_wobble(tail, Vector3(0.1, 0.3, 0.0), 1.6)
	var h := Geo.new()
	h.blob(Vector3(0, 0.08, 0.0), Vector3(0.235, 0.2, 0.21), soot, Basis.IDENTITY, 22, 14)
	h.tube([Vector3(0, 0.05, 0.1), Vector3(0, 0.035, 0.24), Vector3(0, 0.025, 0.33), Vector3(0, 0.02, 0.37)], [0.11, 0.076, 0.046, 0.0], [soot, fur, fur, fur], 12)
	h.blob(Vector3(0, 0.05, 0.352), Vector3(0.024, 0.018, 0.02), wisp_hot, Basis.IDENTITY, 8, 6) # a nose like a pilot light
	h.blob(Vector3(0, -0.035, 0.17), Vector3(0.07, 0.034, 0.13), fur, Basis.IDENTITY, 12, 8) # jaw hanging open
	h.blob(Vector3(0, -0.012, 0.2), Vector3(0.05, 0.02, 0.1), Color(0.24, 0.09, 0.2), Basis.IDENTITY, 10, 6)
	h.tube([Vector3(0.036, -0.005, 0.29), Vector3(0.04, -0.045, 0.3)], [0.013, 0.0], [bone], 6)
	h.tube([Vector3(-0.04, -0.03, 0.26), Vector3(-0.046, 0.012, 0.268)], [0.013, 0.0], [bone], 6)
	_tongue(h, [Vector3(0.0, -0.012, 0.2), Vector3(0.01, -0.015, 0.29), Vector3(0.03, -0.05, 0.325), Vector3(0.045, -0.13, 0.325), Vector3(0.05, -0.16, 0.318)], 0.032)
	for sx in [-1.0, 1.0]:
		h.tube([Vector3(sx * 0.13, 0.2, -0.04), Vector3(sx * 0.25, 0.4, -0.08), Vector3(sx * 0.36, 0.56, -0.1)], [0.1, 0.07, 0.0], [soot, soot, wisp], 8) # ears lit at the tips
		h.blob(Vector3(sx * 0.2, 0.31, -0.02), Vector3(0.042, 0.085, 0.02), fur, Basis(Vector3(0, 0, 1), -sx * 0.6), 8, 6)
		for k in 2: # cheek tufts
			h.tube([Vector3(sx * 0.19, 0.05 - 0.07 * k, 0.03), Vector3(sx * (0.38 - 0.05 * k), 0.0 - 0.12 * k, 0.0)], [0.062, 0.0], [soot if k == 0 else fur], 6)
	var brow: Array = [] # the crescent on its brow
	for j in 7:
		var a := -1.2 + 2.4 * j / 6.0
		var x := sin(a) * 0.09
		var y := 0.225 - (1.0 - cos(a)) * 0.055
		brow.append(Vector3(x, y, 0.21 * sqrt(maxf(1.0 - pow(x / 0.235, 2.0) - pow((y - 0.08) / 0.2, 2.0), 0.0)) + 0.006))
	h.tube(brow, [0.0, 0.012, 0.018, 0.022, 0.018, 0.012, 0.0], [wisp], 6)
	var head := _part("Head", h, Vector3(0, 0.72, 0.38))
	_wobble(head, Vector3(0.06, 0.14, 0.08), 1.3)
	var e := Geo.new() # one eye on the wisps behind it, one on the ground
	_derp_eye(e, Vector3(-0.1, 0.01, 0.158), Vector3(0.074, 0.08, 0.044), Vector2(-0.8, 0.5), 0.3, Color(0.55, 1.0, 0.3))
	_derp_eye(e, Vector3(0.1, -0.004, 0.162), Vector3(0.052, 0.056, 0.034), Vector2(0.2, -0.85), 0.32, Color(0.55, 1.0, 0.3))
	_eyes_part(e, Vector3(0, 0.12, 0), head)
	var w := Geo.new() # the wisps that follow it
	var spots: Array[Vector3] = [Vector3(0.52, 0.06, 0.16), Vector3(-0.5, 0.2, -0.1), Vector3(0.08, 0.3, -0.56)]
	for at in spots:
		w.blob(at, Vector3(0.062, 0.072, 0.062), wisp_hot, Basis.IDENTITY, 10, 8)
		w.tube([at + Vector3(0, 0.035, 0), at + Vector3(0.02, 0.2, -0.02)], [0.05, 0.0], [wisp], 6)
	var wisps := _part("Wisps", w, Vector3(0, 0.98, -0.05))
	_wobble(wisps, Vector3(0.0, 0.8, 0.0), 0.5)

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
