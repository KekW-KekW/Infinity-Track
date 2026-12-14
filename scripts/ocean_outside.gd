extends RefCounted
## What the Ocean car's windows look out on: a seabed that drops into the deep, rock spires, a broken railway viaduct with a carriage still
## hanging from it, a sunken ship, lit domes far off, fish schools and a whale that passes by. Only silhouettes and lights: nothing here has
## colliders. ocean_car_1.gd calls build() once and swim() every frame.

const Kit := preload("res://scripts/lost_city_meshes.gd")
const Builder := preload("res://scripts/ocean_builder.gd")

var m: Kit
var whale: MeshInstance3D
var _whale_t := 0.15

## Seabed outside, x measured from the centre of the car.
static func floor_y(x: float, z: float) -> float:
	var d := absf(x) - 13.0
	var y := 0.25 - 2.2 * smoothstep(1.5, 12.0, d) - 7.0 * smoothstep(13.0, 46.0, d)
	y += 1.5 * Builder.nz(x, z, 0.055) * smoothstep(0.5, 8.0, d) + 0.45 * Builder.nz(x, z, 0.19) * smoothstep(0.0, 3.0, d) + 0.14 * Builder.nz(x, z, 0.6)
	var ridge := 1.0 - absf(Builder.nz(x + 70.0, z, 0.034))
	y += 5.5 * pow(ridge, 5.0) * smoothstep(8.0, 22.0, d)
	for b: Array in [[-1.0, Builder.RIB0 - Builder.BAY * 5.5], [1.0, Builder.RIB0 - Builder.BAY * 7.5]]: # keeps level with the mounds in the breaches
		if signf(x) == b[0]:
			var dz := (z - float(b[1])) / 3.4
			y += 1.5 * exp(-dz * dz) * (1.0 - smoothstep(0.5, 7.0, d))
	return y

func build(parent: Node3D, mats: RefCounted, flora: RefCounted) -> void:
	m = Kit.new(5150)
	var dict := {
		"seabed": mats.seabed({"life": 0.6}), "rock": mats.seabed({"rock_bias": 0.4, "life": 0.6}),
		"beam": mats.sunken("paint", {"scale": 0.6, "rust_amount": 0.5, "film": 0.6, "plate": 0.0}),
		"hull": mats.sunken("rust", {"scale": 0.4, "rust_amount": 0.4, "film": 0.7, "silt": 0.8}),
		"wood": mats.sunken("wood", {"scale": 0.5, "rust_amount": 0.0, "film": 0.7, "metal": 0.0}),
		"cyan": mats.glow(Color(0.25, 0.9, 1.0), 2.4), "magenta": mats.glow(Color(1.0, 0.3, 0.8), 2.2), "warm": mats.glow(Color(1.0, 0.78, 0.42), 2.6),
		"rubber": mats.plain(0.7, 0.0),
	}
	_terrain()
	_spires()
	_viaduct()
	_ship()
	_domes()
	for a: String in m.areas:
		var mi := MeshInstance3D.new()
		mi.name = "Outside_" + a
		mi.mesh = m.commit(a, dict)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh.get_surface_count() > 0:
			parent.add_child(mi)
	_gardens(flora)
	_add_whale(parent, mats)
	for q: Array in [ # centre, loop, fish, size, speed, colour
		[Vector3(23, 3.5, 2), Vector3(5, 0.8, 8), 150, 0.55, 0.15, Color(0.62, 0.74, 0.80)], [Vector3(-24, 2.5, -20), Vector3(6, 1.0, 10), 170, 0.6, -0.13, Color(0.75, 0.60, 0.36)],
		[Vector3(22, 4.5, -44), Vector3(4.5, 1.0, 9), 150, 0.5, 0.17, Color(0.52, 0.70, 0.84)], [Vector3(-21, 4, -56), Vector3(4, 0.8, 6), 120, 0.55, -0.18, Color(0.82, 0.46, 0.52)],
		[Vector3(0, 13, -24), Vector3(8, 1.2, 20), 190, 0.55, 0.10, Color(0.55, 0.72, 0.82)],
		[Vector3(7.8, 5.2, -14), Vector3(2.4, 0.4, 7.5), 54, 0.13, 0.22, Color(0.95, 0.62, 0.22)], [Vector3(-8.4, 4.6, -50), Vector3(2.0, 0.4, 8.0), 54, 0.12, -0.24, Color(0.36, 0.80, 0.95)]]:
		parent.add_child(_school(q[0], q[1], q[2], q[3], q[4], q[5], mats))

func _terrain() -> void:
	for s: float in [-1.0, 1.0]:
		m.area("bed_l" if s < 0.0 else "bed_r")
		m.use("seabed", Color(0, 0, 0, 1))
		var nu := 30
		var nv := 76
		var pts := PackedVector3Array()
		for i in nu + 1:
			var t := float(i) / nu
			var x := s * (13.15 + 50.0 * pow(t, 1.5))
			for j in nv + 1:
				var z := 38.0 - 132.0 * j / nv
				pts.append(Vector3(x, floor_y(x, z), z))
		m.patch(pts, nu, nv, Vector2.ONE, s < 0.0)

func _spires() -> void:
	m.area("spires")
	m.use("rock", Color(1, 0, 0, 1))
	for k in 26:
		var s := -1.0 if k % 2 == 0 else 1.0
		var x := s * (13.0 + m.rf(9.0, 32.0))
		var z := lerpf(26.0, -84.0, (k + m.rf(0, 1)) / 26.0)
		if s > 0.0 and z > -40.0 and z < -12.0 and x < 36.0 or s < 0.0 and z < 4.0 and z > -50.0 and x > -33.0 and x < -20.0:
			continue
		var h := m.rf(6.0, 17.0)
		var r := m.rf(1.3, 3.0)
		var y0 := floor_y(x, z) - 1.0
		var lean := Vector3(m.rf(-2.0, 2.0), 0, m.rf(-2.0, 2.0))
		var nu := 14
		var nv := 14
		var pts := PackedVector3Array()
		for i in nu + 1:
			var a := TAU * (i % nu) / nu
			for j in nv + 1:
				var t := float(j) / nv
				var w := r * (1.25 - t) * (0.85 + 0.2 * sin(t * 14.0 + k)) + 0.1
				w *= 1.0 + 0.35 * Builder.nz(cos(a) * 1.3 + k * 5.0, sin(a) * 1.3 + t * 3.4, 1.0)
				if j == nv:
					w = 0.0
				pts.append(Vector3(x + cos(a) * w, y0 + h * t, z + sin(a) * w) + lean * t * t)
		m.patch(pts, nu, nv, Vector2.ONE, true)

## Railway viaduct on trestle towers, running past the left windows; two spans are gone and a carriage hangs off the end.
func _viaduct() -> void:
	m.area("viaduct")
	var x := -25.0
	var top := 7.0
	var c := Color(0.36, 0.40, 0.40, 1.0)
	for k in 8:
		var z := 16.0 - k * 10.5
		var gone := k == 4
		var y0 := floor_y(x, z) - 0.5
		var t := top if not gone else 1.5
		m.use("beam", c)
		for s: float in [-1.0, 1.0]:
			for e: float in [-1.0, 1.0]:
				m.beam(Vector3(x + s * 2.2, y0, z + e * 1.0), Vector3(x + s * 1.1, t, z + e * 0.8), 0.3, 0.3)
		var y := y0 + 2.0
		var i := 0
		while y < t - 1.0: # bracing
			var w0 := lerpf(2.2, 1.1, (y - y0) / (top - y0))
			var w1 := lerpf(2.2, 1.1, (y + 2.4 - y0) / (top - y0))
			for e: float in [-1.0, 1.0]:
				m.beam(Vector3(x - w0, y, z + e * 0.9), Vector3(x + w0, y, z + e * 0.9), 0.16, 0.2)
				if y + 2.4 < t + 0.3:
					m.beam(Vector3(x - w0, y, z + e * 0.9), Vector3(x + w1, y + 2.4, z + e * 0.9), 0.12, 0.12)
					m.beam(Vector3(x + w0, y, z + e * 0.9), Vector3(x - w1, y + 2.4, z + e * 0.9), 0.12, 0.12)
			y += 2.4
			i += 1
		if gone or k == 3 or k == 7: # span to the next tower
			continue
		var z1 := z - 10.5
		for s: float in [-1.0, 1.0]:
			m.beam(Vector3(x + s * 0.8, top + 0.3, z + 0.3), Vector3(x + s * 0.8, top + 0.3, z1 - 0.3), 0.22, 0.7)
			m.beam(Vector3(x + s * 0.72, top + 0.95, z + 0.5), Vector3(x + s * 0.72, top + 0.95, z1 - 0.5), 0.09, 0.14)
		m.use("wood", Color(0.6, 0.5, 0.4, 0.0))
		for j in 13:
			if m.chance(0.88):
				m.box(Vector3(x + m.rf(-0.1, 0.1), top + 0.78, z - 0.4 - j * 0.8), Vector3(2.7, 0.16, 0.26))
	# carriage hanging from the broken end
	m.push_abs(Transform3D(Basis.from_euler(Vector3(-0.85, 0.0, 0.08)), Vector3(x, top - 1.8, -18.6)))
	m.use("hull", Color(0.55, 0.62, 0.60, 1.0))
	m.box(Vector3(0, 1.4, 0), Vector3(2.7, 0.9, 10.5), 0.08)
	m.box(Vector3(0, 3.0, 0), Vector3(2.7, 0.5, 10.5), 0.12)
	m.box(Vector3(0, 3.35, 0), Vector3(2.2, 0.3, 10.2), 0.12)
	m.box(Vector3(0, 2.2, -5.1), Vector3(2.7, 1.6, 0.2))
	m.box(Vector3(0, 2.2, 5.1), Vector3(2.7, 1.6, 0.2))
	for s: float in [-1.0, 1.0]:
		for j in 8:
			m.box(Vector3(s * 1.28, 2.2, -5.0 + j * 1.43), Vector3(0.12, 1.2, 0.34))
	m.box(Vector3(0, 0.6, 3.2), Vector3(2.2, 0.7, 2.4), 0.1)
	m.box(Vector3(0, 0.6, -3.2), Vector3(2.2, 0.7, 2.4), 0.1)
	m.use("warm")
	for j in [1, 2, 5]: # a few windows still lit
		m.box(Vector3(1.24, 2.2, -4.28 + j * 1.43), Vector3(0.03, 0.8, 0.95))
	m.pop()
	m.cable(Vector3(x + 0.8, top, -16.0), Vector3(x + 0.8, 3.0, -25.5), 1.0, 0.05)

## Old steamer lying on her side to the right of the car.
func _ship() -> void:
	m.area("ship")
	m.push_abs(Transform3D(Basis.from_euler(Vector3(0.06, 0.35, -0.42)), Vector3(31.0, floor_y(31.0, -26.0) + 2.2, -26.0)))
	m.use("hull", Color(0.62, 0.56, 0.52, 1.0))
	var nu := 26
	var nv := 10
	var l := 27.0
	for side in 2:
		var pts := PackedVector3Array()
		for i in nu + 1:
			var t := float(i) / nu
			var w := 3.4 * pow(sin(PI * clampf(t * 0.94 + 0.05, 0.0, 1.0)), 0.55)
			var keel := -2.6 + 2.0 * pow(absf(t - 0.5) * 2.0, 4.0)
			var rim := 2.2 + 1.4 * pow(absf(t - 0.45) * 2.0, 2.0)
			for j in nv + 1:
				var a := lerpf(-1.0, 1.0, float(j) / nv)
				var k := absf(a)
				pts.append(Vector3(signf(a) * w * pow(k, 0.45), lerpf(keel, rim, pow(k, 1.7)), l * (t - 0.5)))
		m.patch(pts, nu, nv, Vector2.ONE, side == 0)
	m.use("wood", Color(0.5, 0.42, 0.34, 0.0))
	m.box(Vector3(0, 1.9, -2.0), Vector3(5.6, 0.2, 14.0))
	m.use("beam", Color(0.42, 0.40, 0.38, 1.0))
	m.box(Vector3(0, 3.3, 1.5), Vector3(3.6, 2.6, 5.0), 0.15)
	m.box(Vector3(0, 5.4, 2.4), Vector3(2.8, 1.6, 2.6), 0.15)
	m.tube(PackedVector3Array([Vector3(0, 3.5, -1.8), Vector3(0.2, 8.2, -2.4)]), 0.75, 0.7, 12)
	m.tube(PackedVector3Array([Vector3(0, 2.0, -8.5), Vector3(0.1, 11.5, -8.9)]), 0.17, 0.08, 6)
	m.tube(PackedVector3Array([Vector3(-1.8, 8.6, -8.8), Vector3(1.8, 8.8, -8.8)]), 0.08, 0.06, 5)
	m.cable(Vector3(0.1, 11.3, -8.9), Vector3(0, 6.2, 2.2), 1.6, 0.04)
	m.cable(Vector3(0.1, 11.3, -8.9), Vector3(0, 3.9, -12.8), 0.6, 0.04)
	for j in 9: # deck rail
		m.tube(PackedVector3Array([Vector3(-2.9, 2.2, -9.0 + j * 2.0), Vector3(-3.0, 3.5, -9.0 + j * 2.0)]), 0.05, 0.05, 4)
	m.use("warm")
	for j in 3:
		m.box(Vector3(-1.83, 3.6, 0.2 + j * 1.3), Vector3(0.04, 0.5, 0.5))
	m.use("magenta")
	m.box(Vector3(0, 11.6, -8.9), Vector3(0.2, 0.25, 0.2))
	m.pop()

## Lit domes of an abandoned station, far off.
func _domes() -> void:
	m.area("domes")
	for q: Array in [[-42.0, -62.0, 5.5], [-49.0, -52.0, 3.6], [44.0, 8.0, 5.0], [50.0, -2.0, 3.4], [43.0, -70.0, 4.4]]:
		var y := floor_y(q[0], q[1]) + 1.0
		var r: float = q[2]
		m.push_abs(Transform3D(Basis.IDENTITY, Vector3(q[0], y, q[1])))
		m.use("beam", Color(0.36, 0.44, 0.46, 0.8))
		m.lathe(PackedVector2Array([Vector2(r * 1.1, -2.0), Vector2(r * 1.1, 0.4), Vector2(r, 0.6), Vector2(r * 0.94, r * 0.4), Vector2(r * 0.7, r * 0.74), Vector2(r * 0.34, r * 0.95), Vector2(0, r)]), 18, true)
		m.tube(PackedVector3Array([Vector3(0, r, 0), Vector3(0, r + 3.0, 0)]), 0.12, 0.05, 5)
		for k in 22:
			var a := TAU * k / 22.0
			var e: float = [0.16, 0.45][k % 2]
			var p := Vector3(cos(a) * cos(e), sin(e), sin(a) * cos(e)) * r * 1.0
			if m.chance(0.75):
				m.use("cyan" if k % 5 != 0 else "magenta")
				m.push(Transform3D(Basis(Vector3.UP, PI * 0.5 - a), p))
				m.box(Vector3.ZERO, Vector3(0.75, 0.34, 0.3))
				m.pop()
		m.use("magenta")
		m.box(Vector3(0, r + 3.0, 0), Vector3(0.3, 0.3, 0.3))
		m.pop()

func _gardens(flora: RefCounted) -> void:
	for k in 120:
		var s := -1.0 if k % 2 == 0 else 1.0
		var d := 1.2 + 24.0 * pow(m.rf(0, 1), 1.5)
		var z := m.rf(-82.0, 26.0)
		var x := s * (13.4 + d)
		var y := floor_y(x, z)
		flora.put_variant("kelp", [0, 4][k % 2], Vector3(x, y, z), m.rf(0.9, 1.7) + d * 0.045, Vector3.UP, INF, Kit.shade(Color.WHITE, m.rf(0.6, 0.9)))
	for k in 120:
		var s := -1.0 if k % 2 == 0 else 1.0
		var x := s * (13.8 + 9.0 * pow(m.rf(0, 1), 1.4))
		var z := m.rf(-76.0, 22.0)
		var p := Vector3(x, floor_y(x, z), z)
		match k % 6:
			0, 1: flora.put("rock", p - Vector3(0, 0.2, 0), m.rf(0.6, 2.0))
			2: flora.put("table", p, m.rf(0.9, 1.8))
			3: flora.put("staghorn", p, m.rf(0.9, 1.7))
			4: flora.put("fan", p, m.rf(1.0, 2.0), Vector3.UP, m.rf(0.8, 2.2))
			5: flora.put("pod", p, m.rf(1.0, 1.8), Vector3.UP, INF, Color(0.16, 0.95, 0.90) if k % 4 < 2 else Color(0.98, 0.28, 0.85))

# ---------------------------------------------------------------- animals

func _school(c: Vector3, loop: Vector3, n: int, size: float, speed: float, col: Color, mats: RefCounted) -> MultiMeshInstance3D:
	var k := Kit.new(3)
	k.area("fish")
	k.use("fish", col)
	# Body as a short loft along Z (head at +Z), tail fin, back fin.
	var nu := 8
	var prof := [[-0.46, 0.015, 0.05], [-0.28, 0.03, 0.08], [-0.05, 0.07, 0.17], [0.16, 0.085, 0.19], [0.34, 0.06, 0.13], [0.48, 0.008, 0.02]]
	var pts := PackedVector3Array()
	var cols := PackedColorArray()
	for i in nu + 1:
		var a := TAU * i / nu
		for p: Array in prof:
			pts.append(Vector3(cos(a) * p[1], sin(a) * p[2], p[0]))
			cols.append(Kit.shade(col, 0.55 - 0.45 * sin(a)))
	k.patch(pts, nu, prof.size() - 1, Vector2.ONE, false, cols)
	k.col = Kit.shade(col, 0.75)
	k.tri(Vector3(0, 0, -0.42), Vector3(0, 0.17, -0.66), Vector3(0, 0.0, -0.56))
	k.tri(Vector3(0, 0, -0.42), Vector3(0, 0.0, -0.56), Vector3(0, -0.17, -0.66))
	k.tri(Vector3(0, 0.15, 0.16), Vector3(0, 0.27, -0.1), Vector3(0, 0.09, -0.24))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = k.commit("fish", {"fish": mats.shader("fish", {"loop_size": loop, "speed": speed, "spread": 0.55 if size < 0.2 else 1.25, "size": size, "shine": 0.22})})
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(m.rf(0, 1), m.rf(0, 1), m.rf(0, 1), m.rf(0, 1) + (2.6 if i % 3 == 0 else 0.0)))
	var mi := MultiMeshInstance3D.new()
	mi.name = "FishSchool"
	mi.multimesh = mm
	mi.position = c
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var e := loop + Vector3(5, 4, 5)
	mi.custom_aabb = AABB(-e, e * 2.0)
	return mi

func _add_whale(parent: Node3D, mats: RefCounted) -> void:
	var k := Kit.new(8)
	k.area("whale")
	var dark := Color(0.10, 0.17, 0.21)
	var pale := Color(0.34, 0.46, 0.50)
	k.use("whale", dark)
	var prof := [[-9.0, 0.10, 0.18, 0.0], [-7.6, 0.34, 0.55, 0.05], [-5.5, 0.75, 1.0, 0.05], [-2.8, 1.35, 1.5, 0.0], [0.0, 1.80, 1.85, 0.0], [2.6, 1.85, 1.85, 0.0], [5.0, 1.62, 1.55, 0.0], [7.0, 1.2, 1.1, -0.08], [8.4, 0.62, 0.55, -0.15], [9.0, 0.05, 0.05, -0.2]]
	var nu := 20
	var pts := PackedVector3Array()
	var cols := PackedColorArray()
	for i in nu + 1:
		var a := TAU * i / nu
		for p: Array in prof:
			pts.append(Vector3(cos(a) * p[1], sin(a) * p[2] + p[3], p[0]))
			var belly := clampf((-sin(a) - 0.25) * 2.0, 0.0, 1.0) * clampf((float(p[0]) + 2.0) / 3.0, 0.0, 1.0)
			var groove := 0.75 + 0.25 * absf(sin(a * 22.0))
			cols.append(Kit.shade(dark.lerp(pale, belly), lerpf(1.0, groove, belly)))
	k.patch(pts, nu, prof.size() - 1, Vector2.ONE, false, cols)
	for s: float in [-1.0, 1.0]:
		k.use("whale", dark)
		for f in 2: # fluke and long flipper, both faces
			var flip := f == 1
			k.patch(PackedVector3Array([Vector3(0, 0.02, -8.4), Vector3(0, 0.02, -9.2), Vector3(s * 1.2, 0.05, -8.9), Vector3(s * 1.3, 0.05, -9.7), Vector3(s * 2.9, 0.2, -10.0), Vector3(s * 2.9, 0.2, -10.15)]), 2, 1, Vector2.ONE, flip)
			k.patch(PackedVector3Array([Vector3(s * 1.5, -0.8, 4.6), Vector3(s * 1.5, -0.8, 3.2), Vector3(s * 3.0, -1.6, 3.6), Vector3(s * 3.0, -1.6, 2.3), Vector3(s * 4.9, -2.3, 1.4), Vector3(s * 4.9, -2.3, 1.2)]), 2, 1, Vector2.ONE, flip)
			k.patch(PackedVector3Array([Vector3(0, 1.2, -3.8), Vector3(0, 0.9, -5.2), Vector3(0, 2.1, -5.1), Vector3(0, 1.9, -5.4)]), 1, 1, Vector2.ONE, flip)
		k.use("eye", Color(0.8, 0.9, 1.0))
		k.box(Vector3(s * 1.35, -0.1, 6.3), Vector3(0.14, 0.14, 0.2), 0.04)
	whale = MeshInstance3D.new()
	whale.name = "PassingWhale"
	var eye := StandardMaterial3D.new()
	eye.albedo_color = Color(0.02, 0.02, 0.03)
	eye.roughness = 0.1
	whale.mesh = k.commit("whale", {"whale": mats.shader("giant"), "eye": eye})
	whale.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(whale)
	swim(0.0)

## Moves the whale along its loop: down the right side, under the far end and back up the left, about two minutes a lap.
func swim(delta: float) -> void:
	if whale == null:
		return
	_whale_t = fmod(_whale_t + delta / 130.0, 1.0)
	var p := _lap(_whale_t)
	var q := _lap(_whale_t + 0.004)
	whale.transform = Transform3D(Basis.looking_at(p - q, Vector3.UP), p)

func _lap(t: float) -> Vector3:
	var a := TAU * t
	return Vector3(cos(a) * 18.4, 4.6 + 1.6 * sin(a * 3.0), -26.0 - sin(a) * 62.0)
