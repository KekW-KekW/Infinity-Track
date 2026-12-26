extends Node3D
## The world rushing past the Broken Car: snow fields with parallel tracks on both sides, low ruins and a collapsed overpass near by,
## the dead city behind them. Everything is built once into a few chunks that slide along at train speed and wrap round.
## Set `speed` (m/s) and `ground_y` before adding it to the tree; call advance(delta) every frame.

const Kit := preload("res://scripts/lost_city_meshes.gd")
const Props := preload("res://scripts/lost_city_props.gd")
const Buildings := preload("res://scripts/lost_city_buildings.gd")
const Vehicles := preload("res://scripts/lost_city_vehicles.gd")
const Mats := preload("res://scripts/broken_car_materials.gd")

const NEAR_LOOP := 340.0
const FAR_LOOP := 760.0
const CENTER_Z := -20.0
const SLEEPER := 1.5
## The skyline drifts by slower than it really would, so the ruined towers can be taken in through the breach.
const FAR_SPEED := 0.3

var speed: float = 34.0
var ground_y: float = -2.8

var _m: Kit
var _p: Props
var _b: Buildings
var _mats: Dictionary
var _noise := FastNoiseLite.new()
var _chunks: Array[Dictionary] = []
var _tracks: Array[Node3D] = []
var _grounds: Array[ShaderMaterial] = []
var _run: float = 0.0

func _ready() -> void:
	_m = Kit.new(909)
	_p = Props.new(_m)
	_b = Buildings.new(_m, _p, Vehicles.new(_m))
	_mats = Mats.city()
	_noise.seed = 31
	_noise.frequency = 0.05
	_noise.fractal_octaves = 3
	_ground()
	_track()
	_near()
	_far()
	for a: String in ["near0", "near1", "near2", "near3"]:
		_place(a, NEAR_LOOP, 1.0)
	for a: String in ["far0", "far1", "far2", "far3"]:
		_place(a, FAR_LOOP, FAR_SPEED)
	_m = null
	_p = null
	_b = null
	advance(0.0)

func _place(a: String, loop: float, mult: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = a
	mi.mesh = _m.commit(a, _mats)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_chunks.append({"n": mi, "o": float(int(a.right(1))) * loop / 4.0, "loop": loop, "m": mult})

func advance(delta: float) -> void:
	_run += speed * delta
	for c in _chunks:
		var l: float = c.loop
		c.n.position.z = CENTER_Z - l * 0.5 + fposmod(c.o + _run * float(c.m), l)
	var t := fposmod(_run, SLEEPER)
	for n in _tracks:
		n.position.z = t
	for g in _grounds:
		g.set_shader_parameter("scroll", _run)

# ---------------------------------------------------------------- snow field and rails

## Cross-section of the snow beside the train: shallow ditch, the bank the Snowman runs on (right), then the open field.
func _bed(x: float) -> float:
	var a := absf(x)
	var y := lerpf(-0.15, 1.1, smoothstep(12.2, 15.0, a)) - lerpf(0.0, 1.25, smoothstep(18.6, 20.8, a))
	if a < 12.2:
		y = -0.15
	return y + smoothstep(34.0, 60.0, a) * 0.7

func _ground() -> void:
	var mat := Mats.snow({"ripple": 1.6})
	_grounds.append(mat)
	var m := Kit.new(1)
	m.use("snow")
	var xs := [-420.0, -220.0, -130.0, -80.0, -56.0, -44.0, -36.0, -31.0, -28.0, -25.5, -23.0, -21.6, -20.4, -19.4, -18.5, -17.0, -15.5, -14.4, -13.4, -12.4, -11.4, -8.0, -3.0, 3.0, 8.0, 11.4, 12.4, 13.4, 14.4, 15.5, 17.0, 18.5, 19.4, 20.4, 21.6, 23.0, 25.5, 28.0, 31.0, 36.0, 44.0, 56.0, 80.0, 130.0, 220.0, 420.0]
	var pts := PackedVector3Array()
	var nz := 40
	for x: float in xs:
		for j in nz + 1:
			pts.append(Vector3(x, _bed(x), lerpf(260.0, -320.0, float(j) / nz)))
	m.patch(pts, xs.size() - 1, nz)
	var mi := MeshInstance3D.new()
	mi.name = "SnowField"
	mi.mesh = m.commit("main", {"snow": mat})
	mi.position.y = ground_y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _track() -> void:
	var m := Kit.new(5)
	for q: Array in [[0.0, 200.0], [22.6, 420.0], [27.4, 420.0], [-22.6, 420.0], [-27.4, 420.0]]:
		var x: float = q[0]
		var l: float = q[1]
		m.area("t%d" % int(x))
		var y := _bed(x)
		# ballast shoulder half buried in snow
		m.use("ballast", Color(0.62, 0.66, 0.72))
		m.push(Transform3D(Basis(Vector3.RIGHT, Vector3.UP, Vector3.BACK), Vector3(x, y, CENTER_Z)))
		m.prism(PackedVector2Array([Vector2(-2.2, -0.1), Vector2(2.2, -0.1), Vector2(1.5, 0.2), Vector2(-1.5, 0.2)]), -l * 0.5, l * 0.5)
		var n := int(l / SLEEPER)
		for k in n:
			var z := -l * 0.5 + k * SLEEPER
			m.use("wood", Color(0.55, 0.47, 0.4))
			m.box(Vector3(m.rf(-0.03, 0.03), 0.22, z), Vector3(2.7, 0.18, 0.5), 0.0)
		for s: float in [-0.75, 0.75]:
			m.use("rustmetal", Color(0.46, 0.36, 0.3, 1.0))
			m.box(Vector3(s, 0.33, 0), Vector3(0.2, 0.05, l))
			m.box(Vector3(s, 0.41, 0), Vector3(0.05, 0.16, l))
			m.use("metal", Color(0.62, 0.66, 0.7))
			m.box(Vector3(s, 0.5, 0), Vector3(0.1, 0.05, l))
		m.pop()
		var mi := MeshInstance3D.new()
		mi.name = "Track_%d" % int(x)
		mi.mesh = m.commit("t%d" % int(x), _mats)
		mi.position.y = ground_y
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_tracks.append(mi)

# ---------------------------------------------------------------- close by: poles, ruins, the overpass

func _mound(c: Vector3, rx: float, rz: float, h: float) -> void:
	_m.use("snow")
	var ph := _m.rf(0, 400)
	var pts := PackedVector3Array()
	for i in 6:
		var v := float(i) / 5.0
		for j in 15:
			var a := TAU * float(j % 14) / 14.0
			var rr := v * (1.0 + 0.5 * _noise.get_noise_2d(cos(a) * 14.0 + ph, sin(a) * 14.0))
			pts.append(c + Vector3(cos(a) * rx * rr, h * pow(1.0 - v * v, 1.2) * (1.0 + 0.5 * _noise.get_noise_2d(cos(a) * 20.0 + ph, v * 20.0)) - 0.3 * v, sin(a) * rz * rr))
	_m.patch(pts, 5, 14, Vector2.ONE, true)

func _near() -> void:
	var cl := NEAR_LOOP / 4.0
	for k in 4:
		_m.area("near%d" % k)
		for side: float in [-1.0, 1.0]:
			# telegraph poles with wires, leaning
			for j in 2:
				var z := -cl * 0.5 + cl * (j + 0.5) * 0.5
				_pole(Vector3(side * 32.0, ground_y, z), side, cl * 0.5)
			for j in 9:
				_mound(Vector3(side * _m.rf(33.0, 90.0), ground_y - 0.1, _m.rf(-cl * 0.5, cl * 0.5)), _m.rf(2.0, 7.0), _m.rf(3.0, 10.0), _m.rf(0.6, 2.6))
			for j in 7:
				_bush(Vector3(side * _m.rf(34.0, 60.0), ground_y, _m.rf(-cl * 0.5, cl * 0.5)), _m.rf(1.4, 3.2))
	# low ruins, left then right: chunk, side, x, z, w, d, h, bites
	for q: Array in [
			[0, -1.0, 52.0, 12.0, 15.0, 22.0, 11.0], [0, 1.0, 58.0, -18.0, 18.0, 16.0, 15.0], [1, -1.0, 60.0, -24.0, 14.0, 18.0, 19.0], [1, 1.0, 50.0, 20.0, 14.0, 24.0, 8.0],
			[2, -1.0, 50.0, 24.0, 13.0, 16.0, 8.0], [2, 1.0, 64.0, 2.0, 18.0, 18.0, 23.0], [3, -1.0, 66.0, 6.0, 20.0, 16.0, 26.0], [3, 1.0, 52.0, -26.0, 16.0, 14.0, 12.0],
			[0, -1.0, 78.0, -22.0, 16.0, 16.0, 24.0], [2, -1.0, 76.0, -14.0, 18.0, 18.0, 30.0], [1, 1.0, 82.0, -16.0, 18.0, 20.0, 31.0], [3, 1.0, 80.0, 18.0, 20.0, 18.0, 27.0],
			[1, -1.0, 92.0, 4.0, 21.0, 21.0, 50.0], [3, -1.0, 98.0, -30.0, 24.0, 20.0, 40.0], [2, 1.0, 94.0, -8.0, 21.0, 21.0, 52.0], [0, 1.0, 100.0, 24.0, 22.0, 24.0, 42.0]]:
		_m.area("near%d" % q[0])
		_ruin(Vector3(q[1] * q[2], ground_y, q[3]), q[4], q[5], q[6], Color(0.62, 0.64, 0.66) if _m.chance(0.6) else Color(0.66, 0.56, 0.48))
	for k in 4:
		_overpass(-1.0 if k % 2 == 0 else 1.0, k, 34.0)

func _pole(c: Vector3, side: float, span: float) -> void:
	_m.at(c, 0.0, _m.rf(-0.05, 0.05), _m.rf(-0.06, 0.06))
	_m.use("wood", Color(0.42, 0.34, 0.28))
	_m.cyl(Vector3(0, -0.5, 0), 0.17, 9.4, 8, 0.11)
	for y: float in [7.4, 8.3]:
		_m.box(Vector3(0, y, 0), Vector3(2.5, 0.16, 0.14), 0.02)
		_m.use("snow")
		_m.box(Vector3(0, y + 0.12, 0), Vector3(2.4, 0.1, 0.15), 0.04)
		_m.use("wood", Color(0.42, 0.34, 0.28))
	_m.pop()
	for x: float in [-1.1, 1.1]:
		_m.cable(c + Vector3(x, 8.45, 0), c + Vector3(x, 8.45, span), 1.4, 0.03, 10, Color(0.06, 0.065, 0.07))
	_m.cable(c + Vector3(-1.1 * side, 7.55, 0), c + Vector3(-1.1 * side, 7.55, span), 2.2, 0.03, 10, Color(0.06, 0.065, 0.07))

## Bare, rimed scrub.
func _bush(c: Vector3, s: float) -> void:
	for k in 9:
		var a := _m.rf(0, TAU)
		var d := Vector3(cos(a), _m.rf(0.7, 1.6), sin(a)).normalized()
		_m.use("wood", Color(0.75, 0.78, 0.82) if k % 2 == 0 else Color(0.3, 0.28, 0.27))
		var e := c + d * s * _m.rf(0.6, 1.0)
		_m.tube(PackedVector3Array([c, c.lerp(e, 0.5) + Vector3(0, 0.1 * s, 0), e]), 0.05, 0.015, 4, false)
		for j in 2:
			var f := (d + Vector3(_m.rf(-0.9, 0.9), _m.rf(-0.1, 0.6), _m.rf(-0.9, 0.9))).normalized()
			_m.tube(PackedVector3Array([c.lerp(e, 0.5 + 0.25 * j), c.lerp(e, 0.5 + 0.25 * j) + f * s * 0.45]), 0.028, 0.01, 3, false)
	_mound(c, s * 0.7, s * 0.7, s * 0.3)

## Shelled building: skin of windows with a corner blown off, floors and columns standing in the hole, snow on every ledge.
func _ruin(c: Vector3, w: float, d: float, h: float, tint: Color) -> void:
	_m.at(c, _m.rf(-0.1, 0.1))
	var u := 0.15 if _m.chance(0.5) else 0.85
	_b.skyscraper(w, d, h, tint, [[-1, u, h * 0.98, w * 0.42, h * 0.42], [-1, 1.0 - u, h, w * 0.3, h * 0.2], [_m.rng.randi() % 4, _m.rf(0.3, 0.7), h * 0.35, w * 0.16, h * 0.14]])
	_floors(w, d, h)
	_m.use("snow")
	_m.pop()
	for k in 5:
		var a := _m.rf(0, TAU)
		_mound(c + Vector3(cos(a) * w * 0.6, 0, sin(a) * d * 0.6), _m.rf(3.0, 6.0), _m.rf(3.0, 6.0), _m.rf(1.2, 3.0))
	_p.rubble(c + Vector3(-signf(c.x) * w * 0.62, 0.0, _m.rf(-0.3, 0.3) * d), 3.4, 4.6, 2.0, 12, Color(0.75, 0.77, 0.8))

## Broken floor plates, columns and bent reinforcement on top of a ruin.
func _floors(w: float, d: float, h: float) -> void:
	var y := h * 0.62
	while y < h * 1.04:
		_m.use("concrete", Color(0.6, 0.62, 0.64))
		var f := _m.rf(0.55, 0.95)
		_m.box(Vector3(_m.rf(-0.1, 0.1) * w, y, _m.rf(-0.1, 0.1) * d), Vector3(w * f, 0.4, d * _m.rf(0.55, 0.95)), 0.04)
		y += 3.6
	for k in 9:
		var q := Vector3(_m.rf(-0.46, 0.46) * w, h * 0.6, _m.rf(-0.46, 0.46) * d)
		_m.use("concrete", Color(0.58, 0.6, 0.62))
		_m.box(q + Vector3(0, h * 0.24, 0), Vector3(0.5, h * _m.rf(0.4, 0.56), 0.5), 0.03)
		_m.use("rustmetal", Color(0.36, 0.28, 0.24, 1.0))
		for j in 3:
			var t := q + Vector3(_m.rf(-0.2, 0.2), h * 0.46, _m.rf(-0.2, 0.2))
			_m.tube(PackedVector3Array([t, t + Vector3(_m.rf(-0.4, 0.4), 1.2, _m.rf(-0.4, 0.4)), t + Vector3(_m.rf(-1.2, 1.2), _m.rf(1.6, 3.0), _m.rf(-1.2, 1.2))]), 0.05, 0.03, 4, false)

## Elevated motorway curving along the line and broken in the middle: box girder, parapets, rails, lamp posts, hammerhead piers.
func _overpass(side: float, chunk: int, x0: float) -> void:
	_m.area("near%d" % chunk)
	var pts := PackedVector3Array()
	for k in 33:
		var t := k / 32.0
		var z := lerpf(84.0, -84.0, t)
		var x := x0 + 34.0 * pow(absf(t - 0.42) * 1.75, 2.0)
		pts.append(Vector3(side * x, ground_y + 10.5 + 1.2 * sin(t * 3.0), z))
	for k in 32:
		if k in [12, 13, 14]: # the fallen span
			continue
		_deck_piece(pts[k], pts[k + 1], side)
		if k % 5 == 2:
			_pier(pts[k])
		if k % 4 == 1:
			_lamp_post(pts[k], (pts[k + 1] - pts[k]).normalized(), side)
	# the span that came down: one end on the ground, one still hanging on its bars
	var a := pts[12]
	var b := pts[15]
	_deck_piece(a + Vector3(0, -0.9, 0), a.lerp(b, 0.42) + Vector3(0, -6.6, 0), side)
	_deck_piece(b + Vector3(0, -7.5, 0) + (b - a) * 0.02, a.lerp(b, 0.6) + Vector3(0, -9.6, 0), side)
	for e: Array in [[a, 1.0], [b, -1.0]]:
		var q: Vector3 = e[0]
		var d := (b - a).normalized() * float(e[1])
		var s := d.cross(Vector3.UP)
		_m.use("rustmetal", Color(0.4, 0.3, 0.25, 1.0))
		for k in 13:
			var o := q + s * lerpf(-4.4, 4.4, k / 12.0) + Vector3(0, _m.rf(-1.0, 0.2), 0)
			_m.tube(PackedVector3Array([o, o + d * 0.8 + Vector3(0, -0.2, 0), o + d * _m.rf(1.2, 2.4) + Vector3(0, -_m.rf(0.6, 1.8), 0)]), 0.06, 0.04, 4, false)
		_m.cable(q + s * 4.0, q + d * 16.0 + s * 3.0 + Vector3(0, -1.5, 0), 3.2, 0.06, 12, Color(0.07, 0.07, 0.075))
	for k in 4:
		_p.rubble(a.lerp(b, 0.3 + 0.14 * k) * Vector3(1, 0, 1) + Vector3(_m.rf(-2, 2), ground_y, 0), 3.4, 3.0, 2.2, 12, Color(0.75, 0.77, 0.8))

func _deck_piece(a: Vector3, b: Vector3, side: float) -> void:
	var d := b - a
	var l := d.length()
	_m.push(Transform3D(Basis.looking_at(d, Vector3.UP), (a + b) * 0.5))
	l *= 1.02
	_m.use("concrete", Color(0.70, 0.72, 0.74))
	_m.box(Vector3(0, -0.25, 0), Vector3(10.4, 0.5, l), 0.03)
	_m.use("concrete", Color(0.52, 0.54, 0.56))
	_m.box(Vector3(0, -1.1, 0), Vector3(5.6, 1.4, l), 0.1)
	for s: float in [-1.0, 1.0]:
		_m.use("concrete", Color(0.62, 0.64, 0.66))
		_m.box(Vector3(s * 5.05, 0.3, 0), Vector3(0.36, 1.1, l), 0.04)
		_m.box(Vector3(s * 4.9, -0.62, 0), Vector3(0.7, 0.34, l), 0.05)
		_m.use("rustmetal", Color(0.45, 0.42, 0.4, 0.8))
		_m.tube(PackedVector3Array([Vector3(s * 5.05, 1.35, -l * 0.5), Vector3(s * 5.05, 1.35, l * 0.5)]), 0.05, 0.05, 5, false)
		for k in 3:
			_m.box(Vector3(s * 5.05, 1.1, lerpf(-l * 0.4, l * 0.4, k / 2.0)), Vector3(0.07, 0.6, 0.07))
		_m.use("snow")
		_m.box(Vector3(s * 5.05, 0.9, 0), Vector3(0.44, 0.16, l), 0.06)
	_m.use("snow")
	_m.box(Vector3(0, 0.1, 0), Vector3(9.7, 0.3, l), 0.1)
	_m.use("ice")
	for k in 7:
		var q := Vector3(-side * 5.25, -0.45, _m.rf(-l * 0.5, l * 0.5))
		var h := _m.rf(0.5, 1.9)
		_m.tube(PackedVector3Array([q, q - Vector3(0, h * 0.4, 0), q - Vector3(0, h, 0)]), 0.1, 0.01, 5, false)
	_m.pop()

func _pier(q: Vector3) -> void:
	_m.use("concrete", Color(0.6, 0.62, 0.64))
	var h := q.y - ground_y - 1.8
	_m.at(Vector3(q.x, ground_y, q.z))
	_m.box(Vector3(0, h * 0.5 - 0.4, 0), Vector3(2.4, h + 0.8, 1.9), 0.2)
	_m.push(Transform3D(Basis.IDENTITY, Vector3(0, h, -1.1)))
	_m.prism(PackedVector2Array([Vector2(-1.2, -2.2), Vector2(1.2, -2.2), Vector2(4.2, -0.5), Vector2(4.2, 0.1), Vector2(-4.2, 0.1), Vector2(-4.2, -0.5)]), 0.0, 2.2, 0.08)
	_m.pop()
	_m.pop()
	_mound(Vector3(q.x, ground_y, q.z), 3.6, 3.2, 1.3)

func _lamp_post(q: Vector3, d: Vector3, side: float) -> void:
	var s := Vector3(side, 0, 0)
	var f := q + s * 4.9
	_m.use("rustmetal", Color(0.42, 0.42, 0.43, 0.6))
	_m.tube(PackedVector3Array([f, f + Vector3(0, 5.2, 0), f + Vector3(0, 6.2, 0) - s * 0.5, f + Vector3(0, 6.5, 0) - s * 1.6, f + Vector3(0, 6.45, 0) - s * 2.6]), 0.11, 0.06, 6, false)
	_m.at(f + Vector3(0, 6.4, 0) - s * 2.8)
	_m.box(Vector3.ZERO, Vector3(0.9, 0.16, 0.36), 0.04)
	_m.use("snow")
	_m.box(Vector3(0, 0.12, 0), Vector3(0.85, 0.12, 0.34), 0.05)
	_m.pop()

# ---------------------------------------------------------------- the dead city

func _far() -> void:
	var cl := FAR_LOOP / 4.0
	for k in 4:
		_m.area("far%d" % k)
		for side: float in [-1.0, 1.0]:
			for j in 3: # the tall wrecks, one in each group ripped open to its floors
				var z := -cl * 0.5 + cl * (j + 0.5) / 3.0 + _m.rf(-14.0, 14.0)
				var x := side * _m.rf(104.0, 138.0)
				var w := _m.rf(20.0, 30.0)
				var h := _m.rf(52.0, 92.0) if j == 1 else _m.rf(30.0, 58.0)
				_m.at(Vector3(x, ground_y, z), _m.rf(-0.15, 0.15))
				var tint := Kit.shade(Color(0.60, 0.62, 0.64), _m.rf(0.85, 1.1))
				_b.skyscraper(w, w * _m.rf(0.8, 1.1), h, tint, [[-1, 0.9 if j == 1 else 0.1, h * 0.9, w * 0.6, h * 0.34], [-1, 0.2, h, w * 0.4, h * 0.12], [_m.rng.randi() % 4, 0.5, h * 0.4, w * 0.2, h * 0.1]], 0.0, 22.0)
				if j == 1:
					_floors(w, w, h)
				_m.pop()
			for j in 7: # plain blocks fading into the storm
				var z := -cl * 0.5 + cl * (j + _m.rf(0.2, 0.8)) / 7.0
				var w := _m.rf(18.0, 36.0)
				var h := _m.rf(26.0, 110.0)
				_m.at(Vector3(side * _m.rf(170.0, 270.0), ground_y, z), _m.rf(-0.2, 0.2))
				_b.skyscraper(w, w, h, Color(0.58, 0.61, 0.64), [], 0.0, 26.0)
				_m.pop()
			for j in 6:
				_mound(Vector3(side * _m.rf(92.0, 120.0), ground_y, _m.rf(-cl * 0.5, cl * 0.5)), _m.rf(10.0, 22.0), _m.rf(14.0, 30.0), _m.rf(3.0, 7.0))
