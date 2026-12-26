extends Node3D
## Mirror Car (mirror_car_1) part 2: the ordinary passenger car that is left standing when the mirror illusion shatters,
## built in code after the reference picture of a long commuter carriage at night:
##   cream walls and curved ceiling coves, two rows of fluorescent panels, ceiling vents, two chrome handrails with hanging strap
##   loops, overhead mesh luggage racks on brackets with suitcases / duffels / boxes, side windows onto a snowy night (the train
##   is moving: window_night.gdshader), 2+2 rows of padded blue-grey and charcoal seats facing the EXIT, a grey aisle with yellow
##   edge lines, a cyan neon strip on the left and a magenta one on the right, and at the far end a bulkhead with sliding double
##   doors, a lit green EXIT sign, posters, an emergency box and an intercom.
## The EXIT doors slide open on open_exit_door(); the exit trigger sits in the gangway behind them.
## mirror_car_1.gd keeps this node disabled and hidden until the shatter.

const Mesh3 := preload("res://scripts/cat_room_mesh.gd")
const SHADER_DIR := "res://assets/mirror_car/shaders/"
const SIGN_FONT_PATH := "res://fonts/Jet brain mono/ttf/JetBrainsMono-Bold.ttf"

const HW := 2.3          # inner half width at the walls
const REAR := 15.0       # entrance end (Space Nomad starts here)
const FRONT := -15.0     # EXIT end
const WIN_LO := 0.95
const WIN_HI := 1.92
const WALL_TOP := 2.35
const CEIL := 3.0
const CEIL_HW := 1.05
const AISLE_HW := 1.0
const BAY := 2.1
const WIN_W := 1.5
const RACK_Y := 2.18
const ROW_START := 11.6
const ROW_PITCH := 1.05
const ROW_COUNT := 23
const DOOR_W := 1.3
const DOOR_H := 2.15

## Where Space Nomad stands when the illusion breaks (aisle, rear end, facing the EXIT).
const START := Vector3(0.0, 0.05, 12.9)

var exit_trigger: Area3D
var exit_label: Label3D
var _door_panels: Array[StaticBody3D] = []
var _sign_font: Font
var _rng := RandomNumberGenerator.new()

# materials
var m_wall: StandardMaterial3D
var m_wall_dark: StandardMaterial3D
var m_frame: StandardMaterial3D
var m_chrome: StandardMaterial3D
var m_floor: StandardMaterial3D
var m_aisle: StandardMaterial3D
var m_plastic: StandardMaterial3D
var m_metal_dark: StandardMaterial3D
var m_fabric_a: StandardMaterial3D
var m_fabric_b: StandardMaterial3D
var m_strap: StandardMaterial3D

func build() -> void:
	name = "PassengerCar"
	_rng.seed = 5150
	if ResourceLoader.exists(SIGN_FONT_PATH):
		_sign_font = load(SIGN_FONT_PATH) as Font
	_make_materials()
	_build_floor()
	_build_walls()
	_build_ceiling()
	_build_racks()
	_build_seats()
	_build_rails()
	_build_front_end()
	_build_rear_end()
	_build_lights()

# ---------------------------------------------------------------- helpers

func _mat(col: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _glow(col: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(col.darkened(0.3), 0.4)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m

func _make_materials() -> void:
	m_wall = _mat(Color(0.80, 0.77, 0.68), 0.72)
	m_wall_dark = _mat(Color(0.62, 0.6, 0.54), 0.75)
	m_frame = _mat(Color(0.7, 0.71, 0.7), 0.45, 0.3)
	m_chrome = _mat(Color(0.82, 0.84, 0.86), 0.22, 1.0)
	m_floor = _mat(Color(0.22, 0.23, 0.24), 0.6)
	m_aisle = _mat(Color(0.34, 0.35, 0.36), 0.26, 0.1)
	m_plastic = _mat(Color(0.42, 0.43, 0.45), 0.55)
	m_metal_dark = _mat(Color(0.16, 0.17, 0.19), 0.45, 0.6)
	m_fabric_a = _mat(Color(0.34, 0.40, 0.52), 0.92)
	m_fabric_b = _mat(Color(0.27, 0.27, 0.32), 0.92)
	m_strap = _mat(Color(0.3, 0.2, 0.14), 0.7)

func _box(pos: Vector3, size: Vector3, mat: Material, solid: bool = false, parent: Node3D = null) -> Node3D:
	var holder: Node3D
	if solid:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		holder = sb
	else:
		holder = Node3D.new()
	if mat != null:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		holder.add_child(mi)
	holder.position = pos
	(parent if parent != null else self).add_child(holder)
	return holder

func _collider(pos: Vector3, size: Vector3, surface: String = "") -> StaticBody3D:
	var sb := _box(pos, size, null, true) as StaticBody3D
	if surface != "":
		sb.set_meta("footstep_surface", surface)
	return sb

## One MultiMeshInstance3D of `mesh` at every transform.
func _multi(mesh: Mesh, mat: Material, xfs: Array, shadows: bool = true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi

func _box_mesh(size: Vector3) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = size
	return bm

func _label(text: String, pos: Vector3, yaw: float, px: float, col: Color, size: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.rotation.y = yaw
	l.pixel_size = px
	l.font_size = size
	l.modulate = col
	l.outline_size = 0
	if _sign_font != null:
		l.font = _sign_font
	add_child(l)
	return l

# ---------------------------------------------------------------- floor / walls / ceiling

func _build_floor() -> void:
	var length := REAR - FRONT
	var zc := (REAR + FRONT) * 0.5
	_box(Vector3(0.0, -0.05, zc), Vector3(HW * 2.0, 0.1, length), m_floor)
	_collider(Vector3(0.0, -0.2, zc), Vector3(HW * 2.0 + 0.4, 0.4, length + 0.4), "tile")
	_box(Vector3(0.0, 0.003, zc), Vector3(AISLE_HW * 1.56, 0.006, length), m_aisle)
	var yellow := _mat(Color(0.86, 0.68, 0.16), 0.5)
	for side in [-1.0, 1.0]:
		var s: float = side
		_box(Vector3(s * 0.78, 0.007, zc), Vector3(0.045, 0.006, length), yellow)
		# Neon strip along the seat bases: cyan on the left, magenta on the right (as seen walking to the EXIT).
		var neon := _glow(Color(0.2, 0.95, 1.0) if s < 0.0 else Color(1.0, 0.3, 0.9), 3.0)
		_box(Vector3(s * 0.97, 0.012, zc), Vector3(0.035, 0.016, length - 0.8), neon)
		_box(Vector3(s * (HW - 0.05), 0.1, zc), Vector3(0.1, 0.2, length), m_metal_dark)

func _window_spans() -> Array:
	var out := []
	var z := REAR - 2.4
	while z > FRONT + 2.3:
		out.append(z)
		z -= BAY
	return out

func _build_walls() -> void:
	var length := REAR - FRONT
	var zc := (REAR + FRONT) * 0.5
	var spans := _window_spans()
	var win_mat := ShaderMaterial.new()
	win_mat.shader = load(SHADER_DIR + "window_night.gdshader")
	for side in [-1.0, 1.0]:
		var s: float = side
		var wx := s * (HW + 0.05)
		_collider(Vector3(s * (HW + 0.2), 1.6, zc), Vector3(0.3, 3.4, length))
		_box(Vector3(wx, WIN_LO * 0.5, zc), Vector3(0.1, WIN_LO, length), m_wall)
		_box(Vector3(wx, (WIN_HI + WALL_TOP) * 0.5, zc), Vector3(0.1, WALL_TOP - WIN_HI, length), m_wall)
		# Pillars between the windows.
		var edges := [REAR]
		for c in spans:
			edges.append(float(c) + WIN_W * 0.5)
			edges.append(float(c) - WIN_W * 0.5)
		edges.append(FRONT)
		for k in range(0, edges.size(), 2):
			var z0: float = edges[k]
			var z1: float = edges[k + 1]
			if z0 - z1 > 0.01:
				_box(Vector3(wx, (WIN_LO + WIN_HI) * 0.5, (z0 + z1) * 0.5), Vector3(0.1, WIN_HI - WIN_LO, z0 - z1), m_wall)
		var wh := WIN_HI - WIN_LO
		var k2 := 0
		for c in spans:
			var cz: float = c
			var glass := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(WIN_W, wh)
			glass.mesh = qm
			var wm := win_mat.duplicate() as ShaderMaterial
			wm.set_shader_parameter("seed", float(k2) * 0.37 + (0.0 if s < 0.0 else 5.0))
			glass.material_override = wm
			glass.position = Vector3(s * (HW + 0.09), (WIN_LO + WIN_HI) * 0.5, cz)
			glass.rotation.y = -s * PI * 0.5
			glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(glass)
			# Frame, sill, top latch, the little wall lamp above, and the panel seam below.
			var fx := s * (HW - 0.0)
			_box(Vector3(fx, WIN_HI - 0.03, cz), Vector3(0.08, 0.06, WIN_W + 0.08), m_frame)
			_box(Vector3(fx, WIN_LO + 0.03, cz), Vector3(0.08, 0.06, WIN_W + 0.08), m_frame)
			_box(Vector3(s * (HW - 0.06), WIN_LO - 0.02, cz), Vector3(0.14, 0.04, WIN_W + 0.1), m_frame)
			for e in [-1.0, 1.0]:
				_box(Vector3(fx, (WIN_LO + WIN_HI) * 0.5, cz + e * WIN_W * 0.5), Vector3(0.08, wh, 0.06), m_frame)
			_box(Vector3(fx - s * 0.01, (WIN_LO + WIN_HI) * 0.5 + 0.18, cz), Vector3(0.06, 0.03, WIN_W - 0.05), m_frame)
			_box(Vector3(s * (HW - 0.02), WIN_HI - 0.1, cz - 0.3), Vector3(0.05, 0.05, 0.18), m_metal_dark)
			_box(Vector3(s * (HW - 0.01), 2.06, cz), Vector3(0.03, 0.07, 0.22), _glow(Color(1.0, 0.93, 0.78), 2.2))
			_box(Vector3(s * (HW - 0.0), WIN_LO * 0.5, cz + BAY * 0.5), Vector3(0.02, WIN_LO - 0.1, 0.012), m_wall_dark)
			# Coat hook on the pillar.
			_box(Vector3(s * (HW - 0.03), WIN_HI - 0.05, cz + BAY * 0.5), Vector3(0.05, 0.08, 0.02), m_metal_dark)
			_box(Vector3(s * (HW - 0.07), WIN_HI - 0.1, cz + BAY * 0.5), Vector3(0.05, 0.02, 0.02), m_metal_dark)
			k2 += 1
		_cove(s)

## Curved ceiling cove from the top of the wall to the flat ceiling (quarter ellipse swept along the car).
func _cove(s: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rx := HW - CEIL_HW
	var ry := CEIL - WALL_TOP
	var steps := 10
	var pts: Array[Vector2] = []
	var nrm: Array[Vector3] = []
	for i in steps + 1:
		var a := PI * 0.5 * float(i) / float(steps)
		pts.append(Vector2(s * (CEIL_HW + rx * cos(a)), WALL_TOP + ry * sin(a)))
		nrm.append(Vector3(-s * cos(a) / rx, -sin(a) / ry, 0.0).normalized())
	for i in steps:
		var a := pts[i]
		var b := pts[i + 1]
		var quad := [Vector3(a.x, a.y, REAR), Vector3(b.x, b.y, REAR), Vector3(b.x, b.y, FRONT), Vector3(a.x, a.y, FRONT)]
		var qn := [nrm[i], nrm[i + 1], nrm[i + 1], nrm[i]]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(qn[k])
			st.set_uv(Vector2((quad[k] as Vector3).z, float(i + int(k == 1 or k == 2)) * 0.15))
			st.add_vertex(quad[k])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := m_wall.duplicate() as StandardMaterial3D
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	add_child(mi)

func _build_ceiling() -> void:
	var length := REAR - FRONT
	var zc := (REAR + FRONT) * 0.5
	_box(Vector3(0.0, CEIL + 0.02, zc), Vector3(CEIL_HW * 2.0 + 0.1, 0.04, length), m_wall)
	_collider(Vector3(0.0, CEIL + 0.2, zc), Vector3(HW * 2.0 + 0.4, 0.4, length))
	# Two raised trims along the ceiling, vents down the middle.
	for side in [-1.0, 1.0]:
		_box(Vector3(side * 0.62, CEIL - 0.015, zc), Vector3(0.05, 0.03, length), m_wall_dark)
	var vent_mat := _mat(Color(0.25, 0.26, 0.27), 0.6, 0.4)
	var slat := _mat(Color(0.12, 0.12, 0.13), 0.7)
	var z := REAR - 3.0
	while z > FRONT + 2.0:
		_box(Vector3(0.0, CEIL - 0.01, z), Vector3(0.8, 0.02, 0.42), vent_mat)
		for k in 6:
			_box(Vector3(0.0, CEIL - 0.024, z - 0.16 + k * 0.064), Vector3(0.72, 0.008, 0.02), slat)
		z -= 4.2
	# Fluorescent light panels on the coves, one per bay on each side.
	var tube := _glow(Color(1.0, 0.96, 0.86), 3.4)
	var housing := _mat(Color(0.78, 0.78, 0.76), 0.5, 0.2)
	for side in [-1.0, 1.0]:
		var s: float = side
		for c in _window_spans():
			var cz: float = c
			var h := _box(Vector3(s * 1.32, CEIL - 0.06, cz), Vector3(0.36, 0.05, 1.36), housing)
			h.rotation.z = s * 0.32
			var t := _box(Vector3(s * 1.315, CEIL - 0.09, cz), Vector3(0.28, 0.02, 1.26), tube)
			t.rotation.z = s * 0.32

# ---------------------------------------------------------------- racks, luggage, rails

func _build_racks() -> void:
	var length := REAR - FRONT - 3.2
	var zc := (REAR + FRONT) * 0.5
	var grate := ShaderMaterial.new()
	grate.shader = load(SHADER_DIR + "rack_grate.gdshader")
	grate.set_shader_parameter("size_m", Vector2(0.72, length))
	for side in [-1.0, 1.0]:
		var s: float = side
		var shelf := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(0.72, length)
		shelf.mesh = pm
		shelf.material_override = grate
		shelf.position = Vector3(s * (HW - 0.36), RACK_Y, zc)
		add_child(shelf)
		_collider(Vector3(s * (HW - 0.36), RACK_Y, zc), Vector3(0.72, 0.06, length))
		var tube := CylinderMesh.new()
		tube.top_radius = 0.022
		tube.bottom_radius = 0.022
		tube.height = length
		for p in [Vector2(HW - 0.72, RACK_Y), Vector2(HW - 0.74, RACK_Y + 0.12), Vector2(HW - 0.03, RACK_Y + 0.02)]:
			var mi := MeshInstance3D.new()
			mi.mesh = tube
			mi.material_override = m_chrome
			mi.position = Vector3(s * p.x, p.y, zc)
			mi.rotation.x = PI * 0.5
			add_child(mi)
		# Brackets every bay: a diagonal arm from the wall up to the rack lip.
		var z := zc + length * 0.5
		while z >= zc - length * 0.5:
			var arm := _box(Vector3(s * (HW - 0.38), RACK_Y - 0.17, z), Vector3(0.78, 0.04, 0.04), m_chrome)
			arm.rotation.z = s * 0.42
			_box(Vector3(s * (HW - 0.37), RACK_Y + 0.06, z), Vector3(0.04, 0.12, 0.04), m_chrome)
			z -= BAY
		_luggage(s, zc, length)

func _luggage(s: float, zc: float, length: float) -> void:
	var z := zc + length * 0.5 - 0.5
	var leather := _mat(Color(0.33, 0.24, 0.16), 0.65)
	var shell := _mat(Color(0.26, 0.27, 0.29), 0.4, 0.3)
	var card := _mat(Color(0.67, 0.52, 0.34), 0.85)
	var tape := _mat(Color(0.76, 0.66, 0.5), 0.5)
	var canvas := _mat(Color(0.36, 0.38, 0.32), 0.9)
	var olive := _mat(Color(0.48, 0.42, 0.26), 0.85)
	while z > zc - length * 0.5 + 0.4:
		var roll := _rng.randf()
		var x := s * (HW - 0.36 + _rng.randf_range(-0.06, 0.06))
		if roll < 0.18:
			var hgt := 0.42
			var sb := _box(Vector3(x, RACK_Y + hgt * 0.5 + 0.02, z), Vector3(0.55, hgt, 0.75), shell)
			sb.rotation.y = _rng.randf_range(-0.08, 0.08)
			_box(Vector3(0.0, 0.0, 0.0), Vector3(0.57, 0.04, 0.77), m_metal_dark, false, sb)
			_box(Vector3(-s * 0.29, 0.08, 0.0), Vector3(0.03, 0.04, 0.2), m_metal_dark, false, sb)
			z -= 0.95
		elif roll < 0.38:
			var mi := MeshInstance3D.new()
			var cap := CapsuleMesh.new()
			cap.radius = 0.17
			cap.height = 0.72
			mi.mesh = cap
			mi.material_override = leather
			mi.position = Vector3(x, RACK_Y + 0.18, z)
			mi.rotation = Vector3(PI * 0.5, _rng.randf_range(-0.15, 0.15), 0.0)
			mi.scale = Vector3(1.0, 1.0, 0.82)
			add_child(mi)
			_box(Vector3(x, RACK_Y + 0.36, z), Vector3(0.04, 0.03, 0.36), m_strap)
			z -= 0.9
		elif roll < 0.55:
			var sz := _rng.randf_range(0.3, 0.42)
			var bx := _box(Vector3(x, RACK_Y + sz * 0.5 + 0.02, z), Vector3(sz * 1.1, sz, sz), card)
			bx.rotation.y = _rng.randf_range(-0.2, 0.2)
			_box(Vector3(0.0, sz * 0.5 + 0.002, 0.0), Vector3(sz * 1.1 + 0.002, 0.004, 0.06), tape, false, bx)
			z -= sz + 0.25
		elif roll < 0.68:
			var bp := _box(Vector3(x, RACK_Y + 0.17, z), Vector3(0.34, 0.3, 0.4), canvas if _rng.randf() < 0.5 else olive)
			bp.rotation.y = _rng.randf_range(-0.3, 0.3)
			_box(Vector3(0.0, 0.06, 0.2), Vector3(0.26, 0.16, 0.06), canvas, false, bp)
			z -= 0.6
		else:
			z -= _rng.randf_range(0.6, 1.4)

func _build_rails() -> void:
	var length := REAR - FRONT - 2.4
	var zc := (REAR + FRONT) * 0.5
	var rail := CylinderMesh.new()
	rail.top_radius = 0.02
	rail.bottom_radius = 0.02
	rail.height = length
	var pole := CylinderMesh.new()
	pole.top_radius = 0.018
	pole.bottom_radius = 0.018
	pole.height = CEIL - 2.6
	var strap := _box_mesh(Vector3(0.035, 0.22, 0.012))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.045
	ring.outer_radius = 0.068
	ring.rings = 16
	ring.ring_segments = 6
	var strap_x: Array = []
	var ring_x: Array = []
	var pole_x: Array = []
	for side in [-1.0, 1.0]:
		var s: float = side
		var mi := MeshInstance3D.new()
		mi.mesh = rail
		mi.material_override = m_chrome
		mi.position = Vector3(s * 0.88, 2.6, zc)
		mi.rotation.x = PI * 0.5
		add_child(mi)
		var z := zc + length * 0.5
		while z >= zc - length * 0.5:
			pole_x.append(Transform3D(Basis(), Vector3(s * 0.88, 2.6 + pole.height * 0.5, z)))
			z -= 3.0
		z = zc + length * 0.5 - 0.3
		while z >= zc - length * 0.5 + 0.3:
			var sway := _rng.randf_range(-0.12, 0.12)
			var b := Basis(Vector3(1, 0, 0), sway)
			strap_x.append(Transform3D(b, Vector3(s * 0.88, 2.6, z) + b * Vector3(0.0, -0.13, 0.0)))
			ring_x.append(Transform3D(b * Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(s * 0.88, 2.6, z) + b * Vector3(0.0, -0.3, 0.0)))
			z -= 0.62
	_multi(pole, m_chrome, pole_x)
	_multi(strap, m_strap, strap_x, false)
	_multi(ring, m_strap, ring_x, false)

# ---------------------------------------------------------------- seats

func _seat_meshes() -> Dictionary:
	var d := {}
	d["cushion"] = Mesh3.commit(Mesh3.pillow(0.5, 0.48, 0.13, 10, 0.0), null)
	d["back"] = Mesh3.commit(Mesh3.pillow(0.5, 0.62, 0.13, 10, 0.0), null)
	d["head"] = Mesh3.commit(Mesh3.pillow(0.44, 0.2, 0.12, 8, 0.0), null)
	d["shell"] = _box_mesh(Vector3(0.56, 0.98, 0.05))
	d["arm"] = _box_mesh(Vector3(0.06, 0.05, 0.44))
	d["arm_post"] = _box_mesh(Vector3(0.05, 0.2, 0.05))
	d["frame"] = _box_mesh(Vector3(1.24, 0.08, 0.4))
	d["leg"] = _box_mesh(Vector3(0.07, 0.34, 0.3))
	d["tray"] = _box_mesh(Vector3(0.4, 0.28, 0.025))
	d["grip"] = _box_mesh(Vector3(0.03, 0.03, 0.14))
	d["grip_post"] = _box_mesh(Vector3(0.03, 0.09, 0.03))
	return d

func _build_seats() -> void:
	var ms := _seat_meshes()
	var tone_a := {"cushion": [], "back": [], "head": []}
	var tone_b := {"cushion": [], "back": [], "head": []}
	var shells: Array = []
	var arms: Array = []
	var posts: Array = []
	var frames: Array = []
	var legs: Array = []
	var trays: Array = []
	var grips: Array = []
	var grip_posts: Array = []
	for r in ROW_COUNT:
		var z := ROW_START - r * ROW_PITCH
		# f = the way the seats face: the first row faces the entrance, every other row faces the EXIT (as in the picture).
		var f := 1.0 if r == 0 else -1.0
		var lean := Basis(Vector3(1, 0, 0), deg_to_rad(78.0) * f) # upright pillow, top leaning back
		var tilt := Basis(Vector3(1, 0, 0), deg_to_rad(-12.0) * f)
		for side in [-1.0, 1.0]:
			var s: float = side
			var bc := Vector3(s * 1.63, 0.0, z) # block centre (two seats)
			_collider(Vector3(bc.x, 0.62, z - f * 0.05), Vector3(1.26, 1.24, 0.66))
			for k in [-1.0, 1.0]:
				var sx: float = bc.x + k * 0.31
				var tone: Dictionary = tone_a if _rng.randf() < 0.55 else tone_b
				(tone["cushion"] as Array).append(Transform3D(Basis(), Vector3(sx, 0.47, z + f * 0.04)))
				(tone["back"] as Array).append(Transform3D(lean, Vector3(sx, 0.86, z - f * 0.23)))
				(tone["head"] as Array).append(Transform3D(lean, Vector3(sx, 1.27, z - f * 0.31)))
				shells.append(Transform3D(tilt, Vector3(sx, 0.9, z - f * 0.33)))
				trays.append(Transform3D(tilt, Vector3(sx, 0.95, z - f * 0.365)))
			for k in [-1.0, 0.0, 1.0]:
				var ax: float = bc.x + k * 0.62
				arms.append(Transform3D(Basis(), Vector3(ax, 0.68, z + f * 0.02)))
				posts.append(Transform3D(Basis(), Vector3(ax, 0.58, z + f * 0.2)))
			frames.append(Transform3D(Basis(), Vector3(bc.x, 0.36, z)))
			var aisle_x: float = bc.x - s * 0.55
			legs.append(Transform3D(Basis(), Vector3(aisle_x, 0.17, z)))
			# Chrome grab handle on top of the aisle seat's back.
			var gx: float = bc.x - s * 0.5
			grips.append(Transform3D(Basis(), Vector3(gx, 1.47, z - f * 0.4)))
			grip_posts.append(Transform3D(Basis(), Vector3(gx, 1.42, z - f * 0.34)))
			grip_posts.append(Transform3D(Basis(), Vector3(gx, 1.42, z - f * 0.46)))
	for t in [[tone_a, m_fabric_a], [tone_b, m_fabric_b]]:
		var tone: Dictionary = t[0]
		var mat: Material = t[1]
		_multi(ms["cushion"], mat, tone["cushion"])
		_multi(ms["back"], mat, tone["back"])
		_multi(ms["head"], mat, tone["head"])
	_multi(ms["shell"], m_plastic, shells)
	_multi(ms["tray"], m_wall_dark, trays, false)
	_multi(ms["arm"], m_metal_dark, arms)
	_multi(ms["arm_post"], m_metal_dark, posts, false)
	_multi(ms["frame"], m_metal_dark, frames)
	_multi(ms["leg"], m_metal_dark, legs)
	_multi(ms["grip"], m_chrome, grips, false)
	_multi(ms["grip_post"], m_chrome, grip_posts, false)

# ---------------------------------------------------------------- ends

## End bulkhead at z with a door opening; returns nothing (adds solid wall pieces).
func _bulkhead(z: float, face: float) -> void:
	var side_w := HW - DOOR_W * 0.5
	for side in [-1.0, 1.0]:
		var s: float = side
		_box(Vector3(s * (DOOR_W * 0.5 + side_w * 0.5), CEIL * 0.5, z), Vector3(side_w, CEIL + 0.1, 0.12), m_wall, true)
	_box(Vector3(0.0, (DOOR_H + CEIL) * 0.5 + 0.05, z), Vector3(DOOR_W, CEIL - DOOR_H + 0.1, 0.12), m_wall, true)
	# Door frame.
	var fz := z + face * 0.07
	for side in [-1.0, 1.0]:
		_box(Vector3(side * (DOOR_W * 0.5 + 0.04), DOOR_H * 0.5, fz), Vector3(0.08, DOOR_H, 0.05), m_frame)
	_box(Vector3(0.0, DOOR_H + 0.04, fz), Vector3(DOOR_W + 0.16, 0.08, 0.05), m_frame)
	_box(Vector3(0.0, 0.01, z + face * 0.1), Vector3(DOOR_W + 0.2, 0.02, 0.2), m_chrome)

func _door_leaf(x: float, z: float, solid: bool) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = Vector3(x, DOOR_H * 0.5, z)
	add_child(sb)
	if solid:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(DOOR_W * 0.5, DOOR_H, 0.08)
		cs.shape = sh
		sb.add_child(cs)
	var leaf_mat := _mat(Color(0.58, 0.6, 0.6), 0.4, 0.5)
	_box(Vector3.ZERO, Vector3(DOOR_W * 0.5 - 0.01, DOOR_H - 0.02, 0.05), leaf_mat, false, sb)
	var glass := _mat(Color(0.08, 0.12, 0.17), 0.08, 0.5)
	glass.emission_enabled = true
	glass.emission = Color(0.12, 0.2, 0.3)
	glass.emission_energy_multiplier = 0.3
	for f in [-1.0, 1.0]:
		var gl := MeshInstance3D.new()
		gl.mesh = Mesh3.commit(Mesh3.pillow(0.3, 0.78, 0.01, 6, 0.0), null)
		gl.material_override = glass
		gl.position = Vector3(0.0, 0.32, f * 0.03)
		gl.rotation.x = PI * 0.5
		sb.add_child(gl)
		_box(Vector3(0.0, 0.32, f * 0.028), Vector3(0.34, 0.82, 0.005), m_frame, false, sb)
	_box(Vector3(-signf(x) * 0.25, -0.1, 0.04), Vector3(0.03, 0.3, 0.03), m_chrome, false, sb)
	_box(Vector3(-signf(x) * 0.25, -0.1, -0.04), Vector3(0.03, 0.3, 0.03), m_chrome, false, sb)
	return sb

func _build_front_end() -> void:
	_bulkhead(FRONT, 1.0)
	for side in [-1.0, 1.0]:
		_door_panels.append(_door_leaf(side * DOOR_W * 0.25, FRONT, true))
	# Lit green EXIT sign and the dark destination display above the door.
	var sign_box := _box(Vector3(0.0, DOOR_H + 0.3, FRONT + 0.1), Vector3(0.82, 0.28, 0.07), _glow(Color(0.1, 0.8, 0.28), 2.2))
	sign_box.name = "ExitSign"
	exit_label = _label("EXIT", Vector3(0.0, DOOR_H + 0.3, FRONT + 0.14), 0.0, 0.0034, Color(0.95, 1.0, 0.95), 64)
	_box(Vector3(0.0, DOOR_H + 0.62, FRONT + 0.08), Vector3(0.8, 0.14, 0.04), m_metal_dark)
	_label("NEXT CAR", Vector3(0.0, DOOR_H + 0.62, FRONT + 0.105), 0.0, 0.0016, Color(1.0, 0.35, 0.2), 48)
	var light := OmniLight3D.new()
	light.light_color = Color(0.3, 1.0, 0.45)
	light.light_energy = 0.6
	light.omni_range = 2.2
	light.position = Vector3(0.0, DOOR_H + 0.3, FRONT + 0.5)
	add_child(light)
	# Posters either side of the door, an emergency box and an intercom on the right.
	_poster(Vector3(-1.45, 1.55, FRONT + 0.08), Color(0.85, 0.42, 0.28), Color(0.2, 0.45, 0.5), "LINE 9")
	_poster(Vector3(1.6, 1.55, FRONT + 0.08), Color(0.25, 0.4, 0.62), Color(0.9, 0.75, 0.3), "MIND THE GAP")
	_box(Vector3(0.92, 1.72, FRONT + 0.1), Vector3(0.16, 0.24, 0.08), _mat(Color(0.75, 0.12, 0.1), 0.5))
	_box(Vector3(0.92, 1.72, FRONT + 0.145), Vector3(0.1, 0.06, 0.01), _mat(Color(0.95, 0.95, 0.9), 0.6))
	_box(Vector3(0.92, 1.25, FRONT + 0.09), Vector3(0.12, 0.18, 0.05), m_plastic)
	_box(Vector3(0.92, 1.3, FRONT + 0.12), Vector3(0.03, 0.03, 0.01), _glow(Color(0.3, 1.0, 0.4), 3.0))
	_build_gangway()

## Framed poster on an end wall; face = +1 faces +z (front wall), -1 faces -z (rear wall).
func _poster(pos: Vector3, a: Color, b: Color, text: String, face: float = 1.0) -> void:
	_box(pos, Vector3(0.62, 0.46, 0.03), m_metal_dark)
	_box(pos + Vector3(0.0, 0.0, 0.016 * face), Vector3(0.56, 0.4, 0.005), _mat(Color(0.92, 0.9, 0.84), 0.8))
	_box(pos + Vector3(0.0, 0.07, 0.02 * face), Vector3(0.5, 0.18, 0.004), _mat(a, 0.8))
	_box(pos + Vector3(-0.12 * face, -0.1, 0.02 * face), Vector3(0.22, 0.1, 0.004), _mat(b, 0.8))
	_label(text, pos + Vector3(0.1 * face, -0.1, 0.024 * face), 0.0 if face > 0.0 else PI, 0.0011, Color(0.15, 0.15, 0.18), 48)

## The dark accordion gangway behind the EXIT doors, with the exit trigger in it.
func _build_gangway() -> void:
	var gz := FRONT - 1.6
	var dark := _mat(Color(0.12, 0.12, 0.13), 0.8)
	var bellows := _mat(Color(0.08, 0.08, 0.09), 0.9)
	_box(Vector3(0.0, -0.05, gz), Vector3(1.8, 0.1, 3.2), _mat(Color(0.2, 0.2, 0.21), 0.5, 0.4))
	_box(Vector3(0.0, 2.45, gz), Vector3(1.8, 0.1, 3.2), dark, true)
	_box(Vector3(0.0, 1.2, gz - 1.6), Vector3(1.8, 2.5, 0.1), dark, true)
	for side in [-1.0, 1.0]:
		_box(Vector3(side * 0.85, 1.2, gz), Vector3(0.1, 2.5, 3.2), dark, true)
		for k in 9:
			_box(Vector3(side * 0.79, 1.2, gz - 1.4 + k * 0.35), Vector3(0.04, 2.4, 0.1), bellows)
	var l := OmniLight3D.new()
	l.light_color = Color(0.7, 0.85, 1.0)
	l.light_energy = 0.5
	l.omni_range = 3.0
	l.position = Vector3(0.0, 2.1, gz)
	add_child(l)
	exit_trigger = Area3D.new()
	exit_trigger.name = "ExitTrigger"
	exit_trigger.position = Vector3(0.0, 1.0, FRONT - 0.9)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.3, 2.0, 0.9)
	cs.shape = sh
	exit_trigger.add_child(cs)
	add_child(exit_trigger)

func _build_rear_end() -> void:
	_bulkhead(REAR, -1.0)
	for side in [-1.0, 1.0]:
		_door_leaf(side * DOOR_W * 0.25, REAR, true)
	_box(Vector3(0.0, 1.2, REAR + 0.4), Vector3(1.6, 2.4, 0.1), _mat(Color(0.05, 0.05, 0.06), 0.9))
	_poster(Vector3(-1.45, 1.55, REAR - 0.08), Color(0.3, 0.55, 0.4), Color(0.85, 0.5, 0.3), "TIMETABLE", -1.0)

func _build_lights() -> void:
	var z := REAR - 2.4
	while z > FRONT + 1.5:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.95, 0.86)
		l.light_energy = 1.1
		l.omni_range = 5.6
		l.omni_attenuation = 1.2
		l.position = Vector3(0.0, 2.75, z)
		l.shadow_enabled = false
		add_child(l)
		z -= 4.2

## Slides the EXIT doors into their pockets (called when the car is revealed).
func open_exit_door() -> void:
	for sb in _door_panels:
		if not is_instance_valid(sb):
			continue
		for c in sb.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).set_deferred("disabled", true)
		var dir := signf(sb.position.x)
		create_tween().tween_property(sb, "position:x", sb.position.x + dir * (DOOR_W * 0.5 - 0.02), 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
