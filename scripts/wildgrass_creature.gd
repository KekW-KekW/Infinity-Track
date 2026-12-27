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
	"cindrake": {"name": "CINDRAKE", "element": "Fire", "color": Color(1.0, 0.5, 0.15), "line": Color(0.25, 0.16, 0.3), "height": 1.8, "gloss": 0.1,
		"basic": "CLAW RAKE", "signature": "KILN BURST", "charge": "%s stokes the kiln behind its ribs.", "totem": "creature_cindrake"},
	"tidewyrm": {"name": "TIDEWYRM", "element": "Water", "color": Color(0.35, 0.8, 1.0), "line": Color(0.07, 0.17, 0.27), "height": 1.5, "gloss": 0.2,
		"basic": "TAIL SLAP", "signature": "RAIN LASH", "charge": "%s turns the tide over its fluke, faster and faster.", "totem": "creature_tidewyrm"},
	"cragback": {"name": "CRAGBACK", "element": "Earth", "color": Color(0.2, 0.62, 0.24), "line": Color(0.12, 0.1, 0.16), "height": 1.5, "gloss": 0.05,
		"basic": "CLAW SWIPE", "signature": "BOULDER ROLL", "charge": "%s tucks in behind its plates and starts to rock.", "totem": "creature_cragback"},
	"rimewing": {"name": "RIMEWING", "element": "Frozen", "color": Color(0.6, 0.92, 1.0), "line": Color(0.1, 0.14, 0.32), "height": 1.8, "gloss": 0.28,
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
	"wispaw": {"name": "WISPAW", "element": "Poison", "color": Color(0.45, 1.0, 0.15), "line": Color(0.05, 0.03, 0.1), "height": 1.3, "gloss": 0.1,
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
	func tube(pts_in: Array, radii_in: Array, cols_in: Array, sides: int = 10) -> void:
		# The path is rounded off first: a Catmull-Rom curve through the points (so limbs bend instead of kinking) and a
		# dome over every end that is still open (so no limb ends in a flat disc).
		var pts: Array = []
		var radii: Array = []
		var cols: Array = []
		var cnt := pts_in.size()
		var closed_loop: bool = cnt > 3 and (pts_in[0] as Vector3).distance_to(pts_in[cnt - 1]) < 0.0005
		var sub := 4 if cnt >= 3 else 1
		for i in cnt - 1:
			var p0: Vector3 = pts_in[(i - 1 + cnt - 1) % (cnt - 1)] if closed_loop else pts_in[maxi(i - 1, 0)]
			var p1: Vector3 = pts_in[i]
			var p2: Vector3 = pts_in[i + 1]
			var p3: Vector3 = pts_in[(i + 2) % (cnt - 1)] if closed_loop else pts_in[mini(i + 2, cnt - 1)]
			var r1 := float(radii_in[mini(i, radii_in.size() - 1)])
			var r2 := float(radii_in[mini(i + 1, radii_in.size() - 1)])
			var c1: Color = cols_in[mini(i, cols_in.size() - 1)]
			var c2: Color = cols_in[mini(i + 1, cols_in.size() - 1)]
			for k in sub:
				var u := float(k) / sub
				pts.append(0.5 * ((2.0 * p1) + (p2 - p0) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u * u + (3.0 * p1 - p0 - 3.0 * p2 + p3) * u * u * u))
				var su := u * u * (3.0 - 2.0 * u)
				radii.append(lerpf(r1, r2, su))
				cols.append(c1.lerp(c2, u))
		pts.append(pts_in[cnt - 1])
		radii.append(float(radii_in[mini(cnt - 1, radii_in.size() - 1)]))
		cols.append(cols_in[mini(cnt - 1, cols_in.size() - 1)])
		if not closed_loop:
			for e in 2:
				var at := 0 if e == 0 else pts.size() - 1
				var r := float(radii[at])
				if r < 0.004:
					continue
				var dirv: Vector3 = ((pts[0] as Vector3) - (pts[1] as Vector3)).normalized() if e == 0 else ((pts[at] as Vector3) - (pts[at - 1] as Vector3)).normalized()
				var end_p: Vector3 = pts[at]
				var end_c: Color = cols[at]
				for q in [[0.38, 0.925], [0.71, 0.705], [0.92, 0.39], [1.0, 0.0]]:
					var np: Vector3 = end_p + dirv * r * float(q[0]) * 0.85
					if e == 0:
						pts.push_front(np)
						radii.push_front(r * float(q[1]))
						cols.push_front(end_c)
					else:
						pts.append(np)
						radii.append(r * float(q[1]))
						cols.append(end_c)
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

## A lick of flame: one tapering tongue that leans over at the tip (vertex alpha below 1, so it glows). `dir` is the
## way it burns, `curl` bends it sideways.
func _flame(g: Geo, base: Vector3, dir: Vector3, length: float, width: float, col: Color, curl: float = 0.0) -> void:
	var d := dir.normalized()
	var side := d.cross(Vector3(0, 0, 1) if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
	var hot := Color(lerpf(col.r, 1.0, 0.55), lerpf(col.g, 1.0, 0.55), lerpf(col.b, 1.0, 0.55), col.a)
	g.tube([base - d * width * 0.3, base + d * length * 0.22 - side * curl * length * 0.12, base + d * length * 0.55 + side * curl * length * 0.1,
		base + d * length * 0.82 + side * curl * length * 0.34, base + d * length + side * curl * length * 0.62],
		[width * 0.62, width, width * 0.72, width * 0.36, 0.0], [hot, col, col, col, col], 10)

## A bat wing in the plane of `xf` (x runs outward on the `sx` side, y up): an arm to the wrist, three fingers, and a
## membrane whose trailing edge scallops between the finger tips.
func _bat_wing(g: Geo, xf: Transform3D, sx: float, size: float, inner: Color, edge: Color, bone_col: Color, claw: Color) -> void:
	var elbow := Vector2(0.3, 0.42) * size
	var wrist := Vector2(0.52, 0.86) * size
	var tips: Array = [Vector2(1.0, 0.62) * size, Vector2(0.98, 0.1) * size, Vector2(0.66, -0.24) * size]
	var hem := Vector2(0.22, -0.2) * size
	var o: Array = [Vector2(0, 0), elbow, wrist, Vector2(0.8, 0.82) * size]
	var chain: Array = tips.duplicate()
	chain.append(hem)
	o.append(tips[0])
	for i in chain.size() - 1:
		var a: Vector2 = chain[i]
		var b: Vector2 = chain[i + 1]
		var mid := a.lerp(b, 0.5).lerp(wrist, 0.3)
		o.append(a.lerp(mid, 0.6))
		o.append(mid)
		o.append(b.lerp(mid, 0.6))
		o.append(b)
	g.fin(_outline(o, sx), xf, 0.012 * size, inner, edge)
	g.tube([xf * Vector3(0, 0, 0), xf * Vector3(sx * elbow.x, elbow.y, 0), xf * Vector3(sx * wrist.x, wrist.y, 0)], [0.06 * size, 0.045 * size, 0.032 * size], [bone_col], 8)
	g.tube([xf * Vector3(sx * wrist.x, wrist.y, 0), xf * Vector3(sx * (wrist.x - 0.02 * size), wrist.y + 0.13 * size, 0)], [0.024 * size, 0.0], [claw], 6)
	for tp in tips:
		var t2: Vector2 = tp
		g.tube([xf * Vector3(sx * wrist.x, wrist.y, 0), xf * Vector3(sx * lerpf(wrist.x, t2.x, 0.55), lerpf(wrist.y, t2.y, 0.5) + 0.04 * size, 0), xf * Vector3(sx * t2.x, t2.y, 0)], [0.026 * size, 0.018 * size, 0.004], [bone_col], 6)

## A thin line drawn on the front (+Z) skin of an ellipsoid at `c` with radii `rad`: `pts2` are x/y offsets from its
## centre. Used for mouths, seams and creases so they sit in the skin instead of floating before it.
func _line_on_blob(g: Geo, c: Vector3, rad: Vector3, pts2: Array, width: float, col: Color, lift: float = 0.0) -> void:
	var pts: Array = []
	var rr: Array = []
	for i in pts2.size():
		var p: Vector2 = pts2[i]
		var k := sqrt(maxf(1.0 - (p.x / rad.x) * (p.x / rad.x) - (p.y / rad.y) * (p.y / rad.y), 0.02))
		pts.append(c + Vector3(p.x, p.y, rad.z * k + lift))
		rr.append(width * (0.55 if i == 0 or i == pts2.size() - 1 else 1.0))
	g.tube(pts, rr, [col], 6)

## A point on the front (+Z) skin of an ellipsoid (see _line_on_blob).
func _on_blob(c: Vector3, rad: Vector3, x: float, y: float, lift: float = 0.0) -> Vector3:
	var k := sqrt(maxf(1.0 - (x / rad.x) * (x / rad.x) - (y / rad.y) * (y / rad.y), 0.02))
	return c + Vector3(x, y, rad.z * k + lift)

# Fire: a tall pale-lilac dragon in a wide stance: pear-shaped body with a narrow waist and an apricot belly egg, bracers
# on the forearms, a wedge head with two swept horns, big bat wings (teal membrane burning to ember at the scallops)
# and a long tail that carries a flame.
func _build_cindrake() -> void:
	var skin := Color(0.84, 0.78, 0.92)
	var skin_d := Color(0.64, 0.57, 0.78)
	var apricot := Color(1.0, 0.66, 0.3)
	var plum := Color(0.5, 0.38, 0.64)
	var bone := Color(0.99, 0.95, 0.84)
	var flame_o := Color(1.0, 0.5, 0.16, 0.25)
	var flame_t := Color(0.35, 0.95, 0.85, 0.25)
	var tp := [Vector3(0, 0.4, -0.06), Vector3(0, 0.46, -0.05), Vector3(0, 0.58, -0.03), Vector3(0, 0.72, -0.01), Vector3(0, 0.86, 0.0), Vector3(0, 0.98, 0.01), Vector3(0, 1.1, 0.03), Vector3(0, 1.2, 0.05), Vector3(0, 1.26, 0.06)]
	var tw := [0.0, 0.2, 0.27, 0.25, 0.18, 0.19, 0.24, 0.17, 0.09]
	var td := [0.0, 0.17, 0.22, 0.21, 0.16, 0.16, 0.18, 0.13, 0.08]
	var g := Geo.new()
	g.loft(tp, tw, td, skin, skin.lightened(0.06), 0.5, 30)
	# belly egg, set into the front of the hips
	g.blob(Vector3(0, 0.62, 0.1), Vector3(0.17, 0.23, 0.13), apricot, Basis.IDENTITY, 24, 16)
	g.blob(Vector3(-0.05, 0.7, 0.2), Vector3(0.04, 0.08, 0.02), Color(1.0, 0.92, 0.75, 0.5), Basis(Vector3.BACK, 0.3), 10, 8)
	# chest: two soft pectoral plates and a collar-bone line
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.24, 1.14, 0.02), Vector3(0.09, 0.08, 0.09), skin, Basis.IDENTITY, 14, 10) # shoulder
	# legs: big thighs, a knee knuckle, a slim shin and a long three-clawed foot
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.25, 0.47, 0.01), Vector3(0.16, 0.24, 0.19), skin, Basis(Vector3.BACK, sx * 0.18), 22, 16)
		g.tube([Vector3(sx * 0.28, 0.36, 0.03), Vector3(sx * 0.33, 0.24, -0.04), Vector3(sx * 0.34, 0.12, 0.02), Vector3(sx * 0.34, 0.055, 0.08)], [0.11, 0.075, 0.06, 0.055], [skin, skin, skin, skin_d], 12)
		g.blob(Vector3(sx * 0.335, 0.25, -0.06), Vector3(0.05, 0.05, 0.05), skin_d, Basis.IDENTITY, 10, 8)
		g.blob(Vector3(sx * 0.34, 0.04, 0.15), Vector3(0.075, 0.04, 0.13), skin, Basis.IDENTITY, 14, 8)
		_claws(g, Vector3(sx * 0.34, 0.035, 0.25), Vector3(0, -0.04, 1), 3, 0.05, 0.022, 0.1, bone)
	_part("Body", g, Vector3.ZERO)
	# arms: upper arm down and out, forearm forward in a plum bracer with a fin, three hooked claws
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		var elbow := Vector3(sx * 0.14, -0.2, -0.02)
		var wrist := Vector3(sx * 0.2, -0.36, 0.17)
		ar.tube([Vector3(0, 0, 0), elbow, wrist], [0.07, 0.055, 0.05], [skin], 12)
		ar.tube([elbow.lerp(wrist, 0.3), wrist], [0.068, 0.062], [plum], 12)
		ar.fin(PackedVector2Array([Vector2(0, 0), Vector2(0.2, 0.0), Vector2(0.05, 0.13), Vector2(-0.03, 0.06)]), _sheet(wrist, (elbow - wrist), Vector3(sx, 0.4, -0.3)), 0.014, plum, skin_d)
		ar.blob(wrist + Vector3(sx * 0.01, -0.03, 0.05), Vector3(0.06, 0.05, 0.065), skin, Basis.IDENTITY, 12, 8)
		_claws(ar, wrist + Vector3(sx * 0.01, -0.05, 0.1), Vector3(0, -0.7, 1), 3, 0.038, 0.016, 0.09, bone)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.27, 1.13, 0.02))
		_wobble(arm, Vector3(0.06, 0.0, 0.03), 1.4, sx)
	for sx in [-1.0, 1.0]:
		var w := Geo.new()
		var xf := _sheet(Vector3.ZERO, Vector3(sx, 0, -0.35), Vector3(0, 1, -0.1))
		_bat_wing(w, Transform3D(Basis(xf.basis.x * sx, xf.basis.y, xf.basis.x.cross(xf.basis.y) * sx), Vector3.ZERO), sx, 0.95, Color(0.05, 0.3, 0.38), Color(0.85, 0.36, 0.26), skin, bone)
		var wing := _part("WingL" if sx < 0.0 else "WingR", w, Vector3(sx * 0.14, 1.08, -0.12))
		_wobble(wing, Vector3(0.0, 0.1, 0.07), 1.2, 0.0 if sx > 0.0 else PI)
	# tail: thick at the root, sweeping low to the right and up to a flame
	var tl := Geo.new()
	var tpts := [Vector3(0, 0, 0), Vector3(0.0, -0.1, -0.2), Vector3(0.1, -0.2, -0.38), Vector3(0.32, -0.26, -0.46), Vector3(0.55, -0.22, -0.42), Vector3(0.72, -0.1, -0.34), Vector3(0.8, 0.04, -0.26)]
	tl.tube(tpts, [0.17, 0.14, 0.11, 0.085, 0.065, 0.048, 0.035], [skin, skin, skin, skin, skin, skin_d, skin_d], 14)
	var f0: Vector3 = tpts[6]
	_flame(tl, f0, Vector3(0.05, 1.0, 0.0), 0.36, 0.1, flame_o, 0.35)
	_flame(tl, f0 + Vector3(0.0, 0.0, 0.03), Vector3(-0.35, 1.0, 0.1), 0.26, 0.07, flame_t, -0.4)
	_flame(tl, f0 + Vector3(0.02, 0.0, -0.03), Vector3(0.45, 1.0, -0.1), 0.24, 0.06, flame_o, 0.5)
	var tail := _part("Tail", tl, Vector3(0, 0.52, -0.12))
	_wobble(tail, Vector3(0.0, 0.16, 0.04), 1.2)
	# neck and head
	var nk := Geo.new()
	nk.tube([Vector3(0, 1.22, 0.05), Vector3(0, 1.32, 0.07), Vector3(0, 1.4, 0.1)], [0.085, 0.07, 0.07], [skin], 12)
	_part("Neck", nk, Vector3.ZERO)
	var h := Geo.new()
	var hc := Vector3(0, 0.03, 0.0)
	var hr := Vector3(0.15, 0.135, 0.16)
	h.blob(hc, hr, skin, Basis.IDENTITY, 24, 16)
	h.tube([Vector3(0, 0.02, 0.07), Vector3(0, -0.01, 0.19), Vector3(0, -0.025, 0.27)], [0.115, 0.085, 0.06], [skin, skin, skin], 14) # muzzle
	h.blob(Vector3(0, -0.07, 0.17), Vector3(0.07, 0.03, 0.11), skin_d.lightened(0.15), Basis.IDENTITY, 12, 8) # jaw
	for sx in [-1.0, 1.0]:
		h.tube([Vector3(sx * 0.075, 0.11, -0.03), Vector3(sx * 0.11, 0.23, -0.08), Vector3(sx * 0.12, 0.34, -0.14)], [0.055, 0.042, 0.0], [skin, skin, skin_d], 10) # horns
		h.tube([Vector3(sx * 0.03, 0.085, 0.13), Vector3(sx * 0.09, 0.105, 0.1), Vector3(sx * 0.14, 0.075, 0.04)], [0.012, 0.024, 0.01], [skin_d], 6) # brow ridge
		h.blob(Vector3(sx * 0.022, -0.005, 0.318), Vector3(0.008, 0.006, 0.006), skin_d.darkened(0.4), Basis.IDENTITY, 6, 5)
	h.tube([Vector3(0, 0.0, -0.12), Vector3(0, -0.1, -0.2), Vector3(0, -0.24, -0.16)], [0.04, 0.034, 0.03], [skin_d], 8) # the cord from skull to spine
	_tongue(h, [Vector3(0.0, -0.05, 0.2), Vector3(0.01, -0.058, 0.27), Vector3(0.022, -0.09, 0.305), Vector3(0.026, -0.15, 0.31), Vector3(0.026, -0.18, 0.305)], 0.03)
	var head := _part("Head", h, Vector3(0, 1.46, 0.12))
	head.scale = Vector3.ONE * 1.25
	head.rotation.x = 0.12
	_wobble(head, Vector3(0.05, 0.1, 0.03), 1.0)
	var e := Geo.new()
	_derp_eye(e, _on_blob(hc, hr, -0.075, 0.02, -0.02), Vector3(0.05, 0.05, 0.03), Vector2(-0.7, 0.5), 0.34, Color(0.45, 0.7, 1.0))
	_derp_eye(e, _on_blob(hc, hr, 0.072, 0.015, -0.02), Vector3(0.043, 0.045, 0.028), Vector2(0.5, -0.7), 0.34, Color(0.45, 0.7, 1.0))
	_eyes_part(e, Vector3(0, 0.05, 0), head)

# Water: a chubby teal river drake sitting in a splash: ridged cream belly, a frilled white collar, fan ears in cream
# and navy, a tall crest between two curling feelers, small bat wings and a thick tail with a two-lobed fluke.
func _build_tidewyrm() -> void:
	var teal := Color(0.36, 0.7, 0.78)
	var teal_d := Color(0.2, 0.47, 0.6)
	var cream := Color(0.99, 0.9, 0.64)
	var cream_d := Color(0.83, 0.71, 0.45)
	var white := Color(0.97, 0.98, 1.0)
	var navy := Color(0.14, 0.3, 0.48)
	var bone := Color(0.96, 0.95, 0.9)
	var drop := Color(0.75, 0.93, 1.0, 0.3)
	var bp := [Vector3(0, 0.08, -0.05), Vector3(0, 0.14, -0.04), Vector3(0, 0.26, -0.03), Vector3(0, 0.4, -0.01), Vector3(0, 0.54, 0.01), Vector3(0, 0.67, 0.04), Vector3(0, 0.77, 0.07), Vector3(0, 0.84, 0.09)]
	var bw := [0.0, 0.33, 0.45, 0.48, 0.44, 0.35, 0.25, 0.17]
	var bd := [0.0, 0.29, 0.38, 0.41, 0.37, 0.29, 0.21, 0.15]
	var g := Geo.new()
	g.loft(bp, bw, bd, teal, teal, 0.6, 32)
	# belly: a cream shield laid on the front, crossed by soft ridges
	var bc := Vector3(0, 0.42, 0.13)
	var br := Vector3(0.31, 0.36, 0.3)
	g.blob(bc, br, cream, Basis.IDENTITY, 28, 18)
	for k in 6:
		var y := -0.24 + 0.095 * k
		var hwid := 0.27 * sqrt(maxf(1.0 - (y / 0.36) * (y / 0.36), 0.05))
		_line_on_blob(g, bc, br, [Vector2(-hwid, y + 0.01), Vector2(-hwid * 0.5, y - 0.004), Vector2(0, y - 0.008), Vector2(hwid * 0.5, y - 0.004), Vector2(hwid, y + 0.01)], 0.007, cream_d, -0.002)
	# collar: two rows of overlapping white petals round the neck
	for row in 2:
		for k in 14:
			var a := TAU * (float(k) + 0.5 * row) / 14.0
			var rr := 0.23 + 0.06 * row
			var p := Vector3(sin(a) * rr, 0.83 - 0.05 * row, 0.09 + cos(a) * rr * 0.85)
			g.blob(p, Vector3(0.085, 0.035, 0.1), white, Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.5), 10, 6)
	# legs: haunches at the sides, shins out to the front, soles up with a pad and three claws
	for sx in [-1.0, 1.0]:
		g.blob(Vector3(sx * 0.4, 0.22, 0.08), Vector3(0.2, 0.2, 0.26), teal, Basis.IDENTITY, 20, 14)
		g.tube([Vector3(sx * 0.42, 0.18, 0.2), Vector3(sx * 0.46, 0.13, 0.4), Vector3(sx * 0.47, 0.15, 0.54)], [0.15, 0.13, 0.13], [teal], 14)
		g.blob(Vector3(sx * 0.47, 0.16, 0.62), Vector3(0.12, 0.14, 0.06), teal, Basis.IDENTITY, 14, 10)
		g.blob(Vector3(sx * 0.47, 0.14, 0.665), Vector3(0.075, 0.085, 0.02), cream_d, Basis.IDENTITY, 12, 8)
		for k in 3:
			var o := (float(k) - 1.0) * 0.07
			g.tube([Vector3(sx * 0.47 + o, 0.26 - 0.015 * absf(o) * 10.0, 0.63), Vector3(sx * 0.47 + o * 1.2, 0.33 - 0.015 * absf(o) * 10.0, 0.67)], [0.026, 0.0], [bone], 7)
	_part("Body", g, Vector3.ZERO)
	# arms resting on the belly
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		ar.tube([Vector3(0, 0, 0), Vector3(sx * 0.08, -0.12, 0.12), Vector3(-sx * 0.04, -0.2, 0.25)], [0.095, 0.085, 0.07], [teal], 12)
		ar.blob(Vector3(-sx * 0.05, -0.21, 0.27), Vector3(0.07, 0.06, 0.06), teal, Basis.IDENTITY, 12, 8)
		for k in 3:
			var o := (float(k) - 1.0) * 0.035
			ar.tube([Vector3(-sx * 0.05 + o, -0.24, 0.31), Vector3(-sx * 0.05 + o, -0.29, 0.335)], [0.016, 0.0], [bone], 6)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.36, 0.68, 0.06))
		_wobble(arm, Vector3(0.05, 0.0, 0.03), 1.4, sx)
	for sx in [-1.0, 1.0]:
		var w := Geo.new()
		var xf := _sheet(Vector3.ZERO, Vector3(sx, 0, -0.3), Vector3(0, 1, -0.1))
		_bat_wing(w, Transform3D(Basis(xf.basis.x * sx, xf.basis.y, xf.basis.x.cross(xf.basis.y) * sx), Vector3.ZERO), sx, 0.6, teal, teal_d, teal_d, bone)
		var wing := _part("WingL" if sx < 0.0 else "WingR", w, Vector3(sx * 0.24, 0.66, -0.2))
		_wobble(wing, Vector3(0.0, 0.14, 0.1), 1.6, 0.0 if sx > 0.0 else PI)
	# tail: thick, curling round to the right, a white ruffle along its top, a two-lobed fluke held high
	var tl := Geo.new()
	var tpts := [Vector3(0, 0, 0), Vector3(0.16, -0.02, -0.2), Vector3(0.38, 0.0, -0.3), Vector3(0.62, 0.06, -0.28), Vector3(0.8, 0.18, -0.2), Vector3(0.9, 0.34, -0.14)]
	tl.tube(tpts, [0.21, 0.18, 0.15, 0.115, 0.085, 0.06], [teal, teal, teal, teal, teal_d, teal_d], 14)
	for k in 9:
		var u := 0.08 + 0.09 * float(k)
		var seg := int(u * 5.0)
		var b: Vector3 = (tpts[seg] as Vector3).lerp(tpts[seg + 1], u * 5.0 - float(seg))
		var rr := lerpf(0.21, 0.07, u)
		tl.blob(b + Vector3(0, rr * 0.95, -rr * 0.2), Vector3(0.055, 0.045, 0.055), white, Basis.IDENTITY, 10, 8)
	var fl := Vector3(0.9, 0.34, -0.14)
	tl.fin(PackedVector2Array([Vector2(0, -0.03), Vector2(0.1, 0.05), Vector2(0.24, 0.14), Vector2(0.36, 0.3), Vector2(0.24, 0.27), Vector2(0.1, 0.2), Vector2(0.0, 0.13), Vector2(-0.1, 0.2), Vector2(-0.24, 0.27), Vector2(-0.36, 0.3), Vector2(-0.24, 0.14), Vector2(-0.1, 0.05)]), _sheet(fl, Vector3(0.75, -0.25, 0.6), Vector3(0.35, 1, 0)), 0.022, teal, teal_d)
	var tail := _part("Tail", tl, Vector3(0.12, 0.22, -0.28))
	_wobble(tail, Vector3(0.0, 0.12, 0.05), 1.3)
	# head
	var h := Geo.new()
	var hc := Vector3.ZERO
	var hr := Vector3(0.3, 0.27, 0.28)
	h.blob(hc, hr, teal, Basis.IDENTITY, 28, 20)
	var mc := Vector3(0, -0.07, 0.17)
	var mr := Vector3(0.19, 0.13, 0.17)
	h.blob(mc, mr, teal, Basis.IDENTITY, 20, 14) # snout
	h.blob(mc + Vector3(0, -0.055, 0.075), Vector3(0.11, 0.05, 0.09), Color(0.78, 0.2, 0.3), Basis.IDENTITY, 14, 8) # open mouth
	_line_on_blob(h, mc, mr, [Vector2(-0.15, 0.0), Vector2(-0.09, -0.03), Vector2(0, -0.04), Vector2(0.09, -0.03), Vector2(0.15, 0.0)], 0.006, navy, -0.001)
	for sx in [-1.0, 1.0]:
		h.blob(_on_blob(mc, mr, sx * 0.04, 0.05, -0.004), Vector3(0.011, 0.008, 0.006), navy, Basis.IDENTITY, 6, 5)
		# fan ear: cream web between three navy rays
		var ex := _sheet(Vector3(sx * 0.26, 0.04, -0.04), Vector3(sx, 0.0, -0.35), Vector3(0, 1, 0))
		var eb := Transform3D(Basis(ex.basis.x * sx, ex.basis.y, ex.basis.x.cross(ex.basis.y) * sx), ex.origin)
		var rays: Array = [Vector2(0.3, 0.3), Vector2(0.38, 0.1), Vector2(0.3, -0.1)]
		h.fin(_outline([Vector2(0, -0.04), Vector2(0.0, 0.08), rays[0], Vector2(0.28, 0.17), rays[1], Vector2(0.27, 0.0), rays[2], Vector2(0.14, -0.07)], sx), eb, 0.014, cream, cream_d)
		for ry in rays:
			var r2: Vector2 = ry
			h.tube([eb * Vector3(0, 0.02, 0), eb * Vector3(sx * r2.x, r2.y, 0)], [0.022, 0.006], [navy], 6)
		h.tube([Vector3(sx * 0.09, 0.22, 0.02), Vector3(sx * 0.12, 0.36, 0.0), Vector3(sx * 0.2, 0.46, 0.0), Vector3(sx * 0.31, 0.47, 0.02), Vector3(sx * 0.36, 0.42, 0.03)], [0.016, 0.014, 0.013, 0.012, 0.016], [cream_d], 7) # feeler
	h.fin(PackedVector2Array([Vector2(-0.08, 0), Vector2(-0.03, 0.2), Vector2(0.02, 0.4), Vector2(0.06, 0.18), Vector2(0.08, 0.0), Vector2(0.0, -0.05)]), _sheet(Vector3(0, 0.2, -0.02), Vector3(0, 0, -1), Vector3(0, 1, -0.2)), 0.02, navy, teal_d) # crest
	_tongue(h, [Vector3(0.03, -0.14, 0.27), Vector3(0.05, -0.16, 0.33), Vector3(0.06, -0.21, 0.345), Vector3(0.06, -0.27, 0.335)], 0.04)
	var head := _part("Head", h, Vector3(0, 1.08, 0.1))
	_wobble(head, Vector3(0.03, 0.08, 0.03), 1.0)
	var ey := Geo.new()
	_derp_eye(ey, _on_blob(hc, hr, -0.125, 0.06, -0.025), Vector3(0.062, 0.074, 0.035), Vector2(-0.6, 0.5), 0.5)
	_derp_eye(ey, _on_blob(hc, hr, 0.125, 0.055, -0.025), Vector3(0.056, 0.067, 0.033), Vector2(0.65, -0.55), 0.5)
	_eyes_part(ey, Vector3(0, 0.06, 0), head)
	# the water it sits in
	var sp := Geo.new()
	sp.blob(Vector3(0, 0.0, 0.12), Vector3(0.9, 0.014, 0.72), Color(0.65, 0.88, 0.98, 0.5), Basis.IDENTITY, 28, 4)
	sp.blob(Vector3(0.1, 0.004, 0.14), Vector3(0.6, 0.014, 0.48), Color(0.85, 0.96, 1.0, 0.5), Basis.IDENTITY, 28, 4)
	for s in [Vector3(0.7, 0.2, 0.1), Vector3(-0.66, 0.14, 0.3), Vector3(0.8, 0.32, -0.05), Vector3(0.62, 0.1, 0.4)]:
		sp.tube([s, s + Vector3(0, 0.07, 0)], [0.028, 0.0], [drop], 7)
	_part("Splash", sp, Vector3.ZERO)

# Earth: a hunched, armour-plated sea titan: rust-red plates over deep blue hide, every plate edged with glowing cyan
# seams, black spikes on shoulders, forearms and spine, huge claw-fanned fists (one raised), a blue wedge head with
# a white jaw and swept red crest blades, and a ridged tail ending in a red four-fingered fin.
func _build_cragback() -> void:
	var red := Color(0.8, 0.22, 0.18)
	var red_d := Color(0.56, 0.14, 0.15)
	var blue := Color(0.2, 0.37, 0.62)
	var blue_d := Color(0.13, 0.24, 0.46)
	var grey := Color(0.6, 0.64, 0.68)
	var white := Color(0.94, 0.95, 0.97)
	var cyan := Color(0.55, 0.92, 1.0, 0.22)
	var black := Color(0.11, 0.11, 0.15)
	var g := Geo.new()
	# torso: a leaning barrel; blue belly plates under a grey chest plate
	var tc := Vector3(0, 0.74, 0.02)
	var trad := Vector3(0.4, 0.42, 0.34)
	g.blob(tc, trad, blue, Basis.IDENTITY, 30, 20)
	g.blob(Vector3(0, 0.5, -0.04), Vector3(0.36, 0.26, 0.3), blue_d, Basis.IDENTITY, 24, 14) # hips
	g.blob(tc + Vector3(0, 0.17, 0.1), Vector3(0.28, 0.17, 0.25), grey, Basis.IDENTITY, 22, 14) # chest plate
	for sx in [-1.0, 1.0]: # red rib plates wrapping the flanks
		g.blob(tc + Vector3(sx * 0.27, 0.0, 0.02), Vector3(0.16, 0.3, 0.27), red, Basis.IDENTITY, 18, 14)
	for k in 3: # belly seams: glowing chevrons
		var y := -0.24 + 0.12 * k
		_line_on_blob(g, tc, trad, [Vector2(-0.2, y + 0.05), Vector2(-0.1, y + 0.01), Vector2(0, y - 0.03), Vector2(0.1, y + 0.01), Vector2(0.2, y + 0.05)], 0.011, cyan, 0.0)
	_line_on_blob(g, tc, trad, [Vector2(0, -0.3), Vector2(0, -0.05)], 0.011, cyan, 0.0)
	for sx in [-1.0, 1.0]:
		_line_on_blob(g, tc + Vector3(sx * 0.27, 0.0, 0.02), Vector3(0.16, 0.3, 0.27), [Vector2(-sx * 0.1, 0.2), Vector2(-sx * 0.02, 0.05), Vector2(-sx * 0.08, -0.1), Vector2(-sx * 0.02, -0.22)], 0.01, cyan, 0.002)
	# legs: round red thighs with a cyan ring, blue shins, three white talons
	for sx in [-1.0, 1.0]:
		var thc := Vector3(sx * 0.38, 0.38, 0.06)
		var thr := Vector3(0.22, 0.27, 0.25)
		g.blob(thc, thr, red, Basis.IDENTITY, 24, 16)
		var ring: Array = []
		for k in 17:
			var a := TAU * float(k) / 16.0
			ring.append(Vector2(sin(a) * 0.12, cos(a) * 0.15))
		_line_on_blob(g, thc, thr, ring, 0.011, cyan, 0.001)
		_line_on_blob(g, thc, thr, [Vector2(0, -0.15), Vector2(0, -0.24)], 0.011, cyan, 0.001)
		g.tube([Vector3(sx * 0.4, 0.22, 0.08), Vector3(sx * 0.42, 0.12, 0.1), Vector3(sx * 0.42, 0.06, 0.14)], [0.15, 0.13, 0.12], [red_d, blue_d, blue_d], 14)
		g.blob(Vector3(sx * 0.42, 0.05, 0.22), Vector3(0.14, 0.055, 0.19), red, Basis.IDENTITY, 16, 10)
		_claws(g, Vector3(sx * 0.42, 0.05, 0.37), Vector3(0, -0.04, 1), 3, 0.09, 0.036, 0.17, white)
	# spine plates with black spikes
	for k in 5:
		var y := 0.62 + 0.11 * k
		var z := -0.3 - 0.03 * sin(PI * float(k) / 4.0) + 0.04 * k * 0.5
		g.blob(Vector3(0, y, z + 0.02), Vector3(0.12, 0.07, 0.08), red, Basis.IDENTITY, 12, 8)
		g.tube([Vector3(0, y, z - 0.02), Vector3(0, y + 0.07, z - 0.17)], [0.045, 0.0], [black], 8)
	_part("Body", g, Vector3.ZERO)
	# shoulders and arms
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		var raised: bool = sx > 0.0
		ar.blob(Vector3(sx * 0.04, 0.02, 0.0), Vector3(0.21, 0.19, 0.21), red, Basis.IDENTITY, 20, 14) # pauldron
		for k in 2:
			ar.tube([Vector3(sx * (0.02 + 0.1 * k), 0.16, -0.02), Vector3(sx * (0.05 + 0.16 * k), 0.36 - 0.06 * k, -0.07)], [0.055, 0.0], [black], 8)
		var elbow := Vector3(sx * 0.2, -0.16 if not raised else -0.04, 0.1)
		var wrist := Vector3(sx * 0.26, -0.36 if not raised else 0.12, 0.32)
		ar.tube([Vector3(sx * 0.04, -0.02, 0.02), elbow, wrist], [0.14, 0.14, 0.16], [red, blue, blue], 16)
		var fdir := (wrist - elbow).normalized()
		var fc := wrist + fdir * 0.1
		var fb := Basis.looking_at(fdir, Vector3.UP)
		ar.blob(fc, Vector3(0.19, 0.17, 0.2), blue, fb, 20, 14) # gauntlet
		ar.blob(fc - fb.z * 0.02 + fb.y * 0.1, Vector3(0.15, 0.08, 0.17), red, fb, 16, 10) # red back-of-hand plate
		_ring(ar, fc + fb.y * 0.172, fb.x * 0.09, fb.z * 0.1, 0.011, cyan, 18)
		_ring(ar, fc + fb.y * 0.18, fb.x * 0.04, fb.z * 0.045, 0.011, cyan, 12)
		for k in 2:
			ar.tube([fc + fb.y * 0.14 + fb.z * (0.12 - 0.16 * k), fc + fb.y * 0.28 + fb.z * (0.16 - 0.18 * k)], [0.04, 0.0], [black], 8)
		for k in 4:
			var o := (float(k) - 1.5) * 0.095
			var base := fc + fb.x * o - fb.z * 0.15 - fb.y * 0.04
			ar.tube([base, base - fb.z * 0.12 + fb.x * o * 0.25, base - fb.z * 0.25 + fb.x * o * 0.5 - fb.y * 0.07], [0.048, 0.04, 0.0], [white], 9)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.44, 0.98, 0.04))
		_wobble(arm, Vector3(0.05, 0.0, 0.03), 1.2, sx)
	# tail
	var tl := Geo.new()
	var tpts := [Vector3(0, 0, 0), Vector3(0.0, -0.08, -0.22), Vector3(0.1, -0.14, -0.42), Vector3(0.3, -0.14, -0.54), Vector3(0.5, -0.06, -0.56), Vector3(0.62, 0.06, -0.5)]
	tl.tube(tpts, [0.23, 0.19, 0.15, 0.115, 0.085, 0.07], [blue, blue, blue_d, blue_d, red_d, red], 16)
	for k in 4:
		var b: Vector3 = (tpts[k] as Vector3).lerp(tpts[k + 1], 0.5)
		var rr := lerpf(0.21, 0.08, float(k) / 3.0)
		tl.tube([b + Vector3(0, rr * 0.8, 0), b + Vector3(0, rr + 0.11, -0.05)], [0.045, 0.0], [black], 7)
	var fin_at: Vector3 = tpts[5]
	for f in 4:
		var a := 0.35 + 0.42 * float(f)
		tl.tube([fin_at, fin_at + Vector3(cos(a) * 0.14, sin(a) * 0.14, 0.0), fin_at + Vector3(cos(a) * 0.34, sin(a) * 0.34, 0.02)], [0.06, 0.05, 0.0], [red, red, red_d], 9)
	tl.blob(fin_at, Vector3(0.09, 0.09, 0.07), red, Basis.IDENTITY, 12, 8)
	var tail := _part("Tail", tl, Vector3(0, 0.5, -0.24))
	_wobble(tail, Vector3(0.0, 0.16, 0.04), 1.1)
	# head: thrust forward and low
	var h := Geo.new()
	var hc := Vector3(0, 0.02, 0.0)
	var hr := Vector3(0.25, 0.2, 0.27)
	h.blob(hc, hr, blue, Basis.IDENTITY, 26, 18)
	h.tube([Vector3(0, 0.0, 0.12), Vector3(0, -0.02, 0.3), Vector3(0, -0.035, 0.4)], [0.19, 0.14, 0.09], [blue, blue, blue_d], 16) # snout
	h.blob(Vector3(0, -0.11, 0.22), Vector3(0.16, 0.07, 0.22), white, Basis.IDENTITY, 18, 10) # jaw
	h.tube([Vector3(0, -0.14, 0.4), Vector3(0, -0.2, 0.44)], [0.035, 0.0], [white], 7) # chin point
	for sx in [-1.0, 1.0]:
		var gl: Array = []
		for k in 15:
			var a := TAU * float(k) / 14.0
			gl.append(Vector2(sx * 0.11 + cos(a) * 0.055, 0.1 + sin(a) * 0.045))
		_line_on_blob(h, hc, hr, gl, 0.008, cyan, 0.002)
		_line_on_blob(h, hc, hr, [Vector2(sx * 0.05, 0.1), Vector2(sx * 0.02, 0.02)], 0.008, cyan, 0.002)
		h.fin(_outline([Vector2(0, 0), Vector2(0.1, 0.02), Vector2(0.28, 0.16), Vector2(0.12, 0.17), Vector2(-0.03, 0.12)], 1.0), _sheet(Vector3(sx * 0.15, 0.12, 0.0), Vector3(sx * 0.35, 0.25, -1), Vector3(0, 1, 0.2)), 0.03, red, red_d)
		h.fin(_outline([Vector2(0, 0), Vector2(0.1, 0.02), Vector2(0.32, 0.22), Vector2(0.12, 0.2), Vector2(-0.03, 0.13)], 1.0), _sheet(Vector3(sx * 0.07, 0.17, 0.04), Vector3(sx * 0.15, 0.45, -1), Vector3(0, 1, 0.4)), 0.032, red, red_d)
		h.tube([Vector3(sx * 0.2, -0.06, 0.1), Vector3(sx * 0.31, -0.08, 0.02)], [0.045, 0.0], [black], 7) # cheek spike
	_tongue(h, [Vector3(0.05, -0.12, 0.36), Vector3(0.06, -0.14, 0.43), Vector3(0.075, -0.18, 0.46), Vector3(0.08, -0.25, 0.455), Vector3(0.08, -0.28, 0.45)], 0.04)
	var head := _part("Head", h, Vector3(0, 1.1, 0.3))
	head.rotation.x = 0.18
	_wobble(head, Vector3(0.04, 0.08, 0.02), 1.0)
	var ey := Geo.new()
	_derp_eye(ey, _on_blob(hc, hr, -0.125, 0.03, -0.02), Vector3(0.07, 0.062, 0.04), Vector2(-0.6, 0.6), 0.34, Color(1.0, 0.85, 0.2))
	_derp_eye(ey, _on_blob(hc, hr, 0.12, 0.025, -0.02), Vector3(0.062, 0.055, 0.038), Vector2(0.6, -0.6), 0.34, Color(1.0, 0.85, 0.2))
	_eyes_part(ey, Vector3(0, 0.0, 0), head)
	# sea spray off the raised claw
	var sp := Geo.new()
	for s in [Vector3(0.95, 1.2, 0.5), Vector3(0.86, 1.02, 0.6), Vector3(1.0, 0.9, 0.42), Vector3(-0.75, 0.42, 0.62)]:
		sp.tube([s, s + Vector3(0, 0.08, 0)], [0.03, 0.0], [cyan], 7)
	_part("Sac", sp, Vector3.ZERO)

# Frozen: a hunched pearl-and-navy armoured dragon: a smooth helm of a head with a long swept crest on a curved neck,
# a great glowing pearl set in each shoulder, heavy navy forearms inscribed with red ring glyphs and fanned with white
# claws, translucent frost wings and a tail ending in a four-fingered fin.
func _build_rimewing() -> void:
	var pearl := Color(0.94, 0.96, 1.0)
	var pearl_d := Color(0.74, 0.8, 0.92)
	var navy := Color(0.18, 0.32, 0.58)
	var navy_d := Color(0.11, 0.2, 0.42)
	var red := Color(0.88, 0.22, 0.3)
	var rose := Color(0.86, 0.64, 0.9)
	var glow := Color(0.95, 0.8, 1.0, 0.22)
	var ice := Color(0.72, 0.9, 1.0)
	var bone := Color(0.97, 0.98, 1.0)
	var g := Geo.new()
	var tc := Vector3(0, 0.8, 0.02)
	var trad := Vector3(0.3, 0.36, 0.26)
	g.blob(tc, trad, navy, Basis.IDENTITY, 28, 20) # torso
	g.blob(Vector3(0, 0.52, -0.03), Vector3(0.28, 0.22, 0.24), navy_d, Basis.IDENTITY, 22, 14) # hips
	g.blob(tc + Vector3(0, 0.12, 0.09), Vector3(0.27, 0.2, 0.22), pearl, Basis.IDENTITY, 22, 14) # white chest plate
	g.blob(tc + Vector3(0, -0.14, 0.085), Vector3(0.19, 0.2, 0.21), pearl, Basis.IDENTITY, 20, 14) # belly plate
	_line_on_blob(g, tc + Vector3(0, 0.12, 0.09), Vector3(0.27, 0.2, 0.22), [Vector2(-0.19, 0.1), Vector2(-0.1, 0.0), Vector2(0, -0.1), Vector2(0.1, 0.0), Vector2(0.19, 0.1)], 0.013, red, 0.001)
	for k in 2:
		_line_on_blob(g, tc + Vector3(0, -0.14, 0.085), Vector3(0.19, 0.2, 0.21), [Vector2(-0.13, 0.02 - 0.1 * k), Vector2(0, -0.01 - 0.1 * k), Vector2(0.13, 0.02 - 0.1 * k)], 0.012, navy if k == 0 else red, 0.001)
	for sx in [-1.0, 1.0]:
		_line_on_blob(g, tc + Vector3(0, -0.14, 0.085), Vector3(0.19, 0.2, 0.21), [Vector2(sx * 0.06, -0.02), Vector2(sx * 0.07, -0.17)], 0.01, red, 0.001)
	# back fins
	for k in 3:
		g.fin(PackedVector2Array([Vector2(0, -0.02), Vector2(0.14 - 0.02 * k, 0.03), Vector2(0.2 - 0.03 * k, 0.16), Vector2(0.06, 0.1), Vector2(0.0, 0.1)]), _sheet(Vector3(0, 0.6 + 0.16 * k, -0.2 - 0.03 * k), Vector3(0, 0.2, -1), Vector3(0, 1, 0)), 0.014, navy_d, pearl_d)
	# legs: pale thighs with a red stripe and a small pearl at the knee, navy shins, white talons
	for sx in [-1.0, 1.0]:
		var thc := Vector3(sx * 0.3, 0.38, 0.04)
		var thr := Vector3(0.18, 0.26, 0.22)
		g.blob(thc, thr, pearl, Basis.IDENTITY, 22, 16)
		_line_on_blob(g, thc, thr, [Vector2(sx * 0.07, 0.2), Vector2(sx * 0.09, 0.05), Vector2(sx * 0.07, -0.12)], 0.011, red, 0.001)
		g.blob(_on_blob(thc, thr, -sx * 0.03, -0.06, -0.012), Vector3(0.05, 0.05, 0.03), rose, Basis.IDENTITY, 12, 8)
		g.blob(_on_blob(thc, thr, -sx * 0.03, -0.06, 0.008), Vector3(0.028, 0.028, 0.016), glow, Basis.IDENTITY, 10, 6)
		g.tube([Vector3(sx * 0.33, 0.2, 0.06), Vector3(sx * 0.35, 0.11, 0.1), Vector3(sx * 0.35, 0.06, 0.15)], [0.11, 0.095, 0.085], [navy, navy, navy_d], 14)
		g.blob(Vector3(sx * 0.35, 0.045, 0.22), Vector3(0.1, 0.045, 0.16), pearl, Basis.IDENTITY, 14, 8)
		_claws(g, Vector3(sx * 0.35, 0.04, 0.35), Vector3(0, -0.04, 1), 3, 0.065, 0.03, 0.14, bone)
	_part("Body", g, Vector3.ZERO)
	# shoulder pearls: a ribbed pearl-white housing round a glowing rose orb
	for sx in [-1.0, 1.0]:
		var pr := Geo.new()
		pr.blob(Vector3.ZERO, Vector3(0.19, 0.19, 0.17), pearl, Basis.IDENTITY, 22, 16)
		pr.blob(Vector3(0, 0, 0.085), Vector3(0.12, 0.12, 0.1), rose, Basis.IDENTITY, 18, 12)
		pr.blob(Vector3(0, 0, 0.14), Vector3(0.065, 0.065, 0.05), glow, Basis.IDENTITY, 14, 10)
		for k in 8:
			var a := TAU * (float(k) + 0.5) / 8.0
			pr.tube([Vector3(sin(a) * 0.125, cos(a) * 0.125, 0.125), Vector3(sin(a) * 0.19, cos(a) * 0.19, 0.03)], [0.016, 0.016], [rose.darkened(0.15)], 6)
		var pp := _part("PearlL" if sx < 0.0 else "PearlR", pr, Vector3(sx * 0.37, 1.06, 0.06))
		pp.rotation = Vector3(-0.15, sx * 0.45, 0.0)
	# arms
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		var raised: bool = sx > 0.0
		var elbow := Vector3(sx * 0.16, -0.18, 0.04)
		var wrist := Vector3(sx * 0.22, -0.3 if raised else -0.4, 0.24)
		ar.tube([Vector3(0, 0, 0), elbow, wrist], [0.1, 0.11, 0.13], [navy, navy, navy], 14)
		var fdir := (wrist - elbow).normalized()
		var fc := wrist + fdir * 0.1
		var fb := Basis.looking_at(fdir, Vector3.UP)
		ar.blob(fc, Vector3(0.16, 0.14, 0.2), navy, fb, 20, 14)
		_ring(ar, fc + fb.y * 0.142, fb.x * 0.085, fb.z * 0.11, 0.011, red, 18)
		_ring(ar, fc + fb.y * 0.15, fb.x * 0.035, fb.z * 0.05, 0.011, red, 12)
		ar.blob(fc + fb.y * 0.14, Vector3(0.03, 0.02, 0.04), glow, fb, 8, 6)
		for k in 3:
			var o := (float(k) - 1.0) * 0.1
			var base := fc + fb.x * o - fb.z * 0.15 - fb.y * 0.03
			ar.tube([base, base - fb.z * 0.11 + fb.x * o * 0.2, base - fb.z * 0.22 + fb.x * o * 0.4 - fb.y * 0.06], [0.05, 0.04, 0.0], [bone], 9)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.42, 0.98, 0.08))
		_wobble(arm, Vector3(0.05, 0.0, 0.03), 1.3, sx)
	# wings: frost sails, pale veins
	for sx in [-1.0, 1.0]:
		var w := Geo.new()
		var xf := _sheet(Vector3.ZERO, Vector3(sx, 0.15, -0.5), Vector3(0, 1, -0.2))
		_bat_wing(w, Transform3D(Basis(xf.basis.x * sx, xf.basis.y, xf.basis.x.cross(xf.basis.y) * sx), Vector3.ZERO), sx, 0.85, Color(0.8, 0.86, 1.0), ice, pearl_d, bone)
		var wing := _part("WingL" if sx < 0.0 else "WingR", w, Vector3(sx * 0.16, 1.04, -0.16))
		_wobble(wing, Vector3(0.0, 0.1, 0.07), 1.2, 0.0 if sx > 0.0 else PI)
	# tail
	var tl := Geo.new()
	var tpts := [Vector3(0, 0, 0), Vector3(0.0, -0.06, -0.22), Vector3(0.1, -0.1, -0.42), Vector3(0.3, -0.08, -0.54), Vector3(0.5, 0.02, -0.56), Vector3(0.62, 0.16, -0.5)]
	tl.tube(tpts, [0.19, 0.155, 0.125, 0.095, 0.075, 0.06], [navy, navy, navy, navy_d, navy_d, navy_d], 14)
	var fin_at: Vector3 = tpts[5]
	for f in 4:
		var a := 0.3 + 0.42 * float(f)
		tl.tube([fin_at, fin_at + Vector3(cos(a) * 0.14, sin(a) * 0.14, 0.0), fin_at + Vector3(cos(a) * 0.36, sin(a) * 0.36, 0.02)], [0.055, 0.045, 0.0], [navy, navy, navy_d], 9)
	tl.blob(fin_at, Vector3(0.08, 0.08, 0.06), navy, Basis.IDENTITY, 12, 8)
	var tail := _part("Tail", tl, Vector3(0, 0.5, -0.2))
	_wobble(tail, Vector3(0.0, 0.16, 0.04), 1.1)
	# neck: thick, curving forward out of the shoulders, navy with a pearl throat
	var nk := Geo.new()
	nk.tube([Vector3(0, 1.02, 0.06), Vector3(0, 1.2, 0.14), Vector3(0, 1.36, 0.24), Vector3(0, 1.44, 0.3)], [0.17, 0.135, 0.11, 0.1], [navy], 16)
	nk.tube([Vector3(0, 1.0, 0.16), Vector3(0, 1.18, 0.23), Vector3(0, 1.34, 0.32)], [0.08, 0.07, 0.05], [pearl], 10)
	_part("Neck", nk, Vector3.ZERO)
	# head
	var h := Geo.new()
	var hc := Vector3(0, 0.02, 0.0)
	var hr := Vector3(0.17, 0.15, 0.2)
	h.blob(hc, hr, pearl, Basis.IDENTITY, 26, 18)
	h.tube([Vector3(0, 0.0, 0.1), Vector3(0, -0.03, 0.24), Vector3(0, -0.05, 0.32)], [0.125, 0.09, 0.05], [pearl, pearl, pearl_d], 14) # beak-like snout
	h.blob(Vector3(0, -0.085, 0.14), Vector3(0.1, 0.04, 0.14), navy, Basis.IDENTITY, 14, 8) # navy jaw
	h.tube([Vector3(0, 0.1, 0.02), Vector3(0, 0.17, -0.14), Vector3(0, 0.15, -0.34), Vector3(0, 0.08, -0.5)], [0.13, 0.11, 0.075, 0.0], [pearl, pearl, pearl_d, pearl_d], 14) # swept crest
	for sx in [-1.0, 1.0]:
		_line_on_blob(h, hc, hr, [Vector2(sx * 0.15, -0.02), Vector2(sx * 0.11, -0.07), Vector2(sx * 0.05, -0.1)], 0.012, red, 0.002)
		h.tube([Vector3(sx * 0.14, 0.04, -0.06), Vector3(sx * 0.22, 0.08, -0.22)], [0.05, 0.0], [pearl_d], 8) # cheek blade
	_tongue(h, [Vector3(0.0, -0.08, 0.22), Vector3(0.01, -0.095, 0.29), Vector3(0.02, -0.13, 0.32), Vector3(0.02, -0.2, 0.31)], 0.03)
	var head := _part("Head", h, Vector3(0, 1.5, 0.36))
	head.rotation.x = 0.2
	head.scale = Vector3.ONE * 1.15
	_wobble(head, Vector3(0.04, 0.1, 0.03), 1.0)
	var ey := Geo.new()
	_derp_eye(ey, _on_blob(hc, hr, -0.095, 0.03, -0.02), Vector3(0.052, 0.048, 0.03), Vector2(-0.6, 0.5), 0.34, Color(1.0, 0.78, 0.2))
	_derp_eye(ey, _on_blob(hc, hr, 0.095, 0.026, -0.02), Vector3(0.046, 0.044, 0.028), Vector2(0.6, -0.6), 0.34, Color(1.0, 0.78, 0.2))
	_eyes_part(ey, Vector3(0, 0.03, 0), head)
	var sp := Geo.new()
	for s in [Vector3(-0.75, 0.9, 0.0), Vector3(0.85, 1.2, 0.0), Vector3(-0.5, 0.35, 0.5), Vector3(0.62, 0.5, 0.45), Vector3(0.95, 0.8, -0.2)]:
		sp.tube([s, s + Vector3(0, 0.07, 0)], [0.026, 0.0], [Color(0.8, 0.95, 1.0, 0.3)], 7)
	_part("Sac", sp, Vector3.ZERO)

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
	var blc := Vector3(0, 0.36, 0.28)
	var blr := Vector3(0.42, 0.34, 0.26)
	for k in 3: # belly creases: soft wavy folds
		var y := -0.12 + 0.11 * float(k)
		var pts: Array = []
		for j in 7:
			var x := -0.2 + 0.066 * float(j) + 0.04 * float(k % 2)
			pts.append(Vector2(x, y + 0.018 * sin(float(j) * 1.7 + float(k))))
		_line_on_blob(g, blc, blr, pts, 0.007, jel_d, -0.001)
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
		ar.tube([Vector3(-sx * 0.06, 0.04, 0), Vector3(sx * 0.1, -0.12, 0.03), Vector3(sx * 0.17, -0.3, 0.1)], [0.17, 0.16, 0.12], [jel, jel, jel], 16)
		ar.blob(Vector3(sx * 0.18, -0.33, 0.11), Vector3(0.11, 0.1, 0.1), jel, Basis.IDENTITY, 12, 8)
		for k in 3:
			var o := (float(k) - 1.0) * 0.045
			ar.tube([Vector3(sx * 0.2 + o * sx, -0.4, 0.15), Vector3(sx * 0.22 + o * sx * 1.3, -0.46, 0.18)], [0.02, 0.0], [bone], 6)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.5, 0.7, 0.08))
		_wobble(arm, Vector3(0.04, 0.0, 0.05), 1.3, sx)
	# head: a darker jelly hood round a pale face that dips to a point on the brow, two stubby points on top, a flat grin
	var h := Geo.new()
	var hc := Vector3.ZERO
	var hr := Vector3(0.4, 0.34, 0.33)
	h.blob(hc, hr, jel, Basis.IDENTITY, 30, 20)
	var fc := Vector3(0, -0.04, 0.1)
	var frd := Vector3(0.31, 0.27, 0.26)
	h.blob(fc, frd, jel_l, Basis.IDENTITY, 28, 18)
	h.tube([Vector3(0, 0.3, 0.2), Vector3(0, 0.22, 0.3), Vector3(0, 0.13, 0.355)], [0.09, 0.06, 0.0], [jel], 10) # the point of the hood
	for sx in [-1.0, 1.0]:
		h.tube([Vector3(sx * 0.2, 0.22, 0.0), Vector3(sx * 0.27, 0.36, -0.01), Vector3(sx * 0.29, 0.44, -0.02)], [0.13, 0.09, 0.0], [jel, jel, jel_d], 12)
	_line_on_blob(h, fc, frd, [Vector2(-0.17, -0.07), Vector2(-0.09, -0.1), Vector2(0, -0.11), Vector2(0.09, -0.1), Vector2(0.17, -0.07)], 0.007, ink, -0.001)
	h.blob(Vector3(-0.16, 0.2, 0.2), Vector3(0.09, 0.04, 0.04), gleam, Basis(Vector3.BACK, 0.45), 10, 8)
	_tongue(h, [_on_blob(fc, frd, 0.08, -0.105, -0.02), _on_blob(fc, frd, 0.09, -0.12, 0.012), _on_blob(fc, frd, 0.095, -0.13, 0.02) + Vector3(0, -0.06, 0), _on_blob(fc, frd, 0.095, -0.13, 0.012) + Vector3(0, -0.11, 0)], 0.042)
	var head := _part("Head", h, Vector3(0, 1.06, 0.1))
	_wobble(head, Vector3(0.03, 0.06, 0.03), 1.0)
	var ey := Geo.new()
	_derp_eye(ey, _on_blob(fc, frd, -0.13, 0.07, -0.02), Vector3(0.05, 0.055, 0.03), Vector2(-0.5, 0.6), 0.5)
	_derp_eye(ey, _on_blob(fc, frd, 0.13, 0.065, -0.02), Vector3(0.05, 0.055, 0.03), Vector2(0.6, -0.6), 0.5)
	_eyes_part(ey, Vector3(0, 0.05, 0), head)

# Fire: a barrel-chested alley-cat brawler in a wide fighting stance: charcoal-violet fur with dark slash stripes, a
# spiked mane over the shoulders, a studded belt wreathed in violet fire, banded wrists and ankles, both clawed hands
# raised in flame, a roaring mouth full of fangs and a bristling tail that burns at the tip.
func _build_sootfist() -> void:
	var fur := Color(0.3, 0.25, 0.37)
	var fur_l := Color(0.45, 0.38, 0.52)
	var fur_d := Color(0.16, 0.13, 0.21)
	var flame := Color(0.72, 0.5, 1.0, 0.25)
	var flame_r := Color(0.95, 0.4, 0.55, 0.25)
	var band := Color(0.82, 0.24, 0.32)
	var bone := Color(0.96, 0.94, 0.9)
	var steel := Color(0.17, 0.16, 0.21)
	var g := Geo.new()
	# torso: a wide chest over a narrower waist
	var cc := Vector3(0, 1.0, 0.03)
	var cr := Vector3(0.4, 0.3, 0.27)
	g.blob(cc, cr, fur, Basis.IDENTITY, 30, 20)
	g.tube([Vector3(0, 0.56, 0.0), Vector3(0, 0.74, 0.02), Vector3(0, 0.9, 0.03)], [0.27, 0.26, 0.3], [fur], 20)
	for sx in [-1.0, 1.0]:
		g.blob(cc + Vector3(sx * 0.15, 0.03, 0.13), Vector3(0.18, 0.13, 0.13), fur_l, Basis.IDENTITY, 18, 12) # pecs
		for k in 3: # abs
			g.blob(Vector3(sx * 0.07, 0.64 + 0.085 * k, 0.215 + 0.008 * k), Vector3(0.065, 0.04, 0.045), fur_l, Basis.IDENTITY, 10, 8)
		for k in 2: # flank slashes
			g.tube([Vector3(sx * 0.37, 1.02 - 0.12 * k, 0.12), Vector3(sx * 0.3, 0.95 - 0.12 * k, 0.21), Vector3(sx * 0.2, 0.9 - 0.12 * k, 0.25)], [0.0, 0.022, 0.0], [fur_d], 6)
	for k in 5: # chest tuft
		var a := -0.5 + 0.25 * float(k)
		g.tube([Vector3(sin(a) * 0.05, 1.03, 0.29), Vector3(sin(a) * 0.09, 0.93, 0.33)], [0.03, 0.0], [fur_l], 6)
	# hips and legs: thighs splayed wide, banded ankles, clawed feet
	g.blob(Vector3(0, 0.5, 0.0), Vector3(0.3, 0.17, 0.22), fur, Basis.IDENTITY, 20, 12)
	for sx in [-1.0, 1.0]:
		g.tube([Vector3(sx * 0.17, 0.48, 0.02), Vector3(sx * 0.36, 0.3, 0.08), Vector3(sx * 0.42, 0.13, 0.04), Vector3(sx * 0.43, 0.07, 0.06)], [0.17, 0.15, 0.1, 0.09], [fur, fur, fur, fur_d], 16)
		g.tube([Vector3(sx * 0.415, 0.17, 0.045), Vector3(sx * 0.425, 0.11, 0.045)], [0.105, 0.1], [band], 14)
		g.blob(Vector3(sx * 0.44, 0.05, 0.15), Vector3(0.1, 0.05, 0.16), fur_d, Basis.IDENTITY, 14, 8)
		_claws(g, Vector3(sx * 0.44, 0.04, 0.28), Vector3(0, -0.04, 1), 3, 0.06, 0.022, 0.09, Color(0.8, 0.72, 0.88))
		g.tube([Vector3(sx * 0.2, 0.42, 0.17), Vector3(sx * 0.3, 0.36, 0.21), Vector3(sx * 0.4, 0.34, 0.16)], [0.0, 0.02, 0.0], [fur_d], 6) # thigh slash
	# belt: a dark strap with steel studs, fire licking up from it
	var belt: Array = []
	var br: Array = []
	for k in 25:
		var a := TAU * float(k) / 24.0
		belt.append(Vector3(sin(a) * 0.29, 0.57, cos(a) * 0.235))
		br.append(0.045)
	g.tube(belt, br, [fur_d], 8)
	for k in 9:
		var a := -1.6 + 0.4 * float(k)
		var p := Vector3(sin(a) * 0.3, 0.57, cos(a) * 0.245)
		var out := Vector3(sin(a), 0, cos(a))
		if k % 2 == 0:
			g.tube([p, p + out * 0.085], [0.036, 0.0], [steel], 8)
		_flame(g, p + out * 0.03 + Vector3(0, 0.02, 0), Vector3(out.x * 0.5, 1.0, out.z * 0.5), 0.17 + 0.04 * float(k % 3), 0.045, flame if k % 2 == 1 else flame_r, 0.3 if k % 2 == 0 else -0.3)
	_part("Body", g, Vector3.ZERO)
	# arms: both raised, elbows out, hands open with long claws, fire round each hand
	for sx in [-1.0, 1.0]:
		var ar := Geo.new()
		var elbow := Vector3(sx * 0.3, -0.12, 0.06)
		var wrist := Vector3(sx * 0.42, 0.12 if sx > 0.0 else 0.0, 0.2)
		ar.blob(Vector3(sx * 0.03, 0.0, 0.0), Vector3(0.2, 0.19, 0.19), fur, Basis.IDENTITY, 18, 14) # shoulder
		ar.tube([Vector3(sx * 0.04, -0.02, 0.0), elbow, wrist], [0.15, 0.135, 0.11], [fur, fur, fur], 16)
		ar.tube([elbow.lerp(wrist, 0.62), elbow.lerp(wrist, 0.86)], [0.125, 0.12], [band], 14)
		var hand := wrist + Vector3(sx * 0.04, 0.1, 0.05)
		ar.blob(hand, Vector3(0.11, 0.11, 0.08), fur_d, Basis.IDENTITY, 16, 12)
		for k in 4:
			var a := (float(k) - 1.5) * 0.42
			var d := Vector3(sin(a), cos(a), 0.25).normalized()
			ar.tube([hand + d * 0.07, hand + d * 0.17 + Vector3(0, 0, 0.04), hand + d * 0.24 + Vector3(0, -0.01, 0.11)], [0.03, 0.025, 0.0], [fur_d, fur_d, bone], 8)
		ar.tube([hand + Vector3(-sx * 0.08, -0.03, 0.03), hand + Vector3(-sx * 0.16, 0.02, 0.1)], [0.03, 0.0], [fur_d, bone], 8) # thumb
		_flame(ar, hand + Vector3(sx * 0.06, 0.0, -0.06), Vector3(sx * 0.3, 1.0, 0.0), 0.42, 0.085, flame, sx * 0.35)
		_flame(ar, hand + Vector3(-sx * 0.05, 0.02, -0.07), Vector3(-sx * 0.2, 1.0, 0.0), 0.32, 0.065, flame_r, -sx * 0.4)
		_flame(ar, hand + Vector3(sx * 0.1, -0.1, -0.04), Vector3(sx * 0.8, 0.6, 0.0), 0.26, 0.06, flame, sx * 0.4)
		var arm := _part("ArmL" if sx < 0.0 else "ArmR", ar, Vector3(sx * 0.44, 1.07, 0.04))
		_wobble(arm, Vector3(0.06, 0.0, 0.04), 1.6, sx)
	# mane: big dark fur spikes fanning off the shoulders and the back of the neck
	var mn := Geo.new()
	for sx in [-1.0, 1.0]:
		for k in 4:
			var a := 0.3 + 0.38 * float(k)
			mn.tube([Vector3(sx * 0.3, 1.16, -0.06), Vector3(sx * (0.3 + sin(a) * 0.34), 1.16 + cos(a) * 0.34, -0.14)], [0.085, 0.0], [fur_d], 8)
	for k in 5:
		mn.tube([Vector3((float(k) - 2.0) * 0.11, 1.2, -0.16), Vector3((float(k) - 2.0) * 0.15, 1.36, -0.34)], [0.08, 0.0], [fur_d], 8)
	_part("Mane", mn, Vector3.ZERO)
	# tail
	var tl := Geo.new()
	var tpts := [Vector3(0, 0, 0), Vector3(0.12, -0.02, -0.18), Vector3(0.3, 0.04, -0.3), Vector3(0.48, 0.16, -0.32)]
	tl.tube(tpts, [0.08, 0.085, 0.095, 0.09], [fur, fur, fur, fur_d], 12)
	for k in 7:
		var u := 0.2 + 0.12 * float(k)
		var seg := mini(int(u * 3.0), 2)
		var b: Vector3 = (tpts[seg] as Vector3).lerp(tpts[seg + 1], u * 3.0 - float(seg))
		var sgn := 1.0 if k % 2 == 0 else -1.0
		tl.tube([b + Vector3(0, 0.05 * sgn, 0), b + Vector3(0.07, 0.17 * sgn + 0.03, -0.04)], [0.055, 0.0], [fur_d], 7)
	_flame(tl, tpts[3], Vector3(0.3, 1.0, 0.0), 0.46, 0.1, flame, 0.4)
	_flame(tl, (tpts[3] as Vector3) + Vector3(0.0, 0.0, 0.03), Vector3(-0.2, 1.0, 0.0), 0.3, 0.07, flame_r, -0.4)
	var tail := _part("Tail", tl, Vector3(0.05, 0.52, -0.2))
	_wobble(tail, Vector3(0.0, 0.15, 0.05), 1.3)
	# head
	var h := Geo.new()
	var hc := Vector3.ZERO
	var hr := Vector3(0.27, 0.23, 0.24)
	h.blob(hc, hr, fur, Basis.IDENTITY, 26, 18)
	var mc := Vector3(0, -0.07, 0.13)
	var mr := Vector3(0.17, 0.11, 0.15)
	h.blob(mc, mr, fur_l, Basis.IDENTITY, 20, 14) # muzzle
	h.blob(Vector3(0, -0.13, 0.17), Vector3(0.115, 0.07, 0.1), Color(0.42, 0.07, 0.16), Basis.IDENTITY, 16, 10) # open mouth
	h.blob(Vector3(0, -0.19, 0.13), Vector3(0.12, 0.04, 0.12), fur_l, Basis.IDENTITY, 14, 8) # lower jaw
	for sx in [-1.0, 1.0]:
		h.tube([Vector3(sx * 0.07, -0.085, 0.26), Vector3(sx * 0.072, -0.15, 0.255)], [0.022, 0.0], [bone], 7) # upper fangs
		h.tube([Vector3(sx * 0.03, -0.09, 0.275), Vector3(sx * 0.03, -0.12, 0.272)], [0.014, 0.0], [bone], 6)
		h.tube([Vector3(sx * 0.075, -0.19, 0.21), Vector3(sx * 0.075, -0.135, 0.22)], [0.018, 0.0], [bone], 6) # lower fangs
		# ear: a tall triangle with a pink inside
		h.tube([Vector3(sx * 0.17, 0.14, -0.02), Vector3(sx * 0.24, 0.3, -0.04), Vector3(sx * 0.27, 0.42, -0.05)], [0.11, 0.075, 0.0], [fur, fur, fur_d], 10)
		h.tube([Vector3(sx * 0.18, 0.17, 0.045), Vector3(sx * 0.235, 0.29, 0.02), Vector3(sx * 0.26, 0.37, 0.0)], [0.05, 0.035, 0.0], [Color(0.75, 0.42, 0.52)], 8)
		for k in 3: # whiskers
			h.tube([_on_blob(mc, mr, sx * 0.11, 0.03 - 0.025 * k, -0.004), _on_blob(mc, mr, sx * 0.11, 0.03 - 0.025 * k, 0.0) + Vector3(sx * 0.2, 0.03 - 0.04 * k, -0.04)], [0.006, 0.0], [bone], 4)
		for k in 3: # cheek ruff
			h.tube([Vector3(sx * 0.2, -0.02 - 0.06 * k, 0.0), Vector3(sx * (0.36 - 0.03 * k), -0.03 - 0.12 * k, -0.06)], [0.06, 0.0], [fur_d], 7)
		h.tube([Vector3(sx * 0.03, 0.115, 0.2), Vector3(sx * 0.11, 0.135, 0.17), Vector3(sx * 0.19, 0.1, 0.1)], [0.012, 0.028, 0.012], [fur_d], 6) # heavy brow
	for k in 5: # crown tufts
		h.tube([Vector3((float(k) - 2.0) * 0.05, 0.19, -0.02), Vector3((float(k) - 2.0) * 0.07, 0.33 - 0.03 * absf(float(k) - 2.0), -0.08)], [0.045, 0.0], [fur_d], 7)
	h.blob(_on_blob(mc, mr, 0.0, 0.045, 0.004), Vector3(0.032, 0.022, 0.016), Color(0.82, 0.48, 0.58), Basis.IDENTITY, 8, 6) # nose
	_tongue(h, [Vector3(0.0, -0.16, 0.19), Vector3(0.02, -0.18, 0.25), Vector3(0.035, -0.23, 0.265), Vector3(0.035, -0.29, 0.255)], 0.045)
	var head := _part("Head", h, Vector3(0, 1.36, 0.1))
	_wobble(head, Vector3(0.04, 0.1, 0.03), 1.0)
	var ey := Geo.new()
	_derp_eye(ey, _on_blob(hc, hr, -0.105, 0.055, -0.022), Vector3(0.062, 0.05, 0.034), Vector2(-0.6, 0.5), 0.34, Color(0.95, 0.3, 0.3))
	_derp_eye(ey, _on_blob(hc, hr, 0.105, 0.05, -0.022), Vector3(0.056, 0.046, 0.032), Vector2(0.6, -0.6), 0.34, Color(0.95, 0.3, 0.3))
	_eyes_part(ey, Vector3(0, 0.055, 0), head)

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
	var plc := Vector3(0, 0.52, 0.17)
	var plr := Vector3(0.22, 0.27, 0.12)
	var seam := pink.darkened(0.1)
	for k in 3:
		var y := -0.13 + 0.12 * float(k)
		var half := 0.19 * sqrt(1.0 - (y / 0.27) * (y / 0.27))
		var sp: Array = []
		for j in 7:
			var x := lerpf(-half, half, float(j) / 6.0)
			sp.append(Vector2(x, y + 0.015 * (1.0 - (x / half) * (x / half))))
		_line_on_blob(g, plc, plr, sp, 0.005, seam, -0.001)
	_line_on_blob(g, plc, plr, [Vector2(0, -0.22), Vector2(0, -0.1), Vector2(0, 0.02), Vector2(0, 0.14), Vector2(0, 0.22)], 0.005, seam, -0.001)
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
	a1.tube([Vector3(0.05, 0.02, 0), Vector3(-0.1, -0.05, 0.05), Vector3(-0.21, -0.04, 0.11)], [0.11, 0.1, 0.08], [pink, pink, blue], 12)
	a1.blob(Vector3(-0.24, -0.04, 0.13), Vector3(0.075, 0.06, 0.075), blue.lerp(pink, 0.4), Basis(Vector3.UP, 0.4), 12, 8)
	var arm_l := _part("ArmL", a1, Vector3(-0.25, 0.7, 0.05))
	_wobble(arm_l, Vector3(0.0, 0.0, 0.14), 1.5, 0.0)
	var a2 := Geo.new()
	a2.tube([Vector3(-0.05, 0.02, 0), Vector3(0.08, -0.1, 0.08), Vector3(0.06, -0.19, 0.17)], [0.11, 0.1, 0.08], [pink, pink, blue], 12)
	a2.blob(Vector3(0.055, -0.21, 0.19), Vector3(0.075, 0.06, 0.07), blue.lerp(pink, 0.4), Basis.IDENTITY, 12, 8)
	var arm_r := _part("ArmR", a2, Vector3(0.27, 0.68, 0.04))
	_wobble(arm_r, Vector3(0.1, 0.0, 0.0), 1.3, 1.0)
	# head: one smooth dome, flat wide smile, tiny nostrils
	var h := Geo.new()
	h.blob(Vector3(0, 0.0, 0.0), Vector3(0.33, 0.3, 0.32), pink, Basis.IDENTITY, 30, 20)
	h.blob(Vector3(0, -0.075, 0.12), Vector3(0.28, 0.2, 0.24), pink.lerp(pink_l, 0.35), Basis.IDENTITY, 24, 14)
	var fc := Vector3(0, -0.075, 0.12)
	var frd := Vector3(0.28, 0.2, 0.24)
	_line_on_blob(h, fc, frd, [Vector2(-0.2, -0.015), Vector2(-0.13, -0.05), Vector2(-0.05, -0.062), Vector2(0, -0.05), Vector2(0.05, -0.062), Vector2(0.13, -0.05), Vector2(0.2, -0.015)], 0.007, ink, -0.001)
	for sx in [-1.0, 1.0]:
		h.blob(_on_blob(fc, frd, sx * 0.02, 0.03, 0.0), Vector3(0.007, 0.007, 0.004), ink, Basis.IDENTITY, 6, 4)
	h.blob(Vector3(-0.12, 0.17, 0.15), Vector3(0.1, 0.045, 0.05), Color(1, 1, 1, 0.3), Basis(Vector3.BACK, 0.5), 10, 8)
	h.blob(Vector3(0.22, 0.12, 0.1), Vector3(0.03, 0.12, 0.05), wet, Basis.IDENTITY, 8, 8) # a drip down the temple
	_tongue(h, [_on_blob(fc, frd, 0.1, -0.055, -0.02), _on_blob(fc, frd, 0.11, -0.07, 0.012), _on_blob(fc, frd, 0.115, -0.08, 0.02) + Vector3(0, -0.05, 0), _on_blob(fc, frd, 0.115, -0.08, 0.012) + Vector3(0, -0.095, 0)], 0.032)
	var head := _part("Head", h, Vector3(0, 0.99, 0.06))
	_wobble(head, Vector3(0.03, 0.08, 0.02), 1.0)
	var ey := Geo.new()
	_derp_eye(ey, _on_blob(fc, frd, -0.12, 0.1, -0.018) - Vector3(0, 0.055, 0), Vector3(0.042, 0.046, 0.026), Vector2(0.7, 0.6), 0.5)
	_derp_eye(ey, _on_blob(fc, frd, 0.12, 0.095, -0.018) - Vector3(0, 0.055, 0), Vector3(0.042, 0.046, 0.026), Vector2(-0.4, -0.7), 0.5)
	_eyes_part(ey, Vector3(0, 0.055, 0), head)
	# puddle round the feet
	var pd := Geo.new()
	pd.blob(Vector3(0, 0.0, 0.1), Vector3(0.62, 0.012, 0.42), Color(0.72, 0.9, 1.0, 0.45), Basis.IDENTITY, 24, 4)
	for s in [Vector3(0.45, 0.02, 0.3), Vector3(-0.5, 0.03, 0.05), Vector3(0.0, 0.02, 0.5)]:
		pd.blob(s, Vector3(0.04, 0.03, 0.04), Color(0.72, 0.9, 1.0, 0.45), Basis.IDENTITY, 8, 6)
	_part("Puddle", pd, Vector3.ZERO)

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
		ar.tube([Vector3(-sx * 0.04, 0.02, 0), Vector3(sx * 0.08, -0.13, 0.16), Vector3(-sx * 0.1, -0.06, 0.33), Vector3(-sx * 0.21, 0.03, 0.39)], [0.115, 0.1, 0.085, 0.075], [fur], 14)
		ar.blob(Vector3(-sx * 0.235, 0.045, 0.4), Vector3(0.075, 0.07, 0.07), fur, Basis.IDENTITY, 14, 10)
		for k in 3:
			var o := (float(k) - 1.0) * 0.04
			ar.tube([Vector3(-sx * 0.25 + o * 0.3, 0.06 + o, 0.455), Vector3(-sx * 0.26 + o * 0.4, 0.07 + o * 1.2, 0.49)], [0.016, 0.0], [bone], 6)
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
	var fruit := _part("Fruit", fr, Vector3(0, 0.67, 0.5))
	fruit.scale = Vector3.ONE * 0.95
	# head: wide and low, cream face mask framed by a fur hood, berry cheeks, long ears
	var h := Geo.new()
	h.blob(Vector3.ZERO, Vector3(0.33, 0.265, 0.285), fur, Basis.IDENTITY, 28, 18)
	h.blob(Vector3(0, -0.02, 0.095), Vector3(0.255, 0.215, 0.2), cream, Basis.IDENTITY, 28, 16)
	var fc := Vector3(0, -0.02, 0.095)
	var frd := Vector3(0.255, 0.215, 0.2)
	h.tube([Vector3(0, 0.24, 0.13), Vector3(0, 0.185, 0.22), Vector3(0, 0.115, 0.275)], [0.085, 0.055, 0.0], [fur], 10) # fur point on the brow
	for sx in [-1.0, 1.0]:
		h.blob(_on_blob(fc, frd, sx * 0.185, -0.04, -0.012), Vector3(0.055, 0.055, 0.025), berry, Basis.IDENTITY, 16, 10)
		h.tube([Vector3(sx * 0.31, 0.02, 0.0), Vector3(sx * 0.35, 0.0, 0.05)], [0.04, 0.0], [fur_d], 7) # cheek fluff
	h.blob(_on_blob(fc, frd, 0.0, 0.0, 0.004), Vector3(0.018, 0.012, 0.008), brown.darkened(0.3), Basis.IDENTITY, 8, 6) # nose
	# a small "w" mouth with two fangs and the tip of a tongue
	_line_on_blob(h, fc, frd, [Vector2(-0.075, -0.05), Vector2(-0.04, -0.07), Vector2(0, -0.05), Vector2(0.04, -0.07), Vector2(0.075, -0.05)], 0.006, brown, -0.001)
	for sx in [-1.0, 1.0]:
		var fb := _on_blob(fc, frd, sx * 0.04, -0.072, 0.0)
		h.tube([fb, fb + Vector3(0, -0.032, 0.004)], [0.011, 0.0], [bone], 6)
	_tongue(h, [_on_blob(fc, frd, 0.0, -0.055, -0.015), _on_blob(fc, frd, 0.0, -0.065, 0.008), _on_blob(fc, frd, 0.0, -0.085, 0.012), _on_blob(fc, frd, 0.0, -0.105, 0.01)], 0.016)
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
	_derp_eye(ey, _on_blob(fc, frd, -0.12, 0.085, -0.02) - Vector3(0, 0.05, 0), Vector3(0.05, 0.054, 0.03), Vector2(-0.6, 0.6), 0.34)
	_derp_eye(ey, _on_blob(fc, frd, 0.12, 0.075, -0.02) - Vector3(0, 0.05, 0), Vector3(0.042, 0.045, 0.028), Vector2(0.7, -0.5), 0.34)
	_eyes_part(ey, Vector3(0, 0.05, 0), head)
	# tail: a broad, notched, striped plume standing up behind the haunch
	var tl := Geo.new()
	var tail_pts := [Vector3(0, 0, 0), Vector3(0.06, 0.05, -0.1), Vector3(0.14, 0.13, -0.16)]
	tl.tube(tail_pts, [0.09, 0.075, 0.06], [brown, brown, fur_d], 10)
	var plume := [Vector2(0.0, 0.0), Vector2(0.2, 0.06), Vector2(0.28, 0.2), Vector2(0.2, 0.22), Vector2(0.3, 0.38), Vector2(0.18, 0.4), Vector2(0.24, 0.58), Vector2(0.06, 0.46), Vector2(-0.05, 0.3), Vector2(-0.04, 0.12)]
	tl.fin(_outline(plume), _sheet(Vector3(0.14, 0.13, -0.16), Vector3(0.9, 0.0, -0.35), Vector3(0.0, 1.0, 0.0)), 0.07, fur, fur_d)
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

# Poison: a prowling soot-black wolf-cat: a big round head with a short muzzle and a long white grin, two tall ears
# banded in gold, a ragged ridge of fur down the back, open gold crescents glowing on brow, shoulder, haunch and
# foreleg, violet wisps burning off the runes, and a huge ragged tail.
func _build_wispaw() -> void:
	var coat := Color(0.1, 0.08, 0.15)
	var coat_l := Color(0.18, 0.14, 0.25)
	var gold := Color(1.0, 0.8, 0.25)
	var wisp := Color(0.66, 0.42, 1.0, 0.22)
	var red := Color(0.95, 0.15, 0.17)
	var bone := Color(0.97, 0.96, 0.92)
	var claw := Color(0.72, 0.64, 0.82)
	var g := Geo.new()
	# body: deep chest, tucked waist, round haunch
	var sp := [Vector3(0, 0.44, -0.46), Vector3(0, 0.47, -0.4), Vector3(0, 0.52, -0.26), Vector3(0, 0.52, -0.08), Vector3(0, 0.53, 0.1), Vector3(0, 0.55, 0.26), Vector3(0, 0.58, 0.36), Vector3(0, 0.6, 0.42)]
	var sw := [0.0, 0.13, 0.2, 0.185, 0.2, 0.22, 0.17, 0.1]
	var sd := [0.0, 0.13, 0.2, 0.18, 0.2, 0.22, 0.18, 0.1]
	g.loft(sp, sw, sd, coat, coat_l, 0.6, 28)
	for k in 9: # ridge of fur blades, tallest over the shoulders
		var z := -0.36 + 0.09 * float(k)
		var hgt := 0.1 + 0.1 * sin(PI * float(k) / 8.0) + (0.04 if k % 2 == 0 else 0.0)
		g.tube([Vector3(0, 0.69, z), Vector3(0, 0.72 + hgt, z - 0.11)], [0.06, 0.0], [coat_l], 8)
	for k in 6: # chest ruff
		var a := -0.75 + 0.3 * float(k)
		g.tube([Vector3(sin(a) * 0.13, 0.5, 0.38), Vector3(sin(a) * 0.19, 0.34 + 0.03 * absf(a), 0.44)], [0.055, 0.0], [coat_l], 7)
	# legs: front-left stepping forward, the rest planted; elbows and hocks bend
	var legs := [[Vector3(-0.15, 0.5, 0.28), 0.14, 1.0], [Vector3(0.15, 0.5, 0.28), -0.02, 1.0], [Vector3(-0.15, 0.5, -0.28), 0.03, -1.0], [Vector3(0.15, 0.5, -0.28), -0.08, -1.0]]
	for l in legs:
		var top: Vector3 = l[0]
		var step: float = l[1]
		var back: bool = float(l[2]) < 0.0
		var sx := signf(top.x)
		var knee := Vector3(top.x * 1.15, 0.27, top.z + step * 0.5 + (-0.08 if back else 0.03))
		var foot := Vector3(top.x * 1.2, 0.05, top.z + step + (0.02 if back else 0.04))
		g.blob(top + Vector3(sx * 0.02, -0.03, 0.0), Vector3(0.105, 0.17, 0.15 if back else 0.12), coat, Basis.IDENTITY, 16, 12)
		g.tube([top + Vector3(0, -0.08, 0), knee, foot], [0.1, 0.07, 0.058], [coat, coat, coat_l], 12)
		g.blob(foot + Vector3(0, -0.005, 0.06), Vector3(0.07, 0.045, 0.1), coat_l, Basis.IDENTITY, 12, 8)
		_claws(g, foot + Vector3(0, -0.015, 0.14), Vector3(0, -0.1, 1), 3, 0.04, 0.014, 0.07, claw)
		g.tube([knee + Vector3(0, 0.02, -0.06), knee + Vector3(0, -0.02, -0.14)], [0.035, 0.0], [coat_l], 6) # feather of fur
	# runes: open crescents on the right shoulder, right haunch and right foreleg; wisps rise from them
	for r in [[Vector3(0.235, 0.55, 0.26), 0.085], [Vector3(0.215, 0.53, -0.26), 0.085], [Vector3(0.195, 0.27, 0.27), 0.05], [Vector3(-0.235, 0.55, 0.26), 0.085], [Vector3(-0.215, 0.53, -0.26), 0.085]]:
		var c: Vector3 = r[0]
		var rad: float = r[1]
		var pts: Array = []
		var rs: Array = []
		for k in 15:
			var a := 0.5 + (TAU - 1.0) * float(k) / 14.0
			pts.append(c + Vector3(signf(c.x) * 0.02, cos(a) * rad, sin(a) * rad))
			rs.append(0.026 * sin(PI * float(k) / 14.0) + 0.008)
		g.tube(pts, rs, [gold], 6)
	_part("Body", g, Vector3.ZERO)
	# head
	var h := Geo.new()
	var hc := Vector3.ZERO
	var hr := Vector3(0.25, 0.21, 0.22)
	h.blob(hc, hr, coat, Basis.IDENTITY, 28, 18)
	var mc := Vector3(0, -0.075, 0.11)
	var mr := Vector3(0.2, 0.13, 0.16)
	h.blob(mc, mr, coat, Basis.IDENTITY, 22, 14) # short muzzle
	# the grin: a dark slot with a row of white teeth
	var grin: Array = []
	for k in 9:
		var x := -0.15 + 0.0375 * float(k)
		grin.append(Vector2(x, 0.0 - 0.035 * (1.0 - (x / 0.15) * (x / 0.15)) + 0.03 * absf(x / 0.15)))
	_line_on_blob(h, mc, mr, grin, 0.032, Color(0.06, 0.04, 0.08), -0.014)
	for k in 7:
		var x := -0.105 + 0.035 * float(k)
		var y := 0.0 - 0.035 * (1.0 - (x / 0.15) * (x / 0.15)) + 0.03 * absf(x / 0.15)
		h.blob(_on_blob(mc, mr, x, y, 0.012), Vector3(0.0165, 0.026, 0.01), bone, Basis.IDENTITY, 8, 6)
	h.blob(_on_blob(mc, mr, 0.0, 0.075, 0.004), Vector3(0.024, 0.016, 0.012), Color(0.05, 0.03, 0.07), Basis.IDENTITY, 8, 6) # nose
	for sx in [-1.0, 1.0]:
		for k in 3: # cheek spikes
			h.tube([Vector3(sx * 0.2, -0.03 - 0.05 * k, 0.02), Vector3(sx * (0.37 - 0.03 * k), -0.03 - 0.11 * k, -0.04)], [0.06, 0.0], [coat_l], 7)
		h.tube([Vector3(sx * 0.025, 0.1, 0.19), Vector3(sx * 0.1, 0.125, 0.165), Vector3(sx * 0.19, 0.11, 0.1)], [0.01, 0.026, 0.012], [coat], 6) # scowling brow
	for k in 3: # crown tufts
		h.tube([Vector3((float(k) - 1.0) * 0.07, 0.18, -0.02), Vector3((float(k) - 1.0) * 0.1, 0.3, -0.1)], [0.05, 0.0], [coat_l], 7)
	var fr: Array = []
	for k in 17: # brow rune: a gold oval ring
		var a := TAU * float(k) / 16.0
		fr.append(Vector2(sin(a) * 0.032, 0.115 + cos(a) * 0.05))
	_line_on_blob(h, hc, hr, fr, 0.011, gold, 0.004)
	_tongue(h, [_on_blob(mc, mr, 0.06, -0.03, -0.01), _on_blob(mc, mr, 0.07, -0.05, 0.02), _on_blob(mc, mr, 0.075, -0.06, 0.03) + Vector3(0, -0.06, 0), _on_blob(mc, mr, 0.075, -0.06, 0.02) + Vector3(0, -0.12, 0)], 0.03)
	var head := _part("Head", h, Vector3(0, 0.72, 0.5))
	head.scale = Vector3.ONE * 1.12
	head.rotation.x = 0.1
	_wobble(head, Vector3(0.04, 0.1, 0.03), 1.0)
	for sx in [-1.0, 1.0]: # ears
		var e := Geo.new()
		var ep := [Vector3(0, -0.02, 0), Vector3(0, 0.08, 0.0), Vector3(0, 0.2, 0.0), Vector3(0, 0.32, 0.0), Vector3(0, 0.42, 0.0), Vector3(0, 0.5, 0.0)]
		var ew := [0.0, 0.1, 0.115, 0.1, 0.065, 0.0]
		var ed := [0.0, 0.04, 0.045, 0.04, 0.028, 0.0]
		e.loft(ep, ew, ed, coat, coat_l, 0.3, 18)
		e.loft([Vector3(0, 0.25, 0.0), Vector3(0, 0.275, 0.0), Vector3(0, 0.33, 0.0), Vector3(0, 0.355, 0.0)], [0.108, 0.112, 0.102, 0.094], [0.045, 0.05, 0.046, 0.042], gold, gold, 0.3, 18)
		var ear := _part("EarL" if sx < 0.0 else "EarR", e, Vector3(sx * 0.13, 0.16, -0.03), head)
		ear.rotation = Vector3(-0.12, 0.0, -sx * (0.2 if sx < 0.0 else 0.75))
		_wobble(ear, Vector3(0.0, 0.0, 0.07), 1.5, sx)
	var ey := Geo.new()
	_derp_eye(ey, _on_blob(hc, hr, -0.105, 0.045, -0.022), Vector3(0.066, 0.052, 0.032), Vector2(-0.6, 0.4), 0.34, red)
	_derp_eye(ey, _on_blob(hc, hr, 0.105, 0.04, -0.022), Vector3(0.06, 0.048, 0.03), Vector2(0.55, -0.5), 0.34, red)
	_eyes_part(ey, Vector3(0, 0.045, 0), head)
	# tail: a thick plume built of overlapping fur blades, flicked up and back
	var tl := Geo.new()
	var spine := [Vector3(0, 0, 0), Vector3(0, 0.14, -0.14), Vector3(0, 0.34, -0.22), Vector3(0, 0.56, -0.24), Vector3(0, 0.76, -0.2)]
	tl.tube(spine, [0.08, 0.12, 0.14, 0.12, 0.0], [coat, coat, coat, coat_l, coat_l], 14)
	for k in 12:
		var u := 0.25 + 0.06 * float(k)
		var seg := mini(int(u * 4.0), 3)
		var b: Vector3 = (spine[seg] as Vector3).lerp(spine[seg + 1], u * 4.0 - float(seg))
		var a := float(k) * 2.4
		var out := Vector3(sin(a), 0.75, cos(a) * 0.6 - 0.5).normalized()
		tl.tube([b + out * 0.04, b + out * (0.34 + 0.07 * float(k % 3))], [0.1, 0.0], [coat if k % 2 == 0 else coat_l], 8)
	var tail := _part("Tail", tl, Vector3(0, 0.5, -0.42))
	_wobble(tail, Vector3(0.1, 0.0, 0.1), 1.3)
	# wisps
	var w := Geo.new()
	for s in [[Vector3(0.26, 0.6, 0.26), 1.0, 0.24], [Vector3(0.25, 0.58, -0.26), -1.0, 0.24], [Vector3(-0.26, 0.6, 0.26), -1.0, 0.24], [Vector3(-0.25, 0.58, -0.26), 1.0, 0.24], [Vector3(0.24, 0.1, 0.36), 1.0, 0.16], [Vector3(-0.22, 0.1, 0.5), -1.0, 0.16], [Vector3(0.0, 1.2, -0.66), 1.0, 0.26], [Vector3(-0.2, 1.42, 0.5), -1.0, 0.18], [Vector3(0.36, 1.25, 0.5), 1.0, 0.18]]:
		_flame(w, s[0], Vector3(0.15 * float(s[1]), 1.0, -0.15), float(s[2]), float(s[2]) * 0.2, wisp, 0.5 * float(s[1]))
	_part("Wisps", w, Vector3.ZERO)

func _process(delta: float) -> void:
	t += delta
	if rig == null or not animate or not is_visible_in_tree(): # hidden (caught / knocked out / gone): nothing to animate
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
