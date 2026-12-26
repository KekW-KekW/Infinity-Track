extends Node3D
## Kaiju Car: one tower of the city, built in code and able to crumble.
## The tower is a stack of four-floor segments. A hit high up shears the top off: it tips over, falls into the street
## and leaves a broken crown of walls, floor slabs and bent steel. A hit at the base brings the whole stack down
## into a rubble mound the player can climb. kaiju_city_builder.gd fills in the variables and adds the node;
## kaiju_boss.gd calls hit() / shake() through the city.

signal crumbled(building: Node3D, total: bool)
## A falling mass reached the street: things there are crushed and the player is hurt if close.
signal slammed(at: Vector3, radius: float, damage: float)

const Tools := preload("res://scripts/kaiju_mesh_tools.gd")
const SEG_H := 14.4
const FLOOR_H := 3.6
const NEON: Array[Color] = [Color(1.0, 0.18, 0.55), Color(0.2, 0.9, 1.0), Color(1.0, 0.5, 0.1), Color(0.3, 1.0, 0.42),
	Color(1.0, 0.14, 0.12), Color(1.0, 0.85, 0.22), Color(0.92, 0.95, 1.0), Color(0.62, 0.35, 1.0)]

# ---------------------------------------------------------------- set by the city before the node enters the tree
## Footprint (x), height, footprint (z) in metres. The node sits at the middle of the footprint, on the street.
var size := Vector3(24.0, 43.2, 20.0)
var tint := Color(0.3, 0.31, 0.33)
## 0 = glass curtain wall, 0.5 = concrete with punched windows, 1 = ribbon windows.
var style: float = 0.5
var seed_value: int = 1
## The top segment steps back from the walls below.
var crown: bool = false
## Walls that face a street and carry signs: 0 = +X, 1 = -X, 2 = +Z, 3 = -Z.
var street_faces: Array = []
## Wall that carries a big video screen (-1 = none), and whether the roof carries a billboard facing that way.
var video_face: int = -1
var roof_board_face: int = -1
var mats: Dictionary = {}
var fx: Node3D
## Damage to the player when a falling top lands on them, or when the stack comes down next to them.
var slam_damage: float = 14.0
## Tremors add up. At this much the top floors break off; it starts again for the floors below (0 = never).
var stress_limit: float = 2.0
var signs_enabled: bool = true
## Which of the city's eight sections this tower stands in (set by the city).
var section: int = 0
## How much rubble a fallen tower leaves: scales the height of the heap and the slabs lying on it.
var rubble_amount: float = 1.5
## A tower hit by the hyper beam bursts into wall panels about this wide (metres) with their floors still hanging on.
var break_panel_width: float = 7.0
## How fast the break runs through the tower from where the beam went in (metres a second).
var break_spread_speed: float = 55.0
## How hard the pieces are thrown, and how many of them stay lying where they land (the rest shatter into lumps).
var break_throw_speed: float = 15.0
## Brightness of the firelight over a tower the beam has levelled.
var ruin_fire_light: float = 3.0
var break_keep_share: float = 0.65

# ---------------------------------------------------------------- state
## 0 = whole, 1 = top sheared off, 2 = rubble.
var state: int = 0
var remaining: int = 3
var n_seg: int = 3

var _rng := RandomNumberGenerator.new()
var _seed01: float = 0.0
var _stack: Node3D
var _segs: Array[MeshInstance3D] = []
var _crown_mi: MeshInstance3D
var _mound: MeshInstance3D
var _body: StaticBody3D
var _shape: CollisionShape3D
var _fall: Dictionary = {}
var _sink: Dictionary = {}
var _shake_t: float = 0.0
var _stress: float = 0.0
var _shake_amp: float = 0.0
var _power: float = 1.0
var _power_to: float = 1.0
var _tick: float = 0.0
var _piece_root: Node3D
var _specs: Array = [] # pieces still to be cut: {seg, kind, ...}
var _pieces: Array = [] # cut and waiting, hidden: {node, seg, flat, out, r}
var _prep: bool = false
var _flying: Array = []
var _blast: Dictionary = {}

func _ready() -> void:
	_rng.seed = seed_value
	_seed01 = _rng.randf()
	n_seg = maxi(int(round(size.y / SEG_H)), 1)
	size.y = float(n_seg) * SEG_H
	remaining = n_seg
	_stack = Node3D.new()
	_stack.name = "Stack"
	add_child(_stack)
	for i in n_seg:
		var mi := MeshInstance3D.new()
		mi.name = "Seg%d" % i
		mi.mesh = _segment_mesh(i)
		mi.set_instance_shader_parameter("power", 1.0)
		mi.set_instance_shader_parameter("damage", 0.0)
		_stack.add_child(mi)
		_segs.append(mi)
	_body = StaticBody3D.new()
	_body.name = "Body"
	_shape = CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	_shape.shape = bs
	_shape.position = Vector3(0.0, size.y * 0.5, 0.0)
	_body.add_child(_shape)
	add_child(_body)
	set_process(false)

# ---------------------------------------------------------------- queries

func current_height() -> float:
	if state == 2:
		return 0.0
	return float(remaining) * SEG_H

func footprint() -> Rect2:
	return Rect2(global_position.x - size.x * 0.5, global_position.z - size.z * 0.5, size.x, size.z)

## Does a ball touch what is still standing?
func touches(centre: Vector3, radius: float) -> bool:
	var h := current_height()
	if h <= 0.0:
		return false
	var o := global_position
	var dx := maxf(absf(centre.x - o.x) - size.x * 0.5, 0.0)
	var dz := maxf(absf(centre.z - o.z) - size.z * 0.5, 0.0)
	var dy := maxf(centre.y - h, 0.0)
	return dx * dx + dy * dy + dz * dz < radius * radius

## Does the segment a-b pass through what is still standing? Returns the height where it enters, or -1.
func crossed_by(a: Vector3, b: Vector3) -> float:
	var h := current_height()
	if h <= 0.0:
		return -1.0
	var o := global_position
	var lo := Vector3(o.x - size.x * 0.5, 0.0, o.z - size.z * 0.5)
	var hi := Vector3(o.x + size.x * 0.5, h, o.z + size.z * 0.5)
	var d := b - a
	var t0 := 0.0
	var t1 := 1.0
	for ax in 3:
		if absf(d[ax]) < 0.00001:
			if a[ax] < lo[ax] or a[ax] > hi[ax]:
				return -1.0
		else:
			var ta := (lo[ax] - a[ax]) / d[ax]
			var tb := (hi[ax] - a[ax]) / d[ax]
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
			if t0 > t1:
				return -1.0
	return (a + d * t0).y

# ---------------------------------------------------------------- mesh

func _wall_col() -> Color:
	return Color(tint.r, tint.g, tint.b, style)

func _plain(k: float = 1.0) -> Color:
	return Color(tint.r * k, tint.g * k, tint.b * k, style)

## [outward normal, direction along the wall, half length of the wall, distance of the wall from the middle]
func _face(f: int, inset: float = 0.0) -> Array:
	var hw := size.x * 0.5 - inset
	var hd := size.z * 0.5 - inset
	match f:
		0:
			return [Vector3.RIGHT, Vector3.FORWARD, hd, hw]
		1:
			return [Vector3.LEFT, Vector3.BACK, hd, hw]
		2:
			return [Vector3.BACK, Vector3.RIGHT, hw, hd]
		_:
			return [Vector3.FORWARD, Vector3.LEFT, hw, hd]

func _segment_mesh(i: int) -> ArrayMesh:
	var geo := Tools.Geo.new()
	var y0 := float(i) * SEG_H
	var top := i == n_seg - 1
	var inset := 2.6 if (crown and top and n_seg > 1) else 0.0
	var w := size.x - inset * 2.0
	var d := size.z - inset * 2.0
	var wc := _wall_col()
	var s2 := Vector2(_seed01, 0.0)
	var p2 := Vector2(_seed01, 1.0)
	if i == 0:
		geo.box("wall", Transform3D(Basis.IDENTITY, Vector3(0, FLOOR_H * 0.5, 0)), Vector3(w, FLOOR_H, d), wc, 51, Vector2(_seed01, 0.5), Vector2(0, 0))
		geo.box("wall", Transform3D(Basis.IDENTITY, Vector3(0, (FLOOR_H + SEG_H) * 0.5, 0)), Vector3(w, SEG_H - FLOOR_H, d), wc, 51, s2, Vector2(0, FLOOR_H))
	else:
		geo.box("wall", Transform3D(Basis.IDENTITY, Vector3(0, y0 + SEG_H * 0.5, 0)), Vector3(w, SEG_H, d), wc, 51, s2, Vector2(0, y0))
	geo.box("wall", Transform3D(Basis.IDENTITY, Vector3(0, y0 + SEG_H * 0.5, 0)), Vector3(w, SEG_H, d), _plain(0.7), 12, p2)
	# a ledge closes every segment
	geo.box("wall", Transform3D(Basis.IDENTITY, Vector3(0, y0 + SEG_H - 0.2, 0)), Vector3(w + 0.6, 0.4, d + 0.6), _plain(0.85), 63, p2)
	if style > 0.75:
		for fl in 4:
			geo.box("wall", Transform3D(Basis.IDENTITY, Vector3(0, y0 + float(fl) * FLOOR_H + 3.1, 0)), Vector3(w + 0.8, 0.16, d + 0.8), _plain(0.9), 63, p2)
	elif style > 0.25:
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				geo.box("wall", Transform3D(Basis.IDENTITY, Vector3(sx * w * 0.5, y0 + SEG_H * 0.5, sz * d * 0.5)), Vector3(1.1, SEG_H, 1.1), _plain(0.95), 51, p2)
	else:
		var steel := Color(0.05, 0.055, 0.065, 0.35)
		for f in 4:
			var fc := _face(f, inset)
			var n: Vector3 = fc[0]
			var t: Vector3 = fc[1]
			var hl: float = fc[2]
			var cnt := maxi(int(hl * 2.0 / 6.4), 1)
			for k in cnt + 1:
				var at := n * (float(fc[3]) + 0.14) + t * lerpf(-hl, hl, float(k) / float(cnt)) + Vector3(0, y0 + SEG_H * 0.5, 0)
				geo.box("solid", Transform3D(Basis(t, Vector3.UP, n), at), Vector3(0.16, SEG_H, 0.36), steel, 63, Vector2(0.0, 0.8))
	if i == 0:
		_street_level(geo)
	if signs_enabled:
		_signs(geo, i, inset)
	if top:
		_roof(geo, inset)
	return geo.merged(mats)

## Shop canopies and the lit sign boards over them.
func _street_level(geo: Tools.Geo) -> void:
	for f_v: Variant in street_faces:
		var f: int = f_v
		var fc := _face(f)
		var n: Vector3 = fc[0]
		var t: Vector3 = fc[1]
		var hl: float = fc[2]
		var dist: float = fc[3]
		var bas := Basis(t, Vector3.UP, n)
		geo.box("solid", Transform3D(bas, n * (dist + 0.75) + Vector3(0, 3.72, 0)), Vector3(hl * 2.0 - 0.6, 0.18, 1.5), Color(0.04, 0.042, 0.05, 0.4), 63, Vector2(0.0, 0.6))
		# a strip of light under the canopy
		geo.box("solid", Transform3D(bas, n * (dist + 0.75) + Vector3(0, 3.6, 0)), Vector3(hl * 2.0 - 1.2, 0.05, 0.3), Color(1.0, 0.86, 0.62, 0.3), 8, Vector2(2.2, 0.0))
		if not signs_enabled:
			continue
		var bays := maxi(int(hl * 2.0 / 7.5), 1)
		for b in bays:
			if _rng.randf() < 0.2:
				continue
			var along := lerpf(-hl, hl, (float(b) + 0.5) / float(bays))
			var c := n * (dist + 1.52) + t * along + Vector3(0, 4.45, 0)
			var sw := minf(4.6, hl * 2.0 / float(bays) - 1.0)
			var col := NEON[_rng.randi() % NEON.size()]
			geo.box("solid", Transform3D(bas, c - n * 0.1), Vector3(sw + 0.2, 1.3, 0.16), Color(0.03, 0.03, 0.035, 0.5), 63, Vector2(0.0, 0.5))
			_text_quad(geo, c, n, sw, sw / 4.0, 16 + _rng.randi() % 16, col, 1.0 if _rng.randf() < 0.6 else 0.0)

## One face of lettering. cell 0..15 = an upright sign (1:4), 16..31 = a banner (4:1).
func _text_quad(geo: Tools.Geo, centre: Vector3, m: Vector3, w: float, h: float, cell: int, col: Color, mode: float) -> void:
	var u0: float
	var v0: float
	var u1: float
	var v1: float
	if cell < 16:
		u0 = float(cell) / 16.0
		u1 = u0 + 1.0 / 16.0
		v0 = 0.0
		v1 = 0.5
	else:
		var j := cell - 16
		u0 = float(j % 4) / 4.0
		u1 = u0 + 0.25
		v0 = 0.5 + float(j / 4) / 8.0
		v1 = v0 + 0.125
	var r := Vector3.UP.cross(m).normalized()
	var a := centre - r * w * 0.5 + Vector3.UP * h * 0.5
	var b := centre + r * w * 0.5 + Vector3.UP * h * 0.5
	var c := centre + r * w * 0.5 - Vector3.UP * h * 0.5
	var d := centre - r * w * 0.5 - Vector3.UP * h * 0.5
	geo.quad("sign", a, b, c, d, m, col, Vector2(u0 + 0.002, v0 + 0.002), Vector2(u1 - 0.002, v1 - 0.002), Vector2(_rng.randf(), mode))

## Upright blade signs standing off the street walls, and the big video screen.
func _signs(geo: Tools.Geo, i: int, inset: float) -> void:
	var y0 := float(i) * SEG_H
	var frame := Color(0.03, 0.032, 0.04, 0.45)
	for f_v: Variant in street_faces:
		var f: int = f_v
		var fc := _face(f, inset)
		var n: Vector3 = fc[0]
		var t: Vector3 = fc[1]
		var hl: float = fc[2]
		var dist: float = fc[3]
		var count := 0
		if i == 0:
			count = 1 + _rng.randi() % 3
		elif i == 1:
			count = _rng.randi() % 2
		for k in count:
			var big := _rng.randf() < 0.3
			var sw := 1.9 if big else 1.45
			var sh := sw * 4.0
			var base_y := y0 + (_rng.randf_range(5.2, 6.4) if i == 0 else _rng.randf_range(0.6, 3.0))
			if base_y + sh > y0 + SEG_H + 2.0:
				continue
			var along := lerpf(-hl + 1.5, hl - 1.5, (float(k) + _rng.randf_range(0.25, 0.75)) / float(count))
			var c := n * (dist + 0.5 + sw * 0.5) + t * along + Vector3(0, base_y + sh * 0.5, 0)
			var col := NEON[_rng.randi() % NEON.size()]
			var cell := _rng.randi() % 16
			var mode := 1.0 if _rng.randf() < 0.3 else 0.0
			geo.box("solid", Transform3D(Basis(n, Vector3.UP, t), c), Vector3(sw + 0.16, sh + 0.16, 0.3), frame, 63, Vector2(0.0, 0.5))
			for sgn: float in [-1.0, 1.0]:
				_text_quad(geo, c + t * sgn * 0.165, t * sgn, sw, sh, cell, col, mode)
			# brackets back to the wall
			for by: float in [0.12, 0.88]:
				var yb := base_y + sh * by
				geo.beam("solid", n * dist + t * along + Vector3(0, yb, 0), n * (dist + 0.5) + t * along + Vector3(0, yb, 0), 0.1, frame, Vector3.UP, Vector2(0.0, 0.8))
	if video_face >= 0 and i == 1:
		var fc2 := _face(video_face, inset)
		var n2: Vector3 = fc2[0]
		var t2: Vector3 = fc2[1]
		var vw := minf(float(fc2[2]) * 2.0 - 3.0, 17.0)
		var vh := vw * 0.56
		var c2 := n2 * (float(fc2[3]) + 0.45) + Vector3(0, y0 + 1.0 + vh * 0.5, 0)
		geo.box("solid", Transform3D(Basis(t2, Vector3.UP, n2), c2 - n2 * 0.2), Vector3(vw + 0.7, vh + 0.7, 0.4), frame, 63, Vector2(0.0, 0.6))
		var r := Vector3.UP.cross(n2).normalized()
		geo.quad("sign", c2 - r * vw * 0.5 + Vector3.UP * vh * 0.5, c2 + r * vw * 0.5 + Vector3.UP * vh * 0.5, c2 + r * vw * 0.5 - Vector3.UP * vh * 0.5,
			c2 - r * vw * 0.5 - Vector3.UP * vh * 0.5, n2, Color.WHITE, Vector2.ZERO, Vector2.ONE, Vector2(_rng.randf(), 2.0))

func _roof(geo: Tools.Geo, inset: float) -> void:
	var w := size.x - inset * 2.0
	var d := size.z - inset * 2.0
	var y := size.y
	var p2 := Vector2(_seed01, 1.0)
	var conc := _plain(0.8)
	# parapet
	for f in 4:
		var fc := _face(f, inset)
		var n: Vector3 = fc[0]
		var t: Vector3 = fc[1]
		geo.box("wall", Transform3D(Basis(t, Vector3.UP, n), n * (float(fc[3]) - 0.15) + Vector3(0, y + 0.55, 0)), Vector3(float(fc[2]) * 2.0, 1.1, 0.3), conc, 63, p2)
	# plant room, cooling units, a water tank on legs
	var pw := w * _rng.randf_range(0.25, 0.4)
	var pd := d * _rng.randf_range(0.25, 0.4)
	var pc := Vector3(_rng.randf_range(-0.2, 0.2) * w, y + 1.6, _rng.randf_range(-0.2, 0.2) * d)
	geo.box("wall", Transform3D(Basis.IDENTITY, pc), Vector3(pw, 3.2, pd), conc, 63, p2)
	var grey := Color(0.32, 0.33, 0.35, 0.5)
	for k in 3 + _rng.randi() % 4:
		var at := Vector3(_rng.randf_range(-0.42, 0.42) * w, y + 0.65, _rng.randf_range(-0.42, 0.42) * d)
		geo.box("solid", Transform3D(Basis(Vector3.UP, _rng.randf() * 0.3), at), Vector3(1.9, 1.3, 1.2), grey, 63, Vector2(0.0, 0.7))
		geo.tube("solid", at + Vector3(0, 0.65, 0), at + Vector3(0, 0.78, 0), 0.5, 0.5, Color(0.06, 0.06, 0.07, 0.5), 10, 2, Vector2(0.0, 0.7))
	if _rng.randf() < 0.6:
		var tc := Vector3(_rng.randf_range(-0.3, 0.3) * w, y, _rng.randf_range(-0.3, 0.3) * d)
		for lx: float in [-0.8, 0.8]:
			for lz: float in [-0.8, 0.8]:
				geo.beam("solid", tc + Vector3(lx, 0, lz), tc + Vector3(lx, 2.2, lz), 0.14, Color(0.1, 0.1, 0.11, 0.6), Vector3.RIGHT, Vector2(0.0, 0.8))
		geo.tube("solid", tc + Vector3(0, 2.2, 0), tc + Vector3(0, 4.6, 0), 1.3, 1.3, Color(0.2, 0.17, 0.14, 0.6), 14, 3, Vector2(0.0, 0.3))
		geo.tube("solid", tc + Vector3(0, 4.6, 0), tc + Vector3(0, 5.2, 0), 1.3, 0.2, Color(0.2, 0.17, 0.14, 0.6), 14, 0, Vector2(0.0, 0.3))
	# mast with a beacon, red lights on the corners
	var red := Color(1.0, 0.08, 0.05, 0.3)
	if _rng.randf() < 0.7:
		var mh := _rng.randf_range(7.0, 15.0)
		var mb := pc + Vector3(0, 1.6, 0)
		geo.tube("solid", mb, mb + Vector3(0, mh, 0), 0.16, 0.05, Color(0.5, 0.5, 0.52, 0.5), 6, 0, Vector2(0.0, 0.8))
		for k in 3:
			var yy := mh * (0.35 + 0.2 * float(k))
			geo.beam("solid", mb + Vector3(-0.8, yy, 0), mb + Vector3(0.8, yy, 0), 0.06, Color(0.5, 0.5, 0.52, 0.5), Vector3.UP, Vector2(0.0, 0.8))
		geo.ball("solid", Transform3D(Basis.IDENTITY, mb + Vector3(0, mh, 0)), Vector3(0.22, 0.22, 0.22), red, 8, 5, Vector2(10.0 + _rng.randf(), 0.0))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			geo.ball("solid", Transform3D(Basis.IDENTITY, Vector3(sx * (w * 0.5 - 0.3), y + 1.25, sz * (d * 0.5 - 0.3))), Vector3(0.16, 0.16, 0.16), red, 6, 4, Vector2(3.0, 0.0))
	# a billboard on a steel frame
	if roof_board_face >= 0:
		var fc3 := _face(roof_board_face, inset)
		var n3: Vector3 = fc3[0]
		var t3: Vector3 = fc3[1]
		var bw := minf(float(fc3[2]) * 2.0 - 2.0, 15.0)
		var bh := bw * 0.5
		var base := n3 * (float(fc3[3]) - 1.2) + Vector3(0, y, 0)
		var steel := Color(0.07, 0.07, 0.08, 0.5)
		var posts := 4
		for k in posts:
			var along := lerpf(-bw * 0.5, bw * 0.5, float(k) / float(posts - 1))
			geo.beam("solid", base + t3 * along, base + t3 * along + Vector3(0, bh + 2.4, 0), 0.22, steel, n3, Vector2(0.0, 0.8))
			geo.beam("solid", base + t3 * along - n3 * 2.6, base + t3 * along + Vector3(0, bh * 0.8, 0), 0.16, steel, t3, Vector2(0.0, 0.8))
		var c := base + n3 * 0.2 + Vector3(0, 2.0 + bh * 0.5, 0)
		geo.box("solid", Transform3D(Basis(t3, Vector3.UP, n3), c - n3 * 0.08), Vector3(bw + 0.4, bh + 0.4, 0.14), Color(0.03, 0.03, 0.035, 0.5), 63, Vector2(0.0, 0.6))
		var r := Vector3.UP.cross(n3).normalized()
		if _rng.randf() < 0.5:
			geo.quad("sign", c - r * bw * 0.5 + Vector3.UP * bh * 0.5, c + r * bw * 0.5 + Vector3.UP * bh * 0.5, c + r * bw * 0.5 - Vector3.UP * bh * 0.5,
				c - r * bw * 0.5 - Vector3.UP * bh * 0.5, n3, Color.WHITE, Vector2.ZERO, Vector2.ONE, Vector2(_rng.randf(), 2.0))
		else:
			_text_quad(geo, c, n3, bw, bw / 4.0, 16 + _rng.randi() % 16, NEON[_rng.randi() % NEON.size()], 0.0)

## The broken top left where the tower was sheared at height y.
func _crown_mesh(y: float) -> ArrayMesh:
	var geo := Tools.Geo.new()
	var p2 := Vector2(_seed01, 1.0)
	var w := size.x
	var d := size.z
	geo.box("wall", Transform3D(Basis.IDENTITY, Vector3(0, y + 0.2, 0)), Vector3(w - 0.5, 0.4, d - 0.5), _plain(0.55), 63, p2)
	for f in 4:
		var fc := _face(f)
		var n: Vector3 = fc[0]
		var t: Vector3 = fc[1]
		var hl: float = fc[2]
		var bay := 3.2
		var cnt := maxi(int(hl * 2.0 / bay), 1)
		bay = hl * 2.0 / float(cnt)
		var prev := _rng.randf_range(0.6, 4.5)
		for k in cnt:
			var nxt := _rng.randf_range(0.3, 6.0) if _rng.randf() < 0.75 else _rng.randf_range(6.0, 10.5)
			var pts := PackedVector2Array([Vector2(0, 0), Vector2(bay, 0), Vector2(bay, nxt), Vector2(bay * 0.62, minf(prev, nxt) * _rng.randf_range(0.3, 0.9)),
				Vector2(bay * 0.3, maxf(prev, nxt) * _rng.randf_range(0.6, 1.1)), Vector2(0, prev)])
			var origin := n * (float(fc[3]) - 0.32) + t * (-hl + bay * float(k)) + Vector3(0, y, 0)
			geo.prism("wall", pts, Transform3D(Basis(t, Vector3.UP, n), origin), 0.32, _wall_col(), Vector2(_seed01, 0.0))
			prev = nxt
	# fallen slabs on the open floor, rebar reaching up
	var rust := Color(0.16, 0.07, 0.04, 0.8)
	for k in 7:
		var at := Vector3(_rng.randf_range(-0.4, 0.4) * w, y + 0.7, _rng.randf_range(-0.4, 0.4) * d)
		var bas := Basis.from_euler(Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf() * TAU, _rng.randf_range(-0.5, 0.5)))
		geo.box("wall", Transform3D(bas, at), Vector3(_rng.randf_range(2.0, 5.5), 0.35, _rng.randf_range(1.5, 4.0)), _plain(0.6), 63, p2)
	for k in 14:
		var at2 := Vector3(_rng.randf_range(-0.48, 0.48) * w, y + 0.3, _rng.randf_range(-0.48, 0.48) * d)
		var mid := at2 + Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(1.0, 2.6), _rng.randf_range(-0.3, 0.3))
		geo.tube("solid", at2, mid, 0.05, 0.045, rust, 5, 0, Vector2(0.0, 0.6))
		geo.tube("solid", mid, mid + Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(-0.2, 1.0), _rng.randf_range(-1.2, 1.2)), 0.045, 0.04, rust, 5, 0, Vector2(0.0, 0.6))
	return geo.merged(mats)

func _mound_height() -> float:
	return clampf(size.y * 0.075, 2.4, 4.6) * clampf(rubble_amount, 0.5, 3.0)

## What is left when the whole stack comes down: a heap of broken floors with wall panels lying on it.
func _mound_mesh() -> ArrayMesh:
	var geo := Tools.Geo.new()
	var p2 := Vector2(_seed01, 1.0)
	var w := size.x
	var d := size.z
	var mh := _mound_height()
	var nx := 11
	var nz := 11
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.16
	var hts: Array = []
	for iz in nz + 1:
		var row := PackedFloat32Array()
		for ix in nx + 1:
			var u := float(ix) / float(nx)
			var v := float(iz) / float(nz)
			var edge := minf(minf(u, 1.0 - u), minf(v, 1.0 - v)) * 2.0
			var hgt := mh * smoothstep(0.0, 0.62, edge) * (0.62 + 0.55 * noise.get_noise_2d(u * w, v * d))
			row.append(maxf(hgt, 0.0) + (0.05 if edge > 0.0 else 0.0))
		hts.append(row)
	var conc := _plain(0.5)
	for iz in nz:
		for ix in nx:
			var x0 := lerpf(-w * 0.5 - 1.2, w * 0.5 + 1.2, float(ix) / float(nx))
			var x1 := lerpf(-w * 0.5 - 1.2, w * 0.5 + 1.2, float(ix + 1) / float(nx))
			var z0 := lerpf(-d * 0.5 - 1.2, d * 0.5 + 1.2, float(iz) / float(nz))
			var z1 := lerpf(-d * 0.5 - 1.2, d * 0.5 + 1.2, float(iz + 1) / float(nz))
			var a := Vector3(x0, float(hts[iz][ix]), z0)
			var b := Vector3(x1, float(hts[iz][ix + 1]), z0)
			var c := Vector3(x1, float(hts[iz + 1][ix + 1]), z1)
			var e := Vector3(x0, float(hts[iz + 1][ix]), z1)
			var shade := _rng.randf_range(0.8, 1.15)
			geo.tri("wall", a, b, c, Vector3.UP, Vector3.UP, Vector3.UP, Color(conc.r * shade, conc.g * shade, conc.b * shade, conc.a), Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z), p2)
			geo.tri("wall", a, c, e, Vector3.UP, Vector3.UP, Vector3.UP, Color(conc.r * shade, conc.g * shade, conc.b * shade, conc.a), Vector2(a.x, a.z), Vector2(c.x, c.z), Vector2(e.x, e.z), p2)
	_flat_normals(geo, "wall")
	# floors and wall panels thrown on the heap
	var count := int(float(16 + int(w * d / 40.0)) * maxf(rubble_amount, 0.5))
	for k in count:
		var u := _rng.randf_range(0.1, 0.9)
		var v := _rng.randf_range(0.1, 0.9)
		var edge := minf(minf(u, 1.0 - u), minf(v, 1.0 - v)) * 2.0
		var at := Vector3((u - 0.5) * w, mh * smoothstep(0.0, 0.62, edge) * 0.7 + 0.3, (v - 0.5) * d)
		var bas := Basis.from_euler(Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf() * TAU, _rng.randf_range(-0.6, 0.6)))
		var sx := _rng.randf_range(2.5, 7.5)
		var sz := _rng.randf_range(2.0, 5.5)
		if _rng.randf() < 0.45:
			# a piece of the street wall, windows and all
			geo.box("wall", Transform3D(bas, at), Vector3(sx, 0.34, sz), _wall_col(), 4, Vector2(_seed01, 0.0), Vector2(_rng.randf() * 30.0, _rng.randf() * 30.0))
			geo.box("wall", Transform3D(bas, at), Vector3(sx, 0.34, sz), _plain(0.5), 59, p2)
		else:
			geo.box("wall", Transform3D(bas, at), Vector3(sx, 0.4, sz), _plain(_rng.randf_range(0.45, 0.75)), 63, p2)
	var rust := Color(0.16, 0.07, 0.04, 0.8)
	var steel := Color(0.09, 0.09, 0.1, 0.5)
	for k in 12:
		var at2 := Vector3(_rng.randf_range(-0.4, 0.4) * w, mh * 0.45, _rng.randf_range(-0.4, 0.4) * d)
		var tip := at2 + Vector3(_rng.randf_range(-1.6, 1.6), _rng.randf_range(1.0, 3.2), _rng.randf_range(-1.6, 1.6))
		geo.tube("solid", at2, tip, 0.05, 0.04, rust, 5, 0, Vector2(0.0, 0.6))
	for k in 4:
		var a2 := Vector3(_rng.randf_range(-0.4, 0.4) * w, mh * 0.5, _rng.randf_range(-0.4, 0.4) * d)
		var b2 := a2 + Vector3(_rng.randf_range(-5.0, 5.0), _rng.randf_range(0.3, 2.6), _rng.randf_range(-5.0, 5.0))
		geo.beam("solid", a2, b2, 0.32, steel, Vector3.UP, Vector2(0.0, 0.8))
	return geo.merged(mats)

## Gives the triangles of a surface their own face normals.
func _flat_normals(geo: Tools.Geo, key: String) -> void:
	var s: Dictionary = geo.surf[key]
	var v: PackedVector3Array = s["v"]
	var n: PackedVector3Array = s["n"]
	var ix: PackedInt32Array = s["i"]
	var k := 0
	while k + 2 < ix.size():
		var a := v[ix[k]]
		var b := v[ix[k + 1]]
		var c := v[ix[k + 2]]
		var fn := (c - a).cross(b - a)
		if fn.length_squared() > 1.0e-10:
			fn = fn.normalized()
			if fn.y < 0.0:
				fn = -fn
			n[ix[k]] = fn
			n[ix[k + 1]] = fn
			n[ix[k + 2]] = fn
		k += 3
	s["n"] = n

# ---------------------------------------------------------------- damage

## The ground shook nearby: the tower shudders, drops dust and its lights dip.
## The ground jumped. amount = how hard the tower rocks; stress = how much closer this brings its top to breaking off.
func shake(amount: float, stress: float = 0.0) -> void:
	if state == 2 or not _sink.is_empty():
		return
	_shake_amp = maxf(_shake_amp, amount)
	_shake_t = 0.7
	_power = minf(_power, 1.0 - 0.55 * clampf(amount, 0.0, 1.0))
	if fx != null and amount > 0.35:
		fx.call("dust_box", global_position + Vector3(0, current_height() * 0.5, 0), Vector3(size.x, current_height() * 0.6, size.z), 3, 0.2, Color(0.16, 0.16, 0.18, 0.25))
	set_process(true)
	if stress <= 0.0 or stress_limit <= 0.0 or not _fall.is_empty():
		return
	_stress += stress
	if state == 0:
		# cracks and soot spread over the walls as it loosens
		var wear := clampf(_stress / stress_limit, 0.0, 1.0) * 0.6
		for mi in _segs:
			if is_instance_valid(mi):
				mi.set_instance_shader_parameter("damage", wear)
	if fx != null and _rng.randf() < 0.25 + stress * 3.0:
		# cladding, glass and bits of parapet come off the upper floors
		var u := _rng.randf_range(-0.45, 0.45)
		var off := Vector3.ZERO
		match _rng.randi() % 4:
			0:
				off = Vector3(size.x * 0.5 + 0.5, 0.0, size.z * u)
			1:
				off = Vector3(-size.x * 0.5 - 0.5, 0.0, size.z * u)
			2:
				off = Vector3(size.x * u, 0.0, size.z * 0.5 + 0.5)
			_:
				off = Vector3(size.x * u, 0.0, -size.z * 0.5 - 0.5)
		var at := global_position + off + Vector3(0.0, maxf(current_height() - _rng.randf_range(1.0, 10.0), 2.0), 0.0)
		fx.call("debris", at, Vector3(2.5, 2.0, 2.5), 1 + int(stress * 8.0), 2.5, 0.5, Color(tint.r, tint.g, tint.b) * 0.8, 0.5)
		fx.call("dust", at, 2.0, 1, -0.3, Color(-1, 0, 0), 2.2)
	if _stress >= stress_limit and remaining > 1:
		_stress = 0.0
		var a := _rng.randf() * TAU
		_shear(remaining - 1, Vector3(cos(a), 0.0, sin(a)))

## Something struck the tower at height at_y, coming along dir. strength 3+ always brings it all down.
func hit(at_y: float, dir: Vector3, strength: float = 1.0) -> void:
	if state == 2 or not _fall.is_empty() or not _sink.is_empty():
		return
	dir.y = 0.0
	if dir.length_squared() < 0.0001:
		dir = Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1))
	dir = dir.normalized()
	var k := clampi(int(at_y / SEG_H), 0, remaining - 1)
	if k <= 0 or strength >= 3.0:
		_collapse(dir)
	else:
		_shear(k, dir)

func _dark() -> void:
	_power = 0.0
	_power_to = 0.0
	for mi in _segs:
		if is_instance_valid(mi):
			mi.set_instance_shader_parameter("power", 0.0)
			mi.set_instance_shader_parameter("damage", 1.0)

func _shear(k: int, dir: Vector3) -> void:
	var y := float(k) * SEG_H
	var chunk_h := float(remaining - k) * SEG_H
	var edge := Vector3(clampf(dir.x * 2.0, -1.0, 1.0) * size.x * 0.5, y, clampf(dir.z * 2.0, -1.0, 1.0) * size.z * 0.5)
	var pivot := Node3D.new()
	pivot.name = "FallingTop"
	add_child(pivot)
	pivot.position = edge
	for i in range(k, remaining):
		var mi := _segs[i]
		_stack.remove_child(mi)
		pivot.add_child(mi)
		mi.position = -edge
		mi.set_instance_shader_parameter("power", 0.0)
		mi.set_instance_shader_parameter("damage", 1.0)
	if _crown_mi != null:
		_crown_mi.queue_free()
		_crown_mi = null
	_fall = {"node": pivot, "axis": Vector3.UP.cross(dir).normalized(), "ang": 0.0, "angv": 0.22, "dropv": 0.0, "h": chunk_h, "dir": dir, "edge": edge, "t": 0.0}
	remaining = k
	state = 1
	_dark()
	_crown_mi = MeshInstance3D.new()
	_crown_mi.name = "BrokenCrown"
	_crown_mi.mesh = _crown_mesh(y)
	_crown_mi.set_instance_shader_parameter("power", 0.0)
	_crown_mi.set_instance_shader_parameter("damage", 1.0)
	_stack.add_child(_crown_mi)
	(_shape.shape as BoxShape3D).size = Vector3(size.x, y, size.z)
	_shape.position = Vector3(0.0, y * 0.5, 0.0)
	if fx != null:
		var at := global_position + Vector3(0, y, 0)
		fx.call("dust_box", at, Vector3(size.x, 3.0, size.z), 16, 0.6)
		fx.call("debris", at + Vector3(0, 1.5, 0), Vector3(size.x, 2.0, size.z), 26, 9.0, 5.0, Color(tint.r, tint.g, tint.b) * 0.8)
		fx.call("sparks", at + dir * size.x * 0.4, 14, Color(1.0, 0.75, 0.3), 8.0, 2.0)
		fx.call("smoke_source", at + Vector3(_rng.randf_range(-0.3, 0.3) * size.x, 1.0, _rng.randf_range(-0.3, 0.3) * size.z), 40.0, 2.6, true)
	crumbled.emit(self, false)
	set_process(true)

func _collapse(dir: Vector3) -> void:
	var total := current_height() + 8.0
	_sink = {"t": 0.0, "v": 1.5, "sunk": 0.0, "total": total, "axis": Vector3.UP.cross(dir).normalized(), "slam": false}
	state = 2
	_dark()
	_raise_mound()
	crumbled.emit(self, true)
	set_process(true)

## The heap a fallen tower leaves, flat at first, and the low shape the player can climb in place of the wall.
func _raise_mound() -> void:
	_mound = MeshInstance3D.new()
	_mound.name = "Rubble"
	_mound.mesh = _mound_mesh()
	_mound.set_instance_shader_parameter("power", 0.0)
	_mound.set_instance_shader_parameter("damage", 0.6)
	_mound.scale = Vector3(1.0, 0.04, 1.0)
	add_child(_mound)
	# the rubble can be climbed: a low mound instead of the wall
	var mh := _mound_height()
	var cv := ConvexPolygonShape3D.new()
	var hx := size.x * 0.5 + 1.0
	var hz := size.z * 0.5 + 1.0
	var tx := hx * 0.4
	var tz := hz * 0.4
	cv.points = PackedVector3Array([Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz),
		Vector3(-tx, mh * 0.62, -tz), Vector3(tx, mh * 0.62, -tz), Vector3(tx, mh * 0.62, tz), Vector3(-tx, mh * 0.62, tz)])
	_shape.set_deferred("shape", cv)
	_shape.set_deferred("position", Vector3.ZERO)

func _process(delta: float) -> void:
	var busy := false
	_tick -= delta
	var tick := _tick <= 0.0
	if tick:
		_tick = 0.07
	if _shake_t > 0.0:
		busy = true
		_shake_t -= delta
		var a := _shake_amp * clampf(_shake_t / 0.7, 0.0, 1.0)
		if _sink.is_empty() and is_instance_valid(_stack):
			_stack.position = Vector3(sin(_shake_t * 71.0), 0.0, cos(_shake_t * 57.0)) * 0.16 * a
		if _shake_t <= 0.0:
			_shake_amp = 0.0
			if _sink.is_empty() and is_instance_valid(_stack):
				_stack.position = Vector3.ZERO
	if state == 0 and _power < _power_to:
		busy = true
		_power = minf(_power + delta * 0.6, _power_to)
		for mi in _segs:
			mi.set_instance_shader_parameter("power", _power)
	if not _fall.is_empty():
		busy = true
		_step_fall(delta, tick)
	if not _sink.is_empty():
		busy = true
		_step_sink(delta, tick)
	if _prep:
		busy = true
		_step_prep(3)
	if not _blast.is_empty():
		busy = true
		_step_blast(delta, tick)
	if not busy:
		set_process(false)

func _step_fall(delta: float, tick: bool) -> void:
	var pivot: Node3D = _fall["node"]
	var ang: float = _fall["ang"]
	var angv: float = float(_fall["angv"]) + delta * (0.5 + ang * 2.6)
	ang += angv * delta
	var dropv: float = _fall["dropv"]
	if ang > 0.45:
		dropv += 20.0 * delta
		pivot.position.y -= dropv * delta
	_fall["ang"] = ang
	_fall["angv"] = angv
	_fall["dropv"] = dropv
	pivot.basis = Basis(_fall["axis"], ang)
	var h: float = _fall["h"]
	var dir: Vector3 = _fall["dir"]
	var centre := pivot.global_position + (Vector3.UP * cos(ang) + dir * sin(ang)) * h * 0.5
	if tick and fx != null:
		fx.call("debris", pivot.global_position, Vector3(size.x * 0.6, 1.0, size.z * 0.6), 2, 5.0, 2.0, Color(tint.r, tint.g, tint.b) * 0.8)
		fx.call("dust", centre, size.x * 0.3, 1, 0.4)
	if centre.y < size.z * 0.3 + 1.0 or ang > 1.5 or pivot.position.y < -h:
		var land := Vector3(centre.x, 0.0, centre.z)
		var reach := maxf(h * 0.5, size.x * 0.5)
		if fx != null:
			for k in 4:
				var p := land + dir * reach * (float(k) / 3.0 - 0.5) * 1.6
				fx.call("dust", p, size.x * 0.45, 9, 1.6)
				fx.call("debris", p + Vector3(0, 1.5, 0), Vector3(size.x * 0.7, 2.0, size.z * 0.7), 16, 13.0, 9.0, Color(tint.r, tint.g, tint.b) * 0.8, 1.3)
			fx.call("scar", land, reach * 0.9, 0)
			fx.call("smoke_source", land, 14.0, 3.0, false)
		slammed.emit(land, reach + 3.0, slam_damage)
		pivot.queue_free()
		for i in range(_segs.size() - 1, remaining - 1, -1):
			_segs.remove_at(i)
		_fall = {}

func _step_sink(delta: float, tick: bool) -> void:
	var v: float = minf(float(_sink["v"]) + 9.0 * delta, 22.0)
	var sunk: float = float(_sink["sunk"]) + v * delta
	var t: float = float(_sink["t"]) + delta
	_sink["v"] = v
	_sink["sunk"] = sunk
	_sink["t"] = t
	var total: float = _sink["total"]
	_stack.position = Vector3(sin(t * 63.0) * 0.3, -sunk, cos(t * 51.0) * 0.3)
	_stack.basis = Basis(_sink["axis"], minf(t * 0.035, 0.1))
	_mound.scale.y = clampf(sunk / total * 1.4, 0.04, 1.0)
	if tick and fx != null:
		var base := global_position
		fx.call("dust_box", base + Vector3(0, 1.0, 0), Vector3(size.x + 2.0, minf(10.0, total - sunk), size.z + 2.0), 3, 1.5)
		fx.call("debris", base + Vector3(0, 3.0, 0), Vector3(size.x, 4.0, size.z), 5, 12.0, 8.0, Color(tint.r, tint.g, tint.b) * 0.8, 1.2)
	if not bool(_sink["slam"]) and t > 0.55:
		_sink["slam"] = true
		slammed.emit(global_position, maxf(size.x, size.z) * 0.5 + 4.5, slam_damage)
	if sunk >= total:
		_stack.queue_free()
		_segs.clear()
		_crown_mi = null
		_mound.scale.y = 1.0
		_sink = {}
		remaining = 0
		if fx != null:
			fx.call("dust", global_position, maxf(size.x, size.z) * 0.6, 22, 1.2)
			fx.call("smoke_source", global_position + Vector3(_rng.randf_range(-0.25, 0.25) * size.x, _mound_height() * 0.6, _rng.randf_range(-0.25, 0.25) * size.z), 60.0, 3.2, true)
			fx.call("smoke_source", global_position + Vector3(_rng.randf_range(-0.25, 0.25) * size.x, _mound_height() * 0.6, _rng.randf_range(-0.25, 0.25) * size.z), 45.0, 2.6, false)

# ---------------------------------------------------------------- blown apart by the hyper beam

## A jagged outline for a broken panel w wide and h high, its corner at the origin.
func _ragged(w: float, h: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var bite := minf(minf(w, h) * 0.16, 0.9)
	var corners := [Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]
	for c in 4:
		var a: Vector2 = corners[c]
		var b: Vector2 = corners[(c + 1) % 4]
		var inward := Vector2(-(b - a).y, (b - a).x).normalized()
		var to_mid := (Vector2(w, h) * 0.5 - a).normalized()
		pts.append(a + to_mid * _rng.randf_range(0.0, bite))
		var cuts := 2 + _rng.randi() % 2
		for k in cuts:
			var t := (float(k) + _rng.randf_range(0.6, 1.4)) / float(cuts + 1)
			pts.append(a.lerp(b, clampf(t, 0.08, 0.92)) + inward * _rng.randf_range(0.04, bite))
	return pts

## Lists the pieces the standing segments break into. Cheap: the meshes are cut later, a few a frame.
func _list_pieces() -> void:
	_specs.clear()
	for i in remaining:
		var top := i == n_seg - 1
		var inset := 2.6 if (crown and top and n_seg > 1) else 0.0
		var y0 := float(i) * SEG_H
		for f in 4:
			var fc := _face(f, inset)
			var hl: float = fc[2]
			var cnt := maxi(int(round(hl * 2.0 / maxf(break_panel_width, 3.0))), 1)
			for k in cnt:
				for half in 2:
					_specs.append({"seg": i, "kind": 0, "face": f, "inset": inset, "k": k, "cnt": cnt, "y": y0 + SEG_H * 0.5 * float(half)})
		var w := size.x - inset * 2.0 - 1.2
		var d := size.z - inset * 2.0 - 1.2
		var nx := maxi(int(round(w / 10.0)), 1)
		var nz := maxi(int(round(d / 10.0)), 1)
		for ix in nx:
			for iz in nz:
				_specs.append({"seg": i, "kind": 1, "x": -w * 0.5 + w * float(ix) / float(nx), "z": -d * 0.5 + d * float(iz) / float(nz),
					"w": w / float(nx), "d": d / float(nz), "y": y0 + (SEG_H - 0.5 if top else SEG_H * 0.5)})

## Cuts one piece: a ragged panel of the street wall with the stub of its floor and bent steel hanging on it,
## or a ragged slab of floor.
func _cut_piece(sp: Dictionary) -> void:
	var geo := Tools.Geo.new()
	var p2 := Vector2(_seed01, 1.0)
	var rust := Color(0.16, 0.07, 0.04, 0.8)
	var at := Vector3.ZERO
	var flat := Basis.IDENTITY
	var out := Vector3.UP
	var radius := 1.0
	if int(sp["kind"]) == 0:
		var fc := _face(int(sp["face"]), float(sp["inset"]))
		var n: Vector3 = fc[0]
		var t: Vector3 = fc[1]
		var hl: float = fc[2]
		var bay := hl * 2.0 / float(sp["cnt"])
		var ph := SEG_H * 0.5
		var thick := 0.42
		at = n * (float(fc[3]) - thick * 0.5) + t * (-hl + bay * (float(sp["k"]) + 0.5)) + Vector3(0, float(sp["y"]) + ph * 0.5, 0)
		var bas := Basis(t, Vector3.UP, n)
		var pts := _ragged(bay, ph)
		geo.prism("wall", pts, Transform3D(bas, bas * Vector3(-bay * 0.5, -ph * 0.5, -thick * 0.5)), thick, _wall_col(), Vector2(_seed01, 0.0), _plain(0.5))
		# the inside of the wall is bare concrete
		geo.prism("wall", pts, Transform3D(bas, bas * Vector3(-bay * 0.5, -ph * 0.5, -thick * 0.5 - 0.05)), 0.05, _plain(0.5), p2)
		# the frame it hung on: a length of column and the edge beam, broken off with it
		var rib_x := bay * _rng.randf_range(-0.38, 0.38)
		geo.box("wall", Transform3D(bas, bas * Vector3(rib_x, _rng.randf_range(-0.4, 0.4), -thick * 0.5 - 0.3)), Vector3(0.7, ph * _rng.randf_range(0.55, 0.9), 0.6), _plain(0.72), 63, p2)
		geo.box("wall", Transform3D(bas, bas * Vector3(_rng.randf_range(-0.1, 0.1) * bay, ph * 0.5 - 0.9, -thick * 0.5 - 0.25)), Vector3(bay * _rng.randf_range(0.5, 0.85), 0.55, 0.5), _plain(0.66), 63, p2)
		# what is left of the floor that was cast into it
		var reach := _rng.randf_range(1.2, 3.8)
		var sw := bay * _rng.randf_range(0.45, 0.8)
		var sx := _rng.randf_range(-0.5, 0.5) * (bay - sw)
		var slab := _ragged(sw, reach)
		var sb := Basis(t, -n, Vector3.UP)
		geo.prism("wall", slab, Transform3D(sb, bas * Vector3(sx - sw * 0.5, _rng.randf_range(-0.6, 0.6), -thick * 0.5)), 0.3, _plain(0.62), p2)
		for k in 3:
			var a := bas * Vector3(sx + _rng.randf_range(-0.5, 0.5) * sw, 0.15, -thick * 0.5 - reach * _rng.randf_range(0.6, 1.0))
			var b := a + bas * Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.9, 0.5), -_rng.randf_range(0.5, 1.6))
			geo.tube("solid", a, b, 0.05, 0.04, rust, 5, 0, Vector2(0.0, 0.6))
		flat = Basis(t, n, -Vector3.UP).inverse()
		out = n
		radius = maxf(bay, ph) * 0.5
	else:
		var w: float = sp["w"]
		var d: float = sp["d"]
		at = Vector3(float(sp["x"]) + w * 0.5, float(sp["y"]), float(sp["z"]) + d * 0.5)
		var sb2 := Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)
		geo.prism("wall", _ragged(w, d), Transform3D(sb2, Vector3(-w * 0.5, -0.17, d * 0.5)), 0.34, _plain(_rng.randf_range(0.5, 0.7)), p2)
		# a column stump and the beam it carried
		geo.box("wall", Transform3D(Basis.from_euler(Vector3(0, _rng.randf() * 0.4, 0)), Vector3(_rng.randf_range(-0.3, 0.3) * w, -1.2, _rng.randf_range(-0.3, 0.3) * d)), Vector3(0.8, 2.2, 0.8), _plain(0.75), 59, p2)
		var a2 := Vector3(-w * 0.45, -0.4, _rng.randf_range(-0.3, 0.3) * d)
		geo.beam("solid", a2, a2 + Vector3(w * 0.9, _rng.randf_range(-0.3, 0.3), _rng.randf_range(-1.0, 1.0)), 0.3, Color(0.09, 0.09, 0.1, 0.5), Vector3.UP, Vector2(0.0, 0.8))
		for k in 4:
			var e := Vector3(_rng.randf_range(-0.5, 0.5) * w, 0.0, (0.5 if _rng.randf() < 0.5 else -0.5) * d)
			geo.tube("solid", e, e + Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.8, 0.6), signf(e.z) * _rng.randf_range(0.5, 1.5)), 0.05, 0.04, rust, 5, 0, Vector2(0.0, 0.6))
		out = Vector3(at.x, 0.0, at.z).normalized() if Vector2(at.x, at.z).length() > 0.5 else Vector3.UP
		radius = maxf(w, d) * 0.5
	var mi := MeshInstance3D.new()
	mi.mesh = geo.merged(mats)
	mi.position = at
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter("power", 0.0)
	mi.set_instance_shader_parameter("damage", 1.0)
	_piece_root.add_child(mi)
	_pieces.append({"node": mi, "seg": int(sp["seg"]), "flat": flat, "out": out, "r": radius, "panel": int(sp["kind"]) == 0})

func _step_prep(count: int) -> void:
	for k in count:
		if _specs.is_empty():
			_prep = false
			return
		_cut_piece(_specs.pop_back())

## The beam is about to cut through here: get the pieces ready while it charges, a few a frame.
func prepare_break() -> void:
	if state == 2 or _prep or _piece_root != null:
		return
	_piece_root = Node3D.new()
	_piece_root.name = "Pieces"
	add_child(_piece_root)
	_list_pieces()
	_prep = true
	set_process(true)

## The hyper beam went through at `at` (world), travelling along `dir`: the tower bursts into its panels and floors.
## The break runs out from where the beam went in; the pieces fly, tumble, and land as rubble.
func blast(at: Vector3, dir: Vector3) -> void:
	if state == 2 or not _blast.is_empty():
		return
	if not _fall.is_empty():
		# the top was already on its way down: it goes with the rest
		(_fall["node"] as Node3D).queue_free()
		for i in range(_segs.size() - 1, remaining - 1, -1):
			_segs.remove_at(i)
		_fall = {}
	if _piece_root == null:
		prepare_break()
	_step_prep(100000)
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.RIGHT
	var standing := remaining
	var top_y := current_height()
	var hp := to_local(at)
	hp.x = clampf(hp.x, -size.x * 0.5, size.x * 0.5)
	hp.z = clampf(hp.z, -size.z * 0.5, size.z * 0.5)
	hp.y = clampf(hp.y, 2.0, maxf(top_y - 2.0, 2.0))
	state = 2
	remaining = 0
	_stack.queue_free()
	_segs.clear()
	_crown_mi = null
	_raise_mound()
	# what the beam leaves standing: broken stubs of the street walls round an open floor
	_crown_mi = MeshInstance3D.new()
	_crown_mi.name = "Ruin"
	_crown_mi.mesh = _crown_mesh(0.0)
	_crown_mi.set_instance_shader_parameter("power", 0.0)
	_crown_mi.set_instance_shader_parameter("damage", 1.0)
	add_child(_crown_mi)
	# the wreck burns: its fires light the rubble
	var glow := OmniLight3D.new()
	glow.name = "FireGlow"
	glow.light_color = Color(1.0, 0.5, 0.18)
	glow.omni_range = maxf(size.x, size.z) * 1.5
	glow.light_energy = 0.0
	glow.shadow_enabled = false
	glow.position = Vector3(0.0, _mound_height() + 5.0, 0.0)
	add_child(glow)
	var tw := create_tween()
	tw.tween_property(glow, "light_energy", ruin_fire_light, 2.5)
	tw.tween_interval(60.0)
	tw.tween_property(glow, "light_energy", ruin_fire_light * 0.3, 25.0)
	var tc := Color(tint.r, tint.g, tint.b) * 0.8
	for pc: Dictionary in _pieces:
		var node: MeshInstance3D = pc["node"]
		if int(pc["seg"]) >= standing:
			node.queue_free()
			continue
		node.visible = true
		node.set_instance_shader_parameter("power", 0.8)
		var from := node.position - hp
		var dist := from.length()
		var near := clampf(1.5 - dist / 30.0, 0.35, 1.5)
		var o: Vector3 = pc["out"]
		var v := from.normalized() * _rng.randf_range(0.4, 1.0) * break_throw_speed * near
		v += dir * _rng.randf_range(0.2, 1.0) * break_throw_speed * 0.8 * near
		v += o * _rng.randf_range(0.2, 0.9) * break_throw_speed * 0.6
		v.y = v.y * 0.5 + _rng.randf_range(1.0, 9.0) * near
		pc["vel"] = v
		pc["wait"] = dist / maxf(break_spread_speed, 1.0) + _rng.randf_range(0.0, 0.18)
		pc["axis"] = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.4, 0.4), _rng.randf_range(-1, 1)).normalized()
		pc["spin"] = _rng.randf_range(-2.6, 2.6) * near
		pc["settle"] = -1.0
		_flying.append(pc)
	_pieces.clear()
	_blast = {"t": 0.0, "slam": false, "top": top_y, "tc": tc}
	if fx != null:
		fx.call("flash", at, 12.0, Color(0.55, 0.8, 1.0), 0.3, 6.0)
		fx.call("sparks", at, 30, Color(0.6, 0.85, 1.0), 22.0, 2.5)
		fx.call("debris", global_position + Vector3(0, hp.y, 0), Vector3(size.x, 8.0, size.z), 46, 20.0, 14.0, tc, 1.5)
		fx.call("dust_box", global_position + Vector3(0, 1.0, 0), Vector3(size.x + 2.0, top_y, size.z + 2.0), 26, 1.2)
	crumbled.emit(self, true)
	set_process(true)

func _step_blast(delta: float, tick: bool) -> void:
	var t: float = float(_blast["t"]) + delta
	_blast["t"] = t
	var tc: Color = _blast["tc"]
	var mh := _mound_height()
	_mound.scale.y = clampf(t / 2.4, 0.04, 1.0)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var puffs := 3 if tick else 0
	for k in range(_flying.size() - 1, -1, -1):
		var pc: Dictionary = _flying[k]
		var node: MeshInstance3D = pc["node"]
		var w: float = pc["wait"]
		if w > 0.0:
			pc["wait"] = w - delta
			if w - delta <= 0.0 and fx != null and _rng.randf() < 0.3:
				fx.call("sparks", node.global_position, 4, Color(1.0, 0.8, 0.45), 9.0, 1.0)
			continue
		var st: float = pc["settle"]
		if st >= 0.0:
			# coming to rest: it rolls onto its side and beds into the heap
			st = minf(st + delta / 0.35, 1.0)
			pc["settle"] = st
			var e := 1.0 - (1.0 - st) * (1.0 - st)
			node.quaternion = (pc["q0"] as Quaternion).slerp(pc["q1"], e)
			node.position = (pc["p0"] as Vector3).lerp(pc["p1"], e)
			if st >= 1.0:
				node.set_instance_shader_parameter("power", 0.0)
				_flying.remove_at(k)
			continue
		var v: Vector3 = pc["vel"]
		v.y -= 21.0 * delta
		pc["vel"] = v
		var p := node.position + v * delta
		node.position = p
		node.rotate(pc["axis"], float(pc["spin"]) * delta)
		if tick:
			# its lights flicker and die as it falls
			node.set_instance_shader_parameter("power", maxf(0.8 - t * 0.3, 0.0))
		if puffs > 0 and fx != null and _rng.randf() < 0.08:
			puffs -= 1
			fx.call("dust", node.global_position, 2.0, 1, 0.3)
		var inside := absf(p.x) < hx and absf(p.z) < hz
		var floor_y := mh * 0.4 if inside else 0.0
		var r: float = pc["r"]
		if p.y - r * 0.35 > floor_y or v.y > 0.0:
			continue
		var keep := _rng.randf() < break_keep_share * (1.15 if inside else 0.8)
		var world := node.global_position
		if fx != null:
			fx.call("dust", Vector3(world.x, 0.3, world.z), r * 0.8, 2, 1.0)
			fx.call("debris", world, Vector3(r, 1.0, r), 3 if keep else 8, 9.0, 6.0, tc, 1.0 if keep else 1.35)
			fx.call("rubble", Vector3(world.x, floor_y, world.z), r * 1.4, 2 if keep else 6, tc)
		if not keep:
			node.queue_free()
			_flying.remove_at(k)
			continue
		var lean := 0.5 if inside else 0.1
		var rest := Basis.from_euler(Vector3(_rng.randf_range(-lean, lean), _rng.randf() * TAU, _rng.randf_range(-lean, lean))) * (pc["flat"] as Basis)
		pc["q0"] = node.quaternion
		pc["q1"] = rest.get_rotation_quaternion()
		pc["p0"] = p
		pc["p1"] = Vector3(p.x, floor_y + (_rng.randf_range(0.2, 0.5) * mh if inside else 0.24), p.z)
		pc["settle"] = 0.0
	if not bool(_blast["slam"]) and t > 0.8:
		_blast["slam"] = true
		slammed.emit(global_position, maxf(size.x, size.z) * 0.5 + 9.0, slam_damage)
	if tick and fx != null and t < 2.6:
		fx.call("dust_box", global_position + Vector3(0, 1.0, 0), Vector3(size.x + 4.0, maxf(float(_blast["top"]) * (1.0 - t / 2.6), 4.0), size.z + 4.0), 2, 1.4)
	if _flying.is_empty() and t > 2.6:
		_blast = {}
		if fx != null:
			fx.call("dust", global_position, maxf(size.x, size.z) * 0.7, 18, 1.2)
			fx.call("rubble", global_position, maxf(size.x, size.z) * 0.8, 44, tc, 1.4)
			for k in 2:
				fx.call("smoke_source", global_position + Vector3(_rng.randf_range(-0.3, 0.3) * size.x, mh * 0.6, _rng.randf_range(-0.3, 0.3) * size.z), 70.0, 3.2, true)
			fx.call("smoke_source", global_position + Vector3(_rng.randf_range(-0.3, 0.3) * size.x, mh * 0.6, _rng.randf_range(-0.3, 0.3) * size.z), 50.0, 2.8, false)
