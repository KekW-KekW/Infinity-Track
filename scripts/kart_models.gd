extends RefCounted
## The nine racing karts of the Go-Kart car and their drivers: lofted bodywork, tube frame, engine, wheels that steer and roll, turbo flames,
## brake lights and number plates. Every rival has its own nose, side pods, wing, helmet and colours (RIVALS).
## build(style) returns a Rig; kart_car_1.gd moves Rig.root and calls Rig.pose() every frame. Karts drive towards -Z.

const Kit := preload("res://scripts/lost_city_meshes.gd")
const Props := preload("res://scripts/kart_props.gd")
const Mats := preload("res://scripts/kart_materials.gd")

const WHEEL_F := 0.27
const WHEEL_R := 0.32
const AXLE_F := -0.98
const AXLE_R := 0.82
const TRACK_F := 0.74
const TRACK_R := 0.78
const CHROME := Color(0.62, 0.64, 0.68)
const BLACK := Color(0.035, 0.037, 0.045, 0.25)

## Grid of rivals. `line` bends the racing line, `nerve` is late braking, `punch` is how freely boosts are spent, `duel` how hard a place is fought for.
const RIVALS := [
	{"name": "CRIMSON", "num": "7", "a": Color(0.74, 0.04, 0.05), "b": Color(0.90, 0.88, 0.84), "glow": Color(1.0, 0.16, 0.10), "nose": "shark", "pod": "gill", "wing": "fin", "top": "fin", "nerve": 1.0, "punch": 0.7, "duel": 1.0},
	{"name": "GOLDIE", "num": "23", "a": Color(0.95, 0.58, 0.06), "b": Color(0.10, 0.06, 0.05), "glow": Color(1.0, 0.75, 0.15), "nose": "twin", "pod": "round", "wing": "arch", "top": "crown", "nerve": 0.6, "punch": 1.0, "duel": 0.5},
	{"name": "VOLT", "num": "42", "a": Color(0.26, 0.07, 0.58), "b": Color(0.80, 0.95, 0.10), "glow": Color(0.75, 1.0, 0.15), "nose": "needle", "pod": "blade", "wing": "bolt", "top": "bolt", "nerve": 0.9, "punch": 1.0, "duel": 0.8},
	{"name": "MINT", "num": "11", "a": Color(0.05, 0.56, 0.38), "b": Color(0.92, 0.90, 0.80), "glow": Color(0.25, 1.0, 0.65), "nose": "bubble", "pod": "round", "wing": "none", "top": "prop", "nerve": 0.5, "punch": 0.5, "duel": 0.4},
	{"name": "ORCHID", "num": "88", "a": Color(0.82, 0.14, 0.46), "b": Color(0.95, 0.80, 0.86), "glow": Color(1.0, 0.35, 0.75), "nose": "petal", "pod": "blade", "wing": "heart", "top": "ears", "nerve": 0.8, "punch": 0.8, "duel": 0.7},
	{"name": "SLATE", "num": "60", "a": Color(0.17, 0.20, 0.25), "b": Color(0.86, 0.30, 0.06), "glow": Color(1.0, 0.45, 0.12), "nose": "plow", "pod": "armor", "wing": "cage", "top": "horns", "nerve": 0.4, "punch": 0.4, "duel": 1.0},
	{"name": "AMBER", "num": "5", "a": Color(0.90, 0.30, 0.03), "b": Color(0.07, 0.08, 0.12), "glow": Color(1.0, 0.55, 0.10), "nose": "rocket", "pod": "gill", "wing": "rocket", "top": "mohawk", "nerve": 0.7, "punch": 1.0, "duel": 0.6},
	{"name": "COBALT", "num": "31", "a": Color(0.03, 0.15, 0.62), "b": Color(0.82, 0.86, 0.92), "glow": Color(0.25, 0.55, 1.0), "nose": "formula", "pod": "sweep", "wing": "formula", "top": "phones", "nerve": 0.9, "punch": 0.6, "duel": 0.7},
]
const NOMAD := {"name": "NOMAD", "num": "1", "a": Color(0.80, 0.83, 0.87), "b": Color(0.02, 0.38, 0.52), "glow": Color(0.20, 0.90, 1.0), "nose": "nomad", "pod": "sweep", "wing": "nomad", "top": "", "nerve": 0.7, "punch": 0.7, "duel": 0.5}

class Rig:
	var root: Node3D
	var body: Node3D              # leans and bounces on its springs
	var wheels: Array[Node3D] = []
	var steer: Array[Node3D] = []
	var column: Node3D
	var torso: Node3D
	var head: Node3D
	var flames: Array[MeshInstance3D] = []
	var brake: StandardMaterial3D
	var glow: OmniLight3D
	var smoke: Array[GPUParticles3D] = []
	var tag: Label3D
	var _roll := 0.0
	var _steer := 0.0
	var _lean := 0.0
	var _pitch := 0.0
	var _fire := 0.0

	## steer -1 (right) .. 1 (left), slip = sideways slide 0..1, accel in m/s2, bump = curb rattle 0..1
	func pose(dt: float, speed: float, steering: float, accel: float, boost: float, slip: float, bump: float, look: float, t: float) -> void:
		var k := 1.0 - exp(-10.0 * dt)
		_roll = fposmod(_roll + speed * dt, TAU * 10.0)
		_steer = lerpf(_steer, steering, k)
		_lean = lerpf(_lean, steering * clampf(speed / 24.0, 0.0, 1.0), k * 0.7)
		_pitch = lerpf(_pitch, clampf(accel / 26.0, -1.0, 0.8), k * 0.6)
		_fire = move_toward(_fire, boost, dt * (6.0 if boost > _fire else 3.0))
		for i in wheels.size():
			wheels[i].rotation.x = -_roll / (0.27 if i < 2 else 0.32)
		for s in steer:
			s.rotation.y = _steer * 0.42
		if column != null:
			column.rotation.z = _steer * 1.1
		var buzz := sin(t * 71.0 + root.get_instance_id() % 7) * 0.0035 + bump * sin(t * 88.0) * 0.022
		body.position.y = buzz + absf(_pitch) * 0.008
		body.rotation = Vector3(_pitch * 0.045 + bump * sin(t * 63.0) * 0.008, 0.0, -_lean * 0.055 + bump * sin(t * 79.0 + 1.0) * 0.012)
		if torso != null:
			torso.rotation = Vector3(-_pitch * 0.10, 0.0, _lean * 0.20)
		if head != null:
			head.rotation = Vector3(0.03, clampf(_steer * 0.45 + look, -1.0, 1.0), _lean * 0.12)
		for f in flames:
			f.visible = _fire > 0.02
			f.set_instance_shader_parameter("power", _fire)
		if glow != null:
			glow.light_energy = 1.1 + _fire * 4.0
		if brake != null:
			brake.emission_energy_multiplier = (5.0 if accel < -6.0 else 0.7) * Mats.emission_scale()
		for s in smoke:
			s.emitting = slip > 0.35 and speed > 6.0

static var _wheel_mesh: Dictionary = {}
static var _smoke_mat: ParticleProcessMaterial
static var _smoke_quad: QuadMesh

# ---------------------------------------------------------------- shaping

## Body shell through cross-sections [z, centre x, centre y, half width, half height, squareness 2..6], given from front (-Z) to back.
static func loft(m: Kit, secs: Array, nv: int = 18, sub: int = 3) -> void:
	var rows: Array = []
	for i in secs.size() - 1:
		for q in sub:
			var t := float(q) / sub
			var row := []
			for e in 6:
				var p0: float = secs[maxi(i - 1, 0)][e]
				var p1: float = secs[i][e]
				var p2: float = secs[i + 1][e]
				var p3: float = secs[mini(i + 2, secs.size() - 1)][e]
				row.append(p1 + 0.5 * t * (p2 - p0 + t * (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3 + t * (3.0 * (p1 - p2) + p3 - p0))) if e != 5 else lerpf(p1, p2, t))
			rows.append(row)
	rows.append(secs[secs.size() - 1])
	var pts := PackedVector3Array()
	for r: Array in rows:
		for k in nv + 1:
			var a := TAU * k / nv
			var ex := 2.0 / float(r[5])
			var c := cos(a)
			var s := sin(a)
			pts.append(Vector3(r[1] + maxf(r[3], 0.002) * signf(c) * pow(absf(c), ex), r[2] + maxf(r[4], 0.002) * signf(s) * pow(absf(s), ex), r[0]))
	m.patch(pts, rows.size() - 1, nv, Vector2.ONE, true)
	for e in 2: # close both ends
		var i := 0 if e == 0 else (rows.size() - 1) * (nv + 1)
		for k in range(1, nv - 1):
			if e == 0:
				m.tri(pts[i], pts[i + k + 1], pts[i + k])
			else:
				m.tri(pts[i], pts[i + k], pts[i + k + 1])

static func both(m: Kit, f: Callable) -> void:
	for s: float in [1.0, -1.0]:
		m.push(Transform3D(Basis.from_scale(Vector3(s, 1, 1)), Vector3.ZERO))
		f.call(s)
		m.pop()

## Flat plate with a rounded edge, outline in (z, y), standing at x.
static func plate(m: Kit, x: float, thick: float, pts: PackedVector2Array) -> void:
	m.push(Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3(x + thick * 0.5, 0, 0)))
	m.prism(pts, 0.0, thick, minf(thick * 0.35, 0.012))
	m.pop()

static func _paint(m: Kit, c: Color, gloss: float = 1.0) -> void:
	m.use("gloss", Color(c.r, c.g, c.b, gloss))

static func _neon(m: Kit, c: Color, f: float = 0.6) -> void:
	m.use("neon", Color(c.r * f, c.g * f, c.b * f, 0.0))

# ---------------------------------------------------------------- build

static func build(st: Dictionary, font: Font, rival_driver: bool = true) -> Rig:
	var rig := Rig.new()
	var mats := Mats.all()
	rig.root = Node3D.new()
	rig.root.name = "Kart_" + str(st.name)
	rig.body = Node3D.new()
	rig.body.name = "Body"
	rig.root.add_child(rig.body)
	var p := Props.new(Kit.new(hash(st.name)))
	var m := p.m
	_chassis(p, st)
	_nose(p, st)
	_pods(p, st)
	_engine(p, st)
	_wing(p, st)
	_mesh(rig.body, m, mats, "Shell")
	_plates(rig, st, font)
	_wheels(rig, st, mats)
	_steering(rig, st, mats)
	if rival_driver:
		_driver(rig, st, mats)
	_lights(rig, st)
	return rig

static func _mesh(parent: Node3D, m: Kit, mats: Dictionary, nm: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m.commit("main", mats)
	parent.add_child(mi)
	return mi

static func _chassis(p: Props, st: Dictionary) -> void:
	var m := p.m
	m.use("panel", BLACK)
	m.box(Vector3(0, 0.13, 0.0), Vector3(1.02, 0.05, 2.2), 0.02)
	# Tube frame, axles, steering rods.
	m.use("chrome", CHROME * Color(0.8, 0.8, 0.8))
	both(m, func(_s: float) -> void:
		m.tube(PackedVector3Array([Vector3(0.30, 0.2, -1.3), Vector3(0.5, 0.2, -0.95), Vector3(0.54, 0.2, -0.3), Vector3(0.54, 0.2, 0.6), Vector3(0.4, 0.24, 1.1)]), 0.03, -1.0, 8)
		m.tube(PackedVector3Array([Vector3(0.5, 0.27, AXLE_F), Vector3(0.74, 0.27, AXLE_F)]), 0.035, -1.0, 8)
		m.tube(PackedVector3Array([Vector3(0.12, 0.24, AXLE_F + 0.2), Vector3(0.62, 0.26, AXLE_F + 0.12)]), 0.014, -1.0, 6))
	m.tube(PackedVector3Array([Vector3(-0.78, WHEEL_R, AXLE_R), Vector3(0.78, WHEEL_R, AXLE_R)]), 0.034, -1.0, 8)
	m.push(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-0.26, WHEEL_R, AXLE_R)))
	m.cyl(Vector3.ZERO, 0.17, 0.02, 20) # brake disc
	m.pop()
	# Bucket seat.
	_paint(m, Color(0.05, 0.05, 0.06), 0.55)
	var pts := PackedVector3Array()
	for i in 9:
		var u := i / 8.0
		var back := smoothstep(0.35, 0.75, u)
		var y := lerpf(0.25, 0.24, u) + back * (u - 0.35) * 1.15
		var z := lerpf(0.02, 0.52, minf(u / 0.5, 1.0)) + back * 0.16
		for j in 9:
			var v := j / 8.0 * 2.0 - 1.0
			var lip := pow(absf(v), 3.0)
			pts.append(Vector3(v * (0.31 - 0.05 * back), y + lip * 0.16 * (1.0 - back * 0.7), z - lip * 0.18 * back))
	m.patch(pts, 8, 8)
	m.patch(pts, 8, 8, Vector2.ONE, true)
	_paint(m, st.b, 0.6)
	m.box(Vector3(0, 0.62, 0.64), Vector3(0.12, 0.4, 0.02), 0.008)
	# Pedals, fuel tank, floor grip.
	m.use("chrome", CHROME)
	for x: float in [-0.14, 0.14]:
		m.at(Vector3(x, 0.26, -0.98), 0, -0.4)
		m.box(Vector3.ZERO, Vector3(0.09, 0.16, 0.02), 0.006)
		m.pop()
	m.use("plastic", Color(0.75, 0.10, 0.06))
	m.box(Vector3(0, 0.24, -0.36), Vector3(0.3, 0.14, 0.34), 0.04)
	m.use("chrome", CHROME)
	m.cyl(Vector3(0.08, 0.31, -0.36), 0.04, 0.035, 10)
	# Front bumper hoop.
	m.tube(PackedVector3Array([Vector3(-0.5, 0.17, -1.42), Vector3(-0.32, 0.17, -1.56), Vector3(0.32, 0.17, -1.56), Vector3(0.5, 0.17, -1.42)]), 0.024, -1.0, 8)
	# Rear bumper with the brake light bar.
	m.tube(PackedVector3Array([Vector3(-0.62, 0.26, 1.18), Vector3(-0.56, 0.26, 1.34), Vector3(0.56, 0.26, 1.34), Vector3(0.62, 0.26, 1.18)]), 0.03, -1.0, 8)
	m.tube(PackedVector3Array([Vector3(-0.4, 0.24, 1.08), Vector3(-0.4, 0.26, 1.34)]), 0.022, -1.0, 6)
	m.tube(PackedVector3Array([Vector3(0.4, 0.24, 1.08), Vector3(0.4, 0.26, 1.34)]), 0.022, -1.0, 6)
	# Light line under the sills.
	_neon(m, st.glow, 0.7)
	both(m, func(_s: float) -> void: m.box(Vector3(0.53, 0.105, 0.0), Vector3(0.03, 0.02, 1.1)))

static func _eyes(m: Kit, y: float, z: float, x: float, r: float, c: Color) -> void:
	both(m, func(_s: float) -> void:
		m.use("chrome", CHROME)
		m.push(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(x, y, z)))
		m.lathe(PackedVector2Array([Vector2(r * 1.15, -0.04), Vector2(r * 1.2, 0.03), Vector2(r, 0.035)]), 16)
		m.use("lamp", Color(c.r, c.g, c.b, 0.0))
		m.lathe(PackedVector2Array([Vector2(r, 0.02), Vector2(r * 0.6, 0.05), Vector2(0.0, 0.06)]), 16)
		m.pop())

static func _nose(p: Props, st: Dictionary) -> void:
	var m := p.m
	var a: Color = st.a
	var b: Color = st.b
	var head := Color(1.0, 0.90, 0.72)
	match str(st.nose):
		"shark":
			_paint(m, a)
			loft(m, [[-1.86, 0, 0.26, 0.03, 0.02, 2.0], [-1.72, 0, 0.27, 0.22, 0.09, 2.4], [-1.4, 0, 0.31, 0.36, 0.16, 2.6], [-1.0, 0, 0.36, 0.40, 0.20, 2.8], [-0.62, 0, 0.42, 0.36, 0.20, 2.8], [-0.5, 0, 0.44, 0.28, 0.16, 2.6]])
			plate(m, 0, 0.03, PackedVector2Array([Vector2(-1.25, 0.46), Vector2(-0.72, 0.58), Vector2(-0.66, 0.84)]))
			m.use("plastic", Color(0.92, 0.90, 0.84)) # teeth round the jaw
			for k in 9:
				var an := lerpf(-1.15, 1.15, k / 8.0)
				var q := Vector3(sin(an) * 0.335, 0.215, -1.42 - cos(an) * 0.27)
				m.at(q, -an, 0.25)
				m.tri(Vector3(0.035, 0.03, 0.0), Vector3(-0.035, 0.03, 0.0), Vector3(0, -0.06, -0.015))
				m.tri(Vector3(-0.035, 0.03, 0.0), Vector3(0.035, 0.03, 0.0), Vector3(0, -0.06, -0.015))
				m.pop()
			_eyes(m, 0.385, -1.42, 0.24, 0.05, Color(1.0, 0.35, 0.2))
		"twin":
			_paint(m, a)
			both(m, func(_s: float) -> void: loft(m, [[-1.72, 0.22, 0.27, 0.03, 0.03, 2.0], [-1.62, 0.22, 0.28, 0.14, 0.12, 2.0], [-1.3, 0.23, 0.31, 0.2, 0.17, 2.1], [-0.8, 0.22, 0.37, 0.19, 0.18, 2.3], [-0.5, 0.2, 0.42, 0.12, 0.12, 2.3]]))
			_paint(m, b)
			loft(m, [[-1.5, 0, 0.27, 0.06, 0.08, 3.0], [-1.1, 0, 0.36, 0.1, 0.13, 3.0], [-0.5, 0, 0.45, 0.14, 0.14, 3.0]])
			_eyes(m, 0.29, -1.69, 0.22, 0.075, head)
		"needle":
			_paint(m, a)
			loft(m, [[-2.0, 0, 0.21, 0.015, 0.015, 2.0], [-1.6, 0, 0.25, 0.1, 0.06, 2.2], [-1.15, 0, 0.32, 0.22, 0.13, 3.0], [-0.75, 0, 0.40, 0.32, 0.18, 3.4], [-0.5, 0, 0.44, 0.28, 0.15, 3.2]])
			_paint(m, b)
			both(m, func(_s: float) -> void: plate_flat(m, 0.2, 0.025, PackedVector2Array([Vector2(0.08, -1.62), Vector2(0.62, -1.36), Vector2(0.56, -1.20), Vector2(0.12, -1.28)])))
			_neon(m, st.glow)
			m.tube(PackedVector3Array([Vector3(0, 0.33, -1.6), Vector3(0.05, 0.42, -1.2), Vector3(-0.04, 0.5, -1.02), Vector3(0.02, 0.6, -0.7)]), 0.014, -1.0, 5)
		"bubble":
			_paint(m, a)
			loft(m, [[-1.66, 0, 0.32, 0.05, 0.04, 2.0], [-1.55, 0, 0.33, 0.28, 0.16, 2.2], [-1.2, 0, 0.36, 0.42, 0.22, 2.3], [-0.8, 0, 0.40, 0.42, 0.23, 2.4], [-0.5, 0, 0.44, 0.3, 0.17, 2.4]])
			_paint(m, b)
			loft(m, [[-1.69, 0, 0.23, 0.1, 0.02, 2.0], [-1.6, 0, 0.22, 0.34, 0.05, 2.4], [-1.1, 0, 0.24, 0.45, 0.06, 2.4], [-0.6, 0, 0.26, 0.4, 0.04, 2.4]])
			_eyes(m, 0.39, -1.52, 0.23, 0.085, head)
		"petal":
			_paint(m, a)
			loft(m, [[-1.74, 0, 0.25, 0.03, 0.02, 2.0], [-1.6, 0, 0.27, 0.18, 0.09, 2.2], [-1.2, 0, 0.33, 0.28, 0.16, 2.3], [-0.5, 0, 0.45, 0.28, 0.16, 2.6]])
			_paint(m, b)
			both(m, func(_s: float) -> void:
				for q: Array in [[0.42, -1.42, 0.5], [0.46, -1.16, 0.95]]:
					m.push(Transform3D(Basis(Vector3.UP, -float(q[2])), Vector3(0.14, 0.25, q[1])))
					loft(m, [[-0.44, 0, 0.03, 0.01, 0.006, 2.0], [-0.3, 0, 0.03, 0.12, 0.025, 2.0], [-0.1, 0, 0.0, 0.13, 0.035, 2.0], [0.1, 0, -0.02, 0.03, 0.02, 2.0]], 12)
					m.pop())
			_eyes(m, 0.36, -1.5, 0.13, 0.045, Color(1.0, 0.75, 0.9))
		"plow":
			_paint(m, a, 0.5)
			loft(m, [[-1.42, 0, 0.34, 0.38, 0.16, 5.0], [-1.1, 0, 0.38, 0.42, 0.2, 5.0], [-0.5, 0, 0.44, 0.36, 0.18, 5.0]], 24)
			m.use("steel", Color(0.34, 0.36, 0.40, 0.9))
			both(m, func(_s: float) -> void:
				var t0 := Vector3(0, 0.10, -1.86)
				var t1 := Vector3(0.66, 0.10, -1.5)
				var t2 := Vector3(0.62, 0.46, -1.42)
				var t3 := Vector3(0, 0.50, -1.66)
				m.quad(t1, t0, t3, t2)
				m.quad(t0, t1, t2, t3)
				for k in 4:
					p.bolt(t3.lerp(t2, (k + 0.5) / 4.0) + Vector3(0, -0.045, -0.02), Vector3(0.3, 0.2, -0.9).normalized(), 0.022))
			_paint(m, b, 0.6)
			both(m, func(_s: float) -> void: m.beam(Vector3(0.0, 0.51, -1.66), Vector3(0.63, 0.47, -1.42), 0.05, 0.05, 0.01))
			_eyes(m, 0.43, -1.43, 0.25, 0.05, Color(1.0, 0.6, 0.3))
		"rocket":
			_paint(m, a)
			loft(m, [[-1.9, 0, 0.30, 0.01, 0.01, 2.0], [-1.7, 0, 0.30, 0.1, 0.1, 2.0], [-1.35, 0, 0.32, 0.2, 0.19, 2.0], [-0.9, 0, 0.38, 0.25, 0.23, 2.0], [-0.5, 0, 0.43, 0.24, 0.2, 2.2]])
			_paint(m, b)
			loft(m, [[-1.46, 0, 0.318, 0.188, 0.178, 2.0], [-1.34, 0, 0.322, 0.21, 0.2, 2.0], [-1.28, 0, 0.326, 0.218, 0.204, 2.0]])
			both(m, func(_s: float) -> void: plate_flat(m, 0.24, 0.03, PackedVector2Array([Vector2(0.18, -1.42), Vector2(0.58, -1.12), Vector2(0.58, -0.98), Vector2(0.2, -1.04)])))
			_eyes(m, 0.28, -1.33, 0.36, 0.06, head)
		"formula":
			_paint(m, a)
			loft(m, [[-1.78, 0, 0.24, 0.05, 0.03, 2.6], [-1.6, 0, 0.26, 0.1, 0.06, 3.0], [-1.15, 0, 0.34, 0.17, 0.12, 3.4], [-0.75, 0, 0.42, 0.26, 0.17, 3.4], [-0.5, 0, 0.45, 0.28, 0.16, 3.2]])
			_paint(m, b)
			for q: Array in [[-1.72, 0.14, 0.26], [-1.54, 0.2, 0.17]]:
				m.at(Vector3(0, q[1], q[0]), 0, -0.14)
				m.box(Vector3.ZERO, Vector3(1.34, 0.022, q[2]), 0.008)
				m.pop()
			_paint(m, a)
			both(m, func(_s: float) -> void: plate(m, 0.68, 0.025, PackedVector2Array([Vector2(-1.9, 0.09), Vector2(-1.4, 0.09), Vector2(-1.38, 0.34), Vector2(-1.62, 0.34)])))
			both(m, func(_s: float) -> void: m.beam(Vector3(0.08, 0.26, -1.6), Vector3(0.09, 0.16, -1.66), 0.02, 0.1))
		"nomad":
			_paint(m, a)
			loft(m, [[-1.84, 0, 0.22, 0.02, 0.015, 2.2], [-1.66, 0, 0.25, 0.18, 0.06, 3.0], [-1.25, 0, 0.32, 0.34, 0.14, 3.4], [-0.85, 0, 0.40, 0.37, 0.19, 3.4], [-0.5, 0, 0.45, 0.3, 0.16, 3.2]])
			_paint(m, b)
			both(m, func(_s: float) -> void: plate_flat(m, 0.17, 0.03, PackedVector2Array([Vector2(0.1, -1.76), Vector2(0.64, -1.44), Vector2(0.6, -1.24), Vector2(0.16, -1.38)])))
			_neon(m, st.glow, 0.9)
			both(m, func(_s: float) -> void:
				m.tube(PackedVector3Array([Vector3(0.05, 0.275, -1.75), Vector3(0.2, 0.355, -1.42), Vector3(0.25, 0.46, -1.1), Vector3(0.24, 0.56, -0.78)]), 0.013, -1.0, 5)
				m.box(Vector3(0.24, 0.27, -1.5), Vector3(0.18, 0.03, 0.05)))
	# Dash and screen.
	_paint(m, b, 0.7)
	m.at(Vector3(0, 0.55, -0.58), 0, 0.35)
	m.box(Vector3.ZERO, Vector3(0.46, 0.2, 0.06), 0.025)
	m.pop()
	_neon(m, st.glow, 0.5)
	m.at(Vector3(0, 0.56, -0.545), 0, 0.35)
	m.box(Vector3.ZERO, Vector3(0.26, 0.1, 0.006))
	m.pop()

## Plate lying flat, outline in (x, z) at height y.
static func plate_flat(m: Kit, y: float, thick: float, pts: PackedVector2Array) -> void:
	m.push(Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3(0, y + thick, 0)))
	m.prism(pts, 0.0, thick, 0.0)
	m.pop()

static func _pods(p: Props, st: Dictionary) -> void:
	both(p.m, func(_s: float) -> void: _pod(p, st))

static func _pod(p: Props, st: Dictionary) -> void:
	var m := p.m
	var a: Color = st.a
	var b: Color = st.b
	match str(st.pod):
		"gill":
			_paint(m, a)
			loft(m, [[-0.66, 0.62, 0.24, 0.03, 0.04, 3.0], [-0.5, 0.64, 0.26, 0.13, 0.11, 3.6], [0.0, 0.67, 0.28, 0.16, 0.14, 3.6], [0.36, 0.66, 0.29, 0.14, 0.13, 3.4], [0.5, 0.64, 0.29, 0.05, 0.05, 3.0]])
			m.use("rubber", Color(0.02, 0.02, 0.025))
			for k in 4:
				m.at(Vector3(0.832, 0.3, -0.16 + k * 0.1), 0, 0.5)
				m.box(Vector3.ZERO, Vector3(0.02, 0.15, 0.03))
				m.pop()
		"round":
			_paint(m, a)
			loft(m, [[-0.64, 0.64, 0.28, 0.03, 0.03, 2.0], [-0.52, 0.65, 0.28, 0.13, 0.12, 2.0], [0.0, 0.67, 0.29, 0.17, 0.16, 2.0], [0.38, 0.65, 0.29, 0.13, 0.12, 2.0], [0.48, 0.64, 0.28, 0.03, 0.03, 2.0]])
			_paint(m, b)
			loft(m, [[-0.4, 0.66, 0.285, 0.155, 0.05, 2.0], [0.0, 0.69, 0.295, 0.165, 0.05, 2.0], [0.34, 0.66, 0.29, 0.14, 0.04, 2.0]], 12)
		"blade":
			_paint(m, a)
			loft(m, [[-0.8, 0.58, 0.2, 0.02, 0.02, 2.2], [-0.4, 0.66, 0.24, 0.1, 0.08, 3.0], [0.1, 0.69, 0.28, 0.14, 0.13, 3.2], [0.42, 0.66, 0.32, 0.12, 0.14, 3.0], [0.52, 0.64, 0.34, 0.04, 0.06, 3.0]])
			_paint(m, b)
			plate(m, 0.84, 0.025, PackedVector2Array([Vector2(-0.55, 0.14), Vector2(0.42, 0.14), Vector2(0.56, 0.52), Vector2(0.3, 0.36), Vector2(-0.2, 0.27)]))
		"armor":
			_paint(m, a, 0.5)
			m.box(Vector3(0.69, 0.3, -0.06), Vector3(0.3, 0.32, 1.06), 0.05)
			m.use("steel", Color(0.34, 0.36, 0.40, 0.9))
			for k in 3:
				m.box(Vector3(0.85, 0.3, -0.42 + k * 0.36), Vector3(0.04, 0.26, 0.32), 0.015)
				for q: Vector2 in [Vector2(-0.12, 0.09), Vector2(0.12, 0.09), Vector2(-0.12, -0.09), Vector2(0.12, -0.09)]:
					p.bolt(Vector3(0.87, 0.3 + q.y, -0.42 + k * 0.36 + q.x), Vector3.RIGHT, 0.016)
			_paint(m, b, 0.6)
			m.box(Vector3(0.69, 0.465, -0.06), Vector3(0.24, 0.02, 0.96), 0.006)
		_:
			_paint(m, a)
			loft(m, [[-0.74, 0.60, 0.2, 0.02, 0.03, 3.0], [-0.5, 0.65, 0.24, 0.13, 0.1, 4.0], [0.0, 0.68, 0.27, 0.16, 0.14, 4.0], [0.4, 0.63, 0.31, 0.13, 0.16, 3.4], [0.56, 0.58, 0.33, 0.06, 0.1, 3.0]])
			_paint(m, b)
			loft(m, [[-0.56, 0.66, 0.16, 0.12, 0.03, 4.0], [0.0, 0.70, 0.16, 0.16, 0.035, 4.0], [0.44, 0.64, 0.17, 0.12, 0.03, 4.0]], 14)

static func _engine(p: Props, st: Dictionary) -> void:
	var m := p.m
	m.use("steel", Color(0.42, 0.44, 0.48, 0.5))
	m.box(Vector3(0.0, 0.40, 0.92), Vector3(0.44, 0.3, 0.36), 0.03)
	for k in 6: # cooling fins
		m.box(Vector3(0.0, 0.585 + k * 0.03, 0.92), Vector3(0.34 - k * 0.012, 0.012, 0.3))
	m.box(Vector3(0.0, 0.67, 0.92), Vector3(0.14, 0.2, 0.14), 0.02)
	m.use("chrome", CHROME)
	m.push(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-0.22, 0.42, 0.92)))
	m.cyl(Vector3.ZERO, 0.11, 0.05, 16, 0.1, 0.01)
	m.pop()
	m.use("rubber", Color(0.03, 0.03, 0.035))
	m.tube(PackedVector3Array([Vector3(-0.26, 0.52, 0.9), Vector3(-0.28, 0.34, 0.82), Vector3(-0.27, 0.32, 0.8), Vector3(-0.26, 0.5, 0.98), Vector3(-0.26, 0.52, 0.9)]), 0.012, -1.0, 4)
	# Twin exhausts.
	var up := 0.1 if str(st.wing) == "rocket" else 0.0
	both(m, func(_s: float) -> void:
		m.use("chrome", CHROME)
		m.tube(PackedVector3Array([Vector3(0.1, 0.62, 0.98), Vector3(0.2, 0.60, 1.08), Vector3(0.27, 0.5 + up, 1.14), Vector3(0.28, 0.45 + up, 1.22), Vector3(0.28, 0.45 + up, 1.30)]), 0.045, 0.05, 10)
		m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.28, 0.45 + up, 1.24)))
		m.lathe(PackedVector2Array([Vector2(0.052, 0.0), Vector2(0.075, 0.04), Vector2(0.085, 0.24), Vector2(0.07, 0.24), Vector2(0.058, 0.06)]), 14)
		m.use("rubber", Color(0.01, 0.01, 0.012))
		m.lathe(PackedVector2Array([Vector2(0.06, 0.1), Vector2(0.0, 0.1)]), 12)
		m.pop())
	_paint(m, st.b, 0.7)
	m.cyl(Vector3(0.0, 0.78, 0.92), 0.09, 0.1, 14, 0.07, 0.02)

static func _wing(p: Props, st: Dictionary) -> void:
	var m := p.m
	var a: Color = st.a
	var b: Color = st.b
	var struts := func(x: float, y: float) -> void:
		m.use("chrome", CHROME * Color(0.7, 0.7, 0.7))
		both(m, func(_s: float) -> void: m.beam(Vector3(x, 0.3, 1.1), Vector3(x, y, 1.26), 0.025, 0.07, 0.008))
	match str(st.wing):
		"fin":
			struts.call(0.4, 0.84)
			_paint(m, a)
			m.at(Vector3(0, 0.88, 1.28), 0, -0.16)
			m.box(Vector3.ZERO, Vector3(1.24, 0.04, 0.32), 0.014)
			m.pop()
			both(m, func(_s: float) -> void: plate(m, 0.63, 0.03, PackedVector2Array([Vector2(1.04, 0.74), Vector2(1.46, 0.78), Vector2(1.62, 1.14), Vector2(1.36, 0.98)])))
			_paint(m, b)
			plate(m, 0, 0.035, PackedVector2Array([Vector2(0.98, 0.78), Vector2(1.36, 0.88), Vector2(1.52, 1.22), Vector2(1.26, 1.08)]))
		"arch":
			_paint(m, a)
			var ring := PackedVector3Array()
			for k in 17:
				var an := PI * k / 16.0
				ring.append(Vector3(cos(an) * 0.62, 0.3 + sin(an) * 0.78, 1.22 + sin(an) * 0.1))
			m.tube(ring, 0.055, -1.0, 10)
			_paint(m, b)
			m.box(Vector3(0, 0.98, 1.3), Vector3(0.86, 0.035, 0.26), 0.012)
		"bolt":
			struts.call(0.3, 0.9)
			_paint(m, b)
			both(m, func(_s: float) -> void: plate_flat(m, 0.92, 0.035, PackedVector2Array([Vector2(0.0, 1.16), Vector2(0.36, 1.06), Vector2(0.34, 1.2), Vector2(0.74, 1.1), Vector2(0.5, 1.34), Vector2(0.46, 1.24), Vector2(0.0, 1.42)])))
			_neon(m, st.glow, 0.8)
			m.box(Vector3(0, 0.955, 1.24), Vector3(0.7, 0.012, 0.03))
		"heart":
			struts.call(0.34, 0.82)
			_paint(m, a)
			both(m, func(_s: float) -> void:
				m.push(Transform3D(Basis(Vector3.BACK, 0.34), Vector3(0.3, 0.9, 1.3)))
				loft(m, [[-0.2, 0, 0, 0.14, 0.01, 2.4], [-0.12, 0, 0, 0.36, 0.03, 2.4], [0.06, 0, 0, 0.36, 0.025, 2.4], [0.2, 0, 0, 0.1, 0.008, 2.4]], 16)
				m.pop())
			_paint(m, b)
			loft(m, [[1.12, 0, 0.84, 0.02, 0.02, 2.0], [1.22, 0, 0.84, 0.07, 0.07, 2.0], [1.36, 0, 0.84, 0.07, 0.07, 2.0], [1.46, 0, 0.84, 0.02, 0.02, 2.0]], 12)
		"cage":
			m.use("steel", Color(0.34, 0.36, 0.40, 0.9))
			both(m, func(_s: float) -> void:
				m.tube(PackedVector3Array([Vector3(0.46, 0.24, 0.62), Vector3(0.44, 0.9, 0.72), Vector3(0.36, 1.16, 0.78), Vector3(0.0, 1.2, 0.8)]), 0.034, -1.0, 8)
				m.tube(PackedVector3Array([Vector3(0.40, 1.08, 0.77), Vector3(0.46, 0.5, 1.24)]), 0.028, -1.0, 8))
			_paint(m, b, 0.6)
			m.box(Vector3(0, 0.74, 1.26), Vector3(1.1, 0.16, 0.05), 0.015)
			m.use("steel", Color(0.34, 0.36, 0.40, 0.9))
			for k in 6:
				p.bolt(Vector3(-0.45 + k * 0.18, 0.74, 1.29), Vector3(0, 0, 1), 0.018)
		"rocket":
			_paint(m, b)
			both(m, func(_s: float) -> void: loft(m, [[0.62, 0.28, 0.62, 0.02, 0.02, 2.0], [0.72, 0.28, 0.62, 0.11, 0.11, 2.0], [1.1, 0.28, 0.60, 0.14, 0.14, 2.0], [1.34, 0.28, 0.56, 0.12, 0.12, 2.0]]))
			_paint(m, a)
			both(m, func(_s: float) -> void: plate(m, 0.42, 0.03, PackedVector2Array([Vector2(0.9, 0.56), Vector2(1.28, 0.56), Vector2(1.56, 1.0), Vector2(1.36, 1.0)])))
			m.box(Vector3(0, 0.93, 1.42), Vector3(0.82, 0.035, 0.2), 0.012)
		"formula":
			struts.call(0.22, 0.94)
			_paint(m, b)
			for q: Array in [[0.94, 1.22, 0.26, -0.12], [1.02, 1.4, 0.14, -0.4]]:
				m.at(Vector3(0, q[0], q[1]), 0, q[3])
				m.box(Vector3.ZERO, Vector3(1.3, 0.03, q[2]), 0.01)
				m.pop()
			_paint(m, a)
			both(m, func(_s: float) -> void: plate(m, 0.66, 0.025, PackedVector2Array([Vector2(1.04, 0.74), Vector2(1.5, 0.74), Vector2(1.52, 1.12), Vector2(1.16, 1.12)])))
		"nomad":
			struts.call(0.36, 0.88)
			_paint(m, a)
			m.at(Vector3(0, 0.92, 1.28), 0, -0.14)
			m.box(Vector3.ZERO, Vector3(1.28, 0.04, 0.3), 0.014)
			m.pop()
			_paint(m, b)
			both(m, func(_s: float) -> void: plate(m, 0.655, 0.03, PackedVector2Array([Vector2(1.06, 0.70), Vector2(1.46, 0.78), Vector2(1.56, 1.08), Vector2(1.22, 1.08)])))
			_neon(m, st.glow, 0.9)
			m.at(Vector3(0, 0.955, 1.42), 0, -0.14)
			m.box(Vector3.ZERO, Vector3(1.24, 0.022, 0.022))
			m.pop()

static func _plates(rig: Rig, st: Dictionary, font: Font) -> void:
	var spots := [
		[Transform3D(Basis(Vector3.RIGHT, -PI * 0.5 - 0.2), Vector3(0, 0.612, -0.93)), 0.27],
		[Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.90, 0.3, -0.02)), 0.24],
		[Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-0.90, 0.3, -0.02)), 0.24],
		[Transform3D(Basis.IDENTITY, Vector3(0, 0.36, 1.385)), 0.20],
	]
	# Round race badge behind each number.
	var mats := Mats.all()
	var m := Kit.new(3)
	for k in spots.size():
		if k == 0 and str(st.nose) == "shark": # the fin stands there
			continue
		if k == 0 and str(st.nose) == "bubble":
			spots[0][0] = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5 - 0.12), Vector3(0, 0.645, -0.9))
		m.push((spots[k][0] as Transform3D) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -0.012)))
		var r: float = spots[k][1] * 0.62
		_paint(m, st.b, 0.8)
		m.lathe(PackedVector2Array([Vector2(r * 1.12, 0.0), Vector2(r * 1.12, 0.006), Vector2(0, 0.006)]), 22)
		_paint(m, Color(0.93, 0.92, 0.88), 0.6)
		m.lathe(PackedVector2Array([Vector2(r, 0.006), Vector2(r * 0.98, 0.009), Vector2(0, 0.009)]), 22)
		m.pop()
		var l := Label3D.new()
		l.text = st.num
		if font != null:
			l.font = font
		l.font_size = 96
		l.pixel_size = float(spots[k][1]) * (0.95 if str(st.num).length() == 1 else 0.72) / 96.0
		l.outline_size = 0
		l.modulate = Color(0.05, 0.05, 0.07)
		l.double_sided = false
		l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		l.transform = (spots[k][0] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.004))
		rig.body.add_child(l)
	_mesh(rig.body, m, mats, "Badges")

static func _wheels(rig: Rig, st: Dictionary, mats: Dictionary) -> void:
	for i in 4:
		var front := i < 2
		var sx := 1.0 if i % 2 == 0 else -1.0
		var r := WHEEL_F if front else WHEEL_R
		var w := 0.24 if front else 0.34
		var m := Kit.new(7)
		m.push(Transform3D(Basis(Vector3.BACK, -PI * 0.5 * sx), Vector3(-w * 0.5 * sx, 0, 0))) # axis outwards
		m.use("rubber", Color(0.04, 0.04, 0.045))
		m.lathe(PackedVector2Array([Vector2(r * 0.58, 0.02), Vector2(r * 0.64, 0.0), Vector2(r * 0.9, 0.0), Vector2(r, w * 0.16), Vector2(r, w * 0.84), Vector2(r * 0.9, w), Vector2(r * 0.64, w), Vector2(r * 0.58, w - 0.03)]), 22)
		m.use("plastic", st.glow) # side wall stripe
		m.lathe(PackedVector2Array([Vector2(r * 0.84, w + 0.002), Vector2(r * 0.78, w + 0.003)]), 22)
		m.use("chrome", CHROME)
		m.lathe(PackedVector2Array([Vector2(r * 0.6, 0.02), Vector2(r * 0.6, w - 0.02), Vector2(r * 0.54, w - 0.005), Vector2(r * 0.5, w - 0.03), Vector2(r * 0.46, w * 0.55)]), 22)
		_paint(m, st.b, 0.8)
		for k in 5:
			var an := TAU * k / 5.0
			m.beam(Vector3(cos(an) * r * 0.14, w * 0.62, sin(an) * r * 0.14), Vector3(cos(an) * r * 0.54, w * 0.72, sin(an) * r * 0.54), 0.07, 0.035, 0.01)
		m.use("rubber", Color(0.015, 0.015, 0.018))
		m.lathe(PackedVector2Array([Vector2(r * 0.55, w * 0.4), Vector2(0.0, w * 0.4)]), 16)
		m.use("chrome", CHROME)
		m.lathe(PackedVector2Array([Vector2(r * 0.2, w * 0.5), Vector2(r * 0.2, w * 0.82), Vector2(r * 0.12, w * 0.9), Vector2(0, w * 0.9)]), 12)
		m.pop()
		var hub := Node3D.new()
		hub.name = "Hub_%d" % i
		hub.position = Vector3(sx * (TRACK_F if front else TRACK_R), r, AXLE_F if front else AXLE_R)
		rig.root.add_child(hub)
		var mi := _mesh(hub, m, mats, "Wheel")
		rig.wheels.append(mi)
		if front:
			rig.steer.append(hub)

static func _steering(rig: Rig, st: Dictionary, mats: Dictionary) -> void:
	var m := Kit.new(5)
	m.use("rubber", Color(0.03, 0.03, 0.035))
	var ring := PackedVector3Array()
	for k in 21:
		var a := TAU * k / 20.0
		ring.append(Vector3(cos(a) * 0.165, sin(a) * 0.145, 0))
	m.tube(ring, 0.02, -1.0, 7, false)
	_paint(m, st.a, 0.8)
	m.box(Vector3(0, 0, 0), Vector3(0.3, 0.05, 0.02), 0.008)
	m.box(Vector3(0, -0.06, 0), Vector3(0.05, 0.14, 0.02), 0.008)
	_neon(m, st.glow, 0.7)
	m.box(Vector3(0, 0.0, 0.012), Vector3(0.07, 0.03, 0.006))
	var mount := Node3D.new()
	mount.name = "Column"
	mount.transform = Transform3D(Basis(Vector3.RIGHT, -0.45), Vector3(0, 0.66, -0.36))
	rig.body.add_child(mount)
	rig.column = _mesh(mount, m, mats, "SteeringWheel")
	var r := Kit.new(5)
	r.use("chrome", CHROME)
	r.tube(PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, -0.34)]), 0.018, -1.0, 6)
	_mesh(mount, r, mats, "Rod")

# ---------------------------------------------------------------- drivers

static func _driver(rig: Rig, st: Dictionary, mats: Dictionary) -> void:
	var a: Color = st.a
	var b: Color = st.b
	var suit := Color(a.r, a.g, a.b, 0.15)
	var trim := Color(b.r, b.g, b.b, 0.15)
	var hips := Vector3(0, 0.36, 0.34)
	# Legs stay with the kart.
	var l := Kit.new(8)
	both(l, func(_s: float) -> void:
		l.use("gloss", suit)
		l.tube(PackedVector3Array([Vector3(0.1, 0.36, 0.28), Vector3(0.17, 0.50, -0.18), Vector3(0.18, 0.52, -0.3)]), 0.10, 0.085, 10)
		l.tube(PackedVector3Array([Vector3(0.18, 0.52, -0.28), Vector3(0.16, 0.36, -0.72), Vector3(0.14, 0.28, -0.88)]), 0.08, 0.06, 10)
		l.use("gloss", trim)
		l.tube(PackedVector3Array([Vector3(0.184, 0.60, -0.26), Vector3(0.2, 0.56, -0.12), Vector3(0.18, 0.46, 0.12)]), 0.02, -1.0, 5)
		l.use("plastic", Color(0.05, 0.05, 0.06))
		l.at(Vector3(0.14, 0.27, -0.94), 0, 0.5)
		l.box(Vector3.ZERO, Vector3(0.1, 0.1, 0.24), 0.03)
		l.pop())
	_mesh(rig.body, l, mats, "Legs")
	rig.torso = Node3D.new()
	rig.torso.name = "Torso"
	rig.torso.position = hips
	rig.body.add_child(rig.torso)
	var t := Kit.new(9)
	t.use("gloss", suit)
	var big := 1.18 if str(st.top) == "horns" else (0.9 if str(st.top) in ["ears", "prop"] else 1.0)
	t.push(Transform3D(Basis(Vector3.RIGHT, 0.16), Vector3.ZERO))
	t.push(Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)), Vector3.ZERO)) # loft axis up
	loft(t, [[-0.06, 0, 0, 0.15, 0.11, 2.4], [0.1, 0, 0, 0.17 * big, 0.12, 2.4], [0.3, 0, 0.01, 0.2 * big, 0.13 * big, 2.4], [0.44, 0, 0.0, 0.19 * big, 0.11 * big, 2.4], [0.52, 0, 0, 0.09, 0.07, 2.2]], 16)
	t.use("gloss", trim) # chest stripe and belt
	loft(t, [[0.27, 0, 0.01, 0.2 * big, 0.135 * big, 2.4], [0.30, 0, 0.01, 0.206 * big, 0.138 * big, 2.4], [0.36, 0, 0.005, 0.206 * big, 0.135 * big, 2.4], [0.38, 0, 0.005, 0.2 * big, 0.125 * big, 2.4]], 16)
	t.use("plastic", Color(0.04, 0.04, 0.05))
	loft(t, [[0.02, 0, 0, 0.165, 0.118, 2.4], [0.04, 0, 0, 0.172, 0.125, 2.4], [0.07, 0, 0, 0.172, 0.125, 2.4]], 16)
	t.pop()
	t.pop()
	# Arms reach the wheel (wheel centre relative to the hips).
	var wheel := Vector3(0, 0.66, -0.36) - hips
	both(t, func(_s: float) -> void:
		t.use("gloss", suit)
		_ball(t, Vector3(0.2 * big, 0.45, 0.07), 0.085 * big)
		t.tube(PackedVector3Array([Vector3(0.21 * big, 0.45, 0.07), Vector3(0.31, 0.28, -0.14), Vector3(0.31, 0.27, -0.18)]), 0.068 * big, 0.055, 9)
		t.tube(PackedVector3Array([Vector3(0.31, 0.275, -0.15), Vector3(0.25, 0.31, -0.46), wheel + Vector3(0.175, 0.02, 0.09)]), 0.055, 0.045, 9)
		t.use("gloss", trim)
		t.tube(PackedVector3Array([wheel + Vector3(0.18, 0.015, 0.13), wheel + Vector3(0.17, 0.02, 0.0)]), 0.055, 0.05, 9)
		_ball(t, wheel + Vector3(0.165, 0.02, 0.0), 0.052))
	_mesh(rig.torso, t, mats, "Suit")
	rig.head = Node3D.new()
	rig.head.name = "Head"
	rig.head.position = Vector3(0, 0.68, 0.06)
	rig.torso.add_child(rig.head)
	var h := Props.new(Kit.new(10))
	_helmet(h, st)
	_mesh(rig.head, h.m, mats, "Helmet")

static func _ball(m: Kit, c: Vector3, r: float) -> void:
	m.at(c)
	var prof := PackedVector2Array()
	for k in 8:
		var a := -PI * 0.5 + PI * k / 7.0
		prof.append(Vector2(maxf(cos(a), 0.0) * r, sin(a) * r))
	m.lathe(prof, 12, true)
	m.pop()

static func _helmet(p: Props, st: Dictionary) -> void:
	var m := p.m
	var a: Color = st.a
	var b: Color = st.b
	_paint(m, a)
	m.push(Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)), Vector3(0, 0.02, 0)))
	loft(m, [[-0.235, 0, -0.05, 0.02, 0.02, 2.0], [-0.215, 0, -0.04, 0.1, 0.09, 2.4], [-0.12, 0, 0.0, 0.175, 0.17, 2.4], [0.0, 0, 0.01, 0.2, 0.195, 2.2], [0.12, 0, 0.01, 0.175, 0.175, 2.1], [0.2, 0, 0.0, 0.09, 0.1, 2.0], [0.222, 0, 0.0, 0.01, 0.01, 2.0]], 22, 4)
	# Visor band wrapped round the front.
	var pts := PackedVector3Array()
	for i in 15:
		var an := lerpf(-1.32, 1.32, i / 14.0)
		for j in 5:
			var v := j / 4.0
			var hgt := lerpf(-0.06, 0.1, v) * (1.0 - 0.28 * absf(an) / 1.32)
			var r := 0.222 - 0.06 * pow(v * 2.0 - 1.0, 2.0) * 0.35
			pts.append(Vector3(sin(an) * r * 0.955, hgt, -cos(an) * (r + 0.012)))
	m.use("glass", Color(0.02, 0.025, 0.035))
	m.patch(pts, 14, 4)
	_neon(m, st.glow, 0.85)
	var line := PackedVector3Array()
	for i in 15:
		line.append(pts[i * 5] + Vector3(0, -0.004, 0))
	m.tube(line, 0.008, -1.0, 5)
	_paint(m, b) # centre stripe and chin
	var stripe := PackedVector3Array()
	for i in 12:
		var an := lerpf(0.62, 3.0, i / 11.0)
		for x: float in [0.04, -0.04]:
			stripe.append(Vector3(x, 0.012 + sin(an) * 0.206, -cos(an) * 0.213))
	m.patch(stripe, 11, 1)
	m.patch(stripe, 11, 1, Vector2.ONE, true)
	m.box(Vector3(0, -0.118, -0.185), Vector3(0.16, 0.035, 0.05), 0.012)
	match str(st.top):
		"fin":
			_paint(m, b)
			plate(m, 0, 0.03, PackedVector2Array([Vector2(-0.12, 0.17), Vector2(0.17, 0.12), Vector2(0.27, 0.34), Vector2(0.1, 0.28)]))
		"crown":
			m.use("chrome", Color(1.0, 0.72, 0.16))
			for k in 8:
				var an := TAU * k / 8.0
				var an2 := TAU * (k + 0.5) / 8.0
				var an3 := TAU * (k + 1) / 8.0
				var q0 := Vector3(cos(an) * 0.15, 0.17, sin(an) * 0.15)
				var q1 := Vector3(cos(an3) * 0.15, 0.17, sin(an3) * 0.15)
				var h0 := q0 + Vector3(q0.x * 0.12, 0.07, q0.z * 0.12)
				var h1 := q1 + Vector3(q1.x * 0.12, 0.07, q1.z * 0.12)
				var tip := Vector3(cos(an2) * 0.185, 0.35, sin(an2) * 0.185)
				for flip in 2:
					if flip == 0:
						m.quad(q1, q0, h0, h1)
						m.tri(h1, h0, tip)
					else:
						m.quad(q0, q1, h1, h0)
						m.tri(h0, h1, tip)
				_ball(m, tip, 0.018)
		"bolt":
			_paint(m, b)
			plate(m, 0, 0.03, PackedVector2Array([Vector2(-0.05, 0.19), Vector2(0.05, 0.18), Vector2(0.03, 0.28), Vector2(0.13, 0.27), Vector2(-0.02, 0.5), Vector2(0.01, 0.35), Vector2(-0.09, 0.36)]))
		"prop":
			m.use("chrome", CHROME)
			m.tube(PackedVector3Array([Vector3(0, 0.2, 0), Vector3(0, 0.3, 0)]), 0.012, -1.0, 6)
			_paint(m, b)
			for s: float in [0.0, PI]:
				m.push(Transform3D(Basis(Vector3.UP, s + 0.5) * Basis(Vector3.RIGHT, 0.35), Vector3(0, 0.3, 0)))
				loft(m, [[-0.19, 0, 0, 0.01, 0.004, 2.0], [-0.14, 0, 0, 0.045, 0.008, 2.0], [0.0, 0, 0, 0.018, 0.012, 2.0]], 10)
				m.pop()
			_ball(m, Vector3(0, 0.31, 0), 0.026)
		"ears":
			for s: float in [-1.0, 1.0]:
				m.at(Vector3(s * 0.11, 0.19, 0.01), 0, 0, -s * 0.35)
				_paint(m, a)
				m.lathe(PackedVector2Array([Vector2(0.075, -0.04), Vector2(0.05, 0.06), Vector2(0.0, 0.16)]), 4)
				_paint(m, b)
				m.tri(Vector3(0.04, 0.0, -0.052), Vector3(-0.04, 0.0, -0.052), Vector3(0.0, 0.11, -0.022))
				m.pop()
		"horns":
			m.use("plastic", Color(0.80, 0.74, 0.62))
			for s: float in [-1.0, 1.0]:
				m.tube(PackedVector3Array([Vector3(s * 0.17, 0.1, 0.0), Vector3(s * 0.27, 0.13, -0.01), Vector3(s * 0.32, 0.22, -0.03), Vector3(s * 0.31, 0.34, -0.06)]), 0.045, 0.004, 9)
			m.use("chrome", CHROME)
			for s: float in [-1.0, 1.0]:
				m.tube(PackedVector3Array([Vector3(s * 0.165, 0.09, 0.0), Vector3(s * 0.2, 0.105, 0.0)]), 0.055, -1.0, 10)
		"mohawk":
			_neon(m, st.glow, 0.55)
			for k in 7:
				var an := lerpf(0.75, 2.6, k / 6.0)
				var base := Vector3(0, 0.012 + sin(an) * 0.2, -cos(an) * 0.208)
				var out := Vector3(0, sin(an), -cos(an) + 0.55).normalized()
				m.push(Transform3D(Basis(Vector3.RIGHT, Vector3(0, out.y, out.z), Vector3(0, -out.z, out.y)), base))
				m.lathe(PackedVector2Array([Vector2(0.032, -0.02), Vector2(0.026, 0.07), Vector2(0.0, 0.17 + 0.03 * sin(k * 2.0))]), 5)
				m.pop()
		"phones":
			m.use("plastic", Color(0.05, 0.05, 0.06))
			var band := PackedVector3Array()
			for k in 13:
				var an := PI * k / 12.0
				band.append(Vector3(cos(an) * 0.215, 0.02 + sin(an) * 0.225, 0.01))
			m.tube(band, 0.018, -1.0, 6)
			for s: float in [-1.0, 1.0]:
				m.push(Transform3D(Basis(Vector3.BACK, -PI * 0.5 * s), Vector3(s * 0.19, 0.01, 0.01)))
				_paint(m, b)
				m.lathe(PackedVector2Array([Vector2(0.085, 0.0), Vector2(0.09, 0.03), Vector2(0.07, 0.055), Vector2(0, 0.06)]), 16)
				_neon(m, st.glow, 0.8)
				m.lathe(PackedVector2Array([Vector2(0.05, 0.061), Vector2(0.03, 0.063)]), 16)
				m.pop()
	m.pop()

## Seats the real Space Nomad model (`model` is a fresh copy of it) in the kart: sitting, hands on the wheel, boots on the pedals.
static func seat_nomad(rig: Rig, model: Node3D) -> void:
	rig.torso = Node3D.new()
	rig.torso.name = "Torso"
	rig.torso.position = Vector3(0, 0.36, 0.34)
	rig.body.add_child(rig.torso)
	var sc := 1.5
	rig.torso.add_child(model)
	for ap in model.find_children("*", "AnimationPlayer", true, false):
		(ap as AnimationPlayer).stop()
		ap.process_mode = Node.PROCESS_MODE_DISABLED
	for tr in model.find_children("*", "AnimationTree", true, false):
		tr.set("active", false)
	model.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * sc), Vector3(0, -0.468 * sc, 0.06))
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	var sk := found[0] as Skeleton3D
	for b in sk.get_bone_count():
		sk.reset_bone_pose(b)
	# Model space: +Z forward, x mirrored. Arms aim at the wheel rim, legs at the pedals.
	var lean := Vector3(0, 0.97, -0.24)
	for n: String in ["Spine", "Spine1", "Spine2"]:
		_aim(sk, n, lean)
	for s: Array in [["Left", 1.0], ["Right", -1.0]]:
		var x: float = s[1]
		_aim(sk, s[0] + "Arm", Vector3(x * 0.42, -0.72, 0.55))
		_aim(sk, s[0] + "ForeArm", Vector3(x * -0.30, 0.16, 0.94))
		_aim(sk, s[0] + "Hand", Vector3(x * -0.25, -0.1, 0.95))
		_aim(sk, s[0] + "UpLeg", Vector3(x * 0.22, 0.26, 0.94))
		_aim(sk, s[0] + "Leg", Vector3(x * -0.08, -0.52, 0.85))
		_aim(sk, s[0] + "Foot", Vector3(0.0, 0.55, 0.83))
		for i in sk.get_bone_count(): # close the fingers round the rim
			var nm := sk.get_bone_name(i)
			if nm.contains(s[0] + "Hand") and nm.length() > ("mixamorig_" + str(s[0]) + "Hand").length() and not nm.contains("Thumb"):
				sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * Quaternion(Vector3.RIGHT, 0.75))
	var hb := sk.find_bone("mixamorig_Head")
	if hb >= 0:
		_aim(sk, "Head", Vector3(0, 1.0, 0.06))

## Turns a bone so that it points along `dir` (skeleton space), keeping its own roll.
static func _aim(sk: Skeleton3D, bone: String, dir: Vector3) -> void:
	var i := sk.find_bone("mixamorig_" + bone)
	if i < 0:
		return
	var g := _turn(sk, i)
	var q := Quaternion((g * Vector3.UP).normalized(), dir.normalized()) * g
	var par := sk.get_bone_parent(i)
	var pq := _turn(sk, par) if par >= 0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(i, (pq.inverse() * q).normalized())

## Rotation of a bone in skeleton space (worked out here, so it also holds before the skeleton has entered the tree).
static func _turn(sk: Skeleton3D, i: int) -> Quaternion:
	var q := sk.get_bone_pose_rotation(i)
	var par := sk.get_bone_parent(i)
	return (_turn(sk, par) * q if par >= 0 else q).normalized()

# ---------------------------------------------------------------- fire, smoke, light

static func _lights(rig: Rig, st: Dictionary) -> void:
	var up := 0.1 if str(st.wing) == "rocket" else 0.0
	var fm := ShaderMaterial.new()
	fm.shader = load("res://assets/kart/shaders/flame.gdshader")
	fm.set_shader_parameter("color", st.glow)
	for e: Array in [[0.10, 1.25], [0.055, 0.8]]:
		for x: float in [-0.28, 0.28]:
			var m := Kit.new(2)
			m.use("flame")
			var prof := [Vector2(0.5, 0.0), Vector2(1.0, 0.16), Vector2(0.8, 0.45), Vector2(0.4, 0.75), Vector2(0.0, 1.0)]
			var pts := PackedVector3Array()
			for q: Vector2 in prof:
				for k in 13:
					var a := TAU * k / 12.0
					pts.append(Vector3(cos(a) * q.x * float(e[0]), sin(a) * q.x * float(e[0]), q.y * float(e[1])))
			m.patch(pts, 4, 12)
			# patch UV.x runs along the flame; the shader wants it in UV.y
			var s: Kit.Surf = m.areas["main"]["flame"]
			for i in s.u.size():
				s.u[i] = Vector2(s.u[i].y, s.u[i].x)
			var mi := _mesh(rig.body, m, {"flame": fm}, "Flame")
			mi.position = Vector3(x, 0.45 + up, 1.46)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			rig.flames.append(mi)
	rig.brake = StandardMaterial3D.new()
	rig.brake.albedo_color = Color(0.25, 0.01, 0.01)
	rig.brake.emission_enabled = true
	rig.brake.emission = Color(1.0, 0.05, 0.02)
	for x: float in [-0.43, 0.43]:
		var b := MeshInstance3D.new()
		b.name = "BrakeLight"
		var bm := BoxMesh.new()
		bm.size = Vector3(0.22, 0.055, 0.03)
		bm.material = rig.brake
		b.mesh = bm
		b.position = Vector3(x, 0.33, 1.355)
		rig.body.add_child(b)
	rig.glow = OmniLight3D.new()
	rig.glow.light_color = st.glow
	rig.glow.omni_range = 3.4
	rig.glow.light_energy = 1.1
	rig.glow.position = Vector3(0, 0.35, 0.9)
	rig.root.add_child(rig.glow)
	if _smoke_mat == null:
		_smoke_mat = ParticleProcessMaterial.new()
		_smoke_mat.direction = Vector3(0, 0.6, 1)
		_smoke_mat.spread = 25.0
		_smoke_mat.initial_velocity_min = 0.6
		_smoke_mat.initial_velocity_max = 1.8
		_smoke_mat.gravity = Vector3(0, 0.9, 0)
		_smoke_mat.scale_min = 0.7
		_smoke_mat.scale_max = 1.5
		var sc := Curve.new()
		sc.add_point(Vector2(0, 0.25))
		sc.add_point(Vector2(1, 1.0))
		var sct := CurveTexture.new()
		sct.curve = sc
		_smoke_mat.scale_curve = sct
		var g := Gradient.new()
		g.set_color(0, Color(0.8, 0.8, 0.84, 0.3))
		g.set_color(1, Color(0.75, 0.72, 0.80, 0.0))
		var gt := GradientTexture1D.new()
		gt.gradient = g
		_smoke_mat.color_ramp = gt
		_smoke_mat.angle_min = -180.0
		_smoke_mat.angle_max = 180.0
		_smoke_quad = QuadMesh.new()
		_smoke_quad.size = Vector2(1.1, 1.1)
		var sm := StandardMaterial3D.new()
		var puff := Gradient.new() # soft round puff
		puff.set_color(0, Color(1, 1, 1, 1))
		puff.add_point(0.45, Color(1, 1, 1, 0.55))
		puff.set_color(puff.get_point_count() - 1, Color(1, 1, 1, 0))
		var pt := GradientTexture2D.new()
		pt.gradient = puff
		pt.fill = GradientTexture2D.FILL_RADIAL
		pt.fill_from = Vector2(0.5, 0.5)
		pt.fill_to = Vector2(0.5, 0.0)
		pt.width = 64
		pt.height = 64
		sm.albedo_texture = pt
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.vertex_color_use_as_albedo = true
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		sm.roughness = 1.0
		_smoke_quad.material = sm
	for x: float in [-TRACK_R, TRACK_R]:
		var ps := GPUParticles3D.new()
		ps.name = "TyreSmoke"
		ps.amount = 18
		ps.lifetime = 0.75
		ps.process_material = _smoke_mat
		ps.draw_pass_1 = _smoke_quad
		ps.position = Vector3(x, 0.08, AXLE_R + 0.2)
		ps.emitting = false
		ps.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 5, 30))
		rig.root.add_child(ps)
		rig.smoke.append(ps)
