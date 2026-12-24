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
	"cindrake": {"name": "CINDRAKE", "element": "Fire", "color": Color(1.0, 0.5, 0.15), "line": Color(0.25, 0.16, 0.3), "height": 1.75, "gloss": 0.1,
		"basic": "CLAW RAKE", "signature": "KILN BURST", "charge": "%s stokes the kiln behind its ribs.", "totem": "creature_cindrake"},
	"tidewyrm": {"name": "TIDEWYRM", "element": "Water", "color": Color(0.35, 0.8, 1.0), "line": Color(0.07, 0.17, 0.27), "height": 1.5, "gloss": 0.2,
		"basic": "TAIL SLAP", "signature": "RAIN LASH", "charge": "%s turns the tide over its fluke, faster and faster.", "totem": "creature_tidewyrm"},
	"cragback": {"name": "CRAGBACK", "element": "Earth", "color": Color(0.2, 0.62, 0.24), "line": Color(0.12, 0.1, 0.16), "height": 1.5, "gloss": 0.05,
		"basic": "CLAW SWIPE", "signature": "BOULDER ROLL", "charge": "%s tucks in behind its plates and starts to rock.", "totem": "creature_cragback"},
	"rimewing": {"name": "RIMEWING", "element": "Frozen", "color": Color(0.6, 0.92, 1.0), "line": Color(0.1, 0.14, 0.32), "height": 1.7, "gloss": 0.28,
		"basic": "WING BUFFET", "signature": "WHITEOUT", "charge": "%s draws the cold in under its wings.", "totem": "creature_rimewing"},
	"gloopcap": {"name": "GLOOPCAP", "element": "Poison", "color": Color(0.45, 1.0, 0.15), "line": Color(0.3, 0.14, 0.32), "height": 1.5, "gloss": 0.7,
		"basic": "GOO SLAP", "signature": "SPORE VEIL", "charge": "%s swells. The bulb on its cap begins to smoke.", "totem": "creature_gloopcap"},
	"sootfist": {"name": "SOOTFIST", "element": "Fire", "color": Color(1.0, 0.5, 0.15), "line": Color(0.1, 0.06, 0.13), "height": 1.7, "gloss": 0.08,
		"basic": "JAB", "signature": "HAYMAKER", "charge": "%s winds one coal-hot fist all the way back.", "totem": "creature_sootfist"},
	"jelliback": {"name": "JELLIBACK", "element": "Water", "color": Color(0.35, 0.8, 1.0), "line": Color(0.3, 0.14, 0.32), "height": 1.3, "gloss": 0.6,
		"basic": "FLIPPER SLAP", "signature": "BUBBLE BURST", "charge": "%s puffs up. Its shell fills with bubbles.", "totem": "creature_jelliback"},
	"nibbloaf": {"name": "NIBBLOAF", "element": "Earth", "color": Color(0.2, 0.62, 0.24), "line": Color(0.3, 0.17, 0.08), "height": 1.4, "gloss": 0.08,
		"basic": "HEADBUTT", "signature": "FRUIT FLING", "charge": "%s stops chewing and weighs its snack in one paw.", "totem": "creature_nibbloaf"},
	"chillump": {"name": "CHILLUMP", "element": "Frozen", "color": Color(0.6, 0.92, 1.0), "line": Color(0.18, 0.27, 0.45), "height": 1.05, "gloss": 0.3,
		"basic": "SNOWBALL", "signature": "COLD SNAP", "charge": "%s holds its breath. Frost creeps out across the grass.", "totem": "creature_chillump"},
	"wispaw": {"name": "WISPAW", "element": "Poison", "color": Color(0.45, 1.0, 0.15), "line": Color(0.05, 0.03, 0.1), "height": 1.15, "gloss": 0.1,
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

## A lick of flame: a bent chain of soft blobs that narrow to a tip (vertex alpha below 1, so it glows). `dir` is the
## way it burns, `curl` bends it sideways.
func _flame(g: Geo, base: Vector3, dir: Vector3, length: float, width: float, col: Color, curl: float = 0.0) -> void:
	var d := dir.normalized()
	var side := d.cross(Vector3(0, 0, 1) if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
	for i in 6:
		var u := float(i) / 5.0
		var p := base + d * length * u + side * curl * length * u * u
		var w := width * (1.0 - 0.82 * u * u)
		g.blob(p, Vector3(w, w * 1.1 + length * 0.05, w), col, Basis.IDENTITY, 10, 7)

# Fire: a lean ash-grey drake with a furnace grate for a belly, ember spines down its back and a poker-spade tail.
func _build_cindrake() -> void:
	# Fire: a tall, lean, pale-lilac dragon standing in a wide stance: smooth narrow-waisted torso, a big apricot belly egg,
	# bracers on the forearms, long upright horns, huge bat wings with a teal-to-ember membrane and a tail ending in a flame.
	var skin := Color(0.82, 0.76, 0.9)
	var skin_d := Color(0.62, 0.55, 0.76)
	var apricot := Color(1.0, 0.68, 0.32)
	var teal := Color(0.3, 0.6, 0.62)
	var plum := Color(0.52, 0.4, 0.66)
	var bone := Color(0.99, 0.95, 0.84)
	var flame_o := Color(1.0, 0.5, 0.16, 0.25)
	var flame_t := Color(0.35, 0.95, 0.85, 0.25)
	var tp := [Vector3(0, 0.46, -0.08), Vector3(0, 0.52, -0.06), Vector3(0, 0.66, -0.03), Vector3(0, 0.82, -0.01), Vector3(0, 0.98, 0.0), Vector3(0, 1.1, 0.02), Vector3(0, 1.2, 0.05), Vector3(0, 1.27, 0.07)]
	var tw := [0.0, 0.22, 0.18, 0.16, 0.23, 0.26, 0.13, 0.075]
	var td := [0.0, 0.18, 0.16, 0.14, 0.17, 0.18, 0.1, 0.07]
	var g := Geo.new()
	g.loft(tp, tw, td, skin, skin.lightened(0.08), 0.5, 28)
	g.blob(Vector3(0, 0.62, 0.1), Vector3(0.155, 0.25, 0.1), apricot, Basis.IDENTITY, 24, 14) # belly egg
	g.blob(Vector3(-0.05, 0.7, 0.19), Vector3(0.05, 0.1, 0.03), Color(1.0, 0.9, 0.7, 0.4), Basis(Vector3.BACK, 0.3), 10, 8)
	g.tube([Vector3(-0.07, 1.06, 0.13), Vector3(0.0, 1.04, 0.17), Vector3(0.07, 1.06, 0.13)], [0.008, 0.01, 0.008], [skin_d], 5) # chest line
	g.tube([Vector3(0.0, 0.98, 0.15), Vector3(0.0, 0.9, 0.14)], [0.008, 0.006], [skin_d], 5)
	# legs: heavy thighs, a backward knee, a long shin and a three-clawed foot
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.24, 0.45, 0.0), Vector3(0.15, 0.25, 0.18), skin, Basis(Vector3.BACK, sx * 0.1), 20, 14)
		g.blob(Vector3(sx * 0.3, 0.26, -0.06), Vector3(0.07, 0.07, 0.07), skin_d, Basis.IDENTITY, 10, 8)
		g.tube([Vector3(sx * 0.28, 0.3, -0.05), Vector3(sx * 0.3, 0.17, 0.02), Vector3(sx * 0.3, 0.06, 0.1)], [0.085, 0.065, 0.055], [skin, skin, skin_d], 12)
		g.blob(Vector3(sx * 0.3, 0.035, 0.17), Vector3(0.07, 0.04, 0.13), skin_d, Basis.IDENTITY, 12, 8)
		_claws(g, Vector3(sx * 0.3, 0.03, 0.27), Vector3(0, -0.05, 1), 3, 0.05, 0.022, 0.1, bone)
	_part("Body", g, Vector3.ZERO)
	# arms with bracers: forearms held out and down, claws curled
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		ar.tube([Vector3(0, 0, 0), Vector3(sx * 0.15, -0.1, 0.07), Vector3(sx * 0.27, -0.3, 0.2)], [0.065, 0.05, 0.045], [skin, skin, skin], 10)
		ar.tube([Vector3(sx * 0.19, -0.17, 0.11), Vector3(sx * 0.27, -0.31, 0.2)], [0.068, 0.062], [plum], 10) # bracer
		ar.tube([Vector3(sx * 0.2, -0.17, 0.09), Vector3(sx * 0.17, -0.07, 0.05), Vector3(sx * 0.12, 0.05, 0.0)], [0.03, 0.022, 0.0], [plum], 7) # bracer spike
		ar.blob(Vector3(sx * 0.29, -0.34, 0.23), Vector3(0.055, 0.05, 0.06), skin, Basis.IDENTITY, 12, 8)
		_claws(ar, Vector3(sx * 0.29, -0.37, 0.27), Vector3(sx * 0.1, -0.5, 1), 3, 0.04, 0.014, 0.085, bone)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.22, 1.1, 0.03))
		_wobble(arm, Vector3(0.06, 0.0, 0.04), 1.4, sx)
	# wings: a plum arm and three finger bones, the membrane teal at the root and burning to apricot at its scalloped edge
	var web := [Vector2(0.0, 0.0), Vector2(0.2, 0.3), Vector2(0.42, 0.62), Vector2(0.58, 0.88), Vector2(0.76, 0.7), Vector2(0.78, 0.5), Vector2(0.7, 0.28), Vector2(0.55, 0.12), Vector2(0.48, -0.04), Vector2(0.28, -0.02), Vector2(0.12, -0.1)]
	for sx in [-1.0, 1.0]:
		var w := Geo.new()
		var xf := Transform3D(Basis(Vector3.UP, sx * 0.28), Vector3(0, 0, 0))
		w.fin(_outline(web, sx), xf, 0.012, Color(0.2, 0.5, 0.56), Color(0.95, 0.5, 0.35))
		w.tube([xf * Vector3(0, 0, 0), xf * Vector3(sx * 0.2, 0.3, 0.0), xf * Vector3(sx * 0.42, 0.62, 0.0), xf * Vector3(sx * 0.58, 0.88, 0.0)], [0.045, 0.037, 0.03, 0.014], [skin, skin, plum], 8)
		for tip in [Vector2(0.78, 0.5), Vector2(0.55, 0.12), Vector2(0.28, -0.02)]:
			w.tube([xf * Vector3(sx * 0.4, 0.58, 0.0), xf * Vector3(sx * tip.x, tip.y, 0.0)], [0.018, 0.006], [plum], 6)
		w.tube([xf * Vector3(sx * 0.57, 0.86, 0.0), xf * Vector3(sx * 0.6, 0.97, 0.0)], [0.016, 0.0], [bone], 6)
		var wing := _part("WingL" if sx < 0.0 else "WingR", w, Vector3(sx * 0.14, 1.02, -0.1))
		wing.rotation.z = -sx * 0.12
		wing.scale = Vector3.ONE * 1.35
		_wobble(wing, Vector3(0.0, 0.1, 0.1), 1.2, 0.0 if sx > 0.0 else PI)
	# tail: long, sweeping out to the side, a living flame at its tip
	var tl := Geo.new()
	var tpts := [Vector3(0, 0, 0), Vector3(0.0, -0.08, -0.2), Vector3(0.08, -0.16, -0.4), Vector3(0.28, -0.22, -0.5), Vector3(0.5, -0.2, -0.46), Vector3(0.66, -0.12, -0.36), Vector3(0.74, -0.04, -0.24)]
	tl.tube(tpts, [0.14, 0.115, 0.09, 0.07, 0.055, 0.042, 0.03], [skin, skin, skin, skin, skin, skin_d, plum], 12)
	var f0: Vector3 = tpts[6]
	_flame(tl, f0 + Vector3(0.0, 0.03, 0.0), Vector3(0.1, 1.0, 0.0), 0.38, 0.1, flame_o, 0.3)
	_flame(tl, f0 + Vector3(0.0, 0.03, 0.02), Vector3(-0.2, 1.0, 0.0), 0.3, 0.075, flame_t, -0.3)
	_flame(tl, f0 + Vector3(0.0, 0.0, 0.0), Vector3(0.3, 1.0, 0.0), 0.26, 0.06, flame_o, 0.4)
	var tail := _part("Tail", tl, Vector3(0, 0.5, -0.1))
	_wobble(tail, Vector3(0.0, 0.2, 0.04), 1.2)
	# head: a long, smooth, tilted wedge with a hooked brow, two tall horns and a lolling tongue
	var h := Geo.new()
	h.blob(Vector3(0, 0.03, 0.0), Vector3(0.13, 0.125, 0.15), skin, Basis.IDENTITY, 20, 14)
	h.tube([Vector3(0, 0.03, 0.08), Vector3(0, 0.0, 0.2), Vector3(0, -0.02, 0.29), Vector3(0, -0.03, 0.335)], [0.1, 0.075, 0.052, 0.028], [skin, skin, skin, skin_d], 12)
	h.blob(Vector3(0, -0.065, 0.19), Vector3(0.06, 0.03, 0.12), apricot.lightened(0.4), Basis.IDENTITY, 10, 6)
	for sx in [-1.0, 1.0]:
		h.tube([Vector3(sx * 0.07, 0.1, -0.02), Vector3(sx * 0.1, 0.25, -0.07), Vector3(sx * 0.07, 0.4, -0.1), Vector3(sx * 0.05, 0.5, -0.1)], [0.05, 0.042, 0.03, 0.0], [skin, skin, skin_d, plum], 9) # horns
		h.blob(Vector3(sx * 0.052, 0.085, 0.14), Vector3(0.03, 0.02, 0.05), skin_d, Basis.IDENTITY, 8, 6) # brow
		h.blob(Vector3(sx * 0.02, 0.0, 0.33), Vector3(0.008, 0.007, 0.01), skin_d.darkened(0.4), Basis.IDENTITY, 6, 5)
	_tongue(h, [Vector3(0.0, -0.045, 0.24), Vector3(0.012, -0.055, 0.31), Vector3(0.025, -0.09, 0.345), Vector3(0.03, -0.15, 0.35), Vector3(0.03, -0.18, 0.345)], 0.03)
	var head := _part("Head", h, Vector3(0, 1.3, 0.1))
	head.rotation.x = 0.1
	_wobble(head, Vector3(0.05, 0.1, 0.03), 1.0)
	var e := Geo.new()
	_derp_eye(e, Vector3(-0.07, 0.05, 0.095), Vector3(0.05, 0.05, 0.035), Vector2(-0.7, 0.5), 0.34, Color(0.45, 0.7, 1.0))
	_derp_eye(e, Vector3(0.068, 0.045, 0.1), Vector3(0.042, 0.045, 0.032), Vector2(0.5, -0.7), 0.34, Color(0.45, 0.7, 1.0))
	_eyes_part(e, Vector3(0, 0.05, 0), head)

# Water: a round river wyrm that sits back on its coiled tail: a sail down its spine, feathery coral gills, paddle
# flippers and a broad two-lobed fluke.
func _build_tidewyrm() -> void:
	# Water: a chubby teal river drake sitting in a splash of water: striped cream belly, a frilled white collar, wide
	# cream-and-blue fin ears, a crest and two curling whiskers, small webbed wings and a two-lobed fluke on a thick tail.
	var teal := Color(0.34, 0.68, 0.76)
	var teal_d := Color(0.2, 0.47, 0.6)
	var cream := Color(0.98, 0.88, 0.6)
	var cream_d := Color(0.86, 0.74, 0.46)
	var white := Color(0.97, 0.98, 1.0)
	var navy := Color(0.14, 0.3, 0.48)
	var bone := Color(0.96, 0.95, 0.9)
	var drop := Color(0.75, 0.93, 1.0, 0.3)
	var bp := [Vector3(0, 0.1, -0.05), Vector3(0, 0.17, -0.04), Vector3(0, 0.34, -0.02), Vector3(0, 0.52, 0.0), Vector3(0, 0.67, 0.03), Vector3(0, 0.77, 0.06), Vector3(0, 0.83, 0.08)]
	var bw := [0.0, 0.34, 0.47, 0.45, 0.36, 0.25, 0.17]
	var bd := [0.0, 0.3, 0.4, 0.38, 0.3, 0.21, 0.15]
	var g := Geo.new()
	g.loft(bp, bw, bd, teal, cream, 0.62, 30)
	for k in 7: # belly ridges: pale bands pressed across the cream
		var y := 0.22 + 0.075 * k
		var w := 0.34 - 0.02 * absf(float(k) - 2.0) * 0.8
		g.tube([_on_loft(bp, bw, bd, y, -w, 1.0, 0.0), _on_loft(bp, bw, bd, y, -w * 0.5, 1.0, 0.004), _on_loft(bp, bw, bd, y, 0.0, 1.0, 0.006), _on_loft(bp, bw, bd, y, w * 0.5, 1.0, 0.004), _on_loft(bp, bw, bd, y, w, 1.0, 0.0)], [0.0, 0.012, 0.013, 0.012, 0.0], [cream_d], 5)
	# frilled collar: a ring of overlapping white scallops
	for k in 16:
		var a := TAU * float(k) / 16.0
		var rr := 0.25 + 0.02 * sin(a * 2.0)
		g.blob(Vector3(sin(a) * rr, 0.82 + 0.02 * cos(a), 0.09 + cos(a) * rr * 0.82), Vector3(0.1, 0.075, 0.07), white, Basis(Vector3.UP, a), 12, 8)
	# legs: thick haunches, the feet splayed forward with pads and three white claws
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.42, 0.24, 0.12), Vector3(0.21, 0.2, 0.27), teal, Basis.IDENTITY, 18, 12)
		g.blob(Vector3(sx * 0.42, 0.14, 0.42), Vector3(0.17, 0.13, 0.19), teal, Basis(Vector3.RIGHT, 0.25), 16, 10)
		g.blob(Vector3(sx * 0.42, 0.12, 0.58), Vector3(0.12, 0.08, 0.04), cream_d, Basis.IDENTITY, 12, 8)
		for k in 3:
			var o := (float(k) - 1.0) * 0.075
			g.tube([Vector3(sx * 0.42 + o, 0.2, 0.58), Vector3(sx * 0.42 + o * 1.3, 0.27, 0.65)], [0.026, 0.0], [bone], 7)
	_part("Body", g, Vector3.ZERO)
	# small arms resting on the belly
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		ar.tube([Vector3(0, 0, 0), Vector3(sx * 0.1, -0.12, 0.1), Vector3(sx * 0.0, -0.2, 0.2)], [0.085, 0.075, 0.065], [teal], 10)
		ar.blob(Vector3(sx * -0.01, -0.21, 0.225), Vector3(0.07, 0.06, 0.06), teal, Basis.IDENTITY, 12, 8)
		for k in 3:
			var o := (float(k) - 1.0) * 0.035
			ar.tube([Vector3(sx * -0.01 + o, -0.22, 0.265), Vector3(sx * -0.01 + o, -0.25, 0.3)], [0.016, 0.0], [bone], 6)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.33, 0.66, 0.07))
		_wobble(arm, Vector3(0.05, 0.0, 0.03), 1.4, sx)
	# wings: small, webbed, teal with a pale scalloped edge
	var web := [Vector2(0.0, 0.0), Vector2(0.1, 0.3), Vector2(0.3, 0.45), Vector2(0.4, 0.28), Vector2(0.34, 0.14), Vector2(0.28, 0.02), Vector2(0.18, -0.12), Vector2(0.08, -0.1)]
	for sx in [-1.0, 1.0]:
		var w := Geo.new()
		var xf := Transform3D(Basis(Vector3.UP, sx * 0.55), Vector3.ZERO)
		w.fin(_outline(web, sx), xf, 0.012, teal, cream)
		w.blob(xf * Vector3(sx * 0.2, 0.1, -0.03), Vector3(0.17, 0.12, 0.012), white, Basis(Vector3.UP, sx * 0.55), 14, 8)
		w.tube([xf * Vector3(0, 0, 0), xf * Vector3(sx * 0.1, 0.3, 0.0), xf * Vector3(sx * 0.3, 0.45, 0.0)], [0.035, 0.028, 0.012], [teal_d], 7)
		var wing := _part("WingL" if sx < 0.0 else "WingR", w, Vector3(sx * 0.2, 0.62, -0.2))
		wing.rotation.z = -sx * 0.25
		wing.scale = Vector3.ONE * 1.7
		_wobble(wing, Vector3(0.0, 0.14, 0.1), 1.6, 0.0 if sx > 0.0 else PI)
	# tail: thick, swung round to the side, a ruffle of white scallops along the back, a two-lobed fluke
	var tl := Geo.new()
	var tpts := [Vector3(0, 0, 0), Vector3(0.14, 0.0, -0.2), Vector3(0.34, 0.04, -0.3), Vector3(0.58, 0.12, -0.28), Vector3(0.74, 0.24, -0.2), Vector3(0.82, 0.38, -0.14)]
	tl.tube(tpts, [0.2, 0.17, 0.14, 0.11, 0.085, 0.07], [teal, teal, teal, teal, teal_d, teal_d], 14)
	for k in 5:
		var b: Vector3 = tpts[k]
		tl.blob(b + Vector3(0, 0.13 - 0.01 * k, 0.0), Vector3(0.07, 0.055, 0.06), white, Basis.IDENTITY, 10, 8)
	var fl := Vector3(0.82, 0.38, -0.14)
	tl.fin(PackedVector2Array([Vector2(0, 0), Vector2(0.14, 0.1), Vector2(0.28, 0.3), Vector2(0.2, 0.22), Vector2(0.08, 0.28), Vector2(0.0, 0.34), Vector2(-0.08, 0.28), Vector2(-0.2, 0.22), Vector2(-0.28, 0.3), Vector2(-0.14, 0.1)]), _sheet(fl, Vector3(1, 0, 0.1), Vector3(0.2, 1, 0)), 0.02, teal_d, cream)
	var tail := _part("Tail", tl, Vector3(0.1, 0.22, -0.3))
	_wobble(tail, Vector3(0.0, 0.14, 0.05), 1.3)
	# head: round, friendly, a short snout and a wide open smile; fin ears, crest and whiskers
	var h := Geo.new()
	h.blob(Vector3(0, 0.0, 0.0), Vector3(0.3, 0.26, 0.27), teal, Basis.IDENTITY, 26, 18)
	h.blob(Vector3(0, -0.06, 0.2), Vector3(0.17, 0.12, 0.14), teal, Basis.IDENTITY, 18, 12)
	h.blob(Vector3(0, -0.095, 0.27), Vector3(0.12, 0.05, 0.07), Color(0.75, 0.18, 0.28), Basis.IDENTITY, 14, 8) # open mouth
	h.blob(Vector3(0, -0.15, 0.2), Vector3(0.1, 0.03, 0.09), cream, Basis.IDENTITY, 10, 6)
	h.tube([Vector3(-0.14, -0.06, 0.26), Vector3(-0.08, -0.1, 0.32), Vector3(0.0, -0.11, 0.335), Vector3(0.08, -0.1, 0.32), Vector3(0.14, -0.06, 0.26)], [0.008, 0.009, 0.009, 0.009, 0.008], [navy], 5)
	for sx in [-1.0, 1.0]:
		h.blob(Vector3(sx * 0.03, 0.0, 0.335), Vector3(0.01, 0.008, 0.008), navy, Basis.IDENTITY, 6, 5)
		var fin_o := PackedVector2Array([Vector2(0, 0), Vector2(0.13, 0.04), Vector2(0.3, 0.2), Vector2(0.14, 0.18), Vector2(0.2, 0.3), Vector2(0.04, 0.2), Vector2(-0.02, 0.1)])
		h.fin(_outline([Vector2(0, 0), Vector2(0.13, 0.04), Vector2(0.3, 0.2), Vector2(0.14, 0.18), Vector2(0.2, 0.3), Vector2(0.04, 0.2), Vector2(-0.02, 0.1)], sx), _sheet(Vector3(sx * 0.27, 0.03, -0.03), Vector3(sx * 0.9, 0.0, -0.45), Vector3(0.0, 1.0, 0.1)), 0.018, cream, navy)
		var wk: Array = [Vector3(sx * 0.1, 0.2, 0.0), Vector3(sx * 0.14, 0.36, -0.02), Vector3(sx * 0.24, 0.47, -0.02), Vector3(sx * 0.37, 0.46, 0.02), Vector3(sx * 0.4, 0.4, 0.04)]
		h.tube(wk, [0.014, 0.012, 0.011, 0.01, 0.014], [cream_d], 6)
	h.fin(PackedVector2Array([Vector2(-0.07, 0), Vector2(0.0, 0.34), Vector2(0.07, 0.0), Vector2(0.0, -0.04)]), _sheet(Vector3(0, 0.2, 0.02), Vector3(1, 0, 0), Vector3(0, 1, 0.15)), 0.02, navy, teal_d)
	_tongue(h, [Vector3(0.04, -0.12, 0.3), Vector3(0.06, -0.14, 0.34), Vector3(0.07, -0.19, 0.35), Vector3(0.07, -0.25, 0.34)], 0.04)
	var head := _part("Head", h, Vector3(0, 1.0, 0.1))
	head.scale = Vector3.ONE * 1.1
	_wobble(head, Vector3(0.03, 0.08, 0.03), 1.0)
	var ey := Geo.new()
	_derp_eye(ey, Vector3(-0.115, 0.06, 0.225), Vector3(0.065, 0.075, 0.04), Vector2(-0.6, 0.5), 0.5)
	_derp_eye(ey, Vector3(0.115, 0.055, 0.225), Vector3(0.058, 0.068, 0.038), Vector2(0.65, -0.55), 0.5)
	_eyes_part(ey, Vector3(0, 0.06, 0), head)
	# splash round the base
	var sp := Geo.new()
	sp.blob(Vector3(0, 0.0, 0.1), Vector3(0.85, 0.014, 0.6), Color(0.65, 0.88, 0.98, 0.5), Basis.IDENTITY, 28, 4)
	for s in [Vector3(0.6, 0.25, 0.1), Vector3(-0.62, 0.18, 0.2), Vector3(0.7, 0.4, -0.1), Vector3(-0.5, 0.3, 0.5)]:
		sp.blob(s, Vector3(0.035, 0.05, 0.035), drop, Basis.IDENTITY, 8, 6)
	_part("Splash", sp, Vector3.ZERO)

# Earth: a hunched, knuckle-walking crag beast: slab plates with green veins in the seams, shovel claws, a nose horn
# and a boulder on its tail.
func _build_cragback() -> void:
	# Earth: a hunched, armour-plated sea titan, rust red over deep blue, every plate seamed with glowing cyan circuit lines,
	# black spikes down its shoulders and back, enormous fan-clawed fists, a white jaw and a four-fingered fin on its tail.
	var red := Color(0.78, 0.22, 0.18)
	var red_d := Color(0.55, 0.14, 0.15)
	var blue := Color(0.2, 0.36, 0.6)
	var blue_d := Color(0.14, 0.24, 0.45)
	var grey := Color(0.58, 0.62, 0.66)
	var white := Color(0.93, 0.94, 0.96)
	var cyan := Color(0.55, 0.92, 1.0, 0.22)
	var black := Color(0.1, 0.1, 0.14)
	var tp := [Vector3(0, 0.34, -0.2), Vector3(0, 0.42, -0.14), Vector3(0, 0.56, -0.07), Vector3(0, 0.7, 0.0), Vector3(0, 0.84, 0.08), Vector3(0, 0.95, 0.15), Vector3(0, 1.02, 0.2)]
	var tw := [0.0, 0.3, 0.38, 0.42, 0.45, 0.35, 0.2]
	var td := [0.0, 0.26, 0.32, 0.34, 0.34, 0.27, 0.15]
	var g := Geo.new()
	g.loft(tp, tw, td, blue, grey, 0.5, 30)
	# glowing seams: three belts of hex lines wrapping the torso
	for k in 4:
		var y := 0.48 + 0.14 * k
		var belt: Array = []
		var br: Array = []
		for j in 9:
			var x := -0.34 + 0.085 * j
			belt.append(_on_loft(tp, tw, td, y + (0.025 if j % 2 == 0 else -0.025), x * (0.8 + 0.06 * k), 1.0, 0.004))
			br.append(0.011)
		g.tube(belt, br, [cyan], 5)
	g.tube([_on_loft(tp, tw, td, 0.5, 0.0, 1.0, 0.004), _on_loft(tp, tw, td, 0.72, 0.0, 1.0, 0.004), _on_loft(tp, tw, td, 0.9, 0.0, 1.0, 0.004)], [0.011, 0.011, 0.011], [cyan], 5)
	# legs: huge red thighs ringed with cyan, blue shins, white talons
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.36, 0.4, 0.02), Vector3(0.24, 0.3, 0.27), red, Basis.IDENTITY, 24, 16)
		_ring(g, Vector3(sx * 0.36, 0.4, 0.2), Vector3(0.16, 0, 0), Vector3(0, 0.2, 0), 0.012, cyan, 18)
		_ring(g, Vector3(sx * 0.36, 0.4, 0.22), Vector3(0.08, 0, 0), Vector3(0, 0.1, 0), 0.012, cyan, 14)
		g.tube([Vector3(sx * 0.38, 0.22, 0.08), Vector3(sx * 0.4, 0.12, 0.14), Vector3(sx * 0.4, 0.05, 0.2)], [0.15, 0.13, 0.11], [red_d, blue_d, blue_d], 12)
		g.blob(Vector3(sx * 0.4, 0.04, 0.26), Vector3(0.14, 0.05, 0.17), red_d, Basis.IDENTITY, 14, 8)
		_claws(g, Vector3(sx * 0.4, 0.045, 0.4), Vector3(0, -0.03, 1), 3, 0.09, 0.034, 0.17, white)
	# plates and black spikes down the back and across the shoulders
	for k in 6:
		var y := 0.62 + 0.07 * k
		var b := _on_loft(tp, tw, td, y, 0.0, -1.0, 0.0)
		g.blob(b + Vector3(0, 0.0, -0.01), Vector3(0.13 - 0.01 * k, 0.05, 0.07), red, Basis.IDENTITY, 12, 8)
		g.tube([b + Vector3(0, 0.0, -0.04), b + Vector3(0, 0.06, -0.17)], [0.045 - 0.003 * k, 0.0], [black], 8)
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.46, 0.92, 0.1), Vector3(0.23, 0.2, 0.22), red, Basis.IDENTITY, 18, 12)
		for k in 2:
			g.tube([Vector3(sx * (0.46 + 0.05 * k), 1.03, 0.08 - 0.07 * k), Vector3(sx * (0.5 + 0.1 * k), 1.19 - 0.04 * k, 0.04 - 0.1 * k)], [0.055, 0.0], [black], 8)
	g.blob(Vector3(0, 0.8, 0.2), Vector3(0.3, 0.12, 0.14), red, Basis(Vector3.RIGHT, 0.3), 20, 10)
	g.blob(Vector3(0, 0.62, 0.27), Vector3(0.12, 0.1, 0.05), red_d, Basis.IDENTITY, 12, 8)
	_part("Body", g, Vector3.ZERO)
	# arms: massive, blue forearms capped in red, a cyan glyph circle on each, fans of long white claws
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		var raised: bool = sx > 0.0
		var elbow := Vector3(sx * 0.2, 0.0 + (0.08 if raised else -0.1), 0.14)
		var wrist := Vector3(sx * 0.36, (0.2 if raised else -0.22), 0.3)
		ar.tube([Vector3(0, 0, 0), elbow, wrist], [0.16, 0.18, 0.19], [red, blue, blue], 14)
		var fdir := Vector3(sx * 0.8, 0.35 if raised else -0.55, 0.25).normalized()
		var fc := wrist + fdir * 0.14
		ar.blob(fc, Vector3(0.12, 0.2, 0.2), blue, Basis.looking_at(fdir, Vector3.UP), 18, 12)
		ar.blob(wrist + Vector3(0, 0, 0.1), Vector3(0.12, 0.12, 0.22), blue_d, Basis.IDENTITY, 14, 10)
		_ring(ar, fc + Vector3(0, 0.0, 0.17), Vector3(0.1, 0, 0), Vector3(0, 0.11, 0), 0.013, cyan, 18)
		_ring(ar, fc + Vector3(0, 0.0, 0.175), Vector3(0.05, 0, 0), Vector3(0, 0.055, 0), 0.013, cyan, 12)
		var side := fdir.cross(Vector3(0, 0, 1)).normalized()
		for k in 4:
			var o := (float(k) - 1.5) * 0.11
			var base := fc + side * o + fdir * 0.14
			ar.tube([base, base + fdir * 0.1 + side * o * 0.5, base + fdir * 0.21 + side * o * 1.0 + Vector3(0, 0, 0.04)], [0.045, 0.035, 0.0], [white], 8)
		ar.tube([wrist + Vector3(0, 0.12, 0.0), wrist + Vector3(0, 0.22, -0.04)], [0.05, 0.0], [black], 7)
		ar.tube([wrist + Vector3(0, 0.12, 0.1), wrist + Vector3(0, 0.24, 0.08)], [0.045, 0.0], [black], 7)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.42, 0.88, 0.06))
		_wobble(arm, Vector3(0.06, 0.0, 0.04), 1.2, sx)
	# tail: thick, ridged, ending in a red four-fingered fin
	var tl := Geo.new()
	var tpts := [Vector3(0, 0, 0), Vector3(0.0, -0.04, -0.22), Vector3(0.08, -0.06, -0.44), Vector3(0.26, -0.03, -0.58), Vector3(0.46, 0.04, -0.62)]
	tl.tube(tpts, [0.2, 0.16, 0.12, 0.09, 0.07], [blue, blue, blue_d, blue_d, red], 14)
	for k in 3:
		var b: Vector3 = (tpts[k] as Vector3).lerp(tpts[k + 1], 0.5)
		tl.tube([b + Vector3(0, 0.1, 0), b + Vector3(0, 0.2, -0.05)], [0.045, 0.0], [black], 7)
	for f in 4:
		var a := -0.45 + 0.3 * float(f)
		tl.tube([tpts[4], (tpts[4] as Vector3) + Vector3(0.16 * cos(a), 0.2 * sin(a + 0.8) + 0.04, -0.03 - 0.02 * f), (tpts[4] as Vector3) + Vector3(0.3 * cos(a) + 0.08, 0.36 * sin(a + 0.9), -0.05 - 0.03 * f)], [0.05, 0.045, 0.0], [red], 8)
	var tail := _part("Tail", tl, Vector3(0, 0.4, -0.2))
	_wobble(tail, Vector3(0.0, 0.2, 0.04), 1.1)
	# head: blue wedge with cyan face glyphs, white lower jaw, swept red crest horns and a loose tongue
	var h := Geo.new()
	h.blob(Vector3(0, 0.02, 0.0), Vector3(0.24, 0.19, 0.25), blue, Basis.IDENTITY, 24, 16)
	h.tube([Vector3(0, 0.0, 0.1), Vector3(0, -0.02, 0.26), Vector3(0, -0.03, 0.37), Vector3(0, -0.035, 0.42)], [0.18, 0.14, 0.1, 0.06], [blue, blue, blue_d, blue_d], 14)
	h.blob(Vector3(0, -0.1, 0.24), Vector3(0.14, 0.07, 0.2), white, Basis.IDENTITY, 18, 10)
	h.blob(Vector3(0, -0.085, 0.4), Vector3(0.04, 0.03, 0.04), white, Basis.IDENTITY, 10, 8)
	_ring(h, Vector3(0, 0.1, 0.19), Vector3(0.1, 0, 0), Vector3(0, 0.0, 0.0), 0.0, cyan, 2)
	for sx in [-1.0, 1.0]:
		var gl: Array = []
		var gr: Array = []
		for k in 14:
			var a := TAU * float(k) / 13.0
			gl.append(Vector3(sx * 0.1 + cos(a) * 0.06, 0.12 + sin(a) * 0.05, 0.19 - 0.02 * absf(cos(a))))
			gr.append(0.009)
		h.tube(gl, gr, [cyan], 5)
		h.tube([Vector3(sx * 0.14, 0.1, 0.0), Vector3(sx * 0.2, 0.22, -0.16), Vector3(sx * 0.26, 0.28, -0.34)], [0.08, 0.065, 0.0], [red, red, red_d], 9)
		h.tube([Vector3(sx * 0.05, 0.16, 0.05), Vector3(sx * 0.08, 0.3, -0.1), Vector3(sx * 0.1, 0.34, -0.28)], [0.06, 0.05, 0.0], [red, red, red_d], 9)
	_tongue(h, [Vector3(0.0, -0.1, 0.34), Vector3(0.01, -0.12, 0.42), Vector3(0.025, -0.16, 0.46), Vector3(0.03, -0.23, 0.46), Vector3(0.03, -0.26, 0.455)], 0.04)
	var head := _part("Head", h, Vector3(0, 1.0, 0.24))
	_wobble(head, Vector3(0.04, 0.08, 0.02), 1.0)
	var ey := Geo.new()
	_derp_eye(ey, Vector3(-0.115, 0.07, 0.205), Vector3(0.062, 0.062, 0.04), Vector2(-0.6, 0.6), 0.32, Color(1.0, 0.85, 0.2))
	_derp_eye(ey, Vector3(0.11, 0.065, 0.207), Vector3(0.055, 0.055, 0.038), Vector2(0.6, -0.6), 0.32, Color(1.0, 0.85, 0.2))
	_eyes_part(ey, Vector3(0, 0.07, 0), head)
	# spray: glowing droplets off the claws
	var sp := Geo.new()
	for s in [Vector3(-0.8, 0.5, 0.5), Vector3(-0.72, 0.62, 0.4), Vector3(0.85, 0.9, 0.35), Vector3(0.78, 1.0, 0.25)]:
		sp.blob(s, Vector3(0.03, 0.045, 0.03), cyan, Basis.IDENTITY, 8, 6)
	_part("Sac", sp, Vector3.ZERO)

# Frozen: a slim frost drake in rime armour: an icicle crown, a crystal heart and wings made of long ice blades.
func _build_rimewing() -> void:
	# Frozen: a hunched pearl-white and deep-blue armoured dragon: a smooth swept helm of a head on a long curved neck, a
	# huge glowing pearl set in each shoulder, heavy forearms inscribed with red line-glyphs and white claws, translucent
	# frost wings and a long tail ending in a pale four-fingered fin.
	var pearl := Color(0.93, 0.95, 1.0)
	var pearl_d := Color(0.72, 0.78, 0.9)
	var navy := Color(0.17, 0.3, 0.55)
	var navy_d := Color(0.11, 0.2, 0.42)
	var red := Color(0.86, 0.22, 0.3)
	var rose := Color(0.84, 0.6, 0.88)
	var glow := Color(0.9, 0.7, 1.0, 0.22)
	var ice := Color(0.72, 0.92, 1.0)
	var bone := Color(0.97, 0.98, 1.0)
	var tp := [Vector3(0, 0.38, -0.1), Vector3(0, 0.48, -0.06), Vector3(0, 0.62, -0.02), Vector3(0, 0.78, 0.02), Vector3(0, 0.92, 0.08), Vector3(0, 1.02, 0.15)]
	var tw := [0.0, 0.26, 0.24, 0.27, 0.32, 0.2]
	var td := [0.0, 0.22, 0.2, 0.22, 0.25, 0.17]
	var g := Geo.new()
	g.loft(tp, tw, td, navy, pearl, 0.55, 28)
	# chest plate: a white shield with a red chevron, belly plates banded in navy and red
	g.blob(Vector3(0, 0.88, 0.17), Vector3(0.27, 0.19, 0.12), pearl, Basis(Vector3.RIGHT, 0.3), 22, 14)
	g.tube([_on_loft(tp, tw, td, 0.99, -0.2, 1.0, 0.03), _on_loft(tp, tw, td, 0.84, 0.0, 1.0, 0.05), _on_loft(tp, tw, td, 0.99, 0.2, 1.0, 0.03)], [0.012, 0.014, 0.012], [red], 6)
	for k in 3:
		var y := 0.5 + 0.1 * k
		g.tube([_on_loft(tp, tw, td, y, -0.2, 1.0, 0.0), _on_loft(tp, tw, td, y, -0.1, 1.0, 0.01), _on_loft(tp, tw, td, y, 0.0, 1.0, 0.012), _on_loft(tp, tw, td, y, 0.1, 1.0, 0.01), _on_loft(tp, tw, td, y, 0.2, 1.0, 0.0)], [0.0, 0.012, 0.013, 0.012, 0.0], [red if k % 2 == 0 else pearl_d], 5)
	g.tube([_on_loft(tp, tw, td, 0.46, 0.0, 1.0, 0.0), _on_loft(tp, tw, td, 0.7, 0.0, 1.0, 0.01)], [0.016, 0.016], [pearl_d], 5)
	# back fins
	for k in 3:
		var b := _on_loft(tp, tw, td, 0.62 + 0.14 * k, 0.0, -1.0, 0.0)
		g.fin(PackedVector2Array([Vector2(0, 0), Vector2(0.1 - 0.02 * k, 0.04), Vector2(0.02, 0.2)]), _sheet(b, Vector3(0, 0.3, -1), Vector3(0, 1, 0)), 0.012, navy_d, pearl_d)
	# legs: pale thighs, a pearl at each knee, navy shins and broad white talons
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.3, 0.34, 0.02), Vector3(0.19, 0.27, 0.22), pearl, Basis(Vector3.BACK, sx * 0.15), 20, 14)
		g.tube([Vector3(sx * 0.33, 0.12, 0.0), Vector3(sx * 0.34, 0.4, 0.04)], [0.0, 0.0], [red], 4)
		g.blob(Vector3(sx * 0.34, 0.26, 0.2), Vector3(0.055, 0.055, 0.03), glow, Basis.IDENTITY, 12, 8)
		g.blob(Vector3(sx * 0.34, 0.25, 0.185), Vector3(0.09, 0.09, 0.05), rose, Basis.IDENTITY, 14, 10)
		g.tube([Vector3(sx * 0.34, 0.2, 0.05), Vector3(sx * 0.36, 0.1, 0.12), Vector3(sx * 0.37, 0.04, 0.18)], [0.11, 0.09, 0.08], [navy, navy, pearl], 12)
		g.blob(Vector3(sx * 0.37, 0.035, 0.26), Vector3(0.09, 0.04, 0.15), pearl, Basis.IDENTITY, 14, 8)
		_claws(g, Vector3(sx * 0.37, 0.035, 0.38), Vector3(0, -0.04, 1), 3, 0.06, 0.028, 0.13, bone)
	_part("Body", g, Vector3.ZERO)
	# shoulder pearls
	for sx in [-1.0, 1.0]:
		var pr := Geo.new()
		pr.blob(Vector3.ZERO, Vector3(0.17, 0.17, 0.15), pearl_d, Basis.IDENTITY, 20, 14)
		pr.blob(Vector3(0, 0, 0.1), Vector3(0.115, 0.115, 0.07), rose, Basis.IDENTITY, 18, 12)
		pr.blob(Vector3(0, 0, 0.14), Vector3(0.07, 0.07, 0.04), glow, Basis.IDENTITY, 14, 10)
		for k in 8:
			var a := TAU * float(k) / 8.0
			pr.tube([Vector3(sin(a) * 0.1, cos(a) * 0.1, 0.13), Vector3(sin(a) * 0.175, cos(a) * 0.175, 0.07)], [0.014, 0.014], [pearl], 5)
		_part("PearlL" if sx < 0.0 else "PearlR", pr, Vector3(sx * 0.4, 1.0, 0.08))
	# arms: heavy navy forearms with red glyph rings and a fan of white claws
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		var raised: bool = sx > 0.0
		var wrist := Vector3(sx * 0.3, (-0.18 if raised else -0.3), 0.3)
		ar.tube([Vector3(0, 0, 0), Vector3(sx * 0.16, -0.1, 0.12), wrist], [0.1, 0.12, 0.13], [pearl, navy, navy], 14)
		ar.blob(wrist + Vector3(sx * 0.03, -0.1, 0.07), Vector3(0.15, 0.2, 0.09), navy, Basis.IDENTITY, 18, 12)
		_ring(ar, wrist + Vector3(sx * 0.03, -0.1, 0.155), Vector3(0.085, 0, 0), Vector3(0, 0.13, 0), 0.011, red, 18)
		_ring(ar, wrist + Vector3(sx * 0.03, -0.1, 0.16), Vector3(0.04, 0, 0), Vector3(0, 0.06, 0), 0.011, red, 12)
		for k in 3:
			var o := (float(k) - 1.0) * 0.08
			ar.tube([wrist + Vector3(sx * 0.03 + o, -0.26, 0.08), wrist + Vector3(sx * 0.03 + o * 1.3, -0.36, 0.14), wrist + Vector3(sx * 0.03 + o * 1.5, -0.42, 0.22)], [0.04, 0.032, 0.0], [bone], 8)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.4, 0.98, 0.08))
		_wobble(arm, Vector3(0.06, 0.0, 0.04), 1.3, sx)
	# wings: translucent frost sails with pearly veins, swept up behind
	var web := [Vector2(0.0, 0.0), Vector2(0.15, 0.3), Vector2(0.35, 0.58), Vector2(0.55, 0.82), Vector2(0.62, 0.62), Vector2(0.75, 0.55), Vector2(0.7, 0.36), Vector2(0.82, 0.25), Vector2(0.6, 0.1), Vector2(0.38, 0.0), Vector2(0.2, -0.08)]
	for sx in [-1.0, 1.0]:
		var w := Geo.new()
		var xf := Transform3D(Basis(Vector3.UP, sx * 0.3), Vector3.ZERO)
		w.fin(_outline(web, sx), xf, 0.01, ice.lerp(Color(0.8, 0.75, 1.0), 0.4), Color(0.85, 0.95, 1.0, 0.7))
		for tip in [Vector2(0.55, 0.82), Vector2(0.75, 0.55), Vector2(0.82, 0.25), Vector2(0.6, 0.1)]:
			w.tube([xf * Vector3(0, 0, 0), xf * Vector3(sx * tip.x * 0.5, tip.y * 0.5, 0.0), xf * Vector3(sx * tip.x, tip.y, 0.0)], [0.025, 0.014, 0.005], [pearl_d], 6)
		var wing := _part("WingL" if sx < 0.0 else "WingR", w, Vector3(sx * 0.18, 0.95, -0.14))
		wing.rotation.z = -sx * 0.2
		wing.scale = Vector3.ONE * 1.2
		_wobble(wing, Vector3(0.0, 0.1, 0.08), 1.2, 0.0 if sx > 0.0 else PI)
	# tail: long, pale underneath, a fan of four blue fingers at its end
	var tl := Geo.new()
	var tpts := [Vector3(0, 0, 0), Vector3(0.0, -0.02, -0.22), Vector3(0.1, -0.04, -0.44), Vector3(0.3, 0.0, -0.58), Vector3(0.5, 0.1, -0.6), Vector3(0.62, 0.2, -0.54)]
	tl.tube(tpts, [0.17, 0.14, 0.115, 0.09, 0.07, 0.055], [navy, navy, navy, navy_d, navy_d, navy_d], 14)
	for f in 4:
		var a := -0.5 + 0.34 * float(f)
		tl.tube([tpts[5], (tpts[5] as Vector3) + Vector3(0.08 + 0.04 * cos(a), 0.1 * sin(a + 0.9), -0.02 * f), (tpts[5] as Vector3) + Vector3(0.18 + 0.1 * cos(a), 0.3 * sin(a + 1.0), -0.03 * f)], [0.04, 0.035, 0.0], [navy, navy_d, pearl_d], 8)
	var tail := _part("Tail", tl, Vector3(0, 0.44, -0.1))
	_wobble(tail, Vector3(0.0, 0.2, 0.04), 1.1)
	# head: a smooth pearl helm with a long swept crest, a navy snout and red cheek lines
	var h := Geo.new()
	h.blob(Vector3(0, 0.02, 0.0), Vector3(0.17, 0.14, 0.2), pearl, Basis.IDENTITY, 24, 16)
	h.tube([Vector3(0, 0.02, 0.1), Vector3(0, -0.01, 0.2), Vector3(0, -0.04, 0.28)], [0.12, 0.09, 0.06], [navy, navy, navy_d], 12)
	h.tube([Vector3(0, 0.1, -0.02), Vector3(0, 0.16, -0.16), Vector3(0, 0.12, -0.34), Vector3(0, 0.02, -0.46)], [0.12, 0.1, 0.07, 0.0], [pearl, pearl, pearl_d, pearl_d], 12) # swept crest
	h.blob(Vector3(0, 0.15, -0.02), Vector3(0.1, 0.05, 0.14), pearl, Basis.IDENTITY, 14, 8)
	for sx in [-1.0, 1.0]:
		h.tube([Vector3(sx * 0.1, 0.0, 0.08), Vector3(sx * 0.12, -0.04, 0.17), Vector3(sx * 0.07, -0.07, 0.27)], [0.014, 0.014, 0.012], [red], 5)
		h.blob(Vector3(sx * 0.17, -0.02, -0.02), Vector3(0.05, 0.07, 0.07), pearl_d, Basis.IDENTITY, 10, 8)
	_tongue(h, [Vector3(0.0, -0.085, 0.2), Vector3(0.01, -0.1, 0.26), Vector3(0.02, -0.14, 0.29), Vector3(0.02, -0.2, 0.28)], 0.03)
	# the neck, curving out of the shoulders
	var nk := Geo.new()
	nk.tube([Vector3(0, 0, 0), Vector3(0, 0.1, 0.1), Vector3(0, 0.2, 0.12)], [0.15, 0.115, 0.1], [navy, navy, pearl], 14)
	_part("Neck", nk, Vector3(0, 1.0, 0.12))
	var head := _part("Head", h, Vector3(0, 1.3, 0.28))
	head.rotation.x = 0.15
	_wobble(head, Vector3(0.04, 0.1, 0.03), 1.0)
	var ey := Geo.new()
	_derp_eye(ey, Vector3(-0.085, 0.04, 0.14), Vector3(0.05, 0.048, 0.033), Vector2(-0.6, 0.5), 0.34, Color(1.0, 0.78, 0.2))
	_derp_eye(ey, Vector3(0.085, 0.036, 0.14), Vector3(0.046, 0.044, 0.032), Vector2(0.6, -0.6), 0.34, Color(1.0, 0.78, 0.2))
	_eyes_part(ey, Vector3(0, 0.04, 0), head)
	# water-glass droplets drifting round the wings and claws
	var sp := Geo.new()
	for s in [Vector3(-0.7, 0.8, 0.0), Vector3(0.8, 1.1, 0.1), Vector3(-0.45, 0.3, 0.4), Vector3(0.6, 0.4, 0.35), Vector3(0.9, 0.7, -0.1)]:
		sp.blob(s, Vector3(0.025, 0.04, 0.025), Color(0.8, 0.95, 1.0, 0.3), Basis.IDENTITY, 8, 6)
	_part("Sac", sp, Vector3.ZERO)

# Poison: a happy heap of lime jelly that sits in its own puddle and grows violet toadstools; the bulb on the big cap
# swells before it spores.
func _build_gloopcap() -> void:
	# Poison: a vast lilac jelly sitting in a puddle of itself: a smooth hooded head with a flat grin and two stubby points,
	# a wobbling belly with soft creases, arms hanging at its sides, round soles turned to the front with three horn spikes.
	var jel := Color(0.84, 0.58, 0.9)
	var jel_l := Color(0.95, 0.76, 0.96)
	var jel_d := Color(0.66, 0.42, 0.78)
	var pad := Color(0.6, 0.38, 0.4)
	var ink := Color(0.3, 0.12, 0.3)
	var bone := Color(0.97, 0.95, 0.97)
	var gleam := Color(1.0, 1.0, 1.0, 0.3)
	var bp := [Vector3(0, 0.08, -0.04), Vector3(0, 0.14, -0.02), Vector3(0, 0.3, 0.0), Vector3(0, 0.48, 0.02), Vector3(0, 0.64, 0.04), Vector3(0, 0.76, 0.06), Vector3(0, 0.82, 0.07)]
	var bw := [0.0, 0.42, 0.56, 0.58, 0.5, 0.36, 0.22]
	var bd := [0.0, 0.34, 0.46, 0.48, 0.42, 0.3, 0.18]
	var g := Geo.new()
	g.loft(bp, bw, bd, jel, jel_l, 0.55, 32)
	g.blob(Vector3(0, 0.36, 0.28), Vector3(0.42, 0.34, 0.26), jel_l.lightened(0.04), Basis.IDENTITY, 28, 16)
	for k in 3: # belly creases: soft wavy folds
		var y := 0.28 + 0.1 * k
		var pts: Array = []
		var rr: Array = []
		for j in 9:
			var x := -0.26 + 0.065 * j
			pts.append(Vector3(x, y + 0.02 * sin(j * 1.6 + k), 0.44 - 0.14 * (x / 0.3) * (x / 0.3) * 0.7))
			rr.append(0.009)
		g.tube(pts, rr, [jel_d], 5)
	g.blob(Vector3(-0.14, 0.5, 0.35), Vector3(0.1, 0.05, 0.04), gleam, Basis(Vector3.BACK, 0.4), 10, 8)
	# soles: two big round feet to the front with a pad and three white spikes along the top
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.5, 0.2, 0.1), Vector3(0.24, 0.22, 0.28), jel, Basis.IDENTITY, 18, 12)
		g.blob(Vector3(sx * 0.47, 0.22, 0.44), Vector3(0.22, 0.23, 0.1), jel, Basis(Vector3.RIGHT, 0.2), 20, 12)
		g.blob(Vector3(sx * 0.46, 0.18, 0.52), Vector3(0.13, 0.15, 0.035), pad, Basis.IDENTITY, 16, 10)
		g.blob(Vector3(sx * 0.4, 0.26, 0.54), Vector3(0.05, 0.05, 0.015), gleam, Basis.IDENTITY, 8, 6)
		for k in 3:
			var a := -0.55 + 0.55 * float(k)
			var base := Vector3(sx * 0.47 + sin(a) * 0.18, 0.4 + cos(a) * 0.04, 0.48)
			g.tube([base, base + Vector3(sin(a) * 0.045, 0.08, 0.04)], [0.036, 0.0], [bone], 8)
	# puddle of slime round the base
	g.blob(Vector3(0, 0.02, 0.15), Vector3(0.95, 0.03, 0.75), jel, Basis.IDENTITY, 32, 4)
	for s in [Vector3(-0.8, 0.03, 0.55), Vector3(0.78, 0.03, 0.5), Vector3(0.1, 0.03, 0.85), Vector3(-0.2, 0.03, 0.78)]:
		g.blob(s, Vector3(0.07, 0.03, 0.05), jel_l, Basis.IDENTITY, 10, 6)
	_part("Body", g, Vector3.ZERO)
	# arms: thick tapered sleeves hanging to the sides, tiny claws
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		ar.tube([Vector3(0, 0, 0), Vector3(sx * 0.14, -0.14, 0.02), Vector3(sx * 0.22, -0.3, 0.07)], [0.17, 0.15, 0.12], [jel, jel, jel_d], 14)
		ar.blob(Vector3(sx * 0.23, -0.32, 0.08), Vector3(0.1, 0.09, 0.09), jel, Basis.IDENTITY, 12, 8)
		for k in 3:
			var o := (float(k) - 1.0) * 0.045
			ar.tube([Vector3(sx * 0.24 + o * sx, -0.37, 0.12), Vector3(sx * 0.26 + o * sx * 1.3, -0.43, 0.15)], [0.02, 0.0], [bone], 6)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.6, 0.68, 0.1))
		_wobble(arm, Vector3(0.04, 0.0, 0.05), 1.3, sx)
	# head: wide smooth dome inside a jelly hood with two small points, flat grin, two dot eyes
	var h := Geo.new()
	h.blob(Vector3.ZERO, Vector3(0.4, 0.34, 0.33), jel, Basis.IDENTITY, 30, 20)
	h.blob(Vector3(0, -0.03, 0.12), Vector3(0.3, 0.27, 0.25), jel_l, Basis.IDENTITY, 28, 16)
	for sx in [-1.0, 1.0]:
		h.tube([Vector3(sx * 0.22, 0.24, 0.0), Vector3(sx * 0.3, 0.36, -0.02), Vector3(sx * 0.31, 0.43, -0.03)], [0.1, 0.075, 0.0], [jel, jel, jel_d], 10)
	h.blob(Vector3(0, 0.2, 0.26), Vector3(0.14, 0.04, 0.08), jel, Basis(Vector3.RIGHT, -0.4), 14, 8) # the notch of the hood
	h.tube([Vector3(-0.2, -0.09, 0.3), Vector3(-0.1, -0.13, 0.36), Vector3(0.0, -0.14, 0.375), Vector3(0.1, -0.13, 0.36), Vector3(0.2, -0.09, 0.3)], [0.008, 0.01, 0.011, 0.01, 0.008], [ink], 6)
	h.blob(Vector3(-0.12, 0.2, 0.2), Vector3(0.1, 0.05, 0.05), gleam, Basis(Vector3.BACK, 0.45), 10, 8)
	_tongue(h, [Vector3(0.09, -0.13, 0.35), Vector3(0.11, -0.16, 0.385), Vector3(0.115, -0.22, 0.39), Vector3(0.11, -0.27, 0.38)], 0.045)
	var head := _part("Head", h, Vector3(0, 1.06, 0.1))
	_wobble(head, Vector3(0.03, 0.06, 0.03), 1.0)
	var ey := Geo.new()
	_derp_eye(ey, Vector3(-0.13, 0.05, 0.3), Vector3(0.055, 0.06, 0.035), Vector2(-0.5, 0.6), 0.5)
	_derp_eye(ey, Vector3(0.13, 0.045, 0.3), Vector3(0.055, 0.06, 0.035), Vector2(0.6, -0.6), 0.5)
	_eyes_part(ey, Vector3(0, 0.05, 0), head)
	# drips off the chin and hood
	var dr := Geo.new()
	for s in [[Vector3(0.38, 1.02, 0.2), 0.05], [Vector3(-0.36, 0.95, 0.1), 0.04], [Vector3(0.2, 0.74, 0.32), 0.035]]:
		dr.tube([s[0], s[0] + Vector3(0, -0.2, 0)], [s[1], 0.0], [jel_l], 8)
	_part("Sac", dr, Vector3.ZERO)

# Fire: a stocky alley-cat boxer. Coal fur, linen wraps, mitts whose knuckles glow like stoked coals, a singed
# neckerchief, one chewed ear and an ember on the end of its bottlebrush tail.
func _build_sootfist() -> void:
	# Fire: a barrel-chested alley-cat brawler in a wide fighting crouch: charcoal-violet fur with slashes of stripe, spiked
	# shoulder pads, a belt of violet fire studded with spikes, banded wrists, claws wreathed in flame and a tail that burns.
	var fur := Color(0.28, 0.23, 0.34)
	var fur_l := Color(0.42, 0.35, 0.48)
	var fur_d := Color(0.15, 0.12, 0.2)
	var flame := Color(0.72, 0.5, 1.0, 0.25)
	var flame_r := Color(0.95, 0.35, 0.5, 0.25)
	var band := Color(0.8, 0.22, 0.3)
	var bone := Color(0.95, 0.93, 0.9)
	var steel := Color(0.16, 0.15, 0.2)
	var bp := [Vector3(0, 0.46, -0.02), Vector3(0, 0.55, 0.0), Vector3(0, 0.7, 0.03), Vector3(0, 0.86, 0.06), Vector3(0, 1.0, 0.08), Vector3(0, 1.1, 0.07), Vector3(0, 1.16, 0.05)]
	var bw := [0.0, 0.28, 0.28, 0.34, 0.46, 0.42, 0.24]
	var bd := [0.0, 0.2, 0.2, 0.23, 0.27, 0.25, 0.16]
	var g := Geo.new()
	g.loft(bp, bw, bd, fur, fur_l, 0.45, 30)
	# abs and pecs
	for k in 3:
		for sx in [-1.0, 1.0]:
			g.blob(Vector3(sx * 0.075, 0.6 + 0.085 * k, 0.17 - 0.005 * k), Vector3(0.07, 0.04, 0.04), fur_l.lightened(0.05), Basis.IDENTITY, 10, 8)
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.14, 1.0, 0.2), Vector3(0.14, 0.1, 0.08), fur_l, Basis.IDENTITY, 14, 10)
	# stripe slashes on the flanks and thighs
	for st in [[Vector3(0.36, 0.95, 0.0), Vector3(0.28, 0.82, -0.05)], [Vector3(0.38, 0.82, 0.02), Vector3(0.28, 0.7, -0.06)], [Vector3(-0.36, 0.95, 0.0), Vector3(-0.27, 0.8, -0.06)]]:
		g.tube([st[0], st[1]], [0.025, 0.0], [fur_d], 6)
	# legs: bent and wide, big feet with dark claws, banded ankles
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.27, 0.36, 0.02), Vector3(0.17, 0.26, 0.2), fur, Basis(Vector3.BACK, sx * 0.25), 18, 12)
		g.tube([Vector3(sx * 0.3, 0.28, 0.04), Vector3(sx * 0.36, 0.15, 0.06), Vector3(sx * 0.38, 0.06, 0.1)], [0.11, 0.085, 0.08], [fur, fur, fur_d], 12)
		g.tube([Vector3(sx * 0.365, 0.17, 0.065), Vector3(sx * 0.372, 0.13, 0.075)], [0.098, 0.098], [band], 12)
		g.blob(Vector3(sx * 0.38, 0.04, 0.17), Vector3(0.09, 0.045, 0.14), fur_d, Basis.IDENTITY, 12, 8)
		_claws(g, Vector3(sx * 0.38, 0.035, 0.29), Vector3(0, -0.05, 1), 3, 0.055, 0.018, 0.08, Color(0.78, 0.7, 0.85))
		g.tube([Vector3(sx * 0.22, 0.5, 0.1), Vector3(sx * 0.3, 0.42, 0.14)], [0.025, 0.0], [fur_d], 6)
	# belt of fire with spikes
	var belt: Array = []
	var br: Array = []
	for k in 25:
		var a := TAU * float(k) / 24.0
		belt.append(Vector3(sin(a) * 0.33, 0.55 + 0.03 * sin(a * 6.0), cos(a) * 0.25))
		br.append(0.04)
	g.tube(belt, br, [fur_d], 8)
	for k in 12:
		var a := TAU * float(k) / 12.0
		var p := Vector3(sin(a) * 0.335, 0.55, cos(a) * 0.255)
		g.tube([p, p + Vector3(sin(a) * 0.05, 0.0, cos(a) * 0.05)], [0.016, 0.0], [steel], 5)
		_flame(g, p + Vector3(0, 0.0, 0), Vector3(sin(a) * 0.15, 1.0, cos(a) * 0.15), 0.2 + 0.05 * float(k % 3), 0.055, flame if k % 2 == 0 else flame_r, 0.25)
	for k in 3:
		var a := -0.5 + 0.5 * float(k)
		var p := Vector3(sin(a) * 0.33, 0.55, cos(a) * 0.26)
		g.tube([p, p + Vector3(sin(a) * 0.1, 0.0, cos(a) * 0.1)], [0.035, 0.0], [steel], 7)
	_part("Body", g, Vector3.ZERO)
	# arms: heavy biceps, banded wrists, fists wreathed in fire, spiked shoulder pads
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		var raised: bool = sx > 0.0
		var elbow := Vector3(sx * 0.26, -0.16, 0.05)
		var wrist := Vector3(sx * 0.4, (0.05 if raised else -0.28), 0.18)
		ar.blob(Vector3(sx * 0.03, -0.04, 0.0), Vector3(0.2, 0.2, 0.19), fur, Basis.IDENTITY, 18, 12)
		ar.tube([Vector3(0, 0, 0), elbow, wrist], [0.15, 0.14, 0.115], [fur, fur, fur_d], 14)
		ar.tube([wrist - Vector3(0, 0.0, 0.0), wrist + Vector3(sx * 0.03, 0.05 if raised else -0.04, 0.03)], [0.125, 0.125], [band], 14)
		ar.blob(wrist + Vector3(sx * 0.06, 0.12 if raised else -0.06, 0.07), Vector3(0.12, 0.12, 0.1), fur_d, Basis.IDENTITY, 14, 10)
		var fp := wrist + Vector3(sx * 0.06, 0.12 if raised else -0.06, 0.07)
		for k in 4:
			var o := (float(k) - 1.5) * 0.05
			ar.tube([fp + Vector3(o, 0.04, 0.06), fp + Vector3(o * 1.6, 0.12 if raised else 0.04, 0.14), fp + Vector3(o * 2.0, 0.17 if raised else 0.0, 0.2)], [0.028, 0.022, 0.0], [fur_d, fur_d, bone], 7)
		for k in 3:
			_flame(ar, fp + Vector3(-0.08 + 0.08 * float(k), 0.06, -0.02), Vector3(-0.2 + 0.2 * float(k), 1.0, 0.0), 0.35 + 0.06 * float(k), 0.075, flame if k != 1 else flame_r, 0.3)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.42, 1.0, 0.04))
		_wobble(arm, Vector3(0.08, 0.0, 0.05), 1.6, sx)
		var pad := Geo.new()
		pad.blob(Vector3.ZERO, Vector3(0.17, 0.12, 0.17), fur_d, Basis.IDENTITY, 16, 10)
		for k in 3:
			var a := -0.5 + 0.5 * float(k)
			pad.tube([Vector3(sin(a) * 0.1, 0.07, cos(a) * 0.1 - 0.02), Vector3(sin(a) * 0.14 + sx * 0.1, 0.27 + 0.03 * float(k % 2), cos(a) * 0.1 - 0.08)], [0.055, 0.0], [steel], 7)
		_part("PadL" if sx < 0.0 else "PadR", pad, Vector3(sx * 0.47, 1.1, -0.02))
	# tail: a bristled tail with a plume of fire
	var tl := Geo.new()
	var tpts := [Vector3(0, 0, 0), Vector3(0.1, 0.0, -0.18), Vector3(0.26, 0.08, -0.3), Vector3(0.44, 0.2, -0.32)]
	tl.tube(tpts, [0.07, 0.065, 0.06, 0.055], [fur, fur, fur, fur_d], 10)
	for k in 3:
		var b: Vector3 = (tpts[k] as Vector3).lerp(tpts[k + 1], 0.5)
		tl.tube([b + Vector3(0, 0.04, 0), b + Vector3(0, 0.12, -0.03)], [0.03, 0.0], [fur_d], 6)
	for k in 3:
		_flame(tl, (tpts[3] as Vector3) + Vector3(0, 0.02, 0), Vector3(-0.2 + 0.2 * float(k), 1.0, 0.0), 0.4 + 0.06 * float(k), 0.08, flame if k != 1 else flame_r, 0.3)
	var tail := _part("Tail", tl, Vector3(0, 0.5, -0.2))
	tail.scale = Vector3.ONE * 1.2
	_wobble(tail, Vector3(0.0, 0.15, 0.05), 1.3)
	# head: broad cat skull, roaring, tufted ears, whiskers, spiked mane
	var h := Geo.new()
	h.blob(Vector3(0, 0.0, 0.0), Vector3(0.27, 0.22, 0.23), fur, Basis.IDENTITY, 24, 16)
	h.blob(Vector3(0, -0.07, 0.15), Vector3(0.18, 0.12, 0.15), fur_l, Basis.IDENTITY, 18, 12)
	h.blob(Vector3(0, -0.145, 0.15), Vector3(0.13, 0.045, 0.13), Color(0.4, 0.07, 0.15), Basis.IDENTITY, 14, 8) # open mouth
	for sx in [-1.0, 1.0]:
		h.tube([Vector3(sx * 0.06, -0.11, 0.26), Vector3(sx * 0.065, -0.17, 0.25)], [0.02, 0.0], [bone], 6) # upper fangs
		h.tube([Vector3(sx * 0.07, -0.18, 0.2), Vector3(sx * 0.07, -0.13, 0.21)], [0.016, 0.0], [bone], 6)
		h.tube([Vector3(sx * 0.2, 0.15, 0.0), Vector3(sx * 0.3, 0.38, -0.04), Vector3(sx * 0.33, 0.45, -0.04)], [0.1, 0.07, 0.0], [fur, fur_d, fur_d], 8) # ear
		h.blob(Vector3(sx * 0.24, 0.24, 0.02), Vector3(0.05, 0.08, 0.02), Color(0.7, 0.4, 0.5), Basis(Vector3.BACK, -sx * 0.35), 8, 6)
		for k in 3:
			h.tube([Vector3(sx * 0.12, -0.03 - 0.025 * k, 0.26), Vector3(sx * (0.3 + 0.03 * k), -0.01 - 0.05 * k, 0.2)], [0.006, 0.0], [bone], 4) # whiskers
		for k in 3:
			h.tube([Vector3(sx * (0.2 + 0.02 * k), 0.0 - 0.06 * k, 0.0), Vector3(sx * (0.34 + 0.02 * k), 0.02 - 0.12 * k, -0.07)], [0.05, 0.0], [fur_d], 6) # cheek spikes
	for k in 5:
		h.tube([Vector3((float(k) - 2.0) * 0.06, 0.18, -0.05), Vector3((float(k) - 2.0) * 0.07, 0.31 - 0.03 * absf(float(k) - 2.0), -0.1)], [0.04, 0.0], [fur_d], 6)
	h.blob(Vector3(0, 0.0, 0.265), Vector3(0.035, 0.025, 0.02), Color(0.8, 0.45, 0.55), Basis.IDENTITY, 8, 6)
	_tongue(h, [Vector3(0.0, -0.14, 0.22), Vector3(0.02, -0.17, 0.26), Vector3(0.04, -0.23, 0.265), Vector3(0.04, -0.28, 0.26)], 0.045)
	var head := _part("Head", h, Vector3(0, 1.27, 0.1))
	head.scale = Vector3.ONE * 1.3
	_wobble(head, Vector3(0.04, 0.1, 0.03), 1.0)
	var ey := Geo.new()
	_derp_eye(ey, Vector3(-0.1, 0.06, 0.19), Vector3(0.062, 0.05, 0.036), Vector2(-0.6, 0.5), 0.34, Color(0.95, 0.3, 0.3))
	_derp_eye(ey, Vector3(0.1, 0.055, 0.19), Vector3(0.056, 0.046, 0.034), Vector2(0.6, -0.6), 0.34, Color(0.95, 0.3, 0.3))
	_eyes_part(ey, Vector3(0, 0.06, 0), head)

# Water: a turtle pup under a dome of pink jelly. Bubbles and a lost starfish ride on the shell, it drips, and a dollop
# of the stuff sits on its head like a cap.
func _build_jelliback() -> void:
	# Water: a glossy pink jelly turtle standing on bent legs, a lilac shell with a pale rim on its back, a curled
	# spiral tail, a smooth dome of a head and a wide flat smile. Wet drips and puddle blobs sit round its feet.
	var pink := Color(0.93, 0.62, 0.88)
	var pink_l := Color(0.99, 0.84, 0.96)
	var blue := Color(0.7, 0.76, 0.97)
	var shell := Color(0.76, 0.42, 0.82)
	var shell_d := Color(0.6, 0.3, 0.72)
	var rim := Color(0.93, 0.96, 1.0)
	var ink := Color(0.3, 0.12, 0.3)
	var wet := Color(0.8, 0.95, 1.0, 0.3)
	var tp := [Vector3(0, 0.32, -0.04), Vector3(0, 0.38, -0.03), Vector3(0, 0.5, -0.01), Vector3(0, 0.62, 0.0), Vector3(0, 0.72, 0.02), Vector3(0, 0.78, 0.04)]
	var tw := [0.0, 0.2, 0.28, 0.285, 0.23, 0.14]
	var td := [0.0, 0.17, 0.24, 0.24, 0.19, 0.11]
	var g := Geo.new()
	g.loft(tp, tw, td, pink, pink_l, 0.55, 28)
	# plastron: four pale plates pressed on the belly, divided by faint seams
	g.blob(Vector3(0, 0.52, 0.17), Vector3(0.22, 0.27, 0.12), pink_l, Basis.IDENTITY, 24, 14)
	for k in 3:
		var y := 0.4 + 0.1 * k
		g.tube([Vector3(-0.21, y, 0.14), Vector3(-0.1, y + 0.01, 0.255), Vector3(0.0, y + 0.015, 0.275), Vector3(0.1, y + 0.01, 0.255), Vector3(0.21, y, 0.14)], [0.0, 0.006, 0.007, 0.006, 0.0], [pink.darkened(0.12)], 5)
	g.tube([Vector3(0.0, 0.34, 0.255), Vector3(0.0, 0.5, 0.285), Vector3(0.0, 0.66, 0.26)], [0.006, 0.007, 0.006], [pink.darkened(0.12)], 5)
	# legs: round thighs, shins, wide three-toed feet
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.2, 0.3, 0.0), Vector3(0.17, 0.18, 0.19), pink, Basis.IDENTITY, 18, 12)
		g.tube([Vector3(sx * 0.2, 0.28, 0.04), Vector3(sx * 0.25, 0.14, 0.1), Vector3(sx * 0.27, 0.06, 0.15)], [0.13, 0.1, 0.085], [pink, pink, blue], 12)
		g.blob(Vector3(sx * 0.27, 0.04, 0.22), Vector3(0.1, 0.045, 0.14), blue.lerp(pink, 0.4), Basis.IDENTITY, 14, 8)
		for k in 3:
			g.blob(Vector3(sx * 0.27 + (float(k) - 1.0) * 0.06, 0.035, 0.34 - 0.02 * absf(float(k) - 1.0)), Vector3(0.03, 0.025, 0.035), blue, Basis.IDENTITY, 8, 6)
	# glossy wet specks
	for s in [[Vector3(-0.2, 0.62, 0.2), 0.04], [Vector3(0.18, 0.44, 0.2), 0.03], [Vector3(-0.28, 0.32, 0.12), 0.04]]:
		g.blob(s[0], Vector3(s[1] * 0.7, s[1], s[1] * 0.4), Color(1, 1, 1, 0.3), Basis.IDENTITY, 8, 6)
	_part("Body", g, Vector3.ZERO)
	# shell: a tall dome behind the body, scute seams, a pale rolled rim
	var sh := Geo.new()
	sh.blob(Vector3(0, 0.0, 0.0), Vector3(0.4, 0.5, 0.3), shell, Basis.IDENTITY, 26, 16)
	sh.blob(Vector3(0.0, -0.02, 0.05), Vector3(0.26, 0.33, 0.2), shell.lerp(pink, 0.35), Basis.IDENTITY, 24, 14)
	var ring: Array = []
	var rr: Array = []
	for i in 25:
		var a := TAU * float(i) / 24.0
		ring.append(Vector3(sin(a) * 0.39, cos(a) * 0.49, 0.17))
		rr.append(0.035)
	sh.tube(ring, rr, [rim], 8)
	for k in 3:
		var a := -0.9 + 0.9 * k
		sh.tube([Vector3(sin(a) * 0.06, cos(a) * 0.06, 0.3), Vector3(sin(a) * 0.2, cos(a) * 0.25, 0.27), Vector3(sin(a) * 0.33, cos(a) * 0.41, 0.2)], [0.008, 0.012, 0.01], [shell_d], 5)
	sh.tube([Vector3(-0.3, 0.1, 0.24), Vector3(0.0, 0.15, 0.3), Vector3(0.3, 0.1, 0.24)], [0.008, 0.01, 0.008], [shell_d], 5)
	sh.blob(Vector3(-0.1, 0.22, 0.2), Vector3(0.05, 0.1, 0.03), Color(1, 1, 1, 0.3), Basis(Vector3.BACK, -0.4), 10, 8)
	var shp := _part("Shell", sh, Vector3(0.05, 0.56, -0.3))
	shp.rotation = Vector3(-0.12, -0.25, 0.0)
	# spiral tail
	var tl := Geo.new()
	var pts: Array = [Vector3(0, 0, 0), Vector3(0.1, -0.005, 0), Vector3(0.2, 0.03, 0)]
	var rad: Array = [0.11, 0.1, 0.095]
	var cols: Array = [pink, pink, pink]
	for i in 24:
		var u := float(i) / 23.0
		var ang := -1.2 + u * TAU * 1.3
		var cr := 0.15 * (1.0 - 0.72 * u)
		pts.append(Vector3(0.3 + cos(ang) * cr, 0.17 + sin(ang) * cr, -0.04 * u))
		rad.append(lerpf(0.09, 0.04, u))
		cols.append(pink.lerp(blue, u * 0.9))
	tl.tube(pts, rad, cols, 12)
	var tail := _part("Tail", tl, Vector3(0.12, 0.18, -0.12))
	_wobble(tail, Vector3(0.0, 0.0, 0.1), 1.6)
	# arms: one flung out to the side, one bent across the chest
	var a1 := Geo.new()
	a1.tube([Vector3(0, 0, 0), Vector3(-0.15, -0.04, 0.05), Vector3(-0.3, 0.0, 0.12)], [0.11, 0.09, 0.07], [pink, pink, blue], 12)
	a1.blob(Vector3(-0.33, 0.0, 0.13), Vector3(0.06, 0.04, 0.09), blue.lerp(pink, 0.4), Basis(Vector3.UP, 0.4), 12, 8)
	var arm_l := _part("ArmL", a1, Vector3(-0.25, 0.7, 0.05))
	_wobble(arm_l, Vector3(0.0, 0.0, 0.14), 1.5, 0.0)
	var a2 := Geo.new()
	a2.tube([Vector3(0, 0, 0), Vector3(0.07, -0.12, 0.08), Vector3(0.0, -0.2, 0.17)], [0.11, 0.095, 0.075], [pink, pink, blue], 12)
	a2.blob(Vector3(-0.01, -0.215, 0.185), Vector3(0.065, 0.045, 0.06), blue.lerp(pink, 0.4), Basis.IDENTITY, 12, 8)
	var arm_r := _part("ArmR", a2, Vector3(0.27, 0.68, 0.04))
	_wobble(arm_r, Vector3(0.1, 0.0, 0.0), 1.3, 1.0)
	# head: one smooth dome, flat wide smile, tiny nostrils
	var h := Geo.new()
	h.blob(Vector3(0, 0.0, 0.0), Vector3(0.33, 0.3, 0.32), pink, Basis.IDENTITY, 30, 20)
	h.blob(Vector3(0, -0.075, 0.12), Vector3(0.28, 0.2, 0.24), pink.lerp(pink_l, 0.35), Basis.IDENTITY, 24, 14)
	h.blob(Vector3(0, -0.01, 0.335), Vector3(0.07, 0.04, 0.045), pink, Basis.IDENTITY, 12, 8)
	h.tube([Vector3(-0.25, -0.1, 0.24), Vector3(-0.16, -0.16, 0.34), Vector3(0.0, -0.19, 0.375), Vector3(0.16, -0.16, 0.34), Vector3(0.25, -0.1, 0.24)], [0.008, 0.01, 0.011, 0.01, 0.008], [ink], 6)
	for sx in [-1.0, 1.0]:
		h.blob(Vector3(sx * 0.016, 0.0, 0.375), Vector3(0.007, 0.007, 0.005), ink, Basis.IDENTITY, 6, 4)
	h.blob(Vector3(-0.12, 0.17, 0.15), Vector3(0.1, 0.045, 0.05), Color(1, 1, 1, 0.3), Basis(Vector3.BACK, 0.5), 10, 8)
	h.blob(Vector3(0.22, 0.12, 0.1), Vector3(0.03, 0.12, 0.05), wet, Basis.IDENTITY, 8, 8) # a drip down the temple
	_tongue(h, [Vector3(0.12, -0.17, 0.36), Vector3(0.14, -0.2, 0.38), Vector3(0.145, -0.26, 0.385), Vector3(0.14, -0.31, 0.375)], 0.035)
	var head := _part("Head", h, Vector3(0, 0.99, 0.06))
	_wobble(head, Vector3(0.03, 0.08, 0.02), 1.0)
	var ey := Geo.new()
	_derp_eye(ey, Vector3(-0.115, 0.06, 0.27), Vector3(0.05, 0.055, 0.03), Vector2(0.7, 0.6), 0.5)
	_derp_eye(ey, Vector3(0.115, 0.055, 0.27), Vector3(0.05, 0.055, 0.03), Vector2(-0.4, -0.7), 0.5)
	_eyes_part(ey, Vector3(0, 0.055, 0), head)
	# puddle round the feet
	var pd := Geo.new()
	pd.blob(Vector3(0, 0.0, 0.1), Vector3(0.62, 0.012, 0.42), Color(0.72, 0.9, 1.0, 0.45), Basis.IDENTITY, 24, 4)
	for s in [Vector3(0.45, 0.02, 0.3), Vector3(-0.5, 0.03, 0.05), Vector3(0.0, 0.02, 0.5)]:
		pd.blob(s, Vector3(0.04, 0.03, 0.04), Color(0.72, 0.9, 1.0, 0.45), Basis.IDENTITY, 8, 6)
	_part("Puddle", pd, Vector3.ZERO)

# Earth: a loaf-round glutton. Golden, toasted on top and scored like bread, cheeks stuffed, a sprout on its head, and
# a half-eaten gourd it will not put down.
func _build_nibbloaf() -> void:
	# Earth: a plump honey-yellow glutton sitting in the grass, hugging a bitten gourd. Long tipped ears, cream belly and
	# face mask, berry cheeks, banded back, spiked soles turned to the front and a broad notched plume of a tail.
	var fur := Color(0.99, 0.84, 0.28)
	var fur_d := Color(0.88, 0.68, 0.16)
	var cream := Color(1.0, 0.95, 0.78)
	var brown := Color(0.42, 0.24, 0.12)
	var pad := Color(0.62, 0.42, 0.28)
	var berry := Color(0.98, 0.55, 0.2)
	var bone := Color(0.97, 0.95, 0.9)
	var spark := Color(1.0, 0.95, 0.4, 0.2)
	var bp := [Vector3(0, 0.1, -0.02), Vector3(0, 0.16, -0.01), Vector3(0, 0.3, 0.0), Vector3(0, 0.46, 0.02), Vector3(0, 0.6, 0.04), Vector3(0, 0.72, 0.06), Vector3(0, 0.79, 0.07)]
	var bw := [0.0, 0.36, 0.47, 0.485, 0.42, 0.3, 0.18]
	var bd := [0.0, 0.3, 0.4, 0.42, 0.37, 0.26, 0.15]
	var g := Geo.new()
	g.loft(bp, bw, bd, fur, cream, 0.5, 30)
	# belly: a pale oval pressed onto the front
	g.blob(Vector3(0, 0.33, 0.28), Vector3(0.33, 0.27, 0.2), cream.lightened(0.05), Basis.IDENTITY, 24, 14)
	# banded back: two slanting brown stripes on the right flank, a third on the left, and fine fur tufts at the shoulders
	for st in [[0.5, 1.0, 0.5], [0.34, 1.0, 0.35], [0.5, -1.0, 0.3]]:
		var y: float = st[0]
		var sx: float = st[1]
		var pts: Array = []
		for k in 5:
			var u := float(k) / 4.0
			pts.append(_on_loft(bp, bw, bd, y - 0.09 * u, sx * (0.42 + 0.05 * u), -0.15 + 0.35 * u, 0.0) + Vector3(0, 0, 0.0))
		var p2: Array = []
		for k in 5:
			var u := float(k) / 4.0
			var yy: float = y + 0.05 - 0.1 * u
			p2.append(_on_loft(bp, bw, bd, yy, sx * (0.46 - 0.18 * u), -1.0, 0.0) * Vector3(1, 1, 1) + Vector3(0, 0, 0.2 + 0.0))
		g.tube([Vector3(sx * 0.47, st[0] + 0.05, -0.02), Vector3(sx * 0.46, st[0], -0.1), Vector3(sx * 0.4, st[0] - 0.08, -0.22)], [0.0, 0.04, 0.0], [brown], 8)
	# legs: two huge round haunches, soles facing the front with a pad and three white claws each
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.4, 0.25, 0.1), Vector3(0.2, 0.2, 0.26), fur, Basis.IDENTITY, 18, 12)
		var fz := 0.42
		g.blob(Vector3(sx * 0.39, 0.24, fz), Vector3(0.19, 0.2, 0.09), fur, Basis(Vector3.RIGHT, 0.2), 20, 12)
		g.blob(Vector3(sx * 0.385, 0.2, fz + 0.075), Vector3(0.115, 0.13, 0.03), pad, Basis.IDENTITY, 16, 10)
		for k in 3:
			var a := -0.55 + 0.55 * k
			var base := Vector3(sx * 0.39 + sin(a) * 0.15, 0.4 + cos(a) * 0.04 - 0.02 * absf(a), fz + 0.03)
			g.tube([base, base + Vector3(sin(a) * 0.03, 0.06, 0.03)], [0.022, 0.0], [bone], 7)
	_part("Body", g, Vector3.ZERO)
	# arms hugging the gourd
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		ar.tube([Vector3(0, 0, 0), Vector3(sx * 0.11, -0.07, 0.17), Vector3(-sx * 0.12, 0.04, 0.35), Vector3(-sx * 0.2, 0.11, 0.38)], [0.12, 0.105, 0.09, 0.08], [fur], 14)
		ar.blob(Vector3(-sx * 0.22, 0.12, 0.395), Vector3(0.085, 0.075, 0.075), fur, Basis.IDENTITY, 14, 10)
		for k in 3:
			var o := (float(k) - 1.0) * 0.04
			ar.tube([Vector3(-sx * 0.2 + o * 0.4, 0.17 + o * 0.2, 0.455), Vector3(-sx * 0.2 + o * 0.5, 0.19 + o * 0.25, 0.49)], [0.016, 0.0], [bone], 6)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.4, 0.62, 0.05))
		_wobble(arm, Vector3(0.03, 0.0, 0.02), 1.4, sx)
	# the gourd: orange, bitten, ringed with white spikes, a green calyx at the base
	var fr := Geo.new()
	fr.blob(Vector3.ZERO, Vector3(0.13, 0.15, 0.125), Color(0.97, 0.62, 0.22), Basis.IDENTITY, 20, 14)
	fr.blob(Vector3(0.0, 0.0, 0.0), Vector3(0.1, 0.12, 0.13), Color(0.99, 0.74, 0.34), Basis(Vector3.UP, 0.5), 18, 12)
	fr.blob(Vector3(0.05, 0.1, 0.07), Vector3(0.062, 0.06, 0.05), Color(1.0, 0.92, 0.66), Basis.IDENTITY, 12, 8) # the bite
	fr.blob(Vector3(0.0, -0.14, 0.0), Vector3(0.05, 0.026, 0.05), Color(0.3, 0.68, 0.25), Basis.IDENTITY, 12, 6)
	for k in 5:
		var a := -0.9 + 0.45 * k
		fr.tube([Vector3(sin(a) * 0.12, -0.02 - 0.01 * k, cos(a) * 0.115), Vector3(sin(a) * 0.17, -0.03 - 0.01 * k, cos(a) * 0.17)], [0.024, 0.0], [bone], 6)
	_part("Fruit", fr, Vector3(0, 0.66, 0.44))
	# head: wide and low, cream face mask framed by a fur hood, berry cheeks, long ears
	var h := Geo.new()
	h.blob(Vector3.ZERO, Vector3(0.33, 0.265, 0.285), fur, Basis.IDENTITY, 28, 18)
	h.blob(Vector3(0, -0.02, 0.095), Vector3(0.255, 0.215, 0.2), cream, Basis.IDENTITY, 28, 16)
	h.blob(Vector3(0.0, 0.14, 0.2), Vector3(0.12, 0.045, 0.1), fur, Basis(Vector3.RIGHT, -0.3), 14, 8) # fur point on the brow
	for sx in [-1.0, 1.0]:
		h.blob(Vector3(sx * 0.215, -0.07, 0.205), Vector3(0.062, 0.062, 0.03), berry, Basis.IDENTITY, 16, 10)
		h.blob(Vector3(sx * 0.2, -0.065, 0.225), Vector3(0.03, 0.03, 0.012), berry.lightened(0.25), Basis.IDENTITY, 8, 6)
		h.tube([Vector3(sx * 0.31, 0.02, 0.0), Vector3(sx * 0.35, 0.0, 0.05)], [0.04, 0.0], [fur_d], 7) # cheek fluff
	h.blob(Vector3(0, -0.015, 0.29), Vector3(0.026, 0.017, 0.016), brown, Basis.IDENTITY, 8, 6) # nose
	h.tube([Vector3(0, -0.03, 0.288), Vector3(0, -0.055, 0.282)], [0.005, 0.005], [brown], 5)
	h.tube([Vector3(-0.065, -0.085, 0.272), Vector3(-0.03, -0.075, 0.285), Vector3(0, -0.075, 0.287), Vector3(0.03, -0.075, 0.285), Vector3(0.065, -0.085, 0.272)], [0.005, 0.006, 0.006, 0.006, 0.005], [brown], 5)
	for sx in [-1.0, 1.0]: # the two little fangs
		h.tube([Vector3(sx * 0.03, -0.082, 0.284), Vector3(sx * 0.032, -0.118, 0.282)], [0.012, 0.0], [bone], 6)
	_tongue(h, [Vector3(0.0, -0.08, 0.28), Vector3(0.005, -0.1, 0.292), Vector3(0.012, -0.135, 0.296), Vector3(0.015, -0.17, 0.29)], 0.03)
	var head := _part("Head", h, Vector3(0, 0.98, 0.1))
	_wobble(head, Vector3(0.03, 0.06, 0.02), 1.0)
	for sx in [-1.0, 1.0]:
		var e := Geo.new()
		var ep := [Vector3(0, 0, 0), Vector3(0, 0.08, 0.0), Vector3(0, 0.2, 0.0), Vector3(0, 0.31, 0.0), Vector3(0, 0.4, 0.0), Vector3(0, 0.44, 0.0)]
		var ew := [0.0, 0.1, 0.105, 0.09, 0.062, 0.0]
		var ed := [0.0, 0.04, 0.045, 0.04, 0.03, 0.0]
		e.loft(ep, ew, ed, fur, fur_d, 0.3, 16)
		var tp := [Vector3(0, 0.26, 0.0), Vector3(0, 0.31, 0.0), Vector3(0, 0.37, 0.0), Vector3(0, 0.425, 0.0), Vector3(0, 0.442, 0.0)]
		e.loft(tp, [0.112, 0.108, 0.086, 0.046, 0.0], [0.05, 0.047, 0.04, 0.024, 0.0], brown, brown.lightened(0.1), 0.3, 14)
		var ear := _part("EarL" if sx < 0.0 else "EarR", e, Vector3(sx * 0.17, 0.2, -0.03), head)
		ear.rotation = Vector3(-0.1, 0.0, -sx * (0.22 if sx < 0.0 else 0.62))
		_wobble(ear, Vector3(0.0, 0.0, 0.08), 1.7, sx)
	var ey := Geo.new() # one eye squeezed half shut, one wide and wandering
	_derp_eye(ey, Vector3(-0.13, 0.055, 0.23), Vector3(0.062, 0.066, 0.04), Vector2(-0.6, 0.6), 0.34)
	_derp_eye(ey, Vector3(0.125, 0.045, 0.235), Vector3(0.05, 0.052, 0.036), Vector2(0.7, -0.5), 0.34)
	_eyes_part(ey, Vector3(0, 0.05, 0), head)
	# tail: a broad, notched, striped plume standing up behind the haunch
	var tl := Geo.new()
	var tail_pts := [Vector3(0, 0, 0), Vector3(0.06, 0.05, -0.1), Vector3(0.14, 0.13, -0.16)]
	tl.tube(tail_pts, [0.09, 0.075, 0.06], [brown, brown, fur_d], 10)
	var plume := [Vector2(0.0, 0.0), Vector2(0.2, 0.06), Vector2(0.28, 0.2), Vector2(0.2, 0.22), Vector2(0.3, 0.38), Vector2(0.18, 0.4), Vector2(0.24, 0.58), Vector2(0.06, 0.46), Vector2(-0.05, 0.3), Vector2(-0.04, 0.12)]
	tl.fin(_outline(plume), _sheet(Vector3(0.14, 0.13, -0.16), Vector3(0.9, 0.0, -0.35), Vector3(0.0, 1.0, 0.0)), 0.035, fur, fur_d)
	var tail := _part("Tail", tl, Vector3(0.38, 0.28, -0.3))
	tail.rotation.z = -0.15
	tail.scale = Vector3.ONE * 1.6
	_wobble(tail, Vector3(0.0, 0.0, 0.1), 1.6)
	# static crackle round the body (glowing tubes, vertex alpha < 1)
	var sp := Geo.new()
	for s in [[Vector3(-0.62, 0.7, 0.2), 1.0], [Vector3(0.64, 0.82, 0.05), -1.0], [Vector3(-0.58, 0.35, 0.15), -1.0], [Vector3(0.5, 0.55, 0.25), 1.0]]:
		var b: Vector3 = s[0]
		var sg: float = s[1]
		sp.tube([b, b + Vector3(0.05 * sg, 0.07, 0), b + Vector3(-0.02 * sg, 0.12, 0.02), b + Vector3(0.05 * sg, 0.2, 0.0)], [0.011, 0.009, 0.008, 0.0], [spark], 5)
	_part("Sac", sp, Vector3.ZERO)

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
	# Poison: a low, prowling soot-black wolf-cat with a ragged ridge of fur, two tall banded ears, crescent runes glowing
	# gold on shoulder and haunch, wide red eyes over a long white grin and a bushy tail that burns away in violet wisps.
	var coat := Color(0.13, 0.1, 0.19)
	var coat_l := Color(0.22, 0.17, 0.29)
	var gold := Color(1.0, 0.8, 0.25)
	var wisp := Color(0.66, 0.4, 1.0, 0.22)
	var wisp_c := Color(0.85, 0.65, 1.0, 0.18)
	var red := Color(0.95, 0.15, 0.17)
	var bone := Color(0.97, 0.96, 0.92)
	var sp := [Vector3(0, 0.34, -0.42), Vector3(0, 0.38, -0.34), Vector3(0, 0.46, -0.18), Vector3(0, 0.48, 0.0), Vector3(0, 0.5, 0.16), Vector3(0, 0.5, 0.3), Vector3(0, 0.47, 0.4)]
	var sw := [0.0, 0.14, 0.24, 0.27, 0.27, 0.23, 0.12]
	var sd := [0.0, 0.12, 0.2, 0.22, 0.22, 0.2, 0.12]
	var g := Geo.new()
	g.loft(sp, sw, sd, coat, coat_l, 0.55, 26)
	# ragged ridge: a row of leaning fur blades down the spine, longest over the shoulders
	for k in 8:
		var z := -0.36 + 0.1 * k
		var hgt := 0.1 + 0.08 * sin(PI * float(k) / 7.0)
		g.tube([Vector3(0, 0.66, z), Vector3(0, 0.66 + hgt, z - 0.1)], [0.05, 0.0], [coat_l.lightened(0.05)], 7)
	# chest ruff and cheek ruff
	for k in 5:
		var a := -0.6 + 0.3 * k
		g.tube([Vector3(sin(a) * 0.1, 0.48, 0.42), Vector3(sin(a) * 0.14, 0.34, 0.5)], [0.04, 0.0], [coat_l], 6)
	# legs: the far pair stepping, the near pair planted; each ends in a dark paw with three claws
	var legs := [Vector3(-0.2, 0.4, 0.26), Vector3(0.2, 0.4, 0.26), Vector3(-0.2, 0.4, -0.24), Vector3(0.2, 0.4, -0.24)]
	for i in 4:
		var top: Vector3 = legs[i]
		var fwd := 1.0 if i < 2 else -1.0
		var step := 0.1 if i == 0 else (-0.05 if i == 3 else 0.0)
		var knee := top + Vector3(0.0, -0.16, 0.05 * fwd + step * 0.5)
		var foot := Vector3(top.x * 1.05, 0.03, top.z + 0.08 * fwd + step)
		g.tube([top, knee, foot], [0.13 if i > 1 else 0.115, 0.085, 0.07], [coat, coat, coat_l], 10)
		g.blob(foot + Vector3(0, 0.0, 0.045), Vector3(0.08, 0.045, 0.11), coat_l, Basis.IDENTITY, 10, 8)
		_claws(g, foot + Vector3(0, 0.0, 0.1), Vector3(0, -0.05, 1), 3, 0.035, 0.012, 0.06, Color(0.78, 0.7, 0.85))
	# runes: open crescents glowing gold on the haunch and the shoulder, and a bar on the far forearm
	for r in [[Vector3(0.18, 0.55, -0.28), 0.085], [Vector3(0.19, 0.5, 0.28), 0.075], [Vector3(-0.19, 0.5, 0.2), 0.06]]:
		var c: Vector3 = r[0]
		var rad: float = r[1]
		var sx := signf(c.x)
		var pts: Array = []
		var rs: Array = []
		for k in 12:
			var a := 0.7 + (TAU - 1.4) * float(k) / 11.0
			pts.append(c + Vector3(sx * 0.02, sin(a) * rad, cos(a) * rad))
			rs.append(0.016)
		g.tube(pts, rs, [gold], 6)
	_part("Body", g, Vector3.ZERO)
	# head: wide wedge with a deep brow, spiky cheeks, a long grin of white teeth
	var h := Geo.new()
	h.blob(Vector3(0, 0, 0), Vector3(0.21, 0.17, 0.2), coat, Basis.IDENTITY, 24, 16)
	h.blob(Vector3(0, -0.04, 0.15), Vector3(0.14, 0.1, 0.16), coat_l, Basis.IDENTITY, 18, 12)
	for sx in [-1.0, 1.0]:
		for k in 3:
			h.tube([Vector3(sx * 0.17, -0.02 - 0.04 * k, 0.0 + 0.03 * k), Vector3(sx * (0.3 - 0.02 * k), -0.04 - 0.06 * k, -0.05 + 0.04 * k)], [0.04, 0.0], [coat_l], 6)
		h.tube([Vector3(sx * 0.12, 0.1, 0.0), Vector3(sx * 0.14, 0.2, -0.04), Vector3(sx * 0.1, 0.27, -0.08)], [0.03, 0.02, 0.0], [coat_l], 6)
	h.blob(Vector3(0, -0.015, 0.34), Vector3(0.022, 0.016, 0.016), Color(0.12, 0.08, 0.14), Basis.IDENTITY, 8, 6)
	h.tube([Vector3(-0.15, -0.085, 0.2), Vector3(-0.08, -0.12, 0.3), Vector3(0.0, -0.125, 0.33), Vector3(0.08, -0.12, 0.3), Vector3(0.15, -0.085, 0.2)], [0.012, 0.014, 0.014, 0.014, 0.012], [Color(0.08, 0.05, 0.1)], 6)
	for k in 7:
		var u := float(k) - 3.0
		h.blob(Vector3(u * 0.03, -0.108 + 0.004 * u * u * 0.3 - 0.012 * (3.0 - absf(u)) * 0.0, 0.318 - 0.0022 * u * u - 0.008 * absf(u)), Vector3(0.0125, 0.02, 0.01), bone, Basis.IDENTITY, 6, 5)
	var fr: Array = []
	for k in 12: # forehead rune: an oval ring in gold
		var a := TAU * float(k) / 11.0
		fr.append(Vector3(sin(a) * 0.026, 0.085 + cos(a) * 0.052, 0.185 - 0.01 * absf(sin(a))))
	var frr: Array = []
	for k in fr.size():
		frr.append(0.011)
	h.tube(fr, frr, [gold], 5)
	_tongue(h, [Vector3(0.05, -0.11, 0.3), Vector3(0.07, -0.13, 0.335), Vector3(0.08, -0.185, 0.345), Vector3(0.08, -0.23, 0.335)], 0.03)
	var head := _part("Head", h, Vector3(0, 0.55, 0.46))
	head.rotation.x = 0.12
	head.scale = Vector3.ONE * 1.3
	_wobble(head, Vector3(0.04, 0.12, 0.03), 1.0)
	for sx in [-1.0, 1.0]: # ears: tall and tapering, with a wide gold band near the tip
		var e := Geo.new()
		var ep := [Vector3(0, 0, 0), Vector3(0, 0.12, 0.0), Vector3(0, 0.26, 0.0), Vector3(0, 0.4, 0.0), Vector3(0, 0.5, 0.0), Vector3(0, 0.56, 0.0)]
		e.loft(ep, [0.0, 0.12, 0.115, 0.09, 0.05, 0.0], [0.0, 0.04, 0.045, 0.04, 0.025, 0.0], coat, coat_l, 0.3, 16)
		e.loft([Vector3(0, 0.27, 0.0), Vector3(0, 0.3, 0.0), Vector3(0, 0.37, 0.0), Vector3(0, 0.4, 0.0)], [0.12, 0.122, 0.1, 0.092], [0.047, 0.05, 0.045, 0.042], gold, gold, 0.3, 14)
		var ear := _part("EarL" if sx < 0.0 else "EarR", e, Vector3(sx * 0.12, 0.14, -0.03), head)
		ear.rotation = Vector3(-0.15, 0.0, -sx * (0.25 if sx < 0.0 else 0.8))
		_wobble(ear, Vector3(0.0, 0.0, 0.07), 1.5, sx)
	var ey := Geo.new() # fierce red eyes, still wandering a little
	_derp_eye(ey, Vector3(-0.085, 0.04, 0.17), Vector3(0.058, 0.05, 0.035), Vector2(-0.6, 0.4), 0.34, red)
	_derp_eye(ey, Vector3(0.085, 0.035, 0.172), Vector3(0.052, 0.046, 0.034), Vector2(0.55, -0.5), 0.34, red)
	_eyes_part(ey, Vector3(0, 0.04, 0), head)
	# tail: a big ragged plume of fur blades with violet wisps streaming up from it
	var tl := Geo.new()
	tl.tube([Vector3(0, 0, 0), Vector3(0.0, 0.1, -0.15), Vector3(0.0, 0.25, -0.26)], [0.07, 0.1, 0.13], [coat, coat, coat_l], 12)
	for k in 9:
		var a := -0.9 + 0.225 * float(k)
		var tipv := Vector3(sin(a) * 0.3, 0.55 + 0.25 * cos(a * 1.3) + (0.12 if k % 2 == 0 else 0.0), -0.3 - 0.03 * k)
		tl.tube([Vector3(0, 0.25, -0.26), Vector3(tipv.x * 0.4, 0.4, -0.3), tipv], [0.11, 0.08, 0.0], [coat, coat_l, coat_l], 8)
	var tail := _part("Tail", tl, Vector3(0, 0.4, -0.42))
	tail.scale = Vector3.ONE * 1.3
	tail.rotation = Vector3(0.0, 0.0, -0.45)
	_wobble(tail, Vector3(0.0, 0.1, 0.08), 1.3)
	var w := Geo.new()
	for s in [[Vector3(0.48, 0.5, -0.4), 1.0], [Vector3(-0.1, 0.7, -0.55), -1.0], [Vector3(0.22, 0.62, 0.34), 1.0], [Vector3(-0.2, 0.28, 0.45), -1.0], [Vector3(0.2, 0.3, -0.3), 1.0], [Vector3(-0.22, 0.58, 0.1), 1.0]]:
		var b: Vector3 = s[0]
		var sg: float = s[1]
		_flame(w, b, Vector3(0.1 * sg, 1.0, 0.0), 0.34, 0.05, wisp, 0.35 * sg)
	var wisps := _part("Wisps", w, Vector3.ZERO)
	_wobble(wisps, Vector3(0.0, 0.5, 0.0), 0.5)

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
