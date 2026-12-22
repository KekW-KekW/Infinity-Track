extends Node3D
## Model builder of the Techno-Angler (the Fishing Car boss): a deep-sea anglerfish rebuilt as a machine.
## Riveted, weathered armour plates lofted over a dark inner hull, brass pipe runs, a cyan optic eye with purple sensor
## nodes on each side of the head, needle-toothed jaws round a dark maw (the lower jaw is hinged), a reactor core pulsing
## cyan / magenta behind a glass cylinder on each flank, translucent bioluminescent fins with glowing veins, a thruster
## tail, and a jointed forehead stalk that ends in a crackling electric bulb (the weak point).
##
## The fish faces -Z. Everything is generated here (no imported model); techno_angler_boss.gd drives the moving parts
## through the fields and the pose_* / set_* calls below.

const MeshKit := preload("res://scripts/biodome_mesh.gd")
const Mats := preload("res://scripts/biodome_materials.gd")
const Hangar := preload("res://scripts/fishing_hangar_builder.gd")
const SH := "res://assets/fishing_car/shaders/"
const CYAN := Color(0.2, 0.95, 1.0)
const MAGENTA := Color(1.0, 0.25, 0.9)

## Loft stations: z, half width, half height, centre height.
const STATIONS := [[-2.7, 1.05, 0.62, -0.02], [-2.2, 1.24, 1.0, 0.12], [-1.4, 1.32, 1.26, 0.2], [-0.5, 1.2, 1.18, 0.14],
	[0.5, 0.98, 1.0, 0.06], [1.5, 0.74, 0.8, 0.0], [2.3, 0.44, 0.52, 0.0], [2.9, 0.26, 0.32, 0.0]]
const HINGE := Vector3(0.0, -0.3, -0.9)
const STALK_SEGMENTS := 6
const STALK_SEG_LEN := 0.56
const STALK_REST := [0.55, -0.5, -0.62, -0.66, -0.62, -0.5]

var jaw: Node3D
var tail: Node3D
var pect_l: Node3D
var pect_r: Node3D
var stalk: Array[Node3D] = []
var lure: Node3D
var lure_light: OmniLight3D
var mouth: Node3D
var thruster_light: OmniLight3D
var exhaust: CPUParticles3D
var core_lights: Array[OmniLight3D] = []
var bulb_mat: ShaderMaterial
var core_mat: ShaderMaterial
var fin_mat: ShaderMaterial
var eye_mat: ShaderMaterial
var conduit_cyan: StandardMaterial3D
var conduit_magenta: StandardMaterial3D
var sensor_mat: StandardMaterial3D
var plate_mat: StandardMaterial3D
var _arcs: MeshInstance3D
var _arc_mesh: ImmediateMesh
var _rng := RandomNumberGenerator.new()
var _plates_st: SurfaceTool
var _studs_st: SurfaceTool
var _built := false

func build() -> void:
	if _built:
		return
	_built = true
	_rng.seed = 90417
	_materials()
	_hull()
	_head_and_jaw()
	_eyes()
	_reactors()
	_plumbing()
	_fins()
	_tail()
	_stalk()
	# a soft cold key light that travels with it, so the plating reads against the dark hangar
	var fill := OmniLight3D.new()
	fill.name = "HullFill"
	fill.position = Vector3(0.0, 3.4, -0.6)
	fill.light_color = Color(0.7, 0.85, 1.0)
	fill.light_energy = 4.5
	fill.omni_range = 9.0
	fill.omni_attenuation = 0.9
	fill.shadow_enabled = false
	add_child(fill)
	for sx in [-1.0, 1.0]:
		var side := OmniLight3D.new()
		side.name = "HullSide"
		side.position = Vector3(3.4 * float(sx), 0.9, -0.9)
		side.light_color = Color(0.75, 0.86, 1.0)
		side.light_energy = 2.6
		side.omni_range = 6.5
		side.omni_attenuation = 0.8
		side.shadow_enabled = false
		add_child(side)

# ---------------------------------------------------------------- loft

static func _cr(a: float, b: float, c: float, d: float, t: float) -> float:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * b) + (-a + c) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t2 + (-a + 3.0 * b - 3.0 * c + d) * t3)

## (half width, half height, centre y) of the hull at z.
static func station(z: float) -> Vector3:
	var n := STATIONS.size()
	if z <= float(STATIONS[0][0]):
		return Vector3(STATIONS[0][1], STATIONS[0][2], STATIONS[0][3])
	if z >= float(STATIONS[n - 1][0]):
		return Vector3(STATIONS[n - 1][1], STATIONS[n - 1][2], STATIONS[n - 1][3])
	for i in n - 1:
		var z0: float = STATIONS[i][0]
		var z1: float = STATIONS[i + 1][0]
		if z <= z1:
			var t := (z - z0) / (z1 - z0)
			var p0: Array = STATIONS[maxi(i - 1, 0)]
			var p3: Array = STATIONS[mini(i + 2, n - 1)]
			return Vector3(_cr(p0[1], STATIONS[i][1], STATIONS[i + 1][1], p3[1], t), _cr(p0[2], STATIONS[i][2], STATIONS[i + 1][2], p3[2], t),
				_cr(p0[3], STATIONS[i][3], STATIONS[i + 1][3], p3[3], t))
	return Vector3.ONE

## Point on the hull at z and angle a (0 = +x, PI/2 = up), pushed `off` metres along the surface normal.
static func surf(z: float, a: float, off: float = 0.0) -> Vector3:
	var s := station(z)
	var sn := sin(a)
	var h := s.y * (0.9 if sn < 0.0 else 1.0)
	var p := Vector3(s.x * cos(a), s.z + h * sn, z)
	if off != 0.0:
		p += normal(z, a) * off
	return p

static func normal(z: float, a: float) -> Vector3:
	var e := 0.02
	var du := surf(z + e, a) - surf(z - e, a)
	var dv := surf(z, a + e) - surf(z, a - e)
	var n := dv.cross(du).normalized()
	var radial := Vector3(cos(a), sin(a), 0.0)
	return n if n.dot(radial) >= 0.0 else -n

## Basis whose Y axis is `n` (for lathing parts that stand on the hull).
static func frame(n: Vector3) -> Basis:
	var y := n.normalized()
	var x := y.cross(Vector3(0, 0, 1))
	if x.length_squared() < 1e-4:
		x = y.cross(Vector3(1, 0, 0))
	x = x.normalized()
	return Basis(x, y, x.cross(y).normalized())

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color, uvs: Array = []) -> void:
	var ua: Vector2 = uvs[0] if uvs.size() == 3 else Vector2(a.x + a.z, a.y)
	var ub: Vector2 = uvs[1] if uvs.size() == 3 else Vector2(b.x + b.z, b.y)
	var uc: Vector2 = uvs[2] if uvs.size() == 3 else Vector2(c.x + c.z, c.y)
	if (b - a).cross(c - a).dot(out) < 0.0:
		var t := b
		b = c
		c = t
		var tn := nb
		nb = nc
		nc = tn
		var tu := ub
		ub = uc
		uc = tu
	for e in [[a, na, ua], [c, nc, uc], [b, nb, ub]]: # clockwise seen from outside = front face
		st.set_normal(e[1])
		st.set_color(col)
		st.set_uv(e[2])
		st.add_vertex(e[0])

## A small domed rivet standing on the surface.
func _stud(p: Vector3, n: Vector3, r: float, col: Color) -> void:
	var b := frame(n)
	var top := p + n * r * 0.75
	for k in 5:
		var a0 := TAU * float(k) / 5.0
		var a1 := TAU * float(k + 1) / 5.0
		var p0 := p + b * Vector3(cos(a0) * r, 0.0, sin(a0) * r)
		var p1 := p + b * Vector3(cos(a1) * r, 0.0, sin(a1) * r)
		var fn := (p0 + p1 - p * 2.0).normalized() * 0.6 + n * 0.8
		_tri(_studs_st, p0, p1, top, fn, fn, fn, n, col)

## One armour plate over the hull patch [z0, z1] x [a0, a1]: a raised, slightly domed skin with bevelled skirts and rivets.
## `shift` moves the finished plate (the jaw's plates are built in the jaw's own frame).
func _plate(z0: float, z1: float, a0: float, a1: float, thick: float, col: Color, lift: float, shift: Vector3 = Vector3.ZERO, zfun: Callable = Callable()) -> void:
	var st := _plates_st
	var gz := (z1 - z0) * 0.045
	var ga := (a1 - a0) * 0.05
	var n := 3
	var pts: Array = []
	var nrm: Array = []
	var base: Array = []
	for i in n + 1:
		var row: Array = []
		var nrow: Array = []
		var brow: Array = []
		for j in n + 1:
			var u := lerpf(z0 + gz, z1 - gz, float(i) / n)
			var v := lerpf(a0 + ga, a1 - ga, float(j) / n)
			var nn := normal(u, v)
			var p := surf(u, v)
			if zfun.is_valid():
				p = zfun.call(p, u, v)
			var dome := sin(PI * float(i) / n) * sin(PI * float(j) / n) * 0.02
			row.append(p + nn * (thick + dome + lift * float(i) / n) + shift)
			brow.append(p - nn * 0.03 + shift)
			nrow.append(nn)
		pts.append(row)
		nrm.append(nrow)
		base.append(brow)
	for i in n:
		for j in n:
			var out: Vector3 = nrm[i][j]
			_tri(st, pts[i][j], pts[i + 1][j], pts[i + 1][j + 1], out, nrm[i][j], nrm[i + 1][j], nrm[i + 1][j + 1], col)
			_tri(st, pts[i][j], pts[i + 1][j + 1], pts[i][j + 1], out, nrm[i][j], nrm[i + 1][j + 1], nrm[i][j + 1], col)
	var centre: Vector3 = (pts[0][0] + pts[n][n]) * 0.5
	var edge_col := col * 0.62
	edge_col.a = 1.0
	for i in n:
		for e in [[pts[i][0], pts[i + 1][0], base[i][0], base[i + 1][0]], [pts[i][n], pts[i + 1][n], base[i][n], base[i + 1][n]],
				[pts[0][i], pts[0][i + 1], base[0][i], base[0][i + 1]], [pts[n][i], pts[n][i + 1], base[n][i], base[n][i + 1]]]:
			var mid: Vector3 = (e[0] + e[1]) * 0.5
			var out2 := (mid - centre).normalized()
			_tri(st, e[0], e[1], e[3], out2, out2, out2, out2, edge_col)
			_tri(st, e[0], e[3], e[2], out2, out2, out2, out2, edge_col)
	var stud_col := Color(0.5, 0.48, 0.45)
	for c in [[0, 0], [0, n], [n, 0], [n, n]]:
		var i2: int = c[0]
		var j2: int = c[1]
		var inward: Vector3 = (centre - pts[i2][j2]).normalized() * 0.07
		_stud(pts[i2][j2] + inward, nrm[i2][j2], 0.026, stud_col)
	if (z1 - z0) > 0.5:
		for j3 in [0, n]:
			var m: Vector3 = (pts[1][j3] + pts[2][j3]) * 0.5
			_stud(m + (centre - m).normalized() * 0.06, nrm[1][j3], 0.022, stud_col)

func _plate_col() -> Color:
	var v := _rng.randf_range(0.55, 0.95)
	var c := Color(v, v * _rng.randf_range(0.9, 0.98), v * _rng.randf_range(0.8, 0.94))
	var roll := _rng.randf()
	if roll < 0.13:
		c = Color(0.95, 0.68, 0.26) * _rng.randf_range(0.7, 0.95) # old ochre paint
	elif roll < 0.3:
		c = Color(0.62, 0.36, 0.24) * _rng.randf_range(0.8, 1.1) # heavy rust
	c.a = 1.0
	return c

func _commit(st: SurfaceTool, mat: Material, nm: String, parent: Node3D = null, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else self).add_child(mi)
	return mi

func _mi(arr: Array, mat: Material, nm: String, parent: Node3D = null, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = MeshKit.commit(arr, mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else self).add_child(mi)
	return mi

# ---------------------------------------------------------------- materials

func _local_steel(col: Color, rusty: bool, metal: float = 0.6, rough: float = 0.55) -> StandardMaterial3D:
	var m := Mats.steel(col, rusty)
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3.ONE * 0.9
	m.metallic = metal
	m.roughness = rough
	return m

var _m_steel: StandardMaterial3D
var _m_dark: StandardMaterial3D
var _m_brass: StandardMaterial3D
var _m_tooth: StandardMaterial3D
var _m_gum: StandardMaterial3D
var _m_rubber: StandardMaterial3D
var _m_glass: ShaderMaterial

func _materials() -> void:
	plate_mat = _local_steel(Color(1.0, 0.95, 0.9), true, 0.12, 0.66)
	plate_mat.vertex_color_use_as_albedo = true
	_m_steel = _local_steel(Color(0.6, 0.64, 0.68), false, 0.35, 0.45)
	_m_dark = _local_steel(Color(0.2, 0.2, 0.22), true, 0.15, 0.7)
	_m_brass = _local_steel(Color(1.0, 0.7, 0.28), false, 0.55, 0.36)
	_m_tooth = StandardMaterial3D.new()
	_m_tooth.albedo_color = Color(0.82, 0.9, 0.9)
	_m_tooth.metallic = 0.35
	_m_tooth.roughness = 0.28
	_m_tooth.emission_enabled = true
	_m_tooth.emission = Color(0.2, 0.6, 0.65)
	_m_tooth.emission_energy_multiplier = 0.12
	_m_gum = StandardMaterial3D.new()
	_m_gum.albedo_color = Color(0.09, 0.025, 0.05)
	_m_gum.roughness = 0.5
	_m_gum.cull_mode = BaseMaterial3D.CULL_DISABLED
	_m_rubber = StandardMaterial3D.new()
	_m_rubber.albedo_color = Color(0.05, 0.055, 0.06)
	_m_rubber.roughness = 0.65
	_m_glass = ShaderMaterial.new()
	_m_glass.shader = load(SH + "angler_glass.gdshader")
	conduit_cyan = Mats.neon(CYAN, 3.0)
	conduit_magenta = Mats.neon(MAGENTA, 3.0)
	sensor_mat = Mats.neon(Color(0.85, 0.3, 1.0), 3.4)
	core_mat = ShaderMaterial.new()
	core_mat.shader = load(SH + "angler_core.gdshader")
	core_mat.set_shader_parameter("noise_tex", Mats.tex("foam.png"))
	fin_mat = ShaderMaterial.new()
	fin_mat.shader = load(SH + "angler_fin.gdshader")
	fin_mat.render_priority = 1
	eye_mat = ShaderMaterial.new()
	eye_mat.shader = load(SH + "angler_eye.gdshader")
	bulb_mat = ShaderMaterial.new()
	bulb_mat.shader = load(SH + "angler_bulb.gdshader")

# ---------------------------------------------------------------- hull, head, jaw

func _is_reactor_cell(z0: float, z1: float, k: int) -> bool:
	return (k == 1 or k == 8) and z0 >= 0.25 and z1 <= 1.55

func _hull() -> void:
	_plates_st = SurfaceTool.new()
	_plates_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_studs_st = SurfaceTool.new()
	_studs_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# dark inner hull under the plates (seams, the reactor recesses)
	var inner := SurfaceTool.new()
	inner.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zn := 20
	var an := 24
	for i in zn:
		var z0 := lerpf(-0.9, 2.95, float(i) / zn)
		var z1 := lerpf(-0.9, 2.95, float(i + 1) / zn)
		for j in an:
			var a0 := TAU * float(j) / an
			var a1 := TAU * float(j + 1) / an
			var q := [surf(z0, a0, -0.02), surf(z1, a0, -0.02), surf(z1, a1, -0.02), surf(z0, a1, -0.02)]
			var ns := [normal(z0, a0), normal(z1, a0), normal(z1, a1), normal(z0, a1)]
			_tri(inner, q[0], q[1], q[2], ns[0], ns[0], ns[1], ns[2], Color.WHITE)
			_tri(inner, q[0], q[2], q[3], ns[0], ns[0], ns[2], ns[3], Color.WHITE)
	_commit(inner, _m_dark, "InnerHull")
	var zs := [-0.9, -0.3, 0.3, 0.9, 1.5, 2.0, 2.45, 2.9]
	for i in zs.size() - 1:
		for k in 10:
			if _is_reactor_cell(zs[i], zs[i + 1], k):
				continue
			var a0 := deg_to_rad(-90.0 + 36.0 * k)
			var a1 := deg_to_rad(-90.0 + 36.0 * (k + 1))
			_plate(zs[i], zs[i + 1], a0, a1, _rng.randf_range(0.04, 0.07), _plate_col(), _rng.randf_range(0.0, 0.035))
	# collar hoops where the body necks down toward the tail
	var hoops := []
	for z in [2.02, 2.47]:
		var ring := PackedVector3Array()
		for s in 25:
			ring.append(surf(z, TAU * float(s) / 24.0, 0.09))
		Hangar.pipe(hoops, ring, 0.045, 6)
	_mi(hoops, _m_brass, "TailHoops")

## The jaw's own loft: the hull's lower arc, pushed forward into an underbite and a little wider than the head above it.
func _jaw_point(p: Vector3, u: float, _v: float) -> Vector3:
	var f := clampf((-0.9 - u) / 1.8, 0.0, 1.0)
	return Vector3(p.x * (1.0 + 0.07 * f), p.y - 0.05 * f, p.z - 0.36 * f * f)

func _head_and_jaw() -> void:
	# upper head: plates over the top and flanks
	var zs := [-2.7, -2.25, -1.75, -1.3, -0.9]
	var top0 := deg_to_rad(-18.0)
	for i in zs.size() - 1:
		for k in 6:
			var a0 := top0 + deg_to_rad(36.0 * k)
			var a1 := top0 + deg_to_rad(36.0 * (k + 1))
			_plate(zs[i], zs[i + 1], a0, a1, _rng.randf_range(0.05, 0.085), _plate_col(), _rng.randf_range(0.0, 0.03))
	_commit(_plates_st, plate_mat, "Plates")
	_commit(_studs_st, _m_steel, "Rivets", null, false)
	# mouth lining of the head (roof of the maw) and the dark back of the throat
	var gum := SurfaceTool.new()
	gum.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zn := 8
	var an := 12
	for i in zn:
		var z0 := lerpf(-2.7, -0.9, float(i) / zn)
		var z1 := lerpf(-2.7, -0.9, float(i + 1) / zn)
		for j in an:
			var a0 := top0 + deg_to_rad(216.0) * float(j) / an
			var a1 := top0 + deg_to_rad(216.0) * float(j + 1) / an
			var q := [surf(z0, a0, -0.08), surf(z1, a0, -0.08), surf(z1, a1, -0.08), surf(z0, a1, -0.08)]
			var nn := -normal((z0 + z1) * 0.5, (a0 + a1) * 0.5)
			_tri(gum, q[0], q[1], q[2], nn, nn, nn, nn, Color.WHITE)
			_tri(gum, q[0], q[2], q[3], nn, nn, nn, nn, Color.WHITE)
	var back_c := Vector3(0.0, 0.1, -0.8)
	for j in 24:
		var a0 := TAU * float(j) / 24.0
		var a1 := TAU * float(j + 1) / 24.0
		_tri(gum, back_c, surf(-0.9, a0, -0.08), surf(-0.9, a1, -0.08), Vector3(0, 0, -1), Vector3(0, 0, -1), Vector3(0, 0, -1), Vector3(0, 0, -1), Color.WHITE)
	# lip: a rolled rim round the upper edge of the mouth
	var lip := []
	var rim := PackedVector3Array()
	for s in 17:
		rim.append(surf(-2.7, top0 + deg_to_rad(216.0) * float(s) / 16.0, 0.02) + Vector3(0, 0, -0.03))
	Hangar.pipe(lip, rim, 0.075, 8)
	_mi(lip, _m_steel, "UpperLip")
	_commit(gum, _m_gum, "MawLining", null, false)
	# a dull furnace glow deep in the throat
	var throat := MeshInstance3D.new()
	throat.name = "ThroatGlow"
	var tm := SphereMesh.new()
	tm.radius = 0.42
	tm.height = 0.5
	throat.mesh = tm
	throat.position = Vector3(0.0, 0.05, -1.0)
	throat.material_override = Mats.neon(Color(0.7, 0.12, 0.5), 0.8)
	throat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(throat)
	# upper teeth: long needles hanging from the lip, longest at the corners of the mouth
	var teeth := []
	var nt := 15
	for t in nt:
		var f := float(t) / (nt - 1)
		var a := top0 + deg_to_rad(216.0) * f
		var p := surf(-2.7, a, -0.03) + Vector3(0, 0, -0.02)
		var side := absf(f - 0.5) * 2.0
		var len := lerpf(0.34, 0.78, side) * _rng.randf_range(0.75, 1.1)
		var dirv := (Vector3(-cos(a) * 0.28, -1.0, -0.22 + _rng.randf_range(-0.1, 0.1))).normalized()
		_tooth(teeth, p, dirv, len, 0.05 + 0.02 * side)
	_mi(teeth, _m_tooth, "UpperTeeth")
	# lower jaw (hinged)
	jaw = Node3D.new()
	jaw.name = "Jaw"
	jaw.position = HINGE
	add_child(jaw)
	_plates_st = SurfaceTool.new()
	_plates_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_studs_st = SurfaceTool.new()
	_studs_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var jz := [-2.7, -2.1, -1.5, -0.9]
	var j0 := deg_to_rad(198.0)
	for i in jz.size() - 1:
		for k in 4:
			var a0 := j0 + deg_to_rad(36.0 * k)
			var a1 := j0 + deg_to_rad(36.0 * (k + 1))
			_plate(jz[i], jz[i + 1], a0, a1, _rng.randf_range(0.05, 0.08), _plate_col(), 0.0, -HINGE, _jaw_point)
	_commit(_plates_st, plate_mat, "JawPlates", jaw)
	_commit(_studs_st, _m_steel, "JawRivets", jaw, false)
	var jgum := SurfaceTool.new()
	jgum.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in zn:
		var z0 := lerpf(-2.7, -0.9, float(i) / zn)
		var z1 := lerpf(-2.7, -0.9, float(i + 1) / zn)
		for j in 8:
			var a0 := j0 + deg_to_rad(144.0) * float(j) / 8.0
			var a1 := j0 + deg_to_rad(144.0) * float(j + 1) / 8.0
			var q := [_jaw_point(surf(z0, a0, -0.07), z0, a0) - HINGE, _jaw_point(surf(z1, a0, -0.07), z1, a0) - HINGE,
				_jaw_point(surf(z1, a1, -0.07), z1, a1) - HINGE, _jaw_point(surf(z0, a1, -0.07), z0, a1) - HINGE]
			var nn := -normal((z0 + z1) * 0.5, (a0 + a1) * 0.5)
			_tri(jgum, q[0], q[1], q[2], nn, nn, nn, nn, Color.WHITE)
			_tri(jgum, q[0], q[2], q[3], nn, nn, nn, nn, Color.WHITE)
	_commit(jgum, _m_gum, "JawLining", jaw, false)
	var jlip := []
	var jrim := PackedVector3Array()
	for s in 13:
		var a := j0 + deg_to_rad(144.0) * float(s) / 12.0
		jrim.append(_jaw_point(surf(-2.7, a, 0.02), -2.7, a) - HINGE + Vector3(0, 0, -0.03))
	Hangar.pipe(jlip, jrim, 0.08, 8)
	# hinge pins and the hydraulic rams that work the jaw
	for s in [-1.0, 1.0]:
		Hangar.collar(jlip, Vector3(s * 1.2, 0.0, 0.0), Vector3(1, 0, 0), 0.16, 0.16)
		Hangar.collar(jlip, Vector3(s * 1.29, 0.0, 0.0), Vector3(1, 0, 0), 0.07, 0.08)
	_mi(jlip, _m_steel, "JawLip", jaw)
	var jteeth := []
	var njt := 13
	for t in njt:
		var f := float(t) / (njt - 1)
		var a := j0 + deg_to_rad(144.0) * f
		var p := _jaw_point(surf(-2.7, a, -0.03), -2.7, a) - HINGE
		var mid := 1.0 - absf(f - 0.5) * 2.0
		var len := lerpf(0.5, 0.95, mid) * _rng.randf_range(0.7, 1.1)
		var dirv := Vector3(-cos(a) * 0.2, 1.0, 0.12 + _rng.randf_range(-0.1, 0.1)).normalized()
		_tooth(jteeth, p, dirv, len, 0.055 + 0.02 * mid)
	# a second, smaller row behind the first
	for t in 9:
		var f := (float(t) + 0.5) / 9.0
		var a := j0 + deg_to_rad(144.0) * f
		var p := _jaw_point(surf(-2.35, a, -0.06), -2.35, a) - HINGE
		_tooth(jteeth, p, Vector3(-cos(a) * 0.3, 1.0, 0.25).normalized(), _rng.randf_range(0.22, 0.4), 0.04)
	_mi(jteeth, _m_tooth, "LowerTeeth", jaw)
	mouth = Node3D.new()
	mouth.name = "Mouth"
	mouth.position = Vector3(0.0, -0.15, -2.75)
	add_child(mouth)

func _tooth(into: Array, base: Vector3, dirv: Vector3, len: float, r: float) -> void:
	var bend := Vector3(0, 0, 1) * len * 0.12
	var pts := PackedVector3Array([base - dirv * 0.06, base + dirv * len * 0.45 + bend * 0.4, base + dirv * len * 0.8 + bend * 0.9, base + dirv * len + bend])
	MeshKit.merge(into, MeshKit.tube(pts, r, 0.004, 6))

# ---------------------------------------------------------------- eyes and sensors

func _disc(r: float, xf: Transform3D, mat: Material, nm: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 24
	var nrm := xf.basis.y.normalized()
	for k in n:
		var a0 := TAU * float(k) / n
		var a1 := TAU * float(k + 1) / n
		var q := [Vector3.ZERO, Vector3(cos(a0) * r, 0.0, sin(a0) * r), Vector3(cos(a1) * r, 0.0, sin(a1) * r)]
		var uv := [Vector2(0.5, 0.5), Vector2(0.5 + cos(a0) * 0.5, 0.5 + sin(a0) * 0.5), Vector2(0.5 + cos(a1) * 0.5, 0.5 + sin(a1) * 0.5)]
		_tri(st, xf * q[0], xf * q[1], xf * q[2], nrm, nrm, nrm, nrm, Color.WHITE, uv)
	_commit(st, mat, nm, null, false)

func _eyes() -> void:
	var steel := []
	var brass := []
	var domes := []
	for s in [0, 1]:
		var a := deg_to_rad(26.0 if s == 0 else 154.0)
		var z := -1.72
		var n := normal(z, a)
		var p := surf(z, a, 0.05)
		var xf := Transform3D(frame(n), p)
		# socket: a stepped steel bezel, a brass focus ring, bolt heads round it
		Hangar.lathe_into(steel, [Vector2(0.58, -0.04), Vector2(0.6, 0.06), Vector2(0.52, 0.12), Vector2(0.46, 0.12), Vector2(0.44, 0.04)], 20, xf)
		Hangar.lathe_into(brass, [Vector2(0.44, 0.04), Vector2(0.45, 0.14), Vector2(0.39, 0.17), Vector2(0.36, 0.1)], 20, xf)
		for k in 8:
			var ba := TAU * float(k) / 8.0
			Hangar.collar(steel, xf * Vector3(cos(ba) * 0.53, 0.12, sin(ba) * 0.53), n, 0.03, 0.035)
		_disc(0.37, Transform3D(xf.basis, xf * Vector3(0, 0.1, 0)), eye_mat, "OpticLens")
		# three purple sensor nodes round the eye, each in its own small housing
		for k in 3:
			var sa: float = [2.1, 3.3, 4.6][k] if s == 0 else [1.05, -0.15, -1.45][k]
			var off: Vector3 = Vector3(cos(sa), 0.0, sin(sa)) * float([0.86, 0.8, 0.9][k])
			var sp: Vector3 = xf * off
			var sz: float = z + (sp.z - p.z)
			var sn := normal(clampf(sz, -2.6, -0.95), atan2(sp.y - station(sz).z, sp.x))
			var sxf := Transform3D(frame(sn), sp - n * 0.04)
			var r: float = [0.17, 0.12, 0.14][k]
			Hangar.lathe_into(steel, [Vector2(r + 0.07, -0.03), Vector2(r + 0.08, 0.05), Vector2(r + 0.02, 0.09), Vector2(r, 0.05)], 12, sxf)
			Hangar.lathe_into(domes, [Vector2(r, 0.05), Vector2(r * 0.8, 0.1), Vector2(r * 0.4, 0.13), Vector2(0.0, 0.14)], 12, sxf)
	_mi(steel, _m_steel, "EyeSockets")
	_mi(brass, _m_brass, "EyeRings")
	_mi(domes, sensor_mat, "SensorNodes", null, false)

# ---------------------------------------------------------------- reactor cores

func _reactors() -> void:
	var steel := []
	var brass := []
	var glass := []
	var core := []
	for s in [-1.0, 1.0]:
		var a := deg_to_rad(-36.0) if s > 0.0 else deg_to_rad(216.0)
		var p0 := surf(0.3, a, -0.02)
		var p1 := surf(1.5, a, 0.12)
		var axis := (p1 - p0).normalized()
		var out := normal(0.9, a)
		var x := axis.cross(out).normalized()
		var xf := Transform3D(Basis(x, axis, x.cross(axis).normalized()), p0 + out * 0.1)
		var ln := p0.distance_to(p1)
		Hangar.lathe_into(glass, [Vector2(0.34, 0.06), Vector2(0.36, 0.2), Vector2(0.36, ln - 0.2), Vector2(0.34, ln - 0.06)], 18, xf)
		Hangar.lathe_into(core, [Vector2(0.0, 0.1), Vector2(0.17, 0.1), Vector2(0.23, 0.22), Vector2(0.25, ln * 0.5), Vector2(0.23, ln - 0.22), Vector2(0.17, ln - 0.1), Vector2(0.0, ln - 0.1)], 16, xf)
		Hangar.lathe_into(steel, [Vector2(0.0, -0.06), Vector2(0.3, -0.06), Vector2(0.41, 0.0), Vector2(0.42, 0.1), Vector2(0.36, 0.13)], 18, xf)
		Hangar.lathe_into(steel, [Vector2(0.36, ln - 0.13), Vector2(0.42, ln - 0.1), Vector2(0.41, ln), Vector2(0.3, ln + 0.06), Vector2(0.0, ln + 0.06)], 18, xf)
		for h in 4:
			var hy := lerpf(0.28, ln - 0.28, float(h) / 3.0)
			var ring := PackedVector3Array()
			for k in 21:
				var ra := TAU * float(k) / 20.0
				ring.append(xf * Vector3(cos(ra) * 0.385, hy, sin(ra) * 0.385))
			Hangar.pipe(brass, ring, 0.022, 5)
		for k in 3:
			var ra := PI * 0.5 + (k - 1) * 0.9 + (0.0 if s > 0.0 else PI) * 0.0
			var d := xf.basis * Vector3(cos(ra), 0.0, sin(ra))
			if d.dot(out) < 0.1:
				d = -d
			Hangar.pipe(steel, PackedVector3Array([xf * Vector3(0, 0.08, 0) + d * 0.4, xf * Vector3(0, ln - 0.08, 0) + d * 0.4]), 0.02, 5)
		# feed pipes into each end and a pressure gauge
		Hangar.pipe(brass, MeshKit.smooth(PackedVector3Array([xf * Vector3(0, -0.05, 0), xf * Vector3(0, -0.3, 0) + out * 0.05, surf(-0.2, a + s * 0.3, 0.14), surf(-0.7, a + s * 0.45, 0.1)]), 5), 0.07, 8)
		Hangar.pipe(brass, MeshKit.smooth(PackedVector3Array([xf * Vector3(0, ln + 0.05, 0), xf * Vector3(0, ln + 0.3, 0) + out * 0.04, surf(2.05, a + s * 0.2, 0.12)]), 5), 0.06, 8)
		var gp := surf(1.72, a - s * 0.5, 0.05)
		var gxf := Transform3D(frame(normal(1.72, a - s * 0.5)), gp)
		Hangar.lathe_into(brass, [Vector2(0.15, 0.0), Vector2(0.16, 0.06), Vector2(0.13, 0.08)], 14, gxf)
		_disc(0.13, Transform3D(gxf.basis, gxf * Vector3(0, 0.07, 0)), Mats.neon(Color(0.9, 0.85, 0.6), 0.5), "GaugeFace")
		var l := OmniLight3D.new()
		l.position = xf * Vector3(0, ln * 0.5, 0) + out * 0.6
		l.light_color = CYAN
		l.light_energy = 1.4
		l.omni_range = 4.5
		l.shadow_enabled = false
		add_child(l)
		core_lights.append(l)
	_mi(core, core_mat, "ReactorCore", null, false)
	_mi(steel, _m_steel, "ReactorCaps")
	_mi(brass, _m_brass, "ReactorBrass")
	var gmi := _mi(glass, _m_glass, "ReactorGlass", null, false)
	gmi.sorting_offset = 1.0

# ---------------------------------------------------------------- pipes, conduits, vents, cables

func _path(samples: Array, per: int = 5) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for smp in samples:
		pts.append(surf(float(smp[0]), deg_to_rad(float(smp[1])), float(smp[2])))
	return MeshKit.smooth(pts, per)

func _plumbing() -> void:
	var brass := []
	var steel := []
	var cy := []
	var mg := []
	var rubber := []
	for s in [0, 1]:
		var m := func(deg: float) -> float: return deg if s == 0 else 180.0 - deg
		# neon conduits along the flanks
		Hangar.pipe(cy, _path([[-0.95, m.call(34.0), 0.13], [-0.2, m.call(40.0), 0.14], [0.6, m.call(20.0), 0.15], [1.3, m.call(26.0), 0.14], [2.0, m.call(10.0), 0.13], [2.6, m.call(0.0), 0.1]]), 0.04, 6)
		Hangar.pipe(mg, _path([[-0.6, m.call(-4.0), 0.14], [0.1, m.call(2.0), 0.15], [0.7, m.call(-12.0), 0.2], [1.5, m.call(4.0), 0.15], [2.2, m.call(-8.0), 0.12]]), 0.04, 6)
		# brass pipe runs over the back with flanged elbows
		var bp := _path([[-1.9, m.call(62.0), 0.14], [-1.1, m.call(58.0), 0.2], [-0.4, m.call(66.0), 0.16], [0.4, m.call(60.0), 0.2], [1.0, m.call(48.0), 0.14]])
		Hangar.pipe(brass, bp, 0.07, 8)
		for i in [0, bp.size() / 2, bp.size() - 1]:
			var d := (bp[mini(i + 1, bp.size() - 1)] - bp[maxi(i - 1, 0)]).normalized()
			Hangar.collar(brass, bp[i], d, 0.1, 0.07)
		Hangar.pipe(brass, _path([[-2.3, m.call(-8.0), 0.1], [-1.6, m.call(-14.0), 0.16], [-0.9, m.call(-10.0), 0.14]]), 0.05, 8)
		# louvred vents: a housing with glowing slats, cyan forward, magenta aft
		for v in 2:
			var vz: float = -0.55 + float(v) * 1.75
			var va := deg_to_rad(m.call(18.0 if v == 0 else 30.0))
			var vn := normal(vz, va)
			var vxf := Transform3D(frame(vn), surf(vz, va, 0.1))
			MeshKit.merge(steel, MeshKit.chamfer_box(Vector3(0.44, 0.1, 0.56), 0.03, Vector3.ZERO, vxf))
			for k in 4:
				MeshKit.merge(cy if v == 0 else mg, MeshKit.chamfer_box(Vector3(0.3, 0.05, 0.07), 0.012, Vector3(0.0, 0.05, -0.19 + k * 0.127), vxf))
	# periscope pipe on the crown
	Hangar.pipe(brass, MeshKit.smooth(PackedVector3Array([surf(-0.7, deg_to_rad(78.0), 0.0), surf(-0.7, deg_to_rad(78.0), 0.5), surf(-0.75, deg_to_rad(78.0), 0.62) + Vector3(0, 0, -0.1), surf(-0.75, deg_to_rad(78.0), 0.64) + Vector3(0, 0, -0.42)]), 5), 0.06, 8)
	Hangar.collar(brass, surf(-0.7, deg_to_rad(78.0), 0.08), normal(-0.7, deg_to_rad(78.0)), 0.1, 0.06)
	# hoses and cables hanging under the belly
	for k in 7:
		var cz := -1.6 + k * 0.55 + _rng.randf_range(-0.1, 0.1)
		var ca := deg_to_rad(-90.0 + _rng.randf_range(-28.0, 28.0))
		var p := surf(cz, ca, 0.0)
		var len := _rng.randf_range(0.5, 1.2)
		var drift := Vector3(_rng.randf_range(-0.15, 0.15), 0.0, _rng.randf_range(0.15, 0.6))
		var pts := MeshKit.smooth(PackedVector3Array([p + Vector3(0, 0.05, 0), p + Vector3(0, -len * 0.4, 0) + drift * 0.3, p + Vector3(0, -len * 0.8, 0) + drift * 0.8, p + Vector3(0, -len, 0) + drift * 1.25]), 4)
		Hangar.pipe(rubber, pts, _rng.randf_range(0.022, 0.04), 6)
		Hangar.collar(brass, pts[pts.size() - 1], (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized(), 0.045, 0.07)
		Hangar.collar(steel, p, Vector3.UP, 0.07, 0.07)
	_mi(brass, _m_brass, "BrassPipes")
	_mi(steel, _m_steel, "VentHousings")
	_mi(cy, conduit_cyan, "ConduitCyan", null, false)
	_mi(mg, conduit_magenta, "ConduitMagenta", null, false)
	_mi(rubber, _m_rubber, "BellyHoses")

# ---------------------------------------------------------------- fins

## A fin: steel spines from `bases` along `dirs` (lengths `lens`) with a scalloped glowing membrane between them.
func _fin(parent: Node3D, bases: Array, dirs: Array, lens: Array, nm: String, spine_r: float = 0.035) -> void:
	var spines := []
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := bases.size()
	for i in n:
		var b: Vector3 = bases[i]
		var d: Vector3 = (dirs[i] as Vector3).normalized()
		var l: float = lens[i]
		var curve := d.cross(Vector3(1, 0, 0)).normalized() * l * 0.06
		MeshKit.merge(spines, MeshKit.tube(PackedVector3Array([b - d * 0.08, b + d * l * 0.5 + curve, b + d * l]), spine_r, 0.006, 6))
	var steps := 5
	for i in n - 1:
		var b0: Vector3 = bases[i]
		var b1: Vector3 = bases[i + 1]
		var d0: Vector3 = (dirs[i] as Vector3).normalized()
		var d1: Vector3 = (dirs[i + 1] as Vector3).normalized()
		var l0: float = float(lens[i]) * 0.94
		var l1: float = float(lens[i + 1]) * 0.94
		var nrm := (b1 - b0 + d0 * 0.01).cross(d0).normalized()
		var cols := 3
		for sstep in steps:
			var t0 := float(sstep) / steps
			var t1 := float(sstep + 1) / steps
			for c in cols:
				var f0 := float(c) / cols
				var f1 := float(c + 1) / cols
				var q: Array = []
				var uvs: Array = []
				for e in [[t0, f0], [t1, f0], [t1, f1], [t0, f1]]:
					var t: float = e[0]
					var f: float = e[1]
					var base := b0.lerp(b1, f)
					var dd := d0.slerp(d1, f) if d0.distance_to(d1) > 0.001 else d0
					var ll := lerpf(l0, l1, f) * (1.0 - 0.16 * sin(PI * f)) # scalloped edge between spines
					q.append(base + dd * ll * t)
					uvs.append(Vector2(t, float(i) + f))
				for tri in [[0, 1, 2], [0, 2, 3]]:
					for v in tri:
						var col := Color(1, 1, 1, (uvs[v] as Vector2).x)
						st.set_normal(nrm)
						st.set_color(col)
						st.set_uv(uvs[v])
						st.add_vertex(q[v])
	_mi(spines, _m_steel, nm + "Spines", parent)
	var mi := _commit(st, fin_mat, nm + "Membrane", parent, false)
	mi.sorting_offset = 2.0

func _fins() -> void:
	# dorsal: eight spines raking back
	var bases: Array = []
	var dirs: Array = []
	var lens: Array = [0.85, 1.25, 1.42, 1.35, 1.18, 0.98, 0.76, 0.5]
	for i in 8:
		var z := lerpf(-0.45, 1.35, float(i) / 7.0)
		var lean := deg_to_rad(lerpf(12.0, 58.0, float(i) / 7.0))
		bases.append(surf(z, PI * 0.5, 0.02))
		dirs.append(Vector3(0.0, cos(lean), sin(lean)))
	_fin(self, bases, dirs, lens, "Dorsal", 0.045)
	# second dorsal and the anal fin near the tail
	bases = []
	dirs = []
	for i in 5:
		var z := lerpf(1.7, 2.4, float(i) / 4.0)
		bases.append(surf(z, PI * 0.5, 0.02))
		dirs.append(Vector3(0.0, cos(deg_to_rad(40.0 + i * 7.0)), sin(deg_to_rad(40.0 + i * 7.0))))
	_fin(self, bases, dirs, [0.5, 0.72, 0.7, 0.58, 0.4], "Dorsal2")
	bases = []
	dirs = []
	for i in 5:
		var z := lerpf(1.45, 2.3, float(i) / 4.0)
		bases.append(surf(z, -PI * 0.5, 0.02))
		dirs.append(Vector3(0.0, -cos(deg_to_rad(35.0 + i * 8.0)), sin(deg_to_rad(35.0 + i * 8.0))))
	_fin(self, bases, dirs, [0.45, 0.66, 0.68, 0.55, 0.38], "Anal")
	# pectorals: wide fans on shoulder joints
	for s in [-1.0, 1.0]:
		var a := deg_to_rad(-22.0) if s > 0.0 else deg_to_rad(202.0)
		var root := surf(-0.15, a, 0.05)
		var node := Node3D.new()
		node.name = "PectoralR" if s > 0.0 else "PectoralL"
		node.position = root
		add_child(node)
		if s > 0.0:
			pect_r = node
		else:
			pect_l = node
		var joint := []
		Hangar.lathe_into(joint, [Vector2(0.0, -0.1), Vector2(0.2, -0.08), Vector2(0.24, 0.0), Vector2(0.2, 0.08), Vector2(0.0, 0.1)], 12, Transform3D(frame(Vector3(s, -0.2, 0.0)), Vector3.ZERO))
		_mi(joint, _m_brass, "Shoulder", node)
		bases = []
		dirs = []
		lens = []
		for i in 7:
			var f := float(i) / 6.0
			var th := deg_to_rad(lerpf(-8.0, 78.0, f))
			bases.append(Vector3(s * 0.12, 0.0, 0.0) + Vector3(0.0, -0.05, 0.1) * f)
			dirs.append(Vector3(s * cos(th), -0.22 - 0.25 * f, sin(th)))
			lens.append(lerpf(1.0, 1.5, sin(PI * f)) * (0.85 if i == 6 else 1.0))
		_fin(node, bases, dirs, lens, "Pectoral")
	# small pelvic fins
	for s in [-1.0, 1.0]:
		bases = []
		dirs = []
		for i in 4:
			var z := lerpf(0.0, 0.5, float(i) / 3.0)
			bases.append(surf(z, deg_to_rad(-90.0 + s * 34.0), 0.02))
			dirs.append(Vector3(s * 0.35, -0.9, 0.2 + 0.25 * i))
		_fin(self, bases, dirs, [0.4, 0.58, 0.55, 0.36], "Pelvic")

# ---------------------------------------------------------------- tail

func _tail() -> void:
	tail = Node3D.new()
	tail.name = "Tail"
	tail.position = Vector3(0.0, 0.0, 2.8)
	add_child(tail)
	var steel := []
	var brass := []
	var zxf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO) # lathe Y -> +Z
	Hangar.lathe_into(steel, [Vector2(0.3, -0.1), Vector2(0.36, 0.0), Vector2(0.38, 0.22), Vector2(0.33, 0.3), Vector2(0.3, 0.52), Vector2(0.36, 0.6), Vector2(0.4, 0.86), Vector2(0.34, 0.95), Vector2(0.27, 0.9)], 16, zxf)
	Hangar.lathe_into(brass, [Vector2(0.39, 0.2), Vector2(0.41, 0.24), Vector2(0.41, 0.3), Vector2(0.35, 0.32)], 16, zxf)
	Hangar.lathe_into(brass, [Vector2(0.41, 0.84), Vector2(0.43, 0.9), Vector2(0.37, 0.97)], 16, zxf)
	for k in 6:
		var a := TAU * float(k) / 6.0
		Hangar.pipe(brass, PackedVector3Array([Vector3(cos(a) * 0.34, sin(a) * 0.34, 0.3), Vector3(cos(a) * 0.37, sin(a) * 0.37, 0.6)]), 0.03, 5)
	_mi(steel, _m_steel, "ThrusterNozzle", tail)
	_mi(brass, _m_brass, "ThrusterBrass", tail)
	var glow := MeshInstance3D.new()
	glow.name = "ThrusterGlow"
	var gm := SphereMesh.new()
	gm.radius = 0.27
	gm.height = 0.3
	glow.mesh = gm
	glow.position = Vector3(0, 0, 0.86)
	glow.material_override = Mats.neon(Color(0.5, 0.95, 1.0), 5.0)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tail.add_child(glow)
	thruster_light = OmniLight3D.new()
	thruster_light.position = Vector3(0, 0, 1.3)
	thruster_light.light_color = CYAN
	thruster_light.light_energy = 1.6
	thruster_light.omni_range = 6.0
	thruster_light.shadow_enabled = false
	tail.add_child(thruster_light)
	exhaust = CPUParticles3D.new()
	exhaust.name = "Exhaust"
	exhaust.position = Vector3(0, 0, 0.95)
	exhaust.amount = 40
	exhaust.lifetime = 0.5
	exhaust.direction = Vector3(0, 0, 1)
	exhaust.spread = 9.0
	exhaust.gravity = Vector3.ZERO
	exhaust.initial_velocity_min = 5.0
	exhaust.initial_velocity_max = 9.0
	exhaust.scale_amount_min = 0.5
	exhaust.scale_amount_max = 1.1
	var em := BoxMesh.new()
	em.size = Vector3(0.06, 0.06, 0.4)
	var emat := StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	emat.albedo_color = Color(0.4, 0.95, 1.0)
	emat.vertex_color_use_as_albedo = true
	em.material = emat
	exhaust.mesh = em
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(0.6, 0.3, 1.0, 0.0))
	exhaust.color_ramp = ramp
	exhaust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tail.add_child(exhaust)
	# tail fan: two forked lobes of long spines above and below the thruster
	for lobe in [1.0, -1.0]:
		var bases: Array = []
		var dirs: Array = []
		var lens: Array = []
		for i in 6:
			var f := float(i) / 5.0
			var ph: float = deg_to_rad(lerpf(14.0, 66.0, f)) * float(lobe)
			bases.append(Vector3(0.0, sin(ph) * 0.36, 0.45 + 0.1 * cos(ph)))
			dirs.append(Vector3(0.0, sin(ph), cos(ph)))
			lens.append(lerpf(1.0, 1.75, f))
		_fin(tail, bases, dirs, lens, "TailLobe", 0.04)

# ---------------------------------------------------------------- stalk and lure

func _stalk() -> void:
	var parent: Node3D = Node3D.new()
	parent.name = "StalkRoot"
	parent.position = surf(-1.55, PI * 0.5, -0.02)
	add_child(parent)
	var socket := []
	Hangar.lathe_into(socket, [Vector2(0.34, 0.0), Vector2(0.36, 0.1), Vector2(0.26, 0.2), Vector2(0.2, 0.2)], 14, Transform3D.IDENTITY)
	for k in 6:
		var a := TAU * float(k) / 6.0
		Hangar.collar(socket, Vector3(cos(a) * 0.3, 0.1, sin(a) * 0.3), Vector3.UP, 0.035, 0.05)
	_mi(socket, _m_steel, "StalkSocket", parent)
	for i in STALK_SEGMENTS:
		var j := Node3D.new()
		j.name = "Stalk%d" % i
		j.position = Vector3(0, STALK_SEG_LEN if i > 0 else 0.12, 0)
		j.rotation.x = STALK_REST[i]
		parent.add_child(j)
		stalk.append(j)
		var r0 := lerpf(0.12, 0.07, float(i) / STALK_SEGMENTS)
		var r1 := lerpf(0.12, 0.07, float(i + 1) / STALK_SEGMENTS)
		var hose := []
		var ribs := []
		var cab := []
		MeshKit.merge(hose, MeshKit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, STALK_SEG_LEN * 0.5, 0), Vector3(0, STALK_SEG_LEN, 0)]), r0, r1, 10))
		var nr := 5
		for k in nr:
			var y := STALK_SEG_LEN * (float(k) + 0.6) / nr
			Hangar.collar(ribs, Vector3(0, y, 0), Vector3.UP, lerpf(r0, r1, float(k) / nr) + 0.02, 0.035)
		# knuckle at the base of each segment and two cables strapped along it
		var kxf := Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3.ZERO)
		Hangar.lathe_into(ribs, [Vector2(0.0, -r0 - 0.07), Vector2(r0 + 0.02, -r0 - 0.05), Vector2(r0 + 0.05, 0.0), Vector2(r0 + 0.02, r0 + 0.05), Vector2(0.0, r0 + 0.07)], 10, kxf)
		for s in [-1.0, 1.0]:
			Hangar.pipe(cab, MeshKit.smooth(PackedVector3Array([Vector3(s * (r0 + 0.04), 0.0, 0.05), Vector3(s * (r0 + 0.07), STALK_SEG_LEN * 0.5, 0.07), Vector3(s * (r1 + 0.04), STALK_SEG_LEN, 0.05)]), 3), 0.016, 5)
		_mi(hose, _m_rubber, "Hose", j)
		_mi(ribs, _m_steel if i % 2 == 0 else _m_brass, "Ribs", j)
		_mi(cab, _m_rubber, "Cables", j)
		parent = j
	# clamp and bulb
	lure = Node3D.new()
	lure.name = "Lure"
	lure.position = Vector3(0, STALK_SEG_LEN + 0.08, 0)
	parent.add_child(lure)
	var clamp := []
	Hangar.lathe_into(clamp, [Vector2(0.07, -0.1), Vector2(0.13, -0.06), Vector2(0.15, 0.04), Vector2(0.1, 0.1)], 12, Transform3D.IDENTITY)
	for k in 4:
		var a := TAU * float(k) / 4.0 + 0.4
		var o := Vector3(cos(a), 0.0, sin(a))
		MeshKit.merge(clamp, MeshKit.tube(MeshKit.smooth(PackedVector3Array([o * 0.1 + Vector3(0, 0.02, 0), o * 0.3 + Vector3(0, 0.18, 0), o * 0.33 + Vector3(0, 0.42, 0), o * 0.22 + Vector3(0, 0.62, 0)]), 4), 0.035, 0.012, 6))
	_mi(clamp, _m_steel, "LureClamp", lure)
	var bulb := MeshInstance3D.new()
	bulb.name = "Bulb"
	var bm := SphereMesh.new()
	bm.radius = 0.25
	bm.height = 0.62
	bm.radial_segments = 20
	bm.rings = 12
	bulb.mesh = bm
	bulb.position = Vector3(0, 0.5, 0)
	bulb.material_override = bulb_mat
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lure.add_child(bulb)
	var shell := MeshInstance3D.new()
	shell.name = "BulbGlass"
	var sm := SphereMesh.new()
	sm.radius = 0.31
	sm.height = 0.74
	sm.radial_segments = 20
	sm.rings = 12
	shell.mesh = sm
	shell.position = Vector3(0, 0.5, 0)
	var gmat := _m_glass.duplicate() as ShaderMaterial
	gmat.set_shader_parameter("tint", Color(0.7, 0.9, 1.0))
	gmat.set_shader_parameter("base_alpha", 0.04)
	shell.material_override = gmat
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.sorting_offset = 1.0
	lure.add_child(shell)
	lure_light = OmniLight3D.new()
	lure_light.position = Vector3(0, 0.5, 0)
	lure_light.light_color = Color(0.55, 0.9, 1.0)
	lure_light.light_energy = 2.4
	lure_light.omni_range = 8.0
	lure_light.omni_attenuation = 1.3
	lure_light.shadow_enabled = false
	lure.add_child(lure_light)
	_arc_mesh = ImmediateMesh.new()
	_arcs = MeshInstance3D.new()
	_arcs.name = "LureArcs"
	_arcs.mesh = _arc_mesh
	_arcs.position = Vector3(0, 0.5, 0)
	var am := StandardMaterial3D.new()
	am.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	am.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	am.albedo_color = Color(0.7, 0.95, 1.0)
	am.cull_mode = BaseMaterial3D.CULL_DISABLED
	am.vertex_color_use_as_albedo = true
	_arcs.material_override = am
	_arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lure.add_child(_arcs)

# ---------------------------------------------------------------- live poses

## 0 = shut, 1 = gaping.
func set_jaw(open: float) -> void:
	if jaw != null:
		jaw.rotation.x = -clampf(open, 0.0, 1.2) * 0.62

## draw: +1 = stalk drawn back over the head (wind-up), -1 = whipped forward; sway adds the idle bob.
func pose_stalk(draw: float, sway: float, side: float = 0.0) -> void:
	for i in stalk.size():
		var w := float(i + 1) / stalk.size()
		stalk[i].rotation.x = float(STALK_REST[i]) + draw * (0.34 if i > 0 else 0.5) + sway * 0.08 * w
		stalk[i].rotation.z = side * 0.22 * w

func pose_tail(yaw: float) -> void:
	if tail != null:
		tail.rotation.y = yaw

func pose_fins(flap: float) -> void:
	if pect_r != null:
		pect_r.rotation.z = -0.15 + flap * 0.4
		pect_l.rotation.z = 0.15 - flap * 0.4

func set_thrust(v: float) -> void:
	if thruster_light != null:
		thruster_light.light_energy = 0.6 + v * 3.0
		exhaust.emitting = v > 0.05
		exhaust.speed_scale = 0.6 + v

## Lightning round the bulb: `power` 0..1 sets how many arcs and how far they reach.
func update_arcs(power: float, t: float) -> void:
	if _arc_mesh == null:
		return
	_arc_mesh.clear_surfaces()
	if power <= 0.02:
		return
	var count := 2 + int(power * 6.0)
	var seed_t := int(t * 18.0)
	_arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in count:
		var r := RandomNumberGenerator.new()
		r.seed = seed_t * 131 + k * 17
		var d := Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)).normalized()
		var reach := 0.45 + power * r.randf_range(0.3, 1.1)
		var p := d * 0.28
		var w := 0.012 + 0.016 * power
		for sgm in 5:
			var q := d * (0.28 + reach * float(sgm + 1) / 5.0) + Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf_range(-1, 1)) * 0.12
			var side := (q - p).cross(Vector3(0.3, 1.0, 0.2)).normalized() * w
			var c := Color(0.6, 0.95, 1.0) * (1.0 - float(sgm) / 6.0) * (0.6 + power)
			for v in [p - side, p + side, q + side, p - side, q + side, q - side]:
				_arc_mesh.surface_set_color(c)
				_arc_mesh.surface_add_vertex(v)
			p = q
	_arc_mesh.surface_end()

## Lights everything that glows: charge 0..1 (reactor wind-up), rage 0..1 (phase 2), dim 0..1 (dying).
func set_power(charge: float, rage: float, dim: float = 0.0) -> void:
	core_mat.set_shader_parameter("charge", charge)
	core_mat.set_shader_parameter("rage", rage)
	core_mat.set_shader_parameter("energy", 2.2 * (1.0 - dim))
	fin_mat.set_shader_parameter("charge", charge)
	fin_mat.set_shader_parameter("glow", (1.0 + rage * 0.5) * (1.0 - dim * 0.9))
	conduit_cyan.emission_energy_multiplier = (3.0 + charge * 6.0) * (1.0 - dim)
	conduit_magenta.emission_energy_multiplier = (3.0 + charge * 6.0 + rage * 2.0) * (1.0 - dim)
	sensor_mat.emission_energy_multiplier = 3.4 * (1.0 - dim)
	eye_mat.set_shader_parameter("dim", dim)
	for i in core_lights.size():
		core_lights[i].light_color = CYAN.lerp(MAGENTA, clampf(rage * 0.6 + (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.004 + i * 2.0)) * charge, 0.0, 1.0))
		core_lights[i].light_energy = (1.4 + charge * 4.0) * (1.0 - dim)
