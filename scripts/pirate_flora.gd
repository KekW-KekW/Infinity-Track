extends RefCounted
## Tropical plants, boulders and reef life for the Pirate Map, modelled leaf by leaf (no billboards). Each builder returns an ArrayMesh for a
## MultiMesh: leaf surfaces use assets/pirate/shaders/leaf.gdshader (COLOR.a = how freely the vertex moves in the wind), trunks use the
## baked bark set, boulders the triplanar rock shader.

const Kit := preload("res://scripts/pirate_kit.gd")
const SH := "res://assets/pirate/shaders/"

static var _mats: Dictionary = {}

class Leaves:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

	## Leaf blade along `pts`; `side` = direction of its width, widths[k] = half width at each point, fold lifts the edges into a V.
	func blade(pts: PackedVector3Array, side: Vector3, widths: PackedFloat32Array, col: Color, f0: float, f1: float, fold: float = 0.35, tip: Color = Color(-1, 0, 0)) -> void:
		var base := v.size()
		var m := pts.size()
		for k in m:
			var t := (pts[mini(k + 1, m - 1)] - pts[maxi(k - 1, 0)]).normalized()
			var s := (side - t * side.dot(t)).normalized()
			var up := s.cross(t).normalized()
			var f := float(k) / float(m - 1)
			var w := widths[k]
			var cc := col if tip.r < 0.0 else col.lerp(tip, f * f)
			cc.a = lerpf(f0, f1, f)
			for q: float in [-1.0, 0.0, 1.0]:
				v.append(pts[k] + s * q * w + up * absf(q) * w * fold)
				n.append((up - s * q * fold * 0.8).normalized())
				uv.append(Vector2(0.5 + q * 0.5, f))
				c.append(cc)
		for k in m - 1:
			var a := base + k * 3
			for q in 2:
				i.append_array([a + q, a + q + 3, a + q + 1, a + q + 1, a + q + 3, a + q + 4])

	func into(mesh: ArrayMesh, mat: Material) -> void:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = i
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

static func shader_mat(id: String) -> ShaderMaterial:
	if _mats.has(id):
		return _mats[id]
	var m := ShaderMaterial.new()
	var tex := "res://assets/pirate/tex/"
	match id:
		"leaf", "leaf_dry", "petal":
			m.shader = load(SH + "leaf.gdshader")
			m.set_shader_parameter("gloss", {"leaf": 0.42, "leaf_dry": 0.85, "petal": 0.6}[id])
			m.set_shader_parameter("ribs", 0.0 if id == "petal" else 1.0)
		"rock", "reef":
			m.shader = load(SH + "rock.gdshader")
			for s: String in ["rock_a", "rock_n", "rock_r", "turf_a"]:
				m.set_shader_parameter(s, load(tex + s + ".png"))
			m.set_shader_parameter("foam_tex", load(tex + "foam.png"))
			m.set_shader_parameter("moss", 0.0 if id == "reef" else 1.0)
	_mats[id] = m
	return m

static func _rng(sd: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = sd * 6151 + 29
	return r

## Curve leaving `o` along `dir`, bending toward the ground by `droop` over length l.
static func _arc(o: Vector3, dir: Vector3, l: float, droop: float, segs: int, sway: float = 0.0) -> PackedVector3Array:
	var pts := PackedVector3Array([o])
	var p := o
	var d := dir.normalized()
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	var st := l / segs
	for k in segs:
		p += d * st
		pts.append(p)
		d = (d + Vector3.DOWN * droop * st * (0.6 + float(k) / segs) + side * sway * st).normalized()
	return pts

## Coconut palm ~7 m: curved ringed trunk, fibrous crown, 15 pinnate fronds with individual leaflets, dead fronds and coconuts.
static func palm(sd: int) -> ArrayMesh:
	var rng := _rng(sd)
	var mesh := ArrayMesh.new()
	var h := rng.randf_range(6.0, 8.6)
	var lean := Vector3(1, 0, 0) * rng.randf_range(0.5, 2.6)
	var trunk := PackedVector3Array()
	for k in 15:
		var f := k / 14.0
		trunk.append(Vector3(0, -0.4 + f * (h + 0.4), 0) + lean * (f * f * 0.75 + 0.25 * sin(f * PI * 0.5)))
	var kt := Kit.new()
	kt.tint = Color(0.92, 0.86, 0.78)
	kt.tube(&"bark", trunk, 0.21, 0.115, 12)
	# Swollen foot and leaf-scar rings.
	kt.lathe(&"bark", Vector3(0, -0.35, 0), PackedVector2Array([Vector2(0.44, 0.0), Vector2(0.33, 0.3), Vector2(0.24, 0.75), Vector2(0.2, 1.1)]), 12)
	for k in 26:
		var f := 0.10 + 0.86 * k / 25.0
		var seg := f * 14.0
		var i0 := int(seg)
		var p := trunk[i0].lerp(trunk[mini(i0 + 1, 14)], seg - i0)
		kt.tint = Color(0.60, 0.53, 0.45)
		kt.ring(&"bark", p, (trunk[mini(i0 + 1, 14)] - trunk[i0]).normalized(), lerpf(0.205, 0.117, f), 0.014, 10, 4)
	var top := trunk[14]
	kt.tint = Color(0.62, 0.47, 0.30)
	kt.ball(&"bark", top + Vector3(0, 0.05, 0), Vector3(0.22, 0.36, 0.22), 10, 7)
	for k in 7:
		var a := TAU * k / 7.0 + rng.randf() * 0.5
		kt.tint = [Color(0.42, 0.50, 0.16), Color(0.50, 0.33, 0.14)][k % 2]
		kt.ball(&"timber", top + Vector3(cos(a) * 0.24, -0.20 - 0.1 * (k % 2), sin(a) * 0.24), Vector3(0.115, 0.14, 0.115), 9, 6)
	var lv := Leaves.new()
	var dry := Leaves.new()
	var n := 16
	for k in n + 4:
		var dead := k >= n
		var a := TAU * k * 0.381966 + rng.randf_range(-0.15, 0.15)
		var el := lerpf(1.15, -0.10, float(k) / n) if not dead else -0.75
		var l := rng.randf_range(3.0, 3.7) * (0.85 if dead else 1.0)
		var dir := Vector3(cos(a) * cos(el), sin(el), sin(a) * cos(el))
		var stem := _arc(top + Vector3(0, 0.22, 0) + dir * 0.1, dir, l, 0.34 if not dead else 0.6, 11, rng.randf_range(-0.05, 0.05))
		kt.tint = Color(0.50, 0.55, 0.20) if not dead else Color(0.50, 0.36, 0.20)
		var tgt: Leaves = dry if dead else lv
		var green := Color(0.115, 0.26, 0.045).lerp(Color(0.24, 0.36, 0.07), rng.randf() * 0.7 + 0.3 * k / n)
		if dead:
			green = Color(0.36, 0.23, 0.095)
		# The rachis itself moves with its leaflets.
		var rw := PackedFloat32Array()
		for q in stem.size():
			rw.append(lerpf(0.045, 0.008, float(q) / (stem.size() - 1)))
		tgt.blade(stem, dir.cross(Vector3.UP).normalized(), rw, Color(0.36, 0.40, 0.13) if not dead else green, 0.0, 1.0, 0.5)
		var pairs := 25
		for q in pairs:
			var f := 0.14 + 0.86 * (q + 0.5) / pairs
			var sgf := f * (stem.size() - 1)
			var si := mini(int(sgf), stem.size() - 2)
			var p := stem[si].lerp(stem[si + 1], sgf - si)
			var t := (stem[si + 1] - stem[si]).normalized()
			var side := t.cross(Vector3.UP).normalized()
			var up := side.cross(t).normalized()
			var ll := 0.78 * pow(sin(PI * clampf(f * 0.86 + 0.10, 0.0, 1.0)), 0.6) * rng.randf_range(0.85, 1.1)
			for sg: float in [-1.0, 1.0]:
				if rng.randf() < (0.35 if dead else 0.05):
					continue
				var ld := (side * sg * 1.0 + t * 0.55 + up * rng.randf_range(0.05, 0.28)).normalized()
				var pts := PackedVector3Array([p, p + ld * ll * 0.45, p + ld * ll * 0.8 + Vector3.DOWN * ll * 0.10, p + ld * ll * 1.02 + Vector3.DOWN * ll * 0.30])
				tgt.blade(pts, t, PackedFloat32Array([0.014, 0.034, 0.026, 0.002]), green * rng.randf_range(0.85, 1.15), f * 0.9, minf(f + 0.25, 1.15), 0.45, Color(0.42, 0.42, 0.12) if not dead else green)
	for m: StringName in [&"bark", &"timber"]:
		kt._surface(mesh, m)
		mesh.surface_set_material(mesh.get_surface_count() - 1, Kit.mat(m))
	lv.into(mesh, shader_mat("leaf"))
	dry.into(mesh, shader_mat("leaf_dry"))
	return mesh

## Banana / traveller's plant with big arching paddle leaves.
static func banana(sd: int) -> ArrayMesh:
	var rng := _rng(sd + 50)
	var lv := Leaves.new()
	for k in 9:
		var a := TAU * k * 0.381966
		var el := lerpf(1.35, 0.55, k / 8.0)
		var dir := Vector3(cos(a) * cos(el), sin(el), sin(a) * cos(el))
		var l := rng.randf_range(1.9, 2.7)
		var stem := _arc(Vector3(cos(a), 0, sin(a)) * 0.07, dir, l, 0.36, 10)
		var w := PackedFloat32Array()
		for q in 11:
			var f := q / 10.0
			w.append(0.025 if f < 0.28 else 0.30 * pow(sin(PI * clampf((f - 0.24) / 0.78, 0.0, 1.0)), 0.55) + 0.004)
		lv.blade(stem, dir.cross(Vector3.UP).normalized(), w, Color(0.13, 0.31, 0.055) * rng.randf_range(0.85, 1.15), 0.0, 0.85, 0.30, Color(0.30, 0.40, 0.08))
	var mesh := ArrayMesh.new()
	lv.into(mesh, shader_mat("leaf"))
	return mesh

static func fern(sd: int) -> ArrayMesh:
	var rng := _rng(sd + 90)
	var lv := Leaves.new()
	for k in 12:
		var a := TAU * k * 0.381966
		var el := rng.randf_range(0.45, 1.15)
		var dir := Vector3(cos(a) * cos(el), sin(el), sin(a) * cos(el))
		var l := rng.randf_range(0.65, 1.0)
		var stem := _arc(Vector3.ZERO, dir, l, 1.5, 6)
		var g := Color(0.14, 0.33, 0.06) * rng.randf_range(0.8, 1.25)
		for q in 13:
			var f := 0.12 + 0.88 * q / 12.0
			var sgf := f * 5.999
			var si := int(sgf)
			var p := stem[si].lerp(stem[si + 1], sgf - si)
			var t := (stem[si + 1] - stem[si]).normalized()
			var side := t.cross(Vector3.UP).normalized()
			var ll := 0.19 * sin(PI * clampf(f * 0.8 + 0.18, 0.0, 1.0)) + 0.01
			for sg: float in [-1.0, 1.0]:
				var ld := (side * sg + t * 0.45).normalized()
				lv.blade(PackedVector3Array([p, p + ld * ll * 0.5, p + ld * ll + Vector3.DOWN * ll * 0.25]), t, PackedFloat32Array([0.016, 0.022, 0.002]), g, f * 0.6, f * 0.75, 0.3)
	var mesh := ArrayMesh.new()
	lv.into(mesh, shader_mat("leaf"))
	return mesh

## Grass tuft; `dry` = salt-bleached dune grass.
static func grass(sd: int, dry: bool) -> ArrayMesh:
	var rng := _rng(sd + 130)
	var lv := Leaves.new()
	for k in 22:
		var a := rng.randf() * TAU
		var o := Vector3(cos(a), 0, sin(a)) * rng.randf() * 0.16
		var el := rng.randf_range(0.8, 1.45)
		var b := a + rng.randf_range(-0.8, 0.8)
		var dir := Vector3(cos(b) * cos(el), sin(el), sin(b) * cos(el))
		var l := rng.randf_range(0.28, 0.62) * (1.3 if dry else 1.0)
		var c := (Color(0.36, 0.34, 0.14) if dry else Color(0.17, 0.33, 0.065)) * rng.randf_range(0.75, 1.25)
		lv.blade(_arc(o, dir, l, 1.4, 4), Vector3(-sin(b), 0, cos(b)), PackedFloat32Array([0.012, 0.013, 0.011, 0.007, 0.001]), c * 0.75, 0.0, 0.6, 0.3, c * 1.35)
	var mesh := ArrayMesh.new()
	lv.into(mesh, shader_mat("leaf_dry" if dry else "leaf"))
	return mesh

## Broad-leaved shrub; `bloom` > 0 adds five-petalled hibiscus flowers.
static func shrub(sd: int, bloom: int = 0) -> ArrayMesh:
	var rng := _rng(sd + 170)
	var lv := Leaves.new()
	var fl := Leaves.new()
	var petal: Color = [Color(0.80, 0.05, 0.11), Color(0.95, 0.42, 0.06), Color(0.85, 0.16, 0.45)][sd % 3]
	for k in 15:
		var a := TAU * k * 0.381966
		var el := rng.randf_range(0.35, 1.4)
		var dir := Vector3(cos(a) * cos(el), sin(el), sin(a) * cos(el))
		var l := rng.randf_range(0.65, 1.15)
		var stem := _arc(Vector3.ZERO, dir, l, 0.45, 5)
		lv.blade(stem, Vector3(-sin(a), 0, cos(a)), PackedFloat32Array([0.014, 0.012, 0.01, 0.008, 0.006, 0.004]), Color(0.16, 0.12, 0.05), 0.0, 0.5, 0.5)
		for q in 9:
			var f := 0.28 + 0.72 * q / 8.0
			var sgf := f * 4.999
			var si := int(sgf)
			var p := stem[si].lerp(stem[si + 1], sgf - si)
			var b := q * 2.399 + k
			var ld := (Vector3(cos(b), 0.35 + rng.randf() * 0.5, sin(b)) + dir * 0.6).normalized()
			var ll := rng.randf_range(0.17, 0.29)
			var g := Color(0.085, 0.235, 0.05).lerp(Color(0.21, 0.34, 0.06), f) * rng.randf_range(0.8, 1.2)
			lv.blade(_arc(p, ld, ll, 3.4, 4), ld.cross(Vector3.UP).normalized(), PackedFloat32Array([0.01, 0.06, 0.072, 0.045, 0.003]), g, f * 0.5, f * 0.65, 0.35)
		if k < bloom:
			var c := stem[5] + dir * 0.05
			for q in 5:
				var b := TAU * q / 5.0
				var u := _any_perp(dir)
				var w := dir.cross(u)
				var pd := (u * cos(b) + w * sin(b) + dir * 0.55).normalized()
				fl.blade(_arc(c, pd, 0.115, 2.5, 3), pd.cross(dir).normalized(), PackedFloat32Array([0.012, 0.045, 0.055, 0.02]), petal * 0.75, 0.55, 0.6, 0.15, petal * 1.2)
			fl.blade(PackedVector3Array([c, c + dir * 0.07, c + dir * 0.13]), _any_perp(dir), PackedFloat32Array([0.006, 0.006, 0.013]), Color(0.95, 0.70, 0.15), 0.55, 0.6, 0.5)
	var mesh := ArrayMesh.new()
	lv.into(mesh, shader_mat("leaf"))
	if not fl.v.is_empty():
		fl.into(mesh, shader_mat("petal"))
	return mesh

static func _any_perp(d: Vector3) -> Vector3:
	return d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()

## Curtain of hanging vines, w wide and l long, top edge on y 0 (for arches, cliffs and wrecks).
static func vines(sd: int, w: float, l: float) -> ArrayMesh:
	var rng := _rng(sd + 210)
	var lv := Leaves.new()
	for k in int(w * 6.0):
		var x := rng.randf_range(-w, w) * 0.5
		var ll := l * rng.randf_range(0.3, 1.0)
		var pts := PackedVector3Array()
		for q in 8:
			var f := q / 7.0
			pts.append(Vector3(x + 0.07 * sin(f * 5.0 + k), -ll * f, 0.06 * cos(f * 4.0 + k * 1.7) + 0.04))
		lv.blade(pts, Vector3.RIGHT, PackedFloat32Array([0.011, 0.010, 0.010, 0.009, 0.008, 0.007, 0.006, 0.004]), Color(0.15, 0.17, 0.06), 0.0, 0.8, 0.5)
		for q in int(ll / 0.085):
			var f := (q + rng.randf()) * 0.085 / ll
			var si := clampi(int(f * 7.0), 0, 6)
			var p := pts[si].lerp(pts[si + 1], clampf(f * 7.0 - si, 0.0, 1.0))
			var a := rng.randf_range(-0.2, PI + 0.2)
			var ld := Vector3(cos(a), rng.randf_range(-0.7, 0.2), absf(sin(a)) + 0.2).normalized()
			var s := rng.randf_range(0.07, 0.14)
			lv.blade(PackedVector3Array([p, p + ld * s * 0.5, p + ld * s + Vector3.DOWN * s * 0.4]), ld.cross(Vector3.UP).normalized(), PackedFloat32Array([0.012, s * 0.42, 0.003]), Color(0.10, 0.27, 0.05).lerp(Color(0.24, 0.38, 0.08), rng.randf()), f * 0.8, f * 0.9, 0.25)
	var mesh := ArrayMesh.new()
	lv.into(mesh, shader_mat("leaf"))
	return mesh

## Weathered boulder about 1 m in radius: a sphere carved by random planes, then eroded. Smooth enough to light well, crisp enough to read as stone.
static func boulder(sd: int, flat: float = 0.8, seg: int = 30) -> ArrayMesh:
	var rng := _rng(sd + 250)
	var planes: Array[Plane] = []
	for k in 17:
		var d := Vector3(rng.randfn(), rng.randfn() * 0.8, rng.randfn()).normalized()
		planes.append(Plane(d, rng.randf_range(0.62, 0.97)))
	var ns := FastNoiseLite.new()
	ns.seed = sd
	ns.frequency = 1.3
	ns.fractal_octaves = 4
	var rings := seg / 2 + 2
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := PackedVector3Array()
	for j in rings + 1:
		for i in seg + 1:
			var th := TAU * float(i % seg) / seg
			var ph := PI * float(j) / rings
			var d := Vector3(sin(ph) * cos(th), cos(ph), sin(ph) * sin(th))
			var r := 1.12
			for p in planes:
				var c := p.normal.dot(d)
				if c > 0.05:
					r = minf(r, p.d / c)
			r *= 1.0 + 0.11 * ns.get_noise_3dv(d * 1.4) + 0.05 * ns.get_noise_3dv(d * 4.5)
			pts.append(Vector3(d.x, d.y * flat, d.z) * r)
	var w := seg + 1
	for j in rings:
		for i in seg:
			var a := j * w + i
			for q: int in [a, a + w, a + 1, a + 1, a + w, a + w + 1]:
				var u := fposmod(float(q % w), seg)
				st.set_color(Color.WHITE)
				st.set_smooth_group(0)
				st.set_uv(Vector2(u / seg, 0))
				st.add_vertex(pts[q])
	st.index()
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, shader_mat("rock"))
	return mesh

## Branching staghorn coral / tube sponge / brain coral cluster for the lagoon bed.
static func coral(sd: int) -> ArrayMesh:
	var rng := _rng(sd + 300)
	var k := Kit.new()
	var kind := sd % 3
	k.tint = [Color(0.95, 0.42, 0.30), Color(0.72, 0.38, 0.80), Color(0.90, 0.72, 0.36)][kind]
	if kind == 0:
		for q in 8:
			var a := TAU * q / 8.0
			_branch(k, rng, Vector3(cos(a), 0, sin(a)) * 0.1, Vector3(cos(a) * 0.7, 1, sin(a) * 0.7).normalized(), 0.34, 0.05, 3)
	elif kind == 1:
		for q in 7:
			var a := rng.randf() * TAU
			var o := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.05, 0.35)
			var h := rng.randf_range(0.3, 0.75)
			var r := rng.randf_range(0.06, 0.11)
			k.lathe(&"bone", o, PackedVector2Array([Vector2(r * 0.6, -0.1), Vector2(r, h * 0.5), Vector2(r * 1.25, h), Vector2(r * 0.95, h * 1.02), Vector2(r * 0.6, h * 0.7), Vector2(0.0, h * 0.6)]), 10, Basis(Vector3(sin(a), 0, -cos(a)), -0.25))
	else:
		for q in 5:
			var a := rng.randf() * TAU
			var r := rng.randf_range(0.16, 0.32)
			k.ball(&"bone", Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.4) + Vector3(0, r * 0.3, 0), Vector3(r, r * 0.8, r), 16, 9)
	var mesh := ArrayMesh.new()
	k._surface(mesh, &"bone")
	mesh.surface_set_material(0, Kit.mat(&"bone"))
	return mesh

static func _branch(k: Kit, rng: RandomNumberGenerator, o: Vector3, d: Vector3, l: float, r: float, depth: int) -> void:
	var e := o + d * l
	k.cyl(&"bone", o, e, r, r * 0.7, 6, depth == 0)
	if depth == 0:
		return
	for q in 2:
		var nd := (d + Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(0.0, 0.5), rng.randf_range(-0.8, 0.8))).normalized()
		_branch(k, rng, e, nd, l * 0.72, r * 0.7, depth - 1)

## Beachcombing bits: conch shell, starfish, scallops.
static func shell(sd: int) -> ArrayMesh:
	var k := Kit.new()
	match sd % 3:
		0:
			k.tint = Color(0.95, 0.72, 0.55)
			for q in 22:
				var f := q / 21.0
				var a := f * TAU * 3.2
				var r := 0.012 + 0.075 * pow(f, 1.6)
				k.ball(&"bone", Vector3(cos(a) * r * 0.9, 0.05 + sin(a) * r * 0.6, 0.15 - f * 0.17), Vector3.ONE * (r * 0.75 + 0.004), 8, 5)
		1:
			k.tint = Color(0.86, 0.34, 0.14)
			for q in 5:
				var a := TAU * q / 5.0
				var d := Vector3(cos(a), 0, sin(a))
				k.tube(&"bone", PackedVector3Array([Vector3(0, 0.022, 0), d * 0.06 + Vector3(0, 0.024, 0), d * 0.15 + Vector3(0, 0.008, 0)]), 0.036, 0.008, 7)
		2:
			k.tint = Color(0.96, 0.86, 0.80)
			k.surf(&"bone", 18, 4, func(u: float, v: float) -> Vector3:
				var a := (u - 0.5) * 2.2
				var r := 0.085 * v
				return Vector3(sin(a) * r, 0.012 + 0.03 * sin(v * 2.4) + 0.004 * cos(u * 56.0) * v, cos(a) * r), Vector2(0.2, 0.1))
	var mesh := ArrayMesh.new()
	k._surface(mesh, &"bone")
	mesh.surface_set_material(0, Kit.mat(&"bone"))
	return mesh
