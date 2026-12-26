extends RefCounted
## Reactor Car (reactor_car_1) hall dressing, built once by reactor_car_1.gd. Everything here is decor with NO collision,
## hugging the walls, ceiling and the space under the deck, so the walkable arena and the centre combat floor are unchanged.
##   build_floor() : the deck, cut open over the coolant channels (the collision slab stays one solid piece).
##   build()       : ribbed bulkhead arches, wall bays (control consoles, pipe manifolds, louvered exhausts, heat
##                   exchangers), cable trays, pipe runs, ceiling ducts, gantry trusses + trolley, lamp housings, warning
##                   beacons, sunken coolant channels under bar grates, end-wall bulkheads and the twin-chamber reactor
##                   core housing that flanks the EXIT gate (containment rings, magnetic coils, energy shields, conduits).
## Geometry is merged into one mesh per material (Batch). build() returns the materials / nodes the car drives during
## the Overload: "heat_mats" (emission flicker), "shader_mats" (set "heat" 0..1), "tween_mats" (albedo cold -> hot),
## "beacon_mat" and "beacons" ({pivot, light}).

const TechnoSurfaces := preload("res://scripts/techno_surfaces.gd")

const HW := 6.5 # inner wall face (same as CORRIDOR_HALF_WIDTH in the car)
const Z_MIN := -27.7
const Z_MAX := 17.6
const H := 7.0
const BAY := 4.6 # arch spacing
const ARCH_Z0 := -26.8
const ARCH_COUNT := 10
const CHAN_X := 3.4 # side coolant channel centre (the floor vents sit on it)
const CHAN_W := 1.2
const CHAN_Z0 := -26.2
const CHAN_Z1 := 14.6
const CROSS_Z := [-6.0, 6.0] # cross channels under the two centre-line vents
const CORE_X := 4.7
const CORE_Z := -25.9
const DUCT_Z0 := -23.4 # ceiling ducts start here, clear of the core chambers

class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var i := PackedInt32Array()

## Merges transformed primitives into one surface per material.
class Batch:
	var surfs: Dictionary = {}
	var prims: Dictionary = {}
	## Optional frame every primitive is placed in (identity = the parent's own space).
	var base := Transform3D.IDENTITY

	func _prim(key: String) -> Surf:
		if prims.has(key):
			return prims[key]
		var mesh: PrimitiveMesh
		if key == "box":
			mesh = BoxMesh.new()
		elif key == "quad":
			mesh = QuadMesh.new()
		elif key == "sph": # unit-diameter sphere, scaled per use
			var sm := SphereMesh.new()
			sm.radius = 0.5
			sm.height = 1.0
			sm.radial_segments = 18
			sm.rings = 9
			mesh = sm
		elif key == "cyl" or key == "cyl8":
			var cm := CylinderMesh.new()
			cm.top_radius = 0.5
			cm.bottom_radius = 0.5
			cm.height = 1.0
			cm.radial_segments = 8 if key == "cyl8" else 14
			cm.rings = 1
			mesh = cm
		else: # "torus:<minor/major>"
			var k := float(key.get_slice(":", 1))
			var tm := TorusMesh.new()
			tm.inner_radius = 1.0 - k
			tm.outer_radius = 1.0 + k
			tm.rings = 28
			tm.ring_segments = 8
			mesh = tm
		var arr := mesh.get_mesh_arrays()
		var s := Surf.new()
		s.v = arr[Mesh.ARRAY_VERTEX]
		s.n = arr[Mesh.ARRAY_NORMAL]
		s.uv = arr[Mesh.ARRAY_TEX_UV]
		s.i = arr[Mesh.ARRAY_INDEX]
		prims[key] = s
		return s

	func add(mat: Material, key: String, xf: Transform3D) -> void:
		if not surfs.has(mat):
			surfs[mat] = Surf.new()
		var d: Surf = surfs[mat]
		var p := _prim(key)
		var first := d.v.size()
		var x := base * xf
		var nb := x.basis.inverse().transposed()
		for k in range(p.v.size()):
			d.v.append(x * p.v[k])
			d.n.append((nb * p.n[k]).normalized())
			d.uv.append(p.uv[k])
		for idx in p.i:
			d.i.append(first + idx)

	## Ellipsoid: centre and full size along each axis.
	func s(mat: Material, pos: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
		add(mat, "sph", Transform3D(Basis.from_euler(rot) * Basis.from_scale(size), pos))

	## Box: centre, size, optional euler rotation.
	func b(mat: Material, pos: Vector3, size: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
		add(mat, "box", Transform3D(Basis.from_euler(rot) * Basis.from_scale(size), pos))

	## Cylinder along Y (rotate with rot: (PI/2,0,0) = along Z, (0,0,PI/2) = along X).
	func c(mat: Material, pos: Vector3, radius: float, height: float, rot: Vector3 = Vector3.ZERO, key: String = "cyl") -> void:
		add(mat, key, Transform3D(Basis.from_euler(rot) * Basis.from_scale(Vector3(radius * 2.0, height, radius * 2.0)), pos))

	## Torus lying flat (axis Y) unless rotated.
	func t(mat: Material, pos: Vector3, major: float, minor: float, rot: Vector3 = Vector3.ZERO) -> void:
		var key := "torus:%.3f" % (minor / major)
		add(mat, key, Transform3D(Basis.from_euler(rot) * Basis.from_scale(Vector3.ONE * major), pos))

	## Quad facing +Z unless rotated (UV 0..1).
	func q(mat: Material, pos: Vector3, size: Vector2, rot: Vector3 = Vector3.ZERO) -> void:
		add(mat, "quad", Transform3D(Basis.from_euler(rot) * Basis.from_scale(Vector3(size.x, size.y, 1.0)), pos))

	func commit(parent: Node, node_name: String) -> void:
		var idx := 0
		for mat in surfs:
			var d: Surf = surfs[mat]
			if d.v.is_empty():
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = d.v
			arrays[Mesh.ARRAY_NORMAL] = d.n
			arrays[Mesh.ARRAY_TEX_UV] = d.uv
			arrays[Mesh.ARRAY_INDEX] = d.i
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var mi := MeshInstance3D.new()
			mi.name = "%s_%d" % [node_name, idx]
			mi.mesh = am
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)
			idx += 1

const FLAT := Vector3(-PI * 0.5, 0.0, 0.0) # quad lying on the floor, facing up
const ALONG_Z := Vector3(PI * 0.5, 0.0, 0.0)
const ALONG_X := Vector3(0.0, 0.0, PI * 0.5)

## x of something whose centre sits `depth` metres off the wall face on side s (+1 / -1).
static func _wx(s: float, depth: float) -> float:
	return s * (HW - depth)

## Quad rotation so it faces into the room from side s.
static func _face(s: float) -> Vector3:
	return Vector3(0.0, -s * PI * 0.5, 0.0)

static func _arch_z(k: int) -> float:
	return ARCH_Z0 + BAY * float(k)

# ---------------------------------------------------------------- deck with channel cut-outs

## Replaces the single ground plane: the same deck material, left open over the coolant channels.
static func build_floor(parent: Node, floor_mat: Material) -> void:
	var b := Batch.new()
	var x0 := CHAN_X - CHAN_W * 0.5
	var x1 := CHAN_X + CHAN_W * 0.5
	var xs := [-32.0, -x1, -x0, x0, x1, 32.0]
	var zs := [-32.0, CHAN_Z0, CROSS_Z[0] - CHAN_W * 0.5, CROSS_Z[0] + CHAN_W * 0.5, CROSS_Z[1] - CHAN_W * 0.5, CROSS_Z[1] + CHAN_W * 0.5, CHAN_Z1, 32.0]
	for xi in range(xs.size() - 1):
		for zi in range(zs.size() - 1):
			var side_col := xi == 1 or xi == 3
			var mid_col := xi == 2
			var in_len := zi >= 1 and zi <= 5
			var cross_band := zi == 2 or zi == 4
			if (side_col and in_len) or (mid_col and cross_band):
				continue # open: a channel runs under here
			var ax: float = xs[xi]
			var bx: float = xs[xi + 1]
			var az: float = zs[zi]
			var bz: float = zs[zi + 1]
			b.q(floor_mat, Vector3((ax + bx) * 0.5, 0.0, (az + bz) * 0.5), Vector2(bx - ax, bz - az), FLAT)
	b.commit(parent, "ReactorDeck")

# ---------------------------------------------------------------- everything else

static func build(car: Node3D, root: Node3D, trim_a: StandardMaterial3D, trim_b: StandardMaterial3D, core_mat: StandardMaterial3D) -> Dictionary:
	var b := Batch.new()
	var M := {}
	M["dark"] = TechnoSurfaces.reactor_plate(Color(0.075, 0.085, 0.11), Color(0.36, 0.39, 0.44), 0.9, 0.5, 0.8)
	M["mid"] = TechnoSurfaces.reactor_plate(Color(0.17, 0.19, 0.23), Color(0.5, 0.53, 0.57), 1.15, 0.42, 0.85)
	M["light"] = TechnoSurfaces.reactor_plate(Color(0.34, 0.36, 0.39), Color(0.7, 0.72, 0.74), 0.6, 0.32, 0.9)
	M["red"] = TechnoSurfaces.reactor_plate(Color(0.4, 0.06, 0.05), Color(0.5, 0.42, 0.4), 0.8, 0.45, 0.6)
	M["pipe"] = TechnoSurfaces.reactor_metal(Color(0.28, 0.3, 0.33), 0.3, 0.9)
	M["copper"] = TechnoSurfaces.reactor_metal(Color(0.72, 0.38, 0.18), 0.32, 1.0)
	M["rubber"] = TechnoSurfaces.reactor_metal(Color(0.03, 0.03, 0.035), 0.85, 0.0)
	M["cable_y"] = TechnoSurfaces.reactor_metal(Color(0.62, 0.48, 0.06), 0.6, 0.0)
	M["cable_r"] = TechnoSurfaces.reactor_metal(Color(0.5, 0.06, 0.05), 0.6, 0.0)
	M["hazard"] = TechnoSurfaces.reactor_hazard()
	M["grate"] = TechnoSurfaces.reactor_grate()
	M["coolant"] = TechnoSurfaces.reactor_coolant()
	M["shield"] = TechnoSurfaces.reactor_shield()
	M["decal"] = TechnoSurfaces.reactor_decal()
	M["screens"] = [TechnoSurfaces.reactor_screen(1.0), TechnoSurfaces.reactor_screen(4.6), TechnoSurfaces.reactor_screen(7.3)]
	M["gauges"] = [TechnoSurfaces.reactor_gauge(0.3), TechnoSurfaces.reactor_gauge(2.1)]
	M["trim_a"] = trim_a
	M["trim_b"] = trim_b
	M["core"] = core_mat
	M["lamp"] = TechnoSurfaces.reactor_glow(Color(1.1, 1.9, 2.3))
	M["coil"] = TechnoSurfaces.reactor_glow(Color(0.2, 1.0, 1.5))
	M["btn_a"] = TechnoSurfaces.reactor_glow(Color(0.2, 1.5, 1.8))
	M["btn_b"] = TechnoSurfaces.reactor_glow(Color(1.6, 0.85, 0.15))
	M["beacon"] = TechnoSurfaces.reactor_glow(Color(0.28, 0.1, 0.02))
	var heat: Array = []
	for i in range(6): # slow-glowing heat cores behind louvers and radiator fins (cold and dark until the Overload)
		var hm := StandardMaterial3D.new()
		hm.albedo_color = Color(0.09, 0.08, 0.09)
		hm.roughness = 0.5
		hm.metallic = 0.7
		hm.emission_enabled = true
		hm.emission = Color(2.6, 0.55, 0.08)
		hm.emission_energy_multiplier = 0.0
		heat.append(hm)
	M["heat"] = heat

	var beacons: Array = []
	_arches(b, M)
	_wall_runs(b, M)
	for s in [-1.0, 1.0]:
		for k in range(1, ARCH_COUNT - 1):
			var zc := _arch_z(k) + BAY * 0.5
			var kind := (k + (2 if s > 0.0 else 0)) % 4
			_bay_frame(b, M, s, zc)
			match kind:
				0: _bay_console(b, M, s, zc, k)
				1: _bay_manifold(b, M, s, zc, k)
				2: _bay_exhaust(b, M, s, zc, k, car, root)
				_: _bay_exchanger(b, M, s, zc, k)
		for k in [1, 3, 5, 7]:
			beacons.append(_beacon(b, M, root, s, _arch_z(k), k % 4 == 1))
	_gantry(b, M)
	_channels(b, M)
	_end_walls(b, M)
	for s in [-1.0, 1.0]:
		_core_column(b, M, s * CORE_X, CORE_Z)
	_core_conduits(b, M)
	b.commit(root, "ReactorDetail")
	for s in [-1.0, 1.0]: # warm spill from each core chamber onto the gate
		var cl := OmniLight3D.new()
		cl.light_color = Color(1.0, 0.32, 0.25)
		cl.light_energy = 1.3
		cl.omni_range = 7.5
		cl.position = Vector3(s * (CORE_X - 1.0), 3.0, CORE_Z + 1.2)
		root.add_child(cl)
	var shader_mats: Array = [M["coolant"], M["shield"]]
	shader_mats.append_array(M["screens"])
	shader_mats.append_array(M["gauges"])
	return {
		"heat_mats": heat,
		"shader_mats": shader_mats,
		"tween_mats": [M["lamp"], M["coil"], M["btn_a"]],
		"beacon_mat": M["beacon"],
		"beacons": beacons,
		"hazard_mat": M["hazard"],
		"frame_mat": M["mid"],
		"slat_mat": M["light"],
	}

# ---- ribbed bulkhead arches: plinth, layered rib + flanges, bolted stiffeners, haunch braces, ceiling beam

static func _arches(b: Batch, M: Dictionary) -> void:
	for k in range(ARCH_COUNT):
		var z := _arch_z(k)
		for s in [-1.0, 1.0]:
			b.b(M["mid"], Vector3(_wx(s, 0.2), 0.25, z), Vector3(0.4, 0.5, 0.9))
			b.b(M["hazard"], Vector3(_wx(s, 0.205), 0.53, z), Vector3(0.42, 0.06, 0.92))
			b.b(M["dark"], Vector3(_wx(s, 0.15), 3.53, z), Vector3(0.3, 5.94, 0.5))
			for e in [-1.0, 1.0]:
				b.b(M["light"], Vector3(_wx(s, 0.17), 3.53, z + e * 0.29), Vector3(0.34, 5.94, 0.08))
			b.b(M["mid"], Vector3(_wx(s, 0.31), 3.53, z), Vector3(0.04, 5.94, 0.3))
			var y := 1.0
			while y < 6.1:
				b.b(M["light"], Vector3(_wx(s, 0.335), y, z), Vector3(0.05, 0.06, 0.44))
				for e in [-1.0, 1.0]:
					b.c(M["light"], Vector3(_wx(s, 0.36), y + 0.13, z + e * 0.17), 0.026, 0.05, ALONG_X, "cyl8")
				y += 0.75
			# haunch brace up to the ceiling beam + gusset plates
			b.b(M["dark"], Vector3(_wx(s, 0.78), 5.9, z), Vector3(0.2, 2.05, 0.3), Vector3(0.0, 0.0, s * 0.68))
			for e in [-1.0, 1.0]:
				b.b(M["mid"], Vector3(_wx(s, 0.5), 6.2, z + e * 0.17), Vector3(1.0, 0.8, 0.03))
			b.b(M["light"], Vector3(_wx(s, 1.45), 6.4, z), Vector3(0.3, 0.1, 0.5))
		# ceiling beam: web, flanges, lightening plates, under-lit strip
		b.b(M["dark"], Vector3(0.0, 6.72, z), Vector3(HW * 2.0, 0.5, 0.42))
		b.b(M["light"], Vector3(0.0, 6.46, z), Vector3(HW * 2.0 - 0.8, 0.05, 0.6))
		var x := -5.0
		while x <= 5.01:
			for e in [-1.0, 1.0]:
				b.b(M["mid"], Vector3(x, 6.72, z + e * 0.215), Vector3(0.62, 0.26, 0.02))
			x += 1.0
		b.b(M["trim_a"], Vector3(0.0, 6.425, z), Vector3(HW * 2.0 - 3.4, 0.025, 0.07))

# ---- continuous runs down both walls: light-strip channels, hazard band, cable tray, pipe runs, ceiling duct

static func _wall_runs(b: Batch, M: Dictionary) -> void:
	var length := Z_MAX - Z_MIN
	var zc := (Z_MAX + Z_MIN) * 0.5
	for s in [-1.0, 1.0]:
		# the two light strips now sit in steel channels with clamp brackets
		b.b(M["mid"], Vector3(_wx(s, 0.035), 0.165, zc), Vector3(0.07, 0.33, length))
		b.b(M["mid"], Vector3(_wx(s, 0.035), 0.545, zc), Vector3(0.07, 0.15, length))
		b.b(M["hazard"], Vector3(_wx(s, 0.078), 0.545, zc), Vector3(0.012, 0.11, length))
		b.b(M["mid"], Vector3(_wx(s, 0.04), 4.47, zc), Vector3(0.08, 0.1, length))
		b.b(M["mid"], Vector3(_wx(s, 0.04), 4.73, zc), Vector3(0.08, 0.1, length))
		# cable tray with five cable runs
		b.b(M["mid"], Vector3(_wx(s, 0.2), 4.92, zc), Vector3(0.36, 0.03, length))
		b.b(M["mid"], Vector3(_wx(s, 0.375), 4.98, zc), Vector3(0.02, 0.12, length))
		var cables := [["rubber", 0.08, 0.04], ["rubber", 0.145, 0.03], ["cable_y", 0.2, 0.028], ["cable_r", 0.25, 0.024], ["rubber", 0.31, 0.036]]
		for cab in cables:
			b.c(M[cab[0]], Vector3(_wx(s, cab[1]), 4.935 + float(cab[2]), zc), cab[2], length, ALONG_Z, "cyl8")
		# pipe runs
		b.c(M["pipe"], Vector3(_wx(s, 0.17), 5.5, zc), 0.11, length, ALONG_Z)
		b.c(M["red"], Vector3(_wx(s, 0.37), 5.42, zc), 0.065, length, ALONG_Z)
		# ceiling duct (stops short of the reactor core chambers)
		b.c(M["mid"], Vector3(s * 4.3, 6.08, (Z_MAX + DUCT_Z0) * 0.5), 0.3, Z_MAX - DUCT_Z0, ALONG_Z)
		b.c(M["light"], Vector3(s * 4.3, 6.08, DUCT_Z0), 0.36, 0.14, ALONG_Z)
		var z := Z_MIN + 1.15
		var n := 0
		while z < Z_MAX - 0.5:
			b.b(M["light"], Vector3(_wx(s, 0.05), 0.42, z), Vector3(0.1, 0.16, 0.06)) # strip clamp
			b.b(M["light"], Vector3(_wx(s, 0.05), 4.6, z), Vector3(0.1, 0.38, 0.05))
			b.b(M["light"], Vector3(_wx(s, 0.2), 4.88, z), Vector3(0.4, 0.05, 0.06)) # tray hanger
			b.b(M["light"], Vector3(_wx(s, 0.12), 5.5, z), Vector3(0.24, 0.3, 0.05)) # pipe clamp
			b.c(M["light"], Vector3(_wx(s, 0.17), 5.5, z + 0.3), 0.15, 0.07, ALONG_Z) # flange
			b.c(M["light"], Vector3(_wx(s, 0.37), 5.42, z + 0.6), 0.095, 0.05, ALONG_Z)
			if z > DUCT_Z0 + 0.5:
				b.c(M["light"], Vector3(s * 4.3, 6.08, z), 0.34, 0.08, ALONG_Z) # duct ring
				if n % 2 == 0:
					b.b(M["dark"], Vector3(s * 4.3, 6.62, z), Vector3(0.06, 0.5, 0.06)) # duct hanger rod
			z += 2.3
			n += 1

# ---- wall bays (between arches)

## Raised frame round a dark back plate, so each bay reads as recessed into the bulkhead; warning decal in the corner.
static func _bay_frame(b: Batch, M: Dictionary, s: float, zc: float) -> void:
	b.b(M["dark"], Vector3(_wx(s, 0.02), 2.53, zc), Vector3(0.04, 3.34, 3.5))
	b.b(M["mid"], Vector3(_wx(s, 0.11), 4.27, zc), Vector3(0.22, 0.14, 3.74))
	b.b(M["mid"], Vector3(_wx(s, 0.13), 0.8, zc), Vector3(0.26, 0.12, 3.74))
	b.b(M["hazard"], Vector3(_wx(s, 0.266), 0.8, zc), Vector3(0.012, 0.1, 3.7))
	for e in [-1.0, 1.0]:
		b.b(M["mid"], Vector3(_wx(s, 0.11), 2.53, zc + e * 1.81), Vector3(0.22, 3.34, 0.12))
		for yy in [1.0, 4.1]:
			b.c(M["light"], Vector3(_wx(s, 0.225), yy, zc + e * 1.81), 0.03, 0.03, ALONG_X, "cyl8")
	b.q(M["decal"], Vector3(_wx(s, 0.045), 3.82, zc + 1.42), Vector2(0.4, 0.4), _face(s))

static func _gauge(b: Batch, M: Dictionary, s: float, depth: float, y: float, z: float, r: float, idx: int) -> void:
	b.c(M["light"], Vector3(_wx(s, depth), y, z), r, 0.07, ALONG_X)
	b.t(M["pipe"], Vector3(_wx(s, depth + 0.035), y, z), r, 0.014, ALONG_X)
	var gs: Array = M["gauges"]
	b.q(gs[idx % gs.size()], Vector3(_wx(s, depth + 0.04), y, z), Vector2(r * 1.8, r * 1.8), _face(s))

## Control console: sloped desk with button rows, three read-out screens, a status strip and a gauge row.
static func _bay_console(b: Batch, M: Dictionary, s: float, zc: float, k: int) -> void:
	b.b(M["mid"], Vector3(_wx(s, 0.2), 1.02, zc), Vector3(0.36, 0.34, 2.7))
	b.b(M["dark"], Vector3(_wx(s, 0.22), 1.25, zc), Vector3(0.44, 0.05, 2.7), Vector3(0.0, 0.0, s * 0.3))
	b.b(M["light"], Vector3(_wx(s, 0.43), 1.19, zc), Vector3(0.03, 0.05, 2.74)) # desk lip
	var btn := [M["btn_a"], M["btn_b"], M["light"], M["red"]]
	for r in range(3):
		var d := 0.1 + 0.1 * float(r)
		for c in range(16):
			var z := zc - 1.2 + 0.16 * float(c)
			var pick: int = (c * 7 + r * 3 + k) % 4
			b.b(btn[pick], Vector3(_wx(s, d), 1.285 + (0.22 - d) * 0.31, z), Vector3(0.05, 0.02, 0.07), Vector3(0.0, 0.0, s * 0.3))
	var scr: Array = M["screens"]
	for j in range(3):
		var z := zc + (float(j) - 1.0) * 0.9
		b.b(M["mid"], Vector3(_wx(s, 0.06), 2.05, z), Vector3(0.08, 0.62, 0.84))
		b.q(scr[(j + k) % 3], Vector3(_wx(s, 0.103), 2.05, z), Vector2(0.74, 0.52), _face(s))
	b.b(M["mid"], Vector3(_wx(s, 0.05), 2.78, zc), Vector3(0.06, 0.4, 2.64))
	b.q(scr[(k + 1) % 3], Vector3(_wx(s, 0.083), 2.78, zc), Vector2(2.5, 0.3), _face(s))
	for j in range(5):
		_gauge(b, M, s, 0.06, 3.42, zc - 1.1 + 0.55 * float(j), 0.17, j + k)
	# breaker lever + conduit up to the cable tray
	b.b(M["light"], Vector3(_wx(s, 0.07), 1.75, zc - 1.5), Vector3(0.1, 0.5, 0.26))
	b.b(M["red"], Vector3(_wx(s, 0.17), 1.86, zc - 1.5), Vector3(0.16, 0.05, 0.05), Vector3(0.0, 0.0, s * -0.5))
	b.c(M["pipe"], Vector3(_wx(s, 0.07), 3.45, zc - 1.5), 0.035, 2.9)

## Bolted pipe manifold: five risers with flanges and clamp bands, a header pipe, valve wheels and stem gauges.
static func _bay_manifold(b: Batch, M: Dictionary, s: float, zc: float, k: int) -> void:
	var radii := [0.12, 0.08, 0.14, 0.08, 0.11]
	var mats := [M["pipe"], M["red"], M["copper"], M["pipe"], M["red"]]
	for j in range(5):
		var z := zc + (float(j) - 2.0) * 0.66
		var r: float = radii[j]
		b.c(mats[j], Vector3(_wx(s, 0.22), 2.53, z), r, 3.34)
		for fy in [1.45, 3.35]:
			b.c(M["light"], Vector3(_wx(s, 0.22), fy, z), r + 0.055, 0.07)
			for a in range(4):
				var ang := PI * 0.25 + PI * 0.5 * float(a)
				b.c(M["dark"], Vector3(_wx(s, 0.22) + cos(ang) * (r + 0.03), fy, z + sin(ang) * (r + 0.03)), 0.018, 0.1, Vector3.ZERO, "cyl8")
		for cy in [1.05, 2.55, 3.75]:
			b.b(M["light"], Vector3(_wx(s, 0.12), cy, z), Vector3(0.24, 0.05, r * 2.0 + 0.1))
		if j == 1 or j == 3: # valve wheel
			b.c(M["light"], Vector3(_wx(s, 0.36), 2.2, z), 0.025, 0.18, ALONG_X, "cyl8")
			b.t(M["red"], Vector3(_wx(s, 0.44), 2.2, z), 0.2, 0.024, ALONG_X)
			b.b(M["red"], Vector3(_wx(s, 0.44), 2.2, z), Vector3(0.02, 0.38, 0.03))
			b.b(M["red"], Vector3(_wx(s, 0.44), 2.2, z), Vector3(0.02, 0.03, 0.38))
		else: # stem gauge
			b.c(M["light"], Vector3(_wx(s, 0.3), 2.95, z), 0.02, 0.16, ALONG_X, "cyl8")
			_gauge(b, M, s, 0.38, 2.95, z, 0.14, j + k)
	b.c(M["pipe"], Vector3(_wx(s, 0.4), 3.95, zc), 0.13, 3.1, ALONG_Z)
	for e in [-1.0, 1.0]:
		b.c(M["light"], Vector3(_wx(s, 0.4), 3.95, zc + e * 1.52), 0.17, 0.08, ALONG_Z)
		b.b(M["light"], Vector3(_wx(s, 0.2), 3.95, zc + e * 1.0), Vector3(0.4, 0.06, 0.08))

## Louvered exhaust vent: deep housing, angled slats over a heat core, bolted rim, hazard sill and a steam plume.
static func _bay_exhaust(b: Batch, M: Dictionary, s: float, zc: float, k: int, car: Node3D, root: Node3D) -> void:
	var heat: Array = M["heat"]
	b.b(M["mid"], Vector3(_wx(s, 0.16), 2.5, zc), Vector3(0.32, 2.3, 2.9))
	b.b(heat[k % heat.size()], Vector3(_wx(s, 0.326), 2.5, zc), Vector3(0.02, 1.92, 2.52))
	var y := 1.66
	while y < 3.4:
		b.b(M["light"], Vector3(_wx(s, 0.39), y, zc), Vector3(0.17, 0.028, 2.52), Vector3(0.0, 0.0, s * 0.62))
		y += 0.215
	b.b(M["dark"], Vector3(_wx(s, 0.4), 3.53, zc), Vector3(0.16, 0.12, 2.9))
	b.b(M["dark"], Vector3(_wx(s, 0.4), 1.47, zc), Vector3(0.16, 0.12, 2.9))
	for e in [-1.0, 1.0]:
		b.b(M["dark"], Vector3(_wx(s, 0.4), 2.5, zc + e * 1.39), Vector3(0.16, 2.18, 0.12))
		for yy in [1.47, 2.5, 3.53]:
			b.c(M["light"], Vector3(_wx(s, 0.485), yy, zc + e * 1.39), 0.03, 0.03, ALONG_X, "cyl8")
	b.b(M["hazard"], Vector3(_wx(s, 0.325), 1.27, zc), Vector3(0.012, 0.16, 2.9))
	# fan motor box + conduit
	b.b(M["light"], Vector3(_wx(s, 0.14), 3.9, zc + 1.2), Vector3(0.28, 0.36, 0.5))
	b.c(M["pipe"], Vector3(_wx(s, 0.1), 4.45, zc + 1.2), 0.04, 0.8, Vector3.ZERO, "cyl8")
	if car != null and car.has_method("_make_steam"):
		car.call("_make_steam", root, Vector3(_wx(s, 0.55), 3.45, zc), 5, 2.8, 0.45, 24.0, 0.9, Color(0.78, 0.86, 0.95, 0.1))

## Heat exchanger: finned radiator over a heat core, copper manifolds, guard rails and a gauge.
static func _bay_exchanger(b: Batch, M: Dictionary, s: float, zc: float, k: int) -> void:
	var heat: Array = M["heat"]
	b.b(heat[(k + 3) % heat.size()], Vector3(_wx(s, 0.09), 2.4, zc), Vector3(0.1, 2.1, 2.76))
	var z := zc - 1.35
	while z <= zc + 1.351:
		b.b(M["dark"], Vector3(_wx(s, 0.24), 2.4, z), Vector3(0.3, 2.3, 0.024))
		z += 0.1
	for yy in [1.12, 3.68]:
		b.c(M["copper"], Vector3(_wx(s, 0.24), yy, zc), 0.13, 3.0, ALONG_Z)
		for e in [-1.0, 1.0]:
			b.c(M["light"], Vector3(_wx(s, 0.24), yy, zc + e * 1.5), 0.17, 0.07, ALONG_Z)
	for yy in [1.75, 2.4, 3.05]:
		b.b(M["light"], Vector3(_wx(s, 0.405), yy, zc), Vector3(0.03, 0.05, 3.0))
	for e in [-1.0, 1.0]:
		b.b(M["light"], Vector3(_wx(s, 0.3), 2.4, zc + e * 1.5), Vector3(0.24, 2.6, 0.05))
	_gauge(b, M, s, 0.06, 3.98, zc - 1.2, 0.15, k)
	b.b(M["hazard"], Vector3(_wx(s, 0.05), 3.98, zc + 0.2), Vector3(0.012, 0.16, 1.6))

## Caged warning beacon on an arch rib. The rotating reflector is a real node so the car can spin it in the Overload.
static func _beacon(b: Batch, M: Dictionary, root: Node3D, s: float, z: float, with_light: bool) -> Dictionary:
	var at := Vector3(_wx(s, 0.52), 3.95, z)
	b.b(M["mid"], Vector3(_wx(s, 0.42), 3.86, z), Vector3(0.26, 0.05, 0.22))
	b.b(M["mid"], Vector3(_wx(s, 0.36), 3.72, z), Vector3(0.05, 0.3, 0.05), Vector3(0.0, 0.0, s * 0.5))
	b.c(M["light"], at + Vector3(0.0, -0.05, 0.0), 0.1, 0.07)
	b.c(M["beacon"], at + Vector3(0.0, 0.07, 0.0), 0.075, 0.17)
	b.c(M["light"], at + Vector3(0.0, 0.17, 0.0), 0.085, 0.025)
	for yy in [0.03, 0.11]:
		b.t(M["pipe"], at + Vector3(0.0, yy, 0.0), 0.088, 0.007)
	for a in range(4):
		var ang := PI * 0.5 * float(a)
		b.c(M["pipe"], at + Vector3(cos(ang) * 0.088, 0.07, sin(ang) * 0.088), 0.006, 0.18, Vector3.ZERO, "cyl8")
	var pivot := Node3D.new()
	pivot.position = at + Vector3(0.0, 0.07, 0.0)
	root.add_child(pivot)
	var refl := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.012, 0.14, 0.12)
	refl.mesh = bm
	refl.material_override = M["pipe"]
	refl.position = Vector3(0.03, 0.0, 0.0)
	refl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(refl)
	var light: OmniLight3D = null
	if with_light:
		light = OmniLight3D.new()
		light.light_color = Color(1.0, 0.35, 0.05)
		light.light_energy = 0.0
		light.omni_range = 7.0
		light.position = at + Vector3(-s * 0.35, 0.07, 0.0)
		root.add_child(light)
	return {"pivot": pivot, "light": light}

# ---- overhead gantry: two lattice trusses, cross ties, a hoist trolley and the three lamp housings

static func _gantry(b: Batch, M: Dictionary) -> void:
	var length := Z_MAX - Z_MIN - 1.0
	var zc := (Z_MAX + Z_MIN) * 0.5
	for x in [-1.7, 1.7]:
		b.b(M["dark"], Vector3(x, 6.36, zc), Vector3(0.12, 0.1, length))
		b.b(M["dark"], Vector3(x, 5.76, zc), Vector3(0.12, 0.1, length))
		var z := Z_MIN + 0.8
		var flip := 1.0
		while z < Z_MAX - 1.4:
			b.b(M["mid"], Vector3(x, 6.06, z), Vector3(0.06, 0.5, 0.06))
			b.b(M["mid"], Vector3(x, 6.06, z + 0.575), Vector3(0.045, 1.25, 0.045), Vector3(flip * 1.161, 0.0, 0.0))
			b.b(M["light"], Vector3(x, 5.76, z), Vector3(0.18, 0.14, 0.12)) # node plate
			z += 1.15
			flip = -flip
	for k in range(ARCH_COUNT):
		b.b(M["dark"], Vector3(0.0, 5.76, _arch_z(k) + 0.6), Vector3(3.4, 0.08, 0.1))
	# hoist trolley parked off the lamp positions
	var tz := 3.4
	b.b(M["mid"], Vector3(0.0, 5.56, tz), Vector3(3.7, 0.26, 1.3))
	for e in [-1.0, 1.0]:
		b.b(M["hazard"], Vector3(0.0, 5.5, tz + e * 0.656), Vector3(3.7, 0.14, 0.012))
		for x in [-1.7, 1.7]:
			b.c(M["light"], Vector3(x, 5.68, tz + e * 0.45), 0.11, 0.1, ALONG_X)
	b.c(M["light"], Vector3(0.0, 5.3, tz), 0.24, 1.3, ALONG_X)
	b.b(M["dark"], Vector3(1.05, 5.32, tz), Vector3(0.6, 0.4, 0.6))
	b.c(M["copper"], Vector3(1.05, 5.32, tz + 0.36), 0.16, 0.14, ALONG_Z)
	b.c(M["rubber"], Vector3(0.0, 4.86, tz), 0.018, 0.6, Vector3.ZERO, "cyl8")
	b.b(M["red"], Vector3(0.0, 4.5, tz), Vector3(0.3, 0.26, 0.2))
	b.t(M["light"], Vector3(0.0, 4.3, tz), 0.09, 0.022, ALONG_Z)
	# lamp housings at the three hall lights
	for lz in [10.0, -2.0, -14.0]:
		b.b(M["dark"], Vector3(0.0, 5.82, lz), Vector3(3.5, 0.08, 0.34))
		b.c(M["dark"], Vector3(0.0, 5.66, lz), 0.52, 0.24)
		b.t(M["light"], Vector3(0.0, 5.54, lz), 0.5, 0.03)
		b.c(M["lamp"], Vector3(0.0, 5.53, lz), 0.42, 0.02)
		for a in range(6):
			var ang := PI / 3.0 * float(a)
			b.b(M["light"], Vector3(cos(ang) * 0.3, 5.5, lz + sin(ang) * 0.3), Vector3(0.6, 0.015, 0.015), Vector3(0.0, -ang, 0.0))

# ---- sunken coolant channels under bar grates

static func _channel(b: Batch, M: Dictionary, cx: float, cz: float, wide: float, long_len: float, along_x: bool) -> void:
	var sx := long_len if along_x else wide
	var sz := wide if along_x else long_len
	b.q(M["coolant"], Vector3(cx, -0.52, cz), Vector2(sx, sz), FLAT)
	b.q(M["grate"], Vector3(cx, 0.004, cz), Vector2(sx, sz), FLAT)
	for e in [-1.0, 1.0]:
		if along_x:
			b.b(M["dark"], Vector3(cx, -0.27, cz + e * (wide * 0.5 + 0.02)), Vector3(long_len, 0.54, 0.04))
			b.b(M["light"], Vector3(cx, 0.012, cz + e * wide * 0.5), Vector3(long_len, 0.03, 0.07))
			b.q(M["hazard"], Vector3(cx, 0.012, cz + e * (wide * 0.5 + 0.14)), Vector2(long_len, 0.16), FLAT)
			b.c(M["pipe"] if e > 0.0 else M["copper"], Vector3(cx, -0.26, cz + e * 0.33), 0.07, long_len, ALONG_X, "cyl8")
		else:
			b.b(M["dark"], Vector3(cx + e * (wide * 0.5 + 0.02), -0.27, cz), Vector3(0.04, 0.54, long_len))
			b.b(M["light"], Vector3(cx + e * wide * 0.5, 0.012, cz), Vector3(0.07, 0.03, long_len))
			b.q(M["hazard"], Vector3(cx + e * (wide * 0.5 + 0.14), 0.012, cz), Vector2(0.16, long_len), FLAT)
			b.c(M["pipe"] if e > 0.0 else M["copper"], Vector3(cx + e * 0.33, -0.26, cz), 0.07, long_len, ALONG_Z, "cyl8")
	if not along_x: # end caps
		for e in [-1.0, 1.0]:
			b.b(M["dark"], Vector3(cx, -0.27, cz + e * (long_len * 0.5 + 0.02)), Vector3(wide, 0.54, 0.04))
			b.b(M["light"], Vector3(cx, 0.012, cz + e * long_len * 0.5), Vector3(wide + 0.07, 0.03, 0.07))
	var d := -long_len * 0.5 + 0.575
	while d < long_len * 0.5:
		if along_x:
			b.b(M["mid"], Vector3(cx + d, -0.05, cz), Vector3(0.08, 0.07, wide))
			b.b(M["light"], Vector3(cx + d, 0.012, cz), Vector3(0.06, 0.03, wide))
		else:
			b.b(M["mid"], Vector3(cx, -0.05, cz + d), Vector3(wide, 0.07, 0.08))
			b.b(M["light"], Vector3(cx, 0.012, cz + d), Vector3(wide, 0.03, 0.06))
		d += 2.3

static func _channels(b: Batch, M: Dictionary) -> void:
	var length := CHAN_Z1 - CHAN_Z0
	var zc := (CHAN_Z1 + CHAN_Z0) * 0.5
	for s in [-1.0, 1.0]:
		_channel(b, M, s * CHAN_X, zc, CHAN_W, length, false)
	for cz in CROSS_Z:
		_channel(b, M, 0.0, cz, CHAN_W, (CHAN_X - CHAN_W * 0.5) * 2.0, true)

# ---- end walls: layered bulkhead bands, a sealed service hatch behind the gate, the entry door surround

static func _end_walls(b: Batch, M: Dictionary) -> void:
	for wall in [[Z_MIN, 1.0], [Z_MAX, -1.0]]:
		var wz: float = wall[0]
		var d: float = wall[1]
		for yy in [0.3, 1.5, 2.9, 4.3, 5.7]:
			b.b(M["mid"], Vector3(0.0, yy, wz + d * 0.08), Vector3(HW * 2.0, 0.2, 0.16))
			b.b(M["light"], Vector3(0.0, yy, wz + d * 0.17), Vector3(HW * 2.0, 0.06, 0.03))
		for x in [-5.2, -3.1, 3.1, 5.2]:
			b.b(M["dark"], Vector3(x, 3.5, wz + d * 0.1), Vector3(0.3, 7.0, 0.2))
		b.b(M["hazard"], Vector3(0.0, 0.08, wz + d * 0.19), Vector3(HW * 2.0, 0.16, 0.012))
	# sealed round service hatch on the back wall, seen through the EXIT gate
	var hz := Z_MIN + 0.14
	b.c(M["dark"], Vector3(0.0, 2.2, hz), 1.5, 0.12, ALONG_Z)
	b.t(M["light"], Vector3(0.0, 2.2, hz + 0.07), 1.5, 0.09, ALONG_Z)
	b.t(M["hazard"], Vector3(0.0, 2.2, hz + 0.08), 1.2, 0.05, ALONG_Z)
	b.c(M["mid"], Vector3(0.0, 2.2, hz + 0.1), 0.4, 0.16, ALONG_Z)
	for a in range(6):
		var ang := PI / 3.0 * float(a)
		b.b(M["light"], Vector3(cos(ang) * 0.8, 2.2 + sin(ang) * 0.8, hz + 0.09), Vector3(0.9, 0.1, 0.06), Vector3(0.0, 0.0, ang))
	for a in range(12):
		var ang := PI / 6.0 * float(a)
		b.c(M["light"], Vector3(cos(ang) * 1.36, 2.2 + sin(ang) * 1.36, hz + 0.1), 0.045, 0.06, ALONG_Z, "cyl8")
	# entry door surround at the front wall
	var fz := Z_MAX - 0.12
	b.b(M["dark"], Vector3(0.0, 1.95, fz), Vector3(3.2, 3.9, 0.14))
	b.b(M["mid"], Vector3(0.0, 1.95, fz - 0.08), Vector3(0.08, 3.9, 0.04))
	for e in [-1.0, 1.0]:
		b.b(M["mid"], Vector3(e * 1.75, 2.0, fz - 0.03), Vector3(0.3, 4.0, 0.3))
		b.b(M["hazard"], Vector3(e * 1.75, 2.0, fz - 0.185), Vector3(0.2, 3.6, 0.012))
	b.b(M["mid"], Vector3(0.0, 4.1, fz - 0.03), Vector3(3.8, 0.3, 0.3))
	b.q(M["decal"], Vector3(-0.8, 2.6, fz - 0.075), Vector2(0.5, 0.5), Vector3(0.0, PI, 0.0))
	b.q(M["decal"], Vector3(0.8, 2.6, fz - 0.075), Vector2(0.5, 0.5), Vector3(0.0, PI, 0.0))

# ---- reactor core housing: two containment chambers flanking the EXIT gate, tied together over it by conduits

static func _core_column(b: Batch, M: Dictionary, x: float, z: float) -> void:
	# base: octagonal plinth, hazard ring, bolted collar
	b.c(M["mid"], Vector3(x, 0.18, z), 1.15, 0.36, Vector3.ZERO, "cyl8")
	b.c(M["hazard"], Vector3(x, 0.4, z), 1.04, 0.1)
	b.c(M["dark"], Vector3(x, 0.68, z), 0.92, 0.5)
	b.c(M["dark"], Vector3(x, 6.6, z), 0.92, 0.8)
	b.c(M["light"], Vector3(x, 6.18, z), 1.0, 0.08)
	for a in range(12):
		var ang := PI / 6.0 * float(a)
		b.c(M["light"], Vector3(x + cos(ang) * 0.82, 0.95, z + sin(ang) * 0.82), 0.04, 0.07, Vector3.ZERO, "cyl8")
	# plasma column inside its energy shield
	b.c(M["core"], Vector3(x, 3.55, z), 0.3, 5.3)
	b.c(M["shield"], Vector3(x, 3.55, z), 0.6, 5.2)
	# containment rings with clamp blocks, magnetic coil stacks between them
	var ring_y := [1.25, 2.4, 3.55, 4.7, 5.85]
	for j in range(ring_y.size()):
		var ry: float = ring_y[j]
		b.t(M["light"], Vector3(x, ry, z), 0.8, 0.09)
		b.t(M["dark"], Vector3(x, ry, z), 0.92, 0.035)
		for a in range(4):
			var ang := PI * 0.25 + PI * 0.5 * float(a)
			b.b(M["mid"], Vector3(x + cos(ang) * 0.9, ry, z + sin(ang) * 0.9), Vector3(0.22, 0.26, 0.2), Vector3(0.0, -ang, 0.0))
		if j < ring_y.size() - 1:
			var cy := ry + 0.575
			for c in range(5):
				b.t(M["copper"], Vector3(x, cy - 0.2 + 0.1 * float(c), z), 0.72, 0.042)
			b.t(M["coil"], Vector3(x, cy, z), 0.66, 0.02)
	# struts and feed conduits
	for a in range(4):
		var ang := PI * 0.5 * float(a)
		b.b(M["dark"], Vector3(x + cos(ang) * 1.0, 3.55, z + sin(ang) * 1.0), Vector3(0.1, 5.3, 0.1), Vector3(0.0, -ang, 0.0))
	var s := signf(x)
	b.c(M["pipe"], Vector3(x + s * 0.2, 0.95, z + 1.3), 0.11, 1.3, ALONG_Z)
	b.c(M["light"], Vector3(x + s * 0.2, 0.95, z + 1.95), 0.15, 0.08, ALONG_Z)
	b.c(M["pipe"], Vector3(x + s * 0.2, 0.5, z + 1.95), 0.11, 1.0)
	b.c(M["red"], Vector3(x + s * 0.75, 1.6, z + 1.2), 0.07, 1.4, ALONG_Z, "cyl8")

static func _core_conduits(b: Batch, M: Dictionary) -> void:
	# header pipes over the gate (above the EXIT sign) joining the two chambers, with a junction box
	b.c(M["pipe"], Vector3(0.0, 6.05, CORE_Z + 0.2), 0.15, CORE_X * 2.0 - 1.4, ALONG_X)
	b.c(M["copper"], Vector3(0.0, 6.42, CORE_Z + 0.45), 0.09, CORE_X * 2.0 - 1.2, ALONG_X)
	b.c(M["red"], Vector3(0.0, 5.72, CORE_Z + 0.5), 0.06, CORE_X * 2.0 - 1.6, ALONG_X, "cyl8")
	var x := -3.0
	while x <= 3.01:
		b.c(M["light"], Vector3(x, 6.05, CORE_Z + 0.2), 0.2, 0.08, ALONG_X)
		b.b(M["mid"], Vector3(x + 0.5, 6.4, CORE_Z + 0.3), Vector3(0.08, 1.0, 0.5))
		x += 1.5
	b.b(M["mid"], Vector3(0.0, 6.1, CORE_Z + 0.5), Vector3(1.4, 0.7, 0.6))
	b.b(M["light"], Vector3(0.0, 6.1, CORE_Z + 0.81), Vector3(1.5, 0.8, 0.03))
	b.b(M["coil"], Vector3(0.0, 6.1, CORE_Z + 0.83), Vector3(1.1, 0.08, 0.02))
	b.b(M["hazard"], Vector3(0.0, 5.76, CORE_Z + 0.83), Vector3(1.4, 0.1, 0.012))
