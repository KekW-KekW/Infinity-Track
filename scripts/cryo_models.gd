extends RefCounted
## Hand-built meshes for the Cryo car: the angled cryo-stasis tank (pedestal, leaning pod, glass, cryo-fluid, broken shards), the
## Cryo-Tick (armoured spider-tick with a liquid-nitrogen canister on its back) and the Cryo-Drone (frosted hover drone with swept
## fins and an icy thruster), all made with the project's mesh kit and cached, so every copy shares one mesh.
## Surfaces carry their material name (surface_get_name), so an enemy can give each copy its own flashing materials (dress()).

const Kit := preload("res://scripts/lost_city_meshes.gd")
const Mats := preload("res://scripts/cryo_car_materials.gd")

## Tank: the pod leans back by LEAN radians about its pivot on top of the pedestal.
const LEAN := -0.2
const PIVOT := Vector3(0.0, 0.62, -0.1)
const GLASS_Y := 0.3        # glass starts this far up the pod
const GLASS_H := 2.2
const GLASS_R := 0.74

static var _cache: Dictionary = {}

## Placeholder materials by name: commit() fills surfaces with these, then each surface is named after its material.
static func _named(m: Kit, area: String, names: Array) -> ArrayMesh:
	var ph := {}
	for n: String in names:
		ph[n] = StandardMaterial3D.new()
	var mesh := m.commit(area, ph)
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i)
		for n: String in names:
			if ph[n] == mat:
				mesh.surface_set_name(i, n)
				mesh.surface_set_material(i, null)
	return mesh

## Gives `mi` a material per surface from `mats` (by surface name).
static func dress(mi: MeshInstance3D, mats: Dictionary) -> void:
	var mesh := mi.mesh as ArrayMesh
	for i in mesh.get_surface_count():
		var n := mesh.surface_get_name(i)
		if mats.has(n):
			mi.set_surface_override_material(i, mats[n])

static func _icicle(m: Kit, top: Vector3, l: float, r: float) -> void:
	m.use("ice")
	m.push(Transform3D(Basis(Vector3.RIGHT, PI).rotated(Vector3.UP, m.rf(0.0, TAU)), top))
	m.lathe(PackedVector2Array([Vector2(r * 1.15, -0.03), Vector2(r, l * 0.12), Vector2(r * 0.6, l * 0.45), Vector2(r * 0.25, l * 0.8), Vector2(0.0, l)]), 5)
	m.pop()

# ---------------------------------------------------------------- the cryo-stasis tank

static func tank() -> Dictionary:
	if _cache.has("tank"):
		return _cache["tank"]
	var m := Kit.new(911)
	var names := ["pod", "frame", "prop", "dark", "metal", "rubber", "ice", "screen", "screen_g", "amber"]
	# ---- pedestal (does not lean)
	m.area("base")
	m.push_abs(Transform3D(Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(-1, 0, 0)), Vector3.ZERO))
	m.use("pod", Color(0.5, 0.54, 0.58, 0.3))
	m.prism(PackedVector2Array([Vector2(-1.0, 0.0), Vector2(0.8, 0.0), Vector2(0.92, 0.16), Vector2(0.62, 0.66), Vector2(-1.0, 0.66)]), -0.98, 0.98, 0.03)
	m.pop()
	m.use("frame", Color(0.28, 0.3, 0.32))
	m.box_mm(Vector3(-1.02, -0.02, -1.04), Vector3(1.02, 0.09, 0.96), 0.02)
	# front vent slats on the sloped face, a readout screen, two hose connectors
	m.push(Transform3D(Basis(Vector3.RIGHT, -1.03), Vector3(0.0, 0.42, 0.78)))
	m.use("dark", Color(0.05, 0.055, 0.06))
	m.box_mm(Vector3(0.15, -0.2, -0.02), Vector3(0.82, 0.18, 0.01))
	m.use("frame", Color(0.38, 0.4, 0.43))
	for k in 5:
		m.box(Vector3(0.485, -0.16 + k * 0.08, 0.02), Vector3(0.62, 0.03, 0.05), 0.005)
	m.use("prop", Color(0.25, 0.27, 0.3))
	m.box_mm(Vector3(-0.78, -0.16, -0.02), Vector3(-0.2, 0.16, 0.04), 0.01)
	m.use("screen")
	m.box_mm(Vector3(-0.72, -0.11, 0.04), Vector3(-0.26, 0.11, 0.05))
	m.pop()
	m.use("metal", Color(0.45, 0.47, 0.5))
	for s: float in [-1.0, 1.0]:
		m.push(Transform3D(Basis(Vector3.FORWARD, s * PI * 0.5), Vector3(s * 0.98, 0.35, -0.2)))
		m.cyl(Vector3.ZERO, 0.1, 0.1, 10)
		m.pop()
		m.use("rubber", Color(0.06, 0.06, 0.065))
		m.tube(PackedVector3Array([Vector3(s * 1.07, 0.35, -0.2), Vector3(s * 1.25, 0.3, -0.15), Vector3(s * 1.3, 0.06, 0.1), Vector3(s * 1.25, 0.05, 0.6)]), 0.05, -1.0, 6, false)
		m.use("metal", Color(0.45, 0.47, 0.5))
	for k in 7:
		_icicle(m, Vector3(-0.6 + k * 0.2 + m.rf(-0.05, 0.05), 0.62, 0.66), m.rf(0.08, 0.22), 0.02)
	# ---- the pod (leans back as one piece)
	m.area("shell")
	m.use("pod", Color(0.58, 0.61, 0.65, 0.25))
	m.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.9, 0.0), Vector2(0.93, 0.05), Vector2(0.93, 0.28), Vector2(0.86, 0.34), Vector2(GLASS_R - 0.01, 0.34)]), 22)
	m.lathe(PackedVector2Array([Vector2(GLASS_R - 0.01, GLASS_Y + GLASS_H - 0.06), Vector2(0.86, GLASS_Y + GLASS_H - 0.06), Vector2(0.93, GLASS_Y + GLASS_H), Vector2(0.93, GLASS_Y + GLASS_H + 0.26), Vector2(0.88, GLASS_Y + GLASS_H + 0.32), Vector2(0.78, GLASS_Y + GLASS_H + 0.46), Vector2(0.52, GLASS_Y + GLASS_H + 0.58), Vector2(0.26, GLASS_Y + GLASS_H + 0.62), Vector2(0.0, GLASS_Y + GLASS_H + 0.63)]), 22, true)
	m.use("frame", Color(0.3, 0.32, 0.35))
	m.cyl(Vector3(0.0, 0.26, 0.0), 0.95, 0.06, 22)
	m.cyl(Vector3(0.0, GLASS_Y + GLASS_H + 0.02, 0.0), 0.95, 0.06, 22)
	# metal back shell round the rear of the glass
	var nu := 12
	var nv := 4
	for side: float in [1.0, -1.0]:
		var r := 0.82 if side > 0.0 else 0.79
		var pts := PackedVector3Array()
		for i in nu + 1:
			var a := PI - 1.15 + 2.3 * float(i) / nu
			for j in nv + 1:
				var y := 0.32 + (GLASS_H + 0.0) * float(j) / nv
				pts.append(Vector3(sin(a) * r, y, cos(a) * r))
		m.use("pod", Color(0.5, 0.53, 0.57, 0.3))
		m.patch(pts, nu, nv, Vector2(2.0, 2.2), side < 0.0)
	# ribs on the shell and two struts at the edges of the window
	m.use("frame", Color(0.34, 0.36, 0.39))
	for y: float in [0.9, 1.5, 2.1]:
		for i in 6:
			var a0 := PI - 1.15 + 2.3 * float(i) / 6.0
			var a1 := PI - 1.15 + 2.3 * float(i + 1) / 6.0
			m.beam(Vector3(sin(a0) * 0.85, y, cos(a0) * 0.85), Vector3(sin(a1) * 0.85, y, cos(a1) * 0.85), 0.08, 0.06)
	for s: float in [-1.0, 1.0]:
		var a := PI + s * 1.18
		m.box(Vector3(sin(a) * 0.82, 0.3 + GLASS_H * 0.5, cos(a) * 0.82), Vector3(0.12, GLASS_H + 0.1, 0.12), 0.02)
	# cap: status screen, valve hub, frosted hoses running back to the wall
	m.use("metal", Color(0.47, 0.49, 0.52))
	m.cyl(Vector3(0.0, GLASS_Y + GLASS_H + 0.6, 0.0), 0.22, 0.22, 12, 0.18, 0.02)
	for k in 3:
		var a := -0.6 + k * 0.6
		m.use("rubber", Color(0.08, 0.08, 0.09) if k != 1 else Color(0.3, 0.17, 0.1))
		m.tube(PackedVector3Array([Vector3(sin(a) * 0.5, GLASS_Y + GLASS_H + 0.45, cos(a) * 0.3 - 0.25), Vector3(sin(a) * 0.55, GLASS_Y + GLASS_H + 0.75, -0.6), Vector3(sin(a) * 0.5, GLASS_Y + GLASS_H + 0.65, -1.05)]), 0.065, -1.0, 6, false)
	m.use("prop", Color(0.28, 0.3, 0.33))
	m.box(Vector3(0.0, GLASS_Y + GLASS_H + 0.14, 0.92), Vector3(0.42, 0.2, 0.08), 0.01)
	m.use("screen")
	m.box(Vector3(0.0, GLASS_Y + GLASS_H + 0.14, 0.965), Vector3(0.34, 0.13, 0.01))
	m.use("prop", Color(0.28, 0.3, 0.33))
	m.box(Vector3(0.0, 0.17, 0.93), Vector3(0.5, 0.16, 0.06), 0.01)
	m.use("screen_g")
	m.box(Vector3(-0.08, 0.17, 0.965), Vector3(0.26, 0.09, 0.01))
	# icicles round the cap rim
	for k in 16:
		var a := TAU * k / 16.0 + m.rf(-0.1, 0.1)
		if absf(wrapf(a, -PI, PI)) < 0.25:
			continue
		_icicle(m, Vector3(sin(a) * 0.9, GLASS_Y + GLASS_H - 0.04, cos(a) * 0.9), m.rf(0.08, 0.32) * (1.6 if m.chance(0.15) else 1.0), 0.025)
	# ---- glass, fluid, shards
	m.area("glass")
	m.use("glass")
	m.lathe(PackedVector2Array([Vector2(GLASS_R, 0.0), Vector2(GLASS_R, GLASS_H)]), 28, true)
	m.area("fluid")
	m.use("fluid")
	m.lathe(PackedVector2Array([Vector2(GLASS_R - 0.05, 0.02), Vector2(GLASS_R - 0.05, GLASS_H - 0.05)]), 22, true)
	m.lathe(PackedVector2Array([Vector2(0.0, 0.02), Vector2(GLASS_R - 0.05, 0.02)]), 22)
	m.area("shards")
	m.use("glass")
	for k in 26:
		var a0 := TAU * k / 26.0
		var a1 := TAU * (k + 1) / 26.0
		for top in 2:
			var h := m.rf(0.08, 0.5) * (1.0 if m.chance(0.7) else 1.8)
			var ya := 0.0 if top == 0 else GLASS_H
			var yb := ya + (h if top == 0 else -h)
			var am := (a0 + a1) * 0.5 + m.rf(-0.08, 0.08)
			var p0 := Vector3(sin(a0) * GLASS_R, ya, cos(a0) * GLASS_R)
			var p1 := Vector3(sin(a1) * GLASS_R, ya, cos(a1) * GLASS_R)
			var pt := Vector3(sin(am) * GLASS_R, yb, cos(am) * GLASS_R)
			m.tri(p0, p1, pt)
			m.tri(p0, pt, p1)
	var out := {
		"base": _named(m, "base", names),
		"shell": _named(m, "shell", names),
		"glass": m.commit("glass", {"glass": Mats.tank_glass()}),
		"fluid": m.commit("fluid", {"fluid": Mats.fluid()}),
		"shards": m.commit("shards", {"glass": Mats.tank_glass()}),
	}
	_cache["tank"] = out
	return out

# ---------------------------------------------------------------- Cryo-Tick

static func tick() -> Dictionary:
	if _cache.has("tick"):
		return _cache["tick"]
	var m := Kit.new(77)
	var names := ["shell", "plate", "joint", "steel", "eye", "nitro", "glass", "cap"]
	m.area("body")
	# abdomen, lying along +Z (front), armour bands
	m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.42, -0.12)))
	m.use("shell")
	m.lathe(PackedVector2Array([Vector2(0.0, -0.36), Vector2(0.13, -0.34), Vector2(0.23, -0.22), Vector2(0.27, -0.04), Vector2(0.25, 0.12), Vector2(0.18, 0.24), Vector2(0.08, 0.3), Vector2(0.0, 0.31)]), 12, true)
	m.use("plate")
	for z: float in [-0.22, -0.08, 0.06]:
		m.push(Transform3D(Basis.IDENTITY, Vector3(0.0, z, 0.0)))
		var r := 0.255 - absf(z + 0.06) * 0.25
		m.lathe(PackedVector2Array([Vector2(r - 0.01, -0.035), Vector2(r + 0.025, -0.02), Vector2(r + 0.025, 0.02), Vector2(r - 0.01, 0.035)]), 12)
		m.pop()
	m.pop()
	# thorax and head
	m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.4, 0.22)))
	m.use("joint")
	m.lathe(PackedVector2Array([Vector2(0.0, -0.1), Vector2(0.15, -0.06), Vector2(0.17, 0.04), Vector2(0.12, 0.12), Vector2(0.0, 0.14)]), 10, true)
	m.pop()
	m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5 + 0.25), Vector3(0.0, 0.38, 0.38)))
	m.use("shell")
	m.lathe(PackedVector2Array([Vector2(0.0, -0.06), Vector2(0.12, -0.03), Vector2(0.13, 0.05), Vector2(0.08, 0.12), Vector2(0.0, 0.14)]), 10, true)
	m.pop()
	m.use("eye")
	for s: float in [-1.0, 1.0]:
		m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(s * 0.065, 0.42, 0.5)))
		m.lathe(PackedVector2Array([Vector2(0.0, -0.02), Vector2(0.035, 0.0), Vector2(0.03, 0.02), Vector2(0.0, 0.03)]), 8, true)
		m.pop()
	m.use("steel")
	for s: float in [-1.0, 1.0]:
		m.tube(PackedVector3Array([Vector3(s * 0.06, 0.33, 0.47), Vector3(s * 0.1, 0.3, 0.58), Vector3(s * 0.05, 0.26, 0.64)]), 0.018, 0.006, 5, false)
	# liquid-nitrogen canister on the back, tilted up-and-back, in a cradle
	m.push(Transform3D(Basis(Vector3.RIGHT, -0.75), Vector3(0.0, 0.66, -0.2)))
	m.use("cap")
	m.cyl(Vector3(0.0, -0.3, 0.0), 0.15, 0.08, 12, -1.0, 0.015)
	m.cyl(Vector3(0.0, 0.24, 0.0), 0.15, 0.08, 12, -1.0, 0.015)
	m.cyl(Vector3(0.0, 0.32, 0.0), 0.06, 0.06, 8)
	m.use("nitro")
	m.cyl(Vector3(0.0, -0.22, 0.0), 0.115, 0.46, 12)
	m.use("glass")
	m.lathe(PackedVector2Array([Vector2(0.13, -0.22), Vector2(0.13, 0.24)]), 14, true)
	m.use("cap")
	for k in 3:
		var a := TAU * k / 3.0
		m.box(Vector3(sin(a) * 0.14, 0.01, cos(a) * 0.14), Vector3(0.03, 0.5, 0.03))
	m.pop()
	m.use("steel")
	m.tube(PackedVector3Array([Vector3(0.0, 0.56, -0.02), Vector3(0.0, 0.62, 0.12), Vector3(0.0, 0.5, 0.2)]), 0.025, -1.0, 5, false)
	# legs: upper runs along +X out of the hip, lower along +X / down out of the knee
	m.area("upper")
	m.use("steel")
	m.tube(PackedVector3Array([Vector3(0.0, 0.0, 0.0), Vector3(0.2, 0.13, 0.0), Vector3(0.4, 0.2, 0.0)]), 0.042, 0.03, 6, true)
	m.use("plate")
	m.push(Transform3D(Basis(Vector3(0, 0, 1), 0.5), Vector3(0.2, 0.15, 0.0)))
	m.box(Vector3.ZERO, Vector3(0.26, 0.05, 0.08), 0.015)
	m.pop()
	m.use("joint")
	m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.4, 0.2, -0.04)))
	m.cyl(Vector3.ZERO, 0.045, 0.08, 8)
	m.pop()
	m.area("lower")
	m.use("steel")
	m.tube(PackedVector3Array([Vector3(0.0, 0.0, 0.0), Vector3(0.12, -0.25, 0.0), Vector3(0.2, -0.52, 0.0)]), 0.03, 0.018, 6, false)
	m.use("plate")
	m.tube(PackedVector3Array([Vector3(0.2, -0.52, 0.0), Vector3(0.23, -0.62, 0.0)]), 0.02, 0.002, 5, false)
	var out := {"body": _named(m, "body", names), "upper": _named(m, "upper", names), "lower": _named(m, "lower", names)}
	_cache["tick"] = out
	return out

# ---------------------------------------------------------------- Cryo-Drone

static func drone() -> Dictionary:
	if _cache.has("drone"):
		return _cache["drone"]
	var m := Kit.new(51)
	var names := ["shell", "plate", "joint", "steel", "eye", "ice"]
	m.area("body")
	m.push(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	m.use("shell")
	m.lathe(PackedVector2Array([Vector2(0.0, -0.55), Vector2(0.1, -0.52), Vector2(0.22, -0.4), Vector2(0.3, -0.18), Vector2(0.32, 0.05), Vector2(0.29, 0.22), Vector2(0.26, 0.3)]), 16, true)
	m.use("plate")
	m.lathe(PackedVector2Array([Vector2(0.26, 0.3), Vector2(0.28, 0.33), Vector2(0.28, 0.38), Vector2(0.2, 0.4)]), 16)
	m.use("joint")
	m.lathe(PackedVector2Array([Vector2(0.2, 0.4), Vector2(0.2, 0.36), Vector2(0.0, 0.36)]), 16)
	m.use("eye")
	m.lathe(PackedVector2Array([Vector2(0.15, 0.37), Vector2(0.12, 0.43), Vector2(0.06, 0.46), Vector2(0.0, 0.47)]), 14, true)
	m.use("plate")
	m.lathe(PackedVector2Array([Vector2(0.33, -0.08), Vector2(0.345, -0.04), Vector2(0.345, 0.04), Vector2(0.33, 0.08)]), 16)
	# thruster nozzle at the back
	m.use("steel")
	m.lathe(PackedVector2Array([Vector2(0.06, -0.52), Vector2(0.13, -0.6), Vector2(0.15, -0.7), Vector2(0.11, -0.72)]), 12)
	m.pop()
	# four swept blade fins
	m.use("plate")
	for k in 4:
		var a := PI * 0.25 + PI * 0.5 * k
		var rx := Vector3(cos(a), sin(a), 0.0)
		var fy := Vector3(0.0, 0.0, 1.0)
		m.push(Transform3D(Basis(rx, fy, rx.cross(fy)), Vector3.ZERO))
		m.prism(PackedVector2Array([Vector2(0.26, 0.15), Vector2(0.78, -0.3), Vector2(0.82, -0.42), Vector2(0.3, -0.25)]), -0.018, 0.018, 0.006)
		m.pop()
	# small antenna and sensor bumps
	m.use("steel")
	m.tube(PackedVector3Array([Vector3(0.0, 0.3, -0.1), Vector3(0.0, 0.5, -0.2)]), 0.012, 0.006, 4, false)
	m.use("eye")
	m.push(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.5, -0.2)))
	m.lathe(PackedVector2Array([Vector2(0.0, -0.02), Vector2(0.025, 0.0), Vector2(0.0, 0.025)]), 6)
	m.pop()
	# icy exhaust crystals behind the nozzle (picture: the drone trails a spike of ice)
	m.area("exhaust")
	m.use("ice")
	for k in 5:
		var a := TAU * k / 5.0
		var lean := 0.0 if k == 0 else 0.35
		m.push(Transform3D(Basis(Vector3(cos(a), sin(a), 0.0), lean) * Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.0, -0.66)))
		var l := 0.55 if k == 0 else m.rf(0.22, 0.38)
		m.lathe(PackedVector2Array([Vector2(0.05, 0.0), Vector2(0.06, l * 0.25), Vector2(0.035, l * 0.7), Vector2(0.0, l)]), 5)
		m.pop()
	var out := {"body": _named(m, "body", names), "exhaust": m.commit("exhaust", {"ice": Mats.ice(0.9)})}
	_cache["drone"] = out
	return out
